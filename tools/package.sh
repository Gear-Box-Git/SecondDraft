#!/usr/bin/env bash
# Zips an exported game for players, with its checksum. usage: tools/package.sh [windows|linux]   (run tools/export.sh first)
set -euo pipefail
cd "$(dirname "$0")/.."
os="${1:-windows}"
version="$(tools/version.sh)"
name="SecondDraft-$version-$os-x64"
rm -f "dist/$name.zip"
# The game sits at the top of the zip, so nobody has to dig for it.
(cd "dist/$os" && zip -qr9 "../$name.zip" .)
(cd dist && sha256sum "$name.zip" >"$name.zip.sha256")
cat "dist/$name.zip.sha256"
