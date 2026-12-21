#!/bin/bash
# Build the application first. This script runs offline, on disposable copies.
set -euo pipefail
if [[ $# -gt 1 || ( $# -eq 1 && $1 != --gui ) ]]; then
    echo 'Usage: bash Scripts/test.sh [--gui]' >&2
    exit 2
fi
cd "$(dirname "$0")/.."
app="$PWD/.build/TeXWren.app/Contents"
if [[ ! -x "$app/MacOS/texwren" || ! -x "$app/MacOS/tectonic" ]]; then
    echo 'Run bash Scripts/build.sh first.' >&2
    exit 1
fi

plist="$app/Info.plist"
[[ $(plutil -extract CFBundleName raw "$plist") == TeXWren ]]
[[ $(plutil -extract CFBundleExecutable raw "$plist") == texwren ]]
[[ $(plutil -extract CFBundleIconFile raw "$plist") == TeXWren.icns ]]
[[ -s "$app/Resources/TeXWren.icns" ]]
cmp LICENSE "$app/Resources/TeXWren-LICENSE.txt"
cmp Resources/Tectonic-LICENSE.txt "$app/Resources/Tectonic-LICENSE.txt"
codesign --verify --strict --deep "$app/.."

work=$(mktemp -d "$PWD/.build/test-XXXXXXXX")
trap 'rm -rf "$work"' EXIT
example="$app/Resources/FirstDocument"
project="$work/CLI project"
mkdir "$project"
for name in main.tex references.bib; do
    cmp "Examples/FirstDocument/$name" "$example/$name"
    cp "$example/$name" "$project/"
done
if ! "$app/MacOS/texwren" --build "$project"; then
    echo 'The CLI build failed. If the TeX cache is empty, first typeset the example with package downloads enabled.' >&2
    if [[ -f "$project/Build.log" ]]; then head -n 18 "$project/Build.log" >&2; fi
    exit 1
fi
for name in main.tex references.bib; do
    cmp "$example/$name" "$project/$name"
done

# Project resolves its Tectonic binary next to the running executable.
ln -s "$app/MacOS/tectonic" "$work/tectonic"
sources=()
for file in Sources/*.swift; do
    if [[ "$file" != Sources/main.swift ]]; then sources+=("$file"); fi
done
xcrun swiftc -swift-version 5 -target arm64-apple-macosx14.0 \
    -module-cache-path .build/modules "${sources[@]}" Tests/*.swift -o "$work/Checks"
"$work/Checks" "$@"
