#!/usr/bin/env bash
# Apply the beauty branch to a checkout of the official LightCraft source.
#   scripts/apply.sh <lightcraft checkout at the target tag> <patch> <output dir>
# Exit 0: applied (the patch rebased onto that tag: <output dir>/beauty.refreshed.patch).
# Exit 2: conflicts (<output dir>/conflicts.txt, conflicts.diff, apply.log).
set -euo pipefail
src=$(cd "$1" && pwd)
patch=$(cd "$(dirname "$2")" && pwd)/$(basename "$2")
mkdir -p "$3"; out=$(cd "$3" && pwd)
tag=$(git -C "$src" describe --tags --exact-match HEAD)

cd "$src"
git config user.name "beauty-bot"
git config user.email "beauty-bot@users.noreply.github.com"

# Three-way: the patch's base blobs come from the older release it was made on, so edits that
# moved in the new release still land, and only true overlaps conflict.
if git apply --3way --index --whitespace=nowarn "$patch" 2> "$out/apply.log"; then
  status=0
else
  status=$?
fi
git diff --name-only --diff-filter=U > "$out/conflicts.txt" || true
if [ -s "$out/conflicts.txt" ] || [ "$status" -ne 0 ]; then
  echo "::error::The beauty patch does not apply cleanly to $tag"
  cat "$out/apply.log" || true
  echo "Conflicting files:"; cat "$out/conflicts.txt"
  # keep the conflict markers for whoever resolves it
  git diff > "$out/conflicts.diff" || true
  exit 2
fi

# The patch rebased onto this release: what the next release is merged against.
git add -A
git diff --cached --binary "$tag" -- . ':(exclude)Cargo.lock' > "$out/beauty.refreshed.patch"
echo "Applied cleanly to $tag ($(grep -c '^diff --git' "$out/beauty.refreshed.patch") files)."
