#!/usr/bin/env bash
# Builds the rules engine bridge and puts it where the Godot project looks for it.
# usage: tools/build_ext.sh [linux|windows|all]   (default linux)
set -euo pipefail
cd "$(dirname "$0")/.."
jobs="${CARGO_BUILD_JOBS:-2}"
target="${CARGO_TARGET_DIR:-target}"
mkdir -p game/bin
build() {
	case "$1" in
	linux)
		cargo build --release -p sd_ext -j"$jobs" --target x86_64-unknown-linux-gnu
		cp "$target/x86_64-unknown-linux-gnu/release/libsd_ext.so" game/bin/libsd_ext.so.new
		mv game/bin/libsd_ext.so.new game/bin/libsd_ext.so
		;;
	windows)
		# Everything from mingw is linked in, so a clean Windows needs no extra DLLs.
		CARGO_TARGET_X86_64_PC_WINDOWS_GNU_RUSTFLAGS="-C target-feature=+crt-static -C link-arg=-static -C link-arg=-static-libgcc" \
			cargo build --release -p sd_ext -j"$jobs" --target x86_64-pc-windows-gnu
		cp "$target/x86_64-pc-windows-gnu/release/sd_ext.dll" game/bin/sd_ext.dll
		if x86_64-w64-mingw32-objdump -p game/bin/sd_ext.dll | grep -iE 'DLL Name: (libgcc|libstdc|libwinpthread)'; then
			echo "error: the DLL still needs mingw libraries" >&2
			exit 1
		fi
		;;
	*)
		echo "usage: $0 [linux|windows|all]" >&2
		exit 2
		;;
	esac
}
case "${1:-linux}" in
all) build linux; build windows ;;
*) build "${1:-linux}" ;;
esac
ls -la game/bin
