extends Node
## Every sound effect. Autoload as `Sfx`.
##   Sfx.play("part_seat_m")                       flat, for the interface
##   Sfx.play("gun_l", ship_position, -3.0)        in the world, 3 dB quieter
##   Sfx.play("shield_down", pos, 0, "port side")  the last text goes into the caption
##   var h := Sfx.loop("engine_m_loop", ship_node) follows the node; tune(h, gain, pitch), move(h, pos), stop(h)
## Ids, uses and loudness: audio/README.md

## Plain words for what was just heard, such as "[shield fails, port side]".
signal captioned(text: String)

const Table := preload("res://audio/sound_table.gd")
const Buses := preload("res://audio/audio_buses.gd")
const DIR := "res://assets/audio/sfx/"
const FLAT := 20
const SPACE := 40
const CAPTION_GAP := 2.0
## World sounds sit this far below their files, so a full battle has room to breathe. Decibels.
const WORLD_SEAT := -8.0

## Battle playback speed: 1 normal, 0.25 slow, 4 fast, 0 paused, below 0 rewinding.
## Only world sounds (bus Effects) follow it. The interface never does.
## Set at the very end: nothing may start any more.
var _hushed := false
var time_scale := 1.0: set = set_time_scale
## Multiplies how far world sounds carry. 1 suits battles; use about 0.5 to 2 for other camera scales.
var world_scale := 1.0

class Voice:
	var player: Node  # AudioStreamPlayer or AudioStreamPlayer3D
	var id := ""
	var handle := 0
	var prio := 0
	var world := false
	var looped := false
	var started := 0.0
	var gain := 0.0
	var pitch := 1.0
	var follow: Node3D
	var tied := false  # following, even if the node has since been freed
	var fade_to := 0.0  # seconds a fade-out takes, 0 = not fading
	var fade_left := 0.0

	func busy() -> bool:
		return handle != 0

var _flat: Array[Voice] = []
var _space: Array[Voice] = []
var _holder: Node3D
var _by_handle := {}
var _next := 1
var _clock := 0.0
var _streams := {}
var _to_warm: Array[String] = []
var _last_take := {}
var _last_start := {}
var _said := {}
var _rng := RandomNumberGenerator.new()
var _amb_id := ""
var _amb := 0
var _rewind := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	Buses.ensure()
	_holder = Node3D.new()
	_holder.name = "SfxSpace"
	add_child(_holder)
	for i in FLAT:
		var v := Voice.new()
		v.player = AudioStreamPlayer.new()
		add_child(v.player)
		_flat.append(v)
	_make_space()
	for id in Table.SOUNDS:
		for f in Table.SOUNDS[id].files:
			_to_warm.append(f)
		if Table.SOUNDS[id].has("rev"):
			_to_warm.append(Table.SOUNDS[id].rev)
	_to_warm.reverse()


func _make_space() -> void:
	for i in SPACE:
		var v := Voice.new()
		var p := AudioStreamPlayer3D.new()
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p.attenuation_filter_cutoff_hz = 3500.0  # far blows arrive dull
		p.attenuation_filter_db = -18.0
		p.max_db = 3.0
		p.panning_strength = 0.8
		v.player = p
		_holder.add_child(p)
		_space.append(v)


func has(id: String) -> bool:
	return Table.SOUNDS.has(id)


## Seconds, longest take.
func length(id: String) -> float:
	return Table.SOUNDS[id].len if has(id) else 0.0


## Play once. `pos` is null (flat), a Vector3, or a Node3D to follow. Returns a handle, or 0 if it was not played.
func play(id: String, pos: Variant = null, gain: float = 0.0, detail: String = "") -> int:
	if _hushed:
		return 0
	if not has(id):
		push_warning("No such sound: %s" % id)
		return 0
	var d: Dictionary = Table.SOUNDS[id]
	if d.loop:
		return loop(id, pos, gain, detail)
	var world: bool = d.bus == "Effects"
	if world and time_scale == 0.0:
		return 0
	if not world or time_scale > 0.0:
		_caption(d, pos, detail)
	var file: String = ""
	if world and time_scale < 0.0:
		if not d.has("rev"):
			return 0
		file = d.rev
	var speed := absf(time_scale) if world else 1.0
	if world and speed > 2.0 and d.prio <= 2:
		return 0  # too much at once says nothing
	var gap := 0.03 * maxf(1.0, speed)
	if _clock - _last_start.get(id, -9.0) < gap:
		return 0
	if file == "":
		file = _take(id, d.files)
	var v := _voice_for(id, d, pos)
	if v == null:
		return 0
	_last_start[id] = _clock
	var j: float = d.jitter
	v.pitch = _rng.randf_range(1.0 - j, 1.0 + j)
	v.gain = gain + (_rng.randf_range(-1.0, 0.5) if j > 0.0 else 0.0)
	return _start(v, id, d, file, pos)


## Start something that goes on until stop(). `pos` as in play().
func loop(id: String, pos: Variant = null, gain: float = 0.0, detail: String = "") -> int:
	if not has(id) or not Table.SOUNDS[id].loop:
		push_warning("No such looping sound: %s" % id)
		return 0
	var d: Dictionary = Table.SOUNDS[id]
	_caption(d, pos, detail)
	var v := _voice_for(id, d, pos)
	if v == null:
		return 0
	v.pitch = _rng.randf_range(1.0 - d.jitter, 1.0 + d.jitter)
	v.gain = gain
	var h := _start(v, id, d, d.files[0], pos, _rng.randf() if d.len > 2.5 else 0.0)
	return h


## A beam lance: rise, burn, fall. `seconds` is how long it burns, in battle time.
func beam(size: String, pos: Variant = null, seconds: float = 1.0, gain: float = 0.0) -> void:
	if not has("beam_%s_loop" % size) or time_scale == 0.0:
		return
	if time_scale < 0.0:
		return
	play("beam_%s_rise" % size, pos, gain)
	var h := 0
	var left := seconds
	var rise: float = maxf(0.0, length("beam_%s_rise" % size) - 0.12)
	while left > 0.0:
		await get_tree().process_frame
		if time_scale < 0.0:
			stop(h, 0.05)
			return
		left -= get_process_delta_time() * time_scale
		if h == 0 and seconds - left >= rise and left > 0.0:
			h = loop("beam_%s_loop" % size, pos, gain)
	stop(h, 0.08)
	play("beam_%s_fall" % size, pos, gain)


func move(handle: int, pos: Vector3) -> void:
	var v: Voice = _by_handle.get(handle)
	if v and v.player is AudioStreamPlayer3D:
		v.follow = null
		v.tied = false
		v.player.global_position = pos


## Change a sound that is playing: gain in dB, pitch as a multiple.
func tune(handle: int, gain: float, pitch: float = 1.0) -> void:
	var v: Voice = _by_handle.get(handle)
	if v:
		v.gain = gain
		v.pitch = maxf(pitch, 0.05)
		_apply(v)


func is_on(handle: int) -> bool:
	return _by_handle.has(handle)


func stop(handle: int, fade: float = 0.15) -> void:
	var v: Voice = _by_handle.get(handle)
	if v == null:
		return
	if fade <= 0.0:
		_free(v)
	elif v.fade_to == 0.0:
		v.fade_to = fade
		v.fade_left = fade


## Leave a battle or the map: ends every world sound.
func stop_world(fade: float = 0.3) -> void:
	for v in _flat + _space:
		if v.busy() and v.world:
			stop(v.handle, fade)


## The sound of a place: clear, dust, rocks, ice, giant, wreckfield, yard, or "" for none.
func ambience(place: String, fade: float = 1.5) -> void:
	if place == _amb_id and (place == "" or is_on(_amb)):
		return
	_amb_id = place
	stop(_amb, fade)
	_amb = 0
	if place != "" and has("amb_" + place):
		_amb = loop("amb_" + place)
		var v: Voice = _by_handle.get(_amb)
		if v:
			v.fade_left = -fade  # below zero: rising
			_apply(v)


## Hear the battle through one more wall, for menus over a live battle.
func muffle(on: bool) -> void:
	AudioServer.set_bus_effect_enabled(AudioServer.get_bus_index(&"Effects"), 1, on)


## Master, Music, Effects, Interface or Ambience; amount 0..1 from a slider.
func set_volume(bus: String, amount: float) -> void:
	Buses.set_volume(bus, amount)


func get_volume(bus: String) -> float:
	return Buses.get_volume(bus)


## Only needed when a battle is drawn in its own SubViewport: pass a node inside it. Pass null to go back.
func set_stage(node: Node) -> void:
	for v in _space:
		_free(v)
	if is_instance_valid(_holder):
		var old := _holder.get_parent()
		if old and old.tree_exiting.is_connected(_come_home):
			old.tree_exiting.disconnect(_come_home)
		_holder.reparent(node if node else self, false)
	if node:
		node.tree_exiting.connect(_come_home, CONNECT_ONE_SHOT)


func _come_home() -> void:
	# The stage is being torn down and takes its children along: start afresh at home.
	for v in _space:
		_by_handle.erase(v.handle)
		v.handle = 0
	_space.clear()
	_holder = Node3D.new()
	_holder.name = "SfxSpace"
	add_child(_holder)
	_make_space()


func set_time_scale(s: float) -> void:
	if is_equal_approx(s, time_scale):
		return
	var turned := (s < 0.0) != (time_scale < 0.0)
	time_scale = s
	for v in _flat + _space:
		if v.busy() and v.world:
			if turned and not v.looped:
				stop(v.handle, 0.08)  # it belongs to the other direction
			_apply(v)
	if s < 0.0 and not is_on(_rewind):
		_rewind = loop("rewind_loop")
	elif s >= 0.0 and _rewind:
		stop(_rewind, 0.12)
		_rewind = 0
	if _rewind:
		tune(_rewind, 0.0, clampf(pow(-s, 0.4), 0.6, 1.8))


# ---- inside -------------------------------------------------------------
func _process(delta: float) -> void:
	_clock += delta
	for i in mini(3, _to_warm.size()):
		_stream(_to_warm.pop_back())
	for v in _flat:
		_tend(v, delta)
	for v in _space:
		_tend(v, delta)


func _exit_tree() -> void:
	hush()


## Silence at once, and every sound let go. For the end of the program.
func hush() -> void:
	_hushed = true
	set_process(false)
	for v in _flat + _space:
		if is_instance_valid(v.player):
			v.player.stop()
			v.player.stream = null


func _tend(v: Voice, delta: float) -> void:
	if v.handle == 0:
		return
	if not v.player.playing and not v.player.stream_paused:
		_free(v)
		return
	if v.tied:
		if is_instance_valid(v.follow) and v.follow.is_inside_tree():
			v.player.global_position = v.follow.global_position
		else:
			v.tied = false
			v.follow = null
			if v.looped:
				stop(v.handle, 0.2)
	if v.fade_to > 0.0:
		v.fade_left -= delta
		if v.fade_left <= 0.0:
			_free(v)
		else:
			_apply(v)
	elif v.fade_left < 0.0:
		v.fade_left = minf(0.0, v.fade_left + delta)
		_apply(v)


func _take(id: String, files: Array) -> String:
	if files.size() == 1:
		return files[0]
	var k := _rng.randi_range(0, files.size() - 2)
	if k >= _last_take.get(id, -1) and _last_take.has(id):
		k += 1
	_last_take[id] = k
	return files[k]


func _stream(file: String) -> AudioStream:
	if not _streams.has(file):
		var s := load(DIR + file + ".ogg") as AudioStream
		if s == null:
			push_warning("Missing sound file: %s" % file)
		_streams[file] = s
	return _streams[file]


func _voice_for(id: String, d: Dictionary, pos: Variant) -> Voice:
	var in_world := pos != null and _camera() != null
	var pool := _space if in_world else _flat
	# Never more than this many of one sound: the oldest makes way.
	var same := 0
	var oldest: Voice = null
	for list: Array[Voice] in [_flat, _space]:
		for v in list:
			if v.handle and v.id == id and v.fade_to == 0.0:
				same += 1
				if oldest == null or v.started < oldest.started:
					oldest = v
	if same >= d.voices:
		if oldest.looped:
			return null  # a running loop is not stolen by its twin
		_free(oldest)
	for v in pool:
		if v.handle == 0:
			return v
	# Full: take the least important, oldest first, never something that matters more.
	var worst: Voice = null
	for v in pool:
		if v.looped and v.fade_to == 0.0:
			continue
		if worst == null or v.prio < worst.prio or (v.prio == worst.prio and v.started < worst.started):
			worst = v
	if worst == null or worst.prio > d.prio:
		return null
	_free(worst)
	return worst


func _start(v: Voice, id: String, d: Dictionary, file: String, pos: Variant, from: float = 0.0) -> int:
	var s := _stream(file)
	if s == null:
		return 0
	if d.loop and s is AudioStreamOggVorbis:
		s.loop = true
	v.id = id
	v.prio = d.prio
	v.world = d.bus == "Effects"
	v.looped = d.loop
	v.started = _clock
	v.fade_to = 0.0
	v.fade_left = 0.0
	v.follow = null
	v.tied = false
	v.handle = _next
	_next += 1
	_by_handle[v.handle] = v
	v.player.stream = s
	v.player.bus = d.bus
	if v.player is AudioStreamPlayer3D:
		var reach: float = maxf(float(d.reach), 20.0) * world_scale
		v.player.unit_size = reach
		v.player.max_distance = reach * 16.0
		if pos is Node3D:
			v.follow = pos
			v.tied = true
			v.player.global_position = pos.global_position
		else:
			v.player.global_position = pos
	_apply(v)
	v.player.play(from * s.get_length())
	return v.handle


func _apply(v: Voice) -> void:
	var db := v.gain
	var pitch := v.pitch
	var hold := false
	if v.world:
		db += WORLD_SEAT
		var a := absf(time_scale)
		hold = a == 0.0
		if a > 0.0 and a != 1.0:
			pitch *= clampf(pow(a, 0.3), 0.6, 1.5)
			db -= maxf(0.0, log(a) / log(2.0)) * 1.5
		if time_scale < 0.0:
			pitch *= 0.85 if v.looped else 1.0
	if v.fade_to > 0.0:
		db += linear_to_db(clampf(v.fade_left / v.fade_to, 0.0001, 1.0))
	elif v.fade_left < 0.0:
		db += maxf(-60.0, v.fade_left * 20.0)
	v.player.volume_db = db
	v.player.pitch_scale = pitch
	if v.player.stream_paused != hold:
		v.player.stream_paused = hold


func _free(v: Voice) -> void:
	if v.handle == 0:
		return
	_by_handle.erase(v.handle)
	v.handle = 0
	v.follow = null
	v.tied = false
	v.player.stream_paused = false
	v.player.stop()


func _camera() -> Camera3D:
	return _holder.get_viewport().get_camera_3d() if is_instance_valid(_holder) and _holder.is_inside_tree() else null


func _caption(d: Dictionary, pos: Variant, detail: String) -> void:
	if d.cap == "":
		return
	var at := detail
	if at == "" and pos != null and d.cap.contains("{at}"):
		var cam := _camera()
		if cam:
			var p: Vector3 = pos.global_position if pos is Node3D else pos
			var rel := cam.global_transform.affine_inverse() * p
			if absf(rel.x) > absf(rel.z) * 0.35:
				at = "to the left" if rel.x < 0.0 else "to the right"
	var text: String = d.cap.replace("{at}", ", " + at if at != "" else "")
	if _clock - _said.get(text, -99.0) < CAPTION_GAP:
		return
	_said[text] = _clock
	captioned.emit(text)
