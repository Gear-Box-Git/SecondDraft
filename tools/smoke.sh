#!/usr/bin/env bash
# Opens every screen, builds ships by mouse and gamepad, checks the bridge. No window needed. SMOKE=<name> runs one group.
set -euo pipefail
cd "$(dirname "$0")/.."
[ -d game/.godot/imported ] || godot --headless --path game --import >/dev/null 2>&1 || true
exec timeout "${SMOKE_TIMEOUT:-300}" godot --headless --path game --audio-driver Dummy --resolution 1600x900 -- --smoke
