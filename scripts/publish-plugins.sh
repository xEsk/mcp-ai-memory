#!/usr/bin/env bash
# Run only for a protected release tag after both native inspections pass.
set -euo pipefail

tag=${GITHUB_REF_NAME:?}
[[ $tag =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]
version=${tag#v}
test "$(git rev-parse "$tag^{commit}")" = "${GITHUB_SHA:?}"
mac="project-memory-$version-darwin-arm64.tar.gz"
linux="project-memory-$version-linux-amd64.tar.gz"
assets=("$mac" "$linux" SHA256SUMS)
(cd dist && sha256sum --check SHA256SUMS)

work=$(mktemp -d)
catalog="$work/catalog"
mkdir "$catalog"
tar -xzf "dist/$mac" -C "$catalog"
manifest=plugins/project-memory/plugin.json
test "$(jq -r .version "$catalog/$manifest")" = "$version"

# Use a separate index to commit only the catalog, without changing the source checkout.
export GIT_INDEX_FILE="$work/index"
git read-tree --empty
git --work-tree="$catalog" add -f -- .agents .claude-plugin plugins
tree=$(git write-tree)
set --
remote=$(git ls-remote origin refs/heads/marketplace)
if [[ -n "$remote" ]]; then
    git fetch --no-tags origin refs/heads/marketplace
    previous=$(git rev-parse FETCH_HEAD)
    current=$(git show "$previous:$manifest" | jq -er .version)
    if [[ "$current" = "$version" ]]; then
        test "$(git rev-parse "$previous^{tree}")" = "$tree" || {
            echo "Marketplace already contains different bytes for $tag" >&2
            exit 1
        }
    elif [[ "$(printf '%s\n' "$current" "$version" | sort -V | tail -1)" != "$version" ]]; then
        echo "Refusing to replace newer marketplace version $current" >&2
        exit 1
    fi
    set -- -p "$previous"
fi

# On retry, verify the existing draft or public release without overwriting any assets.
if ! gh release view "$tag" --json isDraft > "$work/state"; then
    gh release create "$tag" --verify-tag --draft --title "Project Memory $tag" \
        --notes "Apple Silicon and Linux x86-64 plugins for Codex and Claude Code. See the installation instructions in the repository README." \
        "dist/$mac" "dist/$linux" dist/SHA256SUMS
    gh release view "$tag" --json isDraft > "$work/state"
fi
gh release download "$tag" --dir "$work/download"
for file in "${assets[@]}"; do
    cmp "dist/$file" "$work/download/$file"
done
if jq -e '.isDraft' "$work/state" >/dev/null; then
    gh release edit "$tag" --draft=false
fi
gh release view "$tag" --json isDraft | jq -e '.isDraft == false' >/dev/null
if [[ "${current:-}" != "$version" ]]; then
    commit=$(git -c user.name='github-actions[bot]' -c user.email='41898282+github-actions[bot]@users.noreply.github.com' \
        commit-tree "$tree" "$@" -m "Publish Project Memory $tag")
    git push origin "$commit:refs/heads/marketplace"
fi
