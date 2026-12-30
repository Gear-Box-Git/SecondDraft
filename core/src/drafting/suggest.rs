//! One next step at a time, with the reason.
use super::fit::Fitter;
use crate::catalog::*;
use crate::design::*;
use crate::rng::Rng;
use serde::{Deserialize, Serialize};

/// Exactly one of `inside` and `outside` is set: the part and where it would go.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Suggestion {
    pub inside: Option<Placed>,
    pub outside: Option<Mounted>,
    /// One plain line: why this, why now.
    pub why: String,
}
impl Suggestion {
    /// The design with this step taken.
    pub fn apply(&self, d: &Design) -> Design {
        let mut d = d.clone();
        d.inside.extend(self.inside.clone());
        d.outside.extend(self.outside.clone());
        d
    }
}

struct Look<'a> {
    d: &'a Design,
    f: Fitter,
    s: Stats,
}
impl Look<'_> {
    fn room(&mut self, kind: InsideKind, want: f32, why: &str) -> Option<Suggestion> {
        let part = self.choice(kind, want)?;
        if part.0.draw > 0.0 && kind != InsideKind::Engine {
            if let Some(s) = self.power_first(part.0.draw) {
                return Some(s);
            }
        }
        Some(Suggestion { inside: Some(part.1), outside: None, why: why.into() })
    }
    fn choice(&mut self, kind: InsideKind, want: f32) -> Option<(&'static InsidePart, Placed)> {
        let all = self.f.choices(kind);
        let sized = all.iter().filter(|p| p.output <= want * 1.4);
        for p in sized.chain(all.last()) {
            if let Some(at) = self.f.find(p) {
                return Some((p, at));
            }
        }
        None
    }
    /// A generator, when the next part would otherwise leave the ship short.
    fn power_first(&mut self, draw: f32) -> Option<Suggestion> {
        let short = self.s.power_used + draw - self.s.power_made;
        if short <= 0.0 || self.s.power_made <= 0.0 {
            return None;
        }
        let (_, at) = self.choice(InsideKind::Generator, short.max(20.0))?;
        Some(Suggestion { inside: Some(at), outside: None, why: "More power first, so the next part has something to run on.".into() })
    }
    /// The largest free mount that takes this job.
    fn bolt(&mut self, role: OutsideKind, why: &str) -> Option<Suggestion> {
        let side = matches!(role, OutsideKind::Missile | OutsideKind::Booster | OutsideKind::Emitter);
        let mut free = self.f.free_mounts(side);
        free.sort_by_key(|m| std::cmp::Reverse(m.size));
        // Prefer the side whose twin already does this job.
        let twin = |f: &Fitter, m: &Mount| f.mate(m).and_then(|o| self.d.outside.iter().find(|x| x.mount == o.id)).and_then(|x| catalog().outside(&x.part)).is_some_and(|p| p.kind == role);
        if let Some(i) = free.iter().position(|m| twin(&self.f, m)) {
            free.swap(0, i);
        } else if role == OutsideKind::Emitter {
            free.sort_by_key(|m| m.size != Size::M);
        }
        for m in free {
            if let Some(p) = self.f.part_for(role, m, None) {
                if let Some(s) = self.power_first(p.draw) {
                    return Some(s);
                }
                return Some(Suggestion { inside: None, outside: Some(Mounted { mount: m.id.clone(), part: p.id.clone() }), why: why.into() });
            }
        }
        None
    }
}

/// The next most useful part, or `None` when the ship wants for nothing that fits.
/// Taking each suggestion in turn always ends, and never adds an error.
pub fn suggest(design: &Design) -> Option<Suggestion> {
    use InsideKind as I;
    use OutsideKind as O;
    let hull = design.hull()?;
    if design.inside.iter().any(|p| p.deck >= hull.decks.len() || !(0..hull.length).contains(&p.x) || !(0..hull.width).contains(&p.z)) {
        return None;
    }
    let mut f = Fitter::new(design.clone(), hull, &[], Rng::new(1));
    f.calm = true;
    let check = design.check();
    let s = check.stats.clone();
    let mut l = Look { d: design, f, s: s.clone() };
    let small = matches!(hull.class, HullClass::Corvette | HullClass::Bomber | HullClass::Hauler);
    let (mut weapons, mut hungry) = (0, false);
    for p in design.outside.iter().filter_map(|o| catalog().outside(&o.part)) {
        weapons += p.kind.is_weapon() as i32;
        hungry |= p.ammo > 0.0;
    }
    let sides = &s.shield_cover[2..4];
    let squares = hull.squares as f32;

    // First the things without which nothing works.
    if s.computers == 0 {
        let sizes: &[&str] = if small { &["computer_m", "computer_s"] } else { &["computer_l", "computer_m", "computer_s"] };
        for id in sizes {
            if let Some(at) = catalog().inside(id).and_then(|p| l.f.find(p)) {
                return Some(Suggestion { inside: Some(at), outside: None, why: "Something has to fly the ship. Deep inside is safest.".into() });
            }
        }
    }
    if s.power_made <= 0.0 {
        if let Some(x) = l.room(I::Generator, (s.power_used * 1.3).max(20.0), "Nothing runs without power.") {
            return Some(x);
        }
    }
    if s.thrust <= 0.0 {
        if let Some(x) = l.room(I::Engine, squares * 0.45, "It cannot move yet. Engines do best at the stern.").or_else(|| l.bolt(O::Booster, "It cannot move yet, and there is no room for an engine inside.")) {
            return Some(x);
        }
    }
    if s.fuel <= 0.0 {
        if let Some(x) = l.room(I::Fuel, squares * 0.35, "Engines need fuel, and so does the trip home.") {
            return Some(x);
        }
    }
    if let Some(p) = l.f.link() {
        return Some(Suggestion { inside: Some(p), outside: None, why: "This joins the cut-off ammo store to the lift, so the guns can use it.".into() });
    }
    if s.power_used > s.power_made && s.power_lasts < 120.0 {
        if let Some(x) = l.room(I::Generator, s.power_used - s.power_made, "It uses more power than it makes.") {
            return Some(x);
        }
    }
    // Then what it is for.
    let job = match hull.class {
        HullClass::Carrier if s.fighters < 8 => Some((I::Hangar, 8.0, "A carrier without fighters is just a large target.")),
        HullClass::Bomber if s.bombs < 6 => Some((I::BombBay, 6.0, "Bombs are what this hull is for.")),
        HullClass::Hauler if s.cargo < 100.0 => Some((I::Cargo, 100.0, "Room to bring salvage home.")),
        _ => None,
    };
    if let Some((k, want, why)) = job {
        if let Some(x) = l.room(k, want, why) {
            return Some(x);
        }
    }
    if weapons == 0 {
        if let Some(x) = l.bolt(O::Gun, "It has no guns yet. The biggest free mount takes the biggest one.") {
            return Some(x);
        }
    }
    if hungry && s.ammo_lasts < 60.0 {
        let need = 80.0 * s.ammo_fed.max(1.0) / s.ammo_lasts.max(0.01);
        let why = if s.ammo_fed <= 0.0 { "The guns have nothing to fire. Ammo goes beside the lift." } else { "The guns would run dry before the battle ends." };
        if let Some(x) = l.room(I::Ammo, if s.ammo_fed <= 0.0 { squares * 2.5 } else { need - s.ammo_fed }, why) {
            return Some(x);
        }
    }
    if s.computers == 1 {
        if let Some(at) = catalog().inside("computer_s").and_then(|p| l.f.find(p)) {
            return Some(Suggestion { inside: Some(at), outside: None, why: "A spare computer, well away from the first. One hit cannot take both.".into() });
        }
    }
    if s.shield <= 0.0 && s.shield_cover.iter().any(|c| *c > 0.0) {
        if let Some(x) = l.room(I::ShieldCore, squares * 0.6, "The emitter outside needs a shield core behind it.") {
            return Some(x);
        }
    }
    if s.shield > 0.0 && sides.iter().any(|c| *c <= 0.0) {
        let why = if sides.iter().all(|c| *c <= 0.0) { "The shield core needs an emitter to push through." } else { "One side is shielded and the other is bare." };
        if let Some(x) = l.bolt(O::Emitter, why) {
            return Some(x);
        }
    }
    if s.top_speed < 7.0 {
        if let Some(x) = l.room(I::Engine, squares * 0.4, "It is slow. More push helps it turn as well.") {
            return Some(x);
        }
    }
    // Then what makes it good.
    if s.shield <= 0.0 && l.f.free_squares() > 1 {
        if let Some(x) = l.bolt(O::Emitter, "Shields stop the first hits. Start with an emitter, then a core.") {
            return Some(x);
        }
    }
    let has = |k: O| design.outside.iter().any(|o| catalog().outside(&o.part).is_some_and(|p| p.kind == k));
    let guns_free = l.f.free_mounts(false).len();
    if guns_free > 0 {
        let (role, why) = if !has(O::Pd) && guns_free == 1 && hull.mounts.len() > 6 {
            (O::Pd, "One turret to shoot down missiles and fighters.")
        } else {
            (O::Gun, "An empty mount is a gun you did not bring.")
        };
        if let Some(x) = l.bolt(role, why) {
            return Some(x);
        }
    }
    if s.repair <= 0.0 {
        if let Some(x) = l.room(I::Repair, squares * 0.03, "Drones put out fires and patch rooms while you fight.") {
            return Some(x);
        }
    }
    if !l.f.free_mounts(true).is_empty() {
        let (role, why) = if !has(O::Missile) { (O::Missile, "Missiles make them look the other way while your guns work.") } else { (O::Booster, "A push from outside, with no squares spent.") };
        if let Some(x) = l.bolt(role, why) {
            return Some(x);
        }
    }
    if s.shield > 0.0 && s.shield < squares * 0.45 {
        if let Some(x) = l.room(I::ShieldCore, squares * 0.3, "The shield is thin for a hull this size.") {
            return Some(x);
        }
    }
    None
}
