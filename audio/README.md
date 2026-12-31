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

## Music

Loudness is LUFS over the whole cue with every layer up (colour layers left out). Peaks are true peaks with everything up.

| Cue | Use | Length | Tempo | Loop | Loudness | Peak | Layers (alone, LUFS) |
|---|---|---|---|---|---|---|---|
| `battle` | battles | 154 s | 112 | yes | -18.0 | -1.8 | `battle_1` -24.0, `battle_2` -23.3, `battle_3` -21.4, `battle_ember` -23.8, `battle_halyard` -22.7 |
| `credits` | after an ending's own music, then `menu` | 167 s | 84 | no | -18.0 | -2.6 | `credits` -18.0 |
| `defeat` | battle or mission lost, then `rewind` | 38 s | 60 | no | -18.0 | -2.9 | `defeat` -18.0 |
| `ending_forge` | ending: keep building (strong, open) | 98 s | 84 | no | -18.0 | -5.0 | `ending_forge` -18.0 |
| `ending_mend` | ending: the belt is made whole (settled, major) | 100 s | 72 | no | -18.0 | -4.4 | `ending_mend` -18.0 |
| `foreman` | battles against the Foreman | 140 s | 96 | yes | -18.0 | -2.7 | `foreman_1` -23.5, `foreman_2` -23.4, `foreman_3` -21.6 |
| `map` | the belt; calm, under way, tense | 154 s | 75 | yes | -18.0 | -2.3 | `map_calm` -21.7, `map_pulse` -25.8, `map_tense` -21.9 |
| `menu` | title screen | 160 s | 72 | yes | -18.0 | -3.9 | `menu_bed` -22.6, `menu_tune` -19.0 |
| `rewind` | aftermath, report and rewinding | 96 s | 60 | yes | -18.0 | -2.0 | `rewind` -18.0 |
| `victory` | battle or mission won, then `rewind` | 40 s | 84 | no | -18.0 | -5.3 | `victory` -18.0 |
| `yard` | yard and designer | 160 s | 84 | yes | -18.0 | -2.6 | `yard_bed` -22.4, `yard_tune` -21.9, `yard_work` -22.6 |

## Effects

Loudness is the loudest 400 ms in LUFS (loops and places: the whole loop). Ticks shorter than that read low; their peak is the guide.
Takes: how many versions; one is picked at random, never the same twice running. R = also has a backwards take.

### Interface

| Id | Use | Length | Takes | Loudness | Peak | At once | Caption |
|---|---|---|---|---|---|---|---|
| `back` | cancel, close, go back | 1.1 s | 1 | -32.0 | -14.5 | 2 |  |
| `battle_start` | two squads meet: shutters slam, the frame booms | 4.5 s | 1 | -13.0 | -2.0 | 1 | [battle stations] |
| `capture_done` | a base changes hands | 2.7 s | 1 | -19.0 | -9.3 | 1 | [base captured] |
| `capture_tick` | once a second while a hauler holds a base | 1.2 s | 2 | -31.0 | -12.8 | 1 |  |
| `click` | any ordinary button | 0.1 s | 3 | -37.1 | -12.9 | 3 |  |
| `confirm` | accept, save, place an order for a ship | 1.2 s | 1 | -27.0 | -11.8 | 2 |  |
| `crane_loop` | yard crane carrying a part; raise the pitch a little with speed | 4.0 s loop | 1 | -34.1 | -21.3 | 1 |  |
| `error` | that cannot be done; always with a sentence on screen | 1.2 s | 1 | -27.0 | -14.0 | 1 |  |
| `hover` | pointer or focus moves onto a control | 0.1 s | 3 | -47.1 | -21.1 | 2 |  |
| `launch` | send the fleet out: clamps, doors, engines take the load | 4.9 s | 1 | -17.0 | -9.2 | 1 | [docking clamps release, engines rise] |
| `medal` | a medal is stamped | 3.0 s | 1 | -20.0 | -8.6 | 1 | [medal struck] |
| `mount_bolt` | bolt a part on outside: driver runs down, then bites | 1.8 s | 2 | -23.5 | -8.5 | 2 |  |
| `notice` | a line of news on the map or in the yard | 1.5 s | 1 | -28.0 | -17.7 | 1 |  |
| `objective` | an objective is done | 2.0 s | 1 | -23.0 | -10.8 | 1 | [objective done] |
| `order` | an order is given to a squad | 1.2 s | 2 | -31.0 | -14.0 | 2 |  |
| `part_pick` | pick a part up from the shelf or the ship | 1.3 s | 3 | -29.1 | -12.4 | 2 |  |
| `part_remove` | take a part out | 1.4 s | 3 | -26.1 | -8.7 | 2 |  |
| `part_seat_l` | large (3x3) part drops into its squares: metal seat, then the latch | 1.6 s | 3 | -20.0 | -2.6 | 3 |  |
| `part_seat_m` | medium (2x2, 2x3) part drops into its squares: metal seat, then the latch | 1.4 s | 3 | -22.5 | -5.0 | 3 |  |
| `part_seat_s` | small (1x1) part drops into its squares: metal seat, then the latch | 1.2 s | 3 | -25.0 | -9.6 | 3 |  |
| `rewind_loop` | under the battle while it runs backwards | 2.0 s loop | 1 | -31.1 | -17.3 | 1 |  |
| `ship_built` | a ship leaves the slip | 2.1 s | 1 | -21.0 | -5.3 | 1 | [ship ready] |
| `tab` | switch tab or page | 0.9 s | 2 | -33.0 | -14.0 | 2 |  |
| `undo` | undo or redo one step | 1.1 s | 2 | -31.0 | -13.2 | 2 |  |

### Speakers (the words are on screen; this only says who)

| Id | Use | Length | Takes | Loudness | Peak | At once | Caption |
|---|---|---|---|---|---|---|---|
| `comm_computer` | a ship's computer: relay ticks and one steady tone | 0.5 s | 3 | -30.9 | -20.2 | 1 |  |
| `comm_ember` | Ember speaker: low, rough, clipped | 0.5 s | 3 | -31.0 | -14.4 | 1 |  |
| `comm_foreman` | the Foreman: one low, unhurried tone over a bad line | 0.6 s | 3 | -31.0 | -18.7 | 1 |  |
| `comm_halyard` | Halyard speaker: clean, level, a fifth apart | 0.5 s | 3 | -30.9 | -17.9 | 1 |  |
| `comm_hauler` | hauler crews and neutral folk: small tinny set | 0.4 s | 3 | -30.9 | -17.6 | 1 |  |
| `comm_yard` | your yard crew: warm intercom, a knock first | 0.4 s | 3 | -30.9 | -18.4 | 1 |  |

### Weapons

| Id | Use | Length | Takes | Loudness | Peak | At once | Caption |
|---|---|---|---|---|---|---|---|
| `base_gun` | a base's fixed gun: the biggest gun in the belt | 2.2 s | 2 R | -13.3 | -1.5 | 3 |  |
| `beam_l_fall` | large beam lance shuts off | 1.5 s | 1 | -20.1 | -4.3 | 4 |  |
| `beam_l_loop` | large beam lance burning | 2.0 s loop | 1 | -18.1 | -6.4 | 4 |  |
| `beam_l_rise` | large beam lance lights: play as the beam starts, then the loop | 0.6 s | 1 | -19.0 | -3.6 | 4 |  |
| `beam_m_fall` | medium beam lance shuts off | 1.4 s | 1 | -23.6 | -9.0 | 4 |  |
| `beam_m_loop` | medium beam lance burning | 2.0 s loop | 1 | -21.5 | -10.2 | 4 |  |
| `beam_m_rise` | medium beam lance lights: play as the beam starts, then the loop | 0.5 s | 1 | -22.5 | -10.5 | 4 |  |
| `beam_s_fall` | small beam lance shuts off | 1.2 s | 1 | -27.0 | -11.5 | 4 |  |
| `beam_s_loop` | small beam lance burning | 2.0 s loop | 1 | -25.0 | -14.3 | 4 |  |
| `beam_s_rise` | small beam lance lights: play as the beam starts, then the loop | 0.4 s | 1 | -26.0 | -13.9 | 4 |  |
| `bomb_release` | a bomb drops off its rack: shackles, slide, hollow bay | 1.8 s | 3 R | -21.0 | -6.2 | 4 |  |
| `fighter_gun` | a fighter's light gun: three quick taps | 0.9 s | 4 | -28.0 | -8.7 | 4 |  |
| `flak` | medium point defence: two thuds and a shell bursting into fragments | 1.5 s | 3 R | -20.0 | -6.4 | 4 |  |
| `gun_l` | large gun fires | 1.8 s | 3 R | -14.0 | -1.1 | 4 |  |
| `gun_m` | medium gun fires | 1.5 s | 4 R | -17.5 | -2.7 | 5 |  |
| `gun_s` | small gun fires | 1.2 s | 4 R | -21.0 | -4.5 | 5 |  |
| `missile_l` | large missile leaves its rack: clamp, then burn | 1.6 s | 3 R | -17.1 | -3.8 | 5 |  |
| `missile_m` | medium missile leaves its rack: clamp, then burn | 1.4 s | 3 R | -19.6 | -5.4 | 5 |  |
| `missile_s` | small missile leaves its rack: clamp, then burn | 1.3 s | 3 R | -22.1 | -8.2 | 5 |  |
| `pd_burst` | small point defence: one burst of quick rounds | 1.3 s | 4 R | -24.0 | -9.7 | 4 |  |
| `rail_l` | large rail gun fires: the crack and the rails ringing | 1.9 s | 3 R | -13.0 | -1.4 | 3 |  |
| `rail_l_charge` | large rail gun charging: start it 0.90 s before the shot | 0.9 s | 1 | -23.0 | -11.6 | 3 |  |
| `rail_m` | medium rail gun fires: the crack and the rails ringing | 1.4 s | 3 R | -16.0 | -1.2 | 3 |  |
| `rail_m_charge` | medium rail gun charging: start it 0.55 s before the shot | 0.6 s | 1 | -26.0 | -12.5 | 3 |  |
| `torpedo` | torpedo leaves its tube: a hollow shove, then a slow heavy motor | 2.9 s | 2 R | -17.0 | -2.6 | 3 |  |

### Impacts

| Id | Use | Length | Takes | Loudness | Peak | At once | Caption |
|---|---|---|---|---|---|---|---|
| `breach` | a shot gets inside: the wall tears and the air goes | 2.7 s | 3 R | -14.5 | -1.7 | 3 | [hull torn open, *where*] |
| `hit_armour` | a shot stops on armour plate: hard, bright, short | 1.2 s | 4 R | -19.0 | -1.3 | 5 |  |
| `hit_bomb` | a bomb goes off against a ship or base | 2.5 s | 2 R | -13.1 | -1.3 | 3 |  |
| `hit_hull` | a shot bites the hull: deep, with metal folding | 1.4 s | 4 R | -17.6 | -1.6 | 5 |  |
| `hit_missile` | a missile or torpedo bursts on a ship | 1.4 s | 3 R | -16.1 | -1.4 | 4 |  |
| `hit_rock` | a shot or a ship meets rock or ice | 1.2 s | 3 | -22.1 | -3.4 | 3 |  |
| `hit_shield` | a shot stops on a shield: a dull bow of force and static crawling off | 1.2 s | 4 R | -21.0 | -2.2 | 5 |  |
| `intercept` | a missile is shot down short of its target | 1.1 s | 3 | -23.1 | -6.7 | 3 |  |
| `miss` | a shot goes past | 1.4 s | 4 | -28.0 | -12.2 | 3 |  |

### Failures and repairs

| Id | Use | Length | Takes | Loudness | Peak | At once | Caption |
|---|---|---|---|---|---|---|---|
| `ammo_explosion_l` | large ammo store goes up: blast, then rounds cooking off | 4.2 s | 2 R | -12.2 | -1.3 | 2 | [ammo store explodes, *where*] |
| `ammo_explosion_m` | medium ammo store goes up: blast, then rounds cooking off | 3.2 s | 2 R | -12.6 | -1.3 | 2 | [ammo store explodes, *where*] |
| `ammo_explosion_s` | small ammo store goes up: blast, then rounds cooking off | 2.4 s | 2 R | -14.1 | -1.4 | 2 | [ammo store explodes, *where*] |
| `backup_on` | the backup computer takes over: two relays, a smaller steady tone | 2.5 s | 1 R | -21.0 | -8.7 | 2 | [backup computer takes over] |
| `base_gun_lost` | a base gun is destroyed | 2.5 s | 1 R | -14.1 | -3.0 | 2 | [base gun destroyed] |
| `base_walls_down` | a base's walls give way | 6.6 s | 1 R | -12.4 | -1.4 | 1 | [base walls collapse] |
| `breakup_l` | a large ship breaks up: frame groans, tears, goes | 6.6 s | 1 R | -11.8 | -1.1 | 2 | [ship breaks up] |
| `breakup_m` | a medium ship breaks up: frame groans, tears, goes | 5.1 s | 1 R | -12.7 | -1.2 | 2 | [ship breaks up] |
| `breakup_s` | a small ship breaks up: frame groans, tears, goes | 3.1 s | 2 R | -14.0 | -1.6 | 2 | [ship breaks up] |
| `computer_lost` | the main computer dies: relays stutter, tone falls, silence | 2.8 s | 1 R | -18.0 | -4.2 | 2 | [main computer lost] |
| `drifting` | nothing is flying the ship: engines run down and the frame settles | 4.3 s | 1 R | -20.1 | -8.5 | 2 | [ship is drifting] |
| `fighter_lost` | a fighter is shot down | 1.1 s | 2 | -25.1 | -7.0 | 3 |  |
| `fighters_out` | a hangar lets its fighters go | 2.1 s | 2 R | -22.0 | -8.8 | 2 | [fighters away] |
| `fire_loop` | a room is burning; one loop per ship is enough | 6.0 s loop | 1 | -28.0 | -12.8 | 4 | [fire aboard] |
| `fire_out` | a fire is put out | 1.3 s | 1 | -27.2 | -11.3 | 2 | [fire out] |
| `mount_lost` | an outside part is torn off | 1.9 s | 2 R | -17.5 | -4.5 | 3 | [outside part torn off, *where*] |
| `plate_gone` | an armour plate is knocked away | 1.4 s | 2 R | -20.0 | -3.9 | 3 | [armour plate gone, *where*] |
| `power_back` | power is restored: contactor in, hum climbs | 2.7 s | 1 R | -21.0 | -5.6 | 2 | [power restored] |
| `power_short` | not enough power: contactor drops, hum sags, fans run down | 2.8 s | 1 R | -19.1 | -5.1 | 2 | [power sags, lights dim] |
| `room_lost` | a room is destroyed | 1.8 s | 3 R | -17.0 | -3.2 | 3 | [room wrecked, *where*] |
| `room_repaired` | a room is mended | 1.5 s | 1 | -28.0 | -12.3 | 2 |  |
| `shield_down` | a shield side fails: breaker, then the field runs down | 1.7 s | 1 R | -17.0 | -3.3 | 2 | [shield fails, *where*] |
| `shield_up` | a shield side comes back | 2.4 s | 1 R | -22.0 | -11.3 | 2 | [shield restored, *where*] |
| `weapon_back` | a weapon is working again | 1.6 s | 1 | -26.0 | -14.5 | 2 | [weapon back in action, *where*] |
| `weapon_silent` | a weapon stops: dry click, click, servo sinks | 1.9 s | 1 R | -23.0 | -9.2 | 3 | [weapon falls silent, *where*] |
| `withdraw` | a side breaks off and leaves | 3.3 s | 1 | -20.0 | -8.2 | 1 | [squad withdraws] |

### Engines

| Id | Use | Length | Takes | Loudness | Peak | At once | Caption |
|---|---|---|---|---|---|---|---|
| `booster_loop` | booster burning: harder and rougher than an engine | 4.0 s loop | 1 | -24.1 | -9.0 | 4 |  |
| `engine_l_loop` | cruiser and carrier engine hum; pitch 0.8 to 1.15 with thrust | 4.0 s loop | 1 | -26.0 | -12.3 | 6 |  |
| `engine_m_loop` | destroyer and hauler engine hum; pitch 0.8 to 1.15 with thrust | 4.0 s loop | 1 | -28.1 | -13.3 | 6 |  |
| `engine_s_loop` | corvette and bomber engine hum; pitch 0.8 to 1.15 with thrust | 4.0 s loop | 1 | -30.1 | -15.4 | 6 |  |

### Map

| Id | Use | Length | Takes | Loudness | Peak | At once | Caption |
|---|---|---|---|---|---|---|---|
| `contact` | an enemy squad is seen: two strokes of the hull horn | 2.4 s | 1 | -20.0 | -11.8 | 1 | [contact alarm] |
| `drone_launch` | a scout drone is sent | 2.1 s | 1 | -25.1 | -12.3 | 2 |  |
| `hauler_load` | stock or salvage goes aboard a hauler | 2.4 s | 2 | -24.1 | -6.2 | 2 |  |
| `mine` | a squad runs onto a mine | 1.9 s | 2 | -14.1 | -1.5 | 2 | [mine goes off] |
| `mine_laid` | a mine is laid | 1.6 s | 1 | -28.0 | -11.8 | 2 |  |

### Places

| Id | Use | Length | Takes | Loudness | Peak | At once | Caption |
|---|---|---|---|---|---|---|---|
| `amb_clear` | clear space: quiet air, a rare tick of cooling metal | 28.0 s loop | 1 | -36.1 | -24.0 | 1 |  |
| `amb_dust` | burning dust: hot grit running along the hull | 28.0 s loop | 1 | -32.1 | -17.5 | 1 |  |
| `amb_giant` | gas giant's edge: slow deep wind and a pull underfoot | 28.0 s loop | 1 | -32.1 | -16.0 | 1 |  |
| `amb_ice` | ice ring: thin ringing and long cold creaks | 28.0 s loop | 1 | -35.1 | -21.1 | 1 |  |
| `amb_rocks` | dense rocks: slow heavy knocks, near and far | 28.0 s loop | 1 | -34.1 | -17.5 | 1 |  |
| `amb_wreckfield` | wreckfield: loose metal turning over, a frame creaking | 28.0 s loop | 1 | -34.0 | -19.9 | 1 |  |
| `amb_yard` | the yard: a big quiet hall with work going on far away | 28.0 s loop | 1 | -36.1 | -22.1 | 1 |  |

106 effect ids in 239 files, 11 cues in 22 files, 43.1 MB in all.
