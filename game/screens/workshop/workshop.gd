extends Screen
## Everything that can be shared: drawings, fleets and battles. Codes and files go out from here, and come in here to be looked at before they are kept.
## args: `tab` (designs, fleets, replays), `pick` (id), `code` (text to look inside at once).

var desk: FleetDesk
var _left: PanelContainer
var _list: VBoxContainer
var _tabs: Control
var _picked := {} # {kind, id, name, data}
var _incoming := {} # {kind, data, notes} while something is being looked at
var _only_stars := false
var _first: Control


func open() -> void:
	args["tab"] = args.get("tab", "designs")
	_left = UI.slab()
	_left.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_left)
	var v := UI.vbox(10)
	_left.add_child(v)
	v.add_child(UI.label("Workshop", "Big"))
	_first = UI.button("Open a code or a file", _ask_code, "Go", "Paste a code, choose a file, or drop a file on the window.")
	v.add_child(_first)
	_tabs = UI.tabs([["designs", "Ships"], ["fleets", "Fleets"], ["replays", "Battles"]], args["tab"], func(t: String) -> void:
		args["tab"] = t
		args.erase("pick")
		_incoming = {}
		_fill(true), "Chip")
	v.add_child(_tabs)
	var star := UI.button("Favourites only", func() -> void:
		_only_stars = not _only_stars
		_fill(true), "Chip")
	star.toggle_mode = true
	v.add_child(star)
	_list = UI.vbox(2)
	v.add_child(UI.scroll(_list))
	get_viewport().size_changed.connect(_lay_out)
	get_window().files_dropped.connect(_dropped)
	_lay_out()
	_fill(true)
	if args.has("code"):
		var c: String = args["code"]
		args.erase("code")
		var why := look_inside(c)
		if why != "": UI.toast(why, "bad")


func close() -> void:
	get_viewport().size_changed.disconnect(_lay_out)
	get_window().files_dropped.disconnect(_dropped)


func _wide() -> float:
	return 400.0 * lerpf(1.0, UI.text_scale(), 0.6)


func _lay_out() -> void:
	var v := get_viewport_rect().size
	_left.position = Vector2(UI.MARGIN, 28)
	_left.size = Vector2(_wide(), v.y - 28 - 50)


# ---- the list ----

func _items() -> Array:
	var out := []
	match args["tab"]:
		"designs":
			for e in Saves.design_list():
				var h := Core.hull(e["design"]["hull"])
				out.append({"kind": "design", "id": e["id"], "name": e["design"]["name"], "line": "%s, %s scrap" % [h["class"].capitalize(), UI.num(Fleet.price(e["design"]))], "star": e["star"], "data": e["design"]})
		"fleets":
			for e in Fleet.kept():
				var f := Fleet.make(e["fleet"])
				out.append({"kind": "fleet", "id": e["id"], "name": f.name, "line": "%s, %s scrap" % [UI.count(f.ships.size(), "ship"), UI.num(f.cost())], "star": e["star"], "data": e["fleet"]})
		"replays":
			for r in Replays.list():
				var a: Dictionary = r["about"]
				out.append({"kind": "setup", "id": r["id"], "name": a.get("title", "Battle"), "line": "%s. %s" % [DesignSheets.when(r["time"]), a.get("end", "") if a.get("end", "") != "" else a.get("line", "")], "star": a.get("star", false), "keep": a.get("keep", false), "about": a, "time": r["time"]})
	return out.filter(func(x: Dictionary) -> bool: return x["star"]) if _only_stars else out


## Fills the list, and shows the picked one (or the first).
func _fill(show := false) -> void:
	UI.select_tab(_tabs, args["tab"])
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	var all := _items()
	var want: String = args.get("pick", "")
	var found := {}
	for x in all:
		if x["id"] == want: found = x
	if found.is_empty() and not all.is_empty():
		found = all[0]
	for x in all:
		var h := UI.hbox(8)
		var words := UI.vbox(-3)
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var n := UI.label(x["name"], "Head")
		n.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		n.custom_minimum_size.x = 60
		words.add_child(n)
		var l := UI.label(x["line"], "Small", UI.DIM)
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		words.add_child(l)
		h.add_child(words)
		if x["star"]:
			h.add_child(UI.icon("star", 18, UI.YELLOW))
		var b := UI.card(h, func() -> void: _pick(x), "Row")
		b.toggle_mode = true
		b.set_pressed_no_signal(x["id"] == found.get("id", ""))
		b.set_meta("id", x["id"])
		_list.add_child(b)
	if all.is_empty():
		_list.add_child(UI.wrapped({"designs": "No ships of your own yet. Draw one and it shows up here.", "fleets": "No fleets kept yet. Keep one from a skirmish, or open a friend's code.",
			"replays": "No battles yet. Every skirmish, challenge and duel leaves one here."}[args["tab"]] if not _only_stars else "No favourites here yet. Pick something and press \"Make it a favourite\".", "Body", UI.DIM))
		if args["tab"] == "designs" and not _only_stars:
			_list.add_child(UI.button("To the drawing board", func() -> void: App.go("designs")))
	if show and _incoming.is_empty():
		_pick(found)


func _pick(x: Dictionary) -> void:
	_incoming = {}
	_picked = x
	if x.is_empty():
		_show_nothing()
		return
	args["pick"] = x["id"]
	for b in _list.get_children():
		if b is Button:
			b.set_pressed_no_signal(b.get_meta("id") == x["id"])
	if x["kind"] == "setup" and not x.has("data"):
		x["data"] = Replays.setup(x["id"])
		if x["data"].is_empty():
			UI.toast(Saves.error if Saves.newer(x["id"]) else "That battle could not be read. It may be damaged; delete it to tidy up.", "bad")
	_show(x["kind"], x["data"], [])


# ---- the picture ----

func _new_desk(fleets: Array, look := {}) -> void:
	if desk:
		remove_child(desk)
		desk.queue_free()
	look["heads"] = false
	desk = FleetDesk.make(fleets, look)
	desk.offset_left = UI.MARGIN + _wide() + 20
	add_child(desk)
	move_child(desk, 0)


func _show_nothing() -> void:
	_new_desk([Fleet.new()])
	var says := UI.info("Give a ship away", "Pick something on the left to get its code, or open one somebody gave you.")
	says.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	(says.get_meta("body") as Label).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desk.head_row.add_child(says)


## Shows a design, a fleet or a battle, with its words above and what can be done with it below. `notes`: [[kind, sentence]] for something coming in.
func _show(kind: String, data: Dictionary, notes: Array) -> void:
	var tint := UI.YELLOW if not notes.is_empty() or not _incoming.is_empty() else UI.HALYARD
	var title := ""
	var line := ""
	match kind:
		"design":
			var f := Fleet.new()
			f.ships = [{"name": data["name"], "design": data, "id": ""}]
			_new_desk([f], {"ember": [false]})
			var h := Core.hull(data["hull"])
			title = "The %s" % data["name"]
			line = "%s hull, %s. %s scrap. %s" % [h["name"], h["class"], UI.num(Fleet.price(data)), FleetSheets.fittings(data)]
		"fleet":
			var f := Fleet.make(data)
			_new_desk([f], {"ember": [false]})
			title = f.name
			line = "%s, %s scrap." % [UI.count(f.ships.size(), "ship"), UI.num(f.cost())]
		"setup":
			if data.is_empty():
				_new_desk([Fleet.new()])
				title = "Not readable"
				line = "This battle is damaged."
			else:
				var a := Fleet.from_side(data["sides"][0])
				var b := Fleet.from_side(data["sides"][1])
				_new_desk([a, b], {"ember": [data["sides"][0]["faction"] == "ember", data["sides"][1]["faction"] == "ember"], "place": data.get("env", "clear"), "base": data["base"]["tier"] if data.get("base") != null else 0})
				title = "%s against %s" % [a.name, b.name if not b.ships.is_empty() else data["base"]["name"]] if not _incoming.is_empty() else _picked.get("name", "A battle")
				line = Replays.line(data) + "."
				var end: String = _picked.get("about", {}).get("end", "") if _incoming.is_empty() else ""
				if end != "": line += " " + end + "."
				var old := Core.cannot_watch(data)
				if old != "": notes = [["warn", old]]
	var p := UI.slab(tint)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := UI.vbox(3)
	p.add_child(v)
	if not _incoming.is_empty():
		v.add_child(UI.label("In this code", "Small", UI.YELLOW))
	v.add_child(UI.wrapped(title, "Title"))
	v.add_child(UI.wrapped(line, "Small"))
	for n in notes:
		var h := UI.hbox(8)
		h.add_child(UI.icon(n[0], 18, {"ok": UI.GOOD, "warn": UI.BAD, "hint": UI.COMPUTER}.get(n[0], UI.TEXT)))
		h.add_child(UI.wrapped(n[1], "Small", UI.TEXT, 200))
		v.add_child(h)
	desk.head_row.add_child(p)
	if _incoming.is_empty():
		_foot(kind, data)
	else:
		_foot_incoming(kind)


func _foot_row() -> HFlowContainer:
	var p := UI.slab(UI.HALYARD if _incoming.is_empty() else UI.YELLOW)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	desk.foot.add_child(p)
	var row := UI.flow(10)
	p.add_child(row)
	return row


func _foot(kind: String, data: Dictionary) -> void:
	var row := _foot_row()
	var x := _picked
	var old := Core.cannot_watch(data) if kind == "setup" and not data.is_empty() else ""
	if kind == "setup" and not data.is_empty():
		var see := UI.button("Watch", func() -> void: Fights.watch(data, x["name"]), "Go", old)
		see.disabled = old != ""
		row.add_child(see)
	if not data.is_empty() and old == "":
		row.add_child(UI.button("Copy the code", func() -> void: _give(kind, data, false), "Tab" if kind == "setup" else "Go", "Puts it on the clipboard, ready to paste to a friend."))
		row.add_child(UI.button("Save as a file", func() -> void: _give(kind, data, true)))
	match kind:
		"design":
			row.add_child(UI.button("Open on the board", func() -> void: App.go("designer", {"id": x["id"]})))
		"fleet":
			row.add_child(UI.button("Take to a skirmish", func() -> void: Fights.to_skirmish({"mine": data})))
			row.add_child(UI.button("Rename", func() -> void:
				var n := await UI.ask_text("Name this fleet", x["name"], "Name it", 28)
				if n != "":
					Saves.profile["fleets"][x["id"]]["name"] = n
					Saves.touch()
					_fill(true)))
		"setup":
			if not data.is_empty():
				row.add_child(UI.button("Change the fleets", func() -> void: Fights.to_skirmish({"setup": data}), "Tab", "Opens the same battle as a skirmish, dice and all."))
			row.add_child(UI.button("Rename", func() -> void:
				var n := await UI.ask_text("Name this battle", x["name"], "Name it", 40)
				if n != "":
					Replays.change(x["id"], {"title": n, "keep": true})
					_fill(true)))
			if not x.get("keep", false) and not x["star"]:
				row.add_child(UI.button("Keep it", func() -> void:
					Replays.change(x["id"], {"keep": true})
					UI.toast("Kept until you delete it.", "good")
					_fill(true), "Tab", "Recent battles make room for newer ones after a dozen. Kept ones stay."))
	row.add_child(UI.button("No longer a favourite" if x["star"] else "Make it a favourite", func() -> void: _star(x), "Tab", "Favourites come first in every list."))
	row.add_child(UI.button("Delete", func() -> void: _delete(x)))


func _star(x: Dictionary) -> void:
	var on: bool = not x["star"]
	match x["kind"]:
		"design": Saves.star_design(x["id"], on)
		"fleet":
			Saves.profile["fleets"][x["id"]]["star"] = on
			Saves.touch()
		"setup": Replays.change(x["id"], {"star": on, "keep": true})
	args["pick"] = x["id"]
	_fill(true)
	_refocus("No longer a favourite" if on else "Make it a favourite")


func _refocus(words: String) -> void:
	if not Settings.pad:
		return
	for b: Button in desk.foot.find_children("*", "Button", true, false):
		if b.text == words: b.grab_focus()


func _delete(x: Dictionary) -> void:
	if not await UI.confirm("Delete %s?" % x["name"], {"design": "Its kept versions go with it.", "fleet": "The drawings in your library stay.", "setup": "It cannot be watched again."}[x["kind"]], "Delete it", "Keep it", true):
		return
	match x["kind"]:
		"design":
			var gone := Saves.delete_design(x["id"])
			UI.toast("The %s is gone." % x["name"], "info", "Bring it back", func() -> void:
				Saves.profile["designs"][x["id"]] = gone
				Saves.touch()
				if is_inside_tree(): _fill(true))
		"fleet":
			Saves.profile["fleets"].erase(x["id"])
			Saves.touch()
		"setup": Replays.remove(x["id"])
	args.erase("pick")
	_fill(true)
	if Settings.pad:
		_first.grab_focus()


# ---- going out ----

func _give(kind: String, data: Dictionary, as_file: bool) -> void:
	var what := data
	if kind == "fleet":
		what = {"name": data["name"], "ships": data["ships"].map(func(s: Dictionary) -> Dictionary: return {"name": s["name"], "design": s["design"]})}
	var code: Variant = Core.to_code(kind, what)
	if code == null:
		UI.toast(Core.error, "bad")
		return
	if as_file:
		ShareFiles.save(_picked["name"], code, func(words: String, ok: bool) -> void: UI.toast(words, "good" if ok else "bad"))
	else:
		DisplayServer.clipboard_set(code)
		UI.toast("Copied. Paste it anywhere.", "good")


# ---- coming in ----

func _ask_code() -> void:
	var s := UI.sheet("Open a code or a file", "A code starts with SD1. A file ends in .sd1. You can also drop a file on the window.", UI.YELLOW, 900)
	var line := UI.line_edit("", "Paste a code here", 135000)
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.body.add_child(line)
	var said := UI.wrapped(" ", "Body", UI.BAD)
	var try_it := func(t: String) -> void:
		var why := look_inside(t)
		if why == "": s.close()
		else:
			said.text = why
			UI.sound("error")
	line.text_submitted.connect(try_it)
	var row := UI.flow()
	var paste := UI.button("Paste and look inside", func() -> void:
		line.text = DisplayServer.clipboard_get().strip_edges().left(135000)
		try_it.call(line.text), "Go")
	row.add_child(paste)
	row.add_child(UI.button("Look inside", func() -> void: try_it.call(line.text)))
	row.add_child(UI.button("Choose a file", func() -> void:
		ShareFiles.open(func(t: String, why: String) -> void:
			if not is_instance_valid(s) or s.is_queued_for_deletion(): return
			if why != "": said.text = why
			else: try_it.call(t))))
	s.body.add_child(row)
	s.body.add_child(said)
	s.show_up(paste if Settings.pad else line)


func _dropped(files: PackedStringArray) -> void:
	UI.close_sheets()
	for f in files:
		var r := ShareFiles.read(f)
		if r[1] == "" and look_inside(r[0]) == "":
			if files.size() > 1: UI.toast("One at a time: this is %s." % f.get_file())
			return
	var r := ShareFiles.read(files[0])
	UI.toast(r[1] if r[1] != "" else look_inside(r[0]), "bad")


## Why a code was refused, and what to do when another version of the game made it.
func _refused() -> String:
	var why := Core.error
	if why.ends_with("newer version of the game."):
		return why + " Update the game to open it."
	if why.ends_with("different version of the game."):
		return why + " You have version %s; both of you need the same one." % Core.version["game"]
	return why


## Reads a code and shows what is in it, without keeping anything. Returns "" or the plain reason it was refused.
func look_inside(code: String) -> String:
	code = code.strip_edges()
	if code == "":
		return "There is nothing to open yet. Copy a code first."
	var kind := Core.code_kind(code)
	if kind == "":
		return _refused()
	var data: Variant = Core.from_code(kind, code)
	if not data is Dictionary:
		return _refused()
	var notes := notes_on(kind, data)
	_incoming = {"kind": kind, "data": data, "notes": notes}
	for b in _list.get_children():
		if b is Button: b.set_pressed_no_signal(false)
	_show(kind, data, notes)
	UI.sound("contact", -6.0)
	if Settings.pad:
		var f := App.first_focus_in(desk.foot)
		if f: f.grab_focus()
	return ""


## What the player should know before saying yes: [[icon, sentence], ..].
static func notes_on(kind: String, data: Dictionary) -> Array:
	var out := []
	var ships := []
	match kind:
		"design":
			ships = [data]
			var bad := 0
			for p in Core.check(data).get("problems", []):
				if p["severity"] == "error" and bad < 3:
					out.append(["warn", "%s %s" % [p["text"], p["fix"]]])
					bad += 1
			if bad > 0:
				out.push_front(["warn", "It cannot fly yet. You can keep it and finish it."])
			if Saves.design_list().any(func(e: Dictionary) -> bool: return e["design"]["name"] == data["name"]):
				out.append(["hint", "You have a %s already. This one will be called %s." % [data["name"], DesignSheets.copy_name(data["name"])]])
		"fleet":
			ships = data["ships"].map(func(s: Dictionary) -> Dictionary: return s["design"])
			if ships.size() > Fleet.MOST:
				out.append(["warn", "It has %d ships and six can fly together. Only the first six are kept." % ships.size()])
		"setup":
			for s in data["sides"]:
				ships.append_array(s["ships"].map(func(x: Dictionary) -> Dictionary: return x["design"]))
			if not data.get("withdraw", []).is_empty():
				out.append(["hint", "One side withdrew before the end, and will again."])
	var new := []
	for d in ships:
		for p in [Core.hull(d["hull"])] + (d["inside"] + d["outside"]).map(func(x: Dictionary) -> Dictionary: return Core.part(x["part"])):
			if not Saves.unlocked(p) and p["name"] not in new:
				new.append(p["name"])
	if not new.is_empty() and kind != "setup":
		out.append(["hint", "Uses things your yard has not found yet: %s. Fine in a skirmish; the campaign will wait for them." % ", ".join(new.slice(0, 4)).to_lower()])
	if out.is_empty():
		out.append(["ok", "Checked: everything in it is sound."])
	return out


func _foot_incoming(kind: String) -> void:
	var row := _foot_row()
	var data: Dictionary = _incoming["data"]
	if kind == "setup":
		row.add_child(UI.button("Watch", func() -> void: Fights.watch(data, "A shared battle"), "Go"))
	row.add_child(UI.button("Keep it", keep_incoming, "Go" if kind != "setup" else "Tab"))
	if kind == "fleet":
		row.add_child(UI.button("Fight it", func() -> void: Fights.to_skirmish({"theirs": _six(data)}), "TabEmber", "Puts it on the other side in a skirmish."))
	row.add_child(UI.button("Put it aside", func() -> void:
		_incoming = {}
		_fill(true)
		if Settings.pad: _first.grab_focus()))


static func _six(f: Dictionary) -> Dictionary:
	return {"name": f["name"].left(28), "ships": f["ships"].slice(0, Fleet.MOST)}


func keep_incoming() -> void:
	if _incoming.is_empty():
		return
	var data: Dictionary = _incoming["data"]
	var kind: String = _incoming["kind"]
	_incoming = {}
	match kind:
		"design":
			if Saves.design_list().any(func(e: Dictionary) -> bool: return e["design"]["name"] == data["name"]):
				data["name"] = DesignSheets.copy_name(data["name"])
			args["pick"] = Saves.put_design(data)
		"fleet": args["pick"] = Fleet.make(_six(data)).keep()
		"setup": args["pick"] = Replays.keep(data, "%s against %s" % [data["sides"][0]["name"], data["sides"][1]["name"]])
	args["tab"] = {"design": "designs", "fleet": "fleets", "setup": "replays"}[kind]
	_only_stars = false
	UI.toast("Kept.", "good")
	_fill(true)


# ---- the rest ----

func on_back() -> bool:
	if not _incoming.is_empty():
		_incoming = {}
		_fill(true)
		if Settings.pad: _first.grab_focus()
		return true
	return false


func first_focus() -> Control:
	return _first


func hints() -> Array:
	return [["focus_panels", "List or actions"], ["go_back", "Back"]]


func _unhandled_input(e: InputEvent) -> void:
	if UI.top_sheet() or not e.is_action_pressed("focus_panels"):
		return
	get_viewport().set_input_as_handled()
	var f := get_viewport().gui_get_focus_owner()
	if f and _left.is_ancestor_of(f):
		var b := App.first_focus_in(desk.foot)
		if b: b.grab_focus()
	else:
		for b in _list.get_children():
			if b is Button and b.button_pressed:
				b.grab_focus()
				return
		_first.grab_focus()


func music() -> String:
	return "yard"
