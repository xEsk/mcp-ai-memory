"""Package an inspected release candidate and its matching tracked skill."""

import gzip
import hashlib
import io
import json
from pathlib import Path
import re
import subprocess
import sys
import tarfile
import tempfile

PLATFORMS = {"darwin-arm64": "macOS Apple Silicon", "linux-amd64": "Linux x86-64"}
CATALOG = "project-memory-tools"
NAME = "project-memory"
ROOT = f"plugins/{NAME}"
SKILL = "skills/project-memory-mcp"


def metadata(platform, version):
    description = f"Local project memory for {PLATFORMS[platform]}."
    plugin = {"name": NAME, "version": version, "description": description}
    source = f"./{ROOT}"
    owner = {"name": "xEsk"}
    options = {
        "DB_PATH": ("Database path", "Absolute SQLite path. Leave blank to inherit.", []),
        "LLM_MODEL": ("Language model", "Model for memory enrichment. Leave blank to inherit.", []),
        "ENRICHER": ("Enrichment", "How to enrich new memories.", ["inherit", "heuristic", "openai-compatible"]),
        "EMBEDDINGS_ENABLED": ("Embeddings", "Enable the embedding client.", ["inherit", "true", "false"]),
        "EMBEDDING_MODEL": ("Embedding model", "Embedding model name. Leave blank to inherit.", []),
    }
    user_config = {
        key: {"type": "string", "title": title, "description": description,
              **({"options": choices, "default": "inherit"} if choices else {"default": ""})}
        for key, (title, description, choices) in options.items()
    }
    claude = {"command": "/bin/sh", "args": ["${CLAUDE_PLUGIN_ROOT}/bin/launch.sh", "claude"],
              "env": {f"PM_{key}": "${user_config." + key + "}" for key in options}}
    launch = {"command": "./bin/launch.sh"}
    schema = "https://agent-plugins.org/schemas/1.0.0"
    return {
        ".agents/plugins/marketplace.json": {
            "name": CATALOG, "interface": {"displayName": "Project Memory Tools"},
            "plugins": [{"name": NAME, "source": {"source": "local", "path": source},
                         "policy": {"installation": "AVAILABLE", "authentication": "ON_INSTALL"},
                         "category": "Productivity"}]},
        ".claude-plugin/marketplace.json": {
            "name": CATALOG, "description": description, "owner": owner, "plugins": [{**plugin, "source": source}]},
        f"{ROOT}/.claude-plugin/plugin.json": {
            **plugin, "author": owner, "userConfig": user_config, "mcpServers": {NAME: claude}},
        f"{ROOT}/plugin.json": {
            "$schema": f"{schema}/plugin.schema.json", **plugin, "author": owner,
            "extensions": {"com.openai": {"interface": {
                "displayName": "Project Memory", "shortDescription": description}}}},
        f"{ROOT}/mcp.json": {
            "$schema": f"{schema}/mcp.schema.json",
            "mcpServers": {NAME: {"type": "stdio", **launch}}},
        # Codex reads inherited environment names from its compatibility manifest.
        f"{ROOT}/.codex-plugin/plugin.json": {
            **plugin, "skills": "./skills/",
            "mcpServers": {NAME: {**launch, "env_vars": ["MEMORY_DB_PATH"]}}},
    }


def skill_files(commit):
    tree = subprocess.check_output(["git", "ls-tree", "-r", commit, "--", SKILL], text=True)
    files = {}
    for entry in tree.splitlines():
        details, name = entry.split("\t")
        if not details.startswith("100644 blob ") or not name.startswith(SKILL + "/"):
            raise ValueError(f"Unexpected skill entry: {name}")
        files[f"{ROOT}/{name}"] = subprocess.check_output(["git", "show", f"{commit}:{name}"])
    for required in ("SKILL.md", "agents/openai.yaml", "references/tools.md"):
        if f"{ROOT}/{SKILL}/{required}" not in files:
            raise ValueError(f"Missing skill file: {required}")
    configure = "skills/configure/SKILL.md"
    files[f"{ROOT}/{configure}"] = subprocess.check_output(["git", "show", f"{commit}:{configure}"])
    return files


def read_candidate(path):
    with tarfile.open(path) as archive:
        def read(name):
            item = archive.getmember(name)
            if not item.isfile():
                raise ValueError(f"Expected regular file: {name}")
            return archive.extractfile(item).read()

        if not read("darwin-arm64/submission-id").strip():
            raise ValueError("Missing notarization receipt")
        hashes = {name: digest for digest, name in
                  (line.split() for line in read("SHA256SUMS").decode().splitlines())}
        binaries = {}
        revisions = set()
        for row in read("manifest").decode().splitlines():
            commit, version, platform, size = row.split()
            if platform not in PLATFORMS or platform in binaries:
                raise ValueError(f"Unexpected platform: {platform}")
            revisions.add((commit, version))
            name = f"{platform}/memory-mcp"
            data = read(name)
            if len(data) != int(size) or hashlib.sha256(data).hexdigest() != hashes[name]:
                raise ValueError(f"Invalid release binary: {name}")
            binaries[platform] = data
    if binaries.keys() != PLATFORMS.keys() or len(revisions) != 1:
        raise ValueError("Expected both platforms from one revision")
    commit, version = revisions.pop()
    if not re.fullmatch("[0-9a-f]{40}", commit) or not re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", version):
        raise ValueError("Invalid candidate revision")
    return commit, version, binaries


def main(path):
    commit, version, binaries = read_candidate(path)
    common = skill_files(commit)
    for script in ("launch.sh", "settings.sh"):
        common[f"{ROOT}/bin/{script}"] = subprocess.check_output(["git", "show", f"{commit}:packaging/{script}"])
    dist = Path("dist")
    dist.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(dir=dist) as staging:
        for platform, binary in binaries.items():
            files = {**common, f"{ROOT}/bin/memory-mcp": binary}
            for name, value in metadata(platform, version).items():
                files[name] = (json.dumps(value, indent=2) + "\n").encode()
            output = Path(staging) / f"{NAME}-{version}-{platform}.tar.gz"
            with gzip.GzipFile(output, "wb", mtime=0) as compressed, \
                    tarfile.open(fileobj=compressed, mode="w") as archive:
                for name, data in files.items():
                    info = tarfile.TarInfo(name)
                    info.mode = 0o755 if name.startswith(f"{ROOT}/bin/") else 0o644
                    info.size = len(data)
                    archive.addfile(info, io.BytesIO(data))
            output.replace(dist / output.name)
            print(dist / output.name)


if __name__ == "__main__":
    main(sys.argv[1])
