class_name Screen
extends Control
## Base of every screen. Put yours at res://screens/<name>/<name>.gd and go to it with App.go("<name>", {..}).

## What App.go was given.
var args := {}


## Build and start here (not in _ready); `args` is set and the screen is in the tree.
func open() -> void:
	pass


## About to be freed.
func close() -> void:
	pass


## Escape, B or the back button. Return true if you dealt with it (dropped a held part, closed a panel).
func on_back() -> bool:
	return false


## May the player leave now? Use `await` freely; called before every App.go and App.back.
func can_leave() -> bool:
	return true


## What a gamepad should land on.
func first_focus() -> Control:
	return App.first_focus_in(self)


## [[action, "what it does"], ..] for the strip along the bottom. Call `App.refresh_hints()` when it changes.
func hints() -> Array:
	return [["go_back", "Back"]]


## Name of the music that suits this screen.
func music() -> String:
	return "menu"


## The sound of the place: clear, dust, rocks, ice, giant, wreckfield, yard, or "" for none.
func place() -> String:
	return ""
