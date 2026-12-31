#!/bin/bash
# Resumable source sync with retries. Expects to be <build directory>/bin/sync.sh, next to bin/repo (docs/build.md).
# Few jobs and growing pauses: android.googlesource.com answers HTTP 429 when asked too fast.
M=$(cd "$(dirname "$0")/.." && pwd)
cd "$M/lineage" || exit 1
# Remove half-created project directories (no HEAD, no packs): repo does not repair them itself.
clean() {
    find .repo/projects -name '*.git' -type d -prune | while read -r g; do
        [ -e "$g/HEAD" ] && continue
        o=$(readlink -f "$g/objects" 2>/dev/null)
        case "$o" in "$M"/lineage/.repo/project-objects/*.git/objects) ;; *) o=;; esac
        [ -n "$o" ] && [ -n "$(find "$o" -type f -print -quit)" ] && { echo "warning: no HEAD but has objects, not removed: $g" >&2; continue; }
        echo "removing incomplete $g"; rm -rf "$g"; [ -z "$o" ] || rm -rf "${o%/objects}"
    done
}
# LineageOS keeps the WebView APK in Git LFS. repo leaves a pointer, which only fails late in the build.
webview() {
    cd external/chromium-webview/prebuilt/arm64 && git lfs install --local --skip-repo > /dev/null && git lfs pull && unzip -tqq webview.apk
}
for try in $(seq 1 15); do
    clean
    echo "sync attempt $try started $(date -Is)"
    python3 "$M/bin/repo" sync -c --no-tags --no-clone-bundle --optimized-fetch --force-sync --jobs-network=4 --jobs-checkout=8 --retry-fetches=3 && (webview) && { echo "sync complete $(date -Is)"; exit 0; }
    p=$((try < 10 ? try * 120 : 1200)); echo "sync attempt $try failed $(date -Is); next in ${p} s" >&2; sleep "$p"
done
echo "error: sync failed after 15 attempts" >&2; exit 1
