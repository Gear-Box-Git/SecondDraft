//! One change to a drawing, picked to answer something that went wrong with it. The words and the change are made together,
//! so what a report tells the player to do can be done, and does fit.
use super::counter::{bigger_computer, bigger_parts, fill_mounts, spare_computer, Shop};
use super::fit::Fitter;
use crate::battle::{mount_name, room_name, room_place};
use crate::catalog::*;
use crate::design::*;
use crate::rng::Rng;

#[derive(Clone, Debug, PartialEq)]
pub struct Mend {
    pub design: Design,
    /// What to do, as one or two plain sentences. True of `design`.
    pub what: String,
}

/// What went wrong, in one word, and for some of them where: a room or mount index, or a side (0 bow, 1 stern, 2 port, 3 starboard)
/// after a colon. `None` when nothing sensible fits this ship.
///
/// `backup` no working spare computer; `computer:room` the main one was lost early; `brain` it was too simple; `blast:room` a store took
/// others with it; `cut` ammo could not reach the lift; `dry` ran out of shots; `power` ran short; `missiles`, `fighters` nothing to stop
/// them; `side:n` most hits came from there; `guns` hit too softly; `spread` shot at everyone; `arc:mount` a gun that hardly fired; `aim` missed too much; `fire` burned; `late` ran out of time.
pub fn mend(d: &Design, code: &str, unlocked: &[String]) -> Option<Mend> {
    let hull = d.hull()?;
    if d.inside.iter().any(|p| p.deck >= hull.decks.len() || !(0..hull.length).contains(&p.x) || !(0..hull.width).contains(&p.z)) {
        return None;
    }
    let (word, at) = code.split_once(':').map_or((code, None), |(a, b)| (a, b.parse::<usize>().ok()));
    let mut s = Shop { d: d.clone(), hull, unlocked, rng: Rng::new(5) };
    let what = match word {
        "backup" => backup(&mut s),
        "computer" => deeper(&mut s, at?),
        "brain" => brain(&mut s),
        "blast" => blast(&mut s, at?),
        "cut" => second_store(&mut s),
        "dry" => more_ammo(&mut s),
        "power" => more_power(&mut s),
        "missiles" | "fighters" => turret(&mut s),
        "side" => cover(&mut s, at?),
        "guns" | "late" => harder(&mut s),
        "spread" => together(&mut s),
        "arc" => reach(&mut s, at?),
        "aim" => brain(&mut s).or_else(|| closer(&mut s)),
        "fire" => drones(&mut s),
        // The single changes the rest choose from, by name, so that each can be tried on its own (`sdsim advice --ideas`).
        "core" => core(&mut s),
        "plate" => plate(&mut s),
        "emitter" => emitter(&mut s),
        "racks" => racks(&mut s),
        "close" => closer(&mut s),
        _ => None,
    }?;
    let (was, now) = (d.check(), s.d.check());
    // A cure that brings a new worry is no cure.
    let clean = now.problems.iter().all(|p| was.problems.iter().any(|q| q.code == p.code));
    (now.buildable() && clean && s.d != *d).then(|| Mend { design: s.d, what })
}

fn place_of(d: &Design, i: usize) -> String {
    room_place(d, i as u16)
}
fn name_of(d: &Design, i: usize) -> String {
    room_name(d, i as u16)
}
/// Runs `work` as it is; if that fails, again with the least missed room taken out, up to `most` rooms.
/// Returns what `work` said and a sentence about what had to go.
fn with_room(s: &mut Shop, most: usize, work: impl Fn(&mut Fitter) -> Option<String>) -> Option<(String, String)> {
    let start = s.d.clone();
    let mut gone: Vec<String> = vec![];
    loop {
        let mut f = s.fitter();
        if let Some(what) = work(&mut f) {
            if f.balance_power() {
                s.d = f.d;
                let note = match gone.as_slice() {
                    [] => String::new(),
                    [a] => format!(" Take out the {a} to make room."),
                    v => format!(" Take out the {} and the {} to make room.", v[..v.len() - 1].join(", the "), v[v.len() - 1]),
                };
                return Some((what, note));
            }
        }
        let next = if gone.len() < most { s.spare_room() } else { None };
        let Some(i) = next else {
            s.d = start;
            return None;
        };
        gone.push(name_of(&s.d, i));
        s.remove(i);
    }
}
fn backup(s: &mut Shop) -> Option<String> {
    let c = catalog();
    let main = s.d.best_computer(|_| true)?;
    let spares: Vec<usize> = (0..s.d.inside.len()).filter(|i| *i != main && c.inside(&s.d.inside[*i].part).is_some_and(|p| p.kind == InsideKind::Computer)).collect();
    if let [one] = spares.as_slice() {
        // It has one, and both went. Put it as far off as the hull allows.
        let (old, part) = (place_of(&s.d, *one), s.kind(*one)?);
        s.remove(*one);
        let mut f = s.fitter();
        let at = f.find(part)?;
        f.place(at);
        s.d = f.d;
        let new = place_of(&s.d, s.d.inside.len() - 1);
        return (new != old).then(|| format!("Move the backup from the {old} to the {new}, further from the main one."));
    }
    if !spares.is_empty() {
        return None;
    }
    let before = s.d.inside.clone();
    spare_computer(s)?;
    let gone: Vec<String> = before.iter().filter(|p| !s.d.inside.contains(p)).filter_map(|p| c.inside(&p.part)).map(|p| p.name.to_lowercase()).collect();
    let note = if gone.is_empty() { String::new() } else { format!(" Take out the {} to make room.", gone.join(" and the ")) };
    Some(format!("Fit a small backup computer on the {}. It takes one square.{note}", place_of(&s.d, s.d.inside.len() - 1)))
}
/// The main computer was hit: a better spare if there is space for one, else a safer place.
fn deeper(s: &mut Shop, room: usize) -> Option<String> {
    let c = catalog();
    let part = s.kind(room).filter(|p| p.kind == InsideKind::Computer)?;
    let spare = (0..s.d.inside.len()).find(|i| *i != room && c.inside(&s.d.inside[*i].part).is_some_and(|p| p.kind == InsideKind::Computer && p.size == Size::S));
    if let (Some(k), true) = (spare, part.size > Size::S) {
        let better = c.inside("computer_m")?;
        let keep = s.d.clone();
        s.remove(k);
        if let Some((what, note)) = with_room(s, 2, |f| {
            let at = f.find(better)?;
            f.place(at);
            Some(format!("Make the backup a medium one, on the {}. It aims far better than a small one.", place_of(&f.d, f.d.inside.len() - 1)))
        }) {
            return Some(what + &note);
        }
        s.d = keep;
    }
    let old = place_of(&s.d, room);
    let was = depth(s.hull, &s.d.inside[room], part);
    s.remove(room);
    let mut f = s.fitter();
    let at = f.find(part)?;
    if depth(s.hull, &at, part) <= was {
        return None;
    }
    f.place(at);
    s.d = f.d;
    Some(format!("It sat on the {old}. Move it to the {}, with more ship around it.", place_of(&s.d, s.d.inside.len() - 1)))
}
/// Squares of ship between a part and the nearest side.
fn depth(h: &Hull, p: &Placed, part: &InsidePart) -> i32 {
    let (w, d) = p.extent(part);
    let x = p.x + w / 2;
    let port = (0..p.z).filter(|z| h.has(p.deck, x, *z)).count();
    let star = (p.z + d..h.width).filter(|z| h.has(p.deck, x, *z)).count();
    port.min(star) as i32
}
fn brain(s: &mut Shop) -> Option<String> {
    let what = bigger_computer(s)?;
    let size = if what.contains("large") { "large" } else { "medium" };
    Some(format!("Fit a {size} computer. It leads its targets, dodges better and follows more orders."))
}
/// A store went up beside something it should not have. Move it clear, or carry less.
fn blast(s: &mut Shop, room: usize) -> Option<String> {
    let c = catalog();
    let part = s.kind(room).filter(|p| p.kind == InsideKind::Ammo)?;
    let (old, name) = (place_of(&s.d, room), name_of(&s.d, room));
    let worst = |d: &Design, at: &Placed, q: &InsidePart| -> (i32, Option<&'static str>) {
        let cells = at.cells(q);
        let mut v = (0, None);
        for p in d.inside.iter() {
            let Some(o) = c.inside(&p.part) else { continue };
            let bad = match o.kind {
                InsideKind::Computer => 5,
                InsideKind::Generator | InsideKind::ShieldCore => 2,
                InsideKind::Ammo => 2,
                _ => continue,
            };
            let touch = p.cells(o).iter().any(|(x, z)| cells.iter().any(|(a, b)| (p.deck.abs_diff(at.deck) as i32) + (x - a).abs() + (z - b).abs() == 1));
            if touch {
                v.0 += bad;
                if v.1.is_none() || bad == 5 {
                    v.1 = Some(match o.kind {
                        InsideKind::Computer => "computer",
                        InsideKind::Generator => "generator",
                        InsideKind::ShieldCore => "shield core",
                        _ => "other ammo",
                    });
                }
            }
        }
        v
    };
    let mut rest = s.d.clone();
    rest.inside.remove(room);
    let was = worst(&rest, &s.d.inside[room], part);
    let stats = s.d.check().stats;
    s.remove(room);
    let base = s.d.clone();
    // Clear of what it broke, at the same size.
    let mut f = s.fitter();
    if let Some(at) = f.find(part).filter(|at| worst(&f.d, at, part).0 + 1 < was.0) {
        f.place(at);
        let new = place_of(&f.d, f.d.inside.len() - 1);
        if f.stats().ammo_fed >= stats.ammo_fed * 0.98 {
            s.d = f.d;
            return Some(format!("Move the {name} from the {old} to the {new}{}.", was.1.map_or(String::new(), |w| format!(", away from the {w}"))));
        }
    }
    // More shots than a battle can use: a smaller store makes a smaller bang.
    if stats.ammo_lasts > 100.0 && part.output > 40.0 {
        let need = (stats.ammo_fed * 85.0 / stats.ammo_lasts - (stats.ammo_fed - part.output)).max(20.0);
        let mut f = s.fitter();
        if f.add_plain(InsideKind::Ammo, need * 0.8) && f.stats().ammo_lasts > 75.0 {
            let small = name_of(&f.d, f.d.inside.len() - 1);
            // And the squares it leaves go to the shield, if there is one.
            let more = f.stats().shield > 0.0 && f.add(InsideKind::ShieldCore, 40.0);
            s.d = f.d;
            if small != name {
                return Some(format!("It carried more shots than it could use. A {small} is enough{}.", if more { ", and leaves room for another shield core" } else { ", and makes a smaller bang" }));
            }
        }
    }
    s.d = base;
    let vault = match part.size { Size::M => "ammo_vault_m", Size::L => "ammo_vault_l", _ => return None };
    let v = c.inside(vault).filter(|v| v.unlock.as_ref().is_some_and(|u| s.unlocked.contains(u)))?;
    let mut f = s.fitter();
    let at = f.find(v)?;
    f.place(at);
    s.d = f.d;
    Some("Fit a vaulted store in its place. It sends the blast outside.".into())
}
fn second_store(s: &mut Shop) -> Option<String> {
    let c = catalog();
    let fed = s.d.fed_ammo(|_| true);
    let decks: Vec<usize> = fed.iter().map(|i| s.d.inside[*i].deck).collect();
    let mut best: Option<(i32, Design)> = None;
    for id in ["ammo_m", "ammo_s"] {
        let p = c.inside(id)?;
        for deck in (0..s.hull.decks.len()).filter(|k| !decks.contains(k)) {
            for x in 0..s.hull.length {
                for z in 0..s.hull.width {
                    let at = Placed { part: id.into(), deck, x, z, rot: false };
                    if s.d.cannot_place(&at, None).is_none() {
                        let mut d = s.d.clone();
                        d.inside.push(at.clone());
                        if d.fed_ammo(|_| true).contains(&(d.inside.len() - 1)) {
                            let v = depth(s.hull, &at, p) + p.w * 4;
                            if best.as_ref().map_or(true, |b| v > b.0) {
                                best = Some((v, d));
                            }
                        }
                    }
                }
            }
        }
    }
    s.d = best?.1;
    let i = s.d.inside.len() - 1;
    Some(format!("Put a {} beside the lift on the {}. Then one hit cannot silence every gun.", name_of(&s.d, i), place_of(&s.d, i)))
}
fn more_ammo(s: &mut Shop) -> Option<String> {
    let k = s.d.check().stats;
    let want = (k.ammo_fed * 0.35).max(40.0);
    if let Some((what, note)) = with_room(s, 2, |f| {
        f.add_plain(InsideKind::Ammo, want).then(|| format!("Add a {} on the {}, where it can reach the lift.", name_of(&f.d, f.d.inside.len() - 1), place_of(&f.d, f.d.inside.len() - 1)))
    }) {
        return Some(what + &note);
    }
    let was = s.d.orders.far.fire;
    s.d.orders.far.fire = Fire::SaveAmmo;
    (was == Fire::FireAll).then(|| "There is no room for more. Tell it to save ammo while the enemy is far.".into())
}
fn more_power(s: &mut Shop) -> Option<String> {
    let k = s.d.check().stats;
    let want = (k.power_used * 0.22).max(8.0);
    let (what, note) = with_room(s, 2, |f| {
        f.add_plain(InsideKind::Generator, want).then(|| format!("Add a {} on the {}, so that there is some to spare.", name_of(&f.d, f.d.inside.len() - 1), place_of(&f.d, f.d.inside.len() - 1)))
    })?;
    Some(what + &note)
}
fn turret(s: &mut Shop) -> Option<String> {
    let c = catalog();
    let mut f = s.fitter();
    // An empty mount first.
    let mut free = f.free_mounts(false);
    free.sort_by_key(|m| (m.size < Size::M, m.size));
    for m in free {
        if let Some(p) = f.part_for(OutsideKind::Pd, m, None) {
            if f.mount(m, p) && f.balance_power() {
                let i = f.d.outside.len() - 1;
                s.d = f.d;
                return Some(format!("Put a {} on the empty {} mount.", turret_name(catalog().outside(&s.d.outside[i].part)?), if m.face == Face::Top { "top" } else { "bottom" }));
            }
        }
    }
    // Else the least of several guns, never the last but one.
    let mut guns: Vec<(i32, usize)> = vec![];
    for (i, o) in s.d.outside.iter().enumerate() {
        let (Some(m), Some(p)) = (s.hull.mount(&o.mount), c.outside(&o.part)) else { continue };
        if matches!(m.face, Face::Top | Face::Bottom) && p.kind != OutsideKind::Pd {
            let dps = p.damage * p.barrels.max(1) as f32 / p.reload.max(0.1);
            guns.push(((dps * 10.0) as i32, i));
        }
    }
    let all: i32 = guns.iter().map(|g| g.0).sum();
    guns.sort();
    let (dps, i) = *guns.first()?;
    if guns.len() < 3 || dps * 100 > all * 27 {
        return None;
    }
    let m = s.hull.mount(&s.d.outside[i].mount)?;
    let old = mount_name(&s.d, i as u16);
    let mut f = s.fitter();
    let p = f.part_for(OutsideKind::Pd, m, None)?;
    f.d.outside[i].part = p.id.clone();
    if !f.balance_power() {
        return None;
    }
    s.d = f.d;
    Some(format!("Swap its {old} for a {}.", turret_name(p)))
}
/// Most of the harm came from one side. Shield first, then plate.
fn cover(s: &mut Shop, side: usize) -> Option<String> {
    let c = catalog();
    let k = s.d.check().stats;
    let squares = s.hull.squares as f32;
    if k.shield <= 0.0 && k.shield_cover.iter().all(|c| *c <= 0.0) {
        let mut f = s.fitter();
        let mut done = false;
        let mut free = f.free_mounts(true);
        free.sort_by_key(|m| (m.size != Size::M, std::cmp::Reverse(m.size)));
        for m in free {
            if let (Some(o), Some(p)) = (f.mate(m), f.part_for(OutsideKind::Emitter, m, None)) {
                if f.mount(m, p) {
                    f.mount(o, p);
                    done = true;
                    break;
                }
            }
        }
        if !done {
            // No mount free: the boosters or plates give way, pair by pair.
            let i = f.d.outside.iter().position(|o| c.outside(&o.part).is_some_and(|p| matches!(p.kind, OutsideKind::Booster | OutsideKind::Missile)))?;
            swap_pair(&mut f, i, OutsideKind::Emitter)?;
        }
        s.d = f.d;
        let (_, note) = with_room(s, 3, |f| f.add(InsideKind::ShieldCore, squares * 0.7).then(String::new))?;
        return Some(format!("It has no shields. Fit an emitter on each side and a core inside.{note}"));
    }
    let a = [2, 3, 2, 3][side.min(3)];
    let thin = k.shield > 0.0 && k.shield_cover[a] < 0.7;
    // Drones when it has fewer than most: shields and plates hold, but holes stay holes.
    let bare = k.repair < squares * 0.012;
    (if thin { emitter(s) } else { None }).or_else(|| plate(s)).or_else(|| if bare { more_drones(s) } else { None }).or_else(|| core(s))
}
/// A second emitter where a pair of mounts is free.
fn emitter(s: &mut Shop) -> Option<String> {
    let mut f = s.fitter();
    let mut open: Vec<&Mount> = f.free_mounts(true);
    open.sort_by_key(|m| std::cmp::Reverse(m.size));
    let m = open.into_iter().find(|m| f.mate(m).is_some())?;
    let (o, p) = (f.mate(m)?, f.part_for(OutsideKind::Emitter, m, None)?);
    if !(f.mount(m, p) && f.balance_power()) {
        return None;
    }
    f.mount(o, p);
    f.balance_power();
    s.d = f.d;
    Some(format!("Fit a second {} on each side. The shield holds longer.", p.name.to_lowercase()))
}
/// Another core: strength for every side.
fn core(s: &mut Shop) -> Option<String> {
    let k = s.d.check().stats;
    if k.shield <= 0.0 {
        return None;
    }
    let (what, note) = with_room(s, 2, |f| {
        f.add(InsideKind::ShieldCore, (k.shield * 0.35).max(9.0)).then(|| {
            let i = f.d.inside.iter().rposition(|p| catalog().inside(&p.part).is_some_and(|p| p.kind == InsideKind::ShieldCore)).unwrap_or(0);
            format!("Add a {} on the {}. Shield strength goes from {:.0} to {:.0}, on every side.", name_of(&f.d, i), place_of(&f.d, i), k.shield, f.stats().shield)
        })
    })?;
    Some(what + &note)
}
fn more_drones(s: &mut Shop) -> Option<String> {
    let (what, note) = with_room(s, 1, |f| {
        f.add(InsideKind::Repair, (f.hull.squares as f32 * 0.02).max(1.0)).then(|| {
            let i = f.d.inside.iter().rposition(|p| catalog().inside(&p.part).is_some_and(|p| p.kind == InsideKind::Repair)).unwrap_or(0);
            format!("Add a {} on the {}. More drones put out fires, then patch rooms and guns while it fights.", name_of(&f.d, i), place_of(&f.d, i))
        })
    })?;
    Some(what + &note)
}
fn turret_name(p: &OutsidePart) -> String {
    let n = p.name.to_lowercase();
    if n.contains("turret") { n } else { format!("{n} turret") }
}
/// Plates, on a free pair of mounts or where the boosters were.
fn plate(s: &mut Shop) -> Option<String> {
    let c = catalog();
    let mut f = s.fitter();
    let mut open: Vec<&Mount> = f.free_mounts(true);
    open.sort_by_key(|m| std::cmp::Reverse(m.size));
    for m in open {
        if let (Some(o), Some(p)) = (f.mate(m), f.part_for(OutsideKind::Armour, m, None)) {
            if f.mount(m, p) {
                f.mount(o, p);
                s.d = f.d;
                return Some(format!("Bolt {} on the empty mounts at its sides. They take the hits first.", plates(p)));
            }
        }
    }
    let i = f.d.outside.iter().position(|o| c.outside(&o.part).is_some_and(|p| p.kind == OutsideKind::Booster))?;
    swap_pair(&mut f, i, OutsideKind::Armour)?;
    let p = c.outside(&f.d.outside[i].part)?;
    let what = format!("Swap a pair of boosters for {}. It will be slower, and last longer.", plates(p));
    s.d = f.d;
    Some(what)
}
fn plates(p: &OutsidePart) -> String {
    let n = p.name.to_lowercase();
    if n.ends_with('s') { n } else { format!("{n}s") }
}
/// Missile racks where the boosters were, and shots to feed them.
fn racks(s: &mut Shop) -> Option<String> {
    let i = s.d.outside.iter().position(|o| catalog().outside(&o.part).is_some_and(|p| p.kind == OutsideKind::Booster))?;
    let mut f = s.fitter();
    swap_pair(&mut f, i, OutsideKind::Missile)?;
    s.d = f.d;
    let (_, note) = with_room(s, 1, |f| {
        let k = f.stats();
        (k.ammo_lasts >= 70.0 || f.add_plain(InsideKind::Ammo, k.ammo_fed * (75.0 / k.ammo_lasts.max(5.0) - 1.0).max(0.1))).then(String::new)
    })?;
    Some(format!("Swap a pair of boosters for missile racks.{note}"))
}
/// Puts another kind of part on a mount and on its twin across the keel.
fn swap_pair(f: &mut Fitter, i: usize, to: OutsideKind) -> Option<()> {
    let m = f.hull.mount(&f.d.outside[i].mount)?;
    let p = f.part_for(to, m, None)?;
    f.d.outside[i].part = p.id.clone();
    if let Some(o) = f.mate(m) {
        match f.d.outside.iter().position(|x| x.mount == o.id) {
            Some(k) => f.d.outside[k].part = p.id.clone(),
            None => {
                f.mount(o, p);
            }
        }
    }
    f.balance_power().then_some(())
}
/// More weight of fire: empty mounts, then parts that are small for where they sit, then racks for boosters.
fn harder(s: &mut Shop) -> Option<String> {
    let before = s.d.outside.clone();
    if fill_mounts(s).is_some() {
        let new: Vec<&Mounted> = s.d.outside.iter().filter(|o| !before.contains(o)).collect();
        let what = new[0].part_name();
        return Some(if new.len() == 1 { format!("It has an empty mount. Put a {what} there.") } else { format!("It has {} empty mounts. Start with a {what}.", new.len()) });
    }
    if bigger_parts(s).is_some() {
        let i = s.d.outside.iter().zip(&before).position(|(a, b)| a != b)?;
        return Some(format!("Its {} is small for the mount it sits on. A {} fits there.", mount_name(&s.d, i as u16), s.d.outside[i].part_name()));
    }
    racks(s)
}
fn together(s: &mut Shop) -> Option<String> {
    let o = &mut s.d.orders;
    for b in [&mut o.far, &mut o.middle, &mut o.near] {
        b.target = Target::Weakest;
    }
    Some("Order it to shoot at the weakest, so that they go down one at a time.".into())
}
/// A gun that hardly spoke: the wrong height, or too far off.
fn reach(s: &mut Shop, m: usize) -> Option<String> {
    let o = s.d.outside.get(m)?;
    let (p, face) = (catalog().outside(&o.part)?, s.hull.mount(&o.mount)?.face);
    if p.range < 150.0 {
        return closer(s).map(|_| "Its range is short. Order the ship to close in.".into());
    }
    let (to, what) = match face {
        Face::Top => (Move::GetBelow, "Top guns cannot point far down. Order it to get below."),
        Face::Bottom => (Move::GetAbove, "Bottom guns cannot point far up. Order it to get above."),
        _ => return None,
    };
    let o = &mut s.d.orders;
    for b in [&mut o.far, &mut o.middle, &mut o.near] {
        b.movement = to;
    }
    Some(what.into())
}
fn closer(s: &mut Shop) -> Option<String> {
    let o = &mut s.d.orders;
    for b in [&mut o.far, &mut o.middle, &mut o.near] {
        b.movement = Move::CloseIn;
    }
    Some("Order it to close in. Shots spread with distance.".into())
}
fn drones(s: &mut Shop) -> Option<String> {
    let k = s.d.check().stats;
    let want = (s.hull.squares as f32 * 0.02).max(1.0);
    let (_, note) = with_room(s, 1, |f| f.add(InsideKind::Repair, want).then(String::new))?;
    let i = s.d.inside.iter().rposition(|p| catalog().inside(&p.part).is_some_and(|p| p.kind == InsideKind::Repair))?;
    Some(format!("{} on the {}. Drones put fires out before anything else.{note}", if k.repair > 0.0 { "Add another repair bay" } else { "It has no repair bay. Fit one" }, place_of(&s.d, i)))
}
impl Mounted {
    fn part_name(&self) -> String {
        catalog().outside(&self.part).map_or("part".into(), |p| p.name.to_lowercase())
    }
}
