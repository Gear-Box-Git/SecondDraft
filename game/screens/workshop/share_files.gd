class_name ShareFiles
extends RefCounted
## Codes in and out of files. A shared file (.sd1) is plain text holding one code; nothing in it is ever run.

const FILTER := "*.sd1;Second Draft files"
## Longest file worth reading: a code is at most 120,000 letters.
const MOST := 150_000


## Asks where to put it, then writes. `said` gets a plain sentence and whether it worked.
static func save(name: String, code: String, said: Callable) -> void:
	_ask(true, safe_name(name) + ".sd1", func(path: String) -> void:
		if not path.to_lower().ends_with(".sd1"):
			path += ".sd1"
		var bad := write(path, code)
		said.call(bad if bad != "" else "Saved as %s." % path.get_file(), bad == ""))


## Asks for a file, then reads it. `got` gets the text inside, or "" and why not.
static func open(got: Callable) -> void:
	_ask(false, "", func(path: String) -> void:
		var r := read(path)
		got.call(r[0], r[1]))


## "" when written, else a plain sentence.
static func write(path: String, code: String) -> String:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return "The file could not be written there. Try another folder."
	f.store_string(code + "\n")
	f.flush()
	return "" if f.get_error() == OK else "The file could not be written. Check that the disk has room."


## [text, ""] or ["", why not].
static func read(path: String) -> Array:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ["", "That file could not be opened."]
	if f.get_length() > MOST:
		return ["", "That file is far too big to be one of ours."]
	var b := f.get_buffer(f.get_length())
	for x in b:
		if x > 126 or (x < 32 and x not in [9, 10, 13]):
			return ["", "That is not a Second Draft file."]
	var t := b.get_string_from_ascii().strip_edges()
	return [t, "" if t != "" else "That file is empty."]


static func safe_name(name: String) -> String:
	var out := ""
	for ch in name:
		out += ch if ch.is_valid_identifier() or ch.is_valid_int() or ch in [" ", "-"] else ""
	out = out.strip_edges().left(48)
	return out if out != "" else "Second Draft"


static func _ask(saving: bool, name: String, chosen: Callable) -> void:
	var title := "Save as a file" if saving else "Open a file"
	var dir := OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	if DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE):
		DisplayServer.file_dialog_show(title, dir, name, false, DisplayServer.FILE_DIALOG_MODE_SAVE_FILE if saving else DisplayServer.FILE_DIALOG_MODE_OPEN_FILE,
			PackedStringArray([FILTER]), func(ok: bool, paths: PackedStringArray, _which: int) -> void:
				if ok and not paths.is_empty(): chosen.call(paths[0]))
		return
	# Systems without a file window of their own get the engine's.
	var d := FileDialog.new()
	d.access = FileDialog.ACCESS_FILESYSTEM
	d.file_mode = FileDialog.FILE_MODE_SAVE_FILE if saving else FileDialog.FILE_MODE_OPEN_FILE
	d.filters = PackedStringArray([FILTER])
	d.title = title
	d.current_dir = dir
	d.current_file = name
	d.theme = UI.theme
	App.add_child(d)
	d.file_selected.connect(chosen)
	d.visibility_changed.connect(func() -> void:
		if not d.visible: d.queue_free())
	d.popup_centered_ratio(0.7)
