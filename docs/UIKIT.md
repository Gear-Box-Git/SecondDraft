# Building a screen
See everything on one page: `tools/shot.sh kit /tmp/kit.png`. The code is `game/ui/ui.gd`; keep looks there, never in a screen.

## Adding a screen
Make `game/screens/<name>/<name>.gd`. Nothing to register: `App.go("<name>", {"any": "arguments"})` finds it.
```gdscript
extends Screen                                  # app/screen.gd: a full-size Control

func open() -> void:                            # build here; `args` is set, may use await
	add_child(Space.make({"sky": "clear"}))        # sky, key light, warm rim light (world/space.gd)
	add_child(my_camera)                        # 3D nodes can hang straight off the screen
	var top := UI.info("The Lark", "Hull 41%, shields down")
	top.position = Vector2(UI.MARGIN, 36)
	add_child(top)
func close() -> void: pass                      # save here; also called when the window closes
func on_back() -> bool: return false            # true = you used Escape / B yourself
func can_leave() -> bool: return true           # may await UI.confirm
func first_focus() -> Control: return some_button   # where a gamepad lands
func hints() -> Array: return [["go_back", "Back"], ["pause", "Pause"]]   # bottom strip; App.refresh_hints() after changes
func music() -> String: return "battle"
```
`App.go(name, args, replace := false)`, `App.back()`, `App.home()`, `App.has_screen(name)`, `App.quit()`, `App.rumble(weak, strong, secs)`.
Put parts of a big screen in more small files in the same folder.

## Rules engine: `Core` (app/core.gd)
Dictionaries in, Dictionaries out, whole numbers are ints. Null, `""` or `{}` on failure, and `Core.error` is a plain sentence to show.
`Core.part(id)`, `Core.hull(id)`, `Core.check(design)`, `places`, `cannot_place`, `cannot_mount`, `autofill`, `draft`, `to_code`, `from_code`,
`await Core.run_battle(setup) -> SdBattle`, `Core.info(battle)`, `war_new/load/save/step/command/view/pending/resolve`.
Numbers above 2^53 (seeds) arrive as `"u64:.."` text: pass them back untouched. `war_save()` is text: write it with `Saves.write`, never parse it.
`SdBattle` per frame: `ships_at(t)`, `fighters_at(t)`, `shots_alive(t)`, `shots_between(t0, t1)`, `room_state(ship, t)`, `breaches(ship, t)`: packed floats,
strides `SdBattle.SHIP/FIGHTER/SHOT/BREACH`, layout at the top of `ext/src/battle.rs`. Also `shot_path(i)`, `explain(event_id)`, `seconds()`.

## Panels and words
| Call | Gives |
|---|---|
| `UI.info(title, body, accent, filled)` | the concept's slab with heading and line; `get_meta("title")`, `get_meta("body")` are its labels |
| `UI.slab(accent, filled)` | an empty slab; accents `UI.HALYARD`, `EMBER`, `COMPUTER`, `YELLOW` |
| `UI.label(text, kind, colour)` | kinds `Huge Big Title Head Body Small Num`; on a filled slab pass `UI.PANEL` as colour |
| `UI.wrapped(text, kind, colour, width)` | the same, wrapping |
| `UI.vbox(gap) hbox(gap) flow(gap) spacer() scroll(control, min_height)` | layout; scrolls follow gamepad focus |
| `UI.bar_row(text, colour, width)` / `Bar.make(colour, width)` | outlined bar; set `.value` (0..1) and `.next` (what it would become, -1 = none) |
| `UI.icon(name, px, colour)` | `better worse same warn stop ok close plus left right up down undo redo lock star grip play pause dot hint` |
| `Callout.make(title, body, accent, filled)` | slab with a leader line: set `.spot` (Vector2 or Callable) and `.aim` (Callable giving a screen position), `.dashed` |

## Things to press
`UI.button(text, callable, kind, tip)`; kinds `Tab TabEmber TabComputer Chip ChipEmber Go GoEmber GoComputer Row`. One `Go` per screen.
`UI.card(control, callable, kind, tip)` a button holding anything · `UI.tabs([[id, text, tip]], current, callable(id), kind)` and `UI.select_tab(row, id)` ·
`UI.stepper([[id, words]], current, callable(id), width)` · `UI.toggle(on, callable)` · `UI.slider(value, lo, hi, step, callable, format)` · `UI.line_edit(text)`.
`UI.tip(control, text, title)` explains anything, on hover and when a gamepad rests there.

## Talking to the player
`UI.toast(text, "info"|"good"|"bad", action, callable)` · `await UI.confirm(title, text, yes, no, danger) -> bool` · `await UI.ask_text(title, start) -> String` ·
`Hints.once(id, title, text, beside_control)` first-time notes · `var s := UI.sheet(title, sub, accent, width)`, fill `s.body`, `s.show_up(first_focus)`.
Say what happened and what to do. British spelling, no jargon. Errors come from `Core.error`, already in plain words.

## Input
Actions are in `Settings.ACTIONS` (remappable, keyboard and gamepad). Read with `event.is_action_pressed("rotate")` or `Input.get_axis`.
`Settings.pad` is true while a gamepad is in use; `Settings.device_changed` tells when it flips. `Glyph.make("rotate")` draws the right key or button.
Every control must be reachable by gamepad focus. Use `_unhandled_input` so typing in a box never triggers actions.

## Settings a screen must respect
`Settings.get_v("access/reduced_flashing")`, `"access/reduced_motion"` (`UI.still()`), `"access/screen_shake"` (0..1), `"play/captions"`, `"access/marks"`.
Good and bad are `UI.GOOD` / `UI.BAD` (they follow the palette setting) and always come with an icon or a word. Text scale runs 80% to 160%: use containers, not fixed heights.

## Sound
`UI.sound("name")` plays a flat interface sound through `Sfx`; ids are in `audio/README.md`. In the world use `Sfx.play(id, position)` directly.
A screen names its music with `music()` ("" leaves it as it is) and its background with `place()` (`yard`, `dust`, ..). Volumes, mono and captions are handled by the shell.
The kit already sounds hover, click, open, close and toasts.

## Ships and space
`Space.make({..})` (sky, key and rim light; keys at the top of `world/space.gd`, `dust_tint` colours the dust) and `Models` (`world/models.gd`):
`Models.ship(design, ember, low)` a whole ship; `Models.hull(id)`, `Models.part(id)`; `Models.seat(part, face)` how a part sits on a mount;
`Models.plumes(ship, thrust, ember)` engine exhausts; `Models.tell(node, "thrust"|"power"|"wreck"|"fade"|"mark".., value)` the shaders' per-copy values;
`Models.many(mesh, transforms)` lots of one mesh. Models and shader values are listed in `art/README.md`.

## Fleets, and trips to the drawing board
`FleetDesk.make([mine, theirs], {rules, editable, ember, place, base, heads, library})` in `screens/fleet/desk.gd` is the whole fleet picker: heads, 3D line-up, sheets, and `desk.foot` for your own controls. Listen to `changed`, keep `fleet.data()` somewhere that outlives the screen, and call `desk.come_back(args)` in `open()`.
- `Fleet` (fleet_ships.gd): up to six ships; `make`, `data`, `cost`, `add`, `redrawn`, `Fleet.battle(a, b, how)` gives a battle setup.
- `DraftRules.make({scrap, ships, classes, without, needs, computers, basics, one_design})`: `fleet(f)` and `ship(design)` answer with sentences; empty means allowed.
- `FleetDraw.one / fleet / beat`: the yard draws a ship, a fleet, or an answer to a fleet.
- `Fights.begin(args)` opens a battle with the battle screen's arguments and files the replay; `Fights.watch(setup, title)` shows one.
- `App.back({"result": x})` adds to the arguments the earlier screen gets back.
- Designer arguments: `into` (a dictionary that receives `design`, `id`, `touched`), `rules` (`DraftRules.data()` plus `left`), `library: false`, `until` (ticks in ms), `done: {text, back: true}`.

## Large text
Ask `UI.big_text()` (above 125%) and show less at once. `tests/modes.gd` checks that nothing leaves the picture at 80% and 160%, at 1600x900 and 1280x800, and that a gamepad reaches every button.

## Rules, battles, wars, campaign
Everything goes through `Core` (`app/core.gd`; each call is described there). Failures return null, {} or false with a plain sentence in `Core.error`.
Battles: `await Core.run_battle(setup)` works on its own thread and gives an `SdBattle` (or null); it has packed arrays per frame, laid out as described at the top of `ext/src/battle.rs`.
Keep the texts from `war_save()` and `campaign_save()` as text: parsing them in Godot rounds the seeds.

## Saving
`Saves.write(name, data)`, `Saves.read(name)`, `Saves.list(prefix)`: whole files, checksum, three older copies, automatic recovery with a message.
`Saves.profile` + `Saves.touch()` for things kept for ever. Design library: `design_list put_design design_entry add_version delete_design`. `Saves.unlocked(part_or_hull)`.

## Pictures and scripted input
`tools/shot.sh <screen> <out.png> [--args json] [--size 1280x800] [--text 1.4] [--set key=value] [--do "push Outside; press rotate; wait 0.5; shot /tmp/a.png"]`
All steps are listed at the top of `game/app/dev.gd`. Nothing is saved to disk while scripted. `tools/smoke.sh` opens every screen and builds a ship.

`Sheet.foot` is a row under the scrolling part of a sheet. Put the buttons that finish the job there, so they are always in the picture.

## Marks, keys in sentences, notes
`SideMark.make(ember, px)`, `SideMark.beside(label, ember)` and `SideMark.paint(canvas, centre, px, ember, colour)` show whose a thing is by shape, while the setting is on.
`UI.keyed("Press {map_order} for orders.")` draws the action's key or gamepad button in the sentence; `UI.note` does this by itself. Never write "Press A".
`Hints.once` keeps quiet for Master and Foreman unless the note is in `Hints.FEW`. A note is solid, and `clear` gives what it must keep off; list a panel several times to make it matter more.

`UI.toasts_from(y)` moves toasts below whatever stands at the top of a page; it is reset when the page changes. `UI.clear_toasts()` before anybody else takes the table.
`Fights.look_back(args)` shows a finished battle again and hands back its result without judging it.
`SideMark.shape(centre, px, ember)` gives the outline alone. With `UI.still()` nothing glides, dips or shakes; `BattleWorld.soft_light` is for every lamp that flares.
In scripts `tap <button text>` clicks with a real pointer and fails if something lies on top; `push` presses the button directly. `tools/flashes.sh` films two scenes and counts flashes (`KEEP=<folder>` keeps the pictures).
