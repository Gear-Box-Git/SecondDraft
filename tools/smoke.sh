#!/usr/bin/env bash
# Opens every screen, builds ships by mouse and gamepad, checks the bridge. No window needed. SMOKE=<name> runs one group.
set -euo pipefail
cd "$(dirname "$0")/.."
# Tests write and delete saves, so they get a folder of their own instead of the player's.
# A new one each time, so groups can run side by side.
export XDG_DATA_HOME="$(mktemp -d "${TMPDIR:-/tmp}/seconddraft-tests-XXXXXX")"
trap 'rm -rf "$XDG_DATA_HOME"' EXIT
[ -d game/.godot/imported ] || godot --headless --path game --import >/dev/null 2>&1 || true
timeout "${SMOKE_TIMEOUT:-600}" godot --headless --path game --audio-driver Dummy --resolution 1600x900 -- --smoke
