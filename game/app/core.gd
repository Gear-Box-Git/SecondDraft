extends Node
## The rules engine, spoken to in Dictionaries. Nothing else touches SdCore.
## Every call returns its value, or null after setting `error` to a plain sentence the player can read.

var sd: SdCore
var error := ""
## The whole catalogue as read from data/catalog.json.
var catalog := {}
var hulls := {}
var inside := {}
var outside := {}
var deck_height := 2.0
var version := {}
var _book := {}


func _ready() -> void:
	sd = SdCore.new()
	catalog = ints(_read(sd.catalog()))
	version = ints(_read(sd.version()))
	deck_height = catalog["deck_height"]
	for h in catalog["hulls"]: hulls[h["id"]] = h
	for p in catalog["inside"]: inside[p["id"]] = p
	for p in catalog["outside"]: outside[p["id"]] = p


func part(id: String) -> Dictionary:
	return inside.get(id, outside.get(id, {}))


func hull(id: String) -> Dictionary:
	return hulls.get(id, {})


# ---- designs ----

func new_design(name: String, hull_id: String) -> Dictionary:
	var order := {"movement": "hold_range", "target": "nearest", "fire": "fire_all"}
	return {"name": name, "hull": hull_id, "inside": [], "outside": [], "main": null,
		"power_order": ["computer", "weapons", "shields", "engines", "repair", "sensors"],
		"orders": {"far": order.duplicate(), "middle": order.duplicate(), "near": order.duplicate(), "condition": null}}


## A drawing out of the library, whole and in shape, without parts this version does not have. {} when it cannot be used.
func design_today(design: Variant) -> Dictionary:
	return _or(ints(_read(sd.design_today(JSON.stringify(design)))), {}) if design is Dictionary else {}


## {stats, problems, fed, main, buildable}
func check(design: Dictionary) -> Dictionary:
	return _or(ints(_read(sd.check(JSON.stringify(design)))), {})


## Why it does not fit, or "" if it does.
func cannot_place(design: Dictionary, placed: Dictionary, skip := -1) -> String:
	return _reason(sd.cannot_place(JSON.stringify(design), JSON.stringify(placed), skip))


func cannot_mount(design: Dictionary, mount: String, part_id: String) -> String:
	return _reason(sd.cannot_mount(JSON.stringify(design), mount, part_id))


## Vector2i(x, z) -> "" or the reason, for every square of one deck.
func places(design: Dictionary, part_id: String, deck: int, rot: bool, skip := -1) -> Dictionary:
	var out := {}
	for a in _or(_read(sd.places(JSON.stringify(design), part_id, deck, rot, skip)), []):
		out[Vector2i(int(a[0]), int(a[1]))] = "" if a[2] == null else a[2]
	return out


func autofill(design: Dictionary, style: String, unlocked := []) -> Variant:
	return ints(_read(sd.autofill(JSON.stringify(design), style, JSON.stringify(unlocked))))


## {inside, outside, why} for the next most useful part, or null.
func suggest(design: Dictionary) -> Variant:
	return ints(_read(sd.suggest(JSON.stringify(design))))


## [{id, name, blurb, for}]
func styles() -> Array:
	return _or(_read(sd.styles()), [])


## [{id, about, good_at, weak_at, unlock, design}]
func stock_designs() -> Array:
	return _or(ints(_read(sd.stock_designs())), [])


func ship_name(taken: Array) -> String:
	return _or(_read(sd.ship_name(JSON.stringify(taken), randi())), "Lark")


func draft(hull_id: String, style: String, unlocked: Array, draw_seed: int) -> Variant:
	return ints(_read(sd.draft(hull_id, style, JSON.stringify(unlocked), draw_seed)))


## A ship meant to beat the designs in `seen`: {design, why}. Null when it cannot (see `error`).
func counter(seen: Array, hull_id: String, unlocked: Array, draw_seed: int) -> Variant:
	return ints(_read(sd.counter(JSON.stringify(seen), hull_id, JSON.stringify(unlocked), draw_seed)))


## One of your own designs, improved by the Foreman: {design, why}. Put the best first.
func foreman(seen: Array, unlocked: Array, draw_seed: int) -> Variant:
	return ints(_read(sd.foreman(JSON.stringify(seen), JSON.stringify(unlocked), draw_seed)))


# ---- share codes: kind is "design", "fleet" or "setup" ----

func to_code(kind: String, data: Variant) -> Variant:
	return _read(sd.to_code(kind, JSON.stringify(data)))


func from_code(kind: String, code: String) -> Variant:
	return ints(_read(sd.from_code(kind, code)))


## "design", "fleet", "setup", or "" when it is not one of ours (see `error`).
func code_kind(code: String) -> String:
	return _or(_read(sd.code_kind(code)), "")


# ---- battles ----

## A kept battle, whole and in shape. {} when it cannot be read.
func setup_today(setup: Dictionary) -> Dictionary:
	return _or(ints(_read(sd.setup_today(JSON.stringify(setup)))), {})


## "" when this battle can be watched, or the plain reason it cannot: a battle belongs to the rules it was fought under.
func cannot_watch(setup: Dictionary) -> String:
	var r: int = setup.get("rules", 0)
	if r < version["rules"]:
		return "This battle was fought under older rules. Today it would play out differently, so it is not shown. You can still change the fleets and fight it again."
	return "" if r == version["rules"] else "This battle was fought in a newer version of the game. Update the game to watch it."


## Runs a battle without holding up the picture: `var b: SdBattle = await Core.run_battle(setup)`. Null means see `error`.
func run_battle(setup: Dictionary) -> SdBattle:
	var ticket := sd.start_battle(JSON.stringify(setup))
	while true:
		var r := sd.poll_battle(ticket)
		if r["done"]:
			error = r.get("error", "")
			return r.get("battle")
		await get_tree().process_frame
	return null


func info(battle: SdBattle) -> Dictionary:
	return _or(ints(_read(battle.info())), {})


# ---- challenges ----

## [{id, name, who, who_name, text, hint, env, ambush, base, limits, rules: [words], goals: [[medal, words]], ships: [{name, design}], enemy_scrap, ..}]
func challenges() -> Array:
	return _or(ints(_read(sd.challenges())), [])


## What keeps this fleet of designs from being sent, one plain sentence each. Empty: it may go.
func challenge_refuse(id: String, fleet: Array) -> Array:
	var v: Variant = _read(sd.challenge_refuse(id, JSON.stringify(fleet)))
	return v if v is Array else [error]


## The battle to run. {} when it cannot be sent (see `error`).
func challenge_setup(id: String, fleet: Array) -> Dictionary:
	return _or(ints(_read(sd.challenge_setup(id, JSON.stringify(fleet)))), {})


## {medal, won, scrap, secs, lost, hull, lines: [[medal, words, met]]}
func challenge_judge(id: String, battle: SdBattle) -> Dictionary:
	return _or(ints(_read(sd.challenge_judge(id, battle))), {})


# ---- the war map ----

func war_new(spec: Dictionary, war_seed: int, difficulty: String, veterans := []) -> bool:
	return _ok(sd.war_new(JSON.stringify(spec), war_seed, difficulty, JSON.stringify(veterans)))


## A MapSpec from {size, density, faction, seed, wealth}, all optional.
func conquest_map(setup := {}) -> Dictionary:
	return _or(ints(_read(sd.conquest_map(JSON.stringify(setup)))), {})


func mission_map(id: String) -> Dictionary:
	return _or(ints(_read(sd.mission_map(id))), {})


## `save` is the text war_save gave. Never parse it: Godot would round the big numbers in it.
func war_load(save: String) -> bool:
	return _ok(sd.war_load(save))


## True once something broke half way through a change to the war. Nothing more can be done with it but loading a save.
func war_spoilt() -> bool:
	return sd.war_spoilt()


func war_close() -> void:
	sd.war_close()


## "" on failure.
func war_save() -> String:
	return _or(_read(sd.war_save()), "")


func war_step(dt: float) -> bool:
	return _ok(sd.war_step(dt))


## "" when the order was taken, or the plain reason it was not.
func war_command(side: int, command: Dictionary) -> String:
	return "" if _ok(sd.war_command(side, JSON.stringify(command))) else error


## For each task, "" when the squad could take it now, or the plain reason it could not. Changes nothing.
func war_may(side: int, squad: int, tasks: Array) -> Array:
	return _or(_read(sd.war_may(side, squad, JSON.stringify(tasks))), []).map(func(r: Variant) -> String: return r if r else "")


func war_view(side := 0) -> Dictionary:
	return _or(ints(_read(sd.war_view(side))), {})


## The view without the drawings, for refreshing often.
func war_view_light(side := 0) -> Dictionary:
	return _or(ints(_read(sd.war_view_light(side))), {})


## What the game would do next in the player's place: a `Step` of `core/src/war/advice.rs`, or {}.
func war_advice() -> Dictionary:
	var s: Variant = _or(ints(_read(sd.war_advice())), null)
	return s if s is Dictionary else {}


## What building `design` at a base would take, or refitting `ship`. {} when it cannot be asked (see `error`).
func war_quote(side: int, base: int, design: Dictionary, ship := -1) -> Dictionary:
	return _or(ints(_read(sd.war_quote(side, base, JSON.stringify(design), ship))), {})


func war_pending() -> Variant:
	return ints(_read(sd.war_pending()))


func war_resolve(battle_id: int, battle: SdBattle) -> bool:
	return _ok(sd.war_resolve(battle_id, battle))


# ---- the campaign ----
# campaign_start() makes the mission the war in play; run it with the war_ calls; when its status is won or lost,
# campaign_finish() takes it over and gives the report. Save both texts: campaign_save() and war_save().

func campaign_new(campaign_seed: int, difficulty: String) -> bool:
	return _ok(sd.campaign_new(campaign_seed, difficulty))


## `save` is the text campaign_save gave. Never parse it.
func campaign_load(save: String) -> bool:
	return _ok(sd.campaign_load(save))


func campaign_save() -> String:
	return _or(_read(sd.campaign_save()), "")


## {book, next, count, missions, briefing, done, unlocked, veterans, flags, tries, ending, difficulty}
func campaign_view() -> Dictionary:
	return _or(ints(_read(sd.campaign_view())), {})


## {cast, acts, endings, losses}. Read once; it never changes.
func book() -> Dictionary:
	if _book.is_empty():
		_book = _or(ints(_read(sd.campaign_book())), {})
	return _book


func campaign_start() -> bool:
	return _ok(sd.campaign_start())


## The Debrief: {mission, won, why, lines, objectives, unlocked, unlocked_names, veterans, tally, ending}. {} when it cannot (see `error`).
func campaign_finish() -> Dictionary:
	return _or(ints(_read(sd.campaign_finish())), {})


# ---- helpers ----

func _read(s: String) -> Variant:
	var r: Variant = JSON.parse_string(s)
	if not r is Dictionary or not r.get("ok", false):
		error = r.get("error", "The rules engine did not answer.") if r is Dictionary else "The rules engine did not answer."
		return null
	error = ""
	return r["v"]


func _ok(s: String) -> bool:
	_read(s)
	return error == ""


func _or(v: Variant, other: Variant) -> Variant:
	return other if v == null else v


func _reason(s: String) -> String:
	var v: Variant = _read(s)
	return error if error != "" else ("" if v == null else v)


## JSON has only floats; whole numbers come back as ints so they can index arrays, and go out again without ".0".
func ints(v: Variant) -> Variant:
	match typeof(v):
		TYPE_FLOAT:
			return int(v) if v == floorf(v) and absf(v) < 9.0e15 else v
		TYPE_ARRAY:
			for i in v.size(): v[i] = ints(v[i])
		TYPE_DICTIONARY:
			for k in v: v[k] = ints(v[k])
	return v
