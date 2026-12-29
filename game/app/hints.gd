extends Node
## One-off teaching notes. `Hints.once("first_part", "Title", "Words", control)` shows a note the first time only.

signal shown(id: String)

func seen(id: String) -> bool:
	return Saves.profile["seen"].has(id)


## Shows the note beside `at` (a Control) or low in the middle, off whatever rects `clear` returns. Returns true if it was shown.
func once(id: String, title: String, text: String, at: Control = null, clear := Callable()) -> bool:
	if seen(id) or not Settings.get_v("play/hints"):
		return false
	mark(id)
	UI.note(title, text, at, clear)
	shown.emit(id)
	return true


func mark(id: String) -> void:
	Saves.profile["seen"][id] = true
	Saves.touch()


## Teach everything again.
func forget() -> void:
	Saves.profile["seen"] = {}
	Saves.touch()
