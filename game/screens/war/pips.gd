class_name WarPips
extends Control
## One small ship shape for each ship of a squad, longer for bigger hulls.

var _ships := []
var _ink := Color.WHITE
const LONG := {"corvette": 9.0, "bomber": 12.0, "destroyer": 15.0, "hauler": 13.0, "cruiser": 20.0, "carrier": 20.0}


static func make(ships: Array, ink: Color) -> WarPips:
	var p := WarPips.new()
	p._ink = ink
	p._ships = ships.map(func(s: Dictionary) -> String: return s["class"])
	var w := 0.0
	for c in p._ships:
		w += LONG.get(c, 10.0) + 4.0
	p.custom_minimum_size = Vector2(w, 12) * UI.text_scale()
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


func _draw() -> void:
	var k: float = UI.text_scale()
	var x := 0.0
	var y := size.y / 2.0
	for c: String in _ships:
		var l: float = LONG.get(c, 10.0) * k
		var h := (6.0 if c in ["cruiser", "carrier", "hauler"] else 4.0) * k
		if c == "hauler":
			draw_rect(Rect2(x, y - h / 2, l * 0.68, h), _ink)
			draw_rect(Rect2(x + l * 0.76, y - h / 2, l * 0.24, h), _ink)
		else:
			draw_colored_polygon(PackedVector2Array([Vector2(x, y - h / 2), Vector2(x + l * 0.62, y - h / 2), Vector2(x + l, y), Vector2(x + l * 0.62, y + h / 2), Vector2(x, y + h / 2)]), _ink)
		x += l + 4.0 * k
