class_name Places
extends RefCounted
## The six places a battle can happen: words for the player and the look of the sky.

const ALL := [
	{"id": "clear", "name": "Clear space", "in": "in clear space", "about": "Nothing in the way. Range and aim decide.", "look": {"sky": "front", "dust_turn": -0.2, "dust_energy": 0.7, "dust_tint": Vector3(1.1, 0.88, 0.76)}},
	{"id": "dust", "name": "Burning dust", "in": "in burning dust", "about": "Hard to see and aim past middle range. Beams are weaker, fires last longer.", "look": {"sky": "dust", "dust_energy": 1.1}},
	{"id": "rocks", "name": "Dense rocks", "in": "among dense rocks", "about": "Rocks stop shells and beams, and ships that hit them.", "look": {"sky": "rocks"}},
	{"id": "ice", "name": "Ice ring", "in": "in an ice ring", "about": "Missiles lose their way among the glitter.", "look": {"sky": "ice"}},
	{"id": "giant", "name": "Gas giant's edge", "in": "at a gas giant's edge", "about": "The planet pulls. Whoever stays higher has it easier.", "look": {"sky": "giant"}},
	{"id": "wreckfield", "name": "Wreckfield", "in": "in a wreckfield", "about": "Old hulks give cover. Some still hold live ammo.", "look": {"sky": "wrecks"}},
]
const BASES := [
	{"tier": 0, "name": "No base", "guns": 0, "model": "", "about": "Ships against ships."},
	{"tier": 1, "name": "Depot, 2 guns", "guns": 2, "model": "depot", "about": "Thick walls and two guns. Bring bombs."},
	{"tier": 2, "name": "Yard, 4 guns", "guns": 4, "model": "yard", "about": "Four guns. Somebody has to keep them busy."},
	{"tier": 3, "name": "Foundry, 6 guns", "guns": 6, "model": "foundry", "about": "Six guns and the thickest walls in the belt."},
]


static func of(id: String) -> Dictionary:
	for p in ALL:
		if p["id"] == id:
			return p
	return ALL[0]


## The base a battle setup needs, fresh from the builders; null for no base.
static func base(tier: int) -> Variant:
	if tier <= 0:
		return null
	var g := []
	g.resize(BASES[tier]["guns"])
	g.fill(1.0)
	return {"name": ["", "Candle Row", "Tin Harbour", "Number Two Furnace"][tier], "walls": 1.0, "guns": g, "tier": tier}
