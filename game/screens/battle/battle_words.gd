class_name BattleWords
extends RefCounted
## Short plain words for what the record says, and small sums over it.

const MOVES := {"close_in": "close in", "hold_range": "hold at range", "keep_away": "keep away", "flank": "go round the side", "get_above": "get above", "get_below": "get below", "escort": "stay with the leader"}
const TARGETS := {"nearest": "nearest ship", "biggest": "biggest ship", "weakest": "weakest ship", "most_dangerous": "most dangerous ship", "fighters": "fighters first", "same_as_leader": "the leader's target"}
const ENVS := {"clear": "Clear space", "dust": "Burning dust", "rocks": "Dense rocks", "ice": "Ice ring", "giant": "Gas giant's edge", "wreckfield": "Wreckfield"}
const TIERS := ["depot", "yard base", "foundry base"]


## A whole sentence: ends in a full stop, whatever the record left out.
static func stop(s: String) -> String:
	return s if s == "" or s[-1] in [".", "!", "?"] else s + "."


static func order_now(s: ShipBody) -> Dictionary:
	var o: Dictionary = s.design["orders"]
	match s.frame["band"]:
		1: return o["middle"]
		2: return o["near"]
		3: return o["condition"][1] if o["condition"] != null else o["near"]
	return o["far"]


static func state(s: ShipBody, t: float) -> String:
	var f := s.frame
	if s.is_lost(t):
		return "Lost"
	match int(f["state"]):
		1: return "Switching to a backup computer"
		2: return "Adrift, nobody at the helm"
		3: return "Withdrawing"
		4: return "Out of the battle"
	return ""


## "Hull 41%, shields down"
static func condition(s: ShipBody, t: float) -> String:
	var st := state(s, t)
	if st == "Lost":
		return "Lost"
	var words := "Hull %d%%" % ceili(s.frame["hull"] * 100.0)
	if st != "":
		return words + ", " + st.to_lower()
	var core := false
	for p in s.design["inside"]:
		if Core.part(p["part"])["kind"] == "shield_core": core = true
	if core:
		var up := 0
		for x in s.frame["shield"]:
			if x > 0.02: up += 1
		words += ", shields up" if up == 4 else (", shields down" if up == 0 else ", %d of 4 shields up" % up)
	if s.frame["ammo"] <= 0.0 and _carries(s, "ammo"):
		words += ", out of ammo"
	elif s.frame["power"] < 0.6:
		words += ", short of power"
	return words


static func _carries(s: ShipBody, kind: String) -> bool:
	for p in s.design["inside"]:
		if Core.part(p["part"])["kind"] == kind:
			return true
	return false


static func strength(s: ShipBody) -> float:
	return Core.hull(s.hull_id)["strength"]


static func ammo_room(s: ShipBody) -> float:
	var n := 0.0
	for p in s.design["inside"]:
		var k := Core.part(p["part"])
		if k["kind"] == "ammo":
			n += k["output"]
	return n


static func fleet_hull(w: BattleWorld, side: int) -> float:
	var a := 0.0
	var b := 0.0
	for s in w.ships:
		if s.side == side:
			b += strength(s)
			if not s.is_lost(w.now):
				a += strength(s) * s.frame["hull"]
	return a / maxf(b, 1.0)


static func fleet_ammo(w: BattleWorld, side: int) -> float:
	var a := 0.0
	var b := 0.0
	for s in w.ships:
		if s.side == side:
			b += ammo_room(s)
			if not s.is_lost(w.now):
				a += ammo_room(s) * s.frame["ammo"]
	return a / b if b > 0.0 else 0.0


## Who has more left to fight with: [words, side 0's share]. A raid counts the walls too.
static func lead(w: BattleWorld, mine: int) -> Array:
	var left := [0.0, 0.0]
	for s in w.ships:
		if not s.is_lost(w.now) and not s.gone:
			left[s.side] += strength(s) * s.frame["hull"] * (0.25 if s.frame["state"] == 2 else 1.0)
	if w.base:
		# Walls and ships are not the same coin: here each side is measured against what it began with.
		var ours := fleet_hull(w, 0)
		var walls := w.walls_at(w.now)
		var guards := w.ships.any(func(s: ShipBody) -> bool: return s.side == 1)
		left = [ours, walls * 0.6 + fleet_hull(w, 1) * 0.4 if guards else walls]
	var share: float = left[0] / maxf(left[0] + left[1], 1.0)
	if left[0] + left[1] <= 0.0:
		return ["Nobody left", 0.5]
	# Before a hull is touched nobody is ahead, whatever they brought.
	if range(2).all(func(i: int) -> bool: return fleet_hull(w, i) > 0.999 or not w.ships.any(func(s: ShipBody) -> bool: return s.side == i)) and (w.base == null or w.walls_at(w.now) > 0.999):
		return ["No harm done yet", share]
	if absf(share - 0.5) < 0.05:
		return ["Even", share]
	var ahead := 0 if share > 0.5 else 1
	var much := "" if absf(share - 0.5) < 0.22 else "well "
	if mine >= 0:
		return ["You are %s%s" % [much, "ahead" if ahead == mine else "behind"], share]
	return ["%s %sahead" % [side_name(w.info, ahead), much], share]


static func leader(w: BattleWorld, side: int) -> ShipBody:
	for s in w.ships:
		if s.side == side and not s.is_lost(w.now) and s.frame["state"] < 2:
			return s
	return null


static func fleet_order(w: BattleWorld, side: int) -> String:
	var l := leader(w, side)
	if l == null:
		for s in w.ships:
			if s.side == side and s.frame["state"] == 3:
				return "Withdrawing"
		for s in w.ships:
			if s.side == side and s.frame["state"] == 2 and not s.is_lost(w.now):
				return "Adrift"
		return "Out of the fight"
	if l.frame["state"] == 3:
		return "Withdrawing"
	return "Order: " + MOVES.get(order_now(l)["movement"], "")


static func side_name(info: Dictionary, side: int) -> String:
	var s: Dictionary = info["setup"]["sides"][side]
	return s["name"] if s["name"] != "" else ("Halyard fleet" if s["faction"] == "halyard" else "Ember fleet")


## What the ending was, for the player on `mine` (or an onlooker, -1): [title, sentence, good].
static func verdict(info: Dictionary, mine: int) -> Array:
	var o: Dictionary = info["outcome"]
	var win := {"side0": 0, "side1": 1}.get(o["verdict"], -1) as int
	var lost := [0, 0]
	var all := [0, 0]
	for s in o["ships"]:
		all[s["side"]] += 1
		if s["state"] == "wreck": lost[s["side"]] += 1
	var time := UI.clock(info["seconds"])
	if win < 0:
		var why: String = {"mutual": "Both sides were destroyed at %s." % time, "time": "Two minutes were up. Both sides pulled back with their damage.",
			"spent": "Nobody left could hurt anybody.", "withdrew": "Everyone still flying went home."}.get(o["how"], "Neither side won.")
		return ["A draw", why, false]
	var loser := 1 - win
	var name := side_name(info, win)
	var end: String
	if o["how"] == "withdrew":
		end = "%s withdrew at %s." % [side_name(info, loser), time]
	else:
		end = "%s after %s." % ["The base fell" if info["base_pos"] != null and win == 0 else ("The last ship was beaten" if all[loser] > 1 else "The other ship was beaten"), time]
	if loser == mine and o["how"] != "withdrew":
		end = "%s after %s." % ["The base fell" if info["base_pos"] != null and mine == 1 else ("Your last ship was beaten" if all[mine] > 1 else "Your ship was beaten"), time]
	var cost := "No ship was lost on the winning side." if lost[win] == 0 else "Winning cost %s." % UI.count(lost[win], "ship")
	if mine < 0:
		return ["%s won" % name, end + " " + cost, true]
	if win == mine:
		return ["Victory", end + (" You lost no ships." if lost[win] == 0 else " You lost %s." % UI.count(lost[win], "ship")), true]
	return ["Defeat", end + (" You lost %s of %d." % [str(lost[mine]), all[mine]] if all[mine] > 1 else ""), false]


## Every ship's own shots, counted one by one from the record: Vector2i(fired, landed on something of theirs).
static func shots(battle: SdBattle, info: Dictionary) -> Array:
	var out := []
	for i in info["ships"].size():
		out.append(Vector2i.ZERO)
	var h := battle.heard(0.0, info["seconds"] + 5.0)
	for i in range(0, h.size(), 12):
		var from := int(h[i + 4])
		if from >= out.size() or h[i + 1] == 7.0:
			continue
		if h[i] == 0.0: out[from].x += 1
		elif int(h[i + 3]) in [1, 2, 3, 6, 7]: out[from].y += 1
	return out
