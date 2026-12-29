class_name PartSizes
extends RefCounted
## Every size of the main parts side by side, with what each gives: a big one gives more for its squares than small ones do.

const INSIDE := [["generator", "Generator", "Power made", UI.BLUE], ["battery", "Batteries", "Power stored", UI.BLUE], ["engine", "Engine", "Thrust", UI.EMBER], ["fuel", "Fuel", "Range", UI.EMBER], ["shield_core", "Shield core", "Strength", UI.HALYARD], ["ammo", "Ammo", "Shots", UI.YELLOW]]
const OUTSIDE := [["booster", "Boosters", "More speed, more fuel burned", UI.EMBER], ["gun", "Guns", "1, 2 or 4 barrels", UI.HALYARD], ["missile", "Missile racks", "2, 6 or 15 tubes", UI.HALYARD], ["emitter", "Shield emitters", "Wider cover", UI.HALYARD]]
const PX := {"S": 74.0, "M": 112.0, "L": 156.0}


static func open(outside := false) -> void:
	var s := UI.sheet("Part sizes", "A large part does more for its room than small ones, but one hit stops all of it.", UI.HALYARD, 1240)
	var holder := UI.vbox(0)
	var show := func(which: String) -> void:
		for c in holder.get_children():
			c.queue_free()
		holder.add_child(_table(which == "outside"))
	s.body.add_child(UI.tabs([["inside", "Inside"], ["outside", "Outside"]], "outside" if outside else "inside", show))
	s.body.add_child(holder)
	show.call("outside" if outside else "inside")
	s.show_up()


static func _table(outside: bool) -> GridContainer:
	var kinds: Array = OUTSIDE if outside else INSIDE
	var g := GridContainer.new()
	g.columns = kinds.size() + 1
	g.add_theme_constant_override("h_separation", 14)
	g.add_theme_constant_override("v_separation", 6)
	g.add_child(UI.spacer())
	for k: Array in kinds:
		var v := UI.vbox(-2)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for l: Label in [UI.label(k[1], "Head", k[3]), UI.wrapped(k[2], "Small", UI.DIM)]:
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			v.add_child(l)
		g.add_child(v)
	for size: String in ["S", "M", "L"]:
		var n: int = {"S": 1, "M": 4, "L": 9}[size]
		var row := UI.vbox(-2)
		row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(UI.label(UI.size_word(size), "Head"))
		row.add_child(UI.label(UI.size_word(size) + " mount" if outside else UI.count(n, "square"), "Small", UI.DIM))
		g.add_child(row)
		for k: Array in kinds:
			g.add_child(_cell(k[0], size, outside))
	return g


static func _cell(kind: String, size: String, outside: bool) -> Control:
	var v := UI.vbox(-4)
	v.alignment = BoxContainer.ALIGNMENT_END
	for p: Dictionary in Core.catalog["outside" if outside else "inside"]:
		if p["kind"] == kind and p["size"] == size and p.get("unlock") == null:
			var pic := Thumbs.rect(p["id"], PX[size])
			pic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			v.add_child(pic)
			var words: String = PartPicker.brief(p).get_slice(", ", 0) if outside else UI.num(p["output"])
			var l := UI.label(words, "Body")
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			v.add_child(l)
			break
	return v
