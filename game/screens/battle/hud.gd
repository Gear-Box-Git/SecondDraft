class_name BattleHud
extends Control
## The panels over a running battle, laid out as in the concept: clock at the top, a fleet in each lower corner, the ship in view
## at the upper left, controls low in the middle, and a note with a line to the place when something important happens.

signal ship_picked(i: int)

var screen: Screen
var world: BattleWorld
var director: Director
var line: BattleTimeline
var _clock: PanelContainer
var _lead: Tug
var _speed_note: Label
var _fleets := []
var _ship_panel: PanelContainer
var _ship_bars := {}
var _ship_order: Label
var _arcs: ShieldPicture
var _note: Callout
var _note_for := -1
var _speeds: Control
var _play: Button
var _cam: Button
var _bar: PanelContainer
var _bombs := [] # times bombs were let go, side 0
var _bombs_full := 0
var _shown := -99.0


## Two colours pushing on one bar: what each side has left to fight with. The mark in the middle is an even fight.
class Tug extends Control:
	var tints := [UI.HALYARD, UI.EMBER]
	var share := 0.5
	func _init() -> void:
		custom_minimum_size = Vector2(190, 12)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var r := Rect2(0, 3, size.x, 6)
		var x := size.x * share
		draw_rect(Rect2(r.position, Vector2(x - 1, r.size.y)), tints[0])
		draw_rect(Rect2(Vector2(x + 1, r.position.y), Vector2(size.x - x - 1, r.size.y)), tints[1])
		draw_rect(Rect2(size.x * 0.5 - 1, 0, 2, 12), UI.TEXT)


## Four shield arcs round a small hull: seen from above, bow up.
class ShieldPicture extends Control:
	var arcs := [1.0, 1.0, 1.0, 1.0]
	var tint := UI.HALYARD
	func _init() -> void:
		custom_minimum_size = Vector2(62, 62)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var c := size * 0.5
		draw_colored_polygon([c + Vector2(0, -15), c + Vector2(7, -5), c + Vector2(7, 14), c + Vector2(-7, 14), c + Vector2(-7, -5)], Color(UI.TEXT, 0.85))
		for k in 4:
			var mid: float = [-PI / 2, PI / 2, PI, 0.0][k]
			var v: float = arcs[k]
			draw_arc(c, 26, mid - 0.66, mid + 0.66, 14, Color(UI.TEXT, 0.18), 4.0, true)
			if v > 0.02:
				draw_arc(c, 26, mid - 0.66 * v, mid + 0.66 * v, 14, tint, 5.0, true)


## A fleet's ships as small hulls that empty as they are hurt. Click one to follow it.
class Pips extends Control:
	signal picked(i: int)
	var world: BattleWorld
	var side := 0
	var tint := UI.HALYARD
	var who: Array[int] = []
	func setup(w: BattleWorld, s: int, c: Color) -> void:
		world = w
		side = s
		tint = c
		for i in w.ships.size():
			if w.ships[i].side == s: who.append(i)
		custom_minimum_size = Vector2(who.size() * 34.0, 26)
	func _spot(k: int) -> Rect2:
		return Rect2(k * 34.0, 3, 28, 20)
	func _draw() -> void:
		for k in who.size():
			var s := world.ships[who[k]]
			var r := _spot(k)
			var big := clampf(s.reach / 17.0, 0.55, 1.0)
			var b := Rect2(r.position + Vector2(0, r.size.y * (1.0 - big) * 0.5), Vector2(r.size.x * big, r.size.y * big))
			var shape := PackedVector2Array([b.position + Vector2(0, b.size.y * 0.12), b.position + Vector2(b.size.x * 0.62, 0), Vector2(b.end.x, b.get_center().y), Vector2(b.position.x + b.size.x * 0.62, b.end.y), b.position + Vector2(0, b.size.y * 0.88)])
			var dead := s.is_lost(world.now)
			var line_c := Color(UI.TEXT, 0.35 if dead or s.gone else 0.9)
			if not dead:
				var w: float = b.size.x * s.frame["hull"]
				var cut := PackedVector2Array([b.position - Vector2(1, 1), Vector2(b.position.x + w, b.position.y - 1), Vector2(b.position.x + w, b.end.y + 1), Vector2(b.position.x - 1, b.end.y + 1)])
				for p in Geometry2D.intersect_polygons(shape, cut):
					draw_colored_polygon(p, Color(tint, 0.35 if s.gone else 1.0))
			shape.append(shape[0])
			draw_polyline(shape, line_c, 1.5, true)
			if dead:
				draw_line(b.position, b.end, UI.TEXT, 2.0, true)
				draw_line(Vector2(b.position.x, b.end.y), Vector2(b.end.x, b.position.y), UI.TEXT, 2.0, true)
			elif s.gone or s.frame["state"] == 3:
				Icon.draw(self, "left" if side == 0 else "right", Rect2(b.get_center() - Vector2(7, 7), Vector2(14, 14)), UI.TEXT)
	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			for k in who.size():
				if _spot(k).grow(3).has_point(e.position):
					picked.emit(who[k])
					accept_event()
	func _get_tooltip(at: Vector2) -> String:
		for k in who.size():
			if _spot(k).grow(3).has_point(at):
				return world.ships[who[k]].ship_name + ": " + BattleWords.condition(world.ships[who[k]], world.now)
		return ""


func setup(s: Screen, w: BattleWorld, d: Director) -> void:
	screen = s
	world = w
	director = d
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Clock.
	var top := UI.vbox(4)
	top.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	top.offset_top = 36
	top.grow_horizontal = Control.GROW_DIRECTION_BOTH
	add_child(top)
	_clock = UI.info("0:00 of 2:00")
	_clock.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	(_clock.get_meta("title") as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top.add_child(_clock)
	_lead = Tug.new()
	_lead.tints = [0, 1].map(func(k: int) -> Color: return BattleMarks.side_colour(world.info["setup"]["sides"][k]["faction"] == "ember"))
	var words := _clock.get_meta("body") as Label
	words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	words.visible = true
	words.get_parent().add_child(_lead)
	_speed_note = UI.label("", "Small")
	_speed_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_speed_note.add_theme_constant_override("outline_size", 6)
	_speed_note.add_theme_color_override("font_outline_color", Color(UI.PANEL, 0.8))
	top.add_child(_speed_note)
	# The ship in view.
	_ship_panel = UI.slab(UI.HALYARD)
	_ship_panel.position = Vector2(UI.MARGIN, 36)
	_ship_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_ship_panel)
	var sh := UI.hbox(16)
	_ship_panel.add_child(sh)
	var sv := UI.vbox(0)
	sh.add_child(sv)
	_ship_bars["name"] = UI.label("", "Title")
	_ship_bars["body"] = UI.label("", "Body")
	_ship_order = UI.label("", "Small", UI.DIM)
	for l in [_ship_bars["name"], _ship_bars["body"], _ship_order]: sv.add_child(l)
	_arcs = ShieldPicture.new()
	_arcs.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sh.add_child(_arcs)
	# Fleets.
	for side in 2:
		_fleets.append(_fleet(side))
	if world.base:
		var h := world.battle.heard(0.0, world.seconds + 1.0)
		for i in range(0, h.size(), 12):
			if h[i] == 0.0 and h[i + 1] == 6.0:
				_bombs.append(h[i + 11])
		for sh2 in world.ships:
			for p in sh2.design["inside"]:
				if sh2.side == 0 and Core.part(p["part"])["kind"] == "bomb_bay":
					_bombs_full += int(Core.part(p["part"])["output"])
	_controls()
	_note = Callout.make("", "", UI.COMPUTER, true)
	_note.visible = false
	add_child(_note)


func _fleet(side: int) -> Dictionary:
	var set_up: Dictionary = world.info["setup"]
	var ember: bool = set_up["sides"][side]["faction"] == "ember"
	var c := BattleMarks.side_colour(ember)
	var raid := side == 1 and world.base != null
	var p := UI.slab(c)
	p.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT if side == 0 else Control.PRESET_BOTTOM_RIGHT)
	p.grow_vertical = Control.GROW_DIRECTION_BEGIN
	p.grow_horizontal = Control.GROW_DIRECTION_END if side == 0 else Control.GROW_DIRECTION_BEGIN
	p.offset_left = UI.MARGIN if side == 0 else -UI.MARGIN
	p.offset_right = p.offset_left
	p.offset_bottom = -46
	p.offset_top = -46
	add_child(p)
	var v := UI.vbox(4)
	p.add_child(v)
	var title: String = set_up["base"]["name"] if raid else BattleWords.side_name(world.info, side)
	v.add_child(UI.label(title, "Title"))
	var order := UI.label("%s %s" % ["Ember" if ember else "Halyard", BattleWords.TIERS[clampi(set_up["base"]["tier"], 1, 3) - 1]] if raid else "")
	v.add_child(order)
	var a := UI.bar_row("Walls" if raid else "Hull", c)
	var b := UI.bar_row("Guns" if raid else "Ammo", c)
	v.add_child(a)
	v.add_child(b)
	var pips := Pips.new()
	pips.setup(world, side, c)
	pips.picked.connect(func(i: int) -> void: ship_picked.emit(i))
	if not pips.who.is_empty():
		v.add_child(UI.spacer(2))
		v.add_child(pips)
	return {"panel": p, "order": order, "a": a.get_meta("bar"), "b": b.get_meta("bar"), "pips": pips, "raid": raid}


static func picture_button(icon: String, act: Callable, tip: String) -> Button:
	var b := UI.button("", act, "Chip", tip)
	b.custom_minimum_size = Vector2(46, 42) * UI.text_scale()
	var i := UI.icon(icon, 18)
	i.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	b.add_child(i)
	b.set_meta("icon", i)
	b.focus_mode = Control.FOCUS_ALL
	return b


func _controls() -> void:
	_bar = UI.slab(UI.HALYARD)
	_bar.add_theme_stylebox_override("panel", UI.box(Color(UI.PANEL, UI.PANEL_A), Color.TRANSPARENT, Vector4(12, 4, 12, 8), 0))
	_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_bar.offset_bottom = -46
	_bar.offset_top = -46
	add_child(_bar)
	var v := UI.vbox(2)
	_bar.add_child(v)
	line = BattleTimeline.make(world.battle, world.info, true)
	line.sought.connect(func(t: float) -> void: screen.seek(t))
	line.picked.connect(func(i: int) -> void: screen.go_moment(i))
	v.add_child(line)
	var row := UI.hbox(8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(row)
	row.add_child(picture_button("left", func() -> void: screen.step_moment(-1), "Last key moment"))
	_play = picture_button("pause", func() -> void: screen.toggle_play(), "Pause or play")
	row.add_child(_play)
	row.add_child(picture_button("right", func() -> void: screen.step_moment(1), "Next key moment"))
	_speeds = UI.tabs([[0.25, "Slow"], [1.0, "1x"], [2.0, "2x"], [4.0, "4x"]], 1.0, func(s: float) -> void: screen.set_speed(s), "Chip")
	(_speeds as HFlowContainer).add_theme_constant_override("h_separation", 2)
	_speeds.custom_minimum_size.x = 226 * UI.text_scale()
	row.add_child(_speeds)
	_cam = UI.button("Camera", func() -> void: screen.toggle_camera(), "Chip", "The camera finds the action by itself. Drag to look round, or press this to hand it back.")
	row.add_child(_cam)
	row.add_child(UI.button("See inside", func() -> void: screen.see_inside(), "Chip", "The ship in view with its decks lifted apart, as it is now."))
	if screen.can_withdraw():
		var w := UI.button("Withdraw", func() -> void: screen.withdraw(), "ChipEmber", "Call the whole squad home. Ships that get clear keep their damage and live.")
		w.name = "Withdraw"
		row.add_child(w)
		_bar.set_meta("withdraw", w)
	row.add_child(UI.button("Result", func() -> void: screen.finish(), "Chip", "Go straight to the end."))


## Room the panels take: left, top, right, bottom. For markers.
func margins() -> Vector4:
	if screen.after:
		var d := director.margins
		return Vector4(d.x + 26, 26, d.z + 26, d.w + 46)
	return Vector4(26, 26, 26, maxf(_bar.size.y, 60.0) + 60.0)


## With large text the controls take the whole width: the fleets then stand above them.
func _settle() -> void:
	var clash: float = _bar.position.x < _fleets[0]["panel"].get_rect().end.x + 8.0
	for f: Dictionary in _fleets:
		var low := -46.0 - (_bar.size.y + 10.0 if clash else 0.0)
		if f["panel"].offset_bottom != low:
			var tall: float = f["panel"].size.y
			f["panel"].offset_bottom = low
			f["panel"].offset_top = low - tall


## Where the panels stand, so that names keep out from under them.
func covered() -> Array[Rect2]:
	var out: Array[Rect2] = []
	for p: Control in [_clock, _ship_panel, _bar, _fleets[0]["panel"], _fleets[1]["panel"]]:
		if p.is_visible_in_tree():
			out.append(p.get_global_rect().grow(4))
	if _note.visible:
		out.append(_note.panel.get_global_rect().grow(4))
	return out


func first_focus() -> Control:
	return _play


func refresh(t: float, watching: int) -> void:
	line.now = t
	(_play.get_meta("icon") as Icon).icon = "pause" if screen.playing else "play"
	if screen.speed > 0.0:
		UI.select_tab(_speeds, screen.speed)
	_cam.text = {"director": "Camera: action", "follow": "Camera: ship", "free": "Camera: free"}[director.mode]
	_speed_note.text = "Paused" if not screen.playing else ("" if screen.speed == 1.0 else ("Slow" if screen.speed == 0.25 else "%dx" % int(screen.speed)))
	var end: float = maxf(120.0, world.seconds)
	(_clock.get_meta("title") as Label).text = "%s of %s" % [UI.clock(t), UI.clock(end)]
	_show_note(t)
	if absf(t - _shown) < 0.09 and t != _shown:
		return
	_shown = t
	_settle()
	for side in 2:
		var f: Dictionary = _fleets[side]
		if f["raid"]:
			f["a"].jump(world.walls_at(t))
			f["b"].jump(float(world.guns_at(t)) / maxf(1.0, world.info["base_guns"].size()))
		else:
			f["order"].text = BattleWords.fleet_order(world, side)
			f["a"].jump(BattleWords.fleet_hull(world, side))
			f["b"].jump(BattleWords.fleet_ammo(world, side))
		f["pips"].queue_redraw()
	var lead := BattleWords.lead(world, screen.my_side())
	_lead.share = lead[1]
	_lead.queue_redraw()
	(_clock.get_meta("body") as Label).text = lead[0]
	if _bar.has_meta("withdraw"):
		_bar.get_meta("withdraw").disabled = not screen.withdraw_open()
	_show_ship(t, watching)


func _show_ship(t: float, i: int) -> void:
	_ship_panel.visible = i >= 0
	if i < 0:
		return
	var s := world.ships[i]
	var c := BattleMarks.side_colour(s.ember)
	_ship_panel.theme_type_variation = "SlabEmber" if s.ember else "Slab"
	_ship_bars["name"].text = s.ship_name
	if _bombs_full > 0 and s.side == 0 and Core.hull(s.hull_id)["class"] == "bomber" and not s.is_lost(t):
		var gone := 0
		for b in _bombs:
			if b <= t: gone += 1
		_ship_bars["body"].text = BattleWords.condition(s, t)
		_ship_order.text = "Bombing run. Bombs left: %d of %d" % [maxi(0, _bombs_full - gone), _bombs_full]
	else:
		_ship_bars["body"].text = BattleWords.condition(s, t)
		var o := BattleWords.order_now(s)
		_ship_order.text = "%s. Order: %s" % [Core.hull(s.hull_id)["name"] + " " + Core.hull(s.hull_id)["class"], BattleWords.MOVES[o["movement"]]] if s.frame["state"] < 2 else Core.hull(s.hull_id)["name"] + " " + Core.hull(s.hull_id)["class"]
	_arcs.arcs = s.frame["shield"]
	_arcs.tint = c
	_arcs.visible = not s.is_lost(t)
	_arcs.queue_redraw()
	_ship_panel.reset_size()


# ---- notes at key moments ----

## Long details go on two lines.
static func fit_note(c: Callout, title: String, detail: String, wide: float) -> void:
	var l: Label = c.panel.get_meta("body")
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.custom_minimum_size.x = 0.0
	c.words(title, detail)
	var most := minf(wide * 0.3, 460.0 * UI.text_scale())
	if l.get_minimum_size().x > most:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = most
	c.panel.reset_size()

func _show_note(t: float) -> void:
	var m := -1
	for i in world.info["moments"].size():
		var q: Dictionary = world.info["moments"][i]
		if t >= q["t"] and t < q["t"] + 4.4:
			m = i
	_note.visible = m >= 0
	if m < 0:
		_note_for = -1
		return
	if m != _note_for:
		_note_for = m
		_dress_note(m)
		if screen.playing:
			UI.arrive(_note.panel)


func _dress_note(m: int) -> void:
	var q: Dictionary = world.info["moments"][m]
	var e: Dictionary = world.info["events"][q["event"]]
	var kind: String = e["what"]["k"]
	var mine: int = maxi(0, screen.my_side())
	var hurt: int = world.ships[int(q["ship"])].side if int(q["ship"]) < world.ships.size() else (1 if int(q["ship"]) == 254 else -1)
	var tint := UI.COMPUTER if kind in ["computer_lost", "backup_on"] else (UI.EMBER if hurt == mine else UI.HALYARD)
	_note.accent = tint
	_note.panel.theme_type_variation = "Fill" + {UI.COMPUTER: "Computer", UI.EMBER: "Ember"}.get(tint, "")
	BattleHud.fit_note(_note, q["title"], q["detail"], size.x)
	var aim := func() -> Variant: return moment_point(m)
	_note.aim = aim
	_note.spot = func() -> Vector2:
		var p: Variant = aim.call()
		var view := size
		var box := _note.panel.size
		var low := view.y - margins().w - box.y - 16.0
		if p == null:
			return Vector2((view.x - box.x) * 0.5, low)
		var right: bool = p.x < view.x * 0.55
		var at := Vector2(p.x + 90.0 if right else p.x - box.x - 90.0, p.y + 120.0)
		return at.clamp(Vector2(UI.MARGIN, 150), Vector2(view.x - box.x - UI.MARGIN, minf(low, _fleets[0]["panel"].position.y - 16.0 - box.y if at.x < 340.0 or at.x + box.x > view.x - 340.0 else low)))


## Where a moment is on the screen, or null when it is behind the camera or has no place.
func moment_point(m: int) -> Variant:
	var q: Dictionary = world.info["moments"][m]
	var i := int(q["ship"])
	var at: Vector3
	if i < world.ships.size():
		var s := world.ships[i]
		if s.gone:
			return null
		var w: Dictionary = world.info["events"][q["event"]]["what"]
		at = s.global_position
		if w.has("room"):
			at = s.room_world(int(w["room"]))
		elif w.has("mount") and int(w["mount"]) < s._mounts.size():
			at = s.global_transform * s.mount_place(int(w["mount"]))
		elif w["k"] == "breach":
			at = s.wound(world.now)
	elif i == 254 and world.base:
		at = world.base.global_position + Vector3(0, 10, 0)
	else:
		return null
	if director.cam.is_position_behind(at):
		return null
	var p := director.cam.unproject_position(at)
	return p if Rect2(Vector2.ZERO, size).grow(-10).has_point(p) else null
