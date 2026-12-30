class_name NumbersPanel
extends PanelContainer
## The live numbers. `show_check(now, next)`: with a second check it shows old -> new for everything that would change,
## marked better or worse with a shape and a word as well as a colour.

## key, words, explanation, +1 when more is better / -1 when less is / 0 neutral, format, getter
const ROWS := [
	["speed", "Top speed", "Thrust for its weight. Fast ships choose the range.", 1, "1"],
	["turn", "Turning", "How quickly it brings its guns and shields round.", 1, "2"],
	["fire", "Firepower", "Damage a second if every shot hits: near / middle / far.", 1, "bands"],
	["shots", "Shots last", "Seconds of steady fire from full stores that reach the lift.", 1, "secs"],
	["shield", "Shields", "Strength of the shield, shared by the sides its emitters cover.", 1, "0"],
	["hull", "Hull and plate", "What must be broken before the ship is lost.", 1, "0"],
	["repair", "Repairs", "How fast drones mend rooms and put out fires.", 1, "1"],
	["wing", "Fighters", "Fighters carried.", 1, "0"],
	["bombs", "Bombs", "Bombs carried.", 1, "0"],
	["cargo", "Cargo", "Room for salvage.", 1, "0"],
	["range", "Range", "How far a full tank goes on the map.", 1, "0"],
	["mass", "Weight", "Everything aboard. Heavy ships are slow to move and turn.", -1, "0"],
	["cost", "Cost", "Scrap to build it from nothing.", -1, "0"],
]
var _bars := {}
var _rows := {}
var _power: HBoxContainer
var _power_words: Label
var _follows: Label
var compact := false
## With large words only the numbers that decide a fight stay in view; the rest are one press away.
const FEW := ["speed", "fire", "shield", "hull", "cost"]
var _all := false
var _more: Button
var _last := []
var _boxed := StyleBoxFlat.new()
var _plain := StyleBoxEmpty.new()


static func make(small := false) -> NumbersPanel:
	var p := NumbersPanel.new()
	p.compact = small
	p.theme_type_variation = "SlabComputer" if not small else "Clear"
	p._build()
	return p


func _build() -> void:
	_boxed.bg_color = UI.BAD
	_boxed.content_margin_left = 5
	_boxed.content_margin_right = 5
	mouse_filter = Control.MOUSE_FILTER_STOP if not compact else Control.MOUSE_FILTER_IGNORE
	var v := UI.vbox(3)
	add_child(v)
	for b in [["aim", "Aim", "Chance to hit before range and dodging. From the main computer and sensors."],
			["dodge", "Dodge", "How well it slips shots. From the main computer; light ships do better."],
			["manoeuvre", "Manoeuvre", "How well it keeps its guns and best shield on the enemy."]]:
		var r := UI.bar_row(b[1], UI.COMPUTER, 150)
		r.get_meta("label").theme_type_variation = "Small"
		r.mouse_filter = Control.MOUSE_FILTER_STOP
		UI.tip(r, b[2], b[1])
		_bars[b[0]] = r
		v.add_child(r)
	_follows = UI.label("", "Small", UI.DIM)
	v.add_child(_follows)
	v.add_child(HSeparator.new())
	_power = UI.bar_row("Power", UI.EMBER, 150)
	_power.get_meta("label").theme_type_variation = "Small"
	_power.mouse_filter = Control.MOUSE_FILTER_STOP
	UI.tip(_power, "Power used with everything running, out of what the generators make. When it runs short, batteries help; then things are switched off from the bottom of the shutdown list.", "Power")
	v.add_child(_power)
	_power_words = UI.label("", "Small", UI.DIM)
	v.add_child(_power_words)
	v.add_child(HSeparator.new())
	for r in ROWS:
		var h := UI.hbox(6)
		h.mouse_filter = Control.MOUSE_FILTER_STOP
		UI.tip(h, r[2], r[1])
		var l := UI.label(r[1], "Small")
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var a := UI.label("", "Num")
		var i := UI.icon("better", 14, UI.GOOD)
		var b := UI.label("", "Num")
		h.add_child(l); h.add_child(a); h.add_child(i); h.add_child(b)
		_rows[r[0]] = {"row": h, "now": a, "icon": i, "next": b}
		v.add_child(h)
	_more = UI.button("All numbers", func() -> void:
		_all = not _all
		_more.text = "Fewer" if _all else "All numbers"
		if not _last.is_empty(): show_check(_last[0], _last[1]), "Chip")
	_more.size_flags_horizontal = Control.SIZE_SHRINK_END
	v.add_child(_more)


static func values(c: Dictionary) -> Dictionary:
	var s: Dictionary = c["stats"]
	return {"speed": s["top_speed"], "turn": s["turn_rate"], "fire": s["firepower"], "shots": s["ammo_lasts"] if _sum(s["firepower"]) > 0.0 else -1.0, "shield": s["shield"],
		"hull": s["hull_strength"] + s["armour"], "repair": s["repair"], "wing": s["fighters"], "bombs": s["bombs"], "cargo": s["cargo"],
		"range": s["fuel_range"], "mass": s["mass"], "cost": s["scrap"]}


static func words(v: Variant, how: String) -> String:
	match how:
		"0": return UI.num(v)
		"1": return UI.num(v, 1)
		"2": return UI.num(v, 2)
		"secs": return "–" if v < 0 else "no limit" if v >= 999 else "%d s" % roundi(v)
		"bands": return "%d / %d / %d" % [roundi(v[0]), roundi(v[1]), roundi(v[2])]
	return str(v)


static func _sum(v: Variant) -> float:
	return v[0] + v[1] + v[2] if v is Array else float(v)


## +1 better, -1 worse, 0 the same or neutral.
static func judge(a: Variant, b: Variant, sense: int) -> int:
	var d := _sum(b) - _sum(a)
	if not a is Array and minf(a, b) < 0.0 and sense == 1:
		return 0 # a ship with nothing to fire has no such number
	if not a is Array and is_equal_approx(maxf(a, b), 999.0) and sense == 1 and minf(a, b) < 999.0:
		return 0 # "no limit" only means it has nothing that uses ammo
	return 0 if absf(d) < 0.005 else int(signf(d)) * sense


func show_check(now: Dictionary, next := {}) -> void:
	if now.is_empty():
		return
	_last = [now, next]
	var few: bool = UI.big_text() and not compact
	_more.visible = few
	few = few and not _all
	var s: Dictionary = now["stats"]
	var n: Dictionary = next["stats"] if not next.is_empty() else {}
	for k in _bars:
		var bar: Bar = _bars[k].get_meta("bar")
		bar.color = UI.COMPUTER
		bar.value = s[k] / 100.0
		bar.next = n[k] / 100.0 if not n.is_empty() else -1.0
	var o: int = n["orders"] if not n.is_empty() else s["orders"]
	var brains: int = n["computers"] if not n.is_empty() else s["computers"]
	_follows.text = "Nothing is flying it" if o == 0 else "Follows %s, %s" % [UI.count(o, "order"), "no backup" if brains < 2 else UI.count(brains - 1, "backup")]
	var t: Dictionary = n if not n.is_empty() else s
	var top := maxf(maxf(s["power_made"], s["power_used"]), 1.0)
	if not n.is_empty():
		top = maxf(top, maxf(n["power_made"], n["power_used"]))
	var pb: Bar = _power.get_meta("bar")
	pb.value = s["power_used"] / maxf(s["power_made"], maxf(s["power_used"], 1.0))
	pb.next = n["power_used"] / maxf(n["power_made"], maxf(n["power_used"], 1.0)) if not n.is_empty() else -1.0
	var spare: float = t["power_made"] - t["power_used"]
	_power_words.text = "Uses %d of %d, " % [roundi(t["power_used"]), roundi(t["power_made"])] + (
		"%d spare" % roundi(spare) if spare >= 0.5 else ("nothing spare" if spare > -0.5 else ("batteries last %d s" % roundi(t["power_lasts"]) if t["battery"] > 0 else "%d short" % roundi(-spare))))
	_power_words.add_theme_color_override("font_color", UI.BAD if spare < -0.5 else UI.DIM)
	var a := values(now)
	var b := values(next) if not next.is_empty() else {}
	for r in ROWS:
		var w: Dictionary = _rows[r[0]]
		var same: bool = b.is_empty() or absf(_sum(a[r[0]]) - _sum(b[r[0]])) < 0.005
		# Rows that mean nothing for this ship stay out of the way.
		w["row"].visible = r[0] not in ["wing", "bombs", "cargo", "repair"] or _sum(a[r[0]]) > 0 or (not b.is_empty() and _sum(b[r[0]]) > 0)
		if few and r[0] not in FEW and same:
			w["row"].visible = false
		w["now"].text = words(a[r[0]], r[4])
		w["now"].add_theme_color_override("font_color", UI.TEXT if same else UI.DIM)
		w["icon"].visible = not same
		w["next"].visible = not same
		if r[4] == "bands" and not same:
			w["now"].visible = false # three numbers and three more would not fit; the arrow says which way
		else:
			w["now"].visible = true
		if not same:
			var j := judge(a[r[0]], b[r[0]], r[3])
			w["icon"].icon = "better" if _sum(b[r[0]]) > _sum(a[r[0]]) else "worse"
			w["icon"].color = UI.GOOD if j > 0 else (UI.BAD if j < 0 else UI.TEXT)
			w["next"].text = words(b[r[0]], r[4])
			# The arrow says up or down; a change for the worse is also boxed in, so it reads without colour.
			w["next"].add_theme_color_override("font_color", UI.PANEL if j < 0 else w["icon"].color)
			w["next"].add_theme_stylebox_override("normal", _boxed if j < 0 else _plain)
