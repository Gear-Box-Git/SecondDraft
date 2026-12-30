class_name MissionChart
extends Control
## A small chart of a mission before it is flown: what everyone knows, drawn from the mission itself.

var spec := {}


static func make(m: Dictionary, w := 460.0) -> MissionChart:
	var c := MissionChart.new()
	c.spec = m
	c.custom_minimum_size = Vector2(w, w * m["size"][1] / m["size"][0]) * lerpf(1.0, UI.text_scale(), 0.4)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Stretched wider than asked, it needs the height to go with it.
	c.resized.connect(func() -> void:
		var h: float = c.size.x * m["size"][1] / m["size"][0]
		if absf(h - c.custom_minimum_size.y) > 1.0:
			c.custom_minimum_size.y = h)
	return c


func _draw() -> void:
	var k := size.x / float(spec["size"][0])
	var box := Rect2(Vector2.ZERO, Vector2(size.x, spec["size"][1] * k))
	draw_rect(box, Color("060910"))
	for i in range(1, int(spec["size"][0] / 50.0) + 1):
		draw_line(Vector2(i * 50 * k, 0), Vector2(i * 50 * k, box.end.y), Color(0.5, 0.65, 0.9, 0.13), 1)
	for i in range(1, int(spec["size"][1] / 50.0) + 1):
		draw_line(Vector2(0, i * 50 * k), Vector2(box.end.x, i * 50 * k), Color(0.5, 0.65, 0.9, 0.13), 1)
	var words := UI.medium
	var fs := int(15 * UI.text_scale())
	# Each kind of place is named once, on the largest of its kind.
	var named := {}
	for z in spec["zones"]:
		if not named.has(z["env"]) or z["r"] > named[z["env"]]["r"]:
			named[z["env"]] = z
	for z in spec["zones"]:
		var c: Color = {"dust": Color("d8601c"), "rocks": Color("a39a8e"), "ice": Color("8fd0ff"), "wreckfield": Color("8c8494"), "giant": Color("b59268")}.get(z["env"], Color.GRAY)
		var at := Vector2(z["at"][0], z["at"][2]) * k
		var pts := Geometry2D.intersect_polygons(_round(at, z["r"] * k), PackedVector2Array([box.position, Vector2(box.end.x, 0), box.end, Vector2(0, box.end.y)]))
		for p in pts:
			draw_colored_polygon(p, Color(c, 0.22))
			p.append(p[0])
			draw_polyline(p, Color(c, 0.6), 1.5, true)
		var word: String = {"dust": "Dust", "rocks": "Rocks", "ice": "Ice", "wreckfield": "Wrecks", "giant": "Planet"}.get(z["env"], "")
		var wp := (at - Vector2(words.get_string_size(word, 0, -1, fs).x / 2, -5)).clamp(Vector2(6, 18), box.end - Vector2(60, 8))
		if is_same(named[z["env"]], z):
			draw_string(words, wp, word, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(c.lightened(0.35), 0.9))
	for q in spec["squads"]:
		if q["side"] == 0 and q["present"] and q["dock"] == null:
			_mark(Vector2(q["at"][0], q["at"][2]) * k, UI.EMBER if has_meta("ember") else UI.HALYARD, 5)
	for b in spec["bases"]:
		if not b["known"]:
			continue
		var c: Color = [UI.EMBER if has_meta("ember") else UI.HALYARD, UI.HALYARD if has_meta("ember") else UI.EMBER, UI.TEXT][b["side"]]
		var at := Vector2(b["at"][0], b["at"][2]) * k
		_mark(at, c, 9)
		var w := words.get_string_size(b["name"], 0, -1, fs + 2).x
		var p := at + Vector2(-w / 2, 26)
		if p.y > box.end.y - 4:
			p.y = at.y - 15
		p.x = clampf(p.x, 4, box.end.x - w - 4)
		draw_string_outline(words, p, b["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, fs + 2, 6, Color("060910"))
		draw_string(words, p, b["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, fs + 2, c)
	draw_rect(box, Color(UI.HALYARD, 0.4), false, 1.5)


func _mark(p: Vector2, c: Color, r: float) -> void:
	draw_colored_polygon(PackedVector2Array([p + Vector2(0, -r), p + Vector2(r, 0), p + Vector2(0, r), p + Vector2(-r, 0)]), c)


static func _round(at: Vector2, r: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 40:
		pts.append(at + Vector2.from_angle(TAU * i / 40.0) * r)
	return pts
