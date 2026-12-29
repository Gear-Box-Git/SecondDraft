class_name Stepper
extends Button
## One control that steps through choices: click the ends, or left/right with keys or a gamepad.

signal chosen(id: Variant)
var _options: Array
var _at := 0
var _label: Label


func setup(options: Array, current: Variant, on_choose: Callable, width: float) -> void:
	_options = options
	theme_type_variation = "Chip"
	# Never so narrow that a choice is cut off.
	var font := UI.theme.get_font("font", "Body")
	for o in options:
		width = maxf(width, font.get_string_size(o[1], HORIZONTAL_ALIGNMENT_LEFT, -1, UI.theme.get_font_size("font_size", "Body")).x + 32 * UI.text_scale() + 34)
	custom_minimum_size = Vector2(width, 40 * UI.text_scale())
	for i in options.size():
		if options[i][0] == current:
			_at = i
	var h := UI.hbox(4)
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 10)
	h.add_child(UI.icon("left", 16))
	_label = UI.label("", "Body")
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.clip_text = true
	_label.set_meta("keep", true)
	h.add_child(_label)
	h.add_child(UI.icon("right", 16))
	add_child(h)
	if on_choose.is_valid():
		chosen.connect(on_choose)
	pressed.connect(func() -> void:
		var left := not Settings.pad and get_local_mouse_position().x < size.x * 0.35 and get_global_rect().has_point(get_global_mouse_position())
		step(-1 if left else 1))
	_show()


func current() -> Variant:
	return _options[_at][0]


func set_current(id: Variant) -> void:
	for i in _options.size():
		if _options[i][0] == id:
			_at = i
	_show()


func step(d: int) -> void:
	_at = posmod(_at + d, _options.size())
	_show()
	chosen.emit(current())


func _show() -> void:
	_label.text = _options[_at][1]


func _gui_input(e: InputEvent) -> void:
	for d in [["ui_left", -1], ["ui_right", 1]]:
		if e.is_action_pressed(d[0], true):
			step(d[1])
			UI.sound("click")
			accept_event()
