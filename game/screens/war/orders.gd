class_name WarOrders
extends PanelContainer
## The list of orders for the chosen squad, at the thing pointed at. What cannot be done says why.

var war: Node
var _rows: VBoxContainer
var _title: Label
var _sub: Label
var _scroll: ScrollContainer


func _ready() -> void:
	visible = false
	theme_type_variation = "SlabEmber" if war.we_ember else "Slab"
	# Nothing behind it may be read through it.
	var solid: StyleBox = get_theme_stylebox("panel", theme_type_variation).duplicate()
	if solid is StyleBoxFlat:
		solid.bg_color.a = 0.985
	add_theme_stylebox_override("panel", solid)
	var v := UI.vbox(4)
	add_child(v)
	_title = UI.label("", "Head")
	_sub = UI.label("", "Small", UI.DIM)
	v.add_child(_title)
	v.add_child(_sub)
	_rows = UI.vbox(0)
	_scroll = UI.scroll(_rows)
	v.add_child(_scroll)


func open_at(key: String, at: Vector3, where: Vector2) -> void:
	var q: Dictionary = war.squad(war.chosen)
	if q.is_empty():
		return
	for c in _rows.get_children():
		_rows.remove_child(c)
		c.queue_free()
	var what := name_of(war, key, at)
	_title.text = q["name"]
	_sub.text = what
	var first: Button = null
	for o in options(war, q, key, at):
		var b := _row(o)
		_rows.add_child(b)
		if first == null and not b.disabled:
			first = b
	visible = true
	await get_tree().process_frame
	if not visible:
		return
	var view := get_viewport_rect().size
	_scroll.custom_minimum_size = Vector2(maxf(330 * UI.text_scale(), _rows.get_combined_minimum_size().x + 14), minf(_rows.get_combined_minimum_size().y + 4, view.y * 0.62))
	reset_size()
	position = (where + Vector2(26, -40)).clamp(Vector2(10, 10), view - size - Vector2(10, war.hud.foot()))
	if where.x + 26 + size.x > view.x:
		position.x = maxf(10.0, where.x - size.x - 26)
	UI.arrive(self, Vector2(-10, 0))
	UI.sound("tab")
	if first:
		first.grab_focus()
	App.refresh_hints()


func shut() -> void:
	if visible:
		visible = false
		if is_instance_valid(war.board) and war.board.is_visible_in_tree() and war.board.get_focus_mode_with_override() != Control.FOCUS_NONE:
			war.board.grab_focus()
		App.refresh_hints()


func _row(o: Dictionary) -> Button:
	var v := UI.vbox(-3)
	v.add_child(UI.label(o["text"], "", UI.TEXT if o["why"] == "" else Color(UI.TEXT, 0.45)))
	var line: String = o["why"] if o["why"] != "" else o.get("about", "")
	if line != "":
		v.add_child(UI.wrapped(line, "Small", UI.DIM if o["why"] == "" else UI.BAD, 320 * UI.text_scale()))
	var b := UI.card(v, func() -> void:
		shut()
		o["act"].call(), "Row")
	b.disabled = o["why"] != ""
	b.focus_mode = Control.FOCUS_NONE if b.disabled else Control.FOCUS_ALL
	return b


static func zone_at(view: Dictionary, p: Vector3) -> String:
	var best := 1.0
	var env := "clear"
	for z in view["zones"]:
		var d: float = Vector2(p.x - z["at"][0], p.z - z["at"][2]).length() / z["r"]
		if d < best:
			best = d
			env = z["env"]
	return env


const PLACE := {"clear": "Open space", "dust": "Burning dust: hard to see and to be seen", "rocks": "Rocks: slow going, good hiding", "ice": "Ice: hides a squad that lies still",
	"giant": "Close to the planet: climbing burns more fuel", "wreckfield": "Wreckfield: slow going, good hiding"}


static func name_of(war: Node, key: String, at: Vector3) -> String:
	if key == "" or not war.belt.things.has(key):
		return PLACE[zone_at(war.view, at)]
	var d: Dictionary = war.belt.things[key]["data"]
	match war.belt.things[key]["kind"]:
		"wreck": return "Wreck of %s: %s" % [d["name"], d["text"]]
		"signal": return d["title"]
		"mine", "drone": return PLACE[zone_at(war.view, at)]
	return d["name"] + (": " + d["text"] if d.has("text") else "")


## What open jobs still want brought to a base: ["fuel", "ammo"].
static func asked(view: Dictionary, base: Dictionary) -> Array:
	var out := []
	for o in view["objectives"]:
		var g: Dictionary = o["goal"]
		if o["state"] == "open" and g["k"] == "supply" and g["base"] == base["id"] and o["count"][0] < g["amount"] and g["item"] not in out:
			out.append(g["item"])
	return out


## [{text, about, why ("" = can be done), act, first (what a right click does)}]
static func options(war: Node, q: Dictionary, key: String, at: Vector3) -> Array:
	var out := []
	var ask := []
	var add := func(text: String, task: Dictionary, about := "", first := false, then: Variant = null) -> void:
		out.append({"text": text, "about": about, "why": "", "first": first, "act": func() -> void: war.give(task, then, q["id"])})
		ask.append(task)
	var plain := func(text: String, about: String, act: Callable, why := "") -> void:
		out.append({"text": text, "about": about, "why": why, "act": act})
		ask.append(null)
	var armed: bool = q["ships"].any(func(s: Dictionary) -> bool: return s["armed"] and s["class"] != "hauler")
	var hauler: bool = q["cargo_room"] > 0.0
	var t: Dictionary = war.belt.things.get(key, {})
	var kind: String = t.get("kind", "")
	var d: Dictionary = t.get("data", {})
	if kind != "" and kind not in ["mine", "drone"]:
		at = WarBelt.v3(d["pos"])
	var spot := {"x": at.x, "y": 0.0, "z": at.z}
	if kind == "squad" and d["id"] == q["id"]:
		kind = "self"
	match kind:
		"enemy":
			add.call("Attack", {"k": "attack", "squad": d["id"]}, "Chase them while they can be seen.", true)
		"site":
			var open: bool = d["walls"] <= 0.05
			if armed or not hauler:
				add.call("Raid", {"k": "raid", "base": d["id"]}, "Fight its walls, its guns and whoever is in the dock.", not open)
			add.call("Take it", {"k": "capture", "base": d["id"]}, "Twenty seconds at the tower, once the walls are down." if open else "The walls are still up. Bring them down first.", open)
		"signal":
			add.call("Go and look", {"k": "go", "path": [spot]}, "", true)
			if d["base"] and armed:
				add.call("Raid whatever is there", {"k": "raid", "base": d["id"]})
		"wreck":
			add.call("Cut it up and bring it home", {"k": "salvage", "wreck": d["id"]}, d["text"], true)
			if hauler:
				add.call("Cut up every wreck we know of", {"k": "salvage", "wreck": d["id"]}, "This one, then the next nearest, until told otherwise.", false, {"k": "every_wreck"})
		"base":
			add.call("Dock here", {"k": "dock", "base": d["id"]}, "Refuel, rearm and mend.", true)
			if hauler:
				var wants := asked(war.view, d)
				for b in war.view["bases"]:
					if b["id"] != d["id"]:
						add.call("Bring a load from %s" % b["name"], {"k": "haul", "from": b["id"], "to": d["id"], "repeat": false}, "What the job here asks for, once." if not wants.is_empty() else "Evens out the two stores.")
						add.call("Keep bringing stock from %s" % b["name"], {"k": "haul", "from": b["id"], "to": d["id"], "repeat": true},
							("Back and forth until the job here has its %s. %s keeps some for its own ships." % [" and ".join(wants), b["name"]]) if not wants.is_empty()
							else "Back and forth until you say otherwise. %s keeps some for its own ships." % b["name"])
		"squad":
			add.call("Escort %s" % d["name"], {"k": "escort", "squad": d["id"]}, "Stay beside it, and take its fights.", armed)
	if kind in ["", "mine", "drone", "wreck", "site", "enemy"]:
		var path := func(y: float) -> Dictionary: return {"k": "go", "path": [{"x": at.x, "y": y, "z": at.z}]}
		add.call("Go here", path.call(0.0), "", kind in ["", "mine", "drone"])
		add.call("Go here, high", path.call(40.0), "Over the rocks at full speed, but seen from further off.")
		add.call("Go here, low", path.call(-40.0), "Under the rocks at full speed.")
		if q["task"]["k"] == "go":
			add.call("Then go here", {"k": "go", "path": q["task"]["path"] + [spot]}, "Adds this to the course it is on.")
		if armed and zone_at(war.view, at) in ["dust", "rocks", "ice", "wreckfield"]:
			add.call("Go there and lie in wait", path.call(0.0), "Hidden and still, it strikes first and from close in.", false, {"k": "ambush"})
		if armed:
			add.call("Lay mines here", {"k": "lay_mines", "at": spot}, "%s aboard." % UI.count(q["mines"], "mine") if q["mines"] > 0 else "")
	if kind in ["", "signal", "site", "enemy", "mine", "drone"]:
		plain.call("Send a scout drone here", "%s left. It sees for a minute and a half." % UI.count(q["drones"], "drone"), func() -> void:
			if war.command({"c": "launch_drone", "from": q["id"], "to": spot}):
				UI.sound("drone_launch"), "" if q["drones"] > 0 else "This squad has no scout drones left. It takes on more at a base.")
	if kind == "self" or kind == "":
		if q["task"]["k"] != "idle":
			add.call("Stop", {"k": "idle"}, "Drop what it is doing.")
		if kind == "self":
			if armed:
				add.call("Lie in wait", {"k": "ambush"}, "Hidden and still, it strikes first and from close in.")
			for b in war.view["bases"]:
				if q["docked"] != b["id"]:
					add.call("Dock at %s" % b["name"], {"k": "dock", "base": b["id"]})
			plain.call("Look over the ships", "", func() -> void: WarSheets.ships(war, q["id"]))
	# Ask the rules about all of them at once.
	var tasks := ask.filter(func(x: Variant) -> bool: return x != null)
	var why := Core.war_may(0, q["id"], tasks)
	var k := 0
	for i in out.size():
		if ask[i] != null:
			if k < why.size():
				out[i]["why"] = why[k]
			k += 1
	return out
