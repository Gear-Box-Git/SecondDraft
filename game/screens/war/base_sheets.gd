class_name BaseSheets
extends RefCounted
## What opens over a base: drawings to build from, ships and squads, and the shelves.


static func _k(w: Node, kind: String) -> String:
	return kind + ("Ember" if w.we_ember else "")


# ---- building ----

static func build(w: Node, id: int, tab := "") -> void:
	var b: Dictionary = w.own_base(id)
	if tab == "":
		tab = "mine" if Saves.design_list().any(func(e: Dictionary) -> bool: return Core.check(e["design"]).get("buildable", false)) else "yard"
	var s := UI.sheet("Build a ship", "%s has %s scrap. Parts already on the shelf cost nothing." % [b["name"], UI.num(b["stock"]["scrap"])], w.ours, 1080)
	var list := UI.flow(12)
	var fill := func(which: String) -> void:
		for c in list.get_children():
			list.remove_child(c)
			c.queue_free()
		var all := []
		if which == "yard":
			for x in Core.stock_designs():
				if x["unlock"] == null or x["unlock"] in w.view["unlocked"]:
					all.append([x["design"], x["about"], ""])
		else:
			for e in Saves.design_list():
				all.append([e["design"], "", e["id"]])
		for x in all:
			list.add_child(_design_card(w, s, b, x[0], x[1], x[2]))
		if all.is_empty():
			list.add_child(UI.wrapped("Nothing drawn yet. Start a new ship, or take one of the yard's.", "Body", UI.DIM, 500))
	var top := UI.flow(10)
	top.add_child(WarSheets.in_row(UI.tabs([["mine", "Your drawings"], ["yard", "The yard's drawings"]], tab, fill, _k(w, "Tab"))))
	top.add_child(UI.button("New ship", func() -> void:
		s.close()
		var h := UI.sheet("Pick a hull", "The drawing board opens with these shelves in view.", w.ours, 1140)
		h.body.add_child(HullPicker.make("", func(hull: String) -> void:
			h.close()
			w.to_drawing_board(b, Core.new_design(Core.ship_name([]), hull))))
		h.show_up(), _k(w, "Go")))
	s.body.add_child(top)
	s.body.add_child(list)
	fill.call(tab)
	s.show_up()


static func _design_card(w: Node, s: Sheet, b: Dictionary, d: Dictionary, about: String, id: String) -> Control:
	var p := UI.slab(w.ours)
	p.custom_minimum_size.x = 318 * UI.text_scale()
	var v := UI.vbox(3)
	p.add_child(v)
	var h := Core.hull(d["hull"])
	var top := UI.hbox(10)
	var t := UI.vbox(-2)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.add_child(UI.label(d["name"], "Head"))
	t.add_child(UI.label("%s %s" % [h["name"], h["class"]], "Small", UI.DIM))
	top.add_child(t)
	top.add_child(HullShape.make(d["hull"], w.ours))
	v.add_child(top)
	if about != "":
		v.add_child(UI.wrapped(about, "Small", UI.DIM, 280 * UI.text_scale()))
	var q := Core.war_quote(0, b["id"], d)
	var why: String = Core.error if q.is_empty() else q["problem"]
	if not q.is_empty():
		v.add_child(UI.label("%s scrap, ready in %s" % [UI.num(ceilf(q["scrap"])), UI.clock(q["seconds"])], "Small", UI.TEXT if q["scrap"] <= q["have"] else UI.BAD))
	if why != "":
		v.add_child(UI.wrapped(why, "Small", UI.BAD, 280 * UI.text_scale()))
	v.add_child(UI.spacer(4))
	var row := UI.hbox(8)
	var go := UI.button("Build", func() -> void:
		if w.command({"c": "build", "base": b["id"], "design": d, "name": ""}):
			UI.sound("mount_bolt")
			s.close()
			if w.base_view:
				w.base_view.started(), _k(w, "Chip"))
	go.disabled = why != ""
	row.add_child(go)
	row.add_child(UI.button("Change it first", func() -> void:
		s.close()
		var n: Dictionary = d.duplicate(true)
		w.to_drawing_board(b, n, -1, "outside", id), _k(w, "Chip")))
	v.add_child(row)
	return p


# ---- ships and squads ----

static func ships(w: Node, id: int) -> void:
	var b: Dictionary = w.own_base(id)
	var s := UI.sheet("Ships and squads", "Choose ships, then say where they go. A squad holds six, and there can be five squads.", w.ours, 940)
	var picked := {}
	var tools := UI.flow(8)
	var body := UI.vbox(10)
	var fill := [Callable()]
	s.tree_exited.connect(fill.clear) # it holds itself, and would never be let go
	var act := func(c: Dictionary) -> void:
		if w.command(c):
			picked.clear()
			UI.sound("confirm")
			fill[0].call()
	var show_tools := func() -> void:
		for c in tools.get_children():
			tools.remove_child(c)
			c.queue_free()
		var ids := picked.keys()
		var n := ids.size()
		if n == 0:
			tools.add_child(UI.label("Nothing chosen", "Body", UI.DIM))
			return
		tools.add_child(UI.label("%s chosen:" % UI.count(n, "ship"), "Body"))
		tools.add_child(UI.button("New squad", func() -> void: act.call({"c": "form_squad", "base": id, "ships": ids, "name": "", "into": null}), _k(w, "Go")))
		for q in w.view["squads"]:
			if q["docked"] == id and not q["locked"] and not ids.all(func(i: int) -> bool: return q["ships"].any(func(x: Dictionary) -> bool: return x["id"] == i)):
				tools.add_child(UI.button("Into %s" % q["name"], func() -> void: act.call({"c": "form_squad", "base": id, "ships": ids, "name": "", "into": q["id"]}), _k(w, "Tab")))
		if n == 1:
			var x: Dictionary = picked[ids[0]]
			tools.add_child(UI.button("Refit", func() -> void:
				s.close()
				w.to_drawing_board(w.own_base(id), w.base_view._drawing(x["design"]).duplicate(true), x["id"]), _k(w, "Tab"), "Change its parts on the drawing board. The hull stays."))
			if w.own_base(id)["berth"].any(func(y: Dictionary) -> bool: return y["id"] == x["id"]):
				tools.add_child(UI.button("Take apart", func() -> void:
					if await UI.confirm("Take %s apart?" % x["name"], "Its good parts go on the shelves, with some scrap. The ship is gone.", "Take it apart", "Keep it", true):
						act.call({"c": "dismantle", "base": id, "ship": x["id"]}), _k(w, "Tab")))
	fill[0] = func() -> void:
		var had := _focus_at(body)
		for c in body.get_children():
			body.remove_child(c)
			c.queue_free()
		var now: Dictionary = w.own_base(id)
		if now.is_empty():
			s.close()
			return
		var groups := [["Waiting in the berth", now["berth"], null]]
		for q in w.view["squads"]:
			if q["docked"] == id:
				groups.append([q["name"], q["ships"], q])
		for g in groups:
			if g[1].is_empty():
				continue
			var head := UI.hbox(10)
			var l := UI.label(g[0], "Title", w.ours)
			head.add_child(l)
			if g[2] != null:
				var q: Dictionary = g[2]
				head.add_child(UI.label("follows its own course" if q["locked"] else "%d of 6" % q["ships"].size(), "Small", UI.DIM))
				head.add_child(UI.spacer())
				if not q["locked"]:
					head.add_child(UI.button("Send out", func() -> void:
						s.close()
						w.close_base()
						w.choose(q["id"])
						UI.toast("Right-click where %s should go." % q["name"] if not Settings.pad else "Point where %s should go and press %s." % [q["name"], Glyph.named("map_order")]), _k(w, "Chip")))
					head.add_child(UI.button("Rename", func() -> void:
						var n := await UI.ask_text("Name of the squad", q["name"], "Rename", 24)
						if n != "":
							act.call({"c": "rename", "squad": q["id"], "name": n}), _k(w, "Chip")))
					head.add_child(UI.button("Break up", func() -> void: act.call({"c": "disband", "squad": q["id"]}), _k(w, "Chip"), "Its ships go to the berth."))
			body.add_child(head)
			for x in g[1]:
				var locked: bool = g[2] != null and g[2]["locked"]
				var c := UI.card(WarSheets.ship_row(w, x), Callable(), "Row")
				c.toggle_mode = true
				c.disabled = locked
				c.set_pressed_no_signal(picked.has(x["id"]))
				c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				c.toggled.connect(func(on: bool) -> void:
					if on:
						picked[x["id"]] = x
					else:
						picked.erase(x["id"])
					show_tools.call())
				# A chosen row lights up; its words stay light.
				c.toggled.connect(func(_on: bool) -> void:
					for n: Node in (c.get_meta("ink") as Control).find_children("*", "Label", true, false):
						n.remove_theme_color_override("font_color"))
				body.add_child(c)
		if body.get_child_count() == 0:
			body.add_child(UI.label("No ships here just now.", "Body", UI.DIM))
		show_tools.call()
		if had >= 0:
			var f := App.first_focus_in(body)
			if f:
				f.grab_focus.call_deferred()
	s.body.add_child(tools)
	s.body.add_child(HSeparator.new())
	s.body.add_child(body)
	fill[0].call()
	s.show_up(App.first_focus_in(body))
	if not b["berth"].is_empty():
		Hints.once("base_form", "Out of the berth", "Choose the new ships and press New squad, or add them to one that is docked here.", null)


static func _focus_at(b: Node) -> int:
	var f := b.get_viewport().gui_get_focus_owner() if b.is_inside_tree() else null
	return 0 if f and b.is_ancestor_of(f) else -1


# ---- the shelves ----

static func stock(w: Node, id: int) -> void:
	var b: Dictionary = w.own_base(id)
	var s := UI.sheet("Stock at %s" % b["name"], "", w.ours, 860)
	var body := UI.vbox(8)
	s.body.add_child(body)
	var fill := [Callable()]
	s.tree_exited.connect(fill.clear) # it holds itself, and would never be let go
	fill[0] = func() -> void:
		for c in body.get_children():
			body.remove_child(c)
			c.queue_free()
		var now: Dictionary = w.own_base(id)
		var st: Dictionary = now["stock"]
		body.add_child(UI.label("Scrap %s, fuel %s, ammo %s" % [UI.num(st["scrap"]), UI.num(st["fuel"]), UI.num(st["ammo"])], "Title"))
		for q in w.view["squads"]:
			if q["docked"] == id and q["cargo_room"] > 0.0 and not q["locked"]:
				_hauler(w, id, q, st, body, fill[0])
		body.add_child(HSeparator.new())
		if st["parts"].is_empty():
			body.add_child(UI.wrapped("No spare parts. Wrecks bring them in, and so does taking a ship apart.", "Body", UI.DIM))
			return
		body.add_child(UI.label("Parts melt down to a little over half their scrap.", "Small", UI.DIM))
		for p in st["parts"]:
			var n: int = st["parts"][p]
			var h := UI.hbox(10)
			var c := Core.part(p)
			var l := UI.label(c.get("name", p), "Body")
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			h.add_child(l)
			h.add_child(UI.label("%d" % n, "Num"))
			for k in ([1, n] if n > 1 else [1]):
				h.add_child(UI.button(("Melt %s" % ("one" if k == 1 else "all")) + ", %d scrap" % roundi(c.get("scrap", 0) * 0.6 * k), func() -> void:
					if w.command({"c": "melt", "base": id, "part": p, "n": k}):
						UI.sound("part_remove")
						fill[0].call(), _k(w, "Chip")))
			body.add_child(h)
	fill[0].call()
	s.show_up()


## Loading by hand: how much of each goes aboard.
static func _hauler(w: Node, id: int, q: Dictionary, st: Dictionary, body: Control, again: Callable) -> void:
	var c: Dictionary = q["cargo"]
	var used: float = c["scrap"] * 0.4 + c["fuel"] * 0.6 + c["ammo"] * 0.2
	for k in c["parts"]:
		used += Core.part(k).get("scrap", 0) * 0.4 * c["parts"][k]
	var room: float = maxf(0.0, q["cargo_room"] - used)
	var head := UI.bar_row("%s: hold" % q["name"], w.ours, 220)
	head.get_meta("bar").value = used / maxf(1.0, q["cargo_room"])
	body.add_child(head)
	var want := {"scrap": 0.0, "fuel": 0.0, "ammo": 0.0}
	for k in [["scrap", 0.4], ["fuel", 0.6], ["ammo", 0.2]]:
		var most := minf(st[k[0]], room / k[1])
		if most < 10.0:
			continue
		var h := UI.hbox(10)
		var l := UI.label("Load %s" % k[0], "Body")
		l.custom_minimum_size.x = 140 * UI.text_scale()
		h.add_child(l)
		var sl := UI.slider(0.0, 0.0, floorf(most / 10.0) * 10.0, 10.0, func(x: float) -> void:
			want[k[0]] = x
			var u: float = used + want["scrap"] * 0.4 + want["fuel"] * 0.6 + want["ammo"] * 0.2
			head.get_meta("bar").next = clampf(u / maxf(1.0, q["cargo_room"]), 0.0, 1.0), func(x: float) -> String: return UI.num(x))
		h.add_child(sl)
		body.add_child(h)
	var row := UI.hbox(8)
	row.add_child(UI.button("Load it", func() -> void:
		if w.command({"c": "load", "squad": q["id"], "stock": {"scrap": want["scrap"], "fuel": want["fuel"], "ammo": want["ammo"], "parts": {}}}):
			UI.sound("confirm")
			UI.toast("Loaded. Send %s to another base to put it ashore." % q["name"], "good")
			again.call(), _k(w, "Chip")))
	for o in w.view["bases"]:
		if o["id"] != id:
			row.add_child(UI.button("Run stock to %s, back and forth" % o["name"], func() -> void:
				if w.give({"k": "haul", "from": id, "to": o["id"], "repeat": true}, null, q["id"]):
					UI.toast("%s will keep bringing stock to %s." % [q["name"], o["name"]], "good"), _k(w, "Chip")))
	body.add_child(row)
