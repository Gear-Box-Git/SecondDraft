class_name PartPicker
extends VBoxContainer
## Kinds of part along the bottom, and a card for each size of the chosen kind.

## Mouse went down on a card: the part should be carried.
signal picked(part: String)
## A card is under the pointer or has focus ("" when none): show what it would change.
signal eyed(part: String)

const INSIDE := [["generator", "Generators"], ["battery", "Batteries"], ["engine", "Engines"], ["fuel", "Fuel"], ["shield_core", "Shield cores"],
	["ammo", "Ammo"], ["computer", "Computers"], ["repair", "Repair"], ["hangar", "Hangars"], ["bomb_bay", "Bomb bays"], ["cargo", "Cargo"]]
const OUTSIDE := [["gun", "Guns"], ["beam", "Beams"], ["pd", "Point defence"], ["missile", "Missile racks"], ["booster", "Boosters"],
	["emitter", "Shield emitters"], ["sensor", "Sensors"], ["armour", "Armour"]]
## What `output` means, per kind.
const MAKES := {"generator": "makes %s", "battery": "stores %s", "engine": "thrust %s", "fuel": "holds %s", "shield_core": "strength %s", "ammo": "%s shots",
	"computer": "", "repair": "mends %s a second", "hangar": "%s fighters", "bomb_bay": "%s bombs", "cargo": "room for %s"}
var model: DesignModel
var stock: Variant = null
var kind := {"in": "engine", "out": "gun"}
var side := ""
var cards: HFlowContainer
var tabs: HFlowContainer
var _less := 0
var _rows := {} # "cards"/"tabs" -> the ScrollContainer around it
var _fitted := []


func setup(m: DesignModel, s: Variant) -> void:
	model = m
	stock = s
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 12)
	for k in ["cards", "tabs"]:
		var slide := ScrollContainer.new()
		slide.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		slide.follow_focus = true
		slide.mouse_filter = Control.MOUSE_FILTER_PASS
		_rows[k] = slide
		add_child(slide)
	cards = UI.flow()
	cards.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows["cards"].add_child(cards)


func show_side(outside: bool) -> void:
	var want := "out" if outside else "in"
	if side == want:
		return
	side = want
	if tabs:
		_rows["tabs"].remove_child(tabs)
		tabs.queue_free()
	var items := []
	for k in OUTSIDE if outside else INSIDE:
		if not parts_of(k[0]).is_empty():
			items.append(k)
	tabs = UI.tabs(items, kind[side], choose)
	tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows["tabs"].add_child(tabs)
	_fill()


func choose(k: String) -> void:
	kind[side] = k
	UI.select_tab(tabs, k)
	for b in tabs.get_children():
		if b.get_meta("id") == k: _rows["tabs"].ensure_control_visible.call_deferred(b)
	_fitted = []
	fit(size.x)


## Next or last kind, for a gamepad's shoulder buttons.
func turn(step: int) -> void:
	var ids := tabs.get_children().map(func(b: Node) -> String: return b.get_meta("id"))
	choose(ids[posmod(ids.find(kind[side]) + step, ids.size())])


func parts_of(k: String) -> Array:
	var cls: String = model.hull()["class"]
	return (Core.catalog["inside"] + Core.catalog["outside"]).filter(func(p: Dictionary) -> bool:
		return p["kind"] == k and (p.get("only", []).is_empty() or cls in p["only"]))


## Why this part cannot be used on this ship at all, or "".
func barred(p: Dictionary) -> String:
	var no := model.barred(p)
	if no != "":
		return no
	if Core.outside.has(p["id"]):
		var why := ""
		for m in model.hull()["mounts"]:
			why = Core.cannot_mount(model.design, m["id"], p["id"])
			if why == "":
				return ""
		return "No mount on this hull takes it."
	return ""


## Keeps the cards on one row: pictures go first when it is tight, then the small print (it is in the tip as well).
func fit(width: float) -> void:
	if side == "":
		return
	var key := [width, UI.text_scale(), kind[side], side, stock]
	if key == _fitted:
		return
	_fitted = key
	for l in 3:
		_less = l
		_fill()
		var need := 0.0
		for c in cards.get_children():
			need += c.get_child(0).get_combined_minimum_size().x + 10
		if need - 10 <= width:
			break
	for row: Control in [cards, tabs]:
		# With large words both rows slide sideways instead of piling up over the ship.
		var long := 0.0
		for c: Control in row.get_children():
			long += maxf(c.get_combined_minimum_size().x, (c.get_child(0).get_combined_minimum_size().x + 24) if c.get_child_count() > 0 else 0.0) + 10
		row.custom_minimum_size.x = long if UI.big_text() and long > width else 0.0


func _fill() -> void:
	for c in cards.get_children():
		cards.remove_child(c)
		c.queue_free()
	var accent := "TabComputer" if kind[side] == "computer" else "Tab"
	for p in parts_of(kind[side]):
		cards.add_child(_card(p, accent))


func _card(p: Dictionary, accent: String) -> Button:
	var why := barred(p)
	var h := UI.hbox(10)
	var pic := Thumbs.rect(p["id"], 64 * UI.text_scale())
	pic.visible = _less == 0
	h.add_child(pic)
	var v := UI.vbox(-2)
	v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var plain: bool = p.get("unlock") == null and p["kind"] != "gun" and p["kind"] != "pd"
	v.add_child(UI.label(UI.size_word(p["size"]) if plain else p["name"], "Head"))
	if _less < 2:
		v.add_child(UI.label(brief(p), "Small", UI.DIM))
	if stock is Dictionary:
		var have := int(stock.get("parts", {}).get(p["id"], 0))
		v.add_child(UI.label("%d in stock" % have if have > 0 else "%d scrap" % p["scrap"], "Small", UI.TEXT if have > 0 else UI.EMBER))
	h.add_child(v)
	if why != "" and model.rules and model.barred(p) != "" and _less < 2:
		v.get_child(1).text = "Not allowed here"
	if why != "":
		h.modulate.a = 0.45
		if model.barred(p) != "":
			h.add_child(UI.icon("lock", 18))
	var b := UI.card(h, Callable(), accent)
	b.set_meta("part", p["id"])
	UI.tip(b, (p["blurb"] if why == "" else why) + "\n" + full(p), p["name"])
	# On press, not release, so it can be dragged straight off the shelf.
	b.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	b.pressed.connect(func() -> void:
		if why != "":
			UI.toast(why, "bad")
		else:
			picked.emit(p["id"]))
	b.mouse_entered.connect(func() -> void: eyed.emit(p["id"] if why == "" else ""))
	b.mouse_exited.connect(func() -> void: eyed.emit(""))
	b.focus_entered.connect(func() -> void:
		if Settings.pad: eyed.emit(p["id"] if why == "" else ""))
	b.focus_exited.connect(func() -> void: eyed.emit(""))
	return b


func focus_cards() -> void:
	for c in cards.get_children():
		if c.get_meta("part") == get_meta("last", ""):
			c.grab_focus()
			return
	if cards.get_child_count() > 0:
		cards.get_child(0).grab_focus()


## "4 squares, makes 36"
static func brief(p: Dictionary) -> String:
	if Core.inside.has(p["id"]):
		var n: int = p["w"] * p["d"]
		var s := UI.count(n, "square")
		if p["kind"] == "computer":
			return s
		return s + ", " + MAKES[p["kind"]] % UI.num(p["output"], 0 if p["output"] == floorf(p["output"]) else 1)
	match p["kind"]:
		"gun": return UI.count(p["barrels"], "barrel") + ", " + p["size"]
		"beam": return "no ammo, uses %d power" % p["draw"]
		"pd": return "%s mount" % UI.size_word(p["size"])
		"missile": return UI.count(p["tubes"], "tube") + ", " + p["size"]
		"booster": return "thrust %d" % p["thrust"]
		"emitter": return "covers %d%%" % roundi(minf(p["cover"], 1.0) * 100)
		"sensor": return "+%d aim, +%d%% sight" % [p["aim"], roundi(p["sight"] * 100)]
	return "stops %d" % p["plate"]


static func full(p: Dictionary) -> String:
	var out := []
	if p["kind"] == "computer":
		out.append("Aim %d, dodge %d, manoeuvre %d. Follows %s." % [p["aim"], p["dodge"], p["manoeuvre"], UI.count(p["orders"], "order")])
	if p.get("damage", 0) > 0:
		out.append("Damage %s, every %s s, reaches %d." % [UI.num(p["damage"] * maxi(1, maxi(p.get("barrels", 0), p.get("tubes", 0)))), UI.num(p["reload"], 1), p["range"]])
	out.append("Weighs %d." % p["mass"] + (" Uses %d power." % p["draw"] if p["draw"] > 0 else "") + " Costs %d scrap." % p["scrap"])
	return " ".join(out)
