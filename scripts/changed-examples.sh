#!/usr/bin/env bash
# Print a JSON array of the example dirs changed since a base ref (working tree
# included), for the CI matrix.
# Usage: scripts/changed-examples.sh <base-ref|all>
# Prints every example if the base is "all", empty, all zeros or unknown, or if
# scripts/ or .github/workflows/ changed. Bash 3.2 compatible.
set -euo pipefail

[ $# -eq 1 ] || { echo "usage: $0 <base-ref|all>" >&2; exit 2; }
base=$1
cd "$(dirname "$0")/.."

# The index still lists deleted files, so keep only dirs whose Dockerfile exists.
examples=$(git ls-files -co --exclude-standard -- '*/Dockerfile' | sed 's|/Dockerfile$||' | sort -u |
    while IFS= read -r d; do
        if [ -f "$d/Dockerfile" ]; then echo "$d"; fi
    done)
[ -n "$examples" ] || { echo "no examples found" >&2; exit 2; }
# The folder name alone is the public image tag, so a repeat would overwrite one.
# shellcheck disable=SC2001  # one substitution per line
dup=$(sed 's|.*/||' <<<"$examples" | sort | uniq -d)
[ -z "$dup" ] || { echo "duplicate example folder names: $dup" >&2; exit 2; }
selected=$examples

# ^{commit} also rejects the all-zero SHA and commits missing from a shallow clone.
if [ "$base" != all ] && git rev-parse -q --verify "$base^{commit}" >/dev/null; then
    # --no-renames: a move must list the old path too. ls-files adds untracked files.
    changed=$(git -c core.quotePath=false diff --name-only --no-renames "$base" -- &&
        git -c core.quotePath=false ls-files -o --exclude-standard)
    everything=
    picked=
    while IFS= read -r file; do
        case $file in
            scripts/* | .github/workflows/*) everything=1 ;;
            *.md) ;;
            *) for d in $examples; do  # example paths have no spaces
                   case $file in "$d"/*) picked="$picked$d"$'\n' ;; esac
               done ;;
        esac
    done <<<"$changed"
    [ -n "$everything" ] || selected=$(printf '%s' "$picked" | sort -u)
fi

printf '%s' "$selected" | jq -Rnc '[inputs]'
