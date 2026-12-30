# What the map shows: `War::view(side)`

`view(side)` is everything a side may know, and the only thing the strategic computer is given. `view_light(side)` is the same without `designs`
(about 30% smaller): ask for the full one when a new `design` key turns up. Print one with `sdsim war view [mission id] --minutes 6`. Typical size is 20 to 45 KB.

## Reading it
- **Ids** are stable for the whole war and never reused. Squads, ships, bases, wrecks, drones and mines share one range.
- **Places** are `{x, y, z}` in map units; the map runs from 0,0 to `size` (x, z). `y` is height: -40, 0 or 40 in practice.
- **Time** is in map seconds. `t` stands still while `battle` is set, and while `choice` waits for a player.
- **`fog.cells`** is base64 of `w * h` bytes, row by row from z = 0: 0 never seen, 1 seen before, 2 in sight. Draw the bright edge from the `sight` circles, not from the grid.
- **`squads`, `bases`**: your own, in full. `locked` squads follow the mission; commands to them are refused. `ships[].design` is a key into `designs`.
- **`squads[].waiting`** (new, additive): on a standing haul, at the source, with no load to spare there. `doing` says so in words.
- **`enemies`**: `now` false means a ghost, `age` seconds old, drawn where it was last seen. `ships` is empty and `name` is "Unknown ships" until seen from close by.
  `text` is ready to show. `near` is the own squad or base that `eta` counts to.
- **`sites`**: other people's bases that have been seen (`owner` 0, 1, or 2 for nobody). `walls`, `guns`, `guards` are as last seen. Walls at 0 mean a hauler can take it.
- **`signals`**: things heard and not yet seen. A `base` signal is a base nobody has looked at.
- **`besieged`** on an own base: walls down, enemy warships within 25. Its queue stands still.
- **`battle`**: a battle has to be fought. Take `pending()`, run its `setup`, call `resolve` with the record *before* showing it, save, then show it. `we` is our side in the setup. `ours` is false when the other side is raiding a base that is nobody's: settle it and say nothing.
- **`redraft`**: id for `Command::Redraft` while a token can still be used (within 20 map seconds, tokens left, not used on this battle before).
- **`notices`** and **`story`**: ids only go up; show what is newer than the last one shown. `who` is a cast id from `campaign::book()`.
- **`objectives`**: `goal` says what it is about in map terms, `at` where to point (for `salvage` only when the mission wants certain wrecks), `count` is (so far, needed) or (0, 0).
- **`clock`**: (words, seconds left). **`baseless`**: seconds left to take a base in Conquest.

## Commands
`War::command(side, Command)`; an `Err` is a sentence to show as it is. JSON is tagged with `c`, tasks with `k`:
```json
{"c": "task", "squad": 4, "task": {"k": "go", "path": [{"x": 200.0, "y": 0.0, "z": 120.0}]}}
{"c": "task", "squad": 9, "task": {"k": "haul", "from": 1, "to": 2, "repeat": true}}
{"c": "build", "base": 1, "design": {"…": "a Design"}, "name": ""}
{"c": "form_squad", "base": 1, "ships": [31, 32], "name": "", "into": null}
{"c": "choose", "choice": "shelter", "option": 0}
```
Tasks: `idle`, `go{path}`, `attack{squad}`, `raid{base}`, `salvage{wreck}`, `capture{base}`, `haul{from,to,repeat}`, `dock{base}`, `ambush`, `escort{squad}`, `lay_mines{at}`.
Others: `refit`, `cancel_build`, `disband`, `launch_drone{from,to}`, `melt`, `load`, `redraft{battle}`, `rename`, `dismantle`.
`War::quote(side, base, &design, ship)` gives the price, the time, and what comes off the shelf, before building or refitting.

## A real sample
Conquest from `sdsim war view --minutes 6`, seed 1. Lists are cut short, and `…` marks where a value was cut. `objectives` and `story` are from the mission Finders.
```json
{
 "side": 0,
 "t": 360.25,
 "status": "running",
 "why": "",
 "map": "conquest-1",
 "name": "Conquest",
 "conquest": true,
 "size": [680.0, 440.0],
 "names": [["Halyard", "halyard"], ["Ember", "ember"]],
 "fog": {"w": 96, "h": 64, "cells": "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA…"},
 "sight": [{"pos": {"x": 268.13, "y": 0.0, "z": 302.28}, "r": 37.4}, {"pos": {"x": 224.72, "y": 0.0, "z": 329.39}, "r": 68.0}],
 "zones": [{"env": "wreckfield", "at": [230.0, 0.0, 413.0], "r": 49.0}, {"env": "wreckfield", "at": [450.0, 0.0, 27.0], "r": 49.0}],
 "squads": [
  {
   "id": 15,
   "name": "Lark squad",
   "pos": {"x": 268.13, "y": 0.0, "z": 302.28},
   "heading": 0.12,
   "speed": 5.24,
   "task": {"k": "go", "path": [{"x": 580.0, "y": 0.0, "z": 341.0}]},
   "doing": "Under way",
   "course": [{"x": 580.0, "y": 0.0, "z": 341.0}],
   "eta": 60.01,
   "docked": null,
   "fuel": 0.83,
   "ammo": 1.0,
   "range": 976.89,
   "safe": 0.0,
   "drones": 2,
   "mines": 0,
   "locked": false,
   "hidden": false,
   "env": "dust",
   "worth": 2810.0,
   "cargo": {"scrap": 0.0, "fuel": 0.0, "ammo": 0.0, "parts": {}},
   "cargo_room": 0.0,
   "ships": [
    {
     "id": 12,
     "name": "Breakwater",
     "hull": "destroyer_lark",
     "design": "a5b020ba6c499ba1",
     "design_name": "Yard Standard",
     "class": "destroyer",
     "armed": true,
     "cargo_room": 0.0,
     "speed": 5.24,
     "scrap": 2040.0,
     "condition": {"hull": 1.0, "rooms": [1.0, 1.0, 1.0], "mounts": [1.0, 1.0, 1.0], "ammo": 1.0, "fuel": 0.81, "bombs": 0, "fighters": 0},
     "wear": 0.0,
     "traits": [],
     "battles": 1,
     "kills": 0,
     "awake": true
    }
   ]
  },
  {
   "id": 17,
   "name": "Haulers",
   "pos": {"x": 224.72, "y": 0.0, "z": 329.39},
   "heading": -2.98,
   "speed": 4.6,
   "task": {"k": "haul", "from": 4, "to": 1, "repeat": false},
   "doing": "Carrying stock to Lower Hook",
   "course": [{"x": 68.0, "y": 0.0, "z": 304.0}],
   "eta": 34.5,
   "docked": null,
   "fuel": 0.98,
   "ammo": 1.0,
   "range": 1538.81,
   "safe": 0.0,
   "drones": 1,
   "mines": 0,
   "locked": false,
   "hidden": false,
   "env": "clear",
   "worth": 574.0,
   "cargo": {"scrap": 231.75, "fuel": 190.05, "ammo": 248.31, "parts": {}},
   "cargo_room": 490.0,
   "ships": [
    {
     "id": 16,
     "name": "Ballast",
     "hull": "hauler_mule",
     "design": "4c963f827373172c",
     "design_name": "Packhorse",
     "class": "hauler",
     "armed": true,
     "cargo_room": 490.0,
     "speed": 4.6,
     "scrap": 574.0,
     "condition": {"hull": 1.0, "rooms": [1.0, 1.0, 1.0], "mounts": [1.0, 1.0, 1.0], "ammo": 1.0, "fuel": 0.98, "bombs": 0, "fighters": 0},
     "wear": 0.0,
     "traits": [],
     "battles": 0,
     "kills": 0,
     "awake": true
    }
   ]
  }
 ],
 "bases": [
  {
   "id": 1,
   "name": "Lower Hook",
   "kind": "yard",
   "pos": {"x": 68.0, "y": 0.0, "z": 304.0},
   "stock": {"scrap": 100.24, "fuel": 762.96, "ammo": 1414.75, "parts": {"ammo_long": 1, "booster_s": 4}},
   "walls": 1.0,
   "guns": [1.0, 1.0, 1.0, 1.0],
   "queue": [{"name": "High Water", "design": "4c963f827373172c", "hull": "hauler_mule", "class": "hauler", "refit": null, "left": 2.51, "total": 17.76}],
   "berth": [],
   "capture": 0.0,
   "besieged": false,
   "threat": null
  }
 ],
 "enemies": [
  {
   "id": 21,
   "name": "Ember patrol",
   "text": "3 ships, seen 0:26 ago",
   "pos": {"x": 502.55, "y": 0.0, "z": 123.21},
   "heading": -2.92,
   "speed": 5.24,
   "count": 3,
   "now": false,
   "age": 26.25,
   "ships": [
    {"name": "Mine Alone", "hull": "destroyer_lark", "class": "destroyer", "state": "fresh"},
    {"name": "Damper", "hull": "destroyer_lark", "class": "destroyer", "state": "fresh"},
    {"name": "Bellows", "hull": "bomber_anvil", "class": "bomber", "state": "fresh"}
   ],
   "eta": 54.04,
   "near": 15
  },
  {
   "id": 60,
   "name": "Unknown ships",
   "text": "1 ship, 0:52 away",
   "pos": {"x": 454.6, "y": 0.0, "z": 286.08},
   "heading": -2.29,
   "speed": 3.38,
   "count": 1,
   "now": true,
   "age": 0.25,
   "ships": [],
   "eta": 51.84,
   "near": 15
  }
 ],
 "sites": [
  {
   "id": 3,
   "name": "Pinch Point",
   "kind": "slip",
   "owner": 2,
   "pos": {"x": 340.0, "y": 0.0, "z": 220.0},
   "walls": 0.6,
   "guns": 3,
   "guards": 0,
   "now": false,
   "age": 93.75,
   "capture": 0.0,
   "text": "Guarded"
  },
  {
   "id": 5,
   "name": "Tin Harbour",
   "kind": "depot",
   "owner": 1,
   "pos": {"x": 415.0, "y": 0.0, "z": 104.0},
   "walls": 0.56,
   "guns": 2,
   "guards": 0,
   "now": false,
   "age": 27.75,
   "capture": 0.0,
   "text": "Weakly guarded"
  }
 ],
 "signals": [{"id": 2, "pos": {"x": 612.0, "y": 0.0, "z": 136.0}, "title": "Signal, unexplored", "text": "Probably a base", "base": true}],
 "wrecks": [
  {
   "id": 44,
   "pos": {"x": 572.0, "y": 0.0, "z": 345.0},
   "name": "Property Line",
   "from_side": 1,
   "worth": 361.25,
   "parts": 18,
   "text": "18 parts, 37 scrap",
   "computer": true
  }
 ],
 "drones": [{"id": 67, "side": 0, "pos": {"x": 420.0, "y": 0.0, "z": 325.0}, "to": {"x": 420.0, "y": 0.0, "z": 325.0}, "life": 2.75}],
 "mines": [{"id": 79, "side": 0, "pos": {"x": 109.99, "y": 0.0, "z": 281.53}}],
 "objectives": [
  {
   "id": "four",
   "text": "Bring in five of the nine wrecks",
   "hint": "Scrap buys a second Mule. Two haulers lift twice as much as one.",
   "main": true,
   "state": "open",
   "count": [2.0, 5.0],
   "goal": {"k": "salvage", "n": 5},
   "at": null
  }
 ],
 "notices": [
  {"id": 27, "t": 51.5, "kind": "base", "text": "Causeway is ready at Lower Hook.", "at": {"x": 68.0, "y": 0.0, "z": 304.0}},
  {"id": 32, "t": 95.0, "kind": "good", "text": "Bracket is ours, with everything in it.", "at": {"x": 265.0, "y": 0.0, "z": 336.0}}
 ],
 "story": [{"id": 29, "t": 0.0, "who": "sefa", "text": "They're moving. Two haulers, three guns looking after them."}],
 "choice": null,
 "clock": null,
 "unlocked": [],
 "tokens": 2,
 "battle": null,
 "redraft": null,
 "known": [{"design": {"hull": "corvette_wren", "name": "Doorstep", "…": "a whole Design"}, "met": 0, "kills": 0, "salvaged": true, "last": 203.5}],
 "computers": [],
 "tally": {
  "fought": 3,
  "won": 0,
  "lost_battles": 1,
  "kills": 1,
  "ships_lost": 3,
  "salvaged": 2,
  "built": {"bomber": 1, "corvette": 1, "destroyer": 1, "hauler": 1},
  "captured": 1,
  "scrap_spent": 4232.0
 },
 "baseless": null,
 "designs": {"3b22ea8ca7eb7e6d": {"hull": "bomber_anvil", "name": "Capstan", "…": "a whole Design"}}
}
```

# What a battle shows: the automatic camera
`Director` (`game/screens/battle/director.gd`) reads the finished record and makes a list of views before the first picture. It adds nothing to the battle.
- **Kinds of view**: `pair` (two ships, or a bomber and the base), `close` (one ship at a key moment, with its attacker too when `over` is set), `wide` (both lines, or the `few` nearest the fighting on each side), `base`, and one last look with `end`.
- **Each view is chosen by trying many** and keeping the one with the lowest `bad`: hulls along their length, not from behind, large, whole, apart, nothing in the way, no whirling round. `_judge` holds the weights. A plan takes about 50 to 130 ms here.
- **The first view** (`opening`, `_whole`) holds every ship whole and the near third of what stands on the base (`base_front`), for as long as it lasts. `_fit` works out the nearest place that does, for the real shape of the window, twice a second. Only the direction is chosen by trying: a ship close by with the others beyond it is best, nobody behind anybody, nobody under a panel. Nothing cuts in before `FIRST`.
- **`turn`** is the corner at the near ship: about 1.6 (a right angle) shows ships that face one another side on. It opens out only when the two are too far apart to fit.
- **Raids** are cut to their bombs (`_with_bombs`): from 2.4 s before a run of bombs strikes to 2.2 s after. Only the loss of a ship may cut in.
- **The last look** (`_last_look`) holds the final instant, behind the result: the ship lost last and a foe, between the panels.
- **Figures**: `SMOKE=battle_views tools/smoke.sh` prints and checks how often both sides are seen, how much of the hulls' length, how often from behind, and how many bombs are seen to land. Change the weights with these in view. `SMOKE=battle_openings` checks first views of made-up battles; `OPENINGS=500,515 LOUD=1` tries other seeds.
- **See inside** names at most eight rooms, in columns beside the decks: first those on fire, then the last to be wrecked, then the worst damaged. The panel counts them all.

# Where things on a ship are drawn
The rules put decks 2.0 apart on squares of 1. Drawn like that, hulls came out tall and short beside the concept. So the picture draws every height on a ship at
`RISE` = 0.72 of the rules' height. Length and width are unchanged, and the rules know nothing about it.
- **From the rules' place to the drawn place** there is one step, `(x, y * RISE, z)` in the ship's own frame. Use `Models.drawn(p)` in the game, `Look::drawn` in the extension, `DRAWN` in `art/hulls.py`.
  Mounts, muzzles, hits, holes, shields, call-outs and the rooms seen through a hole all go through it. A place that skips it sits too high on the upper decks and too low on the bottom.
- **Holes** are then brought out to the plating if they lie too deep for it (`ShipBody._on_plating`). `at` in `_breaches` stays the record's place; `hole` is where the plating opens.
- **Squeezed**: the shell, and the decks and rooms while they are seen inside it. **Only moved, never squeezed**: guns, racks, emitters, mount rings, engine bells.
- **The drawing board and See inside** lift the decks out of the hull, and show rooms at their full height.
- **`RISE` stands in two places**, `art/hulls.py` and `game/world/models.gd`; the game hands it to the extension through `set_look`. Change both, then rebuild the hulls and the hulks.
- **A hull stays inside the rules' `body` box**, which ships steer round and shots strike. The art build stops when one pokes out, so hulls cannot be drawn longer than that.
- **Check**: `SMOKE=hulls tools/smoke.sh` compares sockets with parts, holes with rooms, and shots with the deck the record names.
