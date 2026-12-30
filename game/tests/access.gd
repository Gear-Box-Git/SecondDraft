extends Node
## Colours, side marks and flashing, for people who see them differently. SMOKE=access runs it alone.
## What the finished picture does with "Less flashing" is measured from drawn pictures by tools/flashes.sh; here is what is sent to it.

var smoke: Node
var dev: Node

## How each kind of colour blindness sees light: Machado, Oliveira and Fernandes 2009, at full strength. Rows of a matrix on linear RGB.
const EYES := {
	"usual": [[1, 0, 0], [0, 1, 0], [0, 0, 1]],
	"protan (red)": [[0.152286, 1.052583, -0.204868], [0.114503, 0.786281, 0.099216], [-0.003882, -0.048116, 1.051998]],
	"deutan (green)": [[0.367322, 0.860646, -0.227968], [0.280085, 0.672501, 0.047413], [-0.011820, 0.042940, 0.968881]],
	"tritan (blue)": [[1.255528, -0.076749, -0.178779], [-0.078411, 0.930809, 0.147602], [0.004733, 0.691367, 0.303900]]}
## Two colours this far apart (CIE 1976) are told apart at a glance; 2 is about the least that can be seen side by side.
const APART := 30.0
## Which icons may be painted in the good colour and which in the bad: never the same one in both.
const GOOD_ICONS := ["ok", "better", "star", "plus"]
const BAD_ICONS := ["stop", "warn", "worse", "close"]


func ok(good: bool, what: String) -> void:
	smoke.ok(good, what)


func run() -> void:
	var was := Settings.values.duplicate()
	Saves.profile["seen"] = {"designer": true, "ammo": true, "computer": true, "core": true, "suggest": true}
	await _palettes()
	await _good_and_bad()
	await _marks()
	await _flashing()
	await _movement()
	for k: String in was:
		Settings.set_v(k, was[k])
	await App.home()


# ---- colours ----

static func seen_as(c: Color, eye: String) -> Vector3:
	var l := c.srgb_to_linear()
	var m: Array = EYES[eye]
	var o := []
	for r: Array in m:
		o.append(clampf(r[0] * l.r + r[1] * l.g + r[2] * l.b, 0.0, 1.0))
	var f := func(x: float) -> float: return pow(x, 1.0 / 3.0) if x > 0.008856 else 7.787 * x + 16.0 / 116.0
	var x: float = f.call((0.4124 * o[0] + 0.3576 * o[1] + 0.1805 * o[2]) / 0.9505)
	var y: float = f.call(0.2126 * o[0] + 0.7152 * o[1] + 0.0722 * o[2])
	var z: float = f.call((0.0193 * o[0] + 0.1192 * o[1] + 0.9505 * o[2]) / 1.089)
	return Vector3(116.0 * y - 16.0, 500.0 * (x - y), 200.0 * (y - z))


static func brightness(c: Color) -> float:
	var l := c.srgb_to_linear()
	return 0.2126 * l.r + 0.7152 * l.g + 0.0722 * l.b


func _palettes() -> void:
	for p in ["standard", "blue_yellow", "high_contrast"]:
		Settings.set_v("access/palette", p)
		for eye: String in EYES:
			for pair: Array in [["good and bad", UI.GOOD, UI.BAD], ["fits and does not", UI.FIT, UI.NOFIT], ["Halyard and Ember", UI.HALYARD, UI.EMBER]]:
				var d := seen_as(pair[1], eye).distance_to(seen_as(pair[2], eye))
				ok(d >= APART, "%s, %s eyes: %s are %.0f apart" % [p, eye, pair[0], d])
		for c: Array in [["good", UI.GOOD], ["bad", UI.BAD], ["dim words", UI.DIM]]:
			var k := (brightness(c[1]) + 0.05) / (brightness(UI.PANEL) + 0.05)
			ok(k >= 4.5, "%s: %s can be read on a panel: %.1f to 1" % [p, c[0], k])


## On every page of the smaller modes, in every palette: whatever is good or bad by colour is also so by shape.
func _good_and_bad() -> void:
	ok(not GOOD_ICONS.any(func(i: String) -> bool: return i in BAD_ICONS), "no icon means both")
	for p in ["standard", "blue_yellow", "high_contrast"]:
		Settings.set_v("access/palette", p)
		var found := [0, 0]
		await App.go("challenges", {"id": "first_coat", "answer": true})
		await dev.frames(2)
		var s: Screen = App.screen
		s.mine.clear()
		s.mine.add(Core.stock_designs().filter(func(x: Dictionary) -> bool: return x["design"]["hull"] == "destroyer_lark")[0]["design"])
		await dev.frames(2)
		_shapes("a fleet that may not go", p, found)
		s.mine.clear()
		s.mine.add(FleetDraw.one("corvette_dart", "balanced", 5, s.desk.rules[0]))
		await dev.frames(2)
		_shapes("a fleet that may", p, found)
		s._report({"won": true, "medal": "silver", "before": "none", "secs": 60.0, "scrap": 600, "lost": 0, "hull": 0.6, "lines": [["bronze", "Win", true], ["silver", "Finish with at least 50% of your hull left", true], ["gold", "Win within 0:55", false]]})
		await dev.frames(2)
		_shapes("a result", p, found)
		UI.close_sheets()
		UI.toast("Kept.", "good")
		UI.toast("Not kept.", "bad")
		await dev.frames(1)
		_shapes("toasts", p, found)
		UI.clear_toasts()
		await App.go("designer", {"design": Core.new_design("Bare", "destroyer_lark")})
		await dev.frames(3)
		_shapes("an unfinished drawing", p, found)
		ok(found[0] >= 6 and found[1] >= 4, "%s: marks of both kinds were seen: %s" % [p, found])
	Settings.set_v("access/palette", "standard")


func _shapes(what: String, palette: String, found: Array) -> void:
	for i: Icon in get_tree().root.find_children("*", "Control", true, false).filter(func(c: Node) -> bool: return c is Icon and c.is_visible_in_tree()):
		if i.color == UI.GOOD and i.color == UI.COMPUTER:
			found[0] += int(i.icon in GOOD_ICONS) # green is also the computers' own, and that of hints
			ok(i.icon not in BAD_ICONS, "%s, %s: nothing bad is said in green: %s" % [what, palette, i.icon])
		elif i.color == UI.GOOD:
			found[0] += 1
			ok(i.icon in GOOD_ICONS, "%s, %s: \"%s\" in the good colour is a good shape" % [what, palette, i.icon])
		elif i.color == UI.BAD and i.color != UI.EMBER:
			found[1] += 1
			ok(i.icon in BAD_ICONS, "%s, %s: \"%s\" in the bad colour is a bad shape" % [what, palette, i.icon])
		elif i.color == UI.BAD:
			found[1] += 1 # orange is also Ember's own, which any icon of theirs may wear
			ok(i.icon not in ["ok", "better"], "%s, %s: nothing good is said in orange: %s" % [what, palette, i.icon])


# ---- marks ----

func _marks() -> void:
	# The two shapes, painted in one colour and as small as a ship's tag has them, share little more than half of what either covers.
	for px: float in [10.0, 15.0, 20.0]:
		var a := SideMark.shape(Vector2.ZERO, px, false)
		var b := SideMark.shape(Vector2.ZERO, px, true)
		var both := 0.0
		for p in Geometry2D.intersect_polygons(a, b): both += _area(p)
		var either := _area(a) + _area(b) - both
		ok(both / either < 0.62, "at %d the square and the wedge cover the same %.0f%%" % [px, 100.0 * both / either])
	var fleet := Core.stock_designs()
	for on: bool in [true, false]:
		Settings.set_v("access/marks", on)
		await App.go("skirmish")
		await dev.frames(2)
		_sides("skirmish", on, 1)
		await App.go("duel")
		App.screen.bout["fleets"] = [{"name": "", "ships": [{"name": "A", "design": fleet[0]["design"], "id": ""}]}, {"name": "", "ships": [{"name": "B", "design": fleet[1]["design"], "id": ""}]}]
		App.screen._show("reveal")
		await dev.frames(2)
		_sides("both fleets of a duel", on, 1)
		await App.home()
		await App.go("battle", {"setup": smoke.setup(), "purpose": "skirmish"})
		await dev.frames(2)
		_sides("a battle", on, 1)
		App.screen.finish()
		await dev.frames(2)
		await dev.step("push Ships")
		_sides("its result", on, 3) # a heading and two ships each
		# Turned over while the page is open.
		Settings.set_v("access/marks", not on)
		await dev.frames(1)
		_sides("the same page after the setting was changed", not on, 3)
	Settings.set_v("access/marks", true)


static func _area(p: PackedVector2Array) -> float:
	var a := 0.0
	for i in p.size(): a += p[i].cross(p[(i + 1) % p.size()])
	return absf(a) / 2.0


func _sides(what: String, on: bool, least: int) -> void:
	var n := [0, 0]
	for m in App.screen.find_children("*", "Control", true, false):
		if m is SideMark and m.is_visible_in_tree(): n[int(m.ember)] += 1
	ok(n[0] >= least and n[1] >= least if on else n == [0, 0], "%s with marks %s: %d squares and %d wedges" % [what, "on" if on else "off", n[0], n[1]])


# ---- flashing ----

## The lamps of a large battle, thirty times a second for ten seconds: how much light comes on from one picture to the next.
func _flashing() -> void:
	var b := await Core.run_battle(load("res://screens/speed/speed.gd").fleet())
	var got := {}
	for on: bool in [false, true]:
		Settings.set_v("access/reduced_flashing", on)
		await App.go("battle", {"setup": Core.info(b)["setup"], "battle": b, "purpose": "replay"})
		var s: Screen = App.screen
		s.hold()
		var before := 0.0
		var jump := 0.0
		var up := 0.0
		var most := 0.0
		for i in 300:
			s.t = 12.0 + i / 30.0
			s._look(1.0 / 30.0)
			var sum := 0.0
			for l in s.world._lights:
				if l.visible:
					sum += l.light_energy
					most = maxf(most, l.light_energy)
			if i > 0:
				up += maxf(0.0, sum - before)
				jump = maxf(jump, sum - before)
			before = sum
		got[on] = {"up": up / 10.0, "jump": jump, "most": most}
		for n in ["puffs", "shells", "streaks"]:
			var m: ShaderMaterial = s.world.get_node(n).material_override
			ok(m.get_shader_parameter("flash") == (0.0 if on else 1.0), "%s are told of it: %s" % [n, on])
	ok(got[true]["up"] < got[false]["up"] * 0.2, "lamps flare up less than a fifth as much: %.1f a second against %.1f" % [got[true]["up"], got[false]["up"]])
	ok(got[true]["jump"] < got[false]["jump"] * 0.2, "and the hardest flash is less than a fifth: %.1f against %.1f" % [got[true]["jump"], got[false]["jump"]])
	# Turned on in the middle of a battle.
	Settings.set_v("access/reduced_flashing", false)
	App.screen._look(0.0)
	Settings.set_v("access/reduced_flashing", true)
	ok(App.screen.world._calm, "it works at once, without leaving the battle")
	# A fire's lamp stands still, however the fire flickers.
	var steady := {}
	for i in 30: steady[BattleWorld.soft_light(2.2 + 0.7 * sin(i * 0.6) + 0.4 * sin(i), 13.0)] = true
	ok(steady.size() == 1, "a fire glows and does not flicker")
	Settings.set_v("access/reduced_flashing", false)


# ---- less movement ----

func _movement() -> void:
	for on: bool in [false, true]:
		Settings.set_v("access/reduced_motion", on)
		var said := "with less movement" if on else "as usual"
		# The front page's ship drifts.
		await App.home()
		var rig: Node3D = App.screen._rig
		var at := rig.transform
		for i in 20: App.screen._process(0.1)
		ok(rig.transform.is_equal_approx(at) == on, "%s the ship on the front page %s" % [said, "stands still" if on else "drifts"])
		# Ships in a line-up breathe, and glide when they change places.
		await App.go("skirmish")
		var line: FleetLineup = App.screen.desk.lineup
		if line._models.is_empty():
			App.screen.desk.draw_new([0])
			await get_tree().process_frame
			await get_tree().process_frame
		ok(not line._models.is_empty(), "there are ships in the line-up")
		if line._models.is_empty():
			continue
		for i in 60: line._pose(0.1) # everyone in place
		var m: Dictionary = line._models.values()[0]
		at = m["node"].transform
		line._t += 2.0
		line._pose(0.02)
		ok(m["node"].transform.is_equal_approx(at) == on, "%s ships in a line-up %s" % [said, "stand still" if on else "breathe"])
		var home: Vector3 = m["goal"]
		m["goal"] = home + Vector3(5, 0, 0)
		line._pose(0.02)
		ok((m["at"].distance_to(m["goal"]) < 0.001) == on, "%s a ship %s to its new place" % [said, "goes straight" if on else "glides"])
		m["goal"] = home
		# A button dips.
		var b := UI.button("Try", func() -> void: pass)
		App.screen.add_child(b)
		b.button_down.emit()
		await get_tree().create_timer(0.12).timeout
		await get_tree().process_frame # in one long frame the timer ends before anything has moved
		ok((b.scale == Vector2.ONE) == on, "%s a button %s" % [said, "stays put" if on else "dips"])
		b.button_up.emit()
		var most := 0.0
		for i in 10:
			await get_tree().process_frame
			most = maxf(most, absf(b.scale.x - 1.0))
		ok((most == 0.0) == on, "%s a button let go %s" % [said, "stays put" if on else "springs back"])
		b.queue_free()
		# Putting in a heavy part shakes the drawing board.
		await App.go("designer", {"hull": "corvette_wren", "view": 0})
		var v: Node = App.screen.view
		v._shake = 0.0
		v.shake(1.0)
		ok((v._shake == 0.0) == on, "%s the drawing board %s" % [said, "does not shake" if on else "shakes"])
		# The battle's camera shakes and glides.
		var f := await Core.run_battle(load("res://screens/speed/speed.gd").fleet())
		await App.go("battle", {"setup": Core.info(f)["setup"], "battle": f, "purpose": "replay"})
		App.screen.hold()
		var d: Object = App.screen.director
		d._shake = 0.0
		d.shake(1.0)
		ok((d._shake == 0.0) == on, "%s the camera %s" % [said, "does not shake" if on else "shakes"])
		d._shake = 0.0
		d.take("free")
		for i in 60: d.place(12.0, 0.1)
		d.orbit(Vector2(1.0, 0.0))
		d.place(12.0, 0.02)
		ok(is_equal_approx(d.yaw, d._want["yaw"]) == on, "%s the camera %s" % [said, "turns at once" if on else "glides round"])
	Settings.set_v("access/reduced_motion", false)
