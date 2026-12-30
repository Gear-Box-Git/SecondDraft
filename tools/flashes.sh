#!/usr/bin/env bash
# Films the brightest seconds of a battle with "Less flashing" off and on, and measures how much the picture flashes.
# Takes some minutes without a graphics card. See game/tests/flashes.gd.
set -euo pipefail
cd "$(dirname "$0")/.."
export XDG_DATA_HOME="$(mktemp -d "${TMPDIR:-/tmp}/seconddraft-tests-XXXXXX")"
trap 'rm -rf "$XDG_DATA_HOME"' EXIT
SMOKE=flashes timeout "${SMOKE_TIMEOUT:-1500}" xvfb-run -a -s "-screen 0 960x540x24" godot --path game --audio-driver Dummy --resolution 960x540 -- --smoke
