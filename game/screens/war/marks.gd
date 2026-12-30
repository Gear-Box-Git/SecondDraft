class_name WarMarks
extends Control
## Thin drawn things over the belt: courses, rings, diamonds for mines, heights, and the gamepad's cursor.

var belt: WarBelt
var war: Node # the map screen
var ours := UI.HALYARD
var theirs := UI.EMBER
var _phase := 0.0


func _process(dt: float) -> void:
	if not UI.still():
		_phase = fmod(_phase + dt * 14.0 * clampf(war.pace(), 0.0, 2.0), 22.0)
	queue_redraw()


func _draw() -> void:
	if belt == null:
		return
	for k in belt.things:
		var t: Dictionary = belt.things[k]
		var p: Variant = belt.screen(t["at"])
		if p == null:
			continue
		match t["kind"]:
			"squad": _squad(t, p)
			"enemy": _enemy(t, p)
			"mine":
				var c: Color = ours if t["data"]["side"] == 0 else theirs
				_diamond(p, 9.0 * clampf(belt.toy, 0.8, 1.2), Color(c.lightened(0.3), 1.0))
			"drone":
				var to: Variant = belt.screen(WarBelt.v3(t["data"]["to"]))
				if to != null and p.distance_to(to) > 20:
					_dashes([p, to], Color(ours, 0.5), 1.5, true)
			"signal":
				if not t["data"]["base"]:
					for i in 3:
						var f := fmod(i / 3.0 + _phase / 22.0 * 0.33 + float(Time.get_ticks_msec() % 3000) / 3000.0 * (0.0 if UI.still() else 1.0), 1.0)
						_ellipse(t["at"], 4.0 + f * 16.0, Color(theirs, (1.0 - f) * 0.8), 2.0)
			"base", "site":
				var c: float = t["data"]["capture"]
				if c > 0.0:
					_ellipse(t["at"], 24.0, Color(UI.TEXT, 0.3), 2.0)
					_ellipse(t["at"], 24.0, theirs if t["kind"] == "base" else ours, 5.0, c)
	for o in war.view.get("objectives", []):
		if o["state"] == "open" and o["at"] != null:
			var at := WarBelt.v3(o["at"])
			var r: float = o["goal"].get("r", 0.0)
			if r > 0.0:
				_ellipse(at, r, Color(UI.YELLOW, 0.75), 2.0, 1.0, true)
			var s: Variant = belt.screen(at)
			if s != null and r > 0.0:
				_diamond(s, 9.0, UI.YELLOW, true)
			if s != null and o["main"]:
				_edge(s, UI.YELLOW, 15.0)
	if war.hover != "" and belt.things.has(war.hover) and war.hover != "squad%d" % war.chosen:
		var t: Dictionary = belt.things[war.hover]
		if t["kind"] != "mine":
			_ellipse(t["at"], _round(t), Color(UI.TEXT, 0.55), 1.6)
	if Settings.pad and war.board.has_focus():
		var c: Vector2 = war.cursor
		draw_arc(c, 15, 0, TAU, 32, Color(UI.PANEL, 0.8), 6.0, true)
		draw_arc(c, 15, 0, TAU, 32, UI.TEXT, 2.5, true)
		for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			draw_line(c + d * 9, c + d * 23, UI.TEXT, 2.5, true)


static func _round(t: Dictionary) -> float:
	match t["kind"]:
		"base", "site": return 25.0
		"signal": return 15.0
		"squad", "enemy": return 9.0 + 2.6 * mini(maxi(t["data"].get("ships", []).size(), t["data"].get("count", 0)), 5)
	return 6.0


func _squad(t: Dictionary, p: Vector2) -> void:
	var d: Dictionary = t["data"]
	var mine: bool = war.chosen == t["id"]
	if d["docked"] != null:
		if mine:
			_ellipse(t["at"] - Vector3(cos(t["face"]), 0, sin(t["face"])) * (0.0 if d["ships"].size() < 2 else 3.7 * belt.toy), _round(t) * belt.toy * 0.82, UI.TEXT, 3.0)
		return
	_height(t["at"], p, ours)
	var r := _round(t) * belt.toy
	var mid: Vector3 = t["at"] - Vector3(cos(t["face"]), 0, sin(t["face"])) * (0.0 if d["ships"].size() < 2 else 4.5 * belt.toy)
	if mine:
		_ellipse(mid, r, UI.TEXT, 3.0)
	if not d["course"].is_empty():
		var pts := [t["at"]]
		for c in d["course"]:
			pts.append(WarBelt.v3(c))
		_course(pts, Color(ours, 1.0 if mine else 0.62), 3.4 if mine else 2.4, r * 0.7)
	var next: Variant = war.plan_of(t["id"])
	if next != null and not d["course"].is_empty():
		var e: Variant = belt.screen(WarBelt.v3(d["course"].back()))
		if e != null:
			draw_arc(e, 16, 0, TAU, 24, ours, 2.0, true)


func _enemy(t: Dictionary, p: Vector2) -> void:
	var d: Dictionary = t["data"]
	_height(t["at"], p, theirs)
	if d["now"] and d["speed"] > 0.3 and t["vel"].length() > 0.1:
		# Only as far as its heading can honestly be drawn: about half a minute ahead.
		var far: float = minf(d["speed"] * 26.0, (d["eta"] if d["eta"] else 99.0) * d["speed"] + 8.0)
		_course([t["at"], t["at"] + t["vel"].normalized() * far], Color(theirs, 0.95), 3.0, _round(t) * belt.toy * 0.6, false)
	if d["now"]:
		_edge(p, theirs, 20.0)


## Out of the picture, but known about: a pointer at the edge.
func _edge(p: Vector2, c: Color, l: float) -> void:
	var v := get_viewport_rect().size
	if Rect2(Vector2.ZERO, v).has_point(p):
		return
	var e := p.clamp(Vector2(26, 26), v - Vector2(26, 60))
	var dir := (p - e).normalized()
	_arrow(e + dir * 12, dir, c, l)


func _height(at: Vector3, p: Vector2, c: Color) -> void:
	if absf(at.y) < 4.0:
		return
	var foot := Vector3(at.x, 0, at.z)
	var f: Variant = belt.screen(foot)
	if f == null:
		return
	draw_line(p, f, Color(c, 0.7), 1.6, true)
	for i in range(1, int(absf(at.y) / 10.0) + 1):
		var s: Variant = belt.screen(Vector3(at.x, 10.0 * i * signf(at.y), at.z))
		if s != null:
			draw_line(s - Vector2(5, 0), s + Vector2(5, 0), Color(c, 0.7), 1.6, true)
	_ellipse(foot, 4.0, Color(c, 0.9), 1.6)


func _ellipse(at: Vector3, r: float, c: Color, w: float, part := 1.0, dashed := false) -> void:
	var pts := PackedVector2Array()
	var n := 64
	for i in int(n * part) + 1:
		var a := TAU * i / n - PI / 2.0
		var s: Variant = belt.screen(at + Vector3(cos(a), 0, sin(a)) * r)
		if s == null:
			return
		pts.append(s)
	if dashed:
		for i in range(0, pts.size() - 1, 2):
			draw_line(pts[i], pts[i + 1], c, w, true)
	elif pts.size() > 1:
		draw_polyline(pts, c, w, true)


## A point almost beside the camera lands millions of pixels away, where no shape can be drawn.
static func _near(p: Vector2) -> bool:
	return p.is_finite() and absf(p.x) < 20000.0 and absf(p.y) < 20000.0


func _diamond(p: Vector2, r: float, c: Color, hollow := false) -> void:
	if not _near(p):
		return
	var pts := PackedVector2Array([p + Vector2(0, -r), p + Vector2(r, 0), p + Vector2(0, r), p + Vector2(-r, 0)])
	if hollow:
		pts.append(pts[0])
		draw_polyline(pts, c, 2.5, true)
	else:
		draw_colored_polygon(pts, c)


func _course(pts: Array, c: Color, w: float, skip: float, head := true) -> void:
	var out := []
	for i in pts.size():
		var p: Vector3 = pts[i]
		if i == 0:
			var d: Vector3 = pts[1] - pts[0]
			if d.length() <= skip + 1.0:
				return
			p += d.normalized() * skip
		var s: Variant = belt.screen(p)
		if s == null:
			return
		out.append(s)
	_dashes(out, c, w, head)


func _dashes(pts: Array, c: Color, w: float, head: bool) -> void:
	const DASH := 13.0
	const STEP := 22.0
	var at := -STEP + _phase
	for i in pts.size() - 1:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var l := a.distance_to(b)
		var end := l - (14.0 if head and i == pts.size() - 2 else 0.0)
		if l < 1.0 or l > 20000.0:
			continue
		var d := (b - a) / l
		while at < end:
			var x0 := maxf(at, 0.0)
			var x1 := minf(at + DASH, end)
			if x1 > x0:
				draw_line(a + d * x0, a + d * x1, c, w, true)
			at += STEP
		at -= l
		if head and i == pts.size() - 2:
			_arrow(b, d, c, 9.0 + w * 3.4)


func _arrow(tip: Vector2, d: Vector2, c: Color, l: float) -> void:
	if not _near(tip) or not d.is_normalized():
		return
	var s := d.orthogonal() * l * 0.46
	draw_colored_polygon(PackedVector2Array([tip, tip - d * l + s, tip - d * l - s]), c)
