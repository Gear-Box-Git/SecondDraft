# Sound

All sound is made by the scripts here: no recordings, no samples, nothing from outside. The game's autoloads are
`game/audio/sfx.gd` (`Sfx`) and `game/audio/music.gd` (`Music`). Nobody has judged these by ear yet, only by measurement
and pictures; a listening pass is worth doing before release.

```
python audio/sfx.py [id ...]       render effects (needs numpy, scipy, pillow, ffmpeg)
python audio/music.py [cue ...]    render music (about ten minutes for all)
python audio/build.py              rewrite game/audio/sound_table.gd and this file
python audio/check.py sheets|seams|alike|bands|loud|size
audio/test/run.sh                  play everything in headless Godot and check it
```
`README.md` is written by `build.py`; edit `README.head.md` instead.

## Setting up
In `project.godot`, `[autoload]`: `Sfx="*res://audio/sfx.gd"` and `Music="*res://audio/music.gd"`. The buses Master, Music, Effects,
Interface and Ambience are made in code. No other setup.

## Sfx
| Call | What it does |
|---|---|
| `Sfx.play(id, pos=null, gain=0.0, detail="") -> int` | play once. `pos`: null for flat, a `Vector3`, or a `Node3D` to follow. `detail` goes into the caption: "port side" |
| `Sfx.loop(id, pos=null, gain=0.0) -> int` | start a looping sound; keep the handle |
| `Sfx.tune(h, gain, pitch)`, `move(h, pos)`, `stop(h, fade=0.15)`, `is_on(h)` | work a handle |
| `Sfx.beam("s"/"m"/"l", pos, seconds)` | rise, burn and fall in one call |
| `Sfx.ambience("clear".."wreckfield"/"yard"/"")` | fade to a place |
| `Sfx.time_scale = x` | battle playback speed; 0 pauses world sounds, below 0 plays the backwards takes and the rewind loop |
| `Sfx.world_scale = x` | how far world sounds carry; reaches are in deck squares |
| `Sfx.stop_world()` | call when leaving a battle or the map |
| `Sfx.set_volume(bus, 0..1)`, `get_volume(bus)`, `muffle(on)`, `set_stage(node)`, `has(id)`, `length(id)` | settings and helpers; `set_stage` only if the battle has its own SubViewport |
| signal `captioned(text)` | plain words such as `[shield fails, port side]`. The same words are not repeated within 2 s. Sent even when the sound is dropped for lack of voices |

World sounds need a current `Camera3D`; without one they play flat.

## Music
| Call | What it does |
|---|---|
| `Music.play(cue, then="", fade_beats=4)` | change on the next beat. Cues that end go on to `then` (defaults below; "-" for silence) |
| `Music.intensity(0..1)` | bring layers in and out |
| `Music.colour(halyard, ember)` | 0..1 each, battle only |
| `Music.stop(fade)`, `duck(db, seconds)`, `muffle(on)`, `warm(cue)`, `current()` | helpers |
| signals `changed(cue)`, `finished(cue)` | |

Every cue uses one phrase in two drafts: the first falls short (D A G, E); the second changes one thing (D A C, D).
The rewind plays it backwards, defeat keeps only the first draft, and the Foreman never revises a note.
Layers of a cue share one length, tempo and key, so any mix of them fits.

## Levels in play
Files are mastered to the figures below. In the game, world sounds sit 8 dB under their files (`WORLD_SEAT` in `sfx.gd`) and battle music 6 dB
under its file (`SEAT` in `music.gd`), so blows stand out. Music gives way a little to loud effects by itself, and a limiter on Master holds the
total at -1 dBFS. Measured off Master in the test: a fight at a likely pace comes to about -17 LUFS, with blasts near -13.

`rail_*_charge` runs before the shot; start it that long ahead if the shot is known (the battle record knows). Everything else starts on the event.
