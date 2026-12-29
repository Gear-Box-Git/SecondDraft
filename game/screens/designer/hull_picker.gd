class_name HullPicker
extends HFlowContainer
## Cards for every hull. `chosen` gets the hull id.

static func make(current: String, chosen: Callable) -> HullPicker:
	var f := HullPicker.new()
	for h in Core.catalog["hulls"]:
		var open := Saves.unlocked(h)
		var v := UI.vbox(0)
		v.add_child(UI.label(h["name"], "Title"))
		v.add_child(UI.label("%s, %s, %d squares" % [h["class"].capitalize(), UI.count(h["decks"].size(), "deck"), h["squares"]], "Small"))
		v.add_child(UI.label("%s, %d scrap" % [UI.count(h["mounts"].size(), "mount"), h["cost"]["scrap"]], "Small", UI.DIM))
		v.add_child(UI.wrapped(h["blurb"] if open else "Not in your yard yet. Missions bring new hulls.", "Small", UI.DIM, 230 * UI.text_scale()))
		var b := UI.card(v, func() -> void:
			if open: chosen.call(h["id"])
			else: UI.toast("Not in your yard yet. Missions bring new hulls.", "bad"), "Tab")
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
