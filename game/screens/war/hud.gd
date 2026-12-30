class_name WarHud
extends Control
## What stands round the map: jobs, squads, bases, time, news and talk. Built once, filled by `sync`.

var war: Node
## The "hold to speed up" button is down.
var held := false
var accent := UI.HALYARD
var _suffix := ""
var _left: VBoxContainer
var _jobs: PanelContainer
var _jobs_head: VBoxContainer
var _job_list: WarList
var _next: VBoxContainer
var _step := {}
var _squads: WarList
var _right: VBoxContainer
var _time: HBoxContainer
var _time_tabs: Control
var _pause: Button
var _clock: Label
var _bases: WarList
var _deadline: PanelContainer
var _news: VBoxContainer
var _hold: Button
var _wait: PanelContainer
var _paused: PanelContainer
var _said := {} # what each list shows now, so it is only made again when it changes
var _cards := {}
var _tight := false
var _shown := [-1, ""] # the squad and the job that the lists were last scrolled to
var talk: WarTalk
var _news_seen := 0


func build() -> void:
	accent = war.ours
	_suffix = "Ember" if war.we_ember else ""
	_left = UI.vbox(5)
	add_child(_left)
	var top := UI.vbox(10)
	_left.add_child(_inset(top, SIDE_LEFT))
	_jobs = UI.slab(accent)
	var jobs := UI.vbox(0)
	_jobs.add_child(jobs)
	_jobs_head = UI.vbox(4)
	jobs.add_child(_jobs_head)
	_job_list = WarList.make(4)
	jobs.add_child(_job_list)
	_jobs.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	top.add_child(_jobs)
	_squads = WarList.make(6)
	_next = UI.vbox(0)
	_next.visible = false
	_next.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	top.add_child(_next)
	_left.add_child(_squads)

	_right = UI.vbox(5)
	add_child(_right)
	top = UI.vbox(10)
	_right.add_child(_inset(top, SIDE_RIGHT))
	_time = UI.hbox(8)
	_time.alignment = BoxContainer.ALIGNMENT_END
	top.add_child(_time)
	_clock = UI.label("", "Num")
	var cs := UI.slab(accent)
	cs.add_theme_stylebox_override("panel", UI.box(Color(UI.PANEL, UI.PANEL_A), accent, Vector4(12, 5, 12, 7), 2))
	cs.add_child(_clock)
	_time.add_child(cs)
	_pause = _button("Pause", war.toggle_pause, "Chip")
	_pause.toggle_mode = true
	_time.add_child(_pause)
	_time_tabs = UI.tabs([[1, "1x"], [2, "2x"], [4, "4x"]], war.speed, func(n: int) -> void:
		war.set_speed(n)
		_to_map(), "Chip" + _suffix)
	# Never wraps: three short words in a row.
	_time_tabs.custom_minimum_size.x = 176 * UI.text_scale()
	_time.add_child(_time_tabs)
	_time.add_child(_button("Menu", war.pause_menu, "Chip"))
	_deadline = UI.info("", "", UI.YELLOW)
	_deadline.size_flags_horizontal = Control.SIZE_SHRINK_END
	_deadline.visible = false
	top.add_child(_deadline)
	_bases = WarList.make(6)
	_bases.size_flags_horizontal = Control.SIZE_SHRINK_END
	_right.add_child(_bases)

	_news = UI.vbox(3)
	_news.alignment = BoxContainer.ALIGNMENT_END
	add_child(_news)
	_hold = UI.button("Hold to speed up time", Callable(), "Tab" + _suffix)
	_hold.add_theme_font_override("font", UI.semibold)
	_hold.button_down.connect(func() -> void: held = true)
	_hold.button_up.connect(func() -> void:
		held = false
		_to_map())
	add_child(_hold)
	talk = WarTalk.new()
	talk.war = war
	add_child(talk)
	_wait = UI.info("", "", accent, true)
	_wait.visible = false
	add_child(_wait)
	_paused = UI.info("Paused", "Orders can still be given.", accent)
	_paused.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_paused.visible = false
	add_child(_paused)
	_news_seen = WarGame.memo.get("note", 0)
	show_time()
	sync()


## The lists hold their rows a little way in; what stands above them lines up with those.
static func _inset(c: Control, side: Side) -> MarginContainer:
	var m := MarginContainer.new()
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_theme_constant_override("margin_left" if side == SIDE_LEFT else "margin_right", WarList.AIR)
	m.add_child(c)
	return m


## A button that hands the keyboard back to the map after a mouse click.
func _button(text: String, act: Callable, kind := "Chip", tip := "") -> Button:
	return UI.button(text, func() -> void:
		act.call()
		_to_map(), kind + (_suffix if kind in ["Chip", "Tab", "Go"] else ""), tip)


func _to_map() -> void:
	if not Settings.pad and war.base_view == null and is_instance_valid(war.board) and UI.top_sheet() == null and not (war.menu and war.menu.visible):
		war.board.grab_focus()


func solid() -> Array[Control]:
	return [_jobs, _next, _squads, _time, _bases, _hold, talk, _deadline, _news, _paused]


func next_panel() -> void:
	var stops: Array[Control] = [war.board, _jobs, _next, _squads, _right, _news]
	var f := get_viewport().gui_get_focus_owner()
	var at := 0
	for i in stops.size():
		if f and (f == stops[i] or stops[i].is_ancestor_of(f)):
			at = i
	for k in stops.size():
		at = (at + 1) % stops.size()
		if at == 0:
			war.board.grab_focus()
			return
		var c := App.first_focus_in(stops[at]) if stops[at].visible else null
		if stops[at] == _squads and _cards.has(war.chosen):
			c = _cards[war.chosen]["button"]
		if c:
			c.grab_focus()
			return


func show_time() -> void:
	UI.select_tab(_time_tabs, war.speed if not war.paused else 0)
	_pause.set_pressed_no_signal(war.paused)
	_pause.text = "Go on" if war.paused else "Pause"


func wait(words: String) -> void:
	_wait.visible = words != ""
	_wait.get_meta("title").text = words
	_wait.reset_size()


func saved() -> void:
	_clock.modulate = UI.COMPUTER
	create_tween().tween_property(_clock, "modulate", Color.WHITE, 1.5)


## Height kept free at the foot of the picture for the strip of keys, which takes two lines with a gamepad and large words.
func foot() -> float:
	var keys: Rect2 = App._strip.get_global_rect()
	return maxf(50.0, get_viewport_rect().size.y - keys.position.y + 6.0) if App._strip.visible and keys.size.y > 0.0 else 50.0


func _process(_dt: float) -> void:
	var v := get_viewport_rect().size
	var low := v.y - foot()
	_share(low - 8.0)
	_left.reset_size()
	_left.position = Vector2(UI.MARGIN - WarList.AIR, 26)
	_right.reset_size()
	_right.position = Vector2(v.x - UI.MARGIN + WarList.AIR - _right.size.x, 26)
	if war.belt and war.belt._omat:
		var jobs := _jobs.get_combined_minimum_size()
		war.belt._omat.set_shader_parameter("columns", PackedVector4Array([Vector4(UI.MARGIN, _left.position.y, minf(jobs.x, 380.0), _left.get_combined_minimum_size().y), Vector4(_right.position.x, _right.position.y, _right.size.x - WarList.AIR, _right.size.y)]))
		war.belt._omat.set_shader_parameter("view", v)
	# The news gives way to the squads: the oldest lines go first.
	var free := low - 8.0 - _left.position.y - _left.get_combined_minimum_size().y
	for i in range(_news.get_child_count() - 1, -1, -1):
		var c: Control = _news.get_child(i)
		free -= c.get_combined_minimum_size().y + 3
		c.visible = free > 0.0
	_news.reset_size()
	_news.position = Vector2(UI.MARGIN, low - _news.size.y)
	_hold.position = Vector2(v.x - UI.MARGIN - _hold.size.x, low - _hold.size.y)
	_wait.position = Vector2((v.x - _wait.size.x) / 2.0, v.y * 0.42)
	var reading := UI.noted()
	_paused.visible = (war.paused or reading) and UI.top_sheet() == null
	_place_paused(v, "The clock waits while you read." if reading else "Orders can still be given.")
	talk.place(Vector2(v.x, low), [_in_hud(_jobs), _in_hud(_next), _in_hud(_squads)], _news.get_rect() if _news.size.y > 1.0 else Rect2(), _hold.get_rect())


func _in_hud(c: Control) -> Rect2:
	return get_global_transform().affine_inverse() * c.get_global_rect() if c.visible else Rect2()


## Between the two columns. With large words there may be room for one word only.
func _place_paused(v: Vector2, words: String) -> void:
	if not _paused.visible:
		return
	var from := _in_hud(_jobs).end.x + 12.0
	var to := _in_hud(_time).position.x - 12.0
	var body: Label = _paused.get_meta("body")
	body.text = words
	body.visible = true
	if _paused.get_combined_minimum_size().x > to - from:
		body.visible = false
	_paused.reset_size()
	var x := (v.x - _paused.size.x) / 2.0
	_paused.position = Vector2(clampf(x, from, maxf(from, to - _paused.size.x)), 26)


## Shares out the height between the lists. What does not fit scrolls; the squads, which are used most, get the larger part.
func _share(bottom: float) -> void:
	var room := bottom - 26 - _left.get_combined_minimum_size().y + _job_list.custom_minimum_size.y + _squads.custom_minimum_size.y
	var jobs := _job_list.natural()
	var squads := _squads.natural()
	if jobs + squads > room:
		room -= 36 * UI.text_scale() # the latest news is never pushed out
		squads = minf(squads, maxf(room - jobs, room * 0.55))
		jobs = room - squads
	_job_list.fit(jobs)
	_squads.fit(squads)
	var low := _hold.position.y
	if talk.visible and talk.position.x + talk.size.x > _right.position.x:
		low = minf(low, talk.position.y)
	_bases.fit(low - 10 - _in_hud(_bases).position.y)


func sync() -> void:
	var v: Dictionary = war.view
	_clock.text = UI.clock(v["t"])
	if v["clock"] != null:
		_deadline.visible = true
		_deadline.get_meta("title").text = UI.clock(v["clock"][1])
		_deadline.get_meta("body").text = v["clock"][0]
		_deadline.get_meta("body").visible = true
	elif v["baseless"] != null:
		_deadline.visible = true
		_deadline.get_meta("title").text = "Take a base: %s left" % UI.clock(v["baseless"])
		_deadline.get_meta("body").text = "With no base for five minutes, the war is over."
		_deadline.get_meta("body").visible = true
	else:
		_deadline.visible = false
	_sync_next()
	_sync_jobs(v)
	_sync_squads(v)
	_sync_bases(v)
	_sync_news(v)
	talk.sync(v["story"])


func _new(key: String, what: Variant) -> bool:
	if _said.get(key) == what:
		return false
	_said[key] = what
	return true


func _clear(b: Node) -> void:
	for c in b.get_children():
		b.remove_child(c)
		c.queue_free()


func _sync_jobs(v: Dictionary) -> void:
	var list := []
	for o in v["objectives"]:
		list.append([o["id"], o["text"], o["state"], [floorf(o["count"][0]), o["count"][1]], o["main"]])
	if not _new("jobs", [list, UI.text_scale()]):
		return
	var rows := _job_list.rows
	var had := _focused_in(rows)
	_clear(rows)
	_clear(_jobs_head)
	_jobs_head.add_child(UI.label(v["name"], "Head", accent))
	if v["conquest"]:
		_jobs_head.add_child(UI.label("Take every base, or leave them", "Small"))
		_jobs_head.add_child(UI.label("without one for five minutes.", "Small"))
	var in_hand := ""
	var told := false
	for o in v["objectives"]:
		if o["state"] == "hidden":
			continue
		var row := UI.hbox(8)
		var done: bool = o["state"] == "done"
		var bad: bool = o["state"] == "failed"
		row.add_child(UI.icon("ok" if done else ("close" if bad else "dot"), 16, UI.GOOD if done else (UI.BAD if bad else (UI.YELLOW if o["main"] else UI.DIM))))
		var words: String = o["text"]
		if o["count"][1] > 0 and not done:
			words += "  %s of %s" % [UI.num(floorf(o["count"][0])), UI.num(o["count"][1])]
		var l := UI.wrapped(words, "Small", UI.DIM if done or bad else UI.TEXT, 300 * UI.text_scale())
		# The job in hand carries its advice with it.
		if o["state"] == "open" and o["main"] and not told and o["hint"] != "" and not WarGuide.wanted():
			told = true
			var both := UI.vbox(0)
			both.add_child(l)
			row.get_child(0).size_flags_vertical = Control.SIZE_SHRINK_BEGIN
			both.add_child(UI.wrapped(o["hint"], "Small", UI.DIM, 300 * UI.text_scale()))
			row.add_child(both)
		else:
			row.add_child(l)
		if not o["main"] and not done:
			l.text += "  (if you can)"
		var b := UI.card(row, func() -> void:
			WarTeach.show_job(war, o)
			_to_map(), "Row", o["hint"])
		b.set_meta("job", o["id"])
		rows.add_child(b)
		if in_hand == "" and o["main"] and o["state"] == "open":
			in_hand = o["id"]
			if _shown[1] != in_hand:
				_job_list.show_row(b)
	_shown[1] = in_hand
	if had >= 0:
		_refocus(rows, had)


## The Apprentice's line: what to do next. It gives way to nothing but talk of a battle.
func _sync_next() -> void:
	var s := WarGuide.next(war)
	if not _new("next", [s.get("text", ""), Settings.pad, UI.text_scale()]):
		_step = s
		return
	_step = s
	var had := _focused_in(_next)
	_next.visible = not s.is_empty()
	_clear(_next)
	if s.is_empty():
		return
	var v := UI.vbox(0)
	v.add_child(UI.label("What to do next", "Small", UI.COMPUTER))
	v.add_child(UI.keyed(s["text"], "Small", 318 * UI.text_scale()))
	_next.add_child(UI.card(v, func() -> void:
		if not _step.is_empty():
			WarGuide.follow(war, _step)
		_to_map(), "TabComputer", "Goes to the place"))
	if had >= 0:
		_refocus(_next, had)


func _focused_in(b: Node) -> int:
	var f := get_viewport().gui_get_focus_owner()
	if f == null or not b.is_ancestor_of(f):
		return -1
	for i in b.get_child_count():
		if b.get_child(i) == f or b.get_child(i).is_ancestor_of(f):
			return i
	return -1


func _refocus(b: Node, i: int) -> void:
	var n := b.get_child_count()
	if n > 0:
		var c := b.get_child(clampi(i, 0, n - 1))
		if c is Control and c.focus_mode == Control.FOCUS_ALL:
			c.grab_focus()
		else:
			var f := App.first_focus_in(b)
			if f:
				f.grab_focus()


func _sync_squads(v: Dictionary) -> void:
	# Many squads or large words: every card but the chosen one gives up its bars, and speaks up only when low.
	_tight = v["squads"].size() * UI.text_scale() * 900.0 / get_viewport_rect().size.y > 3.9
	var key := [war.chosen, UI.text_scale(), _tight]
	for q in v["squads"]:
		key.append([q["id"], q["name"], q["ships"].size(), q["locked"]])
	if _new("squads", key):
		var had := _focused_in(_squads.rows)
		_clear(_squads.rows)
		_cards.clear()
		for q in v["squads"]:
			var card := _squad_card(q)
			_squads.rows.add_child(card)
			if war.chosen == q["id"] and _shown[0] != q["id"]:
				_squads.show_row(card)
		_shown[0] = war.chosen
		if had >= 0:
			_refocus(_squads.rows, had)
	for q in v["squads"]:
		var c: Dictionary = _cards.get(q["id"], {})
		if c.is_empty():
			continue
		c["doing"].text = q["doing"] + ("" if q["eta"] == null or q["eta"] > 900 else ", %s" % UI.clock(q["eta"]))
		if c.has("tanks"):
			c["tanks"].text = WarTags._tanks(q)
		elif not c.has("fuel"):
			if q["fuel"] < 0.35 or q["ammo"] < 0.35:
				c["doing"].text += ". " + WarTags._tanks(q)
		else:
			for w in ["fuel", "ammo"]:
				c[w].value = q[w]
				c[w].color = UI.BAD if q[w] < 0.25 else accent
		var worst := 1.0
		for s in q["ships"]:
			worst = minf(worst, s["condition"]["hull"])
		c["hurt"].visible = worst < 0.7
		c["hurt"].text = "Hull %d%%" % roundi(worst * 100)


func _squad_card(q: Dictionary) -> Control:
	var sel: bool = war.chosen == q["id"]
	var box := UI.vbox(0)
	var v := UI.vbox(1)
	var top := UI.hbox(10)
	var ink := UI.PANEL if sel else UI.TEXT
	var name := UI.label(q["name"], "Head", ink)
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(name)
	var hurt := UI.label("", "Small", UI.PANEL if sel else UI.BAD)
	top.add_child(hurt)
	var pips := WarPips.make(q["ships"], ink)
	top.add_child(pips)
	v.add_child(top)
	var doing := UI.label("", "Small", ink if sel else UI.DIM)
	doing.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	doing.custom_minimum_size.x = 250 * UI.text_scale()
	v.add_child(doing)
	var card := {"doing": doing, "hurt": hurt}
	if sel:
		card["tanks"] = UI.label("", "Small", ink)
		v.add_child(card["tanks"])
	elif not _tight:
		var bars := UI.hbox(8)
		for w in ["fuel", "ammo"]:
			bars.add_child(UI.label(w.capitalize(), "Small", UI.DIM))
			card[w] = Bar.make(accent, 78)
			bars.add_child(card[w])
		v.add_child(bars)
	var b := UI.card(v, func() -> void:
		if war.chosen == q["id"]:
			war.go_to(WarBelt.v3(war.squad(q["id"])["pos"]), false)
		else:
			war.choose(q["id"])
			war.go_to(WarBelt.v3(q["pos"]), false)
		_to_map(), "Go" + _suffix if sel else "Tab" + _suffix, "It follows its own course on this mission." if q["locked"] else "")
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	box.add_child(b)
	if sel:
		var row := UI.hbox(6)
		row.add_child(_button("Orders", func() -> void:
			var t: Dictionary = war.belt.things.get("squad%d" % q["id"], {})
			if not t.is_empty():
				war.open_orders("squad%d" % q["id"], t["at"], b.get_global_rect().end), "Chip"))
		row.add_child(_button("Ships", func() -> void: WarSheets.ships(war, q["id"]), "Chip"))
		if q["docked"] != null:
			row.add_child(_button("Go to the base", func() -> void: war.open_base(q["docked"]), "Chip"))
		box.add_child(row)
	card["button"] = b
	_cards[q["id"]] = card
	return box


func _sync_bases(v: Dictionary) -> void:
	var key := [UI.text_scale()]
	for b in v["bases"]:
		key.append([b["id"], b["name"]])
	if _new("bases", key):
		var had := _focused_in(_bases.rows)
		_clear(_bases.rows)
		for b in v["bases"]:
			var box := UI.vbox(0)
			box.add_child(UI.label(b["name"], "Head"))
			var l := UI.label("", "Small", UI.DIM)
			box.add_child(l)
			var c := UI.card(box, func() -> void: war.open_base(b["id"]), "Tab" + _suffix, "Open this base: build, mend, load.")
			c.size_flags_horizontal = Control.SIZE_SHRINK_END
			c.set_meta("line", l)
			c.set_meta("base", b["id"])
			_bases.rows.add_child(c)
		if had >= 0:
			_refocus(_bases.rows, had)
	for c in _bases.rows.get_children():
		var b: Dictionary = war.own_base(c.get_meta("base"))
		if b.is_empty():
			continue
		var s: Dictionary = b["stock"]
		var line := "Scrap %s, fuel %s, ammo %s" % [UI.num(s["scrap"]), UI.num(s["fuel"]), UI.num(s["ammo"])]
		var l: Label = c.get_meta("line")
		var col := UI.DIM
		if b["besieged"] or b["capture"] > 0.0:
			line = "Under attack"
			col = UI.BAD
		elif b["threat"] != null:
			line = ("Trouble %s away" % UI.clock(b["threat"]) if b["threat"] >= 1.0 else "Trouble at the door")
			col = UI.BAD
		elif not b["queue"].is_empty():
			line = "%s ready in %s" % [b["queue"][0]["name"], UI.clock(b["queue"][0]["left"])]
		elif not b["berth"].is_empty():
			line = "%s waiting for a squad" % UI.count(b["berth"].size(), "ship")
		if l.text != line:
			l.text = line
			l.add_theme_color_override("font_color", col)


const SOUND := {"contact": "contact", "salvage": "notice", "base": "ship_built", "battle": "", "warning": "error", "good": "notice", "info": "", "unlock": "medal"}


func _sync_news(v: Dictionary) -> void:
	var fresh := []
	for n in v["notices"]:
		if n["id"] > _news_seen:
			fresh.append(n)
	if fresh.is_empty():
		return
	for n in fresh:
		_news_seen = n["id"]
		if n["text"].begins_with("Done: ") or "ran into" in n["text"]:
			UI.sound("objective" if n["text"].begins_with("Done: ") else "mine")
		elif " is ours" in n["text"]:
			UI.sound("capture_done")
		elif SOUND.get(n["kind"], "") != "" and n == fresh.back():
			UI.sound(SOUND[n["kind"]])
		if n["kind"] == "contact" and war.speed > 1:
			war.set_speed(1)
		if n["kind"] == "unlock":
			WarTalk.unlocked([n["text"].trim_prefix("New drawing: ").trim_suffix(". You can build it now.")], war.we_ember)
		_news.add_child(_line(n))
	WarGame.memo["note"] = _news_seen
	while _news.get_child_count() > 5:
		var c := _news.get_child(0)
		_news.remove_child(c)
		c.queue_free()


func _line(n: Dictionary) -> Control:
	var bad: bool = n["kind"] in ["warning", "contact"]
	var row := UI.hbox(8)
	var mark: String = {"warning": "warn", "contact": "warn", "good": "ok", "unlock": "star", "salvage": "plus", "base": "ok"}.get(n["kind"], "dot")
	row.add_child(UI.icon(mark, 15, UI.BAD if bad else (UI.GOOD if n["kind"] in ["good", "unlock"] else UI.DIM)))
	var l := UI.label(n["text"], "Small")
	row.add_child(l)
	var b := UI.card(row, func() -> void:
		if n["at"] != null:
			war.go_to(WarBelt.v3(n["at"]))
		_to_map(), "News")
	b.focus_mode = Control.FOCUS_ALL if n["at"] != null else Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	UI.arrive(b)
	# Old news makes room for the belt.
	var t := b.create_tween()
	t.tween_interval(16.0)
	t.tween_property(b, "modulate:a", 0.0, 1.2)
	t.tween_callback(b.queue_free)
	return b
