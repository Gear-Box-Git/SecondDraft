class_name WarTalk
extends PanelContainer
## People talking on the radio while the war goes on, one line at a time, and the one choice each of them may put to you.

var war: Node
var _queue := []
var _seen := 0
var _left := 0.0
var _now := {}
var _emblem: Emblem
var _name: Label
var _role: Label
var _text: Label
var _more: Label


func _ready() -> void:
	theme_type_variation = "Slab"
	visible = false
	var h := UI.hbox(16)
	add_child(h)
	_emblem = Emblem.make("tarrow", 84)
	h.add_child(_emblem)
	var v := UI.vbox(0)
	h.add_child(v)
	var top := UI.hbox(10)
	_name = UI.label("", "Head")
	_role = UI.label("", "Small", UI.DIM)
	top.add_child(_name)
	top.add_child(_role)
	v.add_child(top)
	_text = UI.wrapped("", "Body", UI.TEXT, 500 * UI.text_scale())
	v.add_child(_text)
	_more = UI.label("", "Small", UI.DIM)
	v.add_child(_more)
	_seen = WarGame.memo.get("line", 0)
	gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed:
			next()
			accept_event())


## Low in the middle; above the button on the right and the news on the left when it would reach them, and to the right of the
## jobs and squads when it would reach those. `room` ends where the keys begin.
func place(room: Vector2, left: Array[Rect2], news: Rect2, hold: Rect2) -> void:
	if not visible:
		return
	reset_size()
	var x := (room.x - size.x) / 2.0 + 60.0
	var y := room.y - size.y
	for pass_ in 2:
		if x + size.x > hold.position.x - 8.0:
			y = minf(y, hold.position.y - 10.0 - size.y)
		if news.end.x > x - 8.0:
			y = minf(y, news.position.y - 8.0 - size.y)
		for r in left:
			if r.end.y > y - 8.0:
				x = maxf(x, r.end.x + 12.0)
	position = Vector2(clampf(x, 8, maxf(8.0, room.x - size.x - 8)), y)


func sync(lines: Array) -> void:
	for l in lines:
		if l["id"] > _seen:
			_seen = l["id"]
			_queue.append(l)
	if _now.is_empty() and not _queue.is_empty():
		next()
	_more.text = "" if _queue.is_empty() else "Click to go on"


## Enough time to read it, and a little to look up from it.
static func reading(text: String) -> float:
	return 2.4 + text.length() * 0.058


func next() -> void:
	if _queue.is_empty():
		_now = {}
		visible = false
		_emblem.talking = false
		return
	_now = _queue.pop_front()
	WarGame.memo["line"] = _now["id"]
	var p := Emblem.person(_now["who"])
	var c := Emblem.accent(_now["who"])
	theme_type_variation = "SlabEmber" if c == UI.EMBER else "Slab"
	_emblem.who = _now["who"]
	_emblem.talking = true
	_emblem.queue_redraw()
	_name.text = p["name"]
	_name.add_theme_color_override("font_color", c)
	_role.text = p["role"]
	_text.text = _now["text"]
	_more.text = "" if _queue.is_empty() else "Click to go on"
	_left = reading(_now["text"])
	if not visible:
		visible = true
		UI.arrive(self)
	UI.sound(Emblem.voice(_now["who"]))


func _process(dt: float) -> void:
	if _now.is_empty() or UI.top_sheet() != null or war.base_view != null:
		return
	_left -= dt
	if _left <= 0.0:
		next()


## The scene in which the story turns: whoever asks, what they ask, and two answers that both cost something.
static func choose(w: Node, c: Dictionary) -> void:
	if UI.top_sheet() != null or w.busy or w.leaving():
		return
	w.busy = true
	if w.base_view:
		w.close_base()
	if c["id"] == "foreman":
		var room := ForemanRoom.make(c)
		w.room = room
		w.add_child(room)
		App.refresh_hints()
		var i: int = await room.answered
		if not is_instance_valid(w) or not w.is_inside_tree():
			return
		w.room = null
		room.queue_free()
		w.belt.cam.make_current()
		Music.play("map")
		w.busy = false
		w.command({"c": "choose", "choice": c["id"], "option": i})
		WarGame.save_auto()
		App.refresh_hints()
		w.board.grab_focus()
		return
	var tint := Emblem.accent(c["who"])
	var p := Emblem.person(c["who"])
	var s := UI.sheet(p["name"], p["role"], tint, 980)
	s.must_choose = true
	var top := UI.hbox(22)
	var e := Emblem.make(c["who"], 170)
	e.talking = true
	top.add_child(e)
	var words := UI.wrapped(c["text"], "Title", UI.TEXT, 0)
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(words)
	s.body.add_child(top)
	s.body.add_child(UI.spacer(4))
	var picked := [-1]
	var row := UI.hbox(16)
	s.body.add_child(row)
	var first: Control = null
	for i in c["options"].size():
		var o: Array = c["options"][i]
		var v := UI.vbox(4)
		v.add_child(UI.wrapped(o[0], "Title"))
		v.add_child(UI.wrapped(o[1], "Body", UI.DIM))
		var b := UI.card(v, func() -> void:
			picked[0] = i
			s.close(), "TabEmber" if tint == UI.EMBER else "Tab")
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.size_flags_vertical = Control.SIZE_FILL
		row.add_child(b)
		if first == null:
			first = b
	s.body.add_child(UI.label("This stays decided.", "Small", UI.DIM))
	UI.sound(Emblem.voice(c["who"]))
	s.show_up(first)
	# The cross would leave the question hanging.
	for x: Node in s.panel.find_children("*", "Button", true, false):
		if x.focus_mode == Control.FOCUS_NONE and not s.body.is_ancestor_of(x):
			x.visible = false
	await s.closed
	w.busy = false
	if picked[0] >= 0:
		w.command({"c": "choose", "choice": c["id"], "option": picked[0]})
		WarGame.save_auto()


## New drawings, shown for a moment with the thing itself named large.
static func unlocked(names: Array, ember := false) -> void:
	for n: String in names:
		UI.toast("New drawing: %s. You can build it now." % n, "good")
