//! Ships drawn by the rules engine: auto-fill for the designer and full designs for the enemy.
//!
//! Everything here is a pure function of its arguments. Same design, style and seed: same ship.
mod counter;
mod fit;
mod mend;
pub mod names;
mod plan;
mod stock;
mod suggest;
pub use counter::{counter, counter_tried, foreman, study, Drafted, Study};
pub use mend::{mend, Mend};
pub use plan::{habit, Habit};
pub use stock::{stock_designs, stock_json, StockDesign};
pub use suggest::{suggest, Suggestion};

use crate::battle::Faction;
use crate::catalog::{catalog, HullClass};
use crate::design::{Design, Orders, DEFAULT_POWER};
use crate::rng::Rng;
use fit::Fitter;
use plan::Plan;
use serde::{Deserialize, Serialize};

#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum Style {
    /// A bit of everything, no obvious hole.
    Balanced,
    /// Long guns, held at arm's length.
    Gunline,
    /// Beams and the power to feed them.
    Lancer,
    /// Racks and stores; fires first, runs dry.
    Missileer,
    /// Fast, plated, and close.
    Brawler,
    /// Shields and plate. Hard to kill, slow to kill.
    Bulwark,
    /// Speed first; circles and picks off the weak.
    Skirmisher,
    Carrier,
    Bomber,
    Hauler,
}
impl Style {
    pub const ALL: [Style; 10] =
        [Style::Balanced, Style::Gunline, Style::Lancer, Style::Missileer, Style::Brawler, Style::Bulwark, Style::Skirmisher, Style::Carrier, Style::Bomber, Style::Hauler];
    /// The styles any fighting hull can take.
    pub const FIGHTING: [Style; 7] = [Style::Balanced, Style::Gunline, Style::Lancer, Style::Missileer, Style::Brawler, Style::Bulwark, Style::Skirmisher];
    /// What this hull was built for.
    pub fn natural(class: HullClass) -> Style {
        match class {
            HullClass::Carrier => Style::Carrier,
            HullClass::Bomber => Style::Bomber,
            HullClass::Hauler => Style::Hauler,
            _ => Style::Balanced,
        }
    }
    /// The styles that make sense for a kind of hull. The rest can be drawn, but no one would thank you for them: a carrier that
    /// charges leaves its fighters behind, a hauler has no mounts to speak of.
    pub fn suits(class: HullClass) -> &'static [Style] {
        use Style::*;
        match class {
            HullClass::Carrier => &[Carrier, Balanced, Gunline, Missileer, Bulwark],
            HullClass::Bomber => &[Bomber, Balanced, Gunline, Missileer, Brawler, Bulwark],
            HullClass::Hauler => &[Hauler],
            _ => &Style::FIGHTING,
        }
    }
    pub fn name(self) -> &'static str {
        match self {
            Style::Balanced => "Balanced",
            Style::Gunline => "Gun line",
            Style::Lancer => "Lancer",
            Style::Missileer => "Missile ship",
            Style::Brawler => "Brawler",
            Style::Bulwark => "Bulwark",
            Style::Skirmisher => "Skirmisher",
            Style::Carrier => "Carrier",
            Style::Bomber => "Bomber",
            Style::Hauler => "Hauler",
        }
    }
    /// One line for the auto-fill menu.
    pub fn blurb(self) -> &'static str {
        match self {
            Style::Balanced => "Guns, shields and a few missiles. No obvious hole.",
            Style::Gunline => "Big guns and the ammo to keep them talking.",
            Style::Lancer => "Beams that cut deep, and the power to feed them.",
            Style::Missileer => "Hits hard from far off. Runs dry sooner.",
            Style::Brawler => "Fast and plated. Gets close and stays there.",
            Style::Bulwark => "Shields and plate. Takes a beating for others.",
            Style::Skirmisher => "Quick. Circles, and picks on the weak.",
            Style::Carrier => "Fighters do the work. Keep it out of reach.",
            Style::Bomber => "Bombs for bases and slow ships.",
            Style::Hauler => "Room for salvage and the legs to get it home.",
        }
    }
    fn salt(self) -> u64 {
        Style::ALL.iter().position(|s| *s == self).unwrap_or(0) as u64 + 1
    }
}

/// Keeps everything already placed, in the same order, and fills the rest sensibly with parts every yard has.
pub fn autofill(design: &Design, style: Style) -> Design {
    autofill_with(design, style, &[])
}
/// As `autofill`, but may also use parts the player has unlocked.
pub fn autofill_with(design: &Design, style: Style, unlocked: &[String]) -> Design {
    let Some(hull) = design.hull() else { return design.clone() };
    if design.inside.iter().any(|p| p.deck >= hull.decks.len() || !(0..hull.length).contains(&p.x) || !(0..hull.width).contains(&p.z)) {
        // Parts floating outside the hull: nothing sensible can be built around them.
        return design.clone();
    }
    let plan = Plan::new(hull, style);
    // A fixed stream: pressing the button twice on the same drawing gives the same ship.
    let mut f = Fitter::new(design.clone(), hull, unlocked, Rng::new(style.salt()));
    f.calm = true;
    f.fill(&plan);
    let mut d = f.d;
    tidy(&mut d, &plan, style);
    d
}
/// Orders and shutdown list the player has not touched follow the style.
fn tidy(d: &mut Design, plan: &Plan, style: Style) {
    if d.orders == Orders::default() {
        d.orders = plan::orders(style, 0, d);
    }
    let mut p = d.power_order.clone();
    p.sort();
    p.dedup();
    if d.power_order == DEFAULT_POWER || p.len() != 6 || d.power_order.len() != 6 {
        d.power_order = plan.power.to_vec();
    }
}

/// A complete ship with a Halyard name. Always buildable, different for each seed. An unknown hull gives a Lark.
pub fn draft(hull: &str, style: Style, unlocked: &[String], seed: u64) -> Design {
    draft_for(Faction::Halyard, hull, style, unlocked, seed)
}
pub fn draft_for(faction: Faction, hull: &str, style: Style, unlocked: &[String], seed: u64) -> Design {
    let hull = catalog().hull(hull).or_else(|| catalog().hull("destroyer_lark")).unwrap_or(&catalog().hulls[0]);
    let mut rng = Rng::new(seed).fork(style.salt());
    let mut plan = Plan::new(hull, style);
    plan.vary(&mut rng);
    let mut d = build(hull, &plan, unlocked, rng.fork(2));
    d.name = names::ship_name(faction, seed ^ style.salt() << 32);
    d.orders = plan::orders(style, rng.below(3), &d);
    d
}
/// For the balance tool: a draft by another habit than the one in `data/yard.json`.
pub fn draft_habit(h: &Habit, seed: u64) -> Option<Design> {
    let hull = catalog().hull(&h.hull)?;
    let mut rng = Rng::new(seed).fork(h.style.salt());
    let mut plan = Plan::usual(hull, h.style);
    plan.suit(h);
    plan.vary(&mut rng);
    let mut d = build(hull, &plan, &[], rng.fork(2));
    d.name = hull.name.clone();
    d.orders = plan::usual_orders(h.style, rng.below(3), &d);
    plan::steer(&mut d.orders, h);
    Some(d)
}
fn build(hull: &'static crate::catalog::Hull, plan: &Plan, unlocked: &[String], rng: Rng) -> Design {
    let mut d = Design::new("", &hull.id);
    d.power_order = plan.power.to_vec();
    let mut f = Fitter::new(d, hull, unlocked, rng);
    f.fill(plan);
    f.d
}

#[cfg(test)]
mod tests;
#[cfg(test)]
mod yard;
#[cfg(test)]
mod trials;
