extends Screen
## Two fleets of the player's choosing, a place, and the dice. Everything is remembered in the profile from one visit to the next.
## args: `mine` / `theirs` (fleet data) replaces that side; `setup` (a battle setup) opens an old battle to change it.

const BUDGETS := [0, 2500, 4000, 6000, 9000, 12000, 18000]

var state: Dictionary
var desk: FleetDesk
var mine: Fleet
var theirs: Fleet
var _go_button: Button
var _place_line: Label
var _why: Label
var _busy := false
var _first_set: Stepper


func open() -> void:
	if not Saves.profile.get("skirmish") is Dictionary:
		Saves.profile["skirmish"] = {}
	state = Saves.profile["skirmish"]
	state.merge({"env": "clear", "ambush": -1, "raid": 0, "seed": 1, "fixed": false, "ember": false, "budget": 0})
	if args.has("setup"):
		_from_setup(args["setup"])
		args.erase("setup")
	for k in ["mine", "theirs"]:
		if args.has(k):
			state[k] = args[k]
			args.erase(k)
	# First visit: something worth watching is already there, unless a fleet was brought along.
	if not state.has("mine"):
		state["mine"] = _first_fleet().data()
	if not state.has("theirs"):
		var free := DraftRules.new()
		state["theirs"] = FleetDraw.fleet(Fleet.make(state["mine"]).cost(), free, 4, true).data()
	mine = Fleet.make(state["mine"])
	theirs = Fleet.make(state["theirs"])
	_build()
	desk.come_back(args)


## The player's own finished ships first, else a pair of the yard's.
func _first_fleet() -> Fleet:
	var f := Fleet.new()
	for e in Saves.design_list():
		if f.ships.size() < 3 and Fleet.check(e["design"]).get("buildable", false):
			f.ships.append({"name": f.free_name(e["design"]["name"]), "design": e["design"].duplicate(true), "id": e["id"]})
	if f.ships.is_empty():
		for want in ["lark_standard", "lark_lancer", "wren_cutter"]:
			for s in Core.stock_designs().filter(func(x: Dictionary) -> bool: return x["id"] == want):
				f.ships.append({"name": f.free_name(s["design"]["name"]), "design": s["design"], "id": ""})
	return f


func _from_setup(s: Dictionary) -> void:
	state["mine"] = Fleet.from_side(s["sides"][0]).data()
	state["theirs"] = Fleet.from_side(s["sides"][1]).data()
	state["env"] = s.get("env", "clear")
	state["ambush"] = s["ambush"] if s.get("ambush") != null else -1
	state["raid"] = s["base"]["tier"] if s.get("base") != null else 0
	state["ember"] = s["sides"][0]["faction"] == "ember"
	state["seed"] = s["seed"]
	state["fixed"] = true
	state["budget"] = 0


func _rules() -> DraftRules:
	return DraftRules.make({"scrap": state["budget"]})


func _build() -> void:
	if desk:
		remove_child(desk)
		desk.queue_free()
	var e: bool = state["ember"]
	desk = FleetDesk.make([mine, theirs], {"rules": [_rules(), _rules()], "editable": [true, true], "ember": [e, not e], "place": state["env"], "base": state["raid"]})
	add_child(desk)
	var a: FleetHead = desk.heads[0]
	a.chip("Fleets", func() -> void: FleetSheets.shelf(desk, 0), "Keep this line-up, or call up one you kept.")
	a.chip("Draw me a fleet", _draw_mine, "The yard fills your side for you.")
	a.chip("Clear", func() -> void: _clear(0), "Everybody stays at home.")
	var b: FleetHead = desk.heads[1]
	var big := UI.big_text()
	b.chip("Draw one" if big else "Draw me an opponent", _draw_theirs, "A fleet for about the same money as yours.", "ChipEmber" if not e else "Chip")
	b.chip("Beat me" if big else "Draw something to beat me", _draw_beat, "The yard studies your ships, tries its ideas in practice fights, and tells you why it chose.", "ChipEmber" if not e else "Chip")
	b.chip("Fleets", func() -> void: FleetSheets.shelf(desk, 1), "Send a fleet you kept.", "ChipEmber" if not e else "Chip")
	b.chip("Clear", func() -> void: _clear(1), "Everybody stays at home.", "ChipEmber" if not e else "Chip")
	desk.changed.connect(_changed)
	_build_foot()
	_check()


func _build_foot() -> void:
	var p := UI.slab(UI.YELLOW)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	desk.foot.add_child(p)
	var h := UI.hbox(18)
	p.add_child(h)
	var v := UI.vbox(6)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	var row := UI.flow(12)
	v.add_child(row)
	var k := lerpf(1.0, UI.text_scale(), 0.8)
	row.add_child(_ask("Where", UI.stepper(Places.ALL.map(func(x: Dictionary) -> Array: return [x["id"], x["name"]]), state["env"], func(id: String) -> void:
		state["env"] = id
		desk.lineup.place = id
		desk.lineup.refresh()
		Sfx.ambience(place())
		_changed(), 185 * k)))
	row.add_child(_ask("Ambush", UI.stepper([[-1, "Nobody hides"], [0, "You lie in wait"], [1, "They lie in wait"]], state["ambush"], func(id: int) -> void:
		state["ambush"] = id
		_changed(), 195 * k)))
	row.add_child(_ask("Raid", UI.stepper(Places.BASES.map(func(x: Dictionary) -> Array: return [x["tier"], x["name"]]), state["raid"], func(id: int) -> void:
		state["raid"] = id
		desk.lineup.base_tier = id
		desk.lineup.refresh()
		_changed(), 200 * k)))
	_first_set = row.get_child(0).get_child(1)
	if UI.big_text():
		# One row of choices is all large words leave room for; the rest is a press away.
		var more := UI.button("More", _more_choices, "Tab", "Colours, dice and a limit on scrap.")
		more.size_flags_vertical = Control.SIZE_SHRINK_END
		row.add_child(more)
	else:
		_rest(row, k)
	_place_line = UI.wrapped("", "Small", UI.DIM)
	v.add_child(_place_line)
	var right := UI.vbox(4)
	right.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(right)
	_go_button = UI.button("Fight", _fight, "Go")
	_go_button.custom_minimum_size = Vector2(170, 58) * k
	right.add_child(_go_button)
	_why = UI.wrapped("", "Small", UI.BAD, 190 * k)
	_why.visible = false
	right.add_child(_why)


func _more_choices() -> void:
	var s := UI.sheet("More choices", "", UI.YELLOW, 760)
	var row := UI.flow(14)
	s.body.add_child(row)
	_rest(row, lerpf(1.0, UI.text_scale(), 0.8))
	s.show_up()


func _rest(row: Control, k: float) -> void:
	row.add_child(_ask("Most scrap a side", UI.stepper(BUDGETS.map(func(n: int) -> Array: return [n, "No limit" if n == 0 else UI.num(n)]), state["budget"], func(n: int) -> void:
		state["budget"] = n
		_again.call_deferred(), 135 * k)))
	row.add_child(_ask("Your colours", UI.stepper([[false, "Halyard"], [true, "Ember"]], state["ember"], func(on: bool) -> void:
		state["ember"] = on
		_again.call_deferred(), 135 * k)))
	var dice := UI.stepper([[false, "New each time"], [true, "Always the same"]], state["fixed"], func(on: bool) -> void:
		state["fixed"] = on
		if on and not state["seed"] is String: state["seed"] = randi() % 1000000 + 1
		_changed(), 185 * k)
	row.add_child(_ask("Dice", dice, "The same fleets with the same dice give the same battle, blow for blow."))


func _ask(words: String, c: Control, tip := "") -> Control:
	var v := UI.vbox(1)
	v.add_child(UI.label(words, "Small", UI.DIM))
	v.add_child(c)
	if tip != "":
		UI.tip(c, tip)
	return v


## Colours and budget touch everything, so the desk is laid again; focus stays where it was.
func _again() -> void:
	var f := get_viewport().gui_get_focus_owner()
	var at: String = str(desk.get_path_to(f)) if f and desk.is_ancestor_of(f) else ""
	_build()
	_changed()
	await get_tree().process_frame
	if at != "" and desk.has_node(at):
		var c: Control = desk.get_node(at)
		c.grab_focus()


func _changed() -> void:
	state["mine"] = mine.data()
	state["theirs"] = theirs.data()
	Saves.touch()
	_check()


func _check() -> void:
	var why := desk.reasons()
	_go_button.disabled = not why.is_empty() or _busy
	_why.text = why[0] if not why.is_empty() else ""
	_why.visible = not why.is_empty()
	var line: String = Places.of(state["env"])["about"]
	if state["raid"] > 0:
		line += " " + Places.BASES[state["raid"]]["about"]
	if state["ambush"] >= 0:
		line += " Whoever lies in wait starts close behind the other and fires first."
	_place_line.text = line


func _clear(side: int) -> void:
	var f: Fleet = [mine, theirs][side]
	if f.ships.is_empty():
		return
	var before := f.data()
	f.clear()
	UI.toast("Everybody stays at home.", "info", "Bring them back", func() -> void: f.become(Fleet.make(before)))


func _put(f: Fleet, new: Fleet) -> void:
	if new == null or new.ships.is_empty():
		UI.toast("The yard could not draw a fleet for that little scrap. Raise the limit.", "bad")
		return
	var before := f.data()
	f.become(new)
	UI.sound("part_seat_l")
	UI.toast("%s: %s." % [new.name, UI.count(new.ships.size(), "ship")], "good", "Undo", func() -> void: f.become(Fleet.make(before)))


func _draw_mine() -> void:
	_put(mine, FleetDraw.fleet(theirs.cost(), _rules(), randi() % 1000000, state["ember"], state["raid"] > 0))


func _draw_theirs() -> void:
	_put(theirs, FleetDraw.fleet(mine.cost(), _rules(), randi() % 1000000, not state["ember"]))


func _draw_beat() -> void:
	if _busy:
		return
	if mine.ships.is_empty():
		UI.toast("Choose your own ships first, so there is something to beat.", "bad")
		return
	if not _rules().fleet(mine).is_empty():
		UI.toast(_rules().fleet(mine)[0], "bad")
		return
	_busy = true
	_check()
	var said: Label = desk.heads[1]._why
	said.visible = true
	var f := await FleetDraw.beat(mine, _rules(), {"env": state["env"], "ambush": state["ambush"] if state["ambush"] >= 0 else null, "base": Places.base(state["raid"])}, randi() % 1000000, not state["ember"], func(t: String) -> void:
		if is_instance_valid(said): said.text = t + "..")
	_busy = false
	if not is_inside_tree():
		return
	if f == null:
		desk.heads[1].refresh()
		UI.toast("Nothing came of it. Try again, or raise the limit.", "bad")
	else:
		_put(theirs, f)
		theirs.why = f.why
		desk.heads[1].refresh()
	_changed()


func _fight() -> void:
	if _busy or not desk.reasons().is_empty():
		UI.sound("error")
		return
	if not state["fixed"]:
		state["seed"] = randi() % 1000000 + 1
	_changed()
	var b := Fleet.battle(mine, theirs, {"env": state["env"], "ambush": state["ambush"] if state["ambush"] >= 0 else null, "base": Places.base(state["raid"]), "seed": state["seed"], "ember": state["ember"]})
	Fights.begin({"setup": b, "purpose": "skirmish", "title": "%s against %s" % [mine.name, theirs.name if not theirs.ships.is_empty() else b["base"]["name"]], "can_redraft": false, "withdraw_side": 0})


func first_focus() -> Control:
	return _go_button if not _go_button.disabled else desk.lineup.first()


func hints() -> Array:
	return [["ui_accept", "Choose"], ["focus_panels", "Ships or settings"], ["go_back", "Back"]] if Settings.pad else [["focus_panels", "Ships or settings"], ["go_back", "Back"]]


func _unhandled_input(e: InputEvent) -> void:
	if UI.top_sheet() == null and e.is_action_pressed("focus_panels"):
		get_viewport().set_input_as_handled()
		var f := get_viewport().gui_get_focus_owner()
		if f and desk.lineup.is_ancestor_of(f):
			_go_button.grab_focus() if not _go_button.disabled else _first_set.grab_focus()
		elif desk.lineup.first():
			desk.lineup.first().grab_focus()


func music() -> String:
	return "menu"


func place() -> String:
	return state.get("env", "clear")
