class_name DesignOverlay
extends Control
## Small words drawn over the picture: names above parts, sizes beside empty mounts, the cursor.

var view: ShipView
var model: DesignModel
var show_names := true
## Extra names to leave out (index of the part being hovered or carried).
var skip := -1
## {deck, sq, size} to draw a cursor frame round, or {}.
var cursor := {}
var cursor_ok := true


func _process(_dt: float) -> void:
	queue_redraw()


func _draw() -> void:
	if view == null:
		return
	if view.is_outside():
		_draw_mounts()
	elif show_names:
		_draw_names()
	if not cursor.is_empty():
		_draw_cursor()


func _tag(at: Vector2, text: String, fs: int, ink := UI.TEXT, bg := Color(UI.PANEL, 0.82)) -> void:
	var w := UI.semibold.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var r := Rect2(at - Vector2(w / 2.0 + 8, fs * 0.72), Vector2(w + 16, fs * 1.44))
	draw_rect(r, bg)
	draw_string(UI.semibold, r.position + Vector2(8, fs * 1.07), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)


func _draw_names() -> void:
	var fs := int(18 * UI.text_scale())
	var taken: Array[Rect2] = []
	var list: Array = model.design["inside"]
	if view.mode is int:
		var l: Dictionary = model.hull()["lift"]
		var c := view.screen(view.deck_point(view.mode, Vector2(l["x"], l["z"])) + Vector3(0, 2.0, 0))
		_tag(c, "Lift", fs, UI.PANEL, UI.TEXT)
		taken.append(Rect2(c - Vector2(30, fs), Vector2(60, fs * 2)))
	# Biggest first, so they win when names would overlap.
	var order := range(list.size())
	order.sort_custom(func(a: int, b: int) -> bool: return Core.part(list[a]["part"])["mass"] > Core.part(list[b]["part"])["mass"])
	for i: int in order:
		var p: Dictionary = list[i]
		var k := Core.part(p["part"])
		if i == skip or (view.mode is int and p["deck"] != view.mode) or not view.mode is int or (k["size"] == "S" and k["kind"] != "computer"):
			continue
		var name: String = kind_word(p["part"])
		if k["kind"] == "computer":
			name = "Main computer" if model.check.get("main") == i else "Backup"
		elif k["kind"] == "ammo" and i not in model.check.get("fed", []):
			name = "Ammo, cannot reach the lift"
		var at := view.screen(view.part_point(i) + Vector3(0, 0.35, 0))
		var w := UI.semibold.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 16
		var r := Rect2(at - Vector2(w / 2.0, fs * 0.72), Vector2(w, fs * 1.44))
		if taken.any(func(o: Rect2) -> bool: return o.intersects(r)):
			continue
		taken.append(r)
		var warn := name.begins_with("Ammo,")
		_tag(at, name, fs, UI.PANEL if warn else UI.TEXT, UI.BAD if warn else Color(UI.PANEL, 0.82))


static func kind_word(part: String) -> String:
	return {"generator": "Generator", "battery": "Batteries", "engine": "Engine", "fuel": "Fuel", "shield_core": "Shield core", "ammo": "Ammo",
		"computer": "Computer", "repair": "Repair drones", "hangar": "Hangar", "bomb_bay": "Bombs", "cargo": "Cargo"}.get(Core.part(part)["kind"], Core.part(part)["name"])


func _draw_mounts() -> void:
	var fs := int(17 * UI.text_scale())
	for id in view.mounts:
		var m: Dictionary = view.mounts[id]
		if m["part"] != null or m["node"].global_basis.y.dot(view.to_cam()) < 0.12:
			continue
		var c := view.screen(m["node"].global_position)
		_tag(c, m["info"]["size"], fs)


func _draw_cursor() -> void:
	var d: DeckView = view.decks[cursor["deck"]]
	var s: Vector2i = cursor["size"]
	var a := Vector2(cursor["sq"]) - Vector2(0.5, 0.5)
	var pts := PackedVector2Array()
	for c in [Vector2(0, 0), Vector2(s.x, 0), Vector2(s.x, s.y), Vector2(0, s.y), Vector2(0, 0)]:
		pts.append(view.screen(d.global_position + d.square_pos(a + c) + Vector3(0, 0.03, 0)))
	draw_polyline(pts, Color(UI.PANEL, 0.8), 7.0, true)
	draw_polyline(pts, UI.TEXT, 3.0, true)
