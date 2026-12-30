#!/usr/bin/env bash
# Makes the folder players get. usage: tools/export.sh [windows|linux]   (default windows)
# Leaves dist/<system>/ ready to zip: the game, its data, the rules library, how to play, what is new and the licences.
set -euo pipefail
cd "$(dirname "$0")/.."
os="${1:-windows}"
case "$os" in
windows) preset=Windows; exe=SecondDraft.exe; lib=sd_ext.dll ;;
linux) preset=Linux; exe=SecondDraft.x86_64; lib=libsd_ext.so ;;
*) echo "usage: $0 [windows|linux]" >&2; exit 2 ;;
esac
tools/version.sh check
tools/build_ext.sh "$os" >/dev/null
# Godot loads the extension for the machine it runs on while exporting, whatever the target.
[ -f game/bin/libsd_ext.so ] || tools/build_ext.sh linux >/dev/null
rm -rf "dist/$os"
mkdir -p "dist/$os"
godot --headless --path game --import >/dev/null 2>&1 || true
log="$(mktemp)"
godot --headless --path game --export-release "$preset" "../dist/$os/$exe" >"$log" 2>&1 || { cat "$log" >&2; exit 1; }
if grep -E "SCRIPT ERROR|Parse Error|Failed to export" "$log" >&2; then exit 1; fi
rm -f "$log"
[ -f "dist/$os/$exe" ] && [ -f "dist/$os/$lib" ] || { echo "error: the export is missing files" >&2; ls "dist/$os" >&2; exit 1; }
mkdir -p "dist/$os/licences"
cp game/licences/*.txt licences/*.txt "dist/$os/licences/"
[ "$os" = windows ] || rm -f "dist/$os/licences/"*"(Windows)"*
# Plain text files, with the line ends Notepad likes on Windows.
end=""; [ "$os" = windows ] && end=$'\r'
for pair in "PLAYING.md:How to play.txt" "../CHANGELOG.md:What is new.txt"; do
	sed "s/\$/$end/" "docs/${pair%%:*}" >"dist/$os/${pair#*:}"
done
ls -la "dist/$os"
