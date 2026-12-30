class_name HullPicker
extends HFlowContainer
## Cards for every hull. `chosen` gets the hull id. Hulls that `rules` do not allow say why.

static func make(current: String, chosen: Callable, rules: DraftRules = null) -> HullPicker:
	var f := HullPicker.new()
	for h in Core.catalog["hulls"]:
		var no := rules.hull(h) if rules else ("" if Saves.unlocked(h) else "Not in your yard yet. Missions bring new hulls.")
		var open := no == ""
		var v := UI.vbox(0)
		v.add_child(UI.label(h["name"], "Title"))
		v.add_child(UI.label("%s, %s, %d squares" % [h["class"].capitalize(), UI.count(h["decks"].size(), "deck"), h["squares"]], "Small"))
		v.add_child(UI.label("%s, %d scrap" % [UI.count(h["mounts"].size(), "mount"), h["cost"]["scrap"]], "Small", UI.DIM))
		v.add_child(UI.wrapped(h["blurb"] if open else no, "Small", UI.DIM, 236 * UI.text_scale()))
		v.custom_minimum_size.x = 236 * UI.text_scale()
		var b := UI.card(v, func() -> void:
			if open: chosen.call(h["id"])
			else: UI.toast(no, "bad"), "Tab")
		b.toggle_mode = true
		b.set_pressed_no_signal(h["id"] == current)
		UI._ink(b)
		b.pressed.connect(func() -> void:
			b.set_pressed_no_signal(h["id"] == current)
			UI._ink(b))
		if not open:
			v.modulate.a = 0.45
		f.add_child(b)
	return f
