extends Screen
## How the campaign ends: a place, a few pictures of it, and the people in it saying what became of them.
## args: {"ending": one of Core.book()["endings"], its lines already chosen}

const TITLE := 4.2

var _scene: EndingScene
var _lines := []
var _at := -1
var _wait := TITLE
var _title: Control
var _panel: PanelContainer
var _emblem: Emblem
var _name: Label
var _role: Label
var _text: Label
var _next: Button
var _skip: Button
var _dark: ColorRect
var _cut: Tween


func open() -> void:
	var e: Dictionary = args.get("ending", {})
	if e.is_empty():
		e = _pictured(args.get("id", "open_yard"), args.get("flag", "shared"))
	_lines = e["lines"]
	_scene = EndingScene.make(e["id"])
	add_child(_scene)
	_dark = ColorRect.new()
	_dark.color = Color.BLACK
	_dark.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dark)
	var v := UI.vbox(2)
	_title = v
	v.position = Vector2(UI.MARGIN + 40, 70)
	add_child(v)
	var name := UI.label(e["title"], "Huge")
	name.add_theme_constant_override("outline_size", 14)
	name.add_theme_color_override("font_outline_color", Color(0.02, 0.025, 0.04, 0.55))
	v.add_child(name)
	_make_panel()
	_scene.shot(0)
	Music.play("ending_mend" if e["id"] == "open_yard" else "ending_forge", "menu")
	if UI.still() or App.is_scripted():
		_dark.color.a = 0.0
	else:
		create_tween().tween_property(_dark, "color:a", 0.0, 2.4)
	if not Saves.profile["campaign"].has("endings"):
		Saves.profile["campaign"]["endings"] = {}
	Saves.profile["campaign"]["endings"][e["id"]] = true
	Saves.touch()


func music() -> String:
	return "" # its own, started with the picture


func hints() -> Array:
	return [["ui_accept", "Go on"], ["go_back", "The front line"]]


func first_focus() -> Control:
	return _next


func on_back() -> bool:
	App.go("campaign", {}, true)
	return true


func _make_panel() -> void:
	_panel = UI.slab()
	_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_panel.offset_left = 150
	_panel.offset_right = -150
	_panel.offset_bottom = -58
	_panel.offset_top = -58
	add_child(_panel)
	var h := UI.hbox(22)
	_panel.add_child(h)
	_emblem = Emblem.make("tarrow", 96)
	_emblem.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(_emblem)
	var v := UI.vbox(0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(v)
	var top := UI.hbox(10)
	_name = UI.label("", "Head")
	_role = UI.label("", "Small", UI.DIM)
	top.add_child(_name)
	top.add_child(_role)
	v.add_child(top)
	_text = UI.wrapped("", "Title")
	_text.add_theme_font_override("font", UI.medium)
	_text.custom_minimum_size.y = 62 * UI.text_scale() # two lines, so that the panel stands still
	v.add_child(_text)
	var b := UI.vbox(8)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(b)
	_next = UI.button("Next line", go_on, "Go")
	b.add_child(_next)
	_skip = UI.button("Skip", func() -> void: App.go("credits", {}, true), "Chip", "Straight to the credits.")
	_skip.size_flags_horizontal = Control.SIZE_SHRINK_END
	b.add_child(_skip)
	_panel.modulate.a = 0.0


func finished() -> bool:
	return _at >= _lines.size() - 1


## The next line, or the credits after the last.
func go_on() -> void:
	if finished():
		App.go("credits", {}, true)
		return
	_at += 1
	var l: Dictionary = _lines[_at]
	var p := Emblem.person(l["who"])
	var c := Emblem.accent(l["who"])
	_panel.theme_type_variation = "SlabEmber" if c == UI.EMBER else "Slab"
	_emblem.who = l["who"]
	_emblem.talking = true
	_emblem.queue_redraw()
	_name.text = p["name"]
	_name.add_theme_color_override("font_color", c)
	_role.text = p["role"]
	_text.text = l["text"]
	_wait = WarTalk.reading(l["text"]) + 1.6
	UI.sound(Emblem.voice(l["who"]))
	if _at == 0:
		_next.grab_focus()
		if UI.still() or App.is_scripted():
			_panel.modulate.a = 1.0
		else:
			create_tween().tween_property(_panel, "modulate:a", 1.0, 0.5)
	if finished():
		_next.text = "Credits"
		_skip.visible = false
	var s := _scene.shot_for(_at, _lines.size())
	if s != _scene.now:
		_cut_to(s)


## A short dip to black between two places.
func _cut_to(s: int) -> void:
	if _title and _title.modulate.a > 0.0:
		create_tween().tween_property(_title, "modulate:a", 0.0, 0.4)
	if UI.still() or App.is_scripted():
		_scene.shot(s)
		return
	if _cut:
		_cut.kill()
	_cut = create_tween()
	_cut.tween_property(_dark, "color:a", 1.0, 0.4)
	_cut.tween_callback(func() -> void: _scene.shot(s))
	_cut.tween_property(_dark, "color:a", 0.0, 0.7)


func _process(dt: float) -> void:
	if _scene:
		_scene.glide(dt)
	if UI.top_sheet() != null or App._busy:
		return
	_wait -= dt
	if _wait <= 0.0 and not finished():
		go_on()


# ---- for scripted pictures ----

## The ending as it reads with one campaign flag set.
static func _pictured(id: String, flag: String) -> Dictionary:
	for e in Core.book()["endings"]:
		if e["id"] == id:
			var out: Dictionary = e.duplicate()
			out["lines"] = e["lines"].filter(func(l: Dictionary) -> bool: return l.get("if") in [null, flag])
			return out
	return {}


## Straight to a line, and `secs` into its picture.
func dev_line(i: int, secs := 6.0) -> void:
	while _at < i:
		go_on()
	_title.modulate.a = 1.0 if _scene.now == 0 else 0.0
	_scene.glide(secs)
