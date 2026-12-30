extends Node
## The one place where panels, buttons and words get their looks. See docs/UIKIT.md.
## Everything is made by a function here; screens never build a StyleBox or pick a font size themselves.

const PANEL := Color("080a0f")
const PANEL_A := 0.88
const TEXT := Color("f4eee4")
const DIM := Color("a9a59c")
const HALYARD := Color("cfe4ff")
const EMBER := Color("ff8a2e")
const COMPUTER := Color("58f0c0")
const YELLOW := Color("f0b840")
## Lit squares, rings and lines in the picture.
const BLUE := Color("8fd0ff")
const RED := Color("ff5a48")
const MARGIN := 40
## How far a teaching note keeps from the panels beside it.
const NOTE_AIR := 16

## These three follow the colour setting.
var GOOD := COMPUTER
var BAD := EMBER
var FIT := BLUE
var NOFIT := RED

var regular: FontFile = load("res://fonts/Barlow-Regular.ttf")
var medium: FontFile = load("res://fonts/Barlow-Medium.ttf")
var semibold: FontFile = load("res://fonts/Barlow-SemiBold.ttf")
var bold: FontFile = load("res://fonts/Barlow-Bold.ttf")
var theme := Theme.new()

var _sheets: Array[Sheet] = []
var _sheet_layer: CanvasLayer
var _toast_box: VBoxContainer
var _tip: PanelContainer
var _tip_for: Control
var _tip_wait := 0.0
var _note_layer: CanvasLayer
var _last_hover_sound := 0


func _enter_tree() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for f in [regular, medium, semibold, bold]:
		f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		f.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
	rebuild_theme()
	Settings.changed.connect(func(k: String) -> void:
		if k.begins_with("access/"): rebuild_theme())


func _ready() -> void:
	get_tree().root.theme = theme
	_note_layer = _layer(40)
	_sheet_layer = _layer(50)
	var tl := _layer(60)
	_toast_box = VBoxContainer.new()
	_toast_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 108)
	_toast_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast_box.alignment = BoxContainer.ALIGNMENT_BEGIN
	_toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_box.theme = theme
	tl.add_child(_toast_box)
	toasts_from()
	var pl := _layer(70)
	_tip = slab(HALYARD)
	_tip.visible = false
	_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tip.theme = theme
	pl.add_child(_tip)
	get_viewport().gui_focus_changed.connect(_on_focus)


func _layer(n: int) -> CanvasLayer:
	var l := CanvasLayer.new()
	l.layer = n
	add_child(l)
	return l


func text_scale() -> float:
	return Settings.get_v("access/text_scale")


## True when movement should be cut short: reduced motion.
func still() -> bool:
	return Settings.get_v("access/reduced_motion")


# ---- the theme ----

func box(bg: Color, line := Color.TRANSPARENT, pad := Vector4(18, 11, 18, 12), line_w := 3) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = line
	s.border_width_top = line_w
	s.content_margin_left = pad.x
	s.content_margin_top = pad.y + line_w
	s.content_margin_right = pad.z
	s.content_margin_bottom = pad.w
	s.anti_aliasing = false
	return s


func rebuild_theme() -> void:
	match Settings.get_v("access/palette"):
		"blue_yellow": GOOD = Color("6cc4ff"); BAD = Color("ffd23e"); FIT = Color("6cc4ff"); NOFIT = Color("ffd23e")
		"high_contrast": GOOD = Color("7dffd8"); BAD = Color("ffb35c"); FIT = Color.WHITE; NOFIT = Color("ff7a3a")
		_: GOOD = COMPUTER; BAD = EMBER; FIT = BLUE; NOFIT = RED
	var k: float = text_scale()
	var panel := Color(PANEL, 0.97 if Settings.get_v("access/palette") == "high_contrast" else PANEL_A)
	var t := theme
	t.default_font = medium
	t.default_font_size = int(22 * k)
	for v in [["Huge", 72, bold], ["Big", 40, semibold], ["Title", 28, semibold], ["Head", 22, semibold], ["Body", 22, medium], ["Small", 18, medium], ["Num", 20, semibold]]:
		t.set_type_variation(v[0], "Label")
		t.set_font("font", v[0], v[2])
		t.set_font_size("font_size", v[0], int(v[1] * k))
		t.set_constant("line_spacing", v[0], -2)
	t.set_color("font_color", "Label", TEXT)
	for a in [["", HALYARD], ["Ember", EMBER], ["Computer", COMPUTER], ["Yellow", YELLOW]]:
		t.set_type_variation("Slab" + a[0], "PanelContainer")
		t.set_stylebox("panel", "Slab" + a[0], box(panel, a[1]))
		t.set_type_variation("Fill" + a[0], "PanelContainer")
		t.set_stylebox("panel", "Fill" + a[0], box(a[1], a[1]))
		_button_style("Tab" + a[0], a[1], panel, Vector4(18, 9, 18, 11))
		_button_style("Chip" + a[0], a[1], panel, Vector4(12, 5, 12, 7), 2)
	_button_style("Button", HALYARD, panel, Vector4(18, 9, 18, 11))
	t.set_type_variation("Clear", "PanelContainer")
	t.set_stylebox("panel", "Clear", StyleBoxEmpty.new())
	# Filled buttons, for the one thing most people want next.
	for a in [["Go", HALYARD], ["GoEmber", EMBER], ["GoComputer", COMPUTER]]:
		t.set_type_variation(a[0], "Button")
		var pad := Vector4(22, 10, 22, 12)
		t.set_stylebox("normal", a[0], box(a[1], a[1], pad))
		t.set_stylebox("hover", a[0], box(a[1].lightened(0.35), Color.WHITE, pad))
		t.set_stylebox("pressed", a[0], box(a[1].darkened(0.2), a[1], pad))
		t.set_stylebox("disabled", a[0], box(Color(a[1], 0.25), Color(a[1], 0.4), pad))
		t.set_stylebox("focus", a[0], _focus())
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			t.set_color(c, a[0], PANEL)
		t.set_color("font_disabled_color", a[0], Color(TEXT, 0.6))
		t.set_font("font", a[0], semibold)
	# Rows in lists: no line, lights up on hover.
	t.set_type_variation("Row", "Button")
	var rp := Vector4(10, 6, 10, 7)
	t.set_stylebox("normal", "Row", box(Color(HALYARD, 0.0), Color.TRANSPARENT, rp, 0))
	t.set_stylebox("hover", "Row", box(Color(HALYARD, 0.12), Color.TRANSPARENT, rp, 0))
	t.set_stylebox("pressed", "Row", box(Color(HALYARD, 0.24), Color.TRANSPARENT, rp, 0))
	t.set_stylebox("hover_pressed", "Row", box(Color(HALYARD, 0.3), Color.TRANSPARENT, rp, 0))
	t.set_stylebox("disabled", "Row", box(Color(HALYARD, 0.0), Color.TRANSPARENT, rp, 0))
	t.set_stylebox("focus", "Row", _focus())
	t.set_color("font_disabled_color", "Row", Color(TEXT, 0.4))
	# A ship in the picture is a button of its own size: nothing but a breath of light until it is pointed at.
	for a in [["Ship", 0.0, 0.0], ["ShipEmpty", 0.03, 0.28]]:
		t.set_type_variation(a[0], "Button")
		for st in [["normal", 0.0], ["hover", 0.07], ["pressed", 0.14], ["disabled", 0.0]]:
			var b := box(Color(HALYARD, a[1] + st[1]), Color(HALYARD, a[2]), Vector4(8, 8, 8, 8), 0)
			b.set_border_width_all(2 if a[2] > 0.0 else 0)
			t.set_stylebox(st[0], a[0], b)
		t.set_stylebox("focus", a[0], _focus())
	for a in [["Tag", HALYARD], ["TagEmber", EMBER]]:
		t.set_type_variation(a[0], "PanelContainer")
		t.set_stylebox("panel", a[0], box(Color(panel, panel.a * 0.86), a[1], Vector4(12, 3, 12, 6), 2))
	# Words you type.
	for s in ["normal", "focus", "read_only"]:
		var b := box(Color("11151e"), HALYARD, Vector4(12, 6, 12, 8), 0)
		b.set_border_width_all(2)
		b.border_color = TEXT if s == "focus" else Color(TEXT, 0.35)
		t.set_stylebox(s, "LineEdit", b)
		t.set_stylebox(s, "TextEdit", b)
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_color("font_color", "TextEdit", TEXT)
	t.set_color("caret_color", "LineEdit", HALYARD)
	t.set_color("selection_color", "LineEdit", Color(HALYARD, 0.35))
	# Sliders and scroll bars.
	var track := StyleBoxFlat.new()
	track.bg_color = Color(TEXT, 0.25)
	track.content_margin_top = 4; track.content_margin_bottom = 4
	var filled := track.duplicate()
	filled.bg_color = HALYARD
	t.set_stylebox("slider", "HSlider", track)
	t.set_stylebox("grabber_area", "HSlider", filled)
	t.set_stylebox("grabber_area_highlight", "HSlider", filled)
	var knob := _knob(TEXT)
	t.set_icon("grabber", "HSlider", knob)
	t.set_icon("grabber_highlight", "HSlider", _knob(Color.WHITE))
	t.set_icon("grabber_disabled", "HSlider", knob)
	for o in ["VScrollBar", "HScrollBar"]:
		var st := StyleBoxFlat.new()
		st.bg_color = Color(TEXT, 0.08)
		for m in ["left", "right", "top", "bottom"]:
			st.set("content_margin_" + m, 4)
		t.set_stylebox("scroll", o, st)
		for g in ["grabber", "grabber_highlight", "grabber_pressed"]:
			var gb := StyleBoxFlat.new()
			gb.bg_color = Color(HALYARD, 0.45 if g == "grabber" else 0.8)
			t.set_stylebox(g, o, gb)
	t.set_stylebox("panel", "ScrollContainer", StyleBoxEmpty.new())
	t.set_stylebox("focus", "ScrollContainer", StyleBoxEmpty.new())
	t.set_constant("separation", "HBoxContainer", 10)
	t.set_constant("separation", "VBoxContainer", 6)
	t.set_constant("h_separation", "HFlowContainer", 10)
	t.set_constant("v_separation", "HFlowContainer", 10)
	var sep := StyleBoxLine.new()
	sep.color = Color(TEXT, 0.18)
	t.set_stylebox("separator", "HSeparator", sep)


func _button_style(name: String, accent: Color, panel: Color, pad: Vector4, line := 3) -> void:
	var t := theme
	if name != "Button":
		t.set_type_variation(name, "Button")
	t.set_stylebox("normal", name, box(panel, accent, pad, line))
	t.set_stylebox("hover", name, box(Color("1a2130"), Color.WHITE, pad, line))
	t.set_stylebox("pressed", name, box(accent, accent, pad, line))
	t.set_stylebox("hover_pressed", name, box(accent.lightened(0.3), Color.WHITE, pad, line))
	t.set_stylebox("disabled", name, box(Color(PANEL, 0.6), Color(accent, 0.3), pad, line))
	t.set_stylebox("focus", name, _focus())
	for c in ["font_color", "font_hover_color", "font_focus_color"]:
		t.set_color(c, name, TEXT)
	t.set_color("font_pressed_color", name, PANEL)
	t.set_color("font_hover_pressed_color", name, PANEL)
	t.set_color("font_disabled_color", name, Color(TEXT, 0.4))
	t.set_font("font", name, medium)
	t.set_font_size("font_size", name, int((18 if name.begins_with("Chip") else 22) * text_scale()))


func _focus() -> StyleBoxFlat:
	var f := StyleBoxFlat.new()
	f.draw_center = false
	f.set_border_width_all(3)
	f.border_color = Color.WHITE
	f.set_expand_margin_all(4)
	return f


func _knob(c: Color) -> ImageTexture:
	var n := int(24 * text_scale())
	# No empty edges: the slider keeps the whole picture on its track, so they would hold the knob short of both ends.
	var im := Image.create(n * 2 / 5, n, false, Image.FORMAT_RGBA8)
	im.fill(c)
	return ImageTexture.create_from_image(im)


# ---- building blocks ----

func _name_of(accent: Color) -> String:
	return {EMBER: "Ember", COMPUTER: "Computer", YELLOW: "Yellow"}.get(accent, "")


## Dark see-through panel with a coloured top line. `filled` makes the whole panel the accent colour with dark words.
func slab(accent := HALYARD, filled := false) -> PanelContainer:
	var p := PanelContainer.new()
	p.theme_type_variation = ("Fill" if filled else "Slab") + _name_of(accent)
	return p


## `kind`: Huge, Big, Title, Head, Body, Small, Num.
func label(text: String, kind := "Body", color := TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = kind
	if color != TEXT:
		l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func wrapped(text: String, kind := "Body", color := TEXT, width := 0.0) -> Label:
	var l := label(text, kind, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = width
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


## Wrapped words in which `{action}` is drawn as the key or button that action is on.
func keyed(text: String, kind := "Body", width := 0.0) -> Control:
	if not "{" in text:
		return wrapped(text, kind, TEXT, width)
	var f := HFlowContainer.new()
	var font: Font = theme.get_font("font", kind) if theme.has_font("font", kind) else theme.default_font
	var px: int = theme.get_font_size("font_size", kind) if theme.has_font_size("font_size", kind) else theme.default_font_size
	f.add_theme_constant_override("h_separation", ceili(font.get_string_size(" ", 0, -1, px).x))
	f.add_theme_constant_override("v_separation", 0)
	f.custom_minimum_size.x = width
	f.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	f.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for w in text.split(" ", false):
		var a := w.find("{")
		var b := w.find("}")
		if a < 0 or b < a:
			f.add_child(label(w, kind))
			continue
		var h := hbox(1)
		if a > 0:
			h.add_child(label(w.substr(0, a), kind))
		h.add_child(Glyph.make(w.substr(a + 1, b - a - 1)))
		if b + 1 < w.length():
			h.add_child(label(w.substr(b + 1), kind))
		f.add_child(h)
	return f


func vbox(sep := 6) -> VBoxContainer:
	var b := VBoxContainer.new()
	b.add_theme_constant_override("separation", sep)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b


func hbox(sep := 10) -> HBoxContainer:
	var b := HBoxContainer.new()
	b.add_theme_constant_override("separation", sep)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b


func flow(sep := 10) -> HFlowContainer:
	var b := HFlowContainer.new()
	b.add_theme_constant_override("h_separation", sep)
	b.add_theme_constant_override("v_separation", sep)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b


func spacer(px := 0.0) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(px, px)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if px == 0.0:
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return c


## A slab with a heading and a line of text. Returns the slab; `get_meta("title")` and `get_meta("body")` are the labels.
func info(title: String, body := "", accent := HALYARD, filled := false) -> PanelContainer:
	var p := slab(accent, filled)
	var v := vbox(0)
	var ink := PANEL if filled else TEXT
	var a := label(title, "Title", ink)
	var b := label(body, "Body", ink)
	b.visible = body != ""
	v.add_child(a)
	v.add_child(b)
	p.add_child(v)
	p.set_meta("title", a)
	p.set_meta("body", b)
	return p


func scroll(content: Control, min_height := 0.0) -> ScrollContainer:
	var s := ScrollContainer.new()
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	s.follow_focus = true
	s.custom_minimum_size.y = min_height
	s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.add_child(content)
	return s


## `kind`: Button, Tab, TabEmber, TabComputer, Chip, ChipEmber, Go, GoEmber, GoComputer, Row.
func button(text: String, pressed := Callable(), kind := "Tab", tip_text := "") -> Button:
	var b := Button.new()
	b.text = text
	b.theme_type_variation = kind
	if kind == "Row":
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	if pressed.is_valid():
		b.pressed.connect(pressed)
	alive(b)
	if tip_text != "":
		tip(b, tip_text)
	return b


## A button holding any control (cards, rows with icons). The content does not catch the mouse.
func card(content: Control, pressed := Callable(), kind := "Tab", tip_text := "") -> Button:
	var b := button("", pressed, kind, tip_text)
	var m := MarginContainer.new()
	var st := theme.get_stylebox("normal", kind)
	for side in [["left", SIDE_LEFT], ["top", SIDE_TOP], ["right", SIDE_RIGHT], ["bottom", SIDE_BOTTOM]]:
		m.add_theme_constant_override("margin_" + side[0], int(st.get_margin(side[1])))
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	m.add_child(content)
	b.add_child(m)
	var fit := func() -> void: b.custom_minimum_size = m.get_combined_minimum_size()
	m.minimum_size_changed.connect(fit)
	fit.call_deferred()
	b.set_meta("ink", content)
	b.toggled.connect(func(_on: bool) -> void: _ink(b))
	return b


## Dark words on a filled card, light words otherwise.
func _ink(b: Button) -> void:
	for l: Node in (b.get_meta("ink") as Control).find_children("*", "Label", true, false) + [b.get_meta("ink")]:
		if l is Label and not l.has_meta("keep"):
			if b.button_pressed:
				l.add_theme_color_override("font_color", PANEL)
			else:
				l.remove_theme_color_override("font_color")


## A row of toggles where one is always on. `items`: [[id, text, tip?], ..]. `chosen` is called with the id.
func tabs(items: Array, current: Variant, chosen: Callable, kind := "Tab") -> HFlowContainer:
	var row := flow()
	var group := ButtonGroup.new()
	for it in items:
		var b := button(it[1], Callable(), kind, it[2] if it.size() > 2 else "")
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = str(it[0]) == str(current)
		b.set_meta("id", it[0])
		b.pressed.connect(func() -> void: chosen.call(it[0]))
		row.add_child(b)
	return row


func select_tab(row: Control, id: Variant) -> void:
	for b in row.get_children():
		if b is Button:
			b.set_pressed_no_signal(str(b.get_meta("id")) == str(id))


## "Aim [====  ]": returns the row; `get_meta("bar")` is the Bar.
func bar_row(text: String, tint := HALYARD, width := 170.0) -> HBoxContainer:
	var h := hbox(12)
	var l := label(text)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var b := Bar.make(tint, width)
	h.add_child(l)
	h.add_child(b)
	h.set_meta("bar", b)
	h.set_meta("label", l)
	return h


## Left / right chooser: `options` is [[id, words], ..].
func stepper(options: Array, current: Variant, chosen: Callable, width := 260.0) -> Button:
	var s := Stepper.new()
	s.setup(options, current, chosen, width)
	alive(s)
	return s


func toggle(on: bool, changed: Callable) -> Button:
	return stepper([[false, "Off"], [true, "On"]], on, changed)


func slider(value: float, lo: float, hi: float, step: float, changed: Callable, show_as := Callable()) -> HBoxContainer:
	var h := hbox(12)
	var s := HSlider.new()
	s.min_value = lo; s.max_value = hi; s.step = step; s.value = value
	s.custom_minimum_size = Vector2(230, 30)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var fmt := show_as if show_as.is_valid() else func(v: float) -> String: return "%d%%" % roundi(v * 100)
	var l := label(fmt.call(value), "Num")
	l.custom_minimum_size.x = 64 * text_scale()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	s.value_changed.connect(func(v: float) -> void:
		l.text = fmt.call(v)
		changed.call(v))
	h.add_child(s)
	h.add_child(l)
	h.set_meta("focus", s)
	return h


func line_edit(text: String, placeholder := "", max_len := 40) -> LineEdit:
	var e := LineEdit.new()
	e.text = text
	e.placeholder_text = placeholder
	e.max_length = max_len
	e.custom_minimum_size.x = 320
	e.context_menu_enabled = false
	return e


func icon(name: String, px := 22.0, tint := TEXT) -> Icon:
	return Icon.make(name, px * text_scale(), tint)


## Gives a button weight: it dips when pressed, springs back, and clicks.
func alive(b: BaseButton) -> void:
	var dip: Array[Tween] = [null]
	b.button_down.connect(func() -> void:
		b.pivot_offset = b.size / 2.0
		if not still():
			dip[0] = b.create_tween()
			dip[0].tween_property(b, "scale", Vector2.ONE * 0.965, 0.05))
	b.button_up.connect(func() -> void:
		# A quick tap lets go before the dip has begun, and it must not begin then.
		var dipped := dip[0] != null
		if dipped:
			dip[0].kill()
			dip[0] = null
		if (dipped or b.scale != Vector2.ONE) and is_instance_valid(b) and b.is_inside_tree():
			b.create_tween().tween_property(b, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT))
	b.pressed.connect(func() -> void: sound("click"))
	b.mouse_entered.connect(func() -> void:
		if not b.disabled and Time.get_ticks_msec() - _last_hover_sound > 60:
			_last_hover_sound = Time.get_ticks_msec()
			sound("hover"))


## Slides a control in from a side with a little overshoot. Call after it has been placed.
func arrive(c: Control, from := Vector2(0, 14), delay := 0.0) -> void:
	if still() or App.is_scripted():
		return
	c.modulate.a = 0.0
	var t := c.create_tween().set_parallel()
	t.tween_property(c, "modulate:a", 1.0, 0.18).set_delay(delay)
	if not c.get_parent() is Container:
		var at := c.position
		c.position = at + from
		t.tween_property(c, "position", at, 0.3).set_delay(delay).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Plays an effect if the sound system is there. Names are listed in docs/UIKIT.md.
func sound(name: String, volume := 0.0) -> void:
	App.sound(name, volume)


# ---- tips: plain explanations, on hover or when a gamepad rests on something ----

func tip(c: Control, text: String, title := "") -> void:
	var fresh := not c.has_meta("tip")
	c.set_meta("tip", text)
	c.set_meta("tip_title", title)
	if not fresh:
		if _tip_for == c and _tip.visible:
			_show_tip(c)
		return
	c.mouse_entered.connect(func() -> void: _want_tip(c))
	c.mouse_exited.connect(func() -> void: _drop_tip(c))
	c.tree_exiting.connect(func() -> void: _drop_tip(c))
	c.focus_exited.connect(func() -> void: _drop_tip(c))


func _want_tip(c: Control, extra := 0.0) -> void:
	_tip.visible = false
	_tip_for = c
	_tip_wait = {"quick": 0.1, "normal": 0.35, "slow": 0.9}[Settings.get_v("play/tooltips")] + extra


func _drop_tip(c: Control) -> void:
	if _tip_for == c:
		_tip_for = null
		_tip.visible = false


func _on_focus(c: Control) -> void:
	if Settings.pad and c.has_meta("tip"):
		_want_tip(c, 0.4)
	elif _tip_for and _tip_for != c:
		_drop_tip(_tip_for)


func _process(dt: float) -> void:
	if _tip_for and not _tip.visible:
		_tip_wait -= dt
		if _tip_wait <= 0.0 and is_instance_valid(_tip_for) and _tip_for.is_visible_in_tree():
			_show_tip(_tip_for)


func _show_tip(c: Control) -> void:
	var text: String = c.get_meta("tip")
	if text == "":
		return
	for x in _tip.get_children():
		_tip.remove_child(x)
		x.queue_free()
	var v := vbox(0)
	if c.get_meta("tip_title") != "":
		v.add_child(label(c.get_meta("tip_title"), "Head"))
	var l := label(text, "Small")
	if l.get_minimum_size().x > 380 or text.length() > 48:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 380 * text_scale()
	v.add_child(l)
	_tip.add_child(v)
	_tip.reset_size()
	_tip.visible = true
	await get_tree().process_frame
	if not is_instance_valid(c) or not c.is_inside_tree():
		_tip.visible = false
		return
	_tip.reset_size()
	var r := c.get_global_rect()
	var view := get_viewport().get_visible_rect().size
	var p := Vector2(r.position.x, r.end.y + 10)
	if p.y + _tip.size.y > view.y - 8:
		p.y = r.position.y - _tip.size.y - 10
	p.x = clampf(p.x, 8, view.x - _tip.size.x - 8)
	p.y = clampf(p.y, 8, view.y - _tip.size.y - 8)
	_tip.position = p


# ---- toasts, notes, questions ----

## A line that fades by itself. `kind`: "info", "good", "bad".
func toast(text: String, kind := "info", action := "", act := Callable()) -> void:
	var p := slab({"info": HALYARD, "good": COMPUTER, "bad": EMBER}[kind])
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Solid, for the same reason as a note.
	var back: StyleBox = theme.get_stylebox("panel", p.theme_type_variation).duplicate()
	if back is StyleBoxFlat:
		back.bg_color.a = 0.97
	p.add_theme_stylebox_override("panel", back)
	var h := hbox()
	if kind != "info":
		h.add_child(icon("ok" if kind == "good" else "warn", 22, GOOD if kind == "good" else BAD))
	h.add_child(label(text))
	if action != "":
		h.add_child(button(action, func() -> void:
			act.call()
			p.queue_free(), "Chip"))
	p.add_child(h)
	# Said again, it takes the place of what it says again.
	for old in _toast_box.get_children():
		if old.get_meta("words", "") == text:
			_toast_box.remove_child(old)
			old.queue_free()
	p.set_meta("words", text)
	_toast_box.add_child(p)
	while _toast_box.get_child_count() > 3:
		var old := _toast_box.get_child(0)
		_toast_box.remove_child(old)
		old.queue_free()
	p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	arrive(p)
	sound("error" if kind == "bad" else "confirm")
	var t := p.create_tween()
	t.tween_interval(2.2 + text.length() * 0.045)
	t.tween_property(p, "modulate:a", 0.0, 0.4)
	t.tween_callback(p.queue_free)


## Where the first toast stands, from the top of the picture. A screen whose buttons are up there sets it lower.
func toasts_from(y := 108.0) -> void:
	_toast_box.offset_top = y
	_toast_box.offset_bottom = y


func clear_toasts() -> void:
	for t in _toast_box.get_children():
		t.queue_free()


## A teaching note with a "Got it" button, beside a control if given.
## `clear`: gives rects of the screen that the note should not cover; it takes the place that covers least of them.
func note(title: String, text: String, at: Control = null, clear := Callable()) -> void:
	for n in _note_layer.get_children():
		n.queue_free()
	var p := slab(COMPUTER)
	# Solid: a note may lie on other words, and those must not show through.
	var back: StyleBox = theme.get_stylebox("panel", p.theme_type_variation).duplicate()
	if back is StyleBoxFlat:
		back.bg_color.a = 1.0
		p.add_theme_stylebox_override("panel", back)
	var v := vbox(8)
	var head := hbox()
	head.add_child(icon("hint", 24, COMPUTER))
	head.add_child(label(title, "Title"))
	v.add_child(head)
	v.add_child(keyed(text, "Body", 400 * text_scale() * (1.0 if not big_text() else (0.9 if clear.is_valid() else 1.35))))
	var ok := button("Got it", p.queue_free, "Chip")
	ok.size_flags_horizontal = Control.SIZE_SHRINK_END
	v.add_child(ok)
	p.add_child(v)
	p.theme = theme
	_note_layer.add_child(p)
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_instance_valid(p):
		return
	p.reset_size()
	var view := get_viewport().get_visible_rect().size
	var last := (view - p.size - Vector2(MARGIN, 8)).max(Vector2(8, 8))
	var first := Vector2(MARGIN, 24).min(last)
	var pos := Vector2((view.x - p.size.x) / 2.0, view.y - p.size.y - 190)
	if at and is_instance_valid(at) and at.is_inside_tree():
		var r := at.get_global_rect()
		pos = Vector2(r.end.x + 20, r.position.y) if r.end.x + p.size.x + 28 < view.x else Vector2(r.position.x - p.size.x - 20, r.position.y)
		if pos.x < first.x:
			pos = Vector2(r.position.x, r.end.y + 16)
		if r.size.x > view.x * 0.4 and r.position.y > p.size.y + 24:
			pos = Vector2(r.end.x - p.size.x if big_text() else r.position.x, r.position.y - p.size.y - 16)
	pos = pos.clamp(first, last)
	p.position = _clearest(pos, p.size, first, last, clear.call()) if clear.is_valid() else pos
	arrive(p)
	sound("notice")


## The place nearest to `pos`, between `first` and `last`, for a panel of this size that covers least of what must stay in
## sight, and leaves some air around it.
func _clearest(pos: Vector2, s: Vector2, first: Vector2, last: Vector2, clear: Array) -> Vector2:
	var best := pos
	var least := INF
	var room := (last - Vector2(0, 50) - first).max(Vector2.ZERO) # the strip of keys along the bottom stays free
	var spots := [pos]
	for iy in 9:
		for ix in 13:
			spots.append(first + room * Vector2(ix / 12.0, iy / 8.0))
	for q: Vector2 in spots:
		var cost := q.distance_to(pos) * 0.04
		for r: Rect2 in clear:
			cost += r.intersection(Rect2(q, s).grow(NOTE_AIR)).get_area() * 0.02
		if cost < least:
			least = cost
			best = q
	return best.round()


## Is a teaching note up and unread?
func noted() -> bool:
	return _note_layer.get_children().any(func(n: Node) -> bool: return not n.is_queued_for_deletion())


## Words are so large that panels should say less at once, to leave the ship its room.
func big_text() -> bool:
	return text_scale() > 1.25


func close_notes() -> void:
	for n in _note_layer.get_children():
		n.queue_free()


## Opens a sheet over everything: fill `sheet.body`, then `sheet.show_up()`. Back, Escape or B closes it.
func sheet(title: String, sub := "", accent := HALYARD, width := 760.0) -> Sheet:
	var s := Sheet.new()
	s.theme = theme
	s.setup(title, sub, accent, width)
	_sheet_layer.add_child(s)
	_sheets.append(s)
	s.closed.connect(func() -> void: _sheets.erase(s))
	return s


func top_sheet() -> Sheet:
	return _sheets.back() if not _sheets.is_empty() else null


func close_sheets() -> void:
	for s in _sheets.duplicate():
		s.close()


## `if await UI.confirm("Clear this ship?", "All 14 parts come out.", "Clear it"): ..`
func confirm(title: String, text: String, yes := "Yes", no := "No", danger := false) -> bool:
	var s := sheet(title, "", EMBER if danger else HALYARD, 560)
	s.body.add_child(wrapped(text))
	var answer := [false]
	var row := hbox()
	row.alignment = BoxContainer.ALIGNMENT_END
	var n := button(no, s.close)
	row.add_child(n)
	row.add_child(button(yes, func() -> void:
		answer[0] = true
		s.close(), "GoEmber" if danger else "Go"))
	s.body.add_child(spacer(6))
	s.body.add_child(row)
	s.show_up(n if danger else row.get_child(1))
	await s.closed
	return answer[0]


## Asks for a line of words. Gives a letter board when a gamepad is in use. "" when cancelled.
func ask_text(title: String, start := "", yes := "Save", max_len := 32) -> String:
	var s := sheet(title, "", HALYARD, 720)
	var e := line_edit(start, "", max_len)
	s.body.add_child(e)
	var out := [""]
	var done := func(_t := "") -> void:
		out[0] = e.text.strip_edges()
		s.close()
	e.text_submitted.connect(done)
	var first: Control = e
	if Settings.pad:
		var grid := GridContainer.new()
		grid.columns = 11
		for ch in "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-'":
			var b := button(ch, Callable(), "Chip")
			b.custom_minimum_size = Vector2(52, 44)
			b.pressed.connect(func() -> void:
				if e.text.length() < max_len:
					var last := e.text.right(1)
					e.text += ch if last in ["", " ", "-"] else ch.to_lower())
			grid.add_child(b)
			if first == e:
				first = b
		grid.add_child(button("Space", func() -> void: e.text += " ", "Chip"))
		grid.add_child(button("Rub out", func() -> void: e.text = e.text.left(-1), "Chip"))
		s.body.add_child(grid)
	var row := hbox()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_child(button("Cancel", s.close))
	row.add_child(button(yes, done, "Go"))
	s.body.add_child(row)
	s.show_up(first)
	e.select_all()
	e.caret_column = e.text.length()
	await s.closed
	return out[0]


# ---- numbers in words ----

func clock(seconds: float) -> String:
	var s := int(maxf(0.0, ceilf(seconds)))
	return "%d:%02d" % [s / 60, s % 60]


## 1234.5 -> "1,235"; small numbers keep one place.
func num(v: float, places := 0) -> String:
	var s := String.num(v, places)
	if places > 0 and not "." in s:
		s += "." + "0".repeat(places)
	var cut := s.find(".")
	var i := (cut if cut >= 0 else s.length()) - 3
	while i > (1 if v < 0 else 0):
		s = s.insert(i, ",")
		i -= 3
	return s


func size_word(s: String) -> String:
	return {"S": "Small", "M": "Medium", "L": "Large", "long": "Long"}.get(s, s)


func count(n: int, one: String, many := "") -> String:
	return "%d %s" % [n, one if n == 1 else (many if many != "" else one + "s")]
