extends Node
## Everything written to disk. A file is written whole to one side, put on the disk, read back, then swapped in; three
## older copies are kept, and a copy that had to be used is always mentioned.
## `Saves.write(name, data)` and `Saves.read(name)` for any file; `Saves.profile` for what belongs to the player;
## `Saves.designs` helpers for the design library and its versions.
## When `read` or `write` cannot, `error` says why in a sentence for the player.

## Something the player must hear about what is on the disk: an older copy was used, or nothing could be written.
signal recovered(message: String)
signal designs_changed

const DIR := "user://saves"
const FORMAT := 1
## Copies are kept at least this far apart, so three quick saves cannot push out a good old one.
const SPACING := [0, 300, 3600]
const MAX_SIZE := 256 << 20
## The first line of a file is short.
const HEAD_SIZE := 64 << 10
const NEWER := "This was saved by a newer version of the game. Update the game to open it. It is left as it is."

## Where the files are. Driven by developer arguments, the game gets a folder of its own; "" when it could not have one.
var dir := DIR
var error := ""
## Kept for ever: designs, unlocks, medals, seen hints, statistics.
var profile := {}
var _dirty := false
var _waiting := false
var _made_folder := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if App.is_scripted():
		_folder_for_tests()
	if dir != "":
		DirAccess.make_dir_recursive_absolute(dir)
	load_profile()


## A game driven by developer arguments never sees the player's saves: it uses the folder in SD_SAVES, or a new one that
## is taken away at the end. Without either it does not run (see dev.gd).
func _folder_for_tests() -> void:
	dir = ""
	var real := ProjectSettings.globalize_path("user://").simplify_path()
	var want := OS.get_environment("SD_SAVES").simplify_path()
	if want != "":
		if not want.is_absolute_path() or (want + "/").begins_with(real + "/") or (real + "/").begins_with(want + "/"):
			printerr("SD_SAVES must be a whole path, away from the player's own folder.")
			return
	else:
		want = "%s/seconddraft-try-%d-%x" % [OS.get_temp_dir(), OS.get_process_id(), Time.get_ticks_usec()]
		if DirAccess.dir_exists_absolute(want):
			return
		_made_folder = true
	if DirAccess.make_dir_recursive_absolute(want) == OK:
		dir = want


func load_profile() -> void:
	var had := exists("profile")
	var p: Variant = read("profile") if had else null
	if p == null and had:
		recovered.emit.call_deferred("Your designs and medals were saved by a newer version of the game. Update the game to use them. Until then nothing new is kept." if newer("profile") else "Your designs and medals could not be opened. " + error)
	profile = p if p is Dictionary else {}
	var aside := ProfileCheck.tidy(profile)
	if aside > 0:
		recovered.emit.call_deferred("%s in your library could not be read and had to be put aside. Everything else is there." % UI.count(aside, "drawing or fleet", "drawings or fleets"))


# ---- files ----

func path_of(name: String, copy := 0) -> String:
	return "%s/%s.sd%s" % [dir, name, "" if copy == 0 else ".%d" % copy]


## `data` is a Dictionary, or text that must come back untouched (a war). `about` is a short line shown in lists.
func write(name: String, data: Variant, about := {}) -> bool:
	error = ""
	if App.is_scripted() and not App.allow_saves:
		return true
	var is_text := data is String
	var body: String = data if is_text else JSON.stringify(data, "", false, true)
	if data == null or (data is Dictionary and data.is_empty()) or body.strip_edges() == "":
		return _failed("There was nothing to save, which should not happen. The last good save is untouched.")
	if newer(name):
		return _failed("There is a save here from a newer version of the game, and it is left as it is. Save somewhere else, or update the game.")
	var head := {"format": FORMAT, "sha": body.sha256_text(), "time": int(Time.get_unix_time_from_system()), "text": is_text, "about": about,
		"rules": Core.version.get("rules", 0), "game": Core.version.get("game", "")}
	var path := path_of(name)
	var tmp := path + ".tmp"
	if not DirAccess.dir_exists_absolute(dir): # somebody may have tidied it away
		DirAccess.make_dir_recursive_absolute(dir)
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return _failed("The game may not write in its save folder. Check that the folder is not read-only and that the disk has room. The last good save is untouched.")
	f.store_string(JSON.stringify(head) + "\n" + body)
	f.flush()
	var bad := f.get_error() != OK
	f.close()
	if not bad:
		Core.sd.settle_file(ProjectSettings.globalize_path(tmp))
	if bad or not _whole(tmp):
		DirAccess.remove_absolute(tmp)
		return _failed("The game could not be saved: the disk seems to be full. Make some room, then save again. The last good save is untouched.")
	_rotate(name)
	if DirAccess.rename_absolute(tmp, path) != OK:
		return _failed("The game could not be saved: another program may be using the save folder. Try again in a moment. The last good save is untouched.")
	return true


## The saved data, or null when there is none to be had (see `error`). Falls back to older copies, and says so.
## `accept`, if given, tries the data out; what it refuses counts as damaged.
func read(name: String, accept := Callable()) -> Variant:
	error = ""
	var why := ""
	var torn := []
	_finish_swap(name)
	for i in SPACING.size() + 1:
		var path := path_of(name, i)
		if not FileAccess.file_exists(path):
			if i == 0:
				why = "is missing"
			continue
		var r := _parse(path)
		if r.get("newer", false):
			if i == 0:
				error = NEWER
				return null
			continue
		if r.is_empty() or (accept.is_valid() and not accept.call(r["data"])):
			if i == 0:
				why = "is damaged"
			if r.is_empty():
				torn.append(path)
			continue
		if why != "":
			recovered.emit.call_deferred("The newest save file %s, so the copy from %s was opened instead. Anything after that is lost." % [why, _ago(int(r["head"].get("time", 0)))])
			if FileAccess.file_exists(path_of(name)):
				_copy(path_of(name), path_of(name) + ".damaged")
			_copy(path, path_of(name))
		return r["data"]
	if exists(name):
		error = "This save is damaged, and no older copy of it can be read."
		if not torn.is_empty():
			error += " The damaged file was put aside, in the same folder."
			for path: String in torn:
				DirAccess.rename_absolute(path, path + ".damaged")
	else:
		error = "There is no such save."
	return null


## What `read` would give, without a word to the player and without touching any file. null when there is nothing sound.
func peek(name: String, accept := Callable()) -> Variant:
	for path: String in [path_of(name)] + range(1, SPACING.size() + 1).map(func(i: int) -> String: return path_of(name, i)) + [path_of(name) + ".tmp"]:
		var r := _parse(path)
		if r.get("newer", false) and path == path_of(name):
			return null
		if r.has("data") and (not accept.is_valid() or accept.call(r["data"])):
			return r["data"]
	return null


## [{name, time, about, older, newer, rules}] newest first, for names starting with `prefix`. `older`: only a copy is left.
func list(prefix := "") -> Array:
	var names := {}
	for file in DirAccess.get_files_at(dir) if dir != "" else PackedStringArray():
		var cut := file.find(".sd")
		if cut > 0 and file.begins_with(prefix) and file.substr(cut) in [".sd", ".sd.1", ".sd.2", ".sd.3", ".sd.tmp"]:
			names[file.left(cut)] = true
	var out := []
	for n: String in names:
		_finish_swap(n)
		for i in SPACING.size() + 1:
			var head := _head(path_of(n, i))
			if head.is_empty():
				continue
			out.append({"name": n, "time": ProfileCheck._number(head.get("time")), "about": _about(head.get("about")), "older": i > 0, "newer": _is_newer(head, n), "rules": ProfileCheck._number(head.get("rules"))})
			break
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["time"] > b["time"])
	return out


## There is something to open, if only an older copy.
func exists(name: String) -> bool:
	return range(SPACING.size() + 1).any(func(i: int) -> bool: return FileAccess.file_exists(path_of(name, i))) or FileAccess.file_exists(path_of(name) + ".tmp") and _whole(path_of(name) + ".tmp")


## Was the newest file written by a version of the game that knows more than this one?
func newer(name: String) -> bool:
	return _is_newer(_head(path_of(name)), name)


## Which rules the newest file was written under; 0 for those from before this was noted, or when it cannot be told.
func rules_of(name: String) -> int:
	return ProfileCheck._number(_head(path_of(name)).get("rules"))


## The newest goes last, so that an interrupted tidying never leaves an old copy to come back as if it were the save.
func remove(name: String) -> void:
	for end in [".damaged", ".1.damaged", ".2.damaged", ".3.damaged", ".tmp", ".3", ".2", ".1", ""]:
		if FileAccess.file_exists(path_of(name) + end):
			DirAccess.remove_absolute(path_of(name) + end)


## A profile is only a matter of format; everything else also holds things that belong to one version of the rules.
static func _is_newer(head: Dictionary, name: String) -> bool:
	return ProfileCheck._number(head.get("format")) > FORMAT or (name != "profile" and ProfileCheck._number(head.get("rules")) > Core.version.get("rules", 1 << 30))


## The first line of a file, or {}.
func _head(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_length() < 10:
		return {}
	var b := f.get_buffer(mini(f.get_length(), HEAD_SIZE))
	var cut := b.find(10)
	var j := JSON.new()
	if cut < 0 or j.parse(b.slice(0, cut).get_string_from_utf8()) != OK or not j.data is Dictionary or not j.data.get("sha") is String:
		return {}
	return j.data


## What lists show, in the kinds they expect.
static func _about(v: Variant) -> Dictionary:
	var out := {}
	if v is Dictionary:
		for k: Variant in v:
			if k in ["auto", "keep", "star"]:
				out[k] = ProfileCheck.yes(v[k])
			elif k == "key":
				out[k] = ProfileCheck._number(v[k])
			elif v[k] is String:
				out[k] = v[k].left(200)
	return out


## {head, data}, {newer: true}, or {} when it is damaged.
func _parse(path: String, only_whole := false) -> Dictionary:
	var head := _head(path)
	if head.is_empty():
		return {}
	if _is_newer(head, path.get_file().get_slice(".", 0)):
		return {"newer": true}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_length() > MAX_SIZE:
		return {}
	var b := f.get_buffer(f.get_length())
	b = b.slice(b.find(10) + 1)
	var sum := HashingContext.new()
	sum.start(HashingContext.HASH_SHA256)
	if not b.is_empty():
		sum.update(b)
	if head["sha"] != sum.finish().hex_encode():
		return {}
	var body := b.get_string_from_utf8()
	if only_whole or ProfileCheck.yes(head.get("text")):
		return {"head": head, "data": body}
	var j := JSON.new()
	if j.parse(body) != OK:
		return {}
	return {"head": head, "data": Core.ints(j.data)}


func _whole(path: String) -> bool:
	return not _parse(path, true).is_empty()


## The game stopped after writing a new file and before swapping it in: the new one is whole, so it counts.
func _finish_swap(name: String) -> void:
	var path := path_of(name)
	if not FileAccess.file_exists(path) and FileAccess.file_exists(path + ".tmp") and _whole(path + ".tmp"):
		DirAccess.rename_absolute(path + ".tmp", path)


## Copies to one side first: on a full disk the copy that was there stays whole.
static func _copy(from: String, to: String) -> void:
	if DirAccess.copy_absolute(from, to + ".part") == OK and FileAccess.get_size(to + ".part") == FileAccess.get_size(from):
		DirAccess.rename_absolute(to + ".part", to)
	elif FileAccess.file_exists(to + ".part"):
		DirAccess.remove_absolute(to + ".part")


func _rotate(name: String) -> void:
	var now := Time.get_unix_time_from_system()
	for i in range(SPACING.size(), 0, -1):
		var from := path_of(name, i - 1)
		var to := path_of(name, i)
		if FileAccess.file_exists(from) and (not FileAccess.file_exists(to) or absf(now - FileAccess.get_modified_time(to)) >= SPACING[i - 1]) and _whole(from):
			_copy(from, to)


func _failed(why: String) -> bool:
	error = why
	recovered.emit(why)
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
	_dirty = true
	if _waiting:
		return
	_waiting = true
	await get_tree().create_timer(0.5, true, false, true).timeout
	_waiting = false
	flush()


## False when there is something to keep and it could not be written. It stays waiting for the next chance.
func flush() -> bool:
	if _dirty and not newer("profile"):
		_dirty = not write("profile", profile)
	return not _dirty or newer("profile")


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_EXIT_TREE:
		flush()
	if what == NOTIFICATION_EXIT_TREE and _made_folder and dir != "":
		for f in DirAccess.get_files_at(dir):
			DirAccess.remove_absolute(dir + "/" + f)
		DirAccess.remove_absolute(dir)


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
	var fresh := id == ""
	while id == "" or (fresh and profile["designs"].has(id)): # two kept in one second must not share a name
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
