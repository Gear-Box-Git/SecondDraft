//! Battle commands: watch one fight as text, or fight thousands and count.
use sd_core::battle::{self, samples, *};
use sd_core::design::Design;
use std::time::Instant;

pub const HELP: &str = "sdsim duel A B [seed] [env] [--track] [--events] [--ambush] [--base] [--json=file]   one battle; A and B are sample names joined with +, e.g. lark+wren
sdsim mass mirror|samples|families|computers|orders|sizes|places|raids|random|speed [n] [env]   many battles, as tables";

fn env_of(s: &str) -> Env {
    match s {
        "dust" => Env::Dust,
        "rocks" => Env::Rocks,
        "ice" => Env::Ice,
        "giant" => Env::Giant,
        "wreckfield" => Env::Wreckfield,
        _ => Env::Clear,
    }
}
/// `lark+wren:computer_m=computer_s,gun_s=pd_s` : samples, with parts swapped if asked.
fn fleet(s: &str) -> Vec<Design> {
    s.split('+')
        .filter_map(|x| {
            let (name, swaps) = x.split_once(':').unwrap_or((x, ""));
            let mut d = samples::get(name)?;
            for w in swaps.split(',').filter_map(|w| w.split_once('=')) {
                d.inside.iter_mut().filter(|p| p.part == w.0).for_each(|p| p.part = w.1.into());
                d.outside.iter_mut().filter(|p| p.part == w.0).for_each(|p| p.part = w.1.into());
            }
            Some(d)
        })
        .collect()
}
pub fn duel(args: &[String]) {
    let pos: Vec<&str> = args.iter().filter(|a| !a.starts_with("--")).map(|s| s.as_str()).collect();
    let flag = |f: &str| args.iter().any(|a| a == f);
    let (a, b) = (pos.first().copied().unwrap_or("lark"), pos.get(1).copied().unwrap_or("lark"));
    let seed = pos.get(2).and_then(|s| s.parse().ok()).unwrap_or(1);
    let mut s = samples::setup(seed, env_of(pos.get(3).copied().unwrap_or("clear")), &[], &[]);
    s.sides = [samples::side_of(Faction::Halyard, 1, fleet(a)), samples::side_of(Faction::Ember, 101, fleet(b))];
    if flag("--ambush") {
        s.ambush = Some(0);
    }
    if flag("--base") {
        s.base = Some(BaseSetup { name: "Foundry".into(), walls: 1.0, guns: vec![1.0; 5], tier: 2 });
        if b == "none" {
            s.sides[1].ships.clear();
        }
    }
    let t = Instant::now();
    let r = battle::run(&s);
    let ms = t.elapsed().as_secs_f64() * 1000.0;
    println!("{:?} ({}) after {:.1} s; {ms:.1} ms to work out; {} shots, {} events, hash {:016x}", r.outcome.verdict, r.outcome.how, r.outcome.ticks as f32 / 20.0, r.shots.len(), r.events.len(), r.hash);
    for (i, o) in r.outcome.ships.iter().enumerate() {
        let (sd, k) = r.ships[i];
        let x = &s.sides[sd as usize].ships[k as usize];
        println!("  {i:2} side {sd} {:<16} {:<11} {:?} hull {:.0}% ammo {:.0}% fuel {:.0}% dealt {:.0} taken {:.0} shots {} hits {} kills {}", x.name, x.design.name, o.state, o.condition.hull * 100.0, o.condition.ammo * 100.0, o.condition.fuel * 100.0, o.damage_dealt, o.damage_taken, o.shots, o.hits, o.kills);
    }
    if let Some(b) = &r.outcome.base {
        println!("  base walls {:.0}% guns {:?}", b.walls * 100.0, b.guns);
    }
    if let Some(f) = args.iter().find_map(|a| a.strip_prefix("--json=")) {
        let j = serde_json::to_string(&r).unwrap();
        println!("  {:.1} MB of JSON in {f}", j.len() as f32 / 1e6);
        std::fs::write(f, j).expect("could not write the file");
    }
    if flag("--track") {
        for f in r.frames.iter().enumerate().step_by(30) {
            print!("{:5.1}", f.0 as f32 / 10.0);
            for x in f.1.ships.iter().take(6) {
                print!(" | {:4.0} {:4.0} {:4.0} y{:4.0} h{:3.0} s{:2.0}/{:2.0}/{:2.0}/{:2.0}", x.pos.x, x.pos.y, x.pos.z, x.yaw * 57.3, x.hull * 100.0, x.shield[0] * 99.0, x.shield[1] * 99.0, x.shield[2] * 99.0, x.shield[3] * 99.0);
            }
            println!();
        }
    }
    if flag("--events") {
        for e in &r.events {
            println!("  {:5.1} #{:<4} ship {:3} by {:3} <- {:?}  {}", e.tick as f32 / 20.0, e.id, e.ship, e.by, e.cause, short(&e.what));
        }
    }
    for m in &r.moments {
        println!("  {:5.1}s [{:.2}] {} | {}", m.tick as f32 / 20.0, m.weight, m.title, m.detail);
        for c in &m.chain {
            println!("            - {c}");
        }
    }
    for a in &r.advice {
        println!("  advice for {}: {} {}", a.ship, a.text, a.fix);
    }
}
fn short(w: &What) -> String {
    let mut s = format!("{w:?}");
    s.truncate(110);
    s
}
// ---- many battles ----------------------------------------------------------------------------
struct Row {
    win: Verdict,
    time: f32,
    how: String,
    /// Causes of the ships lost, and what stopped working first.
    lost: Vec<String>,
    first: f32,
    moments: usize,
    frac: f32,
}
/// Fights every setup, on three threads. Only this tool uses threads; the rules never do.
fn fight(all: Vec<Setup>) -> Vec<Row> {
    let n = all.len();
    let next = std::sync::atomic::AtomicUsize::new(0);
    let out = std::sync::Mutex::new((0..n).map(|_| None).collect::<Vec<Option<Row>>>());
    std::thread::scope(|sc| {
        for _ in 0..3 {
            sc.spawn(|| loop {
                let i = next.fetch_add(1, std::sync::atomic::Ordering::Relaxed);
                if i >= n {
                    break;
                }
                let r = battle::run(&all[i]);
                let row = row_of(&r);
                out.lock().unwrap()[i] = Some(row);
            });
        }
    });
    out.into_inner().unwrap().into_iter().map(|r| r.unwrap()).collect()
}
fn row_of(r: &Record) -> Row {
    let mut lost = vec![];
    let mut first = 999.0f32;
    for e in &r.events {
        match &e.what {
            What::ShipLost { how } => {
                lost.push(how.clone());
                first = first.min(e.tick as f32 / 20.0);
            }
            What::Drifting => lost.push("adrift, no computer".into()),
            _ => {}
        }
    }
    let left = |s: u8| {
        let v: Vec<f32> = r.outcome.ships.iter().filter(|x| x.side == s).map(|x| if x.state == ShipState::Wreck { 0.0 } else { x.condition.hull }).collect();
        v.iter().sum::<f32>() / v.len().max(1) as f32
    };
    Row { win: r.outcome.verdict, time: r.outcome.ticks as f32 / 20.0, how: r.outcome.how.clone(), lost, first, moments: r.moments.len(), frac: left(0) - left(1) }
}
fn pct(v: &mut [f32], p: f32) -> f32 {
    v.sort_by(|a, b| a.partial_cmp(b).unwrap());
    if v.is_empty() { 0.0 } else { v[((v.len() - 1) as f32 * p) as usize] }
}
fn swap(mut s: Setup) -> Setup {
    s.sides.swap(0, 1);
    s
}
fn versus(a: &[Design], b: &[Design], n: usize, env: Env) -> Vec<Setup> {
    (0..n)
        .map(|k| {
            let s = Setup {
                rules: RULES_VERSION, seed: 1000 + k as u64, env,
                sides: [samples::side_of(Faction::Halyard, 1, a.to_vec()), samples::side_of(Faction::Ember, 101, b.to_vec())],
                ambush: None, base: None, withdraw: vec![],
            };
            if k % 2 == 1 { swap(s) } else { s }
        })
        .collect()
}
/// Share of wins for the first fleet, counting the swapped halves correctly; draws count half.
fn share(rows: &[Row]) -> f32 {
    let mut w = 0.0;
    for (k, r) in rows.iter().enumerate() {
        w += match (r.win, k % 2) {
            (Verdict::Draw, _) => 0.5,
            (Verdict::Side0, 0) | (Verdict::Side1, 1) => 1.0,
            _ => 0.0,
        };
    }
    100.0 * w / rows.len().max(1) as f32
}
/// As many copies as the budget allows (at least one, at most six).
fn budget(d: &Design, scrap: f32) -> Vec<Design> {
    let n = (scrap / d.check().stats.scrap as f32).round().clamp(1.0, 6.0) as usize;
    vec![d.clone(); n]
}
fn table(names: &[&str], ds: &[Vec<Design>], n: usize, env: Env) {
    let mut all = vec![];
    let mut at = vec![];
    for i in 0..ds.len() {
        for j in i + 1..ds.len() {
            at.push((i, j));
            all.extend(versus(&ds[i], &ds[j], n, env));
        }
    }
    let rows = fight(all);
    let mut m = vec![vec![f32::NAN; ds.len()]; ds.len()];
    let mut len = vec![vec![0.0; ds.len()]; ds.len()];
    for (k, (i, j)) in at.iter().enumerate() {
        let r = &rows[k * n..(k + 1) * n];
        m[*i][*j] = share(r);
        m[*j][*i] = 100.0 - m[*i][*j];
        let t = r.iter().map(|r| r.time).sum::<f32>() / n as f32;
        len[*i][*j] = t;
        len[*j][*i] = t;
    }
    print!("{:<12}", "win % of row");
    for x in names {
        print!("{:>9.8}", x);
    }
    println!("{:>9}{:>9}", "mean", "seconds");
    for i in 0..ds.len() {
        print!("{:<12}", format!("{} x{}", names[i], ds[i].len()));
        let (mut s, mut c, mut t) = (0.0, 0.0, 0.0);
        for j in 0..ds.len() {
            if i == j {
                print!("{:>9}", "-");
            } else {
                print!("{:>9.0}", m[i][j]);
                s += m[i][j];
                t += len[i][j];
                c += 1.0;
            }
        }
        println!("{:>9.0}{:>9.0}", s / c, t / c);
    }
}
fn refit(base: &str, outside: &[(&str, &str)], swap_in: &[(&str, &str)]) -> Design {
    let mut d = samples::get(base).unwrap();
    for (m, p) in outside {
        d.outside.retain(|o| o.mount != *m);
        if !p.is_empty() {
            d.outside.push(sd_core::design::Mounted { mount: m.to_string(), part: p.to_string() });
        }
    }
    for p in &mut d.inside {
        if let Some((_, to)) = swap_in.iter().find(|(from, _)| *from == p.part) {
            p.part = to.to_string();
        }
    }
    d
}
/// The same destroyer with different weapons.
fn families() -> Vec<(&'static str, Design)> {
    let no_ammo = [("ammo_m", "battery_m"), ("ammo_s", "battery_s")];
    let plate = [("port2", "armour_s"), ("starboard2", "armour_s")];
    let mut guns = refit("lark", &plate, &[]);
    guns.name = "guns".into();
    let mut rail = refit("lark", &plate, &[]);
    rail = with(rail, &[("top1", "rail_l"), ("top2", "rail_m"), ("bottom1", "rail_m")]);
    let beam = with(refit("lark", &plate, &no_ammo), &[("top1", "beam_l"), ("top2", "beam_m"), ("bottom1", "beam_m"), ("bottom2", "sensor_m")]);
    let miss = with(refit("lark", &[], &[]), &[("top1", "sensor_m"), ("top2", "pd_m"), ("bottom1", "gun_m"), ("port1", "missile_m"), ("starboard1", "missile_m")]);
    let torp = with(refit("lark", &[], &[]), &[("top1", "gun_m"), ("top2", "pd_m"), ("bottom1", "gun_m"), ("port2", "torpedo_m"), ("starboard2", "torpedo_m")]);
    vec![("guns", guns), ("rails", rail), ("beams", beam), ("missiles", miss), ("torpedoes", torp), ("mixed", samples::get("lark").unwrap())]
}
fn with(mut d: Design, m: &[(&str, &str)]) -> Design {
    for (m, p) in m {
        d.outside.retain(|o| o.mount != *m);
        d.outside.push(sd_core::design::Mounted { mount: m.to_string(), part: p.to_string() });
    }
    d
}
pub fn mass(args: &[String]) {
    let what = args.first().map(|s| s.as_str()).unwrap_or("mirror");
    let n: usize = args.get(1).and_then(|s| s.parse().ok()).unwrap_or(40);
    let env = env_of(args.get(2).map(|s| s.as_str()).unwrap_or("clear"));
    match what {
        "mirror" => {
            println!("{:<12}{:>6}{:>8}{:>8}{:>8}{:>8}{:>8}{:>9}{:>9}", "equal ships", "each", "time10", "time50", "time90", "timeout", "draws", "1st lost", "moments");
            for (name, d) in samples::all() {
                if name == "mule" {
                    continue;
                }
                for k in [1, 4] {
                    let rows = fight(versus(&vec![d.clone(); k], &vec![d.clone(); k], n, env));
                    let mut t: Vec<f32> = rows.iter().map(|r| r.time).collect();
                    let mut f: Vec<f32> = rows.iter().map(|r| r.first).collect();
                    let c = |f: &dyn Fn(&Row) -> bool| 100.0 * rows.iter().filter(|r| f(r)).count() as f32 / n as f32;
                    println!(
                        "{:<12}{:>6}{:>8.0}{:>8.0}{:>8.0}{:>7.0}%{:>7.0}%{:>9.0}{:>9.1}",
                        name, k, pct(&mut t, 0.1), pct(&mut t, 0.5), pct(&mut t, 0.9), c(&|r| r.how == "time"), c(&|r| r.win == Verdict::Draw), pct(&mut f, 0.5),
                        rows.iter().map(|r| r.moments).sum::<usize>() as f32 / n as f32
                    );
                }
            }
        }
        "samples" => {
            let s: Vec<_> = samples::all().into_iter().filter(|(n, _)| *n != "mule").collect();
            let names: Vec<&str> = s.iter().map(|x| x.0).collect();
            table(&names, &s.iter().map(|x| budget(&x.1, args.get(3).and_then(|s| s.parse().ok()).unwrap_or(6000.0))).collect::<Vec<_>>(), n, env);
        }
        "families" => {
            let s = families();
            let names: Vec<&str> = s.iter().map(|x| x.0).collect();
            for (n, d) in &s {
                let c = d.check();
                println!("{n:<10} scrap {} mass {:.0} power {:.0}/{:.0} firepower {:.0?} ok {}", c.stats.scrap, c.stats.mass, c.stats.power_used, c.stats.power_made, c.stats.firepower, c.buildable());
            }
            for k in [1, 4] {
                table(&names, &s.iter().map(|x| vec![x.1.clone(); k]).collect::<Vec<_>>(), n, env);
            }
        }
        "computers" => {
            let s = [
                ("small", refit("lark", &[], &[("computer_m", "computer_s")])),
                ("medium", refit("lark", &[], &[])),
                ("gunner", refit("lark", &[], &[("computer_m", "computer_gunner_m")])),
                ("pilot", refit("lark", &[], &[("computer_m", "computer_pilot_m")])),
                ("large", {
                    // A large one needs nine squares: it takes the place of the battery and a store.
                    let mut d = samples::get("lark").unwrap();
                    d.inside.retain(|p| p.part != "computer_m");
                    place_large(&mut d);
                    d
                }),
            ];
            for (n, d) in &s {
                let c = d.check();
                println!("{n:<10} scrap {} power {:.0}/{:.0} aim {} ok {}", c.stats.scrap, c.stats.power_used, c.stats.power_made, c.stats.aim, c.buildable());
            }
            let names: Vec<&str> = s.iter().map(|x| x.0).collect();
            for k in [1, 4] {
                table(&names, &s.iter().map(|x| vec![x.1.clone(); k]).collect::<Vec<_>>(), n, env);
            }
        }
        "sizes" => {
            // The same hull with small, medium or large weapons, same number of ships and then same scrap.
            let small = with(refit("lark", &[], &[]), &[("top1", "gun_s"), ("top2", "gun_s"), ("bottom1", "gun_s"), ("bottom2", "pd_s"), ("port2", "missile_s"), ("starboard2", "missile_s")]);
            let medium = with(refit("lark", &[], &[]), &[("top1", "gun_m"), ("bottom2", "pd_s")]);
            let s = [("small", small), ("medium", medium), ("large", samples::get("lark").unwrap())];
            let names: Vec<&str> = s.iter().map(|x| x.0).collect();
            for (n, d) in &s {
                let c = d.check();
                println!("{n:<10} scrap {} power {:.0} mass {:.0} firepower {:.0?}", c.stats.scrap, c.stats.power_used, c.stats.mass, c.stats.firepower);
            }
            table(&names, &s.iter().map(|x| vec![x.1.clone(); 4]).collect::<Vec<_>>(), n, env);
        }
        "orders" => {
            // The same fleet told to fly, aim and shoot in different ways.
            use sd_core::design::{Fire, Move, Order, Orders, Target};
            let base = samples::get("lark").unwrap();
            let told = |m, t, f| {
                let mut d = base.clone();
                d.orders = Orders::all(Order { movement: m, target: t, fire: f });
                d
            };
            let fleets = |s: &[(&'static str, Design)]| s.iter().map(|x| vec![x.1.clone(); 3]).collect::<Vec<_>>();
            let near = Target::Nearest;
            let moves = [("close_in", Move::CloseIn), ("hold", Move::HoldRange), ("keep_away", Move::KeepAway), ("flank", Move::Flank), ("above", Move::GetAbove), ("below", Move::GetBelow), ("escort", Move::Escort)].map(|(n, m)| (n, told(m, near, Fire::FireAll)));
            let aims = [("nearest", near), ("biggest", Target::Biggest), ("weakest", Target::Weakest), ("danger", Target::MostDangerous), ("fighters", Target::Fighters), ("leader", Target::SameAsLeader)].map(|(n, t)| (n, told(Move::HoldRange, t, Fire::FireAll)));
            let fires = [("fire_all", Fire::FireAll), ("save_ammo", Fire::SaveAmmo), ("guns", Fire::GunsOnly), ("missiles", Fire::MissilesOnly)].map(|(n, f)| (n, told(Move::HoldRange, near, f)));
            for s in [&moves[..], &aims[..], &fires[..]] {
                table(&s.iter().map(|x| x.0).collect::<Vec<_>>(), &fleets(s), n, env);
            }
        }
        "raids" => {
            // Different squads against bases of each size, with no ships defending.
            println!("{:<26}{:>6}{:>8}{:>8}{:>10}{:>10}", "squad", "tier", "wins", "time50", "hull left", "walls");
            for squad in ["anvil+anvil+lark", "kestrel+kestrel+lark", "lark+lark+lark", "bastion+wren+wren", "rookery+lark", "dart+dart+wren+wren"] {
                for tier in 1..=3u8 {
                    let all: Vec<Setup> = (0..n)
                        .map(|k| {
                            let mut s = samples::setup(k as u64, env, &[], &[]);
                            s.sides[0] = samples::side_of(Faction::Halyard, 1, fleet(squad));
                            s.base = Some(BaseSetup { name: "Foundry".into(), walls: 1.0, guns: vec![1.0; 2 + tier as usize * 2], tier });
                            s
                        })
                        .collect();
                    let left = std::sync::Mutex::new(0.0f32);
                    let rows: Vec<Row> = fight(all.clone());
                    for s in &all {
                        *left.lock().unwrap() += battle::run(s).outcome.base.unwrap().walls;
                    }
                    let mut t: Vec<f32> = rows.iter().map(|r| r.time).collect();
                    let wins = 100.0 * rows.iter().filter(|r| r.win == Verdict::Side0).count() as f32 / n as f32;
                    println!("{squad:<26}{tier:>6}{wins:>7.0}%{:>8.0}{:>9.0}%{:>9.0}%", pct(&mut t, 0.5), 100.0 * rows.iter().map(|r| r.frac).sum::<f32>() / n as f32, 100.0 * left.into_inner().unwrap() / n as f32);
                }
            }
        }
        "places" => {
            // What each place does to the length of a fight, and what surprise is worth.
            println!("{:<12}{:>8}{:>8}{:>10}{:>14}", "place", "time50", "draws", "moments", "ambusher wins");
            for (name, e) in [("clear", Env::Clear), ("dust", Env::Dust), ("rocks", Env::Rocks), ("ice", Env::Ice), ("giant", Env::Giant), ("wreckfield", Env::Wreckfield)] {
                let d = ["lark", "tern", "wren"].map(|n| samples::get(n).unwrap());
                let rows = fight(versus(&d, &d, n, e));
                let hidden = versus(&d, &d, n, e).into_iter().enumerate().map(|(k, mut s)| {
                    s.ambush = Some((k % 2) as u8);
                    s
                });
                let mut t: Vec<f32> = rows.iter().map(|r| r.time).collect();
                println!("{name:<12}{:>8.0}{:>7.0}%{:>10.1}{:>13.0}%", pct(&mut t, 0.5), 100.0 * rows.iter().filter(|r| r.win == Verdict::Draw).count() as f32 / n as f32, rows.iter().map(|r| r.moments).sum::<usize>() as f32 / n as f32, share(&fight(hidden.collect())));
            }
        }
        "random" => {
            let s = samples::all();
            let mut rng = sd_core::rng::Rng::new(77);
            let mut all = vec![];
            for k in 0..n {
                let mut pick = |cap: i32| {
                    let mut v = vec![];
                    let mut left = cap;
                    for _ in 0..12 {
                        let d = &s[rng.below(s.len())].1;
                        let c = d.check().stats.scrap;
                        if c <= left && v.len() < 6 {
                            left -= c;
                            v.push(d.clone());
                        }
                    }
                    if v.is_empty() { vec![s[0].1.clone()] } else { v }
                };
                let (a, b) = (pick(6500), pick(6500));
                let env = [Env::Clear, Env::Dust, Env::Rocks, Env::Ice, Env::Giant, Env::Wreckfield][k % 6];
                let mut x = versus(&a, &b, 1, env).remove(0);
                x.seed = k as u64;
                all.push(x);
            }
            let rows = fight(all);
            let mut t: Vec<f32> = rows.iter().map(|r| r.time).collect();
            println!("{} battles: length {:.0} / {:.0} / {:.0} s (10th, middle, 90th), decided in 50-110 s: {:.0}%", n, pct(&mut t, 0.1), pct(&mut t, 0.5), pct(&mut t, 0.9), 100.0 * rows.iter().filter(|r| (50.0..=110.0).contains(&r.time)).count() as f32 / n as f32);
            let count = |v: Vec<String>, title: &str| {
                let mut m = std::collections::BTreeMap::<String, usize>::new();
                let all = v.len().max(1);
                for x in v {
                    *m.entry(x).or_default() += 1;
                }
                println!("{title}");
                for (k, c) in m {
                    println!("  {k:<28}{c:>7}{:>6.0}%", 100.0 * c as f32 / all as f32);
                }
            };
            count(rows.iter().map(|r| format!("{:?}, {}", r.win, r.how)).collect(), "how battles end");
            count(rows.iter().flat_map(|r| r.lost.clone()).collect(), "how ships are lost");
            println!("moments per battle {:.1}; average margin {:.2}", rows.iter().map(|r| r.moments).sum::<usize>() as f32 / n as f32, rows.iter().map(|r| r.frac.abs()).sum::<f32>() / n as f32);
        }
        "speed" => {
            // The biggest thing the game shows: six against six with forty fighters and more.
            let a = ["rookery", "bastion", "lark", "tern", "shrike", "halberd"];
            let b = ["gantry", "anselm", "lark", "tern", "gantry", "halberd"];
            let (mut worst, mut all, mut size, mut craft) = (0.0f64, 0.0, 0usize, 0);
            for k in 0..n {
                let s = samples::setup(k as u64, env, &a, &b);
                let t = Instant::now();
                let r = battle::run(&s);
                let ms = t.elapsed().as_secs_f64() * 1000.0;
                worst = worst.max(ms);
                all += ms;
                craft = r.fighters.len();
                size = size.max(memory(&r));
            }
            println!("6 v 6 with {craft} fighters: {:.1} ms on average, {worst:.1} ms at worst; largest record {:.1} MB in memory", all / n as f64, size as f64 / 1e6);
        }
        _ => println!("{HELP}"),
    }
}
fn memory(r: &Record) -> usize {
    use std::mem::size_of;
    r.frames.iter().map(|f| f.ships.len() * size_of::<ShipFrame>() + f.fighters.len() * size_of::<FighterFrame>() + size_of::<Frame>()).sum::<usize>()
        + r.shots.iter().map(|s| size_of::<Shot>() + s.path.len() * 12).sum::<usize>()
        + r.events.len() * (size_of::<Event>() + 24)
}
/// Finds nine free squares by clearing the smallest useful rooms out of the way.
fn place_large(d: &mut Design) {
    let hull = d.hull().unwrap();
    let c = sd_core::catalog::catalog();
    let mut best: Option<(i32, usize, i32, i32, Vec<usize>)> = None;
    for deck in 0..hull.decks.len() {
        for x in 0..hull.length - 2 {
            for z in 0..hull.width - 2 {
                let cells: Vec<(i32, i32)> = (x..x + 3).flat_map(|a| (z..z + 3).map(move |b| (a, b))).collect();
                if cells.iter().any(|(a, b)| !hull.has(deck, *a, *b) || hull.is_lift(*a, *b)) {
                    continue;
                }
                let mut hit = vec![];
                let mut cost = 0;
                for (i, p) in d.inside.iter().enumerate() {
                    let part = c.inside(&p.part).unwrap();
                    if p.deck == deck && p.cells(part).iter().any(|q| cells.contains(q)) {
                        hit.push(i);
                        cost += part.scrap + if part.id.starts_with("generator") || part.id.starts_with("engine") || part.id.starts_with("computer") { 400 } else { 0 };
                    }
                }
                if best.as_ref().map_or(true, |b| cost < b.0) {
                    best = Some((cost, deck, x, z, hit));
                }
            }
        }
    }
    let (_, deck, x, z, hit) = best.unwrap();
    for i in hit.into_iter().rev() {
        d.inside.remove(i);
    }
    d.inside.push(sd_core::design::Placed { part: "computer_l".into(), deck, x, z, rot: false });
}
