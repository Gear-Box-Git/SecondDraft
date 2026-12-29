class_name ProblemsPanel
extends PanelContainer
## What is wrong and what to do about it. Pressing a line goes to the place.

signal go_to(problem: Dictionary)
var _list: VBoxContainer
var _title: Label
var _scroll: ScrollContainer
var _last: Variant = null # nothing shown yet, which is not the same as nothing wrong


func _init() -> void:
	theme_type_variation = "SlabEmber"
	var v := UI.vbox(4)
	add_child(v)
	_title = UI.label("", "Head")
	v.add_child(_title)
	_list = UI.vbox(2)
	_scroll = UI.scroll(_list)
	v.add_child(_scroll)


func show_problems(problems: Array, max_height: float) -> void:
	if problems != _last:
		_last = problems.duplicate(true)
		for c in _list.get_children():
			_list.remove_child(c)
			c.queue_free()
		var stops := 0
		var order := problems.duplicate()
		order.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["severity"] == "error" and b["severity"] != "error")
		for p in order:
			var bad: bool = p["severity"] == "error"
			stops += 1 if bad else 0
			var h := UI.hbox(9)
			var i := UI.icon("stop" if bad else "warn", 20, UI.BAD if bad else UI.YELLOW)
			i.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
			h.add_child(i)
			var t := UI.vbox(0)
			t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			t.add_child(UI.wrapped(p["text"], "Small"))
			t.add_child(UI.wrapped(p["fix"], "Small", UI.DIM))
			h.add_child(t)
			_list.add_child(UI.card(h, func() -> void: go_to.emit(p), "Row", "Show me"))
		theme_type_variation = "SlabComputer" if problems.is_empty() else "SlabEmber"
		_title.text = "Ready to build" if problems.is_empty() else (
			"%s stopping it" % UI.count(stops, "thing") if stops > 0 else "Ready, but see to %s" % ("this" if problems.size() == 1 else "these"))
	await get_tree().process_frame
	await get_tree().process_frame
	_scroll.visible = not problems.is_empty()
	_scroll.custom_minimum_size.y = minf(_list.get_combined_minimum_size().y, max_height)
