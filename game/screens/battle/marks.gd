class_name BattleMarks
extends Control
## Drawn over the picture: a slim name and hull bar at each ship, and arrows at the edge for ships out of view.
## Side is told by shape as well as colour: side 0 has a square end, side 1 a pointed one.

var world: BattleWorld
var director: Director
var on := true
## Space the panels take: left, top, right, bottom.
var margins := Vector4(24, 24, 24, 90)
var picked := -1
var _hit: Array[Rect2] = []
var _names: Array[Rect2] = []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


static func side_colour(ember: bool) -> Color:
	return UI.EMBER if ember else UI.HALYARD


func ship_at(p: Vector2) -> int:
	for i in _hit.size():
		if _hit[i].has_point(p):
			return i
	return -1


func _process(_dt: float) -> void:
	if is_visible_in_tree():
		queue_redraw()


func _draw() -> void:
	_hit.clear()
	_names.clear()
	if world == null or world.rows.is_empty():
		return
	var cam := director.cam
	var view := size
	var font := get_theme_font("font", "Label")
	var fs := int(15 * UI.text_scale())
	var open := Rect2(margins.x, margins.y, view.x - margins.x - margins.z, view.y - margins.y - margins.w)
	var tag_at := []
	for i in world.ships.size():
		_hit.append(Rect2())
		var s := world.ships[i]
		if s.gone or s.is_lost(world.now) and i != picked:
			continue
		var c := side_colour(s.ember)
		var top := s.global_position + Vector3(0, s.half.y * s.scale_k * 1.25, 0)
		var behind := cam.is_position_behind(s.global_position)
		var p := cam.unproject_position(top)
		var mid := cam.unproject_position(s.global_position)
		var px := s.reach / maxf(cam.global_position.distance_to(s.global_position), 1.0) / tan(deg_to_rad(cam.fov * 0.5)) * view.y * 0.5
		if behind or not Rect2(Vector2.ZERO, view).grow(px * 0.35).has_point(mid):
			_arrow(i, mid, behind, open, c, font, fs)
			continue
		_hit[i] = Rect2(mid - Vector2(px, px * 0.55), Vector2(px, px * 0.55) * 2.0)
		if not on and i != picked:
			continue
		var w := clampf(px * 0.8, 46.0, 130.0)
		p.y -= 10.0
		p.x -= w * 0.5
		p = p.clamp(Vector2(8, 30), view - Vector2(w + 8, 12))
		for q: Rect2 in tag_at:
			if q.intersects(Rect2(p - Vector2(0, fs + 4), Vector2(w, fs + 10))):
				p.y = q.position.y - 8.0
		tag_at.append(Rect2(p - Vector2(0, fs + 4), Vector2(w, fs + 10)))
		var a := 1.0 if i == picked else clampf(1.25 - px / (view.y * 0.42), 0.0, 0.85)
		if a <= 0.02:
			continue
		var name := s.ship_name
		draw_string_outline(font, p + Vector2(0, -5), name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5, Color(0.02, 0.025, 0.04, 0.8 * a))
		draw_string(font, p + Vector2(0, -5), name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(UI.TEXT, a))
		var hull: float = s.frame["hull"]
		draw_rect(Rect2(p, Vector2(w, 4)), Color(0.02, 0.025, 0.04, 0.75 * a))
		draw_rect(Rect2(p, Vector2(w * hull, 4)), Color(c, a))
		if s.ember:
			draw_colored_polygon([p + Vector2(w, -1), p + Vector2(w + 6, 2), p + Vector2(w, 5)], Color(c, a))
		else:
			draw_rect(Rect2(p + Vector2(w, -1), Vector2(4, 6)), Color(c, a))


func _arrow(i: int, at: Vector2, behind: bool, open: Rect2, c: Color, font: Font, fs: int) -> void:
	var mid := open.get_center()
	var d := at - mid
	if behind:
		d = -d
	if d.length() < 1.0:
		d = Vector2.DOWN
	var k := minf(open.size.x * 0.5 / maxf(absf(d.x), 0.01), open.size.y * 0.5 / maxf(absf(d.y), 0.01))
	var p := mid + d * k
	var dir := d.normalized()
	var n := dir.orthogonal()
	draw_colored_polygon([p, p - dir * 15 + n * 8, p - dir * 15 - n * 8], c)
	draw_polyline([p, p - dir * 15 + n * 8, p - dir * 15 - n * 8, p], Color(0.02, 0.025, 0.04, 0.8), 1.5, true)
	var name := world.ships[i].ship_name
	var w := font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var q := p - dir * 26 + Vector2(-w * 0.5, fs * 0.35)
	q.x = clampf(q.x, open.position.x, open.end.x - w)
	# Two names on top of one another help nobody: the arrow alone will do.
	var room := Rect2(q - Vector2(4, fs), Vector2(w + 8, fs + 6))
	if not _names.any(func(r: Rect2) -> bool: return r.intersects(room)):
		_names.append(room)
		draw_string_outline(font, q, name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5, Color(0.02, 0.025, 0.04, 0.8))
		draw_string(font, q, name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(UI.TEXT, 0.9))
	_hit[i] = Rect2(p - dir * 14 - Vector2(16, 16), Vector2(32, 32))
