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
    project) file="$dir/projects.tsv" ;;
    *) echo "Usage: settings.sh shared|codex|claude [KEY [VALUE|--unset]]" >&2
       echo "       settings.sh project [DIRECTORY MEMORY_DB_PATH PATH|--unset]" >&2; exit 1 ;;
esac

# Replace the settings file with the lines kept by an awk filter plus an optional new line.
save() {
    mkdir -p "$dir"
    [ ! -L "$file" ] || exit 1
    tmp=$(mktemp "$dir/.settings.XXXXXXXX")
    trap 'rm -f "$tmp"' EXIT
    if [ -f "$file" ]; then match=$1 awk "$2" "$file" > "$tmp"; fi
    if [ -n "$3" ]; then printf '%s\n' "$3" >> "$tmp"; fi
    mv "$tmp" "$file"
}

if [ "$1" = project ]; then
    if [ "$#" = 1 ]; then
        [ ! -f "$file" ] || cat "$file"
        exit 0
    fi
    [ "$#" = 4 ] && [ "$3" = MEMORY_DB_PATH ] || { echo "Use project DIRECTORY MEMORY_DB_PATH PATH|--unset" >&2; exit 1; }
    tab=$(printf '\t')
    case "$2$4" in *"$tab"*|*'
'*) echo "Tabs and newlines are not supported" >&2; exit 1 ;; esac
    case "$2" in /*) ;; *) echo "The project directory must be absolute" >&2; exit 1 ;; esac
    case "$4" in /*|--unset) ;; *) echo "MEMORY_DB_PATH must be absolute" >&2; exit 1 ;; esac
    # A removed directory can still be unset by its saved path.
    if [ -d "$2" ]; then project=$(CDPATH= cd -P -- "$2" && pwd -P)
    elif [ "$4" = --unset ]; then project=$2
    else echo "The project directory does not exist" >&2; exit 1; fi
    entry=
    if [ "$4" != --unset ]; then entry="$project$tab$4"; fi
    save "$project$tab" 'index($0,ENVIRON["match"])!=1' "$entry"
    exit 0
fi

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
entry=
if [ "$value" != --unset ]; then entry="$key=$value"; fi
save "$key=" 'index($0,ENVIRON["match"])!=1 && index($0,"export " ENVIRON["match"])!=1' "$entry"
