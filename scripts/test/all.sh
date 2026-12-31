#!/bin/bash
# Run every check that needs no phone and no Android tree.
# Usage: scripts/test/all.sh
# Each one runs in a sandbox with a read-only file system, no network, no devices and no system services.
# Uses shellcheck if it is installed. Exit status: 0 passed (also with a skipped check), 1 failures, 2 not run.
set -uo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd); cd "$root" || exit 2
missing=()
for f in bwrap debugfs git mke2fs openssl python3 rsync unzip zip zstd; do command -v "$f" > /dev/null || missing+=("$f"); done
[ ${#missing[@]} = 0 ] || { echo "error: missing: ${missing[*]}" >&2; exit 2; }
W=$(mktemp -d); trap 'rm -rf -- "$W"' EXIT
sandbox() {
    bwrap --ro-bind / / --dev /dev --proc /proc --tmpfs /run --tmpfs /tmp --ro-bind "$root" "$root" --bind "$W" "$W" \
        --unshare-all --die-with-parent --setenv TMPDIR "$W" --chdir "$root" "$@"
}
sandbox true || { echo "error: bwrap cannot create a sandbox here" >&2; exit 2; }

pass=0 skipped=0 failed=()
check() {
    local name=$1 last; shift
    if sandbox "$@" > "$W/log" 2>&1; then
        last=$(grep . "$W/log" | tail -n 1)
        pass=$((pass + 1)); echo "ok    $name${last:+: $last}"
    else
        failed+=("$name"); echo "FAIL  $name"; sed 's/^/      /' "$W/log"
    fi
}
check "flash-image.sh" scripts/test/flash-image.sh
check "script guards" scripts/test/script-guards.sh
check "Python tests and tracked files" python3 -B -m unittest discover -s scripts/test
if command -v shellcheck > /dev/null; then
    mapfile -t scripts < <(git grep -lE '^#!(/system)?/bin/(ba)?sh$')
    # SC2319: the tests pass the status of a condition on, as intended.
    check "shellcheck" shellcheck -S warning -e SC2319 "${scripts[@]}"
else
    skipped=1; echo "skip  shellcheck: not installed"
fi
echo "$pass passed, ${#failed[@]} failed, $skipped skipped"
[ ${#failed[@]} = 0 ]
