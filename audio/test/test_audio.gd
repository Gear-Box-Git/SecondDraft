extends Node3D
## See run.sh.
var bad := 0
var heard: Array[String] = []
var tap: AudioEffectCapture
var tape := PackedVector2Array()
var taping := false


func ok(good: bool, what: String) -> void:
	print(("ok    " if good else "FAIL  ") + what)
	if not good:
		bad += 1


func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func busy() -> Array:
	return (Sfx._flat + Sfx._space).filter(func(v): return v.handle != 0)


func _process(_d: float) -> void:
	if tap:
		var got := tap.get_buffer(tap.get_frames_available())
		if taping:
			tape.append_array(got)


func _ready() -> void:
	Sfx.captioned.connect(func(t): heard.append(t))
	var cam := Camera3D.new()
	add_child(cam)
	cam.current = true
	tap = AudioEffectCapture.new()
	tap.buffer_length = 2.0
	AudioServer.add_bus_effect(0, tap)
	await wait(0.2)

	loops_join()
	await sounds()
	await limits()
	await time()
	await places(cam)
	await score()
	await a_fight()

	Sfx.stop_world(0.0)
	Music.stop(0.05)
	await wait(0.3)
	print("ALL GOOD" if bad == 0 else "%d FAILED" % bad)
	get_tree().quit(1 if bad else 0)


## Mix each looping file through Godot's own player, past its end: the second pass must match the first.
func loops_join() -> void:
	var worst := 0.0
	var worst_id := ""
	var n_checked := 0
	var files := []
	for id in Sfx.Table.SOUNDS:
		if Sfx.Table.SOUNDS[id].loop:
			files.append("res://assets/audio/sfx/" + Sfx.Table.SOUNDS[id].files[0] + ".ogg")
	for c in Music.Table.CUES:
		if Music.Table.CUES[c].loop:
			for s in Music.Table.CUES[c].stems:
				files.append("res://assets/audio/music/" + s + ".ogg")
	var rate := AudioServer.get_mix_rate()
	for f in files:
		var s: AudioStreamOggVorbis = load(f)
		s.loop = true
		var n := roundi(s.get_length() * rate)
		var pb := s.instantiate_playback()
		pb.start(0.0)
		var first := pb.mix_audio(1.0, 4096)
		pb.seek(maxf(0.0, (n - 8192) / rate))
		var skip := 8192 if n > 8192 else 0
		var across := pb.mix_audio(1.0, skip + 4096)
		# A seek lands a few samples off; find by how many, then compare properly.
		var best := 9.0
		for sh in range(-200, 201):
			var e := 0.0
			var p := 0.000001
			for i in range(400, 2400, 40):
				e += (first[i] - across[skip + i + sh]).length_squared()
				p += first[i].length_squared()
			if e / p < best:
				best = e / p
		best = sqrt(best)
		n_checked += 1
		if best > worst:
			worst = best
			worst_id = f.get_file()
	ok(worst < 0.05, "%d loops come round to their own start in Godot (worst mismatch %.4f, %s)" % [n_checked, worst, worst_id])


func sounds() -> void:
	var silent := []
	for id in Sfx.Table.SOUNDS:
		var d: Dictionary = Sfx.Table.SOUNDS[id]
		var h: int = Sfx.play(id, Vector3(5, 0, -20) if d.bus == "Effects" else null)
		if h == 0 or not Sfx.is_on(h):
			silent.append(id)
		for f in d.files + ([d.rev] if d.has("rev") else []):
			if Sfx._stream(f) == null:
				silent.append(f)
		Sfx.stop(h, 0.0)
	ok(silent.is_empty(), "all %d ids start and every file loads %s" % [Sfx.Table.SOUNDS.size(), silent])
	await wait(0.1)
	ok(busy().is_empty(), "nothing left running")


func limits() -> void:
	Sfx._said.clear()
	for i in 12:
		Sfx.play("gun_s", Vector3(i, 0, -30))
		await wait(0.04)
	var n := busy().filter(func(v): return v.id == "gun_s").size()
	ok(n == Sfx.Table.SOUNDS.gun_s.voices, "voice limit holds (%d gun_s at once)" % n)
	Sfx.stop_world(0.0)
	var a := []
	for i in 6:
		await wait(0.04)
		var h: int = Sfx.play("hit_hull")
		for v in busy():
			if v.handle == h:
				a.append(v.player.stream)
	var twice := false
	for i in range(1, a.size()):
		twice = twice or a[i] == a[i - 1]
	ok(not twice and a.size() == 6, "never the same take twice running")
	Sfx.stop_world(0.0)
	# Fill the pool with small things; something that matters must still get in.
	var hs := []
	for id in Sfx.Table.SOUNDS:
		var d: Dictionary = Sfx.Table.SOUNDS[id]
		if d.bus == "Effects" and not d.loop and d.prio < 9:
			for k in d.voices:
				Sfx._last_start.erase(id)
				hs.append(Sfx.play(id, Vector3(0, 0, -9)))
	ok(busy().size() <= Sfx.SPACE + Sfx.FLAT, "pool is bounded (%d asked, %d playing)" % [hs.size(), busy().size()])
	ok(Sfx.play("breakup_l", Vector3.ZERO) != 0, "an important sound gets in when the pool is full")
	Sfx.stop_world(0.0)


func time() -> void:
	var h: int = Sfx.loop("engine_m_loop", Vector3(0, 0, -10))
	await wait(0.1)
	Sfx.time_scale = 0.0
	ok(Sfx.is_on(h) and Sfx.play("gun_m") == 0 and Sfx.play("click") != 0, "paused: world held, interface not")
	ok(busy().any(func(v): return v.handle == h and v.player.stream_paused), "paused: loops wait")
	Sfx.time_scale = 1.0
	Sfx.tune(h, 0.0, 1.0)
	var p1: float = Sfx._by_handle[h].player.pitch_scale
	Sfx.time_scale = 4.0
	var p4: float = Sfx._by_handle[h].player.pitch_scale
	Sfx.time_scale = 0.25
	var ps: float = Sfx._by_handle[h].player.pitch_scale
	ok(ps < p1 and p1 < p4 and not Sfx._by_handle[h].player.stream_paused, "speed bends pitch (%.2f, %.2f, %.2f)" % [ps, p1, p4])
	Sfx.time_scale = 4.0
	await wait(0.2)
	ok(Sfx.play("miss") == 0 and Sfx.play("breach") != 0, "fast: small sounds step aside")
	heard.clear()
	Sfx.time_scale = -1.0
	await wait(0.2)
	var g: int = Sfx.play("ammo_explosion_l", Vector3(0, 0, -9))
	ok(g != 0 and Sfx._by_handle[g].player.stream == Sfx._stream("ammo_explosion_l_rev"), "rewind: backwards take")
	ok(Sfx.is_on(Sfx._rewind) and heard.is_empty(), "rewind: its own loop, no captions")
	Sfx.time_scale = 1.0
	await wait(0.3)
	ok(busy().all(func(v): return v.id != "rewind_loop"), "rewind loop ends")
	Sfx.beam("m", Vector3(0, 0, -9), 0.8)
	await wait(0.6)
	ok(busy().any(func(v): return v.id == "beam_m_loop"), "beam burns")
	await wait(0.6)
	ok(not busy().any(func(v): return v.id == "beam_m_loop"), "beam ends")
	Sfx.stop_world(0.0)


func places(cam: Camera3D) -> void:
	heard.clear()
	Sfx._said.clear()
	Sfx.play("shield_down", Vector3(-30, 0, -5), 0.0, "port side")
	Sfx.play("breach", Vector3(-30, 0, -5))
	Sfx.play("breach", Vector3(-30, 0, -5))
	Sfx.play("weapon_silent")
	ok(heard == (["[shield fails, port side]", "[hull torn open, to the left]", "[weapon falls silent]"] as Array[String]), "captions: %s" % [heard])
	var n := Node3D.new()
	add_child(n)
	var h: int = Sfx.loop("engine_s_loop", n)
	n.position = Vector3(40, 0, 0)
	await wait(0.1)
	ok(Sfx._by_handle[h].player.global_position.is_equal_approx(n.position), "follows a node")
	n.queue_free()
	await wait(0.5)
	ok(not Sfx.is_on(h), "stops when its node is gone")
	var vp := SubViewport.new()
	add_child(vp)
	Sfx.set_stage(vp)
	Sfx.play("gun_l", Vector3.ZERO)
	await wait(0.1)
	vp.queue_free()
	await wait(0.1)
	ok(Sfx.play("gun_l", Vector3(0, 0, -9)) != 0 and Sfx._holder.is_inside_tree(), "survives its stage being freed")
	Sfx.ambience("ice")
	await wait(0.2)
	Sfx.ambience("dust")
	await wait(1.8)
	var amb := busy().filter(func(v): return v.id.begins_with("amb_"))
	ok(amb.size() == 1 and amb[0].id == "amb_dust", "one place at a time")
	Sfx.ambience("", 0.1)
	Sfx.set_volume("Music", 0.5)
	ok(is_equal_approx(Sfx.get_volume("Music"), 0.5), "volumes read back")
	Sfx.set_volume("Music", 1.0)
	cam.position = Vector3.ZERO
	Sfx.stop_world(0.0)


func score() -> void:
	Music.play("menu")
	await wait(1.4)
	ok(Music.current() == "menu" and Music._decks[Music._on].player.playing, "menu plays")
	var t0: float = Music._decks[Music._on].player.get_playback_position()
	var got := [-1.0]
	var old = Music._decks[Music._on]
	var f := func(_c): got[0] = old.player.get_playback_position() + AudioServer.get_time_since_last_mix()
	Music.changed.connect(f)
	Music.play("yard")
	await wait(1.1)
	var beat := 60.0 / 72.0
	var off: float = absf(got[0] / beat - roundf(got[0] / beat)) * beat
	ok(got[0] > t0 and off < 0.05, "change lands on the beat (%.0f ms out)" % (off * 1000))
	await wait(3.5)
	ok(not old.player.playing, "the old cue has gone")
	Music.changed.disconnect(f)
	await wait(3.0)
	Music.play("menu")
	await wait(1.0)
	Music.play("yard")
	await wait(1.0)
	ok(Music._decks[Music._on].player.get_playback_position() > 5.0, "picks up where it left off")
	Music.play("battle")
	Music.intensity(0.0)
	Music.colour(1.0, 0.0)
	await wait(7.0)
	var s = Music._decks[Music._on].sync
	var lv := range(5).map(func(i): return s.get_sync_stream_volume(i))
	ok(lv[0] == 0.0 and lv[1] == -60.0 and lv[2] == -60.0 and lv[3] > -8.0 and lv[4] == -60.0, "calm battle, Halyard: %s" % [lv])
	Music.intensity(1.0)
	Music.colour(0.0, 1.0)
	await wait(5.5)
	lv = range(5).map(func(i): return s.get_sync_stream_volume(i))
	ok(lv[1] > -0.1 and lv[2] > -0.1 and lv[3] == -60.0 and lv[4] > -0.1, "full battle, Ember: %s" % [lv])
	Music.play("victory")
	await wait(1.0)
	var fin := [""]
	Music.finished.connect(func(c): fin[0] = c)
	Music._decks[Music._on].player.seek(Music.Table.CUES.victory.length - 0.5)
	await wait(1.5)
	ok(fin[0] == "victory" and Music.current() == "rewind", "victory ends and the aftermath follows")
	Music.play("battle")
	await wait(4.0)


## Half a minute of a heavy six-a-side battle, recorded off the Master bus.
func a_fight() -> void:
	Music.intensity(1.0)
	Music.colour(0.5, 0.5)
	Sfx.ambience("dust")
	var ships := []
	for i in 12:
		var n := Node3D.new()
		add_child(n)
		n.position = Vector3(randf_range(-90, 90), randf_range(-30, 30), randf_range(-160, -30))
		ships.append(n)
		Sfx.loop(["engine_s_loop", "engine_m_loop", "engine_l_loop"][i % 3], n, -4.0)
	var common := ["gun_s", "gun_m", "gun_l", "rail_m", "rail_l", "pd_burst", "flak", "missile_m", "missile_l", "torpedo", "hit_shield", "hit_armour", "hit_hull", "hit_missile", "miss"]
	var rare := ["breach", "shield_down", "power_short", "ammo_explosion_m", "ammo_explosion_l", "breakup_m", "breakup_l", "computer_lost", "room_lost", "mount_lost"]
	taping = true
	var t := 0.0
	var worst := 0.0
	var asked := 0
	while t < 25.0:
		# Twelve seconds of far too much, then a fight at a likely pace.
		for k in (2 if t < 12.0 else (1 if randf() < 0.35 else 0)):
			Sfx.play(common.pick_random(), ships.pick_random())
			asked += 1
		if randf() < (0.06 if t < 12.0 else 0.025):
			Sfx.play(rare.pick_random(), ships.pick_random())
		var u := Time.get_ticks_usec()
		Sfx._process(0.0)
		worst = maxf(worst, (Time.get_ticks_usec() - u) / 1000.0)
		await wait(0.06)
		t += 0.06
	taping = false
	var peak := 0.0
	for v in tape:
		peak = maxf(peak, maxf(absf(v.x), absf(v.y)))
	ok(peak > 0.2 and peak <= 0.9, "a heavy battle does not clip: %d sounds asked for, peak %.2f dBFS, %.1f s recorded, slowest Sfx frame %.2f ms" % [asked, linear_to_db(peak), tape.size() / AudioServer.get_mix_rate(), worst])
	var path := OS.get_environment("OUT")
	if path != "":
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_buffer(tape.to_byte_array())
