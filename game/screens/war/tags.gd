class_name WarTags
extends Control
## The call-outs on the map. Each sits by its thing; when two would overlap, the less important one moves or gives way.

var belt: WarBelt
var war: Node
var ours := UI.HALYARD
var theirs := UI.EMBER
## key -> {panel, spot (index of the place it sits), words, look}
var tags := {}
## Panels of the screen that call-outs must not cover.
var keep_out: Array[Control] = []
const PLACES := 9


func _process(_dt: float) -> void:
	if belt == null or not visible:
		return
	var want := []
	for k in belt.things:
		var w := _words(belt.things[k])
		if not w.is_empty():
			w["key"] = k
			w["mark"] = _mark(belt.things[k])
			want.append(w)
	want.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["rank"] > b["rank"] or a["rank"] == b["rank"] and a["key"] < b["key"])
	_thin_out(want)
	var taken: Array[Rect2] = []
	for c in keep_out:
		if is_instance_valid(c) and c.is_visible_in_tree() and c.modulate.a > 0.1:
			taken.append(c.get_global_rect())
	var view := get_viewport_rect().size
	var shown := {}
	# Bases are worth seeing: a call-out goes over one only when there is nowhere else.
	var models := {}
	for k in belt.things:
		var b: Dictionary = belt.things[k]
		var c: Variant = belt.screen(b["at"]) if b["kind"] in ["base", "site"] or b["kind"] == "squad" and b["data"]["docked"] != null else null
		if c != null:
			var br := belt.reach(b)
			models[k] = Rect2(c - Vector2(br * 0.95, br * 0.8), Vector2(br * 1.9, br * 1.4))
	for w in want:
		var t: Dictionary = belt.things[w["key"]]
		var p: Variant = belt.screen(t["at"])
		if p == null or not Rect2(Vector2(-60, -60), view + Vector2(120, 120)).has_point(p):
			continue
		var tag := _tag(w)
		var size_: Vector2 = tag["panel"].get_combined_minimum_size()
		var r := belt.reach(t)
		var best := -1
		var best_cost := 1e9
		var best_rect := Rect2()
		for i in PLACES:
			var rect := Rect2(_place(i, p, r, size_, 1.0 if t["kind"] in ["base", "site"] else 0.75).round(), size_)
			var cost := i * 6.0 - (14.0 if i == tag["spot"] else 0.0)
			var safe := Rect2(Vector2(6, 6), view - Vector2(12, 40))
			if not safe.encloses(rect):
				cost += 900.0 + 4.0 * (rect.get_center() - safe.get_center()).length() * 0.2
			for x in taken:
				var o := x.intersection(rect)
				cost += o.get_area() * 0.35 + (200.0 if o.get_area() > 0 else 0.0)
			for k in models:
				if k != w["key"]:
					cost += models[k].intersection(rect).get_area() * 0.03
			if cost < best_cost:
				best = i
				best_cost = cost
				best_rect = rect
		if best_cost > 700.0 and w["rank"] < 40 or best_cost > 860.0 and w["rank"] != 85:
			tag["panel"].visible = false
			shown[w["key"]] = true
			continue
		tag["spot"] = best
		tag["panel"].visible = true
		var pan: PanelContainer = tag["panel"]
		var goal := best_rect.position
		pan.position = goal if not tag["placed"] or pan.position.distance_to(goal) < 1.5 or UI.still() else pan.position.lerp(goal, 0.35)
		tag["placed"] = true
		tag["at"] = p
		tag["rect"] = best_rect
		shown[w["key"]] = true
		taken.append(best_rect.grow(3))
		# Things themselves are worth seeing too.
		if w["rank"] >= 40:
			taken.append(Rect2(p - Vector2(r, r * 0.45), Vector2(r * 2, r * 0.9)))
	for k in tags.keys():
		if not shown.has(k):
			tags[k]["panel"].queue_free()
			tags.erase(k)
	queue_redraw()


## Where three or more things crowd together, only the two that matter most speak in full; the rest give just their names.
func _thin_out(want: Array) -> void:
	var said: Array[Vector2] = []
	for w in want:
		var p: Variant = belt.screen(belt.things[w["key"]]["at"])
		if p == null:
			continue
		if w["rank"] < 85 and not w["filled"] and war.hover != w["key"] and said.filter(func(q: Vector2) -> bool: return q.distance_to(p) < 170.0).size() >= 2:
			w["body"] = ""
			w["small"] = true
		said.append(p)


func _place(i: int, p: Vector2, r: float, s: Vector2, tall := 0.75) -> Vector2:
	var up := r * tall + 8.0
	match i:
		0: return p + Vector2(-s.x * 0.72, -up - s.y)
		1: return p + Vector2(-s.x * 0.28, -up - s.y)
		2: return p + Vector2(-s.x * 0.5, up)
		3: return p + Vector2(r + 10, -s.y * 0.5)
		4: return p + Vector2(-r - 10 - s.x, -s.y * 0.5)
		5: return p + Vector2(r * 0.4, up + 6)
		6: return p + Vector2(-s.x - r * 0.4, up + 6)
		7: return p + Vector2(-s.x * 0.5, -up - s.y * 2.1)
	return p + Vector2(-s.x * 0.5, up + s.y * 1.1)


func _draw() -> void:
	for k in tags:
		var t: Dictionary = tags[k]
		if t["panel"].visible and t["spot"] >= 7:
			var r: Rect2 = t["rect"]
			var from := Vector2(clampf(t["at"].x, r.position.x + 12, r.end.x - 12), r.end.y if t["spot"] == 7 else r.position.y)
			draw_line(from, t["at"], Color(t["accent"], 0.8), 1.8, true)


func _tag(w: Dictionary) -> Dictionary:
	var look := "%s|%s|%s|%s" % [w["filled"], w["accent"], w["small"], w["mark"]]
	var t: Dictionary = tags.get(w["key"], {})
	if t.is_empty() or t["look"] != look:
		var spot := -1
		if not t.is_empty():
			t["panel"].queue_free()
			spot = t["spot"]
		var p: PanelContainer = UI.info(w["title"], w["body"], w["accent"], w["filled"])
		if w["mark"] >= 0:
			var name: Label = p.get_meta("title")
			var column := name.get_parent()
			column.remove_child(name)
			var named := SideMark.beside(name, w["mark"] == 1, 13.0 if w["small"] else 16.0, UI.PANEL if w["filled"] else w["accent"])
			column.add_child(named)
			column.move_child(named, 0)
		if w["small"]:
			p.get_meta("title").theme_type_variation = "Body"
		else:
			p.get_meta("title").theme_type_variation = "TagTitle"
			p.get_meta("body").theme_type_variation = "TagBody"
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(p)
		t = {"panel": p, "spot": spot, "look": look, "accent": w["accent"], "placed": false, "rect": Rect2(), "at": Vector2.ZERO, "said": ""}
		tags[w["key"]] = t
	var said: String = w["title"] + "|" + w["body"]
	if t["said"] != said:
		t["said"] = said
		t["panel"].get_meta("title").text = w["title"]
		t["panel"].get_meta("body").text = w["body"]
		t["panel"].get_meta("body").visible = w["body"] != ""
		t["panel"].reset_size()
	return t


## Whose it is, for the shape by its name: 0 Halyard, 1 Ember, -1 nobody's, or nobody knows.
func _mark(t: Dictionary) -> int:
	var mine := true
	match t["kind"]:
		"squad", "base": mine = true
		"enemy": mine = false
		"site":
			if t["data"]["owner"] != 1:
				return -1
			mine = false
		"mine", "drone": mine = t["data"]["side"] == 0
		_: return -1
	return int(war.we_ember == mine)


## The thing whose call-out is under this point, or "".
func under(p: Vector2) -> String:
	for k in tags:
		if tags[k]["panel"].visible and tags[k]["rect"].has_point(p):
			return k
	return ""


static func high(y: float) -> String:
	return ", high" if y > 20.0 else (", low" if y < -20.0 else "")


func _words(t: Dictionary) -> Dictionary:
	var d: Dictionary = t["data"]
	var hot: bool = war.hover == t["key"]
	match t["kind"]:
		"squad":
			var sel: bool = war.chosen == t["id"]
			if d["docked"] != null:
				if not sel:
					return {}
				return {"title": d["name"], "body": "In dock%s. " % _where(d["docked"]) + _tanks(d), "accent": ours, "filled": true, "small": false, "rank": 95}
			var body: String = d["doing"]
			if sel or hot:
				body = _tanks(d)
			elif d["fuel"] < 0.02:
				body = "Out of fuel, crawling"
			elif d["fuel"] < 0.2:
				body = "Fuel %d%%" % roundi(d["fuel"] * 100)
			elif d["hidden"]:
				body = "Lying in wait"
			return {"title": d["name"] + high(t["at"].y), "body": body, "accent": ours, "filled": sel, "small": false, "rank": 95 if sel else 70}
		"enemy":
			return {"title": d["name"] + high(t["at"].y), "body": d["text"].replace("0:00 away", "close by"), "accent": theirs, "filled": d["now"], "small": false, "rank": 85 if d["now"] else 45}
		"base":
			var body := "Your base"
			var quiet: bool = not d["besieged"] and d["capture"] <= 0.0 and d["threat"] == null
			if quiet and not hot and war.squad(war.chosen).get("docked") == t["id"]:
				return {} # the chosen squad's call-out names it
			if d["besieged"]:
				body = "Walls down, under their guns"
			elif d["capture"] > 0.0:
				body = "Being taken"
			elif d["threat"] != null:
				body = ("Trouble %s away" % UI.clock(d["threat"]) if d["threat"] >= 1.0 else "Trouble at the door")
			elif not d["queue"].is_empty():
				var q: Dictionary = d["queue"][0]
				body = ("Refitting %s, %s" % [q["name"], UI.clock(q["left"])]) if q["refit"] != null else "Building: %s, %s" % [q["class"], UI.clock(q["left"])]
			elif d["kind"] == "lifeboat":
				body = "Nobody fires on it"
			var bad: bool = d["besieged"] or d["capture"] > 0.0
			return {"title": d["name"], "body": body, "accent": UI.EMBER if bad and not war.we_ember else ours, "filled": bad, "small": false, "rank": 75}
		"site":
			var c: Color = theirs if d["owner"] == 1 else UI.TEXT
			var body: String = d["text"]
			if d["capture"] > 0.0:
				body = "Taking it: %d%%" % roundi(d["capture"] * 100)
			elif d["owner"] == 2 and d["text"] != "Nobody home":
				body = "Nobody's. " + d["text"]
			return {"title": d["name"], "body": body, "accent": c if d["owner"] == 1 else UI.DIM, "filled": false, "small": false, "rank": 60}
		"signal":
			return {"title": d["title"], "body": d["text"], "accent": theirs, "filled": false, "small": false, "rank": 55 if d["base"] else 50}
		"wreck":
			if hot:
				return {"title": "Wreck of " + d["name"], "body": d["text"], "accent": ours, "filled": false, "small": false, "rank": 65}
			return {"title": "Wreck", "body": "", "accent": ours, "filled": false, "small": true, "rank": 20} if belt.dist < 330 else {}
		"drone":
			var own: bool = d["side"] == 0
			return {"title": "Scout drone" if own else "Their drone", "body": "", "accent": ours if own else theirs, "filled": false, "small": true, "rank": 30 if own else 48}
		"mine":
			if not _speaks_for_mines(t):
				return {}
			var own: bool = d["side"] == 0
			return {"title": "Your mines" if own else "Their mines", "body": "", "accent": ours if own else theirs, "filled": false, "small": true, "rank": 25 if own else 58}
	return {}


func _where(base: int) -> String:
	var b: Dictionary = war.own_base(base)
	return "" if b.is_empty() else " at " + b["name"]


## One call-out for each group of mines: the first of them carries it.
func _speaks_for_mines(t: Dictionary) -> bool:
	for k in belt.things:
		var o: Dictionary = belt.things[k]
		if o["kind"] == "mine" and o["id"] < t["id"] and o["data"]["side"] == t["data"]["side"] and o["at"].distance_to(t["at"]) < 30.0:
			return false
	return true


static func _tanks(d: Dictionary) -> String:
	var s := "Fuel %d%%" % roundi(d["fuel"] * 100)
	if d["ships"].any(func(x: Dictionary) -> bool: return x["armed"]):
		s += ", ammo %d%%" % roundi(d["ammo"] * 100)
	elif d["cargo"]["scrap"] + d["cargo"]["fuel"] + d["cargo"]["ammo"] > 1.0:
		s += ", loaded"
	return s
