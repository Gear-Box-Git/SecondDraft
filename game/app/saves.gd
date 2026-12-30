extends Node
## Everything written to disk. Files are written whole to one side, read back, then swapped in; older copies are kept.
## `Saves.write(name, data)` and `Saves.read(name)` for any file; `Saves.profile` for what belongs to the player;
## `Saves.designs` helpers for the design library and its versions.

## Emitted when an older copy had to be used. The app shows `message`.
signal recovered(message: String)
signal designs_changed

const DIR := "user://saves"
const FORMAT := 1
## Copies are kept at least this far apart, so three quick saves cannot push out a good old one.
const SPACING := [0, 300, 3600]
const MAX_SIZE := 256 << 20

## Kept for ever: designs, unlocks, medals, seen hints, statistics.
var profile := {}
var _dirty := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	DirAccess.make_dir_recursive_absolute(DIR)
	load_profile()


func load_profile() -> void:
	var p: Variant = read("profile") if not App.is_scripted() else null
	profile = p if p is Dictionary else {}
	for k in {"designs": {}, "unlocks": [], "medals": {}, "seen": {}, "stats": {}, "campaign": {}, "fleets": {}}:
		if not profile.has(k):
			profile[k] = {} if k != "unlocks" else []


# ---- files ----

func path_of(name: String, copy := 0) -> String:
	return "%s/%s.sd%s" % [DIR, name, "" if copy == 0 else ".%d" % copy]


## `data` is a Dictionary, or text that must come back untouched (a war). `about` is a short line shown in lists.
func write(name: String, data: Variant, about := {}) -> bool:
	if App.is_scripted() and not App.allow_saves:
		return true
	var is_text := data is String
	var body: String = data if is_text else JSON.stringify(data, "", false, true)
	var head := {"format": FORMAT, "sha": body.sha256_text(), "time": int(Time.get_unix_time_from_system()), "text": is_text, "about": about}
	var path := path_of(name)
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return _failed()
	f.store_string(JSON.stringify(head) + "\n" + body)
	f.flush()
	var bad := f.get_error() != OK
	f.close()
	if bad or _parse(tmp).is_empty():
		return _failed()
	_rotate(name)
	if DirAccess.rename_absolute(tmp, path) != OK:
		return _failed()
	return true


## The saved data, or null when there is none. Falls back to older copies when the newest is damaged.
func read(name: String) -> Variant:
	var damaged := false
	for i in SPACING.size() + 1:
		var path := path_of(name, i)
		if not FileAccess.file_exists(path):
			continue
		var r := _parse(path)
		if r.is_empty():
			damaged = true
			continue
		if damaged:
			var when := _ago(int(r["head"].get("time", 0)))
			recovered.emit.call_deferred("A saved file was damaged, so the copy from %s was opened instead. Anything after that is lost." % when)
			DirAccess.copy_absolute(path_of(name), path_of(name) + ".damaged")
			DirAccess.copy_absolute(path, path_of(name))
		return r["data"]
	if damaged:
		recovered.emit.call_deferred("A saved file was damaged and no older copy could be read. The damaged file was kept beside the saves.")
		DirAccess.rename_absolute(path_of(name), path_of(name) + ".damaged")
	return null


## [{name, time, about}] newest first, for names starting with `prefix`.
func list(prefix := "") -> Array:
	var out := []
	for file in DirAccess.get_files_at(DIR):
		if file.ends_with(".sd") and file.begins_with(prefix):
			var f := FileAccess.open(DIR + "/" + file, FileAccess.READ)
			var head: Variant = JSON.parse_string(f.get_line()) if f else null
			if head is Dictionary:
				out.append({"name": file.trim_suffix(".sd"), "time": int(head.get("time", 0)), "about": head.get("about", {})})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["time"] > b["time"])
	return out


func exists(name: String) -> bool:
	return FileAccess.file_exists(path_of(name))


func remove(name: String) -> void:
	for i in SPACING.size() + 1:
		if FileAccess.file_exists(path_of(name, i)):
			DirAccess.remove_absolute(path_of(name, i))


func _parse(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_length() > MAX_SIZE or f.get_length() < 10:
		return {}
	var text := f.get_buffer(f.get_length()).get_string_from_utf8()
	var cut := text.find("\n")
	if cut < 0:
		return {}
	var j := JSON.new()
	if j.parse(text.left(cut)) != OK or not j.data is Dictionary:
		return {}
	var head: Dictionary = j.data
	var body := text.substr(cut + 1)
	if head.get("sha", "") != body.sha256_text() or int(head.get("format", 0)) > FORMAT:
		return {}
	if head.get("text", false):
		return {"head": head, "data": body}
	if j.parse(body) != OK:
		return {}
	return {"head": head, "data": Core.ints(j.data)}


func _rotate(name: String) -> void:
	var now := Time.get_unix_time_from_system()
	for i in range(SPACING.size(), 0, -1):
		var from := path_of(name, i - 1)
		var to := path_of(name, i)
		if FileAccess.file_exists(from) and (not FileAccess.file_exists(to) or now - FileAccess.get_modified_time(to) >= SPACING[i - 1]):
			DirAccess.copy_absolute(from, to)


func _failed() -> bool:
	recovered.emit("The game could not be saved. Check that the disk has room, then try again. The last good save is untouched.")
	return false


static func _ago(t: int) -> String:
	var m := int((Time.get_unix_time_from_system() - t) / 60.0)
	if m < 2: return "a minute ago"
	if m < 90: return "%d minutes ago" % m
	if m < 60 * 36: return "%d hours ago" % roundi(m / 60.0)
	return "%d days ago" % roundi(m / 1440.0)


# ---- the player's profile ----

## Call after changing `profile`. Writes once, shortly after, however many changes come together.
func touch() -> void:
	if _dirty:
		return
	_dirty = true
	await get_tree().create_timer(0.5, true, false, true).timeout
	flush()


func flush() -> void:
	if _dirty:
		_dirty = false
		write("profile", profile)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_EXIT_TREE:
		flush()


func unlocked(p: Dictionary) -> bool:
	var u: Variant = p.get("unlock")
	return u == null or u in profile["unlocks"]


# ---- the design library: id -> {design, versions: [{name, time, design}], time, star} ----

## [{id, design, time, star}], favourites first, then newest.
func design_list() -> Array:
	var out := []
	for id in profile["designs"]:
		var e: Dictionary = profile["designs"][id]
		out.append({"id": id, "design": e["design"], "time": e["time"], "star": e.get("star", false)})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["time"] > b["time"] if a["star"] == b["star"] else a["star"])
	return out


## Favourites come first wherever designs are listed.
func star_design(id: String, on: bool) -> void:
	profile["designs"][id]["star"] = on
	touch()
	designs_changed.emit()


func design_entry(id: String) -> Dictionary:
	return profile["designs"].get(id, {})


## Saves a design; a new id is made when `id` is "". Returns the id.
func put_design(design: Dictionary, id := "") -> String:
	if id == "":
		id = "d%x%03x" % [int(Time.get_unix_time_from_system()), randi() % 4096]
	var e: Dictionary = profile["designs"].get(id, {"versions": []})
	e["design"] = design.duplicate(true)
	e["time"] = int(Time.get_unix_time_from_system())
	profile["designs"][id] = e
	touch()
	designs_changed.emit()
	return id


func add_version(id: String, name: String, design: Dictionary) -> void:
	var v: Array = profile["designs"][id]["versions"]
	v.push_front({"name": name, "time": int(Time.get_unix_time_from_system()), "design": design.duplicate(true)})
	# Unnamed automatic versions go first when the list grows long.
	while v.size() > 40:
		var k := v.size() - 1
		for i in range(v.size() - 1, 0, -1):
			if v[i].get("auto", false):
				k = i
				break
		v.remove_at(k)
	touch()
	designs_changed.emit()


func delete_design(id: String) -> Dictionary:
	var e: Dictionary = design_entry(id)
	profile["designs"].erase(id)
	touch()
	designs_changed.emit()
	return e
