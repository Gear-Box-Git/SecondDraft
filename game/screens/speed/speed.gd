extends "res://screens/battle/battle.gd"
## "Measure speed": the same battle every time, 12 ships and 40 fighters, played through the real battle screen while each
## picture is timed. The rules are repeatable, so every computer is asked to draw the same thing.
## args: `report` true prints the figures and quits (`--bench`), unless `stay` is true too.

const SHIPS := [["rookery_wings", "bastion_fort", "lark_gunline", "lark_racks", "lark_lancer", "wren_picket"],
	["rookery_guard", "halberd_side", "shrike_hunter", "shrike_lance", "wren_cutter", "wren_racks"]]
const FIGHTERS := [21, 19] # from each carrier
const FROM := 8.0
const LASTS := 30.0
## Pictures drawn before counting starts, while the card fetches what it needs.
const SETTLE := 1.5
## Very slow computers are let off after this many real seconds.
const PATIENCE := 60.0
const TARGET := 60.0

## What was measured: see `figures`. Empty until it is done.
var result := {}
var _took := PackedFloat32Array() # ms, from one picture to the next
var _cpu := PackedFloat32Array()
var _gpu := PackedFloat32Array()
var _calls := PackedInt32Array()
var _triangles := 0
var _was := 0
var _began := 0
var _work_from := 0
var _work := 0.0 # ms the last picture took to prepare, all scripts together
var _wait_left := SETTLE
var _counting := false
var _card: PanelContainer


func music() -> String:
	return ""


static func fleet() -> Dictionary:
	var stock := {}
	for d in Core.stock_designs():
		stock[d["id"]] = d["design"]
	var sides := []
	for s in 2:
		var ships := []
		for i in SHIPS[s].size():
			var d: Dictionary = stock[SHIPS[s][i]]
			var cond: Variant = null
			if i == 0:
				cond = {"hull": 1.0, "rooms": d["inside"].map(func(_x: Variant) -> float: return 1.0), "mounts": d["outside"].map(func(_x: Variant) -> float: return 1.0),
					"ammo": 1.0, "fuel": 1.0, "bombs": 0, "fighters": FIGHTERS[s]}
			ships.append({"id": s * 100 + i + 1, "name": d["name"], "design": d, "condition": cond, "traits": []})
		sides.append({"faction": ["halyard", "ember"][s], "name": "", "ships": ships})
	return {"rules": Core.version["rules"], "seed": 4, "env": "clear", "ambush": null, "base": null, "withdraw": [], "sides": sides}


func open() -> void:
	args["setup"] = fleet()
	args["at"] = FROM - SETTLE
	args["withdraw_side"] = -1
	await super()
	if world == null:
		return
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card = UI.info("Measuring speed", "Half a minute of battle. Please leave the mouse and keys alone.")
	_card.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 90)
	_card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	var stop := UI.button("Stop", App.back, "Chip")
	stop.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_card.get_child(0).add_child(stop)
	add_child(_card)
	var port := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(port, true)
	Engine.max_fps = 0
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	# Godot's own figure for this is the worst of the last second, so the work is timed here.
	get_tree().process_frame.connect(_work_starts)
	RenderingServer.frame_pre_draw.connect(_work_ends)
	playing = true


func _work_starts() -> void:
	_work_from = Time.get_ticks_usec()


func _work_ends() -> void:
	_work = (Time.get_ticks_usec() - _work_from) / 1000.0


func close() -> void:
	if get_tree().process_frame.is_connected(_work_starts):
		get_tree().process_frame.disconnect(_work_starts)
		RenderingServer.frame_pre_draw.disconnect(_work_ends)
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), false)
	Settings._apply("video/vsync")
	Settings._apply("video/fps_limit")
	super()


func first_focus() -> Control:
	return App.first_focus_in(_card) if _card else super()


func hints() -> Array:
	return [["go_back", "Back" if not result.is_empty() else "Stop"]]


## For pictures: stands still, with nothing over the battle.
func hold(on := true) -> void:
	super(on)
	_card.visible = not on


func _teach() -> void:
	pass


func _show_after() -> void:
	pass


func _unhandled_input(_e: InputEvent) -> void:
	pass # back still works; nothing else may touch the measurement


func _process(dt: float) -> void:
	if world == null or not result.is_empty() or _card == null:
		return
	super(dt)
	var now := Time.get_ticks_usec()
	if not playing:
		pass # held for a picture
	elif _counting:
		var port := get_viewport().get_viewport_rid()
		_took.append((now - _was) / 1000.0)
		_cpu.append(_work + RenderingServer.get_frame_setup_time_cpu() + RenderingServer.viewport_get_measured_render_time_cpu(port))
		_gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(port))
		_calls.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
		_triangles = maxi(_triangles, int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
		if t >= minf(FROM + LASTS, world.seconds) or now - _began > PATIENCE * 1.0e6:
			_finish()
	elif t >= FROM:
		_counting = true
		_began = now
	_was = now


## Averages, and the slowest one picture in a hundred taken together.
static func figures(took: PackedFloat32Array, cpu: PackedFloat32Array, gpu: PackedFloat32Array, calls: PackedInt32Array) -> Dictionary:
	var mean := func(a: Variant) -> float:
		var sum := 0.0
		for x in a: sum += x
		return sum / maxi(1, a.size())
	var by_time := took.duplicate()
	by_time.sort()
	var slow: float = mean.call(by_time.slice(by_time.size() - maxi(1, by_time.size() / 100)))
	var most := 0
	for c in calls: most = maxi(most, c)
	var ms: float = mean.call(took)
	return {"pictures": took.size(), "ms": ms, "fps": 1000.0 / maxf(ms, 0.001), "slow_ms": slow, "slow_fps": 1000.0 / maxf(slow, 0.001),
		"cpu_ms": mean.call(cpu), "gpu_ms": mean.call(gpu), "calls": roundi(mean.call(calls)), "calls_most": most}


func _finish() -> void:
	playing = false
	_card.visible = true
	result = figures(_took, _cpu, _gpu, _calls)
	var size := get_window().size
	result.merge({"triangles_most": _triangles, "quality": Settings.get_v("video/quality"), "sharpness": Settings.get_v("video/render_scale"), "window": "%dx%d" % [size.x, size.y],
		"card": RenderingServer.get_video_adapter_name(), "drawn_with": Settings.renderer_name(), "processor": OS.get_processor_name(),
		"system": OS.get_name() + " " + OS.get_version(), "game": Core.version["game"]})
	var text := as_text(result)
	print(text)
	var f := FileAccess.open(Saves.dir.path_join("speed.txt") if App.is_scripted() else "user://speed.txt", FileAccess.WRITE)
	if f:
		f.store_string(text + "\n")
		f.close()
	if args.get("report", false) and not args.get("stay", false):
		App.leave()
		return
	_say()


static func as_text(r: Dictionary) -> String:
	return "\n".join(["Second Draft %s, measure speed: 12 ships, 40 fighters, %d pictures" % [r["game"], r["pictures"]],
		"average        %.1f a second (%.2f ms)" % [r["fps"], r["ms"]],
		"slowest 1%%     %.1f a second (%.2f ms)" % [r["slow_fps"], r["slow_ms"]],
		"processor      %.2f ms a picture" % r["cpu_ms"],
		"graphics card  %.2f ms a picture" % r["gpu_ms"],
		"draw calls     %d on average, %d at most; %d triangles at most" % [r["calls"], r["calls_most"], r["triangles_most"]],
		"settings       %s quality, %d%% sharpness, %s, drawn with %s" % [r["quality"], roundi(r["sharpness"] * 100), r["window"], r["drawn_with"]],
		"computer       %s; %s; %s" % [r["card"], r["processor"], r["system"]]])


## [title, words, the quality worth trying or ""]
static func verdict(r: Dictionary) -> Array:
	var down: String = {"high": "medium", "medium": "low", "own": "medium"}.get(r["quality"], "")
	var card_slow: bool = r["gpu_ms"] > r["cpu_ms"]
	var holds := "The graphics card is what holds it back." if card_slow else "The processor is what holds it back."
	if r["slow_fps"] >= TARGET:
		return ["Fast enough", "60 pictures a second or better, even in the slowest moments.", ""]
	var advice := ""
	if down != "":
		advice = " Try %s quality." % down.capitalize()
	elif card_slow and r["sharpness"] > 0.5:
		advice = " Try a lower Sharpness."
	elif not card_slow:
		advice = " Closing other programs may help."
	else:
		advice = " Playing in a window helps, as there is less to draw."
	if r["fps"] >= TARGET:
		return ["Nearly always fast enough", "Above 60 pictures a second on average, but it dips below in the busiest moments. %s%s" % [holds, advice], down]
	return ["Too slow for 60", "The battle is drawn at fewer than 60 pictures a second. %s%s" % [holds, advice], down]


func _say() -> void:
	hud.visible = false
	marks.visible = false
	_card.queue_free()
	var say := verdict(result)
	_card = UI.info(say[0], "", UI.HALYARD if result["slow_fps"] >= TARGET else UI.EMBER)
	var v: Control = _card.get_child(0)
	v.add_child(UI.wrapped(say[1], "Body", UI.TEXT, 620))
	for row in [["On average", "%d pictures a second" % roundi(result["fps"])], ["In the slowest hundredth", "%d pictures a second" % roundi(result["slow_fps"])],
			["Processor, each picture", "%.1f ms" % result["cpu_ms"]], ["Graphics card, each picture", "%.1f ms" % result["gpu_ms"]], ["Draw calls", "%d" % result["calls"]],
			["Drawn with", "%s, %s" % [result["card"], result["drawn_with"]]]]:
		var h := UI.hbox(20)
		var l := UI.label(row[0], "Body", UI.DIM)
		l.custom_minimum_size.x = 280 * UI.text_scale()
		h.add_child(l)
		h.add_child(UI.label(row[1]))
		v.add_child(h)
	var buttons := UI.flow(10)
	buttons.add_child(UI.button("Back", App.back, "Go"))
	if say[2] != "":
		buttons.add_child(UI.button("Use %s and measure again" % say[2].capitalize(), func() -> void:
			Settings.set_v("video/quality", say[2])
			_again()))
	buttons.add_child(UI.button("Measure again", _again))
	buttons.add_child(UI.button("Copy the figures", func() -> void:
		DisplayServer.clipboard_set(as_text(result))
		UI.toast("Copied. Paste them where you like.", "good")))
	v.add_child(buttons)
	add_child(_card)
	_card.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	_card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_card.grow_vertical = Control.GROW_DIRECTION_BOTH
	App.refresh_hints()
	if Settings.pad:
		first_focus().grab_focus()


func _again() -> void:
	App.go("speed", {}, true)
