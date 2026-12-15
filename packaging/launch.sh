#!/bin/sh
set -eu

if [ "${MEMORY_DB_PATH+x}" != x ]; then
    case "${HOME:-}" in
        /*) ;;
        *) echo "Project Memory needs an absolute HOME or MEMORY_DB_PATH" >&2; exit 1 ;;
    esac
    case "$(uname -s)" in
        Darwin) MEMORY_DB_PATH="$HOME/Library/Application Support/ProjectMemory/memory.db" ;;
        Linux) MEMORY_DB_PATH="$HOME/.local/share/project-memory/memory.db" ;;
        *) echo "Unsupported Project Memory platform" >&2; exit 1 ;;
    esac
fi

case "$MEMORY_DB_PATH" in
    /*) ;;
    *) echo "MEMORY_DB_PATH must be absolute" >&2; exit 1 ;;
esac
export MEMORY_DB_PATH
exec "$(dirname "$0")/memory-mcp"
