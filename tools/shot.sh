#!/usr/bin/env bash
# Takes a picture of a screen without a monitor. usage: tools/shot.sh <screen> <out.png> [more developer arguments]
# e.g. tools/shot.sh designer /tmp/d.png --size 1280x800 --do "push Outside; wait 0.5"
set -euo pipefail
cd "$(dirname "$0")/.."
# Tests write and delete saves, so they get a folder of their own instead of the player's.
export XDG_DATA_HOME="${TMPDIR:-/tmp}/seconddraft-tests-$(id -u)-$(basename "$PWD")"
mkdir -p "$XDG_DATA_HOME"
screen="$1"; out="$(realpath -m "$2")"; shift 2
size=1600x900
for ((i = 1; i <= $#; i++)); do [ "${!i}" = --size ] && { j=$((i + 1)); size="${!j}"; }; done
exec timeout "${SHOT_TIMEOUT:-180}" xvfb-run -a -s "-screen 0 ${size}x24" godot --path game --audio-driver Dummy --resolution "$size" --fixed-fps 60 -- --shot "$screen" "$out" "$@"
