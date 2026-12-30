class_name Emblem
extends Control
## The cast, as the marks painted on their doors. Drawn by code; the colour says which side they speak for.

var who := "tarrow"
var talking := false
var _t := 0.0


static func make(id: String, px := 96.0) -> Emblem:
	var e := Emblem.new()
	e.who = id
	e.custom_minimum_size = Vector2(px, px) * UI.text_scale()
	e.mouse_filter = Control.MOUSE_FILTER_IGNORE
	e.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	return e


static func person(id: String) -> Dictionary:
	for p in Core.book().get("cast", []):
		if p["id"] == id:
			return p
	return {"id": id, "name": id.capitalize(), "role": "", "faction": "halyard", "about": ""}


static func accent(id: String) -> Color:
	return UI.EMBER if person(id)["faction"] == "ember" else UI.HALYARD


static func voice(id: String) -> String:
	return {"kettle": "comm_hauler", "pask": "comm_yard", "foreman": "comm_foreman", "crane": "comm_ember", "sorrel": "comm_ember"}.get(id, "comm_halyard")


func _process(dt: float) -> void:
	if talking and not UI.still():
		_t += dt
		queue_redraw()


func _draw() -> void:
	var s := minf(size.x, size.y)
	var c := accent(who)
	var ink := c
	var dim := Color(c, 0.35)
	var P := func(x: float, y: float) -> Vector2: return Vector2(x, y) * s
	var w := s * 0.036
	var line := func(a: Array, col: Color, k := 1.0) -> void:
		var pts := PackedVector2Array()
		for i in range(0, a.size(), 2):
			pts.append(P.call(a[i], a[i + 1]))
		draw_polyline(pts, col, w * k, true)
	var fill := func(a: Array, col: Color) -> void:
		var pts := PackedVector2Array()
		for i in range(0, a.size(), 2):
			pts.append(P.call(a[i], a[i + 1]))
		draw_colored_polygon(pts, col)
	var dark := Color("0d121c")
	# A plate with its corners cut, bolted on.
	fill.call([0.1, 0, 0.9, 0, 1, 0.1, 1, 0.9, 0.9, 1, 0.1, 1, 0, 0.9, 0, 0.1], dark)
	line.call([0.1, 0.02, 0.9, 0.02, 0.98, 0.1, 0.98, 0.9, 0.9, 0.98, 0.1, 0.98, 0.02, 0.9, 0.02, 0.1, 0.1, 0.02], c if talking else Color(c, 0.7), 0.8)
	for b in [[0.1, 0.1], [0.9, 0.1], [0.1, 0.9], [0.9, 0.9]]:
		draw_circle(P.call(b[0], b[1]), s * 0.018, dim, true, -1, true)
	match who:
		"tarrow": # the yard gate, open, and the lamp over it
			line.call([0.22, 0.8, 0.22, 0.34, 0.5, 0.2, 0.78, 0.34, 0.78, 0.8], ink, 1.5)
			fill.call([0.22, 0.42, 0.36, 0.5, 0.36, 0.86, 0.22, 0.8], dim)
			fill.call([0.78, 0.42, 0.64, 0.5, 0.64, 0.86, 0.78, 0.8], dim)
			draw_circle(P.call(0.5, 0.4), s * 0.07, ink, true, -1, true)
			for a in [0.0, 0.5, 1.0]:
				var d := Vector2.from_angle(PI * 0.25 + a * PI * 0.5)
				draw_line(P.call(0.5, 0.4) + d * s * 0.11, P.call(0.5, 0.4) + d * s * 0.19, ink, w * 0.8, true)
		"pask": # set square and pencil
			line.call([0.2, 0.78, 0.2, 0.24, 0.74, 0.78, 0.2, 0.78], ink, 1.4)
			line.call([0.31, 0.67, 0.31, 0.5, 0.48, 0.67, 0.31, 0.67], ink, 0.8)
			for i in 5:
				line.call([0.2 + i * 0.09, 0.78, 0.2 + i * 0.09, 0.74], dark, 0.7)
			fill.call([0.5, 0.42, 0.74, 0.16, 0.81, 0.23, 0.57, 0.49], ink)
			fill.call([0.5, 0.42, 0.57, 0.49, 0.47, 0.52], UI.TEXT)
		"kettle": # a kettle, naturally
			fill.call([0.3, 0.44, 0.66, 0.44, 0.74, 0.74, 0.68, 0.8, 0.28, 0.8, 0.22, 0.74], ink)
			line.call([0.7, 0.62, 0.8, 0.54, 0.84, 0.44], ink, 1.8)
			draw_arc(P.call(0.48, 0.44), s * 0.17, PI, TAU, 20, ink, w * 1.4, true)
			fill.call([0.4, 0.38, 0.56, 0.38, 0.58, 0.44, 0.38, 0.44], UI.TEXT)
			for i in 2:
				var x := 0.8 + i * 0.06
				var y := 0.36 - fmod(_t * 0.12 + i * 0.05, 0.1)
				line.call([x, y, x + 0.03, y - 0.06, x, y - 0.12], dim, 0.9)
		"sefa": # listening: a dish and what it hears
			draw_arc(P.call(0.36, 0.62), s * 0.2, PI * 0.75, PI * 1.75, 24, ink, w * 2.0, true)
			line.call([0.36, 0.62, 0.52, 0.46], ink)
			line.call([0.32, 0.78, 0.3, 0.86, 0.56, 0.86], ink, 1.4)
			draw_circle(P.call(0.53, 0.45), s * 0.035, UI.TEXT, true, -1, true)
			for i in 3:
				var on := 1.0 if not talking else 0.45 + 0.55 * maxf(0.0, sin(_t * 5.0 - i * 1.1))
				draw_arc(P.call(0.53, 0.45), s * (0.13 + i * 0.09), -PI * 0.5, 0.0, 16, Color(c, on * (0.95 - i * 0.2)), w, true)
		"crane": # a tall hat over a hook that has never lifted anything
			fill.call([0.34, 0.18, 0.66, 0.18, 0.64, 0.44, 0.36, 0.44], ink)
			fill.call([0.24, 0.44, 0.76, 0.44, 0.76, 0.5, 0.24, 0.5], ink)
			fill.call([0.355, 0.36, 0.645, 0.36, 0.64, 0.41, 0.36, 0.41], dark)
			line.call([0.5, 0.5, 0.5, 0.62], dim)
			draw_arc(P.call(0.5, 0.72), s * 0.1, -PI * 0.5, PI * 0.95, 24, ink, w * 1.3, true)
		"sorrel": # the Guard's shield, with a welder's spark on it
			line.call([0.24, 0.22, 0.76, 0.22, 0.76, 0.5, 0.5, 0.84, 0.24, 0.5, 0.24, 0.22], ink, 1.6)
			for i in 8:
				var d := Vector2.from_angle(i * PI / 4.0)
				draw_line(P.call(0.5, 0.45) + d * s * 0.05, P.call(0.5, 0.45) + d * s * (0.17 if i % 2 == 0 else 0.11), UI.TEXT if i % 2 == 0 else ink, w * 0.9, true)
		"foreman": # a time clock: a dial with one steady lamp, and the card going in
			draw_arc(P.call(0.5, 0.42), s * 0.24, 0, TAU, 40, ink, w * 1.4, true)
			for i in 12:
				var d := Vector2.from_angle(i * PI / 6.0)
				draw_line(P.call(0.5, 0.42) + d * s * 0.17, P.call(0.5, 0.42) + d * s * 0.21, dim, w * 0.7, true)
			var a := -PI / 2.0 + _t * 0.5
			draw_line(P.call(0.5, 0.42), P.call(0.5, 0.42) + Vector2.from_angle(a) * s * 0.17, UI.TEXT, w, true)
			draw_circle(P.call(0.5, 0.42), s * 0.045, UI.RED, true, -1, true)
			line.call([0.22, 0.74, 0.78, 0.74], ink, 1.6)
			fill.call([0.36, 0.76, 0.64, 0.76, 0.64, 0.9, 0.36, 0.9], Color(UI.TEXT, 0.85))
			for i in 3:
				line.call([0.41, 0.79 + i * 0.035, 0.41 + 0.06 * (i + 1), 0.79 + i * 0.035], dark, 0.5)
		_:
			draw_circle(P.call(0.5, 0.5), s * 0.2, ink, true, -1, true)
