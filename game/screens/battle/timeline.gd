class_name BattleTimeline
extends Control
## The battle from left to right: both fleets' hull as falling curves, key moments as numbered marks, and where we are now.
## Drag or click to go there. With focus: left and right step a second, up and down go from moment to moment.

signal sought(t: float)
signal picked(moment: int)

const CURVE := 240

var seconds := 1.0
var now := 0.0:
	set(v):
		now = v
		queue_redraw()
var moments: Array = []
var chosen := -1:
	set(v):
		chosen = v
		queue_redraw()
## Two rows of CURVE values, 0..1.
var hulls := PackedFloat32Array()
## The same from the battle this one is compared with.
var before := PackedFloat32Array()
var tints := [UI.HALYARD, UI.EMBER]
var slim := false
var _drag := false
var _hover := -1


static func make(battle: SdBattle, info: Dictionary, thin := false) -> BattleTimeline:
	var l := BattleTimeline.new()
	l.seconds = maxf(info["seconds"], 0.1)
	l.moments = info["moments"]
	l.hulls = battle.hulls(CURVE)
	l.slim = thin
	for s in 2:
		l.tints[s] = BattleMarks.side_colour(info["setup"]["sides"][s]["faction"] == "ember")
	if l.tints[0] == l.tints[1]:
		l.tints[1] = UI.YELLOW
	l.custom_minimum_size = Vector2(300, 26 if thin else 128)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.focus_mode = Control.FOCUS_ALL
	l.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	return l


func _plot() -> Rect2:
	return Rect2(10, 9, size.x - 20, size.y - 18) if slim else Rect2(14, 30, size.x - 28, size.y - 30 - 26 * UI.text_scale())


func x_of(t: float) -> float:
	var r := _plot()
	return r.position.x + r.size.x * clampf(t / seconds, 0.0, 1.0)


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			var m := _moment_at(e.position)
			if m >= 0:
				picked.emit(m)
			else:
				_drag = true
				_seek(e.position.x)
		else:
			_drag = false
		accept_event()
	elif e is InputEventMouseMotion:
		if _drag:
			_seek(e.position.x)
		var h := _moment_at(e.position)
		if h != _hover:
			_hover = h
			tooltip_text = "%s  %s" % [UI.clock(moments[h]["t"]), moments[h]["title"]] if h >= 0 else ""
			queue_redraw()
	elif has_focus():
		if e.is_action_pressed("ui_left", true):
			sought.emit(maxf(0.0, now - 1.0))
			accept_event()
		elif e.is_action_pressed("ui_right", true):
			sought.emit(minf(seconds, now + 1.0))
			accept_event()


func _seek(x: float) -> void:
	var r := _plot()
	sought.emit(clampf((x - r.position.x) / r.size.x, 0.0, 1.0) * seconds)


func _moment_at(p: Vector2) -> int:
	for i in moments.size():
		if _mark(i).distance_to(p) < (9.0 if slim else 15.0):
			return i
	return -1


func _mark(i: int) -> Vector2:
	return Vector2(x_of(moments[i]["t"]), size.y * 0.5 if slim else 16.0)


func _notification(what: int) -> void:
	if what == NOTIFICATION_FOCUS_ENTER or what == NOTIFICATION_FOCUS_EXIT:
		queue_redraw()


func _draw() -> void:
	var r := _plot()
	var white := Color("f4eee4")
	var x := x_of(now)
	if slim:
		draw_rect(Rect2(r.position.x, size.y * 0.5 - 2, r.size.x, 4), Color(white, 0.28))
		draw_rect(Rect2(r.position.x, size.y * 0.5 - 2, x - r.position.x, 4), white)
		for i in moments.size():
			var p := _mark(i)
			_diamond(p, 6.0 if i != _hover else 8.0, UI.COMPUTER if moments[i]["t"] <= now else Color(UI.COMPUTER, 0.55))
		draw_rect(Rect2(x - 2, 3, 4, size.y - 6), white)
	else:
		var font := get_theme_font("font", "Label")
		var fs := int(15 * UI.text_scale())
		draw_rect(r, Color(0.0, 0.0, 0.0, 0.32))
		for k in [0.25, 0.5, 0.75]:
			draw_line(r.position + Vector2(0, r.size.y * k), Vector2(r.end.x, r.position.y + r.size.y * k), Color(white, 0.08))
		var step := 10.0 if seconds <= 70 else 20.0
		var t := 0.0
		while t <= seconds + 0.01:
			var tx := x_of(t)
			draw_line(Vector2(tx, r.end.y), Vector2(tx, r.end.y + 5), Color(white, 0.5))
			var w := font.get_string_size(UI.clock(t), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			draw_string(font, Vector2(clampf(tx - w * 0.5, 0, size.x - w), size.y - 5), UI.clock(t), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(white, 0.7))
			t += step
		if not before.is_empty():
			for s in 2:
				_curve(before, s, r, Color(tints[s], 0.45), 1.5, true)
		for s in 2:
			var fill := PackedVector2Array([Vector2(r.position.x, r.end.y)])
			for i in CURVE:
				fill.append(Vector2(r.position.x + r.size.x * i / (CURVE - 1), r.end.y - 1 - (r.size.y - 4) * hulls[s * CURVE + i]))
			fill.append(r.end)
			draw_colored_polygon(fill, Color(tints[s], 0.10))
			_curve(hulls, s, r, tints[s], 2.5, s == 1 and tints[1] == UI.YELLOW)
		for i in moments.size():
			var p := _mark(i)
			var on := i == chosen
			draw_line(p + Vector2(0, 12), Vector2(p.x, r.end.y), Color(UI.COMPUTER, 0.9 if on else 0.3), 1.5)
			draw_circle(p, 13.0 if on or i == _hover else 11.0, UI.COMPUTER if on or i == _hover else Color("10141c"), true, -1, true)
			draw_circle(p, 13.0 if on or i == _hover else 11.0, UI.COMPUTER, false, 2.0, true)
			var n := str(i + 1)
			var w := font.get_string_size(n, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
			draw_string(font, p + Vector2(-w * 0.5, 5.5), n, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("10141c") if on or i == _hover else white)
		draw_line(Vector2(x, 26), Vector2(x, r.end.y + 4), white, 2.5)
		draw_colored_polygon([Vector2(x - 7, r.end.y + 10), Vector2(x + 7, r.end.y + 10), Vector2(x, r.end.y + 1)], white)
	if has_focus():
		draw_rect(Rect2(Vector2.ONE, size - Vector2(2, 2)), white, false, 2.0)


func _curve(v: PackedFloat32Array, s: int, r: Rect2, c: Color, w: float, dashed: bool) -> void:
	var line := PackedVector2Array()
	var n := v.size() / 2
	for i in n:
		line.append(Vector2(r.position.x + r.size.x * i / (n - 1), r.end.y - 1 - (r.size.y - 4) * v[s * n + i]))
	if not dashed:
		draw_polyline(line, c, w, true)
		return
	for i in range(0, n - 3, 5):
		draw_polyline(line.slice(i, i + 4), c, w, true)


func _diamond(p: Vector2, k: float, c: Color) -> void:
	draw_colored_polygon([p + Vector2(0, -k), p + Vector2(k, 0), p + Vector2(0, k), p + Vector2(-k, 0)], c)
