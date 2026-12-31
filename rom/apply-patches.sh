#!/bin/bash
# Apply $PATCHES/<tier>/<project path>/*.patch (from assemble-patches.sh) to a LineageOS tree, tiers in name order.
#   apply-patches.sh TREE            apply (skips projects that already carry exactly this patch set)
#   apply-patches.sh --check TREE    test on temporary indexes only; writes nothing in TREE
#   apply-patches.sh --reset TREE    put the patched projects back on the manifest revision
# --reset refuses a project with local edits or with commits this script did not make.
# One tree carries one patch set: before another one, run --reset with the PATCHES of the first.
set -euo pipefail
mode=apply; case "${1:-}" in --check) mode=check; shift;; --reset) mode=reset; shift;; esac
[ $# = 1 ] || { sed -n '2,7s/^# \{0,1\}//p' "$0"; exit 2; }
tree=$(cd "$1" && pwd); P=$(cd "${PATCHES:?set PATCHES to the output of assemble-patches.sh}" && pwd)
[ -d "$tree/.repo" ] || { echo "error: $tree has no .repo" >&2; exit 2; }
ME=type10-patches@localhost
die() { echo "error: $*" >&2; exit 1; }

mapfile -t projects < <(cd "$P" && find . -name '*.patch' -printf '%h\n' | cut -d/ -f3- | sort -u)
patches() { LC_ALL=C bash -c 'printf "%s\n" "$1"/*/"$2"/*.patch' _ "$P" "$1"; }
# The manifest revision can be an annotated tag, so peel it.
base() { local r; r=$(git -C "$1" for-each-ref --format='%(refname)' refs/remotes/m/ | head -1); [ -z "$r" ] || git -C "$1" rev-parse -q --verify "$r^{commit}"; }
foreign() { git -C "$1" log --format='%h %ce %s' "$2..HEAD" | grep -v "^[0-9a-f]* $ME " || true; }
present() { [ -e "$tree/$1/.git" ] && git -C "$tree/$1" rev-parse -q --verify HEAD > /dev/null 2>&1; }

if [ $mode = check ]; then
  tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT; bad=0
  for p in "${projects[@]}"; do
    present "$p" || { echo "not in the tree: $p"; bad=1; continue; }
    g=$tree/$p; rev=$(base "$g"); rev=${rev:-HEAD}
    objs=$(cd "$g" && realpath "$(git rev-parse --git-path objects)"); rm -rf "$tmp/o"; mkdir "$tmp/o"
    e=(GIT_INDEX_FILE="$tmp/i" GIT_OBJECT_DIRECTORY="$tmp/o" GIT_ALTERNATE_OBJECT_DIRECTORIES="$objs")
    env "${e[@]}" git -C "$g" read-tree "$rev"; n=0; f=0
    while read -r x; do
      if env "${e[@]}" git -C "$g" apply --cached "$x" 2> "$tmp/err"; then n=$((n+1)); else f=$((f+1)); echo "FAIL ${x#"$P"/}"; sed -n '1,3s/^/     /p' "$tmp/err"; fi
    done < <(patches "$p")
    echo "$p: $n ok, $f failed"; [ $f = 0 ] || bad=1
  done; exit $bad
fi

# Look at every project before changing any.
for p in "${projects[@]}"; do g=$tree/$p
  present "$p" || die "$p is not in the tree; finish repo sync first"
  [ -n "$(base "$g")" ] || die "$p has no refs/remotes/m/* (not checked out by repo?)"
  [ ! -d "$(cd "$g" && realpath -m "$(git rev-parse --git-path rebase-apply)")" ] || die "$p has an unfinished git am"
  [ -z "$(git -C "$g" status --porcelain)" ] || die "$p has local edits"
  git -C "$g" merge-base --is-ancestor "$(base "$g")" HEAD || die "$p is not based on the manifest revision"
  x=$(foreign "$g" "$(base "$g")"); [ -z "$x" ] || die "$p has other commits: $x"
done

if [ $mode = apply ]; then
  while read -r p; do
    [ -z "$(git -C "$tree/$p" for-each-ref --points-at=HEAD refs/type10 2> /dev/null)" ] || die "$p carries patches of another set; run --reset with that one first"
  done < <(printf '%s\n' "${projects[@]}" | grep -vxFf - "$tree/.repo/project.list")
fi

for p in "${projects[@]}"; do g=$tree/$p; b=$(base "$g"); head=$(git -C "$g" rev-parse HEAD)
  if [ $mode = reset ]; then
    [ "$head" = "$b" ] || { git -C "$g" reset -q --hard "$b"; echo "reset $p"; }; continue
  fi
  mapfile -t list < <(patches "$p"); id=$(cat "${list[@]}" | sha256sum | cut -c1-16)
  [ "$(git -C "$g" rev-parse -q --verify "refs/type10/$id" || true)" = "$head" ] && { echo "already applied: $p"; continue; }
  [ "$head" = "$b" ] || die "$p carries a different patch set; run --reset first"
  if ! GIT_COMMITTER_NAME=type10-patches GIT_COMMITTER_EMAIL=$ME git -C "$g" -c commit.gpgsign=false am -q --committer-date-is-author-date "${list[@]}"; then
    git -C "$g" am --abort; die "$p did not take all patches; it is back on the manifest revision"
  fi
  git -C "$g" update-ref "refs/type10/$id" HEAD; echo "applied ${#list[@]}: $p"
done
