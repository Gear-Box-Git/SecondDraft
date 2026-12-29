//! The one place the map reaches for ship drafting and battles.
pub use crate::battle::run;
pub use crate::drafting::{counter, counter_tried, draft_for, foreman, names, stock_designs, Style};
use crate::battle::Faction;
use crate::catalog::catalog;
use crate::design::Design;

/// A ready-made design by its id in `data/designs`.
pub fn stock(id: &str) -> Option<Design> {
    stock_designs().iter().find(|s| s.id == id).map(|s| s.design.clone())
}
/// `None` for the style means what the hull was built for.
pub fn draft(faction: Faction, hull: &str, style: Option<Style>, unlocked: &[String], seed: u64) -> Design {
    let style = style.or_else(|| catalog().hull(hull).map(|h| Style::natural(h.class))).unwrap_or(Style::Balanced);
    draft_for(faction, hull, style, unlocked, seed)
}
