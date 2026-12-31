#!/bin/sh
# Download the pinned APKs this directory needs. They are ignored by git.
set -eu
cd "$(dirname "$0")"

# fetch sha256 url file
fetch() {
    if [ ! -e "$3" ]; then
        curl -fsSL --retry 3 -o "$3.part" "$2"
        echo "$1  $3.part" | sha256sum -c --quiet -
        mv "$3.part" "$3"
    fi
    echo "$1  $3" | sha256sum -c -
}

microg=https://github.com/microg/GmsCore/releases/download/v0.3.19.252432
fetch 9538d04e2a9dec0d4bc6bf1fdc6f10fa1d538633b5c2bef828f4225ab3fe2390 \
    $microg/com.google.android.gms-252432038.apk microg/GmsCore.apk
fetch 8d4cd000ea32321e6a26f5aa81781d38f9a245420a46061122564b7d284fc82e \
    $microg/com.android.vending-85222538.apk microg/FakeStore.apk
fetch 3a798e86122ac201733e0319caea4d648281f9dbd3db5f16fc5d52f2f97bd0d3 \
    https://github.com/pkb-rocks/plektra/releases/download/v26.12/Plektra-26.12-fdroid.apk plektra/Plektra.apk
