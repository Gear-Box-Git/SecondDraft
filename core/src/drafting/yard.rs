//! The drawing board for `data/designs`: run it to redraw the stock ships after a change to the catalogue, then look
//! at every one of them before committing.
//! `cargo test --release -p sd_core write_stock -- --ignored && cargo test --release -p sd_core show_stock -- --ignored --nocapture`
use super::plan::{orders, Plan};
use super::{build, stock::StockDesign, Style};
use crate::catalog::*;
use crate::design::PowerGroup;
use crate::rng::Rng;
use OutsideKind::*;

struct Sheet {
    id: &'static str,
    hull: &'static str,
    style: Style,
    name: &'static str,
    about: &'static str,
    good: &'static str,
    weak: &'static str,
    change: fn(&mut Plan),
}
const fn s(id: &'static str, hull: &'static str, style: Style, name: &'static str, about: &'static str, good: &'static str, weak: &'static str, change: fn(&mut Plan)) -> Sheet {
    Sheet { id, hull, style, name, about, good, weak, change }
}
const SHEETS: &[Sheet] = &[
    s("wren_picket", "corvette_wren", Style::Balanced, "Doorstep", "A plain little gunboat. Cheap, honest, quick to build.", "Quick to build and never short of ammo.", "Thin shield. Do not leave it alone with anything big.", |p| {
        p.side = vec![Booster, Emitter];
        p.top = vec![Gun, Gun];
        p.fill = 0.8;
        p.shield = 0.35;
    }),
    s("wren_cutter", "corvette_wren", Style::Lancer, "Paper Knife", "Two beam cutters and no ammo to worry about.", "Nothing aboard to run dry or blow up.", "Has to get very close to do any harm.", |p| p.speed *= 1.15),
    s("wren_racks", "corvette_wren", Style::Missileer, "Hatpin", "Four small racks on the smallest hull that will carry them.", "A surprising first volley from far off.", "No shield at all.", |p| {
        p.side = vec![Missile, Missile];
        p.top = vec![Gun, Pd];
    }),
    s("wren_runner", "corvette_wren", Style::Skirmisher, "Quick Errand", "All engine. Scouts, draws fire, comes home.", "The fastest thing in the yard.", "Two light guns and no shield.", |p| {
        p.side = vec![Booster, Booster];
        p.top = vec![Gun, Gun];
        p.speed *= 1.2;
        p.fuel *= 1.4;
    }),
    s("dart_twin", "corvette_dart", Style::Skirmisher, "Swift Half", "A twin gun on a hull that was never meant to carry one.", "A proper gun on a small target.", "Two guns. Lose the big one and you are just passing by.", |p| {
        p.side = vec![Booster, Emitter];
        p.top = vec![Gun];
    }),
    s("anvil_drop", "bomber_anvil", Style::Bomber, "Drop Hammer", "The standard answer to a base with too many guns.", "A belly full of bombs for walls and slow ships.", "Quick ships will simply step aside.", |_| {}),
    s("anvil_plated", "bomber_anvil", Style::Bomber, "Thick Coat", "Fewer bombs, more plate, better odds of getting there.", "Takes fire on the run in and keeps going.", "Half the bombs of a Drop Hammer, and no quicker.", |p| {
        p.side = vec![Armour, Emitter];
        p.bay = 0.09;
        p.shield = 1.0;
        p.speed *= 0.62;
    }),
    s("kestrel_dash", "bomber_kestrel", Style::Bomber, "Window Cleaner", "In fast, drop the lot, out before the kettle boils.", "Fast for a bomber, with a wide shield for the run in.", "One twin gun. Everything else is bombs and hurry.", |p| {
        p.side = vec![Booster, Emitter];
        p.speed *= 1.3;
        p.shield *= 0.8;
    }),
    s("lark_standard", "destroyer_lark", Style::Balanced, "Yard Standard", "Guns, a beam, missiles, a shield and a turret for incoming.", "No obvious hole. A good drawing to change.", "Not the best at anything.", |_| {}),
    s("lark_gunline", "destroyer_lark", Style::Gunline, "Long Table", "Four guns and enough ammo to keep them talking.", "Steady fire at long range, all battle.", "Big ammo stores in the middle. Mind the bang.", |p| {
        p.side = vec![Emitter, Armour, Emitter];
        p.ammo = 160.0;
    }),
    s("lark_lancer", "destroyer_lark", Style::Lancer, "Welding Torch", "Four beams and a hull full of generators.", "Beams cut deep, and there is no ammo to explode.", "Outranged by every big gun. Hates losing power.", |p| p.top = vec![Beam]),
    s("lark_racks", "destroyer_lark", Style::Missileer, "Bad Weather", "Six racks. It rains, then it stops raining.", "The heaviest first minute of any destroyer.", "Thirsty, and flak spoils its day.", |p| {
        p.side = vec![Missile, Missile, Emitter];
        p.top = vec![Gun, Pd, Gun, Gun];
    }),
    s("lark_brawler", "destroyer_lark", Style::Brawler, "Elbow Room", "Plated flanks and a hurry. Meant for arm's length.", "Fast for its size and tough up close.", "Has to cross open space before it is any use.", |_| {}),
    s("lark_escort", "destroyer_lark", Style::Bulwark, "Umbrella", "Three flak turrets for looking after somebody else.", "Made to stop missiles and fighters.", "One real gun. It will lose most duels.", |p| {
        p.top = vec![Gun, Pd, Pd, Pd];
        p.side = vec![Emitter, Booster, Emitter];
        p.speed *= 1.5;
        p.shield = 0.7;
    }),
    s("lark_wall", "destroyer_lark", Style::Bulwark, "Storm Door", "Shields, plate and repair drones. Stands in front.", "Very hard to shift.", "Slow, and takes its time winning.", |p| {
        p.top = vec![Gun, Gun, Pd, Pd];
        p.side = vec![Emitter, Armour, Emitter];
    }),
    s("shrike_hunter", "destroyer_shrike", Style::Gunline, "Second Opinion", "Two quad guns, above and below, on a thin hull.", "Two big guns, one always pointing the right way.", "Small emitters. The shield only half covers it.", |p| p.side = vec![Emitter, Booster, Booster]),
    s("shrike_lance", "destroyer_shrike", Style::Lancer, "Letter Opener", "Two heavy lances with a power plant attached.", "Cuts past the outer rooms to the ones that matter.", "Its shield only half covers it, and no power means no beams.", |_| {}),
    s("bastion_town", "cruiser_bastion", Style::Balanced, "Town Hall", "The flagship most yards start with.", "Big guns, a heavy lance, big racks and a good shield.", "Costs nearly as much as two destroyers.", |_| {}),
    s("bastion_fort", "cruiser_bastion", Style::Bulwark, "Sea Fort", "Mostly shield. Park it in the middle of the line.", "Outlasts nearly anything it can see.", "Slow. Enemies can choose not to fight it.", |p| p.side = vec![Emitter, Armour, Emitter, Armour]),
    s("bastion_racks", "cruiser_bastion", Style::Missileer, "Rain Dance", "Two fifteen racks, four six racks, and guns for afters.", "A first volley of more than fifty missiles.", "Goes through ammo quickly, and its shield only half covers it.", |p| p.side = vec![Missile, Missile, Emitter, Missile]),
    s("halberd_side", "cruiser_halberd", Style::Balanced, "Cold Shoulder", "Shows you its side, which is the end with the racks.", "Four fifteen racks and one great gun.", "Nearly all its strength is in missiles. Flak hurts it badly.", |p| p.side = vec![Missile, Emitter, Missile]),
    s("rookery_wings", "carrier_rookery", Style::Carrier, "Dovecote", "Hangars first, everything else after.", "A crowd of fighters, sent from well out of reach.", "Very slow, with few guns of its own.", |p| {
        p.bay = 0.135;
        p.top = vec![Pd, Pd, Gun];
    }),
    s("rookery_guard", "carrier_rookery", Style::Carrier, "Hen House", "Fewer wings, stout walls.", "Looks after itself while the fighters are out.", "Less than half the fighters of a Dovecote.", |p| {
        p.bay = 0.055;
        p.shield = 0.9;
        p.top = vec![Gun, Gun, Pd];
        p.side = vec![Emitter, Missile, Emitter];
    }),
    s("gantry_dock", "carrier_gantry", Style::Carrier, "Moving Target", "Quad guns above and below, wings in between.", "Fights as a gun ship once its fighters are away.", "Large, slow and easy to find.", |p| {
        p.bay = 0.08;
        p.top = vec![Gun, Gun, Pd];
    }),
    s("mule_pack", "hauler_mule", Style::Hauler, "Packhorse", "Brings the winnings home.", "Plenty of room for salvage.", "One small gun, for morale.", |_| {}),
    s("mule_quick", "hauler_mule", Style::Hauler, "Late Post", "Less room, more engine.", "In and out of a wreck site before trouble turns up.", "Carries far less than a Packhorse.", |p| {
        p.bay = 0.22;
        p.speed *= 1.6;
        p.fuel *= 1.2;
    }),
    s("drover_armed", "hauler_drover", Style::Hauler, "Rough Trade", "A hauler that shoots back.", "A twin gun, plate and a proper shield.", "Slower than a Mule and a good deal dearer.", |p| {
        p.side = vec![Emitter, Armour];
        p.shield = 0.8;
        p.bay = 0.34;
    }),
];

#[test]
#[ignore]
fn write_stock() {
    let dir = concat!(env!("CARGO_MANIFEST_DIR"), "/../data/designs");
    std::fs::create_dir_all(dir).unwrap();
    for (i, sh) in SHEETS.iter().enumerate() {
        let hull = catalog().hull(sh.hull).unwrap();
        let mut plan = Plan::new(hull, sh.style);
        (sh.change)(&mut plan);
        if plan.top.iter().all(|r| *r == Beam) {
            plan.power = [PowerGroup::Computer, PowerGroup::Weapons, PowerGroup::Shields, PowerGroup::Engines, PowerGroup::Repair, PowerGroup::Sensors];
        }
        let mut design = build(hull, &plan, &[], Rng::new(100 + i as u64));
        design.name = sh.name.into();
        design.orders = orders(sh.style, 0, &design);
        let s = StockDesign { id: sh.id.into(), about: sh.about.into(), good_at: sh.good.into(), weak_at: sh.weak.into(), unlock: hull.unlock.clone(), design };
        std::fs::write(format!("{dir}/{}.json", sh.id), serde_json::to_string_pretty(&s).unwrap() + "\n").unwrap();
    }
    // The list `stock.rs` embeds, in order.
    let list: Vec<String> = SHEETS.iter().map(|s| format!("\"{}\"", s.id)).collect();
    println!("const FILES: &[&str] = stock![{}];", list.join(", "));
}
