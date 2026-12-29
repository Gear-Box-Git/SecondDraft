extends Screen
## The kit on one page, for anyone building a screen: App.go("kit") or `-- --shot kit out.png`.

func open() -> void:
	add_child(Space.make({"sky": "clear", "dust_energy": 1.4}))
	var cam := Camera3D.new()
	add_child(cam)
	var root := UI.hbox(24)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, UI.MARGIN)
	add_child(root)
	var a := UI.vbox(16)
	root.add_child(a)
	a.add_child(UI.info("The Lark, destroyer hull", "Outside: 4 of 10 mounts filled"))
	a.add_child(UI.info("Ammo", "Next to the lift, to feed guns", UI.EMBER))
	a.add_child(UI.info("Main computer", "Large, 3 by 3 squares", UI.COMPUTER, true))
	a.add_child(UI.info("Stock", "Guns 3, fuel 8, ammo 0", UI.EMBER, true))
	var s := UI.slab(UI.COMPUTER)
	var v := UI.vbox()
	v.add_child(UI.label("Smarter ship", "Title"))
	for b in [["Aim", 0.85, 0.65], ["Dodge", 0.4, 0.7], ["Manoeuvre", 0.8, -1.0]]:
		var r := UI.bar_row(b[0], UI.COMPUTER)
		r.get_meta("bar").value = b[1]
		r.get_meta("bar").next = b[2]
		v.add_child(r)
	s.add_child(v)
	a.add_child(s)
	var c := UI.vbox(16)
	root.add_child(c)
	c.add_child(UI.tabs([["u", "Upper"], ["m", "Middle"], ["l", "Lower"], ["o", "Outside"]], "m", func(_i: String) -> void: pass))
	c.add_child(UI.tabs([["u", "Small"], ["m", "Medium"], ["l", "Large"]], "l", func(_i: String) -> void: pass, "TabComputer"))
	var row := UI.hbox()
	for k in ["Tab", "TabEmber", "Chip", "Go", "GoEmber", "GoComputer", "Row"]:
		row.add_child(UI.button(k, Callable(), k, "A plain explanation of what this does."))
	c.add_child(row)
	c.add_child(UI.stepper([["a", "Balanced"], ["b", "Gunline"]], "a", func(_i: String) -> void: pass))
	c.add_child(UI.slider(0.6, 0, 1, 0.05, func(_v: float) -> void: pass))
	c.add_child(UI.line_edit("The Lark"))
	var icons := UI.hbox()
	for n in ["better", "worse", "same", "warn", "stop", "ok", "close", "plus", "left", "right", "up", "down", "undo", "redo", "lock", "star", "grip", "play", "pause", "dot", "hint"]:
		icons.add_child(UI.icon(n, 30))
	c.add_child(icons)
	var gl := UI.hbox()
	for n in ["ui_accept", "go_back", "parts", "rotate", "deck_up", "zoom_in", "cam_left", "cur_up", "undo", "click"]:
		gl.add_child(Glyph.make(n))
	c.add_child(gl)
	var call := Callout.make("Shield emitter", "Drop on a side mount", UI.EMBER, true)
	call.spot = Vector2(900, 560)
	call.dashed = true
	call.aim = func() -> Vector2: return Vector2(760, 700)
	add_child(call)
	UI.toast("Saved as \"Lark, second draft\".", "good")
	UI.toast("The lift shaft runs through here.", "bad")
