extends Screen
## Twenty-four problems on four shelves. The first page shows who is waiting and what each medal asks; the second is the drawing up of an answer.
## args: `id` (challenge), `answer` (true: straight to the fleet), `result` (how the last fight was judged, put there by us).

const SHELVES := ["First shelf", "Second shelf", "Third shelf", "Top shelf"]
## Wins needed before each shelf opens. Never more than two thirds of what is already open.
const OPENS := [0, 4, 9, 15]

var all: Array
var c: Dictionary
var desk: FleetDesk
var mine: Fleet
var _go_button: Button
var _tiles := {}


func open() -> void:
	all = Core.challenges()
	if not Saves.profile.has("answers"):
		Saves.profile["answers"] = {}
	if not args.has("id"):
		args["id"] = _next_up()["id"]
	_show(args["id"], args.get("answer", false))
	if args.has("result"):
		var r: Dictionary = args["result"]
		args.erase("result")
		_report(r)


func _of(id: String) -> Dictionary:
	for x in all:
		if x["id"] == id:
			return x
	return all[0]


# ---- what has been won ----

static func record(id: String) -> Dictionary:
	return Saves.profile["medals"].get(id, {"medal": "none", "tries": 0, "losses": 0})


static func wins() -> int:
	return Saves.profile["medals"].values().filter(func(r: Dictionary) -> bool: return r["medal"] != "none").size()


static func shelf_open(shelf: int) -> bool:
	return wins() >= OPENS[shelf]


## The first open one not yet won; else the first without gold; else the first.
func _next_up(after := "") -> Dictionary:
	var from := 0
	for i in all.size():
		if all[i]["id"] == after: from = i + 1
	for want in ["none", "bronze", "silver"]:
		for k in all.size():
			var i := (from + k) % all.size()
			if shelf_open(i / 6) and record(all[i]["id"])["medal"] == want:
				return all[i]
	return all[0]


## Keeps the best of every try: the best medal with the fleet that won it, and the best of each number among wins.
static func keep(id: String, j: Dictionary, fleet: Dictionary) -> Dictionary:
	var r := record(id).duplicate(true)
	r["tries"] = r.get("tries", 0) + 1
	if not j["won"]:
		r["losses"] = r.get("losses", 0) + 1
	else:
		r["losses"] = 0
		if Medal.RANK[j["medal"]] > Medal.RANK[r["medal"]]:
			r["medal"] = j["medal"]
			r["fleet"] = fleet.duplicate(true)
		r["secs"] = minf(r.get("secs", INF), j["secs"])
		r["scrap"] = mini(r.get("scrap", 1 << 40), j["scrap"])
		r["lost"] = mini(r.get("lost", 99), j["lost"])
		r["hull"] = maxf(r.get("hull", 0.0), j["hull"])
	Saves.profile["medals"][id] = r
	Saves.touch()
	return r


# ---- pages ----

func _show(id: String, answer: bool) -> void:
	args["id"] = id
	args["answer"] = answer
	c = _of(id)
	if desk:
		remove_child(desk)
		desk.queue_free()
		desk = null
	_tiles.clear()
	if answer:
		_answer()
	else:
		_pick()
	App.refresh_hints()
	# The button that was pressed is gone with the page.
	if Settings.pad and UI.top_sheet() == null:
		first_focus().grab_focus()


func _enemy() -> Fleet:
	var f := Fleet.make({"name": c["enemy_name"] if c["enemy_name"] != "" else ("Their ships" if c["ships"].size() > 1 else "Their ship"), "ships": c["ships"]})
	return f


func _look() -> Dictionary:
	return {"place": c["env"], "base": c["base"]["tier"] if c["base"] != null else 0, "heads": false}


func _quote() -> Control:
	var v := UI.vbox(2)
	v.add_child(UI.wrapped("\"%s\"" % c["text"], "Body"))
	v.add_child(UI.label(c["who_name"], "Small", UI.DIM))
	return v


## Which medal asks what, whether it was ever met, and how near the best try came.
func _goals() -> PanelContainer:
	var r := record(c["id"])
	var p := UI.slab(UI.YELLOW)
	p.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	p.custom_minimum_size.x = 430 * lerpf(1.0, UI.text_scale(), 0.8)
	var v := UI.vbox(5)
	p.add_child(v)
	for m in ["bronze", "silver", "gold"]:
		var got: bool = Medal.RANK[r["medal"]] >= Medal.RANK[m]
		var h := UI.hbox(12)
		h.add_child(Medal.make(m, 34, not got))
		var words := UI.vbox(-3)
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		for g in c["goals"]:
			if g[0] == m:
				words.add_child(UI.wrapped(commas(g[1]), "Head" if m == "bronze" else "Small", UI.TEXT, 200))
		h.add_child(words)
		if got:
			h.add_child(UI.icon("ok", 20, UI.GOOD))
		v.add_child(h)
	if r.get("tries", 0) > 0:
		v.add_child(UI.wrapped(_best_line(r), "Small", UI.DIM))
	return p


## "2150 scrap" -> "2,150 scrap", as everywhere else.
static func commas(s: String) -> String:
	var out := []
	for w in s.split(" "):
		out.append(UI.num(int(w)) if w.is_valid_int() else w)
	return " ".join(out)


static func _best_line(r: Dictionary) -> String:
	if r["medal"] == "none":
		return "Tried %s, not won yet." % ("once" if r["tries"] == 1 else "%d times" % r["tries"])
	return "Your best: %s, %d%% of hulls whole, %s scrap." % [UI.clock(r["secs"]), roundi(r["hull"] * 100), UI.num(r["scrap"])]


# ---- page one: the shelves ----

func _pick() -> void:
	var look := _look()
	look["ember"] = [true]
	desk = FleetDesk.make([_enemy()], look)
	add_child(desk)
	var left := UI.slab(UI.EMBER)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var v := UI.vbox(3)
	left.add_child(v)
	var i := all.find(c)
	v.add_child(UI.label("Challenge %d of %d. %s" % [i + 1, all.size(), _where()], "Small", UI.DIM))
	v.add_child(UI.label(c["name"], "Big"))
	v.add_child(_quote())
	v.add_child(UI.wrapped("You may send: %s." % ". ".join(DraftRules.make(c["limits"]).words()).to_lower().replace(". ", "; "), "Small", UI.YELLOW))
	desk.head_row.add_child(left)
	desk.head_row.add_child(_goals())

	var p := UI.slab(UI.HALYARD)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	desk.foot.add_child(p)
	var h := UI.hbox(20)
	p.add_child(h)
	var board := UI.flow(18 if UI.text_scale() > 1.3 else 26)
	board.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(board)
	for s in 4:
		board.add_child(_shelf(s))
	var side := UI.vbox(6)
	side.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(side)
	_go_button = UI.button("Draw an answer", func() -> void: _show(c["id"], true), "Go")
	_go_button.custom_minimum_size.y = 54 * UI.text_scale()
	_go_button.disabled = not shelf_open(i / 6)
	side.add_child(_go_button)
	side.add_child(UI.label("%d of %d won" % [wins(), all.size()], "Small", UI.DIM))


func _where() -> String:
	var s: String = Places.of(c["env"])["in"]
	s = s.left(1).to_upper() + s.substr(1)
	if c["ambush"] != null:
		s += ". You lie in wait" if c["ambush"] == 0 else ". They lie in wait"
	return s + "."


func _shelf(s: int) -> Control:
	var v := UI.vbox(4)
	var is_open := shelf_open(s)
	var more: int = OPENS[s] - wins()
	v.add_child(UI.label(SHELVES[s] if is_open else UI.count(more, "more win") + " to open", "Small", UI.DIM))
	var row := UI.hbox(5)
	v.add_child(row)
	for i in range(s * 6, s * 6 + 6):
		var x: Dictionary = all[i]
		var b := UI.button("", func() -> void:
			_show(x["id"], false)
			_tiles[x["id"]].grab_focus() if Settings.pad else null
			if not is_open: UI.toast("This shelf opens with %s more." % UI.count(more, "win")), "Chip")
		b.toggle_mode = true
		b.set_pressed_no_signal(x["id"] == c["id"])
		# No words in these, so they do not grow with the text; four shelves stay side by side.
		b.custom_minimum_size = Vector2(38 if UI.text_scale() > 1.3 else 42, 48)
		var inner: Control
		if is_open:
			inner = Medal.make(record(x["id"])["medal"], 30)
			inner.custom_minimum_size = Vector2(30, 30)
			inner.on_light = x["id"] == c["id"]
		else:
			inner = UI.icon("lock", 18, Color(UI.TEXT, 0.5))
		var mid := CenterContainer.new()
		mid.set_anchors_preset(Control.PRESET_FULL_RECT)
		mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mid.add_child(inner)
		b.add_child(mid)
		UI.tip(b, "%s\n%s" % [", ".join(x["rules"]), Medal.WORDS[record(x["id"])["medal"]]], x["name"])
		_tiles[x["id"]] = b
		row.add_child(b)
	return v


# ---- page two: the answer ----

func _answer() -> void:
	mine = Fleet.make(Saves.profile["answers"].get(c["id"], {"name": "Your answer", "ships": []}))
	var limits: Dictionary = c["limits"]
	var rules := DraftRules.make(limits)
	var look := _look()
	look["rules"] = [rules, DraftRules.new()]
	look["editable"] = [true, false]
	look["add_words"] = ["Send a ship" if mine.ships.is_empty() else "Send another", ""]
	desk = FleetDesk.make([mine, _enemy()], look)
	desk.back_words = "Back to the challenge"
	add_child(desk)
	var head := FleetHead.make(mine, rules, false)
	desk.head_row.add_child(head)
	var r := record(c["id"])
	if r.has("fleet"):
		head.chip("Call back your winners", func() -> void: FleetSheets.instead(mine, Fleet.make(r["fleet"])), "The fleet that won your best medal.")
	head.chip("Fleets", func() -> void: FleetSheets.shelf(desk, 0), "Keep this line-up, or call up one you kept.")
	head.chip("Ask for a hint", _hint, "From whoever set the problem.")
	desk.head_row.add_child(_goals())

	var p := UI.slab(UI.EMBER)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	desk.foot.add_child(p)
	var h := UI.hbox(20)
	p.add_child(h)
	var v := UI.vbox(3)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	v.add_child(UI.label(c["name"], "Title"))
	var row := UI.flow(18)
	v.add_child(row)
	desk.changed.connect(func() -> void:
		Saves.profile["answers"][c["id"]] = mine.data()
		Saves.touch()
		_judge_fleet(row))
	_go_button = UI.button("Send them", _send, "GoEmber")
	_go_button.custom_minimum_size = Vector2(190, 58) * lerpf(1.0, UI.text_scale(), 0.8)
	_go_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(_go_button)
	_judge_fleet(row)
	desk.come_back(args)
	if r.get("losses", 0) >= 2:
		Hints.once("challenge_hint_" + c["id"], "A word from %s" % c["who_name"], c["hint"], _go_button)


## The rules, each with a mark, and below them the first thing that keeps the fleet at home.
func _judge_fleet(row: Control) -> void:
	for x in row.get_children():
		row.remove_child(x)
		x.queue_free()
	var rules: DraftRules = desk.rules[0]
	var why := Core.challenge_refuse(c["id"], mine.designs())
	var some := not mine.ships.is_empty()
	for r in rules.apart():
		var ok: bool = r[1].kept_by(mine)
		var h := UI.hbox(7)
		h.add_child(UI.icon("dot" if not some else ("ok" if ok else "stop"), 16, UI.DIM if not some else (UI.GOOD if ok else UI.BAD)))
		h.add_child(UI.label(r[0], "Small"))
		row.add_child(h)
	if some and not why.is_empty():
		row.add_child(UI.wrapped(why[0], "Small", UI.BAD, 420))
	_go_button.disabled = not why.is_empty()
	UI.tip(_go_button, "\n".join(why))


func _hint() -> void:
	UI.note("A word from %s" % c["who_name"], c["hint"])


func _send() -> void:
	var s := Core.challenge_setup(c["id"], mine.designs())
	if s.is_empty():
		UI.toast(Core.error, "bad")
		return
	for i in mine.ships.size():
		s["sides"][0]["ships"][i]["name"] = mine.ships[i]["name"]
	var id: String = c["id"]
	var sent := mine.data()
	Fights.begin({"setup": s, "purpose": "challenge", "title": c["name"], "can_redraft": false, "then": func(r: Dictionary) -> void:
		var j := Core.challenge_judge(id, r["battle"])
		if j.is_empty():
			App.back()
			return
		var before: String = record(id)["medal"]
		keep(id, j, sent)
		j["before"] = before
		j["fought"] = r
		App.back({"result": j})})


# ---- how it went ----

func _report(j: Dictionary) -> void:
	var up: bool = Medal.RANK[j["medal"]] > Medal.RANK[j["before"]]
	var title := "Not this time" if not j["won"] else ("%s!" % Medal.WORDS[j["medal"]] if up else "Won again")
	var s := UI.sheet(title, c["name"], UI.YELLOW if j["won"] else UI.EMBER, 760)
	var h := UI.hbox(26)
	s.body.add_child(h)
	var pic := Medal.make(j["medal"], 150)
	h.add_child(pic)
	var v := UI.vbox(6)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	for l in j["lines"]:
		var row := UI.hbox(10)
		# After a loss only the loss is judged: what the other medals ask counts for nothing yet, met or not.
		var open: bool = not j["won"] and l[0] != "bronze"
		row.add_child(UI.icon("dot" if open else ("ok" if l[2] else "stop"), 20, UI.DIM if open else (UI.GOOD if l[2] else UI.BAD)))
		row.add_child(Medal.make(l[0], 24, not l[2]))
		row.add_child(UI.wrapped(commas(l[1]), "Body", UI.DIM if open else UI.TEXT, 200))
		v.add_child(row)
	v.add_child(UI.wrapped("%s, %s scrap, %s, hulls %d%% whole." % [UI.clock(j["secs"]), UI.num(j["scrap"]), "no ships lost" if j["lost"] == 0 else UI.count(j["lost"], "ship") + " lost", roundi(j["hull"] * 100)], "Small", UI.DIM))
	s.body.add_child(UI.wrapped(next_goal(j), "Body"))
	var foot := UI.flow()
	foot.alignment = FlowContainer.ALIGNMENT_END
	foot.add_child(UI.button("To the shelves", func() -> void:
		s.close()
		_show(c["id"], false)))
	if j.has("fought"):
		foot.add_child(UI.button("See the battle again", func() -> void:
			s.close()
			_look_back(j), "Tab", "Its key moments, what each ship did, and what to change."))
	var again := UI.button("Change the fleet", s.close, "Tab" if j["won"] else "Go")
	foot.add_child(again)
	var first := again
	if j["won"]:
		var n := _next_up(c["id"])
		if n["id"] != c["id"]:
			first = UI.button("Next: %s" % n["name"], func() -> void:
				s.close()
				_show(n["id"], false), "Go")
			foot.add_child(first)
	s.body.add_child(foot)
	s.show_up(first)
	if up and not j.get("told", false):
		UI.sound("medal")
		App.rumble(0.4, 0.8, 0.25)
		if not UI.still() and not App.is_scripted():
			pic.pivot_offset = pic.custom_minimum_size / 2.0
			pic.scale = Vector2.ONE * 2.4
			pic.modulate.a = 0.0
			var t := pic.create_tween().set_parallel()
			t.tween_property(pic, "scale", Vector2.ONE, 0.32).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
			t.tween_property(pic, "modulate:a", 1.0, 0.2)


## The finished battle once more, and back to this same result. Nothing is judged twice.
func _look_back(j: Dictionary) -> void:
	j["told"] = true
	Fights.look_back({"setup": j["fought"]["setup"], "battle": j["fought"]["battle"], "purpose": "challenge", "title": c["name"], "after": true, "can_redraft": false,
		"then": func(_r: Dictionary) -> void: App.back({"result": j})})


## What the next medal still wants, with how near this try was.
static func next_goal(j: Dictionary) -> String:
	if not j["won"]:
		if Medal.RANK[j.get("before", "none")] > 0:
			return "Your %s stays. \"Call back your winners\" brings the fleet that won it. The battle, seen again, says what went wrong and what to change." % Medal.WORDS[j["before"]].to_lower()
		return "Win it first; the medals ask for more after that. The battle, seen again, says what went wrong and what to change."
	for l in j["lines"]:
		if not l[2]:
			var w := commas(l[1])
			var near := ""
			if w.begins_with("Win within"): near = " This one took %s." % UI.clock(j["secs"])
			elif w.begins_with("Spend"): near = " These cost %s." % UI.num(j["scrap"])
			elif w.begins_with("Finish"): near = " This time it was %d%%." % roundi(j["hull"] * 100)
			elif w.begins_with("Lose"): near = " This time it was %d." % j["lost"]
			return "%s asks: %s.%s" % [Medal.WORDS[l[0]], w.left(1).to_lower() + w.substr(1), near]
	return "Every medal is yours. There is nothing left to correct."


# ---- the rest ----

func on_back() -> bool:
	if args.get("answer", false):
		_show(c["id"], false)
		if Settings.pad: first_focus().grab_focus()
		return true
	return false


func first_focus() -> Control:
	if args.get("answer", false):
		return _go_button if not _go_button.disabled else desk.lineup.first()
	return _go_button if shelf_open(all.find(c) / 6) else _tiles[c["id"]]


func hints() -> Array:
	if args.get("answer", false):
		return [["focus_panels", "Ships or buttons"], ["go_back", "To the shelves"]]
	return [["deck_down" if Settings.pad else "deck_up", "Previous one"], ["deck_up" if Settings.pad else "deck_down", "Next one"], ["go_back", "Back"]]


func _unhandled_input(e: InputEvent) -> void:
	if UI.top_sheet():
		return
	if args.get("answer", false):
		if e.is_action_pressed("focus_panels"):
			get_viewport().set_input_as_handled()
			var f := get_viewport().gui_get_focus_owner()
			if f and desk.lineup.is_ancestor_of(f) and not _go_button.disabled:
				_go_button.grab_focus()
			elif desk.lineup.first():
				desk.lineup.first().grab_focus()
		return
	var step := int(e.is_action_pressed("deck_up")) - int(e.is_action_pressed("deck_down"))
	if not Settings.pad: step = -step # Page Down reads on, and so does the right shoulder button.
	if step != 0:
		get_viewport().set_input_as_handled()
		_show(all[posmod(all.find(c) + step, all.size())]["id"], false)
		if Settings.pad: first_focus().grab_focus()


func place() -> String:
	return c.get("env", "clear") if c else "clear"
