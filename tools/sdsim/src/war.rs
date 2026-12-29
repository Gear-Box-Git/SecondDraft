//! `sdsim war`: whole wars with nobody watching, to prove that they finish and that nobody is left stuck.
use sd_core::war::gen::{conquest, ConquestSetup, MapSize};
use sd_core::war::*;

pub const HELP: &str = "sdsim war conquest [--n 10] [--size small|medium|large] [--density 0.5] [--level journeyman] [--minutes 90] [--seed 1] [--log] [--flip: places exchanged] [--swap: factions exchanged]
sdsim war missions [id] [--n 1] [--level journeyman] [--minutes 60] [--seed 1] [--log]
sdsim war view [mission id | conquest]      print a View as JSON
sdsim war ships                             what the map makes of the ready-made designs
sdsim war challenges                        try every challenge with drafted fleets";

fn opt<'a>(a: &'a [String], k: &str) -> Option<&'a str> {
    a.iter().position(|x| x == k).and_then(|i| a.get(i + 1)).map(|s| s.as_str())
}
fn num(a: &[String], k: &str, d: f32) -> f32 {
    opt(a, k).and_then(|v| v.parse().ok()).unwrap_or(d)
}
/// What went by during one war.
#[derive(Default)]
struct Watch {
    battles: u32,
    draws: u32,
    /// Longest time any squad spent undocked and motionless with an empty tank.
    stranded: f32,
    /// Longest stretch without a battle, a capture or a build.
    quiet: f32,
    battle_ms: u128,
}
fn play(w: &mut War, minutes: f32, log: bool) -> Watch {
    let mut o = Watch::default();
    let mut minute = 0;
    let (mut last, mut mark, mut shown, mut said) = (0.0, (0, 0, 0), 0, 0);
    while w.t() < minutes * 60.0 && w.status == Status::Running {
        w.step(1.0);
        let t = std::time::Instant::now();
        if let Some(r) = w.autoplay() {
            o.battles += 1;
            o.battle_ms += t.elapsed().as_millis();
            o.draws += (r.outcome.verdict == sd_core::battle::Verdict::Draw) as u32;
        }
        let s = &w.sides;
        let now = (s[0].tally.fought + s[1].tally.fought, s[0].tally.captured + s[1].tally.captured, (s[0].tally.built.values().sum::<u32>() + s[1].tally.built.values().sum::<u32>()));
        if now != mark {
            mark = now;
            last = w.t();
        }
        o.quiet = o.quiet.max(w.t() - last);
        for q in &w.squads {
            if q.docked.is_none() && q.fuel <= 0.0 && !matches!(q.task, Task::Idle | Task::Ambush) {
                o.stranded = o.stranded.max(q.still);
            }
        }
        if log && w.ticks / 240 != minute {
            minute = w.ticks / 240;
            for b in &w.bases {
                println!("    = {} {:?} side {} walls {:.2} scrap {:.0} fuel {:.0} ammo {:.0} parts {} queue {} berth {}", b.name, b.kind, b.side, b.walls, b.stock.scrap, b.stock.fuel, b.stock.ammo, b.stock.parts.values().sum::<i32>(), b.queue.len(), b.berth.len());
            }
            for q in &w.squads {
                println!("    - {} {} {:?} fuel {:.2} ammo {:.2} dock {:?} [{}] at {:.0},{:.0}", q.side, q.name, q.task, q.fuel, q.ammo, q.docked, q.ships.iter().map(|s| s.sum.class.as_str()).collect::<Vec<_>>().join(" "), q.pos.x, q.pos.z);
            }
        }
        if log {
            for n in w.sides[0].notices.iter().filter(|n| n.id > shown) {
                println!("  {} {:?}: {}", clock_text(n.t), n.kind, n.text);
            }
            shown = w.sides[0].notices.last().map_or(shown, |n| n.id);
            for l in &w.story[said..] {
                println!("  {} [{}] {}", clock_text(l.t), l.who, l.text);
            }
            said = w.story.len();
        }
    }
    o
}
fn line(name: &str, w: &War, o: &Watch) {
    let s = &w.sides;
    let held = |i: u8| w.bases.iter().filter(|b| b.side == i).count();
    println!(
        "{name:<18} {:<8} {:>6}  battles {:>3} (draws {:>2}, {:>3} ms)  bases {}:{}  kills {}:{}  built {}:{}  salvage {}:{}  quiet {}  stuck {:.0}s {}",
        format!("{:?}", w.status), clock_text(w.t()), o.battles, o.draws, o.battle_ms / o.battles.max(1) as u128, held(0), held(1), s[0].tally.kills, s[1].tally.kills,
        s[0].tally.built.values().sum::<u32>(), s[1].tally.built.values().sum::<u32>(), s[0].tally.salvaged, s[1].tally.salvaged, clock_text(o.quiet), o.stranded, w.why
    );
}
pub fn run(a: &[String]) {
    let level: Difficulty = opt(a, "--level").and_then(|l| serde_json::from_value(serde_json::json!(l)).ok()).unwrap_or_default();
    let (n, seed, log) = (num(a, "--n", 0.0) as u64, num(a, "--seed", 1.0) as u64, a.iter().any(|x| x == "--log"));
    match a.first().map(|s| s.as_str()) {
        Some("conquest") => {
            let size = match opt(a, "--size") { Some("medium") => MapSize::Medium, Some("large") => MapSize::Large, _ => MapSize::Small };
            let n = if n == 0 { 10 } else { n };
            let one = |i: u64| {
                let mut spec = conquest(&ConquestSetup { size, density: num(a, "--density", 0.5), seed: i, ..Default::default() });
                if a.iter().any(|x| x == "--swap") {
                    let f = spec.sides[0].faction;
                    spec.sides[0].faction = spec.sides[1].faction;
                    spec.sides[1].faction = f;
                }
                if a.iter().any(|x| x == "--flip") {
                    // The same map with the two sides' places exchanged.
                    spec.bases.iter_mut().filter(|b| b.side < 2).for_each(|b| b.side = 1 - b.side);
                    spec.squads.iter_mut().for_each(|q| q.side = 1 - q.side);
                }
                let mut w = War::new(&spec, i, level);
                w.set_ai(0, Some(AiSpec::default()), level);
                let o = play(&mut w, num(a, "--minutes", 120.0), log);
                line(&format!("seed {i}"), &w, &o);
                (w.bases.iter().map(|b| [1, -1, 0][b.side as usize]).sum::<i32>().signum(), (w.status != Status::Running) as u32, (w.status == Status::Won) as u32, w.t())
            };
            // Two at a time; the log only makes sense one by one.
            let threads = if log { 1 } else { num(a, "--threads", 2.0).clamp(1.0, 16.0) as u64 };
            let all: Vec<(i32, u32, u32, f32)> = std::thread::scope(|sc| {
                let one = &one;
                let hands: Vec<_> = (0..threads).map(|k| sc.spawn(move || (seed..seed + n).filter(|i| i % threads == k).map(one).collect::<Vec<_>>())).collect();
                hands.into_iter().flat_map(|h| h.join().unwrap()).collect()
            });
            let (lead, over, won, time) = all.iter().fold((0, 0, 0, 0.0), |s, x| (s.0 + x.0, s.1 + x.1, s.2 + x.2, s.3 + x.3));
            println!("{over} of {n} wars finished, side 0 won {won}, ahead in {lead:+} more than side 1, average {}", clock_text(time / n as f32));
        }
        Some("missions") => missions(a, level, n.max(1), seed, log),
        Some("ships") => {
            for d in sd_core::drafting::stock_designs() {
                let s = Ship::new(1, "x", d.design.clone());
                let c = d.design.check().stats;
                println!("{:<14} scrap {:>5} speed {:>4.1} mass {:>5.0} fuel {:>4.0} range {:>5.0} ammo {:>5.0} cargo {:>4.0} sight {:.2} worth {:>5.0}", d.id, s.sum.scrap, s.sum.speed, s.sum.mass, s.sum.fuel, c.fuel_range, s.sum.ammo, s.sum.cargo, s.sum.sight, s.worth());
            }
        }
        Some("mirror") => {
            // The same fleet on both sides: neither place should be better than the other.
            for id in ["wren_picket", "lark_standard", "lark_gunline", "shrike_lance", "bastion_town"] {
                let d = sd_core::drafting::stock_designs().iter().find(|s| s.id == id).unwrap().design.clone();
                let mut n = [0; 3];
                for seed in 0..60 {
                    let s = sd_core::war::gen::skirmish(&sd_core::war::gen::Skirmish { seed, fleets: [vec![d.clone(); 2], vec![d.clone(); 2]], ..Default::default() }).unwrap();
                    n[sd_core::battle::run(&s).outcome.verdict as usize] += 1;
                }
                println!("{id:<14} side0 {} side1 {} draws {}", n[0], n[1], n[2]);
            }
        }
        Some("raids") => {
            use sd_core::battle::*;
            for tier in 1..=3u8 {
                for f in [&["wren_picket"][..], &["wren_picket"; 3], &["anvil_drop"], &["lark_standard"], &["lark_gunline"], &["anvil_drop", "lark_standard"], &["lark_standard"; 3], &["anvil_drop"; 3], &["bastion_town"; 2], &["anvil_drop", "anvil_drop", "lark_gunline", "lark_gunline", "lark_gunline", "bastion_town"]] {
                    let mut out = String::new();
                    for seed in 0..3 {
                        let ships = f.iter().enumerate().map(|(i, d)| ShipSetup { id: i as u32 + 1, name: d.to_string(), design: sd_core::drafting::stock_designs().iter().find(|s| s.id == **d).unwrap().design.clone(), condition: None, traits: vec![] }).collect();
                        let guns = vec![1.0; [2, 4, 6][tier as usize - 1]];
                        let s = Setup { rules: RULES_VERSION, seed, env: Env::Clear, sides: [Side { faction: Faction::Halyard, name: "a".into(), ships }, Side { faction: Faction::Ember, name: "b".into(), ships: vec![] }], ambush: None, base: Some(BaseSetup { name: "Base".into(), walls: 1.0, guns, tier }), withdraw: vec![] };
                        let r = sd_core::battle::run(&s);
                        let b = r.outcome.base.as_ref().unwrap();
                        out += &format!("  {:?}/{} walls {:.2} guns {:.1} lost {} {}s", r.outcome.verdict, r.outcome.how, b.walls, b.guns.iter().sum::<f32>(), r.outcome.ships.iter().filter(|s| s.state == ShipState::Wreck).count(), r.outcome.ticks / 20);
                    }
                    println!("tier {tier} {}x{:<14}{out}", f.len(), f[0]);
                }
            }
        }
        Some("challenges") => challenges(a.get(1).filter(|x| !x.starts_with("--")), if n == 0 { 2 } else { n }, a.iter().any(|x| x == "--raw")),
        Some("view") => {
            let spec = a.get(1).and_then(|id| campaign::mission(id)).unwrap_or_else(|| conquest(&ConquestSetup::default()));
            let mut w = War::new(&spec, seed, level);
            w.set_ai(0, Some(AiSpec::default()), level);
            play(&mut w, num(a, "--minutes", 2.0), false);
            let v = w.view(0);
            println!("{}", serde_json::to_string_pretty(&v).unwrap());
            eprintln!("view {} bytes, without drawings {}, save {}", serde_json::to_string(&v).unwrap().len(), serde_json::to_string(&w.view_light(0)).unwrap().len(), w.to_save().len());
        }
        _ => println!("{HELP}"),
    }
}
/// The computer plays Halyard, one mission at a time with nothing carried over, or the whole campaign with `--campaign`.
fn missions(a: &[String], level: Difficulty, n: u64, seed: u64, log: bool) {
    let only = a.get(1).filter(|x| !x.starts_with("--"));
    let limit = num(a, "--minutes", 60.0);
    let pick = num(a, "--option", 0.0) as usize;
    if a.iter().any(|x| x == "--campaign") {
        for i in seed..seed + n {
            let mut c = campaign::Campaign::new(i, level);
            while let Some(mut w) = c.start() {
                w.set_ai(0, Some(AiSpec::default()), level);
                w.sides[0].ai.as_mut().unwrap().option = pick;
                let o = play(&mut w, limit, log);
                line(&w.spec.id.clone(), &w, &o);
                match c.finish(&w) {
                    Ok(d) if d.won => println!("    unlocked {:?}, veterans {}, flags {:?}", d.unlocked_names, d.veterans.len(), c.flags),
                    Ok(_) if c.tries < 3 => {}
                    _ => break,
                }
            }
            println!("campaign {i}: reached {} of 12, ending {:?}", c.next, c.ending);
        }
        return;
    }
    for m in campaign::missions().iter().filter(|m| only.map_or(true, |o| *o == m.id)) {
        let mut won = 0;
        for i in seed..seed + n {
            let mut w = War::new(m, i, level);
            w.set_ai(0, Some(AiSpec::default()), level);
            w.sides[0].ai.as_mut().unwrap().option = pick;
            let o = play(&mut w, limit, log);
            line(&m.id, &w, &o);
            won += (w.status == Status::Won) as u32;
            if log {
                for o in &w.objectives {
                    println!("    {:?} {}", o.state, o.text);
                }
            }
        }
        if n > 1 {
            println!("{}: won {won} of {n}", m.id);
        }
    }
}
/// Throws drafted and ready-made fleets at every challenge and reports the best medal and what the best runs managed.
fn challenges(only: Option<&String>, n: u64, raw: bool) {
    use sd_core::catalog::catalog;
    use sd_core::drafting::{draft, stock_designs, Style};
    use sd_core::war::challenges::*;
    let all: Vec<String> = catalog().hulls.iter().filter_map(|h| h.unlock.clone()).chain(catalog().inside.iter().filter_map(|p| p.unlock.clone())).chain(catalog().outside.iter().filter_map(|p| p.unlock.clone())).collect();
    let mut short = 0;
    for c in sd_core::war::challenges::challenges().iter().filter(|c| only.map_or(true, |o| *o == c.id)) {
        let mut pool = vec![];
        for h in &catalog().hulls {
            for s in Style::ALL {
                for seed in 0..n {
                    pool.push(draft(&h.id, s, &all, seed));
                }
            }
        }
        pool.extend(stock_designs().iter().map(|s| s.design.clone()));
        // Bring each drawing inside the rules by taking off what is not allowed.
        for d in &mut pool {
            let word = |k: serde_json::Value| k.as_str().unwrap_or("").to_string();
            let bad = |k: String| c.limits.without.contains(&k);
            d.inside.retain(|p| !catalog().inside(&p.part).is_some_and(|p| bad(word(serde_json::json!(p.kind)))));
            d.outside.retain(|p| !catalog().outside(&p.part).is_some_and(|p| bad(word(serde_json::json!(p.kind)))));
            if let Some(most) = c.limits.computers {
                let mut seen = 0;
                d.inside.retain(|p| {
                    let is = p.part.starts_with("computer");
                    seen += is as usize;
                    !is || seen <= most
                });
            }
            d.main = None;
        }
        pool.retain(|d| c.refuse(std::slice::from_ref(d)).is_empty());
        let mut runs: Vec<(Judged, String)> = vec![];
        let mut go = |f: Vec<sd_core::design::Design>| {
            if let Ok(s) = c.setup(&f) {
                let j = c.judge(&sd_core::battle::run(&s));
                let mut l = f.iter().map(|d| d.name.clone()).collect::<Vec<_>>();
                l.dedup();
                runs.push((j, format!("{}x {}", f.len(), l.join("+"))));
            }
        };
        let mut rng = sd_core::rng::Rng::new(5);
        let tries = (260 * n as usize).max(pool.len() * 2);
        for i in 0..tries {
            if pool.is_empty() {
                break;
            }
            let a = if i < pool.len() { i } else { rng.below(pool.len()) };
            let size = 1 + rng.below(c.limits.ships);
            let mut f = vec![pool[a].clone(); size];
            if i % 3 > 0 && size > 1 && !c.limits.one_design {
                let b = rng.below(pool.len());
                let k = 1 + rng.below(size - 1);
                f[k..].fill(pool[b].clone());
            }
            while f.len() > 1 && !c.refuse(&f).is_empty() {
                f.pop();
            }
            go(f);
        }
        let won: Vec<&(Judged, String)> = runs.iter().filter(|r| r.0.won).collect();
        let best = runs.iter().map(|r| r.0.medal).max().unwrap_or_default();
        let count = |m: Medal| runs.iter().filter(|r| r.0.medal >= m).count();
        short += (best < Medal::Gold) as u32;
        println!("{:<22} best {best:?}  tried {} bronze {} silver {} gold {}", c.id, runs.len(), won.len(), count(Medal::Silver), count(Medal::Gold));
        let show = |what: &str, mut key: Box<dyn FnMut(&Judged) -> f32>| {
            let mut w = won.clone();
            w.sort_by(|a, b| key(&a.0).total_cmp(&key(&b.0)));
            for q in [0, w.len() / 10, w.len() / 3] {
                if let Some((j, l)) = w.get(q) {
                    println!("    {what:<6} scrap {:>5} secs {:>5.1} lost {} hull {:.2}  {l}", j.scrap, j.secs, j.lost, j.hull);
                }
            }
        };
        if raw {
            for (j, l) in &won {
                println!("RAW {}", serde_json::json!([c.id, j.scrap, j.secs, j.lost, j.hull, l]));
            }
        } else if only.is_some() || best < Medal::Gold {
            show("scrap", Box::new(|j| j.scrap as f32));
            show("time", Box::new(|j| j.secs));
            show("hull", Box::new(|j| -j.hull));
        }
    }
    println!("{short} challenges where nothing tried won gold");
}
