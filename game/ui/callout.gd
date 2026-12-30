class_name Callout
extends Control
## A slab joined by a thin line to something in the picture, as in the concept. Place the slab with `spot`
## (viewport position), and tell it what to point at with `aim` (a Callable giving a viewport position).

var panel: PanelContainer
var aim := Callable()
var accent := UI.HALYARD
var dashed := false
var line_width := 2.5
## Where the slab sits, or a Callable giving it each frame.
var spot: Variant = Vector2.ZERO


static func make(title: String, body: String, tint: Color, filled := false) -> Callout:
	var c := Callout.new()
	c.accent = tint
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.panel = UI.info(title, body, tint, filled)
	c.panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(c.panel)
	return c


func words(title: String, body: String) -> void:
	panel.get_meta("title").text = title
	panel.get_meta("body").text = body
	panel.get_meta("body").visible = body != ""
	panel.reset_size()


func _process(_dt: float) -> void:
	if is_visible_in_tree():
		var p: Vector2 = spot.call() if spot is Callable else spot
		panel.position = p.clamp(Vector2(8, 8), (get_viewport_rect().size - panel.size - Vector2(8, 8)).max(Vector2(8, 8)))
		queue_redraw()


func _draw() -> void:
	if not aim.is_valid():
		return
	var to: Variant = aim.call()
	if to == null:
		return
	var r := panel.get_rect()
	# Leave from the nearest edge, like a drawn note.
	var from := Vector2(clampf(to.x, r.position.x + r.size.x * 0.2, r.end.x - r.size.x * 0.2), r.position.y if to.y < r.position.y else r.end.y)
	if to.y > r.position.y - 6 and to.y < r.end.y + 6:
		from = Vector2(r.position.x if to.x < r.position.x else r.end.x, r.get_center().y)
	if r.has_point(to):
		return
	if dashed:
		draw_dashed_line(from, to, accent, line_width, 12.0, true, true)
	else:
		draw_line(from, to, accent, line_width, true)
	draw_circle(to, 6.0, accent, true, -1, true)
