class_name SideMark
extends Control
## Which side a thing belongs to, as a shape: a square for Halyard, a pointed flame-like wedge for Ember.
## Shown wherever colour alone would tell the sides apart, while the setting "Side marks" is on.

var ember := false:
	set(v):
		ember = v
		queue_redraw()
## null = the side's own colour.
var tint: Variant = null


static func on() -> bool:
	return Settings.get_v("access/marks")


static func make(for_ember: bool, px := 18.0, colour: Variant = null) -> SideMark:
	var m := SideMark.new()
	m.ember = for_ember
	m.tint = colour
	m.custom_minimum_size = Vector2(px, px) * UI.text_scale()
	m.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	m.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.visible = on()
	return m


## A mark and a label side by side.
static func beside(l: Control, for_ember: bool, px := 18.0, colour: Variant = null) -> HBoxContainer:
	var h := UI.hbox(9)
	h.add_child(make(for_ember, px, colour))
	h.add_child(l)
	return h


func _ready() -> void:
	Settings.changed.connect(func(k: String) -> void:
		if k == "access/marks": visible = on())


func _draw() -> void:
	paint(self, size / 2.0, minf(size.x, size.y), ember, tint if tint != null else (UI.EMBER if ember else UI.HALYARD))


## The outline of a side's shape, `px` across.
static func shape(c: Vector2, px: float, for_ember: bool) -> PackedVector2Array:
	var r := px / 2.0
	if for_ember:
		return [c + Vector2(0, -r), c + Vector2(r, r * 0.86), c + Vector2(0, r * 0.42), c + Vector2(-r, r * 0.86)]
	var s := r * 0.80
	return [c + Vector2(-s, -s), c + Vector2(s, -s), c + Vector2(s, s), c + Vector2(-s, s)]


## Draws the shape on any canvas, with a dark edge so that it holds over bright dust.
static func paint(on_what: CanvasItem, c: Vector2, px: float, for_ember: bool, colour: Color) -> void:
	var p := shape(c, px, for_ember)
	var edge := p.duplicate()
	edge.append(edge[0])
	on_what.draw_polyline(edge, Color(0.02, 0.025, 0.04, 0.85 * colour.a), 4.0, true)
	on_what.draw_colored_polygon(p, colour)
