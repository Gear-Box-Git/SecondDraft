extends "res://tests/war_play.gd"
## A full map in large and small words: every job shown, eight squads, talk, news, a clock running and the pause sign up.
## Nothing may leave the picture or lie on something else, and every squad and job must come within reach by mouse, keys and
## gamepad. SMOKE=war_text tools/smoke.sh

const SQUADS := 8


func text() -> void:
	var was := Settings.values.duplicate()
	await _crowd("journeyman")
	for k: float in [0.8, 1.0, 1.25, 1.4, 1.6]:
		Settings.set_v("access/text_scale", k)
		await _crowd("journeyman")
		await _by_mouse("%d%%" % (k * 100))
		await _by_keys("%d%%" % (k * 100))
		await _by_pad("%d%%" % (k * 100))
	for size: Vector2i in [Vector2i(1600, 900), Vector2i(1280, 800), Vector2i(1280, 720), Vector2i(2560, 1080)]:
		get_window().size = size
		for k: float in [0.8, 1.0, 1.25, 1.4, 1.6]:
			Settings.set_v("access/text_scale", k)
			for level in ["apprentice", "journeyman"]:
				await _crowd(level)
				for pad: bool in [false, true]:
					_device(pad)
					await _fits("%s, %d%%, %s, %s" % [size, k * 100, level, "gamepad" if pad else "keys"])
				_device(false)
	get_window().size = Vector2i(1600, 900)
	Settings.set_v("access/text_scale", 1.6)
	await _what_opens()
	for k: String in was:
		Settings.set_v(k, was[k])
	WarGame.live = false
	await App.home()


func _device(pad: bool) -> void:
	Settings.pad = pad
	Settings.device_changed.emit(pad)


func _crowd(level: String) -> void:
	await App.go("war", {"rehearse": {"mission": "the_crucible", "minutes": 0, "crowd": SQUADS, "level": level}})
	await dev.frames(5)
	App.screen.toggle_pause()
	ok(App.screen.view["squads"].size() == SQUADS and App.screen.view["objectives"].all(func(o: Dictionary) -> bool: return o["state"] == "open"), "eight squads and every job are there")


## Every panel in the picture, above the keys, and none on another.
func _fits(what: String) -> void:
	var w := App.screen
	var h: WarHud = w.hud
	w.view["clock"] = ["Late wages set out", 100.0]
	w.view["story"] = [{"id": 9001, "who": "sorrel", "text": "This is Marshal Sorrel. The walls are down and we both know the rest. I have a squad left and I would sooner nobody spent anything more tonight. Let them go home with their lights on, and I will order the Guard to stand down."}]
	h.talk._queue.clear()
	h.talk._now = {}
	var first: int = h._news_seen
	w.view["notices"] = range(5).map(func(i: int) -> Dictionary: return {"id": first + i + 1, "kind": "warning", "at": w.view["squads"][0]["pos"], "text": "Goods entrance has been found by Marshal's own, near Coke Row."})
	h.sync()
	await dev.frames(5)
	var boxes := {"jobs": h._jobs, "what to do next": h._next, "squads": h._squads, "time": h._time, "clock": h._deadline, "bases": h._bases, "hold": h._hold, "talk": h.talk, "pause sign": h._paused, "news": h._news, "keys": App._strip}
	var picture := w.get_viewport_rect().grow(1)
	for a: String in boxes:
		var ra: Rect2 = boxes[a].get_global_rect()
		if not boxes[a].is_visible_in_tree():
			ok(a == "what to do next", "%s: %s shows" % [what, a])
			continue
		ok(picture.encloses(ra), "%s: %s stays in the picture: %s" % [what, a, ra])
		for b: String in boxes:
			if a < b and boxes[b].is_visible_in_tree():
				ok(not ra.grow(-1).intersects(boxes[b].get_global_rect().grow(-1)), "%s: %s and %s keep apart: %s %s" % [what, a, b, ra, boxes[b].get_global_rect()])
	ok(h._news.get_children().any(func(c: Control) -> bool: return c.visible), "%s: the latest news can be read" % what)
	ok(_whole(h._squads, _card(w.chosen)), "%s: the squad under orders is in sight" % what)
	ok(h._squads.size.y >= _card(w.chosen).get_parent().size.y and h._job_list.size.y >= minf(h._job_list.natural(), 60.0 * UI.text_scale()), "%s: both lists keep some room: %s, %s" % [what, h._squads.size.y, h._job_list.size.y])


func _card(id: int) -> Control:
	return App.screen.hud._cards[id]["button"]


## Can this row be read whole, where it lies in its list?
func _whole(list: WarList, row: Control) -> bool:
	return list.get_global_rect().grow(1).encloses(row.get_global_rect()) and App.screen.get_viewport_rect().encloses(row.get_global_rect())


func _wheel_to(list: WarList, row: Control) -> void:
	for i in 60:
		if _whole(list, row):
			return
		var at := list.get_global_rect().get_center()
		await dev.step("wheel %f %f %d" % [at.x, at.y, -1 if row.get_global_rect().get_center().y > at.y else 1])


func _by_mouse(what: String) -> void:
	var w := App.screen
	for q: Dictionary in w.view["squads"]:
		await _wheel_to(w.hud._squads, _card(q["id"]))
		ok(_whole(w.hud._squads, _card(q["id"])), "%s, mouse: the wheel brings %s into sight" % [what, q["name"]])
		var at := _card(q["id"]).get_global_rect().get_center()
		await dev.step("click %f %f" % [at.x, at.y])
		await dev.frames(4)
		ok(w.chosen == q["id"] and _whole(w.hud._squads, _card(q["id"])), "%s, mouse: a click chooses %s" % [what, q["name"]])
	for b: Control in w.hud._job_list.rows.get_children():
		await _wheel_to(w.hud._job_list, b)
		ok(_whole(w.hud._job_list, b), "%s, mouse: the wheel brings the job %s into sight" % [what, b.get_meta("job")])
	# The map keeps its wheel where there is no list.
	var far: float = w.belt._want_dist
	await dev.step("wheel 800 450 1")
	ok(w.belt._want_dist < far, "%s, mouse: the wheel still zooms the map" % what)


func _by_keys(what: String) -> void:
	var w := App.screen
	w.board.grab_focus()
	w.choose(w.view["squads"][0]["id"])
	await dev.frames(4)
	var seen := {}
	for i in w.view["squads"].size():
		await dev.step("press map_next")
		await dev.frames(4)
		seen[w.chosen] = true
		ok(_whole(w.hud._squads, _card(w.chosen)), "%s, keys: the next squad comes into sight" % what)
	ok(seen.size() == SQUADS, "%s, keys: every squad in turn: %d" % [what, seen.size()])
	await _walk(what + ", keys", "press focus_panels", "key Down")


func _by_pad(what: String) -> void:
	_device(true)
	await _walk(what + ", gamepad", "pad select", "pad dpad_down")
	var w := App.screen
	var last: Dictionary = w.view["squads"].back()
	_card(last["id"]).grab_focus()
	await dev.step("pad a")
	await dev.frames(4)
	ok(w.chosen == last["id"] and _whole(w.hud._squads, _card(last["id"])), "%s, gamepad: A chooses %s" % [what, last["name"]])
	_device(false)
	w.board.grab_focus()


## From the map into the panels and down through both lists: whatever has the focus can be read whole.
func _walk(what: String, panels: String, down: String) -> void:
	var w := App.screen
	w.choose(w.view["squads"][0]["id"])
	for list: WarList in [w.hud._job_list, w.hud._squads]:
		w.board.grab_focus()
		await dev.frames(4)
		await dev.step(panels)
		if list == w.hud._squads:
			await dev.step(panels)
		var want: Array = w.hud._job_list.rows.get_children() if list == w.hud._job_list else w.view["squads"].map(func(q: Dictionary) -> Control: return _card(q["id"]))
		var met := {}
		for i in want.size() * 2 + 2:
			await dev.frames(2)
			var f := get_viewport().gui_get_focus_owner()
			if f == null or not list.is_ancestor_of(f):
				break
			ok(_whole(list, f), "%s: what has the focus is in sight" % what)
			met[f] = true
			await dev.step(down)
		ok(want.all(func(c: Control) -> bool: return met.has(c)), "%s: the focus goes through all %d of %s: %d" % [what, want.size(), "the jobs" if list == w.hud._job_list else "the squads", met.size()])
	w.board.grab_focus()


## The orders list, a base and its sheets, and the menus, in the largest words.
func _what_opens() -> void:
	var w := App.screen
	for size: Vector2i in [Vector2i(1600, 900), Vector2i(1280, 800), Vector2i(2560, 1080)]:
		get_window().size = size
		await _crowd("journeyman")
		w = App.screen
		w.choose(w.view["squads"][0]["id"])
		for key: String in [""] + w.belt.things.keys().filter(func(k: String) -> bool: return w.belt.things[k]["kind"] in ["base", "site", "enemy"]):
			var at: Vector3 = w.belt.things[key]["at"] if key != "" else Vector3(300, 0, 200)
			for where: Vector2 in [Vector2(20, 20), get_window().get_visible_rect().size - Vector2(20, 20)]:
				w.open_orders(key, at, where)
				await dev.frames(4)
				_in_sight("orders on \"%s\" on %s" % [key, size], w.menu)
				ok(w.menu.get_global_rect().end.y <= App._strip.get_global_rect().position.y + 1, "orders on \"%s\" on %s stay above the keys" % [key, size])
				w.menu.shut()
		w.pause_menu()
		await dev.frames(4)
		_in_sight("the menu on %s" % size, UI.top_sheet().panel)
		UI.close_sheets()
		for page: Callable in [func() -> void: WarSheets.ships(w, w.view["squads"][0]["id"]), func() -> void: BaseSheets.build(w, w.view["bases"][0]["id"]), func() -> void: BaseSheets.stock(w, w.view["bases"][0]["id"])]:
			page.call()
			await dev.frames(5)
			_in_sight("a sheet on %s" % size, UI.top_sheet().panel)
			UI.close_sheets()
			await dev.frames(2)
		# A note about the map, put up in the same moment, does not follow into the base.
		Saves.profile["seen"].erase("map_move")
		WarTeach.look(w)
		w.open_base(w.view["bases"][0]["id"])
		await dev.frames(6)
		ok(not UI.noted() or not _says(UI._note_layer, "Sending a squad"), "a note about the map stays on the map")
		_in_sight("a base on %s" % size, w.base_view)
	get_window().size = Vector2i(1600, 900)


func _says(n: Node, words: String) -> bool:
	return n.find_children("*", "Label", true, false).any(func(l: Label) -> bool: return l.text == words)


## A panel, and every button in it that is not in a list that scrolls.
func _in_sight(what: String, c: Control) -> void:
	var picture := App.get_viewport().get_visible_rect().grow(1)
	ok(picture.encloses(c.get_global_rect()), "%s stays in the picture: %s" % [what, c.get_global_rect()])
	for b: BaseButton in c.find_children("*", "BaseButton", true, false):
		var up: Node = b
		while up and not up is ScrollContainer: up = up.get_parent()
		if up == null and b.is_visible_in_tree():
			ok(picture.encloses(b.get_global_rect()), "%s: \"%s\" stays in the picture: %s" % [what, b.text if b is Button else "", b.get_global_rect()])
