//! Ember's yard. `counter` draws ships against the habits it has seen; `foreman` takes the player's best and improves it.
use super::fit::Fitter;
use super::plan::{self, Plan};
use super::{names, tidy, Style};
use crate::battle::Faction;
use crate::catalog::*;
use crate::design::*;
use crate::rng::Rng;
use serde::{Deserialize, Serialize};

/// A design and one plain sentence about it, spoken to the player.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Drafted {
    pub design: Design,
    pub why: String,
}

/// What a fleet leans on, averaged over the designs seen.
#[derive(Clone, Copy, Debug, Default, PartialEq, Serialize, Deserialize)]
pub struct Study {
    pub ships: i32,
    /// Shares of all damage per second, adding up to 1 (or all 0 for unarmed ships).
    pub guns: f32,
    pub beams: f32,
    pub missiles: f32,
    pub fighters: f32,
    /// Average reach, weighted by damage.
    pub reach: f32,
    /// Shield strength per square of hull.
    pub shield: f32,
    /// Plate per square of hull.
    pub plate: f32,
    /// Top speed against what is usual for its class; 1 = usual.
    pub pace: f32,
    /// Average seconds of steady fire, capped at 120.
    pub ammo: f32,
    /// Share with only one computer.
    pub lone: f32,
    /// Share whose main computer sits within one square of the hull side.
    pub exposed: f32,
}

/// Reads the habits out of a list of designs. Unknown hulls are skipped.
pub fn study(seen: &[Design]) -> Study {
    let c = catalog();
    let mut t = Study::default();
    let (mut total, mut reach) = (0.0f32, 0.0f32);
    for d in seen {
        let Some(hull) = d.hull() else { continue };
        if hull.class == HullClass::Hauler {
            continue;
        }
        let k = d.check();
        let s = &k.stats;
        t.ships += 1;
        for p in d.outside.iter().filter_map(|o| c.outside(&o.part)) {
            let dps = p.damage * p.barrels.max(p.tubes).max(1) as f32 / p.reload;
            match p.kind {
                OutsideKind::Gun => t.guns += dps,
                OutsideKind::Beam => t.beams += dps,
                OutsideKind::Missile => t.missiles += dps,
                _ => continue,
            }
            total += dps;
            reach += dps * p.range;
        }
        let wings = s.fighters as f32 * c.fighter.damage / c.fighter.reload * 0.5;
        t.fighters += wings;
        total += wings;
        reach += wings * 200.0;
        t.shield += s.shield / hull.squares as f32;
        t.plate += s.armour / hull.squares as f32;
        t.pace += s.top_speed / usual_speed(hull.class);
        t.ammo += s.ammo_lasts.min(120.0);
        t.lone += (s.computers == 1) as i32 as f32;
        if let Some(p) = k.main.map(|m| &d.inside[m]) {
            if let Some(part) = c.inside(&p.part) {
                let (w, dz) = p.extent(part);
                let edge = (p.x..p.x + w).any(|x| !hull.has(p.deck, x, p.z - 1) || !hull.has(p.deck, x, p.z + dz));
                t.exposed += edge as i32 as f32;
            }
        }
    }
    if t.ships > 0 {
        let n = t.ships as f32;
        for x in [&mut t.shield, &mut t.plate, &mut t.pace, &mut t.ammo, &mut t.lone, &mut t.exposed] {
            *x /= n;
        }
    }
    if total > 0.0 {
        for x in [&mut t.guns, &mut t.beams, &mut t.missiles, &mut t.fighters] {
            *x /= total;
        }
        t.reach = reach / total;
    }
    t
}
fn usual_speed(c: HullClass) -> f32 {
    match c {
        HullClass::Corvette => 26.0,
        HullClass::Bomber => 20.0,
        HullClass::Destroyer => 17.0,
        HullClass::Cruiser => 13.0,
        HullClass::Carrier => 10.0,
        HullClass::Hauler => 16.0,
    }
}

#[derive(Clone, Copy, Debug, PartialEq)]
enum Angle {
    Missiles,
    Fighters,
    Beams,
    Reach,
    Shields,
    Bare,
    Plate,
    Quick,
    Thirsty,
    Lone,
    Exposed,
}

/// Drafts something meant to beat the fleets in `seen`, and says why in one sentence that is true of the ship drafted.
/// Quick (a few milliseconds): it goes by the habits alone.
pub fn counter(seen: &[Design], hull: &str, unlocked: &[String], seed: u64) -> Drafted {
    ideas(seen, hull, unlocked, seed, 1).remove(0)
}
/// As `counter`, but draws several answers and tries each in practice battles against what was seen, as a player could
/// on the test range, then keeps the best for its cost. Takes about `tries` x 13 battles, so call it off the main thread.
pub fn counter_tried(seen: &[Design], hull: &str, unlocked: &[String], seed: u64, tries: usize) -> Drafted {
    let mut ideas = ideas(seen, hull, unlocked, seed, 6);
    let armed: Vec<&Design> = seen.iter().filter(|d| d.hull().is_some_and(|h| h.class != HullClass::Hauler) && d.check().buildable()).collect();
    if armed.is_empty() {
        return ideas.remove(0);
    }
    let mut rng = Rng::new(seed).fork(32);
    // Habits are only half of it. A few ordinary ships are tried as well, and sometimes one of them is the answer.
    if let Some(h) = ideas[0].design.hull() {
        let own = Style::natural(h.class);
        let first = rng.below(Style::FIGHTING.len());
        for k in 0..4 {
            let style = if k == 0 && own != Style::Balanced { own } else { Style::FIGHTING[(first + k * 2) % Style::FIGHTING.len()] };
            let mut design = super::draft_for(Faction::Ember, &h.id, style, unlocked, rng.next_u64());
            design.name = ideas[0].design.name.clone();
            ideas.push(Drafted { design, why: "Ember flew practice battles against your drawings, and this one did best.".into() });
        }
    }
    let costs: Vec<f32> = ideas.iter().map(|d| d.design.check().stats.scrap as f32).collect();
    let mut scores: Vec<(f32, usize)> = costs.iter().enumerate().map(|(i, c)| (-0.8 * (c / costs[0].max(1.0) - 1.0) * tries.max(1) as f32, i)).collect();
    // Every idea meets the same ships under the same seeds; then the best few meet more.
    for more in [1, 1] {
        let rounds: Vec<(&Design, u64)> = (0..tries.max(1) * more).map(|_| (*rng.pick(&armed), rng.next_u64())).collect();
        for s in &mut scores {
            s.0 += rounds.iter().map(|(foe, seed)| practice(&ideas[s.1].design, foe, *seed)).sum::<f32>();
        }
        scores.sort_by(|a, b| b.0.total_cmp(&a.0).then(a.1.cmp(&b.1)));
        scores.truncate(3);
    }
    ideas.swap_remove(scores[0].1)
}
/// -1..1: how a practice battle went for `a`.
fn practice(a: &Design, b: &Design, seed: u64) -> f32 {
    use crate::battle::*;
    let side = |faction, id, d: &Design| Side { faction, name: String::new(), ships: vec![ShipSetup { id, name: String::new(), design: d.clone(), condition: None, traits: vec![] }] };
    let r = run(&Setup { rules: RULES_VERSION, seed, env: Env::Clear, sides: [side(Faction::Ember, 1, a), side(Faction::Halyard, 2, b)], ambush: None, base: None, withdraw: vec![] });
    let left = |k: usize| r.outcome.ships.get(k).map_or(0.0, |s| s.condition.hull);
    let win = match r.outcome.verdict {
        Verdict::Side0 => 0.5,
        Verdict::Side1 => -0.5,
        Verdict::Draw => 0.0,
    };
    win + 0.5 * (left(0) - left(1))
}
/// Up to `most` answers, best guess first. Never empty.
fn ideas(seen: &[Design], hull: &str, unlocked: &[String], seed: u64, most: usize) -> Vec<Drafted> {
    let hull = catalog().hull(hull).or_else(|| catalog().hull("destroyer_lark")).unwrap_or(&catalog().hulls[0]);
    let t = study(seen);
    let mut rng = Rng::new(seed).fork(31);
    let mut angles: Vec<(f32, Angle)> = vec![];
    if t.ships > 0 {
        angles = vec![
            (if t.missiles > 0.22 { t.missiles * 4.2 } else { 0.0 }, Angle::Missiles),
            (t.fighters * 1.6, Angle::Fighters),
            (t.beams * 1.4, Angle::Beams),
            (if t.reach > 242.0 { (t.reach - 205.0) / 90.0 } else { 0.0 }, Angle::Reach),
            ((t.shield - 1.6) * 0.9, Angle::Shields),
            (if t.shield < 0.35 { 0.9 - t.shield } else { 0.0 }, Angle::Bare),
            ((t.plate - 2.0) * 0.35, Angle::Plate),
            ((t.pace - 1.2) * 1.8, Angle::Quick),
            ((70.0 - t.ammo) / 30.0, Angle::Thirsty),
            (t.lone * 0.8, Angle::Lone),
            (t.exposed * 0.5, Angle::Exposed),
        ];
        for a in &mut angles {
            a.0 *= rng.range(0.8, 1.2);
        }
        // With practice to weed them out, weaker hunches are worth drawing too.
        angles.retain(|a| a.0 >= if most > 1 { 0.25 } else { 0.4 });
        angles.sort_by(|a, b| b.0.total_cmp(&a.0));
    }
    let at_home = Style::natural(hull.class);
    let mut out = vec![];
    for (i, (_, a)) in angles.iter().cycle().take(angles.len() * if most > 1 { 2 } else { 1 }).enumerate() {
        let (style, orders) = answer(*a, i / angles.len());
        let mut p = Plan::new(hull, style);
        p.vary(&mut rng);
        if hull.class == HullClass::Carrier {
            p.bay = p.bay.max(0.1);
        }
        shape(*a, &t, &mut p);
        let mut d = super::build(hull, &p, unlocked, rng.fork(i as u64));
        d.orders = if at_home == Style::Balanced { plan::orders(orders, rng.below(3), &d) } else { plan::orders(at_home, rng.below(3), &d) };
        // The sentence is only used if it is true of the ship that came out.
        if let Some(why) = reason(*a, &t, &d) {
            d.name = names::ship_name(Faction::Ember, seed);
            out.push(Drafted { design: d, why });
            if out.len() >= most {
                return out;
            }
        }
    }
    if out.is_empty() {
        let mut design = super::draft_for(Faction::Ember, &hull.id, at_home, unlocked, seed);
        design.name = names::ship_name(Faction::Ember, seed);
        let why = if t.ships == 0 { "Nobody has seen your ships yet, so this one is a bit of everything." } else { "Your fleet has no clear weak spot, so this one is a bit of everything." };
        out.push(Drafted { design, why: why.into() });
    }
    out
}
/// The plan to start from, and whose habits to fly with. The second time round it tries another way.
fn answer(a: Angle, round: usize) -> (Style, Style) {
    match a {
        Angle::Missiles | Angle::Fighters if round == 0 => (Style::Balanced, Style::Balanced),
        Angle::Missiles | Angle::Fighters => (Style::Bulwark, Style::Bulwark),
        Angle::Beams if round == 0 => (Style::Missileer, Style::Missileer),
        Angle::Beams => (Style::Gunline, Style::Gunline),
        Angle::Reach => (Style::Brawler, Style::Brawler),
        Angle::Shields => (Style::Gunline, Style::Balanced),
        Angle::Bare => (Style::Missileer, Style::Missileer),
        Angle::Plate | Angle::Lone | Angle::Exposed => (Style::Lancer, Style::Lancer),
        Angle::Quick => (Style::Gunline, Style::Balanced),
        Angle::Thirsty => (Style::Bulwark, Style::Bulwark),
    }
}
fn shape(a: Angle, t: &Study, p: &mut Plan) {
    use OutsideKind::*;
    match a {
        Angle::Missiles | Angle::Fighters => {
            // As much flak as the threat deserves: every turret is a gun left at home.
            let heavy = t.missiles.max(t.fighters) > 0.55;
            p.top = if heavy { vec![Gun, Pd, Pd, Gun, Gun] } else { vec![Gun, Gun, Pd, Gun, Gun] };
        }
        Angle::Beams => p.speed *= 1.2,
        Angle::Reach => p.speed *= 1.15,
        Angle::Shields => p.ammo *= 1.2,
        Angle::Quick => p.top = vec![Gun, Gun, Sensor, Gun],
        Angle::Thirsty => p.shield *= 1.15,
        _ => {}
    }
}
fn number(n: usize) -> String {
    ["no", "one", "two", "three", "four", "five", "six"].get(n).map_or(n.to_string(), |s| s.to_string())
}
fn reason(a: Angle, t: &Study, d: &Design) -> Option<String> {
    let c = catalog();
    let parts: Vec<&OutsidePart> = d.outside.iter().filter_map(|o| c.outside(&o.part)).collect();
    let count = |f: &dyn Fn(&OutsidePart) -> bool| parts.iter().filter(|p| f(p)).count();
    let s = d.check().stats;
    // Beam cutters are too slight to be an answer to anything.
    let beams = count(&|p| p.kind == OutsideKind::Beam && p.size > Size::S);
    let lances = |n: usize| if n == 1 { "a beam that cuts deep".to_string() } else { format!("{} beams that cut deep", number(n)) };
    Some(match a {
        Angle::Missiles | Angle::Fighters => {
            let lead = if a == Angle::Missiles { "You lean on missiles" } else { "Your fighters do the hard work" };
            let (flak, pd) = (count(&|p| p.id == "pd_m"), count(&|p| p.id == "pd_s"));
            let what = match (flak, pd) {
                (0, 0) => return None,
                (0, 1) => "a point defence turret".into(),
                (0, n) => format!("{} point defence turrets", number(n)),
                (1, 0) => "a flak turret".into(),
                (n, 0) => format!("{} flak turrets", number(n)),
                (n, m) => format!("{} turrets to shoot them down", number(n + m)),
            };
            format!("{lead}, so this one carries {what}.")
        }
        Angle::Beams => {
            let mine = parts.iter().filter(|p| matches!(p.kind, OutsideKind::Gun | OutsideKind::Missile)).map(|p| p.range).fold(0.0, f32::max);
            if mine < t.reach + 20.0 {
                return None;
            }
            "You rely on beams, so this one shoots from further than they reach.".into()
        }
        Angle::Reach => {
            if s.top_speed < usual_speed(d.hull()?.class) {
                return None;
            }
            "You like to shoot from far away, so this one is fast and comes in close.".into()
        }
        Angle::Shields => {
            let guns = count(&|p| p.kind == OutsideKind::Gun);
            if guns < 2 {
                return None;
            }
            format!("Your shields are strong, so this one brings {} guns and the ammo to wear them down.", number(guns))
        }
        Angle::Bare => {
            let racks = count(&|p| p.kind == OutsideKind::Missile);
            if racks == 0 {
                return None;
            }
            format!("Your ships carry little shield, so this one opens with {}.", if racks == 1 { "a missile rack".into() } else { format!("{} missile racks", number(racks)) })
        }
        Angle::Plate if beams > 0 => format!("You trust in plating, so this one carries {}.", lances(beams)),
        Angle::Lone if beams > 0 => format!("Your ships have no backup computer, so this one carries {}.", lances(beams)),
        Angle::Exposed if beams > 0 => format!("Your main computer sits close to the hull side, so this one carries {}.", lances(beams)),
        Angle::Quick => {
            if s.aim < 65.0 {
                return None;
            }
            "Your ships are quick, so this one has a computer that aims well enough to catch them.".into()
        }
        Angle::Thirsty => {
            if s.shield <= 0.0 && s.armour <= 0.0 {
                return None;
            }
            "Your guns run dry early, so this one is built to still be there when they do.".into()
        }
        _ => return None,
    })
}

// ---- the Foreman ----

/// Fields an improved version of one of the player's own designs (best first in `best_seen`), and says what was changed.
pub fn foreman(best_seen: &[Design], unlocked: &[String], seed: u64) -> Drafted {
    let mut rng = Rng::new(seed).fork(41);
    let mut good: Vec<&Design> = best_seen.iter().filter(|d| d.hull().is_some() && d.check().buildable()).collect();
    if good.iter().any(|d| d.hull().is_some_and(|h| h.class != HullClass::Hauler)) {
        good.retain(|d| d.hull().is_some_and(|h| h.class != HullClass::Hauler));
    }
    let Some(first) = good.first() else {
        let design = super::draft_for(Faction::Ember, "destroyer_lark", Style::Balanced, unlocked, seed);
        return Drafted { design, why: "The Foreman has nothing of yours to copy yet, so this one is Ember's own.".into() };
    };
    let base = if good.len() == 1 || rng.chance(0.55) { *first } else { good[1 + rng.below(good.len() - 1)] };
    let hull = match base.hull() {
        Some(h) => h,
        None => &catalog().hulls[0],
    };
    let mut d = base.clone();
    let mut done: Vec<String> = vec![];
    let steps: [fn(&mut Shop) -> Option<String>; 9] = [ammo_to_lift, spare_computer, shield_whole, computer_clear, fill_mounts, bigger_parts, bigger_computer, special_parts, spare_squares];
    // The Foreman mends two things, or one if the ship has no worries: a sound ship improved twice would leave its own designer behind.
    let most = if base.check().problems.is_empty() { 1 } else { 2 };
    for step in steps {
        if done.len() == most {
            break;
        }
        let mut shop = Shop { d: d.clone(), hull, unlocked, rng: rng.fork(done.len() as u64) };
        let Some(what) = step(&mut shop) else { continue };
        let mut f = shop.fitter();
        if !f.balance_power() && f.stats().power_lasts < d.check().stats.power_lasts {
            continue;
        }
        let new = f.d;
        let (was, now) = (d.check(), new.check());
        // An improvement that adds a new worry is not one.
        if now.buildable() && now.problems.iter().all(|p| was.problems.iter().any(|q| q.code == p.code)) {
            d = new;
            done.push(what);
        }
    }
    tidy(&mut d, &Plan::new(hull, Style::natural(hull.class)), Style::natural(hull.class));
    let mut beaten = None;
    if done.is_empty() && hull.class != HullClass::Hauler {
        // Nothing to mend, so the compliment is returned another way.
        let c = counter(std::slice::from_ref(base), &hull.id, unlocked, seed);
        if c.why.contains(", so this one ") && !c.why.contains("a bit of everything") {
            d = c.design;
            beaten = Some(c.why);
        }
    }
    let old: String = base.name.trim().to_string();
    let title = if old.is_empty() { hull.name.clone() } else { old };
    d.name = format!("Foreman's {}", title.trim_start_matches("Foreman's ")).chars().take(crate::codes::MAX_NAME).collect();
    let why = match done.as_slice() {
        [] if beaten.is_some() => format!("The Foreman found nothing to mend in your {title} and drew a ship to beat it. {}", beaten.unwrap_or_default()),
        [] => format!("This is your {title} with nothing changed but the name. It was already right."),
        [a] => format!("This is your {title}. The Foreman {a}."),
        [a, b, ..] => format!("This is your {title}. The Foreman {a} and {b}."),
    };
    Drafted { design: d, why }
}
pub(super) struct Shop<'a> {
    pub d: Design,
    pub hull: &'static Hull,
    pub unlocked: &'a [String],
    pub rng: Rng,
}
impl Shop<'_> {
    pub fn fitter(&self) -> Fitter {
        let mut f = Fitter::new(self.d.clone(), self.hull, self.unlocked, self.rng.clone());
        f.calm = true;
        f
    }
    /// Takes a room out, keeping `main` pointed at the same computer.
    pub fn remove(&mut self, i: usize) {
        self.d.inside.remove(i);
        self.d.main = match self.d.main {
            Some(m) if m == i => None,
            Some(m) if m > i => Some(m - 1),
            m => m,
        };
    }
    pub fn kind(&self, i: usize) -> Option<&'static InsidePart> {
        catalog().inside(&self.d.inside[i].part)
    }
    /// The least missed single room, to make space.
    pub fn spare_room(&self) -> Option<usize> {
        let s = self.d.check().stats;
        (0..self.d.inside.len())
            .filter(|i| {
                self.kind(*i).is_some_and(|p| match p.kind {
                    InsideKind::Battery => s.power_made >= s.power_used,
                    InsideKind::Fuel => p.output <= s.fuel * 0.35,
                    InsideKind::Repair => p.output <= s.repair * 0.6,
                    InsideKind::Engine => p.output <= s.thrust * 0.1,
                    _ => false,
                })
            })
            .min_by_key(|i| self.kind(*i).map_or(99, |p| p.w * p.d))
    }
}
pub(super) fn ammo_to_lift(s: &mut Shop) -> Option<String> {
    let fed = s.d.fed_ammo(|_| true);
    let mut lost = 0.0;
    for i in (0..s.d.inside.len()).rev() {
        if let Some(p) = s.kind(i).filter(|p| p.kind == InsideKind::Ammo && !fed.contains(&i)) {
            lost += p.output;
            s.remove(i);
        }
    }
    if lost <= 0.0 {
        return None;
    }
    let mut f = s.fitter();
    let had = f.stats().ammo_fed;
    while f.stats().ammo_fed < had + lost && f.add(InsideKind::Ammo, had + lost - f.stats().ammo_fed) {}
    let got = f.stats().ammo_fed > had;
    s.d = f.d;
    got.then(|| "moved the ammo to where the guns can reach it".into())
}
pub(super) fn spare_computer(s: &mut Shop) -> Option<String> {
    if s.d.check().stats.computers != 1 {
        return None;
    }
    for _ in 0..2 {
        let mut f = s.fitter();
        if let Some(at) = catalog().inside("computer_s").and_then(|p| f.find(p)) {
            f.place(at);
            s.d = f.d;
            return Some("added a backup computer".into());
        }
        let i = s.spare_room()?;
        s.remove(i);
    }
    None
}
fn shield_whole(s: &mut Shop) -> Option<String> {
    let k = s.d.check().stats;
    if k.shield <= 0.0 && k.shield_cover.iter().all(|c| *c <= 0.0) {
        return None;
    }
    let mut f = s.fitter();
    if k.shield <= 0.0 {
        return f.add(InsideKind::ShieldCore, s.hull.squares as f32 * 0.6).then(|| {
            s.d = f.d;
            "put a shield core behind the emitters".into()
        });
    }
    let bare: Vec<bool> = k.shield_cover[2..4].iter().map(|c| *c <= 0.0).collect();
    let mut added = false;
    for m in f.free_mounts(true) {
        if bare[(m.face == Face::Starboard) as usize] {
            if let Some(p) = f.part_for(OutsideKind::Emitter, m, None) {
                let done = f.stats().shield_cover[if m.face == Face::Port { 2 } else { 3 }] > 0.0;
                added |= !done && f.mount(m, p);
            }
        }
    }
    added.then(|| {
        s.d = f.d;
        "closed the gap in the shield".into()
    })
}
fn computer_clear(s: &mut Shop) -> Option<String> {
    let main = s.d.best_computer(|_| true)?;
    let part = s.kind(main)?;
    let risk = |d: &Design, at: &Placed| -> i32 {
        let cells = at.cells(part);
        d.inside
            .iter()
            .filter_map(|p| catalog().inside(&p.part).filter(|q| q.kind == InsideKind::Ammo && !q.vents || q.kind == InsideKind::Fuel && !q.inert).map(|q| (p.deck, p.cells(q))))
            .flat_map(|(k, c)| c.into_iter().map(move |s| (k.abs_diff(at.deck) as i32, s)))
            .filter(|(k, (x, z))| cells.iter().any(|(u, v)| k + (x - u).abs() + (z - v).abs() == 1))
            .count() as i32
    };
    let old = s.d.inside[main].clone();
    let was = risk(&s.d, &old);
    if was == 0 {
        return None;
    }
    s.remove(main);
    let mut f = s.fitter();
    let at = f.find(part)?;
    if risk(&f.d, &at) >= was {
        return None;
    }
    f.place(at);
    s.d = f.d;
    Some("moved the main computer away from what burns".into())
}
pub(super) fn fill_mounts(s: &mut Shop) -> Option<String> {
    let mut f = s.fitter();
    let before = f.d.outside.len();
    let shields = f.stats().shield > 0.0;
    for side in [false, true] {
        for m in f.free_mounts(side) {
            let twin = f.mate(m).and_then(|o| f.d.outside.iter().find(|x| x.mount == o.id)).and_then(|x| catalog().outside(&x.part)).map(|p| p.kind);
            let role = twin.unwrap_or(if !side { OutsideKind::Gun } else if shields { OutsideKind::Missile } else { OutsideKind::Booster });
            if let Some(p) = f.part_for(role, m, None) {
                let (o, i) = (f.d.outside.len(), f.d.inside.len());
                if f.mount(m, p) && !f.balance_power() {
                    f.d.outside.truncate(o);
                    f.d.inside.truncate(i);
                }
            }
        }
    }
    let n = f.d.outside.len() - before;
    s.d = f.d;
    (n > 0).then(|| if n == 1 { "filled the empty mount".into() } else { format!("filled {} empty mounts", number(n)) })
}
pub(super) fn bigger_parts(s: &mut Shop) -> Option<String> {
    let mut n = 0;
    for i in 0..s.d.outside.len() {
        let o = s.d.outside[i].clone();
        let (Some(m), Some(p)) = (s.hull.mount(&o.mount), catalog().outside(&o.part)) else { continue };
        if !p.kind.is_weapon() || p.size >= m.size || p.kind == OutsideKind::Pd {
            continue;
        }
        let mut f = s.fitter();
        let Some(q) = f.part_for(p.kind, m, None).filter(|q| q.size > p.size) else { continue };
        f.d.outside[i].part = q.id.clone();
        if f.balance_power() {
            s.d = f.d;
            n += 1;
        }
    }
    (n > 0).then(|| if n == 1 { "put a bigger weapon on a mount that had room for it".into() } else { "put bigger weapons on the mounts that had room for them".into() })
}
pub(super) fn bigger_computer(s: &mut Shop) -> Option<String> {
    let main = s.d.best_computer(|_| true)?;
    let part = s.kind(main)?;
    let want = match part.size {
        Size::S => "computer_m",
        Size::M if s.hull.squares >= 150 => "computer_l",
        _ => return None,
    };
    let new = catalog().inside(want)?;
    let old = s.d.inside[main].clone();
    s.remove(main);
    // Grow in place if the neighbours allow, else find a new home for it.
    for _ in 0..4 {
        let mut f = s.fitter();
        if let Some(at) = f.find(new) {
            f.place(at);
            if f.balance_power() {
                s.d = f.d;
                return Some(if want == "computer_l" { "fitted a large computer".into() } else { "fitted a better computer".into() });
            }
        }
        let Some(i) = s.spare_room() else { break };
        s.remove(i);
    }
    s.d.inside.insert(main.min(s.d.inside.len()), old);
    None
}
fn special_parts(s: &mut Shop) -> Option<String> {
    let has = |u: &str| s.unlocked.iter().any(|x| x == u);
    let (vault, foam, rail) = (has("vaulted_ammo"), has("foamed_fuel"), has("rail"));
    if vault {
        let mut n = 0;
        for p in &mut s.d.inside {
            let to = match p.part.as_str() {
                "ammo_m" => "ammo_vault_m",
                "ammo_l" => "ammo_vault_l",
                _ => continue,
            };
            p.part = to.into();
            n += 1;
        }
        if n > 0 {
            return Some("vaulted the ammo so it cannot take its neighbours with it".into());
        }
    }
    if rail {
        for i in 0..s.d.outside.len() {
            let to = match s.d.outside[i].part.as_str() {
                "gun_l" => "rail_l",
                "gun_m" => "rail_m",
                _ => continue,
            };
            let mut f = s.fitter();
            f.d.outside[i].part = to.into();
            if f.balance_power() {
                s.d = f.d;
                return Some("swapped a gun for a rail gun".into());
            }
        }
    }
    if foam {
        let mut n = 0;
        for p in s.d.inside.iter_mut().filter(|p| p.part == "fuel_m") {
            p.part = "fuel_foam_m".into();
            n += 1;
        }
        if n > 0 {
            return Some("filled the tanks with foam so they cannot burn".into());
        }
    }
    None
}
fn spare_squares(s: &mut Shop) -> Option<String> {
    let mut f = s.fitter();
    let squares = s.hull.squares as f32;
    if (f.free_squares() as f32) < squares * 0.08 {
        return None;
    }
    let k = f.stats();
    let mut added = false;
    for _ in 0..4 {
        let covered = k.shield_cover.iter().any(|c| *c > 0.0);
        let ok = if covered { f.add(InsideKind::ShieldCore, squares * 0.25) } else { f.add(InsideKind::Engine, squares * 0.17) };
        added |= ok;
        if !ok || (f.free_squares() as f32) < squares * 0.05 {
            break;
        }
    }
    s.d = f.d;
    added.then(|| "put the empty squares to work".into())
}
