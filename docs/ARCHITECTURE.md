# How the project is built

Godot 4.7.2 (GDScript, Forward+) draws and listens. A Rust rules engine decides. They meet in one thin bridge.

| Path | What | Owner area |
|---|---|---|
| `data/catalog.json` | hulls, parts, every number | rules |
| `data/missions/*.json`, `data/challenges.json`, `data/text/*.json` | content | content |
| `core/` | `sd_core`: rules, no Godot, no I/O | rules |
| `core/src/battle` | battle simulation, events, explanations | battle |
| `core/src/drafting/`, `codes.rs`, `data/designs/` | auto-fill, enemy designs, share codes | drafting |
| `core/src/war` | map, supplies, bases, fog, strategic AI, missions | war |
| `tools/sdsim` | command line: mass battles, balance tables, AI-vs-AI wars | rules |
| `ext/` | `sd_ext`: Godot class `SdCore` and `SdBattle`; JSON in, JSON or packed arrays out | bridge |
| `game/` | the Godot project | game |
| `art/` | Blender (bpy) and numpy scripts; output `.glb`/`.png` goes in `game/assets/` and is committed | art |
| `audio/` | Python synthesis scripts; output `.ogg`/`.wav` goes in `game/assets/audio/` and is committed | audio |

## Rules that keep it repeatable
- `core` has no clocks, threads, globals, hash-map iteration or `std` trigonometry (use `math`). Randomness only from `rng::Rng` seeded by the setup.
- A battle is a pure function `Setup -> Record`. The screen never simulates; it reads the record at any time `t`. Rewind is reading an earlier `t`.
- What a battle looks like at `t` comes from `SdBattle` too (`set_look`, then `poses`, `streaks`, `puffs`, `craft`..): pure functions of `t`, as MultiMesh rows. `BattleWorld` (`game/world/battle`) shows them for any screen.
- The first battle result is saved by the war state **before** the screen shows it.
- The enemy uses `War::view(side)` and `War::command(side, ..)` exactly like the player.

## Core API
```
battle::run(&Setup) -> Record                     // <= 150 ms for 6 v 6 in release
battle::explain(&Record, event_id) -> Vec<String> // cause chain, oldest first
battle::follow(&Record, &Advice, unlocked) -> Option<Design>  // the drawing with that advice taken; None when it is about flying
drafting::autofill(&Design, Style) -> Design      // keeps what is placed, fills the rest sensibly
drafting::draft(hull, Style, unlocked:&[String], seed) -> Design   // always buildable
drafting::Style { Balanced, Gunline, Lancer, Missileer, Brawler, Bulwark, Skirmisher, Carrier, Bomber, Hauler }
drafting::autofill_with(&Design, Style, unlocked), suggest(&Design) -> Option<Suggestion{inside|outside, why}>
drafting::draft_for(Faction, hull, Style, unlocked, seed)         // as draft, with that side's ship names
drafting::counter(seen:&[Design], hull, unlocked, seed) -> Drafted{design, why}  // enemies built to beat what they have seen
drafting::counter_tried(.., tries) -> Drafted                    // tries its ideas in practice battles; slow, off the main thread
drafting::foreman(best_seen:&[Design], unlocked, seed) -> Drafted  // your own design, improved; best first
drafting::mend(&Design, code, unlocked) -> Option<Mend{design, what}>  // one change that answers one fault (Advice.code), and the words for it
drafting::Style::suits(HullClass) -> &[Style]              // the styles worth offering for a hull
drafting::stock_designs() -> &[StockDesign{id, about, good_at, weak_at, unlock, design}]   // data/designs/*.json
drafting::names::{ship_name, squad_name, new_ship_name, new_squad_name}(Faction, ..)
codes::{design,fleet,setup}_to_code / _from_code   // "SD1-" + kind + base64url(deflate(json)) + checksum; hostile input gives Err(plain text)
codes::{to_code, from_code}(kind, text)            // for the bridge; kind = design | fleet | setup; JSON text in or out
war::War::new(&MapSpec, seed, Difficulty) -> War   // serde-able: a save is the War
War::step(&mut self, dt)                           // fixed 0.25 s inner ticks; stops when a battle is pending
MapSpec::at_level(Difficulty) -> MapSpec           // a mission as this setting plays it; numbers in core/src/war/level.rs
War::command(&mut self, side, Command) -> Result<(), String>       // Err is a plain sentence for the player
War::view(&self, side) -> View                     // only what that side may know
war::advice::next(&View) -> Option<Step>           // "What to do next": reads the player's own view, gives no orders. by_the_book.rs plays every mission by it
War::pending(&self) -> Option<PendingBattle{ id, setup, squads, base }>
War::resolve(&mut self, battle_id, &Record)        // applies results, makes wrecks, grants traits
```

## Bridge (`SdCore`, a RefCounted)
All cold data is JSON text. Every call returns `{"ok":true,"v":..}` or `{"ok":false,"error":"plain sentence"}` unless noted.
`catalog()`, `check(design)`, `cannot_place(design, placed, skip)`, `cannot_mount(design, mount, part)`, `autofill(design, style)`,
`draft(hull, style, unlocked, seed)`, `to_code(kind, json)`, `from_code(kind, text)`,
`run_battle(setup) -> SdBattle` (call from a thread), `war_new/war_load/war_save/war_step/war_command/war_view/war_pending/war_resolve`, `war_advice()` (a Step, or null),
`version()`.
`SdBattle`: `info()` JSON of the record without frames and shots, `ships_at(t) -> PackedFloat32Array` (interpolated, stride documented in `ext`),
`fighters_at(t)`, `shots_between(t0,t1)`/`shots_alive(t) -> PackedFloat32Array`, `room_state(ship,t) -> PackedFloat32Array` (rooms then mounts, 0..1), `breaches(ship,t)`.

`SdCore` also has `design_today(json)` and `setup_today(json)` (a drawing or a kept battle from disk, whole and in shape),
`war_spoilt()`, `war_close()`, `settle_file(path)` (asks the system to put a file on the disk now) and, for tests, `war_trip()`.
If `war_step`, `war_command` or `war_resolve` panics, the war is **spoilt**: it can no longer be seen, changed or saved, only
replaced by loading. The map screen then says so and offers the last save. All other calls leave everything as it was.

## Rules version, saves and replays
`battle::RULES_VERSION` counts the changes that make a battle play out differently, in the rules or in `data/catalog.json`.
- **Raise it with every such change.** The test `golden_hashes` compares test battles with `core/src/battle/golden.txt`, which has
  one line for each version. If the battles changed and the version did not, it fails and prints the line to add. Old lines are never edited.
- After raising it, run `cargo test --release -p sd_core keep_saves_of_this_version -- --ignored` once and commit the two files it
  writes to `core/old_saves/`. Another test opens the saves of **every** version so far and plays on.
- **Wars and campaigns outlive a change of rules.** A save is state. `War::from_save` and `Campaign::from_save` (`core/src/war/save.rs`)
  accept every older version, give the save today's version, and from then on battles use today's rules. So: new fields need
  `#[serde(default)]`; ids of hulls, parts, traits and missions are not taken away. (A part that has gone is left out of its ship;
  a ship whose hull has gone would end the war.)
- **Replays do not.** A battle belongs to its rules. Codes and kept battles from older rules are refused in plain words, by the
  engine too (`start_battle`), but the fleets in a kept battle can still be used.
- **Newer than this game:** always refused politely, never overwritten.

## Files on disk (`game/app/saves.gd`)
One header line (format, checksum, time, rules, game version, words for lists), then the body. A write goes to `.tmp`, is put on the disk,
read back and checked, then renamed over the old file. `.1`, `.2`, `.3` are older copies, at least 0, 5 and 60 minutes apart; a damaged file never becomes one.
- `Saves.read` falls back to the copies when the newest is missing, torn, or refused by its reader, and always tells the player which copy was opened.
  `list` and `exists` count the copies. `Saves.error` is a sentence for the player. Nothing empty is ever written.
- `peek` reads like `read` but tells nobody and changes nothing.
- There is one campaign in use (`campaign`) and one mission in play (`war_campaign`). Before another takes their place, `WarGame._put_aside` keeps both
  in `campaign_aside_<hash>`; `campaign_swap` brings them back; `campaign_found` and `campaign_rescue` take a lost campaign out of a mission's save.
- There is one conquest in play (`war_conquest`). `WarSheets.open_save` is the one door for every save: it saves the war in hand, asks, and
  `WarGame.load_from` keeps what would be written over in `conquest_aside_<hash>`. An aside opens like any save, and is removed once it is in use again.
- `ProfileCheck.tidy` puts the profile in shape before any screen sees it. What cannot be used moves to `set_aside` in the same file.
- A finished mission's save is deleted only once the campaign is on the disk (`WarGame.owed`, `campaign_settle`).
- Driven by developer arguments (`--smoke`, `--shot`, `--do`, `--script-file`) the game uses a new temporary folder and removes it afterwards, or the
  folder in `SD_SAVES`. If it can have neither it stops with code 2. It never opens the player's saves.

## Axes
Rules and Godot share axes: +x bow, +y up, +z starboard, 1 unit = 1 deck square. Models are exported so that this holds in Godot with no fix-up,
except heights on a ship, which are drawn at 0.72 of the rules' (`Models.drawn`; see "Where things on a ship are drawn" in `docs/VIEW.md`).

## Look
Hull shells use one shader with a breach mask (up to 12 holes per ship) and a cutaway mask, so real rooms from the real design show through.
Faction is a material swap on the same mesh. Rooms are instanced from the part models.
Fonts: Barlow (OFL). Colours: panel `#080a0f` at 88%, text `#f4eee4`, Halyard `#cfe4ff`, Ember `#ff8a2e`, computer `#58f0c0`, warning = Ember orange plus an icon.

## Commands
`cargo test --release` · `cargo run --release -p sdsim -- help` · `tools/build_ext.sh [linux|windows]` · `godot --path game`

Speed: `godot --path game -- --bench` (or the exported program, with the same words after `--`) plays the fixed battle of Settings, "Measure speed", and prints average, slowest 1%, processor and graphics time and draw calls; `--size 1920x1080`, `--set video/quality=low` and `--stay` may follow. The last result is also in `speed.txt` beside the saves. The self-test group is `SMOKE=picture`.
Rust: the version in `rust-toolchain.toml`, fetched by rustup itself. After raising it, run `tools/licences.sh`.
Release: `tools/version.sh` (the version, its copies and its notes), `tools/licences.sh` (after changing Godot, Rust or a crate), `tools/export.sh`, `tools/package.sh`, then a tag; see the README.

Balance: `sdsim balance <table>` measures hulls, styles, weapon families, part sizes, computers, orders, places, ambushes, raids and answers at equal scrap with margins; `sdsim balance report` prints all of them for `docs/BALANCE.md`. `sdsim balance tune --hull lark` looks for yard habits (`data/yard.json`, one JSON line each) that make a hull's styles even; `sdsim balance motion` measures how computers fly; `sdsim balance swap --from booster_m --to sensor_m` puts one part in place of another and compares. `sdsim reports --n 40` prints battle reports to read; `sdsim advice [--finished]` takes every piece of advice and counts what it was worth. `sdsim turns` counts how often each kind of turning point happens and is told, `sdsim turns place` compares a computer deep inside with one at the plating. To try a number without changing the catalogue, put a changed copy in a file and set `SD_NUMBERS=<file>`. `sdsim war missions --campaign --n 12` plays whole campaigns; `sdsim war conquest --flip` exchanges the two starting places, `--idle` leaves side 0 to nobody; `sdsim war levels --n 12` puts one player through every mission at every setting and counts wins, losses and waits for supplies.

Battle tuning: `sdsim duel anvil kestrel 7 clear --events` prints one fight; `sdsim mass random 300` (or `mirror`, `families`, `computers`, `orders`, `sizes`, `places`, `raids`, `speed`) prints balance tables.
Saves under attack: `SMOKE=saves tools/smoke.sh`, more rounds with `HARM=300`; `HARM=12000 cargo test --release -p sd_core hostile` for the rules; `SD_FULL=<folder on a tiny disk>` also tries a full disk.
A long evening (about eight minutes; not part of the usual run): `SMOKE=long SMOKE_TIMEOUT=900 tools/smoke.sh`, `ROUNDS=60`.
Screenshots without a screen: `xvfb-run -s "-screen 0 1600x900x24" godot --path game ...` (software Vulkan, slow but true).
