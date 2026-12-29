class_name BattleCompare
extends Control
## The same battle twice, side by side and in step: as it was on the left, with the refitted ship on the right.

var screen: Screen
var _worlds: Array[BattleWorld] = []
var _directors: Array[Director] = []
var _views: Array[SubViewport] = []
var _notes: Array[PanelContainer] = []
var _ship := 0


## Hull curves of the first battle, laid over this one's length.
static func stretch(first: SdBattle, was: float, now: float) -> PackedFloat32Array:
	var n := BattleTimeline.CURVE
	var from := first.hulls(n)
	var out := PackedFloat32Array()
	for s in 2:
		for i in n:
			var f := clampf(float(i) / (n - 1) * now / maxf(was, 0.1), 0.0, 1.0) * (n - 1)
			var a := int(f)
			out.append(lerpf(from[s * n + a], from[s * n + mini(a + 1, n - 1)], f - a))
	return out


func setup(s: Screen) -> void:
	screen = s
	_ship = s.args["practice"]["ship"]
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var main := get_viewport()
	for k in 2:
		var box := SubViewportContainer.new()
		box.stretch = true
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(box)
		var v := SubViewport.new()
		v.own_world_3d = true
		v.msaa_3d = main.msaa_3d
		v.screen_space_aa = main.screen_space_aa
		v.handle_input_locally = false
		box.add_child(v)
		_views.append(v)
		var w := BattleWorld.new()
		v.add_child(w)
		w.setup(s.args["practice"]["battle"] if k == 0 else s.battle, s.first_info() if k == 0 else s.info)
		_worlds.append(w)
		var d := Director.new()
		d.setup(w)
		d.place(0.0, 0.0)
		_directors.append(d)
		var p := UI.info("Before" if k == 0 else "After", " ", UI.HALYARD if k == 0 else UI.COMPUTER)
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(p)
		_notes.append(p)
	resized.connect(_fit)
	_fit()


func _fit() -> void:
	var m: Vector4 = screen.director.margins
	var open := Rect2(UI.MARGIN, 36, size.x - UI.MARGIN - m.z - UI.MARGIN - 14, size.y - m.w - 46 - 36)
	for k in 2:
		var box := _views[k].get_parent() as Control
		box.position = open.position + Vector2(k * (open.size.x * 0.5 + 4), 0)
		box.size = Vector2(open.size.x * 0.5 - 4, open.size.y)
		_notes[k].position = box.position + Vector2(14, 14)


func refresh(t: float) -> void:
	for k in 2:
		var w := _worlds[k]
		var d := _directors[k]
		var at := minf(t, w.seconds)
		if d.mode != "follow":
			w.show_at(at)
			d.follow(_ship)
			d._blend = 0.0
		# Both cameras move as one: the hand steers the main one.
		if screen.director.mode != "director":
			for v in ["yaw", "pitch"]:
				d._want[v] = screen.director._want[v]
			d._want["dist"] = clampf(screen.director._want["dist"], 20.0, 120.0) * 1.25
		else:
			d._want["dist"] = w.ships[_ship].reach * 5.0
		d.place(at, get_process_delta_time())
		w.fussy = _ship
		w.show_at(at)
		var s := w.ships[_ship]
		_notes[k].get_meta("body").text = BattleWords.condition(s, at) + (". Over at %s" % UI.clock(w.seconds) if t >= w.seconds else "")
		_notes[k].reset_size()
