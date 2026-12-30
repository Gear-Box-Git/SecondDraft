extends SceneTree
## Writes the notices of everything inside this build of Godot. Run by tools/licences.sh: godot --headless -s tools/licences.gd -- <file>


func _init() -> void:
	var out := FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
	out.store_string("Godot Engine %s and the works of others inside it\n\n%s\n" % [Engine.get_version_info()["string"], Engine.get_license_text()])
	out.store_string("\n==== Who made the parts, and under which licence ====\n")
	for c in Engine.get_copyright_info():
		out.store_string("\n%s\n" % c["name"])
		for p in c["parts"]:
			for who in p["copyright"]:
				out.store_string("  Copyright %s\n" % who)
			out.store_string("  Licence: %s\n" % p["license"])
	var texts := Engine.get_license_info()
	for name: String in texts:
		out.store_string("\n==== %s ====\n\n%s\n" % [name, texts[name]])
	out.close()
	quit()
