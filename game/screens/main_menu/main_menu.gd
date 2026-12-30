extends Screen
## The first thing seen: a ship in cold light at the edge of the burning dust, and where to go.

var _rig: Node3D
var _ship: Node3D
var _t := 0.0
var _list: VBoxContainer
var _glow: OmniLight3D

## name of a screen, words, a line about it, what must exist for it to show.
const PLACES := [
	["campaign", "Campaign", "Twelve missions along the front line.", {}],
	["conquest", "Conquest", "A new belt every time. Either side.", {}],
	["challenges", "Challenges", "Twenty-four odd jobs, with medals.", {}],
	["skirmish", "Skirmish", "Pick two fleets and watch.", {}],
	["test_range", "Test range", "Shoot, and read the figures.", {}],
	["duel", "Local duel", "Two designers, one machine.", {}],
	["designs", "Your designs", "The drawing board is here.", {}],
	["workshop", "Workshop", "Share fleets and replays.", {}],
]


func open() -> void:
	add_child(Space.make({"sky": "front", "dust_energy": 0.7, "dust_tint": Vector3(1.1, 0.88, 0.76), "ambient": 0.32, "key": 2.1, "rim": 2.0,
		"sun_dir": Vector3(0.45, -0.6, -0.66), "rim_dir": Vector3(-0.95, 0.05, 0.1), "shadow_far": 90.0}))
	_rig = Node3D.new()
	add_child(_rig)
	var cam := Camera3D.new()
	cam.fov = 30
	cam.position = Vector3(-1.4, 4.0, 42.5)
	cam.rotation = Vector3(-0.1, 0.0, 0)
	cam.h_offset = -6.9
	add_child(cam)
	_ship = Models.ship(_favourite())
	_rig.add_child(_ship)
	Models.plumes(_ship, 0.75)
	_rig.rotation = Vector3(0.05, 0.42, 0.03)

	var big := UI.big_text()
	var left := UI.vbox(4)
	left.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	left.offset_left = UI.MARGIN + 24
	left.offset_top = 24 if big else 56
	left.offset_bottom = -24
	add_child(left)
	var name := UI.label("Second Draft", "Huge")
	left.add_child(name)
	left.add_child(UI.label("Draw the ship. Let it fly itself. Draw it better.", "Title", UI.HALYARD))
	left.add_child(UI.spacer(8 if big else 22))
	# However many places there are, and however large the words, Settings and Quit stay in the picture.
	_list = UI.vbox(8)
	var all := UI.scroll(_list)
	left.add_child(all)
	WarGame.campaign_settle()
	var last := Saves.list("war_").filter(func(x: Dictionary) -> bool: return not x["newer"])
	# Between missions the newest thing is the campaign itself. An older save of a mission must not pass for it.
	var story := Saves.list("campaign").filter(func(x: Dictionary) -> bool: return x["name"] == "campaign" and not x["newer"])
	if not story.is_empty() and not Saves.exists("war_campaign") and (last.is_empty() or story[0]["time"] >= last[0]["time"]):
		_entry("Continue", story[0]["about"].get("title", "Your campaign"), func() -> void: App.go("campaign"), "Go")
	elif not last.is_empty() and App.has_screen("war"):
		var about: Dictionary = last[0]["about"]
		_entry("Continue", about.get("title", "Your last war"), func() -> void: WarSheets.open_save(null, last[0]["name"]), "Go")
	# The campaign teaches the game, so a newcomer is shown to it. The rest stand two by two and all fit in the picture.
	var pairs := GridContainer.new()
	pairs.columns = 2
	pairs.add_theme_constant_override("h_separation", 8)
	pairs.add_theme_constant_override("v_separation", 8)
	for p in PLACES:
		if App.has_screen(p[0]):
			var first: bool = p[0] == "campaign" and last.is_empty() and story.is_empty()
			_entry(p[1], p[2] if not first else "Start here. Your first battle is three minutes away.", func() -> void: App.go(p[0]), "Go" if first else "Tab", null if p[0] in ["campaign", "conquest"] else pairs)
	_list.add_child(pairs)
	var row := UI.hbox()
	row.add_child(UI.button("Settings", func() -> void: App.go("settings"), "Chip"))
	row.add_child(UI.button("Credits", func() -> void: App.go("credits"), "Chip"))
	row.add_child(UI.button("Quit", _quit, "Chip"))
	left.add_child(UI.spacer(8))
	left.add_child(row)
	row.add_child(UI.label("Version %s" % Core.version["game"], "Small", UI.DIM))
	for i in _list.get_child_count():
		UI.arrive(_list.get_child(i), Vector2.ZERO, i * 0.035)


func _entry(title: String, body: String, act: Callable, kind := "Tab", pairs: GridContainer = null) -> void:
	var v := UI.vbox(-3)
	var a := UI.label(title, "Title", UI.PANEL if kind == "Go" else UI.TEXT)
	var b := UI.label(body, "Small", UI.PANEL if kind == "Go" else UI.DIM)
	v.add_child(a)
	v.add_child(b)
	b.visible = not UI.big_text()
	var c := UI.card(v, act, kind)
	if not b.visible: UI.tip(c, body)
	var wide := 624.0 * (1.0 if UI.big_text() else UI.text_scale())
	if pairs: wide = (wide - 8.0) * 0.5
	c.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	(pairs if pairs else _list).add_child(c)
	if pairs: c.size_flags_horizontal = Control.SIZE_FILL
	var fit := func() -> void: c.custom_minimum_size.x = wide
	fit.call_deferred()
	c.minimum_size_changed.connect(func() -> void:
		if c.custom_minimum_size.x < wide: fit.call())


## The player's latest finished ship, or one the yard draws.
func _favourite() -> Dictionary:
	for e in Saves.design_list():
		if Core.check(e["design"]).get("buildable", false):
			return e["design"]
	var d: Variant = Core.draft("destroyer_lark", "balanced", [], 11)
	return d if d else Core.new_design("Lark", "destroyer_lark")


func _process(dt: float) -> void:
	if UI.still():
		return
	_t += dt
	_rig.position = Vector3(0, sin(_t * 0.35) * 0.18, 0)
	_rig.rotation = Vector3(0.05 + sin(_t * 0.27) * 0.012, 0.42 + sin(_t * 0.11) * 0.07, 0.03 + sin(_t * 0.21) * 0.012)


func hints() -> Array:
	return [["ui_accept", "Choose"]] if Settings.pad else []


func on_back() -> bool:
	_quit()
	return true


func _quit() -> void:
	if await UI.confirm("Leave the yard?", "Everything is saved.", "Quit", "Stay"):
		App.quit()
