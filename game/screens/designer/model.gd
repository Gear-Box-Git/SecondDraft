class_name DesignModel
extends RefCounted
## The ship on the board: every change goes through here, so every change can be undone and is checked at once.

signal changed(what: String)

var design := {}
## The latest Core.check of `design`.
var check := {}
## Library id, "" until first saved.
var id := ""
## What may be fitted here; null means whatever the player's yard has.
var rules: DraftRules
var _undo := []
var _redo := []


func open_design(d: Dictionary, library_id := "") -> void:
	design = d.duplicate(true)
	id = library_id
	_undo.clear()
	_redo.clear()
	refresh()


func hull() -> Dictionary:
	return Core.hull(design["hull"])


func refresh() -> void:
	check = Core.check(design)


## Runs `f` on the design as one step the player can undo. `label` says what was done: "Placed a large generator".
func step(label: String, f: Callable) -> void:
	_undo.append([label, design.duplicate(true)])
	if _undo.size() > 200:
		_undo.pop_front()
	_redo.clear()
	f.call(design)
	refresh()
	changed.emit("step")


func can_undo() -> bool:
	return not _undo.is_empty()


func can_redo() -> bool:
	return not _redo.is_empty()


func undo_label() -> String:
	return _undo.back()[0] if can_undo() else ""


func redo_label() -> String:
	return _redo.back()[0] if can_redo() else ""


func undo() -> String:
	return _shift(_undo, _redo)


func redo() -> String:
	return _shift(_redo, _undo)


func _shift(from: Array, to: Array) -> String:
	if from.is_empty():
		return ""
	var s: Array = from.pop_back()
	to.append([s[0], design])
	design = s[1]
	refresh()
	changed.emit("undo")
	return s[0]


# ---- changes ----

static func placed(part: String, deck: int, x: int, z: int, rot: bool) -> Dictionary:
	return {"part": part, "deck": deck, "x": x, "z": z, "rot": rot}


func place(p: Dictionary) -> void:
	step("Placed " + part_name(p["part"]), func(d: Dictionary) -> void: d["inside"].append(p))


func move(index: int, p: Dictionary) -> void:
	step("Moved " + part_name(p["part"]), func(d: Dictionary) -> void: d["inside"][index] = p)


func remove(index: int) -> void:
	step("Removed " + part_name(design["inside"][index]["part"]), func(d: Dictionary) -> void: take_out(d, index))


## Removes an inside part and keeps `main` pointing at the same computer.
static func take_out(d: Dictionary, index: int) -> void:
	d["inside"].remove_at(index)
	if d["main"] != null:
		if d["main"] == index:
			d["main"] = null
		elif d["main"] > index:
			d["main"] -= 1


## Puts a part on a mount, replacing what is there. `from` is the mount it came off when it is being moved; the two swap when both fit.
func mount(mount_id: String, part: String, from := "") -> void:
	step(("Moved " if from != "" else "Fitted ") + part_name(part), func(d: Dictionary) -> void: fit(d, mount_id, part, from))


static func fit(d: Dictionary, mount_id: String, part: String, from := "") -> void:
	var there := on_mount(d, mount_id)
	d["outside"] = d["outside"].filter(func(o: Dictionary) -> bool: return o["mount"] != mount_id and o["mount"] != from)
	d["outside"].append({"mount": mount_id, "part": part})
	if from != "" and from != mount_id and there != "" and Core.cannot_mount(d, from, there) == "":
		d["outside"].append({"mount": from, "part": there})


func unmount(mount_id: String) -> void:
	step("Removed " + part_name(on_mount(design, mount_id)), func(d: Dictionary) -> void:
		d["outside"] = d["outside"].filter(func(o: Dictionary) -> bool: return o["mount"] != mount_id))


func set_main(index: Variant) -> void:
	step("Chose the main computer", func(d: Dictionary) -> void: d["main"] = index)


func rename(name: String) -> void:
	step("Renamed the ship", func(d: Dictionary) -> void: d["name"] = name)


func replace_all(label: String, new_design: Dictionary) -> void:
	step(label, func(d: Dictionary) -> void:
		d.clear()
		d.merge(new_design.duplicate(true)))


# ---- questions ----

## Why this part may not be fitted at all, whatever the place, or "".
func barred(p: Dictionary) -> String:
	if rules:
		return rules.one_more(design, p)
	return "" if Saves.unlocked(p) else "Not in your yard yet. Salvage and missions bring new parts."


## Unlock names the yard may draw with here.
func unlocks() -> Array:
	return rules.unlocks() if rules else Saves.profile["unlocks"]



static func on_mount(d: Dictionary, mount_id: String) -> String:
	for o in d["outside"]:
		if o["mount"] == mount_id:
			return o["part"]
	return ""


static func extent(p: Dictionary) -> Vector2i:
	var k := Core.part(p["part"])
	return Vector2i(k["d"], k["w"]) if p["rot"] else Vector2i(k["w"], k["d"])


## Index of the inside part covering a square, or -1.
func part_at(deck: int, sq: Vector2i) -> int:
	for i in design["inside"].size():
		var p: Dictionary = design["inside"][i]
		if p["deck"] == deck and Rect2i(Vector2i(p["x"], p["z"]), extent(p)).has_point(sq):
			return i
	return -1


static func part_name(part: String) -> String:
	return "a " + Core.part(part).get("name", part).to_lower() if part != "" else "nothing"


func mount_info(mount_id: String) -> Dictionary:
	for m in hull()["mounts"]:
		if m["id"] == mount_id:
			return m
	return {}


static func has_square(h: Dictionary, deck: int, x: int, z: int) -> bool:
	if deck < 0 or deck >= h["decks"].size():
		return false
	var d: Dictionary = h["decks"][deck]
	var c: int = x - d["offset"]
	if c < 0 or c >= d["widths"].size():
		return false
	var w: int = d["widths"][c]
	var z0: int = (h["width"] - w) / 2
	return z >= z0 and z < z0 + w


## Ship-local centre of a square at floor height, as in the rules.
static func cell_pos(h: Dictionary, deck: int, x: float, z: float) -> Vector3:
	return Vector3(x + 0.5 - h["length"] / 2.0, deck * Core.deck_height - h["decks"].size() * Core.deck_height / 2.0, z + 0.5 - h["width"] / 2.0)


## Ship-local centre of a placed part at floor height.
static func part_pos(h: Dictionary, p: Dictionary) -> Vector3:
	var e := extent(p)
	return cell_pos(h, p["deck"], p["x"] + (e.x - 1) / 2.0, p["z"] + (e.y - 1) / 2.0)


## What this design needs beyond `stock` ({scrap, parts: {id: n}}): {need: {id: n}, short: {id: n}, make: scrap to make the missing ones, hull: scrap}.
## `aboard`: the ship as it flies now, when this is a refit. What it carries already need not be made.
static func bill(d: Dictionary, stock: Variant, aboard := {}) -> Dictionary:
	var need := {}
	for p in d["inside"] + d["outside"]:
		need[p["part"]] = need.get(p["part"], 0) + 1
	var carried := {}
	if not aboard.is_empty():
		for p in aboard["inside"] + aboard["outside"]:
			carried[p["part"]] = carried.get(p["part"], 0) + 1
	var short := {}
	var make := 0
	for k in need:
		var have: int = int(stock.get("parts", {}).get(k, 0)) + int(carried.get(k, 0)) if stock is Dictionary else need[k]
		if have < need[k]:
			short[k] = need[k] - have
			make += short[k] * int(Core.part(k).get("scrap", 0))
	return {"need": need, "short": short, "make": make, "hull": 0 if aboard.get("hull", "") == d["hull"] else Core.hull(d["hull"])["cost"]["scrap"]}
