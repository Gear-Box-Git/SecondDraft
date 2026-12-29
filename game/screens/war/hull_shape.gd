class_name HullShape
extends Control
## The outline of a hull seen from above, drawn from its real decks.

var hull := ""
var tint := UI.HALYARD


static func make(id: String, c: Color, w := 74.0) -> HullShape:
	var h := HullShape.new()
	h.hull = id
	h.tint = c
	h.custom_minimum_size = Vector2(w, 34) * UI.text_scale()
	h.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return h


func _draw() -> void:
	var h := Core.hull(hull)
	if h.is_empty():
		return
	var l: float = h["length"] + 1.0
	var k := minf(size.x / 17.0, size.y / 7.5)
	var o := Vector2((size.x - l * k) / 2.0, size.y / 2.0)
	for d in h["decks"].size():
		var deck: Dictionary = h["decks"][d]
		var x: float = deck["offset"]
		for w in deck["widths"]:
			draw_rect(Rect2(o + Vector2(x * k, -w * k / 2.0), Vector2(k + 0.5, w * k)), Color(tint, 0.34))
			x += 1
	# Engines at the stern.
	for z in [-1.0, 1.0]:
		draw_rect(Rect2(o + Vector2(-0.8 * k, z * k - k * 0.4), Vector2(k * 0.8, k * 0.8)), tint)
