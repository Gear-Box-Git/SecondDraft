class_name Medal
extends Control
## A struck medal: bronze, silver, gold, or the empty place for one. One, two or three bars on its face say which without the colour.

const TINT := {"bronze": Color("c98552"), "silver": Color("cdd6e2"), "gold": Color("f2c14e")}
const RANK := {"none": 0, "bronze": 1, "silver": 2, "gold": 3}
const WORDS := {"none": "No medal yet", "bronze": "Bronze", "silver": "Silver", "gold": "Gold"}
var kind := "none":
	set(v):
		kind = v
		queue_redraw()
## A medal not won yet can still be shown as what it would be.
var ghost := false:
	set(v):
		ghost = v
		queue_redraw()


## Set when the empty place lies on a light button.
var on_light := false:
	set(v):
		on_light = v
		queue_redraw()


static func make(k: String, px := 40.0, as_ghost := false) -> Medal:
	var m := Medal.new()
	m.kind = k
	m.ghost = as_ghost
	m.custom_minimum_size = Vector2(px, px) * UI.text_scale()
	m.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	m.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return m


func _draw() -> void:
	var c := size / 2.0
	var r := minf(size.x, size.y) * 0.44
	if kind == "none":
		for i in 10:
			draw_arc(c, r, TAU * i / 10.0, TAU * (i + 0.55) / 10.0, 5, Color(UI.PANEL, 0.8) if on_light else Color(UI.TEXT, 0.3), maxf(1.5, r * 0.08), true)
		return
	var tint: Color = TINT[kind]
	var n: int = RANK[kind]
	if ghost:
		draw_arc(c, r, 0, TAU, 40, Color(tint, 0.75), maxf(1.5, r * 0.1), true)
	else:
		# A milled edge, the way a machinist would make one.
		var rim := PackedVector2Array()
		for i in 48:
			rim.append(c + Vector2.from_angle(TAU * i / 48.0) * r * (1.06 if i % 2 == 0 else 0.98))
		draw_colored_polygon(rim, tint.darkened(0.35))
		draw_circle(c, r * 0.88, tint, true, -1, true)
		draw_arc(c, r * 0.72, 0, TAU, 40, tint.darkened(0.3), maxf(1.0, r * 0.06), true)
		draw_arc(c, r * 0.88, PI * 1.05, PI * 1.6, 16, Color(1, 1, 1, 0.55), maxf(1.0, r * 0.07), true)
	var ink := Color(tint, 0.85) if ghost else UI.PANEL
	var w := r * 0.18
	for i in n:
		var x := c.x + (i - (n - 1) / 2.0) * w * 1.7
		draw_rect(Rect2(x - w / 2.0, c.y - r * 0.36, w, r * 0.72), ink)
