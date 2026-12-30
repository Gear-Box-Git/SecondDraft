class_name WarSheets
extends RefCounted
## The map's sheets: ships of a squad, a look at something, what a build costs, saving and loading, the menu.


static func _k(w: Node, kind: String) -> String:
	return kind + ("Ember" if w.we_ember else "")


## What is known about a base, a wreck, a signal or an enemy, when nobody is under orders.
## A row of tabs that asks for the width it needs, for places that would otherwise squeeze it into a column.
static func in_row(tabs: Control) -> Control:
	var need := 0.0
	for c: Control in tabs.get_children():
		need += c.get_combined_minimum_size().x + 9.0
	tabs.custom_minimum_size.x = need
	# Buttons only know their true width once they are on the screen.
	if not tabs.is_inside_tree():
		tabs.ready.connect(func() -> void: in_row(tabs), CONNECT_ONE_SHOT)
	return tabs


static func about(w: Node, t: Dictionary) -> void:
	var d: Dictionary = t["data"]
	var body := ""
	match t["kind"]:
		"enemy":
			body = d["text"] + "."
			for s in d["ships"]:
				body += "\n%s, a %s, %s." % [s["name"], Core.hull(s["hull"])["name"], s["state"]]
			if d["ships"].is_empty():
				body += "\nToo far off to tell what they are."
		"site": body = "%s. Walls %d%%, %s." % [d["text"], roundi(d["walls"] * 100), UI.count(d["guns"], "gun")]
		"wreck": body = d["text"] + ". A hauler can bring it in."
		_: body = d.get("text", "")
	UI.toast(("%s: %s" % [d.get("name", d.get("title", "")), body]).replace("\n", " "))


static func ship_line(s: Dictionary) -> String:
	var bits := [Core.hull(s["hull"])["name"] + " " + s["class"]]
	for x in s["traits"]:
		bits.append(WarContact.TRAITS.get(x, x).to_lower())
	if s["battles"] > 0:
		bits.append(UI.count(s["battles"], "battle"))
	if s["kills"] > 0:
		bits.append(UI.count(s["kills"], "kill"))
	if not s["awake"]:
		bits.append("no working computer")
	return ", ".join(bits)


static func ship_row(w: Node, s: Dictionary) -> HBoxContainer:
	var h := UI.hbox(12)
	h.add_child(HullShape.make(s["hull"], w.ours))
	var v := UI.vbox(0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(UI.label(s["name"], "Head"))
	v.add_child(UI.wrapped(ship_line(s), "Small", UI.DIM))
	h.add_child(v)
	var g := UI.vbox(2)
	var c: Dictionary = s["condition"]
	for x in [["Hull", c["hull"]], ["Fuel", c["fuel"]], ["Ammo", c["ammo"]]]:
		if x[0] == "Ammo" and not s["armed"]:
			continue
		var r := UI.hbox(8)
		var l := UI.label(x[0], "Small", UI.DIM)
		l.custom_minimum_size.x = 56 * UI.text_scale()
		r.add_child(l)
		var b := Bar.make(UI.BAD if x[1] < 0.3 else w.ours, 90)
		b.value = x[1]
		r.add_child(b)
		g.add_child(r)
	h.add_child(g)
	return h


static func ships(w: Node, id: int) -> void:
	var q: Dictionary = w.squad(id)
	if q.is_empty():
		return
	var s := UI.sheet(q["name"], q["doing"], w.ours, 820)
	for x in q["ships"]:
		s.body.add_child(ship_row(w, x))
	var c: Dictionary = q["cargo"]
	if q["cargo_room"] > 0.0:
		var parts := 0
		for k in c["parts"]:
			parts += c["parts"][k]
		s.body.add_child(UI.label("In the hold: %s scrap, %s fuel, %s ammo, %s" % [UI.num(c["scrap"]), UI.num(c["fuel"]), UI.num(c["ammo"]), UI.count(parts, "part")], "Body", UI.DIM))
	s.body.add_child(UI.label("%s, %s. Fuel for about %s more." % [UI.count(q["drones"], "scout drone"), UI.count(q["mines"], "mine"), _far(q)], "Body", UI.DIM))
	var row := UI.flow(8)
	if not q["locked"]:
		row.add_child(UI.button("Rename", func() -> void:
			var n := await UI.ask_text("Name of the squad", q["name"], "Rename", 24)
			if n != "" and w.command({"c": "rename", "squad": id, "name": n}):
				s.title_label.text = n, _k(w, "Chip")))
		if q["docked"] != null and not w.base_view:
			row.add_child(UI.button("Go to the base", func() -> void:
				s.close()
				w.open_base(q["docked"]), _k(w, "Chip")))
	row.add_child(UI.button("Close", s.close, _k(w, "Go")))
	s.body.add_child(row)
	s.show_up()


static func _far(q: Dictionary) -> String:
	var pace := 0.0
	for x in q["ships"]:
		pace = x["speed"] if pace == 0.0 else minf(pace, x["speed"])
	return "%d minutes" % maxi(1, roundi(q["range"] / maxf(pace, 0.5) / 60.0)) if q["range"] > 60 else "a moment"


# ---- building and refitting ----

## The price, before anything is spent.
static func quote(w: Node, b: Dictionary, d: Dictionary, ship := -1) -> void:
	var refit := ship >= 0
	var q := Core.war_quote(0, b["id"], d, ship)
	var why := Core.error if q.is_empty() else ""
	var s := UI.sheet(("Refit %s?" if refit else "Build %s?") % d["name"], "%s %s, at %s" % [Core.hull(d["hull"])["name"], Core.hull(d["hull"])["class"], b["name"]], w.ours, 720)
	if q.is_empty():
		s.body.add_child(UI.wrapped(why))
	else:
		var r := UI.bar_row("Scrap: %s of %s" % [UI.num(ceilf(q["scrap"])), UI.num(floorf(q["have"]))], w.ours if q["scrap"] <= q["have"] else UI.BAD, 220)
		r.get_meta("bar").value = clampf(q["scrap"] / maxf(q["have"], 1.0), 0.0, 1.0)
		s.body.add_child(r)
		s.body.add_child(UI.label("Ready in %s" % UI.clock(q["seconds"]), "Head"))
		for k in [["from_stock", "From the shelf", UI.DIM], ["made", "Made from scrap", UI.TEXT], ["back", "Back on the shelf", UI.GOOD]]:
			if not q[k[0]].is_empty():
				s.body.add_child(UI.wrapped("%s: %s" % [k[1], parts_text(q[k[0]])], "Body", k[2]))
		if q["scrap"] == 0 and refit and q["from_stock"].is_empty() and q["made"].is_empty():
			s.body.add_child(UI.label("Nothing new is needed.", "Body", UI.DIM))
		why = q["problem"]
		if why != "":
			var l := UI.hbox(8)
			l.add_child(UI.icon("warn", 20, UI.BAD))
			l.add_child(UI.wrapped(why))
			s.body.add_child(l)
	var row := UI.hbox(12)
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_child(UI.button("Back to the drawing" if refit or why != "" else "Not now", func() -> void:
		s.close()
		if refit or why != "":
			w.to_drawing_board(b, d, ship), _k(w, "Tab")))
	var go := UI.button("Refit" if refit else "Build", func() -> void:
		var c := {"c": "refit", "base": b["id"], "ship": ship, "design": d} if refit else {"c": "build", "base": b["id"], "design": d, "name": ""}
		if w.command(c):
			s.close()
			UI.sound("mount_bolt")
			if w.base_view:
				w.base_view.started(), _k(w, "Go"))
	go.disabled = why != ""
	row.add_child(go)
	s.body.add_child(row)
	s.show_up(go if not go.disabled else null)


static func parts_text(m: Dictionary) -> String:
	var out := []
	for k in m:
		var n: String = Core.part(k).get("name", k).to_lower()
		out.append(("%d x %s" % [m[k], n]) if m[k] > 1 else n)
	return ", ".join(out)


# ---- saving, loading, leaving ----

static func pause(w: Node) -> void:
	var s := UI.sheet("Paused", w.view["name"], w.ours, 460)
	var add := func(text: String, act: Callable, kind := "Tab") -> void:
		var b := UI.button(text, act, _k(w, kind))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		s.body.add_child(b)
	add.call("Go on", s.close, "Go")
	add.call("Save", func() -> void:
		s.close()
		slots(w))
	add.call("Load", func() -> void:
		s.close()
		loads(w))
	add.call("Jobs and talk so far", func() -> void:
		s.close()
		log_of(w))
	add.call("Settings", func() -> void:
		s.close()
		App.go("settings"))
	add.call("Leave for now", func() -> void:
		s.close()
		if not WarGame.save_auto() and not await UI.confirm("This war is not saved", Core.error, "Leave anyway", "Stay", true):
			return
		WarGame.live = false
		App.home())
	add.call("Start this mission again" if WarGame.kind == "campaign" else "Give up this war", func() -> void:
		s.close()
		if WarGame.kind == "campaign":
			if await UI.confirm("Start again?", "What has happened on this mission is forgotten. The missions before it stay as they are.", "Start again", "Go on", true):
				w._opened = false
				if WarGame.start_mission():
					App.go("war", {"resume": true}, true)
		elif await UI.confirm("Give up this war?", "It ends here, and its save goes with it. Saves you made yourself are kept.", "Give up", "Go on", true):
			w._opened = false
			WarGame.live = false
			Saves.remove(WarGame.auto_name())
			App.home())
	s.show_up()


## The war in the engine broke off half way through a change. Says so, and offers the last save.
static func spoilt(w: Node) -> void:
	UI.close_sheets()
	var name := WarGame.last_save()
	var when := ""
	for x in Saves.list(name) if name != "" else []:
		if x["name"] == name:
			when = Saves._ago(x["time"])
	var s := UI.sheet("Something went wrong", "", UI.EMBER, 620)
	s.must_choose = true
	s.body.add_child(UI.wrapped("The game made a mistake, and this war cannot go on from here. You did nothing wrong. " +
		("Your last save is from %s, and it is untouched. Only what came after it is lost." % when if name != "" else "There is no save of it to go back to.")))
	var gone := [false]
	var leave := func(act: Callable) -> void:
		gone[0] = true
		WarGame.live = false
		s.close()
		act.call()
	s.closed.connect(func() -> void:
		if not gone[0]:
			WarGame.live = false
			App.home())
	var row := UI.hbox()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_child(UI.button("Main menu", leave.bind(func() -> void: App.home())))
	var go: Button = null
	if name != "":
		go = UI.button("Load the last save", leave.bind(func() -> void: App.go("war", {"load": name}, true)), "Go")
		row.add_child(go)
	s.body.add_child(UI.spacer(6))
	s.body.add_child(row)
	s.show_up(go)


static func slots(w: Node) -> void:
	var s := UI.sheet("Save", "The game also saves by itself, after every battle and when you leave.", w.ours, 640)
	var have := {}
	for x in Saves.list("war_slot_"):
		have[x["name"]] = x
	for i in range(1, 7):
		var name := "war_slot_%d" % i
		var x: Dictionary = have.get(name, {})
		var v := UI.vbox(-2)
		v.add_child(UI.label(x["about"].get("title", "A war") if not x.is_empty() else "Empty", "Head"))
		v.add_child(UI.label(_state(x) + "Saved " + Saves._ago(x["time"]) if not x.is_empty() else "Save here", "Small", UI.DIM))
		var b := UI.card(v, func() -> void:
			if x.is_empty() or await UI.confirm("Save over this one?", x["about"].get("title", "A war"), "Save here", "Pick another"):
				s.close()
				# The game's own save goes along, so that it is never behind one the player made.
				if WarGame.save_auto() and WarGame.save_as(name):
					UI.toast("Saved.", "good"), _k(w, "Tab"))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		s.body.add_child(b)
	s.show_up()


## A word on a save that is not simply there to be opened.
static func _state(x: Dictionary) -> String:
	if x["newer"]:
		return "From a newer version of the game. "
	return "The newest file is missing; this is an older copy. " if x["older"] else ""


## `w` may be null (from the campaign or conquest screens).
static func loads(w: Node, kind := "") -> void:
	var s := UI.sheet("Load", "", w.ours if w else UI.HALYARD, 640)
	var n := 0
	for x in Saves.list("war_"):
		if kind != "" and x["about"].get("kind", "") != kind:
			continue
		n += 1
		var v := UI.vbox(-2)
		v.add_child(UI.label(x["about"].get("title", "A war"), "Head"))
		v.add_child(UI.label("%s%s%s, %s" % [_state(x), "Saved by the game, " if x["about"].get("auto", false) else "", Saves._ago(x["time"]), WarGame.level_name(x["about"].get("level", "journeyman"))], "Small", UI.DIM))
		var b := UI.card(v, func() -> void:
			s.close()
			open_save(w, x["name"]), "Tab" + ("Ember" if w and w.we_ember else ""))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		s.body.add_child(b)
	# Whole campaigns that made way for another. They open on the campaign page, where no war is in hand.
	for x in Saves.list(WarGame.ASIDE) if kind == "campaign" else []:
		n += 1
		var v := UI.vbox(-2)
		v.add_child(UI.label(x["about"].get("title", "A campaign"), "Head"))
		v.add_child(UI.label("%sPut aside %s, %s" % [_state(x), Saves._ago(x["time"]), WarGame.level_name(x["about"].get("level", "journeyman"))], "Small", UI.DIM))
		var b := UI.card(v, func() -> void:
			s.close()
			if not await UI.confirm("Go back to this campaign?", "The one you are playing now is put aside in its place.", "Go back to it", "Leave it"):
				return
			if WarGame.campaign_swap(x["name"]):
				App.go("campaign", {}, true)
			else:
				UI.toast(Core.error, "bad"))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		s.body.add_child(b)
	# Wars that made way for another. They open like any other save.
	for x in Saves.list(WarGame.WAR_ASIDE) if kind == "conquest" or w and WarGame.kind == "conquest" else []:
		n += 1
		var v := UI.vbox(-2)
		v.add_child(UI.label(x["about"].get("title", "A war"), "Head"))
		v.add_child(UI.label("%sPut aside %s, %s" % [_state(x), Saves._ago(x["time"]), WarGame.level_name(x["about"].get("level", "journeyman"))], "Small", UI.DIM))
		var b := UI.card(v, func() -> void:
			s.close()
			open_save(w, x["name"]), "Tab" + ("Ember" if w and w.we_ember else ""))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		s.body.add_child(b)
	if n == 0:
		s.body.add_child(UI.label("Nothing saved yet."))
		s.body.add_child(UI.button("Close", s.close))
	s.show_up()


## Opens a save, and asks first when a war or a campaign makes way for it. `w` is the map screen when a war is in hand.
static func open_save(w: Node, name: String) -> void:
	# What is said below is about the disk, so the war in hand goes there first, unless its own last save is to be opened.
	if w:
		w.remember()
		if name != WarGame.auto_name() and not WarGame.leave_hand(name):
			UI.toast("The war in hand could not be saved, so nothing was opened. " + Core.error, "bad")
			return
		if name == WarGame.auto_name() and not WarGame.last_opens():
			UI.toast(Core.error, "bad")
			return
	var words := before_load(w != null, name)
	if words != "" and not await UI.confirm("Load this one?", words, "Load", "Go on here" if w else "Leave it"):
		return
	if w:
		if name == WarGame.auto_name() and not WarGame.leave_hand(name):
			UI.toast(Core.error, "bad")
			return
		w._opened = false
	WarGame.live = false
	App.go("war", {"load": name}, w != null)


## What opening this save does to the war or campaign that is there now. "" when it does nothing to either.
static func before_load(in_war: bool, name: String) -> String:
	var story := WarGame.moves_aside(name)
	var war := WarGame.war_aside(name, in_war)
	var out := []
	if story != "":
		out.append("This save belongs to another point of the story. %s, will be put aside, and stays under Load on the campaign page." % story)
	elif WarGame.goes_back(name) or in_war and name == "war_campaign" and WarGame.kind == "campaign":
		out.append("Your mission goes on from this save. What you did after it is lost.")
	if war != "":
		out.append("The war in progress, %s, will be put aside, and stays under Load on the Conquest page." % war)
	if in_war and out.is_empty():
		out.append("The war in hand has been saved as it is now." if name != WarGame.auto_name() else "This save is the war in hand, just as it is now.")
	elif in_war and WarGame.kind == "conquest" and war == "":
		out.append("The war in hand has been saved, and waits on the Conquest page.")
	elif in_war and WarGame.kind == "campaign" and war != "":
		out.append("Your mission has been saved, and waits on the campaign page.")
	return " ".join(out)


static func log_of(w: Node) -> void:
	var s := UI.sheet("So far", w.view["name"], w.ours, 900)
	for o in w.view["objectives"]:
		var h := UI.hbox(8)
		h.add_child(UI.icon({"done": "ok", "failed": "close"}.get(o["state"], "dot"), 18, {"done": UI.GOOD, "failed": UI.BAD}.get(o["state"], UI.YELLOW)))
		h.add_child(UI.wrapped(o["text"] + (". " + o["hint"] if o["state"] == "open" and o["hint"] != "" else ""), "Body"))
		s.body.add_child(h)
	s.body.add_child(HSeparator.new())
	var lines: Array = w.view["story"].duplicate()
	lines.reverse()
	for l in lines.slice(0, 40):
		var h := UI.hbox(12)
		h.add_child(Emblem.make(l["who"], 44))
		var v := UI.vbox(0)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_child(UI.label(Emblem.person(l["who"])["name"], "Small", Emblem.accent(l["who"])))
		v.add_child(UI.wrapped(l["text"], "Body"))
		h.add_child(v)
		s.body.add_child(h)
	s.body.add_child(UI.button("Close", s.close, _k(w, "Go")))
	s.show_up()
