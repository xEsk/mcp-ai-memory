"""Check the real release server over stdio with a disposable store."""

import json
import os
import re
import signal
import subprocess
import sys
import tempfile


def request(server, message):
    server.stdin.write(json.dumps({"jsonrpc": "2.0", **message}) + "\n")
    server.stdin.flush()
    if "id" not in message:
        return
    reply = json.loads(server.stdout.readline())
    if (reply.get("jsonrpc") != "2.0" or reply.get("id") != message["id"]
            or "error" in reply or reply["result"].get("isError")):
        raise SystemExit(f"Unexpected MCP response: {reply}")
    return reply["result"]


def check(binary, env):
    with subprocess.Popen([binary], stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                          text=True, env=env) as server:
        try:
            hello = request(server, {
                "id": 1, "method": "initialize",
                "params": {"protocolVersion": "2025-03-26", "capabilities": {},
                           "clientInfo": {"name": "release-check", "version": "1"}},
            })
            request(server, {"method": "notifications/initialized"})
            reply = request(server, {
                "id": 2, "method": "tools/call",
                "params": {"name": "memory.server.info", "arguments": {}},
            })
            info = reply["structuredContent"]
            if info["name"] != "mcp-project-memory" or any(
                    hello["serverInfo"][key] != info[key] for key in ("name", "version")):
                raise SystemExit("Server identity mismatch")
            server.stdin.close()
            if server.stdout.read() or server.wait() != 0:
                raise SystemExit("Unexpected stdout or server exit")
            return info["version"]
        finally:
            if server.poll() is None:
                server.kill()


if __name__ == "__main__":
    signal.alarm(30)
    with tempfile.TemporaryDirectory() as root:
        version = check(sys.argv[1], {"MEMORY_DB_PATH": os.path.join(root, "smoke.db"),
                                      "PATH": os.environ["PATH"]})
    if not re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", version):
        raise SystemExit("Expected a numeric X.Y.Z server version")
    if len(sys.argv) > 2 and sys.argv[2] != "v" + version:
        raise SystemExit(f"Release tag must match v{version}")
    print(version)
