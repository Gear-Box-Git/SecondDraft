#!/bin/sh
# Plays every sound and cue in headless Godot, records what comes out of the Master bus, and checks it.
set -e
here=$(cd "$(dirname "$0")/.." && pwd)
p=${1:-$(mktemp -d)}; mkdir -p "$p"; p=$(cd "$p" && pwd)
mkdir -p "$p/audio" "$p/assets"
cp "$here"/../game/audio/*.gd "$p/audio/"
rm -rf "$p/assets/audio"; cp -r "$here/../game/assets/audio" "$p/assets/audio"
cp "$here/test/test_audio.gd" "$p/"
cat > "$p/project.godot" <<P
config_version=5
[application]
config/name="audio test"
run/main_scene="res://t.tscn"
[autoload]
Sfx="*res://audio/sfx.gd"
Music="*res://audio/music.gd"
P
cat > "$p/t.tscn" <<P
[gd_scene load_steps=2 format=3]
[ext_resource type="Script" path="res://test_audio.gd" id="1"]
[node name="T" type="Node3D"]
script = ExtResource("1")
P
godot --headless --path "$p" --import >"$p/import.log" 2>&1 || { cat "$p/import.log"; exit 1; }
OUT="$p/out.f32" timeout 300 godot --headless ${VERBOSE:+--verbose} --path "$p" 2>&1 | tee "$p/run.log"
# Godot sometimes counts a sound that was still ending when it quit; that is not ours to fail on.
! grep -vE "at exit" "$p/run.log" | grep -qE "SCRIPT ERROR|^ERROR|WARNING|FAIL" && grep -q "ALL GOOD" "$p/run.log"
