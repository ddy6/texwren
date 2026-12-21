#!/bin/bash
# Run with bash Scripts/build.sh. Set TECTONIC_ARCHIVE to build from a local release tarball.
set -euo pipefail

fail() {
    printf 'Build failed: %s\n' "$*" >&2
    exit 1
}

verify_sha256() {
    local actual
    actual=$(shasum -a 256 < "$1")
    [[ "${actual%% *}" == "$2" ]] || fail "SHA-256 mismatch for $1"
}

[[ $(uname -s) == Darwin && $(uname -m) == arm64 ]] || fail "Use a native Apple Silicon macOS shell."
system_version=$(sw_vers -productVersion)
[[ ${system_version%%.*} -ge 14 ]] || fail "TeXWren requires macOS 14 or newer."
xcrun --find swiftc >/dev/null || fail "Install Xcode or the Xcode Command Line Tools."

# Resolve overrides from the caller's directory before switching to the repository.
override=${TECTONIC_ARCHIVE-}
if [[ -n "$override" && "$override" != /* ]]; then
    override="$PWD/$override"
fi
cd "$(dirname "$0")/.."
mkdir -p .build/modules
stage=$(mktemp -d .build/assemble.XXXXXXXX)
destination=.build/TeXWren.app
cleanup() {
    if [[ -d "$stage/previous.app" && ! -e "$destination" ]]; then
        mv "$stage/previous.app" "$destination"
    fi
    rm -rf "$stage"
}
trap cleanup EXIT

archive=tectonic-0.17.0-aarch64-apple-darwin.tar.gz
url="https://github.com/tectonic-typesetting/tectonic/releases/download/tectonic%400.17.0/$archive"
archive_hash=a3f1cac7c5678f01661a92212f58480ae3b0634115d880dbc59e2953ded45667
engine_hash=b52b5a730e2b0b33087304f7720f649603953f270a6b1c88bb031e1ae01f7f9c
cache=".build/$archive"
if [[ -n "$override" ]]; then
    [[ -f "$override" ]] || fail "Could not find TECTONIC_ARCHIVE at $override"
    cp "$override" "$stage/$archive"
elif [[ ! -f "$cache" ]]; then
    printf 'Downloading Tectonic 0.17.0 for Apple Silicon…\n'
    curl -q --fail --location --proto '=https' --proto-redir '=https' --retry 2 \
        --output "$stage/$archive" "$url"
fi
if [[ -f "$stage/$archive" ]]; then
    verify_sha256 "$stage/$archive" "$archive_hash"
    mv "$stage/$archive" "$cache"
else
    verify_sha256 "$cache" "$archive_hash"
fi

app="$stage/TeXWren.app"
tools="$app/Contents/MacOS"
resources="$app/Contents/Resources"
mkdir -p "$tools" "$resources/FirstDocument"
plutil -lint Resources/Info.plist
cp Resources/Info.plist "$app/Contents/"
cp LICENSE "$resources/TeXWren-LICENSE.txt"
cp Resources/Guide.txt Resources/Tectonic-LICENSE.txt "$resources/"
cp Examples/FirstDocument/main.tex Examples/FirstDocument/references.bib "$resources/FirstDocument/"

# Read only the pinned executable and preserve its original signature.
tar -xOzf "$cache" tectonic > "$tools/tectonic"
verify_sha256 "$tools/tectonic" "$engine_hash"
chmod 755 "$tools/tectonic"
codesign --verify --strict "$tools/tectonic"

flags=(-swift-version 5 -target arm64-apple-macosx14.0 -module-cache-path .build/modules)
printf 'Generating the icon and building TeXWren…\n'
xcrun swiftc "${flags[@]}" -parse-as-library Scripts/Icon.swift -o "$stage/make-icon"
"$stage/make-icon" Resources/TeXWren.png "$resources/TeXWren.icns"
xcrun swiftc "${flags[@]}" -O Sources/*.swift -o "$tools/texwren"

# Sign the enclosing application locally only after all resources are in place.
codesign --force --sign - "$app"
codesign --verify --strict --deep "$app"
codesign --verify --strict "$tools/tectonic"
verify_sha256 "$tools/tectonic" "$engine_hash"

if [[ -e "$destination" ]]; then
    mv "$destination" "$stage/previous.app"
fi
mv "$app" "$destination"
printf 'Built %s\n' "$destination"
