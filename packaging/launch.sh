#!/bin/sh
set -eu

dir=
case "${HOME:-}" in
    /*)
        case "$(uname -s)" in
            Darwin) dir="$HOME/Library/Application Support/ProjectMemory" ;;
            Linux) dir="$HOME/.local/share/project-memory" ;;
            *) echo "Unsupported Project Memory platform" >&2; exit 1 ;;
        esac ;;
    *) [ "${MEMORY_DB_PATH+x}" = x ] || { echo "Project Memory needs an absolute HOME or MEMORY_DB_PATH" >&2; exit 1; } ;;
esac

# Read literal values only. Never source user files or evaluate substitutions.
load_settings() {
    [ -n "$dir" ] && [ -e "$1" ] || return 0
    [ -f "$1" ] && [ -r "$1" ] || { echo "Cannot read $1" >&2; exit 1; }
    while IFS= read -r line || [ -n "$line" ]; do
        case "$line" in ''|'#'*) continue ;; esac
        line=${line#export }
        case "$line" in
            MEMORY_DB_PATH=*|MEMORY_ENRICHER=*|MEMORY_LLM_API_KEY=*|MEMORY_LLM_MODEL=*|MEMORY_LLM_BASE_URL=*|\
            MEMORY_EMBEDDINGS_ENABLED=*|MEMORY_EMBEDDING_MODEL=*|MEMORY_EMBEDDING_BASE_URL=*) export "$line" ;;
            *) echo "Invalid Project Memory setting in $1" >&2; exit 1 ;;
        esac
    done < "$1"
}

# Select the database of the closest configured directory containing the project.
load_project() {
    [ -n "$dir" ] && [ -e "$dir/projects.tsv" ] || return 0
    [ -f "$dir/projects.tsv" ] && [ -r "$dir/projects.tsv" ] || { echo "Cannot read $dir/projects.tsv" >&2; exit 1; }
    project=$(CDPATH= cd -P -- "$1" && pwd -P) || { echo "Cannot resolve project directory $1" >&2; exit 1; }
    closest=
    while IFS="$tab" read -r root path || [ -n "$root" ]; do
        case "$root" in ''|'#'*) continue ;; esac
        case "$root$tab$path" in
            /*"$tab"/*) ;;
            *) echo "Invalid Project Memory project in $dir/projects.tsv" >&2; exit 1 ;;
        esac
        case "${project%/}/" in
            "${root%/}/"*) if [ "${#root}" -gt "${#closest}" ]; then closest=$root; MEMORY_DB_PATH=$path; fi ;;
        esac
    done < "$dir/projects.tsv"
}

tab=$(printf '\t')
explicit_db=${MEMORY_DB_PATH+x}
db=${MEMORY_DB_PATH-}
load_settings "$dir/settings.env"
case "${1:-codex}" in
    codex) load_settings "$dir/codex.env" ;;
    claude)
        load_settings "$dir/claude.env"
        if [ -n "${PM_DB_PATH:-}" ]; then MEMORY_DB_PATH=$PM_DB_PATH; fi
        # Codex starts plugin servers in the plugin folder, so only Claude identifies the project.
        if [ "$explicit_db" != x ]; then load_project "${CLAUDE_PROJECT_DIR:-$PWD}"; fi
        if [ -n "${PM_LLM_MODEL:-}" ]; then export MEMORY_LLM_MODEL="$PM_LLM_MODEL"; fi
        if [ -n "${PM_EMBEDDING_MODEL:-}" ]; then export MEMORY_EMBEDDING_MODEL="$PM_EMBEDDING_MODEL"; fi
        case "${PM_ENRICHER:-inherit}" in
            heuristic|openai-compatible) export MEMORY_ENRICHER="$PM_ENRICHER" ;;
        esac
        case "${PM_EMBEDDINGS_ENABLED:-inherit}" in
            true|false) export MEMORY_EMBEDDINGS_ENABLED="$PM_EMBEDDINGS_ENABLED" ;;
        esac ;;
    *) echo "Unknown Project Memory client" >&2; exit 1 ;;
esac
if [ "$explicit_db" = x ]; then MEMORY_DB_PATH=$db; fi
MEMORY_DB_PATH=${MEMORY_DB_PATH-"$dir/memory.db"}
case "$MEMORY_DB_PATH" in
    /*) ;;
    *) echo "MEMORY_DB_PATH must be absolute" >&2; exit 1 ;;
esac
export MEMORY_DB_PATH
exec "$(dirname "$0")/memory-mcp"
