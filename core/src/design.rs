//! Ship designs: what the player draws. Checking, derived numbers, and plain-word problems.
use crate::catalog::*;
use serde::{Deserialize, Serialize};
use std::collections::BTreeMap;

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Placed {
    pub part: String,
    pub deck: usize,
    /// Smallest x and z covered, on the hull-wide grid.
    pub x: i32,
    pub z: i32,
    #[serde(default)]
    pub rot: bool,
}
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Mounted {
    pub mount: String,
    pub part: String,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum Move {
    CloseIn,
    HoldRange,
    KeepAway,
    Flank,
    GetAbove,
    GetBelow,
    Escort,
}
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum Target {
    Nearest,
    Biggest,
    Weakest,
    MostDangerous,
    Fighters,
    SameAsLeader,
}
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum Fire {
    FireAll,
    SaveAmmo,
    GunsOnly,
    MissilesOnly,
    HoldFire,
}
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum When {
    ShieldsDown,
    HullBelowHalf,
    AmmoLow,
    Outnumbered,
}
#[derive(Clone, Copy, Debug, PartialEq, Serialize, Deserialize)]
pub struct Order {
    pub movement: Move,
    pub target: Target,
    pub fire: Fire,
}
impl Default for Order {
    fn default() -> Self {
        Order { movement: Move::HoldRange, target: Target::Nearest, fire: Fire::FireAll }
    }
}
#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
pub struct Orders {
    pub far: Order,
    pub middle: Order,
    pub near: Order,
    #[serde(default)]
    pub condition: Option<(When, Order)>,
}
impl Orders {
    pub fn all(o: Order) -> Self {
        Orders { far: o, middle: o, near: o, condition: None }
    }
    /// The order in force for a computer that can follow `n` orders (1, 2 or 3) at this distance.
    pub fn at(&self, n: u8, dist: f32) -> Order {
        match n {
            0 | 1 => self.far,
            2 => {
                if dist < 130.0 {
                    self.near
                } else {
                    self.far
                }
            }
            _ => {
                if dist < 90.0 {
                    self.near
                } else if dist <= 180.0 {
                    self.middle
                } else {
                    self.far
                }
            }
        }
    }
}
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum PowerGroup {
    Computer,
    Shields,
    Weapons,
    Engines,
    Repair,
    Sensors,
}
pub const DEFAULT_POWER: [PowerGroup; 6] = [
    PowerGroup::Computer,
    PowerGroup::Weapons,
    PowerGroup::Shields,
    PowerGroup::Engines,
    PowerGroup::Repair,
    PowerGroup::Sensors,
];
fn default_power() -> Vec<PowerGroup> {
    DEFAULT_POWER.to_vec()
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Design {
    pub name: String,
    pub hull: String,
    #[serde(default)]
    pub inside: Vec<Placed>,
    #[serde(default)]
    pub outside: Vec<Mounted>,
    /// Kept on first, switched off last-to-first when power runs short.
    #[serde(default = "default_power")]
    pub power_order: Vec<PowerGroup>,
    #[serde(default)]
    pub orders: Orders,
    /// Index into `inside` of the main computer; `None` picks the best one.
    #[serde(default)]
    pub main: Option<usize>,
}

impl Placed {
    /// Extent along (x, z) after rotation.
    pub fn extent(&self, p: &InsidePart) -> (i32, i32) {
        if self.rot {
            (p.d, p.w)
        } else {
            (p.w, p.d)
        }
    }
    pub fn cells(&self, p: &InsidePart) -> Vec<(i32, i32)> {
        let (w, d) = self.extent(p);
        (self.x..self.x + w).flat_map(|x| (self.z..self.z + d).map(move |z| (x, z))).collect()
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum Severity {
    /// The ship cannot be built.
    Error,
    /// It can be built, but something will not work or is a bad idea.
    Warning,
}
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Problem {
    pub severity: Severity,
    pub code: String,
    /// What is wrong, in plain words.
    pub text: String,
    /// What to do about it, in plain words.
    pub fix: String,
    /// Index into `inside` or mount id, when the problem has a place.
    pub inside: Option<usize>,
    pub mount: Option<String>,
}
#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
pub struct Stats {
    pub squares_used: i32,
    pub squares_total: i32,
    pub mounts_used: i32,
    pub mounts_total: i32,
    pub mass: f32,
    pub power_made: f32,
    /// With everything running at once.
    pub power_used: f32,
    pub battery: f32,
    /// Seconds the ship can fight flat out before groups are switched off; 999 = for ever.
    pub power_lasts: f32,
    pub thrust: f32,
    pub top_speed: f32,
    pub turn_rate: f32,
    pub fuel: f32,
    /// Map units on a full tank.
    pub fuel_range: f32,
    pub shield: f32,
    /// Which of fore, aft, port, starboard are covered, 0..1.
    pub shield_cover: [f32; 4],
    pub ammo_fed: f32,
    pub ammo_total: f32,
    /// Seconds of continuous fire from full; 999 = needs no ammo.
    pub ammo_lasts: f32,
    /// Damage per second at 100% hits, by near, middle, far.
    pub firepower: [f32; 3],
    pub aim: f32,
    pub dodge: f32,
    pub manoeuvre: f32,
    pub orders: u8,
    pub computers: i32,
    pub hull_strength: f32,
    pub armour: f32,
    pub repair: f32,
    pub fighters: i32,
    pub bombs: i32,
    pub cargo: f32,
    pub sight: f32,
    pub scrap: i32,
}
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Check {
    pub stats: Stats,
    pub problems: Vec<Problem>,
    /// Indices into `inside` of ammo stores that reach the lift.
    pub fed: Vec<usize>,
    pub main: Option<usize>,
}
impl Check {
    pub fn buildable(&self) -> bool {
        self.problems.iter().all(|p| p.severity != Severity::Error)
    }
}

pub const SPEED_K: f32 = 62.0;
pub const TURN_K: f32 = 1.9;
/// Map units travelled per unit of fuel for a ship of mass 100.
pub const RANGE_K: f32 = 75.0;

impl Design {
    pub fn new(name: &str, hull: &str) -> Self {
        Design { name: name.into(), hull: hull.into(), inside: vec![], outside: vec![], power_order: default_power(), orders: Orders::default(), main: None }
    }
    pub fn hull(&self) -> Option<&'static Hull> {
        catalog().hull(&self.hull)
    }
    /// Ammo stores that reach the lift directly or through other stores.
    /// `alive` lets the battle ask again after rooms have been lost.
    pub fn fed_ammo(&self, alive: impl Fn(usize) -> bool) -> Vec<usize> {
        let Some(hull) = self.hull() else { return vec![] };
        let c = catalog();
        let stores: Vec<(usize, usize, Vec<(i32, i32)>)> = self
            .inside
            .iter()
            .enumerate()
            .filter(|(i, _)| alive(*i))
            .filter_map(|(i, p)| c.inside(&p.part).filter(|k| k.kind == InsideKind::Ammo).map(|k| (i, p.deck, p.cells(k))))
            .collect();
        let touch = |a: &[(i32, i32)], b: &[(i32, i32)]| a.iter().any(|(x, z)| b.iter().any(|(u, v)| (x - u).abs() + (z - v).abs() == 1));
        let lift = [(hull.lift.x, hull.lift.z)];
        let mut fed: Vec<bool> = stores.iter().map(|s| touch(&s.2, &lift)).collect();
        loop {
            let mut changed = false;
            for i in 0..stores.len() {
                if !fed[i] && (0..stores.len()).any(|j| fed[j] && stores[i].1 == stores[j].1 && touch(&stores[i].2, &stores[j].2)) {
                    fed[i] = true;
                    changed = true;
                }
            }
            if !changed {
                break;
            }
        }
        stores.iter().zip(fed).filter(|(_, f)| *f).map(|(s, _)| s.0).collect()
    }
    /// The chosen main computer, or the best one among those `alive`.
    pub fn best_computer(&self, alive: impl Fn(usize) -> bool) -> Option<usize> {
        let c = catalog();
        let is = |i: usize| self.inside.get(i).and_then(|p| c.inside(&p.part)).filter(|p| p.kind == InsideKind::Computer);
        if let Some(m) = self.main {
            if is(m).is_some() && alive(m) {
                return Some(m);
            }
        }
        let mut best: Option<(f32, usize)> = None;
        for i in 0..self.inside.len() {
            if let Some(p) = is(i) {
                let score = p.aim + p.dodge + p.manoeuvre;
                if alive(i) && best.map_or(true, |b| score > b.0) {
                    best = Some((score, i));
                }
            }
        }
        best.map(|b| b.1)
    }
    /// Why this part cannot go here, or `None` if it fits. Ignores `skip` (the part being moved).
    pub fn cannot_place(&self, p: &Placed, skip: Option<usize>) -> Option<String> {
        let c = catalog();
        let Some(hull) = self.hull() else { return Some("This hull is not known.".into()) };
        let Some(part) = c.inside(&p.part) else { return Some("This part is not known.".into()) };
        if !part.only.is_empty() && !part.only.contains(&hull.class) {
            return Some(format!("{} only fits a {}.", part.name, format!("{:?}", part.only[0]).to_lowercase()));
        }
        if !(0..hull.length).contains(&p.x) || !(0..hull.width).contains(&p.z) {
            return Some("It would stick out through the hull.".into());
        }
        let cells = p.cells(part);
        if cells.iter().any(|(x, z)| hull.is_lift(*x, *z)) && p.deck < hull.decks.len() {
            return Some("The lift shaft runs through here.".into());
        }
        if cells.iter().any(|(x, z)| !hull.has(p.deck, *x, *z)) {
            return Some("It would stick out through the hull.".into());
        }
        for (i, o) in self.inside.iter().enumerate() {
            if Some(i) == skip || o.deck != p.deck {
                continue;
            }
            if let Some(op) = c.inside(&o.part) {
                let oc = o.cells(op);
                if cells.iter().any(|a| oc.contains(a)) {
                    return Some(format!("{} is in the way.", op.name));
                }
            }
        }
        None
    }
    pub fn cannot_mount(&self, mount: &str, part: &str) -> Option<String> {
        let c = catalog();
        let Some(m) = self.hull().and_then(|h| h.mount(mount)) else { return Some("This hull has no such mount.".into()) };
        let Some(p) = c.outside(part) else { return Some("This part is not known.".into()) };
        if !p.faces.contains(&m.face) {
            let side = matches!(m.face, Face::Port | Face::Starboard);
            return Some(if side { "This goes on the top or bottom, not the side.".into() } else { "This goes on the side, not the top or bottom.".to_string() });
        }
        if p.size > m.size {
            return Some(format!("Too big: this is a {} mount.", match m.size { Size::S => "small", Size::M => "medium", _ => "large" }));
        }
        None
    }

    /// Everything the designer shows: numbers, problems and fixes.
    pub fn check(&self) -> Check {
        let c = catalog();
        let mut problems = Vec::new();
        let mut s = Stats { power_lasts: 999.0, ammo_lasts: 999.0, sight: 1.0, ..Default::default() };
        let mut add = |severity, code: &str, text: String, fix: &str, inside: Option<usize>, mount: Option<String>| {
            problems.push(Problem { severity, code: code.into(), text, fix: fix.into(), inside, mount })
        };
        use Severity::*;
        let Some(hull) = self.hull() else {
            add(Error, "hull", "This hull is not known.".into(), "Pick a hull from the list.", None, None);
            return Check { stats: s, problems, fed: vec![], main: None };
        };
        s.squares_total = hull.squares - hull.decks.len() as i32;
        s.mounts_total = hull.mounts.len() as i32;
        s.mass = hull.mass;
        s.hull_strength = hull.strength;
        s.scrap = hull.cost.scrap;
        let fed = self.fed_ammo(|_| true);
        let main = self.best_computer(|_| true);
        let mut kinds: BTreeMap<InsideKind, i32> = BTreeMap::new();
        for (i, p) in self.inside.iter().enumerate() {
            let Some(part) = c.inside(&p.part) else {
                add(Error, "part", format!("Part \"{}\" is not known.", p.part), "Remove it.", Some(i), None);
                continue;
            };
            if let Some(why) = self.cannot_place(p, Some(i)) {
                add(Error, "place", format!("{}: {}", part.name, why), "Move or remove it.", Some(i), None);
            }
            *kinds.entry(part.kind).or_default() += 1;
            s.squares_used += part.w * part.d;
            s.mass += part.mass;
            s.scrap += part.scrap;
            s.power_used += if part.kind == InsideKind::Computer && Some(i) != main { 0.0 } else { part.draw };
            match part.kind {
                InsideKind::Generator => s.power_made += part.output,
                InsideKind::Battery => s.battery += part.output,
                InsideKind::Engine => s.thrust += part.output,
                InsideKind::Fuel => s.fuel += part.output,
                InsideKind::ShieldCore => s.shield += part.output,
                InsideKind::Ammo => {
                    s.ammo_total += part.output;
                    if fed.contains(&i) {
                        s.ammo_fed += part.output;
                    } else {
                        add(Warning, "unfed", format!("{} cannot reach the guns.", part.name), "Put it beside the lift shaft, or beside another store that touches the lift.", Some(i), None);
                    }
                }
                InsideKind::Computer => s.computers += 1,
                InsideKind::Repair => s.repair += part.output,
                InsideKind::Hangar => s.fighters += part.output as i32,
                InsideKind::BombBay => s.bombs += part.output as i32,
                InsideKind::Cargo => s.cargo += part.output,
            }
        }
        if let Some(m) = main {
            let p = c.inside(&self.inside[m].part).unwrap();
            (s.aim, s.dodge, s.manoeuvre, s.orders) = (p.aim, p.dodge, p.manoeuvre, p.orders);
        }
        let mut used: Vec<&str> = vec![];
        let (mut ammo_rate, mut weapons, mut needs_ammo) = (0.0, 0, false);
        for o in &self.outside {
            let Some(part) = c.outside(&o.part) else {
                add(Error, "part", format!("Part \"{}\" is not known.", o.part), "Remove it.", None, Some(o.mount.clone()));
                continue;
            };
            if let Some(why) = self.cannot_mount(&o.mount, &o.part) {
                add(Error, "mount", format!("{}: {}", part.name, why), "Move or remove it.", None, Some(o.mount.clone()));
                continue;
            }
            if used.contains(&o.mount.as_str()) {
                add(Error, "mount", format!("{}: this mount is already taken.", part.name), "Remove one of the two parts.", None, Some(o.mount.clone()));
                continue;
            }
            used.push(&o.mount);
            s.mounts_used += 1;
            s.mass += part.mass;
            s.scrap += part.scrap;
            s.power_used += part.draw;
            s.sight += part.sight;
            s.aim += if main.is_some() { part.aim } else { 0.0 };
            s.armour += part.plate;
            s.thrust += part.thrust;
            if part.kind == OutsideKind::Emitter {
                let port = hull.mount(&o.mount).unwrap().face == Face::Port;
                s.shield_cover[if port { 2 } else { 3 }] += part.cover;
                for a in 0..2 {
                    s.shield_cover[a] += part.cover * 0.5;
                }
            }
            if part.kind.is_weapon() {
                weapons += 1;
                let n = part.barrels.max(part.tubes).max(1) as f32;
                for (b, d) in [45.0, 135.0, 225.0].iter().enumerate() {
                    if part.range >= *d && part.kind != OutsideKind::Pd {
                        s.firepower[b] += part.damage * n / part.reload;
                    }
                }
                ammo_rate += part.ammo * part.tubes.max(1) as f32 / part.reload;
                needs_ammo |= part.ammo > 0.0;
            }
        }
        for a in &mut s.shield_cover {
            *a = a.min(1.0);
        }
        s.top_speed = SPEED_K * s.thrust / s.mass;
        s.turn_rate = TURN_K * s.thrust / s.mass / (1.0 + hull.length as f32 / 14.0);
        s.fuel_range = s.fuel * RANGE_K / (s.mass / 100.0);
        if ammo_rate > 0.0 {
            s.ammo_lasts = (s.ammo_fed / ammo_rate).min(999.0);
        }
        if s.power_used > s.power_made {
            s.power_lasts = (s.battery / (s.power_used - s.power_made)).min(999.0);
        }

        if main.is_none() {
            add(Error, "no_computer", "Nothing is flying this ship.".into(), "Fit a computer. A small one takes a single square.", None, None);
        } else if s.computers == 1 {
            add(Warning, "no_backup", "There is no backup computer.".into(), "One hit could leave it drifting. A small computer takes one square.", None, None);
        }
        if s.thrust <= 0.0 {
            add(Error, "no_engine", "This ship cannot move.".into(), "Fit an engine.", None, None);
        } else if s.top_speed < 5.0 {
            add(Warning, "slow", "This ship is very slow.".into(), "Add engines or boosters, or take some weight out.", None, None);
        }
        if s.power_made <= 0.0 && s.battery <= 0.0 {
            add(Error, "no_power", "There is no power.".into(), "Fit a generator.", None, None);
        } else if s.power_used > s.power_made {
            let t = format!("Uses {:.0} power but makes {:.0}. Batteries cover it for {:.0} seconds.", s.power_used, s.power_made, s.power_lasts);
            if s.power_lasts < 120.0 {
                add(Warning, "power_short", t, "Add a generator or batteries, or check what gets switched off first.", None, None);
            }
        }
        if s.fuel <= 0.0 {
            add(Error, "no_fuel", "There is no fuel.".into(), "Fit a fuel tank.", None, None);
        }
        if needs_ammo && s.ammo_fed <= 0.0 {
            add(Warning, "silent_guns", "The guns have nothing to fire.".into(), "Put an ammo store beside the lift shaft.", None, None);
        } else if needs_ammo && s.ammo_lasts < 45.0 {
            add(Warning, "ammo_short", format!("Ammo lasts about {:.0} seconds of steady fire.", s.ammo_lasts), "Add ammo beside the lift, or use the save ammo order.", None, None);
        }
        if s.shield > 0.0 && s.shield_cover.iter().all(|c| *c <= 0.0) {
            add(Warning, "no_emitter", "The shield core has no emitter.".into(), "Fit a shield emitter on a side mount.", None, None);
        }
        if s.shield <= 0.0 && s.shield_cover.iter().any(|c| *c > 0.0) {
            add(Warning, "no_core", "The shield emitter has no core behind it.".into(), "Fit a shield core inside.", None, None);
        }
        if weapons == 0 && s.bombs == 0 && s.fighters == 0 && hull.class != HullClass::Hauler {
            add(Warning, "unarmed", "This ship has no weapons.".into(), "Fit a gun, a beam lance or a missile rack.", None, None);
        }
        if s.fighters > hull.wing {
            let (n, over) = (hull.wing, s.fighters - hull.wing);
            let t = if n > 0 { format!("The deck crews can fly {n} fighters. The other {over} would never leave the hangar.") } else { "Nobody aboard can launch fighters.".into() };
            add(Warning, "wing", t, "Take out a hangar and use the room for something else.", None, None);
            s.fighters = n;
        }
        let mut order = self.power_order.clone();
        order.sort();
        order.dedup();
        if order.len() != 6 || self.power_order.len() != 6 {
            add(Error, "power_order", "The shutdown list is incomplete.".into(), "Reset the shutdown order.", None, None);
        }
        Check { stats: s, problems, fed, main }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    fn put(part: &str, deck: usize, x: i32, z: i32) -> Placed {
        Placed { part: part.into(), deck, x, z, rot: false }
    }
    #[test]
    fn ammo_chains_through_other_stores_to_the_lift() {
        let mut d = Design::new("t", "corvette_wren"); // lift at 4,1
        d.inside = vec![put("ammo_s", 0, 3, 1), put("ammo_s", 0, 2, 1), put("ammo_s", 0, 0, 0), put("ammo_s", 1, 2, 1)];
        assert_eq!(d.fed_ammo(|_| true), vec![0, 1]);
        assert_eq!(d.fed_ammo(|i| i != 0), Vec::<usize>::new());
    }
    #[test]
    fn a_deck_has_room_for_only_so_many_wings() {
        let mut d = Design::new("t", "carrier_gantry");
        let wing = d.hull().unwrap().wing;
        d.inside = (0..4).map(|k| put("hangar_l", k, 0, 0)).collect();
        let c = d.check();
        assert_eq!(c.stats.fighters, wing);
        let p = c.problems.iter().find(|p| p.code == "wing").unwrap();
        assert!(p.severity == Severity::Warning && p.text.contains(&format!("{wing} fighters")) && p.text.contains(&format!("other {}", 32 - wing)));
        d.inside.pop();
        assert!(!d.check().problems.iter().any(|p| p.code == "wing"));
    }
    #[test]
    fn placement_reasons_are_plain() {
        let mut d = Design::new("t", "corvette_wren");
        d.inside.push(put("generator_m", 0, 0, 0));
        assert_eq!(d.cannot_place(&put("ammo_s", 0, 4, 1), None).unwrap(), "The lift shaft runs through here.");
        assert_eq!(d.cannot_place(&put("ammo_s", 0, 1, 1), None).unwrap(), "Medium generator is in the way.");
        assert_eq!(d.cannot_place(&put("ammo_s", 0, 6, 0), None).unwrap(), "It would stick out through the hull.");
        assert!(d.cannot_place(&put("hangar_m", 1, 0, 0), None).unwrap().contains("carrier"));
        assert!(d.cannot_place(&put("ammo_s", 0, 2, 2), None).is_none());
        assert!(d.cannot_mount("top1", "gun_m").unwrap().contains("Too big"));
        assert!(d.cannot_mount("port1", "gun_s").unwrap().contains("not the side"));
    }
    #[test]
    fn a_part_at_the_edge_of_the_number_line_is_not_a_fit() {
        let d = Design::new("Far", "destroyer_lark");
        for (x, z) in [(i32::MAX, 0), (0, i32::MAX), (i32::MIN, i32::MIN), (i32::MAX, i32::MAX)] {
            assert!(d.cannot_place(&Placed { part: "ammo_m".into(), deck: 0, x, z, rot: false }, None).is_some(), "{x} {z}");
        }
    }
}
