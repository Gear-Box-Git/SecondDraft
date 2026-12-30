class_name FleetDesk
extends VBoxContainer
## The fleet-picking component: a head for each fleet, the ships themselves, and room below for the screen's own controls.
##
##   var desk := FleetDesk.make([mine, theirs], {"rules": [r0, r1], "editable": [true, true], "place": "dust"})
##   add_child(desk)
##   desk.foot.add_child(...)            # your own controls
##   desk.changed.connect(...)           # save `mine.data()` somewhere that outlives the screen
##   desk.come_back(args)                # in open(): takes in a ship that was on the drawing board
##
## Pressing a ship opens its sheet (drawing, swap, name, order, take away); the empty place opens the chooser.

signal changed

var fleets: Array = []
var rules: Array = []
var heads: Array = []
var lineup: FleetLineup
var foot: VBoxContainer
var head_row: HBoxContainer
## False keeps drawings out of the library (a duel's are secret).
var library := true
var ember := [false, true]
## Added to the drawing board's arguments (`until`, for a clock).
var extra := {}
## Words on the designer's button back to here.
var back_words := "Back to the fleet"


static func make(f: Array, look := {}) -> FleetDesk:
	var d := FleetDesk.new()
	d.fleets = f
	d.rules = look.get("rules", f.map(func(_x: Fleet) -> DraftRules: return DraftRules.new()))
	d.ember = look.get("ember", [false, true])
	d.library = look.get("library", true)
	d.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	d.offset_left = UI.MARGIN; d.offset_right = -UI.MARGIN; d.offset_top = look.get("top", 28); d.offset_bottom = -50
	d.add_theme_constant_override("separation", 10)
	d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	d.head_row = UI.hbox(24)
	d.add_child(d.head_row)
	if look.get("heads", true):
		for i in f.size():
			var h := FleetHead.make(f[i], d.rules[i], d.ember[i])
			d.heads.append(h)
			d.head_row.add_child(h)
	d.lineup = FleetLineup.new()
	d.lineup.fleets = f
	d.lineup.ember = d.ember
	d.lineup.editable = look.get("editable", [false, false])
	d.lineup.most = d.rules.map(func(r: DraftRules) -> int: return r.ships)
	d.lineup.place = look.get("place", "clear")
	d.lineup.base_tier = look.get("base", 0)
	d.lineup.add_words = look.get("add_words", ["Add a ship", "Add a ship"])
	d.lineup.refuse = func(side: int, i: int) -> Array: return d.rules[side].ship(d.fleets[side].ships[i]["design"]) if d.lineup.editable[side] else []
	d.add_child(d.lineup)
	d.foot = UI.vbox(8)
	d.add_child(d.foot)
	d.lineup.pressed.connect(func(side: int, i: int) -> void:
		if d.lineup.editable[side]: FleetSheets.ship(d, side, i)
		else: FleetSheets.look(d.fleets[side].ships[i], d.ember[side]))
	d.lineup.add.connect(func(side: int) -> void: FleetSheets.choose(d, side))
	return d


func _ready() -> void:
	for f: Fleet in fleets:
		f.changed.connect(_on_fleet)
	lineup.laid_out.connect(_link)
	# Below the heads: a toast on top of "Draw me an opponent" puts its Undo where the next press lands.
	lineup.laid_out.connect(func() -> void: UI.toasts_from(lineup.global_position.y + 8.0))
	lineup.refresh()


## Up from the ships leads to the buttons over them, and down again; the slabs are too far apart for the engine to guess.
func _link() -> void:
	for h: FleetHead in find_children("*", "PanelContainer", true, false).filter(func(x: Node) -> bool: return x is FleetHead):
		var side := fleets.find(h.fleet)
		var row := lineup.top_row(side) if side >= 0 else []
		var chips := h.chips.get_children().filter(func(b: Node) -> bool: return b is Button)
		if row.is_empty() or chips.is_empty():
			continue
		for b: Button in row:
			b.focus_neighbor_top = b.get_path_to(chips[0])
		for b: Button in chips:
			b.focus_neighbor_bottom = b.get_path_to(row[0])


func _on_fleet() -> void:
	lineup.refresh()
	changed.emit()


## Everything that stops the fleets from going, one sentence each. `side` -1 asks about all that can be changed.
func reasons(side := -1) -> Array:
	var o := []
	for i in fleets.size():
		if (side < 0 and lineup.editable[i]) or side == i:
			if i == 1 and lineup.base_tier > 0 and fleets[i].ships.is_empty():
				continue
			for w in rules[i].fleet(fleets[i]):
				o.append(("Their side: " if i == 1 and fleets.size() == 2 and side < 0 else "") + w)
	return o


# ---- to the drawing board and back ----

## Opens a ship on the drawing board. `only` leaves other ships from the same drawing as they are.
func draw_ship(side: int, i: int, only := false) -> void:
	var s: Dictionary = fleets[side].ships[i]
	var id: String = s.get("id", "")
	if id != "" and (only or Saves.design_entry(id).is_empty() or Saves.design_entry(id)["design"] != s["design"]):
		id = ""
	_go({"design": s["design"].duplicate(true), "id": id}, side, i, only)


## A new ship on an empty hull, which joins the fleet when the player comes back.
func draw_new(side: int, hull: String) -> void:
	_go({"design": Core.new_design(fleets[side].free_name(Core.ship_name([])), hull), "id": ""}, side, -1, false)


## An unfinished drawing from the library: to the board with it, and into the fleet afterwards.
func finish(side: int, design: Dictionary, id: String) -> void:
	_go({"design": design.duplicate(true), "id": id, "touched": true}, side, -1, false)


func _go(into: Dictionary, side: int, i: int, only: bool) -> void:
	App.screen.args["trip"] = {"side": side, "index": i, "into": into, "only": only}
	var r: Dictionary = rules[side].data()
	if rules[side].scrap > 0:
		# What this ship may cost: the whole purse less the others (ships from the same drawing change together).
		var n: int = 1 if i < 0 or only else fleets[side].sharing(i)
		var rest: int = fleets[side].cost() - (Fleet.price(fleets[side].ships[i]["design"]) * n if i >= 0 else 0)
		r["left"] = maxi(0, rules[side].scrap - rest) / n
	var a := {"design": into["design"], "id": into["id"], "into": into, "rules": r, "library": library, "done": {"text": back_words, "back": true}}
	a.merge(extra)
	App.go("designer", a)


## Call in `open()`: a ship that was on the drawing board takes its place again.
func come_back(args: Dictionary) -> void:
	var t: Variant = args.get("trip")
	args.erase("trip")
	if not t is Dictionary or not t["into"].get("touched", false):
		if t is Dictionary and t["index"] >= 0:
			lineup.focus_ship(t["side"], t["index"])
		return
	var f: Fleet = fleets[t["side"]]
	var d: Dictionary = t["into"]["design"]
	if t["index"] < 0:
		if not (d["inside"].is_empty() and d["outside"].is_empty()):
			f.add(d, t["into"]["id"])
	elif t["index"] < f.ships.size():
		f.redrawn(t["index"], d, t["into"]["id"], t["only"])
	lineup.focus_ship(t["side"], t["index"] if t["index"] >= 0 else f.ships.size() - 1)
