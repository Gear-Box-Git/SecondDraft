extends Screen
## The belt: the map of the war, its orders, its bases, and the way into battle and back.
## args: {"load": save name} | {"resume": true} with a war already in the engine (WarGame.live)
##   resume may carry `base` (open that base), and from the drawing board `design`, `design_id` with `for_base` and `ship` (-1 = build).

const REFRESH := 0.2
const HOLD := 8

var view := {}
## Id of the squad under orders, or -1.
var chosen := -1
## Key of the thing under the pointer, or "".
var hover := ""
var cursor := Vector2(800, 450)
var we_ember := false
var ours := UI.HALYARD
var theirs := UI.EMBER
var speed := 1
var paused := false
var busy := false # a battle is being worked out, or the screen is about to change

var board: Control
var belt: WarBelt
var marks: WarMarks
var tags: WarTags
var hud: WarHud
var menu: WarOrders
var base_view: WarBase
## The Foreman's room, while the choice there is being made.
var room: ForemanRoom
var _since := 0.0
var _auto := 0.0
var _press := Vector2.INF
var _dragging := false
var _hint_wait := 1.2
var _finished := false
var _opened := false
var _tag_was := {}
var _noted := false
var _told := false


func open() -> void:
	App._stack = App._stack.filter(func(s: Array) -> bool: return s[0] != "war")
	var given := args.duplicate()
	if given.has("load"):
		if not WarGame.load_from(given["load"]):
			var why := Core.error
			_leave_soon("main_menu", "This war could not be opened. " + why)
			return
	if given.has("rehearse"):
		WarGame.rehearse(given["rehearse"])
	if not WarGame.live:
		_leave_soon("main_menu", "There is no war to go back to.")
		return
	# However the player comes back here, it is to the war in hand.
	args.clear()
	args["resume"] = true
	if Core.war_spoilt():
		_broken.call_deferred()
		return
	view = Core.war_view()
	if view.is_empty():
		_leave_soon("main_menu", Core.error)
		return
	_opened = true
	we_ember = view["names"][0][1] == "ember"
	ours = UI.EMBER if we_ember else UI.HALYARD
	theirs = UI.HALYARD if we_ember else UI.EMBER
	speed = WarGame.memo.get("speed", 1)
	_kinds()
	Settings.changed.connect(_on_setting)
	belt = WarBelt.new()
	add_child(belt)
	belt.setup(view)
	belt.sync(view)
	add_child(belt.overlay)
	marks = WarMarks.new()
	marks.belt = belt
	marks.war = self
	marks.ours = ours
	marks.theirs = theirs
	_full(marks)
	tags = WarTags.new()
	tags.belt = belt
	tags.war = self
	tags.ours = ours
	tags.theirs = theirs
	_full(tags)
	board = Control.new()
	board.name = "Board"
	board.set_anchors_preset(Control.PRESET_FULL_RECT)
	board.focus_mode = Control.FOCUS_ALL
	board.gui_input.connect(_board_input)
	board.mouse_exited.connect(func() -> void: hover = "")
	add_child(board)
	hud = WarHud.new()
	hud.war = self
	_full(hud)
	hud.build()
	tags.keep_out = hud.solid()
	menu = WarOrders.new()
	menu.war = self
	add_child(menu)
	_first_look()
	refresh()
	board.grab_focus()
	if given.has("for_base"):
		_from_drawing_board(given)
	elif given.has("base"):
		open_base(given["base"])
	if not WarGame.report.is_empty():
		_after_battle.call_deferred()


func _full(c: Control) -> void:
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(c)


func _leave_soon(to: String, why: String) -> void:
	busy = true
	(func() -> void:
		await get_tree().process_frame
		await get_tree().process_frame
		await App.go(to, {}, true)
		UI.toast(why, "bad")).call_deferred()


## Call-outs use sizes of their own: a little smaller than a panel's.
func _kinds() -> void:
	for k in [["TagTitle", 24, UI.semibold], ["TagBody", 20, UI.medium]]:
		UI.theme.set_type_variation(k[0], "Label")
		UI.theme.set_font("font", k[0], k[2])
		UI.theme.set_font_size("font_size", k[0], int(k[1] * UI.text_scale()))
	# News: a row with just enough ground behind it to be read over burning dust.
	UI.theme.set_type_variation("News", "Button")
	for s in ["normal", "hover", "pressed", "disabled", "hover_pressed"]:
		UI.theme.set_stylebox(s, "News", UI.box(Color(UI.PANEL, 0.62 if s == "normal" or s == "disabled" else 0.95), Color.TRANSPARENT, Vector4(9, 3, 12, 4), 0))
	UI.theme.set_stylebox("focus", "News", UI.theme.get_stylebox("focus", "Row"))


func _on_setting(k: String) -> void:
	if k == "access/text_scale":
		_kinds()


func close() -> void:
	if not _opened:
		if _told and belt and not belt.is_inside_tree():
			belt.free()
		return
	remember()
	Sfx.stop_world()
	if not belt.is_inside_tree():
		belt.free() # put aside while a base is open, so nobody else would let it go
	if WarGame.live:
		WarGame.save_auto()


## Where the player was looking, kept with the war.
func remember() -> void:
	WarGame.memo["speed"] = speed
	WarGame.memo["focus"] = [belt._want_focus.x, belt._want_focus.z]
	WarGame.memo["dist"] = belt._want_dist
	WarGame.memo["chosen"] = chosen


func music() -> String:
	return "map"


func place() -> String:
	return "clear"


func first_focus() -> Control:
	if room:
		return room._first
	if base_view:
		return base_view.first_focus()
	return board


func hints() -> Array:
	if room:
		return [["ui_accept", "Choose"]]
	if UI.noted() and UI.top_sheet() == null:
		return [["ui_accept" if Settings.pad else "map_pause", "Got it"]]
	if base_view:
		return base_view.hints()
	if menu and menu.visible:
		return [["ui_accept", "Give this order"], ["go_back", "Never mind"]]
	if board and not board.has_focus():
		return [["ui_accept", "Choose"], ["focus_panels", "Next panel"], ["go_back", "To the map"]]
	var h := []
	if Settings.pad:
		h = [["map_select", "Choose"], ["map_order", "Orders"], ["map_pause", "Pause"], ["map_hold", "Hold: speed up"], ["map_next", "Next squad"], ["cam_left", "Move"], ["zoom_in", "Zoom"], ["focus_panels", "Panels"], ["menu", "Menu"]]
	else:
		if chosen >= 0:
			h = [["order", "Send there"], ["map_order", "All orders"]]
		else:
			h = [["click", "Choose a squad"]]
		h.append_array([["map_pause", "Pause"], ["map_hold", "Hold: speed up"], ["map_next", "Next squad"], ["zoom_in", "Zoom"], ["menu", "Menu"]])
	return h


# ---- time ----

## Map seconds a second right now. Nothing moves while a teaching note waits to be read.
func pace() -> float:
	if busy or paused or _finished or leaving() or view.is_empty() or UI.top_sheet() != null or UI.noted() or view.get("battle") != null or view.get("choice") != null or (menu and menu.visible):
		return 0.0
	return float(maxi(HOLD, speed) if holding() else speed)


## The next screen is on its way in. Nothing may happen on the map now: a contact card would be left hanging over that screen.
func leaving() -> bool:
	return App._busy or is_queued_for_deletion()


func holding() -> bool:
	return Input.is_action_pressed("map_hold") or (hud and hud.held)


func set_speed(n: int) -> void:
	UI.close_notes()
	speed = n
	paused = false
	hud.show_time()


func toggle_pause() -> void:
	paused = not paused
	UI.sound("tab")
	hud.show_time()


func _process(dt: float) -> void:
	if not _opened or belt == null:
		return
	if Core.war_spoilt():
		_broken()
		return
	var p := pace()
	if UI.noted() != _noted:
		_noted = not _noted
		App.refresh_hints()
	if p > 0.0:
		Core.war_step(minf(dt, 0.25) * p)
		_since += dt
		_auto += dt
		if _since >= REFRESH:
			_since = 0.0
			refresh()
		if _auto > float(Settings.get_v("play/autosave_minutes")) * 60.0:
			_auto = 0.0
			if WarGame.save_auto():
				hud.saved()
	elif not busy and not _finished and not leaving() and UI.top_sheet() == null and (view["battle"] != null or view["choice"] != null or view["status"] != "running"):
		refresh() # something waits for an answer, and whatever was in its way has closed
	if base_view:
		base_view.glide(dt)
	else:
		_steer(dt)
		belt.glide(dt, p)
	if p > 0.0 and _hint_wait > 0.0:
		_hint_wait -= dt
		if _hint_wait <= 0.0:
			_hint_wait = 1.5
			WarTeach.look(self)


## Something broke inside the rules. What is in the engine cannot be trusted, so the only way on is a save.
func _broken() -> void:
	if _told:
		return
	_told = true
	_opened = false
	busy = true
	Sfx.stop_world()
	WarSheets.spoilt(self)


## Reads the war afresh and hands out what is new.
func refresh() -> void:
	var v := Core.war_view_light()
	if v.is_empty():
		return
	for q in v["squads"]:
		for s in q["ships"]:
			if not belt._designs.has(s["design"]):
				v = Core.war_view()
				break
	view = v
	WarGame._learn(v["unlocked"].filter(func(k: String) -> bool: return k not in Saves.profile["unlocks"]))
	if chosen >= 0 and squad(chosen).is_empty():
		chosen = -1
		App.refresh_hints()
	_carry_on_plans()
	belt.sync(view)
	hud.sync()
	if base_view:
		if own_base(base_view.base_id).is_empty():
			close_base()
		else:
			base_view.sync()
	Music.intensity(_tension())
	if busy or _finished:
		return
	if view["battle"] != null:
		if view["battle"]["ours"]:
			_contact.call_deferred()
		else:
			_elsewhere.call_deferred()
	elif view["choice"] != null and UI.top_sheet() == null:
		WarTalk.choose.call_deferred(self, view["choice"])
	elif view["status"] != "running":
		_finish.call_deferred()


func _tension() -> float:
	var near := 999.0
	for e in view["enemies"]:
		if e["now"] and e["eta"] != null:
			near = minf(near, e["eta"])
	if near < 40.0:
		return 0.9
	return 0.55 if near < 200.0 or view["squads"].any(func(q: Dictionary) -> bool: return q["speed"] > 0.0) else 0.3


func squad(id: int) -> Dictionary:
	for q in view.get("squads", []):
		if q["id"] == id:
			return q
	return {}


func own_base(id: int) -> Dictionary:
	for b in view.get("bases", []):
		if b["id"] == id:
			return b
	return {}


# ---- the camera ----

func _first_look() -> void:
	var m := WarGame.memo
	if m.has("focus"):
		belt.look_at_place(Vector3(m["focus"][0], 0, m["focus"][1]), m["dist"], true)
		chosen = int(m.get("chosen", -1))
		return
	var from: Variant = null
	for q in view["squads"]:
		if not q["locked"] and q["ships"].any(func(s: Dictionary) -> bool: return s["armed"]):
			chosen = q["id"]
			from = WarBelt.v3(q["pos"])
			break
	# Ours on the left, and as much of the way to the first job as fits: the front, and the light of the dust behind it.
	var ours: Array = view["bases"] if not view["bases"].is_empty() else view["squads"]
	if from == null:
		from = WarBelt.v3(ours[0]["pos"]) if not ours.is_empty() else Vector3(belt.size.x * 0.2, 0, belt.size.y * 0.5)
	# A second base close by belongs in the picture too.
	var mid: Vector3 = from
	var wide := 0.0
	for x in ours:
		var p := WarBelt.v3(x["pos"])
		if p.distance_to(from) < 230.0 and p.distance_to(from) > wide:
			wide = p.distance_to(from)
			mid = from.lerp(p, 0.42)
	var way := wide * 1.25
	for o in view["objectives"]:
		if o["state"] == "open" and o["main"] and o["at"] != null:
			way = maxf(way, WarBelt.v3(o["at"]).distance_to(from))
			break
	var far := clampf(way * 1.35, 280.0, 385.0)
	_best_look(mid + Vector3(far * (0.20 if wide == 0.0 else 0.155), 0, far * 0.03), far, from)


## The look nearest to the wished one that keeps what matters out from under the panels and the talk at the foot of the screen.
func _best_look(at: Vector3, far: float, must: Vector3) -> void:
	var v := get_viewport_rect().size
	var open := Rect2(v * Vector2(0.325, 0.20), v * Vector2(0.445, 0.46))
	var worth := [[must, 5.0]]
	for b in view["bases"]:
		if WarBelt.v3(b["pos"]).distance_to(must) < 260.0:
			worth.append([WarBelt.v3(b["pos"]), 4.0])
	for q in view["squads"]:
		if q["docked"] == null and WarBelt.v3(q["pos"]).distance_to(must) < 200.0:
			worth.append([WarBelt.v3(q["pos"]), 2.0])
	for s in view["sites"]:
		if WarBelt.v3(s["pos"]).distance_to(must) < 300.0:
			worth.append([WarBelt.v3(s["pos"]), 1.0])
	for o in view["objectives"]:
		if o["state"] == "open" and o["at"] != null:
			worth.append([WarBelt.v3(o["at"]), 1.0 if o["main"] else 0.4])
	var best := -1e9
	var pick_at := at
	var pick_far := far
	for d: float in [far, far * 1.12, far * 1.25, far * 1.4]:
		for ix in range(-3, 6):
			for iz in range(-4, 5):
				var p := at + Vector3(ix * 0.07, 0, iz * 0.07) * d
				belt.look_at_place(p, d, true)
				var score := -(d / far - 1.0) * 4.0 - (absf(ix) + absf(iz)) * 0.12
				for w in worth:
					var s: Variant = belt.screen(w[0])
					if s != null:
						var gap: float = (s as Vector2).distance_to((s as Vector2).clamp(open.position, open.end)) / v.y
						score += w[1] * (1.0 - minf(1.0, gap * 6.0))
				if score > best:
					best = score
					pick_at = p
					pick_far = d
	belt.look_at_place(pick_at, pick_far, true)


func _steer(dt: float) -> void:
	if UI.top_sheet() != null or (menu and menu.visible):
		return
	var typing := get_viewport().gui_get_focus_owner() is LineEdit
	var by := Vector2.ZERO
	if not typing:
		by = Vector2(Input.get_axis("cam_left", "cam_right"), Input.get_axis("cam_up", "cam_down"))
		var z := Input.get_axis("zoom_in", "zoom_out")
		if absf(z) > 0.05 and (Settings.pad or Input.is_key_pressed(KEY_EQUAL) or Input.is_key_pressed(KEY_MINUS)):
			belt.zoom(1.0 + z * dt * 1.6, belt.ground(cursor) if Settings.pad else null)
	var v := get_viewport_rect().size
	if Settings.pad and board.has_focus():
		var s := Vector2(Input.get_joy_axis(0, JOY_AXIS_LEFT_X), Input.get_joy_axis(0, JOY_AXIS_LEFT_Y))
		if s.length() > 0.2:
			cursor += s * s.length() * dt * 900.0 * float(Settings.get_v("control/pad_speed"))
			# Pushing the cursor against the edge moves the chart.
			var c := cursor.clamp(Vector2(60, 60), v - Vector2(60, 80))
			by += (cursor - c).limit_length(1.0)
			cursor = c
			_hover_at(cursor)
	elif Settings.get_v("play/edge_pan") and not App.is_scripted() and get_window().has_focus() and not _dragging:
		var m := get_viewport().get_mouse_position()
		if Rect2(Vector2.ZERO, v).has_point(m):
			by.x += float(m.x > v.x - 5) - float(m.x < 5)
			by.y += float(m.y > v.y - 5) - float(m.y < 5)
	if by.length() > 0.05:
		belt.pan(by.limit_length(1.0) * dt * 0.62)


func go_to(p: Vector3, near := true) -> void:
	if base_view:
		close_base()
	belt.look_at_place(p, minf(belt._want_dist, 230.0) if near else -1.0)


# ---- pointing ----

func _hover_at(p: Vector2) -> void:
	hover = pick(p)


## Key of the thing at a place on the screen, or "".
func pick(p: Vector2) -> String:
	var best := ""
	var near := 1e9
	for k in belt.things:
		var t: Dictionary = belt.things[k]
		var s: Variant = belt.screen(t["at"])
		if s == null:
			continue
		var d := p - (s as Vector2)
		d.y *= 1.3
		var r := belt.reach(t)
		if d.length() < r:
			# Squads before bases, bases before wrecks and drones, when they lie on top of each other.
			var score: float = d.length() / r + {"squad": 0.0, "enemy": 0.0, "wreck": 0.3, "drone": 1.2, "mine": 1.4}.get(t["kind"], 0.6)
			if score < near:
				near = score
				best = k
	return best if best != "" else tags.under(p)


## Orders given to a squad lying in dock are meant for the dock.
func _target(key: String) -> String:
	if key.begins_with("squad") and belt.things.has(key) and belt.things[key]["data"]["docked"] != null:
		return "base%d" % belt.things[key]["data"]["docked"]
	return key


func _board_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		cursor = e.position
		if _press != Vector2.INF and (_dragging or e.position.distance_to(_press) > 8.0):
			_dragging = true
			belt.pan(-e.relative / get_viewport_rect().size.y * 0.86)
			return
		_hover_at(e.position)
	elif e is InputEventMouseButton:
		cursor = e.position
		match e.button_index:
			MOUSE_BUTTON_LEFT:
				if e.pressed:
					board.grab_focus()
					menu.shut()
					_press = e.position
					_dragging = false
				else:
					if not _dragging and _press != Vector2.INF:
						_hover_at(e.position)
						select(hover, e.double_click)
					_press = Vector2.INF
					_dragging = false
			MOUSE_BUTTON_MIDDLE:
				_press = e.position if e.pressed else Vector2.INF
				_dragging = e.pressed
			MOUSE_BUTTON_RIGHT:
				if e.pressed:
					_hover_at(e.position)
					quick_order(_target(hover), belt.ground(e.position), e.shift_pressed)
			MOUSE_BUTTON_WHEEL_UP:
				if e.pressed: belt.zoom(0.88, belt.ground(e.position))
			MOUSE_BUTTON_WHEEL_DOWN:
				if e.pressed: belt.zoom(1.14)
		board.accept_event()
	elif e is InputEventJoypadButton or e is InputEventJoypadMotion or e is InputEventKey:
		if e.is_action_pressed("map_select"):
			_hover_at(cursor)
			if hover == "" and chosen >= 0 and Settings.pad:
				open_orders("", belt.ground(cursor), cursor)
			else:
				select(hover)
		elif _shortcut(e):
			pass
		elif e.is_action("go_back") or e.is_action("menu") or e.is_action("focus_panels") or e.is_action("ui_cancel"):
			return # the shell and _unhandled_input deal with these
		board.accept_event()


## Keys that work wherever the focus is. True when one was used.
func _shortcut(e: InputEvent) -> bool:
	if e.is_action_pressed("map_order"):
		if chosen < 0:
			UI.toast("Choose a squad first.")
		else:
			var at := cursor
			if not Settings.pad and hover == "" and not Rect2(Vector2.ZERO, get_viewport_rect().size).has_point(at):
				at = get_viewport_rect().size / 2.0
			open_orders(_target(hover), belt.ground(at), at)
	elif e.is_action_pressed("map_pause"): toggle_pause()
	elif e.is_action_pressed("map_faster"): set_speed({1: 2, 2: 4, 4: 1 if Settings.pad else 4}[speed] if not paused else speed)
	elif e.is_action_pressed("map_slower"): set_speed({1: 1, 2: 1, 4: 2}[speed])
	elif e.is_action_pressed("map_next"): _step_squad(1)
	elif e.is_action_pressed("map_prev"): _step_squad(-1)
	elif e.is_action_pressed("map_base"): _step_base()
	elif e.is_action_pressed("map_news"): _latest_news()
	else:
		return false
	return true


## A note holds the clock, so any "yes", "go on" or "back" puts it away first.
func _input(e: InputEvent) -> void:
	if not _opened or not UI.noted() or UI.top_sheet() != null or (menu and menu.visible):
		return
	for a in ["map_pause", "go_back"] + (["ui_accept"] if Settings.pad else []):
		if e.is_action_pressed(a):
			get_viewport().set_input_as_handled()
			UI.close_notes()
			return


func _unhandled_input(e: InputEvent) -> void:
	if not _opened or UI.top_sheet() != null or busy:
		return
	if e.is_action_pressed("menu"):
		get_viewport().set_input_as_handled()
		pause_menu()
	elif e.is_action_pressed("focus_panels"):
		get_viewport().set_input_as_handled()
		if base_view:
			base_view.next_panel()
		else:
			hud.next_panel()
		App.refresh_hints()
	elif base_view == null and not menu.visible and _shortcut(e):
		get_viewport().set_input_as_handled()


func on_back() -> bool:
	if not _opened:
		return false
	if room:
		return true # it waits for an answer
	if menu.visible:
		menu.shut()
	elif base_view:
		close_base()
	elif not board.has_focus():
		board.grab_focus()
		App.refresh_hints()
	elif chosen >= 0 and not Settings.pad:
		choose(-1)
	else:
		pause_menu()
	return true


# ---- choosing ----

func select(key: String, twice := false) -> void:
	if key == "":
		if not Settings.pad:
			choose(-1)
		return
	var t: Dictionary = belt.things[key]
	match t["kind"]:
		"squad":
			choose(t["id"])
			if twice:
				WarSheets.ships(self, t["id"])
		"base":
			open_base(t["id"])
		"enemy", "site", "signal", "wreck":
			if chosen >= 0:
				open_orders(key, t["to"], belt.screen(t["at"]))
			else:
				UI.sound("tab")
				WarSheets.about(self, t)


func choose(id: int) -> void:
	if chosen != id:
		UI.sound("tab" if id >= 0 else "back")
	chosen = id
	hud.sync()
	App.refresh_hints()


func _step_squad(by: int) -> void:
	var list: Array = view["squads"].filter(func(q: Dictionary) -> bool: return not q["locked"])
	if list.is_empty():
		return
	var i := list.find_custom(func(q: Dictionary) -> bool: return q["id"] == chosen)
	i = wrapi(i + by, 0, list.size()) if i >= 0 else 0
	choose(list[i]["id"])
	go_to(WarBelt.v3(list[i]["pos"]), false)
	cursor = get_viewport_rect().size / 2.0


func _step_base() -> void:
	var list: Array = view["bases"]
	if list.is_empty():
		return
	var i := list.find_custom(func(b: Dictionary) -> bool: return base_view != null and b["id"] == base_view.base_id)
	open_base(list[wrapi(i + 1, 0, list.size())]["id"])


func _latest_news() -> void:
	for i in range(view["notices"].size() - 1, -1, -1):
		if view["notices"][i]["at"] != null:
			go_to(WarBelt.v3(view["notices"][i]["at"]))
			UI.toast(view["notices"][i]["text"])
			return


# ---- orders ----

func open_orders(key: String, at: Vector3, where: Vector2) -> void:
	if chosen < 0:
		return
	menu.open_at(key, at, where)
	App.refresh_hints()


## Right click: the plain thing to do with whatever is there.
func quick_order(key: String, at: Vector3, add: bool) -> void:
	if chosen < 0:
		UI.toast("Choose a squad first, then right-click where it should go.")
		return
	var q := squad(chosen)
	if add and q["task"]["k"] == "go" and key == "":
		give({"k": "go", "path": q["task"]["path"] + [_place(at)]})
		return
	var list := WarOrders.options(self, q, key, at)
	for o in list:
		if o.get("first", false) and o["why"] == "":
			o["act"].call()
			return
	for o in list:
		if o.get("first", false):
			UI.toast(o["why"], "bad")
			return
	open_orders(key, at, cursor)


static func _place(p: Vector3) -> Dictionary:
	return {"x": p.x, "y": p.y, "z": p.z}


## Gives the chosen squad (or `id`) a task. `then` is a task to start when it gets there. True when it was taken.
func give(task: Dictionary, then: Variant = null, id := -1) -> bool:
	if id < 0:
		id = chosen
	if not command({"c": "task", "squad": id, "task": task}):
		return false
	if not Hints.seen("map_move"):
		Hints.mark("map_move") # nobody needs telling what they have just done
	if then != null:
		WarGame.memo["plans"][str(id)] = then
	else:
		WarGame.memo["plans"].erase(str(id))
	UI.sound("order")
	return true


func command(c: Dictionary, quiet := false) -> bool:
	UI.close_notes() # whoever gives orders has read it
	var why := Core.war_command(0, c)
	if why != "":
		if not quiet:
			UI.toast(why, "bad")
		return false
	refresh()
	return true


## What a squad does once it arrives, or null.
func plan_of(id: int) -> Variant:
	return WarGame.memo.get("plans", {}).get(str(id))


func _carry_on_plans() -> void:
	var plans: Dictionary = WarGame.memo.get("plans", {})
	var gave := false
	for k: String in plans.keys():
		var q := squad(int(k))
		if q.is_empty():
			plans.erase(k)
			continue
		if q["task"]["k"] != "idle" and not (q["task"]["k"] == "dock" and q["docked"] != null):
			continue
		var next: Dictionary = plans[k]
		if next["k"] == "every_wreck":
			# A standing order: home, full tanks, and out again for the nearest wreck nobody else is after.
			if q["docked"] != null and (q["fuel"] < 0.6 or q["ships"].any(func(s: Dictionary) -> bool: return s["condition"]["hull"] < 0.5)):
				continue
			next = _next_wreck(q)
			if next.is_empty():
				continue
		else:
			plans.erase(k)
		var why := Core.war_command(0, {"c": "task", "squad": int(k), "task": next})
		if why != "":
			UI.toast("%s: %s" % [q["name"], why], "bad")
			plans.erase(k)
		gave = true
	if gave:
		view = Core.war_view_light()


func _next_wreck(q: Dictionary) -> Dictionary:
	var gone: Array = view["squads"].filter(func(o: Dictionary) -> bool: return o["task"]["k"] == "salvage").map(func(o: Dictionary) -> int: return o["task"]["wreck"])
	var best := {}
	var near := 1e9
	for w in view["wrecks"]:
		var d := WarBelt.v3(w["pos"]).distance_to(WarBelt.v3(q["pos"]))
		if w["id"] not in gone and d < near:
			near = d
			best = {"k": "salvage", "wreck": w["id"]}
	return best


# ---- bases and the drawing board ----

func open_base(id: int) -> void:
	if base_view and base_view.base_id == id:
		return
	menu.shut()
	UI.close_notes() # what it says is about the map
	if base_view:
		_drop_base()
	UI.sound("tab")
	remove_child(belt)
	for c: Control in [belt.overlay, marks, tags, hud, board]:
		c.visible = false
	base_view = WarBase.new()
	base_view.war = self
	base_view.base_id = id
	add_child(base_view)
	base_view.build()
	Sfx.ambience("yard")
	App.refresh_hints()
	(func() -> void: # unless a price has opened over it by then
		if base_view and UI.top_sheet() == null:
			base_view.first_focus().grab_focus()).call_deferred()


func _drop_base() -> void:
	base_view.queue_free()
	remove_child(base_view)
	base_view = null


func close_base() -> void:
	if base_view == null:
		return
	var at := own_base(base_view.base_id)
	_drop_base()
	add_child(belt)
	move_child(belt, 0)
	belt.cam.make_current()
	for c: Control in [belt.overlay, marks, tags, hud, board]:
		c.visible = true
	if not at.is_empty():
		belt.look_at_place(WarBelt.v3(at["pos"]))
	Sfx.ambience(place())
	board.grab_focus()
	refresh()
	App.refresh_hints()


## Opens the drawing board with this base's shelves, for a new ship or a docked one.
func to_drawing_board(base: Dictionary, design: Dictionary, ship := -1, deck: Variant = "outside", id := "") -> void:
	var a := {"design": design, "stock": base["stock"], "view": deck,
		"done": {"text": "Build it" if ship < 0 else "Refit her", "go": "war", "args": {"resume": true, "for_base": base["id"], "ship": ship}}}
	if id != "":
		a["id"] = id
	App.go("designer", a)


func _from_drawing_board(a: Dictionary) -> void:
	var b := own_base(a["for_base"])
	if b.is_empty():
		UI.toast("That base is no longer yours. The drawing is safe in your designs.", "bad")
		return
	open_base(a["for_base"])
	WarSheets.quote(self, b, a["design"], a.get("ship", -1))


# ---- battle ----

## Others are fighting: the other side at a base that is nobody's. It is settled and nothing is said of it.
func _elsewhere() -> void:
	if busy or leaving():
		return
	busy = true
	if not await WarGame.settle():
		push_error("A battle elsewhere could not be settled: " + Core.error)
	busy = false
	if is_inside_tree():
		refresh()


func _contact() -> void:
	if busy or leaving() or UI.top_sheet() != null:
		return
	var p: Variant = Core.war_pending()
	if p == null:
		return
	busy = true
	if base_view:
		close_base()
	menu.shut()
	belt.look_at_place(WarBelt.v3(p["at"]), 150.0)
	UI.sound("contact")
	App.rumble(0.3, 0.7, 0.4)
	var watch: Variant = await WarContact.brief(self, p)
	if not is_inside_tree():
		return
	hud.wait("Both sides are moving in")
	var b := await WarGame.fight()
	if not is_inside_tree():
		return
	hud.wait("")
	if b == null:
		UI.toast(Core.error, "bad")
		busy = false
		return
	if watch and App.has_screen("battle"):
		var card: Dictionary = view["battle"] if view["battle"] else {}
		App.go("battle", {"setup": p["setup"], "battle": b, "purpose": "war", "title": card.get("title", "Battle"), "withdraw_side": int(card.get("we", 0)), "can_redraft": false, "then": WarGame.back_to_map}, true)
		return
	busy = false
	_after_battle()


func _after_battle() -> void:
	var r := WarGame.report
	if r.is_empty():
		return
	busy = true
	belt.look_at_place(WarBelt.v3(r["pending"]["at"]), 170.0, true)
	var again: bool = await WarContact.report(self, r)
	if not is_inside_tree():
		return
	WarGame.report = {}
	busy = false
	if again:
		if command({"c": "redraft", "battle": r["pending"]["id"]}):
			WarGame.save_auto()
	refresh()


# ---- the end ----

func _finish() -> void:
	if _finished or busy or leaving() or UI.top_sheet() != null:
		return
	_finished = true
	busy = true
	hud.sync()
	await get_tree().create_timer(0.05 if App.is_scripted() else 2.2).timeout
	if not is_inside_tree():
		return
	var last := view
	if WarGame.kind == "campaign":
		var d := WarGame.finish_mission()
		if d.is_empty():
			_leave_soon("main_menu", Core.error)
			return
		App.go("campaign", {"debrief": d}, true)
	else:
		WarGame.live = false
		Saves.remove(WarGame.auto_name())
		App.go("conquest", {"over": {"won": last["status"] == "won", "why": last["why"], "tally": last["tally"], "t": last["t"], "ember": we_ember}}, true)


# ---- the menu ----

func pause_menu() -> void:
	WarSheets.pause(self)


# ---- for scripted pictures ----

## For scripts: sends squad number `n` of the list to do something: {"k": "go", "path": [..]} and so on.
func dev_give(n: int, task: Dictionary) -> void:
	give(task, null, view["squads"][n]["id"])


## For scripts: the orders list for squad `n` at a place, or on a thing such as "enemy7".
func dev_orders(n: int, x: float, z: float, key := "") -> void:
	choose(view["squads"][n]["id"])
	var at := Vector3(x, 0, z)
	open_orders(key, at, belt.screen(at))


## For scripts: squad `n` raids the first base in sight that is not ours.
func dev_raid(n: int) -> void:
	dev_give(n, {"k": "raid", "base": view["sites"][0]["id"]})


## For scripts: the choice at Timekeeping, or how the room looks `secs` after answering.
func dev_room(option := -1, secs := 2.5) -> void:
	WarTalk.choose(self, Core.mission_map("night_shift")["choices"][0])
	if option >= 0:
		room.dev_after(option, secs)


## For scripts: the rules break off half way, as they never should.
func dev_break() -> void:
	WarGame.save_auto()
	Core.sd.war_trip()
	Core.war_step(0.25)


func dev_look(x: float, z: float, d: float) -> void:
	belt.look_at_place(Vector3(x, 0, z), d, true)


## Goes on for some map seconds at once.
func dev_run(secs: float) -> void:
	for i in int(secs):
		if view.get("battle") == null and view.get("choice") == null:
			Core.war_step(1.0)
			refresh()
	for i in 30:
		if belt.is_inside_tree():
			belt.glide(0.1, 0.0)
