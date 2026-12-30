//! Slow trials that pit drafts against each other. Not run by default:
//! `HULL=destroyer_lark SEEDS=6 SHIPS=1 cargo test --release -p sd_core style_table -- --ignored --nocapture`
use super::*;
use crate::battle::*;
use crate::catalog::Size;

fn env<T: std::str::FromStr>(k: &str, or: T) -> T {
    std::env::var(k).ok().and_then(|v| v.parse().ok()).unwrap_or(or)
}
fn side(faction: Faction, first: u32, ships: Vec<Design>) -> Side {
    Side { faction, name: "T".into(), ships: ships.into_iter().enumerate().map(|(i, design)| ShipSetup { id: first + i as u32, name: design.name.clone(), design, condition: None, traits: vec![] }).collect() }
}
/// 1 for the first fleet winning, 0 for losing, and in a draw the share of hull each kept.
pub(super) fn fight(a: Vec<Design>, b: Vec<Design>, seed: u64) -> (f32, bool, u32) {
    let swap = seed % 2 == 1;
    let (x, y) = if swap { (b, a) } else { (a, b) };
    let r = run(&Setup { rules: RULES_VERSION, seed, env: Env::Clear, sides: [side(Faction::Halyard, 0, x), side(Faction::Ember, 100, y)], ambush: None, base: None, withdraw: vec![] });
    let (v, drawn) = match r.outcome.verdict {
        Verdict::Side0 => (1.0, false),
        Verdict::Side1 => (0.0, false),
        Verdict::Draw => {
            let left = |s: u8| r.outcome.ships.iter().filter(|o| o.side == s && o.state != ShipState::Wreck).map(|o| o.condition.hull).sum::<f32>();
            let (p, q) = (left(0), left(1));
            (if p + q > 0.0 { p / (p + q) } else { 0.5 }, true)
        }
    };
    (if swap { 1.0 - v } else { v }, drawn, r.outcome.ticks / TICKS_PER_SEC)
}
#[test]
#[ignore]
fn style_table() {
    let hull = env("HULL", "destroyer_lark".to_string());
    let (seeds, ships) = (env("SEEDS", 6u64), env("SHIPS", 1usize));
    let styles = Style::FIGHTING;
    let (mut draws, mut secs, mut n) = (0, 0, 0);
    print!("{:12}", hull.split('_').nth(1).unwrap_or(""));
    for s in styles {
        print!("{:>7}", &s.name()[..6]);
    }
    println!("    all");
    let mut score = vec![vec![0.5f32; styles.len()]; styles.len()];
    for i in 0..styles.len() {
        for j in 0..i {
            let mut sum = 0.0;
            for k in 0..seeds {
                let fleet = |s: Style, salt: u64| (0..ships).map(|m| draft(&hull, s, &[], k * 31 + m as u64 * 7 + salt)).collect::<Vec<_>>();
                let (v, d, t) = fight(fleet(styles[i], 0), fleet(styles[j], 500), k + 1);
                sum += v;
                draws += d as i32;
                secs += t;
                n += 1;
            }
            score[i][j] = sum / seeds as f32;
            score[j][i] = 1.0 - score[i][j];
        }
    }
    for i in 0..styles.len() {
        print!("{:12}", styles[i].name());
        for j in 0..styles.len() {
            print!("{:7.0}", score[i][j] * 100.0);
        }
        println!("{:7.0}", (score[i].iter().sum::<f32>() - 0.5) / (styles.len() - 1) as f32 * 100.0);
    }
    println!("draws {}%, average {} s", draws * 100 / n, secs / n as u32);
}
/// Does an answer beat what it was drawn against more often than an ordinary ship does?
#[test]
#[ignore]
fn counter_table() {
    let hull = env("HULL", "destroyer_lark".to_string());
    let (seeds, ships) = (env("SEEDS", 8u64), env("SHIPS", 1usize));
    for s in Style::FIGHTING {
        let (mut plain, mut answer, mut tried, mut whys) = (0.0, 0.0, 0.0, vec![]);
        for k in 0..seeds {
            let theirs: Vec<Design> = (0..ships).map(|m| draft(&hull, s, &[], k * 31 + m as u64 * 7)).collect();
            plain += fight((0..ships).map(|m| draft(&hull, Style::Balanced, &[], k * 17 + m as u64 + 900)).collect(), theirs.clone(), k + 1).0;
            let c: Vec<Drafted> = (0..ships).map(|m| counter(&theirs, &hull, &[], k * 17 + m as u64)).collect();
            whys.push(c[0].why.clone());
            answer += fight(c.into_iter().map(|c| c.design).collect(), theirs.clone(), k + 1).0;
            tried += fight((0..ships).map(|m| counter_tried(&theirs, &hull, &[], k * 17 + m as u64, 3).design).collect(), theirs, k + 1).0;
        }
        whys.sort();
        whys.dedup();
        println!("{:12} balanced {:3.0}%  counter {:3.0}%  tried {:3.0}%  {}", s.name(), plain / seeds as f32 * 100.0, answer / seeds as f32 * 100.0, tried / seeds as f32 * 100.0, whys.join(" | "));
    }
}
#[test]
#[ignore]
fn foreman_table() {
    let hull = env("HULL", "destroyer_lark".to_string());
    let seeds = env("SEEDS", 20u64);
    let (mut sum, mut n) = (0.0, 0.0);
    for s in stock_designs().iter().filter(|s| s.design.hull == hull || hull == "all") {
        let mut v = 0.0;
        for k in 0..seeds {
            let mut d = s.design.clone();
            if k % 2 == 0 {
                // A player's version is rarely finished: a third of the rooms are missing.
                d.inside = d.inside.iter().enumerate().filter(|(i, _)| *i < 8 || i % 3 != 0).map(|(_, p)| p.clone()).collect();
                d.main = None;
            }
            v += fight(vec![foreman(std::slice::from_ref(&d), &[], k).design], vec![d], k + 1).0;
        }
        println!("{:16} Foreman's version wins {:3.0}%  {}", s.id, v / seeds as f32 * 100.0, foreman(std::slice::from_ref(&s.design), &[], 0).why);
        sum += v / seeds as f32;
        n += 1.0;
    }
    println!("average {:.0}%", sum / n * 100.0);
}
/// Which way of moving suits each style's ships, against a mixed field.
#[test]
#[ignore]
fn movement_table() {
    use crate::design::*;
    let hull = env("HULL", "destroyer_lark".to_string());
    let seeds = env("SEEDS", 14u64);
    let moves = [None, Some(Move::CloseIn), Some(Move::HoldRange), Some(Move::KeepAway), Some(Move::Flank), Some(Move::GetAbove), Some(Move::GetBelow)];
    println!("{:12}   own close  hold  keep flank above below", "");
    for s in Style::FIGHTING {
        print!("{:12}", s.name());
        for m in moves {
            let mut sum = 0.0;
            for k in 0..seeds {
                let mut d = draft(&hull, s, &[], k);
                if let Some(m) = m {
                    d.orders = Orders::all(Order { movement: m, target: Target::Nearest, fire: Fire::FireAll });
                }
                sum += fight(vec![d], vec![draft(&hull, Style::FIGHTING[k as usize % 7], &[], k + 900)], k + 1).0;
            }
            print!("{:6.0}", sum / seeds as f32 * 100.0);
        }
        println!();
    }
}
/// What more or less of one thing does to a style's chances.
#[test]
#[ignore]
fn mix_table() {
    let id = env("HULL", "destroyer_lark".to_string());
    let hull = catalog().hull(&id).unwrap();
    let seeds = env("SEEDS", 28u64);
    type Change = fn(&mut Plan);
    let changes: [(&str, Change); 13] = [
        ("as is", |_| {}),
        ("ammo-", |p| p.ammo *= 0.6),
        ("ammo+", |p| p.ammo *= 1.6),
        ("shield-", |p| p.shield *= 0.5),
        ("shield+", |p| p.shield *= 1.7),
        ("speed-", |p| p.speed *= 0.65),
        ("speed+", |p| p.speed *= 1.4),
        ("repair-", |p| p.repair *= 0.3),
        ("repair+", |p| p.repair *= 2.5),
        ("batt+", |p| p.battery += 0.4),
        ("fuel-", |p| p.fuel *= 0.5),
        ("fill75", |p| p.fill = 0.75),
        ("comp M", |p| p.computer = vec![Size::M]),
    ];
    print!("{:12}", "");
    for c in &changes {
        print!("{:>8}", c.0);
    }
    println!();
    for s in Style::FIGHTING {
        print!("{:12}", s.name());
        for (_, c) in &changes {
            let mut sum = 0.0;
            for k in 0..seeds {
                let mut p = Plan::new(hull, s);
                p.vary(&mut Rng::new(k));
                c(&mut p);
                let mut d = build(hull, &p, &[], Rng::new(k));
                d.orders = plan::orders(s, k as usize, &d);
                sum += fight(vec![d], vec![draft(&id, Style::FIGHTING[k as usize % 7], &[], k + 900)], k + 1).0;
            }
            print!("{:8.0}", sum / seeds as f32 * 100.0);
        }
        println!();
    }
}
/// What different things on the mounts do for one style's chances.
#[test]
#[ignore]
fn mount_table() {
    use crate::catalog::OutsideKind::*;
    let id = env("HULL", "destroyer_lark".to_string());
    let hull = catalog().hull(&id).unwrap();
    let seeds = env("SEEDS", 28u64);
    let tops: [&[plan::Role]; 7] = [&[Gun], &[Gun, Gun, Pd, Gun], &[Gun, Gun, Pd, Pd], &[Beam], &[Gun, Beam, Beam, Gun], &[Gun, Gun, Sensor, Gun], &[Gun, Gun, Armour, Gun]];
    let sides: [&[plan::Role]; 7] = [&[Emitter, Armour, Booster], &[Emitter, Armour, Armour], &[Emitter, Armour, Emitter], &[Emitter, Missile, Missile], &[Emitter, Missile, Booster], &[Emitter, Armour, Missile], &[Armour, Booster, Missile]];
    print!("{:38}", id);
    for s in sides {
        print!("{:>9}", s.iter().map(|r| format!("{r:?}")[..2].to_string()).collect::<Vec<_>>().join("+"));
    }
    println!();
    for t in tops {
        print!("{:38}", format!("{t:?}"));
        for s in sides {
            let mut sum = 0.0;
            for k in 0..seeds {
                let mut p = Plan::new(hull, Style::Balanced);
                p.vary(&mut Rng::new(k));
                (p.top, p.side) = (t.to_vec(), s.to_vec());
                let mut d = build(hull, &p, &[], Rng::new(k));
                d.orders = plan::orders(Style::Balanced, k as usize, &d);
                sum += fight(vec![d], vec![draft(&id, Style::FIGHTING[k as usize % 7], &[], k + 900)], k + 1).0;
            }
            print!("{:9.0}", sum / seeds as f32 * 100.0);
        }
        println!();
    }
}
#[test]
#[ignore]
fn how_long() {
    for h in ["corvette_wren", "destroyer_lark", "cruiser_bastion", "carrier_rookery"] {
        let t = std::time::Instant::now();
        for k in 0..40 {
            draft(h, Style::Balanced, &[], k);
        }
        println!("{h} {:.1} ms a draft", t.elapsed().as_secs_f32() * 25.0);
    }
}
/// One change at a time to the style that needs it: `STYLE=6`.
#[test]
#[ignore]
fn why_weak() {
    use crate::catalog::OutsideKind::*;
    let id = env("HULL", "destroyer_lark".to_string());
    let hull = catalog().hull(&id).unwrap();
    let style = Style::ALL[env("STYLE", 6usize)];
    let seeds = env("SEEDS", 28u64);
    type Change = fn(&mut Plan, &Plan);
    let changes: [(&str, Change); 7] = [
        ("as is", |_, _| {}),
        ("power list", |p, b| p.power = b.power),
        ("top", |p, b| p.top = b.top.clone()),
        ("side", |p, b| p.side = b.side.clone()),
        ("all guns", |p, _| p.top = vec![Gun]),
        ("guns and beams", |p, _| p.top = vec![Gun, Beam, Beam]),
        ("mix", |p, b| (p.speed, p.shield, p.ammo) = (b.speed, b.shield, b.ammo)),
    ];
    for (name, c) in changes {
        let mut sum = 0.0;
        for k in 0..seeds {
            let mut p = Plan::new(hull, style);
            c(&mut p, &Plan::new(hull, Style::Balanced));
            p.vary(&mut Rng::new(k));
            let mut d = build(hull, &p, &[], Rng::new(k));
            d.orders = plan::orders(style, k as usize, &d);
            sum += fight(vec![d], vec![draft(&id, Style::FIGHTING[k as usize % 7], &[], k + 900)], k + 1).0;
        }
        println!("{name:16} {:3.0}", sum / seeds as f32 * 100.0);
    }
}
