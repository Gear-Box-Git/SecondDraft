#!/bin/sh
# art/preview.sh shots.json : render contact sheets through Godot (software Vulkan is fine)
here=$(cd "$(dirname "$0")" && pwd)
[ "$1" = "--import" ] && { godot --headless --path "$here/preview" --import 2>&1 | grep -iE "error|fail" | head -20; exit; }
timeout ${T:-110} xvfb-run -a -s "-screen 0 1600x900x24" godot --path "$here/preview" --rendering-method forward_plus --resolution 1600x900 -- "$@" 2>&1 | grep -vE "^$|Vulkan|Godot Engine|lavapipe|at: (get|_create)|godot-cpu-note|backtrace|^ *\[|at: " | head -${LINES_MAX:-12}
