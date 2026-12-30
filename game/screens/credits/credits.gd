extends Screen
## Who and what the game is made of. The full list of sources is docs/SOURCES.md; licences ship in game/licences.

func open() -> void:
	add_child(Space.make({"sky": "clear", "dust_energy": 1.2}))
	add_child(Camera3D.new())
	var p := UI.slab()
	p.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 60)
	p.offset_left = 200; p.offset_right = -200
	add_child(p)
	var v := UI.vbox(10)
	p.add_child(v)
	v.add_child(UI.label("Credits", "Big"))
	var list := UI.vbox(16)
	v.add_child(UI.scroll(list))
	for c in [
		["Second Draft", "Rules, ships, sounds and pictures were made for this game. The models are drawn by scripts in Blender, the sounds by scripts in Python. Nothing was taken from other games."],
		["Godot Engine", "Draws the picture and plays the sound. Copyright 2014 to present Godot Engine contributors, and 2007 to 2014 Juan Linietsky and Ariel Manzur. MIT licence."],
		["godot-rust", "Joins the engine to the rules. Copyright Bromeon and contributors. Mozilla Public License 2.0; the source is at github.com/godot-rust/gdext."],
		["serde, serde_json, libm, miniz_oxide", "Small Rust libraries used by the rules. MIT or Apache 2.0 licence."],
		["Barlow", "The typeface. Copyright 2017 The Barlow Project Authors, github.com/jpt/barlow. SIL Open Font License 1.1."],
	]:
		var b := UI.vbox(0)
		b.add_child(UI.label(c[0], "Title"))
		b.add_child(UI.wrapped(c[1], "Body", UI.DIM))
		list.add_child(b)
	var row := UI.hbox()
	row.add_child(UI.button("Full licences", _licences))
	row.add_child(UI.button("Back", App.back, "Go"))
	v.add_child(row)


func _licences() -> void:
	var s := UI.sheet("Licences", "", UI.HALYARD, 1100)
	var t := UI.wrapped("", "Small")
	var text := "GODOT ENGINE\n\n" + Engine.get_license_text()
	for f in DirAccess.get_files_at("res://licences"):
		if f.ends_with(".txt"):
			text += "\n\n" + f.trim_suffix(".txt").to_upper() + "\n\n" + FileAccess.get_file_as_string("res://licences/" + f)
	text += "\n\nPARTS OF GODOT\n\n"
	for c in Engine.get_copyright_info():
		text += c["name"] + "\n"
		for q in c["parts"]:
			text += "  " + ", ".join(q["copyright"]) + "  (" + q["license"] + ")\n"
	t.text = text
	s.body.add_child(t)
	var ok := UI.button("Close", s.close, "Go")
	ok.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	s.body.add_child(ok)
	s.show_up(ok)
