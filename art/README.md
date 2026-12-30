# Art
Everything here is made by script: Blender as a Python module (geometry helpers, ray casting), numpy for textures, and a small `.glb` writer.
Nothing is traced from the concept pictures and nothing comes from outside.

    art/build.sh                          # all of it, about 10 minutes
    art/build.sh hulls destroyer_lark     # one model
    art/preview.sh --import               # after a rebuild
    mkdir -p /tmp/art; python3 art/sheets.py hulls > /tmp/art/s.json && art/preview.sh /tmp/art/s.json     # contact sheets, written to /tmp/art

Sheets: `hulls`, `hull <id> [distance]`, `fit <hull id> <distance>`, `breach`, `parts`, `rooms [wrecks too]`, `rocks`, `bases`, `hero`.
`art/preview` is a small Godot project whose `assets` and `shaders` are links into `game/`, so `res://` paths match the game's.

## Axes
+x bow, +y up, +z starboard, 1 unit = 1 deck square, as in the rules. Nothing needs turning in Godot.
Hulls are the exception in height: `hulls.py` is written in the rules' units and draws every height at `RISE` (0.72), so decks are 1.44 apart in the model.
Bells, mount rings and nacelles are moved but keep their shape. The game does the same with `Models.drawn`; see "Where things on a ship are drawn" in `docs/VIEW.md`.

| Models (`game/assets/models/`) | Origin | Nodes |
|---|---|---|
| `hulls/<hull id>.glb`, `hulls/<hull id>_low.glb` | the hull origin in `docs/DESIGN.md` | `shell` > `engine_1..n`, `mount_<mount id>` |
| `parts/<part id>.glb`, top and bottom kinds (guns, rails, beams, pd, sensors, armour) | the mount; **+y outward**, barrels along +x | `base` > `turret` (turn about y) > `elev` (turn about z, + is up) > `barrel_n` (slide along -x to recoil) > `muzzle_n`. Sensors M and L turn at `base` > `spin` |
| `parts/<part id>.glb`, side kinds (racks, torpedoes, boosters, emitters) | the mount; **+z outward**, +x still to the bow | racks: `base` > `muzzle_1..n`; boosters: `engine_n`; emitters: `centre` |
| `rooms/<part id>.glb` | middle of the footprint at floor height; `w` along x, `d` along z | `room` |
| `deck/` `floor_a` `floor_b` `floor_grate` | middle of the square, top at y = 0 | `deck` |
| `deck/` `wall_low_a` `wall_low_b` (lamp) `wall_tall` | middle of the deck edge; runs along x, stands outboard (z 0 to 0.12) | `deck` |
| `deck/doorway`, `deck/lift_shaft` (2 high) | edge; square | `deck` |
| `craft/` `fighter` `missile` `torpedo` `bomb` `mine` `scout_drone` | middle, flying along +x | `body` > `engine_n` |
| `bases/` `depot` `slip` `yard` `foundry`, each with `_low` | middle of the platform, its top at y = 0 | `base` > `rock`, `platform`, `tower`, `tanks`, `turret_n` (> `gun_n` > the gun's own nodes), `gantry`, `crane` (slides along x), `stacks` (foundry), and the empties `dock` (where a ship's origin goes) and `capture` |
| `rocks/asteroid_1..8`, `_low`, `rocks/ice_1..4` | middle, about 1 unit in radius | `rock`, `ice` |
| `debris/plate_1..8`, `debris/hulk_1..4` | middle | `plate`, `hulk` |

- `engine_n`: middle of the nozzle's exit; the exhaust goes along -x; the node's **scale is the nozzle's radius**.
- `muzzle_n`: fires along its own **+x** (racks: that points out of the ship's side).
- Bottom and port mounts: turn a part half a turn about x (or mirror it). Sensors and armour on a side: turn +y to the side.

## Materials (`game/assets/models/materials/`)
`hull_halyard`, `hull_ember`, `room`, `rock`, `rock_ember`, `ice`. Models come in with Halyard paint; swap `hull_halyard` for `hull_ember` for the other side.
On bases swap only surfaces that use `hull_*`; the rock has its own material (`rock_ember` for Ember ground).

**hull.gdshader**, per copy (`set_instance_shader_parameter`): `power`, `thrust` (nozzles), `wear`, `scorch`, `fade` (dither), `mark` (rgb glow, a amount).
Per material (duplicate it for a ship with holes): `ember`, `accent`, `hole_count`, `holes[12]` (ship-local centre, radius), `hole_heat[12]` (1 fresh, 0 cold),
`cut_normal` with `cut_offset` (removes everything with `dot(p, cut_normal) > cut_offset`), `cut_edge`, `relief`.
**room.gdshader**, per copy: `lamplight` (1 plain; the battle uses 1.3 so rooms read through a hole), `power`, `wreck`, `heat` (embers), `level` (shells left, cells lit), `fade`, `mark`.
**rock.gdshader**: `rock_scale` (texture size), `shade` per copy.
**space_sky.gdshader** with ready looks in `game/shaders/skies/sky_*.tres`: `front` `clear` `dust` `rocks` `ice` `giant` `wrecks`. `dust_turn` turns the dust round the
vertical; `planet_size` 0 removes the planet. The sky does not move, so `PROCESS_MODE_QUALITY` is right. **dust_card.gdshader**: soft banks of dust on quads, for depth.

## How a model is described
Each vertex colour holds: R material class (`(n + 0.5) / 32`, list in `lib/geo.py` and `classes.gdshaderinc`), G worn edge, B ambient light, A a random tone per plate.
UVs are in ship units. The shaders make their own tangents, so tangents are not imported.
`lib/geo.py` solids; `lib/plates.py` plating, vents, windows, bells, towers; `lib/glb.py` writer and import settings.
Hulls are hand-drawn lofts; `fit()` pushes them out wherever a deck corner from `data/catalog.json` would poke through, and the build stops if one still does.
It also stops if a hull leaves the `body` box the rules steer it by.
It also stops above 40,000 triangles for a full hull and 13,000 for a `_low` one.

## The twelve hulls, and what each is known by
All twelve in both liveries: `docs/evidence/hulls.jpg`.

| Class | Hull | Read it by | Triangles, full |
|---|---|---|---|
| Corvette | Wren | two engine pods, chisel nose | 16,674 |
| | Dart | needle with tail planes | 19,554 |
| Bomber | Anvil | flat hammerhead, bombs below | 25,482 |
| | Kestrel | swept wings, hooked nose | 23,452 |
| Destroyer | Lark | box, hard step, long narrow prow | 28,658 |
| | Shrike | open beak | 33,060 |
| Cruiser | Bastion | castle at the stern, ram | 38,580 |
| | Halberd | tall axe blade | 32,952 |
| Carrier | Rookery | full-length flight deck, island to one side | 37,484 |
| | Gantry | two arms with cranes between | 39,312 |
| Hauler | Mule | goods train on a bare spine | 31,480 |
| | Drover | plough and hump | 22,666 |

## Before and after the redraw
| Before | After |
|---|---|
| Hulls were short, round and much alike | Longer and lower, narrow armoured prow, stepped upper works with a bridge, side plates in layers over a dark trench. Decks and mounts did not move |
| Up to 54,874 triangles (Rookery) | At most 40,000, checked by the build. Detail sits on the edges and steps, less on flat plating |
| Halyard went orange under the dust's light | Cold white with blue marks and dark recesses. Direct warm light is taken down in `light()`; nearby fires still colour it |
| Holes showed plain walls | Torn bright lip, soot, frames and stringers inside, rooms lit |
| Depot stood on a rock lip that hid it | Rock pulled in under the platform; lit storeys, plating, painted ground |
| Dust smeared when zoomed, blocky noise | Gradient noise, and a sky lookup without a pole |
| Asteroids even grey | Tan and dark patches, cracks |
| Even so, taller and shorter than the concept: decks drawn 2.0 apart, half the length a thin prow | Decks drawn 1.44 apart, the tall part about two thirds of the length, fuller prows, lower bridges and masts |
