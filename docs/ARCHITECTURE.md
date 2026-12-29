# How the project is built

Godot 4.7.2 (GDScript, Forward+) draws and listens. A Rust rules engine decides. They meet in one thin bridge.

| Path | What | Owner area |
|---|---|---|
| `data/catalog.json` | hulls, parts, every number | rules |
| `data/missions/*.json`, `data/challenges.json`, `data/text/*.json` | content | content |
| `core/` | `sd_core`: rules, no Godot, no I/O | rules |
| `core/src/battle` | battle simulation, events, explanations | battle |
| `core/src/drafting.rs`, `codes.rs` | auto-fill, enemy designs, share codes | drafting |
| `core/src/war` | map, supplies, bases, fog, strategic AI, missions | war |
| `tools/sdsim` | command line: mass battles, balance tables, AI-vs-AI wars | rules |
| `ext/` | `sd_ext`: Godot class `SdCore` and `SdBattle`; JSON in, JSON or packed arrays out | bridge |
| `game/` | the Godot project | game |
| `art/` | Blender (bpy) and numpy scripts; output `.glb`/`.png` goes in `game/assets/` and is committed | art |
| `audio/` | Python synthesis scripts; output `.ogg`/`.wav` goes in `game/assets/audio/` and is committed | audio |

## Rules that keep it repeatable
- `core` has no clocks, threads, globals, hash-map iteration or `std` trigonometry (use `math`). Randomness only from `rng::Rng` seeded by the setup.
- A battle is a pure function `Setup -> Record`. The screen never simulates; it reads the record at any time `t`. Rewind is reading an earlier `t`.
- The first battle result is saved by the war state **before** the screen shows it.
- The enemy uses `War::view(side)` and `War::command(side, ..)` exactly like the player.

## Core API
```
battle::run(&Setup) -> Record                     // <= 150 ms for 6 v 6 in release
battle::explain(&Record, event_id) -> Vec<String> // cause chain, oldest first
drafting::autofill(&Design, Style) -> Design      // keeps what is placed, fills the rest sensibly
drafting::draft(hull, Style, unlocked:&[String], seed) -> Design   // always buildable
drafting::Style { Balanced, Gunline, Lancer, Missileer, Brawler, Bulwark, Skirmisher, Carrier, Bomber, Hauler }
drafting::counter(seen:&[Design], hull, unlocked, seed) -> Design  // enemies built to beat what they have seen
codes::{design,fleet,setup}_to_code / _from_code   // "SD1-" + base64url(deflate(json)) + checksum; hostile input gives Err(plain text)
war::War::new(&MapSpec, seed, Difficulty) -> War   // serde-able: a save is the War
War::step(&mut self, dt)                           // fixed 0.25 s inner ticks; stops when a battle is pending
War::command(&mut self, side, Command) -> Result<(), String>       // Err is a plain sentence for the player
War::view(&self, side) -> View                     // only what that side may know
War::pending(&self) -> Option<PendingBattle{ id, setup, squads, base }>
War::resolve(&mut self, battle_id, &Record)        // applies results, makes wrecks, grants traits
```

## Bridge (`SdCore`, a RefCounted)
All cold data is JSON text. Every call returns `{"ok":true,"v":..}` or `{"ok":false,"error":"plain sentence"}` unless noted.
`catalog()`, `check(design)`, `cannot_place(design, placed, skip)`, `cannot_mount(design, mount, part)`, `autofill(design, style)`,
`draft(hull, style, unlocked, seed)`, `to_code(kind, json)`, `from_code(kind, text)`,
`run_battle(setup) -> SdBattle` (call from a thread), `war_new/war_load/war_save/war_step/war_command/war_view/war_pending/war_resolve`,
`version()`.
`SdBattle`: `info()` JSON of the record without frames and shots, `ships_at(t) -> PackedFloat32Array` (interpolated, stride documented in `ext`),
`fighters_at(t)`, `shots_between(t0,t1)`/`shots_alive(t) -> PackedFloat32Array`, `room_state(ship,t) -> PackedFloat32Array` (rooms then mounts, 0..1), `breaches(ship,t)`.

## Axes
Rules and Godot share axes: +x bow, +y up, +z starboard, 1 unit = 1 deck square. Models are exported so that this holds in Godot with no fix-up.

## Look
Hull shells use one shader with a breach mask (up to 12 holes per ship) and a cutaway mask, so real rooms from the real design show through.
Faction is a material swap on the same mesh. Rooms are instanced from the part models.
Fonts: Barlow (OFL). Colours: panel `#080a0f` at 88%, text `#f4eee4`, Halyard `#cfe4ff`, Ember `#ff8a2e`, computer `#58f0c0`, warning = Ember orange plus an icon.

## Commands
`cargo test --release` · `cargo run --release -p sdsim -- help` · `tools/build_ext.sh [linux|windows]` · `godot --path game`
Screenshots without a screen: `xvfb-run -s "-screen 0 1600x900x24" godot --path game ...` (software Vulkan, slow but true).
