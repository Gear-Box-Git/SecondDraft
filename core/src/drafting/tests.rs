use super::*;
use crate::catalog::*;
use crate::design::*;

fn all_unlocks() -> Vec<String> {
    let c = catalog();
    let mut v: Vec<String> = c.inside.iter().filter_map(|p| p.unlock.clone()).chain(c.outside.iter().filter_map(|p| p.unlock.clone())).collect();
    v.sort();
    v.dedup();
    v
}
fn codes(d: &Design) -> Vec<String> {
    d.check().problems.iter().map(|p| p.code.clone()).collect()
}
/// A quick picture of the decks, for eyes and failing tests.
fn picture(d: &Design) -> String {
    let h = d.hull().unwrap();
    let mut out = String::new();
    for deck in 0..h.decks.len() {
        out += &format!("  {}\n", h.decks[deck].name);
        for z in 0..h.width {
            out += "    ";
            for x in 0..h.length {
                let mut c = if !h.has(deck, x, z) { ' ' } else if h.is_lift(x, z) { '#' } else { '.' };
                for p in d.inside.iter().filter(|p| p.deck == deck) {
                    let q = catalog().inside(&p.part).unwrap();
                    if p.cells(q).contains(&(x, z)) {
                        c = match q.kind {
                            InsideKind::Generator => 'G',
                            InsideKind::Battery => 'b',
                            InsideKind::Engine => 'E',
                            InsideKind::Fuel => 'f',
                            InsideKind::ShieldCore => 'S',
                            InsideKind::Ammo => 'A',
                            InsideKind::Computer => 'C',
                            InsideKind::Repair => 'r',
                            InsideKind::Hangar => 'H',
                            InsideKind::BombBay => 'B',
                            InsideKind::Cargo => 'c',
                        };
                    }
                }
                out.push(c);
            }
            out.push('\n');
        }
    }
    out
}
fn describe(d: &Design) -> String {
    let s = d.check().stats;
    let out: Vec<String> = d.outside.iter().map(|o| format!("{}={}", o.mount, o.part)).collect();
    format!(
        "{} [{}] squares {}/{} mounts {}/{} mass {:.0} power {:.0}/{:.0} bat {:.0} speed {:.1} turn {:.2} fuel {:.0} shield {:.0} {:?} ammo {:.0} for {:.0}s fire {:?} aim {} repair {:.1} f{} b{} c{} scrap {}\n  {}\n  {:?}\n{}",
        d.name, d.hull, s.squares_used, s.squares_total, s.mounts_used, s.mounts_total, s.mass, s.power_used, s.power_made, s.battery, s.top_speed, s.turn_rate, s.fuel_range, s.shield, s.shield_cover, s.ammo_fed, s.ammo_lasts, s.firepower,
        s.aim, s.repair, s.fighters, s.bombs, s.cargo, s.scrap, out.join(" "), codes(d), picture(d)
    )
}

#[test]
fn every_hull_and_style_is_buildable_and_clean() {
    let every = all_unlocks();
    for h in &catalog().hulls {
        for style in Style::ALL {
            for seed in 0..20 {
                for un in if seed < 5 { vec![&[][..], &every[..]] } else { vec![&[][..]] } {
                    let d = draft(&h.id, style, un, seed);
                    let c = d.check();
                    let bad = codes(&d);
                    assert!(c.buildable(), "{style:?} {seed}\n{}", describe(&d));
                    assert!(bad.is_empty(), "{style:?} {seed}\n{}", describe(&d));
                    assert!(c.stats.squares_used as f32 >= 0.7 * c.stats.squares_total as f32, "{style:?} {seed} leaves too much empty\n{}", describe(&d));
                    for p in &d.inside {
                        assert!(catalog().inside(&p.part).unwrap().unlock.as_ref().map_or(true, |u| un.contains(u)));
                    }
                    for p in &d.outside {
                        assert!(catalog().outside(&p.part).unwrap().unlock.as_ref().map_or(true, |u| un.contains(u)));
                    }
                    // Nothing pointless: stores without a gun that uses them.
                    if c.stats.ammo_total > 0.0 {
                        assert!(c.stats.ammo_lasts < 999.0, "{}", describe(&d));
                    }
                }
            }
        }
    }
}
#[test]
fn seeds_give_different_ships_and_the_same_seed_the_same_ship() {
    for h in &catalog().hulls {
        let ships: Vec<Design> = (0..12).map(|s| draft(&h.id, Style::Balanced, &[], s)).collect();
        assert_eq!(ships[5], draft(&h.id, Style::Balanced, &[], 5));
        for i in 0..12 {
            assert!((0..i).all(|j| ships[i].inside != ships[j].inside), "{} {i}", h.id);
        }
    }
}
fn kept(before: &Design, after: &Design) -> bool {
    after.inside.starts_with(&before.inside) && after.outside.starts_with(&before.outside) && before.main == after.main && before.name == after.name && before.hull == after.hull
}
/// Random half-finished drawings, as a player might leave them.
fn scribble(hull: &Hull, r: &mut Rng, parts: usize) -> Design {
    let c = catalog();
    let mut d = Design::new("Mine", &hull.id);
    for _ in 0..parts {
        let q = r.pick(&c.inside);
        let p = Placed { part: q.id.clone(), deck: r.below(hull.decks.len()), x: r.below(hull.length as usize) as i32, z: r.below(hull.width as usize) as i32, rot: r.chance(0.5) };
        if d.cannot_place(&p, None).is_none() {
            d.inside.push(p);
        }
        if r.chance(0.3) {
            let m = r.pick(&hull.mounts);
            let o = r.pick(&c.outside);
            if d.cannot_mount(&m.id, &o.id).is_none() && !d.outside.iter().any(|x| x.mount == m.id) {
                d.outside.push(Mounted { mount: m.id.clone(), part: o.id.clone() });
            }
        }
    }
    d
}
#[test]
fn autofill_never_moves_what_is_placed_and_never_errs() {
    let mut r = Rng::new(9);
    let (mut clean, mut n) = (0, 0);
    for h in &catalog().hulls {
        for i in 0..60 {
            let d = scribble(h, &mut r, 1 + i % 14);
            let style = Style::ALL[i % 10];
            let a = autofill(&d, style);
            assert!(kept(&d, &a), "{}", describe(&a));
            let bad = codes(&a);
            assert!(a.check().buildable(), "{style:?}\nfrom {}\nto {}", describe(&d), describe(&a));
            assert_eq!(a, autofill(&d, style));
            n += 1;
            clean += bad.is_empty() as i32;
        }
    }
    assert!(clean * 100 >= n * 80, "only {clean} of {n} random scribbles ended without a warning");
}
#[test]
fn autofill_from_nothing_or_a_light_start_has_no_warnings() {
    for h in &catalog().hulls {
        for style in Style::ALL {
            let mut d = Design::new("Mine", &h.id);
            let a = autofill(&d, style);
            assert!(codes(&a).is_empty(), "{style:?} {}", describe(&a));
            let m = &h.mounts[0];
            d.outside.push(Mounted { mount: m.id.clone(), part: if m.size == Size::S { "gun_s" } else { "gun_m" }.into() });
            d.inside.push(Placed { part: "computer_m".into(), deck: 1, x: 1, z: 1, rot: false });
            let a = autofill(&d, style);
            assert!(kept(&d, &a) && codes(&a).is_empty(), "{style:?} {}", describe(&a));
            // Already full: nothing left worth adding a second time in any quantity.
            let again = autofill(&a, style);
            assert!(kept(&a, &again) && codes(&again).is_empty());
        }
    }
}
#[test]
fn autofill_rescues_a_stranded_ammo_store() {
    let mut d = Design::new("Mine", "destroyer_lark");
    d.inside.push(Placed { part: "ammo_m".into(), deck: 1, x: 2, z: 2, rot: false });
    d.outside.push(Mounted { mount: "top1".into(), part: "gun_l".into() });
    assert_eq!(codes(&autofill(&d, Style::Balanced)), Vec::<String>::new());
}
#[test]
fn autofill_leaves_orders_the_player_chose() {
    let mut d = Design::new("Mine", "corvette_wren");
    d.orders = Orders::all(Order { movement: Move::Flank, target: Target::Biggest, fire: Fire::SaveAmmo });
    d.power_order.swap(0, 5);
    let a = autofill(&d, Style::Gunline);
    assert_eq!((a.orders, a.power_order), (d.orders, d.power_order));
}
#[test]
fn autofill_survives_nonsense() {
    let d = Design::new("x", "no such hull");
    assert_eq!(autofill(&d, Style::Balanced), d);
    let mut d = Design::new("x", "corvette_wren");
    d.inside.push(Placed { part: "ammo_l".into(), deck: 90, x: 500, z: -40, rot: false });
    assert_eq!(autofill(&d, Style::Balanced), d);
    assert!(suggest(&d).is_none());
    d.inside[0] = Placed { part: "no such part".into(), deck: 0, x: 0, z: 0, rot: false };
    assert!(kept(&d, &autofill(&d, Style::Balanced)));
}
#[test]
fn backup_computer_sits_far_from_the_main_one() {
    let mut worst = f32::MAX;
    for h in catalog().hulls.iter().filter(|h| h.squares >= 150) {
        for seed in 0..20 {
            let d = draft(&h.id, Style::Balanced, &[], seed);
            let main = d.best_computer(|_| true).unwrap();
            let at = |i: usize| {
                let p = &d.inside[i];
                (p.x as f32, p.deck as f32 * 2.0, p.z as f32)
            };
            let a = at(main);
            for i in (0..d.inside.len()).filter(|i| *i != main && d.inside[*i].part.starts_with("computer")) {
                let b = at(i);
                worst = worst.min(((a.0 - b.0).powi(2) + (a.1 - b.1).powi(2) + (a.2 - b.2).powi(2)).sqrt());
            }
        }
    }
    assert!(worst >= 4.0, "{worst}");
}
#[test]
fn following_suggestions_builds_a_good_ship() {
    for h in &catalog().hulls {
        let mut d = Design::new("Mine", &h.id);
        let mut steps = vec![];
        while let Some(s) = suggest(&d) {
            assert!(s.inside.is_some() != s.outside.is_some());
            assert!(s.why.ends_with('.') && s.why.len() < 90, "{}", s.why);
            d = s.apply(&d);
            assert!(!d.check().problems.iter().any(|p| matches!(p.code.as_str(), "place" | "mount" | "part")), "{}", s.why);
            steps.push(s.why);
            assert!(steps.len() < 80, "{} {steps:#?}", h.id);
        }
        assert!(codes(&d).is_empty(), "{steps:#?}\n{}", describe(&d));
        assert!(d.check().stats.mounts_used == h.mounts.len() as i32, "{steps:#?}\n{}", describe(&d));
    }
    // From any scribble it still ends.
    let mut r = Rng::new(4);
    for i in 0..200 {
        let mut d = scribble(&catalog().hulls[i % 12], &mut r, 10);
        let mut n = 0;
        while let Some(s) = suggest(&d) {
            d = s.apply(&d);
            n += 1;
            assert!(n < 120);
        }
    }
}
fn drafts(style: Style) -> Vec<Design> {
    (0..6).map(|i| draft(["destroyer_lark", "cruiser_bastion", "corvette_wren"][i % 3], style, &[], i as u64)).collect()
}
#[test]
fn counters_answer_what_they_saw_and_say_why() {
    for h in &catalog().hulls {
        for seed in 0..10 {
            for style in Style::ALL {
                let c = counter(&drafts(style), &h.id, &[], seed);
                assert!(codes(&c.design).is_empty(), "{}", describe(&c.design));
                assert!(c.why.ends_with('.') && c.why.len() < 110, "{}", c.why);
            }
        }
    }
    let m = (0..20).filter(|s| counter(&drafts(Style::Missileer), "destroyer_lark", &[], *s).why.contains("missiles, so")).count();
    assert!(m >= 12, "{m} of 20 answers to a missile fleet were about missiles");
    let none = counter(&[], "destroyer_lark", &[], 1);
    assert!(none.why.contains("Nobody has seen"));
}
#[test]
fn the_foreman_improves_your_own_design() {
    let mut mine = Design::new("Kittiwake", "destroyer_lark");
    mine.inside = vec![
        Placed { part: "computer_m".into(), deck: 1, x: 2, z: 2, rot: false },
        Placed { part: "generator_l".into(), deck: 1, x: 4, z: 0, rot: false },
        Placed { part: "engine_l".into(), deck: 0, x: 1, z: 1, rot: false },
        Placed { part: "fuel_m".into(), deck: 0, x: 4, z: 1, rot: false },
        Placed { part: "ammo_m".into(), deck: 1, x: 9, z: 2, rot: false },
    ];
    mine.outside = vec![Mounted { mount: "top1".into(), part: "gun_m".into() }];
    let f = foreman(std::slice::from_ref(&mine), &[], 3);
    assert_eq!(f.design.name, "Foreman's Kittiwake");
    assert!(f.why.contains("backup computer"), "{}", f.why);
    assert!(codes(&f.design).is_empty(), "{}\n{}", f.why, describe(&f.design));
    let every = all_unlocks();
    let mut r = Rng::new(5);
    for i in 0..300u64 {
        let h = &catalog().hulls[i as usize % 12];
        let d = if i % 2 == 0 { draft(&h.id, Style::ALL[i as usize % 10], &[], i) } else { autofill(&scribble(h, &mut r, 8), Style::ALL[i as usize / 12 % 10]) };
        let f = foreman(&[d.clone()], if i % 3 == 0 { &every } else { &[] }, i);
        assert!(f.design.check().buildable() && f.design.hull == d.hull);
        assert!(codes(&f.design).len() <= codes(&d).len(), "{}\n{}", f.why, describe(&f.design));
        assert!(f.design.name.chars().count() <= 40 && f.why.ends_with('.'));
        assert!(crate::codes::design_to_code(&f.design).is_ok());
    }
    assert!(foreman(&[], &[], 1).design.check().buildable());
}
#[test]
fn stock_designs_are_sound() {
    let all = stock_designs();
    assert!(all.len() >= 24);
    for h in &catalog().hulls {
        assert!(all.iter().any(|s| s.design.hull == h.id), "no stock {}", h.id);
    }
    assert!(all.iter().filter(|s| s.design.hull.starts_with("destroyer")).count() >= 5);
    for (i, s) in all.iter().enumerate() {
        assert!(codes(&s.design).is_empty(), "{} {}", s.id, describe(&s.design));
        assert!(all[..i].iter().all(|o| o.id != s.id && o.design.name != s.design.name), "{}", s.id);
        for t in [&s.about, &s.good_at, &s.weak_at] {
            assert!(t.ends_with('.') && t.len() <= 90, "{t}");
        }
        assert_eq!(crate::codes::design_from_code(&crate::codes::design_to_code(&s.design).unwrap()).unwrap(), s.design);
        // The stated unlock is the only one needed; starters need none.
        let c = catalog();
        let hull = s.design.hull().unwrap().unlock.iter();
        let ins = s.design.inside.iter().filter_map(|p| c.inside(&p.part).unwrap().unlock.as_ref());
        let outs = s.design.outside.iter().filter_map(|p| c.outside(&p.part).unwrap().unlock.as_ref());
        for u in hull.chain(ins).chain(outs) {
            assert_eq!(s.unlock.as_ref(), Some(u), "{}", s.id);
        }
    }
}
/// `cargo test --release -p sd_core show_ -- --ignored --nocapture`
#[test]
#[ignore]
fn show_drafts() {
    let hull = std::env::var("HULL").unwrap_or("destroyer_lark".into());
    for style in Style::ALL {
        println!("== {style:?} {}", describe(&draft(&hull, style, &[], 1)));
    }
}
#[test]
#[ignore]
fn show_stock() {
    for s in stock_designs() {
        println!("== {} | {} | {} | {}\n{}", s.id, s.about, s.good_at, s.weak_at, describe(&s.design));
    }
}

#[test]
#[ignore]
fn show_study() {
    for style in Style::ALL {
        println!("{style:?} {:?}", study(&drafts(style)));
        for seed in 0..5 {
            println!("     {}", counter(&drafts(style), "destroyer_lark", &[], seed).why);
        }
    }
}
#[test]
fn computers_sit_clear_of_what_explodes() {
    let (mut touching, mut n) = (0, 0);
    for h in catalog().hulls.iter().filter(|h| h.squares >= 150) {
        for seed in 0..20 {
            let d = draft(&h.id, Style::ALL[seed % 7], &[], seed as u64);
            let m = &d.inside[d.best_computer(|_| true).unwrap()];
            let cells = m.cells(catalog().inside(&m.part).unwrap());
            n += 1;
            let near = d.inside.iter().any(|p| {
                let q = catalog().inside(&p.part).unwrap();
                q.kind == InsideKind::Ammo && p.cells(q).iter().any(|(x, z)| cells.iter().any(|(u, v)| p.deck.abs_diff(m.deck) as i32 + (x - u).abs() + (z - v).abs() == 1))
            });
            touching += near as i32;
            if near && std::env::var("SHOW").is_ok() {
                println!("{seed} {}", describe(&d));
            }
        }
    }
    assert!(touching * 10 <= n, "{touching} of {n} main computers sit next to ammo");
}
#[test]
fn every_mend_fits_and_brings_no_new_worry() {
    let codes_ = ["backup", "computer:0", "brain", "blast:4", "cut", "dry", "power", "missiles", "fighters", "side:0", "side:2", "guns", "late", "spread", "arc:0", "aim", "fire", "core", "plate", "emitter", "racks", "close"];
    let mut r = Rng::new(8);
    let mut did = vec![0; codes_.len()];
    for i in 0..240u64 {
        let h = &catalog().hulls[i as usize % 12];
        let d = if i % 2 == 0 { draft(&h.id, Style::ALL[i as usize % 10], &[], i) } else { autofill(&scribble(h, &mut r, 6), Style::ALL[i as usize / 12 % 10]) };
        let mut d = d;
        if i % 3 == 0 {
            // As people leave them: a gun and a pair of side mounts forgotten, and too simple a computer.
            let side = |m: &str| m.starts_with("port1") || m.starts_with("starboard1");
            d.outside.retain(|o| o.mount != "top1" && !side(&o.mount));
            d.inside.iter_mut().filter(|p| p.part.starts_with("computer_")).for_each(|p| p.part = "computer_s".into());
            d.main = None;
            if !d.check().buildable() {
                continue;
            }
        }
        for (k, code) in codes_.iter().enumerate() {
            let Some(m) = mend(&d, code, &[]) else { continue };
            did[k] += 1;
            assert!(m.design.check().buildable() && m.design != d, "{code}: {}", m.what);
            assert!(codes(&m.design).iter().all(|c| codes(&d).contains(c)), "{code}: {}\n{}", m.what, describe(&m.design));
            assert!(m.what.ends_with('.') && m.what.chars().next().unwrap().is_uppercase() && m.what.len() < 200, "{}", m.what);
        }
    }
    println!("{:?}", codes_.iter().zip(&did).collect::<Vec<_>>());
    assert!(did.iter().filter(|n| **n > 0).count() >= codes_.len() - 1, "{did:?}");
    assert!(mend(&Design::new("Empty", "destroyer_lark"), "nonsense", &[]).is_none());
}
#[test]
fn every_yard_habit_is_for_a_real_hull_and_draws_a_sound_ship() {
    let all: Vec<Habit> = serde_json::from_str(include_str!("../../../data/yard.json")).unwrap();
    for (i, h) in all.iter().enumerate() {
        assert!(catalog().hull(&h.hull).is_some() && (0.5..=1.6).contains(&h.speed) && (0.5..=1.6).contains(&h.shield));
        assert!(all[..i].iter().all(|o| (&o.hull, o.style) != (&h.hull, h.style)), "{} twice", h.hull);
        let d = draft(&h.hull, h.style, &[], i as u64);
        assert!(codes(&d).is_empty(), "{}", describe(&d));
    }
}
#[test]
fn the_natural_style_always_suits() {
    for h in &catalog().hulls {
        assert_eq!(Style::suits(h.class).contains(&Style::natural(h.class)), true, "{}", h.id);
    }
}

#[test]
fn a_mend_is_worth_taking() {
    // Review 3, R6: "Shield strength goes from 614 to 623" is not worth an evening.
    let mut seen = [0; 3];
    for h in ["corvette_wren", "bomber_anvil", "destroyer_lark", "destroyer_shrike", "cruiser_bastion", "carrier_rookery"] {
        for (k, s) in Style::suits(catalog().hull(h).unwrap().class).iter().enumerate() {
            let d = draft(h, *s, &[], k as u64);
            let was = d.check().stats;
            for (i, code) in ["core", "power", "dry", "side:0", "side:3", "fire"].iter().enumerate() {
                let Some(m) = mend(&d, code, &[]) else { continue };
                let now = m.design.check().stats;
                match i {
                    0 => assert!(now.shield >= was.shield * 1.1, "{h} {s:?}: {}", m.what),
                    1 => assert!(now.power_made >= was.power_made * 1.1, "{h} {s:?}: {}", m.what),
                    2 => assert!(now.ammo_fed >= was.ammo_fed * 1.1 || m.what.contains("save ammo"), "{h} {s:?}: {}", m.what),
                    5 => assert!(now.repair >= was.repair * 1.1, "{h} {s:?}: {}", m.what),
                    _ => {
                        // A repair bay may answer a failed shield only when it says why.
                        assert!(!m.what.contains("repair bay") || m.what.contains("Its shield is as strong as") || m.what.contains("Take out"), "{}", m.what);
                        assert!(!m.what.contains("Shield strength goes") || now.shield >= was.shield * 1.1, "{}", m.what);
                    }
                }
                seen[(i / 2).min(2)] += 1;
            }
        }
    }
    assert!(seen.iter().all(|n| *n > 0), "{seen:?}");
}
