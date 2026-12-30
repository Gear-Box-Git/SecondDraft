#!/usr/bin/env bash
# Zips an exported game for players, with its checksum. usage: tools/package.sh [windows|linux]   (run tools/export.sh first)
set -euo pipefail
cd "$(dirname "$0")/.."
os="${1:-windows}"
version="$(sed -n 's/^version = "\(.*\)"/\1/p' Cargo.toml | head -1)"
name="SecondDraft-$version-$os-x64"
rm -rf "dist/$name" "dist/$name.zip"
cp -r "dist/$os" "dist/$name"
(cd dist && zip -qr9 "$name.zip" "$name" && sha256sum "$name.zip" >"$name.zip.sha256")
rm -rf "dist/$name"
cat "dist/$name.zip.sha256"
