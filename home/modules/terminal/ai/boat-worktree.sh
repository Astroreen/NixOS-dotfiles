#!/usr/bin/env bash
# Transfer only working files. The VM never sees the local git directory or remotes.
set -euo pipefail

[[ $# == 2 && $2 =~ ^bx_[a-zA-Z0-9_-]+$ ]] || {
  echo 'Usage: boat-worktree {send|diff|apply} SANDBOX_ID' >&2
  exit 2
}
sid=$2
cd "$(git rev-parse --show-toplevel)"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

case "$1" in
  send)
    # A private index includes staged, unstaged and untracked files and omits
    # deleted paths. Do not copy ignored build products or expand symlinks.
    index=$(git rev-parse --git-path index)
    export GIT_INDEX_FILE="$tmp/index"
    if [[ -f "$index" ]]; then cp "$index" "$GIT_INDEX_FILE"; fi
    # Keep temporary blobs out of the local object database as well.
    mkdir "$tmp/objects"
    GIT_ALTERNATE_OBJECT_DIRECTORIES="$(git rev-parse --path-format=absolute --git-path objects)"
    export GIT_ALTERNATE_OBJECT_DIRECTORIES
    export GIT_OBJECT_DIRECTORY="$tmp/objects"
    git add -A
    git ls-files --stage -z > "$tmp/files"
    while IFS= read -r -d '' entry; do
      path=${entry#*$'\t'}
      if [[ $entry == 160000* ]]; then
        echo "Submodule requires a separate checkout: $path" >&2
        exit 1
      fi
      case "/$path" in
        */.env.example|*/.env.sample|*/.env.template) ;;
        */.env|*/.env.*|*/.netrc|*/id_rsa|*/id_ed25519|*.key|*.pem|*.ovpn|*.age)
          echo "Refusing to upload possible secret: $path" >&2
          exit 1 ;;
      esac
      printf '%s\0' "$path"
    done < "$tmp/files" > "$tmp/paths"

    tar --null --no-recursion -czf "$tmp/src.tgz" -T "$tmp/paths"
    boat ssh "$sid" 'set -e
      mkdir ~/work
      cd ~/work
      tar -xzf -
      git init -q
      git add -f -A
      git -c user.name=Boat -c user.email=boat@localhost commit -q --allow-empty -m "Worktree baseline"
      git tag boat-base' < "$tmp/src.tgz"
    ;;
  diff|apply)
    # Include new files, deletions, binary changes and any remote commits.
    boat ssh "$sid" 'set -e
      cd ~/work
      git add -A
      git diff --cached --binary --no-color --no-ext-diff --no-textconv boat-base --' > "$tmp/result.patch"
    if [[ $1 == diff ]]; then
      cat "$tmp/result.patch"
    elif [[ -s "$tmp/result.patch" ]]; then
      git apply --check "$tmp/result.patch"
      git apply "$tmp/result.patch"
    fi
    ;;
  *) echo "Unknown operation: $1" >&2; exit 2 ;;
esac
