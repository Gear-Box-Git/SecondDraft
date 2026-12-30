//! Hand-drawn ships used by tests and the balance tool. Every one passes `Design::check` as buildable.
use super::{Env, Faction, Setup, ShipSetup, Side, RULES_VERSION};
use crate::design::*;

/// Name used on the command line, and the design.
pub fn all() -> Vec<(&'static str, Design)> {
    vec![
        ("wren", wren_picket()),
        ("dart", dart_cutter()),
        ("anvil", anvil_bomber()),
        ("kestrel", kestrel_torpedo()),
        ("lark", lark_gunline()),
        ("tern", lark_missiles()),
        ("shrike", shrike_lancer()),
        ("bastion", bastion_thinker()),
        ("anselm", bastion_magazine()),
        ("halberd", halberd_broadside()),
        ("rookery", rookery_wing()),
        ("gantry", gantry_dock()),
        ("mule", mule_hauler()),
        ("drover", drover_escort()),
    ]
}
pub fn get(name: &str) -> Option<Design> {
    all().into_iter().find(|(n, _)| *n == name).map(|(_, d)| d)
}
/// A fleet from sample names; unknown names are skipped.
pub fn side(faction: Faction, names: &[&str]) -> Side {
    let base = if faction == Faction::Halyard { 1 } else { 101 };
    side_of(faction, base, names.iter().filter_map(|n| get(n)).collect())
}
pub fn side_of(faction: Faction, first_id: u32, designs: Vec<Design>) -> Side {
    let ships = designs
        .into_iter()
        .enumerate()
        .map(|(i, d)| {
            let name = if faction == Faction::Halyard { HALYARD[i % HALYARD.len()] } else { EMBER[i % EMBER.len()] };
            ShipSetup { id: first_id + i as u32, name: name.into(), design: d, condition: None, traits: vec![] }
        })
        .collect();
    Side { faction, name: if faction == Faction::Halyard { "Halyard fleet".into() } else { "Ember fleet".into() }, ships }
}
const HALYARD: [&str; 8] = ["Fair Wind", "Lantern", "Plumb Line", "Long Way Home", "Second Thought", "Clear Water", "Steady", "Marrow"];
const EMBER: [&str; 8] = ["Cinder", "Hard Bargain", "Clinker", "Red Ledger", "Soot", "Ninth Furnace", "Tallow", "Brand"];

pub fn setup(seed: u64, env: Env, a: &[&str], b: &[&str]) -> Setup {
    Setup { rules: RULES_VERSION, seed, env, sides: [side(Faction::Halyard, a), side(Faction::Ember, b)], ambush: None, base: None, withdraw: vec![] }
}

fn orders(far: Order, near: Order, condition: Option<(When, Order)>) -> Orders {
    Orders { far, middle: near, near, condition }
}
fn make(name: &str, hull: &str, inside: &[(&str, usize, i32, i32, bool)], outside: &[(&str, &str)], orders: Orders) -> Design {
    let mut d = Design::new(name, hull);
    d.inside = inside.iter().map(|p| Placed { part: p.0.into(), deck: p.1, x: p.2, z: p.3, rot: p.4 }).collect();
    d.outside = outside.iter().map(|m| Mounted { mount: m.0.into(), part: m.1.into() }).collect();
    d.orders = orders;
    d
}

#[rustfmt::skip]
pub fn wren_picket() -> Design {
    make("Picket", "corvette_wren", &[
        ("engine_m", 0, 0, 0, false),
        ("ammo_s", 0, 4, 0, false),
        ("ammo_s", 0, 3, 0, false),
        ("computer_m", 1, 2, 2, false),
        ("generator_m", 1, 0, 2, false),
        ("fuel_s", 0, 0, 2, false),
        ("fuel_s", 0, 0, 3, false),
        ("fuel_s", 1, 0, 0, false),
        ("shield_core_s", 1, 0, 1, false),
        ("shield_core_s", 1, 4, 3, false),
        ("shield_core_s", 0, 1, 2, false),
        ("battery_s", 0, 1, 3, false),
        ("battery_s", 0, 2, 3, false),
        ("engine_s", 1, 1, 0, false),
        ("engine_s", 1, 1, 1, false),
        ("computer_s", 0, 6, 1, false),
        ("generator_s", 0, 6, 2, false),
        ("generator_s", 0, 2, 2, false),
        ("generator_s", 0, 2, 1, false),
        ("ammo_s", 0, 2, 0, false),
        ("ammo_s", 0, 3, 1, false),
        ("fuel_s", 0, 3, 3, false),
        ("fuel_s", 0, 4, 3, false),
        ("shield_core_s", 0, 5, 2, false),
        ("shield_core_s", 1, 2, 0, false),
        ("ammo_s", 0, 3, 2, false),
        ("ammo_s", 0, 4, 2, false),
        ("ammo_s", 0, 5, 1, false),
    ], &[("top1", "gun_s"), ("bottom1", "gun_s"), ("port1", "booster_s"), ("starboard1", "booster_s"), ("port2", "emitter_s"), ("starboard2", "emitter_s")], orders(Order{movement:Move::Flank,target:Target::Nearest,fire:Fire::FireAll}, Order{movement:Move::Flank,target:Target::Weakest,fire:Fire::FireAll}, None))
}
#[rustfmt::skip]
pub fn dart_cutter() -> Design {
    make("Cutter", "corvette_dart", &[
        ("engine_m", 0, 1, 0, false),
        ("generator_m", 1, 0, 0, false),
        ("generator_m", 0, 1, 2, false),
        ("computer_pilot_m", 1, 0, 2, false),
        ("shield_core_s", 0, 3, 0, false),
        ("shield_core_s", 0, 3, 3, false),
        ("battery_s", 0, 4, 3, false),
        ("battery_s", 0, 3, 2, false),
        ("battery_s", 0, 8, 1, false),
        ("fuel_s", 1, 2, 0, false),
        ("fuel_s", 1, 2, 1, false),
        ("fuel_s", 1, 2, 2, false),
        ("computer_s", 0, 8, 2, false),
        ("shield_core_s", 1, 2, 3, false),
        ("shield_core_s", 0, 7, 1, false),
        ("shield_core_s", 0, 7, 2, false),
        ("fuel_s", 0, 6, 1, false),
        ("fuel_s", 0, 6, 2, false),
        ("repair_s", 0, 5, 2, false),
        ("engine_s", 1, 3, 0, false),
        ("engine_s", 1, 3, 3, false),
        ("engine_s", 1, 3, 2, false),
        ("battery_s", 1, 4, 3, false),
        ("battery_s", 1, 6, 1, false),
    ], &[("top1", "beam_m"), ("port1", "booster_s"), ("starboard1", "booster_s"), ("port2", "emitter_s"), ("starboard2", "emitter_s")], orders(Order{movement:Move::CloseIn,target:Target::Weakest,fire:Fire::FireAll}, Order{movement:Move::Flank,target:Target::Weakest,fire:Fire::FireAll}, None))
}
#[rustfmt::skip]
pub fn anvil_bomber() -> Design {
    make("Hammerfall", "bomber_anvil", &[
        ("bomb_bay_long", 0, 2, 0, false),
        ("bomb_bay_long", 0, 2, 2, true),
        ("engine_m", 0, 0, 1, false),
        ("engine_m", 1, 0, 1, false),
        ("ammo_s", 0, 4, 2, false),
        ("ammo_s", 0, 4, 3, false),
        ("ammo_s", 0, 4, 4, false),
        ("computer_m", 1, 2, 1, false),
        ("generator_m", 1, 1, 3, false),
        ("shield_core_m", 1, 3, 3, false),
        ("fuel_s", 1, 0, 3, false),
        ("fuel_s", 0, 0, 3, false),
        ("fuel_s", 0, 1, 0, false),
        ("fuel_s", 0, 1, 3, false),
        ("generator_s", 0, 1, 4, false),
        ("generator_s", 0, 5, 0, false),
        ("computer_s", 0, 8, 2, false),
        ("generator_s", 1, 1, 0, false),
        ("generator_s", 1, 2, 0, false),
        ("generator_s", 1, 3, 0, false),
        ("ammo_s", 0, 5, 4, false),
        ("ammo_s", 0, 5, 1, false),
        ("bomb_bay_m", 0, 6, 1, false),
        ("repair_s", 0, 7, 3, false),
        ("fuel_s", 0, 6, 3, false),
        ("fuel_s", 1, 5, 4, false),
        ("shield_core_s", 1, 8, 2, false),
        ("shield_core_s", 1, 4, 0, false),
        ("shield_core_s", 1, 5, 0, false),
        ("engine_s", 1, 4, 1, false),
        ("engine_s", 1, 4, 2, false),
        ("engine_s", 1, 6, 1, false),
        ("engine_s", 1, 7, 1, false),
        ("battery_s", 1, 7, 2, false),
        ("battery_s", 1, 7, 3, false),
    ], &[("top1", "gun_m"), ("bottom1", "pd_s"), ("port1", "emitter_m"), ("starboard1", "emitter_m"), ("port2", "booster_s"), ("starboard2", "booster_s")], orders(Order{movement:Move::CloseIn,target:Target::Biggest,fire:Fire::FireAll}, Order{movement:Move::CloseIn,target:Target::Biggest,fire:Fire::FireAll}, None))
}
#[rustfmt::skip]
pub fn kestrel_torpedo() -> Design {
    make("Kingfisher", "bomber_kestrel", &[
        ("bomb_bay_m", 0, 3, 0, false),
        ("engine_m", 0, 0, 0, false),
        ("engine_m", 0, 0, 2, false),
        ("ammo_m", 0, 4, 3, false),
        ("ammo_s", 0, 6, 3, false),
        ("ammo_s", 0, 3, 4, false),
        ("computer_m", 1, 3, 0, false),
        ("generator_m", 1, 1, 1, false),
        ("shield_core_m", 0, 2, 2, false),
        ("fuel_s", 0, 0, 4, false),
        ("fuel_s", 0, 1, 4, false),
        ("fuel_s", 1, 1, 3, false),
        ("fuel_s", 1, 2, 0, false),
        ("generator_s", 0, 2, 0, false),
        ("generator_s", 0, 2, 1, false),
        ("computer_s", 1, 9, 2, false),
        ("ammo_m", 1, 5, 0, false),
        ("ammo_s", 0, 2, 4, false),
        ("ammo_s", 0, 4, 2, false),
        ("engine_m", 1, 2, 3, false),
        ("engine_m", 1, 7, 2, false),
        ("generator_s", 0, 5, 0, false),
        ("generator_s", 0, 8, 2, false),
        ("repair_s", 0, 7, 2, false),
        ("repair_s", 1, 3, 2, false),
        ("shield_core_s", 1, 8, 1, false),
        ("shield_core_s", 0, 6, 1, false),
        ("battery_s", 1, 4, 4, false),
        ("battery_s", 1, 4, 3, false),
    ], &[("top1", "pd_s"), ("port1", "torpedo_m"), ("port2", "emitter_m"), ("starboard1", "torpedo_m"), ("starboard2", "emitter_m")], orders(Order{movement:Move::Flank,target:Target::Biggest,fire:Fire::FireAll}, Order{movement:Move::Flank,target:Target::Biggest,fire:Fire::FireAll}, None))
}
#[rustfmt::skip]
pub fn lark_gunline() -> Design {
    make("Lark", "destroyer_lark", &[
        ("engine_l", 1, 0, 1, false),
        ("engine_m", 1, 1, 4, false),
        ("engine_m", 2, 1, 0, false),
        ("ammo_m", 2, 7, 3, false),
        ("ammo_m", 0, 8, 3, false),
        ("ammo_s", 2, 9, 3, false),
        ("ammo_s", 2, 9, 2, false),
        ("computer_m", 1, 5, 2, false),
        ("generator_l", 2, 1, 3, false),
        ("generator_m", 0, 1, 1, false),
        ("shield_core_m", 1, 11, 2, false),
        ("shield_core_m", 0, 1, 3, false),
        ("fuel_m", 1, 3, 2, false),
        ("fuel_m", 1, 3, 4, false),
        ("repair_s", 1, 0, 4, false),
        ("repair_s", 0, 2, 0, false),
        ("computer_s", 0, 11, 2, false),
        ("battery_m", 1, 5, 4, false),
        ("ammo_m", 0, 6, 4, false),
        ("ammo_m", 0, 4, 4, false),
        ("shield_core_m", 1, 3, 0, false),
        ("generator_m", 1, 5, 0, false),
        ("repair_m", 1, 7, 4, false),
        ("engine_m", 0, 3, 0, false),
        ("engine_m", 2, 3, 0, false),
        ("ammo_s", 0, 3, 4, false),
        ("ammo_s", 0, 3, 5, false),
        ("ammo_s", 0, 2, 5, false),
        ("ammo_s", 0, 3, 3, false),
        ("battery_m", 1, 9, 3, false),
        ("fuel_m", 2, 4, 4, false),
        ("computer_s", 0, 11, 3, false),
    ], &[("top1", "gun_l"), ("top2", "gun_m"), ("bottom1", "gun_m"), ("bottom2", "pd_m"), ("port1", "booster_m"), ("starboard1", "booster_m"), ("port2", "missile_m"), ("starboard2", "missile_m"), ("port3", "emitter_m"), ("starboard3", "emitter_m")], orders(Order{movement:Move::HoldRange,target:Target::Nearest,fire:Fire::FireAll}, Order{movement:Move::HoldRange,target:Target::Nearest,fire:Fire::FireAll}, None))
}
#[rustfmt::skip]
pub fn lark_missiles() -> Design {
    make("Tern", "destroyer_lark", &[
        ("engine_l", 1, 0, 1, false),
        ("engine_m", 1, 1, 4, false),
        ("engine_m", 2, 1, 0, false),
        ("ammo_long", 1, 6, 0, false),
        ("ammo_m", 2, 7, 3, false),
        ("ammo_m", 0, 8, 3, false),
        ("computer_m", 1, 3, 2, false),
        ("generator_l", 2, 1, 3, false),
        ("shield_core_m", 1, 3, 4, false),
        ("fuel_m", 0, 1, 1, false),
        ("fuel_m", 0, 1, 3, false),
        ("repair_s", 1, 0, 4, false),
        ("repair_s", 0, 2, 0, false),
        ("computer_s", 0, 11, 2, false),
        ("battery_m", 1, 11, 2, false),
        ("ammo_s", 2, 9, 3, false),
        ("ammo_s", 2, 9, 2, false),
        ("ammo_m", 1, 4, 0, false),
        ("ammo_m", 1, 9, 1, false),
        ("engine_l", 2, 3, 0, false),
        ("shield_core_m", 2, 4, 4, false),
        ("shield_core_m", 0, 3, 0, false),
        ("generator_m", 0, 3, 2, false),
        ("generator_m", 0, 3, 4, false),
        ("repair_m", 0, 5, 0, false),
        ("fuel_m", 0, 5, 2, false),
        ("ammo_s", 1, 3, 1, false),
        ("ammo_s", 1, 3, 0, false),
        ("computer_s", 0, 2, 5, false),
    ], &[("top1", "gun_m"), ("top2", "pd_m"), ("bottom1", "pd_m"), ("bottom2", "sensor_m"), ("port1", "missile_m"), ("starboard1", "missile_m"), ("port2", "missile_m"), ("starboard2", "missile_m"), ("port3", "emitter_m"), ("starboard3", "emitter_m")], orders(Order{movement:Move::KeepAway,target:Target::Biggest,fire:Fire::FireAll}, Order{movement:Move::KeepAway,target:Target::Nearest,fire:Fire::FireAll}, None))
}
#[rustfmt::skip]
pub fn shrike_lancer() -> Design {
    make("Shrike", "destroyer_shrike", &[
        ("computer_l", 1, 5, 3, false),
        ("generator_l", 0, 0, 1, false),
        ("generator_l", 2, 1, 1, false),
        ("engine_l", 1, 0, 1, false),
        ("engine_m", 2, 2, 4, false),
        ("engine_m", 0, 2, 4, false),
        ("battery_m", 1, 12, 2, false),
        ("battery_m", 0, 4, 4, false),
        ("shield_core_m", 0, 3, 2, false),
        ("shield_core_m", 0, 3, 0, false),
        ("fuel_m", 1, 2, 4, false),
        ("fuel_m", 1, 3, 2, false),
        ("computer_s", 0, 10, 2, false),
        ("repair_s", 0, 2, 0, false),
        ("repair_s", 2, 1, 4, false),
        ("battery_s", 0, 0, 4, false),
        ("battery_s", 0, 1, 4, false),
        ("shield_core_m", 0, 5, 0, false),
        ("shield_core_m", 0, 5, 2, false),
        ("engine_m", 1, 3, 0, false),
        ("engine_m", 2, 4, 4, false),
        ("battery_m", 1, 5, 0, false),
        ("battery_m", 1, 10, 1, false),
        ("repair_m", 1, 10, 3, false),
        ("fuel_m", 2, 4, 2, false),
        ("engine_s", 1, 2, 0, false),
        ("engine_s", 0, 6, 5, false),
        ("engine_s", 0, 6, 4, false),
        ("battery_s", 0, 10, 3, false),
        ("battery_s", 1, 0, 4, false),
        ("battery_s", 1, 1, 4, false),
    ], &[("top1", "beam_l"), ("bottom1", "beam_m"), ("top2", "sensor_s"), ("port1", "booster_m"), ("starboard1", "booster_m"), ("port2", "emitter_s"), ("starboard2", "emitter_s"), ("port3", "armour_s"), ("starboard3", "armour_s")], orders(Order{movement:Move::HoldRange,target:Target::MostDangerous,fire:Fire::FireAll}, Order{movement:Move::Flank,target:Target::Weakest,fire:Fire::FireAll}, Some((When::ShieldsDown, Order{movement:Move::KeepAway,target:Target::Nearest,fire:Fire::FireAll}))))
}
#[rustfmt::skip]
pub fn bastion_thinker() -> Design {
    make("Bastion", "cruiser_bastion", &[
        ("computer_l", 1, 4, 2, false),
        ("generator_l", 0, 1, 1, false),
        ("generator_l", 2, 0, 1, false),
        ("engine_l", 2, 0, 4, false),
        ("engine_l", 1, 0, 1, false),
        ("engine_l", 1, 0, 4, false),
        ("engine_m", 0, 1, 4, false),
        ("engine_m", 3, 1, 1, false),
        ("ammo_m", 3, 7, 1, false),
        ("ammo_m", 1, 8, 1, false),
        ("ammo_s", 1, 8, 0, false),
        ("ammo_s", 3, 7, 0, false),
        ("shield_core_l", 2, 3, 0, false),
        ("shield_core_m", 0, 2, 6, false),
        ("fuel_l", 3, 1, 3, false),
        ("fuel_m", 3, 2, 6, false),
        ("fuel_m", 0, 3, 4, false),
        ("computer_m", 3, 11, 3, false),
        ("repair_m", 0, 4, 6, false),
        ("generator_m", 0, 6, 6, false),
        ("generator_m", 2, 6, 0, false),
        ("battery_m", 0, 5, 4, false),
        ("battery_m", 0, 4, 2, false),
        ("computer_s", 1, 11, 2, false),
        ("ammo_l", 1, 9, 3, false),
        ("ammo_m", 1, 6, 0, false),
        ("ammo_m", 1, 4, 0, false),
        ("shield_core_l", 1, 3, 5, false),
        ("engine_l", 2, 3, 3, false),
        ("repair_m", 0, 4, 0, false),
        ("repair_m", 0, 6, 0, false),
        ("generator_m", 2, 3, 6, false),
        ("generator_m", 2, 5, 6, false),
        ("battery_m", 1, 6, 6, false),
        ("battery_m", 2, 10, 2, false),
        ("fuel_m", 2, 10, 4, false),
        ("ammo_s", 1, 10, 2, false),
        ("ammo_s", 1, 7, 2, false),
        ("ammo_s", 1, 9, 6, false),
        ("ammo_s", 3, 9, 2, false),
        ("engine_m", 3, 4, 6, false),
        ("shield_core_m", 3, 6, 6, false),
        ("shield_core_m", 3, 4, 4, false),
    ], &[("top1", "gun_l"), ("top2", "gun_l"), ("top3", "pd_s"), ("bottom1", "gun_l"), ("bottom2", "pd_m"), ("port1", "booster_m"), ("starboard1", "booster_m"), ("port2", "missile_m"), ("starboard2", "missile_m"), ("port3", "emitter_m"), ("starboard3", "emitter_m"), ("port4", "emitter_s"), ("starboard4", "emitter_s")], orders(Order{movement:Move::HoldRange,target:Target::Biggest,fire:Fire::FireAll}, Order{movement:Move::HoldRange,target:Target::Weakest,fire:Fire::FireAll}, Some((When::AmmoLow, Order{movement:Move::CloseIn,target:Target::Weakest,fire:Fire::SaveAmmo}))))
}
#[rustfmt::skip]
pub fn bastion_magazine() -> Design {
    make("Anselm", "cruiser_bastion", &[
        ("generator_l", 0, 1, 1, false),
        ("generator_l", 2, 0, 1, false),
        ("engine_l", 2, 0, 4, false),
        ("engine_l", 1, 0, 1, false),
        ("engine_l", 1, 0, 4, false),
        ("engine_m", 0, 1, 4, false),
        ("engine_m", 3, 1, 1, false),
        ("ammo_l", 3, 6, 4, false),
        ("ammo_l", 1, 9, 2, false),
        ("ammo_m", 0, 9, 3, false),
        ("shield_core_l", 2, 3, 0, false),
        ("shield_core_m", 0, 2, 6, false),
        ("fuel_l", 3, 1, 3, false),
        ("fuel_m", 3, 2, 6, false),
        ("fuel_m", 0, 3, 4, false),
        ("computer_s", 1, 6, 3, false),
        ("computer_s", 3, 12, 3, false),
        ("repair_m", 0, 4, 6, false),
        ("battery_m", 0, 6, 6, false),
        ("battery_m", 2, 6, 0, false),
        ("ammo_m", 3, 4, 6, false),
        ("ammo_l", 1, 6, 0, false),
        ("ammo_m", 3, 4, 4, false),
        ("ammo_m", 1, 4, 0, false),
        ("shield_core_l", 2, 3, 3, false),
        ("engine_l", 3, 3, 0, false),
        ("repair_m", 2, 3, 6, false),
        ("repair_m", 2, 5, 6, false),
        ("generator_m", 3, 6, 0, false),
        ("generator_m", 3, 10, 3, false),
        ("generator_m", 0, 5, 4, false),
        ("battery_m", 0, 4, 2, false),
        ("battery_m", 0, 4, 0, false),
        ("fuel_m", 0, 6, 0, false),
        ("ammo_s", 1, 9, 1, false),
        ("ammo_s", 0, 9, 2, false),
        ("ammo_s", 0, 9, 5, false),
        ("ammo_s", 1, 11, 5, false),
        ("engine_m", 2, 10, 2, false),
        ("shield_core_m", 2, 10, 4, false),
        ("shield_core_m", 1, 3, 6, false),
        ("computer_s", 0, 1, 6, false),
    ], &[("top1", "gun_l"), ("top2", "gun_l"), ("top3", "pd_s"), ("bottom1", "gun_l"), ("bottom2", "gun_m"), ("port1", "booster_m"), ("starboard1", "booster_m"), ("port2", "missile_m"), ("starboard2", "missile_m"), ("port3", "missile_m"), ("starboard3", "missile_m"), ("port4", "emitter_s"), ("starboard4", "emitter_s")], orders(Order{movement:Move::HoldRange,target:Target::Nearest,fire:Fire::FireAll}, Order{movement:Move::HoldRange,target:Target::Nearest,fire:Fire::FireAll}, None))
}
#[rustfmt::skip]
pub fn halberd_broadside() -> Design {
    make("Halberd", "cruiser_halberd", &[
        ("generator_l", 1, 9, 2, false),
        ("generator_l", 2, 0, 1, false),
        ("engine_l", 2, 0, 4, false),
        ("engine_l", 0, 0, 2, false),
        ("engine_l", 1, 0, 1, false),
        ("engine_m", 1, 0, 4, false),
        ("engine_m", 0, 1, 5, false),
        ("ammo_vault_l", 1, 5, 0, false),
        ("ammo_vault_m", 2, 7, 1, false),
        ("ammo_long", 0, 8, 3, false),
        ("shield_core_l", 2, 3, 0, false),
        ("computer_m", 1, 5, 4, false),
        ("computer_m", 3, 11, 3, false),
        ("fuel_l", 3, 1, 2, false),
        ("fuel_m", 1, 1, 6, false),
        ("fuel_m", 0, 2, 0, false),
        ("repair_m", 0, 4, 0, false),
        ("battery_m", 0, 3, 2, false),
        ("computer_s", 0, 0, 5, false),
        ("ammo_vault_m", 1, 3, 0, false),
        ("ammo_vault_m", 1, 3, 2, false),
        ("ammo_m", 1, 2, 4, false),
        ("ammo_m", 1, 3, 6, false),
        ("shield_core_l", 2, 3, 3, false),
        ("engine_l", 0, 3, 4, false),
        ("repair_m", 2, 3, 6, false),
        ("repair_m", 2, 5, 6, false),
        ("generator_m", 1, 6, 6, false),
        ("generator_m", 1, 8, 5, false),
        ("generator_m", 2, 10, 3, false),
        ("battery_m", 3, 2, 5, false),
        ("battery_m", 3, 3, 0, false),
        ("fuel_m", 3, 5, 0, false),
        ("ammo_s", 0, 9, 2, false),
        ("ammo_s", 0, 9, 5, false),
        ("ammo_s", 1, 2, 0, false),
        ("ammo_s", 1, 1, 0, false),
        ("shield_core_m", 3, 7, 0, false),
        ("shield_core_m", 3, 4, 2, false),
    ], &[("top1", "gun_l"), ("top2", "pd_m"), ("bottom1", "gun_m"), ("port1", "booster_l"), ("starboard1", "booster_l"), ("port2", "missile_l"), ("starboard2", "missile_l"), ("port3", "emitter_l"), ("starboard3", "emitter_l")], orders(Order{movement:Move::HoldRange,target:Target::Biggest,fire:Fire::FireAll}, Order{movement:Move::HoldRange,target:Target::Nearest,fire:Fire::FireAll}, None))
}
#[rustfmt::skip]
pub fn rookery_wing() -> Design {
    make("Rookery", "carrier_rookery", &[
        ("hangar_l", 1, 0, 1, false),
        ("hangar_l", 1, 0, 4, false),
        ("hangar_l", 2, 0, 1, false),
        ("generator_l", 2, 0, 4, false),
        ("engine_l", 1, 1, 7, false),
        ("engine_l", 2, 1, 7, false),
        ("engine_l", 0, 1, 1, false),
        ("engine_m", 0, 1, 4, false),
        ("engine_m", 0, 1, 6, false),
        ("ammo_m", 3, 5, 3, false),
        ("ammo_m", 0, 8, 3, false),
        ("shield_core_l", 2, 4, 7, false),
        ("shield_core_m", 0, 2, 8, false),
        ("computer_m", 2, 3, 4, false),
        ("computer_m", 0, 7, 6, false),
        ("fuel_l", 3, 2, 6, false),
        ("fuel_m", 3, 2, 4, false),
        ("fuel_m", 3, 2, 2, false),
        ("repair_m", 0, 4, 8, false),
        ("generator_m", 0, 3, 6, false),
        ("generator_m", 0, 3, 4, false),
        ("computer_s", 1, 0, 7, false),
        ("hangar_l", 0, 4, 0, false),
        ("hangar_m", 0, 5, 6, false),
        ("hangar_m", 1, 4, 8, false),
        ("ammo_m", 0, 5, 4, false),
        ("ammo_m", 3, 5, 5, false),
        ("shield_core_l", 1, 3, 0, false),
        ("engine_l", 1, 3, 3, false),
        ("repair_m", 1, 4, 6, false),
        ("repair_m", 1, 6, 0, false),
        ("generator_m", 1, 6, 8, false),
        ("generator_m", 1, 6, 6, false),
        ("generator_m", 1, 8, 6, false),
        ("battery_m", 2, 3, 2, false),
        ("battery_m", 2, 3, 0, false),
        ("fuel_m", 2, 5, 0, false),
        ("engine_m", 2, 5, 2, false),
        ("engine_m", 2, 7, 1, false),
        ("shield_core_m", 2, 7, 7, false),
        ("shield_core_m", 2, 9, 4, false),
    ], &[("top1", "gun_m"), ("top2", "gun_m"), ("bottom1", "pd_m"), ("port1", "booster_m"), ("starboard1", "booster_m"), ("port2", "emitter_l"), ("starboard2", "emitter_l"), ("port3", "missile_m"), ("starboard3", "missile_m")], orders(Order{movement:Move::KeepAway,target:Target::Biggest,fire:Fire::FireAll}, Order{movement:Move::HoldRange,target:Target::Nearest,fire:Fire::FireAll}, None))
}
#[rustfmt::skip]
pub fn gantry_dock() -> Design {
    make("Gantry", "carrier_gantry", &[
        ("hangar_l", 1, 5, 0, false),
        ("hangar_long", 2, 5, 0, false),
        ("generator_l", 2, 2, 0, false),
        ("generator_l", 0, 0, 1, false),
        ("engine_l", 0, 0, 4, false),
        ("engine_l", 1, 0, 1, false),
        ("engine_l", 1, 0, 4, false),
        ("engine_m", 0, 0, 7, false),
        ("engine_m", 1, 0, 7, false),
        ("ammo_l", 3, 5, 1, false),
        ("ammo_m", 0, 7, 2, false),
        ("shield_core_l", 1, 2, 7, false),
        ("shield_core_m", 0, 7, 6, false),
        ("computer_m", 2, 5, 2, false),
        ("computer_m", 0, 8, 4, false),
        ("fuel_l", 2, 0, 3, false),
        ("fuel_m", 2, 0, 1, false),
        ("fuel_m", 2, 0, 6, false),
        ("repair_m", 3, 10, 4, false),
        ("computer_s", 1, 1, 9, false),
        ("ammo_m", 2, 7, 2, false),
        ("ammo_m", 2, 9, 3, false),
        ("shield_core_l", 1, 5, 7, false),
        ("engine_l", 3, 1, 1, false),
        ("repair_m", 1, 3, 0, false),
        ("repair_m", 1, 3, 2, false),
        ("generator_m", 2, 3, 3, false),
        ("generator_m", 1, 3, 4, false),
        ("generator_m", 1, 9, 3, false),
        ("battery_m", 1, 9, 5, false),
        ("battery_m", 2, 1, 8, false),
        ("fuel_m", 2, 2, 6, false),
        ("engine_m", 2, 3, 8, false),
        ("engine_m", 2, 5, 8, false),
        ("shield_core_m", 2, 4, 6, false),
        ("shield_core_m", 3, 1, 4, false),
        ("hangar_m", 3, 1, 6, false),
        ("hangar_m", 0, 2, 7, false),
    ], &[("top1", "gun_l"), ("top2", "pd_m"), ("bottom1", "gun_l"), ("port1", "booster_m"), ("starboard1", "booster_m"), ("port2", "missile_m"), ("starboard2", "missile_m"), ("port3", "emitter_m"), ("starboard3", "emitter_m")], orders(Order{movement:Move::HoldRange,target:Target::Biggest,fire:Fire::FireAll}, Order{movement:Move::HoldRange,target:Target::Nearest,fire:Fire::FireAll}, None))
}
#[rustfmt::skip]
pub fn mule_hauler() -> Design {
    make("Mule", "hauler_mule", &[
        ("cargo_l", 0, 0, 1, false),
        ("cargo_l", 0, 3, 0, false),
        ("engine_m", 1, 0, 1, false),
        ("engine_m", 1, 1, 3, false),
        ("ammo_s", 0, 8, 1, false),
        ("generator_m", 0, 3, 3, false),
        ("fuel_s", 1, 0, 3, false),
        ("fuel_s", 0, 1, 0, false),
        ("fuel_s", 0, 1, 4, false),
        ("fuel_s", 1, 1, 0, false),
        ("shield_core_m", 0, 5, 3, false),
        ("computer_s", 0, 6, 2, false),
        ("computer_s", 0, 10, 2, false),
        ("engine_s", 0, 2, 0, false),
        ("engine_s", 0, 2, 4, false),
        ("cargo_m", 1, 2, 0, false),
        ("cargo_m", 1, 3, 3, false),
        ("fuel_s", 0, 7, 4, false),
        ("fuel_s", 1, 2, 2, false),
        ("repair_s", 1, 3, 2, false),
        ("repair_s", 1, 10, 2, false),
        ("ammo_s", 0, 9, 1, false),
        ("ammo_s", 0, 9, 2, false),
        ("generator_s", 0, 6, 0, false),
        ("generator_s", 0, 6, 1, false),
        ("shield_core_s", 0, 7, 0, false),
        ("shield_core_s", 0, 7, 3, false),
    ], &[("top1", "pd_s"), ("port1", "booster_m"), ("starboard1", "booster_m"), ("port2", "emitter_s"), ("starboard2", "emitter_s")], orders(Order{movement:Move::KeepAway,target:Target::Nearest,fire:Fire::FireAll}, Order{movement:Move::KeepAway,target:Target::Nearest,fire:Fire::FireAll}, None))
}
#[rustfmt::skip]
pub fn drover_escort() -> Design {
    make("Drover", "hauler_drover", &[
        ("cargo_l", 0, 0, 0, false),
        ("engine_m", 0, 0, 3, false),
        ("engine_m", 1, 0, 1, false),
        ("ammo_m", 0, 6, 1, false),
        ("ammo_s", 0, 7, 0, false),
        ("ammo_s", 0, 6, 0, false),
        ("generator_m", 0, 2, 3, false),
        ("generator_m", 0, 3, 0, false),
        ("fuel_s", 1, 0, 3, false),
        ("fuel_s", 1, 1, 0, false),
        ("fuel_s", 1, 1, 3, false),
        ("fuel_s", 1, 1, 4, false),
        ("shield_core_m", 0, 4, 3, false),
        ("computer_m", 1, 4, 0, false),
        ("computer_s", 0, 10, 2, false),
        ("engine_s", 1, 2, 0, false),
        ("engine_s", 1, 2, 1, false),
        ("cargo_m", 1, 6, 0, false),
        ("cargo_m", 1, 2, 3, false),
        ("fuel_s", 0, 3, 2, false),
        ("fuel_s", 0, 4, 2, false),
        ("repair_s", 1, 2, 2, false),
        ("repair_s", 1, 3, 0, false),
        ("ammo_s", 0, 5, 0, false),
        ("ammo_s", 0, 5, 1, false),
        ("generator_s", 1, 3, 1, false),
        ("generator_s", 1, 3, 2, false),
        ("shield_core_s", 1, 10, 2, false),
        ("shield_core_s", 0, 6, 4, false),
    ], &[("top1", "gun_m"), ("bottom1", "gun_s"), ("port1", "booster_m"), ("starboard1", "booster_m"), ("port2", "emitter_m"), ("starboard2", "emitter_m")], orders(Order{movement:Move::HoldRange,target:Target::Nearest,fire:Fire::FireAll}, Order{movement:Move::HoldRange,target:Target::Nearest,fire:Fire::FireAll}, None))
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn samples_are_buildable_and_feed_their_guns() {
        for (n, d) in all() {
            let c = d.check();
            assert!(c.buildable(), "{n}: {:?}", c.problems);
            assert!(c.stats.ammo_total == c.stats.ammo_fed, "{n} has unfed ammo");
            assert!(!c.problems.iter().any(|p| p.code == "silent_guns" || p.code == "power_short"), "{n}: {:?}", c.problems);
        }
    }
}
