class_name Speech
extends VBoxContainer
## People saying their piece, one after the other. A press shows the next line; those before stay readable.

signal done
var _lines := []
var _at := -1
var _wait := 0.0
var _px := 74.0
var _box: VBoxContainer
var _scroll: ScrollContainer


static func make(lines: Array, px := 74.0) -> Speech:
	var s := Speech.new()
	s._lines = lines
	s._px = px
	s.add_theme_constant_override("separation", 10)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	s._box = UI.vbox(14)
	s._scroll = UI.scroll(s._box)
	s.add_child(s._scroll)
	return s


func _ready() -> void:
	next(true)


func finished() -> bool:
	return _at >= _lines.size() - 1


func next(first := false) -> void:
	if finished():
		return
	for c in _box.get_children():
		c.modulate.a = 0.6
		(c.get_child(0) as Emblem).talking = false
	_at += 1
	var l: Dictionary = _lines[_at]
	var h := UI.hbox(16)
	var e := Emblem.make(l["who"], _px)
	e.talking = true
	h.add_child(e)
	var v := UI.vbox(0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var p := Emblem.person(l["who"])
	var top := UI.hbox(10)
	top.add_child(UI.label(p["name"], "Head", Emblem.accent(l["who"])))
	top.add_child(UI.label(p["role"], "Small", UI.DIM))
	v.add_child(top)
	v.add_child(UI.wrapped(l["text"], "Body"))
	h.add_child(v)
	_box.add_child(h)
	UI.arrive(h)
	UI.sound(Emblem.voice(l["who"]))
	_wait = WarTalk.reading(l["text"])
	if finished():
		done.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	if is_inside_tree():
		_scroll.scroll_vertical = 99999


func all() -> void:
	while not finished():
		next()


func _process(dt: float) -> void:
	if finished() or UI.top_sheet() != null:
		return
	_wait -= dt
	if _wait <= 0.0:
		next()
