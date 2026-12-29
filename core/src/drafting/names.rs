//! Names for ships and squads. Halyard names come from yards and harbours, Ember names from heat and from owning things.
use crate::battle::Faction;
use crate::rng::Rng;

pub const HALYARD_SHIPS: &[&str] = &[
    "Bollard", "Mooring", "Slipway", "Capstan", "Fairlead", "Lantern Row", "Tidemark", "Ropewalk", "Plumb Line", "Gangway", "Harbour Light", "Breakwater", "Cold Chisel", "Sounding", "Leeward",
    "Marlinspike", "Keelson", "Quayside", "Fender", "Tarpaulin", "Low Water", "High Water", "Oakum", "Hawser", "Windlass", "Dry Dock", "Second Watch", "Morning Bell", "Pilot Boat", "Causeway",
    "Lodestar", "Trestle", "Spare Oar", "Good Rope", "Long Splice", "Half Hitch", "Bowline", "Ferry Lane", "Sea Wall", "Chandlery", "Slack Tide", "Spindle", "Buoy Nine", "Old Pier", "Copper Nail",
    "Ladder Street", "Sailmaker", "Net Loft", "Ballast", "Turnbuckle", "Stillwater", "Handrail", "Salt Stair", "Signal Hut", "Last Ferry", "Even Keel", "Tally Board", "Riveter", "Sluice", "Weather Eye",
];
pub const EMBER_SHIPS: &[&str] = &[
    "Kiln", "Clinker", "Furnace Tax", "Hot Rivet", "Title Deed", "Slag", "Crucible", "Paid in Full", "Bellows", "Red Ledger", "Cinder Row", "Foreclosure", "Tongs", "Leasehold", "Branding Iron",
    "Overtime", "Coke Bed", "Rent Day", "Smelter", "Property Line", "Quench", "White Heat", "Collateral", "Tinder", "Stoker", "Sole Owner", "Scorch Mark", "Final Notice", "Flue", "Damper",
    "Burnt Offer", "Company Store", "Pig Iron", "Interest Due", "Ash Pan", "Hard Bargain", "Firebrick", "Lien", "Backdraught", "Night Shift", "Ember Clause", "Blast Door", "Receipt", "Casting Floor",
    "Hearthstone", "Repossession", "Pilot Flame", "Small Print", "Soot Line", "Grate", "Closed Shop", "Charcoal", "Mine Alone", "Forge Bell", "Debt Collector", "Steam Hammer", "Signed and Sealed", "Blackdamp", "Tap Hole", "Safe Deposit",
];
pub const HALYARD_SQUADS: &[&str] = &[
    "Harbour Watch", "First Slip", "North Quay", "Lamplighters", "Tide Table", "Yard Hands", "Long Pier", "Rope Gang", "Night Ferry", "Dockside", "Outer Mole", "Spare Hands", "Bell Buoy", "Chart Room", "East Basin", "Sail Loft",
    "Beacon Line", "Slipway Four", "Lock Keepers", "Shore Party", "Mudlarks", "Dawn Tide", "Pontoon", "Deep Mooring",
];
pub const EMBER_SQUADS: &[&str] = &[
    "Bailiffs", "Furnace Crew", "Rent Collectors", "Third Shift", "Coal Row", "Hot Hands", "The Landlords", "Slag Heap", "Stokers", "Repossessors", "Blast Line", "Ledger Men", "Ash Street", "Kiln Guard", "Shareholders", "Foundry Six",
    "Iron Tenancy", "Red Shift", "The Auditors", "Clinker Gang", "Fire Sale", "Smoke Break", "Title Holders", "Overseers",
];

pub fn ship_names(f: Faction) -> &'static [&'static str] {
    match f {
        Faction::Halyard => HALYARD_SHIPS,
        Faction::Ember => EMBER_SHIPS,
    }
}
pub fn squad_names(f: Faction) -> &'static [&'static str] {
    match f {
        Faction::Halyard => HALYARD_SQUADS,
        Faction::Ember => EMBER_SQUADS,
    }
}
pub fn ship_name(f: Faction, seed: u64) -> String {
    Rng::new(seed).fork(11).pick(ship_names(f)).to_string()
}
pub fn squad_name(f: Faction, seed: u64) -> String {
    Rng::new(seed).fork(12).pick(squad_names(f)).to_string()
}
/// A name not in `taken`. When the list is used up, names come round again: "Bollard II".
pub fn new_ship_name(f: Faction, taken: &[String], seed: u64) -> String {
    fresh(ship_names(f), taken, Rng::new(seed).fork(11))
}
pub fn new_squad_name(f: Faction, taken: &[String], seed: u64) -> String {
    fresh(squad_names(f), taken, Rng::new(seed).fork(12))
}
fn fresh(list: &[&str], taken: &[String], mut r: Rng) -> String {
    let start = r.below(list.len());
    for round in 1..=taken.len() / list.len() + 2 {
        for i in 0..list.len() {
            // 7 shares no factor with the list lengths, so the walk visits every name without following the list.
            let base = list[(start + i * 7) % list.len()];
            let name = if round == 1 { base.to_string() } else { format!("{base} {}", roman(round)) };
            if !taken.contains(&name) {
                return name;
            }
        }
    }
    list[start].to_string()
}
fn roman(mut n: usize) -> String {
    let mut s = String::new();
    for (v, t) in [(100, "C"), (90, "XC"), (50, "L"), (40, "XL"), (10, "X"), (9, "IX"), (5, "V"), (4, "IV"), (1, "I")] {
        while n >= v {
            s += t;
            n -= v;
        }
    }
    s
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn names_are_short_and_all_different() {
        let mut all: Vec<&str> = [HALYARD_SHIPS, EMBER_SHIPS, HALYARD_SQUADS, EMBER_SQUADS].concat();
        let n = all.len();
        assert!(all.iter().all(|x| x.len() <= 18 && x.is_ascii()));
        all.sort();
        all.dedup();
        assert_eq!(all.len(), n);
    }
    #[test]
    fn fresh_names_never_repeat() {
        for f in [Faction::Halyard, Faction::Ember] {
            let mut taken = vec![];
            for i in 0..150 {
                let n = new_ship_name(f, &taken, i);
                assert!(!taken.contains(&n));
                taken.push(n);
            }
            assert!(taken.iter().any(|n| n.ends_with(" III")));
        }
    }
}
