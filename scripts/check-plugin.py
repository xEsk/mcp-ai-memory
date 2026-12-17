"""Check an extracted native plugin without opening a personal database."""

import os
from pathlib import Path
import platform
import runpy
import shutil
import signal
import subprocess
import sys
import tempfile

root = Path(sys.argv[1]).resolve()
binary = root / "plugins/project-memory/bin/memory-mcp"
launcher = binary.with_name("launch.sh")
version = sys.argv[2]
check = runpy.run_path(str(Path(__file__).with_name("check-release.py")))["check"]
signal.alarm(40)

with tempfile.TemporaryDirectory(prefix="plugin check ") as tmp:
    home = Path(tmp)
    env = {"HOME": tmp, "PATH": os.environ["PATH"]}
    default = ("Library/Application Support/ProjectMemory" if platform.system() == "Darwin"
               else ".local/share/project-memory")
    store = home / default / "memory.db"
    custom = home / "my existing store" / "custom.db"
    os.chdir(home)
    for path in ["", "relative.db"]:
        result = subprocess.run([launcher], env={**env, "MEMORY_DB_PATH": path},
                                input=b"", capture_output=True, timeout=10)
        if not result.returncode or b"MEMORY_DB_PATH" not in result.stderr:
            raise SystemExit("Invalid override accepted")
    alone = shutil.copy(launcher, home)
    if subprocess.run([alone], env=env, input=b"", capture_output=True, timeout=10).returncode == 0:
        raise SystemExit("Launcher succeeded without the packaged executable")
    if check(launcher, {**env, "MEMORY_DB_PATH": str(custom)}) != version or not custom.is_file() or store.exists():
        raise SystemExit("Custom path or version mismatch")
    if check(launcher, {"PATH": env["PATH"], "MEMORY_DB_PATH": str(custom)}) != version:
        raise SystemExit("Explicit path without HOME failed")
    if check(launcher, env) != version or not store.is_file():
        raise SystemExit("Default path or version mismatch")
    print(f"Verified plugin {version} on {platform.system()}")

    settings = binary.with_name("settings.sh")
    if not (binary.parents[1] / "skills/configure/SKILL.md").is_file():
        raise SystemExit("Missing configuration skill")

    def configure(*args):
        return subprocess.check_output([settings, *args], env=env, text=True, timeout=5)

    configure("shared", "MEMORY_DB_PATH", str(custom))
    configure("shared", "MEMORY_LLM_MODEL", "shared model")
    shared = store.parent / "settings.env"
    if shared.stat().st_mode & 0o077:
        raise SystemExit("Settings readable outside the user account")
    with shared.open("a") as out:
        out.write("export MEMORY_LLM_API_KEY=private-test-key\n")
    configure("codex", "MEMORY_LLM_MODEL", "codex model")
    configure("claude", "MEMORY_LLM_MODEL", "$(touch unexpected)")
    configure("shared", "MEMORY_EMBEDDINGS_ENABLED", "true")
    if "private-test-key" in configure("shared"):
        raise SystemExit("Secret printed in settings")
    # Use a stub to verify the environment without contacting any provider.
    probe = home / "probe"
    probe.mkdir()
    shutil.copy(launcher, probe)
    stub = probe / "memory-mcp"
    stub.write_text('#!/bin/sh\n[ "$MEMORY_LLM_API_KEY" = private-test-key ] || exit 1\n'
                    'printf "%s\\n" "$MEMORY_DB_PATH" "$MEMORY_LLM_MODEL"\n')
    stub.chmod(0o700)

    def verify(client, path, model, **extra):
        output = subprocess.check_output([probe / "launch.sh", client], env={**env, **extra},
                                         text=True, timeout=5)
        if output.splitlines() != [str(path), model] or (home / "unexpected").exists():
            raise SystemExit("Wrong plugin settings or shell evaluation")

    verify("codex", custom, "codex model")
    verify("claude", custom, "$(touch unexpected)")
    verify("claude", store, "native", PM_DB_PATH=str(store), PM_LLM_MODEL="native")
    configure("codex", "MEMORY_LLM_MODEL", "--unset")
    verify("codex", store, "shared model", MEMORY_DB_PATH=str(store))

    work = home / "work = space"
    nested = work / "nested"
    (nested / "src").mkdir(parents=True)
    sibling = home / "work = space 2"
    sibling.mkdir()
    link = home / "link"
    link.symlink_to(work)
    claude = "$(touch unexpected)"

    def verify_project(directory, path, **extra):
        verify("claude", path, claude, CLAUDE_PROJECT_DIR=str(directory), **extra)

    configure("project", str(link), "MEMORY_DB_PATH", str(home / "old.db"))
    configure("project", str(work), "MEMORY_DB_PATH", str(work / "$(touch unexpected).db"))
    configure("project", str(nested), "MEMORY_DB_PATH", str(nested / "memory.db"))
    projects = store.parent / "projects.tsv"
    if projects.stat().st_mode & 0o077 or len(configure("project").splitlines()) != 2:
        raise SystemExit("Project settings duplicated or readable outside the user account")
    verify_project(work, work / "$(touch unexpected).db")
    verify_project(link, work / "$(touch unexpected).db")
    verify_project(nested / "src", nested / "memory.db")
    verify_project(sibling, custom)
    verify_project(work, work / "$(touch unexpected).db", PM_DB_PATH=str(store))
    verify_project(work, store, MEMORY_DB_PATH=str(store))
    # Codex servers start in the plugin folder and keep the client database.
    verify("codex", custom, "shared model", CLAUDE_PROJECT_DIR=str(work))
    os.chdir(nested)
    verify("claude", nested / "memory.db", claude)
    os.chdir(home)
    shutil.rmtree(nested)
    configure("project", str(nested.resolve()), "MEMORY_DB_PATH", "--unset")
    if len(configure("project").splitlines()) != 1:
        raise SystemExit("Removed project still configured")
    for args in [("relative", "MEMORY_DB_PATH", str(store)), (str(work), "MEMORY_DB_PATH", "relative.db"),
                 (str(nested), "MEMORY_DB_PATH", str(store)), (str(work), "MEMORY_LLM_MODEL", "model"), (str(work),)]:
        if not subprocess.run([settings, "project", *args], env=env, capture_output=True, timeout=5).returncode:
            raise SystemExit("Invalid project setting accepted")
    projects.write_text(f"{work}\trelative.db\n")
    if not subprocess.run([launcher, "claude"], env={**env, "CLAUDE_PROJECT_DIR": str(work)},
                          input=b"", capture_output=True, timeout=5).returncode:
        raise SystemExit("Invalid project database accepted")
    projects.unlink()
    print("Verified project databases")
    shared.write_text("PATH=/invalid\n")
    if not subprocess.run([launcher], env=env, input=b"", capture_output=True, timeout=5).returncode:
        raise SystemExit("Unexpected setting accepted")
    print("Verified persistent settings and client overrides")
