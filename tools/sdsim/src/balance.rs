//! `sdsim balance`: is any hull, style, part, order or place better than it should be?
//!
//! Method. Every table comes from battles between fleets drawn at random and matched in scrap. The results go through one
//! small model: the log of the odds of winning = strength of what the first fleet uses - strength of what the second uses
//! + k * log(scrap of the first / scrap of the second). So a table reads "chance to beat an average rival at equal scrap",
//! small leftover differences in cost are taken out, and every battle informs every row. Margins are 95%.
use sd_core::battle::{self, *};
use sd_core::catalog::*;
use sd_core::design::*;
use sd_core::drafting::{autofill, counter, counter_tried, draft, draft_habit, foreman, habit, Habit, Style};
use sd_core::rng::Rng;
use std::collections::BTreeMap;
use std::sync::OnceLock;

pub const HELP: &str = "sdsim balance <table> [--n battles] [--seed 1] [--threads 2] [--hull id]   tables of what wins, at equal scrap, with margins
    tables: styles hulls mixed families weapons sizes parts computers motion orders places ambush raids length sides counters foreman drafts | all | report (every table, as docs/BALANCE.md)
sdsim balance swap --from booster_m --to sensor_m [--n 300] [--hull lark]   the yard's drafts against themselves with one part, or pair, changed for another";

pub const ENVS: [(&str, Env); 6] = [("clear", Env::Clear), ("dust", Env::Dust), ("rocks", Env::Rocks), ("ice", Env::Ice), ("giant", Env::Giant), ("wreckfield", Env::Wreckfield)];
/// Fighting hulls and how many of them make a fair test fleet.
pub const HULLS: [(&str, usize); 12] = [
    ("corvette_wren", 5), ("corvette_dart", 5), ("bomber_anvil", 4), ("bomber_kestrel", 4), ("destroyer_lark", 3), ("destroyer_shrike", 3), ("cruiser_bastion", 2), ("cruiser_halberd", 2), ("carrier_rookery", 2),
    ("carrier_gantry", 2), ("hauler_mule", 4), ("hauler_drover", 4),
];
static THREADS: OnceLock<usize> = OnceLock::new();

pub struct Opt {
    pub n: usize,
    pub seed: u64,
    pub hull: Option<String>,
}

// ---- running and counting ----------------------------------------------------------------------
pub struct Out {
    /// Score of the first fleet: 1, 0.5 or 0.
    pub y: f64,
    pub secs: f32,
    pub how: String,
    pub walls: f32,
    /// Hull left on each side, 0..1.
    pub left: [f32; 2],
}
/// Runs `n` battles made by `make(k)`. Odd ones are fought with the sides exchanged.
pub fn many(n: usize, make: impl Fn(usize) -> Setup + Sync) -> Vec<Out> {
    let next = std::sync::atomic::AtomicUsize::new(0);
    let out = std::sync::Mutex::new((0..n).map(|_| None).collect::<Vec<Option<Out>>>());
    std::thread::scope(|sc| {
        for _ in 0..*THREADS.get_or_init(|| 2) {
            sc.spawn(|| loop {
                let k = next.fetch_add(1, std::sync::atomic::Ordering::Relaxed);
                if k >= n {
                    break;
                }
                let mut s = make(k);
                let flip = k % 2 == 1 && s.base.is_none();
                if flip {
                    s.sides.swap(0, 1);
                    s.ambush = s.ambush.map(|a| 1 - a);
                }
                let r = battle::run(&s);
                let left = |i: u8| {
                    let v: Vec<f32> = r.outcome.ships.iter().filter(|x| x.side == i).map(|x| if x.state == ShipState::Wreck { 0.0 } else { x.condition.hull }).collect();
                    v.iter().sum::<f32>() / v.len().max(1) as f32
                };
                let (a, b) = if flip { (1u8, 0u8) } else { (0, 1) };
                let y = match r.outcome.verdict {
                    Verdict::Draw => 0.5,
                    Verdict::Side0 => (a == 0) as i32 as f64,
                    Verdict::Side1 => (a == 1) as i32 as f64,
                };
                let o = Out { y, secs: r.outcome.ticks as f32 / 20.0, how: r.outcome.how.clone(), walls: r.outcome.base.as_ref().map_or(0.0, |b| b.walls), left: [left(a), left(b)] };
                out.lock().unwrap()[k] = Some(o);
            });
        }
    });
    out.into_inner().unwrap().into_iter().map(|x| x.unwrap()).collect()
}
pub fn scrap(f: &[Design]) -> f64 {
    f.iter().map(|d| d.check().stats.scrap as f64).sum()
}
pub fn battle(a: &[Design], b: &[Design], seed: u64, env: Env) -> Setup {
    use sd_core::battle::samples::side_of;
    Setup { rules: RULES_VERSION, seed, env, sides: [side_of(Faction::Halyard, 1, a.to_vec()), side_of(Faction::Ember, 101, b.to_vec())], ambush: None, base: None, withdraw: vec![] }
}

/// Logistic model by Newton's method. Column 0 is log scrap.
pub struct Fit {
    pub b: Vec<f64>,
    cov: Vec<Vec<f64>>,
}
pub fn fit(cols: usize, rows: &[(Vec<(usize, f64)>, f64)]) -> Fit {
    let mut b = vec![0.0; cols];
    let mut cov = vec![];
    for _ in 0..12 {
        let mut h = vec![vec![0.0; cols]; cols];
        let mut g = vec![0.0; cols];
        for (i, r) in h.iter_mut().enumerate() {
            r[i] = 0.05; // A weak pull to "average", so that nothing runs away to infinity.
            g[i] = -0.05 * b[i];
        }
        for (x, y) in rows {
            let p = 1.0 / (1.0 + (-x.iter().map(|(i, v)| b[*i] * v).sum::<f64>()).exp());
            let w = (p * (1.0 - p)).max(1e-4);
            for (i, u) in x {
                g[*i] += (y - p) * u;
                for (j, v) in x {
                    h[*i][*j] += w * u * v;
                }
            }
        }
        cov = invert(h);
        for i in 0..cols {
            b[i] += cov[i].iter().zip(&g).map(|(a, b)| a * b).sum::<f64>().clamp(-1.5, 1.5);
        }
    }
    Fit { b, cov }
}
fn invert(mut a: Vec<Vec<f64>>) -> Vec<Vec<f64>> {
    let n = a.len();
    let mut e: Vec<Vec<f64>> = (0..n).map(|i| (0..n).map(|j| (i == j) as i32 as f64).collect()).collect();
    for c in 0..n {
        let p = (c..n).max_by(|x, y| a[*x][c].abs().total_cmp(&a[*y][c].abs())).unwrap();
        a.swap(c, p);
        e.swap(c, p);
        let d = a[c][c];
        for j in 0..n {
            a[c][j] /= d;
            e[c][j] /= d;
        }
        for i in 0..n {
            if i != c {
                let f = a[i][c];
                if f != 0.0 {
                    for j in 0..n {
                        a[i][j] -= f * a[c][j];
                        e[i][j] -= f * e[c][j];
                    }
                }
            }
        }
    }
    e
}
fn chance(x: f64) -> f64 {
    100.0 / (1.0 + (-x).exp())
}
impl Fit {
    /// Chance (%) of column `i` against the average of the group, and its margin.
    pub fn against(&self, i: usize, group: &[usize]) -> (f64, f64) {
        let m = group.len() as f64;
        let w = |j: usize| (j == i) as i32 as f64 - 1.0 / m;
        let x: f64 = group.iter().map(|j| w(*j) * self.b[*j]).sum();
        let v: f64 = group.iter().flat_map(|j| group.iter().map(move |k| (*j, *k))).map(|(j, k)| w(j) * w(k) * self.cov[j][k]).sum();
        let se = v.max(0.0).sqrt() * 1.96;
        (chance(x), (chance(x + se) - chance(x - se)) / 2.0)
    }
}
/// Plain share and margin of a list of scores.
pub fn share(v: &[f64]) -> (f64, f64) {
    let n = v.len().max(1) as f64;
    let p = v.iter().sum::<f64>() / n;
    let q = (p * n + 2.0) / (n + 4.0);
    (100.0 * p, 196.0 * (q * (1.0 - q) / n).sqrt())
}
pub fn pm(x: (f64, f64)) -> String {
    format!("{:.0} ± {:.0}", x.0, x.1)
}
/// Markdown, aligned so that it also reads well in a terminal.
pub fn show(head: &[&str], rows: &[Vec<String>]) {
    let w: Vec<usize> = (0..head.len()).map(|c| rows.iter().map(|r| r[c].chars().count()).chain([head[c].chars().count()]).max().unwrap()).collect();
    let line = |r: Vec<String>| println!("| {} |", r.iter().enumerate().map(|(i, x)| format!("{x}{}", " ".repeat(w[i] - x.chars().count()))).collect::<Vec<_>>().join(" | "));
    line(head.iter().map(|s| s.to_string()).collect());
    line(w.iter().map(|n| "-".repeat(*n)).collect());
    rows.iter().for_each(|r| line(r.clone()));
    println!();
}
pub fn mid(v: impl Iterator<Item = f32>, p: f32) -> f32 {
    let mut v: Vec<f32> = v.collect();
    v.sort_by(f32::total_cmp);
    if v.is_empty() { 0.0 } else { v[((v.len() - 1) as f32 * p) as usize] }
}

// ---- fleets ------------------------------------------------------------------------------------
/// The styles worth testing on this hull.
pub fn styles_of(hull: &str) -> Vec<Style> {
    Style::suits(catalog().hull(hull).unwrap().class).to_vec()
}
type Pool = BTreeMap<(String, Style), Vec<Design>>;
/// Twelve drafts of every hull in every style. Drafting is slower than fighting, so they are kept.
pub fn pool() -> &'static Pool {
    static P: OnceLock<Pool> = OnceLock::new();
    P.get_or_init(|| HULLS.iter().flat_map(|(h, _)| styles_of(h).into_iter().map(move |s| ((h.to_string(), s), (0..12).map(|k| draft(h, s, &[], k * 7 + 3)).collect()))).collect())
}
pub fn pick(h: &str, s: Style, r: &mut Rng) -> Design {
    r.pick(&pool()[&(h.to_string(), s)]).clone()
}
/// `n` ships of one hull and style, each from its own drawing.
pub fn fleet(h: &str, s: Style, n: usize, r: &mut Rng) -> Vec<Design> {
    (0..n).map(|_| pick(h, s, r)).collect()
}
pub fn count_of(h: &str) -> usize {
    HULLS.iter().find(|x| x.0 == h).unwrap().1
}
pub fn rng(o: &Opt, table: u64, k: usize) -> Rng {
    Rng::new(o.seed * 1_000_003 + k as u64).fork(table)
}
/// Two fleets of whole ships as near as may be to the same scrap.
pub fn matched(ha: (&str, Style), hb: (&str, Style), r: &mut Rng) -> (Vec<Design>, Vec<Design>) {
    let (a, b) = (fleet(ha.0, ha.1, 6, r), fleet(hb.0, hb.1, 6, r));
    let sum = |f: &[Design], n: usize| scrap(&f[..n]);
    let mut opts = vec![];
    for i in 1..=6 {
        for j in 1..=6 {
            let (x, y) = (sum(&a, i), sum(&b, j));
            if x.max(y) <= 13000.0 {
                // Even first, then as large as a real squad.
                opts.push(((x / y).ln().abs() * 10.0 + ((x + y) / 14000.0 - 1.0).abs(), i, j));
            }
        }
    }
    opts.sort_by(|a, b| a.0.total_cmp(&b.0));
    let k = r.below(opts.len().min(2));
    (a[..opts[k].1].to_vec(), b[..opts[k].2].to_vec())
}
pub struct Bout {
    pub a: Vec<Design>,
    pub b: Vec<Design>,
    pub x: Vec<(usize, f64)>,
}
/// Fights `n` bouts and fits the model. Column 0 is scrap.
pub fn trial(n: usize, cols: usize, seed: u64, env: impl Fn(usize) -> Env + Sync, make: impl Fn(usize) -> Bout + Sync) -> (Fit, Vec<Out>, Vec<Vec<(usize, f64)>>) {
    pool();
    let xs = std::sync::Mutex::new(vec![vec![]; n]);
    let out = many(n, |k| {
        let b = make(k);
        let mut x = b.x;
        x.push((0, (scrap(&b.a) / scrap(&b.b)).ln()));
        let s = battle(&b.a, &b.b, seed * 77 + k as u64, env(k));
        xs.lock().unwrap()[k] = x;
        s
    });
    let xs = xs.into_inner().unwrap();
    let rows: Vec<_> = xs.iter().cloned().zip(out.iter().map(|o| o.y)).collect();
    (fit(cols, &rows), out, xs)
}
fn short(h: &str) -> &str {
    h.split('_').nth(1).unwrap_or(h)
}

// ---- tables ------------------------------------------------------------------------------------
/// Styles on their own hull.
fn styles(o: &Opt) {
    let mut out: Vec<Vec<String>> = vec![];
    let names = ["Carrier", "Bomber", "Hauler"];
    for (h, n) in HULLS.iter().filter(|h| o.hull.as_ref().map_or(true, |x| h.0.contains(x.as_str()))) {
        let st = styles_of(h);
        let k = o.n;
        if st.len() < 2 {
            continue;
        }
        let (f, r, _) = trial(k, st.len() + 1, o.seed, |_| Env::Clear, |k| {
            let mut r = rng(o, 1, k);
            let i = r.below(st.len());
            let j = (i + 1 + r.below(st.len() - 1)) % st.len();
            Bout { a: fleet(h, st[i], *n, &mut r), b: fleet(h, st[j], *n, &mut r), x: vec![(i + 1, 1.0), (j + 1, -1.0)] }
        });
        let all: Vec<usize> = (1..=st.len()).collect();
        let at = |s: Style| st.iter().position(|x| *x == s).map_or("".into(), |i| pm(f.against(i + 1, &all)));
        let own = Style::natural(catalog().hull(h).unwrap().class);
        out.push([format!("{} x{n}", short(h)), if names.contains(&own.name()) { at(own) } else { String::new() }].into_iter().chain(Style::FIGHTING.map(at)).chain([format!("{:.0}", mid(r.iter().map(|x| x.secs), 0.5)), format!("{:.0}%", 100.0 * r.iter().filter(|x| x.how == "time").count() as f32 / k as f32)]).collect());
    }
    println!("**Styles, on each hull against the same hull.** {} battles a row. Only the styles that suit the hull (`Style::suits`); haulers have one.\n", o.n);
    show(&["hull", "own trade", "balanced", "gun line", "lancer", "missiles", "brawler", "bulwark", "skirmisher", "seconds", "timed out"], &out);
}
/// Looks for a way to draw one hull in one style that holds its own against its other styles, and no more than that: the yard's
/// ships should be a fair field to fly against, whatever the style. Two sweeps, each flown against what the last one left.
fn tune(o: &Opt) {
    use OutsideKind::*;
    const FAIR: f64 = 51.0;
    for (h, n) in HULLS.iter().filter(|h| o.hull.as_ref().map_or(!h.0.starts_with("hauler"), |x| h.0.contains(x.as_str()))) {
        let st = styles_of(h);
        let drafts = |b: &Habit, many: u64| (0..many).map(|k| draft_habit(b, k * 7 + 3).unwrap()).collect::<Vec<_>>();
        let mut now: Vec<Habit> = st.iter().map(|s| habit(h, *s).cloned().unwrap_or_else(|| Habit::plain(h, *s))).collect();
        let mut field: Vec<Vec<Design>> = now.iter().map(|b| drafts(b, 12)).collect();
        let play = |field: &[Vec<Design>], ds: &[Design], me: usize, n_: usize, salt: u64| -> f64 {
            let xs = std::sync::Mutex::new(vec![0.0; n_]);
            let out = many(n_, |k| {
                let mut r = rng(o, 40 + salt, k);
                let foe = (me + 1 + k % (st.len() - 1)) % st.len();
                let (a, b): (Vec<Design>, Vec<Design>) = ((0..*n).map(|_| r.pick(ds).clone()).collect(), (0..*n).map(|_| r.pick(&field[foe]).clone()).collect());
                xs.lock().unwrap()[k] = (scrap(&a) / scrap(&b)).ln();
                battle(&a, &b, k as u64 + salt * 10_000, Env::Clear)
            });
            let x = xs.into_inner().unwrap();
            let p = (out.iter().map(|x| x.y).sum::<f64>() / n_ as f64).clamp(0.02, 0.98);
            chance((p / (1.0 - p)).ln() - SLOPE * x.iter().sum::<f64>() / n_ as f64)
        };
        let mut calm = vec![false; st.len()];
        for turn in 0..if o.n > 0 { o.n } else { 3 * st.len() } {
            // The style furthest from fair goes next.
            let marks: Vec<f64> = (0..st.len()).map(|i| play(&field, &field[i], i, 200, 9 + turn as u64)).collect();
            let i = (0..st.len()).filter(|i| !calm[*i]).max_by(|a, b| (marks[*a] - FAIR).abs().total_cmp(&(marks[*b] - FAIR).abs()));
            let Some(i) = i.filter(|i| (marks[*i] - FAIR).abs() > 8.0) else {
                eprintln!("{h}: {}", st.iter().zip(&marks).map(|(s, m)| format!("{} {m:.0}", s.name())).collect::<Vec<_>>().join(", "));
                break;
            };
            let (s, mean) = (&st[i], marks[i]);
            let mut r = rng(o, 41, turn);
            let mut all: Vec<(f64, Habit)> = (0..24)
                .map(|k| {
                    let mut b = Habit::plain(h, *s);
                    let (tops, sides, moves, quick): (&[&[OutsideKind]], &[&[OutsideKind]], &[Move], (f32, f32)) = match s {
                        Style::Gunline => (&[&[Gun, Gun, Gun, Gun], &[Gun, Gun, Gun, Pd], &[Gun, Gun, Sensor, Gun]], &[&[Emitter, Armour, Booster], &[Emitter, Armour, Missile], &[Armour, Emitter, Emitter], &[Emitter, Missile, Armour], &[Emitter, Emitter, Armour]], &[Move::HoldRange, Move::GetAbove, Move::GetBelow], (0.7, 1.2)),
                        Style::Lancer => (&[&[Beam, Beam, Beam, Beam], &[Beam, Beam, Beam, Gun], &[Beam, Beam, Gun, Beam], &[Beam, Gun, Beam, Beam]], &[&[Emitter, Booster, Armour], &[Emitter, Armour, Booster], &[Emitter, Missile, Armour], &[Emitter, Armour, Missile], &[Armour, Emitter, Armour]], &[Move::CloseIn, Move::Flank, Move::GetBelow, Move::GetAbove], (0.7, 1.3)),
                        Style::Missileer => (&[&[Gun, Gun, Gun, Gun], &[Gun, Gun, Pd, Gun], &[Gun, Beam, Gun, Beam]], &[&[Missile, Emitter, Missile, Missile], &[Missile, Missile, Emitter, Missile], &[Missile, Emitter, Missile, Armour]], &[Move::HoldRange, Move::KeepAway, Move::Flank, Move::GetAbove], (0.7, 1.3)),
                        Style::Brawler => (&[&[Gun, Beam, Gun], &[Gun, Gun, Beam], &[Beam, Gun, Beam], &[Gun, Gun, Gun, Gun]], &[&[Booster, Emitter, Armour], &[Armour, Emitter, Booster], &[Emitter, Armour, Booster], &[Armour, Booster, Emitter], &[Emitter, Booster, Armour]], &[Move::CloseIn], (0.9, 1.4)),
                        Style::Bulwark => (&[&[Gun, Gun, Pd, Gun], &[Gun, Gun, Gun, Gun], &[Gun, Beam, Gun, Gun], &[Gun, Gun, Beam, Pd]], &[&[Emitter, Armour, Armour], &[Emitter, Armour, Emitter], &[Armour, Emitter, Armour], &[Emitter, Armour, Missile]], &[Move::CloseIn, Move::HoldRange, Move::GetBelow, Move::GetAbove], (0.6, 1.1)),
                        Style::Skirmisher => (&[&[Gun, Beam, Beam], &[Gun, Gun, Beam], &[Beam, Gun, Gun], &[Gun, Gun, Gun]], &[&[Emitter, Booster, Missile], &[Emitter, Sensor, Armour], &[Emitter, Missile, Sensor], &[Missile, Emitter, Booster], &[Emitter, Booster, Armour]], &[Move::Flank, Move::GetAbove, Move::GetBelow], (1.0, 1.4)),
                        Style::Bomber => (&[&[Gun, Pd], &[Gun, Gun], &[Beam, Gun]], &[&[Emitter, Missile, Booster], &[Missile, Emitter, Booster], &[Emitter, Armour, Missile], &[Armour, Emitter, Booster], &[Emitter, Booster, Armour]], &[Move::CloseIn, Move::GetAbove], (0.8, 1.3)),
                        _ => (&[&[Gun, Beam, Gun, Pd], &[Gun, Beam, Gun, Gun], &[Gun, Gun, Beam, Pd], &[Gun, Gun, Beam, Gun]], &[&[Emitter, Missile, Armour], &[Emitter, Armour, Missile], &[Missile, Emitter, Armour], &[Armour, Emitter, Missile], &[Emitter, Missile, Booster]], &[Move::CloseIn, Move::Flank, Move::HoldRange, Move::GetBelow, Move::GetAbove], (0.8, 1.2)),
                    };
                    b.top = r.pick(tops).to_vec();
                    b.side = r.pick(sides).to_vec();
                    let step = |x: f32| (x * 20.0).round() / 20.0;
                    b.speed = step(r.range(quick.0, quick.1));
                    b.shield = step(r.range(0.7, 1.4));
                    b.ammo = step(r.range(0.9, 1.3));
                    b.repair = step(r.range(0.6, 1.4));
                    b.movement = if r.chance(0.75) { Some(*r.pick(moves)) } else { None };
                    b.target = if r.chance(0.5) { Some(*r.pick(&[Target::Weakest, Target::Nearest, Target::MostDangerous, Target::Biggest])) } else { None };
                    // Half of them stay close to how it is drawn now.
                    if k % 2 == 0 {
                        let was = &now[i];
                        let near = |a: f32, r: &mut Rng| (step(a) * step(r.range(0.85, 1.25))).clamp(0.6, 1.5);
                        b.speed = near(was.speed, &mut r);
                        b.shield = near(was.shield, &mut r);
                        b.ammo = near(was.ammo, &mut r);
                        b.repair = near(was.repair, &mut r);
                        if k % 4 == 0 {
                            (b.top, b.side) = (was.top.clone(), was.side.clone());
                        } else {
                            (b.movement, b.target) = (was.movement, was.target);
                        }
                    }
                    (0.0, b)
                })
                .collect();
            for (round, (games, keep)) in [(40, 6), (120, 3), (260, 1)].into_iter().enumerate() {
                for x in &mut all {
                    x.0 = play(&field, &drafts(&x.1, 6), i, games, 1 + round as u64);
                }
                all.sort_by(|a, b| (a.0 - FAIR).abs().total_cmp(&(b.0 - FAIR).abs()));
                all.truncate(keep);
            }
            let good = all.remove(0);
            eprintln!("{h} {}: {mean:.0} -> {:.0}", s.name(), good.0);
            if (good.0 - FAIR).abs() < (mean - FAIR).abs() - 2.0 {
                now[i] = good.1;
                field[i] = drafts(&now[i], 12);
                calm.fill(false);
            }
            calm[i] = true;
        }
        for b in now {
            if b != Habit::plain(h, b.style) {
                println!("{}", serde_json::to_string(&b).unwrap());
            }
        }
    }
}
/// What the winners of same-hull battles have more of: a rough guide to what is too good, one line a hull.
fn why(o: &Opt) {
    let names = ["shield", "plate", "guns", "racks", "speed", "repair", "hold", "away", "flank", "above", "below", "biggest", "weakest", "danger", "leader", "far", "beams"];
    let mut rows = vec![];
    for (h, n) in HULLS.iter().filter(|h| o.hull.as_ref().map_or(true, |x| h.0.contains(x.as_str()))) {
        let st = styles_of(h);
        let look = |f: &[Design]| -> Vec<f64> {
            let mut v = vec![0.0; names.len()];
            for d in f {
                let s = d.check().stats;
                let hp = s.hull_strength as f64;
                let dps = |k: &dyn Fn(&OutsidePart) -> bool| d.outside.iter().filter_map(|o| catalog().outside(&o.part)).filter(|p| k(p)).map(|p| (p.damage * p.barrels.max(p.tubes).max(1) as f32 / p.reload) as f64).sum::<f64>() / hp;
                v[0] += s.shield as f64 / hp;
                v[1] += s.armour as f64 / hp;
                v[2] += dps(&|p| p.kind == OutsideKind::Gun) * 10.0;
                v[16] += dps(&|p| p.kind == OutsideKind::Beam) * 10.0;
                v[3] += dps(&|p| p.kind == OutsideKind::Missile) * 10.0;
                v[4] += s.top_speed as f64 / 10.0;
                v[5] += s.repair as f64 / hp * 30.0;
                let m = d.orders.near.movement;
                for (i, k) in [Move::HoldRange, Move::KeepAway, Move::Flank, Move::GetAbove, Move::GetBelow].iter().enumerate() {
                    v[6 + i] += (m == *k) as i32 as f64;
                }
                for (i, k) in [Target::Biggest, Target::Weakest, Target::MostDangerous, Target::SameAsLeader].iter().enumerate() {
                    v[11 + i] += (d.orders.middle.target == *k) as i32 as f64;
                }
                v[15] += matches!(d.orders.middle.movement, Move::HoldRange | Move::KeepAway) as i32 as f64;
            }
            v.iter().map(|x| x / f.len() as f64).collect()
        };
        let (f, _, _) = trial(o.n, names.len() + 1, o.seed, |_| Env::Clear, |k| {
            let mut r = rng(o, 21, k);
            let i = r.below(st.len());
            let j = (i + 1 + r.below(st.len() - 1)) % st.len();
            // One drawing for the whole fleet, so that orders do not average out.
            let (a, b) = (vec![pick(h, st[i], &mut r); *n], vec![pick(h, st[j], &mut r); *n]);
            let x = look(&a).iter().zip(look(&b)).enumerate().map(|(i, (a, b))| (i + 1, a - b)).collect();
            Bout { a, b, x }
        });
        rows.push([short(h).to_string()].into_iter().chain((1..=names.len()).map(|i| format!("{:+.1}{}", f.b[i], if f.b[i].abs() > 2.0 * f.cov[i][i].sqrt() { "*" } else { "" }))).collect());
    }
    show(&["hull"].into_iter().chain(names).collect::<Vec<_>>(), &rows);
}
/// Whole fleets of one hull against whole fleets of another, same scrap.
fn hulls(o: &Opt) {
    let hs: Vec<&str> = HULLS.iter().map(|h| h.0).filter(|h| !h.starts_with("hauler")).collect();
    let cell = std::sync::Mutex::new(vec![(0usize, 0usize); o.n]);
    let (f, r, _) = trial(o.n, hs.len() + 1, o.seed, |k| ENVS[k / 2 % 6].1, |k| {
        let mut r = rng(o, 2, k);
        let i = r.below(hs.len());
        let j = (i + 1 + r.below(hs.len() - 1)) % hs.len();
        cell.lock().unwrap()[k] = (i, j);
        let st = |h: &str, r: &mut Rng| {
            let s = styles_of(h);
            // Bombers and carriers mostly do their own trade.
            if s.len() == 8 && r.chance(0.6) { s[0] } else { *r.pick(&s) }
        };
        let (sa, sb) = (st(hs[i], &mut r), st(hs[j], &mut r));
        let (a, b) = matched((hs[i], sa), (hs[j], sb), &mut r);
        Bout { a, b, x: vec![(i + 1, 1.0), (j + 1, -1.0)] }
    });
    let all: Vec<usize> = (1..=hs.len()).collect();
    println!("**Hulls: fleets of one hull against fleets of another, at equal scrap, every place.** {} battles, median {:.0} s, {:.0}% timed out. Cells are plain shares and rough.\n", o.n, mid(r.iter().map(|x| x.secs), 0.5), pct(&r, "time"));
    let cell = cell.into_inner().unwrap();
    let rows: Vec<Vec<String>> = (0..hs.len())
        .map(|i| {
            let mut v = vec![short(hs[i]).to_string(), pm(f.against(i + 1, &all))];
            for j in 0..hs.len() {
                let s: Vec<f64> = (0..o.n).filter_map(|k| if cell[k] == (i, j) { Some(r[k].y) } else if cell[k] == (j, i) { Some(1.0 - r[k].y) } else { None }).collect();
                v.push(if i == j { "-".into() } else { format!("{:.0}", share(&s).0) });
            }
            v
        })
        .collect();
    show(&["hull", "win %"].into_iter().chain(hs.iter().map(|h| short(h))).collect::<Vec<_>>(), &rows);
}
fn pct(r: &[Out], how: &str) -> f32 {
    100.0 * r.iter().filter(|x| x.how == how).count() as f32 / r.len().max(1) as f32
}
/// A squad a commander might send: hulls and styles at random, up to a budget.
pub fn squad(budget: f64, r: &mut Rng) -> Vec<(usize, usize, Design)> {
    let mut v = vec![];
    let mut left = budget;
    for _ in 0..30 {
        if v.len() >= 6 || left < 400.0 {
            break;
        }
        let i = r.below(10);
        let st = styles_of(HULLS[i].0);
        let s = if st[0] != Style::Balanced && r.chance(0.7) { st[0] } else { *r.pick(&st) };
        let d = pick(HULLS[i].0, s, r);
        let c = d.check().stats.scrap as f64;
        if c <= left * 1.04 {
            left -= c;
            v.push((i, Style::ALL.iter().position(|x| *x == s).unwrap(), d));
        }
    }
    v
}
/// Mixed fleets: what is a hull, and what is a style, worth inside a squad?
fn mixed(o: &Opt) {
    let (nh, ns) = (10, 10);
    let (_, r, xs) = trial(o.n, 1 + nh + ns, o.seed, |k| ENVS[k / 2 % 6].1, |k| {
        let mut r = rng(o, 3, k);
        let budget = [4500.0, 7000.0, 10000.0][k % 3];
        let (a, b) = (squad(budget, &mut r), squad(budget, &mut r));
        let mut x: BTreeMap<usize, f64> = BTreeMap::new();
        for (s, sign) in [(&a, 1.0), (&b, -1.0)] {
            let all: f64 = s.iter().map(|q| q.2.check().stats.scrap as f64).sum();
            for (h, st, d) in s {
                let part = d.check().stats.scrap as f64 / all * sign;
                *x.entry(1 + h).or_default() += part;
                *x.entry(1 + nh + st).or_default() += part;
            }
        }
        Bout { a: a.into_iter().map(|q| q.2).collect(), b: b.into_iter().map(|q| q.2).collect(), x: x.into_iter().collect() }
    });
    // Carriers fly the carrier style and nothing else does, so hulls and styles are each fitted without the other.
    let part = |from: usize, to: usize| fit(to, &xs.iter().zip(&r).map(|(x, r)| (x.iter().copied().filter(|c| c.0 == 0 || c.0 >= from && c.0 < to).collect(), r.y)).collect::<Vec<_>>());
    let (f, g) = (part(1, 1 + nh), part(1 + nh, 1 + nh + ns));
    println!("**Mixed squads.** {} battles between random squads of equal scrap (4,500, 7,000 or 10,000) in every place; median {:.0} s, {:.0}% timed out, {:.0}% drawn in all. Each number is the chance of a squad made only of that hull or style against the average squad. A tenth more scrap makes an even fight {:.0}%.\n", o.n, mid(r.iter().map(|x| x.secs), 0.5), pct(&r, "time"), 100.0 * r.iter().filter(|x| x.y == 0.5).count() as f32 / r.len() as f32, chance(f.b[0] * 0.0953));
    let hs: Vec<usize> = (1..=nh).collect();
    show(&["hull", "win %"], &(0..nh).map(|i| vec![short(HULLS[i].0).into(), pm(f.against(i + 1, &hs))]).collect::<Vec<_>>());
    let ss: Vec<usize> = (nh + 1..nh + 1 + ns - 1).collect();
    show(&["style", "win %"], &(0..ns - 1).map(|i| vec![Style::ALL[i].name().into(), pm(g.against(nh + 1 + i, &ss))]).collect::<Vec<_>>());
}
/// A hull with chosen parts on its mounts and the rest filled in by the yard.
pub fn made(hull: &str, seed: u64, style: Style, choose: impl Fn(&Mount, usize) -> Option<String>) -> Design {
    let h = catalog().hull(hull).unwrap();
    let mut d = Design::new("Test", hull);
    let mut seen: BTreeMap<Face, usize> = BTreeMap::new();
    let mut ms: Vec<&Mount> = h.mounts.iter().collect();
    ms.sort_by_key(|m| std::cmp::Reverse(m.size));
    for m in ms {
        let face = if m.face == Face::Bottom { Face::Top } else { m.face };
        let i = seen.entry(face).or_default();
        if let Some(p) = choose(m, *i) {
            if d.cannot_mount(&m.id, &p).is_none() {
                d.outside.push(Mounted { mount: m.id.clone(), part: p });
            }
        }
        *i += 1;
    }
    let mut d = autofill(&d, style);
    d.name = format!("Test {seed}");
    // The same orders for every version, or the test would be about orders.
    let m = [Move::CloseIn, Move::HoldRange, Move::Flank][seed as usize % 3];
    d.orders = Orders::all(Order { movement: m, target: Target::Nearest, fire: Fire::FireAll });
    d
}
fn sized(kind: &str, m: &Mount, most: Size) -> Option<String> {
    let k = m.size.min(most);
    let l = match k { Size::S => "s", Size::M => "m", _ => "l" };
    let id = format!("{kind}_{l}");
    if catalog().outside(&id).is_some() { Some(id) } else { None }
}
const SMALL: [&str; 10] = ["corvette_wren", "corvette_dart", "bomber_anvil", "bomber_kestrel", "destroyer_lark", "destroyer_shrike", "cruiser_bastion", "cruiser_halberd", "carrier_rookery", "carrier_gantry"];
/// The weapon families: every mount that takes one is given to it, the others carry plates, emitters and boosters.
const KINDS: [&str; 6] = ["guns", "rails", "beams", "missiles", "torpedoes", "mixed"];
fn armed(h: &str, k: usize, seed: u64, style: Style) -> Design {
    made(h, seed, style, |m, i| {
        let side = matches!(m.face, Face::Port | Face::Starboard);
        let gun = sized("gun", m, Size::L);
        match (side, KINDS[k]) {
            (true, "missiles") if i != 1 => sized("missile", m, Size::L),
            (true, "torpedoes") if i != 1 && m.size >= Size::M => Some("torpedo_m".into()),
            (true, "torpedoes") if i != 1 => sized("missile", m, Size::L),
            (true, "mixed") if i == 2 => sized("missile", m, Size::L),
            (true, _) if i == 1 => sized("emitter", m, Size::L),
            (true, _) => sized(if i == 0 { "armour" } else { "booster" }, m, Size::L),
            (false, "rails") if m.size >= Size::M => sized("rail", m, Size::L),
            (false, "beams") => sized("beam", m, Size::L),
            (false, "mixed") if i % 2 == 1 => sized("beam", m, Size::L),
            _ => gun,
        }
    })
}
/// The weapon families again, but each drawn by the yard in five styles, so that one lucky drawing does not speak for a weapon,
/// and flown against every class: a weapon that loses to its own sister ships may still be the one to bring against a cruiser.
fn weapons(o: &Opt) {
    let styles = [Style::Balanced, Style::Gunline, Style::Brawler, Style::Bulwark, Style::Skirmisher];
    let foes: [(&str, &[&str]); 5] = [
        ("own hull", &[]),
        ("corvettes, bombers", &["corvette_wren", "corvette_dart", "bomber_anvil", "bomber_kestrel"]),
        ("destroyers", &["destroyer_lark", "destroyer_shrike"]),
        ("cruisers", &["cruiser_bastion", "cruiser_halberd"]),
        ("carriers", &["carrier_rookery", "carrier_gantry"]),
    ];
    let mut rows = vec![];
    for h in SMALL.iter().filter(|h| o.hull.as_ref().map_or(true, |x| h.contains(x.as_str()))) {
        let ds: Vec<Vec<Design>> = (0..6).map(|k| (0..15).map(|s| armed(h, k, s / 5, styles[s as usize % 5])).collect()).collect();
        // A hull without a mount for it carries something else under that name.
        let outside = |k: usize| ds[k][0].outside.iter().map(|x| (&x.mount, &x.part)).collect::<BTreeMap<_, _>>();
        let ok: Vec<usize> = (0..6).filter(|k| !(0..*k).any(|j| outside(j) == outside(*k))).collect();
        let all: Vec<usize> = ok.iter().map(|k| k + 1).collect();
        let mut cols = vec![];
        for (q, (_, set)) in foes.iter().enumerate() {
            let (f, out, xs) = trial(o.n, 7, o.seed, |_| Env::Clear, |k| {
                let own = |i: usize, r: &mut Rng, n: usize| (0..n).map(|_| r.pick(&ds[i]).clone()).collect::<Vec<_>>();
                if q == 0 {
                    let mut r = rng(o, 20, k);
                    let i = r.below(ok.len());
                    let (i, j) = (ok[i], ok[(i + 1 + r.below(ok.len() - 1)) % ok.len()]);
                    let n = count_of(h);
                    return Bout { a: own(i, &mut r, n), b: own(j, &mut r, n), x: vec![(i + 1, 1.0), (j + 1, -1.0)] };
                }
                // The same enemy for every family.
                let mut r = rng(o, 20 + q as u64, k / ok.len());
                let i = ok[k % ok.len()];
                let foe = *r.pick(set);
                let st = styles_of(foe);
                let foes: Vec<Design> = (0..6).map(|_| pick(foe, *r.pick(&st), &mut r)).collect();
                let one = scrap(&ds[0][..5]) / 5.0;
                let (n, m) = (1..=6).flat_map(|n| (1..=6).map(move |m| (n, m))).filter(|(n, m)| (*n as f64 * one).max(scrap(&foes[..*m])) < 13_000.0).min_by(|a, b| {
                    let far = |(n, m): &(usize, usize)| { let (x, y) = (*n as f64 * one, scrap(&foes[..*m])); (x / y).ln().abs() * 10.0 + ((x + y) / 14000.0 - 1.0).abs() };
                    far(a).total_cmp(&far(b))
                }).unwrap();
                Bout { a: own(i, &mut r, n), b: foes[..m].to_vec(), x: vec![(i + 1, 1.0)] }
            });
            let won = |k: usize| share(&xs.iter().zip(&out).filter(|(x, _)| x.contains(&(k + 1, 1.0))).map(|(_, o)| o.y).collect::<Vec<_>>()).0;
            cols.push(ok.iter().map(|k| if q == 0 { pm(f.against(k + 1, &all)) } else { format!("{} ({:.0})", pm(f.against(k + 1, &all)), won(*k)) }).collect::<Vec<_>>());
        }
        for (a, k) in ok.iter().enumerate() {
            rows.push([if a == 0 { short(h).to_string() } else { String::new() }, KINDS[*k].to_string()].into_iter().chain(cols.iter().map(|c| c[a].clone())).collect());
        }
    }
    println!("**Weapons, by who they meet.** One family of weapon on every mount that takes it, each drawn in five styles, corrected to equal scrap; {} battles a cell group. 50 = as good as that hull's other weapons against the same enemy; in brackets, the plain share of battles won.\n", o.n);
    show(&["hull", "weapon"].into_iter().chain(foes.iter().map(|f| f.0)).collect::<Vec<_>>(), &rows);
}
fn families(o: &Opt) {
    let kinds = KINDS;
    let build = |h: &str, k: usize, seed: u64| armed(h, k, seed, Style::Balanced);
    let mut rows = vec![];
    for h in SMALL.iter().filter(|h| o.hull.as_ref().map_or(true, |x| h.contains(x.as_str()))) {
        let ds: Vec<Vec<Design>> = (0..6).map(|k| (0..3).map(|s| build(h, k, s)).collect()).collect();
        let n = count_of(h);
        if std::env::var("PARTS").is_ok() {
            // What the yard made of each, so that a poor row can be told from a poor drawing.
            for (k, v) in ds.iter().enumerate() {
                let s = v[0].check().stats;
                eprintln!("{} {}: scrap {} shield {:.0} speed {:.0} ammo {:.0} s power {:.0} s fire {:?} repair {:.0} fighters {} | {}", short(h), kinds[k], s.scrap, s.shield, s.top_speed, s.ammo_lasts, s.power_lasts, s.firepower.map(|x| x.round()), s.repair, s.fighters, v[0].outside.iter().map(|o| o.part.as_str()).collect::<Vec<_>>().join(" "));
            }
        }
        let (f, _, _) = trial(o.n, 7, o.seed, |_| Env::Clear, |k| {
            let mut r = rng(o, 4, k);
            let i = r.below(6);
            let j = (i + 1 + r.below(5)) % 6;
            Bout { a: (0..n).map(|_| r.pick(&ds[i]).clone()).collect(), b: (0..n).map(|_| r.pick(&ds[j]).clone()).collect(), x: vec![(i + 1, 1.0), (j + 1, -1.0)] }
        });
        let all: Vec<usize> = (1..=6).collect();
        rows.push([short(h).to_string()].into_iter().chain((1..=6).map(|i| pm(f.against(i, &all)))).collect());
    }
    println!("**Weapon families**, same hull, same yard filling the inside, corrected to equal scrap. {} battles a row. Rails and torpedoes need unlocking.\n", o.n);
    show(&["hull", "guns", "rails", "beams", "missiles", "torpedoes", "mixed"], &rows);
}
/// Filling big mounts with small parts: when is that right?
fn sizes(o: &Opt) {
    let kinds = ["gun", "beam", "missile", "pd", "emitter", "armour", "booster", "sensor"];
    let foes = ["small ships", "same class", "bigger ships", "carriers"];
    let mut rows = vec![];
    for kind in kinds {
        let side = matches!(kind, "missile" | "emitter" | "booster" | "armour");
        let h = "destroyer_lark";
        let ds: Vec<Vec<Design>> = [Size::S, Size::M, Size::L]
            .iter()
            .map(|sz| {
                (0..3)
                    .map(|s| {
                        made(h, s, Style::Balanced, |m, i| {
                            let on_side = matches!(m.face, Face::Port | Face::Starboard);
                            if on_side == side && (kind == "gun" || kind == "beam" || i >= 1 && !(kind == "emitter" || kind == "missile") || (kind == "emitter" || kind == "missile") && i == 0) {
                                return sized(kind, m, *sz).or_else(|| sized(kind, m, Size::M));
                            }
                            None
                        })
                    })
                    .collect()
            })
            .collect();
        for (fi, foe) in foes.iter().enumerate() {
            let (f, _, _) = trial(o.n, 4, o.seed, |_| Env::Clear, |k| {
                let mut r = rng(o, 5, k / 3);
                let i = k % 3;
                let n = [1, 3, 3, 2][fi];
                let a: Vec<Design> = (0..n).map(|q| ds[i][(q + k / 3) % 3].clone()).collect();
                let cost = scrap(&ds[1][..1]) * n as f64;
                let mut b = vec![];
                let set: &[&str] = [&["corvette_wren", "corvette_dart", "bomber_anvil", "bomber_kestrel"][..], &["destroyer_lark", "destroyer_shrike"], &["cruiser_bastion", "cruiser_halberd"], &["carrier_rookery", "carrier_gantry"]][fi];
                while b.len() < 6 && scrap(&b) < cost * 0.93 {
                    let h = *r.pick(set);
                    let st = styles_of(h);
                    b.push(pick(h, if st[0] != Style::Balanced { st[0] } else { *r.pick(&st) }, &mut r));
                }
                Bout { a, b, x: vec![(i + 1, 1.0)] }
            });
            // The foe is shared by all three, so only the differences matter.
            rows.push(vec![if fi == 0 { kind.to_string() } else { String::new() }, foe.to_string(), pm(f.against(1, &[1, 2, 3])), pm(f.against(2, &[1, 2, 3])), pm(f.against(3, &[1, 2, 3]))]);
        }
    }
    println!("**Part sizes.** One to three Larks whose mounts of one kind are filled with parts no larger than S, M or L, against fleets of about the same scrap; cost differences taken out. {} battles a row. 50 = as good as the other sizes.\n", o.n);
    show(&["part", "against", "S", "M", "L"], &rows);
}
/// Take one part away (or shrink it) and see what it was worth.
fn parts(o: &Opt) {
    let c = catalog();
    let mut rows = vec![];
    let ids: Vec<(String, bool)> = c.inside.iter().filter(|p| p.unlock.is_none() && p.kind != InsideKind::Cargo).map(|p| (p.id.clone(), true)).chain(c.outside.iter().filter(|p| p.unlock.is_none()).map(|p| (p.id.clone(), false))).collect();
    let everything: Vec<&Design> = pool().iter().filter(|(k, _)| !k.0.starts_with("hauler")).flat_map(|(_, v)| v).collect();
    for (id, inside) in ids {
        let users: Vec<&Design> = everything.iter().copied().filter(|d| if inside { d.inside.iter().any(|p| p.part == id) } else { d.outside.iter().any(|p| p.part == id) }).collect();
        if users.is_empty() {
            rows.push(vec![id, "no draft uses it".into(), String::new(), String::new()]);
            continue;
        }
        let cost = c.inside(&id).map(|p| p.scrap).or(c.outside(&id).map(|p| p.scrap)).unwrap() as f64;
        let share_ = std::sync::Mutex::new(vec![0.0; o.n]);
        let out = many(o.n, |k| {
            let mut r = rng(o, 6, k / 4);
            let d = (*r.pick(&users)).clone();
            let n = count_of(&d.hull).min(3);
            let mut e = d.clone();
            if inside {
                e.inside.retain(|p| p.part != id);
                e.main = None;
            } else {
                e.outside.retain(|p| p.part != id);
            }
            let (a, b) = (vec![d.clone(); n], vec![e.clone(); n]);
            share_.lock().unwrap()[k] = (scrap(&a) / scrap(&b)).ln();
            battle(&a, &b, k as u64 / 2 * 31 + o.seed, Env::Clear)
        });
        let (p, e) = share(&out.iter().map(|o| o.y).collect::<Vec<_>>());
        let s = share_.into_inner().unwrap();
        rows.push(vec![id, format!("{}", users.len()), pm((p, e)), format!("{:.0}", 100.0 * s.iter().sum::<f64>() / s.len() as f64), format!("{cost:.0}")]);
    }
    println!("**What each part is worth.** The same ships with and without every part of one kind and size, {} battles a row. \"wins\" is how often the ships that kept it win; \"dearer by\" is what it added to their cost.\n", o.n);
    rows.iter_mut().for_each(|r| r.resize(5, String::new()));
    show(&["part", "drafts using it", "wins", "dearer by %", "scrap each"], &rows);
}
/// `sdsim balance swap --from booster_m --to sensor_m [--hull lark]`: drafts that carry one part, against the same drafts with
/// the first of them (or, on the sides, the first pair) changed for the other. In every place, at equal scrap.
fn swap(o: &Opt, from: &str, to: &str) {
    let c = catalog();
    let mut rows = vec![];
    for (h, n) in HULLS.iter().filter(|h| !h.0.starts_with("hauler") && o.hull.as_ref().map_or(true, |x| h.0.contains(x.as_str()))) {
        let hull = c.hull(h).unwrap();
        let mut made = vec![];
        for d in pool().iter().filter(|(k, _)| k.0 == *h).flat_map(|(_, v)| v) {
            let Some(i) = d.outside.iter().position(|x| x.part == from) else { continue };
            let mut e = d.clone();
            e.outside[i].part = to.into();
            let at = e.outside[i].mount.clone();
            let twin = at.replacen("port", "starboard", 1);
            if twin != at {
                if let Some(k) = e.outside.iter().position(|x| x.mount == twin && x.part == from) {
                    e.outside[k].part = to.into();
                }
            }
            if hull.mounts.iter().any(|m| m.id == at) && e.check().buildable() {
                made.push((d.clone(), e));
            }
        }
        if made.is_empty() {
            continue;
        }
        let x = std::sync::Mutex::new(0.0);
        let out = many(o.n, |k| {
            let mut r = rng(o, 16, k / 2);
            let (d, e) = r.pick(&made).clone();
            *x.lock().unwrap() += (scrap(std::slice::from_ref(&e)) / scrap(std::slice::from_ref(&d))).ln() / o.n as f64;
            battle(&vec![e; *n], &vec![d; *n], k as u64 / 2 * 31 + o.seed, ENVS[k / 2 % 6].1)
        });
        let (p, e) = share(&out.iter().map(|o| o.y).collect::<Vec<_>>());
        let q = (p / 100.0).clamp(0.02, 0.98);
        rows.push(vec![short(h).into(), format!("{}", made.len()), pm((chance((q / (1.0 - q)).ln() - SLOPE * *x.lock().unwrap()), e)), pm((p, e))]);
    }
    println!("**{from} changed for {to}.** {} battles a row.\n", o.n);
    show(&["hull", "drafts", "wins, equal scrap", "wins, plain"], &rows);
}
/// Three ships drawn by the yard around one computer, with different orders.
fn around(h: &str, id: &str) -> Vec<Design> {
    let hull = catalog().hull(h).unwrap();
    let part = catalog().inside(id).unwrap();
    (0..3u64)
        .filter_map(|s| {
            let mut d = Design::new("Test", h);
            let mut best: Option<(i32, Placed)> = None;
            for deck in 0..hull.decks.len() {
                for x in 0..hull.length {
                    for z in 0..hull.width {
                        let p = Placed { part: id.to_string(), deck, x, z, rot: false };
                        if d.cannot_place(&p, None).is_none() {
                            let far = (2 * x + part.w - hull.length).abs() + 2 * (2 * z + part.d - hull.width).abs() + if (x - hull.lift.x).abs() < 3 { 3 } else { 0 };
                            if best.as_ref().map_or(true, |b| far < b.0) {
                                best = Some((far, p));
                            }
                        }
                    }
                }
            }
            d.inside.push(best?.1);
            d.main = Some(0);
            let mut d = autofill(&d, [Style::Balanced, Style::Gunline, Style::Brawler][s as usize]);
            d.orders = Orders::all(Order { movement: [Move::HoldRange, Move::CloseIn, Move::Flank][s as usize], target: Target::Nearest, fire: Fire::FireAll });
            Some(d)
        })
        .collect()
}
/// How differently the computers fly, read off the tracks: the same three ships with each, against the same enemy.
fn motion(o: &Opt) {
    let mut rows = vec![];
    for h in ["corvette_wren", "destroyer_lark", "cruiser_halberd"] {
        for id in ["computer_s", "computer_m", "computer_l", "computer_gunner_m", "computer_pilot_m"] {
            let ds = around(h, id);
            if ds.is_empty() {
                continue;
            }
            let foe = draft_habit(&Habit::plain(h, Style::Balanced), 5).unwrap();
            // Ticks looked at, squared distance from where a straight line led, the side slip, the share of shots that hit and were hit by.
            let mut v = [0.0f64; 8];
            for k in 0..o.n {
                let a = ds[k % ds.len()].clone();
                let r = battle::run(&battle(&[a], &[foe.clone()], k as u64, Env::Clear));
                let end = r.events.iter().find(|e| matches!(e.what, What::Drifting | What::ShipLost { .. } | What::BackupOn { .. } | What::ComputerLost { .. })).map_or(r.frames.len(), |e| e.tick as usize / 3).min(r.frames.len());
                for w in 60..end.saturating_sub(15) {
                    let (a, b, c) = (&r.frames[w - 1].ships[0], &r.frames[w].ships[0], &r.frames[w + 15].ships[0]);
                    let vel = (b.pos - a.pos) * 10.0;
                    v[0] += 1.0;
                    v[1] += c.pos.dist(b.pos + vel * 1.5) as f64;
                    let bow = sd_core::math::v3(sd_core::math::cos(b.yaw), 0.0, sd_core::math::sin(b.yaw));
                    let along = vel.dot(bow);
                    v[2] += (vel - bow * along).len() as f64;
                }
                v[3] += r.outcome.ships[0].shots as f64;
                v[4] += r.outcome.ships[0].hits as f64;
                v[5] += r.outcome.ships[1].shots as f64;
                v[6] += r.outcome.ships[1].hits as f64;
            }
            rows.push(vec![short(h).into(), catalog().inside(id).unwrap().name.clone(), format!("{:.1}", v[1] / v[0]), format!("{:.1}", v[2] / v[0]), format!("{:.0}%", 100.0 * v[4] / v[3]), format!("{:.0}%", 100.0 * v[6] / v[5])]);
        }
    }
    println!("**How computers fly.** The same ships with each computer against the same enemy, one against one, {} battles a row, until the first computer is hit. \"Leaves a straight line\" is how far the ship is, after 1.5 seconds, from where its course pointed.\n", o.n);
    show(&["hull", "computer", "leaves a straight line by", "slips sideways at", "its shots hit", "shots at it hit"], &rows);
}
fn computers(o: &Opt) {
    let ids = ["computer_s", "computer_m", "computer_l", "computer_gunner_m", "computer_pilot_m"];
    let mut rows = vec![];
    for h in SMALL.iter().filter(|h| o.hull.as_ref().map_or(true, |x| h.contains(x.as_str()))) {
        let ds: Vec<Vec<Design>> = ids
            .iter()
            .map(|id| around(h, id))
            .collect();
        let n = count_of(h);
        let ok: Vec<usize> = (0..ids.len()).filter(|i| !ds[*i].is_empty()).collect();
        let (f, _, _) = trial(o.n, 6, o.seed, |_| Env::Clear, |k| {
            let mut r = rng(o, 7, k);
            let i = r.below(ok.len());
            let j = (i + 1 + r.below(ok.len() - 1)) % ok.len();
            let (i, j) = (ok[i], ok[j]);
            Bout { a: (0..n).map(|_| r.pick(&ds[i]).clone()).collect(), b: (0..n).map(|_| r.pick(&ds[j]).clone()).collect(), x: vec![(i + 1, 1.0), (j + 1, -1.0)] }
        });
        let all: Vec<usize> = ok.iter().map(|i| i + 1).collect();
        rows.push([short(h).to_string()].into_iter().chain((0..5).map(|i| if ok.contains(&i) { pm(f.against(i + 1, &all)) } else { "-".into() })).collect());
    }
    println!("**Computers**, same hull, the yard filling in around each, corrected to equal scrap. {} battles a row.\n", o.n);
    show(&["hull", "S", "M", "L", "gunner", "pilot"], &rows);
}
const MOVES: [(&str, Move); 7] = [("close in", Move::CloseIn), ("hold range", Move::HoldRange), ("keep away", Move::KeepAway), ("flank", Move::Flank), ("get above", Move::GetAbove), ("get below", Move::GetBelow), ("escort", Move::Escort)];
const AIMS: [(&str, Target); 6] = [("nearest", Target::Nearest), ("biggest", Target::Biggest), ("weakest", Target::Weakest), ("most dangerous", Target::MostDangerous), ("fighters", Target::Fighters), ("same as leader", Target::SameAsLeader)];
const FIRES: [(&str, Fire); 4] = [("fire all", Fire::FireAll), ("save ammo", Fire::SaveAmmo), ("guns only", Fire::GunsOnly), ("missiles only", Fire::MissilesOnly)];
/// The same squad on both sides, told different things.
fn orders(o: &Opt) {
    let kinds = ["any", "destroyers", "corvettes", "with carriers", "gas giant", "beams", "missiles", "mixed sizes"];
    let mut fits = vec![];
    for (q, _) in kinds.iter().enumerate() {
        let n = if q == 0 { o.n } else { o.n / 2 };
        let (f, _, _) = trial(n, 1 + 7 + 6 + 4, o.seed, |k| if q == 4 { Env::Giant } else if q == 0 { ENVS[[0, 1, 2, 3, 5][k / 2 % 5]].1 } else { Env::Clear }, |k| {
            let mut r = rng(o, 80 + q as u64, k / 2);
            let any = |r: &mut Rng| *r.pick(&Style::FIGHTING);
            let mut ships: Vec<Design> = match q {
                1 => (0..3).map(|_| { let s = any(&mut r); pick(["destroyer_lark", "destroyer_shrike"][r.below(2)], s, &mut r) }).collect(),
                2 => (0..5).map(|_| { let s = any(&mut r); pick(["corvette_wren", "corvette_dart"][r.below(2)], s, &mut r) }).collect(),
                3 => vec![pick(["carrier_rookery", "carrier_gantry"][r.below(2)], Style::Carrier, &mut r), pick("destroyer_lark", Style::Balanced, &mut r), pick("corvette_wren", Style::Balanced, &mut r)],
                5 => (0..3).map(|_| pick("destroyer_lark", Style::Lancer, &mut r)).collect(),
                6 => (0..3).map(|_| pick("destroyer_lark", Style::Missileer, &mut r)).collect(),
                7 => { let mut v = vec![]; for h in ["cruiser_bastion", "destroyer_lark", "corvette_wren", "corvette_wren"] { let s = any(&mut r); v.push(pick(h, s, &mut r)); } v }
                _ => squad(7000.0, &mut r).into_iter().map(|q| q.2).collect(),
            };
            if ships.is_empty() {
                ships.push(pick("destroyer_lark", Style::Balanced, &mut r));
            }
            let mut r = rng(o, 90 + q as u64, k);
            let mut told = |x: &mut Vec<(usize, f64)>, sign: f64| {
                let (m, t, f) = (r.below(7), r.below(6), if r.chance(0.55) { 0 } else { r.below(4) });
                x.extend([(1 + m, sign), (8 + t, sign), (14 + f, sign)]);
                let mut v = ships.clone();
                v.iter_mut().for_each(|d| d.orders = Orders::all(Order { movement: MOVES[m].1, target: AIMS[t].1, fire: FIRES[f].1 }));
                v
            };
            let mut x = vec![];
            let (a, b) = (told(&mut x, 1.0), told(&mut x, -1.0));
            Bout { a, b, x }
        });
        fits.push(f);
    }
    println!("**Orders.** The same squad on both sides, each told something at random at every range. {} battles in the first column, {} in each of the others.\n", o.n, o.n / 2);
    let head: Vec<&str> = ["order"].into_iter().chain(kinds).collect();
    for (at, names) in [(1, MOVES.map(|m| m.0).to_vec()), (8, AIMS.map(|m| m.0).to_vec()), (14, FIRES.map(|m| m.0).to_vec())] {
        let g: Vec<usize> = (at..at + names.len()).collect();
        show(&head, &names.iter().enumerate().map(|(i, n)| [n.to_string()].into_iter().chain(fits.iter().map(|f| pm(f.against(at + i, &g)))).collect()).collect::<Vec<_>>());
    }
}
/// What each place favours.
fn places(o: &Opt) {
    let mut rows: Vec<Vec<String>> = Style::ALL[..9].iter().map(|s| vec![s.name().to_string()]).collect();
    let mut info = vec![vec!["median seconds".to_string()], vec!["timed out %".into()]];
    for (_, e) in ENVS {
        let (f, r, _) = trial(o.n, 10, o.seed, |_| e, |k| {
            let mut r = rng(o, 9, k);
            let (a, b) = (squad(7000.0, &mut r), squad(7000.0, &mut r));
            let mut x: BTreeMap<usize, f64> = BTreeMap::new();
            for (s, sign) in [(&a, 1.0), (&b, -1.0)] {
                let all: f64 = s.iter().map(|q| q.2.check().stats.scrap as f64).sum();
                for (_, st, d) in s {
                    *x.entry(1 + st).or_default() += d.check().stats.scrap as f64 / all * sign;
                }
            }
            Bout { a: a.into_iter().map(|q| q.2).collect(), b: b.into_iter().map(|q| q.2).collect(), x: x.into_iter().collect() }
        });
        let g: Vec<usize> = (1..10).collect();
        for i in 0..9 {
            rows[i].push(pm(f.against(i + 1, &g)));
        }
        info[0].push(format!("{:.0}", mid(r.iter().map(|x| x.secs), 0.5)));
        info[1].push(format!("{:.0}", pct(&r, "time")));
    }
    rows.extend(info);
    println!("**Places.** Mixed squads of 7,000 scrap, {} battles in each place.\n", o.n);
    show(&["style"].into_iter().chain(ENVS.map(|e| e.0)).collect::<Vec<_>>(), &rows);
}
fn ambush(o: &Opt) {
    pool();
    let mut rows = vec![];
    for (name, e) in ENVS.iter().skip(1) {
        for (w, small) in [("one destroyer each", 0), ("squads", 1)] {
            let out = many(o.n, |k| {
                let mut r = rng(o, 10, k);
                let mk = |r: &mut Rng| if small == 0 { let s = *r.pick(&Style::FIGHTING); vec![pick("destroyer_lark", s, r)] } else { squad(7000.0, r).into_iter().map(|q| q.2).collect() };
                // The same ships on both sides: only the surprise differs.
                let a = mk(&mut r);
                let mut s = battle(&a, &a, k as u64, *e);
                s.ambush = Some(0);
                s
            });
            rows.push(vec![name.to_string(), w.into(), pm(share(&out.iter().map(|x| x.y).collect::<Vec<_>>())), format!("{:.0}", mid(out.iter().map(|x| x.secs), 0.5)), format!("{:.0}%", pct(&out, "time"))]);
        }
    }
    println!("**Ambush.** The same ships on both sides, one side lying in wait. {} battles a row.\n", o.n);
    show(&["place", "ships", "ambusher wins", "seconds", "timed out"], &rows);
}
fn raids(o: &Opt) {
    use Style::*;
    let squads: [(&str, Vec<(&str, Style)>); 9] = [
        ("2 bombers + destroyer", vec![("destroyer_lark", Balanced), ("bomber_anvil", Bomber), ("bomber_anvil", Bomber)]),
        ("2 fast bombers + 2 corvettes", vec![("bomber_kestrel", Bomber), ("bomber_kestrel", Bomber), ("corvette_wren", Balanced), ("corvette_wren", Balanced)]),
        ("4 bombers, no escort", vec![("bomber_anvil", Bomber); 4]),
        ("2 destroyers", vec![("destroyer_lark", Balanced); 2]),
        ("2 lancers", vec![("destroyer_lark", Lancer); 2]),
        ("2 missile destroyers", vec![("destroyer_lark", Missileer); 2]),
        ("5 corvettes", vec![("corvette_wren", Balanced); 5]),
        ("1 cruiser", vec![("cruiser_bastion", Balanced)]),
        ("1 carrier", vec![("carrier_rookery", Carrier)]),
    ];
    pool();
    let mut rows = vec![];
    for (name, s) in &squads {
        let mut row = vec![name.to_string()];
        let mut cost = 0.0;
        for (tier, guard) in [(1u8, false), (1, true), (2, false), (2, true), (3, false)] {
            let out = many(o.n, |k| {
                let mut r = rng(o, 11, k);
                let a: Vec<Design> = s.iter().map(|(h, st)| pick(h, *st, &mut r)).collect();
                let g: Vec<Design> = if guard { vec![pick("destroyer_lark", Balanced, &mut r)] } else { vec![] };
                let mut b = battle(&a, &g, k as u64, Env::Clear);
                b.base = Some(BaseSetup { name: "Base".into(), walls: 1.0, guns: vec![1.0; [2, 4, 6][tier as usize - 1]], tier });
                b
            });
            let win = 100.0 * out.iter().filter(|x| x.walls <= 0.05).count() as f64 / o.n as f64;
            row.push(format!("{win:.0}% down, {:.0}% hull left", 100.0 * out.iter().map(|x| x.left[0]).sum::<f32>() / o.n as f32));
            let mut r = rng(o, 11, 0);
            cost = scrap(&s.iter().map(|(h, st)| pick(h, *st, &mut r)).collect::<Vec<_>>());
        }
        row.insert(1, format!("{cost:.0}"));
        rows.push(row);
    }
    println!("**Raids in one pass.** How often the walls come down, and what is left of the raiders. {} battles a cell. Guarded = one destroyer in the dock.\n", o.n);
    show(&["raiders", "scrap", "depot or slip", "slip, guarded", "yard", "yard, guarded", "foundry"], &rows);
}
fn length(o: &Opt) {
    pool();
    let mut rows = vec![];
    for (h, _) in HULLS.iter().take(10) {
        let class = catalog().hull(h).unwrap().class;
        for n in [1usize, 4] {
            let out = many(o.n, |k| {
                let mut r = rng(o, 12, k);
                let own = Style::natural(class);
                let st = |r: &mut Rng| if own != Style::Balanced && r.chance(0.7) { own } else { *r.pick(&styles_of(h)) };
                let (s, t) = (st(&mut r), st(&mut r));
                battle(&fleet(h, s, n, &mut r), &fleet(h, t, n, &mut r), k as u64, Env::Clear)
            });
            let t = |p| format!("{:.0}", mid(out.iter().map(|x| x.secs), p));
            rows.push(vec![format!("{} {n} v {n}", short(h)), t(0.1), t(0.5), t(0.9), format!("{:.0}%", pct(&out, "time")), format!("{:.0}%", 100.0 * out.iter().filter(|x| x.y == 0.5).count() as f32 / o.n as f32)]);
        }
    }
    println!("**How long battles last**, seconds. {} battles a row.\n", o.n);
    show(&["battle", "shortest tenth", "middle", "longest tenth", "timed out", "draws"], &rows);
}
/// The same fleets, nothing exchanged: does it matter which side of the setup you are?
fn sides(o: &Opt) {
    pool();
    let mut rows = vec![];
    for (name, small) in [("one ship each", true), ("squads", false)] {
        // `many` flips odd battles, so a score counts for side 0 on even ones and side 1 on odd ones.
        let out = many(o.n, |k| {
            let mut r = rng(o, 13, k);
            let a: Vec<Design> = if small { vec![{ let h = HULLS[k / 2 % 10].0; let s = *r.pick(&styles_of(h)); pick(h, s, &mut r) }] } else { squad(7000.0, &mut r).into_iter().map(|q| q.2).collect() };
            battle(&a, &a, k as u64, ENVS[k / 2 % 6].1)
        });
        let v: Vec<f64> = out.iter().enumerate().map(|(k, x)| if k % 2 == 0 { x.y } else { 1.0 - x.y }).collect();
        rows.push(vec![name.into(), pm(share(&v))]);
    }
    println!("**Fair to both sides.** The same ships on both sides; how often side 0 wins. {} battles a row.\n", o.n);
    show(&["battle", "side 0 wins"], &rows);
}
/// Do answers answer?
fn counters(o: &Opt) {
    pool();
    let mut rows = vec![];
    let mut sums = [vec![], vec![], vec![]];
    for h in ["corvette_wren", "destroyer_lark", "cruiser_bastion"].iter().filter(|h| o.hull.as_ref().map_or(true, |x| h.contains(x.as_str()))) {
        let n = [3, 2, 1][["corvette_wren", "destroyer_lark", "cruiser_bastion"].iter().position(|x| x == h).unwrap()];
        for s in Style::FIGHTING {
            let mut cells = vec![format!("{} {}", short(h), s.name())];
            for way in 0..3 {
                let x = std::sync::Mutex::new(vec![0.0; o.n]);
                let out = many(o.n, |k| {
                    let mut r = rng(o, 14, k);
                    let foe = fleet(h, s, n, &mut r);
                    let one = |m: usize| match way {
                        0 => pick(h, Style::Balanced, &mut Rng::new(k as u64 * 91 + m as u64)),
                        1 => counter(&foe, h, &[], k as u64 * 17 + m as u64).design,
                        _ => counter_tried(&foe, h, &[], k as u64 * 17 + m as u64, 3).design,
                    };
                    let a: Vec<Design> = if way == 2 { vec![one(0); n] } else { (0..n).map(one).collect() };
                    x.lock().unwrap()[k] = (scrap(&a) / scrap(&foe)).ln();
                    battle(&a, &foe, k as u64, Env::Clear)
                });
                // Costs differ, so the plain share is brought to equal scrap with the usual slope.
                let x = x.into_inner().unwrap();
                let v: Vec<f64> = out.iter().map(|x| x.y).collect();
                let (p, e) = share(&v);
                let q = (p / 100.0).clamp(0.02, 0.98);
                let fair = chance((q / (1.0 - q)).ln() - SLOPE * x.iter().sum::<f64>() / x.len() as f64);
                sums[way].push(fair);
                cells.push(pm((fair, e)));
            }
            rows.push(cells);
        }
    }
    println!("**Answers.** Drafts meant to beat a style they have seen, against an ordinary balanced draft; at equal scrap. {} battles a cell.\n", o.n);
    rows.push(["mean".to_string()].into_iter().chain(sums.iter().map(|v| format!("{:.0}", v.iter().sum::<f64>() / v.len() as f64))).collect());
    show(&["seen", "balanced draft", "`counter`", "`counter_tried`"], &rows);
}
/// Usual gain in the log of the odds for each e-fold of scrap; see `mixed`, which prints it fresh.
const SLOPE: f64 = 3.0;
fn foreman_table(o: &Opt) {
    pool();
    let mut rows = vec![];
    for (name, thin) in [("finished drafts", false), ("half-finished drafts", true)] {
        for h in ["corvette_wren", "destroyer_lark", "cruiser_bastion"] {
            let x = std::sync::Mutex::new(vec![0.0; o.n]);
            let out = many(o.n, |k| {
                let mut r = rng(o, 15, k);
                let s = *r.pick(&Style::FIGHTING);
                let mut d = pick(h, s, &mut r);
                if thin {
                    let c = catalog();
                    let mut i = 0;
                    d.inside.retain(|p| {
                        i += 1;
                        let k = c.inside(&p.part).unwrap().kind;
                        matches!(k, InsideKind::Generator | InsideKind::Fuel) || i <= 8 || i % 3 != 0
                    });
                    d.main = None;
                }
                let f = foreman(std::slice::from_ref(&d), &["vaulted_ammo".into(), "foamed_fuel".into()], k as u64).design;
                let n = 2;
                x.lock().unwrap()[k] = f.check().stats.scrap as f64 / d.check().stats.scrap as f64 - 1.0;
                battle(&vec![f; n], &vec![d; n], k as u64, Env::Clear)
            });
            let x = x.into_inner().unwrap();
            rows.push(vec![name.into(), short(h).into(), pm(share(&out.iter().map(|x| x.y).collect::<Vec<_>>())), format!("{:+.0}%", 100.0 * x.iter().sum::<f64>() / x.len() as f64)]);
        }
    }
    println!("**The Foreman's copies** against the ships they were copied from. {} battles a row.\n", o.n);
    show(&["copied from", "hull", "Foreman wins", "costs more by"], &rows);
}

pub fn run(a: &[String]) {
    let num = |k: &str| a.iter().position(|x| x == k).and_then(|i| a.get(i + 1)).and_then(|v| v.parse::<u64>().ok());
    let word = |k: &str| a.iter().position(|x| x == k).and_then(|i| a.get(i + 1)).cloned();
    let _ = THREADS.set(num("--threads").unwrap_or(2).clamp(1, 16) as usize);
    let what = a.first().map(|s| s.as_str()).unwrap_or("help");
    let table = |name: &str| {
        let (n, f): (usize, fn(&Opt)) = match name {
            "styles" => (240, styles),
            "why" => (600, why),
            "tune" => (0, tune),
            "motion" => (30, motion),
            "hulls" => (900, hulls),
            "mixed" => (1200, mixed),
            "families" => (240, families),
            "weapons" => (360, weapons),
            "sizes" => (150, sizes),
            "parts" => (60, parts),
            "computers" => (240, computers),
            "orders" => (1200, orders),
            "places" => (400, places),
            "ambush" => (300, ambush),
            "raids" => (60, raids),
            "length" => (120, length),
            "sides" => (1000, sides),
            "counters" => (60, counters),
            "foreman" => (120, foreman_table),
            "drafts" => (0, drafts),
            _ => return println!("{HELP}"),
        };
        let t = std::time::Instant::now();
        f(&Opt { n: num("--n").map_or(n, |n| n as usize), seed: num("--seed").unwrap_or(1), hull: word("--hull") });
        eprintln!("  ({name}: {:.0} s)", t.elapsed().as_secs_f32());
    };
    match what {
        "swap" => swap(&Opt { n: num("--n").unwrap_or(300) as usize, seed: num("--seed").unwrap_or(1), hull: word("--hull") }, &word("--from").unwrap_or("booster_m".into()), &word("--to").unwrap_or("sensor_m".into())),
        "all" | "report" => ["mixed", "hulls", "styles", "families", "weapons", "sizes", "parts", "computers", "motion", "orders", "places", "ambush", "raids", "length", "sides", "counters", "foreman"].into_iter().for_each(table),
        x => table(x),
    }
}
/// What the yard's drafts look like in numbers: averages of six.
fn drafts(o: &Opt) {
    let mut rows = vec![];
    for (h, _) in HULLS.iter().filter(|h| o.hull.as_ref().map_or(true, |x| h.0.contains(x.as_str()))) {
        for s in styles_of(h) {
            let v: Vec<Stats> = pool()[&(h.to_string(), s)].iter().map(|d| d.check().stats).collect();
            let m = |f: &dyn Fn(&Stats) -> f32| format!("{:.0}", v.iter().map(|s| f(s)).sum::<f32>() / v.len() as f32);
            rows.push(vec![format!("{} {}", short(h), s.name()), m(&|s| s.scrap as f32), m(&|s| s.hull_strength), m(&|s| s.shield), m(&|s| s.shield_cover[3] * 100.0), m(&|s| s.armour), m(&|s| s.firepower[0]), m(&|s| s.firepower[1]), m(&|s| s.firepower[2]), m(&|s| s.top_speed), m(&|s| s.ammo_lasts), m(&|s| s.power_lasts), m(&|s| s.aim), m(&|s| s.repair), m(&|s| s.fighters as f32), m(&|s| s.bombs as f32)]);
        }
    }
    show(&["draft", "scrap", "hull", "shield", "cover", "plate", "near", "mid", "far", "speed", "ammo s", "power s", "aim", "repair", "wings", "bombs"], &rows);
}
