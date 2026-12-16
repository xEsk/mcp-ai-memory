#!/bin/sh
set -eu
umask 077
case "${HOME:-}" in /*) ;; *) exit 1 ;; esac
case "$(uname -s)" in
    Darwin) dir="$HOME/Library/Application Support/ProjectMemory" ;;
    Linux) dir="$HOME/.local/share/project-memory" ;;
    *) exit 1 ;;
esac
case "${1:-}" in
    shared) file="$dir/settings.env" ;;
    codex|claude) file="$dir/$1.env" ;;
    *) echo "Usage: settings.sh shared|codex|claude [KEY [VALUE|--unset]]" >&2; exit 1 ;;
esac
if [ "$#" = 1 ]; then
    [ -f "$file" ] || exit 0
    awk '{
        sub(/^export /,"")
        if (/^MEMORY_(DB_PATH|ENRICHER|LLM_MODEL|EMBEDDINGS_ENABLED|EMBEDDING_MODEL)=/) print
        if (/^MEMORY_(LLM_API_KEY|LLM_BASE_URL|EMBEDDING_BASE_URL)=/) print substr($0,1,index($0,"=")) "[hidden]"
    }' "$file"
    exit 0
fi
key=$2
case "$key" in *[!A-Z_]*) exit 1 ;; esac
value=${3-}
if [ "$key" = MEMORY_LLM_API_KEY ] && [ "$#" = 2 ]; then
    mode=$(stty -g)
    trap 'stty "$mode"' EXIT
    trap 'exit 1' INT TERM HUP
    printf "API key: " >&2
    stty -echo
    IFS= read -r value
    stty "$mode"
    trap - EXIT INT TERM HUP
    printf '\n' >&2
elif [ "$#" != 3 ] || { [ "$key" = MEMORY_LLM_API_KEY ] && [ "$value" != --unset ]; }; then
    echo "Use a value, --unset, or enter the API key interactively" >&2
    exit 1
fi
case "$value" in ''|*'
'*) echo "Expected a single nonempty line" >&2; exit 1 ;; esac
case "$key=$value" in
    MEMORY_DB_PATH=/*|MEMORY_ENRICHER=heuristic|MEMORY_ENRICHER=openai-compatible|\
    MEMORY_EMBEDDINGS_ENABLED=true|MEMORY_EMBEDDINGS_ENABLED=false|\
    MEMORY_DB_PATH=--unset|MEMORY_ENRICHER=--unset|MEMORY_EMBEDDINGS_ENABLED=--unset|\
    MEMORY_LLM_MODEL=*|MEMORY_LLM_BASE_URL=*|MEMORY_EMBEDDING_BASE_URL=*|MEMORY_EMBEDDING_MODEL=*|MEMORY_LLM_API_KEY=*) ;;
    *) echo "Invalid Project Memory setting" >&2; exit 1 ;;
esac
mkdir -p "$dir"
[ ! -L "$file" ] || exit 1
tmp=$(mktemp "$dir/.settings.XXXXXXXX")
trap 'rm -f "$tmp"' EXIT
if [ -f "$file" ]; then
    awk -v key="$key" 'index($0,key "=")!=1 && index($0,"export " key "=")!=1' "$file" > "$tmp"
fi
if [ "$value" != --unset ]; then printf '%s=%s\n' "$key" "$value" >> "$tmp"; fi
mv "$tmp" "$file"
