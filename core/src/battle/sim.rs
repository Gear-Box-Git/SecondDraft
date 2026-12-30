//! The state of a running battle and the parts of a ship that keep themselves going:
//! power, fuel, computers, fires and repair. Flying is in `fly`, shooting in `fire`, damage in `hurt`.
use super::*;
use crate::catalog::*;
use crate::design::*;
use crate::math::*;
use crate::rng::Rng;

pub(super) const DT: f32 = 1.0 / TICKS_PER_SEC as f32;
/// Grid marks: outside the hull, and a square with nothing in it.
pub(super) const OUT: u16 = u16::MAX;
pub(super) const EMPTY: u16 = u16::MAX - 1;
pub(super) const BASE: u8 = 254;
pub(super) const NOBODY: u8 = 255;
const GROUPS: [&str; 6] = ["computer", "shields", "weapons", "engines", "repair", "sensors"];

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(super) enum Aim {
    None,
    Ship(usize),
    Craft(usize),
    Base,
}
pub(super) struct Room {
    pub part: &'static InsidePart,
    pub deck: usize,
    pub cells: Vec<(i32, i32)>,
    pub hp: f32,
    pub max: f32,
    /// Shots or fuel still inside.
    pub load: f32,
    /// Seconds of fire left, and what lit it.
    pub fire: f32,
    pub fire_ev: Option<u32>,
    /// Last quarter reported.
    pub step: i32,
    pub hurt_ev: Option<u32>,
}
impl Room {
    pub fn alive(&self) -> bool {
        self.hp > 0.0
    }
    /// A damaged room still works, only worse.
    pub fn eff(&self) -> f32 {
        if self.hp <= 0.0 {
            0.0
        } else {
            0.35 + 0.65 * (self.hp / self.max / 0.7).min(1.0)
        }
    }
}
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(super) enum Quiet {
    No,
    Ammo,
    Power,
    Computer,
    Lost,
}
pub(super) struct Mt {
    pub part: &'static OutsidePart,
    pub face: Face,
    pub pos: V3,
    /// For armour this is the plate that is left.
    pub hp: f32,
    pub max: f32,
    /// Where the turret points, ship-local.
    pub yaw: f32,
    pub pitch: f32,
    pub cool: f32,
    pub left: i32,
    pub next: f32,
    pub aim: Aim,
    pub quiet: Quiet,
    pub quiet_ev: Option<u32>,
}
impl Mt {
    pub fn alive(&self) -> bool {
        self.hp > 0.0
    }
    pub fn armed(&self) -> bool {
        self.alive() && self.part.kind.is_weapon()
    }
    pub fn hurts_ships(&self) -> bool {
        self.armed() && self.part.kind != OutsideKind::Pd
    }
}
pub(super) struct Hole {
    pub at: V3,
    pub deck: usize,
    pub sum: f32,
    pub told: f32,
    pub ev: Option<u32>,
}
#[derive(Clone, Copy)]
pub(super) struct Cook {
    pub at: f32,
    pub room: usize,
    pub shots: f32,
    pub cause: u32,
    pub by: u8,
}
#[derive(Clone, Copy, Default)]
pub(super) struct Tally {
    pub dealt: f32,
    pub taken: f32,
    pub kills: u32,
    pub big_kill: bool,
    pub near_kill: bool,
    pub shots: u32,
    pub hits: u32,
    pub far_hits: u32,
    pub shot_at: u32,
    pub hit_by: u32,
    pub mended: u32,
    pub used_backup: bool,
}
pub(super) struct Ship<'a> {
    pub side: usize,
    pub slot: usize,
    pub set: &'a ShipSetup,
    pub hull: &'static Hull,
    pub grid: Vec<u16>,
    pub rooms: Vec<Room>,
    pub mounts: Vec<Mt>,
    pub half: V3,
    pub radius: f32,
    /// The hull as it is drawn: middle and half extents, ship-local. Keeps ships from flying through each other.
    pub body_at: V3,
    pub body: V3,

    pub pos: V3,
    pub vel: V3,
    pub yaw: f32,
    pub pitch: f32,
    pub yaw_rate: f32,
    pub throttle: f32,
    pub axes: (V3, V3, V3),
    /// Weaving: where it is slipping now, where it wants to, and when it picks again.
    pub jink: V3,
    pub jink_to: V3,
    pub jink_at: f32,

    pub state: ShipState,
    pub hp: f32,
    pub hp_max: f32,
    pub shield: [f32; 4],
    pub shield_max: [f32; 4],
    pub down_until: [f32; 4],
    /// Times each arc has failed: it comes back weaker every time.
    pub fails: [i32; 4],
    pub down_ev: [Option<u32>; 4],
    pub plate_ev: [Option<u32>; 4],
    pub core: f32,
    pub holes: Vec<Hole>,

    // Worked out by `refresh` whenever something breaks or mends.
    pub dirty: bool,
    pub comp: Option<usize>,
    pub made: f32,
    pub draws: [f32; 6],
    pub thrust: f32,
    pub mass: f32,
    pub sight: f32,
    pub sensor_aim: f32,
    pub fed: Vec<usize>,
    pub ammo: f32,
    pub reach: f32,
    pub reach_max: f32,
    pub armed: bool,

    pub ammo_full: f32,
    pub fuel: f32,
    pub fuel_full: f32,
    pub battery: f32,
    pub battery_max: f32,
    pub on: [bool; 6],
    pub off_until: f32,
    pub power: f32,
    pub power_ev: Option<u32>,
    pub short_ev: [Option<u32>; 6],
    pub ammo_ev: Option<u32>,
    pub reboot_at: f32,
    pub brain_ev: Option<u32>,
    pub aim_before: f32,

    pub order: Order,
    pub band: u8,
    pub band_at: f32,
    pub target: Aim,
    pub target_at: f32,
    pub think_at: f32,
    pub sense: f32,
    pub sense_at: f32,
    pub want: V3,
    pub speed: f32,
    pub want_y: f32,
    pub seen: bool,
    pub wait: f32,
    pub flee_at: f32,
    pub pestered: f32,
    /// Weight of the hits of the last few seconds, as a share of the hull: crews under fire shoot worse.
    pub rattled: f32,
    /// Enemy ships that have picked this one as their target.
    pub hunters: i32,
    pub bombs: i32,
    pub bomb_cool: f32,
    pub launch_at: f32,
    pub bump_at: f32,
    /// Ammo stores that are burning towards an explosion.
    pub cook: Vec<Cook>,
    pub blasts: i32,
    pub tally: Tally,
}
impl Ship<'_> {
    pub fn att(&self) -> Attitude {
        Attitude { yaw: self.yaw, pitch: self.pitch }
    }
    pub fn world(&self, l: V3) -> V3 {
        let (f, u, s) = self.axes;
        self.pos + f * l.x + u * l.y + s * l.z
    }
    pub fn local_dir(&self, w: V3) -> V3 {
        let (f, u, s) = self.axes;
        v3(w.dot(f), w.dot(u), w.dot(s))
    }
    /// The middle of the hull as drawn.
    pub fn mid(&self) -> V3 {
        self.world(self.body_at)
    }
    /// How far the drawn hull reaches from its middle in this direction (a unit vector). It is taken as an ellipsoid, a little
    /// fuller than one, so that ships slide round each other without corners to catch on.
    pub fn span(&self, dir: V3) -> f32 {
        let d = self.local_dir(dir);
        let (x, y, z) = (d.x * self.body.x, d.y * self.body.y, d.z * self.body.z);
        (x * x + y * y + z * z).sqrt() * 1.04
    }
    pub fn here(&self) -> bool {
        !matches!(self.state, ShipState::Gone | ShipState::Wreck)
    }
    /// Has a mind and a hull: it can still act.
    pub fn able(&self) -> bool {
        matches!(self.state, ShipState::Fighting | ShipState::Rebooting | ShipState::Withdrawing)
    }
    pub fn thinking(&self) -> bool {
        matches!(self.state, ShipState::Fighting | ShipState::Withdrawing) && self.on[0]
    }
    pub fn has(&self, t: Trait) -> bool {
        self.set.traits.contains(&t)
    }
    pub fn computer(&self) -> Option<&'static InsidePart> {
        self.comp.map(|c| self.rooms[c].part)
    }
    pub fn aim_stat(&self) -> f32 {
        let Some(c) = self.comp else { return 0.0 };
        let sensors = if self.on[5] { self.sensor_aim } else { 0.0 };
        (self.rooms[c].part.aim * (0.75 + 0.25 * self.rooms[c].eff()) + sensors - self.pestered.min(12.0) - self.shaken()).clamp(0.0, 100.0)
    }
    /// Aim lost to being shot at. Half of it comes quickly and it never passes the limit, so the second and third ship
    /// firing at one target add little: a fleet that leaves an enemy alone lets it shoot in peace.
    pub fn shaken(&self) -> f32 {
        let n = &catalog().battle;
        n.rattle * self.rattled / (self.rattled + n.rattle_at)
    }
    pub fn dodge_stat(&self) -> f32 {
        if !self.thinking() || !self.on[3] {
            return 0.0;
        }
        let extra = if self.has(Trait::Slippery) && self.hp > 0.5 * self.hp_max { 6.0 } else { 0.0 };
        self.computer().map_or(0.0, |c| c.dodge + extra)
    }
    /// How well it jinks, 0..1. Any computer can throw the ship about a little; a good one does it when it counts.
    pub fn nimble(&self) -> f32 {
        match self.dodge_stat() {
            d if d > 0.0 => 0.3 + 0.7 * d / 100.0,
            _ => 0.0,
        }
    }
    /// A quick ship is harder to hit; one that has nearly stopped is a mark.
    pub fn pace(&self) -> f32 {
        (self.vel.len() / 12.5).clamp(0.25, 2.1)
    }
    /// A ship that several enemies aim at stops thinking about its own attack and weaves for its life.
    pub fn hunted(&self) -> f32 {
        1.0 + catalog().battle.hunted * (self.hunters - 1).clamp(0, 4) as f32
    }
    pub fn flying(&self, near: bool) -> f32 {
        let extra = if near && self.has(Trait::Brawler) { 8.0 } else { 0.0 };
        self.computer().map_or(0.0, |c| c.manoeuvre + extra)
    }
    pub fn orders(&self) -> u8 {
        self.computer().map_or(0, |c| c.orders)
    }
    pub fn top_speed(&self) -> f32 {
        SPEED_K * self.thrust / self.mass
    }
    pub fn ammo_part(&self) -> f32 {
        if self.ammo_full > 0.0 {
            let left = self.rooms.iter().filter(|r| r.part.kind == InsideKind::Ammo && r.alive()).fold(0.0, |a, r| a + r.load);
            (left / self.ammo_full).clamp(0.0, 1.0)
        } else {
            0.0
        }
    }
    pub fn cell(&self, deck: i32, x: i32, z: i32) -> u16 {
        let (l, w) = (self.hull.length, self.hull.width);
        if deck < 0 || deck >= self.hull.decks.len() as i32 || x < 0 || x >= l || z < 0 || z >= w {
            return OUT;
        }
        self.grid[((deck * l + x) * w + z) as usize]
    }
    pub fn group_of(k: InsideKind) -> Option<usize> {
        Some(match k {
            InsideKind::Computer => 0,
            InsideKind::ShieldCore => 1,
            InsideKind::Engine => 3,
            InsideKind::Repair => 4,
            InsideKind::Hangar | InsideKind::BombBay => 2,
            _ => return None,
        })
    }
}
pub(super) struct Craft {
    pub owner: usize,
    pub side: usize,
    pub pos: V3,
    pub vel: V3,
    pub hp: f32,
    pub alive: bool,
    pub out: bool,
    pub cool: f32,
    pub bursts: i32,
    pub ready_at: f32,
    pub aim: Aim,
    pub look_at: f32,
    /// Breaking off after a pass, towards this point.
    pub away: f32,
    pub away_to: V3,
    pub weave: f32,
}
#[derive(Clone, Copy)]
pub(super) struct Bullet {
    pub shot: usize,
    pub p0: V3,
    pub dir: V3,
    pub speed: f32,
    pub t0: f32,
    pub end: f32,
    pub rock: Option<usize>,
    pub aim: Aim,
    pub checked: bool,
    pub hit: Hit,
}
#[derive(Clone, Copy)]
pub(super) struct Hit {
    pub by: u8,
    pub kind: ShotKind,
    pub damage: f32,
    /// Weight of the whole blow, for armour.
    pub weight: f32,
    pub pierce: f32,
    pub burst: f32,
    pub from_dist: f32,
}
pub(super) struct Seeker {
    pub shot: usize,
    pub side: usize,
    pub pos: V3,
    pub vel: V3,
    pub speed: f32,
    pub turn: f32,
    pub born: f32,
    pub life: f32,
    pub hp: f32,
    pub lock: bool,
    pub aim: Aim,
    pub trail: Vec<V3>,
    pub hit: Hit,
    pub rolled: bool,
    /// Lost its lock on the last turn: swings wide towards this heading.
    pub veer: Option<V3>,
    pub dead: bool,
}
pub(super) struct Beam {
    pub shot: usize,
    pub ship: usize,
    pub mount: usize,
    pub aim: Aim,
    /// Where on the target it burns, target-local.
    pub at: V3,
    pub until: f32,
    pub hit: Hit,
}
pub(super) struct Base {
    pub pos: V3,
    pub radius: f32,
    pub walls: f32,
    pub walls_max: f32,
    pub walls_ev: Option<u32>,
    pub guns: Vec<Turret>,
}
pub(super) struct Turret {
    pub pos: V3,
    pub hp: f32,
    pub cool: f32,
    pub left: i32,
    pub next: f32,
    pub aim: Aim,
}
impl Base {
    pub fn standing(&self) -> bool {
        self.walls > 0.0 || self.guns.iter().any(|g| g.hp > 0.0)
    }
    pub fn aims(&self) -> bool {
        self.guns.iter().any(|g| g.hp > 0.0)
    }
}
pub(super) struct World<'a> {
    pub setup: &'a Setup,
    pub c: &'static Catalog,
    pub n: &'static BattleNumbers,
    pub rng: Rng,
    pub tick: u32,
    pub t: f32,
    pub ships: Vec<Ship<'a>>,
    pub craft: Vec<Craft>,
    pub bullets: Vec<Bullet>,
    pub seekers: Vec<Seeker>,
    pub beams: Vec<Beam>,
    pub base: Option<Base>,
    pub rocks: Vec<Obstacle>,
    /// Damage left before a live hulk goes up; below zero = gone.
    pub rock_hp: Vec<f32>,
    pub shots: Vec<Shot>,
    pub events: Vec<Event>,
    pub frames: Vec<Frame>,
    pub hash: u64,
}

pub(super) fn safe(x: f32) -> f32 {
    if x.is_finite() {
        x.clamp(0.0, 1.0)
    } else {
        1.0
    }
}

impl<'a> Ship<'a> {
    pub fn build(side: usize, slot: usize, set: &'a ShipSetup) -> Ship<'a> {
        let c = catalog();
        let d = &set.design;
        let known = d.hull();
        let hull = known.unwrap_or(&c.hulls[0]);
        let cond = set.condition.as_ref();
        let frac = |v: Option<&Vec<f32>>, i: usize| v.and_then(|v| v.get(i)).map_or(1.0, |x| safe(*x));
        let (l, w, n) = (hull.length, hull.width, hull.decks.len() as i32);
        let mut grid = vec![OUT; (l * w * n) as usize];
        for k in 0..n {
            for x in 0..l {
                for z in 0..w {
                    if hull.has(k as usize, x, z) {
                        grid[((k * l + x) * w + z) as usize] = EMPTY;
                    }
                }
            }
        }
        let (ammo0, fuel0) = (cond.map_or(1.0, |c| safe(c.ammo)), cond.map_or(1.0, |c| safe(c.fuel)));
        let mut rooms: Vec<Room> = Vec::with_capacity(d.inside.len());
        for (i, p) in d.inside.iter().enumerate().take(4000) {
            let part = c.inside(&p.part).filter(|_| p.deck < hull.decks.len());
            let cells: Vec<(i32, i32)> = match part {
                Some(k) if p.x > -100 && p.x < 100 && p.z > -100 && p.z < 100 => p.cells(k).into_iter().filter(|(x, z)| hull.has(p.deck, *x, *z)).collect(),
                _ => vec![],
            };
            for (x, z) in &cells {
                grid[((p.deck as i32 * l + x) * w + z) as usize] = i as u16;
            }
            let f = if cells.is_empty() { 0.0 } else { frac(cond.map(|c| &c.rooms), i) };
            let part = part.unwrap_or(&c.inside[0]);
            rooms.push(Room {
                part, deck: p.deck.min(hull.decks.len() - 1), cells, hp: part.hp * f, max: part.hp, load: 0.0,
                fire: 0.0, fire_ev: None, step: (f * 4.0).ceil() as i32, hurt_ev: None,
            });
        }
        // What is left is a share of the whole design, and it sits in the stores that are left.
        for (kind, share) in [(InsideKind::Ammo, ammo0), (InsideKind::Fuel, fuel0)] {
            let sum = |alive: bool| rooms.iter().filter(|r| r.part.kind == kind && (r.alive() || !alive)).fold(0.0, |a, r| a + r.part.output);
            let (all, left) = (sum(false), sum(true));
            for r in rooms.iter_mut().filter(|r| r.part.kind == kind && r.alive()) {
                r.load = r.part.output * (share * (all / left)).min(1.0);
            }
        }
        let mut mounts = Vec::with_capacity(d.outside.len());
        for (i, o) in d.outside.iter().enumerate().take(250) {
            let (m, p) = (hull.mount(&o.mount), c.outside(&o.part));
            let f = if m.is_some() && p.is_some() { frac(cond.map(|c| &c.mounts), i) } else { 0.0 };
            let p = p.unwrap_or(&c.outside[0]);
            let (face, pos) = m.map_or((Face::Top, V3::ZERO), |m| (m.face, m.pos.v()));
            // Plates have no works to break: their strength is the plate itself.
            let max = if p.kind == OutsideKind::Armour { p.plate } else { p.hp };
            mounts.push(Mt {
                part: p, face, pos, hp: max * f, max,
                yaw: match face { Face::Port => -PI / 2.0, Face::Starboard => PI / 2.0, _ => 0.0 },
                pitch: 0.0, cool: 0.0, left: 0, next: 0.0, aim: Aim::None, quiet: Quiet::No, quiet_ev: None,
            });
        }
        let stats = d.check().stats;
        let hf = if known.is_some() { cond.map_or(1.0, |c| if c.hull.is_finite() { c.hull.clamp(0.0, 1.0) } else { 1.0 }) } else { 0.0 };
        let half = v3(l as f32 / 2.0, n as f32 * c.deck_height / 2.0, w as f32 / 2.0);
        let mut s = Ship {
            side, slot, set, hull, grid, rooms, mounts, half, radius: half.x + 1.5,
            body_at: (hull.body.low.v() + hull.body.high.v()) * (0.5 * c.battle.drawn), body: (hull.body.high.v() - hull.body.low.v()) * (0.5 * c.battle.drawn),
            pos: V3::ZERO, vel: V3::ZERO, yaw: 0.0, pitch: 0.0, yaw_rate: 0.0, throttle: 0.0, axes: Attitude::default().axes(),
            jink: V3::ZERO, jink_to: V3::ZERO, jink_at: 0.0,
            state: if hf > 0.0 { ShipState::Fighting } else { ShipState::Wreck },
            hp: hull.strength * hf, hp_max: hull.strength, shield: [0.0; 4], shield_max: [0.0; 4], down_until: [0.0; 4], fails: [0; 4], down_ev: [None; 4],
            plate_ev: [None; 4], core: 0.0, holes: vec![], dirty: true, comp: None, made: 0.0, draws: [0.0; 6], thrust: 0.0, mass: 1.0, sight: 1.0,
            sensor_aim: 0.0, fed: vec![], ammo: 0.0, reach: 0.0, reach_max: 0.0, armed: false, ammo_full: stats.ammo_total, fuel: 0.0,
            fuel_full: stats.fuel, battery: 0.0, battery_max: 0.0, on: [true; 6], off_until: 0.0, power: 1.0, power_ev: None, short_ev: [None; 6],
            ammo_ev: None, reboot_at: 0.0, brain_ev: None, aim_before: 0.0, order: d.orders.far, band: 0, band_at: -9.0, target: Aim::None,
            target_at: 0.0, think_at: 0.0, sense: 1.0, sense_at: 0.0, want: v3(1.0, 0.0, 0.0), speed: 0.6, want_y: 0.0, seen: false, wait: 0.0,
            flee_at: 0.0, pestered: 0.0, rattled: 0.0, hunters: 0, bombs: cond.map_or(stats.bombs, |c| c.bombs.clamp(0, stats.bombs)), bomb_cool: 0.0, launch_at: 0.0,
            bump_at: 0.0, cook: vec![], blasts: 0, tally: Tally::default(),
        };
        s.comp = d.best_computer(|i| s.rooms.get(i).is_some_and(|r| r.alive()));
        s.refresh();
        s.shield = s.shield_max;
        s.battery = s.battery_max;
        if s.comp.is_none() && s.state == ShipState::Fighting {
            s.state = ShipState::Drifting;
        }
        s
    }
    /// Work out again what the living parts add up to.
    pub fn refresh(&mut self) {
        self.dirty = false;
        let n = &catalog().battle;
        let c = self.comp;
        (self.made, self.thrust, self.core, self.battery_max, self.fuel) = (0.0, 0.0, 0.0, 0.0, 0.0);
        self.draws = [0.0; 6];
        self.mass = self.hull.mass;
        for (i, r) in self.rooms.iter().enumerate() {
            let p = r.part;
            self.mass += match p.kind {
                InsideKind::Ammo | InsideKind::Fuel if p.output > 0.0 => p.mass * (0.35 + 0.65 * r.load / p.output),
                _ => p.mass,
            };
            if !r.alive() {
                continue;
            }
            let e = r.eff();
            match p.kind {
                InsideKind::Generator => self.made += p.output * e,
                InsideKind::Battery => self.battery_max += p.output * e,
                InsideKind::Engine => self.thrust += p.output * e,
                InsideKind::ShieldCore => self.core += p.output * e,
                InsideKind::Fuel => self.fuel += r.load,
                _ => {}
            }
            if let Some(g) = Self::group_of(p.kind) {
                if g != 0 || Some(i) == c {
                    self.draws[g] += p.draw;
                }
            }
        }
        let mut cover = [0.0f32; 4];
        (self.sight, self.sensor_aim, self.reach_max) = (1.0, 0.0, 0.0);
        let (mut num, mut den) = (0.0, 0.0);
        for m in &self.mounts {
            let p = m.part;
            self.mass += p.mass;
            if !m.alive() {
                continue;
            }
            let g = match p.kind {
                OutsideKind::Emitter => 1,
                OutsideKind::Booster => 3,
                OutsideKind::Sensor => 5,
                _ => 2,
            };
            self.draws[g] += p.draw;
            self.thrust += p.thrust;
            self.sight += p.sight;
            self.sensor_aim += p.aim;
            if p.kind == OutsideKind::Emitter {
                cover[if m.face == Face::Port { 2 } else { 3 }] += p.cover;
                cover[0] += p.cover * 0.5;
                cover[1] += p.cover * 0.5;
            }
            if m.hurts_ships() {
                let w = p.damage * p.barrels.max(p.tubes).max(1) as f32 / p.reload;
                num += w * p.range;
                den += w;
                self.reach_max = self.reach_max.max(p.range);
            }
        }
        self.reach = if den > 0.0 { num / den } else { 90.0 };
        self.battery = self.battery.min(self.battery_max);
        for a in 0..4 {
            self.shield_max[a] = self.core * cover[a].min(1.0) * n.shield;
            self.shield[a] = self.shield[a].min(self.shield_max[a]);
        }
        self.fed = self.set.design.fed_ammo(|i| self.rooms.get(i).is_some_and(|r| r.alive()));
        self.ammo = self.fed.iter().fold(0.0, |a, i| a + self.rooms[*i].load);
        self.set_armed();
    }
    pub fn set_armed(&mut self) {
        self.armed = self.bombs > 0 && self.rooms.iter().any(|r| r.part.kind == InsideKind::BombBay && r.alive())
            || self.mounts.iter().any(|m| m.hurts_ships() && (m.part.ammo <= 0.0 || self.ammo >= m.part.ammo));
    }
    /// Takes shots out of the fed stores, fullest first, so they run down together.
    pub fn take_ammo(&mut self, n: f32) -> bool {
        let n = if self.has(Trait::Thrifty) { n * 0.85 } else { n };
        if self.ammo + 1e-4 < n {
            return false;
        }
        let mut left = n;
        for _ in 0..self.fed.len() {
            let mut best = 0;
            for (k, i) in self.fed.iter().enumerate() {
                if self.rooms[*i].load > self.rooms[self.fed[best]].load {
                    best = k;
                }
            }
            let r = &mut self.rooms[self.fed[best]];
            let q = left.min(r.load);
            r.load -= q;
            left -= q;
            if left <= 0.0 {
                break;
            }
        }
        self.ammo = self.fed.iter().fold(0.0, |a, i| a + self.rooms[*i].load);
        true
    }
}

impl<'a> World<'a> {
    pub fn event(&mut self, ship: usize, by: u8, what: What, cause: Option<u32>) -> u32 {
        let id = self.events.len() as u32;
        debug_assert!(cause.map_or(true, |c| c < id));
        self.events.push(Event { id, tick: self.tick, ship: ship as u8, by, what, cause });
        id
    }
    pub fn gauss(&mut self) -> f32 {
        (self.rng.unit() + self.rng.unit() + self.rng.unit() + self.rng.unit() - 2.0) * 1.73
    }
    pub fn aim_pos(&self, a: Aim) -> Option<(V3, V3)> {
        match a {
            Aim::Ship(i) => Some((self.ships[i].pos, self.ships[i].vel)),
            Aim::Craft(i) => Some((self.craft[i].pos, self.craft[i].vel)),
            Aim::Base => self.base.as_ref().map(|b| (b.pos, V3::ZERO)),
            Aim::None => None,
        }
    }
    pub fn aim_ok(&self, a: Aim) -> bool {
        match a {
            Aim::Ship(i) => self.ships[i].here(),
            Aim::Craft(i) => self.craft[i].alive && self.craft[i].out,
            Aim::Base => self.base.as_ref().is_some_and(|b| b.standing()),
            Aim::None => false,
        }
    }

    // ---- power, fuel, computers, fires, repair -------------------------------------------------
    pub fn upkeep(&mut self, i: usize) {
        if self.ships[i].dirty {
            self.ships[i].refresh();
        }
        if !self.ships[i].here() {
            return;
        }
        self.ships[i].rattled *= 0.985;
        self.cook_off(i);
        if !self.ships[i].here() {
            return;
        }
        self.power(i);
        self.burn_fuel(i);
        self.computer(i);
        self.shields(i);
        self.fires(i);
        self.repair(i);
        if (self.tick as usize + i) % 5 == 0 {
            self.quiet_weapons(i);
        }
    }
    fn power(&mut self, i: usize) {
        let t = self.t;
        let s = &mut self.ships[i];
        // Guns at rest sip power; guns with something to shoot at take all of it.
        let idle = if s.target == Aim::None { 0.3 } else { 1.0 };
        let need = |s: &Ship, g: usize| s.draws[g] * if g == 2 { idle } else { 1.0 };
        let order = &s.set.design.power_order;
        let all: f32 = (0..6).map(|g| need(s, g)).sum();
        let want: f32 = (0..6).filter(|g| s.on[*g]).map(|g| need(s, g)).sum();
        let (mut shut, mut back) = (None, None);
        if want <= s.made + 1e-3 {
            s.battery = (s.battery + (s.made - want) * DT).min(s.battery_max);
            if t >= s.off_until {
                // First on the list comes back first.
                if let Some(g) = order.iter().map(|g| *g as usize).find(|g| !s.on[*g]) {
                    let gap = want + need(s, g) - s.made;
                    if gap <= 0.0 || s.battery > gap * 8.0 && s.battery > 0.4 * s.battery_max {
                        back = Some(g);
                    }
                }
            }
            s.power = if all > 0.0 { (want / all).min(1.0) } else { 1.0 };
        } else if s.battery > 0.0 {
            s.battery = (s.battery - (want - s.made) * DT).max(0.0);
            s.power = want / all;
        } else {
            shut = order.iter().rev().map(|g| *g as usize).find(|g| s.on[*g] && s.draws[*g] > 0.0);
            s.power = (s.made / all).min(1.0);
        }
        if let Some(g) = shut {
            let s = &mut self.ships[i];
            let cause = s.power_ev;
            s.on[g] = false;
            s.off_until = t + 4.0;
            let e = self.event(i, NOBODY, What::PowerShort { off: GROUPS[g].into() }, cause);
            self.ships[i].short_ev[g] = Some(e);
            if g == 0 {
                self.ships[i].brain_ev = Some(e);
            }
        }
        if let Some(g) = back {
            let s = &mut self.ships[i];
            s.on[g] = true;
            s.off_until = t + 1.0;
            let cause = s.short_ev[g];
            self.event(i, NOBODY, What::PowerBack { on: GROUPS[g].into() }, cause);
        }
    }
    fn burn_fuel(&mut self, i: usize) {
        let n = self.n;
        let giant = self.setup.env == Env::Giant;
        let s = &mut self.ships[i];
        let mut rate = 0.0;
        for r in &s.rooms {
            if r.part.kind == InsideKind::Engine && r.alive() {
                rate += r.part.output * n.engine_burn * r.part.burn;
            }
        }
        for m in &s.mounts {
            if m.alive() {
                rate += m.part.burn * n.booster_burn;
            }
        }
        // Close to the planet the engines also have to hold the ship up.
        let low = if giant { 1.0 + (-s.pos.y / 40.0).clamp(0.0, 1.5) } else { 1.0 };
        let mut use_ = rate * (0.15 + 0.85 * s.throttle) * low * DT;
        for r in &mut s.rooms {
            if use_ > 0.0 && r.part.kind == InsideKind::Fuel && r.alive() {
                let q = use_.min(r.load);
                r.load -= q;
                use_ -= q;
                s.fuel -= q;
            }
        }
        s.fuel = s.fuel.max(0.0);
        if self.tick % 40 == 7 {
            s.dirty = true; // Mass falls as stores empty.
        }
    }
    fn computer(&mut self, i: usize) {
        let t = self.t;
        let s = &mut self.ships[i];
        if s.state == ShipState::Rebooting && t >= s.reboot_at {
            let c = s.set.design.best_computer(|k| s.rooms.get(k).is_some_and(|r| r.alive()));
            s.comp = c;
            s.dirty = true;
            let cause = s.brain_ev;
            match c {
                Some(c) => {
                    s.state = if s.flee_at > 0.0 { ShipState::Withdrawing } else { ShipState::Fighting };
                    s.tally.used_backup = true;
                    // Like with like: what the two are good for in calm, whole and undisturbed.
                    let (from, to) = (s.aim_before.min(100.0), (s.rooms[c].part.aim + if s.on[5] { s.sensor_aim } else { 0.0 }).min(100.0));
                    s.think_at = t;
                    self.event(i, NOBODY, What::BackupOn { room: c as u16, aim_from: from, aim_to: to }, cause);
                }
                None => self.drift(i, cause),
            }
        }
        // No generator and an empty battery is as good as no computer.
        let s = &self.ships[i];
        if s.able() && s.made <= 0.0 && s.battery <= 0.0 && !s.on[0] {
            let cause = s.short_ev[0].or(s.power_ev);
            self.drift(i, cause);
        }
    }
    pub fn drift(&mut self, i: usize, cause: Option<u32>) {
        self.ships[i].state = ShipState::Drifting;
        let e = self.event(i, NOBODY, What::Drifting, cause);
        self.ships[i].brain_ev = Some(e);
        self.quiet_weapons(i);
    }
    fn shields(&mut self, i: usize) {
        let (t, n) = (self.t, self.n);
        let s = &mut self.ships[i];
        if !s.on[1] || s.core <= 0.0 || s.state == ShipState::Drifting {
            for a in 0..4 {
                s.shield[a] = (s.shield[a] - s.shield_max[a] * 0.25 * DT).max(0.0);
            }
            return;
        }
        let mut give = s.core * n.shield * n.shield_regen * DT;
        // A clever computer feeds the side being shot at; a small one spreads it evenly.
        let clever = s.flying(false) >= 45.0;
        let mut up = None;
        for a in 0..4 {
            if s.shield_max[a] > 0.0 && s.shield[a] <= 0.0 && t >= s.down_until[a] && t < n.shield_tires {
                s.shield[a] = s.shield_max[a] * 0.4 * pow(0.6, s.fails[a] as f32 - 1.0).min(1.0);
                up = Some(a);
            }
        }
        for pass in 0..2 {
            let open: Vec<usize> = (0..4).filter(|a| s.shield[*a] > 0.0 && s.shield[*a] < s.shield_max[*a] * pow(0.8, s.fails[*a] as f32)).collect();
            if open.is_empty() || give <= 0.0 {
                break;
            }
            if clever && pass == 0 {
                let low = open.iter().copied().fold(open[0], |b, a| if s.shield[a] / s.shield_max[a] < s.shield[b] / s.shield_max[b] { a } else { b });
                let q = (give * 0.6).min(s.shield_max[low] - s.shield[low]);
                s.shield[low] += q;
                give -= q;
            } else {
                let each = give / open.len() as f32;
                for a in open {
                    s.shield[a] = (s.shield[a] + each).min(s.shield_max[a] * pow(0.8, s.fails[a] as f32).max(0.0)).max(s.shield[a]);
                }
                break;
            }
        }
        if let Some(a) = up {
            let cause = s.down_ev[a].take();
            self.event(i, NOBODY, What::ShieldArcUp { arc: a as u8 }, cause);
        }
    }
    fn fires(&mut self, i: usize) {
        if self.ships[i].rooms.iter().all(|r| r.fire <= 0.0) {
            return;
        }
        let dust = if self.setup.env == Env::Dust { 0.55 } else { 1.0 };
        for r in 0..self.ships[i].rooms.len() {
            if self.ships[i].rooms[r].fire <= 0.0 {
                continue;
            }
            let room = &mut self.ships[i].rooms[r];
            room.fire -= DT * dust;
            let fuel = room.part.kind == InsideKind::Fuel && !room.part.inert && room.load > 1.0;
            if fuel {
                room.load = (room.load - 0.8 * DT).max(0.0);
            }
            let (ev, out, dead) = (room.fire_ev, room.fire <= 0.0, !room.alive());
            let burn = self.n.fire_damage * (if fuel { 2.2 } else { 1.0 }) * DT;
            if out {
                self.event(i, NOBODY, What::FireOut { room: r as u16 }, ev);
                continue;
            }
            if !dead {
                self.hurt_room(i, r, burn, ev, NOBODY, true);
            }
            self.hurt_hull(i, burn * 0.5, ev, NOBODY, "burned out");
            if !self.ships[i].here() {
                return;
            }
            // Every so often it reaches for a neighbour.
            if (self.tick as usize + r) % 20 == 0 && self.rng.chance(if fuel { 0.10 } else { 0.035 }) {
                let near = self.neighbours(i, r);
                if !near.is_empty() {
                    let k = near[self.rng.below(near.len())];
                    self.ignite(i, k, ev);
                }
            }
        }
    }
    pub fn ignite(&mut self, i: usize, r: usize, cause: Option<u32>) {
        let time = self.n.fire_time * self.rng.range(0.7, 1.3);
        let room = &mut self.ships[i].rooms[r];
        if room.fire > 0.0 || room.part.inert || !room.alive() {
            return;
        }
        room.fire = if room.part.kind == InsideKind::Fuel { time * 1.6 } else { time };
        let e = self.event(i, NOBODY, What::FireStarted { room: r as u16 }, cause);
        self.ships[i].rooms[r].fire_ev = Some(e);
    }
    /// Rooms with a square touching this one, on its deck or straight above or below.
    pub fn neighbours(&self, i: usize, r: usize) -> Vec<usize> {
        let s = &self.ships[i];
        let room = &s.rooms[r];
        let d = room.deck as i32;
        let mut out: Vec<usize> = vec![];
        for (x, z) in &room.cells {
            for (dd, dx, dz) in [(0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1), (1, 0, 0), (-1, 0, 0)] {
                let k = s.cell(d + dd, x + dx, z + dz);
                if k < EMPTY && k as usize != r && !out.contains(&(k as usize)) {
                    out.push(k as usize);
                }
            }
        }
        out.sort_unstable();
        out
    }
    fn repair(&mut self, i: usize) {
        let s = &self.ships[i];
        if !s.on[4] || s.state == ShipState::Drifting {
            return;
        }
        let mut rate: f32 = s.rooms.iter().filter(|r| r.part.kind == InsideKind::Repair).map(|r| r.part.output * r.eff()).sum();
        if rate <= 0.0 {
            return;
        }
        rate *= self.n.repair * if s.has(Trait::Tinkerer) { 1.15 } else { 1.0 };
        // The good spares go first.
        if self.t > self.n.shield_tires {
            rate *= self.n.repair_tired;
        }
        let give = rate * DT;
        // Fires first, then the room that matters most, then the outside.
        if let Some(r) = s.rooms.iter().position(|r| r.fire > 0.0 && r.alive()) {
            let room = &mut self.ships[i].rooms[r];
            room.fire -= give * 1.5;
            if room.fire <= 0.0 {
                let ev = room.fire_ev;
                self.event(i, NOBODY, What::FireOut { room: r as u16 }, ev);
            }
            return;
        }
        let worth = |k: InsideKind| match k {
            InsideKind::Computer => 5.0,
            InsideKind::Generator | InsideKind::Ammo => 3.0,
            InsideKind::Engine | InsideKind::ShieldCore => 2.0,
            _ => 1.0,
        };
        let mut best: Option<(f32, usize)> = None;
        for (r, room) in s.rooms.iter().enumerate() {
            if room.alive() && room.hp < room.max * 0.98 {
                let v = worth(room.part.kind) * (1.3 - room.hp / room.max);
                if best.map_or(true, |b| v > b.0) {
                    best = Some((v, r));
                }
            }
        }
        let s = &mut self.ships[i];
        if let Some((_, r)) = best {
            let room = &mut s.rooms[r];
            room.hp = (room.hp + give).min(room.max);
            if self.tick % 20 == 0 {
                s.dirty = true;
            }
            let room = &mut s.rooms[r];
            let now = (room.hp / room.max * 4.0).ceil() as i32;
            if room.hp >= room.max * 0.98 {
                room.hp = room.max;
                if room.step < 4 {
                    room.step = 4;
                    let ev = room.hurt_ev;
                    s.tally.mended += 1;
                    s.dirty = true;
                    self.event(i, NOBODY, What::RoomRepaired { room: r as u16 }, ev);
                }
            } else if now > room.step + 1 {
                room.step = now - 1;
            }
        } else if let Some(m) = s.mounts.iter_mut().find(|m| m.alive() && m.part.kind != OutsideKind::Armour && m.hp < m.max) {
            m.hp = (m.hp + give).min(m.max);
        }
    }
    /// Says when a weapon stops and when it starts again, and why.
    pub fn quiet_weapons(&mut self, i: usize) {
        for m in 0..self.ships[i].mounts.len() {
            let s = &self.ships[i];
            let mt = &s.mounts[m];
            if !mt.part.kind.is_weapon() || mt.quiet == Quiet::Lost {
                continue;
            }
            let now = if !mt.alive() {
                Quiet::Lost
            } else if s.state == ShipState::Drifting {
                Quiet::Computer
            } else if !s.on[2] {
                Quiet::Power
            } else if mt.part.ammo > 0.0 && s.ammo < mt.part.ammo {
                Quiet::Ammo
            } else {
                Quiet::No
            };
            if now == mt.quiet {
                continue;
            }
            let (why, cause) = match now {
                Quiet::Lost => ("lost", None),
                Quiet::Computer => ("computer", s.brain_ev),
                Quiet::Power => ("power", s.short_ev[2]),
                Quiet::Ammo => ("ammo", s.ammo_ev),
                Quiet::No => ("", mt.quiet_ev),
            };
            let e = match now {
                Quiet::No => Some(self.event(i, NOBODY, What::WeaponBack { mount: m as u16 }, cause)),
                Quiet::Lost => None, // `MountLost` already said so.
                _ => Some(self.event(i, NOBODY, What::WeaponSilent { mount: m as u16, why: why.into() }, cause)),
            };
            let mt = &mut self.ships[i].mounts[m];
            mt.quiet = now;
            mt.quiet_ev = e;
        }
    }
}
