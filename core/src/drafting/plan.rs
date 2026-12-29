//! What each style wants, before anything is placed.
use super::Style;
use crate::catalog::*;
use crate::design::{Design, Fire, Move, Order, Orders, PowerGroup, Target, When};
use crate::rng::Rng;
use serde::{Deserialize, Serialize};
use std::sync::OnceLock;

/// Jobs a mount can be given.
pub(super) type Role = OutsideKind;

/// Targets are a mix: they are scaled together until the hull is as full as `fill` says.
#[derive(Clone, Debug)]
pub(super) struct Plan {
    /// Jobs for top and bottom mounts, most wanted first.
    pub top: Vec<Role>,
    /// Jobs for pairs of side mounts, most wanted first.
    pub side: Vec<Role>,
    /// Computer sizes to try, best first.
    pub computer: Vec<Size>,
    pub speed: f32,
    /// Seconds of steady fire.
    pub ammo: f32,
    /// Shield strength per square of hull.
    pub shield: f32,
    /// Fuel per 100 mass.
    pub fuel: f32,
    /// Repair per 100 squares.
    pub repair: f32,
    /// Share of the squares given to hangars, bomb bays or cargo. Hangars are dense: an eighth of a carrier is 40 fighters.
    pub bay: f32,
    pub battery: f32,
    /// How full to pack the hull, 0..1.
    pub fill: f32,
    /// Prefer long-reaching, hard-hitting guns when they are unlocked.
    pub rails: bool,
    pub torpedoes: bool,
    /// A sensor mast on the smallest top mount of a big ship.
    pub mast: bool,
    pub power: [PowerGroup; 6],
}

/// How one hull is best drawn in one style, where the general habits below do not suit it: `data/yard.json`.
/// Found by drawing hundreds of variations and flying them against the other styles (`sdsim balance tune`).
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Habit {
    pub hull: String,
    pub style: Style,
    /// Replace the jobs for the mounts.
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub top: Vec<OutsideKind>,
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub side: Vec<OutsideKind>,
    /// Multiply the targets.
    #[serde(default = "one")]
    pub speed: f32,
    #[serde(default = "one")]
    pub shield: f32,
    #[serde(default = "one")]
    pub ammo: f32,
    #[serde(default = "one")]
    pub repair: f32,
    /// Fly this way at every range but the far one's conditions, and shoot at these first.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub movement: Option<Move>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub target: Option<Target>,
}
fn one() -> f32 {
    1.0
}
impl Habit {
    pub fn plain(hull: &str, style: Style) -> Habit {
        Habit { hull: hull.into(), style, top: vec![], side: vec![], speed: 1.0, shield: 1.0, ammo: 1.0, repair: 1.0, movement: None, target: None }
    }
}
/// The habit for this hull and style, if it has one of its own.
pub fn habit(hull: &str, style: Style) -> Option<&'static Habit> {
    static H: OnceLock<Vec<Habit>> = OnceLock::new();
    H.get_or_init(|| serde_json::from_str(include_str!("../../../data/yard.json")).expect("data/yard.json")).iter().find(|h| h.hull == hull && h.style == style)
}

impl Plan {
    pub fn new(hull: &Hull, style: Style) -> Plan {
        let mut p = Plan::usual(hull, style);
        if let Some(h) = habit(&hull.id, style) {
            p.suit(h);
        }
        p
    }
    pub fn suit(&mut self, h: &Habit) {
        if !h.top.is_empty() {
            self.top = h.top.clone();
        }
        if !h.side.is_empty() {
            self.side = h.side.clone();
        }
        self.speed *= h.speed;
        self.shield *= h.shield;
        self.ammo *= h.ammo;
        self.repair *= h.repair;
    }
    pub fn usual(hull: &Hull, style: Style) -> Plan {
        use OutsideKind::*;
        use PowerGroup as P;
        use Size::*;
        let class = hull.class;
        // Built for something else: a carrier told to brawl still brings its wings.
        let style = match style {
            Style::Carrier if class != HullClass::Carrier => Style::Bulwark,
            Style::Bomber if class != HullClass::Bomber => Style::Brawler,
            Style::Hauler if class != HullClass::Hauler => Style::Skirmisher,
            s => s,
        };
        let at_home = style == Style::natural(class);
        let computer = match class {
            HullClass::Corvette | HullClass::Hauler | HullClass::Bomber => vec![M, S],
            _ => vec![L, M, S],
        };
        let speed = match class {
            HullClass::Corvette => 21.0,
            HullClass::Bomber => 17.0,
            HullClass::Destroyer => 13.0,
            HullClass::Cruiser => 10.0,
            HullClass::Carrier => 8.0,
            HullClass::Hauler => 15.0,
        };
        let bay = match (class, at_home) {
            (HullClass::Carrier, true) => (hull.wing as f32 / (0.87 * hull.squares as f32)).min(0.13),
            (HullClass::Carrier, false) => 0.09,
            (HullClass::Bomber, true) => 0.24,
            (HullClass::Bomber, false) => 0.12,
            (HullClass::Hauler, true) => 0.45,
            (HullClass::Hauler, false) => 0.15,
            _ => 0.0,
        };
        let base = Plan {
            top: vec![Gun, Beam, Gun, Pd],
            side: vec![Emitter, Missile, Armour],
            computer,
            speed,
            ammo: 68.0,
            shield: 0.8,
            fuel: 8.0,
            repair: 2.1,
            bay,
            battery: 0.04,
            fill: 0.93,
            rails: false,
            torpedoes: false,
            mast: matches!(style, Style::Gunline | Style::Lancer | Style::Skirmisher),
            power: [P::Computer, P::Weapons, P::Shields, P::Engines, P::Repair, P::Sensors],
        };
        let mut plan = match style {
            Style::Balanced => base,
            Style::Gunline => Plan { top: vec![Gun, Gun, Gun, Gun, Pd], side: vec![Emitter, Armour, Booster], speed: speed * 0.95, ammo: 70.0, shield: 0.8, rails: true, ..base },
            Style::Lancer => Plan { top: vec![Beam, Beam, Beam, Gun], side: vec![Emitter, Booster, Armour], speed: speed * 1.1, shield: 0.85, battery: 0.1, ..base },
            Style::Missileer => Plan { top: vec![Gun, Gun, Pd, Gun], side: vec![Missile, Emitter, Missile, Missile], speed: speed * 0.9, ammo: 66.0, shield: 0.8, torpedoes: true, ..base },
            Style::Brawler => Plan { top: vec![Gun, Beam, Gun], side: vec![Booster, Emitter, Armour], speed: speed * 1.1, ammo: 66.0, shield: 0.7, power: [P::Computer, P::Weapons, P::Engines, P::Shields, P::Repair, P::Sensors], ..base },
            Style::Bulwark => Plan { top: vec![Gun, Gun, Pd, Gun], side: vec![Emitter, Armour, Armour], speed: speed * 0.75, shield: 0.95, repair: 2.2, power: [P::Computer, P::Shields, P::Weapons, P::Repair, P::Engines, P::Sensors], ..base },
            Style::Skirmisher => Plan { top: vec![Gun, Beam, Beam], side: vec![Emitter, Booster, Missile], speed: speed * 1.15, ammo: 66.0, shield: 0.88, rails: true, power: [P::Computer, P::Engines, P::Weapons, P::Shields, P::Sensors, P::Repair], ..base },
            Style::Carrier => Plan { top: vec![Gun, Pd, Gun], side: vec![Emitter, Armour, Missile], shield: 0.9, ..base },
            Style::Bomber => Plan { top: vec![Gun, Pd], side: vec![Emitter, Missile, Booster], speed: speed * 1.1, ..base },
            Style::Hauler => Plan { top: vec![Gun, Pd], side: vec![Booster, Emitter], shield: 0.3, fuel: 14.0, repair: 1.2, ammo: 60.0, fill: 0.85, ..base },
        };
        // Whatever else a carrier is told to be, other carriers' fighters will come for it.
        if class == HullClass::Carrier && !plan.top.iter().take(3).any(|r| *r == Pd) {
            plan.top.insert(2, Pd);
        }
        // Few of a carrier's mounts are on top, so its flanks have to shoot too.
        if class == HullClass::Carrier && !plan.side.contains(&Missile) {
            plan.side.insert(2, Missile);
        }
        plan
    }
    /// Two yards never read the same brief the same way.
    pub fn vary(&mut self, r: &mut Rng) {
        for x in [&mut self.speed, &mut self.ammo, &mut self.shield, &mut self.fuel, &mut self.repair, &mut self.battery] {
            *x *= r.range(0.85, 1.18);
        }
        self.bay *= r.range(0.9, 1.1);
        self.fill = (self.fill + r.range(-0.06, 0.03)).min(0.97);
        // The first job is what makes the style; the rest may trade places.
        for list in [&mut self.top, &mut self.side] {
            if list.len() > 2 && r.chance(0.4) {
                let i = 1 + r.below(list.len() - 2);
                list.swap(i, i + 1);
            }
        }
        self.rails ^= r.chance(0.25);
        self.torpedoes ^= r.chance(0.25);
    }
}

/// `variant` 0..3 changes small habits, not the plan.
/// Small computers follow only `far`, so `far` alone has to be a fair way to fight.
/// `d` decides which way is up: a ship with its heavier guns on top fights best from below its target, and the other way round.
pub(super) fn orders(style: Style, variant: usize, d: &Design) -> Orders {
    let mut o = usual_orders(style, variant, d);
    if let Some(h) = habit(&d.hull, style) {
        steer(&mut o, h);
    }
    o
}
pub(super) fn steer(o: &mut Orders, h: &Habit) {
    for b in [&mut o.far, &mut o.middle, &mut o.near] {
        b.movement = h.movement.unwrap_or(b.movement);
        b.target = h.target.unwrap_or(b.target);
    }
}
pub(super) fn usual_orders(style: Style, variant: usize, d: &Design) -> Orders {
    use Fire::*;
    use Move::*;
    use Target::*;
    let o = |movement, target, fire| Order { movement, target, fire };
    let pick = |a: [Target; 3]| a[variant % 3];
    let height = better_height(d);
    let way = |a: [Move; 3]| a[variant % 3];
    let (far, middle, near, condition) = match style {
        Style::Balanced => {
            let t = pick([Nearest, MostDangerous, Nearest]);
            let m = way([CloseIn, Flank, height]);
            (o(m, t, FireAll), o(m, t, FireAll), o(m, Nearest, FireAll), (When::HullBelowHalf, o(KeepAway, Nearest, FireAll)))
        }
        Style::Gunline => {
            let t = pick([Weakest, Nearest, MostDangerous]);
            let m = way([HoldRange, height, CloseIn]);
            (o(m, t, FireAll), o(m, t, FireAll), o(way([HoldRange, height, HoldRange]), Nearest, FireAll), (When::ShieldsDown, o(HoldRange, Weakest, FireAll)))
        }
        Style::Lancer => {
            let t = pick([Biggest, Nearest, MostDangerous]);
            (o(CloseIn, t, FireAll), o(CloseIn, t, FireAll), o(CloseIn, Nearest, FireAll), (When::ShieldsDown, o(HoldRange, Nearest, FireAll)))
        }
        Style::Missileer => {
            let t = pick([Biggest, MostDangerous, Weakest]);
            (o(HoldRange, t, FireAll), o(way([height, Flank, height]), t, FireAll), o(way([height, KeepAway, Flank]), Nearest, FireAll), (When::AmmoLow, o(KeepAway, Weakest, SaveAmmo)))
        }
        Style::Brawler => {
            let t = pick([Nearest, Weakest, Nearest]);
            (o(CloseIn, t, FireAll), o(CloseIn, t, FireAll), o(CloseIn, Nearest, FireAll), (When::Outnumbered, o(CloseIn, Weakest, FireAll)))
        }
        Style::Bulwark => {
            let t = pick([Nearest, MostDangerous, MostDangerous]);
            (o(CloseIn, t, FireAll), o(CloseIn, t, FireAll), o(way([CloseIn, height, CloseIn]), Nearest, FireAll), (When::HullBelowHalf, o(HoldRange, Nearest, FireAll)))
        }
        Style::Skirmisher => {
            let t = pick([Weakest, Weakest, Nearest]);
            // Close first: circling at long range only gives the big guns a longer look.
            (o(CloseIn, t, FireAll), o(Flank, t, FireAll), o(CloseIn, t, FireAll), (When::ShieldsDown, o(CloseIn, t, FireAll)))
        }
        Style::Carrier => {
            // A deck full of wings stays out of it. Half a carrier has guns to use.
            let shy = d.hull().map_or(true, |h| h.wing >= 32);
            let m = if shy { KeepAway } else { HoldRange };
            (o(m, pick([Biggest, MostDangerous, Weakest]), FireAll), o(m, Nearest, FireAll), o(if shy { KeepAway } else { height }, Nearest, FireAll), (When::ShieldsDown, o(KeepAway, Nearest, FireAll)))
        }
        Style::Bomber => (o(CloseIn, Biggest, FireAll), o(CloseIn, Biggest, FireAll), o(pick_move(variant), Biggest, FireAll), (When::HullBelowHalf, o(KeepAway, Nearest, FireAll))),
        Style::Hauler => (o(KeepAway, Nearest, FireAll), o(KeepAway, Nearest, FireAll), o(KeepAway, Nearest, FireAll), (When::AmmoLow, o(KeepAway, Nearest, SaveAmmo))),
    };
    Orders { far, middle, near, condition: Some(condition) }
}
fn better_height(d: &Design) -> Move {
    let (mut top, mut bottom) = (0.0, 0.0);
    for o in &d.outside {
        let (Some(m), Some(p)) = (d.hull().and_then(|h| h.mount(&o.mount)), catalog().outside(&o.part)) else { continue };
        if matches!(p.kind, OutsideKind::Gun | OutsideKind::Beam) {
            let w = p.damage * p.barrels.max(1) as f32 / p.reload;
            match m.face {
                Face::Top => top += w,
                _ => bottom += w,
            }
        }
    }
    if bottom > top { Move::GetAbove } else { Move::GetBelow }
}
fn pick_move(variant: usize) -> Move {
    [Move::GetAbove, Move::CloseIn, Move::GetAbove][variant % 3]
}
