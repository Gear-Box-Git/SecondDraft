class_name WarContact
extends RefCounted
## Before a battle: who is there and what is known of them. After it: what it cost and what it brought.

const ENV := {
	"clear": ["Clear space", "Nothing in the way."],
	"dust": ["Burning dust", "Aim and sensors fail past middle range, beams are weaker, fires burn longer."],
	"rocks": ["Dense rocks", "Rocks stop shots, and hurt whoever hits them."],
	"ice": ["Ice ring", "Missiles lose their mark easily."],
	"giant": ["Gas giant's edge", "The planet pulls. Being above is worth a good deal."],
	"wreckfield": ["Wreckfield", "Dead hulls for cover. Some still hold live shells."],
}
const TRAITS := {"giant_killer": "Giant killer", "slippery": "Slippery", "cold_start": "Cold start", "thrifty": "Thrifty", "tinkerer": "Tinkerer", "long_eye": "Long eye", "brawler": "Brawler", "dust_born": "Dust-born"}
const ROLE := {"corvette": "Corvette", "bomber": "Bomber", "destroyer": "Destroyer", "cruiser": "Cruiser", "carrier": "Carrier", "hauler": "Hauler"}


static func _go(w: Node) -> String:
	return "GoEmber" if w.we_ember else "Go"


## Waits for the player. True to watch, false for the result alone.
static func brief(w: Node, p: Dictionary) -> bool:
	var v: Dictionary = w.view
	var card: Dictionary = v["battle"]
	var we: int = card["we"]
	var us: Dictionary = p["setup"]["sides"][we]
	var them: Dictionary = p["setup"]["sides"][1 - we]
	var s := UI.sheet("Contact", card["title"], w.theirs, 1080)
	s.must_choose = true
	_no_cross(s)
	var line := ""
	if card["ambush"] == "ours":
		line = "They have not seen us. We start close in, and fire first."
	elif card["ambush"] == "theirs":
		line = "An ambush. They start close in, and fire first."
	elif p["redone"]:
		line = "The same moment again, and different luck. This time it stays."
	if line != "":
		var l := UI.hbox(10)
		l.add_child(UI.icon("warn" if card["ambush"] == "theirs" else "star", 22, UI.BAD if card["ambush"] == "theirs" else UI.GOOD))
		l.add_child(UI.wrapped(line, "Head"))
		s.body.add_child(l)
	var cols := UI.hbox(18)
	s.body.add_child(cols)
	# Ours, in full.
	var a := _side(us["name"], w.ours, w.we_ember)
	cols.add_child(a)
	var box: VBoxContainer = a.get_meta("box")
	for x in us["ships"]:
		var c: Dictionary = x["condition"] if x["condition"] else {"hull": 1.0, "ammo": 1.0}
		var bits := []
		if c["ammo"] < 0.995:
			bits.append("ammo %d%%" % roundi(c["ammo"] * 100))
		for t in x["traits"]:
			bits.append(TRAITS.get(t, t).to_lower())
		box.add_child(_ship(x["name"], "%s%s" % [Core.hull(x["design"]["hull"])["name"], ", " + ", ".join(bits) if not bits.is_empty() else ""], x["design"]["hull"], c["hull"], w.ours))
	if us["ships"].is_empty():
		box.add_child(UI.label("Only the base's own guns.", "Body", UI.DIM))
	# Theirs, only as far as anyone has seen.
	var b := _side(them["name"], w.theirs, not w.we_ember)
	cols.add_child(b)
	box = b.get_meta("box")
	var seen := {}
	for e in v["enemies"]:
		if e["id"] in p["squads"][1 - we]:
			for g in e["ships"]:
				seen[g["name"]] = g
	var dim := 0
	for x in them["ships"]:
		if not seen.has(x["name"]):
			dim += 1
			continue
		var g: Dictionary = seen[x["name"]]
		var met := ""
		for k in v["known"]:
			if k["design"]["name"] == x["design"]["name"] and k["design"]["hull"] == g["hull"]:
				met = ". Met before" + (", and it has cost us %s" % UI.count(k["kills"], "ship") if k["kills"] > 0 else "") if k["met"] > 0 else ". We know this drawing"
				break
		box.add_child(_ship(g["name"], "%s, %s%s" % [Core.hull(g["hull"])["name"], g["state"], met], g["hull"], {"fresh": 1.0, "marked": 0.65, "badly hurt": 0.3}.get(g["state"], 1.0), w.theirs))
	if dim > 0:
		box.add_child(UI.label("%s nobody has had a good look at." % UI.count(dim, "ship"), "Body", UI.DIM))
	var base: Variant = p["setup"]["base"]
	if base:
		var guns: int = base["guns"].filter(func(g: float) -> bool: return g > 0.05).size()
		var which: VBoxContainer = (b if p["sides"][1] != 0 else a).get_meta("box")
		which.add_child(UI.label(base["name"], "Head"))
		var r := UI.bar_row("Walls", w.theirs if p["sides"][1] != 0 else w.ours, 200)
		r.get_meta("bar").value = base["walls"]
		which.add_child(r)
		which.add_child(UI.label("%s still firing" % UI.count(guns, "gun"), "Small", UI.DIM))
	var env: Array = ENV.get(p["setup"]["env"], ENV["clear"])
	s.body.add_child(UI.wrapped("%s. %s" % env, "Body", UI.DIM))
	if not Saves.profile["seen"].has("first_battle"):
		Saves.profile["seen"]["first_battle"] = true
		Saves.touch()
		var l := UI.hbox(10)
		l.add_child(UI.icon("hint", 20, UI.COMPUTER))
		l.add_child(UI.wrapped("The ships fight by themselves. The computers follow the orders in each drawing. Watch what works and what breaks, then change the drawing.", "Body"))
		s.body.add_child(l)
	s.body.add_child(UI.spacer(2))
	var row := UI.hbox(12)
	row.alignment = BoxContainer.ALIGNMENT_END
	var watch := [true]
	row.add_child(UI.button("Just tell me how it ends", func() -> void:
		watch[0] = false
		s.close(), "TabEmber" if w.we_ember else "Tab"))
	var go := UI.button("To battle", s.close, _go(w))
	row.add_child(go)
	s.body.add_child(row)
	s.show_up(go)
	await s.closed
	UI.sound("battle_start")
	return watch[0]


static func _no_cross(s: Sheet) -> void:
	for x: Node in s.panel.find_children("*", "Button", true, false):
		if x.focus_mode == Control.FOCUS_NONE and not s.body.is_ancestor_of(x):
			x.visible = false


static func _side(title: String, tint: Color, ember: bool) -> PanelContainer:
	var p := UI.slab(tint)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.custom_minimum_size.x = 380
	var v := UI.vbox(8)
	v.add_child(SideMark.beside(UI.label(title, "Title", tint), ember, 20))
	p.add_child(v)
	p.set_meta("box", v)
	return p


static func _ship(name: String, line: String, hull: String, health: float, tint: Color, icon := "", icon_tint := UI.TEXT) -> Control:
	var h := UI.hbox(12)
	h.add_child(HullShape.make(hull, tint if health > 0.0 else UI.DIM))
	var v := UI.vbox(0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var t := UI.hbox(6)
	if icon != "":
		t.add_child(UI.icon(icon, 16, icon_tint))
	t.add_child(UI.label(name, "Head"))
	v.add_child(t)
	v.add_child(UI.wrapped(line, "Small", UI.DIM))
	h.add_child(v)
	var b := Bar.make(tint, 96)
	b.value = health
	h.add_child(b)
	return h


## What the battle cost and brought. True when the player spends a Redraft token on it.
static func report(w: Node, r: Dictionary) -> bool:
	var p: Dictionary = r["pending"]
	var we: int = r["we"]
	var o: Dictionary = r["outcome"]
	var won: bool = o["verdict"] == "side%d" % we
	var draw: bool = o["verdict"] == "draw"
	var us: Dictionary = p["setup"]["sides"][we]
	var them: Dictionary = p["setup"]["sides"][1 - we]
	var how: String = {"destroyed": "The other side had nothing left to fight with." if won else "Nothing of ours could fight on.", "withdrew": "We pulled out." if not won else "They pulled out.",
		"time": "Time ran out and both sides drew off.", "mutual": "Nobody was left on either side.", "spent": "Nobody left could hurt anybody."}.get(o["how"], "")
	var title := "%s won" % us["name"] if won else ("Undecided" if draw else "%s was beaten" % us["name"])
	Music.play("victory" if won else ("defeat" if not draw else "rewind"), "map")
	var s := UI.sheet(title, how, w.ours if won or draw else w.theirs, 1080)
	s.must_choose = true
	_no_cross(s)
	var cols := UI.hbox(18)
	s.body.add_child(cols)
	var state := {}
	for x in o["ships"]:
		state[x["id"]] = x
	for k in 2:
		var side: Dictionary = us if k == 0 else them
		var tint: Color = w.ours if k == 0 else w.theirs
		var box := _side(side["name"], tint, w.we_ember == (k == 0))
		cols.add_child(box)
		var v: VBoxContainer = box.get_meta("box")
		for x in side["ships"]:
			var y: Dictionary = state.get(x["id"], {})
			if y.is_empty():
				continue
			var beaten := (won if k == 1 else not won and not draw)
			var lost: bool = y["state"] == "wreck" or y["condition"]["hull"] <= 0.0 or y["state"] == "drifting" and beaten
			var bits := []
			if lost:
				bits.append("lost" if y["state"] != "drifting" else "adrift, and lost")
			elif y["state"] in ["gone", "withdrawing"]:
				bits.append("got away")
			else:
				bits.append("hull %d%%" % roundi(y["condition"]["hull"] * 100))
			if y["kills"] > 0:
				bits.append(UI.count(y["kills"], "kill"))
			if y["damage_dealt"] >= 1.0:
				bits.append("dealt %s damage" % UI.num(roundf(y["damage_dealt"])))
			v.add_child(_ship(x["name"], "%s, %s" % [Core.hull(x["design"]["hull"])["name"], ", ".join(bits)], x["design"]["hull"], 0.0 if lost else y["condition"]["hull"], tint, "close" if lost else "", UI.BAD))
		if side["ships"].is_empty():
			v.add_child(UI.label("Only the base's own guns.", "Body", UI.DIM))
		if o["base"] and (k == 0) == (p["sides"][1] == 0):
			var row := UI.bar_row("Walls of %s" % o["base"]["name"], tint, 160)
			row.get_meta("bar").value = o["base"]["walls"]
			v.add_child(row)
	# What came of it.
	var news := []
	for n in r["news"]:
		if n["kind"] in ["good", "unlock", "salvage"] and not n["text"].begins_with("Done: "):
			news.append(["star" if n["kind"] != "salvage" else "plus", n["text"]])
	var parts := 0
	var brains := 0
	for x in r["wrecks"]:
		parts += x["parts"]
		brains += int(x["computer"])
	if not r["wrecks"].is_empty():
		news.append(["plus", "%s left behind, with %s that still work%s. A hauler can bring them home." % [UI.count(r["wrecks"].size(), "wreck"), UI.count(parts, "part"), "" if brains == 0 else ", %s among them" % UI.count(brains, "computer")]])
	for n in news:
		var l := UI.hbox(8)
		l.add_child(UI.icon(n[0], 18, UI.GOOD))
		l.add_child(UI.wrapped(n[1], "Body"))
		s.body.add_child(l)
	var ids: Array = us["ships"].map(func(x: Dictionary) -> int: return x["id"])
	var said := 0
	for a in r["advice"]:
		if a["ship"] in ids and said < 2:
			said += 1
			var l := UI.hbox(8)
			l.add_child(UI.icon("hint", 18, UI.COMPUTER))
			l.add_child(UI.wrapped("%s %s" % [a["text"], a["fix"]], "Body"))
			s.body.add_child(l)
	var row := UI.hbox(12)
	row.alignment = BoxContainer.ALIGNMENT_END
	var again := [false]
	if r["redraft"] != null and r["tokens"] > 0:
		row.add_child(UI.button("Redraft (%d left)" % r["tokens"], func() -> void:
			if await UI.confirm("Fight it again?", "The map goes back to the moment before this battle. The second result stays, better or worse, and the token is spent.", "Spend a token", "Leave it"):
				again[0] = true
				s.close(), "TabEmber" if w.we_ember else "Tab", "Goes back to just before this battle, with new luck. Two to a mission."))
	var go := UI.button("Carry on", s.close, _go(w))
	row.add_child(go)
	s.body.add_child(UI.spacer(2))
	s.body.add_child(row)
	s.show_up(go)
	await s.closed
	return again[0]
