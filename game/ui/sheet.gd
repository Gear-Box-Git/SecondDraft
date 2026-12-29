class_name Sheet
extends Control
## A panel over the picture. Holds focus while open, closes with back, and gives focus back afterwards.

signal closed
var body: VBoxContainer
## Buttons that must stay in sight however long the body is.
var foot: HBoxContainer
var panel: PanelContainer
var title_label: Label
## Set to stop back / Escape from closing it.
var must_choose := false
var _before: Control
var _dim: ColorRect
var _open := true
var _width := 760.0
var _scroll: ScrollContainer


func setup(title: String, sub: String, accent: Color, width: float) -> void:
	_width = width
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim = ColorRect.new()
	_dim.color = Color(0.01, 0.012, 0.02, 0.62)
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and not must_choose:
			close())
	add_child(_dim)
	var c := CenterContainer.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(c)
	panel = UI.slab(accent)
	panel.add_theme_stylebox_override("panel", UI.box(Color(UI.PANEL, 0.97), accent, Vector4(20, 16, 20, 16)))
	c.add_child(panel)
	var v := UI.vbox(12)
	panel.add_child(v)
	var head := UI.hbox()
	var words := UI.vbox(0)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_label = UI.label(title, "Title")
	words.add_child(title_label)
	if sub != "":
		words.add_child(UI.wrapped(sub, "Body", UI.DIM))
	head.add_child(words)
	var x := UI.button("", close, "Chip", "Close")
	x.custom_minimum_size = Vector2(44, 44)
	var mid := CenterContainer.new()
	mid.set_anchors_preset(Control.PRESET_FULL_RECT)
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid.add_child(UI.icon("close", 18))
	x.add_child(mid)
	x.focus_mode = Control.FOCUS_NONE
	x.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	head.add_child(x)
	v.add_child(head)
	body = UI.vbox(10)
	# Room for the focus frame, which would be cut at the edge of the scroll.
	var room := MarginContainer.new()
	room.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for m in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		room.add_theme_constant_override(m, 5)
	room.add_child(body)
	_scroll = UI.scroll(room)
	v.add_child(_scroll)
	foot = UI.hbox()
	foot.alignment = BoxContainer.ALIGNMENT_END
	foot.visible = false
	v.add_child(foot)
	modulate.a = 0.0


## Shows the sheet and gives focus to `first`, or to the first thing that takes it.
func show_up(first: Control = null) -> void:
	_before = get_viewport().gui_get_focus_owner()
	App.lock_focus(true)
	UI.clear_toasts()
	UI.close_notes()
	_fit()
	body.minimum_size_changed.connect(_fit)
	get_viewport().size_changed.connect(_fit)
	if UI.still() or App.is_scripted():
		modulate.a = 1.0
	else:
		var t := create_tween().set_parallel()
		t.tween_property(self, "modulate:a", 1.0, 0.14)
		panel.pivot_offset = panel.size / 2.0
		panel.scale = Vector2.ONE * 0.97
		t.tween_property(panel, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	UI.sound("tab")
	if first == null:
		first = App.first_focus_in(body)
	if first:
		first.grab_focus.call_deferred()


func _fit() -> void:
	var view := get_viewport_rect().size
	var w := minf(_width * lerpf(1.0, UI.text_scale(), 0.8), view.x - 60)
	_scroll.custom_minimum_size = Vector2(w - 40, minf(body.get_combined_minimum_size().y + 14, view.y - 190 * UI.text_scale() - (foot.get_combined_minimum_size().y + 12 if foot.visible else 0.0)))


func close() -> void:
	if not _open:
		return
	_open = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	closed.emit()
	if UI.top_sheet() == null:
		App.lock_focus(false)
	if is_instance_valid(_before) and _before.is_inside_tree() and _before.is_visible_in_tree() and _before.get_focus_mode_with_override() != Control.FOCUS_NONE:
		_before.grab_focus()
	UI.sound("back")
	if UI.still() or App.is_scripted():
		queue_free()
		return
	var t := create_tween()
	t.tween_property(self, "modulate:a", 0.0, 0.1)
	t.tween_callback(queue_free)
