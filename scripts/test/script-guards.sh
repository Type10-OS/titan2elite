#!/bin/sh
# Offline tests of rom/assemble-patches.sh and rom/install-vendor.sh. They find their inputs next to
# themselves, so they run as copies in a throwaway tree. git fetches from a stand-in.
# Usage: scripts/test/script-guards.sh
set -u
here=$(cd "$(dirname "$0")" && pwd); root=$(cd "$here/../.." && pwd)
W=$(mktemp -d); trap 'rm -rf -- "$W"' EXIT
T=$W/tree; mkdir "$W/bin"
GIT=$(command -v git); export GIT
PATH=$W/bin:$PATH
# Fake git: a checkout is a copy of $KEYBOARD, whatever revision is pinned.
cat > "$W/bin/git" << 'EOF'
#!/bin/sh
case "$*" in
    "-C "*" fetch -q --depth 1 "*) ;;
    "-C "*" checkout -q FETCH_HEAD") cp -r "$KEYBOARD/." "$2" ;;
    *) exec "$GIT" "$@" ;;
esac
EOF
chmod +x "$W/bin/git"
mkdir -p "$T/rom/patches/a/b" "$T/rom/device/unihertz" "$T/rom/vendor/t2e/microg"
cp "$root/rom/assemble-patches.sh" "$root/rom/install-vendor.sh" "$T/rom/"
printf '%s\n' '  <remote name="type10" fetch="https://localhost/" />' \
    '  <project path="k" name="open-physical-keyboard" remote="type10" revision="1234" upstream="main" />' > "$T/rom/type10_manifest.xml"

pass=0 fail=0
# is NAME STATUS: counts a condition that the caller has just tested
is() { if [ "$2" = 0 ]; then pass=$((pass + 1)); echo "ok    $1"; else fail=$((fail + 1)); echo "FAIL  $1"; sed 's/^/      /' "$W/out"; fi; }
# t NAME pass|stop TEXT COMMAND...: one run, its status and a text in what it printed (if TEXT is not empty)
t() {
    name=$1 want=$2 text=$3; shift 3
    "$@" > "$W/out" 2>&1; rc=$?
    if [ $rc = 0 ]; then got=pass; else got=stop; fi
    [ $got = "$want" ] && { [ -z "$text" ] || grep -qF -- "$text" "$W/out"; }; is "$name (status $rc)" $?
}

# assemble-patches.sh: patches of this repository and of the keyboard, in this order
export KEYBOARD="$W/kbd"; mkdir -p "$KEYBOARD/patches/x"; touch "$KEYBOARD/patches/x/0001-k.patch" "$T/rom/patches/a/b/0001-e.patch"
t "patches: both sources" pass 2 "$T/rom/assemble-patches.sh" "$W/set"
[ "$(cd "$W/set" && find . -type f | LC_ALL=C sort | tr '\n' ' ')" = "./1-system/a/b/0001-e.patch ./2-keyboard/x/0001-k.patch " ]; is "patches: exactly these two" $?
t "patches: OUT exists" stop "exists" "$T/rom/assemble-patches.sh" "$W/set"

# install-vendor.sh: the projects of type10_manifest.xml have to be at their revision, and nothing old stays.
echo new > "$T/rom/vendor/t2e/t2e.mk"; echo new > "$T/rom/device/unihertz/a.mk"
printf '#!/bin/sh\n' > "$T/rom/vendor/t2e/fetch-prebuilts.sh"; chmod +x "$T/rom/vendor/t2e/fetch-prebuilts.sh"
L=$W/lineage; mkdir -p "$L/.repo"
install() { "$T/rom/install-vendor.sh" "$L"; }
t "install: a project is missing" stop "k is not at the revision" install
"$GIT" init -q "$L/k" && "$GIT" -C "$L/k" -c user.name=test -c user.email=test@localhost -c commit.gpgsign=false commit -q --allow-empty -m k
t "install: a project has another revision" stop "k is not at the revision" install
[ ! -e "$L/vendor" ] && [ ! -e "$L/device" ]; is "install: nothing was copied" $?
sed -i "s/revision=\"1234\"/revision=\"$("$GIT" -C "$L/k" rev-parse HEAD)\"/" "$T/rom/type10_manifest.xml"
t "install: the pinned revision" pass "" install
[ -e "$L/vendor/t2e/t2e.mk" ] && [ -e "$L/device/unihertz/a.mk" ]; is "install: both folders" $?
mkdir "$L/vendor/t2e/old"; touch "$L/vendor/t2e/old/Old.apk" "$L/vendor/t2e/microg/GmsCore.apk" "$L/vendor/t2e/NOTICE.xml.gz"
t "install: once more" pass "" install
[ ! -e "$L/vendor/t2e/old" ] && [ -e "$L/vendor/t2e/microg/GmsCore.apk" ] && [ -e "$L/vendor/t2e/NOTICE.xml.gz" ]
is "install: keeps downloaded APKs and the licence texts, nothing else" $?

echo "$pass passed, $fail failed"; [ $fail = 0 ]
