class_name DesignSheets
extends RefCounted
## The sheets that open over the drawing board. Each takes the designer screen as `d`.

const POWER_WORDS := {"computer": ["Computer", "Without it the ship drifts."], "shields": ["Shields", "Cores and emitters."], "weapons": ["Weapons", "Guns, beams, racks and point defence."],
	"engines": ["Engines", "Engines and boosters."], "repair": ["Repair drones", "Mending and fire-fighting."], "sensors": ["Sensors", "Sight and steadier aim."]}


# ---- auto-fill ----

static func autofill(d: Control) -> void:
	d.cancel_held(true)
	var m: DesignModel = d.model
	var s := UI.sheet("Fill the rest", "Choose a style. What you placed stays where it is.", UI.HALYARD, 1080)
	var row := UI.hbox(24)
	s.body.add_child(row)
	var left := UI.vbox(8)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(left)
	var right := UI.vbox(8)
	right.custom_minimum_size.x = 330 * UI.text_scale()
	row.add_child(right)
	var what := UI.label("", "Head")
	right.add_child(what)
	var nums := NumbersPanel.make(true)
	right.add_child(nums)
	var fresh := [false]
	var made := {}
	var cls: String = m.hull()["class"]
	var chosen := [""]
	var make := func(style: String) -> Dictionary:
		var key := style + str(fresh[0])
		if not made.has(key):
			var base: Dictionary = m.design.duplicate(true)
			if fresh[0]:
				base = Core.new_design(m.design["name"], m.design["hull"])
			made[key] = _keep_to(m, Core.autofill(base, style, m.unlocks()), base)
		return made[key] if made[key] else m.design
	var look := func(st: Dictionary) -> void:
		chosen[0] = st["id"]
		what.text = st["name"] + " would give"
		nums.show_check(m.check, Core.check(make.call(st["id"])))
	var styles := Core.styles().filter(func(x: Dictionary) -> bool: return x["for"] == null or x["for"] == cls)
	styles.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["for"] != null and b["for"] == null)
	var first: Button = null
	for st in styles:
		var v := UI.vbox(-2)
		v.add_child(UI.label(st["name"], "Head"))
		v.add_child(UI.label(st["blurb"], "Small", UI.DIM))
		var b := UI.card(v, func() -> void:
			var filled: Dictionary = make.call(st["id"])
			s.close()
			if filled == m.design:
				UI.toast("There is no room for anything more.")
				return
			var n: int = filled["inside"].size() + filled["outside"].size() - (0 if fresh[0] else m.design["inside"].size() + m.design["outside"].size())
			m.replace_all("Filled as %s" % st["name"].to_lower(), filled)
			UI.sound("part_seat_l")
			d.view.shake(0.8)
			UI.toast("Added %s." % UI.count(n, "part"), "good", "Undo", d._undo), "Tab")
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.mouse_entered.connect(look.bind(st))
		b.focus_entered.connect(look.bind(st))
		left.add_child(b)
		if first == null:
			first = b
	var opt := UI.hbox()
	opt.add_child(UI.label("Start from"))
	opt.add_child(UI.stepper([[false, "What I have placed"], [true, "An empty hull"]], false, func(v: bool) -> void:
		fresh[0] = v
		for st in styles:
			if st["id"] == chosen[0]:
				look.call(st), 300))
	s.body.add_child(opt)
	look.call(styles[0])
	s.show_up(first)


## What auto-fill added, less anything the rules here forbid. Parts the player placed are never touched.
static func _keep_to(m: DesignModel, filled: Variant, base: Dictionary) -> Variant:
	if m.rules == null or filled == null:
		return filled
	var most: int = m.rules.computers
	for i in range(filled["inside"].size() - 1, base["inside"].size() - 1, -1):
		var p := Core.part(filled["inside"][i]["part"])
		if m.rules.part(p) != "" or (p["kind"] == "computer" and most > 0 and DraftRules.kinds(filled).count("computer") > most):
			DesignModel.take_out(filled, i)
	filled["outside"] = filled["outside"].filter(func(o: Dictionary) -> bool: return o in base["outside"] or m.rules.part(Core.part(o["part"])) == "")
	return filled


# ---- orders ----

static func orders(d: Control) -> void:
	d.cancel_held(true)
	var m: DesignModel = d.model
	var n: int = m.check["stats"]["orders"]
	var sub: String = {0: "No computer yet: fit one and it will follow these.", 1: "A small computer follows one order at every range.",
		2: "A medium computer follows two orders: one far off, one close in.", 3: "A large computer follows three orders, and one \"if\"."}[n]
	var s := UI.sheet("Orders", sub, UI.COMPUTER, 1340 if n == 3 else 1180)
	var work := {"o": m.design["orders"].duplicate(true)}
	var bands: Array = {0: [["far", "At every range", ""]], 1: [["far", "At every range", ""]],
		2: [["far", "Far off", "Beyond 130"], ["near", "Close in", "Under 130"]],
		3: [["far", "Far off", "Beyond 180"], ["middle", "Middle", "90 to 180"], ["near", "Close in", "Under 90"]]}[n]
	var row := UI.hbox(16)
	var first: Control = null
	for b in bands:
		var col := _order_column(work["o"], b[0], b[1], b[2], n)
		row.add_child(col[0])
		if first == null:
			first = col[1]
	if n < 3 and n > 0:
		var more := UI.vbox(6)
		more.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		more.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		more.add_child(UI.wrapped("A %s computer can follow %s." % ["medium" if n == 1 else "large", "two orders" if n == 1 else "three, and an \"if\""], "Small", UI.DIM, 180))
		row.add_child(more)
	s.body.add_child(row)
	if n == 3:
		s.body.add_child(_condition(work["o"]))
	s.foot.visible = true
	s.foot.add_child(UI.button("Leave as it was", s.close))
	s.foot.add_child(UI.button("Give these orders", func() -> void:
		s.close()
		if work["o"] != m.design["orders"]:
			m.step("Changed the orders", func(x: Dictionary) -> void: x["orders"] = work["o"])
			UI.toast("Orders understood.", "good"), "GoComputer"))
	s.show_up(first)


static func _order_column(orders: Dictionary, key: String, title: String, range_words: String, n: int) -> Array:
	var p := UI.slab(UI.COMPUTER)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := UI.vbox(8)
	p.add_child(v)
	var head := UI.hbox()
	head.add_child(UI.label(title, "Title"))
	var r := UI.label(range_words, "Small", UI.DIM)
	r.size_flags_vertical = Control.SIZE_SHRINK_END
	head.add_child(r)
	v.add_child(head)
	var pic := OrderPicture.new()
	pic.order = orders[key]
	pic.band = key if n > 1 else "all"
	pic.bands = n
	v.add_child(pic)
	var words := UI.wrapped(OrderPicture.sentence(orders[key]), "Small", UI.TEXT, 200)
	var first: Control = null
	for f in [["movement", "Move", OrderPicture.MOVES], ["target", "Shoot at", OrderPicture.TARGETS], ["fire", "Weapons", OrderPicture.FIRES]]:
		v.add_child(UI.label(f[1], "Small", UI.DIM))
		var st := UI.stepper(f[2], orders[key][f[0]], func(id: String) -> void:
			orders[key][f[0]] = id
			words.text = OrderPicture.sentence(orders[key])
			pic.queue_redraw(), 280)
		v.add_child(st)
		if first == null:
			first = st
	v.add_child(words)
	return [p, first]


static func _condition(orders: Dictionary) -> Control:
	var p := UI.slab(UI.EMBER)
	var v := UI.vbox(8)
	p.add_child(v)
	var h := UI.flow()
	v.add_child(h)
	h.add_child(UI.label("But if", "Title"))
	var words := UI.wrapped("", "Small")
	var parts := []
	var paint := func() -> void:
		var on: bool = orders["condition"] != null
		for q in parts:
			q.visible = on
		words.text = OrderPicture.sentence(orders["condition"][1]) if on else "Carry on as above, whatever happens."
	h.add_child(UI.stepper([[null, "nothing special"]] + OrderPicture.WHENS, orders["condition"][0] if orders["condition"] != null else null, func(id: Variant) -> void:
		if id == null:
			orders["condition"] = null
		else:
			orders["condition"] = [id, orders["condition"][1] if orders["condition"] != null else {"movement": "keep_away", "target": "nearest", "fire": "fire_all"}]
		paint.call(), 290))
	for f in [["movement", OrderPicture.MOVES], ["target", OrderPicture.TARGETS], ["fire", OrderPicture.FIRES]]:
		var now: String = orders["condition"][1][f[0]] if orders["condition"] != null else {"movement": "keep_away", "target": "nearest", "fire": "fire_all"}[f[0]]
		var st := UI.stepper(f[1], now, func(id: String) -> void:
			orders["condition"][1][f[0]] = id
			paint.call(), 260)
		parts.append(st)
		h.add_child(st)
	v.add_child(words)
	paint.call()
	return p


# ---- shutdown list ----

static func power(d: Control) -> void:
	d.cancel_held(true)
	var m: DesignModel = d.model
	var st: Dictionary = m.check["stats"]
	var s := UI.sheet("Shutdown list", "When generators and batteries both run short, things are switched off from the bottom up.", UI.EMBER, 760)
	var order: Array = m.design["power_order"].duplicate()
	var use := group_use(m.design, m.check.get("main"))
	var list := UI.vbox(6)
	s.body.add_child(UI.label("Kept on longest", "Small", UI.DIM))
	s.body.add_child(list)
	s.body.add_child(UI.label("Switched off first", "Small", UI.DIM))
	var spare: float = st["power_made"] - st["power_used"]
	s.body.add_child(UI.wrapped("This ship makes %d and uses %d with everything running, so nothing need go off unless a generator is lost." % [st["power_made"], st["power_used"]] if spare >= 0
		else "This ship is %d short with everything running. Batteries cover that for %d seconds, then the bottom of the list goes dark." % [roundi(-spare), roundi(st["power_lasts"])], "Small", UI.TEXT if spare >= 0 else UI.EMBER))
	var paint := [Callable()]
	s.tree_exited.connect(paint.clear) # it holds itself, and would never be let go
	paint[0] = func(focus_at: int, focus_up: bool) -> void:
		for c in list.get_children():
			list.remove_child(c)
			c.queue_free()
		for i in order.size():
			var g: String = order[i]
			var p := UI.slab()
			var h := UI.hbox(12)
			p.add_child(h)
			h.add_child(UI.label(str(i + 1), "Title", UI.DIM))
			var v := UI.vbox(-2)
			v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			v.add_child(UI.label(POWER_WORDS[g][0], "Head"))
			v.add_child(UI.label(POWER_WORDS[g][1], "Small", UI.DIM))
			h.add_child(v)
			h.add_child(UI.label("uses %d" % roundi(use[g]), "Num", UI.DIM if use[g] == 0 else UI.TEXT))
			for step in [[-1, "up", "Keep on longer"], [1, "down", "Switch off sooner"]]:
				var b := UI.card(UI.icon(step[1], 20), func() -> void:
					var j: int = i + step[0]
					var t: String = order[i]
					order[i] = order[j]
					order[j] = t
					paint[0].call(j, step[0] < 0), "Chip", step[2])
				b.disabled = i + step[0] < 0 or i + step[0] >= order.size()
				h.add_child(b)
				if i == focus_at and (step[0] < 0) == focus_up and not b.disabled:
					b.grab_focus.call_deferred()
			list.add_child(p)
	paint[0].call(-1, true)
	var foot := UI.hbox()
	foot.alignment = BoxContainer.ALIGNMENT_END
	foot.add_child(UI.button("Usual order", func() -> void:
		order.assign(["computer", "weapons", "shields", "engines", "repair", "sensors"])
		paint[0].call(-1, true)))
	foot.add_child(UI.button("Keep this order", func() -> void:
		s.close()
		if order != m.design["power_order"]:
			m.step("Changed the shutdown list", func(x: Dictionary) -> void: x["power_order"] = order), "Go"))
	s.body.add_child(foot)
	s.show_up()


static func group_use(design: Dictionary, main: Variant) -> Dictionary:
	var use := {"computer": 0.0, "shields": 0.0, "weapons": 0.0, "engines": 0.0, "repair": 0.0, "sensors": 0.0}
	var group := {"computer": "computer", "shield_core": "shields", "emitter": "shields", "gun": "weapons", "beam": "weapons", "pd": "weapons", "missile": "weapons",
		"hangar": "weapons", "bomb_bay": "weapons", "engine": "engines", "booster": "engines", "repair": "repair", "sensor": "sensors"}
	for i in design["inside"].size():
		var k := Core.part(design["inside"][i]["part"])
		if group.has(k["kind"]) and (k["kind"] != "computer" or i == main):
			use[group[k["kind"]]] += k["draw"]
	for o in design["outside"]:
		var k := Core.part(o["part"])
		if group.has(k["kind"]):
			use[group[k["kind"]]] += k["draw"]
	return use


# ---- computers ----

static func computers(d: Control) -> void:
	d.cancel_held(true)
	var m: DesignModel = d.model
	var s := UI.sheet("How smart is this ship?", "The computer aims, dodges and flies. If the main one is hit, the best backup takes over.", UI.COMPUTER, 1100)
	var row := UI.hbox(18)
	for id in ["computer_s", "computer_m", "computer_l"]:
		var k := Core.part(id)
		var p := UI.slab(UI.COMPUTER)
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var v := UI.vbox(4)
		p.add_child(v)
		var pic := Thumbs.rect(id, 130)
		pic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		v.add_child(pic)
		v.add_child(UI.label(k["name"], "Title"))
		v.add_child(UI.label(UI.count(k["w"] * k["d"], "square")))
		for b in [["Aim", k["aim"] / 100.0], ["Dodge", k["dodge"] / 100.0], ["Manoeuvre", k["manoeuvre"] / 100.0], ["Power use", k["draw"] / 38.0]]:
			var r := UI.bar_row(b[0], UI.COMPUTER, 130)
			r.get_meta("bar").value = b[1]
			v.add_child(r)
		v.add_child(UI.label("Follows " + UI.count(k["orders"], "order") + (" and an \"if\"" if k["orders"] == 3 else "")))
		row.add_child(p)
	s.body.add_child(row)
	var fitted := []
	for i in m.design["inside"].size():
		if Core.part(m.design["inside"][i]["part"])["kind"] == "computer":
			fitted.append(i)
	var first: Control = null
	if fitted.is_empty():
		s.body.add_child(UI.label("None fitted yet.", "Head", UI.EMBER))
		first = UI.button("Fit one", func() -> void:
			s.close()
			if d.view.is_outside():
				d.set_mode(d._roomiest())
			d.picker.choose("computer")
			d.picker.focus_cards(), "GoComputer")
		s.body.add_child(first)
	else:
		s.body.add_child(UI.label("On this ship", "Head"))
		var list := UI.flow()
		for i in fitted:
			var p: Dictionary = m.design["inside"][i]
			var main: bool = m.check["main"] == i
			var v := UI.vbox(-2)
			v.add_child(UI.label(Core.part(p["part"])["name"], "Head"))
			v.add_child(UI.label("%s deck. %s" % [m.hull()["decks"][p["deck"]]["name"], "Flies the ship" if main else "Backup. Press to make it the main one"], "Small"))
			var b := UI.card(v, func() -> void:
				if not main:
					m.set_main(i)
					UI.toast("The %s now flies the ship." % Core.part(p["part"])["name"].to_lower(), "good", "Undo", d._undo)
				s.close(), "TabComputer")
			b.toggle_mode = true
			b.set_pressed_no_signal(main)
			UI._ink(b)
			list.add_child(b)
			if first == null:
				first = b
		s.body.add_child(list)
	s.show_up(first)


# ---- versions ----

static func versions(d: Control) -> void:
	d.cancel_held(true)
	var m: DesignModel = d.model
	d._changed = d._changed or m.id == ""
	d._keep()
	var s := UI.sheet("Versions of the %s" % m.design["name"], "Keep one before you try something. Nothing you keep is ever overwritten.", UI.HALYARD, 900)
	var keep := UI.button("Keep this version", func() -> void:
		var name := await UI.ask_text("Name this version", "Draft %d" % (Saves.design_entry(m.id)["versions"].size() + 1), "Keep it")
		if name != "":
			Saves.add_version(m.id, name, m.design)
			UI.toast("Kept as \"%s\"." % name, "good")
			s.close()
			versions(d), "Go")
	keep.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	s.body.add_child(keep)
	var list: Array = Saves.design_entry(m.id)["versions"]
	if list.is_empty():
		s.body.add_child(UI.label("No versions kept yet.", "Body", UI.DIM))
	for e in list:
		var p := UI.slab()
		var h := UI.hbox(12)
		p.add_child(h)
		var v := UI.vbox(-2)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_child(UI.label(e["name"], "Head"))
		v.add_child(UI.label(when(e["time"]) + (", the same as now" if e["design"] == m.design else ""), "Small", UI.DIM))
		h.add_child(v)
		h.add_child(UI.button("Compare", func() -> void: compare(d, e, s), "Chip", "See what changed and which numbers are better."))
		var r := UI.button("Go back to this", func() -> void:
			s.close()
			m.replace_all("Went back to \"%s\"" % e["name"], e["design"])
			UI.toast("Back to \"%s\"." % e["name"], "good", "Undo", d._undo), "Chip")
		r.disabled = e["design"] == m.design
		h.add_child(r)
		s.body.add_child(p)
	s.show_up(keep)


static func when(t: int) -> String:
	var bias: int = Time.get_time_zone_from_system()["bias"]
	var x := Time.get_datetime_dict_from_unix_time(t + bias * 60)
	return "%d %s, %d:%02d" % [x["day"], ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"][x["month"] - 1], x["hour"], x["minute"]]


static func compare(d: Control, e: Dictionary, behind: Sheet) -> void:
	var m: DesignModel = d.model
	var s := UI.sheet("\"%s\", then now" % e["name"], "", UI.HALYARD, 860)
	var row := UI.hbox(28)
	var nums := NumbersPanel.make(true)
	nums.custom_minimum_size.x = 340 * UI.text_scale()
	nums.show_check(Core.check(e["design"]), m.check)
	row.add_child(nums)
	var v := UI.vbox(4)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(UI.label("What changed", "Head"))
	for line in differences(e["design"], m.design):
		v.add_child(UI.wrapped(line, "Small", UI.TEXT, 300))
	row.add_child(v)
	s.body.add_child(row)
	var foot := UI.hbox()
	foot.alignment = BoxContainer.ALIGNMENT_END
	foot.add_child(UI.button("Go back to \"%s\"" % e["name"], func() -> void:
		s.close()
		behind.close()
		m.replace_all("Went back to \"%s\"" % e["name"], e["design"])))
	var ok := UI.button("Keep what I have", s.close, "Go")
	foot.add_child(ok)
	s.body.add_child(foot)
	s.show_up(ok)


static func differences(a: Dictionary, b: Dictionary) -> Array:
	var out := []
	if a["hull"] != b["hull"]:
		out.append("Hull: %s, now %s." % [Core.hull(a["hull"])["name"], Core.hull(b["hull"])["name"]])
	var ca: Dictionary = DesignModel.bill(a, null)["need"]
	var cb: Dictionary = DesignModel.bill(b, null)["need"]
	for k in ca.keys() + cb.keys().filter(func(x: String) -> bool: return not ca.has(x)):
		var n: int = cb.get(k, 0) - ca.get(k, 0)
		if n != 0:
			out.append("%d %s %s" % [absi(n), "more" if n > 0 else "fewer", Core.part(k)["name"].to_lower()])
	if out.is_empty() and (a["inside"] != b["inside"] or a["outside"] != b["outside"]):
		out.append("The same parts, in different places.")
	if a["orders"] != b["orders"]: out.append("Different orders.")
	if a["power_order"] != b["power_order"]: out.append("Different shutdown list.")
	if out.is_empty(): out.append("Nothing.")
	return out


# ---- more: name, copy, share, hull, clear ----

static func more(d: Control) -> void:
	d.cancel_held(true)
	var m: DesignModel = d.model
	var s := UI.sheet("The " + m.design["name"], "", UI.HALYARD, 620)
	var add := func(title: String, body: String, act: Callable) -> void:
		var v := UI.vbox(-2)
		v.add_child(UI.label(title, "Head"))
		v.add_child(UI.wrapped(body, "Small", UI.DIM))
		s.body.add_child(UI.card(v, act, "Row"))
	add.call("Rename", "Give the ship another name.", func() -> void:
		s.close()
		var n := await UI.ask_text("Name the ship", m.design["name"], "Name it", 24)
		if n != "" and n != m.design["name"]:
			m.rename(n))
	var free: bool = d.args.get("library", true)
	# On the board itself these make way for the ship when words are large.
	for t in [["power", "Shutdown list", power], ["computers", "Computers", computers], ["versions", "Versions", versions]]:
		if d.tools.has(t[0]) and not d.tools[t[0]].visible:
			add.call(t[1], {"power": "What is switched off first when power runs short.", "computers": "Choose the main computer and the backups.", "versions": "Keep this version, or go back to an older one."}[t[0]], func() -> void:
				s.close()
				t[2].call(d))
	if free: add.call("Work on a copy", "Leaves this one as it is and opens a second.", func() -> void:
		s.close()
		d._keep()
		var c: Dictionary = m.design.duplicate(true)
		c["name"] = copy_name(c["name"])
		m.open_design(c, Saves.put_design(c))
		d._refresh_all()
		UI.toast("This is the copy: the %s." % c["name"], "good"))
	if free: add.call("Share", "Get a code to give away, or open one from a friend.", func() -> void:
		s.close()
		share(d))
	add.call("Part sizes", "Small, medium and large side by side, with what each one gives.", func() -> void:
		s.close()
		PartSizes.open(d.view.is_outside()))
	add.call("Change the hull", "Parts that fit the new hull stay. You can undo it.", func() -> void:
		s.close()
		hulls(d))
	add.call("Take everything out", "Clears the ship. You can undo it.", func() -> void:
		s.close()
		if m.design["inside"].is_empty() and m.design["outside"].is_empty():
			UI.toast("It is empty already.")
			return
		var e := Core.new_design(m.design["name"], m.design["hull"])
		e["orders"] = m.design["orders"]
		e["power_order"] = m.design["power_order"]
		m.replace_all("Took everything out", e)
		UI.toast("Everything is out.", "info", "Undo", d._undo))
	if free: add.call("Settings", "Sound, picture, controls, text size.", func() -> void:
		s.close()
		d._keep()
		App.go("settings"))
	s.show_up()


static func copy_name(name: String) -> String:
	var base := name
	var n := 2
	var words := name.rsplit(" ", true, 1)
	if words.size() == 2 and words[1].is_valid_int():
		base = words[0]
		n = int(words[1]) + 1
	var taken := Saves.design_list().map(func(e: Dictionary) -> String: return e["design"]["name"])
	while "%s %d" % [base, n] in taken:
		n += 1
	return "%s %d" % [base, n]


static func hulls(d: Control) -> void:
	var m: DesignModel = d.model
	var s := UI.sheet("Change the hull", "Parts that no longer fit are left out. Undo brings it all back.", UI.HALYARD, 980)
	s.body.add_child(HullPicker.make(m.design["hull"], func(id: String) -> void:
		s.close()
		if id == m.design["hull"]:
			return
		var moved := onto(m.design, id)
		var lost: int = m.design["inside"].size() + m.design["outside"].size() - moved["inside"].size() - moved["outside"].size()
		m.replace_all("Changed the hull", moved)
		UI.toast("Now a %s.%s" % [Core.hull(id)["name"], " %s did not fit." % UI.count(lost, "part") if lost else ""], "good" if lost == 0 else "info", "Undo", d._undo), m.rules))
	s.show_up()


## The same design on another hull: positions kept relative to the lift where they fit.
static func onto(a: Dictionary, hull: String) -> Dictionary:
	var out := a.duplicate(true)
	out["hull"] = hull
	out["inside"] = []
	out["outside"] = []
	out["main"] = null
	var l0: Dictionary = Core.hull(a["hull"])["lift"]
	var l1: Dictionary = Core.hull(hull)["lift"]
	for i in a["inside"].size():
		var p: Dictionary = a["inside"][i].duplicate()
		p["x"] += l1["x"] - l0["x"]
		p["z"] += l1["z"] - l0["z"]
		p["deck"] = mini(p["deck"], Core.hull(hull)["decks"].size() - 1)
		if p["x"] >= 0 and p["z"] >= 0 and Core.cannot_place(out, p) == "":
			if a["main"] == i:
				out["main"] = out["inside"].size()
			out["inside"].append(p)
	for o in a["outside"]:
		var has: bool = Core.hull(hull)["mounts"].any(func(x: Dictionary) -> bool: return x["id"] == o["mount"])
		if has and Core.cannot_mount(out, o["mount"], o["part"]) == "":
			out["outside"].append(o.duplicate())
	return out


static func share(d: Control) -> void:
	var m: DesignModel = d.model
	var s := UI.sheet("Share the " + m.design["name"], "Anyone with this code can open the ship.", UI.HALYARD, 820)
	var code: Variant = Core.to_code("design", m.design)
	if code == null:
		s.body.add_child(UI.wrapped(Core.error, "Body", UI.EMBER))
	else:
		var box := TextEdit.new()
		box.text = code
		box.editable = false
		box.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
		box.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
		box.custom_minimum_size.y = 120
		box.focus_mode = Control.FOCUS_CLICK
		s.body.add_child(box)
		s.body.add_child(UI.button("Copy the code", func() -> void:
			DisplayServer.clipboard_set(code)
			UI.toast("Copied. Paste it anywhere.", "good"), "Go"))
	s.body.add_child(HSeparator.new())
	s.body.add_child(UI.label("Open someone else's", "Title"))
	open_code(s, func(design: Dictionary) -> void:
		s.close()
		d._keep()
		m.open_design(design, Saves.put_design(design))
		d.view.rebuild()
		d._refresh_all()
		UI.toast("The %s is on the board. Your other ship is safe in your designs." % design["name"], "good"))
	s.show_up()


## A box for a code with plain answers about what is in it. `take` gets the design.
static func open_code(s: Sheet, take: Callable) -> void:
	var line := UI.line_edit("", "Paste a code here", 120000)
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var said := UI.wrapped("", "Small", UI.DIM)
	var row := UI.hbox()
	row.add_child(line)
	var got := [null]
	var go := UI.button("Open", func() -> void:
		if got[0]: take.call(got[0]))
	go.disabled = true
	var read := func(t: String) -> void:
		t = t.strip_edges()
		got[0] = null
		if t == "":
			said.text = ""
		else:
			var kind := Core.code_kind(t)
			if kind == "design":
				got[0] = Core.from_code("design", t)
			if got[0]:
				said.text = "The %s, a %s with %s." % [got[0]["name"], Core.hull(got[0]["hull"])["class"], UI.count(got[0]["inside"].size() + got[0]["outside"].size(), "part")]
			elif kind != "" and Core.error == "":
				said.text = "That code holds %s, not a single ship. Open it in the workshop." % {"fleet": "a fleet", "setup": "a battle"}.get(kind, "something else")
			else:
				said.text = Core.error
		go.disabled = got[0] == null
	line.text_changed.connect(read)
	row.add_child(UI.button("Paste", func() -> void:
		line.text = DisplayServer.clipboard_get().strip_edges()
		read.call(line.text)))
	row.add_child(go)
	s.body.add_child(row)
	s.body.add_child(said)
