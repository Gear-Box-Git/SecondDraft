extends Node
## Measures how much the picture really flashes, with "Less flashing" off and on, from drawn pictures of the same seconds
## of the same battles. It needs a picture, so tools/smoke.sh leaves it out: run tools/flashes.sh.
##
## The yardstick is the web's rule for photosensitive people (WCAG 2.3.1): a flash is a rise and a fall in brightness of a tenth
## of the full range where the darker one is under 0.8. More than three a second, over more than a quarter of any tenth of
## the field of view, is not safe. The rule takes a third of the picture each way for that tenth, and so does this: of all such
## windows, the worst. It counts a place that flashes at any time in the film, not only together with its neighbours, which is stricter.
## This is a measurement by the rule's yardstick, not a medical test, and it leaves out two things. Light and dark from ships that
## move is taken off before counting; the figures with it left in are printed as well, and they are higher. Red flashes, which
## the rule treats apart, are not measured.

const FPS := 30
const SECS := 3
const CELLS := Vector2i(48, 27)

var smoke: Node
var dev: Node


func run() -> void:
	var was: bool = Settings.get_v("access/reduced_flashing")
	# What does not flash is left out, to be done sooner. Glow stays: it spreads a flash.
	var quality := {"video/shadows": "off", "video/smoothing": "off", "video/render_scale": 0.5}
	for k: String in quality: Settings.set_v(k, quality[k])
	var worst := {false: 0.0, true: 0.0}
	for shot in await _shots():
		# First without any effects: ships that move through light and dark change the picture too, and that is taken off,
		# so that only the light of shots, hits, fires and blasts is judged.
		var bare := await _film(shot, true)
		var seen := {}
		for on: bool in [false, true]:
			Settings.set_v("access/reduced_flashing", on)
			var film := await _film(shot)
			var drawn: float = _figures(film)["worst_third"]
			for i in film.size():
				for k in film[i].size():
					film[i][k] -= bare[i][k]
			seen[on] = _figures(film)
			print("%s, %s: %s. With the movement of ships left in, the worst third is %.3f" % [shot["name"], "less flashing" if on else "as usual", seen[on], drawn])
			worst[on] = maxf(worst[on], seen[on]["worst_third"])
		smoke.ok(seen[true]["swing"] < seen[false]["swing"] * 0.5, "%s: the light swings less than half as much: %.4f against %.4f" % [shot["name"], seen[true]["swing"], seen[false]["swing"]])
		smoke.ok(seen[true]["area_at_once"] < seen[false]["area_at_once"] / 3.0, "%s: less than a third as much of the picture lights up at once: %.3f against %.3f" % [shot["name"], seen[true]["area_at_once"], seen[false]["area_at_once"]])
		smoke.ok(seen[true]["worst_third"] < 0.25, "%s: under a quarter of the worst part flashes more than three times a second: %.3f" % [shot["name"], seen[true]["worst_third"]])
	Settings.set_v("access/reduced_flashing", was)
	Settings.set_v("video/quality", "high")
	Settings.set_v("video/render_scale", 1.0)
	print("In the worst third of the picture, the part that flashes more than three times a second, without the movement of ships: %.3f, and %.3f with less flashing (the limit of the rule is 0.25)" % [worst[false], worst[true]])


## The worst seconds we know of: a ship going up seen from close by, over burning dust and over dark ice, and the thick of a large battle.
func _shots() -> Array:
	var out := []
	for env: String in ["clear", "ice"]:
		var set_up: Dictionary = load("res://screens/speed/speed.gd").fleet()
		set_up["env"] = env
		var big := await Core.run_battle(set_up)
		for e: Dictionary in Core.info(big)["events"]:
			if e["what"]["k"] == "ship_lost":
				out.append({"name": "a ship lost, close by" + (", in ice" if env == "ice" else ""), "battle": big, "from": maxf(0.0, e["t"] - 1.5), "ship": int(e["ship"])})
				break
		if env == "clear":
			out.append({"name": "twelve ships and forty fighters", "battle": big, "from": 14.0, "ship": -1})
	return out


func _film(shot: Dictionary, bare := false) -> Array:
	await App.go("battle", {"setup": Core.info(shot["battle"])["setup"], "battle": shot["battle"], "purpose": "replay", "at": shot["from"]})
	var b: Screen = App.screen
	b.no_panels()
	b.playing = false
	if shot["ship"] >= 0:
		b.shot_of(shot["ship"], 0.6, 0.3, 40.0)
	if bare:
		for n in ["puffs", "shells", "streaks"]: b.world.get_node(n).visible = false
	# Drawn by hand, once for each picture that is measured.
	RenderingServer.render_loop_enabled = false
	var frames := []
	for i in FPS * SECS:
		b.t = shot["from"] + i / float(FPS)
		b._look(1.0 / FPS)
		if bare:
			for l: Light3D in b.world._lights: l.visible = false
		RenderingServer.force_draw(false)
		var im := App.get_viewport().get_texture().get_image()
		if OS.get_environment("KEEP") != "" and i % 5 < 3:
			im.save_jpg("%s/%d_%s_%03d.jpg" % [OS.get_environment("KEEP"), shot["ship"], "bare" if bare else Settings.get_v("access/reduced_flashing"), i])
		im.resize(CELLS.x, CELLS.y, Image.INTERPOLATE_TRILINEAR)
		frames.append(_light(im))
	RenderingServer.render_loop_enabled = true
	return frames


static func _light(im: Image) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for y in CELLS.y:
		for x in CELLS.x:
			var c := im.get_pixel(x, y).srgb_to_linear()
			out.append(0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b)
	return out


## What the light added by effects does. swing: how far the brightness of an average place moves in a second. area_at_once: the largest part of the picture that brightens
## by a tenth within a tenth of a second. area_over_three: the part with more than three flashes in some second.
static func _figures(frames: Array) -> Dictionary:
	var n := CELLS.x * CELLS.y
	var swing := 0.0
	var at_once := PackedInt32Array()
	at_once.resize(frames.size())
	var over := 0
	var where := PackedByteArray()
	where.resize(n)
	for k in n:
		var turns := [] # frames in which a full rise or fall of a tenth was completed
		var low: float = frames[0][k]
		var high := low
		var way := 0
		for i in range(1, frames.size()):
			var v: float = frames[i][k]
			swing += absf(v - frames[i - 1][k])
			if v - frames[maxi(0, i - 3)][k] >= 0.1 and frames[maxi(0, i - 3)][k] < 0.8:
				at_once[i] += 1
			if way >= 0 and v > high: high = v
			if way <= 0 and v < low: low = v
			if way <= 0 and v - low >= 0.1 and low < 0.8:
				turns.append(i); way = 1; high = v
			elif way >= 0 and high - v >= 0.1 and v < 0.8:
				turns.append(i); way = -1; low = v
		for i in turns.size() - 7:
			if turns[i + 7] - turns[i] <= FPS: # eight turns are four flashes
				over += 1
				where[k] = 1
				break
	var third := CELLS / 3
	var most := 0
	for y in CELLS.y - third.y + 1:
		for x in CELLS.x - third.x + 1:
			var here := 0
			for v in third.y:
				for u in third.x:
					here += where[(y + v) * CELLS.x + x + u]
			most = maxi(most, here)
	return {"worst_third": float(most) / (third.x * third.y), "swing": swing / n / (frames.size() / float(FPS)), "area_at_once": float(Array(at_once).max()) / n, "area_over_three": float(over) / n}
