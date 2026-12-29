class_name Bar
extends Control
## The thin outlined bar from the concept: white outline, coloured fill. Shows a second value (`next`) as a hatched
## stretch between now and then, so a change can be read without relying on colour.

var value := 0.0: set = set_value
## -1 = nothing to compare with.
var next := -1.0:
	set(v):
		next = v
		queue_redraw()
var color := Color("cfe4ff"):
	set(v):
		color = v
		queue_redraw()
var _shown := 0.0
var _tween: Tween


static func make(tint: Color, width := 170.0) -> Bar:
	var b := Bar.new()
	b.color = tint
	b.custom_minimum_size = Vector2(width, 12)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b


func set_value(v: float) -> void:
	v = clampf(v, 0.0, 1.0)
	if is_equal_approx(v, value) and is_equal_approx(_shown, v):
		return
	value = v
	if _tween:
		_tween.kill()
	if not is_inside_tree() or UI.still():
		_shown = v
		queue_redraw()
		return
	_tween = create_tween()
	_tween.tween_method(func(x: float) -> void:
		_shown = x
		queue_redraw(), _shown, v, 0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


## Straight to `v`, for values that follow a clock of their own.
func jump(v: float) -> void:
	v = clampf(v, 0.0, 1.0)
	if _tween:
		_tween.kill()
		_tween = null
	if value != v or _shown != v:
		_shown = v
		value = v
		queue_redraw()


func _draw() -> void:
	var white := Color("f4eee4")
	draw_rect(Rect2(Vector2.ONE, size - Vector2(2, 2)), white, false, 2.0)
	var inner := Rect2(4, 4, size.x - 8, size.y - 8)
	var now := _shown
	draw_rect(Rect2(inner.position, Vector2(inner.size.x * now, inner.size.y)), color)
	if next < 0.0 or absf(next - value) < 0.004:
		return
	var a := minf(value, next)
	var b := minf(maxf(value, next), 1.0)
	var x0 := inner.position.x + inner.size.x * a
	var x1 := inner.position.x + inner.size.x * b
	# Hatched: gained in the bar's colour, lost in dark over the fill.
	var gain := next > value
	draw_rect(Rect2(x0, inner.position.y, x1 - x0, inner.size.y), Color(color, 0.25) if gain else Color("080a0f"))
	var x := x0
	while x < x1:
		draw_rect(Rect2(x, inner.position.y, minf(3.0, x1 - x), inner.size.y), color if gain else UI.BAD)
		x += 6.0
	var end := inner.position.x + inner.size.x * clampf(next, 0.0, 1.0)
	draw_rect(Rect2(end - 1.5, -3, 3, size.y + 6), white)
