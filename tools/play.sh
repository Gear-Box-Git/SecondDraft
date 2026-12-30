#!/usr/bin/env bash
# A scripted player plays through the screens, headless, and prints a table. See game/tests/war_campaign.gd.
# A campaign is played in stretches: the same command again goes on where the last one stopped; --fresh starts over.
# usage: [WAY=0|1] [LEVEL=journeyman] [SEED=3] [COUNT=3] [LOUD=1] tools/play.sh campaign [--fresh]
#        [FACTION=halyard|ember] [SIZE=small] [LEVEL=..] [SEED=..] tools/play.sh conquest
#        MISSION=kiln,foreman [LEVEL=..] [SEED=..] tools/play.sh mission
set -euo pipefail
cd "$(dirname "$0")/.."
export PLAY="${1:-campaign}" SMOKE=play
export XDG_DATA_HOME="${TMPDIR:-/tmp}/seconddraft-play-$(id -u)-$(basename "$PWD")-$PLAY-${WAY:-0}-${LEVEL:-journeyman}-${SEED:-3}"
[ "${2:-}" = --fresh ] && rm -rf "$XDG_DATA_HOME"
export SD_SAVES="$XDG_DATA_HOME/saves"
mkdir -p "$SD_SAVES"
exec timeout "${SMOKE_TIMEOUT:-300}" godot --headless --path game --audio-driver Dummy --resolution 1600x900 -- --smoke
