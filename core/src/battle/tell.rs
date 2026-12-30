//! Turning events into plain words: the chain behind an event, the key moments, and what to change.
//! Nothing here is invented. Every sentence comes from an event, and every chain follows `Event::cause`.
use super::*;
use crate::catalog::*;
use crate::design::Design;
use crate::math::V3;

// ---- naming places --------------------------------------------------------------------------
fn setup_of(r: &Record, ship: u8) -> Option<&ShipSetup> {
    let (s, k) = *r.ships.get(ship as usize)?;
    r.setup.sides[s as usize].ships.get(k as usize)
}
fn name_of(r: &Record, ship: u8) -> String {
    match ship {
        254 => r.setup.base.as_ref().map_or("The base".into(), |b| b.name.clone()),
        _ => setup_of(r, ship).map_or("A ship".into(), |s| s.name.clone()),
    }
}
fn part_of(d: &Design, room: u16) -> Option<&'static InsidePart> {
    catalog().inside(&d.inside.get(room as usize)?.part)
}
/// "medium ammo store"
pub(crate) fn room_name(d: &Design, room: u16) -> String {
    part_of(d, room).map_or("room".into(), |p| p.name.to_lowercase())
}
/// "ammo store": the same without its size.
fn room_kind(d: &Design, room: u16) -> &'static str {
    match part_of(d, room).map(|p| p.kind) {
        Some(InsideKind::Generator) => "generator",
        Some(InsideKind::Battery) => "battery",
        Some(InsideKind::Engine) => "engine",
        Some(InsideKind::Fuel) => "fuel tank",
        Some(InsideKind::ShieldCore) => "shield core",
        Some(InsideKind::Ammo) => "ammo store",
        Some(InsideKind::Computer) => "computer",
        Some(InsideKind::Repair) => "repair bay",
        Some(InsideKind::Hangar) => "hangar",
        Some(InsideKind::BombBay) => "bomb bay",
        Some(InsideKind::Cargo) => "cargo bay",
        None => "room",
    }
}
/// "middle deck, port side" or "crown deck, rear"
pub(crate) fn where_at(d: &Design, deck: usize, x: f32, z: f32) -> String {
    let Some(h) = d.hull() else { return "inside".into() };
    let deck = h.decks.get(deck).map_or("lower".into(), |k| k.name.to_lowercase());
    let side = if z < -0.9 {
        ", port side"
    } else if z > 0.9 {
        ", starboard side"
    } else if x > h.length as f32 * 0.2 {
        ", towards the bow"
    } else if x < h.length as f32 * -0.2 {
        ", towards the stern"
    } else {
        ", amidships"
    };
    format!("{deck} deck{side}")
}
pub(crate) fn room_place(d: &Design, room: u16) -> String {
    let (Some(p), Some(k), Some(h)) = (d.inside.get(room as usize), part_of(d, room), d.hull()) else { return "inside".into() };
    let c = hurt::room_centre(h, &p.cells(k), p.deck);
    where_at(d, p.deck, c.x, c.z)
}
/// The side a shot came from (0 bow, 1 stern, 2 port, 3 starboard) and whether the place it struck already says so. Nothing when
/// the two seem to disagree, as when a shell comes down over the ship and lands on its far half.
fn from_side(dir: V3, place: &str) -> Option<(usize, bool)> {
    const ENDS: [&str; 4] = ["towards the bow", "towards the stern", "port side", "starboard side"];
    let a = hurt::arc_of(-dir);
    (!place.ends_with(ENDS[a ^ 1])).then(|| (a, place.ends_with(ENDS[a])))
}
/// "rear top gun", "front port missile rack"
pub(crate) fn mount_name(d: &Design, mount: u16) -> String {
    let Some(o) = d.outside.get(mount as usize) else { return "mount".into() };
    let (Some(h), Some(p)) = (d.hull(), catalog().outside(&o.part)) else { return "mount".into() };
    let Some(m) = h.mount(&o.mount) else { return "mount".into() };
    let what = match p.kind {
        OutsideKind::Gun if p.id.starts_with("rail") => "rail gun",
        OutsideKind::Gun => "gun",
        OutsideKind::Beam => "beam",
        OutsideKind::Pd => "point defence",
        OutsideKind::Missile if p.id.starts_with("torpedo") => "torpedo rack",
        OutsideKind::Missile => "missile rack",
        OutsideKind::Booster => "booster",
        OutsideKind::Emitter => "shield emitter",
        OutsideKind::Sensor => "sensor",
        OutsideKind::Armour => "plate",
    };
    let face = match m.face {
        Face::Top => "top",
        Face::Bottom => "bottom",
        Face::Port => "port",
        Face::Starboard => "starboard",
    };
    // Say front or rear only when there is more than one of its kind on that face.
    let same: Vec<f32> = d.outside.iter().filter_map(|q| {
        let (a, b) = (h.mount(&q.mount)?, catalog().outside(&q.part)?);
        (a.face == m.face && b.kind == p.kind).then_some(a.pos.0)
    }).collect();
    let end = if same.len() < 2 {
        ""
    } else if same.iter().all(|x| *x <= m.pos.0) {
        "front "
    } else if same.iter().all(|x| *x >= m.pos.0) {
        "rear "
    } else {
        "middle "
    };
    format!("{end}{face} {what}")
}
fn arc_name(a: u8) -> &'static str {
    ["bow shield", "stern shield", "port shield", "starboard shield"][(a as usize).min(3)]
}
fn cap(s: &str) -> String {
    let mut c = s.chars();
    c.next().map_or(String::new(), |f| f.to_uppercase().collect::<String>() + c.as_str())
}
fn plural(n: usize, one: &str, many: &str) -> String {
    if n == 1 { format!("one {one}") } else { format!("{n} {many}") }
}
fn clock(tick: u32) -> String {
    let s = tick / TICKS_PER_SEC;
    format!("{}:{:02}", s / 60, s % 60)
}

// ---- one event, one sentence ------------------------------------------------------------------
fn event(r: &Record, id: u32) -> Option<&Event> {
    r.events.get(id as usize).filter(|e| e.id == id)
}
fn say(r: &Record, e: &Event, named: bool) -> String {
    let fallback = Design::new("", "");
    let d = setup_of(r, e.ship).map_or(&fallback, |s| &s.design);
    let who = name_of(r, e.ship);
    let its = if named { format!("{who}'s") } else { "Its".into() };
    let it = if named { who.clone() } else { "It".into() };
    let from = if e.by < 255 && e.by != e.ship { format!(" by {}", name_of(r, e.by)) } else { String::new() };
    let cause = e.cause.and_then(|c| event(r, c)).map(|c| &c.what);
    match &e.what {
        What::ShieldArcDown { arc } => match cause {
            Some(What::MountLost { .. }) => format!("{its} {} went down with that emitter.", arc_name(*arc)),
            _ if e.by < 255 => format!("{its} {} failed under fire from {}.", arc_name(*arc), name_of(r, e.by)),
            _ => format!("{its} {} failed.", arc_name(*arc)),
        },
        What::ShieldArcUp { arc } => format!("{its} {} came back, weaker.", arc_name(*arc)),
        What::Breach { at, deck, dir, .. } => {
            let place = where_at(d, *deck as usize, at.x, at.z);
            let side = match from_side(*dir, &place) {
                Some((a, false)) => [" from the bow", " from the stern", " from port", " from starboard"][a],
                _ => "",
            };
            format!("{its} hull was holed{side}{from}: {place}.")
        }
        What::RoomDamaged { room, left } => format!("{its} {} was damaged, down to {:.0}%.", room_name(d, *room), left * 100.0),
        What::RoomLost { room } => format!("{its} {} was destroyed ({}).", room_name(d, *room), room_place(d, *room)),
        What::RoomRepaired { room } => format!("Repair drones mended {} {}.", if named { format!("{who}'s") } else { "its".into() }, room_name(d, *room)),
        What::MountLost { mount } => format!("{its} {} was shot away.", mount_name(d, *mount)),
        What::PlateGone { mount } => format!("{its} {} was used up.", mount_name(d, *mount)),
        What::AmmoExploded { room, shots } => {
            if part_of(d, *room).is_some_and(|p| p.vents) {
                format!("{:.0} shots went up in the {}, and the vault sent the blast outside.", shots, room_name(d, *room))
            } else {
                format!("{:.0} shots went up in {} {} and tore into the rooms around it.", shots, if named { format!("{who}'s") } else { "the".into() }, room_name(d, *room))
            }
        }
        What::FireStarted { room } => format!("Fire broke out in {} {}.", if named { format!("{who}'s") } else { "the".into() }, room_name(d, *room)),
        What::FireOut { room } => format!("The fire in {} {} went out.", if named { format!("{who}'s") } else { "the".into() }, room_name(d, *room)),
        What::WeaponSilent { mount, why } => {
            let gun = mount_name(d, *mount);
            match (why.as_str(), cause) {
                ("ammo", Some(_)) => format!("{its} {gun} stopped: no ammo could reach it."),
                ("ammo", None) => format!("{its} {gun} stopped: it had used up the ammo."),
                ("power", _) => format!("{its} {gun} stopped: no power."),
                _ => format!("{its} {gun} stopped: nothing was aiming it."),
            }
        }
        What::WeaponBack { mount } => format!("{its} {} fired again.", mount_name(d, *mount)),
        What::AmmoCut { rooms } => format!("{} lost the way to the lift, so {} shots could not reach the guns.", cap(&plural(rooms.len(), "ammo store", "ammo stores")), if rooms.len() == 1 { "its" } else { "their" }),
        What::PowerShort { off } if matches!(cause, Some(What::RoomDamaged { .. })) => format!("That was no longer enough power, and {} {} switched off.", if named { format!("{who}'s {}", group(off)) } else { format!("the {}", group(off)) }, if group(off).ends_with('s') { "were" } else { "was" }),
        What::PowerShort { off } => format!("Power ran short and {} {} switched off.", if named { format!("{who}'s {}", group(off)) } else { format!("the {}", group(off)) }, if group(off).ends_with('s') { "were" } else { "was" }),
        What::PowerBack { on } => format!("There was power again for {} {}.", if named { format!("{who}'s") } else { "the".into() }, group(on)),
        What::ComputerLost { .. } if matches!(cause, Some(What::RoomLost { .. })) => "That was the computer it steered and aimed with.".into(),
        What::ComputerLost { .. } => format!("{its} main computer was gone."),
        What::BackupOn { aim_from, aim_to, .. } => format!("The backup computer took over. Aim went from {aim_from:.0}% to {aim_to:.0}%."),
        What::Drifting => match cause {
            Some(What::PowerShort { .. }) => format!("With no power left, {} drifted.", if named { who } else { "it".into() }),
            _ => format!("With no computer left, {} drifted.", if named { who } else { "it".into() }),
        },
        What::ShipLost { how } => match how.as_str() {
            "ammo exploded" => format!("{it} broke up when the ammo exploded."),
            "burned out" => format!("{it} burned out."),
            "wrecked in a collision" => format!("{it} was wrecked in a collision."),
            _ => match r.shots.iter().filter(|s| s.to == e.ship && struck(s) && s.t1 * TICKS_PER_SEC as f32 <= e.tick as f32 + 1.0).count() {
                n if n >= 10 => format!("{it} was lost: the hull gave way after {n} hits."),
                _ => format!("{it} was lost: the hull gave way."),
            },
        },
        What::OrderChanged { band } => format!("{it} switched to {} orders.", ["its far", "its middle", "its near", "its special"][(*band as usize).min(3)]),
        What::Withdrew => format!("{it} got away."),
        What::FightersOut { n } => format!("{it} launched {n} fighters."),
        What::FighterLost => format!("{it} lost a fighter{}.", if e.by < 255 { format!(" to {}", name_of(r, e.by)) } else { String::new() }),
        What::BaseGunLost { .. } => format!("One of {its} guns was knocked out{from}.").replace("Its", "its"),
        What::BaseWallsDown => format!("{its} walls came down."),
        What::HulkExploded { .. } => "Old ammo in a drifting hulk went up.".into(),
        What::Collided { with } => if *with < 254 { format!("{it} ran into {}.", name_of(r, *with)) } else { format!("{it} ran into a rock.") },
        What::TimeUp => "Time ran out and both sides pulled back.".into(),
    }
}
fn group(g: &str) -> &str {
    match g {
        "repair" => "repair drones",
        x => x,
    }
}
/// Event ids from the first cause to `id` itself.
fn line(r: &Record, id: u32) -> Vec<u32> {
    let mut v = vec![];
    let mut at = event(r, id);
    while let Some(e) = at {
        v.push(e.id);
        at = e.cause.filter(|c| *c < e.id).and_then(|c| event(r, c));
    }
    v.reverse();
    v
}
/// The chain of causes behind an event in plain words, oldest first, ending with the event itself.
pub fn explain(r: &Record, id: u32) -> Vec<String> {
    let mut out: Vec<String> = vec![];
    let mut last = 300u16;
    for k in line(r, id) {
        let e = event(r, k).unwrap();
        let s = say(r, e, last != e.ship as u16);
        last = e.ship as u16;
        if !out.contains(&s) {
            out.push(s);
        }
    }
    if out.len() > 7 {
        // Keep how it began and how it ended.
        let tail = out.split_off(out.len() - 5);
        out.truncate(2);
        out.extend(tail);
    }
    out
}
/// A cause in a few words, or nothing if it only repeats what comes next.
fn brief(r: &Record, e: &Event) -> Option<String> {
    let fallback = Design::new("", "");
    let d = setup_of(r, e.ship).map_or(&fallback, |s| &s.design);
    Some(match &e.what {
        What::ShieldArcDown { arc } => format!("{} failed", arc_name(*arc)),
        What::RoomLost { room } => format!("{} hit", room_kind(d, *room)),
        What::RoomDamaged { room, .. } => format!("{} damaged", room_kind(d, *room)),
        What::MountLost { mount } => format!("{} shot away", mount_name(d, *mount)),
        What::PlateGone { mount } => format!("{} used up", mount_name(d, *mount)),
        What::AmmoExploded { .. } => "ammo store exploded".into(),
        What::AmmoCut { .. } => "ammo cut off from the lift".into(),
        What::PowerShort { .. } => "power ran short".into(),
        What::ComputerLost { .. } => "main computer hit".into(),
        What::FireStarted { room } => format!("fire in the {}", room_kind(d, *room)),
        What::HulkExploded { .. } => "a hulk exploded beside it".into(),
        What::Collided { .. } => "a collision".into(),
        What::Breach { deck, at, .. } => format!("hull holed, {}", where_at(d, *deck as usize, at.x, at.z)),
        _ => return None,
    })
}
/// "Ammo store hit after port shield failed"
fn because(r: &Record, id: u32) -> Option<String> {
    let mut v = line(r, id);
    v.pop();
    let near = v.iter().rev().filter_map(|k| event(r, *k)).find(|e| !matches!(e.what, What::Breach { .. } | What::RoomDamaged { .. }));
    let near = near.or_else(|| v.last().and_then(|k| event(r, *k)))?;
    let first = v.iter().filter_map(|k| event(r, *k)).find(|e| !matches!(e.what, What::Breach { .. } | What::RoomDamaged { .. }));
    let a = brief(r, near)?;
    match first.filter(|f| f.id != near.id).and_then(|f| brief(r, f)).filter(|b| *b != a) {
        Some(b) => Some(cap(&format!("{a} after {b}"))),
        None => Some(cap(&a)),
    }
}

/// The nearer cause of a "this after that" line, ready to go mid-sentence.
fn first_half(w: &str) -> String {
    w.split(" after ").next().unwrap_or(w).to_lowercase()
}

// ---- who did what to whom ----
fn struck(s: &Shot) -> bool {
    matches!(s.outcome, Outcome::Hull | Outcome::Shield | Outcome::Armour)
}
/// What one ship took, added up from the shots that reached it.
struct Harm {
    /// By ship; the last place is the base.
    by: Vec<f32>,
    /// Guns, beams, missiles, fighters, bombs, base guns.
    kinds: [f32; 6],
    /// Front, rear, port, starboard.
    arcs: [f32; 4],
    all: f32,
    racks: u32,
}
const KINDS: [&str; 6] = ["guns", "beams", "missiles", "fighters", "bombs", "guns"];
fn harm(r: &Record) -> Vec<Harm> {
    let c = catalog();
    let n = r.ships.len();
    let mut v: Vec<Harm> = (0..n).map(|_| Harm { by: vec![0.0; n + 1], kinds: [0.0; 6], arcs: [0.0; 4], all: 0.0, racks: 0 }).collect();
    for s in r.shots.iter().filter(|s| (s.to as usize) < n && struck(s)) {
        let f = &r.frames[((s.t1 * 10.0) as usize).min(r.frames.len() - 1)].ships[s.to as usize];
        // Missiles curve, so what counts is the last of their way, not where they set out.
        let came = match s.path.as_slice() {
            [.., a, b] if a.dist(*b) > 0.01 => *a - *b,
            _ => s.p0 - f.pos,
        };
        let back = crate::math::Attitude { yaw: f.yaw, pitch: f.pitch }.to_local(came);
        let (k, w) = match s.kind {
            ShotKind::Bomb => (4, c.bomb.damage),
            ShotKind::Fighter => (3, c.fighter.damage / 2.0),
            ShotKind::BaseGun => (5, c.battle.turret_damage / 5.0),
            kind => {
                let w = setup_of(r, s.from).and_then(|a| a.design.outside.get(s.mount as usize)).and_then(|o| c.outside(&o.part)).map_or(0.0, |p| p.damage / p.rounds.max(1) as f32);
                (match kind { ShotKind::Beam => 1, ShotKind::Missile | ShotKind::Torpedo => 2, _ => 0 }, w)
            }
        };
        let h = &mut v[s.to as usize];
        h.by[(s.from as usize).min(n)] += w;
        h.kinds[k] += w;
        h.arcs[hurt::arc_of(back)] += w;
        h.all += w;
        h.racks += (k == 2) as u32;
    }
    v
}
fn most(v: &[f32]) -> usize {
    (0..v.len()).fold(0, |b, a| if v[a] > v[b] { a } else { b })
}
fn word(n: usize) -> String {
    ["no", "one", "two", "three", "four", "five", "six"].get(n).map_or(n.to_string(), |w| w.to_string())
}
/// "Hard Bargain's guns broke it open from starboard". It must read true beside the chain that ends in `id`: a side is only
/// named when every shield and hole in the chain is on that side, and the ship that made the last hole is given its due.
fn undone(r: &Record, h: &Harm, id: u32) -> Option<String> {
    if h.all <= 0.0 {
        return None;
    }
    let n = r.ships.len();
    let top = most(&h.by);
    let name = if top == n { name_of(r, 254) } else { name_of(r, top as u8) };
    let with = KINDS[most(&h.kinds)];
    let crowd = h.by.iter().filter(|b| **b > h.all * 0.12).count();
    let side = most(&h.arcs);
    let chain: Vec<&Event> = line(r, id).into_iter().filter_map(|k| event(r, k)).collect();
    let agree = chain.iter().all(|e| match e.what {
        What::ShieldArcDown { arc } => arc as usize == side,
        What::Breach { dir, at, deck, .. } => setup_of(r, e.ship).is_some_and(|s| from_side(dir, &where_at(&s.design, deck as usize, at.x, at.z)).is_some_and(|x| x.0 == side)),
        _ => true,
    });
    let opened = chain.iter().rev().find(|e| matches!(e.what, What::Breach { .. })).map(|e| e.by).filter(|b| (*b as usize) < n && *b as usize != top);
    let from = if agree && h.arcs[side] > h.all * 0.45 { format!(" from {}", ["the bow", "the stern", "port", "starboard"][side]) } else { String::new() };
    Some(if let (Some(b), true) = (opened, h.by[top] > h.all * 0.65) {
        format!("{name}'s {with} did most of the harm, and {} finished it", name_of(r, b))
    } else if h.by[top] > h.all * 0.65 {
        format!("{name}'s {with} broke it open{from}")
    } else if crowd >= 3 {
        format!("{} were on it at once, {name} above all", cap(&word(crowd)))
    } else {
        let next = (0..=n).filter(|k| *k != top).fold(None, |b: Option<usize>, k| if b.map_or(true, |b| h.by[k] > h.by[b]) { Some(k) } else { b });
        let second = next.filter(|k| *k < n).map_or(name_of(r, 254), |k| name_of(r, k as u8));
        match opened.filter(|b| next != Some(*b as usize)) {
            Some(b) => format!("{name} and {second} did most of the harm, and {} finished it", name_of(r, b)),
            None => format!("{name} and {second} broke it open{from}, mostly with {with}"),
        }
    })
}
/// How the numbers stand once this ship is gone: "One left against three".
fn tide(r: &Record, id: u32) -> Option<String> {
    let e = event(r, id)?;
    let side = r.ships.get(e.ship as usize)?.0;
    let mut out = vec![false; r.ships.len()];
    for x in &r.events[..=id as usize] {
        if matches!(x.what, What::ShipLost { .. } | What::Withdrew | What::Drifting) && (x.ship as usize) < out.len() {
            out[x.ship as usize] = true;
        }
    }
    let left = |s: u8| r.ships.iter().zip(&out).filter(|(x, o)| x.0 == s && !**o).count();
    let (us, them) = (left(side), left(1 - side));
    if r.ships.iter().filter(|x| x.0 == side).count() < 2 || them == 0 {
        return None;
    }
    Some(if us == 0 { "It was the last of them".into() } else { format!("That left {} against {}", word(us), word(them)) })
}
/// Hull left on a side, each ship counting for what it cost.
fn left_of(r: &Record, side: u8) -> f32 {
    let (mut a, mut b) = (0.0, 0.0);
    for i in (0..r.ships.len()).filter(|i| r.ships[*i].0 == side) {
        let cost = setup_of(r, i as u8).map_or(1.0, |s| s.design.check().stats.scrap as f32);
        a += cost * if r.outcome.ships[i].state == ShipState::Wreck { 0.0 } else { r.outcome.ships[i].condition.hull };
        b += cost;
    }
    a / b.max(1.0)
}

// ---- key moments --------------------------------------------------------------------------------
#[derive(Clone, Copy, PartialEq)]
enum Sort {
    Lost,
    Mind,
    Store,
    Power,
    Shield,
    Gun,
    Wing,
    Other,
}
struct Pick {
    id: u32,
    tick: u32,
    sort: Sort,
    weight: f32,
    title: String,
    detail: String,
}
/// What each side has left in the fight, ten times a second: hull still under command, each ship counting for its cost.
fn strength(r: &Record, scrap: &[f32]) -> Vec<[f32; 2]> {
    let mut all = [0.0f32; 2];
    r.ships.iter().zip(scrap).for_each(|(s, c)| all[s.0 as usize] += c);
    r.frames
        .iter()
        .map(|f| {
            let mut v = [0.0f32; 2];
            for (i, x) in f.ships.iter().enumerate() {
                let k = match x.state {
                    ShipState::Fighting => 1.0,
                    ShipState::Rebooting => 0.8,
                    ShipState::Withdrawing | ShipState::Gone => 0.4,
                    ShipState::Drifting => 0.1,
                    ShipState::Wreck => 0.0,
                };
                v[r.ships[i].0 as usize] += scrap[i] * x.hull * k;
            }
            [v[0] / all[0].max(1.0), v[1] / all[1].max(1.0)]
        })
        .collect()
}
/// The four to ten events that tell how the fight went, in time order: what opened it, what turned it, how it ended, and
/// then whatever else mattered most.
pub(super) fn moments(r: &Record) -> Vec<Moment> {
    let scrap: Vec<f32> = (0..r.ships.len()).map(|i| setup_of(r, i as u8).map_or(1.0, |s| s.design.check().stats.scrap as f32)).collect();
    let share = |i: u8| {
        let Some((side, _)) = r.ships.get(i as usize) else { return 0.5 };
        let all: f32 = r.ships.iter().zip(&scrap).filter(|(s, _)| s.0 == *side).map(|x| x.1).sum();
        scrap[i as usize] / all.max(1.0)
    };
    let mut c: Vec<Pick> = vec![];
    let n = r.ships.len();
    let (mut shield, mut dry, mut gunless) = (vec![false; n], vec![false; n], vec![false; n]);
    let mut power: Vec<Vec<&str>> = vec![vec![]; n];
    let mut wing = vec![0usize; n];
    let whole: Vec<usize> = (0..n).map(|i| r.fighters.iter().filter(|f| **f as usize == i).count()).collect();
    let losses = r.events.iter().filter(|e| matches!(e.what, What::ShipLost { .. })).count();
    let mut lost = 0;
    let harms = harm(r);
    let level = strength(r, &scrap);
    // When each ship stopped fighting; the last place is for the base and the battle.
    let mut ends = vec![r.outcome.ticks; n + 1];
    for e in r.events.iter().rev().filter(|e| matches!(e.what, What::ShipLost { .. } | What::Withdrew) && (e.ship as usize) < n) {
        ends[e.ship as usize] = e.tick;
    }
    let mut spare: Vec<Option<u32>> = vec![None; n];
    let mut guns_left = r.base_guns.len();
    for e in &r.events {
        let i = e.ship as usize;
        let v = share(e.ship);
        let who = name_of(r, e.ship);
        let fallback = Design::new("", "");
        let d = setup_of(r, e.ship).map_or(&fallback, |s| &s.design);
        let why = because(r, e.id);
        // Seconds this ship still had to fight. A computer lost with the ship is no story; one lost early is.
        let had = (ends[i.min(n)].max(e.tick) - e.tick) as f32 / TICKS_PER_SEC as f32;
        let hold = ((had - 2.0) / 9.0).clamp(0.0, 1.0);
        // How much worse this side fared than the other over the next seconds.
        let swing = r.ships.get(i).map_or(0.0, |s| {
            let (a, b) = (level[((e.tick / FRAME_EVERY) as usize).saturating_sub(5).min(level.len() - 1)], level[((e.tick / FRAME_EVERY) as usize + 80).min(level.len() - 1)]);
            let fell = |s: usize| a[s] - b[s];
            (fell(s.0 as usize) - fell(1 - s.0 as usize)).clamp(0.0, 0.5)
        });
        let sort = match &e.what {
            What::ShipLost { .. } | What::Withdrew => Sort::Lost,
            What::ComputerLost { .. } | What::Drifting => Sort::Mind,
            What::AmmoExploded { .. } | What::AmmoCut { .. } => Sort::Store,
            What::PowerShort { .. } => Sort::Power,
            What::ShieldArcDown { .. } => Sort::Shield,
            What::MountLost { .. } | What::WeaponSilent { .. } => Sort::Gun,
            What::FightersOut { .. } | What::FighterLost => Sort::Wing,
            _ => Sort::Other,
        };
        let mut add = |weight: f32, title: String, detail: String| c.push(Pick { id: e.id, tick: e.tick, sort, weight: (weight + 0.3 * swing).min(1.0), title, detail });
        match &e.what {
            What::ShipLost { how } => {
                lost += 1;
                let w = 0.55 + 0.35 * v + if lost == 1 { 0.1 } else { 0.0 } + if lost == losses { 0.1 } else { 0.0 };
                let detail = match (how.as_str(), why, harms.get(i).and_then(|h| undone(r, h, e.id))) {
                    ("ammo exploded", Some(w), _) => w.replace(" after ammo store hit", if e.by < 255 { " under fire" } else { "" }),
                    ("hull gave way", _, Some(u)) => u,
                    (_, Some(w), _) if w.starts_with("A collision") => "It hit something hard, and its hull was too thin by then".into(),
                    ("hull gave way", Some(w), _) if w.starts_with("Hull holed") => "Holed once too often".into(),
                    (_, Some(w), _) => format!("{} after {}", cap(how), first_half(&w)),
                    (_, None, _) => cap(how),
                };
                let detail = match spare.get(i).copied().flatten() {
                    Some(t) if e.tick > t + 5 * TICKS_PER_SEC => format!("On its backup computer since {}. {detail}", clock(t)),
                    _ => detail,
                };
                let detail = match tide(r, e.id) {
                    Some(t) => format!("{detail}. {t}"),
                    None => detail,
                };
                add(w, format!("{who} lost"), detail);
            }
            What::ComputerLost { .. } => {
                let next = r.events[e.id as usize + 1..].iter().find(|x| x.cause == Some(e.id));
                match next.map(|x| &x.what) {
                    Some(What::BackupOn { aim_from, aim_to, .. }) if (aim_from - aim_to).abs() > 1.0 => {
                        spare[i] = Some(e.tick);
                        add(0.46 + 0.25 * v + 0.24 * hold, "Main computer hit".into(), format!("{who} on backup: aim {aim_from:.0}% down to {aim_to:.0}%"))
                    }
                    Some(What::Drifting) => add(0.55 + 0.3 * v + 0.1 * hold, format!("{who} adrift"), {
                        // Did it carry a spare, and when did that go?
                        let spare = r.events[..e.id as usize].iter().rev().find(|x| x.ship == e.ship && matches!(x.what, What::RoomLost { room } if part_of(d, room).is_some_and(|p| p.kind == InsideKind::Computer)) && Some(x.id) != e.cause);
                        match spare {
                            Some(x) => format!("Its last computer was hit. The other had gone at {}", clock(x.tick)),
                            None => "Its only working computer was hit".into(),
                        }
                    }),
                    _ => add(0.3 + 0.2 * v + 0.1 * hold, "Main computer hit".into(), format!("{who} switched to a backup")),
                }
            }
            What::Drifting if matches!(e.cause.and_then(|k| event(r, k)).map(|k| &k.what), Some(What::PowerShort { .. })) => add(0.55 + 0.3 * v, format!("{who} adrift"), "No generator left, and the batteries were flat".into()),
            What::AmmoExploded { shots, room } => add(if part_of(d, *room).is_some_and(|p| p.vents) { 0.2 } else { 0.3 + 0.25 * v + (shots / 1500.0).min(0.12) + 0.08 * hold }, "Ammo store exploded".into(), match because(r, e.cause.unwrap_or(e.id)) {
                Some(w) => format!("{who}: {shots:.0} shots went up. {w}"),
                None => format!("{who}: {shots:.0} shots went up"),
            }),
            What::AmmoCut { rooms } => {
                // When that leaves the guns empty, the guns going quiet is what is seen, and their own moment tells of this.
                let quiet = r.events[e.id as usize + 1..].iter().take_while(|x| x.tick < e.tick + 10).any(|x| x.cause == Some(e.id) && matches!(x.what, What::WeaponSilent { .. }));
                add(if quiet { 0.2 } else { 0.44 } + 0.2 * v + 0.2 * hold, "Ammo cut off".into(), format!("{who}: {} behind the lost one cannot reach the lift", plural(rooms.len(), "store", "stores")));
            }
            What::WeaponSilent { mount, why: how } if how == "ammo" && !dry[i] => {
                dry[i] = true;
                let gun = cap(&mount_name(d, *mount));
                let cut = matches!(e.cause.and_then(|k| event(r, k)).map(|k| &k.what), Some(What::AmmoCut { .. }));
                add(if cut { 0.46 + 0.2 * hold } else if e.cause.is_some() { 0.36 + 0.2 * hold } else { 0.32 } + 0.2 * v, format!("{gun} stopped"), match why {
                    Some(w) => format!("{who}: {}", w.to_lowercase()),
                    None => format!("{who} is out of ammo"),
                });
            }
            // Drones and sensors are the first to go and the least missed: that is no moment. Guns going dark is one. Shields and
            // engines count only when they stay off, and then for less than any loss. Power that was never enough is a note.
            What::PowerShort { off } if !matches!(off.as_str(), "repair" | "sensors") && !power[i].contains(&off.as_str()) => {
                let back = r.events[e.id as usize + 1..].iter().find(|x| x.ship == e.ship && matches!(&x.what, What::PowerBack { on } if on == off)).map_or(ends[i.min(n)], |x| x.tick);
                let dark = back.max(e.tick).saturating_sub(e.tick) as f32 / TICKS_PER_SEC as f32;
                let guns = matches!(off.as_str(), "weapons" | "computer");
                if dark < if guns { 4.0 } else { 8.0 } {
                    continue;
                }
                power[i].push(off.as_str());
                let own = if e.cause.is_some() { 0.14 + 0.12 * hold } else { 0.04 };
                let much = match off.as_str() { "weapons" | "computer" => 0.24, "shields" => 0.08, _ => 0.02 };
                let title = format!("{} lost power", cap(match off.as_str() { "weapons" => "guns", x => x }));
                // Name the generator, and what laid it open.
                let hit = e.cause.and_then(|k| event(r, k)).and_then(|k| Some((brief(r, k)?, because(r, k.id))));
                let why = match hit {
                    Some((a, Some(b))) if !b.starts_with("Hull holed") => Some(format!("{a} after {}", b.to_lowercase().split(" after ").next().unwrap_or_default())),
                    Some((a, _)) => Some(a),
                    None => why,
                };
                add(own + much + 0.12 * v, title, match why {
                    Some(w) => format!("{who}: {}", w.to_lowercase()),
                    None => format!("{who} makes too little for everything it carries"),
                });
            }
            What::ShieldArcDown { arc } if !shield[i] => {
                shield[i] = true;
                add(0.2 + 0.15 * v, format!("{} down", cap(arc_name(*arc))), match (why, e.by) {
                    (Some(w), _) => format!("{who}: {}", w.to_lowercase()),
                    (None, b) if b < 255 => format!("{who}, under fire from {}", name_of(r, b)),
                    _ => who,
                });
            }
            What::MountLost { mount } => {
                let p = d.outside.get(*mount as usize).and_then(|o| catalog().outside(&o.part));
                if p.is_some_and(|p| p.kind.is_weapon() && p.size >= Size::M) && !gunless[i] {
                    gunless[i] = true;
                    add(0.22 + 0.18 * v, format!("{} shot away", cap(&mount_name(d, *mount))), why.map_or(who.clone(), |w| format!("{who}: {}", w.to_lowercase())));
                }
            }
            What::HulkExploded { .. } => add(if r.events.iter().any(|x| x.cause == Some(e.id)) { 0.55 } else { 0.25 }, "A hulk went up".into(), "Old ammo aboard. Anyone close by was hit".into()),
            What::BaseWallsDown => add(0.9, "Walls down".into(), format!("{who} lies open")),
            What::BaseGunLost { .. } => {
                guns_left = guns_left.saturating_sub(1);
                add(if guns_left == 0 { 0.75 } else { 0.24 }, if guns_left == 0 { "Last base gun silenced".into() } else { "Base gun knocked out".into() }, format!("{who}: {} left", plural(guns_left, "gun", "guns")));
            }
            What::FightersOut { n } => add(0.22 + 0.1 * v, "Fighters away".into(), format!("{who} launched {n}")),
            What::FighterLost => {
                wing[i] += 1;
                if whole[i] >= 4 && wing[i] == whole[i].div_ceil(2) {
                    add(0.3 + 0.15 * v, "Half the wing gone".into(), format!("{who} has {} fighters left", whole[i] - wing[i]));
                }
            }
            What::Withdrew => add(0.42 + 0.2 * v, format!("{who} got away"), "Out of reach, with its damage".into()),
            What::Collided { with } => add(0.26 + 0.1 * v, "Collision".into(), if *with < 254 { format!("{who} ran into {}", name_of(r, *with)) } else { format!("{who} ran into a rock") }),
            What::TimeUp => {
                let (a, b) = (left_of(r, 0), left_of(r, 1));
                let lead = |s: u8| r.ships.iter().position(|x| x.0 == s).map_or("the base".into(), |i| name_of(r, i as u8));
                let better = if a >= b { 0 } else { 1 };
                add(0.4, "Time ran out".into(), if (a - b).abs() < 0.08 {
                    format!("Nothing in it: {:.0}% of the hull left on one side, {:.0}% on the other", 100.0 * a.max(b), 100.0 * a.min(b))
                } else {
                    format!("{}'s side had the better of it: {:.0}% of the hull left against {:.0}%", lead(better), 100.0 * a.max(b), 100.0 * a.min(b))
                })
            }
            _ => {}
        }
    }
    let want = ((r.outcome.ticks / 180) as usize).clamp(4, 10);
    let best = |ok: &dyn Fn(&Pick) -> bool| (0..c.len()).filter(|k| ok(&c[*k])).fold(None, |b: Option<usize>, k| if b.map_or(true, |b| c[k].weight > c[b].weight) { Some(k) } else { b });
    let mut out: Vec<usize> = vec![];
    // What opened it: the first thing of weight to go wrong for anybody, before ships were being lost.
    let calm = c.iter().find(|p| p.sort == Sort::Lost).map_or(u32::MAX, |p| p.tick);
    let early = calm.min((r.outcome.ticks as f32 * 0.4) as u32);
    let first = best(&|p| p.tick < early && !matches!(p.sort, Sort::Wing | Sort::Lost) && p.weight >= 0.2).or_else(|| best(&|p| p.tick < early && p.weight >= 0.2));
    out.extend(first);
    let from = first.map_or(0, |k| c[k].tick);
    // How it ended.
    let last = c.iter().rposition(|p| p.sort == Sort::Lost || matches!(r.events[p.id as usize].what, What::Drifting | What::ComputerLost { .. } | What::TimeUp | What::BaseWallsDown | What::BaseGunLost { .. }));
    out.extend(last.filter(|k| Some(*k) != first));
    // Then the most telling of the rest, spread out: something else close by in time makes a moment worth less.
    for (gap, floor) in [(90, 0.28), (60, 0.2), (30, 0.0)] {
        while out.len() < want && (gap == 90 || out.len() < 4) {
            // The same sort of thing again is worth less each time.
            let mut top: Option<(f32, usize)> = None;
            for (k, p) in c.iter().enumerate() {
                if p.weight < floor || out.iter().any(|o| c[*o].tick.abs_diff(p.tick) < gap) || p.tick < from && p.weight < 0.45 {
                    continue;
                }
                let again = out.iter().filter(|o| c[**o].sort == p.sort).count();
                let v = p.weight * if p.sort == Sort::Lost { [1.0, 0.95, 0.85, 0.75] } else { [1.0, 0.75, 0.55, 0.4] }[again.min(3)];
                if v >= floor * 0.8 && top.map_or(true, |b| v > b.0) {
                    top = Some((v, k));
                }
            }
            match top {
                Some((_, k)) => out.push(k),
                None => break,
            }
        }
    }
    out.sort_by_key(|k| c[*k].id);
    out.into_iter()
        .map(|k| {
            let p = &c[k];
            let e = event(r, p.id).unwrap();
            let chain = match e.what {
                What::FighterLost => wing_chain(r, e),
                What::TimeUp => time_chain(r, e),
                _ => explain(r, p.id),
            };
            Moment { tick: e.tick, event: p.id, ship: e.ship, title: p.title.clone(), detail: p.detail.clone(), chain, weight: p.weight }
        })
        .collect()
}

/// Where half a wing went.
fn wing_chain(r: &Record, e: &Event) -> Vec<String> {
    let mut by: Vec<(usize, u8)> = vec![];
    let mut v = vec![];
    for x in r.events[..=e.id as usize].iter().filter(|x| x.ship == e.ship) {
        match x.what {
            What::FightersOut { .. } => v.push(say(r, x, true)),
            What::FighterLost => match by.iter_mut().find(|b| b.1 == x.by) {
                Some(b) => b.0 += 1,
                None => by.push((1, x.by)),
            },
            _ => {}
        }
    }
    by.sort_by_key(|b| (std::cmp::Reverse(b.0), b.1));
    let all: usize = by.iter().map(|b| b.0).sum();
    v.push(format!("By {} it had lost {all} of them.", clock(e.tick)));
    for b in by.iter().filter(|b| b.1 < 255).take(2) {
        v.push(format!("{} shot down {}.", name_of(r, b.1), b.0));
    }
    v
}
/// Why nobody finished it: who had run dry by the end, or was still far off.
fn time_chain(r: &Record, e: &Event) -> Vec<String> {
    let mut v = vec![];
    for i in 0..r.ships.len() as u8 {
        let dry = r.events.iter().find(|x| x.ship == i && x.cause.is_none() && matches!(&x.what, What::WeaponSilent { why, .. } if why == "ammo"));
        if let (Some(x), true, true) = (dry, r.outcome.ships[i as usize].state == ShipState::Fighting, v.len() < 3) {
            v.push(format!("{} had been out of ammo since {}.", name_of(r, i), clock(x.tick)));
        }
    }
    v.push(say(r, e, true));
    v
}

// ---- what to change -------------------------------------------------------------------------------
struct Tip {
    weight: f32,
    /// For `drafting::mend`.
    code: String,
    ship: usize,
    text: String,
    /// What to say when no change to the drawing answers it. Without this, a fault that cannot be mended is not mentioned.
    or: Option<String>,
}
/// The design with a piece of advice taken, or `None` when it is about how to fly, not what to build.
pub fn follow(r: &Record, a: &Advice, unlocked: &[String]) -> Option<Design> {
    let s = r.setup.sides.iter().flat_map(|s| &s.ships).find(|s| s.id == a.ship)?;
    crate::drafting::mend(&s.design, &a.code, unlocked).map(|m| m.design)
}
/// One to three changes for each side, drawn from what went wrong for it.
pub(super) fn advice(r: &Record) -> Vec<Advice> {
    let mut tips: Vec<Tip> = vec![];
    let harms = harm(r);
    for (i, h) in harms.iter().enumerate() {
        ship_tips(r, i, h, &harms, &mut tips);
    }
    tips.sort_by(|a, b| b.weight.partial_cmp(&a.weight).unwrap().then(a.ship.cmp(&b.ship)).then(a.code.cmp(&b.code)));
    let mut out = vec![];
    for side in 0..2u8 {
        let mut had: Vec<(&str, usize)> = vec![];
        for t in tips.iter().filter(|t| r.ships[t.ship].0 == side) {
            let kind = t.code.split(':').next().unwrap_or("");
            // One tip of each sort, and no more than two about one ship.
            if had.len() >= 3 || had.iter().any(|h| h.0 == kind) || had.iter().filter(|h| h.1 == t.ship).count() >= 2 {
                continue;
            }
            if !had.is_empty() && t.weight < 0.3 {
                break;
            }
            let set = setup_of(r, t.ship as u8).unwrap();
            let Some(fix) = crate::drafting::mend(&set.design, &t.code, &[]).map(|m| m.what).or(t.or.clone()) else { continue };
            had.push((kind, t.ship));
            out.push(Advice { ship: set.id, text: t.text.clone(), fix, code: t.code.clone() });
        }
    }
    out
}
fn ship_tips(r: &Record, i: usize, h: &Harm, harms: &[Harm], tips: &mut Vec<Tip>) {
    let Some(set) = setup_of(r, i as u8) else { return };
    let d = &set.design;
    let who = &set.name;
    let res = &r.outcome.ships[i];
    let lost = matches!(res.state, ShipState::Wreck | ShipState::Drifting);
    let c = catalog();
    let check = d.check();
    let k = &check.stats;
    let mine: Vec<&Event> = r.events.iter().filter(|e| e.ship as usize == i).collect();
    // The ships that were lost, and the dear ones, first.
    let side = r.ships[i].0;
    let all: f32 = (0..r.ships.len()).filter(|j| r.ships[*j].0 == side).filter_map(|j| setup_of(r, j as u8)).map(|s| s.design.hull().map_or(1.0, |h| h.squares as f32)).sum();
    let scale = if lost { 1.0 } else { 0.6 } * (0.8 + 0.3 * d.hull().map_or(1.0, |h| h.squares as f32) / all.max(1.0));
    let mut tip = |weight: f32, code: String, text: String, or: Option<&str>| tips.push(Tip { weight: weight * scale, code, ship: i, text, or: or.map(|s| s.into()) });
    let end = mine.iter().find(|e| matches!(e.what, What::ShipLost { .. })).map_or(r.outcome.ticks, |e| e.tick);
    let effects = |id: u32| r.events.iter().filter(move |x| x.cause == Some(id));
    let won = r.outcome.verdict == if side == 0 { Verdict::Side0 } else { Verdict::Side1 };

    // Computers.
    let flown = check.main.and_then(|m| part_of(d, m as u16));
    if let Some(e) = mine.iter().find(|e| matches!(e.what, What::Drifting)) {
        if matches!(e.cause.and_then(|k| event(r, k)).map(|k| &k.what), Some(What::PowerShort { .. })) {
            tip(0.95, "power".into(), format!("{who} lost its power at {} and drifted.", clock(e.tick)), Some("Spread its generators over two decks, so that one hit cannot take them all."));
        } else if k.computers <= 1 {
            tip(1.0, "backup".into(), format!("{who}'s only computer was hit at {}, and it drifted.", clock(e.tick)), Some("Make room for a small backup computer, away from the main one. It takes one square."));
        } else {
            tip(0.7, "backup".into(), format!("{who} lost every computer by {}.", clock(e.tick)), None);
        }
    } else if let Some((e, room, from, to)) = mine.iter().find_map(|e| match e.what {
        What::BackupOn { room: _, aim_from, aim_to } if aim_from - aim_to > 12.0 => {
            let lost = e.cause.and_then(|k| event(r, k))?;
            let What::ComputerLost { room } = lost.what else { return None };
            Some((lost, room, aim_from, aim_to))
        }
        _ => None,
    }) {
        // Early on it costs the battle; near the end it costs little.
        let early = 1.0 - e.tick as f32 / end.max(1) as f32;
        tip(0.4 + 0.4 * early, format!("computer:{room}"), format!("{who}'s main computer was hit at {}, and its aim fell from {from:.0}% to {to:.0}%.", clock(e.tick)), None);
    }
    if flown.is_some_and(|p| p.orders <= 1) && d.hull().is_some_and(|h| h.class != HullClass::Hauler) {
        let (gone, met) = (res.shots, res.hits);
        let text = if gone >= 30 { format!("With a small computer, {who} hit with {} shots in 100 and flew almost straight.", 100 * met / gone) } else { format!("With a small computer, {who} flew almost straight and shot where the target had been.") };
        tip(0.9, "brain".into(), text, None);
    }

    // Ammo.
    let mut worst: Option<(usize, &Event, u16)> = None;
    for e in &mine {
        if let What::AmmoExploded { room, .. } = e.what {
            let broke = effects(e.id).filter(|x| matches!(x.what, What::RoomLost { .. } | What::ShipLost { .. } | What::MountLost { .. })).count();
            if broke > 0 && worst.map_or(true, |w| broke > w.0) {
                worst = Some((broke, e, room));
            }
        }
    }
    if let Some((broke, e, room)) = worst {
        let mut next: Vec<&str> = effects(e.id).filter_map(|x| if let What::RoomLost { room } = x.what { Some(room_kind(d, room)) } else { None }).collect();
        next.dedup();
        let ended = effects(e.id).any(|x| matches!(x.what, What::ShipLost { .. }));
        let took = match next.as_slice() {
            [] if ended => "the ship".into(),
            [] => "a mount".into(),
            [a] => format!("the {a}"),
            [a, b, ..] => format!("the {a}, the {b}{}", if broke > 2 { format!(" and {} more", broke - 2) } else { String::new() }).replacen(", the", if broke > 2 { ", the" } else { " and the" }, 1),
        };
        tip(0.5 + 0.03 * broke.min(5) as f32 + if ended { 0.15 } else { 0.0 }, format!("blast:{room}"), format!("{who}'s {} exploded at {} and took {took} with it.", room_name(d, room), clock(e.tick)), None);
    }
    if let Some(e) = mine.iter().find(|e| matches!(e.what, What::AmmoCut { .. })) {
        tip(0.75, "cut".into(), format!("One hit at {} cut {who}'s ammo off from the lift.", clock(e.tick)), Some("Put a second store beside the lift on another deck, so that the guns have two ways to be fed."));
    }
    if let Some(e) = mine.iter().find(|e| matches!(&e.what, What::WeaponSilent { why, .. } if why == "ammo") && e.cause.is_none()) {
        if e.tick + 15 * TICKS_PER_SEC < end {
            tip(0.55 + 0.3 * (1.0 - e.tick as f32 / end as f32), "dry".into(), format!("{who} ran out of ammo at {}, with {} seconds still to fight.", clock(e.tick), (end - e.tick) / TICKS_PER_SEC), None);
        }
    }

    // Power. The drones and the sensors going off is a nuisance, not a reason.
    let shorts = || mine.iter().filter_map(|e| if let What::PowerShort { off } = &e.what { Some((e, off.as_str())) } else { None });
    if let Some((e, off)) = shorts().find(|x| !matches!(x.1, "repair" | "sensors")) {
        let weight = if off == "engines" { 0.5 } else { 0.68 };
        match e.cause.and_then(|k| event(r, k)).map(|k| &k.what) {
            // Lost to a hit: more generators help little, so other faults go first.
            Some(What::RoomLost { room } | What::RoomDamaged { room, .. }) => tip(weight * 0.65, "power".into(), format!("A hit on a {} left {who} short of power, and its {} went off at {}.", room_kind(d, *room), group(off), clock(e.tick)), None),
            _ => tip(weight + 0.1, "power".into(), format!("{who} could not feed everything: its {} went off at {}.", group(off), clock(e.tick)), None),
        }
    }

    // Where it was being hit, and by what.
    let friends: Vec<&ShipSetup> = (0..r.ships.len()).filter(|j| *j != i && r.ships[*j].0 == side).filter_map(|j| setup_of(r, j as u8)).collect();
    let carries = |s: &ShipSetup, k: OutsideKind| s.design.outside.iter().any(|o| c.outside(&o.part).is_some_and(|p| p.kind == k));
    // It has no gun to spare for a turret, so somebody else must bring one.
    let guard = match friends.iter().find(|s| carries(s, OutsideKind::Pd)) {
        Some(s) => format!("It has no gun to spare for a turret, but {} has one. Put {} first in the squad and order {who} to escort.", s.name, s.name),
        None if friends.is_empty() => "It has no gun to spare for a turret. Send a ship with point defence along.".into(),
        None => "It has no gun to spare for a turret, and nobody in the squad carries one. Give one ship point defence, and keep it close.".into(),
    };
    let pd = d.outside.iter().filter(|o| c.outside(&o.part).is_some_and(|p| p.kind == OutsideKind::Pd)).count();
    let share = |x: f32| x / h.all.max(1e-3);
    if h.racks >= 6 && share(h.kinds[2]) > 0.4 {
        tip(if pd == 0 { 0.5 } else { 0.4 }, "missiles".into(), format!("Missiles did {:.0}% of the harm to {who}{}.", 100.0 * share(h.kinds[2]), if pd == 0 { ", and it had nothing to stop them" } else { "" }), Some(&guard));
    }
    if share(h.kinds[3]) > 0.35 {
        tip(if pd == 0 { 0.5 } else { 0.42 }, "fighters".into(), format!("Fighters did {:.0}% of the harm to {who}{}.", 100.0 * share(h.kinds[3]), if pd == 0 { ", and it had no turret to meet them" } else { "" }), Some(&guard));
    }
    let arc = most(&h.arcs);
    if h.all > 0.0 && res.condition.hull < if won { 0.55 } else { 0.75 } {
        let part = 100.0 * share(h.arcs[arc]);
        let down = mine.iter().find(|e| matches!(e.what, What::ShieldArcDown { arc: a } if a as usize == arc));
        let name = ["bow", "stern", "port side", "starboard side"][arc];
        let shield = arc_name(arc as u8);
        let text = match down {
            Some(e) if part < 40.0 => format!("{who} was hit from every side. Its {shield} failed at {}.", clock(e.tick)),
            Some(e) => format!("{who}'s {shield} failed at {}, and {part:.0}% of the harm came from that side.", clock(e.tick)),
            None if part < 40.0 => format!("{who} was hit from every side{}.", if k.shield <= 0.0 { ", with no shield to stop it" } else { "" }),
            None => format!("{part:.0}% of the harm to {who} came from the {name}{}.", if k.shield <= 0.0 { ", with no shield to stop it" } else { "" }),
        };
        let early = down.map_or(0.5, |e| 1.0 - e.tick as f32 / end.max(1) as f32);
        tip(0.36 + 0.2 * (part / 100.0) + 0.14 * early, format!("side:{arc}"), text, None);
    }

    // Did it pull its weight?
    let dealt: Vec<f32> = harms.iter().map(|x| x.by[i]).collect();
    let gave: f32 = dealt.iter().sum();
    if !won && gave < h.all * 0.7 && h.all > 0.0 && k.fighters == 0 {
        tip(0.52 + 0.2 * (1.0 - gave / h.all), "guns".into(), format!("{who} gave {gave:.0} damage and took {:.0}: it was outgunned.", h.all), None);
    }
    let foes = dealt.iter().filter(|x| **x > gave * 0.12).count();
    let killed = res.kills > 0;
    if !won && !killed && foes >= 3 && k.orders >= 1 && d.orders.middle.target != crate::design::Target::Weakest {
        tip(0.46, "spread".into(), format!("{who} shot at {} ships and finished none of them.", word(foes)), None);
    }
    if r.outcome.how == "time" && !lost {
        tip(0.8, "late".into(), format!("Time ran out before {who} could finish the fight."), None);
    }

    // Guns that hardly spoke, and shots that hardly hit.
    let mut fired = vec![0u32; d.outside.len()];
    let (mut gone, mut met, mut out, mut stopped) = (0u32, 0u32, 0u32, 0u32);
    let mut range = 0.0;
    for s in r.shots.iter().filter(|s| s.from as usize == i && s.kind != ShotKind::Fighter && s.kind != ShotKind::Pd) {
        if let Some(f) = fired.get_mut(s.mount as usize) {
            *f += 1;
        }
        match s.kind {
            ShotKind::Missile | ShotKind::Torpedo => {
                out += 1;
                stopped += (s.outcome == Outcome::Intercepted) as u32;
            }
            ShotKind::Gun | ShotKind::Rail => {
                gone += 1;
                met += !matches!(s.outcome, Outcome::Miss | Outcome::Rock) as u32;
                let f = &r.frames[((s.t0 * 10.0) as usize).min(r.frames.len() - 1)];
                range += f.ships.get(s.to as usize).map_or(s.p0.dist(s.p1), |o| s.p0.dist(o.pos));
            }
            _ => {}
        }
    }
    for (m, o) in d.outside.iter().enumerate() {
        let Some(p) = c.outside(&o.part) else { continue };
        let gun = matches!(p.kind, OutsideKind::Gun | OutsideKind::Beam);
        if !gun || mine.iter().any(|e| matches!(e.what, What::MountLost { mount } if mount as usize == m) || matches!(e.what, What::WeaponSilent { mount, .. } if mount as usize == m)) {
            continue;
        }
        let each = (p.barrels.max(1) * p.rounds.max(1)) as f32;
        let could = (end as f32 / 20.0 - 14.0).max(1.0) / p.reload;
        let did = fired[m] as f32 / each;
        if could > 6.0 && did < could * 0.3 {
            tip(0.5, format!("arc:{m}"), format!("{who}'s {} {}.", mount_name(d, m as u16), match did.round() as usize { 0 => "never fired".into(), n => format!("fired only {} in the whole fight", plural(n, "time", "times")) }), None);
        }
    }
    if gone >= 60 && (met as f32) < gone as f32 * 0.22 {
        tip(0.55, "aim".into(), format!("Only {} in 100 of {who}'s shells hit anything, at an average range of {:.0}.", 100 * met / gone, range / gone as f32), None);
    }
    if out >= 12 && stopped * 100 > out * 45 {
        tip(0.42, "stopped".into(), format!("Their point defence stopped {stopped} of {who}'s {out} missiles."), Some("Send a ship with guns in first, or bring enough racks to swamp the turrets."));
    }
    if mine.iter().any(|e| matches!(&e.what, What::ShipLost { how } if how == "burned out")) {
        tip(0.6, "fire".into(), format!("{who} burned out."), None);
    }
    let start = set.condition.as_ref().map_or(1.0, |c| c.hull);
    if start < 0.8 {
        tip(if lost { 0.6 } else { 0.35 }, "worn".into(), format!("{who} went in with its hull at {:.0}%.", 100.0 * sim::safe(start)), Some("Dock it for repairs before the next fight."));
    }
    // There is always something to say, if only that it went well.
    let text = format!("{who} came through with {:.0}% of its hull.", res.condition.hull * 100.0);
    if lost {
        let how = mine.iter().find(|e| matches!(e.what, What::ShipLost { .. })).and_then(|e| undone(r, h, e.id));
        tip(0.05, "guns".into(), format!("{who} was lost at {}.{}", clock(end), how.map_or(String::new(), |h| format!(" {h}."))), Some(if friends.is_empty() { "Give it company: a ship on its own draws every gun." } else { "Let a tougher ship close in first, and tell this one to flank or hold its range." }));
    } else if k.mounts_total > k.mounts_used {
        tip(0.12, "guns".into(), text, Some("Put something on its empty mounts."));
    } else if res.condition.hull < 0.35 {
        tip(0.08, "narrow".into(), text, Some(if friends.is_empty() { "That was close. Give it company next time: a ship on its own draws every gun." } else { "That was close. Let a tougher ship close in first, and tell this one to flank or hold its range." }));
    } else {
        tip(0.08, "lead".into(), text, Some(if friends.is_empty() { "Nothing here has to change. Try it against something bigger." } else { "It could lead the line: put it first, and tell the others to fight the same target as the leader." }));
    }
}
