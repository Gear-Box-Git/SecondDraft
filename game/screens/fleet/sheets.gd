class_name FleetSheets
extends RefCounted
## The sheets of the fleet desk: one ship, choosing a ship, fleets kept for later. `d` is the FleetDesk.


# ---- one ship ----

static func ship(d: FleetDesk, side: int, i: int) -> void:
	var f: Fleet = d.fleets[side]
	var s: Dictionary = f.ships[i]
	var h := Core.hull(s["design"]["hull"])
	var st := UI.sheet(s["name"], "%s hull, %s. %s scrap." % [h["name"], h["class"], UI.num(Fleet.price(s["design"]))], UI.EMBER if d.ember[side] else UI.HALYARD, 860)
	var row := UI.hbox(24)
	st.body.add_child(row)
	var left := UI.vbox(2)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(left)
	var right := UI.vbox(8)
	right.custom_minimum_size.x = 320 * UI.text_scale()
	row.add_child(right)
	var pic := Thumbs.ship(s["design"], 320 * UI.text_scale(), d.ember[side])
	right.add_child(pic)
	right.add_child(facts(s["design"]))
	for w in d.rules[side].ship(s["design"]):
		var bad := UI.hbox(8)
		bad.add_child(UI.icon("stop", 18, UI.BAD))
		bad.add_child(UI.wrapped(w, "Small"))
		right.add_child(bad)
	var first: Array = [null]
	var add := func(title: String, body: String, act: Callable) -> void:
		var v := UI.vbox(-3)
		v.add_child(UI.label(title, "Head"))
		v.add_child(UI.wrapped(body, "Small", UI.DIM))
		var b := UI.card(v, func() -> void:
			st.close()
			act.call(), "Row")
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		left.add_child(b)
		if first[0] == null: first[0] = b
	var twins := f.sharing(i)
	add.call("Change the drawing", "Opens it on the drawing board%s." % (". All %d ships from this drawing change with it" % twins if twins > 1 else ""), func() -> void: d.draw_ship(side, i))
	if twins > 1 and not d.rules[side].one_design:
		add.call("Change only this one", "The others keep the drawing they have.", func() -> void: d.draw_ship(side, i, true))
	add.call("Send another instead", "Choose a different ship for this place.", func() -> void: choose(d, side, i))
	if f.ships.size() < d.rules[side].ships:
		add.call("One more the same", "Builds a sister from the same drawing.", func() -> void:
			f.add(s["design"], s.get("id", ""), s["name"]))
	add.call("Rename", "The name is on the hull and in the report.", func() -> void:
		var n := await UI.ask_text("Name the ship", s["name"], "Name it", 24)
		if n != "": f.rename(i, n))
	if i > 0:
		add.call("Lead the fleet", "The first ship leads. Others can follow it or shoot what it shoots.", func() -> void: f.lead(i))
	add.call("Leave it at home", "Takes it out of this fleet. The drawing is safe.", func() -> void:
		var gone := f.remove(i)
		UI.toast("%s stays at home." % gone["name"], "info", "Bring it back", func() -> void: f.put_back(i, gone)))
	st.show_up(first[0])


## Somebody else's ship: its numbers and its habits, nothing to change.
static func look(s: Dictionary, ember: bool) -> void:
	var h := Core.hull(s["design"]["hull"])
	var st := UI.sheet(s["name"], "%s hull, %s. %s scrap." % [h["name"], h["class"], UI.num(Fleet.price(s["design"]))], UI.EMBER if ember else UI.HALYARD, 820)
	var row := UI.hbox(24)
	st.body.add_child(row)
	var v := UI.vbox(10)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(v)
	v.add_child(Thumbs.ship(s["design"], 380 * UI.text_scale(), ember))
	v.add_child(UI.wrapped(fittings(s["design"]), "Body"))
	v.add_child(UI.wrapped(habits(s["design"]), "Small", UI.DIM))
	var r := facts(s["design"])
	r.custom_minimum_size.x = 320 * UI.text_scale()
	row.add_child(r)
	var ok := UI.button("Close", st.close, "Go")
	ok.size_flags_horizontal = Control.SIZE_SHRINK_END
	st.body.add_child(ok)
	st.show_up(ok)


## "Large computer, two guns, a missile rack"
static func fittings(design: Dictionary) -> String:
	var n := {}
	for k in DraftRules.kinds(design):
		n[k] = n.get(k, 0) + 1
	var c := {"S": "Small", "M": "Medium", "L": "Large"}
	var o := []
	var main: Variant = Fleet.check(design).get("main")
	if main != null:
		o.append(c.get(Core.part(design["inside"][main]["part"])["size"], "A") + " computer" + (", with a backup" if n.get("computer", 0) > 1 else ", no backup"))
	for k in [["gun", "gun"], ["beam", "beam"], ["missile", "missile rack"], ["pd", "point defence turret"], ["hangar", "hangar"], ["bomb_bay", "bomb bay"], ["booster", "booster"], ["armour", "armour plate"]]:
		if n.get(k[0], 0) > 0:
			o.append(UI.count(n[k[0]], k[1]))
	o.append("shields" if n.get("shield_core", 0) > 0 and n.get("emitter", 0) > 0 else "no shields")
	var line := ", ".join(o) + "."
	return line.left(1).to_upper() + line.substr(1)


static func habits(design: Dictionary) -> String:
	var k: int = Fleet.check(design)["stats"]["orders"]
	if k == 0:
		return "Nobody aboard to give orders to."
	if k == 1:
		return OrderPicture.sentence(design["orders"]["far"])
	if design["orders"]["far"] == design["orders"]["near"]:
		return OrderPicture.sentence(design["orders"]["far"])
	return "Far off: %s Close in: %s" % [OrderPicture.sentence(design["orders"]["far"]), OrderPicture.sentence(design["orders"]["near"])]


## The six numbers worth comparing at a glance.
static func facts(design: Dictionary) -> Control:
	var v := UI.vbox(3)
	var s: Dictionary = Fleet.check(design)["stats"]
	for b in [["Aim", s["aim"] / 100.0, UI.COMPUTER], ["Dodge", s["dodge"] / 100.0, UI.COMPUTER], ["Fire", (s["firepower"][0] + s["firepower"][1] + s["firepower"][2]) / 3.0 / 160.0, UI.HALYARD],
			["Shield", s["shield"] / 300.0, UI.HALYARD], ["Hull", s["hull_strength"] / 1600.0, UI.HALYARD], ["Speed", s["top_speed"] / 34.0, UI.HALYARD]]:
		var r := UI.bar_row(b[0], b[2], 150)
		r.get_meta("bar").value = b[1]
		v.add_child(r)
	return v


# ---- choosing a ship ----

## Opens the chooser. The picked ship joins the fleet, or takes the place of ship `instead`.
static func choose(d: FleetDesk, side: int, instead := -1, tab := "") -> void:
	var f: Fleet = d.fleets[side]
	var rules: DraftRules = d.rules[side]
	var left := rules.scrap - f.cost() + (Fleet.price(f.ships[instead]["design"]) if instead >= 0 else 0)
	var said := rules.words().slice(1) if not rules.is_free() else []
	var sub := ("%s scrap left. " % UI.num(maxi(0, left)) if rules.scrap > 0 else "") + ". ".join(said) + ("." if not said.is_empty() else "")
	var st := UI.sheet("Choose a ship" if instead < 0 else "Instead of %s" % f.ships[instead]["name"], sub, UI.EMBER if d.ember[side] else UI.HALYARD, 1240)
	var take := func(design: Dictionary, id: String) -> void:
		st.close()
		if instead >= 0 and instead < f.ships.size():
			f.swap(instead, design, id)
			d.lineup.focus_ship(side, instead)
		elif f.ships.size() < rules.ships:
			f.add(design, id)
			d.lineup.focus_ship(side, f.ships.size() - 1)
		UI.sound("part_seat_m")
	var mine := Saves.design_list()
	if tab == "":
		tab = "mine" if not mine.is_empty() else "yard"
	var page := UI.vbox(10)
	var show := func(t: String) -> void:
		for c in page.get_children():
			page.remove_child(c)
			c.queue_free()
		match t:
			"mine": _mine(d, page, side, left, mine, take, st)
			"yard": _yard(d, page, side, left, take)
			"draw": _draw(d, page, side, left, take)
			"new": _new(d, page, side, st, instead)
	var tabs := UI.tabs([["mine", "Yours"], ["yard", "The yard's"], ["draw", "Draw me one"], ["new", "Empty hull"]], tab, show, "TabEmber" if d.ember[side] else "Tab")
	st.body.add_child(tabs)
	st.body.add_child(page)
	show.call(tab)
	st.show_up(tabs.get_children().filter(func(b: Button) -> bool: return b.button_pressed)[0])


static func _ship_card(d: FleetDesk, side: int, design: Dictionary, about: String, left: int, act: Callable, star := false, finish := Callable()) -> Button:
	var rules: DraftRules = d.rules[side]
	var why := rules.ship(design)
	var wide := 330.0 * lerpf(1.0, UI.text_scale(), 0.7)
	var v := UI.vbox(1)
	v.custom_minimum_size.x = wide
	var pic := Thumbs.ship(design, wide, d.ember[side])
	v.add_child(pic)
	var top := UI.hbox(8)
	if star:
		top.add_child(UI.icon("star", 18, UI.YELLOW))
	var n := UI.label(design["name"], "Head")
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(n)
	var cost := Fleet.price(design)
	var over := rules.scrap > 0 and cost > left
	top.add_child(UI.label(UI.num(cost), "Num", UI.BAD if over else UI.TEXT))
	v.add_child(top)
	var line: String = about if why.is_empty() else why[0]
	if finish.is_valid():
		line = "Not finished yet. Press to finish it."
	if why.is_empty() and over:
		line = "%s more than you have left." % UI.num(cost - left)
	var l := UI.hbox(6)
	if not why.is_empty() or over:
		l.add_child(UI.icon("stop" if not why.is_empty() else "warn", 16, UI.BAD))
	l.add_child(UI.wrapped(line, "Small", UI.DIM if why.is_empty() else UI.TEXT, 100))
	v.add_child(l)
	if not why.is_empty():
		pic.modulate.a = 0.4
	var b := UI.card(v, func() -> void:
		if why.is_empty(): act.call()
		elif finish.is_valid(): finish.call()
		else: UI.toast(why[0], "bad"), "TabEmber" if d.ember[side] else "Tab")
	UI.tip(b, fittings(design) + "\n" + habits(design), design["name"])
	return b


static func _mine(d: FleetDesk, page: Control, side: int, left: int, mine: Array, take: Callable, st: Sheet) -> void:
	if mine.is_empty():
		page.add_child(UI.info("Nothing drawn yet", "Take one of the yard's, or start from an empty hull."))
		return
	var list := UI.flow(12)
	page.add_child(list)
	for e in mine:
		var des: Dictionary = e["design"]
		var finished: bool = Fleet.check(des).get("buildable", false)
		var h := Core.hull(des["hull"])
		var finish := Callable()
		if not finished and d.library:
			# An unfinished ship is not refused, it is offered to be finished.
			finish = func() -> void:
				st.close()
				d.finish(side, des, e["id"])
		var c := _ship_card(d, side, des, "%s hull, %s" % [h["name"], h["class"]], left, func() -> void: take.call(des, e["id"]), e["star"], finish)
		list.add_child(c)


static func _yard(d: FleetDesk, page: Control, side: int, left: int, take: Callable) -> void:
	var rules: DraftRules = d.rules[side]
	var list := UI.flow(12)
	page.add_child(list)
	var all := Core.stock_designs().filter(func(s: Dictionary) -> bool: return rules.open and not rules.basics or s["unlock"] == null or (not rules.basics and s["unlock"] in Saves.profile["unlocks"]))
	var ok := all.filter(func(s: Dictionary) -> bool: return rules.ship(s["design"]).is_empty())
	var no := all.filter(func(s: Dictionary) -> bool: return not rules.ship(s["design"]).is_empty())
	for s in ok + no:
		list.add_child(_ship_card(d, side, s["design"], s["about"], left, func() -> void: take.call(s["design"], "")))


static func _draw(d: FleetDesk, page: Control, side: int, left: int, take: Callable) -> void:
	var rules: DraftRules = d.rules[side]
	var hulls := rules.hulls()
	if hulls.is_empty():
		page.add_child(UI.info("Nothing to draw", "No hull is allowed under these rules."))
		return
	var row := UI.hbox(28)
	page.add_child(row)
	var ask := UI.vbox(8)
	row.add_child(ask)
	var out := UI.vbox(8)
	out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(out)
	var now := {"hull": hulls[0]["id"], "style": "", "seed": randi() % 100000, "design": {}}
	for h in hulls:
		if h["class"] == "destroyer" and rules.scrap == 0 or (rules.scrap > 0 and FleetDraw.usual_price(h["id"]) <= left and FleetDraw.usual_price(h["id"]) > FleetDraw.usual_price(now["hull"])):
			now["hull"] = h["id"]
			if rules.scrap == 0: break
	var paint := [Callable()]
	out.tree_exited.connect(paint.clear) # it holds itself, and would never be let go
	var styles := UI.vbox(4)
	var hull_line := UI.wrapped("", "Small", UI.DIM, 330 * UI.text_scale())
	var set_styles := func() -> void:
		for c in styles.get_children():
			styles.remove_child(c)
			c.queue_free()
		var list := FleetDraw.styles(Core.hull(now["hull"]), rules)
		if list.is_empty():
			list = [["balanced", "Balanced", ""]]
		now["style"] = list[0][0]
		var blurb := UI.wrapped(list[0][2], "Small", UI.DIM, 330 * UI.text_scale())
		styles.add_child(UI.label("Style", "Small", UI.DIM))
		styles.add_child(UI.stepper(list.map(func(x: Array) -> Array: return [x[0], x[1]]), list[0][0], func(id: String) -> void:
			now["style"] = id
			for x in list:
				if x[0] == id: blurb.text = x[2]
			paint[0].call(), 330 * UI.text_scale()))
		styles.add_child(blurb)
		hull_line.text = Core.hull(now["hull"])["blurb"]
	paint[0] = func() -> void:
		for c in out.get_children():
			out.remove_child(c)
			c.queue_free()
		var des := FleetDraw.one(now["hull"], now["style"], now["seed"], rules)
		now["design"] = des
		if des.is_empty():
			out.add_child(UI.wrapped("The yard cannot draw that one under these rules. Try another hull or style.", "Head", UI.BAD))
			return
		out.add_child(Thumbs.ship(des, 560 * lerpf(1.0, UI.text_scale(), 0.4), d.ember[side]))
		var cost := Fleet.price(des)
		var head := UI.hbox(14)
		head.add_child(UI.label(des["name"], "Title"))
		head.add_child(UI.label("%s scrap" % UI.num(cost), "Num", UI.BAD if rules.scrap > 0 and cost > left else UI.TEXT))
		out.add_child(head)
		out.add_child(UI.wrapped(fittings(des), "Small"))
		out.add_child(UI.wrapped(habits(des), "Small", UI.DIM))
	ask.add_child(UI.label("Hull", "Small", UI.DIM))
	var first := UI.stepper(hulls.map(func(h: Dictionary) -> Array: return [h["id"], "%s, %s" % [h["name"], h["class"]]]), now["hull"], func(id: String) -> void:
		now["hull"] = id
		set_styles.call()
		paint[0].call(), 330 * UI.text_scale())
	ask.add_child(first)
	ask.add_child(hull_line)
	ask.add_child(styles)
	ask.add_child(UI.spacer(6))
	ask.add_child(UI.button("Draw another", func() -> void:
		now["seed"] = randi() % 100000
		paint[0].call(), "Tab", "Same hull, same style, other ideas."))
	ask.add_child(UI.button("Take this one", func() -> void:
		if now["design"].is_empty(): UI.sound("error")
		else: take.call(now["design"], ""), "GoEmber" if d.ember[side] else "Go"))
	set_styles.call()
	paint[0].call()


static func _new(d: FleetDesk, page: Control, side: int, st: Sheet, instead: int) -> void:
	page.add_child(UI.label("Pick a hull and draw it yourself. It joins the fleet when you come back.", "Body"))
	page.add_child(HullPicker.make("", func(id: String) -> void:
		st.close()
		if instead >= 0:
			d.fleets[side].remove(instead)
		d.draw_new(side, id), d.rules[side]))


# ---- fleets kept for later ----

## A kept fleet takes the place of the one on the page, which can be had back.
static func instead(f: Fleet, k: Fleet) -> void:
	var before := f.data()
	f.become(k)
	UI.toast("%s: %s." % [k.name, UI.count(k.ships.size(), "ship")], "good", "Undo" if not before["ships"].is_empty() else "", func() -> void: f.become(Fleet.make(before)))


static func shelf(d: FleetDesk, side: int) -> void:
	var f: Fleet = d.fleets[side]
	var st := UI.sheet("Your fleets", "Keep a line-up for another day, or call one up.", UI.EMBER if d.ember[side] else UI.HALYARD, 900)
	var first: Control = null
	# In a duel the shelf only gives: what goes on it would be there for the other player to see.
	if d.library and not f.ships.is_empty():
		first = UI.button("Keep this one as \"%s\"" % f.name, func() -> void:
			var n := await UI.ask_text("Name this fleet", f.name, "Keep it", 28)
			if n != "":
				f.name = n
				f.keep()
				f.changed.emit()
				st.close()
				UI.toast("%s is on the shelf." % n, "good"), "Go")
		first.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		st.body.add_child(first)
	var all := Fleet.kept()
	if all.is_empty():
		st.body.add_child(UI.label("No fleets kept yet.", "Body", UI.DIM))
		if first == null:
			first = UI.button("Close", st.close)
			first.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			st.body.add_child(first)
	for e in all:
		var k: Fleet = Fleet.make(e["fleet"])
		var why: Array = d.rules[side].fleet(k)
		var p := UI.slab()
		var h := UI.hbox(12)
		p.add_child(h)
		if e["star"]:
			h.add_child(UI.icon("star", 20, UI.YELLOW))
		var v := UI.vbox(-2)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_child(UI.label(k.name, "Head"))
		v.add_child(UI.wrapped("%s, %s scrap. %s" % [UI.count(k.ships.size(), "ship"), UI.num(k.cost()), ", ".join(k.ships.map(func(s: Dictionary) -> String: return s["name"]))], "Small", UI.DIM))
		if not why.is_empty():
			v.add_child(UI.wrapped(why[0], "Small", UI.BAD))
		h.add_child(v)
		var use := UI.button("Send these", func() -> void:
			st.close()
			instead(f, k), "Chip")
		h.add_child(use)
		if d.library: h.add_child(UI.button("Delete", func() -> void:
			if await UI.confirm("Delete %s?" % k.name, "The drawings in your library stay.", "Delete it", "Keep it", true):
				Saves.profile["fleets"].erase(e["id"])
				Saves.touch()
				st.close()
				shelf(d, side), "Chip"))
		st.body.add_child(p)
		if first == null:
			first = use
	st.show_up(first)
