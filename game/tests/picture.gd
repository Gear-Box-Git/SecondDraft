extends RefCounted
## Picture settings and "Measure speed". Part of tools/smoke.sh; SMOKE=picture runs it alone.

var s: Node


func run(smoke: Node) -> void:
	s = smoke
	var was := Settings.values.duplicate()
	for q: String in Settings.QUALITY:
		Settings.set_v("video/quality", q)
		for k: String in Settings.QUALITY[q]:
			s.ok(Settings.get_v(k) == Settings.QUALITY[q][k], "%s sets %s" % [q, k])
	Settings.set_v("video/glow", false)
	s.ok(Settings.get_v("video/quality") == "own", "a change of one's own is called that")
	Settings.set_v("video/glow", true)
	s.ok(Settings.get_v("video/quality") == "high", "and changing it back finds the quality again")
	await _screen()
	_guesses()
	_sums()
	await _battle()
	Settings.set_v("video/quality", "high")
	for k: String in was:
		Settings.set_v(k, was[k])


func _screen() -> void:
	await App.go("settings", {"tab": "video"})
	var page := App.screen
	var rows: int = page._list.get_child_count()
	Settings.set_v("video/quality", "medium")
	page._again()
	await s.dev.frames(3)
	s.ok(page._list.get_child_count() == rows, "the page is shown anew")
	Settings.set_v("video/readout", true)
	await s.dev.frames(4)
	s.ok(Settings._readout != null, "the readout comes")
	Settings.set_v("video/readout", false)
	await s.dev.frames(1)
	s.ok(Settings._readout == null, "and goes")


func _guesses() -> void:
	var hd := Vector2i(1920, 1080)
	var uhd := Vector2i(3840, 2160)
	var gpu := RenderingDevice.DEVICE_TYPE_DISCRETE_GPU
	var chip := RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU
	s.ok(Settings.guess_quality(gpu, false, hd) == ["high", 1.0], "a graphics card gets High")
	s.ok(Settings.guess_quality(gpu, false, uhd)[1] < 1.0, "and fewer pixels on a very large screen")
	s.ok(Settings.guess_quality(chip, false, hd)[0] == "medium", "a laptop chip gets Medium")
	s.ok(Settings.guess_quality(chip, true, hd)[0] == "low", "and Low when Vulkan will not start")
	s.ok(Settings.guess_quality(RenderingDevice.DEVICE_TYPE_CPU, false, hd)[0] == "low", "no card at all gets Low")


func _sums() -> void:
	var speed: GDScript = load("res://screens/speed/speed.gd")
	var took := PackedFloat32Array()
	took.resize(200)
	took.fill(10.0)
	took[50] = 40.0
	took[150] = 60.0
	var f: Dictionary = speed.figures(took, PackedFloat32Array([4.0]), PackedFloat32Array([8.0]), PackedInt32Array([300, 500]))
	s.ok(is_equal_approx(f["ms"], 10.4) and is_equal_approx(f["slow_ms"], 50.0) and f["calls"] == 400 and f["calls_most"] == 500, "averages and the slowest hundredth: %s" % f)
	f.merge({"quality": "high", "sharpness": 1.0})
	s.ok(speed.verdict(f)[2] == "medium" and "graphics card" in speed.verdict(f)[1], "a dip suggests Medium")
	f["slow_fps"] = 61.0
	s.ok(speed.verdict(f)[2] == "", "fast enough suggests nothing")


## The battle is the promised one, and Low draws less of it without error.
func _battle() -> void:
	var speed: GDScript = load("res://screens/speed/speed.gd")
	var b := await Core.run_battle(speed.fleet())
	s.ok(b != null, "the measured battle runs: " + Core.error)
	if b == null: return
	var most := 0
	var at := 0.0
	var line := []
	for i in 40:
		var t: float = speed.FROM + speed.LASTS * i / 40.0
		var f := b.fighters_at(t)
		var up := 0
		for k in f.size() / 8:
			if f[k * 8 + 6] > 0.5 and f[k * 8 + 7] > 0.5: up += 1
		var rows := b.ships_at(t)
		var whole := 0
		for k in rows.size() / SdBattle.SHIP:
			if rows[k * SdBattle.SHIP + 14] < 3: whole += 1
		line.append("%d+%d" % [whole, up])
		if up > most:
			most = up
			at = t
	if OS.get_environment("LOUD") != "":
		print(" ".join(line), "  ", Core.info(b)["seconds"], " s")
	var n: int = b.fighters_at(speed.FROM).size() / 8
	s.ok(Core.info(b)["ships"].size() == 12 and n == 40, "12 ships and 40 fighters (%d)" % n)
	s.ok(most >= 36, "nearly all in the air at once: %d at %.0f s" % [most, at])
	for q in ["low", "high"]:
		Settings.set_v("video/quality", q)
		await App.go("battle", {"setup": speed.fleet(), "battle": b, "purpose": "skirmish", "at": at})
		App.screen.seek(at + 8.0)
		await s.dev.frames(2)
		s.ok(App.screen.world._lights.size() == (2 if q == "low" else 6), "%s has its number of lights" % q)
	await App.go("speed")
	s.ok(App.screen.playing, "the measured battle plays")
	App.screen.t = speed.FROM
	await s.dev.frames(12)
	var players := FileAccess.get_file_as_string("user://speed.txt") if FileAccess.file_exists("user://speed.txt") else "none"
	App.screen._finish()
	s.ok(players == (FileAccess.get_file_as_string("user://speed.txt") if FileAccess.file_exists("user://speed.txt") else "none") and FileAccess.file_exists(Saves.dir + "/speed.txt"), "a test leaves the player's own figures alone")
	await s.dev.frames(2)
	s.ok(App.screen.result["pictures"] > 5 and App.screen.first_focus() != null, "and ends in a result")
