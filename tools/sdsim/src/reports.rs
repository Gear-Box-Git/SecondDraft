//! Battle reports as a player reads them, and a check that their advice is worth taking.
use crate::balance::{squad, ENVS};
use sd_core::battle::{self, *};
use sd_core::design::Design;
use sd_core::rng::Rng;

pub const HELP: &str = "sdsim reports [--n 40] [--seed 1] [--scrap 4500]   battle reports as a player reads them, over mixed squads and places
sdsim advice [--n 120] [--seed 1] [--again 12] [--finished] [--ideas core,plate,racks]   takes each piece of advice, fights the battle again with other dice, and counts";

pub fn setup(k: u64, seed: u64, scrap: f64) -> Setup {
    let mut r = Rng::new(seed * 7_000_003 + k).fork(77);
    let mut mk = || loop {
        let v: Vec<Design> = squad(scrap, &mut r).into_iter().map(|q| q.2).collect();
        if !v.is_empty() {
            break v;
        }
    };
    let (a, b) = (mk(), mk());
    let mut s = crate::balance::battle(&a, &b, seed * 1000 + k, ENVS[k as usize % 6].1);
    if k % 7 == 3 && ENVS[k as usize % 6].1 != Env::Clear {
        s.ambush = Some((k / 7 % 2) as u8);
    }
    s
}
fn parts(d: &Design) -> String {
    let mut v: Vec<(String, usize)> = vec![];
    for p in d.outside.iter().map(|o| &o.part).chain(d.inside.iter().map(|p| &p.part)) {
        match v.iter_mut().find(|x| x.0 == *p) {
            Some(x) => x.1 += 1,
            None => v.push((p.clone(), 1)),
        }
    }
    v.iter().map(|(p, n)| if *n > 1 { format!("{n} {p}") } else { p.clone() }).collect::<Vec<_>>().join(", ")
}
pub fn show(s: &Setup, r: &Record) {
    println!("==== {:?}{} | {:?} ({}) after {:.0} s", s.env, s.ambush.map_or(String::new(), |a| format!(", ambush by side {a}")), r.outcome.verdict, r.outcome.how, r.outcome.ticks as f32 / 20.0);
    for (i, o) in r.outcome.ships.iter().enumerate() {
        let (sd, k) = r.ships[i];
        let x = &s.sides[sd as usize].ships[k as usize];
        println!("  side {sd} #{} {} ({}) {:?} hull {:.0}% ammo {:.0}% dealt {:.0} taken {:.0} hits {}/{} kills {}", o.id, x.name, x.design.hull, o.state, o.condition.hull * 100.0, o.condition.ammo * 100.0, o.damage_dealt, o.damage_taken, o.hits, o.shots, o.kills);
        if std::env::var("PARTS").is_ok() {
            println!("        {}", parts(&x.design));
        }
    }
    for m in &r.moments {
        println!("  {:5.1}s {} | {}", m.tick as f32 / 20.0, m.title, m.detail);
        for c in &m.chain {
            println!("            - {c}");
        }
    }
    for a in &r.advice {
        println!("  * for #{}: {} >> {}", a.ship, a.text, a.fix);
    }
}
fn num(a: &[String], k: &str, or: u64) -> u64 {
    a.iter().position(|x| x == k).and_then(|i| a.get(i + 1)).and_then(|v| v.parse().ok()).unwrap_or(or)
}
pub fn run(a: &[String]) {
    let (n, seed, scrap) = (num(a, "--n", 40), num(a, "--seed", 1), num(a, "--scrap", 4500));
    for k in 0..n {
        let s = setup(k, seed, scrap as f64);
        show(&s, &battle::run(&s));
    }
}

/// What people leave out: a ship as a player might draw it on a second evening.
fn roughen(d: &mut Design, r: &mut Rng) {
    use sd_core::catalog::*;
    let c = catalog();
    let kind = |p: &str| c.inside(p).map(|p| p.kind);
    for _ in 0..2 {
        match r.below(8) {
            0 => {
                // No spare computer.
                if let Some(m) = d.best_computer(|_| true) {
                    let keep = d.inside[m].clone();
                    d.inside.retain(|p| *p == keep || kind(&p.part) != Some(InsideKind::Computer));
                }
            }
            1 => d.inside.iter_mut().filter(|p| p.part == "computer_l" || p.part == "computer_m").for_each(|p| p.part = "computer_s".into()),
            2 => d.inside.retain(|p| kind(&p.part) != Some(InsideKind::Repair)),
            3 => {
                if let Some(i) = d.inside.iter().position(|p| kind(&p.part) == Some(InsideKind::ShieldCore)) {
                    d.inside.remove(i);
                }
            }
            4 => {
                if let Some(i) = d.inside.iter().rposition(|p| kind(&p.part) == Some(InsideKind::Generator)) {
                    d.inside.remove(i);
                }
            }
            5 => {
                if let Some(i) = d.inside.iter().rposition(|p| kind(&p.part) == Some(InsideKind::Ammo)) {
                    d.inside.remove(i);
                }
            }
            6 => {
                // A mount or two forgotten.
                let n = d.outside.len();
                if n > 2 {
                    d.outside.remove(r.below(n));
                    d.outside.remove(r.below(n - 1));
                }
            }
            _ => d.outside.iter_mut().for_each(|o| {
                let small = o.part.replace("_l", "_m");
                if c.outside(&small).is_some() {
                    o.part = small;
                }
            }),
        }
        d.main = None;
    }
}
pub fn advice(a: &[String]) {
    let (n, seed, scrap, again) = (num(a, "--n", 120), num(a, "--seed", 1), num(a, "--scrap", 3600), num(a, "--again", 12) as usize);
    let finished = a.iter().any(|x| x == "--finished");
    let mut rows: Vec<(String, Vec<f64>, Vec<f64>, usize)> = vec![];
    let mut said = 0;
    for k in 0..n {
        let mut s = setup(k, seed, scrap as f64);
        if !finished {
            let mut r = Rng::new(seed * 31 + k).fork(5);
            s.sides.iter_mut().flat_map(|s| &mut s.ships).for_each(|x| {
                let was = x.design.clone();
                roughen(&mut x.design, &mut r);
                if !x.design.check().buildable() {
                    x.design = was;
                }
            });
        }
        let mut r = battle::run(&s);
        if let Some(i) = a.iter().position(|x| x == "--ideas") {
            // Not what the report says, but each of these changes, to one ship of each side.
            let words = a.get(i + 1).cloned().unwrap_or_default();
            r.advice = words.split(',').flat_map(|w| s.sides.iter().map(move |x| (w, x))).map(|(w, x)| battle::Advice { ship: x.ships[k as usize % x.ships.len()].id, code: w.into(), ..Default::default() }).collect();
        }
        for a in &r.advice {
            said += 1;
            let kind = a.code.split(':').next().unwrap().to_string();
            let i = rows.iter().position(|r| r.0 == kind).unwrap_or_else(|| {
                rows.push((kind, vec![], vec![], 0));
                rows.len() - 1
            });
            let Some(d) = battle::follow(&r, a, &[]) else {
                rows[i].3 += 1;
                continue;
            };
            let mut t = s.clone();
            let side = s.sides.iter().position(|x| x.ships.iter().any(|x| x.id == a.ship)).unwrap();
            let x = t.sides[side].ships.iter_mut().find(|x| x.id == a.ship).unwrap();
            rows[i].2.push(100.0 * (d.check().stats.scrap as f64 / x.design.check().stats.scrap as f64 - 1.0));
            x.design = d;
            let score = |s: &Setup| {
                let mut s = s.clone();
                let out = crate::balance::many(again, |q| {
                    let mut z = s.clone();
                    z.seed = 9_000 + k * 100 + q as u64;
                    z
                });
                s.sides[0].ships.clear();
                let y = out.iter().map(|o| o.y).sum::<f64>() / again as f64;
                if side == 0 { y } else { 1.0 - y }
            };
            let gain = score(&t) - score(&s);
            rows[i].1.push(100.0 * gain);
        }
    }
    rows.sort_by_key(|r| std::cmp::Reverse(r.1.len()));
    let all = ("all".to_string(), rows.iter().flat_map(|r| r.1.clone()).collect(), rows.iter().flat_map(|r| r.2.clone()).collect(), rows.iter().map(|r| r.3).sum());
    rows.push(all);
    let mean = |v: &[f64]| v.iter().sum::<f64>() / v.len().max(1) as f64;
    println!("**Advice taken.** {n} battles between {} squads of {scrap} scrap, {said} pieces of advice. Each change to a drawing was made, by itself, and the battle fought again {again} times before and after. \"Helped\" is the change in the chance to win, in points.\n", if finished { "finished" } else { "half-finished" });
    let out: Vec<Vec<String>> = rows.iter().map(|r| {
        let m = mean(&r.1);
        let sd = (r.1.iter().map(|x| (x - m).powi(2)).sum::<f64>() / (r.1.len().max(2) - 1) as f64).sqrt();
        vec![r.0.clone(), format!("{}", r.1.len()), format!("{m:+.1} ± {:.1}", 1.96 * sd / (r.1.len().max(1) as f64).sqrt()), format!("{:+.1}%", mean(&r.2)), format!("{}", r.3)]
    }).collect();
    crate::balance::show(&["fault", "changes tried", "helped", "ship dearer by", "about flying, not tried"], &out);
}
