//! Turning events into plain words: the chain behind an event, the key moments, and what to change.
//! Nothing here is invented. Every sentence comes from an event, and every chain follows `Event::cause`.
use super::*;
use crate::catalog::*;
use crate::design::Design;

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
fn room_name(d: &Design, room: u16) -> String {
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
fn where_at(d: &Design, deck: usize, x: f32, z: f32) -> String {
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
fn room_place(d: &Design, room: u16) -> String {
    let (Some(p), Some(k), Some(h)) = (d.inside.get(room as usize), part_of(d, room), d.hull()) else { return "inside".into() };
    let c = hurt::room_centre(h, &p.cells(k), p.deck);
    where_at(d, p.deck, c.x, c.z)
}
/// "rear top gun", "front port missile rack"
fn mount_name(d: &Design, mount: u16) -> String {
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
    ["front shield", "rear shield", "left shield", "right shield"][(a as usize).min(3)]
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
            Some(What::MountLost { .. }) => format!("{its} {} went down with the emitter.", arc_name(*arc)),
            _ if e.by < 255 => format!("{its} {} failed under fire from {}.", arc_name(*arc), name_of(r, e.by)),
            _ => format!("{its} {} failed.", arc_name(*arc)),
        },
        What::ShieldArcUp { arc } => format!("{its} {} came back, weaker.", arc_name(*arc)),
        What::Breach { at, deck, .. } => format!("{its} hull was holed{from}: {}.", where_at(d, *deck as usize, at.x, at.z)),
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
        What::PowerShort { off } => format!("Power ran short and {} {} switched off.", if named { format!("{who}'s {}", group(off)) } else { format!("the {}", group(off)) }, if group(off).ends_with('s') { "were" } else { "was" }),
        What::PowerBack { on } => format!("There was power again for {} {}.", if named { format!("{who}'s") } else { "the".into() }, group(on)),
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
            _ => format!("{it} was lost: the hull gave way."),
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
/// "Ammo store hit after left shield failed"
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

// ---- key moments --------------------------------------------------------------------------------
struct Pick {
    id: u32,
    weight: f32,
    title: String,
    detail: String,
}
/// The four to ten events that mattered most, in time order.
pub(super) fn moments(r: &Record) -> Vec<Moment> {
    let scrap: Vec<f32> = (0..r.ships.len()).map(|i| setup_of(r, i as u8).map_or(1.0, |s| s.design.check().stats.scrap as f32)).collect();
    let share = |i: u8| {
        let Some((side, _)) = r.ships.get(i as usize) else { return 0.5 };
        let all: f32 = r.ships.iter().zip(&scrap).filter(|(s, _)| s.0 == *side).map(|x| x.1).sum();
        scrap[i as usize] / all.max(1.0)
    };
    let mut c: Vec<Pick> = vec![];
    let n = r.ships.len();
    let (mut shield, mut power, mut dry, mut gunless) = (vec![false; n], vec![false; n], vec![false; n], vec![false; n]);
    let mut wing = vec![0usize; n];
    let whole: Vec<usize> = (0..n).map(|i| r.fighters.iter().filter(|f| **f as usize == i).count()).collect();
    let losses = r.events.iter().filter(|e| matches!(e.what, What::ShipLost { .. })).count();
    let mut lost = 0;
    let mut guns_left = r.base_guns.len();
    for e in &r.events {
        let i = e.ship as usize;
        let v = share(e.ship);
        let who = name_of(r, e.ship);
        let fallback = Design::new("", "");
        let d = setup_of(r, e.ship).map_or(&fallback, |s| &s.design);
        let why = because(r, e.id);
        let mut add = |weight: f32, title: String, detail: String| c.push(Pick { id: e.id, weight: weight.min(1.0), title, detail });
        match &e.what {
            What::ShipLost { how } => {
                lost += 1;
                let w = 0.55 + 0.35 * v + if lost == 1 { 0.1 } else { 0.0 } + if lost == losses { 0.1 } else { 0.0 };
                let detail = match (how.as_str(), why) {
                    ("ammo exploded", Some(w)) => w,
                    (_, Some(w)) => format!("{} after {}", cap(how), first_half(&w)),
                    (_, None) => cap(how),
                };
                add(w, format!("{who} lost"), detail);
            }
            What::ComputerLost { .. } => {
                let next = r.events[e.id as usize + 1..].iter().find(|x| x.cause == Some(e.id));
                match next.map(|x| &x.what) {
                    Some(What::BackupOn { aim_from, aim_to, .. }) if (aim_from - aim_to).abs() > 1.0 => {
                        add(0.45 + 0.3 * v, "Main computer hit".into(), format!("{who} on backup: aim {aim_from:.0}% down to {aim_to:.0}%"))
                    }
                    Some(What::Drifting) => add(0.6 + 0.3 * v, format!("{who} adrift"), "Its only working computer was hit".into()),
                    _ => add(0.35 + 0.2 * v, "Main computer hit".into(), format!("{who} switched to a backup")),
                }
            }
            What::Drifting if matches!(e.cause.and_then(|k| event(r, k)).map(|k| &k.what), Some(What::PowerShort { .. })) => add(0.55 + 0.3 * v, format!("{who} adrift"), "No generator left, and the batteries were flat".into()),
            What::AmmoExploded { shots, room } => add(if part_of(d, *room).is_some_and(|p| p.vents) { 0.2 } else { 0.36 + 0.25 * v + (shots / 1500.0).min(0.15) }, "Ammo store exploded".into(), match because(r, e.cause.unwrap_or(e.id)) {
                Some(w) => format!("{who}: {shots:.0} shots went up. {w}"),
                None => format!("{who}: {shots:.0} shots went up"),
            }),
            What::AmmoCut { rooms } => add(0.42 + 0.2 * v, "Ammo cut off".into(), format!("{who}: {} behind the lost one cannot reach the lift", plural(rooms.len(), "store", "stores"))),
            What::WeaponSilent { mount, why: how } if how == "ammo" && !dry[i] => {
                dry[i] = true;
                let gun = cap(&mount_name(d, *mount));
                add(if e.cause.is_some() { 0.44 } else { 0.32 } + 0.2 * v, format!("{gun} stopped"), match why {
                    Some(w) => format!("{who}: {}", w.to_lowercase()),
                    None => format!("{who} is out of ammo"),
                });
            }
            What::PowerShort { off } if !power[i] => {
                power[i] = true;
                add(0.3 + 0.2 * v + if off == "weapons" || off == "shields" { 0.12 } else { 0.0 }, "Power ran short".into(), format!("{who}: {} off{}", group(off), why.map_or(String::new(), |w| format!(". {w}"))));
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
            What::TimeUp => add(0.4, "Time ran out".into(), "Both sides pulled back with their damage".into()),
            _ => {}
        }
    }
    // Best first, but spread out: something else close by in time makes a moment worth less.
    c.sort_by(|a, b| b.weight.partial_cmp(&a.weight).unwrap().then(a.id.cmp(&b.id)));
    let want = ((r.outcome.ticks / 180) as usize).clamp(4, 10);
    let mut out: Vec<usize> = vec![];
    for (gap, floor) in [(90, 0.28), (60, 0.2), (30, 0.0)] {
        while out.len() < want && (gap == 90 || out.len() < 4) {
            // The same sort of thing again is worth less each time.
            let mut best: Option<(f32, usize)> = None;
            for (k, p) in c.iter().enumerate() {
                let tick = r.events[p.id as usize].tick;
                if p.weight < floor || out.iter().any(|o| r.events[c[*o].id as usize].tick.abs_diff(tick) < gap) {
                    continue;
                }
                let again = out.iter().filter(|o| c[**o].title == p.title).count();
                let v = p.weight * [1.0, 0.7, 0.5, 0.35][again.min(3)];
                if v >= floor * 0.8 && best.map_or(true, |b| v > b.0) {
                    best = Some((v, k));
                }
            }
            match best {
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
            Moment { tick: e.tick, event: p.id, ship: e.ship, title: p.title.clone(), detail: p.detail.clone(), chain: explain(r, p.id), weight: p.weight }
        })
        .collect()
}

// ---- what to change -------------------------------------------------------------------------------
struct Tip {
    weight: f32,
    code: &'static str,
    ship: usize,
    text: String,
    fix: String,
}
/// One to three changes for each side, drawn from what went wrong for it.
pub(super) fn advice(r: &Record) -> Vec<Advice> {
    let mut tips: Vec<Tip> = vec![];
    for i in 0..r.ships.len() {
        ship_tips(r, i, &mut tips);
    }
    tips.sort_by(|a, b| b.weight.partial_cmp(&a.weight).unwrap().then(a.ship.cmp(&b.ship)).then(a.code.cmp(b.code)));
    let mut out = vec![];
    for side in 0..2u8 {
        let mut had: Vec<(&str, usize)> = vec![];
        for t in tips.iter().filter(|t| r.ships[t.ship].0 == side) {
            // One tip of each sort, and no more than two about one ship.
            if had.len() >= 3 || had.iter().any(|h| h.0 == t.code) || had.iter().filter(|h| h.1 == t.ship).count() >= 2 {
                continue;
            }
            if !had.is_empty() && t.weight < 0.3 {
                break;
            }
            had.push((t.code, t.ship));
            out.push(Advice { ship: setup_of(r, t.ship as u8).unwrap().id, text: t.text.clone(), fix: t.fix.clone() });
        }
    }
    out
}
fn ship_tips(r: &Record, i: usize, tips: &mut Vec<Tip>) {
    let Some(set) = setup_of(r, i as u8) else { return };
    let d = &set.design;
    let who = &set.name;
    let res = &r.outcome.ships[i];
    let lost = matches!(res.state, ShipState::Wreck | ShipState::Drifting);
    let scale = if lost { 1.0 } else { 0.6 };
    let c = catalog();
    let check = d.check();
    let mine: Vec<&Event> = r.events.iter().filter(|e| e.ship as usize == i).collect();
    let mut add = |weight: f32, code: &'static str, text: String, fix: String| tips.push(Tip { weight: weight * scale, code, ship: i, text, fix });
    let end = mine.iter().find(|e| matches!(e.what, What::ShipLost { .. })).map_or(r.outcome.ticks, |e| e.tick);
    let effects = |id: u32| r.events.iter().filter(move |x| x.cause == Some(id));

    // Computers.
    if let Some(e) = mine.iter().find(|e| matches!(e.what, What::Drifting)) {
        if matches!(e.cause.and_then(|k| event(r, k)).map(|k| &k.what), Some(What::PowerShort { .. })) {
            add(0.95, "power", format!("{who} lost its power at {} and drifted.", clock(e.tick)), "Split the power between two generators on different decks, so that one hit cannot take it all.".into());
        } else if check.stats.computers <= 1 {
            add(1.0, "backup", format!("{who}'s only computer was hit at {}, and it drifted.", clock(e.tick)), "Fit a small backup computer on another deck. It takes one square.".into());
        } else {
            add(0.8, "backup", format!("{who} lost every computer by {}.", clock(e.tick)), "Put the backup on another deck, at the other end of the ship from the main one.".into());
        }
    } else if let Some((e, room, from, to)) = mine.iter().find_map(|e| match e.what {
        What::BackupOn { room: _, aim_from, aim_to } if aim_from - aim_to > 12.0 => {
            let lost = e.cause.and_then(|k| event(r, k))?;
            let What::ComputerLost { room } = lost.what else { return None };
            Some((lost, room, aim_from, aim_to))
        }
        _ => None,
    }) {
        add(0.72, "computer", format!("{who}'s main computer was hit at {}, and its aim fell from {from:.0}% to {to:.0}%.", clock(e.tick)), format!("It sat on the {}. Put it behind other rooms nearer the middle, or fit a medium backup.", room_place(d, room)));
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
        let next = effects(e.id).find_map(|x| if let What::RoomLost { room } = x.what { Some(room_kind(d, room)) } else { None });
        let ended = effects(e.id).any(|x| matches!(x.what, What::ShipLost { .. }));
        let took = match next {
            Some(n) if broke > 1 => format!("the {n} and {} more", broke - 1),
            Some(n) => format!("the {n}"),
            None if ended => "the ship".into(),
            None => "a mount".into(),
        };
        add(0.62 + 0.05 * broke.min(5) as f32 + if ended { 0.12 } else { 0.0 }, "blast", format!("{who}'s {} exploded at {} and took {took} with it.", room_name(d, room), clock(e.tick)),
            format!("Leave empty squares around the store on the {}, split it into smaller ones, or use a vaulted store.", room_place(d, room)));
    }
    if let Some(e) = mine.iter().find(|e| matches!(e.what, What::AmmoCut { .. })) {
        add(0.75, "blast", format!("One hit at {} cut {who}'s ammo off from the lift.", clock(e.tick)), "Put a second store directly beside the lift, on another deck, so that the guns have two ways to be fed.".into());
    }
    if let Some(e) = mine.iter().find(|e| matches!(&e.what, What::WeaponSilent { why, .. } if why == "ammo") && e.cause.is_none()) {
        if e.tick + 15 * TICKS_PER_SEC < r.outcome.ticks {
            add(0.7, "dry", format!("{who} ran out of ammo at {}.", clock(e.tick)), "Add a store beside the lift, or set the far order to save ammo.".into());
        }
    }

    // Power.
    if let Some((e, off)) = mine.iter().find_map(|e| if let What::PowerShort { off } = &e.what { Some((e, off)) } else { None }) {
        match e.cause {
            Some(_) => add(0.6, "power", format!("Losing a generator at {} left {who} without {}.", clock(e.tick), group(off)), "Use two smaller generators on different decks, or carry a battery to bridge the gap.".into()),
            None => add(0.66, "power", format!("{who} could not feed everything, and its {} went off at {}.", group(off), clock(e.tick)), format!("It uses {:.0} power and makes {:.0}. Add a generator, or move {} up the shutdown list.", check.stats.power_used, check.stats.power_made, group(off))),
        }
    }

    // Where it was being hit, and by what.
    let mut hurt = [0.0f32; 4];
    let (mut racks, mut raised, mut stings, mut taken) = (0.0f32, 0u32, 0.0f32, 0.0f32);
    for s in r.shots.iter().filter(|s| s.to as usize == i && matches!(s.outcome, Outcome::Hull | Outcome::Shield | Outcome::Armour)) {
        let f = &r.frames[((s.t1 * 10.0) as usize).min(r.frames.len() - 1)].ships[i];
        let back = crate::math::Attitude { yaw: f.yaw, pitch: f.pitch }.to_local(s.p0 - f.pos);
        let w = match s.kind {
            ShotKind::Bomb => c.bomb.damage,
            ShotKind::Fighter => c.fighter.damage / 2.0,
            ShotKind::BaseGun => c.battle.turret_damage / 5.0,
            _ => setup_of(r, s.from)
                .and_then(|a| a.design.outside.get(s.mount as usize))
                .and_then(|o| c.outside(&o.part))
                .map_or(0.0, |p| p.damage / p.rounds.max(1) as f32),
        };
        hurt[hurt::arc_of(back)] += w;
        taken += w;
        match s.kind {
            ShotKind::Missile | ShotKind::Torpedo => {
                racks += w;
                raised += 1;
            }
            ShotKind::Fighter => stings += w,
            _ => {}
        }
    }
    let pd = d.outside.iter().filter(|o| c.outside(&o.part).is_some_and(|p| p.kind == OutsideKind::Pd)).count();
    if taken > 0.0 && racks > taken * 0.4 && raised >= 6 {
        add(if pd == 0 { 0.74 } else { 0.5 }, "missiles", format!("Missiles did {:.0}% of the harm to {who}.", 100.0 * racks / taken), if pd == 0 { "It has no point defence. One on the top and one on the bottom would stop many of them.".into() } else { "Add another point defence on the opposite face, or fly beside a ship that has some.".into() });
    }
    if taken > 0.0 && stings > taken * 0.35 {
        add(if pd == 0 { 0.7 } else { 0.48 }, "fighters", format!("Fighters did {:.0}% of the harm to {who}.", 100.0 * stings / taken), if pd == 0 { "Fit point defence, or give one ship with light guns the order to shoot at fighters.".into() } else { "Add a flak turret, or order a ship with light guns to shoot at fighters.".into() });
    }
    let side = (0..4).fold(0, |b, a| if hurt[a] > hurt[b] { a } else { b });
    if taken > 0.0 && res.condition.hull < 0.75 {
        let part = 100.0 * hurt[side] / taken;
        let down = mine.iter().find(|e| matches!(e.what, What::ShieldArcDown { arc } if arc as usize == side));
        let (name, face) = [("front", "either side near the bow"), ("rear", "either side near the stern"), ("left", "the port side"), ("right", "the starboard side")][side];
        let text = match down {
            Some(e) => format!("{part:.0}% of the hits on {who} came from the {name}, where the shield failed at {}.", clock(e.tick)),
            None => format!("{part:.0}% of the hits on {who} came from the {name}."),
        };
        let fix = if check.stats.shield <= 0.0 {
            format!("It has no shields. Fit a core inside and an emitter on each side, or a plate on {face}.")
        } else if side >= 2 && check.stats.shield_cover[side] < 0.8 {
            format!("A wider emitter on {face} would hold more, or put a plate there.")
        } else if check.stats.manoeuvre < 45.0 {
            "A larger computer turns the fresher side to the enemy. A plate there also buys time.".into()
        } else {
            format!("Put a plate on {face}, and keep the computer and ammo on the other side.")
        };
        add(0.42 + 0.25 * (part / 100.0), "side", text, fix);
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
        let (Some(p), Some(mt)) = (c.outside(&o.part), d.hull().and_then(|h| h.mount(&o.mount))) else { continue };
        let gun = matches!(p.kind, OutsideKind::Gun | OutsideKind::Beam);
        if !gun || mine.iter().any(|e| matches!(e.what, What::MountLost { mount } if mount as usize == m) || matches!(e.what, What::WeaponSilent { mount, .. } if mount as usize == m)) {
            continue;
        }
        let each = (p.barrels.max(1) * p.rounds.max(1)) as f32;
        let could = (end as f32 / 20.0 - 14.0).max(1.0) / p.reload;
        let did = fired[m] as f32 / each;
        if could > 6.0 && did < could * 0.3 {
            let fix = match mt.face {
                Face::Top => "Top guns cannot point far down. Order it to get below, or to hold range where height matters less.",
                Face::Bottom => "Bottom guns cannot point far up. Order it to get above, or to hold range where height matters less.",
                _ => "Move it to a mount that faces the enemy more often.",
            };
            let fix = if p.range < 150.0 { "Its range is short. Order the ship to close in, or fit something with more reach.".to_string() } else { fix.to_string() };
            add(0.45, "arc", format!("{who}'s {} {}.", mount_name(d, m as u16), match did.round() as usize { 0 => "never fired".into(), n => format!("fired only {} in the whole fight", plural(n, "time", "times")) }), fix);
        }
    }
    if gone >= 60 && (met as f32) < gone as f32 * 0.22 {
        let far = range / gone as f32;
        add(0.55, "aim", format!("Only {} in 100 of {who}'s shells hit anything, at an average range of {far:.0}.", 100 * met / gone), if check.stats.aim < 55.0 { "A medium computer leads its targets. A sensor mast helps too.".into() } else { "Hold range closer in, or save ammo until the enemy is near.".into() });
    }
    if out >= 12 && stopped * 100 > out * 45 {
        add(0.5, "stopped", format!("Their point defence stopped {stopped} of {who}'s {out} missiles."), "Use bigger racks so that more arrive together, or knock out the point defence with guns first.".into());
    }
    let knocks = mine.iter().filter(|e| matches!(e.what, What::Collided { .. })).count();
    if knocks >= 2 {
        add(0.4, "bump", format!("{who} ran into things {knocks} times."), "A medium computer sees a collision coming sooner.".into());
    }
    if mine.iter().any(|e| matches!(&e.what, What::ShipLost { how } if how == "burned out")) {
        add(0.68, "fire", format!("{who} burned out."), if check.stats.repair <= 0.0 { "It has no repair bay. Drones put fires out first of all.".into() } else { "Foamed fuel tanks do not burn, and a second repair bay puts fires out faster.".into() });
    }
    let start = set.condition.as_ref().map_or(1.0, |c| c.hull);
    if start < 0.8 {
        add(if lost { 0.5 } else { 0.15 }, "worn", format!("{who} went in with its hull at {:.0}%.", 100.0 * sim::safe(start)), "Dock it for repairs before the next fight.".into());
    }
    if res.condition.hull >= 0.75 {
        let (spare, mounts) = (check.stats.squares_total - check.stats.squares_used, check.stats.mounts_total - check.stats.mounts_used);
        if mounts > 0 {
            add(0.12, "spare", format!("{who} came through well with {} empty.", plural(mounts as usize, "mount", "mounts")), "There is room for another weapon or a plate.".into());
        } else if spare > 12 {
            add(0.1, "spare", format!("{who} came through well with {spare} squares empty."), "There is room for a larger computer, or a second repair bay.".into());
        } else {
            add(0.08, "spare", format!("{who} came through with {:.0}% of its hull.", res.condition.hull * 100.0), "It could lead the line: order the others to fight the same target as the leader.".into());
        }
    }
}
