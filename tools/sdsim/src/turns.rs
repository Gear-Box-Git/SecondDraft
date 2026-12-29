//! How often battles turn on something a player can point at: a computer hit, ammo cut off or gone up, power lost, a ship adrift.
//! And whether where the computer sits matters.
use crate::balance::{battle as setup_of, show, squad, ENVS};
use sd_core::battle::{self, *};
use sd_core::catalog::*;
use sd_core::design::Design;
use sd_core::drafting::{draft, stock_designs, Style};
use sd_core::rng::Rng;

pub const HELP: &str = "sdsim turns [--n 300] [--seed 1]                       how often a computer, a store, the power or a whole ship is lost in the middle of a fight
sdsim turns place [--n 300] [--hull lark]              the same ship with its computer deep inside, and against the plating
sdsim turns poses [--n 30]                             where every ship was, as JSON, one battle a line
sdsim turns slow --hull kestrel [--n 60]               battles of that hull against itself that ran out of time, in full: who could still shoot, and at what range
sdsim turns quick --hull anvil [--n 60]                what ended the shortest third of duels between two ships of that hull";

#[derive(Default, Clone, Copy)]
pub struct Tally {
    n: usize,
    /// Battles with at least one: main computer lost; backup took over at 12 points or more less; no computer left; store exploded;
    /// stores cut off; guns silent for ammo after a hit; power short after a hit (weapons, shields, engines or computer); adrift for want of power; adrift at all.
    seen: [usize; 9],
    /// Battles where a ship lost its main computer and fought on for eight seconds or more.
    counted: usize,
    told: [usize; 9],
    /// Seconds from the computer being lost to the end of the ship or the battle.
    after: f32,
    alive: usize,
    comps: usize,
    ships: usize,
    /// Score of the side that lost a main computer first.
    paid: f32,
    paid_n: usize,
    time: usize,
    first: [usize; 12],
}
pub const KINDS: [&str; 9] = ["main computer lost", "backup, aim down 12 or more", "no computer left", "store exploded", "stores cut off", "guns silent after a hit", "power lost to a hit", "adrift without power", "adrift"];
fn kinds(r: &Record) -> [bool; 9] {
    let mut v = [false; 9];
    for e in &r.events {
        let why = e.cause.and_then(|c| r.events.get(c as usize)).map(|c| &c.what);
        match &e.what {
            What::ComputerLost { .. } => v[0] = true,
            What::BackupOn { aim_from, aim_to, .. } => v[1] |= aim_from - aim_to >= 12.0,
            What::Drifting => {
                v[8] = true;
                if matches!(why, Some(What::PowerShort { .. })) { v[7] = true } else { v[2] = true }
            }
            What::AmmoExploded { .. } => v[3] = true,
            What::AmmoCut { .. } => v[4] = true,
            What::WeaponSilent { why: w, .. } if w == "ammo" && e.cause.is_some() => v[5] = true,
            What::PowerShort { off } if !matches!(off.as_str(), "repair" | "sensors") && why.is_some() => v[6] = true,
            _ => {}
        }
    }
    v
}
const TITLES: [(&str, usize); 8] = [("Main computer hit", 0), ("Ammo store exploded", 3), ("Ammo cut off", 4), ("Power ran short", 6), ("Power lost", 6), (" stopped", 5), ("fell silent", 5), ("adrift", 8)];
impl Tally {
    pub fn add(&mut self, r: &Record) {
        self.n += 1;
        self.ships += r.ships.len();
        self.time += (r.outcome.how == "time") as usize;
        for (k, x) in kinds(r).iter().enumerate() {
            self.seen[k] += *x as usize;
        }
        let mut told = [false; 9];
        for m in &r.moments {
            for (t, k) in TITLES {
                told[k] |= m.title.contains(t);
                told[4] |= m.detail.contains("ammo cut off");
            }
        }
        for k in 0..9 {
            self.told[k] += told[k] as usize;
        }
        let mut first = None;
        let was = self.alive;
        for e in r.events.iter().filter(|e| matches!(e.what, What::ComputerLost { .. })) {
            first = first.or(Some(e.ship));
            let end = r.events[e.id as usize..].iter().find(|x| x.ship == e.ship && matches!(x.what, What::ShipLost { .. })).map(|x| x.tick);
            self.comps += 1;
            self.after += (end.unwrap_or(r.outcome.ticks) - e.tick) as f32 / 20.0;
            self.alive += end.map_or(true, |t| t - e.tick > 160) as usize;
        }
        self.counted += (self.alive > was) as usize;
        if let Some(i) = first {
            self.paid_n += 1;
            self.paid += match (r.outcome.verdict, r.ships[i as usize].0) {
                (Verdict::Side0, 0) | (Verdict::Side1, 1) => 1.0,
                (Verdict::Draw, _) => 0.5,
                _ => 0.0,
            };
        }
        if let Some(m) = r.moments.first() {
            let k = ["Power", "Main computer", "shield down", "exploded", "shot away", "away", "lost", "adrift", "got away", "Collision", "cut off"].iter().position(|t| m.title.contains(t)).unwrap_or(11);
            self.first[k] += 1;
        }
    }
    fn part(&self, k: usize) -> String {
        format!("{:.0}% ({:.0}%)", 100.0 * self.seen[k] as f32 / self.n as f32, 100.0 * self.told[k] as f32 / self.n as f32)
    }
}
/// Runs battles two at a time and adds them up in order.
pub fn over(n: usize, make: impl Fn(usize) -> Setup + Sync) -> Tally {
    let next = std::sync::atomic::AtomicUsize::new(0);
    let all = std::sync::Mutex::new(Tally::default());
    std::thread::scope(|s| {
        for _ in 0..2 {
            s.spawn(|| loop {
                let k = next.fetch_add(1, std::sync::atomic::Ordering::Relaxed);
                if k >= n {
                    break;
                }
                let r = battle::run(&make(k));
                all.lock().unwrap().add(&r);
            });
        }
    });
    all.into_inner().unwrap()
}
fn pick_stock(r: &mut Rng, n: usize) -> Vec<Design> {
    let all: Vec<_> = stock_designs().iter().filter(|s| s.design.hull().is_some_and(|h| h.class != HullClass::Hauler)).collect();
    (0..n).map(|_| r.pick(&all).design.clone()).collect()
}
pub fn run(a: &[String]) {
    let num = |k: &str, or: u64| a.iter().position(|x| x == k).and_then(|i| a.get(i + 1)).and_then(|v| v.parse().ok()).unwrap_or(or);
    let (n, seed) = (num("--n", 300) as usize, num("--seed", 1));
    if a.first().is_some_and(|x| x == "place") {
        let hull = a.iter().position(|x| x == "--hull").and_then(|i| a.get(i + 1)).cloned();
        return place(n, seed, hull);
    }
    if a.first().is_some_and(|x| x == "slow") {
        return slow(n, seed, a.iter().position(|x| x == "--hull").and_then(|i| a.get(i + 1)).map_or("kestrel", |x| x.as_str()));
    }
    if a.first().is_some_and(|x| x == "quick") {
        return quick(n, seed, a.iter().position(|x| x == "--hull").and_then(|i| a.get(i + 1)).map_or("anvil", |x| x.as_str()));
    }
    if a.first().is_some_and(|x| x == "poses") {
        return poses(n, seed);
    }
    let mk = |salt: u64, f: &(dyn Fn(&mut Rng) -> (Vec<Design>, Vec<Design>) + Sync)| {
        over(n, |k| {
            let mut r = Rng::new(seed * 7_000_003 + k as u64).fork(salt);
            let (x, y) = f(&mut r);
            setup_of(&x, &y, seed * 1000 + k as u64, ENVS[k % 6].1)
        })
    };
    let budget = |s: f64| move |r: &mut Rng| {
        let mut one = || loop {
            let v: Vec<Design> = squad(s, r).into_iter().map(|q| q.2).collect();
            if !v.is_empty() {
                break v;
            }
        };
        (one(), one())
    };
    let rows: Vec<(&str, Tally)> = vec![
        ("one against one", mk(1, &|r| (pick_stock(r, 1), pick_stock(r, 1)))),
        ("two against two", mk(2, &|r| (pick_stock(r, 2), pick_stock(r, 2)))),
        ("four against four", mk(3, &|r| (pick_stock(r, 4), pick_stock(r, 4)))),
        ("squads of 4,500", mk(4, &budget(4500.0))),
        ("squads of 10,000", mk(5, &budget(10000.0))),
    ];
    println!("**Turning points.** {n} battles a column, in every place. The first number is how often it happened to somebody; in brackets, how often it was picked as a key moment.\n");
    let head: Vec<&str> = std::iter::once("in how many battles").chain(rows.iter().map(|r| r.0)).collect();
    let mut out: Vec<Vec<String>> = (0..9).map(|k| std::iter::once(KINDS[k].to_string()).chain(rows.iter().map(|r| r.1.part(k))).collect()).collect();
    let line = |name: &str, f: &dyn Fn(&Tally) -> String| std::iter::once(name.to_string()).chain(rows.iter().map(|r| f(&r.1))).collect::<Vec<_>>();
    out.push(line("computer lost and the ship fought on 8 s", &|t| format!("{:.0}%", 100.0 * t.counted as f32 / t.n as f32)));
    out.push(line("computers lost, of all ships", &|t| format!("{:.0}%", 100.0 * t.comps as f32 / t.ships as f32)));
    out.push(line("ship fought on 8 s or more after that", &|t| format!("{:.0}%", 100.0 * t.alive as f32 / t.comps.max(1) as f32)));
    out.push(line("the side that lost one first still won", &|t| format!("{:.0}%", 100.0 * t.paid / t.paid_n.max(1) as f32)));
    out.push(line("time ran out", &|t| format!("{:.0}%", 100.0 * t.time as f32 / t.n as f32)));
    show(&head, &out);
    println!("**The first key moment** is about:\n");
    let names = ["power", "main computer", "a shield down", "an explosion", "a gun shot away", "fighters away", "a ship lost", "a ship adrift", "a ship got away", "a collision", "ammo cut off", "something else"];
    let out: Vec<Vec<String>> = (0..12).map(|k| line(names[k], &|t| format!("{:.0}%", 100.0 * t.first[k] as f32 / t.n as f32))).collect();
    show(&head.iter().map(|h| if *h == head[0] { "first moment" } else { h }).collect::<Vec<_>>(), &out);
}

/// Swaps the main computer with other rooms of its size until it is as deep, or as close to the plating, as this drawing allows.
pub fn shift(d: &Design, deep: bool) -> Option<Design> {
    let c = catalog();
    let main = d.best_computer(|_| true)?;
    let h = d.hull()?;
    let at = |d: &Design| {
        let p = &d.inside[main];
        let part = c.inside(&p.part).unwrap();
        // Squares to the nearest side, end or deck edge.
        let cells = p.cells(part);
        let mut near = 0.0;
        for (x, z) in &cells {
            let side = (0..=h.width).find(|k| !h.has(p.deck, *x, z - k) || !h.has(p.deck, *x, z + k)).unwrap_or(0);
            let end = (0..=h.length).find(|k| !h.has(p.deck, x - k, *z) || !h.has(p.deck, x + k, *z)).unwrap_or(0);
            near += side.min(end) as f32;
        }
        near / cells.len() as f32 + if p.deck > 0 && p.deck + 1 < h.decks.len() { 0.4 } else { 0.0 }
    };
    let mut best: Option<(f32, Design)> = None;
    let mine = &d.inside[main];
    let size = c.inside(&mine.part)?.size;
    for (i, p) in d.inside.iter().enumerate() {
        if i == main || c.inside(&p.part).map(|q| (q.size, q.kind == InsideKind::Ammo)) != Some((size, false)) {
            continue;
        }
        let mut e = d.clone();
        let (a, b) = ((mine.deck, mine.x, mine.z), (p.deck, p.x, p.z));
        (e.inside[main].deck, e.inside[main].x, e.inside[main].z) = b;
        (e.inside[i].deck, e.inside[i].x, e.inside[i].z) = a;
        if !e.check().buildable() {
            continue;
        }
        let v = at(&e) * if deep { 1.0 } else { -1.0 };
        if best.as_ref().map_or(true, |b| v > b.0) {
            best = Some((v, e));
        }
    }
    let own = at(d) * if deep { 1.0 } else { -1.0 };
    match best {
        Some((v, e)) if v > own => Some(e),
        _ => Some(d.clone()),
    }
}
fn place(n: usize, seed: u64, hull: Option<String>) {
    let mut out = vec![];
    for (h, k) in [("corvette_wren", 4), ("bomber_anvil", 3), ("destroyer_lark", 3), ("destroyer_shrike", 3), ("cruiser_bastion", 2), ("cruiser_halberd", 2), ("carrier_gantry", 2)] {
        if hull.as_ref().is_some_and(|x| !h.contains(x.as_str())) {
            continue;
        }
        let ships: Vec<Design> = (0..8).map(|q| draft(h, Style::FIGHTING[q as usize % 7], &[], q * 7 + 3)).collect();
        let foes: Vec<Design> = (0..8).map(|q| draft(h, Style::FIGHTING[(q as usize + 3) % 7], &[], q * 7 + 5)).collect();
        let mut row = vec![h.split('_').nth(1).unwrap().to_string()];
        let go = |deep: bool| {
            let mine: Vec<Design> = ships.iter().map(|d| shift(d, deep).unwrap()).collect();
            let hits = std::sync::Mutex::new((0usize, 0.0f32));
            over(n, |q| {
                let mut r = Rng::new(seed * 91 + q as u64);
                let a: Vec<Design> = (0..k).map(|_| r.pick(&mine).clone()).collect();
                let b: Vec<Design> = (0..k).map(|_| r.pick(&foes).clone()).collect();
                let s = setup_of(&a, &b, seed * 5000 + q as u64, Env::Clear);
                let rec = battle::run(&s);
                let mut t = hits.lock().unwrap();
                t.0 += rec.events.iter().filter(|e| (e.ship as usize) < k && matches!(e.what, What::ComputerLost { .. })).count();
                t.1 += match rec.outcome.verdict { Verdict::Side0 => 1.0, Verdict::Draw => 0.5, _ => 0.0 };
                drop(t);
                s
            });
            let t = hits.into_inner().unwrap();
            (100.0 * t.0 as f32 / (n * k) as f32, 100.0 * t.1 / n as f32)
        };
        let (a, b) = (go(true), go(false));
        row.extend([format!("{:.0}%", a.0), format!("{:.0}%", b.0), format!("{:.0}%", a.1), format!("{:.0}%", b.1)]);
        out.push(row);
    }
    println!("**Where the computer sits.** The same ships against the same enemies, {n} battles a cell, with the main computer changed over with another room of its size: as deep, or as near the plating, as the drawing allows.\n");
    show(&["hull", "lost, deep", "lost, at the plating", "won, deep", "won, at the plating"], &out);
}
/// `sdsim turns poses`: where every ship was, ten times a second, one battle a line, for checking against the models.
fn poses(n: usize, seed: u64) {
    let all: Vec<_> = stock_designs().iter().collect();
    for k in 0..n {
        let mut r = Rng::new(seed * 7_000_003 + k as u64).fork(8);
        let m = 2 + k % 5;
        let (a, b): (Vec<Design>, Vec<Design>) = ((0..m).map(|_| r.pick(&all).design.clone()).collect(), (0..m).map(|_| r.pick(&all).design.clone()).collect());
        let rec = battle::run(&setup_of(&a, &b, k as u64 + seed, ENVS[k % 6].1));
        let hulls: Vec<String> = a.iter().chain(&b).map(|d| format!("\"{}\"", d.hull)).collect();
        let frames: Vec<String> = rec.frames.iter().map(|f| {
            let v: Vec<String> = f.ships.iter().map(|s| format!("[{:.3},{:.3},{:.3},{:.4},{:.4},{}]", s.pos.x, s.pos.y, s.pos.z, s.yaw, s.pitch, match s.state { ShipState::Gone => 2, ShipState::Wreck => 1, _ => 0 })).collect();
            format!("[{}]", v.join(","))
        }).collect();
        let bumps = rec.events.iter().filter(|e| matches!(e.what, What::Collided { with } if with < 254)).count();
        let rocks = rec.events.iter().filter(|e| matches!(e.what, What::Collided { with } if with == 255)).count();
        println!("{{\"hulls\":[{}],\"bumps\":{bumps},\"rocks\":{rocks},\"frames\":[{}]}}", hulls.join(","), frames.join(","));
    }
}

/// `sdsim turns quick`: one ship against one of the same hull. What ends the shortest third?
fn quick(n: usize, seed: u64, hull: &str) {
    use crate::balance::{fleet, styles_of, HULLS};
    let (h, _) = *HULLS.iter().find(|h| h.0.contains(hull)).expect("no such hull");
    let mut v = vec![];
    for k in 0..n {
        let mut r = Rng::new(seed * 991 + k as u64);
        let own = Style::natural(catalog().hull(h).unwrap().class);
        let st = |r: &mut Rng| if r.chance(0.7) { own } else { *r.pick(&styles_of(h)) };
        let (a, b) = (st(&mut r), st(&mut r));
        let rec = battle::run(&setup_of(&fleet(h, a, 1, &mut r), &fleet(h, b, 1, &mut r), k as u64, Env::Clear));
        let m = rec.moments.last().unwrap();
        v.push((rec.outcome.ticks / 20, format!("{:3} s {} against {}: {} | {}", rec.outcome.ticks / 20, a.name(), b.name(), m.title, m.chain.join(" "))));
    }
    v.sort();
    v.iter().take(n / 3).for_each(|x| println!("{}", x.1));
}
/// Why does nobody finish it? Prints the battles of a hull against itself that ran to time.
fn slow(n: usize, seed: u64, hull: &str) {
    use crate::balance::{fleet, styles_of, HULLS};
    let (h, many) = *HULLS.iter().find(|h| h.0.contains(hull)).expect("no such hull");
    for k in 0..n {
        let mut r = Rng::new(seed * 991 + k as u64);
        let st = styles_of(h);
        let (a, b) = (*r.pick(&st), *r.pick(&st));
        let s = setup_of(&fleet(h, a, many, &mut r), &fleet(h, b, many, &mut r), k as u64, Env::Clear);
        let rec = battle::run(&s);
        if rec.outcome.how != "time" {
            continue;
        }
        println!("#{k} {} against {}", a.name(), b.name());
        let f = &rec.frames[rec.frames.len() - 100];
        for (i, x) in rec.outcome.ships.iter().enumerate().filter(|x| x.1.state == ShipState::Fighting) {
            let d = &s.sides[rec.ships[i].0 as usize].ships[rec.ships[i].1 as usize].design;
            let guns: Vec<String> = d.outside.iter().enumerate().filter(|(_, o)| catalog().outside(&o.part).is_some_and(|p| p.kind.is_weapon())).map(|(m, o)| {
                let last = rec.shots.iter().filter(|s| s.from as usize == i && s.mount as usize == m).map(|s| s.t0).fold(0.0f32, f32::max);
                format!("{}{} last {last:.0}s", o.part, if x.condition.mounts[m] <= 0.0 { " (gone)" } else { "" })
            }).collect();
            let near = (0..f.ships.len()).filter(|j| rec.ships[*j].0 != rec.ships[i].0 && rec.outcome.ships[*j].state == ShipState::Fighting).map(|j| f.ships[i].pos.dist(f.ships[j].pos)).fold(999.0, f32::min);
            println!("   side {} hull {:.0}% ammo {:.0}% fuel {:.0}% power {:.0}% range {near:.0} hits {}/{}: {}", x.side, 100.0 * x.condition.hull, 100.0 * x.condition.ammo, 100.0 * x.condition.fuel, 100.0 * f.ships[i].power, x.hits, x.shots, guns.join(", "));
        }
    }
}
