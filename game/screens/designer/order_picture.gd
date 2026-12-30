class_name OrderPicture
extends Control
## A small diagram of one order: us, them, the range band, the way we move and what we shoot.

const MOVES := [["close_in", "Close in"], ["hold_range", "Hold this range"], ["keep_away", "Keep away"], ["flank", "Go round the side"], ["get_above", "Get above"], ["get_below", "Get below"], ["escort", "Stay with the leader"]]
const TARGETS := [["nearest", "The nearest"], ["biggest", "The biggest"], ["weakest", "The weakest"], ["most_dangerous", "The most dangerous"], ["fighters", "Fighters"], ["same_as_leader", "The leader's target"]]
const FIRES := [["fire_all", "Everything"], ["save_ammo", "Save ammo"], ["guns_only", "Guns only"], ["missiles_only", "Missiles only"], ["hold_fire", "Hold fire"]]
const WHENS := [["shields_down", "shields are down"], ["hull_below_half", "hull is below half"], ["ammo_low", "ammo is low"], ["outnumbered", "we are outnumbered"]]
var order := {}
var band := "all"
var bands := 1


func _init() -> void:
	custom_minimum_size = Vector2(280, 150)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true


static func sentence(o: Dictionary) -> String:
	var a: String = {"close_in": "Close in", "hold_range": "Hold this range", "keep_away": "Keep away", "flank": "Go round the side", "get_above": "Get above them", "get_below": "Get below them", "escort": "Stay with the leader"}[o["movement"]]
	var t: String = {"nearest": "the nearest", "biggest": "the biggest", "weakest": "the weakest", "most_dangerous": "the most dangerous", "fighters": "fighters first", "same_as_leader": "what the leader shoots"}[o["target"]]
	match o["fire"]:
		"hold_fire": return a + " and hold fire."
		"save_ammo": return "%s. Shoot %s, but only when it is likely to hit." % [a, t]
		"guns_only": return "%s. Shoot %s with guns and beams." % [a, t]
		"missiles_only": return "%s. Shoot %s with missiles." % [a, t]
	return "%s. Shoot %s with everything." % [a, t]


func _ship(at: Vector2, dir: float, s: float, c: Color, fill := true) -> void:
	var p := PackedVector2Array()
	for q in [Vector2(1.0, 0), Vector2(0.35, -0.42), Vector2(-0.9, -0.42), Vector2(-0.75, 0), Vector2(-0.9, 0.42), Vector2(0.35, 0.42)]:
		p.append(at + (q * s).rotated(dir))
	if fill:
		draw_colored_polygon(p, c)
	else:
		p.append(p[0])
		draw_polyline(p, c, 2.0, true)


func _arrow(pts: PackedVector2Array, c: Color) -> void:
	draw_polyline(pts, c, 3.0, true)
	var e := pts[pts.size() - 1]
	var d := (e - pts[pts.size() - 2]).normalized()
	draw_colored_polygon([e + d * 9.0, e + d.orthogonal() * 7.0, e - d.orthogonal() * 7.0], c)


func _draw() -> void:
	var w := size.x
	var h := size.y
	var them := Vector2(w - 34, h * 0.5)
	draw_rect(Rect2(Vector2.ZERO, size), Color(UI.PANEL, 0.6))
	# Range bands as arcs round the enemy; the one these orders are for is lit.
	var reach := {"near": [0.0, 90.0], "middle": [90.0, 160.0], "far": [160.0, 330.0], "all": [0.0, 330.0]}
	if bands == 2:
		reach = {"near": [0.0, 125.0], "far": [125.0, 330.0]}
	var r: Array = reach[band]
	for k in 24:
		var a: float = lerpf(r[0], minf(r[1], w), k / 24.0)
		draw_arc(them, a, PI * 0.62, PI * 1.38, 40, Color(UI.COMPUTER, 0.13), 8.0)
	for b in reach.values():
		if b[0] > 0:
			draw_arc(them, b[0], PI * 0.6, PI * 1.4, 48, Color(UI.TEXT, 0.35), 1.5, true)
	var mid: float = clampf((r[0] + minf(r[1], 235.0)) / 2.0, 62.0, w - 70)
	var us := them - Vector2(mid, 0)
	var ours := UI.HALYARD
	var line := UI.COMPUTER
	var face := 0.0
	match order["movement"]:
		"close_in": _arrow([us + Vector2(18, 0), us + Vector2(maxf(30, mid * 0.45), 0)], line)
		"hold_range":
			_arrow([us + Vector2(0, -14), us + Vector2(4, -h * 0.32)], line)
			_arrow([us + Vector2(0, 14), us + Vector2(4, h * 0.32)], line)
		"keep_away":
			_arrow([us - Vector2(20, 0), us - Vector2(46, 0)], line)
		"flank":
			var p := PackedVector2Array()
			for i in 13:
				var t := i / 12.0
				p.append(us.lerp(them + Vector2(-8, -h * 0.34), t) + Vector2(0, -sin(t * PI) * h * 0.26 - 10 * (1 - t)))
			_arrow(p, line)
		"get_above", "get_below":
			var s := -1.0 if order["movement"] == "get_above" else 1.0
			_arrow([us + Vector2(8, s * 12), us + Vector2(26, s * h * 0.3), us + Vector2(minf(70, mid * 0.6), s * h * 0.36)], line)
		"escort":
			_ship(us + Vector2(26, -h * 0.26), 0, 15, ours, false)
			draw_dashed_line(us + Vector2(2, -9), us + Vector2(20, -h * 0.2), line, 2.0, 5.0)
	_ship(us, face, 17, ours)
	# Targets.
	var e := UI.EMBER
	var foes := [[them, 20.0], [them + Vector2(8, -h * 0.33), 11.0], [them + Vector2(12, h * 0.33), 13.0]]
	var aim: Vector2 = foes[0][0]
	match order["target"]:
		"weakest": aim = foes[1][0]
		"most_dangerous": aim = foes[2][0]
	for i in 3:
		_ship(foes[i][0], PI, foes[i][1], e, not (order["target"] == "weakest" and i == 1))
	if order["target"] == "most_dangerous":
		Icon.draw(self, "warn", Rect2(foes[2][0] + Vector2(-34, -9), Vector2(18, 18)), UI.YELLOW)
	if order["target"] == "fighters":
		for i in 4:
			var q := them + Vector2(-44 - (i % 2) * 16, (i - 1.5) * 16 - 24)
			_ship(q, PI, 5, e)
		aim = them + Vector2(-52, -24)
	if order["fire"] != "hold_fire":
		var from := us + Vector2(18, 0)
		var c := Color("ffffff")
		if order["fire"] in ["fire_all", "guns_only", "save_ammo"]:
			draw_dashed_line(from, aim.lerp(from, 0.12), c, 2.5, 22.0 if order["fire"] == "save_ammo" else 9.0)
		if order["fire"] in ["fire_all", "missiles_only"]:
			var p := PackedVector2Array()
			for i in 17:
				var t := i / 16.0
				p.append(from.lerp(aim, t * 0.94) + Vector2(0, sin(t * PI) * 24))
			draw_polyline(p, Color(c, 0.6), 1.5, true)
			draw_circle(p[p.size() - 1], 3.5, UI.YELLOW)
