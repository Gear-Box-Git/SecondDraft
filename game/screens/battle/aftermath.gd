class_name BattleAftermath
extends Control
## Looking back on a battle: who won, a timeline to move along at will, every key moment with the chain of causes behind it,
## what each ship did, and what to change. The picture behind it is the battle itself at the moment chosen.

const WIDE := 480.0

var screen: Screen
var world: BattleWorld
var battle: SdBattle
var info := {}
var line: BattleTimeline
var chosen := -1
var _verdict: PanelContainer
var _side: PanelContainer
var _tabs: Control
var _box: VBoxContainer
var _scroll: ScrollContainer
var _bottom: PanelContainer
var _clock: Label
var _what: Label
var _play: Button
var _speeds: Control
var _go: Button
var _rows := [] # moment buttons
var _step_marks := [] # [Button, t]
var _tab := "moments"
var _shots := [] # Vector2i(fired, landed) a ship
var _note: Callout
var compare: BattleCompare


func setup(s: Screen) -> void:
	screen = s
	world = s.world
	battle = s.battle
	info = s.info
	_shots = BattleWords.shots(battle, info)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_make_verdict()
	_make_bottom()
	_make_side()
	_note = Callout.make("", "", UI.COMPUTER, true)
	_note.visible = false
	add_child(_note)
	move_child(_note, 0)
	resized.connect(_fit)
	_fit.call_deferred()


func _fit() -> void:
	if _side == null:
		return
	_side.size = Vector2(WIDE * (0.6 + 0.4 * UI.text_scale()), size.y - 36 - _bottom.size.y - 46 - 14)
	_side.position = Vector2(size.x - UI.MARGIN - _side.size.x, 36)
	screen.director.margins = Vector4(220 if _verdict.visible else 0, 0, _side.size.x, _bottom.size.y + 20)


func first_focus() -> Control:
	return _go


# ---- the verdict ----

func _make_verdict() -> void:
	var v := BattleWords.verdict(info, screen.my_side())
	var tint := UI.HALYARD
	if screen.my_side() >= 0:
		tint = UI.COMPUTER if v[2] else UI.EMBER
	elif info["outcome"]["verdict"] != "draw":
		tint = BattleMarks.side_colour(info["setup"]["sides"][0 if info["outcome"]["verdict"] == "side0" else 1]["faction"] == "ember")
	_verdict = UI.slab(tint)
	_verdict.position = Vector2(UI.MARGIN, 36)
	_verdict.custom_minimum_size.x = 400
	add_child(_verdict)
	var b := UI.vbox(6)
	_verdict.add_child(b)
	if screen.args.get("title", "") != "":
		b.add_child(UI.label(screen.args["title"], "Small", UI.DIM))
	b.add_child(UI.label(v[0], "Big"))
	b.add_child(UI.wrapped(v[1], "Body", UI.TEXT, 360))
	b.add_child(UI.spacer(4))
	var row := UI.flow(10)
	row.custom_minimum_size.x = 360
	b.add_child(row)
	_go = UI.button("Back to the first battle" if screen.args.has("practice") else "Continue", func() -> void: screen.leave(), "Go")
	row.add_child(_go)
	if screen.args.get("can_redraft", false) and screen.args.get("redraft", Callable()).is_valid():
		row.add_child(UI.button("Redraft", _redraft, "GoEmber", "Spend a Redraft token. You go back to before this battle, with new dice."))
	row.add_child(UI.button("Copy replay code", _copy, "Tab", "The whole battle as a line of text. Anyone with the game can watch it."))
	row.add_child(UI.button("Watch again", func() -> void: screen.watch_again(), "Tab"))


func _redraft() -> void:
	if await UI.confirm("Redraft this battle?", "This spends one Redraft token for good. You go back to the moment before the battle, with new dice.", "Redraft", "Keep the result"):
		screen.args["redraft"].call()


func _copy() -> void:
	var code: Variant = Core.to_code("setup", screen.args["setup"])
	if code == null:
		UI.toast(Core.error, "bad")
		return
	DisplayServer.clipboard_set(code)
	UI.toast("Replay code copied. Paste it anywhere to share this battle.", "good")


# ---- the timeline ----

func _make_bottom() -> void:
	_bottom = UI.slab(UI.HALYARD)
	_bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_bottom.offset_left = UI.MARGIN
	_bottom.offset_right = -UI.MARGIN
	_bottom.offset_bottom = -46
	_bottom.offset_top = -46
	_bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_bottom.resized.connect(_fit)
	add_child(_bottom)
	var v := UI.vbox(4)
	_bottom.add_child(v)
	var row := UI.hbox(8)
	v.add_child(row)
	row.add_child(BattleHud.picture_button("left", func() -> void: screen.step_moment(-1), "Key moment before"))
	_play = BattleHud.picture_button("play", func() -> void: screen.toggle_play(), "Play or pause")
	row.add_child(_play)
	row.add_child(BattleHud.picture_button("right", func() -> void: screen.step_moment(1), "Next key moment"))
	_speeds = UI.tabs([[-1.0, "Backwards"], [0.25, "Slow"], [1.0, "1x"], [2.0, "2x"], [4.0, "4x"]], 1.0, func(s: float) -> void: screen.set_speed(s), "Chip")
	(_speeds as HFlowContainer).add_theme_constant_override("h_separation", 2)
	_speeds.custom_minimum_size.x = 356 * UI.text_scale()
	row.add_child(_speeds)
	_clock = UI.label("0:00", "Title")
	_clock.custom_minimum_size.x = 64 * UI.text_scale()
	row.add_child(_clock)
	_what = UI.label("", "Body", UI.DIM)
	_what.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_what.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(_what)
	row.add_child(UI.button("Camera", func() -> void: screen.toggle_camera(), "Chip", "Follow the ship in view, or hand the camera back."))
	row.add_child(UI.button("See inside", func() -> void: screen.see_inside(), "Chip", "The ship in view with its decks lifted apart, at this moment."))
	line = BattleTimeline.make(battle, info)
	line.sought.connect(func(t: float) -> void:
		screen.hold()
		screen.seek(t))
	line.picked.connect(func(i: int) -> void: screen.go_moment(i))
	v.add_child(line)
	var p: Dictionary = screen.args.get("practice", {})
	if p.has("battle"):
		line.before = BattleCompare.stretch(p["battle"], screen.first_info()["seconds"], line.seconds)


# ---- the right-hand panel ----

func _make_side() -> void:
	_side = UI.slab(UI.HALYARD)
	add_child(_side)
	var v := UI.vbox(10)
	_side.add_child(v)
	var items := [["moments", "Moments"], ["ships", "Ships"], ["advice", "What to change"]]
	if screen.args.get("practice", {}).has("battle"):
		items.push_front(["compare", "Compare"])
		_tab = "compare"
	# After a loss the first question is what to do about it.
	elif screen.my_side() >= 0 and screen.my_side() == {"side0": 1, "side1": 0}.get(info["outcome"]["verdict"], -1) and not info["advice"].is_empty():
		_tab = "advice"
	_tabs = UI.tabs(items, _tab, _open_tab)
	v.add_child(_tabs)
	_box = UI.vbox(8)
	_scroll = UI.scroll(_box)
	v.add_child(_scroll)
	_open_tab(_tab)


func _open_tab(id: String) -> void:
	_tab = id
	UI.select_tab(_tabs, id)
	for c in _box.get_children():
		_box.remove_child(c)
		c.queue_free()
	_rows.clear()
	_step_marks.clear()
	match id:
		"moments": _fill_moments()
		"ships": _fill_ships()
		"advice": _fill_advice()
		"compare": _fill_compare()
	_fit.call_deferred()


func _fill_moments() -> void:
	if info["moments"].is_empty():
		_box.add_child(UI.wrapped("Nothing decisive happened. Neither side did the other much harm."))
	for i in info["moments"].size():
		var m: Dictionary = info["moments"][i]
		var h := UI.hbox(12)
		var n := UI.label(str(i + 1), "Title")
		n.custom_minimum_size.x = 24 * UI.text_scale()
		h.add_child(n)
		var words := UI.vbox(0)
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		words.add_child(UI.wrapped(m["title"], "Head"))
		var who := _who(m["ship"])
		var named: bool = m["title"].contains(who) or m["detail"].contains(who)
		words.add_child(UI.wrapped(BattleWords.stop(m["detail"] if named and m["detail"] != "" else (who + ". " + m["detail"] if m["detail"] != "" else who)), "Small"))
		h.add_child(words)
		var c := UI.label(UI.clock(m["t"]), "Num")
		h.add_child(c)
		var b := UI.card(h, func() -> void: screen.go_moment(i), "Tab")
		b.toggle_mode = true
		b.set_pressed_no_signal(i == chosen)
		UI._ink(b)
		_box.add_child(b)
		_rows.append(b)
		if i == chosen:
			_box.add_child(_chain(m))


func _who(i: int) -> String:
	if i < world.ships.size():
		return world.ships[i].ship_name
	return info["setup"]["base"]["name"] if i == 254 and info["setup"]["base"] != null else "The battle"


## The causes, oldest first. Each sentence is put back to the event it tells of, so that it can be gone to.
func _steps(m: Dictionary) -> Array:
	var told := {}
	var id: Variant = m["event"]
	while id != null:
		var e: Dictionary = info["events"][int(id)]
		var s: Variant = Core._read(battle.explain(int(id)))
		if s is Array and not s.is_empty():
			told[s.back()] = e
		id = e["cause"]
	var out := []
	for text: String in m["chain"]:
		out.append([text, told.get(text)])
	return out


func _chain(m: Dictionary) -> Control:
	var v := UI.vbox(2)
	v.add_child(UI.label("Why it happened" if m["chain"].size() > 1 else "What happened", "Small", UI.COMPUTER))
	var n := 0
	for s: Array in _steps(m):
		n += 1
		var h := UI.hbox(10)
		var at := UI.label(UI.clock(s[1]["t"]) if s[1] != null else "", "Num")
		at.custom_minimum_size.x = 46 * UI.text_scale()
		h.add_child(at)
		h.add_child(UI.wrapped(BattleWords.stop(s[0]), "Body"))
		var t: float = s[1]["t"] if s[1] != null else m["t"]
		var ship: int = s[1]["ship"] if s[1] != null else m["ship"]
		var b := UI.card(h, func() -> void: _go_step(t, ship), "Row", "Go to this moment")
		v.add_child(b)
		_step_marks.append([b, t])
		if n < m["chain"].size():
			var arrow := UI.icon("down", 12, UI.COMPUTER)
			arrow.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			var pad := MarginContainer.new()
			pad.add_theme_constant_override("margin_left", 28)
			pad.add_child(arrow)
			v.add_child(pad)
	var box := MarginContainer.new()
	box.add_theme_constant_override("margin_left", 10)
	box.add_theme_constant_override("margin_bottom", 8)
	box.add_child(v)
	return box


func _go_step(t: float, ship: int) -> void:
	screen.hold()
	if ship < world.ships.size():
		screen.follow(ship)
	screen.seek(t)


func _fill_ships() -> void:
	for side in 2:
		var any := false
		for r: Dictionary in info["outcome"]["ships"]:
			if r["side"] == side: any = true
		if not any:
			continue
		var ember: bool = info["setup"]["sides"][side]["faction"] == "ember"
		_box.add_child(SideMark.beside(UI.label(BattleWords.side_name(info, side), "Head", BattleMarks.side_colour(ember)), ember))
		for i in world.ships.size():
			if world.ships[i].side == side:
				_box.add_child(_ship_card(i))
	if info["outcome"]["base"] != null:
		_box.add_child(UI.wrapped("%s: walls at %d%%, %s left." % [info["setup"]["base"]["name"], roundi(world.walls_at(world.seconds) * 100), UI.count(world.guns_at(world.seconds), "gun")]))


func _result(i: int) -> Dictionary:
	return result_of(info, info["setup"]["sides"][world.ships[i].side]["ships"][info["ships"][i][1]]["id"])


static func result_of(about: Dictionary, id: int) -> Dictionary:
	for r: Dictionary in about["outcome"]["ships"]:
		if int(r["id"]) == id:
			return r
	return {}


const ENDS := {"fighting": "Came through", "rebooting": "Came through", "drifting": "Left adrift", "withdrawing": "Withdrew", "gone": "Withdrew", "wreck": "Lost"}

func _ship_card(i: int) -> Button:
	var s := world.ships[i]
	var r := _result(i)
	var v := UI.vbox(2)
	var h := UI.hbox()
	h.add_child(SideMark.make(s.ember, 15))
	# A long name is cut, so that how it ended is always there to read.
	var name := UI.label(s.ship_name, "Head")
	name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name.custom_minimum_size.x = 80
	h.add_child(name)
	var end: String = ENDS.get(r["state"], "")
	if r["state"] != "wreck":
		var left := "ull %d%%" % ceili(r["condition"]["hull"] * 100.0)
		end = "H" + left if end == "Came through" and UI.big_text() else end + ", h" + left
	h.add_child(UI.label(end, "Body"))
	v.add_child(h)
	var g := GridContainer.new()
	g.columns = 4
	g.add_theme_constant_override("h_separation", 14)
	g.add_theme_constant_override("v_separation", 0)
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for w in [["Dealt", UI.num(r["damage_dealt"])], ["Taken", UI.num(r["damage_taken"])], ["Hits", "%d of %d" % [_shots[i].y, _shots[i].x]], ["Ships beaten", str(int(r["kills"]))]]:
		var c := UI.vbox(-4)
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.add_child(UI.label(w[0], "Small", UI.DIM))
		c.add_child(UI.label(w[1], "Num"))
		g.add_child(c)
	v.add_child(g)
	return UI.card(v, func() -> void: screen.follow(i), "TabEmber" if s.ember else "Tab", "Follow this ship")


## Advice that no change to the ship's own drawing can follow, so there is nothing to try on it: it did well, or it went in hurt.
const NOT_DRAWN := ["lead", "worn"]


func _fill_advice() -> void:
	var mine := screen.my_side() as int
	var n := 0
	var told := [] # ships with a button of their own
	for a: Dictionary in info["advice"]:
		var i := _index_of(int(a["ship"]))
		if i < 0 or (mine >= 0 and world.ships[i].side != mine):
			continue
		n += 1
		var p := UI.slab(UI.COMPUTER)
		var v := UI.vbox(6)
		p.add_child(v)
		v.add_child(UI.wrapped(a["text"], "Head"))
		v.add_child(UI.wrapped(a["fix"]))
		if a["code"] not in NOT_DRAWN:
			told.append(i)
			v.add_child(UI.button("Try it on %s" % world.ships[i].ship_name, func() -> void: _practise(i, a["text"]), "GoComputer", "Opens the drawing board on this ship. Then the same battle is fought again, for practice. It costs nothing and changes nothing."))
		_box.add_child(p)
	if n == 0:
		_box.add_child(UI.wrapped("Nothing stands out to change. Any ship can still be tried with a different fit."))
	elif not told.is_empty(): # else what can be tried stands below, by ship
		_box.add_child(UI.wrapped("Practice is free. The same battle is fought again with your change, and shown beside this one.", "Small", UI.DIM))
	var row := UI.flow(8)
	for i in world.ships.size():
		if (mine < 0 or world.ships[i].side == mine) and i not in told:
			row.add_child(UI.button(world.ships[i].ship_name, func() -> void: _practise(i, ""), "Chip"))
	if row.get_child_count() > 0:
		_box.add_child(UI.label("Change another ship" if not told.is_empty() else "Change a ship", "Small", UI.DIM))
		_box.add_child(row)
	else: row.free()


func _index_of(id: int) -> int:
	for i in world.ships.size():
		if int(info["setup"]["sides"][world.ships[i].side]["ships"][info["ships"][i][1]]["id"]) == id:
			return i
	return -1


## The drawing board on this ship, then the same battle again.
func _practise(i: int, why: String) -> void:
	var first: Dictionary = screen.args.get("practice", {})
	screen.args["after"] = true
	App.go("designer", {"design": world.ships[i].design.duplicate(true), "done": {"text": "Fight it again", "go": "battle", "args": {
		"purpose": "practice", "title": "Practice: %s refitted" % world.ships[i].ship_name, "my_side": screen.my_side(),
		"practice": {"setup": screen.args["setup"], "battle": battle, "ship": i, "text": why, "first": first.get("battle")}}}})


func _fill_compare() -> void:
	var p: Dictionary = screen.args["practice"]
	var was := screen.first_info() as Dictionary
	var i: int = p["ship"]
	if p["text"] != "":
		_box.add_child(UI.wrapped(p["text"], "Body", UI.DIM))
	var g := GridContainer.new()
	g.columns = 3
	g.add_theme_constant_override("h_separation", 18)
	g.add_theme_constant_override("v_separation", 6)
	var put := func(a: String, b: String, c: String, better: int, kind := "Body") -> void:
		var l := UI.wrapped(a, kind)
		g.add_child(l)
		g.add_child(UI.label(b, "Num" if kind == "Body" else kind, UI.DIM))
		var h := UI.hbox(6)
		h.add_child(UI.label(c, "Num" if kind == "Body" else kind))
		if better != 0:
			h.add_child(UI.icon("better" if better > 0 else "worse", 16, UI.GOOD if better > 0 else UI.BAD))
		g.add_child(h)
	var side: int = world.ships[i].side
	var score := func(o: Dictionary) -> int: return 0 if o["outcome"]["verdict"] == "draw" else (1 if o["outcome"]["verdict"] == "side%d" % side else -1)
	var name := {1: "Won", 0: "Draw", -1: "Lost"}
	put.call("", "Before", "After", 0, "Small")
	put.call("Result", name[score.call(was)], name[score.call(info)], signi(score.call(info) - score.call(was)))
	put.call("Time", UI.clock(was["seconds"]), UI.clock(info["seconds"]), 0)
	var count := func(o: Dictionary, s: int) -> int:
		var n := 0
		for r in o["outcome"]["ships"]:
			if r["side"] == s and r["state"] == "wreck": n += 1
		return n
	put.call("Your ships lost", str(count.call(was, side)), str(count.call(info, side)), signi(count.call(was, side) - count.call(info, side)))
	put.call("Their ships lost", str(count.call(was, 1 - side)), str(count.call(info, 1 - side)), signi(count.call(info, 1 - side) - count.call(was, 1 - side)))
	put.call(world.ships[i].ship_name, "", "", 0, "Head")
	var id := int(info["setup"]["sides"][side]["ships"][info["ships"][i][1]]["id"])
	var a := result_of(was, id)
	var b := result_of(info, id)
	var hull := func(r: Dictionary) -> int: return 0 if r["state"] == "wreck" else ceili(r["condition"]["hull"] * 100.0)
	put.call("Hull left", "%d%%" % hull.call(a), "%d%%" % hull.call(b), signi(hull.call(b) - hull.call(a)))
	put.call("Damage dealt", UI.num(a["damage_dealt"]), UI.num(b["damage_dealt"]), signi(roundi(b["damage_dealt"]) - roundi(a["damage_dealt"])))
	put.call("Damage taken", UI.num(a["damage_taken"]), UI.num(b["damage_taken"]), signi(roundi(a["damage_taken"]) - roundi(b["damage_taken"])))
	var before: Vector2i = BattleWords.shots(p["battle"], was)[i]
	var rate := func(r: Vector2i) -> int: return roundi(100.0 * r.y / maxf(1.0, r.x))
	put.call("Shots that hit", "%d%%" % rate.call(before), "%d%%" % rate.call(_shots[i]), signi(rate.call(_shots[i]) - rate.call(before)))
	_box.add_child(g)
	_box.add_child(UI.wrapped("On the timeline, the thin dashed lines are the first battle.", "Small", UI.DIM))
	_box.add_child(UI.button("Hide the first battle" if compare else "Show both, side by side", _toggle_compare, "GoComputer"))
	_box.add_child(UI.button("Change %s again" % world.ships[i].ship_name, func() -> void: _practise(i, p["text"]), "Tab"))
	_box.add_child(UI.button("Keep this design", func() -> void: _keep_design(i), "Tab", "Puts it in your library."))


func _keep_design(i: int) -> void:
	Saves.put_design(world.ships[i].design)
	UI.toast("%s is in your library." % world.ships[i].design["name"], "good")


func _toggle_compare() -> void:
	if compare:
		compare.queue_free()
		compare = null
		screen.bare(false)
	else:
		compare = BattleCompare.new()
		screen.add_child(compare)
		screen.move_child(compare, get_index())
		compare.setup(screen)
		screen.bare(true)
	_verdict.visible = compare == null
	_open_tab("compare")


# ---- each moment ----

func choose_moment(i: int) -> void:
	chosen = i
	line.chosen = i
	if _tab == "moments" or compare == null:
		_open_tab("moments")
	var m: Dictionary = info["moments"][i]
	if m["ship"] < world.ships.size():
		screen.picked = -1
	screen.hold()
	BattleHud.fit_note(_note, m["title"], m["detail"], size.x)
	_note.aim = func() -> Variant: return screen.hud.moment_point(i)
	_note.spot = func() -> Vector2:
		var p: Variant = _note.aim.call()
		var open := Rect2(UI.MARGIN, 40, _side.position.x - UI.MARGIN - 20, _bottom.position.y - 56)
		if p == null:
			return Vector2(open.get_center().x - _note.panel.size.x * 0.5, open.end.y - _note.panel.size.y)
		var at := Vector2(p.x + 80.0, p.y + 110.0)
		if at.x + _note.panel.size.x > open.end.x:
			at.x = p.x - 80.0 - _note.panel.size.x
		at = at.clamp(open.position, open.end - _note.panel.size)
		if _verdict.visible and Rect2(at, _note.panel.size).intersects(_verdict.get_rect().grow(8)):
			at.x = _verdict.get_rect().end.x + 16
		return at
	if _rows.size() > i and _rows[i]:
		_bring_up.call_deferred(_rows[i])
		if Settings.pad:
			_rows[i].grab_focus()


func _bring_up(c: Variant) -> void:
	if is_instance_valid(c) and _scroll.is_ancestor_of(c):
		_scroll.ensure_control_visible(c)


func covered() -> Array[Rect2]:
	var out: Array[Rect2] = []
	for p: Control in [_verdict, _side, _bottom, _note.panel]:
		if p.is_visible_in_tree():
			out.append(p.get_global_rect().grow(4))
	return out


func refresh(t: float) -> void:
	line.now = t
	_clock.text = UI.clock(t)
	(_play.get_meta("icon") as Icon).icon = "pause" if screen.playing else "play"
	UI.select_tab(_speeds, screen.speed)
	var w: int = screen.watching()
	var words := ""
	if w >= 0:
		words = "%s: %s" % [world.ships[w].ship_name, BattleWords.condition(world.ships[w], t)]
	_what.text = words
	_note.visible = chosen >= 0 and compare == null and absf(t - info["moments"][chosen]["t"]) < 3.0
	for s in _step_marks:
		s[0].modulate.a = 1.0 if s[1] <= t + 0.06 else 0.62
	if compare:
		compare.refresh(t)
