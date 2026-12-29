class_name Icon
extends Control
## Small line-and-shape icons drawn by code, so they are crisp at every size.

@export var icon := "warn":
	set(v):
		icon = v
		queue_redraw()
@export var color := Color.WHITE:
	set(v):
		color = v
		queue_redraw()


static func make(name: String, px := 22.0, tint := Color("f4eee4")) -> Icon:
	var i := Icon.new()
	i.icon = name
	i.color = tint
	i.custom_minimum_size = Vector2(px, px)
	i.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	i.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return i


func _draw() -> void:
	var s := minf(size.x, size.y)
	draw(self, icon, Rect2((size - Vector2(s, s)) / 2.0, Vector2(s, s)), color)


static func draw(ci: CanvasItem, name: String, r: Rect2, c: Color) -> void:
	var p := func(x: float, y: float) -> Vector2: return r.position + Vector2(x, y) * r.size
	var w := maxf(2.0, r.size.x * 0.11)
	var line := func(a: Array) -> void:
		var pts := PackedVector2Array()
		for i in range(0, a.size(), 2):
			pts.append(p.call(a[i], a[i + 1]))
		ci.draw_polyline(pts, c, w, true)
	var fill := func(a: Array, col: Color) -> void:
		var pts := PackedVector2Array()
		for i in range(0, a.size(), 2):
			pts.append(p.call(a[i], a[i + 1]))
		ci.draw_colored_polygon(pts, col)
	var dark := Color("080a0f")
	match name:
		"better": fill.call([0.5, 0.14, 0.92, 0.82, 0.08, 0.82], c)
		"worse": fill.call([0.5, 0.88, 0.92, 0.2, 0.08, 0.2], c)
		"same": ci.draw_rect(Rect2(p.call(0.15, 0.42), r.size * Vector2(0.7, 0.16)), c)
		"warn":
			fill.call([0.5, 0.06, 0.98, 0.92, 0.02, 0.92], c)
			ci.draw_rect(Rect2(p.call(0.44, 0.36), r.size * Vector2(0.12, 0.28)), dark)
			ci.draw_rect(Rect2(p.call(0.44, 0.72), r.size * Vector2(0.12, 0.11)), dark)
		"stop":
			fill.call([0.3, 0.02, 0.7, 0.02, 0.98, 0.3, 0.98, 0.7, 0.7, 0.98, 0.3, 0.98, 0.02, 0.7, 0.02, 0.3], c)
			ci.draw_line(p.call(0.32, 0.32), p.call(0.68, 0.68), dark, w, true)
			ci.draw_line(p.call(0.68, 0.32), p.call(0.32, 0.68), dark, w, true)
		"ok": line.call([0.12, 0.52, 0.4, 0.8, 0.9, 0.22])
		"close":
			line.call([0.18, 0.18, 0.82, 0.82])
			line.call([0.82, 0.18, 0.18, 0.82])
		"plus":
			line.call([0.5, 0.12, 0.5, 0.88])
			line.call([0.12, 0.5, 0.88, 0.5])
		"left": line.call([0.66, 0.14, 0.3, 0.5, 0.66, 0.86])
		"right": line.call([0.34, 0.14, 0.7, 0.5, 0.34, 0.86])
		"up": line.call([0.14, 0.66, 0.5, 0.3, 0.86, 0.66])
		"down": line.call([0.14, 0.34, 0.5, 0.7, 0.86, 0.34])
		"undo", "redo":
			var f := func(x: float) -> float: return x if name == "undo" else 1.0 - x
			ci.draw_arc(p.call(0.5, 0.56), r.size.x * 0.32, -PI * 0.5, PI * 0.75 if name == "undo" else -PI * 1.75, 24, c, w, true)
			fill.call([f.call(0.5), 0.02, f.call(0.5), 0.46, f.call(0.16), 0.24], c)
		"lock":
			ci.draw_rect(Rect2(p.call(0.16, 0.44), r.size * Vector2(0.68, 0.5)), c)
			ci.draw_arc(p.call(0.5, 0.44), r.size.x * 0.23, PI, TAU, 16, c, w, true)
		"star":
			var a := []
			for i in 10:
				var q := 0.48 if i % 2 == 0 else 0.2
				a.append_array([0.5 + sin(i * PI / 5.0) * q, 0.52 - cos(i * PI / 5.0) * q])
			fill.call(a, c)
		"grip":
			for y in [0.28, 0.5, 0.72]:
				line.call([0.14, y, 0.86, y])
		"play": fill.call([0.2, 0.1, 0.9, 0.5, 0.2, 0.9], c)
		"pause":
			ci.draw_rect(Rect2(p.call(0.2, 0.12), r.size * Vector2(0.2, 0.76)), c)
			ci.draw_rect(Rect2(p.call(0.6, 0.12), r.size * Vector2(0.2, 0.76)), c)
		"dot": ci.draw_circle(p.call(0.5, 0.5), r.size.x * 0.3, c, true, -1, true)
		"hint":
			ci.draw_circle(p.call(0.5, 0.5), r.size.x * 0.46, c, true, -1, true)
			ci.draw_rect(Rect2(p.call(0.44, 0.44), r.size * Vector2(0.12, 0.34)), dark)
			ci.draw_rect(Rect2(p.call(0.44, 0.24), r.size * Vector2(0.12, 0.12)), dark)
