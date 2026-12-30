extends CanvasLayer
## Pictures a second and how long the slowest recent one took, in the top right corner. Settings turns it on.

const KEEP := 120
var _took := PackedFloat32Array()
var _at := 0
var _was := 0
var _shown := 0
var _label: Label


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	_took.resize(KEEP)
	_label = Label.new()
	_label.theme = UI.theme
	_label.theme_type_variation = "Small"
	_label.add_theme_constant_override("outline_size", 6)
	_label.add_theme_color_override("font_outline_color", Color(0.02, 0.025, 0.04, 0.9))
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 6)
	_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	add_child(_label)


func _process(_dt: float) -> void:
	var now := Time.get_ticks_usec()
	if _was > 0:
		_took[_at % KEEP] = (now - _was) / 1000.0
		_at += 1
	_was = now
	if _at == 0 or now - _shown < 250000:
		return
	_shown = now
	var some := _took.slice(0, mini(_at, KEEP))
	var sum := 0.0
	var worst := 0.0
	for ms in some:
		sum += ms
		worst = maxf(worst, ms)
	var mean := sum / some.size()
	_label.theme = UI.theme
	_label.text = "%d a second · %.1f ms · slowest %.1f ms" % [roundi(1000.0 / maxf(mean, 0.01)), mean, worst]
