#!/usr/bin/env bash
# The version is written once, in Cargo.toml. Godot needs copies in its own files; this makes them, or checks them.
# usage: tools/version.sh          print the version
#        tools/version.sh write    copy it into game/project.godot and game/export_presets.cfg
#        tools/version.sh check    fail when a copy differs
#        tools/version.sh notes    print this version's part of CHANGELOG.md; fail when it has none
set -euo pipefail
cd "$(dirname "$0")/.."
version="$(sed -n '/^\[workspace.package\]/,/^\[/s/^version = "\(.*\)"$/\1/p' Cargo.toml)"
[[ "$version" =~ ^([0-9]+)\.([0-9]+)\.([0-9]+)(-[a-z]+\.([0-9]+))?$ ]] || {
	echo "error: Cargo.toml says version \"$version\"; expected 1.2.3 or 1.2.3-beta.4" >&2
	exit 1
}
# Windows wants four numbers. A finished version ends in 1000, so that it is always above its betas.
if [ -n "${BASH_REMATCH[4]}" ]; then last="${BASH_REMATCH[5]}"; else last=1000; fi
four="${BASH_REMATCH[1]}.${BASH_REMATCH[2]}.${BASH_REMATCH[3]}.$last"
stamp() {
	sed -e "s/^config\/version=\".*\"/config\/version=\"$version\"/" \
		-e "s/^application\/\(file\|product\)_version=\".*\"/application\/\1_version=\"$four\"/" "$1"
}
files=(game/project.godot game/export_presets.cfg)
case "${1:-print}" in
print) echo "$version" ;;
write)
	for f in "${files[@]}"; do
		stamp "$f" >"$f.tmp"
		mv "$f.tmp" "$f"
	done
	;;
check)
	for f in "${files[@]}"; do
		stamp "$f" | cmp -s - "$f" || {
			echo "error: $f does not say version $version. Run tools/version.sh write and commit it." >&2
			exit 1
		}
	done
	grep -q "^name = \"sd_core\"" Cargo.lock && grep -A1 '^name = "sd_core"' Cargo.lock | grep -qF "version = \"$version\"" || {
		echo "error: Cargo.lock does not say version $version. Run cargo check and commit it." >&2
		exit 1
	}
	;;
notes)
	notes="$(awk -v v="$version" '/^## /{on = ($2 == v); next} on' CHANGELOG.md | sed -e '/./,$!d')"
	[ -n "$notes" ] || {
		echo "error: CHANGELOG.md has no part headed \"## $version\"" >&2
		exit 1
	}
	printf '%s\n' "$notes"
	;;
*)
	echo "usage: $0 [write|check|notes]" >&2
	exit 2
	;;
esac
