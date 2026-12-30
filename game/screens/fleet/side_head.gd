class_name FleetHead
extends PanelContainer
## The slab above one fleet: its name, what it costs, how much is left, and what can be done with the whole of it.

var fleet: Fleet
var rules: DraftRules
var _title: Label
var _line: Label
var _bar: Bar
var _why: Label
var chips: HFlowContainer


static func make(f: Fleet, r: DraftRules, ember: bool) -> FleetHead:
	var h := FleetHead.new()
	h.fleet = f
	h.rules = r
	h.theme_type_variation = "SlabEmber" if ember else "Slab"
	h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var v := UI.vbox(4)
	h.add_child(v)
	var top := UI.hbox(14)
	v.add_child(top)
	h._title = UI.label("", "Title")
	h._title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	h._title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(SideMark.make(ember, 20))
	top.add_child(h._title)
	h._line = UI.label("", "Num")
	h._line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(h._line)
	h._bar = Bar.make(UI.EMBER if ember else UI.HALYARD, 0)
	h._bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(h._bar)
	h._why = UI.wrapped("", "Small", UI.TEXT)
	v.add_child(h._why)
	h.chips = UI.flow(8)
	v.add_child(h.chips)
	f.changed.connect(h.refresh)
	h.refresh()
	return h


func chip(text: String, act: Callable, tip := "", kind := "Chip") -> Button:
	var b := UI.button(text, act, kind, tip)
	chips.add_child(b)
	chips.visible = true
	return b


func refresh() -> void:
	_title.text = fleet.name
	var c := fleet.cost()
	var n := fleet.ships.size()
	var s := UI.count(n, "ship") if n > 0 else "No ships yet"
	if rules and rules.scrap > 0:
		var left := rules.scrap - c
		s += ", %s scrap left" % UI.num(left) if left >= 0 else ", %s scrap over" % UI.num(-left)
		_bar.value = clampf(float(c) / rules.scrap, 0.0, 1.0)
		_line.add_theme_color_override("font_color", UI.BAD if left < 0 else UI.TEXT)
	elif n > 0:
		s += ", %s scrap" % UI.num(c)
	_bar.visible = rules != null and rules.scrap > 0
	_line.text = s
	_why.text = fleet.why
	_why.visible = fleet.why != ""
	chips.visible = chips.get_child_count() > 0
