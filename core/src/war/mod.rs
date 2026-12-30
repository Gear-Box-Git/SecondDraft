//! The belt: a pausable real-time map with fog, supplies, bases and squads.
//!
//! `War` is the save. The screen and the strategic computer both read `view(side)` and act through `command(side, ..)`.
//! Nothing here knows the time of day or runs in the background: call `step` with the seconds that passed.
pub mod ai;
mod bases;
pub mod campaign;
pub mod challenges;
mod draw;
mod fight;
mod fog;
pub mod gen;
mod level;
mod mission;
mod spec;
mod squads;
#[cfg(test)]
mod standin;
pub mod types;
mod view;

#[cfg(test)]
mod tests;

pub use bases::Quote;
pub use draw::Style;
pub use fight::LastBattle;
pub(crate) use fog::showing;
pub use fog::{base64, unbase64, BaseSeen, Ghost, GhostShip, Sight, FOG_H, FOG_W};
pub use spec::*;
pub use level::Terms;
pub use squads::unlock_name;
pub use types::*;
pub use view::*;

use crate::battle::{Condition, Env, Faction, Trait};
use crate::catalog::{catalog, HullClass, InsideKind};
use crate::design::{Design, RANGE_K};
use crate::math::{atan2, v3, V3};
use crate::rng::Rng;
use serde::{Deserialize, Serialize};
use std::collections::{BTreeMap, BTreeSet};

/// Inner tick, seconds.
pub const TICK: f32 = 0.25;
/// Map units a second per unit of a design's top speed.
pub const MAP_SPEED: f32 = 0.25;
/// Hostile squads this close fight.
pub const CONTACT: f32 = 12.0;
/// A hidden, waiting squad springs its ambush at this distance.
pub const STRIKE: f32 = 26.0;
pub const SHIP_SIGHT: f32 = 68.0;
pub const BASE_SIGHT: f32 = 90.0;
pub const DRONE_SIGHT: f32 = 58.0;
/// Speed with no fuel.
pub const CRAWL: f32 = 0.25;
pub const CAPTURE_SECS: f32 = 20.0;
/// Warships this near an open base stop its slips working.
pub const SIEGE: f32 = 25.0;
/// Nobody is attacked again this soon after a battle: winner, loser.
pub const SAFE: (f32, f32) = (15.0, 40.0);
/// The height bands: low, middle, high.
pub const BANDS: [f32; 3] = [-40.0, 0.0, 40.0];
pub const BERTHS: usize = 12;
/// A base's own pumps and presses stop here; more can be brought in.
pub const BRIM: (f32, f32) = (1000.0, 3000.0);
/// Below this much fuel and ammo they run at three times the pace, so that a fleet may have to wait, never for ever.
pub const DREGS: (f32, f32) = (80.0, 240.0);
/// How long a side may go without a base in Conquest before it has lost.
pub const BASELESS: f32 = 300.0;

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct War {
    pub rules: u32,
    pub spec: MapSpec,
    pub seed: u64,
    pub difficulty: Difficulty,
    /// Inner ticks so far.
    pub ticks: u32,
    left_over: f32,
    pub rng: Rng,
    next_id: Id,
    pub status: Status,
    /// Why, when lost.
    pub why: String,
    pub sides: [SideState; 2],
    pub squads: Vec<Squad>,
    pub bases: Vec<Base>,
    pub wrecks: Vec<Wreck>,
    pub drones: Vec<Drone>,
    pub mines: Vec<Mine>,
    pub pending: Option<PendingBattle>,
    pub last: Option<LastBattle>,
    /// Names used by the mission script.
    pub keys: BTreeMap<String, Id>,
    /// Wrecks cut up to the last plate, and by which side.
    #[serde(default)]
    pub fetched: BTreeMap<Id, u8>,
    /// When each trigger fired.
    pub fired: BTreeMap<String, f32>,
    pub flags: BTreeMap<String, i32>,
    pub objectives: Vec<Objective>,
    pub story: Vec<Line>,
    pub choice: Option<Choice>,
    pub chosen: BTreeMap<String, usize>,
    /// (words, map time it runs out)
    pub clock: Option<(String, f32)>,
    /// Veterans waiting for a carry slot in a squad that arrives later.
    pub reserve: Vec<Ship>,
    /// What the mission's own copies and answers were drawn from, in words: "copy" and "counter".
    #[serde(default)]
    pub notes: BTreeMap<String, String>,
    /// Copies the player has been told about (design key), and when.
    #[serde(default)]
    pub told: Vec<(String, f32)>,
}
/// What a mission inherits from the ones before it.
#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct Past {
    /// They fill the `carry` places of side 0's squads.
    pub veterans: Vec<Ship>,
    pub unlocked: Vec<String>,
    pub flags: BTreeMap<String, i32>,
    pub computers: Vec<(String, Vec<Trait>)>,
    /// Designs the other side already knows.
    pub seen_by_ember: Vec<Known>,
}
#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
pub struct SideState {
    pub name: String,
    pub faction: Faction,
    pub unlocked: Vec<String>,
    pub tokens: u8,
    pub ai: Option<ai::Ai>,
    /// Designs the other side has shown us.
    pub known: Vec<Known>,
    /// Salvaged computers with something learned, waiting for a ship: (part, traits).
    pub computers: Vec<(String, Vec<Trait>)>,
    pub notices: Vec<Notice>,
    pub tally: Tally,
    /// Where the lifeboat appears.
    pub home: V3,
    pub had_base: bool,
    /// Map time since when this side has had no base.
    pub baseless: Option<f32>,
    #[serde(with = "fog::packed")]
    pub explored: Vec<u8>,
    pub ghosts: BTreeMap<Id, Ghost>,
    pub base_seen: BTreeMap<Id, BaseSeen>,
    pub wreck_seen: BTreeMap<Id, SeenWreck>,
    pub mine_seen: BTreeSet<Id>,
}
#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
pub struct Tally {
    pub fought: u32,
    pub won: u32,
    pub lost_battles: u32,
    pub kills: u32,
    pub ships_lost: u32,
    pub salvaged: u32,
    pub built: BTreeMap<String, u32>,
    pub captured: u32,
    pub scrap_spent: f32,
}

pub fn clock_text(s: f32) -> String {
    let s = s.max(0.0).round() as u32;
    format!("{}:{:02}", s / 60, s % 60)
}
pub fn part_scrap(id: &str) -> f32 {
    let c = catalog();
    c.inside(id).map(|p| p.scrap).or(c.outside(id).map(|p| p.scrap)).unwrap_or(0) as f32
}
pub fn part_name(id: &str) -> &'static str {
    let c = catalog();
    c.inside(id).map(|p| p.name.as_str()).or(c.outside(id).map(|p| p.name.as_str())).unwrap_or("Unknown part")
}
pub(crate) fn part_unlock(id: &str) -> Option<&'static str> {
    let c = catalog();
    c.inside(id).and_then(|p| p.unlock.as_deref()).or(c.outside(id).and_then(|p| p.unlock.as_deref()))
}
pub fn class_word(c: HullClass) -> &'static str {
    match c {
        HullClass::Corvette => "corvette",
        HullClass::Bomber => "bomber",
        HullClass::Destroyer => "destroyer",
        HullClass::Cruiser => "cruiser",
        HullClass::Carrier => "carrier",
        HullClass::Hauler => "hauler",
    }
}

impl Stock {
    pub fn new(scrap: f32, fuel: f32, ammo: f32) -> Self {
        Stock { scrap, fuel, ammo, parts: BTreeMap::new() }
    }
    pub fn add(&mut self, o: &Stock) {
        self.scrap += o.scrap;
        self.fuel += o.fuel;
        self.ammo += o.ammo;
        for (k, n) in &o.parts {
            self.add_part(k, *n);
        }
    }
    pub fn add_part(&mut self, id: &str, n: i32) {
        let e = self.parts.entry(id.into()).or_insert(0);
        *e += n;
        if *e <= 0 {
            self.parts.remove(id);
        }
    }
    pub fn count(&self, id: &str) -> i32 {
        self.parts.get(id).copied().unwrap_or(0)
    }
    /// Room it takes in a cargo bay.
    pub fn weight(&self) -> f32 {
        self.scrap * 0.4 + self.fuel * 0.6 + self.ammo * 0.2 + self.parts.iter().map(|(k, n)| part_scrap(k) * 0.4 * *n as f32).sum::<f32>()
    }
    pub fn is_empty(&self) -> bool {
        self.scrap < 0.5 && self.fuel < 0.5 && self.ammo < 0.5 && self.parts.is_empty()
    }
    pub fn item(&self, name: &str) -> f32 {
        match name {
            "scrap" => self.scrap,
            "fuel" => self.fuel,
            "ammo" => self.ammo,
            p => self.count(p) as f32,
        }
    }
    /// Moves as much of `want` as there is, and as fits in `room`, into `to`. Parts go first.
    pub fn pour(&mut self, to: &mut Stock, want: &Stock, mut room: f32) {
        for (k, n) in &want.parts {
            let w = (part_scrap(k) * 0.4).max(0.01);
            let k_n = (*n).min(self.count(k)).min((room / w) as i32).max(0);
            if k_n > 0 {
                self.add_part(k, -k_n);
                to.add_part(k, k_n);
                room -= w * k_n as f32;
            }
        }
        for (have, get, want, w) in
            [(&mut self.fuel, &mut to.fuel, want.fuel, 0.6), (&mut self.ammo, &mut to.ammo, want.ammo, 0.2), (&mut self.scrap, &mut to.scrap, want.scrap, 0.4)]
        {
            let n = want.min(*have).min(room.max(0.0) / w).max(0.0);
            *have -= n;
            *get += n;
            room -= n * w;
        }
    }
}

/// Same drawing, same key.
pub fn design_key(d: &Design) -> String {
    let mut h: u64 = 0xcbf2_9ce4_8422_2325;
    for b in serde_json::to_string(d).unwrap_or_default().bytes() {
        h = (h ^ b as u64).wrapping_mul(0x100_0000_01b3);
    }
    format!("{h:016x}")
}
pub fn sum_up(d: &Design) -> ShipSum {
    let s = d.check().stats;
    ShipSum {
        key: design_key(d),
        class: d.hull().map_or("", |h| class_word(h.class)).into(),
        mass: s.mass,
        speed: (s.top_speed * MAP_SPEED).clamp(1.2, 9.0),
        fuel: s.fuel,
        ammo: s.ammo_fed,
        cargo: s.cargo,
        sight: s.sight,
        scrap: s.scrap as f32,
        armed: s.firepower.iter().any(|f| *f > 0.0) || s.bombs > 0 || s.fighters > 0,
        fighters: s.fighters,
        bombs: s.bombs,
    }
}
impl Ship {
    pub fn new(id: Id, name: &str, design: Design) -> Self {
        Ship { id, name: name.into(), condition: Condition::fresh(&design), sum: sum_up(&design), design, traits: vec![], battles: 0, kills: 0, cargo: Stock::default() }
    }
    pub fn is_hauler(&self) -> bool {
        self.sum.class == "hauler"
    }
    /// Can anything still fly it?
    pub fn has_computer(&self) -> bool {
        self.alive_share(InsideKind::Computer) > 0.0
    }
    fn alive_share(&self, kind: InsideKind) -> f32 {
        let (mut all, mut ok) = (0.0, 0.0);
        for (i, p) in self.design.inside.iter().enumerate() {
            if let Some(k) = catalog().inside(&p.part).filter(|k| k.kind == kind) {
                let v = k.output.max(1.0);
                all += v;
                if self.condition.rooms.get(i).map_or(true, |r| *r > 0.0) {
                    ok += v;
                }
            }
        }
        if all > 0.0 { ok / all } else { 0.0 }
    }
    /// Rough fighting worth, in scrap.
    pub fn worth(&self) -> f32 {
        let k = if self.sum.armed { 1.0 } else { 0.1 };
        let c = &self.condition;
        let mounts = if c.mounts.is_empty() { 1.0 } else { c.mounts.iter().sum::<f32>() / c.mounts.len() as f32 };
        self.sum.scrap * k * c.hull * (0.4 + 0.6 * mounts) * if self.sum.ammo > 0.0 { 0.35 + 0.65 * c.ammo } else { 1.0 }
    }
    /// 0 = fine, 1 = falling apart.
    pub fn wear(&self) -> f32 {
        let c = &self.condition;
        let n = (c.rooms.len() + c.mounts.len()).max(1) as f32;
        let parts = 1.0 - c.rooms.iter().chain(&c.mounts).sum::<f32>() / n;
        ((1.0 - c.hull) * 0.5 + parts).min(1.0)
    }
}
impl Squad {
    pub fn worth(&self) -> f32 {
        self.ships.iter().map(Ship::worth).sum()
    }
    pub fn armed(&self) -> bool {
        self.ships.iter().any(|s| s.sum.armed && !s.is_hauler())
    }
    pub fn cargo_room(&self) -> f32 {
        self.ships.iter().map(|s| s.sum.cargo).sum()
    }
    pub fn cargo(&self) -> Stock {
        let mut t = Stock::default();
        self.ships.iter().for_each(|s| t.add(&s.cargo));
        t
    }
    /// Puts as much of `from` aboard as fits.
    pub fn load(&mut self, from: &mut Stock, want: &Stock) {
        let mut want = want.clone();
        for s in &mut self.ships {
            let room = s.sum.cargo - s.cargo.weight();
            if room <= 0.1 {
                continue;
            }
            let mut got = Stock::default();
            from.pour(&mut got, &want, room);
            want.scrap -= got.scrap;
            want.fuel -= got.fuel;
            want.ammo -= got.ammo;
            for (k, n) in &got.parts {
                want.add_part(k, -n);
            }
            s.cargo.add(&got);
        }
    }
    pub fn refresh(&mut self) {
        let n = self.ships.len().max(1) as f32;
        self.fuel = self.ships.iter().map(|s| s.condition.fuel).sum::<f32>() / n;
        self.ammo = self.ships.iter().map(|s| if s.sum.ammo > 0.0 { s.condition.ammo } else { 1.0 }).sum::<f32>() / n;
        self.speed = self
            .ships
            .iter()
            .map(|s| {
                let e = 0.35 + 0.65 * s.alive_share(InsideKind::Engine);
                s.sum.speed * e * if s.condition.fuel <= 0.0 { CRAWL } else { 1.0 }
            })
            .fold(f32::MAX, f32::min);
        if self.ships.is_empty() {
            self.speed = 0.0;
        }
    }
    /// Map units it can go before the tanks are dry. Ships in a squad share fuel.
    pub fn range(&self) -> f32 {
        let fuel: f32 = self.ships.iter().map(|s| s.condition.fuel * s.sum.fuel).sum();
        let mass: f32 = self.ships.iter().map(|s| s.sum.mass / 100.0).sum();
        (fuel * RANGE_K / mass.max(0.1)).min(9999.0)
    }
    /// Pumps fuel between ships so that all of them can go equally far.
    pub(crate) fn share_fuel(&mut self) {
        let mut left: f32 = self.ships.iter().map(|s| s.condition.fuel * s.sum.fuel).sum();
        let mut order: Vec<usize> = (0..self.ships.len()).collect();
        // Small tanks fill first; what does not fit goes on to the next ship.
        let ratio = |s: &Ship| s.sum.fuel / s.sum.mass.max(1.0);
        order.sort_by(|a, b| ratio(&self.ships[*a]).total_cmp(&ratio(&self.ships[*b])).then(a.cmp(b)));
        let mut mass: f32 = self.ships.iter().map(|s| s.sum.mass).sum();
        for i in order {
            let s = &mut self.ships[i];
            let n = (left * s.sum.mass / mass.max(1.0)).min(s.sum.fuel);
            s.condition.fuel = if s.sum.fuel > 0.0 { (n / s.sum.fuel).clamp(0.0, 1.0) } else { 0.0 };
            left -= n;
            mass -= s.sum.mass;
        }
    }
}
impl BaseKind {
    pub fn gun_places(self) -> usize {
        match self {
            BaseKind::Depot => 2,
            BaseKind::Slip => 3,
            BaseKind::Yard => 4,
            BaseKind::Foundry => 6,
            BaseKind::Lifeboat => 0,
        }
    }
    pub fn tier(self) -> u8 {
        match self {
            BaseKind::Foundry => 3,
            BaseKind::Yard => 2,
            _ => 1,
        }
    }
    pub fn builds(self, c: HullClass) -> bool {
        match self {
            BaseKind::Depot => false,
            BaseKind::Lifeboat => matches!(c, HullClass::Corvette | HullClass::Hauler),
            BaseKind::Slip => !matches!(c, HullClass::Cruiser | HullClass::Carrier),
            BaseKind::Yard | BaseKind::Foundry => true,
        }
    }
    pub fn word(self) -> &'static str {
        match self {
            BaseKind::Depot => "depot",
            BaseKind::Slip => "slip",
            BaseKind::Yard => "yard",
            BaseKind::Foundry => "foundry",
            BaseKind::Lifeboat => "lifeboat",
        }
    }
    /// Scrap, fuel, ammo a second.
    pub fn makes(self) -> (f32, f32, f32) {
        match self {
            BaseKind::Depot => (1.0, 1.6, 1.6),
            BaseKind::Slip => (4.0, 0.9, 0.9),
            BaseKind::Yard => (6.5, 1.4, 1.3),
            BaseKind::Foundry => (9.0, 1.4, 1.8),
            BaseKind::Lifeboat => (0.0, 0.8, 1.5),
        }
    }
}
impl Base {
    /// Walls down: it can be captured, and its guns have no power.
    pub fn open(&self) -> bool {
        self.walls <= 0.05
    }
}

impl War {
    pub fn new(spec: &MapSpec, seed: u64, difficulty: Difficulty) -> War {
        War::with_past(spec, seed, difficulty, Past::default())
    }
    pub fn with_past(spec: &MapSpec, seed: u64, difficulty: Difficulty, past: Past) -> War {
        let spec = &spec.after(&past.flags).at_level(difficulty);
        let terms = difficulty.terms();
        let mut w = War {
            rules: crate::battle::RULES_VERSION,
            spec: spec.clone(),
            seed,
            difficulty,
            ticks: 0,
            left_over: 0.0,
            rng: Rng::new(seed),
            next_id: 1,
            status: Status::Running,
            why: String::new(),
            sides: Default::default(),
            squads: vec![],
            bases: vec![],
            wrecks: vec![],
            drones: vec![],
            mines: vec![],
            pending: None,
            last: None,
            keys: BTreeMap::new(),
            fetched: BTreeMap::new(),
            fired: BTreeMap::new(),
            flags: past.flags,
            objectives: vec![],
            story: vec![],
            choice: None,
            chosen: BTreeMap::new(),
            clock: None,
            reserve: past.veterans,
            notes: BTreeMap::new(),
            told: vec![],
        };
        for i in 0..2 {
            let s = &spec.sides[i];
            w.sides[i] = SideState {
                name: s.name.clone(),
                faction: s.faction,
                unlocked: s.unlocked.clone(),
                tokens: s.tokens,
                ai: s.ai.as_ref().map(|a| ai::Ai::new(a.clone(), difficulty, seed ^ (i as u64 + 1))),
                explored: vec![0; FOG_W * FOG_H],
                home: v3(spec.size[0] * if i == 0 { 0.08 } else { 0.92 }, 0.0, spec.size[1] * 0.5),
                ..Default::default()
            };
        }
        for k in past.unlocked {
            if !w.sides[0].unlocked.contains(&k) {
                w.sides[0].unlocked.push(k);
            }
        }
        w.sides[0].computers = past.computers;
        w.sides[1].known = past.seen_by_ember;
        for b in &spec.bases {
            let id = w.id();
            w.keys.insert(b.key.clone(), id);
            let mut stock = b.stock.stock();
            if b.side < 2 {
                let ai = spec.sides[b.side as usize].ai.is_some();
                let k = if ai { terms.theirs } else if spec.kind == MapKind::Mission { terms.yours } else { 1.0 };
                stock.scrap *= k;
                stock.fuel *= k;
                stock.ammo *= k;
            }
            let guns = b.guns.unwrap_or(if b.walls > 0.05 { b.kind.gun_places() } else { 0 }).min(b.kind.gun_places());
            let berth = b.berth.iter().flat_map(|s| w.make_ships(s, b.side)).collect();
            if b.known {
                for side in 0..2 {
                    if side != b.side as usize {
                        w.sides[side].base_seen.insert(id, BaseSeen { name: b.name.clone(), kind: b.kind, side: b.side, walls: b.walls, guns: guns as u32, guards: 0, t: 0.0, now: false });
                    }
                }
            }
            if b.side < 2 && !w.sides[b.side as usize].had_base {
                w.sides[b.side as usize].had_base = true;
                w.sides[b.side as usize].home = p3(b.at);
            }
            w.bases.push(Base {
                id,
                name: b.name.clone(),
                kind: b.kind,
                side: b.side,
                pos: p3(b.at),
                stock,
                walls: b.walls,
                guns: (0..b.kind.gun_places()).map(|g| if g < guns { 1.0 } else { 0.0 }).collect(),
                queue: vec![],
                berth,
                capture: 0.0,
                capturer: None,
                raided: -999.0,
                flow: b.flow,
                saving: false,
                told: -999.0,
            });
        }
        for x in &spec.wrecks {
            let id = w.id();
            w.keys.insert(x.key.clone(), id);
            let blueprint = x.ship.as_ref().map(|s| w.design_of(s, 0, x.from));
            let wreck = Wreck { id, pos: p3(x.at), name: x.name.clone(), from_side: x.from, stock: x.stock.stock(), computer: x.computer.clone(), blueprint };
            if x.known {
                w.sides.iter_mut().for_each(|s| {
                    s.wreck_seen.insert(id, wreck_card(&wreck));
                });
            }
            w.wrecks.push(wreck);
        }
        for q in spec.squads.clone() {
            if q.present {
                w.bring_in(&q);
            }
        }
        for s in 0..2u8 {
            if let Some(q) = w.squads.iter().find(|q| q.side == s) {
                if !w.sides[s as usize].had_base {
                    w.sides[s as usize].home = q.pos;
                }
            }
        }
        w.start_objectives();
        w.look();
        w.mission_tick();
        w
    }
    pub(crate) fn id(&mut self) -> Id {
        self.next_id += 1;
        self.next_id - 1
    }
    /// Map seconds since the start.
    pub fn t(&self) -> f32 {
        self.ticks as f32 * TICK
    }
    /// Loading a save. A result that was locked stays locked: quitting is not a retry.
    pub fn from_save(json: &str) -> Result<War, String> {
        let mut w: War = serde_json::from_str(json).map_err(|_| "This save cannot be read.".to_string())?;
        if w.rules != crate::battle::RULES_VERSION {
            return Err("This save was made by a version with different rules.".into());
        }
        if w.sides.iter().any(|s| s.explored.len() != FOG_W * FOG_H) || w.spec.size.iter().any(|s| !(*s > 0.0)) {
            return Err("This save is damaged.".into());
        }
        if let Some(l) = &mut w.last {
            l.open = false;
        }
        Ok(w)
    }
    pub fn to_save(&self) -> String {
        serde_json::to_string(self).unwrap_or_default()
    }
    pub fn design_of(&self, s: &ShipSpec, n: u32, side: u8) -> Design {
        if let Some(d) = &s.design {
            return d.clone();
        }
        if let Some(d) = s.stock.as_deref().and_then(draw::stock) {
            return d;
        }
        let x = &self.spec.sides[side.min(1) as usize];
        draw::draft(x.faction, &s.hull, s.style, &x.unlocked, s.seed ^ ((n as u64) << 8))
    }
    /// A ship drawn from the best of what `side` has met: the design, and a name if it is a copy.
    fn drawn_after(&mut self, s: &ShipSpec, n: u32, side: u8) -> Option<(Design, Option<String>)> {
        let how = s.after?;
        let me = &self.sides[side.min(1) as usize];
        let class = s.stock.as_deref().and_then(draw::stock).and_then(|d| d.hull().map(|h| h.class)).or(catalog().hull(&s.hull).map(|h| h.class));
        let mut met: Vec<&Known> = me.known.iter().filter(|k| k.design.check().buildable() && k.design.hull().is_some_and(|h| h.class != HullClass::Hauler)).collect();
        met.sort_by(|a, b| b.score().total_cmp(&a.score()));
        let seed = self.seed ^ s.seed ^ ((n as u64) << 8);
        match how {
            After::Copy => {
                // Something of the same weight, so that the fight stays the one the mission planned.
                let same: Vec<&&Known> = met.iter().filter(|k| k.design.hull().map(|h| h.class) == class).collect();
                let first = same.get(n as usize % same.len().max(1))?.design.clone();
                let c = draw::foreman(std::slice::from_ref(&first), &me.unlocked, seed);
                let title = first.name.trim().trim_start_matches("Foreman's ").to_string();
                self.notes.entry("copy".into()).or_insert_with(|| mission::in_first_person(&c.why));
                let name = format!("{title}, corrected");
                self.notes.entry("lead".into()).or_insert_with(|| name.clone());
                Some((c.design, Some(name)))
            }
            After::Counter => {
                let seen: Vec<Design> = met.iter().take(6).map(|k| k.design.clone()).collect();
                if seen.is_empty() {
                    return None;
                }
                let hull = s.stock.as_deref().and_then(draw::stock).map_or(s.hull.clone(), |d| d.hull);
                let c = match self.difficulty.terms().tries {
                    0 => draw::counter(&seen, &hull, &me.unlocked, seed),
                    t => draw::counter_tried(&seen, &hull, &me.unlocked, seed, t),
                };
                self.notes.entry("counter".into()).or_insert(c.why);
                Some((c.design, None))
            }
        }
    }
    fn make_ships(&mut self, s: &ShipSpec, side: u8) -> Vec<Ship> {
        let n = s.n.unwrap_or(1);
        (0..n)
            .map(|i| {
                let (d, own) = self.drawn_after(s, i, side).unwrap_or_else(|| (self.design_of(s, i, side), None));
                let name = if let Some(n) = own { n } else if s.name.is_empty() { self.ship_name(side) } else if n > 1 { format!("{} {}", s.name, i + 1) } else { s.name.clone() };
                let mut ship = Ship::new(self.id(), &name, d);
                ship.traits = s.traits.clone();
                if s.hurt > 0.0 {
                    ship.condition.hull = 1.0 - s.hurt;
                    for (i, r) in ship.condition.rooms.iter_mut().enumerate() {
                        let kind = ship.design.inside.get(i).and_then(|p| catalog().inside(&p.part)).map(|p| p.kind);
                        // Badly hurt means towed: the engines are what went.
                        *r = if kind == Some(InsideKind::Engine) && s.hurt > 0.6 { 0.0 } else { 1.0 - s.hurt * 0.6 };
                    }
                }
                ship
            })
            .collect()
    }
    /// Every ship's name on the map, in a dock, on a slip or on its way.
    fn names(&self) -> BTreeSet<String> {
        self.squads.iter().flat_map(|q| &q.ships).chain(self.bases.iter().flat_map(|b| &b.berth)).chain(&self.reserve).map(|s| s.name.clone()).chain(self.bases.iter().flat_map(|b| &b.queue).filter(|q| q.refit.is_none()).map(|q| q.name.clone())).collect()
    }
    /// A name no ship has right now.
    pub(crate) fn ship_name(&mut self, side: u8) -> String {
        let taken: Vec<String> = self.names().into_iter().collect();
        self.sole_name(draw::names::new_ship_name(self.sides[side.min(1) as usize].faction, &taken, self.seed ^ self.next_id as u64), &[])
    }
    /// `wish`, or "Umbrella II" if there is an Umbrella already.
    pub(crate) fn sole_name(&self, wish: String, also: &[String]) -> String {
        let taken = self.names();
        let free = |n: &String| !taken.contains(n) && !also.contains(n);
        if free(&wish) {
            return wish;
        }
        ["II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X"].iter().map(|k| format!("{wish} {k}")).find(free).unwrap_or(wish)
    }
    pub(crate) fn bring_in(&mut self, q: &SquadSpec) {
        let mut ships: Vec<Ship> = q.ships.iter().flat_map(|s| self.make_ships(s, q.side)).collect();
        for slot in 0..q.carry.min(ships.len()) {
            // A veteran takes the place of a ship of its own class, so no squad ends up all haulers.
            let Some(k) = self.reserve.iter().position(|v| q.side == 0 && v.sum.class == ships[slot].sum.class) else { continue };
            let mut v = self.reserve.remove(k);
            v.id = self.id();
            v.condition = Condition::fresh(&v.design);
            v.cargo = Stock::default();
            v.sum = sum_up(&v.design);
            ships[slot] = v;
        }
        // No two ships share a name. A stand-in called after a veteran who is still to come gives way.
        let mut given: Vec<String> = vec![];
        for i in 0..ships.len() {
            let name = std::mem::take(&mut ships[i].name);
            let veteran = self.reserve.iter().any(|v| v.name == name);
            ships[i].name = if veteran { self.ship_name(q.side) } else { self.sole_name(name, &given) };
            given.push(ships[i].name.clone());
        }
        for s in &mut ships {
            s.condition.fuel = s.condition.fuel.min(q.fuel);
            s.condition.ammo = s.condition.ammo.min(q.ammo);
        }
        let id = self.id();
        let dock = q.dock.as_ref().and_then(|k| self.keys.get(k)).copied();
        let pos = dock.and_then(|b| self.base(b)).map_or(p3(q.at), |b| b.pos);
        let task = self.task_of(&q.task);
        self.keys.insert(q.key.clone(), id);
        let mut s = Squad {
            id, side: q.side, name: q.name.clone(), ships, pos, heading: if q.side == 0 { 0.0 } else { crate::math::PI }, speed: 0.0, task, docked: dock,
            fuel: 1.0, ammo: 1.0, safe_until: 0.0, drones: 1, mines: 0, still: 0.0, work: 0.0, locked: q.locked,
        };
        s.refresh();
        self.squads.push(s);
    }
    pub fn base(&self, id: Id) -> Option<&Base> {
        self.bases.iter().find(|b| b.id == id)
    }
    pub(crate) fn base_ix(&self, id: Id) -> Option<usize> {
        self.bases.iter().position(|b| b.id == id)
    }
    pub fn squad(&self, id: Id) -> Option<&Squad> {
        self.squads.iter().find(|b| b.id == id)
    }
    pub(crate) fn squad_ix(&self, id: Id) -> Option<usize> {
        self.squads.iter().position(|b| b.id == id)
    }
    /// The environment here, by the nearest centre.
    pub fn env_at(&self, p: V3) -> Env {
        env_at(&self.spec.zones, p)
    }
    pub(crate) fn nearest_base(&self, side: u8, p: V3) -> Option<&Base> {
        let mut best: Option<(&Base, f32)> = None;
        for b in self.bases.iter().filter(|b| b.side == side) {
            let d = b.pos.dist(p);
            if best.map_or(true, |x| d < x.1) {
                best = Some((b, d));
            }
        }
        best.map(|b| b.0)
    }
    pub(crate) fn tell(&mut self, side: u8, kind: NoticeKind, text: impl Into<String>, at: Option<V3>) {
        if side > 1 {
            return;
        }
        let (id, t) = (self.id(), self.t());
        let n = &mut self.sides[side as usize].notices;
        n.push(Notice { id, t, kind, text: text.into(), at });
        if n.len() > 60 {
            n.remove(0);
        }
    }

    /// Moves map time on by `dt` seconds. Stops early when a battle has to be fought or a choice made.
    pub fn step(&mut self, dt: f32) {
        if !dt.is_finite() {
            return;
        }
        self.left_over += dt.clamp(0.0, 120.0);
        while self.left_over >= TICK {
            if self.status != Status::Running || self.pending.is_some() || (self.choice.is_some() && self.sides[0].ai.is_none()) {
                self.left_over = 0.0;
                return;
            }
            self.left_over -= TICK;
            self.tick();
        }
    }
    fn tick(&mut self) {
        self.ticks += 1;
        if let Some(l) = &mut self.last {
            l.open = false;
        }
        self.bases_tick();
        self.squads_tick();
        if self.ticks % 2 == 0 {
            self.look();
            self.mission_tick();
        }
        if self.status == Status::Running {
            self.commanders();
            self.contacts();
            self.over();
        }
    }
    /// The strategic computers think. They get a `View` and give back `Command`s, like any player.
    fn commanders(&mut self) {
        // Whoever thinks second sees what the first has just done, so they take turns.
        for k in 0..2u8 {
            let side = (k + (self.ticks / 7 % 2) as u8) % 2;
            let t = self.t();
            let Some(mut ai) = self.sides[side as usize].ai.take() else { continue };
            if ai.due(t) {
                let orders = ai.think(&self.view(side));
                self.sides[side as usize].ai = Some(ai);
                for c in orders {
                    // An order that turns out to be impossible is simply not carried out.
                    let _ = self.command(side, c);
                }
            } else {
                self.sides[side as usize].ai = Some(ai);
            }
        }
    }
    /// Hands a side to a strategic computer (or back to a player).
    pub fn set_ai(&mut self, side: u8, spec: Option<AiSpec>, level: Difficulty) {
        self.sides[side as usize].ai = spec.map(|s| ai::Ai::new(s, level, self.seed ^ (side as u64 + 1)));
    }
    fn over(&mut self) {
        for s in 0..2 {
            let held = self.bases.iter().any(|b| b.side == s as u8 && b.kind != BaseKind::Lifeboat);
            let t = self.t();
            let st = &mut self.sides[s];
            if held {
                st.had_base = true;
                st.baseless = None;
            } else if st.baseless.is_none() {
                st.baseless = Some(t);
            }
            if self.spec.kind == MapKind::Conquest && self.sides[s].baseless.is_some_and(|b| t - b >= BASELESS) {
                self.status = if s == 0 { Status::Lost } else { Status::Won };
                if s == 0 {
                    self.why = "No base for five minutes. The crews ashore had to come to terms.".into();
                }
            }
        }
    }

    /// Could this squad take this task right now? An `Err` says why not, as `command` would. Changes nothing.
    pub fn may(&self, side: u8, squad: Id, task: &Task) -> Result<(), String> {
        let i = self.squad_ix(squad).filter(|i| self.squads[*i].side == side).ok_or("That squad is not yours, or is gone.")?;
        if self.squads[i].locked {
            return Err(format!("{} is following its own course.", self.squads[i].name));
        }
        self.check_task(side, i, task)
    }
    /// Asks for something. An `Err` is a plain sentence that can be shown as it is.
    pub fn command(&mut self, side: u8, c: Command) -> Result<(), String> {
        if side > 1 {
            return Err("Nobody is playing that side.".into());
        }
        if let Command::Redraft { battle } = c {
            return self.redraft(side, battle);
        }
        if self.pending.is_some() {
            return Err("There is a battle to settle first.".into());
        }
        if self.status != Status::Running {
            return Err("This is over.".into());
        }
        let own = |w: &War, id: Id| w.squad_ix(id).filter(|i| w.squads[*i].side == side).ok_or("That squad is not yours, or is gone.".to_string());
        let own_base = |w: &War, id: Id| w.base_ix(id).filter(|i| w.bases[*i].side == side).ok_or("That base is not yours.".to_string());
        match c {
            Command::Task { squad, task } => {
                let i = own(self, squad)?;
                if self.squads[i].locked {
                    return Err(format!("{} is following its own course.", self.squads[i].name));
                }
                self.check_task(side, i, &task)?;
                self.set_task(i, task);
                Ok(())
            }
            Command::Build { base, design, name } => {
                let i = own_base(self, base)?;
                self.start_build(i, design, name)
            }
            Command::Refit { base, ship, design } => {
                let i = own_base(self, base)?;
                self.start_refit(i, ship, design)
            }
            Command::CancelBuild { base, index } => {
                let i = own_base(self, base)?;
                if index >= self.bases[i].queue.len() {
                    return Err("That is no longer in the queue.".into());
                }
                let b = self.bases[i].queue.remove(index);
                self.bases[i].stock.add(&b.spent);
                Ok(())
            }
            Command::FormSquad { base, ships, name, into } => {
                let i = own_base(self, base)?;
                self.form_squad(i, ships, name, into)
            }
            Command::Disband { squad } => {
                let i = own(self, squad)?;
                if self.squads[i].locked {
                    return Err(format!("{} is following its own course.", self.squads[i].name));
                }
                let Some(b) = self.squads[i].docked.and_then(|b| self.base_ix(b)) else {
                    return Err("Dock the squad first. Ships cannot be left adrift.".into());
                };
                if self.bases[b].berth.len() + self.squads[i].ships.len() > BERTHS {
                    return Err("There is no room in the berth.".into());
                }
                let q = self.squads.remove(i);
                self.bases[b].berth.extend(q.ships);
                Ok(())
            }
            Command::LaunchDrone { from, to } => {
                let to = self.clamp(to);
                let pos = if let Ok(i) = own(self, from) {
                    if self.squads[i].drones <= 0 {
                        return Err("This squad has no scout drones left. It takes on more at a base.".into());
                    }
                    self.squads[i].drones -= 1;
                    self.squads[i].pos
                } else {
                    let i = own_base(self, from)?;
                    if self.drones.iter().filter(|d| d.side == side).count() >= 4 {
                        return Err("Four drones are already out. Wait for one to run dry.".into());
                    }
                    if self.bases[i].stock.scrap < 10.0 {
                        return Err("A scout drone costs 10 scrap, and there is not enough here.".into());
                    }
                    self.bases[i].stock.scrap -= 10.0;
                    self.bases[i].pos
                };
                let id = self.id();
                self.drones.push(Drone { id, side, pos, to, life: 90.0 });
                Ok(())
            }
            Command::Melt { base, part, n } => {
                let i = own_base(self, base)?;
                let b = &mut self.bases[i];
                if n <= 0 || b.stock.count(&part) < n {
                    return Err("There are not that many in stock.".into());
                }
                b.stock.add_part(&part, -n);
                b.stock.scrap += part_scrap(&part) * 0.6 * n as f32;
                Ok(())
            }
            Command::SaveScrap { base, on } => {
                let i = own_base(self, base)?;
                self.bases[i].saving = on;
                Ok(())
            }
            Command::Load { squad, stock } => {
                let i = own(self, squad)?;
                let Some(b) = self.squads[i].docked.and_then(|b| self.base_ix(b)) else { return Err("Dock at a base to load.".into()) };
                if self.squads[i].cargo_room() <= 0.0 {
                    return Err("Only haulers can carry stock.".into());
                }
                if [stock.scrap, stock.fuel, stock.ammo].iter().any(|v| !(*v >= 0.0)) {
                    return Err("That amount makes no sense.".into());
                }
                self.squads[i].load(&mut self.bases[b].stock, &stock);
                Ok(())
            }
            Command::Redraft { .. } => unreachable!(),
            Command::Choose { choice, option } => {
                let Some(c) = self.choice.clone().filter(|c| c.id == choice && side == 0) else { return Err("There is nothing to choose now.".into()) };
                if option >= c.options.len() {
                    return Err("That is not one of the choices.".into());
                }
                self.chosen.insert(choice, option);
                self.choice = None;
                Ok(())
            }
            Command::Rename { squad, name } => {
                let i = own(self, squad)?;
                let name: String = name.trim().chars().filter(|c| !c.is_control()).take(24).collect();
                if name.is_empty() {
                    return Err("A squad needs a name.".into());
                }
                self.squads[i].name = name;
                Ok(())
            }
            Command::Dismantle { base, ship } => {
                let i = own_base(self, base)?;
                let Some(k) = self.bases[i].berth.iter().position(|s| s.id == ship) else { return Err("Move the ship to the berth first.".into()) };
                if self.bases[i].queue.iter().any(|q| q.refit == Some(ship)) {
                    return Err("That ship is being refitted.".into());
                }
                let s = self.bases[i].berth.remove(k);
                let (stock, computer) = fight::parts_of(&s, 0.4);
                self.bases[i].stock.add(&stock);
                self.bases[i].stock.add(&s.cargo);
                if let Some((p, tr)) = computer {
                    self.bases[i].stock.add_part(&p, 1);
                    if !tr.is_empty() {
                        self.sides[side as usize].computers.push((p, tr));
                    }
                }
                Ok(())
            }
        }
    }
    pub(crate) fn clamp(&self, p: V3) -> V3 {
        let f = |v: f32, hi: f32| if v.is_finite() { v.clamp(0.0, hi) } else { 0.0 };
        v3(f(p.x, self.spec.size[0]), if p.y.is_finite() { p.y.clamp(BANDS[0], BANDS[2]) } else { 0.0 }, f(p.z, self.spec.size[1]))
    }
}
pub(crate) fn env_at(zones: &[ZoneSpec], p: V3) -> Env {
    let mut best = (1.0, Env::Clear);
    for z in zones {
        let d = v3(p.x - z.at[0], 0.0, p.z - z.at[2]).len() / z.r.max(1.0);
        if d < best.0 {
            best = (d, z.env);
        }
    }
    best.1
}
/// Up out of the rocks: quicker, but in plain sight.
pub(crate) fn above(p: V3) -> bool {
    p.y.abs() > 20.0
}
pub(crate) fn heading(from: V3, to: V3) -> f32 {
    atan2(to.z - from.z, to.x - from.x)
}
