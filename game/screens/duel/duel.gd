extends Screen
## Two people, one machine, nobody peeking. Rules together, then each draws alone, then both see everything at once.
## The whole match lives in `args["bout"]`, so it is still there after the drawing board or a battle.

const LISTS := [["all", "Every part", {}], ["basics", "The basics", {"basics": true}], ["guns", "Guns and beams", {"without": ["missile", "hangar", "bomb_bay"]}],
	["bare", "No shields", {"without": ["shield_core"]}], ["small", "Small ships", {"classes": ["corvette", "bomber", "destroyer"]}]]
const PURSES := [1200, 2200, 3500, 5000, 7500, 10000, 15000]

var bout: Dictionary
var desk: FleetDesk
var _go_button: Button
var _clock: Label


func open() -> void:
	if not args.has("bout"):
		var last: Dictionary = Saves.profile.get("duel", {})
		args["bout"] = {"stage": "rules", "names": last.get("names", ["Player one", "Player two"]), "hands": [-1, -1], "purse": last.get("purse", 5000), "ships": last.get("ships", 3),
			"list": last.get("list", "all"), "env": last.get("env", "clear"), "best": last.get("best", 3), "minutes": last.get("minutes", 0)}
		_fresh()
	bout = args["bout"]
	if args.has("fought"):
		var r: Dictionary = args["fought"]
		args.erase("fought")
		_score(r)
	Input.joy_connection_changed.connect(_on_pads)
	_show(bout["stage"])


func close() -> void:
	UI.clear_toasts() # their Undo belongs to this table
	Input.joy_connection_changed.disconnect(_on_pads)
	if not args.has("trip"):
		Settings.pad_only = Settings.ANY_PAD


func _fresh() -> void:
	args["bout"].merge({"fleets": [{"name": "", "ships": []}, {"name": "", "ships": []}], "score": [0, 0], "round": 1, "log": [], "draw": [0, 1], "until": 0}, true)


func _rules() -> DraftRules:
	var d := {"scrap": bout["purse"], "ships": bout["ships"]}
	for l in LISTS:
		if l[0] == bout["list"]:
			d.merge(l[2])
	return DraftRules.make(d)


func _name(i: int) -> String:
	return bout["names"][i]


func _turn() -> int:
	return bout["draw"][0]


# ---- moving on ----

func _show(stage: String) -> void:
	bout["stage"] = stage
	UI.close_notes()
	# "Swift Half stays at home. Bring it back" is not for the next player's eyes, nor for their hand.
	UI.clear_toasts()
	_clock = null
	if desk:
		remove_child(desk)
		desk.queue_free()
		desk = null
	match stage:
		"rules": _page_rules()
		"hand": _page_hand()
		"draw": _page_draw()
		"look": _page_look()
		"reveal": _page_reveal()
		"score": _page_score()
		"end": _page_end()
	App.refresh_hints()
	if Settings.pad and first_focus():
		first_focus().grab_focus.call_deferred()


func _desk(fleets: Array, look := {}) -> void:
	look["place"] = bout["env"]
	look["library"] = false
	desk = FleetDesk.make(fleets, look)
	add_child(desk)


## A ship nobody chose, to stand in the picture while nothing may be shown.
func _poster(i: int) -> Fleet:
	var f := Fleet.new()
	f.name = _name(i)
	for s in Core.stock_designs():
		if s["id"] == "lark_standard":
			f.ships = [{"name": _name(i), "design": s["design"], "id": ""}]
	return f


func _title(big: String, line: String, tint: Color) -> VBoxContainer:
	var p := UI.slab(tint)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var h := UI.hbox(24)
	p.add_child(h)
	var v := UI.vbox(0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	v.add_child(UI.wrapped(big, "Big"))
	if line != "":
		v.add_child(UI.wrapped(line, "Body"))
	h.add_child(_pips())
	desk.head_row.add_child(p)
	return v


## Rounds won, as filled marks beside each name.
func _pips() -> Control:
	var g := UI.vbox(4)
	g.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if bout["stage"] == "rules" or bout["best"] == 1:
		return g
	for i in 2:
		var h := UI.hbox(6)
		var l := UI.label(_name(i), "Head", [UI.HALYARD, UI.EMBER][i])
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		h.add_child(l)
		for k in _needed():
			h.add_child(UI.icon("star" if k < bout["score"][i] else "dot", 18, [UI.HALYARD, UI.EMBER][i] if k < bout["score"][i] else Color(UI.TEXT, 0.25)))
		g.add_child(h)
	return g


func _needed() -> int:
	return bout["best"] / 2 + 1


func _foot(tint: Color) -> HBoxContainer:
	var p := UI.slab(tint)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	desk.foot.add_child(p)
	var h := UI.hbox(18)
	p.add_child(h)
	return h


func _big(text: String, act: Callable, kind: String) -> Button:
	var b := UI.button(text, act, kind)
	b.custom_minimum_size = Vector2(190, 58) * lerpf(1.0, UI.text_scale(), 0.8)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return b


# ---- the rules, agreed together ----

func _page_rules() -> void:
	Settings.pad_only = Settings.ANY_PAD
	_desk([_poster(0), _poster(1)], {"heads": false})
	desk.lineup.open_to_look = false
	desk.lineup.tags = false
	desk.lineup.refresh()
	_title("Local duel", "Same money, same parts. Each of you draws in secret, then both fleets are shown at once.", UI.YELLOW)
	var h := _foot(UI.YELLOW)
	var v := UI.vbox(10)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	var k := lerpf(1.0, UI.text_scale(), 0.8)
	var who := UI.flow(14)
	v.add_child(who)
	var hands := [[-1, "Anything"]]
	for p in Input.get_connected_joypads():
		hands.append([p, "Gamepad %d only" % (p + 1)])
	for i in 2:
		var b := UI.button(_name(i), func() -> void:
			var n := await UI.ask_text("Who sits at the %s table?" % ["Halyard", "Ember"][i], "" if _name(i).begins_with("Player ") else _name(i), "That's me", 16)
			if n != "":
				bout["names"][i] = n if n != _name(1 - i) else n + " too"
				_remember()
				_show("rules"), ["Tab", "TabEmber"][i], "Press to put your name here.")
		b.custom_minimum_size.x = 170 * k
		var pair := UI.hbox(6)
		who.add_child(pair)
		pair.add_child(_ask(["Halyard, white", "Ember, black"][i], b))
		pair.add_child(_ask("Plays with", UI.stepper(hands, bout["hands"][i] if hands.any(func(x: Array) -> bool: return x[0] == bout["hands"][i]) else -1, func(id: int) -> void: bout["hands"][i] = id, 200 * k)))
	var row := UI.flow(14)
	v.add_child(row)
	var pick := func(words: String, key: String, options: Array, wide: float) -> void:
		row.add_child(_ask(words, UI.stepper(options, bout[key], func(id: Variant) -> void:
			bout[key] = id
			_remember()
			if key == "env":
				desk.lineup.place = id
				desk.lineup.refresh(), wide * k)))
	pick.call("Scrap each", "purse", PURSES.map(func(n: int) -> Array: return [n, UI.num(n)]), 140)
	pick.call("Most ships", "ships", range(1, 7).map(func(n: int) -> Array: return [n, str(n)]), 100)
	pick.call("Parts", "list", LISTS.map(func(l: Array) -> Array: return [l[0], l[1]]), 190)
	pick.call("Where", "env", Places.ALL.map(func(x: Dictionary) -> Array: return [x["id"], x["name"]]), 190)
	pick.call("Best of", "best", [[1, "One round"], [3, "Three rounds"], [5, "Five rounds"]], 170)
	pick.call("Time to draw", "minutes", [[0, "No clock"], [3, "3 minutes"], [5, "5 minutes"], [10, "10 minutes"], [15, "15 minutes"]], 160)
	_go_button = _big("Begin", func() -> void:
		_fresh()
		_show("hand"), "Go")
	h.add_child(_go_button)


func _ask(words: String, c: Control) -> Control:
	var v := UI.vbox(1)
	v.add_child(UI.label(words, "Small", UI.DIM))
	v.add_child(c)
	return v


func _remember() -> void:
	Saves.profile["duel"] = {}
	for k in ["names", "purse", "ships", "list", "env", "best", "minutes"]:
		Saves.profile["duel"][k] = bout[k]
	Saves.touch()


# ---- the curtain ----

func _page_hand() -> void:
	var me := _turn()
	var pad: int = bout["hands"][me]
	if pad >= 0 and pad not in Input.get_connected_joypads() and not App.is_scripted():
		pad = -1
	var tint: Color = [UI.HALYARD, UI.EMBER][me]
	Settings.pad_only = Settings.ANY_PAD if pad < 0 else pad
	_desk([_poster(me)], {"heads": false, "ember": [me == 1]})
	desk.lineup.open_to_look = false
	desk.lineup.tags = false
	desk.lineup.refresh()
	_title("%s, take the table" % _name(me), "%s, look away. No peeking until both fleets are ready." % _name(1 - me), tint)
	var h := _foot(tint)
	var v := UI.vbox(2)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(v)
	var rules := _rules().words()
	v.add_child(UI.wrapped(". ".join(rules) + ".", "Body"))
	v.add_child(UI.wrapped("%s%s" % ["You have %d minutes once you begin. " % bout["minutes"] if bout["minutes"] > 0 else "Take your time. ", "Only your own gamepad works now." if pad >= 0 else ""], "Small", UI.DIM))
	_go_button = _big("I am %s" % _name(me), _begin_drawing, ["Go", "GoEmber"][me])
	h.add_child(_go_button)


func _begin_drawing() -> void:
	bout["until"] = Time.get_ticks_msec() + bout["minutes"] * 60000 if bout["minutes"] > 0 else 0
	_show("draw")


# ---- drawing, alone ----

func _page_draw() -> void:
	var me := _turn()
	var f := Fleet.make(bout["fleets"][me])
	f.name = "%s's fleet" % _name(me)
	_desk([f], {"rules": [_rules()], "editable": [true], "ember": [me == 1]})
	if bout["until"] > 0:
		desk.extra = {"until": bout["until"]}
	var head: FleetHead = desk.heads[0]
	var chip: String = ["Chip", "ChipEmber"][me]
	head.chip("Fleets", func() -> void: FleetSheets.shelf(desk, 0), "Call up a fleet you kept.", chip)
	head.chip("Draw me a fleet", func() -> void:
		var n := FleetDraw.fleet(0, _rules(), randi() % 1000000, me == 1)
		if n.ships.is_empty():
			UI.toast("The yard cannot draw a fleet under these rules.", "bad")
			return
		var before := f.data()
		n.name = f.name
		f.become(n)
		UI.toast("%s drawn." % UI.count(n.ships.size(), "ship"), "good", "Undo", func() -> void: f.become(Fleet.make(before))), "The yard fills your side for you. You can still change every ship.", chip)
	if bout["until"] > 0:
		var c := UI.slab(UI.YELLOW)
		_clock = UI.label("", "Big")
		_clock.custom_minimum_size.x = 110 * UI.text_scale()
		_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		c.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		c.add_child(_clock)
		desk.head_row.add_child(c)
	var h := _foot([UI.HALYARD, UI.EMBER][me])
	var row := UI.flow(18)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(row)
	_go_button = _big("My fleet is ready", _ready_now, ["Go", "GoEmber"][me])
	h.add_child(_go_button)
	var paint := func() -> void:
		for x in row.get_children():
			row.remove_child(x)
			x.queue_free()
		for r in _rules().apart():
			var ok: bool = r[1].kept_by(f)
			var l := UI.hbox(7)
			l.add_child(UI.icon("dot" if f.ships.is_empty() else ("ok" if ok else "stop"), 16, UI.DIM if f.ships.is_empty() else (UI.GOOD if ok else UI.BAD)))
			l.add_child(UI.label(r[0], "Small"))
			row.add_child(l)
		var why := desk.reasons()
		if not why.is_empty():
			row.add_child(UI.wrapped(why[0], "Small", UI.BAD if not f.ships.is_empty() else UI.TEXT, 420))
		_go_button.disabled = not why.is_empty()
	desk.changed.connect(func() -> void:
		bout["fleets"][me] = f.data()
		paint.call())
	desk.come_back(args)
	bout["fleets"][me] = f.data()
	paint.call()


func _ready_now() -> void:
	if await UI.confirm("Ready, %s?" % _name(_turn()), "You cannot change your ships after this until the round is over.", "Ready", "Not yet"):
		_put_away()


func _put_away() -> void:
	bout["until"] = 0
	bout["draw"].pop_front()
	_show("hand" if not bout["draw"].is_empty() else "look")


## Time is up: what breaks the rules goes, and if nothing is left the yard draws.
func _pencils_down() -> void:
	UI.close_sheets()
	var me := _turn()
	var rules := _rules()
	var f := Fleet.make(bout["fleets"][me])
	f.ships = f.ships.filter(func(s: Dictionary) -> bool: return rules.ship(s["design"]).is_empty())
	while rules.scrap > 0 and f.cost() > rules.scrap:
		f.ships.pop_back()
	var said := "Time. Pencils down."
	if f.ships.is_empty():
		f = FleetDraw.fleet(0, rules, randi() % 1000000, me == 1)
		said = "Time. The yard drew %s a fleet." % _name(me)
	bout["fleets"][me] = f.data()
	_put_away()
	UI.toast(said, "bad")


# ---- both at once ----

func _page_look() -> void:
	Settings.pad_only = Settings.ANY_PAD
	_desk([_poster(0), _poster(1)], {"heads": false})
	desk.lineup.open_to_look = false
	desk.lineup.tags = false
	desk.lineup.refresh()
	_title("Both of you, look", "Round %d. Two fleets, same money, same parts." % bout["round"], UI.YELLOW)
	var h := _foot(UI.YELLOW)
	h.add_child(UI.spacer())
	_go_button = _big("Show them", func() -> void: _show("reveal"), "Go")
	h.add_child(_go_button)
	h.add_child(UI.spacer())


func _page_reveal() -> void:
	Settings.pad_only = Settings.ANY_PAD
	var f := [Fleet.new(), Fleet.new()]
	for i in 2:
		f[i].name = _name(i)
	_desk(f, {})
	var h := _foot(UI.YELLOW)
	var v := UI.vbox(0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(v)
	v.add_child(UI.label("Round %d%s" % [bout["round"], " of %d at most" % bout["best"] if bout["best"] > 1 else ""], "Title"))
	v.add_child(UI.wrapped("Press a ship to see what is in it. " + Places.of(bout["env"])["about"], "Small", UI.DIM))
	h.add_child(_pips())
	_go_button = _big("Fight", _fight, "Go")
	h.add_child(_go_button)
	# Both fleets sail in together.
	if not App.is_scripted() and not UI.still():
		await get_tree().create_timer(0.35).timeout
		if bout["stage"] != "reveal" or not is_inside_tree():
			return
	for i in 2:
		var full := Fleet.make(bout["fleets"][i])
		full.name = _name(i)
		f[i].become(full)
	UI.sound("battle_start", -4.0)


func _fight() -> void:
	var a := Fleet.make(bout["fleets"][0])
	var b := Fleet.make(bout["fleets"][1])
	a.name = _name(0)
	b.name = _name(1)
	var s := Fleet.battle(a, b, {"env": bout["env"], "seed": randi() % 1000000 + 1})
	Fights.begin({"setup": s, "purpose": "duel", "title": "%s against %s, round %d" % [_name(0), _name(1), bout["round"]], "withdraw_side": -1, "can_redraft": false,
		"then": func(r: Dictionary) -> void: App.back({"fought": r["info"]})})


# ---- counting ----

## Who took the round: the winner, or after a draw whoever kept more hull. -1: nobody.
static func winner(info: Dictionary) -> int:
	match info["outcome"]["verdict"]:
		"side0": return 0
		"side1": return 1
	var left := hull_left(info)
	return -1 if absf(left[0] - left[1]) < 0.005 else (0 if left[0] > left[1] else 1)


static func hull_left(info: Dictionary) -> Array:
	var left := [0.0, 0.0]
	var n := [0, 0]
	for s in info["outcome"]["ships"]:
		n[s["side"]] += 1
		if s["state"] != "wreck":
			left[s["side"]] += maxf(0.0, s["condition"]["hull"])
	return [left[0] / maxi(1, n[0]), left[1] / maxi(1, n[1])]


func _score(info: Dictionary) -> void:
	var w := winner(info)
	var left := hull_left(info)
	var line: String
	if w < 0:
		line = "Dead even. Nobody takes the round."
	elif info["outcome"]["verdict"] == "draw":
		line = "Nobody was beaten, but %s had more hull left: %d%% to %d%%." % [_name(w), roundi(left[w] * 100), roundi(left[1 - w] * 100)]
	else:
		line = "%s won in %s, with %d%% of the hulls whole." % [_name(w), UI.clock(info["seconds"]), roundi(left[w] * 100)]
	if w >= 0:
		bout["score"][w] += 1
	bout["log"].append({"winner": w, "line": line})
	bout["draw"] = [0, 1] if w < 0 else [1 - w]
	bout["round"] += 1
	bout["stage"] = "end" if bout["score"].max() >= _needed() else "score"


func _page_score() -> void:
	var last: Dictionary = bout["log"].back()
	var w: int = last["winner"]
	if w < 0:
		_desk([Fleet.make(bout["fleets"][0]), Fleet.make(bout["fleets"][1])], {"heads": false})
	else:
		_desk([Fleet.make(bout["fleets"][w])], {"heads": false, "ember": [w == 1]})
	_title("Round %d to %s" % [bout["round"] - 1, _name(w)] if w >= 0 else "Nobody's round", last["line"], [UI.HALYARD, UI.EMBER][w] if w >= 0 else UI.YELLOW)
	var h := _foot(UI.YELLOW)
	var v := UI.vbox(0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(v)
	if w >= 0:
		v.add_child(UI.wrapped("%s may go back to the drawing board. %s keeps the ships that won." % [_name(1 - w), _name(w)], "Body"))
		_go_button = _big("%s draws again" % _name(1 - w), func() -> void: _show("hand"), ["GoEmber", "Go"][w])
	else:
		v.add_child(UI.wrapped("Both of you may go back to the drawing board.", "Body"))
		_go_button = _big("Draw again", func() -> void: _show("hand"), "Go")
	h.add_child(_big("Same ships, new round", func() -> void: _show("reveal"), "Tab"))
	h.add_child(_go_button)


func _page_end() -> void:
	var w: int = 0 if bout["score"][0] > bout["score"][1] else 1
	_desk([Fleet.make(bout["fleets"][w])], {"heads": false, "ember": [w == 1]})
	_title("%s wins the duel" % _name(w), "%d to %d" % [bout["score"][w], bout["score"][1 - w]] if bout["best"] > 1 else bout["log"].back()["line"], [UI.HALYARD, UI.EMBER][w])
	var h := _foot([UI.HALYARD, UI.EMBER][w])
	var v := UI.vbox(0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(v)
	if bout["best"] > 1:
		for i in bout["log"].size():
			v.add_child(UI.wrapped("Round %d: %s" % [i + 1, bout["log"][i]["line"]], "Small"))
	var row := UI.flow(10)
	row.alignment = FlowContainer.ALIGNMENT_END
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(row)
	row.add_child(UI.button("Keep both fleets", func() -> void:
		for i in 2:
			var f := Fleet.make(bout["fleets"][i])
			f.name = "%s's fleet" % _name(i)
			f.keep()
		UI.toast("Both are with your fleets now.", "good"), "Tab", "Puts them on the shelf, for skirmishes and sharing."))
	row.add_child(UI.button("Change the rules", func() -> void: _show("rules")))
	_go_button = UI.button("Another duel", func() -> void:
		_fresh()
		_show("hand"), ["Go", "GoEmber"][w])
	row.add_child(_go_button)
	UI.sound("medal")


# ---- the rest ----

func _process(_dt: float) -> void:
	if bout.get("stage", "") == "draw" and bout["until"] > 0:
		var left: float = (bout["until"] - Time.get_ticks_msec()) / 1000.0
		if _clock:
			_clock.text = UI.clock(left)
			_clock.add_theme_color_override("font_color", UI.TEXT if left > 30.0 else UI.BAD)
		if left <= 0.0:
			bout["until"] = 0
			_pencils_down()


## A gamepad that falls out must not lock its player out.
func _on_pads(device: int, on: bool) -> void:
	if not on and Settings.pad_only == device:
		Settings.pad_only = Settings.ANY_PAD
		UI.toast("That gamepad is gone. Anything works until the round is over.", "bad")
	elif bout["stage"] == "rules":
		_show("rules")


func on_back() -> bool:
	if bout["stage"] == "rules":
		return false
	if bout["stage"] == "end":
		_show("rules")
		return true
	_ask_leave()
	return true


func _ask_leave() -> void:
	if await UI.confirm("Stop this duel?", "The rounds so far are forgotten.", "Stop it", "Carry on", true):
		_show("rules")


func first_focus() -> Control:
	return _go_button if _go_button and not _go_button.disabled else (desk.lineup.first() if desk else null)


func hints() -> Array:
	if bout.get("stage", "") == "draw":
		return [["focus_panels", "Ships or buttons"], ["go_back", "Stop the duel"]]
	return [["go_back", "Back" if bout.get("stage", "rules") in ["rules", "end"] else "Stop the duel"]]


func _unhandled_input(e: InputEvent) -> void:
	if UI.top_sheet() or desk == null or not e.is_action_pressed("focus_panels"):
		return
	get_viewport().set_input_as_handled()
	var f := get_viewport().gui_get_focus_owner()
	if (f == null or not desk.lineup.is_ancestor_of(f)) and desk.lineup.first():
		desk.lineup.first().grab_focus()
	elif not _go_button.disabled:
		_go_button.grab_focus()


func music() -> String:
	return "menu"


func place() -> String:
	return bout.get("env", "clear")
