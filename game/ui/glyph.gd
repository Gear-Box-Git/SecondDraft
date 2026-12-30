class_name Glyph
extends Control
## Shows the key or gamepad button for an action, for whichever device the player last touched.

var action := "ui_accept":
	set(v):
		action = v
		refresh()
var _text := ""
var _kind := "key"
const SHORT := {"Escape": "Esc", "Delete": "Del", "PageUp": "PgUp", "PageDown": "PgDn", "Period": ".", "Comma": ",", "Equal": "+", "Minus": "-",
	"mouse:1": "Click", "mouse:2": "Right click", "mouse:3": "Middle click", "mouse:4": "Wheel", "mouse:5": "Wheel",
	"Left": "Left", "Right": "Right", "Up": "Up", "Down": "Down"}
const PAD_TEXT := {"lb": "LB", "rb": "RB", "lt": "LT", "rt": "RT", "select": "View", "start": "Menu", "l3": "L3", "r3": "R3"}


static func make(for_action: String) -> Glyph:
	var g := Glyph.new()
	g.action = for_action
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	g.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return g


func _ready() -> void:
	Settings.device_changed.connect(func(_p: bool) -> void: refresh())
	Settings.changed.connect(func(k: String) -> void:
		if k in ["binds", "access/text_scale", "control/pad_glyphs"]: refresh())
	refresh()


## Plain words for a bind code, for the settings screen.
static func words(code: String) -> String:
	if code.begins_with("ls") or code.begins_with("rs"):
		return ("Left" if code[0] == "l" else "Right") + " stick " + code.substr(3)
	if code.begins_with("dpad_"):
		return "D-pad " + code.substr(5)
	if PAD_TEXT.has(code):
		return PAD_TEXT[code]
	if Settings.PAD_BUTTONS.has(code):
		return face_name(code)
	var out := []
	for p in code.split("+"):
		out.append(SHORT.get(p, p))
	return "+".join(out)


## The name of the key or button an action is on now, for a sentence that cannot hold a picture.
static func named(for_action: String) -> String:
	var b: Array = Settings.binds.get(for_action, {}).get("pad" if Settings.pad else "keys", [])
	return words(b[0]) if not b.is_empty() else "nothing yet"


static func style() -> String:
	var s: String = Settings.get_v("control/pad_glyphs")
	if s != "auto":
		return s
	var n := Input.get_joy_name(0).to_lower()
	if "playstation" in n or "ps4" in n or "ps5" in n or "dualsense" in n or "dualshock" in n:
		return "playstation"
	return "switch" if "nintendo" in n or "switch" in n else "xbox"


static func face_name(code: String) -> String:
	match style():
		"playstation": return {"a": "Cross", "b": "Circle", "x": "Square", "y": "Triangle"}[code]
		"switch": return {"a": "B", "b": "A", "x": "Y", "y": "X"}[code]
	return code.to_upper()


func refresh() -> void:
	var code := ""
	if Settings.binds.has(action):
		var b: Array = Settings.binds[action]["pad" if Settings.pad else "keys"]
		code = b[0] if not b.is_empty() else ""
	else:
		code = {"ui_accept": "a" if Settings.pad else "Enter", "ui_cancel": "b" if Settings.pad else "Escape", "click": "a" if Settings.pad else "mouse:1",
			"drag": "" if Settings.pad else "Drag", "turn": "rs:left" if Settings.pad else "Right drag"}.get(action, "")
	visible = code != ""
	if code in ["a", "b", "x", "y"]:
		_kind = "face"
		_text = code
	elif code.begins_with("dpad_"):
		_kind = "dpad"
		_text = code.substr(5)
	elif code.length() > 3 and code[2] == ":" and code[1] == "s":
		_kind = "stick"
		_text = code[0].to_upper()
	else:
		_kind = "key"
		_text = words(code)
	var h := 26.0 * UI.text_scale()
	custom_minimum_size = Vector2(h, h)
	if _kind == "key":
		custom_minimum_size.x = maxf(h, UI.bold.get_string_size(_text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(h * 0.62)).x + h * 0.55)
	queue_redraw()


func _draw() -> void:
	var white := Color("f4eee4")
	var dark := Color("080a0f")
	var h := size.y
	var c := size / 2.0
	match _kind:
		"key":
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(white, 0.92)
			sb.set_corner_radius_all(int(h * 0.2))
			sb.border_width_bottom = 3
			sb.border_color = Color("9a968e")
			draw_style_box(sb, Rect2(Vector2.ZERO, size))
			var fs := int(h * 0.62)
			var w := UI.bold.get_string_size(_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			draw_string(UI.bold, Vector2((size.x - w) / 2.0, h * 0.68), _text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, dark)
		"face":
			draw_circle(c, h / 2.0, dark, true, -1, true)
			draw_circle(c, h / 2.0 - 1.5, white, false, 2.0, true)
			if style() == "playstation":
				var r := h * 0.22
				match _text:
					"a":
						draw_line(c - Vector2(r, r), c + Vector2(r, r), white, 2.5, true)
						draw_line(c + Vector2(r, -r), c + Vector2(-r, r), white, 2.5, true)
					"b": draw_circle(c, r, white, false, 2.5, true)
					"x": draw_rect(Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0), white, false, 2.5)
					"y": draw_polyline([c + Vector2(0, -r), c + Vector2(r, r * 0.8), c + Vector2(-r, r * 0.8), c + Vector2(0, -r)], white, 2.5, true)
			else:
				var t := face_name(_text)
				var fs := int(h * 0.66)
				var w := UI.bold.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
				draw_string(UI.bold, Vector2(c.x - w / 2.0, h * 0.73), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, white)
		"stick":
			draw_circle(c, h / 2.0 - 1.5, white, false, 2.0, true)
			draw_circle(c, h * 0.3, white, true, -1, true)
			var fs := int(h * 0.5)
			var w := UI.bold.get_string_size(_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			draw_string(UI.bold, Vector2(c.x - w / 2.0, h * 0.67), _text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, dark)
		"dpad":
			var a := h * 0.3
			draw_rect(Rect2(0, (h - a) / 2.0, h, a), Color(white, 0.45))
			draw_rect(Rect2((h - a) / 2.0, 0, a, h), Color(white, 0.45))
			var d: Vector2 = {"up": Vector2(0, -1), "down": Vector2(0, 1), "left": Vector2(-1, 0), "right": Vector2(1, 0)}[_text]
			draw_rect(Rect2(c + d * h * 0.35 - Vector2(a, a) / 2.0, Vector2(a, a)), white)
