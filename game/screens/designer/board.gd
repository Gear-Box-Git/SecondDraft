class_name DesignerBoard
extends Screen
## What the parts of the drawing board share. The board is one screen in four files, each adding to the one before:
## board.gd (this: what is where) < board_panels.gd (panels and their words) < board_carry.gd (views, and carrying parts)
## < designer.gd (opening, pointing, keys and gamepad, leaving).

var model := DesignModel.new()
var view: ShipView
var held: HeldPart
## Squares where the held part can go, per deck: deck -> {Vector2i: reason or ""}.
var _places := {}
var _target := {} # {deck, sq (anchor)} or {mount}
var _hover_part := -1
var _hover_mount := ""
var _cursor := {"deck": 0, "sq": Vector2i.ZERO}
var _cursor_mount := ""
var _by_cursor := false # last pointed with keys or a gamepad
var _mouse_down := Vector2.INF
var _drag := "" # "", "orbit", "carry"
var _press_part: Variant = null
var _start_design := {}
var _changed := false
var _suggestion := {}
var _eyed := ""
var _framed := Vector4.ZERO

var board: Control
var overlay: DesignOverlay
var picker: PartPicker
var numbers: NumbersPanel
var problems: ProblemsPanel
var note: Callout # says what the held part would do here
var hover_note: Callout
var labels: Array[Callout] = [] # the concept's call-outs on the lifted decks
var deck_tabs: HFlowContainer
var info: PanelContainer
var contents: PanelContainer
var next_card: Button
var bin: PanelContainer
var tools := {}
## The limits in force (a challenge, a duel) and where they are written; null on an ordinary day.
var rules: DraftRules
var rules_card: PanelContainer
var clock_card: PanelContainer
var _left: VBoxContainer
var _right: VBoxContainer
var _right_scroll: ScrollContainer
var _bottom: VBoxContainer


# ---- done further up, needed further down ----

func set_mode(_m: Variant, _at_once := false) -> void:
	pass


func _go_to_problem(_p: Dictionary) -> void:
	pass


func pick_up(_part: String, _turned: bool, _from: Variant) -> void:
	pass


func _aim(_t: Dictionary, _loose := Vector3.ZERO) -> void:
	pass


func cancel_held(_quiet := false) -> void:
	pass


func remove_held() -> void:
	pass


func _undo() -> void:
	pass


func _redo() -> void:
	pass


func _point(_at: Vector2) -> void:
	pass


func _point_nowhere() -> void:
	pass


func _show_hover() -> void:
	pass


func _test_fire() -> void:
	pass


func _done() -> void:
	pass


func _first_steps(_h: HeldPart) -> void:
	pass
