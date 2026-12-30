extends Screen
## A battle, watched and then looked back on. It reads an SdBattle at any time `t` and never simulates.
## args: `setup`; `purpose` war|skirmish|challenge|duel|test|replay|practice; `title`; `then` Callable({info, setup, battle}) when leaving;
##   `battle` an SdBattle to show without running; `withdraw_side` 0|1|-1; `can_redraft` and `redraft` Callable;
##   `practice` {setup, battle, ship, text}: the battle this one refights, for the comparison;
##   `at` seconds and `after` true: open part-way or at the aftermath (kept when coming back).
## For scripts: `call seek [12.5]`, `call hold`, `call shot_of [ship, yaw, pitch, dist]`, `call finish`, `print about`.

const PAD_DEAD := 0.18

var battle: SdBattle
var info := {}
var world: BattleWorld
var director: Director
var sound: BattleSound
var hud: BattleHud
var marks: BattleMarks
var after: Control
var inside: Control
var t := 0.0
var playing := true
var speed := 1.0
## Ship the panel speaks of, or -1 to let the camera decide.
var picked := -1
var _wait: PanelContainer
var _dragging := 0
var _way_out: Button


func music() -> String:
	return "" if args.get("after", false) else ("foreman" if args.get("foreman", false) else "battle")


func place() -> String:
	return args.get("setup", {}).get("env", "clear")


func open() -> void:
	battle = args.get("battle")
	if battle == null and args.has("practice") and args.has("design"):
		# Back from the drawing board: the same battle with one ship changed.
		var p: Dictionary = args["practice"]
		var again: Dictionary = p["setup"].duplicate(true)
		var at: Array = Core.info(p["battle"])["ships"][p["ship"]]
		again["sides"][at[0]]["ships"][at[1]]["design"] = args["design"]
		args["setup"] = again
	if battle == null:
		_wait = UI.info("Battle stations", "Both fleets are closing.")
		_wait.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
		_wait.grow_horizontal = Control.GROW_DIRECTION_BOTH
		add_child(_wait)
		battle = await Core.run_battle(args.get("setup", {}))
		_wait.queue_free()
	if battle == null:
		_sorry(Core.error if Core.error != "" else "There is nobody to fight.")
		return
	args["battle"] = battle
	_build()
	if not args.get("after", false):
		await _warm()
	t = clampf(args.get("at", 0.0), 0.0, world.seconds)
	_look(0.0)
	if args.get("after", false):
		_show_after()
	else:
		UI.sound("battle_start")
		if App.is_scripted():
			playing = false
		_teach.call_deferred()


## Everything a shot of the plan needs is made ready before the first picture, so that no cut stutters.
func _warm() -> void:
	var playing_was := playing
	playing = false
	hud.visible = false
	for p: Dictionary in director.plan:
		for at: float in [p["t0"] + 0.05, (p["t0"] + p["t1"]) * 0.5]:
			director.place(at, 0.0)
			world.show_at(at)
		if not App.is_scripted():
			await get_tree().process_frame
	hud.visible = true
	playing = playing_was


func _sorry(why: String) -> void:
	var v := UI.info("This battle cannot be fought", why, UI.EMBER)
	v.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	v.grow_horizontal = Control.GROW_DIRECTION_BOTH
	v.grow_vertical = Control.GROW_DIRECTION_BOTH
	var b := UI.button("Back", func() -> void: App.back(), "Go")
	(v.get_child(0) as Control).add_child(b)
	add_child(v)
	_way_out = b


func _build() -> void:
	info = Core.info(battle)
	_tell_apart()
	args["setup"] = args.get("setup", info["setup"])
	world = BattleWorld.new()
	add_child(world)
	world.setup(battle, info)
	director = Director.new()
	director.setup(world)
	sound = BattleSound.new()
	sound.setup(world, director)
	marks = BattleMarks.new()
	marks.world = world
	marks.director = director
	add_child(marks)
	_build_hud()


## Two ships of one name in a battle: the second is called "Umbrella II" wherever this screen speaks of it.
func _tell_apart() -> void:
	var seen := {}
	for i in info["ships"].size():
		var at: Array = info["ships"][i]
		var ship: Dictionary = info["setup"]["sides"][at[0]]["ships"][at[1]]
		var was: String = ship["name"]
		seen[was] = seen.get(was, 0) + 1
		if seen[was] == 1:
			continue
		ship["name"] = "%s %s" % [was, ["II", "III", "IV", "V", "VI"][mini(seen[was] - 2, 4)]]
		for m in info["moments"]:
			if int(m["ship"]) == i:
				m["title"] = m["title"].replace(was, ship["name"])
				m["detail"] = m["detail"].replace(was, ship["name"])


func _build_hud() -> void:
	hud = BattleHud.new()
	add_child(hud)
	hud.setup(self, world, director)
	hud.ship_picked.connect(follow)


func close() -> void:
	if sound:
		sound.quiet()
	args["at"] = t
	get_viewport().disable_3d = false
	Sfx.time_scale = 1.0


func can_leave() -> bool:
	return true


func first_focus() -> Control:
	if after:
		return App.first_focus_in(after)
	return hud.first_focus() if hud else _way_out


func hints() -> Array:
	if inside:
		return [["pause", "Play or pause"], ["next_ship", "Next ship"], ["next_moment", "Next moment"], ["cutaway", "Back outside"]]
	if after and Settings.pad:
		return [["ui_accept", "Choose"], ["slower", "Back"], ["faster", "Forward"], ["cutaway", "See inside"], ["go_back", "Continue"]]
	if after:
		return [["pause", "Play or pause"], ["slower", "Back"], ["faster", "Forward"], ["next_moment", "Next moment"], ["cutaway", "See inside"]]
	return [["pause", "Pause"], ["faster", "Faster"], ["next_ship", "Next ship"], ["cam_reset", "Hand the camera back"], ["next_moment", "Next moment"], ["cutaway", "See inside"]]


func my_side() -> int:
	return args.get("my_side", maxi(0, args.get("withdraw_side", 0)) if args.get("purpose", "") != "duel" else -1)


func about() -> Dictionary:
	return {"t": t, "seconds": world.seconds, "mode": "after" if after else "watch", "camera": director.mode, "plan": director.plan.size(), "playing": playing, "speed": speed, "picked": picked, "view": [director.cam.global_position, director.cam.h_offset, director.margins], "outcome": info["outcome"]["verdict"]}


## For scripts: what a stretch of the battle costs. Milliseconds of our own work for each picture, draw calls and triangles.
func cost(from: float, to: float, steps := 40) -> Dictionary:
	var spent := []
	var seen := []
	var drew := RenderingServer.render_loop_enabled
	RenderingServer.render_loop_enabled = true
	get_viewport().disable_3d = false
	var calls := 0
	var tris := 0
	var rows := {}
	for i in steps:
		var at := lerpf(from, to, float(i) / steps)
		var was := Time.get_ticks_usec()
		t = at
		_look(1.0 / 60.0)
		spent.append((Time.get_ticks_usec() - was) / 1000.0)
		if i % 8 == 0:
			await RenderingServer.frame_post_draw
			var v := get_viewport().get_viewport_rid()
			var c := []
			for kind in [RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS]:
				c.append(RenderingServer.viewport_get_render_info(v, kind, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME))
				tris = maxi(tris, RenderingServer.viewport_get_render_info(v, kind, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME))
			calls = maxi(calls, c[0] + c[1] + c[2])
			seen.append(c)
			for k: String in world._mm:
				rows[k] = maxi(rows.get(k, 0), world._mm[k].instance_count)
	RenderingServer.render_loop_enabled = drew
	get_viewport().disable_3d = not drew
	spent.sort()
	return {"ms_middle": spent[steps / 2], "ms_worst": spent[-1], "draw_calls": calls, "seen_shadow_canvas": seen, "triangles": tris, "rows": rows}


# ---- time ----

func _process(dt: float) -> void:
	if world == null:
		return
	dt = minf(dt, 0.1)
	_steer(dt)
	if playing:
		var was := t
		t = clampf(t + dt * speed, 0.0, world.seconds)
		Sfx.time_scale = speed
		sound.cross(was, t)
		if t >= world.seconds and speed > 0.0:
			playing = false
			if after == null:
				_show_after()
		elif t <= 0.0 and speed < 0.0:
			playing = false
	else:
		Sfx.time_scale = 0.0
	_look(dt)


func _look(dt: float) -> void:
	world.fussy = director.ship if director.mode == "follow" else -1
	if after == null:
		director.margins = Vector4(0, 0, 0, 110) # the controls along the lower edge
	director.place(t, dt)
	world.show_at(t)
	marks.picked = picked
	if hud and hud.visible:
		marks.margins = hud.margins()
		hud.refresh(t, watching())
		marks.panels = hud.covered()
	if after:
		marks.margins = hud.margins()
		after.refresh(t)
		marks.panels = after.covered()
	if inside:
		inside.refresh(t)
	if playing and speed > 0.0:
		var w := watching()
		if w >= 0:
			sound.hum(w, t)


## The ship the picture is about.
func watching() -> int:
	if picked >= 0:
		return picked
	if director.mode == "follow":
		return director.ship
	if director.mode == "director":
		var p: Dictionary = director.plan[director.shot_at(t)]
		if p.get("about", -1) >= 0:
			return p["about"]
		if p["kind"] in ["pair", "close"] and p["a"] < world.ships.size():
			return p["a"]
	return -1


func seek(to: float) -> void:
	to = clampf(to, 0.0, world.seconds)
	if absf(to - t) > 1.0:
		director.settle()
	t = to
	_look(0.0)


func hold(on := true) -> void:
	playing = not on


func toggle_play() -> void:
	if not playing and t >= world.seconds and speed > 0.0:
		seek(0.0)
	playing = not playing
	if playing and speed == 0.0:
		speed = 1.0


func set_speed(s: float) -> void:
	speed = s
	playing = true


const STEPS := [0.25, 1.0, 2.0, 4.0]
const STEPS_BACK := [-4.0, -2.0, -1.0, 0.25, 1.0, 2.0, 4.0]
func change_speed(way: int) -> void:
	# Running backwards belongs to the look back, once the battle has been seen.
	var steps: Array = STEPS_BACK if after else STEPS
	var i := steps.find(speed)
	speed = steps[clampi((i if i >= 0 else steps.find(1.0)) + way, 0, steps.size() - 1)]
	playing = true
	UI.sound("tab")


func step_moment(way: int) -> void:
	var m: Array = info["moments"]
	var best := -1
	for i in m.size():
		if way > 0 and m[i]["t"] > t + 1.7 and best < 0:
			best = i
		if way < 0 and m[i]["t"] < t - (0.4 if not playing else 2.6):
			best = i
	if best >= 0:
		go_moment(best)
	elif way < 0:
		seek(0.0)
	elif after == null:
		finish()


func go_moment(i: int) -> void:
	picked = -1
	director.give_back()
	# Looking back, a little after: the flash has cleared and the harm can be seen.
	seek(maxf(0.0, info["moments"][i]["t"] + (0.35 if after else -1.2)))
	if after:
		after.choose_moment(i)
	else:
		playing = true


func finish() -> void:
	seek(world.seconds)
	playing = false
	if after == null:
		_show_after()


# ---- camera and ships ----

func follow(i: int) -> void:
	picked = i
	director.follow(i)
	UI.sound("tab")


func next_ship(way: int) -> void:
	if inside:
		inside.next_ship(way)
		return
	var n := world.ships.size()
	var i := watching()
	for k in n:
		i = posmod(i + way, n)
		if not world.ships[i].gone:
			break
	follow(i)


func toggle_camera() -> void:
	if director.mode == "director":
		var w := watching()
		follow(w if w >= 0 else 0)
	else:
		picked = -1
		director.give_back()


## For pictures: look at a ship from a set place.
func shot_of(ship: int, yaw: float, pitch: float, dist: float) -> void:
	picked = ship
	director.follow(ship)
	director.settle()
	for w in [["yaw", yaw], ["pitch", pitch], ["dist", dist]]:
		director._want[w[0]] = w[1]
		director.set(w[0], w[1])
	_look(0.0)


func _steer(dt: float) -> void:
	if UI.top_sheet() or (inside and inside.visible):
		return
	var k: float = dt * 1.6 * Settings.get_v("control/pad_speed" if Settings.pad else "control/mouse_speed")
	var d := Vector2(Input.get_axis("cam_left", "cam_right"), Input.get_axis("cam_down", "cam_up"))
	if d.length() > PAD_DEAD:
		director.orbit(Vector2(-d.x, d.y) * k)
	var z := 0.0
	if Settings.pad:
		z = Input.get_action_strength("zoom_out") - Input.get_action_strength("zoom_in")
	if absf(z) > PAD_DEAD:
		director.zoom(1.0 + z * dt * 1.6)


## The directional pad goes between moments and ships, as the strip below says; the left stick goes between buttons.
## Looking back there are lists to walk through, and there both move between buttons.
func _input(e: InputEvent) -> void:
	if world == null or UI.top_sheet() or (after and not inside) or not e is InputEventJoypadButton or not e.is_pressed():
		return
	if ["next_moment", "prev_moment", "next_ship", "prev_ship"].any(func(a: String) -> bool: return e.is_action_pressed(a)):
		_unhandled_input(e)


func _unhandled_input(e: InputEvent) -> void:
	if world == null:
		return
	if inside and not (e is InputEventKey or e is InputEventJoypadButton):
		return
	if e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_LEFT and e.double_click:
			var i := marks.ship_at(e.position)
			if i >= 0:
				follow(i)
				return
		if e.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			_dragging = e.button_index if e.pressed else 0
			return
	if e is InputEventMouseMotion and _dragging:
		if _dragging == MOUSE_BUTTON_LEFT:
			director.orbit(e.relative * 0.0055 * Settings.get_v("control/mouse_speed"))
		else:
			director.pan(e.relative * 0.0009)
		get_viewport().set_input_as_handled()
		return
	var used := true
	if e.is_action_pressed("pause"): toggle_play()
	elif e.is_action_pressed("faster"): change_speed(1)
	elif e.is_action_pressed("slower"): change_speed(-1)
	elif e.is_action_pressed("next_moment"): step_moment(1)
	elif e.is_action_pressed("prev_moment"): step_moment(-1)
	elif e.is_action_pressed("next_ship"): next_ship(1)
	elif e.is_action_pressed("prev_ship"): next_ship(-1)
	elif e.is_action_pressed("cutaway"): see_inside()
	elif e.is_action_pressed("cam_reset"):
		picked = -1
		director.give_back()
	elif not Settings.pad and e.is_action_pressed("zoom_in"): director.zoom(0.88)
	elif not Settings.pad and e.is_action_pressed("zoom_out"): director.zoom(1.14)
	else: used = false
	if used:
		get_viewport().set_input_as_handled()


func on_back() -> bool:
	if inside and inside.visible:
		inside.shut()
		return true
	if director and director.mode != "director" and after == null:
		picked = -1
		director.give_back()
		return true
	if after:
		leave()
		return true
	if world == null:
		return false
	finish()
	return true


# ---- calling the squad home ----

func can_withdraw() -> bool:
	return args.get("withdraw_side", -1) >= 0 and args.get("purpose", "") not in ["replay"]


func withdraw_open() -> bool:
	var side: int = args.get("withdraw_side", -1)
	if after or side < 0 or t >= world.seconds - 3.2:
		return false
	for w in args["setup"].get("withdraw", []):
		if w["side"] == side:
			return false
	for s in world.ships:
		if s.side == side and s.frame["state"] < 2:
			return true
	return false


func withdraw() -> void:
	if not withdraw_open():
		return
	var was := playing
	playing = false
	var side: int = args["withdraw_side"]
	var out := 0
	for s in world.ships:
		if s.side == side and s.frame["state"] < 2: out += 1
	if not await UI.confirm("Call them home?", "%s will turn and run from %s. Those that get clear keep their damage. The battle counts as lost." % ["The ship" if out == 1 else "All %d ships" % out, "%d:%02d" % [int(t) / 60, int(t) % 60]], "Withdraw", "Fight on", true):
		playing = was
		return
	var again: Dictionary = args["setup"].duplicate(true)
	var tick := int(ceil(t * 20.0)) + 1
	again["withdraw"] = again.get("withdraw", []) + [{"tick": tick, "side": side}]
	var b: SdBattle = await Core.run_battle(again)
	if b == null:
		UI.toast(Core.error, "bad")
		playing = was
		return
	if not same_past(battle, b, (tick - 1) / 20.0):
		push_error("The battle changed its past after a withdrawal")
		UI.toast("The order did not get through. The battle goes on.", "bad")
		playing = was
		return
	args["setup"] = again
	args["battle"] = b
	battle = b
	var at := t
	for n: Node in [world, marks, hud]:
		n.queue_free()
	hud = null
	_build()
	seek(at)
	UI.sound("withdraw")
	playing = true


## Everything up to `upto` must be the very same battle.
static func same_past(a: SdBattle, b: SdBattle, upto: float) -> bool:
	var k := 0.0
	while k <= upto:
		if a.ships_at(k) != b.ships_at(k) or a.fighters_at(k) != b.fighters_at(k):
			# The last tenth is drawn between two moments, one of which is already different.
			return k > upto - 0.11
		k += 0.1
	return a.shots_between(0.0, maxf(0.0, upto - 0.2)).size() == b.shots_between(0.0, maxf(0.0, upto - 0.2)).size()


# ---- looking back ----

func _show_after() -> void:
	args["after"] = true
	hud.visible = false
	playing = false
	speed = 1.0
	sound.quiet()
	after = BattleAftermath.new()
	add_child(after)
	after.setup(self)
	marks.margins = hud.margins()
	if not App.is_scripted():
		UI.arrive(after)
	var v := BattleWords.verdict(info, my_side())
	Music.play("victory" if v[2] else "defeat")
	App.refresh_hints()
	if Settings.pad:
		after.first_focus().grab_focus.call_deferred()


## From the top, as if for the first time.
func watch_again() -> void:
	if after:
		if after.compare:
			after.compare.queue_free()
			bare(false)
		after.queue_free()
		after = null
	args["after"] = false
	hud.visible = true
	director.give_back()
	picked = -1
	speed = 1.0
	seek(0.0)
	playing = true
	Music.play(music())
	App.refresh_hints()


## Rests the big picture while something else covers it.
## For pictures: nothing over the battle.
func no_panels(off := true) -> void:
	hud.visible = not off
	marks.visible = not off
	App.refresh_hints()


func bare(on: bool) -> void:
	world.visible = not on
	marks.visible = not on
	get_viewport().disable_3d = on


## In a practice battle: what the first one was.
var _first := {}
func first_info() -> Dictionary:
	if _first.is_empty():
		_first = Core.info(args["practice"]["battle"])
	return _first


## The same battle with one ship changed, without the drawing board. For scripts and tests; players come by way of the designer.
func refight(ship: int, design: Dictionary) -> void:
	args["after"] = true
	App.go("battle", {"purpose": "practice", "title": "Practice: %s refitted" % world.ships[ship].ship_name, "my_side": my_side(), "design": design,
		"practice": {"setup": args["setup"], "battle": battle, "ship": ship, "text": ""}})


## Any ship at any moment, decks lifted apart. `ship` -1 takes the one in view.
func see_inside(ship := -1) -> void:
	if inside:
		inside.shut()
		return
	if ship < 0:
		ship = watching()
	if ship < 0:
		ship = 0
		for i in world.ships.size():
			if world.ships[i].side == maxi(0, my_side()) and not world.ships[i].gone:
				ship = i
				break
	playing = false
	sound.quiet()
	inside = BattleCutaway.new()
	add_child(inside)
	inside.setup(self, ship)
	bare(true)
	hud.visible = false
	if after:
		after.visible = false
	inside.closed.connect(func() -> void:
		inside.queue_free()
		inside = null
		bare(after != null and after.compare != null)
		hud.visible = after == null
		if after:
			after.visible = true
		_look(0.0)
		App.refresh_hints())
	App.refresh_hints()


func leave() -> void:
	var then: Callable = args.get("then", Callable())
	if then.is_valid():
		then.call({"info": info, "setup": args["setup"], "battle": battle})
	else:
		App.back()


func _teach() -> void:
	if not App.is_scripted() and args.get("purpose", "") != "replay":
		Hints.once("battle", "The computers fight now", "You drew the ships. Watch, turn the camera, slow things down. Afterwards you can go back to any moment and see why it happened.")
