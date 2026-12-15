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
    if check(launcher, env) != version or not store.is_file():
        raise SystemExit("Default path or version mismatch")
    print(f"Verified plugin {version} on {platform.system()}")
