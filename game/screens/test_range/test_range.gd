extends Screen
## Shoot at things that do not mind. Choose a ship, a target, how close to fight and where; the test is run at once and played
## behind the panels, with what every weapon did. args: `design`, `design_id` (both optional); `board`: true when the drawing board is where "back" leads.

const TARGETS := [["hulk", "Still hulk", "A bare hull that cannot move or shoot."],
	["dummy", "Shielded dummy", "Shields and armour, but no guns and no engines."],
	["mover", "Moving target", "It dodges and never shoots back."],
	["fleet", "Small fleet", "A destroyer and two corvettes, and they mean it."]]
const RANGES := [["own", "As ordered"], ["close_in", "Close in"], ["hold_range", "Hold at range"], ["keep_away", "Keep away"]]
const BANDS := ["Near", "Middle", "Far"]

var design := {}
var design_id := ""
var target := "mover"
var distance := "own"
var env := "clear"
var luck := 1
var battle: SdBattle
var info := {}
var world: BattleWorld
var director: Director
var t := 0.0
var _ships := [] # [key, design]
var _targets := []
var _left: PanelContainer
var _right: PanelContainer
var _about: Label
var _sum: VBoxContainer
var _table: VBoxContainer
var _run := 0
var _watch: Button


func place() -> String:
	return "dust"


func music() -> String:
	return "yard"


func hints() -> Array:
	return [[_dice_action(), "New dice"], ["go_back", "Back"]]


## On a gamepad the directions change what stands under the focus, so the dice have a button of their own.
func _dice_action() -> String:
	return "order" if Settings.pad else "next_moment"


func open() -> void:
	if args.has("state"):
		for k: String in args["state"]:
			set(k, args["state"][k])
	# Back from the drawing board: the ship as it was left there.
	var changed: Dictionary = args.get("into", {})
	args.erase("into")
	if changed.get("touched", false):
		args["design"] = changed["design"]
		args["design_id"] = changed["id"]
		args["board"] = false
	if args.get("design") is Dictionary:
		design = args["design"]
		design_id = args.get("design_id", "")
		_ships.append(["mine", design])
	for e in Saves.design_list():
		if e["id"] != design_id or not args.has("design"):
			_ships.append([e["id"], e["design"]])
	for s in Core.stock_designs():
		_ships.append(["stock:" + s["id"], s["design"]])
		_targets.append(["stock:" + s["id"], s["design"]["name"] + ", " + Core.hull(s["design"]["hull"])["class"]])
	if design.is_empty():
		design = _stock("lark_standard")
		if not Saves.design_list().is_empty():
			design = Saves.design_list()[0]["design"]
			design_id = Saves.design_list()[0]["id"] # or "Change ship" would leave a second copy in the library
	_make_left()
	_make_right()
	await test()


func close() -> void:
	args["state"] = {"target": target, "distance": distance, "env": env, "luck": luck}
	args["design"] = design
	args["design_id"] = design_id


func first_focus() -> Control:
	return App.first_focus_in(_left) if _left else null


func _row(v: Control, words: String, c: Control) -> void:
	var b := UI.vbox(0)
	b.add_child(UI.label(words, "Small", UI.DIM))
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_child(c)
	v.add_child(b)


func _make_left() -> void:
	_left = UI.slab(UI.HALYARD)
	_left.position = Vector2(UI.MARGIN, 36)
	_left.custom_minimum_size.x = 340
	add_child(_left)
	var v := UI.vbox(10)
	_left.add_child(v)
	v.add_child(UI.label("Test range", "Big"))
	var who := []
	var now: Variant = null
	for s in _ships:
		who.append([s[0], s[1]["name"]])
		if now == null and s[1] == design: now = s[0]
	_row(v, "Your ship", UI.stepper(who, now, func(k: String) -> void:
		for s in _ships:
			if s[0] == k:
				design = s[1]
				design_id = "" if k == "mine" or k.begins_with("stock:") else k
		test(), 314))
	var at := []
	for a in TARGETS: at.append([a[0], a[1]])
	_row(v, "Target", UI.stepper(at + _targets, target, func(k: String) -> void:
		target = k
		test(), 314))
	_about = UI.wrapped("", "Small", UI.DIM, 314)
	v.add_child(_about)
	_row(v, "Range", UI.stepper(RANGES, distance, func(k: String) -> void:
		distance = k
		test(), 314))
	var places := []
	for k: String in BattleWords.ENVS: places.append([k, BattleWords.ENVS[k]])
	_row(v, "Place", UI.stepper(places, env, func(k: String) -> void:
		env = k
		test(), 314))
	v.add_child(UI.spacer(2))
	_watch = UI.button("Watch it properly", watch, "Go", "The full battle screen, with rewind and causes.")
	v.add_child(_watch)
	var row := UI.flow(10)
	row.add_child(UI.button("New dice", again, "Tab", "The same test with different luck."))
	row.add_child(UI.button("Change ship", _change, "Tab"))
	v.add_child(row)


func _make_right() -> void:
	_right = UI.slab(UI.COMPUTER)
	add_child(_right)
	var v := UI.vbox(8)
	_right.add_child(v)
	_sum = UI.vbox(2)
	v.add_child(_sum)
	_table = UI.vbox(8)
	v.add_child(UI.scroll(_table))
	resized.connect(_fit)
	_fit()


func _fit() -> void:
	var w := 470.0 * (0.6 + 0.4 * UI.text_scale())
	_right.size = Vector2(w, size.y - 36 - 60)
	_right.position = Vector2(size.x - UI.MARGIN - w, 36)
	if director:
		director.margins = Vector4(_left.get_rect().end.x, 0, w + UI.MARGIN, 0)


# ---- the test ----

## A stock hull with only the parts of these kinds left aboard.
static func bare(d: Dictionary, inside: Array, outside: Array, name: String) -> Dictionary:
	var out := d.duplicate(true)
	out["name"] = name
	out["main"] = null
	out["inside"] = d["inside"].filter(func(p: Dictionary) -> bool: return Core.part(p["part"])["kind"] in inside)
	out["outside"] = d["outside"].filter(func(p: Dictionary) -> bool: return Core.part(p["part"])["kind"] in outside)
	return out


static func _stock(id: String) -> Dictionary:
	for s in Core.stock_designs():
		if s["id"] == id:
			return s["design"]
	return Core.stock_designs()[0]["design"]


## The other side for a kind of target: [[name, design], ..].
static func targets_for(kind: String) -> Array:
	match kind:
		"hulk": return [["Still hulk", bare(_stock("lark_standard"), ["computer", "generator"], [], "Still hulk")]]
		"dummy": return [["Shielded dummy", bare(_stock("lark_wall"), ["computer", "generator", "shield_core", "battery"], ["emitter", "armour"], "Shielded dummy")]]
		"mover":
			# A ship with no guns at all runs for home at once. This one keeps a gun and orders never to use it.
			var d := bare(_stock("lark_standard"), ["computer", "generator", "shield_core", "engine", "fuel", "battery", "ammo"], ["emitter", "booster", "gun"], "Moving target")
			for band in ["far", "middle", "near"]:
				d["orders"][band] = {"movement": "hold_range", "target": "nearest", "fire": "hold_fire"}
			d["orders"]["condition"] = null
			return [["Moving target", d]]
		"fleet": return [["Hard Bargain", _stock("shrike_hunter")], ["Clinker", _stock("wren_cutter")], ["Soot", _stock("wren_picket")]]
	var stock := _stock(kind.trim_prefix("stock:"))
	return [[stock["name"], stock]]


static func make_setup(mine: Dictionary, kind: String, how: String, where: String, dice: int) -> Dictionary:
	var d := mine.duplicate(true)
	if how != "own":
		for band in ["far", "middle", "near"]:
			d["orders"][band]["movement"] = how
			d["orders"][band]["fire"] = "fire_all"
		d["orders"]["condition"] = null
	var foes := []
	for f in targets_for(kind):
		foes.append({"id": 101 + foes.size(), "name": f[0], "design": f[1], "condition": null, "traits": []})
	return {"rules": int(Core.version.get("rules", 1)), "seed": dice, "env": where, "ambush": null, "base": null, "withdraw": [], "sides": [
		{"faction": "halyard", "name": "Under test", "ships": [{"id": 1, "name": mine["name"], "design": d, "condition": null, "traits": []}]},
		{"faction": "ember", "name": "Targets", "ships": foes}]}


func again() -> void:
	luck += 1
	test()


func test() -> void:
	_run += 1
	var run := _run
	_about.text = ""
	for a in TARGETS:
		if a[0] == target: _about.text = a[2]
	if target.begins_with("stock:"):
		for s in Core.stock_designs():
			if "stock:" + s["id"] == target: _about.text = s["about"]
	_about.visible = _about.text != ""
	var b: SdBattle = await Core.run_battle(make_setup(design, target, distance, env, luck))
	if run != _run or not is_inside_tree():
		return
	for n in _sum.get_children() + _table.get_children():
		n.queue_free()
	if world:
		world.queue_free()
		world = null
	battle = b
	_watch.disabled = b == null
	if b == null:
		_sum.add_child(UI.label("It cannot be tested", "Title"))
		_sum.add_child(UI.wrapped(Core.error))
		return
	info = Core.info(b)
	world = BattleWorld.new()
	add_child(world)
	move_child(world, 0)
	world.setup(b, info)
	director = Director.new()
	director.setup(world)
	_fit()
	t = 0.0
	if App.is_scripted():
		t = minf(12.0, world.seconds * 0.5)
	_look(0.0)
	_show_results()


func _process(dt: float) -> void:
	if world == null:
		return
	if not App.is_scripted():
		t += minf(dt, 0.1)
		if t > world.seconds:
			t = 0.0
	_look(dt)


func _look(dt: float) -> void:
	director.place(t, dt)
	world.show_at(t)


## One row for each outside weapon: {mount, part, fired, landed, shield, hull, near, middle, far: [fired, landed], first, dry}.
static func per_weapon(b: SdBattle, about: Dictionary) -> Array:
	var out := []
	var d: Dictionary = about["setup"]["sides"][0]["ships"][0]["design"]
	for o in d["outside"]:
		out.append({"mount": o["mount"], "part": o["part"], "fired": 0, "landed": 0, "shield": 0, "hull": 0, "stopped": 0, "bands": [[0, 0], [0, 0], [0, 0]], "first": -1.0, "dry": -1.0})
	var s := b.shots_between(0.0, about["seconds"] + 5.0)
	for i in range(0, s.size(), SdBattle.SHOT):
		var m := int(s[i + 4])
		if int(s[i + 3]) != 0 or m >= out.size() or int(s[i + 1]) in [6, 7]:
			continue
		var r: Dictionary = out[m]
		var end := int(s[i + 6])
		var hit := end in [1, 2, 3, 7]
		var far := Vector3(s[i + 9], s[i + 10], s[i + 11]).distance_to(Vector3(s[i + 12], s[i + 13], s[i + 14]))
		var band: Array = r["bands"][0 if far < 90.0 else (1 if far <= 180.0 else 2)]
		r["fired"] += 1
		band[0] += 1
		if hit:
			r["landed"] += 1
			band[1] += 1
			if r["first"] < 0.0: r["first"] = s[i + 8]
		if end == 1: r["shield"] += 1
		if end in [2, 3]: r["hull"] += 1
		if end == 4: r["stopped"] += 1
	for e in about["events"]:
		if int(e["ship"]) == 0 and e["what"]["k"] == "weapon_silent" and e["what"]["why"] == "ammo" and out[int(e["what"]["mount"])]["dry"] < 0.0:
			out[int(e["what"]["mount"])]["dry"] = e["t"]
	return out


func _show_results() -> void:
	var mine: Dictionary = info["outcome"]["ships"][0]
	var title := "Nothing settled in two minutes"
	match info["outcome"]["verdict"]:
		"side0":
			title = ("Target beaten" if targets_for(target).size() == 1 else "Targets beaten") + " in %s" % UI.clock(info["seconds"])
			if info["outcome"]["how"] == "withdrew": title = "Driven off in %s" % UI.clock(info["seconds"])
		"side1": title = "Your ship was beaten in %s" % UI.clock(info["seconds"])
		_:
			if info["outcome"]["how"] == "spent": title = "Out of anything to shoot by %s" % UI.clock(info["seconds"])
	_sum.add_child(UI.wrapped(title, "Title"))
	_sum.add_child(UI.wrapped("Damage dealt %s, taken %s. Hull left %d%%." % [UI.num(mine["damage_dealt"]), UI.num(mine["damage_taken"]), 0 if mine["state"] == "wreck" else ceili(mine["condition"]["hull"] * 100.0)]))
	var any := false
	for r in per_weapon(battle, info):
		var part := Core.part(r["part"])
		if not part["kind"] in ["gun", "beam", "missile", "pd"]:
			continue
		any = true
		_table.add_child(_weapon(r, part))
	var bombs := 0
	var wings := 0
	var s := battle.heard(0.0, info["seconds"] + 5.0)
	for i in range(0, s.size(), 12):
		if s[i] == 1.0 and int(s[i + 4]) == 0 and int(s[i + 3]) in [1, 2, 3, 7]:
			if int(s[i + 1]) == 6: bombs += 1
			if int(s[i + 1]) == 7: wings += 1
	if bombs > 0:
		_table.add_child(UI.label("Bombs that landed: %d" % bombs))
	if wings > 0:
		_table.add_child(UI.label("Hits by its fighters: %s" % UI.num(wings)))
	if not any and bombs + wings == 0:
		_table.add_child(UI.wrapped("This ship has nothing to shoot with."))


func _weapon(r: Dictionary, part: Dictionary) -> Control:
	var p := UI.slab(UI.HALYARD)
	var v := UI.vbox(4)
	p.add_child(v)
	var h := UI.hbox()
	h.add_child(UI.label(part["name"], "Head"))
	h.add_child(UI.label(_place(r["mount"]), "Small", UI.DIM))
	h.add_child(UI.spacer())
	h.add_child(UI.label("%d%% hit" % roundi(100.0 * r["landed"] / r["fired"]) if r["fired"] > 0 else "Never fired", "Num"))
	v.add_child(h)
	if r["fired"] == 0:
		v.add_child(UI.wrapped("Nothing came in for it to stop." if part["kind"] == "pd" else "The target was never in its reach or its arc.", "Small", UI.DIM))
		return p
	var words := "%s of %s landed" % [UI.num(r["landed"]), UI.num(r["fired"])]
	if r["shield"] > 0: words += ", %s on shields" % UI.num(r["shield"])
	if r["stopped"] > 0: words += ", %s shot down" % UI.num(r["stopped"])
	if r["first"] >= 0.0: words += ". First hit at %s" % UI.clock(r["first"])
	if r["dry"] >= 0.0: words += ". Out of ammo at %s" % UI.clock(r["dry"])
	v.add_child(UI.wrapped(words + ".", "Small"))
	var g := UI.hbox(14)
	for k in 3:
		var b: Array = r["bands"][k]
		var c := UI.vbox(2)
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.add_child(UI.label("%s: %s" % [BANDS[k], "%d%%" % roundi(100.0 * b[1] / b[0]) if b[0] > 0 else "no shots"], "Small", UI.TEXT if b[0] > 0 else UI.DIM))
		var bar := Bar.make(UI.HALYARD, 60)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.jump(float(b[1]) / b[0] if b[0] > 0 else 0.0)
		c.add_child(bar)
		g.add_child(c)
	v.add_child(g)
	return p


func _place(id: String) -> String:
	return {"top": "top", "bottom": "underneath", "port": "port side", "starboard": "starboard side", "bow": "bow", "stern": "stern", "tail": "stern"}.get(id.rstrip("0123456789"), id)


func watch() -> void:
	if battle:
		App.go("battle", {"setup": info["setup"], "battle": battle, "purpose": "test", "title": "Test range", "my_side": 0})


func _change() -> void:
	if args.get("board", false) and design == args["design"]:
		App.back() # it is still lying on the board
		return
	var into := {"design": design.duplicate(true), "id": design_id}
	args["into"] = into
	App.go("designer", {"design": into["design"], "id": design_id, "into": into, "range": true, "done": {"text": "Back to the range", "back": true}})


func about() -> Dictionary:
	return {"target": target, "seconds": info.get("seconds", 0.0), "how": info["outcome"]["how"] if battle else Core.error, "weapons": per_weapon(battle, info).size() if battle else 0}


## For scripts: choose and run at once.
func choose(what: String, how := "own", where := "clear") -> void:
	target = what
	distance = how
	env = where
	await test()


func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed(_dice_action()):
		again()
		get_viewport().set_input_as_handled()
