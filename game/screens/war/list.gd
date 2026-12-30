class_name WarList
extends ScrollContainer
## A list at the side of the map. It is as tall as what is in it, until there is no room; then it scrolls: by wheel, by its bar,
## and by itself to whatever has the focus.

## Room for the frame round what has the focus, which would be cut at the edge.
const AIR := 5

var rows: VBoxContainer


static func make(gap: int) -> WarList:
	var l := WarList.new()
	l.horizontal_scroll_mode = SCROLL_MODE_DISABLED
	l.follow_focus = true
	l.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := MarginContainer.new()
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "top", "right", "bottom"]:
		m.add_theme_constant_override("margin_" + side, AIR)
	l.add_child(m)
	l.rows = UI.vbox(gap)
	m.add_child(l.rows)
	return l


## How tall it would like to be.
func natural() -> float:
	return rows.get_combined_minimum_size().y + AIR * 2 if rows.get_child_count() > 0 else 0.0


## Gives it at most this much.
func fit(most: float) -> void:
	var want := natural()
	custom_minimum_size.y = roundf(clampf(want, 0.0, maxf(most, 0.0)))
	# The gaps between the rows belong to the map, unless the wheel has something to do here.
	mouse_filter = Control.MOUSE_FILTER_STOP if want > most else Control.MOUSE_FILTER_IGNORE


## Scrolls until this row can be read.
func show_row(row: Control) -> void:
	for i in 2: # the row, and then the list, get their sizes first
		await get_tree().process_frame
	if is_instance_valid(row) and is_inside_tree() and is_ancestor_of(row):
		ensure_control_visible(row)
