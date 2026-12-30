//! One test for each rule, then whole battles checked against things that must always hold.
use super::sim::*;
use super::*;
use crate::catalog::*;
use crate::design::*;
use crate::math::*;

fn ship(id: u32, d: Design) -> ShipSetup {
    ShipSetup { id, name: format!("Ship {id}"), design: d, condition: None, traits: vec![] }
}
fn one(a: Design, b: Design) -> Setup {
    let mut s = samples::setup(1, Env::Clear, &[], &[]);
    s.sides[0].ships = vec![ship(1, a)];
    s.sides[1].ships = vec![ship(2, b)];
    s
}
fn lark() -> Design {
    samples::get("lark").unwrap()
}
fn put(part: &str, deck: usize, x: i32, z: i32) -> Placed {
    Placed { part: part.into(), deck, x, z, rot: false }
}
/// A bare destroyer: computer, engine, fuel, generator, and whatever else is asked for.
fn bare(more: &[Placed], outside: &[(&str, &str)]) -> Design {
    let mut d = Design::new("Bare", "destroyer_lark");
    d.inside = vec![put("computer_m", 1, 9, 2), put("engine_m", 1, 1, 0), put("fuel_s", 1, 1, 4), put("generator_l", 0, 1, 1), put("engine_m", 2, 1, 0)];
    d.inside.extend(more.iter().cloned());
    d.outside = outside.iter().map(|m| Mounted { mount: m.0.into(), part: m.1.into() }).collect();
    assert!(d.check().buildable(), "{:?}", d.check().problems);
    d
}
fn hit(damage: f32, pierce: f32, burst: f32) -> Hit {
    Hit { by: 0, kind: ShotKind::Gun, damage, weight: damage, pierce, burst, from_dist: 50.0 }
}
/// Fires a shot straight at a ship-local point from a ship-local direction.
fn poke(w: &mut World, i: usize, at: V3, from: V3, h: &Hit) -> Option<Outcome> {
    let s = &w.ships[i];
    let p = s.world(at + from.norm() * 25.0);
    let d = (s.world(at) - p).norm();
    w.strike(i, p, d, 60.0, h).map(|x| x.0)
}
fn count(w: &World, f: impl Fn(&What) -> bool) -> usize {
    w.events.iter().filter(|e| f(&e.what)).count()
}
const PORT: V3 = v3(0.0, 0.0, -1.0);

// ---- arcs, turrets and lead --------------------------------------------------------------------
#[test]
fn top_guns_cannot_point_far_down_and_racks_only_serve_their_own_side() {
    let down = |deg: f32| v3(cos(deg * PI / 180.0), -sin(deg * PI / 180.0), 0.0);
    assert!(World::bears(Face::Top, down(14.0)) && !World::bears(Face::Top, down(17.0)) && World::bears(Face::Top, down(-80.0)));
    assert!(World::bears(Face::Bottom, down(-14.0)) && !World::bears(Face::Bottom, down(-17.0)) && World::bears(Face::Bottom, down(80.0)));
    assert!(World::bears(Face::Port, PORT) && !World::bears(Face::Port, -PORT) && World::bears(Face::Starboard, -PORT));
}
#[test]
fn height_silences_the_wrong_guns() {
    let s = one(bare(&[put("ammo_m", 1, 6, 2)], &[("top1", "gun_m")]), lark());
    let mut w = run::begin(&s);
    for (y, fires) in [(0.0, true), (-60.0, false), (60.0, true)] {
        w.ships[1].pos = w.ships[0].pos + v3(80.0, y, 0.0);
        w.ships[1].seen = true;
        w.ships[0].target = Aim::Ship(1);
        w.ships[0].wait = 0.0;
        let before = w.shots.len();
        for k in 0..200 {
            w.tick = k;
            w.t = k as f32 * DT;
            w.guns(0);
        }
        assert_eq!(w.shots.len() > before, fires, "target {y} above");
        w.ships[0].mounts[0].left = 0;
    }
}
#[test]
fn big_turrets_turn_slower() {
    let laid = |mount: &str, part: &str| {
        let s = one(bare(&[put("ammo_m", 1, 6, 2)], &[(mount, part)]), lark());
        let mut w = run::begin(&s);
        w.ships[1].pos = w.ships[0].pos - v3(90.0, 0.0, 0.0);
        w.ships[1].vel = V3::ZERO;
        w.ships[1].seen = true;
        w.ships[0].target = Aim::Ship(1);
        w.ships[0].mounts[0].cool = 0.0;
        (0..400).find(|k| {
            w.tick = *k;
            w.guns(0);
            !w.shots.is_empty()
        }).unwrap()
    };
    let (s, m, l) = (laid("top1", "gun_s"), laid("top1", "gun_m"), laid("top1", "gun_l"));
    assert!(s < m && m < l && l > 90, "{s} {m} {l}");
}
#[test]
fn small_computers_shoot_behind_a_crossing_target() {
    let miss = |comp: &str| {
        let mut d = bare(&[put("ammo_m", 1, 6, 2)], &[("top1", "gun_m")]);
        d.inside[0] = put(comp, 1, 9, 2);
        if comp == "computer_l" {
            d.inside[0] = put(comp, 0, 5, 3);
            d.inside[0].z = 1;
            d.inside[0].x = 4;
        }
        let s = one(d, lark());
        let mut w = run::begin(&s);
        w.ships[1].pos = w.ships[0].pos + v3(120.0, 0.0, 0.0);
        w.ships[1].vel = v3(0.0, 0.0, 18.0);
        w.ships[1].seen = true;
        w.ships[0].target = Aim::Ship(1);
        for k in 0..1200 {
            w.tick = k;
            w.t = k as f32 * DT;
            w.guns(0);
        }
        // Where the shots cross the target's line, against where it will be by then.
        let mut z = 0.0;
        for b in &w.bullets {
            let k = (w.ships[1].pos.x - b.p0.x) / b.dir.x;
            z += b.p0.z + b.dir.z * k - (w.ships[1].pos.z + 18.0 * k / b.speed);
        }
        z / w.bullets.len() as f32
    };
    let (s, m, l) = (miss("computer_s"), miss("computer_m"), miss("computer_l"));
    assert!(s < m - 0.8 && m < l - 0.5 && s < -3.0 && l.abs() < 1.2, "{s} {m} {l}");
}

// ---- shields, armour, the walk through the squares --------------------------------------------
#[test]
fn shield_then_armour_then_rooms() {
    let d = bare(&[put("shield_core_m", 1, 5, 4), put("generator_m", 1, 5, 0)], &[("port3", "emitter_m"), ("port2", "armour_m")]);
    let s = one(lark(), d);
    let mut w = run::begin(&s);
    assert!(w.ships[1].shield[2] > 20.0 && w.ships[1].shield[3] == 0.0);
    let at = v3(-1.0, 0.5, -2.0);
    let room = |w: &World| w.ships[1].rooms.iter().map(|r| r.hp).sum::<f32>();
    let whole = room(&w);
    assert_eq!(poke(&mut w, 1, at, PORT, &hit(12.0, 1.0, 0.0)), Some(Outcome::Shield));
    assert_eq!((room(&w), w.ships[1].hp), (whole, w.ships[1].hp_max));
    while w.ships[1].shield[2] > 0.0 {
        poke(&mut w, 1, at, PORT, &hit(12.0, 1.0, 0.0));
    }
    let down = w.events.iter().find(|e| matches!(e.what, What::ShieldArcDown { arc: 2 })).unwrap().id;
    let plate = w.ships[1].mounts[1].hp;
    poke(&mut w, 1, at, PORT, &hit(12.0, 1.0, 0.0));
    assert!(w.ships[1].mounts[1].hp < plate, "the plate takes its share");
    for _ in 0..60 {
        poke(&mut w, 1, at, PORT, &hit(12.0, 1.0, 0.0));
    }
    assert!(room(&w) < whole);
    // The hole is there because the shield was not.
    let hole = w.events.iter().find(|e| matches!(e.what, What::Breach { .. })).unwrap();
    assert!(tellable(&w, hole.id).contains(&down));
    // The other side never had an emitter.
    assert_eq!(poke(&mut w, 1, v3(-1.0, 0.5, 2.0), -PORT, &hit(12.0, 1.0, 0.0)), Some(Outcome::Hull));
}
fn tellable(w: &World, mut id: u32) -> Vec<u32> {
    let mut v = vec![id];
    while let Some(c) = w.events[id as usize].cause {
        v.push(c);
        id = c;
    }
    v
}
#[test]
fn piercing_shots_reach_the_far_side_and_bursts_spread() {
    let wall: Vec<Placed> = (0..6).map(|z| put("battery_s", 1, 5, z)).collect();
    let lost = |h: Hit| {
        let s = one(lark(), bare(&wall, &[]));
        let mut w = run::begin(&s);
        poke(&mut w, 1, v3(-1.0, 0.5, -2.0), PORT, &h);
        w.ships[1].rooms[5..].iter().map(|r| r.hp < r.max).collect::<Vec<_>>()
    };
    let slug = lost(hit(30.0, 1.0, 0.0));
    let rail = lost(hit(30.0, 3.0, 0.0));
    assert_eq!(slug, [true, true, false, false, false, false], "a shell stops in the outer rooms");
    assert!(rail.iter().filter(|x| **x).count() >= 5, "{rail:?}");
    // The same punch as a burst reaches along the hull instead.
    let row: Vec<Placed> = (4..8).map(|x| put("battery_s", 1, x, 0)).collect();
    let s = one(lark(), bare(&row, &[]));
    let mut w = run::begin(&s);
    poke(&mut w, 1, v3(-0.5, 0.5, -2.0), PORT, &hit(30.0, 1.0, 1.0));
    assert!(w.ships[1].rooms[5..].iter().filter(|r| r.hp < r.max).count() >= 3);
}
#[test]
fn only_the_struck_deck_suffers_from_a_flat_shot() {
    let s = one(lark(), bare(&[put("battery_s", 0, 5, 0), put("battery_s", 1, 5, 0), put("battery_s", 2, 5, 0)], &[]));
    let mut w = run::begin(&s);
    poke(&mut w, 1, v3(-1.0, 0.5, -2.0), PORT, &hit(10.0, 1.0, 0.0));
    let hurt: Vec<bool> = w.ships[1].rooms[5..].iter().map(|r| r.hp < r.max).collect();
    assert_eq!(hurt, [false, true, false]);
    assert!(w.ships[1].hp < w.ships[1].hp_max);
}
#[test]
fn empty_squares_cost_hull_and_let_more_through() {
    let s = one(lark(), bare(&[], &[]));
    let mut w = run::begin(&s);
    poke(&mut w, 1, v3(-1.0, 2.5, -2.0), PORT, &hit(20.0, 1.0, 0.0));
    let empty = w.ships[1].hp_max - w.ships[1].hp;
    let s = one(lark(), bare(&[put("battery_m", 2, 4, 0), put("battery_m", 2, 4, 3)], &[]));
    let mut w = run::begin(&s);
    poke(&mut w, 1, v3(-1.0, 2.5, -2.0), PORT, &hit(20.0, 1.0, 0.0));
    let full = w.ships[1].hp_max - w.ships[1].hp;
    assert!(empty > full * 1.2, "{empty} {full}");
}
#[test]
fn losing_the_emitter_drops_its_side() {
    let d = bare(&[put("shield_core_m", 1, 5, 4)], &[("port3", "emitter_m")]);
    let s = one(lark(), d);
    let mut w = run::begin(&s);
    w.hurt_mount(1, 0, 999.0, None, 0);
    assert!(w.ships[1].shield.iter().all(|x| *x == 0.0));
    let lost = w.events.iter().find(|e| matches!(e.what, What::MountLost { .. })).unwrap().id;
    assert!(w.events.iter().any(|e| matches!(e.what, What::ShieldArcDown { arc: 2 }) && e.cause == Some(lost)));
}
#[test]
fn failed_shields_come_back_weaker() {
    let s = one(lark(), lark());
    let mut w = run::begin(&s);
    let mut top = vec![];
    for _ in 0..2 {
        while w.ships[1].shield[0] > 0.0 {
            poke(&mut w, 1, v3(6.0, 0.0, 0.0), v3(1.0, 0.0, 0.0), &hit(9.0, 1.0, 0.0));
        }
        let (mut best, mut back) = (0.0f32, 0);
        for k in 0..1200 {
            w.t += DT;
            w.tick += 1;
            w.upkeep(1);
            if back == 0 && w.ships[1].shield[0] > 0.0 {
                back = k;
            }
            best = best.max(w.ships[1].shield[0]);
        }
        assert!(back as f32 * DT >= w.n.shield_wait - 0.2);
        top.push(best);
    }
    assert!(top[1] < top[0] * 0.95 && top[0] < w.ships[1].shield_max[0], "{top:?}");
}

// ---- ammo, fire, repair --------------------------------------------------------------------------
#[test]
fn ammo_explodes_into_its_neighbours_by_shots_left() {
    let harm = |part: &str, left: f32| {
        let mut d = bare(&[put(part, 1, 6, 2), put("battery_m", 1, 6, 0), put("battery_m", 1, 4, 2)], &[]);
        d.name = part.into();
        let mut s = one(lark(), d);
        s.sides[1].ships[0].condition = Some(Condition { ammo: left, ..Condition::fresh(&s.sides[1].ships[0].design) });
        let mut w = run::begin(&s);
        w.hurt_room(1, 5, 999.0, None, 0, false);
        assert_eq!(count(&w, |e| matches!(e, What::AmmoExploded { .. })), (left > 0.05) as usize);
        w.ships[1].rooms[6..8].iter().map(|r| r.max - r.hp).sum::<f32>()
    };
    let (full, some, none, vault) = (harm("ammo_m", 1.0), harm("ammo_m", 0.3), harm("ammo_m", 0.0), harm("ammo_vault_m", 1.0));
    assert!(full > some && some > 5.0 && none == 0.0 && vault == 0.0, "{full} {some} {none} {vault}");
}
#[test]
fn losing_the_linking_store_silences_the_guns_and_says_why() {
    // The lift is at 8,2. One store touches it; the other only touches that store.
    let d = bare(&[put("ammo_vault_m", 0, 6, 2), put("ammo_m", 0, 4, 2)], &[("top1", "gun_m")]);
    let s = one(d, lark());
    let mut w = run::begin(&s);
    assert_eq!(w.ships[0].fed, vec![5, 6]);
    w.hurt_room(0, 5, 999.0, None, 1, false);
    w.quiet_weapons(0);
    assert!(w.ships[0].ammo == 0.0 && w.ships[0].rooms[6].load > 0.0);
    let gun = w.events.iter().find(|e| matches!(&e.what, What::WeaponSilent { why, .. } if why == "ammo")).unwrap();
    let chain: Vec<&What> = tellable(&w, gun.id).iter().map(|i| &w.events[*i as usize].what).collect();
    assert!(chain.iter().any(|x| matches!(x, What::AmmoCut { rooms } if rooms == &vec![6])) && chain.iter().any(|x| matches!(x, What::RoomLost { room: 5 })));
}
#[test]
fn fires_spread_and_drones_put_them_out() {
    let rooms = |repair: bool| {
        let mut v = vec![put("fuel_m", 2, 4, 0), put("battery_m", 2, 3, 4), put("battery_m", 2, 4, 2)];
        if repair {
            v.push(put("repair_m", 1, 4, 0));
        }
        let s = one(lark(), bare(&v, &[]));
        let mut w = run::begin(&s);
        w.ignite(1, 5, None);
        for _ in 0..700 {
            w.t += DT;
            w.tick += 1;
            w.upkeep(1);
        }
        (count(&w, |e| matches!(e, What::FireStarted { .. })), w.ships[1].rooms.iter().map(|r| r.max - r.hp).sum::<f32>(), count(&w, |e| matches!(e, What::FireOut { .. })))
    };
    let (alone, helped) = (rooms(false), rooms(true));
    assert!(alone.0 >= 2 && alone.1 > helped.1 && helped.2 >= 1, "{alone:?} {helped:?}");
}
#[test]
fn foamed_fuel_does_not_burn() {
    let s = one(lark(), bare(&[put("fuel_foam_m", 2, 4, 0)], &[]));
    let mut w = run::begin(&s);
    w.ignite(1, 5, None);
    assert_eq!(w.ships[1].rooms[5].fire, 0.0);
}
#[test]
fn drones_mend_damage_but_never_raise_the_dead() {
    let s = one(lark(), bare(&[put("repair_m", 1, 4, 0), put("battery_m", 2, 4, 0), put("battery_m", 2, 3, 4)], &[]));
    let mut w = run::begin(&s);
    w.hurt_room(1, 6, 30.0, None, 0, false);
    w.hurt_room(1, 7, 999.0, None, 0, false);
    for _ in 0..600 {
        w.t += DT;
        w.tick += 1;
        w.upkeep(1);
    }
    assert!(w.ships[1].rooms[6].hp == w.ships[1].rooms[6].max && w.ships[1].rooms[7].hp == 0.0);
    assert_eq!(count(&w, |e| matches!(e, What::RoomRepaired { room: 6 })), 1);
}

// ---- power and computers -----------------------------------------------------------------------
#[test]
fn power_runs_off_batteries_then_shuts_groups_from_the_bottom_of_the_list() {
    let mut d = bare(&[put("battery_m", 2, 4, 0), put("shield_core_m", 1, 5, 4)], &[("top1", "beam_l"), ("top2", "sensor_m"), ("port3", "emitter_m")]);
    d.power_order = vec![PowerGroup::Computer, PowerGroup::Engines, PowerGroup::Weapons, PowerGroup::Repair, PowerGroup::Sensors, PowerGroup::Shields];
    let s = one(d, lark());
    let mut w = run::begin(&s);
    w.ships[0].target = Aim::Ship(1);
    w.hurt_room(0, 3, 999.0, None, 1, false); // The only generator.
    let mut off = vec![];
    for k in 0..400 {
        w.t += DT;
        w.tick += 1;
        w.upkeep(0);
        while off.len() < count(&w, |e| matches!(e, What::PowerShort { .. })) {
            let e = w.events.iter().filter(|e| matches!(e.what, What::PowerShort { .. })).nth(off.len()).unwrap();
            assert!(e.cause.is_some());
            if let What::PowerShort { off: g } = &e.what {
                off.push((k, g.clone()));
            }
        }
    }
    let names: Vec<&str> = off.iter().map(|x| x.1.as_str()).collect();
    assert_eq!(names, ["shields", "sensors", "weapons", "engines", "computer"]);
    assert!(off[0].0 > 5, "the battery carried it first");
    assert_eq!(w.ships[0].state, ShipState::Drifting);
}
#[test]
fn backup_takes_over_after_a_second_and_a_half_or_the_ship_drifts() {
    for (traits, wait) in [(vec![], 1.5), (vec![Trait::ColdStart], 0.75)] {
        let mut s = one(bare(&[put("computer_s", 0, 9, 2), put("ammo_m", 1, 6, 2)], &[("top1", "gun_m")]), lark());
        s.sides[0].ships[0].traits = traits;
        let mut w = run::begin(&s);
        w.hurt_room(0, 0, 999.0, None, 1, false);
        assert_eq!(w.ships[0].state, ShipState::Rebooting);
        let mut k = 0;
        while w.ships[0].state == ShipState::Rebooting {
            k += 1;
            w.t = k as f32 * DT;
            w.upkeep(0);
        }
        assert!((k as f32 * DT - wait).abs() < 0.11, "{k}");
        assert!(w.events.iter().any(|e| matches!(e.what, What::BackupOn { aim_from, aim_to, .. } if aim_from == 65.0 && aim_to == 40.0) && e.cause.is_some()));
        // Lose that one too.
        w.hurt_room(0, 5, 999.0, None, 1, false);
        assert_eq!(w.ships[0].state, ShipState::Drifting);
        w.ships[0].target = Aim::Ship(1);
        w.ships[1].pos = w.ships[0].pos + v3(60.0, 0.0, 0.0);
        for _ in 0..200 {
            w.guns(0);
        }
        assert!(w.shots.is_empty(), "nobody aims the guns of a drifting ship");
    }
}

// ---- missiles, point defence, bombs, fighters ----------------------------------------------------
#[test]
fn missiles_curve_home_and_point_defence_stops_some() {
    let fly = |pd: bool| {
        let mut d = bare(&[put("ammo_m", 1, 6, 2)], if pd { &[("top1", "pd_m"), ("bottom1", "pd_m")] } else { &[] });
        d.name = "t".into();
        let r: Vec<Shot> = (0..6)
            .flat_map(|seed| {
                let mut s = one(samples::get("tern").unwrap(), d.clone());
                s.seed = seed;
                run(&s).shots
            })
            .collect();
        let m: Vec<&Shot> = r.iter().filter(|s| s.kind == ShotKind::Missile && s.from == 0).collect();
        let bent = m.iter().filter(|s| s.path.iter().any(|p| (*p - s.p0).cross((s.p1 - s.p0).norm()).len() > 3.0)).count();
        assert!(m.len() > 10 && bent * 2 > m.len(), "{} of {} bend", bent, m.len());
        m.iter().filter(|s| s.outcome == Outcome::Intercepted).count() as f32 / m.len() as f32
    };
    let (none, some) = (fly(false), fly(true));
    assert!(none == 0.0 && some > 0.15, "{none} {some}");
}
#[test]
fn bombs_hit_what_stands_still() {
    let landed = |speed: f32| {
        let s = one(samples::get("anvil").unwrap(), lark());
        let mut w = run::begin(&s);
        w.ships[0].pos = v3(0.0, 20.0, 0.0);
        w.ships[1].pos = v3(50.0, 0.0, 0.0);
        w.ships[1].vel = v3(0.0, 0.0, speed);
        w.ships[1].seen = true;
        w.ships[0].target = Aim::Ship(1);
        w.ships[1].comp = None;
        for k in 0..600 {
            w.tick = k;
            w.t = k as f32 * DT;
            w.guns(0);
            w.move_seekers();
            w.ships[1].pos += v3(0.0, 0.0, speed * DT);
            if k % 60 == 0 {
                w.ships[1].pos.z = 0.0; // Keeps it in reach; bombs in the air are left behind by the jump.
            }
        }
        w.shots.iter().filter(|s| s.kind == ShotKind::Bomb && matches!(s.outcome, Outcome::Hull | Outcome::Shield | Outcome::Armour)).count()
    };
    let (still, quick) = (landed(0.0), landed(24.0));
    assert!(still >= 4 && quick * 2 < still, "{still} {quick}");
}
#[test]
fn fighters_launch_fight_come_home_and_are_counted() {
    let mut s = one(samples::get("rookery").unwrap(), samples::get("rookery").unwrap());
    s.sides[1].ships[0].design = samples::get("halberd").unwrap();
    let r = run(&s);
    let have = samples::get("rookery").unwrap().check().stats.fighters as usize;
    assert_eq!(r.fighters.len(), have);
    assert!(r.events.iter().any(|e| matches!(e.what, What::FightersOut { .. })));
    let lost = r.events.iter().filter(|e| matches!(e.what, What::FighterLost)).count();
    assert_eq!(r.outcome.ships[0].condition.fighters as usize, have - lost);
    assert!(r.shots.iter().filter(|x| x.kind == ShotKind::Fighter && x.outcome != Outcome::Miss).count() > 50);
    // Some went back to rearm: out, then in again, still alive.
    let back = (0..have).any(|k| r.frames.windows(2).any(|f| f[0].fighters[k].out && !f[1].fighters[k].out && f[1].fighters[k].alive));
    assert!(back);
}
#[test]
fn fighters_near_a_ship_spoil_its_aim() {
    let s = one(samples::get("rookery").unwrap(), lark());
    let mut w = run::begin(&s);
    let calm = w.ships[1].aim_stat();
    w.ships[1].pestered = 9.0;
    assert_eq!(w.ships[1].aim_stat(), calm - 9.0);
}

// ---- withdrawal, ambush, bases, places -------------------------------------------------------------
#[test]
fn withdrawal_changes_nothing_before_it_and_gets_ships_away() {
    let mut s = samples::setup(4, Env::Clear, &["lark", "wren"], &["lark", "wren"]);
    let a = run(&s);
    s.withdraw.push(Withdraw { tick: 300, side: 0 });
    let b = run(&s);
    assert_eq!(a.frames[..150], b.frames[..150]);
    assert_ne!(a.hash, b.hash);
    assert!(b.frames[155].ships[0].state == ShipState::Withdrawing);
    let away = b.outcome.ships.iter().filter(|x| x.side == 0 && x.state == ShipState::Gone).count();
    assert!(away >= 1 && b.outcome.verdict == Verdict::Side1 && b.outcome.how == "withdrew", "{:?}", b.outcome);
}
#[test]
fn an_ambusher_starts_on_the_quarter_and_shoots_first() {
    for side in 0..2u8 {
        let mut s = samples::setup(9, Env::Ice, &["lark", "lark"], &["lark", "lark"]);
        s.ambush = Some(side);
        let r = run(&s);
        let first = |sd: u8| r.shots.iter().find(|x| r.ships.get(x.from as usize).is_some_and(|k| k.0 == sd)).map_or(99.0, |x| x.t0);
        assert!(first(side) + 1.0 < first(1 - side), "{} {}", first(side), first(1 - side));
        let f = &r.frames[0].ships;
        let (h, p) = (f[side as usize * 2], f[(1 - side) as usize * 2]);
        let d = h.pos.dist(p.pos);
        let ahead = Attitude { yaw: p.yaw, pitch: 0.0 }.axes().0;
        assert!((60.0..140.0).contains(&d) && ahead.dot((h.pos - p.pos).norm()) < -0.1, "{d}");
    }
}
#[test]
fn bases_shoot_back_and_fall_to_bombs() {
    let raid = |guns: Vec<f32>, walls: f32| {
        let mut s = samples::setup(3, Env::Clear, &["anvil", "anvil", "lark"], &[]);
        s.base = Some(BaseSetup { name: "Kiln".into(), walls, guns, tier: 2 });
        run(&s)
    };
    let r = raid(vec![1.0; 5], 1.0);
    assert!(r.shots.iter().any(|s| s.kind == ShotKind::BaseGun) && r.shots.iter().any(|s| s.kind == ShotKind::Bomb && s.outcome == Outcome::Base));
    let b = r.outcome.base.as_ref().unwrap();
    assert!(r.outcome.verdict == Verdict::Side0 && b.walls == 0.0 && b.guns.iter().all(|g| *g == 0.0), "{:?}", r.outcome);
    assert!(r.events.iter().any(|e| e.what == What::BaseWallsDown) && r.moments.iter().any(|m| m.title == "Walls down"));
    // Damage carries over: a base already broken falls sooner.
    let half = raid(vec![0.3; 5], 0.2);
    assert!(half.outcome.ticks < r.outcome.ticks);
    // Bombing a base from inside its own rock is not a thing: nobody ends up in it.
    let rock = &r.obstacles[0];
    assert!(rock.kind == 100 && r.frames.iter().all(|f| f.ships.iter().all(|s| s.pos.dist(rock.pos) > rock.radius)));
}
#[test]
fn rocks_stop_shots() {
    let mut s = one(lark(), lark());
    s.env = Env::Rocks;
    let mut w = run::begin(&s);
    let rock = w.rocks[0].clone();
    let p = rock.pos - v3(60.0, 0.0, 0.0);
    w.fire_bullet(p, rock.pos + v3(60.0, 0.0, 0.0), 200.0, 200.0, 0.0, Aim::Ship(1), hit(5.0, 1.0, 0.0), 0, 0, 0);
    let sh = w.shots.last().unwrap();
    assert!(sh.outcome == Outcome::Rock && (sh.p1.dist(rock.pos) - rock.radius).abs() < 0.5);
}
#[test]
fn hulks_with_live_ammo_go_up_and_hurt_those_close_by() {
    let mut seed = 0;
    loop {
        let mut s = one(lark(), bare(&[], &[]));
        s.env = Env::Wreckfield;
        s.seed = seed;
        let mut w = run::begin(&s);
        if let Some(r) = w.rocks.iter().position(|o| o.kind >= 48) {
            w.ships[1].pos = w.rocks[r].pos + v3(0.0, 0.0, w.rocks[r].radius + 12.0);
            w.hit_rock(r, 999.0, 0);
            let e = w.events.iter().find(|e| matches!(e.what, What::HulkExploded { .. })).unwrap().id;
            assert!(w.ships[1].hp < w.ships[1].hp_max && w.events.iter().any(|x| x.cause == Some(e)));
            assert!(w.rock_hp[r] < 0.0);
            return;
        }
        seed += 1;
    }
}
#[test]
fn places_change_the_fight() {
    let sight = |env| {
        let mut s = one(lark(), lark());
        s.env = env;
        run::begin(&s).sight(0)
    };
    assert!(sight(Env::Dust) < sight(Env::Ice) && sight(Env::Ice) < sight(Env::Clear));
    // Seekers wander in ice.
    let hits = |env| {
        let (mut on, mut all) = (0, 0);
        for seed in 0..4 {
            let mut s = one(samples::get("tern").unwrap(), bare(&[], &[]));
            s.env = env;
            s.seed = seed;
            let r = run(&s);
            for x in r.shots.iter().filter(|x| x.kind == ShotKind::Missile) {
                all += 1;
                on += matches!(x.outcome, Outcome::Hull | Outcome::Shield | Outcome::Armour) as i32;
            }
        }
        on as f32 / all as f32
    };
    let (clear, ice) = (hits(Env::Clear), hits(Env::Ice));
    assert!(ice < clear * 0.85, "{ice} {clear}");
    // Fires last longer in dust.
    let burn = |env| {
        let mut s = one(lark(), bare(&[], &[]));
        s.env = env;
        let mut w = run::begin(&s);
        w.ignite(1, 1, None);
        let mut k = 0;
        while w.ships[1].rooms[1].fire > 0.0 {
            w.t += DT;
            w.upkeep(1);
            k += 1;
        }
        k
    };
    assert!(burn(Env::Dust) as f32 > burn(Env::Clear) as f32 * 1.4);
    // The planet pulls a dead ship down, and low ships burn more fuel.
    let mut s = one(lark(), lark());
    s.env = Env::Giant;
    let mut w = run::begin(&s);
    w.ships[1].state = ShipState::Drifting;
    let y = w.ships[1].pos.y;
    w.ships[0].throttle = 1.0;
    let used = |w: &mut World, y: f32| {
        let before = w.ships[0].fuel;
        for _ in 0..200 {
            w.ships[0].pos.y = y;
            w.upkeep(0);
        }
        before - w.ships[0].fuel
    };
    let (high, low) = (used(&mut w, 30.0), used(&mut w, -50.0));
    for _ in 0..200 {
        w.fly(1);
    }
    assert!(w.ships[1].pos.y < y - 15.0 && low > high * 1.5, "{low} {high}");
}

// ---- what keeps one habit from winning everything ------------------------------------------------
#[test]
fn late_in_a_battle_shields_stay_down_and_repairs_slow() {
    let s = one(lark(), lark());
    let mut w = run::begin(&s);
    let tired = w.n.shield_tires;
    let mut mended = vec![];
    for t in [1.0, tired + 1.0] {
        w.t = t;
        w.ships[1].shield[0] = 0.0;
        w.ships[1].down_until[0] = 0.0;
        w.ships[1].rooms[0].hp = w.ships[1].rooms[0].max * 0.4;
        let was = w.ships[1].rooms[0].hp;
        for _ in 0..20 {
            w.upkeep(1);
        }
        assert_eq!(w.ships[1].shield[0] > 0.0, t < tired);
        mended.push(w.ships[1].rooms[0].hp - was);
    }
    assert!(mended[1] < mended[0] * 0.6 && mended[1] > 0.0, "{mended:?}");
}
#[test]
fn being_shot_at_spoils_aim_but_a_second_attacker_adds_less() {
    let s = one(lark(), lark());
    let mut w = run::begin(&s);
    let calm = w.ships[1].aim_stat();
    let mut shake = |r: f32| {
        w.ships[1].rattled = r;
        calm - w.ships[1].aim_stat()
    };
    let (one, two) = (shake(0.06), shake(0.12));
    assert!(one > 3.0 && two > one && two < one * 1.6, "{one} {two}");
    poke(&mut w, 1, v3(6.0, 0.0, 0.0), v3(1.0, 0.0, 0.0), &hit(40.0, 1.0, 0.0));
    assert!(w.ships[1].rattled > 0.12);
}
#[test]
fn a_ship_with_several_hunters_is_harder_to_hit() {
    let s = one(lark(), samples::get("wren").unwrap());
    let mut w = run::begin(&s);
    let gun = catalog().outside("gun_m").unwrap();
    w.ships[1].vel = v3(13.0, 0.0, 0.0);
    let alone = w.scatter_of(0, Aim::Ship(1), 100.0, 0.5, gun);
    w.ships[1].hunters = 4;
    assert!(w.scatter_of(0, Aim::Ship(1), 100.0, 0.5, gun) > alone * 1.2);
}
#[test]
fn light_guns_follow_nimble_ships_better() {
    let s = one(lark(), samples::get("wren").unwrap());
    let mut w = run::begin(&s);
    let wide = |w: &World, id: &str| w.scatter_of(0, Aim::Ship(1), 100.0, 0.5, catalog().outside(id).unwrap());
    assert!(wide(&w, "gun_s") * 1.2 < wide(&w, "gun_l"));
    // Against something that cannot dodge, the big gun is as steady as the small one.
    w.ships[1].comp = None;
    assert!(wide(&w, "gun_l") < wide(&w, "gun_s") * 1.25);
}
#[test]
fn a_sensor_mast_and_height_tighten_fire() {
    let s = one(lark(), lark());
    let mut w = run::begin(&s);
    let gun = catalog().outside("gun_m").unwrap();
    w.ships[1].pos.y = w.ships[0].pos.y;
    let level = w.scatter_of(0, Aim::Ship(1), 100.0, 0.5, gun);
    w.ships[0].pos.y += 40.0;
    let above = w.scatter_of(0, Aim::Ship(1), 100.0, 0.5, gun);
    w.ships[0].pos.y -= 80.0;
    let below = w.scatter_of(0, Aim::Ship(1), 100.0, 0.5, gun);
    assert!(above < level * 0.9 && (below - level).abs() < 0.01);
    w.ships[0].sensor_aim = 6.0;
    assert!(w.scatter_of(0, Aim::Ship(1), 100.0, 0.5, gun) < level * 0.95);
}
#[test]
fn light_guns_swat_fighters_without_being_told() {
    let s = one(bare(&[put("ammo_m", 1, 6, 2)], &[("top1", "gun_s"), ("top2", "gun_m")]), samples::get("rookery").unwrap());
    let mut w = run::begin(&s);
    let (small, big) = if w.ships[0].mounts[0].part.id == "gun_s" { (0, 1) } else { (1, 0) };
    w.ships[1].pos = w.ships[0].pos + v3(90.0, 0.0, 0.0);
    w.ships[1].seen = true;
    let at = w.ships[0].pos + v3(30.0, 8.0, 0.0);
    (w.craft[0].out, w.craft[0].pos) = (true, at);
    assert_eq!(w.mount_aim(0, small, Aim::Ship(1), 1.0), Aim::Ship(1));
    w.ships[0].pestered = 5.0;
    assert_eq!(w.mount_aim(0, small, Aim::Ship(1), 1.0), Aim::Craft(0));
    assert_eq!(w.mount_aim(0, big, Aim::Ship(1), 1.0), Aim::Ship(1));
}
#[test]
fn a_beam_cutter_burns_the_fighter_it_turns_on() {
    let s = one(bare(&[], &[("top1", "beam_s")]), samples::get("rookery").unwrap());
    let mut w = run::begin(&s);
    w.ships[1].pos = w.ships[0].pos + v3(130.0, 0.0, 0.0);
    w.ships[1].seen = true;
    let at = w.ships[0].pos + v3(20.0, 8.0, 0.0);
    (w.craft[0].out, w.craft[0].pos) = (true, at);
    let whole = w.craft[0].hp;
    w.ships[0].wait = 0.0;
    for _ in 0..200 {
        w.ships[0].pestered = 5.0;
        w.guns(0);
        w.burn_beams();
        w.tick += 1;
        w.t += DT;
    }
    assert!(!w.craft[0].alive, "ten seconds under a cutter: {} of {whole} left", w.craft[0].hp);
    assert!(w.shots.iter().any(|x| x.kind == ShotKind::Beam && x.outcome == Outcome::Fighter));
}
#[test]
fn an_escort_shoots_whoever_is_nearest_its_leader() {
    let mut s = one(lark(), lark());
    s.sides[0].ships.push(ship(3, lark()));
    s.sides[1].ships.push(ship(4, lark()));
    for o in [Move::Escort, Move::CloseIn] {
        s.sides[0].ships[1].design.orders = Orders::all(Order { movement: o, target: Target::Nearest, fire: Fire::FireAll });
        let mut w = run::begin(&s);
        // The escort is far off to one side, next to the second enemy; the first enemy is on the leader.
        w.ships[0].pos = V3::ZERO;
        w.ships[2].pos = v3(40.0, 0.0, 0.0);
        w.ships[1].pos = v3(0.0, 0.0, 120.0);
        w.ships[3].pos = v3(30.0, 0.0, 150.0);
        for i in 0..4 {
            w.ships[i].seen = true;
        }
        w.ships[1].order = s.sides[0].ships[1].design.orders.near;
        w.choose(1);
        assert_eq!(w.ships[1].target, Aim::Ship(if o == Move::Escort { 2 } else { 3 }));
    }
}
#[test]
fn one_kind_of_weapon_loads_faster() {
    let shots = |f: Fire| {
        let mut d = bare(&[put("ammo_m", 1, 6, 2)], &[("top1", "gun_m")]);
        d.orders = Orders::all(Order { movement: Move::HoldRange, target: Target::Nearest, fire: f });
        let s = one(d, lark());
        let mut w = run::begin(&s);
        w.ships[1].pos = w.ships[0].pos + v3(90.0, 0.0, 0.0);
        w.ships[1].seen = true;
        w.ships[0].target = Aim::Ship(1);
        for k in 0..900 {
            w.tick = k;
            w.t = k as f32 * DT;
            w.guns(0);
        }
        w.shots.len()
    };
    let (all, guns) = (shots(Fire::FireAll), shots(Fire::GunsOnly));
    assert!(guns as f32 > all as f32 * 1.1, "{guns} {all}");
}
#[test]
fn a_carrier_flies_no_more_than_its_crews_can_and_sides_share_fairly() {
    let mut d = samples::get("rookery").unwrap();
    let extra = d.inside.iter().find(|p| p.part.starts_with("hangar")).unwrap().clone();
    d.inside.extend((0..20).map(|_| extra.clone()));
    let mut s = one(d.clone(), d.clone());
    s.sides[1].ships = (0..6).map(|i| ship(10 + i, d.clone())).collect();
    let w = run::begin(&s);
    let wing = catalog().hull("carrier_rookery").unwrap().wing;
    let of = |i: usize| w.craft.iter().filter(|c| c.owner == i).count() as i32;
    assert_eq!(of(0), wing);
    assert_eq!((1..7).map(of).sum::<i32>(), w.n.wing_side);
    assert!((1..7).all(|i| of(i) == w.n.wing_side / 6));
    assert!(w.craft.len() < 250, "Shot.mount is a byte");
}

// ---- computers fly differently --------------------------------------------------------------------
#[test]
fn bigger_computers_weave_more_and_turn_their_better_side() {
    let track = |comp: &str| {
        let mut d = samples::get("lark").unwrap();
        for p in &mut d.inside {
            if p.part == "computer_m" {
                p.part = comp.into();
            }
        }
        let s = one(d, lark());
        let mut w = run::begin(&s);
        let (mut slip, mut thinks, mut last) = (0.0, 0, -1.0);
        for k in 0..600 {
            w.tick = k;
            w.t = k as f32 * DT;
            if k % 5 == 0 {
                w.look();
            }
            for i in 0..2 {
                w.fly(i);
            }
            slip += w.ships[0].jink.len() * w.ships[0].dodge_stat();
            if w.ships[0].think_at != last {
                last = w.ships[0].think_at;
                thinks += 1;
            }
        }
        (slip, thinks)
    };
    let (s, p) = (track("computer_s"), track("computer_pilot_m"));
    assert!(p.0 > s.0 * 3.0 && p.1 > s.1 * 2, "{s:?} {p:?}");
    // Shield down to port: the clever one swaps sides, the simple one does not.
    let swaps = |comp: &str| {
        let mut d = samples::get("lark").unwrap();
        for p in &mut d.inside {
            if p.part == "computer_m" {
                p.part = comp.into();
            }
        }
        let s = one(d, lark());
        let mut w = run::begin(&s);
        for k in 0..900 {
            w.tick = k;
            w.t = k as f32 * DT;
            if k % 5 == 0 {
                w.look();
            }
            if k == 300 {
                let a = if w.ships[0].sense > 0.0 { 3 } else { 2 };
                w.ships[0].shield[a] = 0.0;
            }
            let before = w.ships[0].sense;
            for i in 0..2 {
                w.fly(i);
            }
            if k > 300 && w.ships[0].sense != before {
                return true;
            }
        }
        false
    };
    assert!(swaps("computer_pilot_m") && !swaps("computer_s"));
}
#[test]
fn orders_follow_the_range_and_the_computer() {
    let o = |m| Order { movement: m, target: Target::Nearest, fire: Fire::FireAll };
    let mut d = samples::get("bastion").unwrap();
    d.orders = Orders { far: o(Move::CloseIn), middle: o(Move::HoldRange), near: o(Move::KeepAway), condition: Some((When::HullBelowHalf, o(Move::GetAbove))) };
    let s = one(d, lark());
    let r = run(&s);
    let bands: Vec<u8> = r.events.iter().filter(|e| e.ship == 0).filter_map(|e| if let What::OrderChanged { band } = e.what { Some(band) } else { None }).collect();
    assert_eq!(bands.first(), Some(&1));
    let mut s = s.clone();
    s.sides[0].ships[0].condition = Some(Condition { hull: 0.4, ..Condition::fresh(&s.sides[0].ships[0].design) });
    let r = run(&s);
    assert!(r.frames[60].ships[0].band == 3);
    assert!(r.frames[60..].iter().any(|f| f.ships[0].pos.y > f.ships[1].pos.y + 8.0), "gets above when told to");
}
#[test]
fn hold_fire_and_single_weapon_orders_are_obeyed() {
    let kinds = |f: Fire| {
        let mut d = lark();
        for o in [&mut d.orders.far, &mut d.orders.middle, &mut d.orders.near] {
            o.fire = f;
        }
        let r = run(&one(d, lark()));
        let has = |k: ShotKind| r.shots.iter().any(|s| s.from == 0 && s.kind == k);
        (has(ShotKind::Gun), has(ShotKind::Missile))
    };
    assert_eq!(kinds(Fire::HoldFire), (false, false));
    assert_eq!(kinds(Fire::GunsOnly), (true, false));
    assert_eq!(kinds(Fire::MissilesOnly), (false, true));
}
#[test]
fn damage_carries_in_and_out() {
    let mut s = one(lark(), lark());
    let mut c = Condition::fresh(&lark());
    c.hull = 0.5;
    c.ammo = 0.4;
    c.rooms[0] = 0.0;
    c.mounts[0] = 0.0;
    s.sides[0].ships[0].condition = Some(c);
    let r = run(&s);
    let f = &r.frames[0].ships[0];
    assert!((f.hull - 0.5).abs() < 1e-3 && (f.ammo - 0.4).abs() < 1e-3);
    let out = &r.outcome.ships[0].condition;
    assert!(out.rooms[0] == 0.0 && out.mounts[0] == 0.0 && out.hull <= 0.5 && out.ammo < 0.4 && out.rooms.len() == lark().inside.len());
    assert!(!r.shots.iter().any(|x| x.from == 0 && x.mount == 0));
}

// ---- telling the story ---------------------------------------------------------------------------
#[test]
fn a_silent_gun_reads_like_the_rule_book_says() {
    let d = bare(&[put("ammo_vault_m", 0, 6, 2), put("ammo_m", 0, 4, 2), put("shield_core_m", 1, 5, 4)], &[("top1", "gun_m"), ("top2", "gun_s"), ("port3", "emitter_m")]);
    let s = one(d, lark());
    let mut w = run::begin(&s);
    let n = w.ships[0].shield[2];
    poke(&mut w, 0, v3(1.0, -1.5, -2.0), PORT, &hit(n, 1.0, 0.0));
    let down = w.events.last().unwrap().id;
    w.hurt_room(0, 5, 999.0, Some(down), 1, false);
    w.quiet_weapons(0);
    let gun = w.events.iter().find(|e| matches!(&e.what, What::WeaponSilent { mount: 0, .. })).unwrap().id;
    let mut r = run(&s);
    r.events = w.events.clone();
    let told = explain(&r, gun);
    assert_eq!(told[0], "Ship 1's port shield failed under fire from Ship 1.");
    assert!(told.last().unwrap().contains("rear top gun stopped"), "{told:?}");
    let m = tell::moments(&r);
    assert!(m.iter().any(|m| m.title == "Rear top gun stopped" && m.detail.contains("after port shield failed")), "{m:?}");
}

// ---- whole battles ------------------------------------------------------------------------------
fn random_setup(k: u64) -> Setup {
    let mut r = crate::rng::Rng::new(k * 7919 + 13);
    let all = samples::all();
    let fleet = |r: &mut crate::rng::Rng| (0..1 + r.below(5)).map(|_| all[r.below(all.len())].0).collect::<Vec<_>>();
    let (a, b) = (fleet(&mut r), fleet(&mut r));
    let env = [Env::Clear, Env::Dust, Env::Rocks, Env::Ice, Env::Giant, Env::Wreckfield][(k % 6) as usize];
    let mut s = samples::setup(k, env, &a, &b);
    if r.chance(0.15) {
        s.ambush = Some(r.below(2) as u8);
    }
    if r.chance(0.2) {
        s.base = Some(BaseSetup { name: "Kiln".into(), walls: r.unit(), guns: (0..2 + r.below(5)).map(|_| r.unit()).collect(), tier: 1 + r.below(3) as u8 });
        if r.chance(0.5) {
            s.sides[1].ships.clear();
        }
    }
    if r.chance(0.2) {
        s.withdraw.push(Withdraw { tick: 100 + r.below(1200) as u32, side: r.below(2) as u8 });
    }
    for side in &mut s.sides {
        for x in &mut side.ships {
            if r.chance(0.3) {
                let mut c = Condition::fresh(&x.design);
                c.hull = r.range(0.2, 1.0);
                c.ammo = r.unit();
                c.fuel = r.unit();
                c.rooms.iter_mut().for_each(|h| *h = if r.chance(0.15) { 0.0 } else { r.range(0.3, 1.0) });
                x.condition = Some(c);
            }
            if r.chance(0.3) {
                x.traits.push(*r.pick(&[Trait::GiantKiller, Trait::Slippery, Trait::ColdStart, Trait::Thrifty, Trait::Tinkerer, Trait::LongEye, Trait::Brawler, Trait::DustBorn]));
            }
        }
    }
    s
}
/// Room between two hulls as they are drawn. Below zero they press into each other.
fn apart(s: &Setup, r: &Record, f: &Frame, i: usize, j: usize) -> f32 {
    let hull = |q: usize| s.sides[r.ships[q].0 as usize].ships[r.ships[q].1 as usize].design.hull().unwrap().body;
    let k = 0.5 * catalog().battle.drawn;
    let mid = |q: usize| f.ships[q].pos + Attitude { yaw: f.ships[q].yaw, pitch: f.ships[q].pitch }.to_world((hull(q).low.v() + hull(q).high.v()) * k);
    let d = mid(j) - mid(i);
    let span = |q: usize| {
        let (l, h) = (Attitude { yaw: f.ships[q].yaw, pitch: f.ships[q].pitch }.to_local(d.norm()), (hull(q).high.v() - hull(q).low.v()) * k);
        v3(l.x * h.x, l.y * h.y, l.z * h.z).len()
    };
    d.len() - span(i) - span(j)
}
#[test]
fn hulls_are_as_large_as_their_models() {
    // Wings, engines and masts reach past the decks: all of a hull's squares must lie inside its body, and every body be longer.
    for h in &catalog().hulls {
        let (lo, hi) = (h.body.low.v(), h.body.high.v());
        assert!(hi.x - lo.x > h.length as f32 && hi.z - lo.z > h.width as f32 && hi.y - lo.y > 2.0 * h.decks.len() as f32, "{}", h.id);
        assert!(lo.x <= h.length as f32 * -0.5 && hi.x >= h.length as f32 * 0.5 && lo.z == -hi.z, "{}", h.id);
        // And as the models themselves say, so that a redrawn hull is measured again.
        let file = format!("{}/../game/assets/models/hulls/{}.glb", env!("CARGO_MANIFEST_DIR"), h.id);
        let Ok(b) = std::fs::read(&file) else { continue };
        let n = u32::from_le_bytes([b[12], b[13], b[14], b[15]]) as usize;
        let g: serde_json::Value = serde_json::from_slice(&b[20..20 + n]).unwrap();
        for m in g["meshes"].as_array().unwrap() {
            for p in m["primitives"].as_array().unwrap() {
                let a = &g["accessors"][p["attributes"]["POSITION"].as_u64().unwrap() as usize];
                let at = |k: &str, i: usize| a[k][i].as_f64().unwrap() as f32;
                let (l, u) = (v3(at("min", 0), at("min", 1), at("min", 2)), v3(at("max", 0), at("max", 1), at("max", 2)));
                let inside = l.x > lo.x - 0.1 && l.y > lo.y - 0.1 && l.z > lo.z - 0.1 && u.x < hi.x + 0.1 && u.y < hi.y + 0.1 && u.z < hi.z + 0.1;
                assert!(inside, "{}: the model reaches {l:?} to {u:?}, its body only {lo:?} to {hi:?}", h.id);
            }
        }
    }
}
#[test]
fn frames_give_sooner_late_in_a_fight() {
    let s = one(lark(), lark());
    let cost = |t: f32| {
        let mut w = run::begin(&s);
        w.t = t;
        w.hurt_hull(1, 10.0, None, 0, "hull gave way");
        w.ships[1].hp_max - w.ships[1].hp
    };
    let tired = catalog().battle.shield_tires;
    assert!((cost(tired - 1.0) - 10.0).abs() < 1e-3 && cost(tired + 10.0) > 11.0 && (cost(tired + 40.0) - 10.0 * catalog().battle.strain).abs() < 1e-2);
}
#[test]
fn two_ships_on_a_collision_course_pass_each_other() {
    for (a, b) in [("lark", "lark"), ("bastion", "wren"), ("rookery", "halberd")] {
        let s = samples::setup(3, Env::Clear, &[a], &[b]);
        let mut w = run::begin(&s);
        for i in 0..2 {
            let to = if i == 0 { 1.0 } else { -1.0 };
            w.ships[i].pos = v3(-60.0 * to, 0.0, 0.0);
            w.ships[i].vel = v3(16.0 * to, 0.0, 0.0);
        }
        let mut near = 999.0f32;
        for _ in 0..400 {
            w.t = w.tick as f32 * DT;
            w.step();
            w.tick += 1;
            let d = w.ships[1].mid() - w.ships[0].mid();
            near = near.min(d.len() - w.ships[0].span(d.norm()) - w.ships[1].span(d.norm()));
        }
        assert!(near > -1.0, "{a} and {b}: {near}");
        assert_eq!(count(&w, |e| matches!(e, What::Collided { .. })), 0);
    }
}
#[test]
fn a_computer_deep_inside_outlives_one_at_the_plating() {
    // The same shell on the same line, with the computer and a generator changed over.
    let left = |computer: i32, generator: i32| {
        let s = one(lark(), bare(&[put("generator_m", 1, 6, generator), put("computer_m", 1, 6, computer)], &[]));
        let mut w = run::begin(&s);
        w.ships[1].shield = [0.0; 4];
        let r = w.ships[1].rooms.len() - 1;
        poke(&mut w, 1, v3(0.5, 0.5, -3.0), PORT, &hit(35.0, 1.0, 0.0));
        w.ships[1].rooms[r].hp / w.ships[1].rooms[r].max
    };
    let (deep, shallow) = (left(2, 0), left(0, 2));
    assert!(deep > 0.8 && shallow < 0.6, "{deep} {shallow}");
}
#[test]
fn a_ship_on_its_backup_fights_worse_and_says_by_how_much() {
    let d = samples::setup(1, Env::Clear, &["lark"], &["lark"]).sides[0].ships[0].design.clone();
    let s = one(d.clone(), d);
    let mut w = run::begin(&s);
    let main = w.ships[0].comp.unwrap();
    let was = w.ships[0].aim_stat();
    w.hurt_room(0, main, 1e6, None, 1, false);
    for _ in 0..40 {
        w.t = w.tick as f32 * DT;
        w.step();
        w.tick += 1;
    }
    assert!(w.events.iter().any(|e| matches!(e.what, What::BackupOn { aim_from, aim_to, .. } if aim_from - aim_to >= 25.0)), "{:?}", w.events);
    assert!(w.ships[0].aim_stat() < was * 0.75);
}
#[test]
fn moments_open_with_a_blow_and_end_with_the_end() {
    let mut told = [0; 2];
    for k in 0..60 {
        let r = run(&random_setup(k * 5 + 2));
        for m in &r.moments {
            assert!(!m.detail.contains("repair drones off") && !m.detail.contains("sensors off") || r.moments.len() <= 4, "{m:?}");
            assert!(!m.detail.contains("gave way after hull"), "{m:?}");
        }
        for q in r.moments.iter().map(|m| format!("{} {}", m.title, m.detail)).chain(r.advice.iter().map(|a| format!("{} {}", a.text, a.fix))) {
            assert!(!q.contains("left shield") && !q.contains("right shield") && !q.contains("the left") && !q.contains("the right"), "one word for one thing: {q}");
        }
        let last = r.events.iter().rev().find(|e| matches!(e.what, What::ShipLost { .. } | What::TimeUp | What::Withdrew | What::Drifting));
        if let (Some(l), Some(m)) = (last, r.moments.last()) {
            told[0] += 1;
            told[1] += (m.tick + 1 >= l.tick) as i32;
        }
    }
    assert!(told[1] * 10 >= told[0] * 9, "{told:?}");
}
#[test]
fn a_summary_never_names_another_side_than_its_chain() {
    // Review 3, R5: "broke it open from the front", and then "rear shield failed ... towards the stern".
    let ends = [("the bow", "bow", "stern"), ("the stern", "stern", "bow"), ("port", "port", "starboard"), ("starboard", "starboard", "port")];
    let mut named = 0;
    for k in 0..120 {
        let r = run(&random_setup(k * 7 + 1));
        for m in &r.moments {
            for (from, own, other) in ends {
                if m.detail.split(['.', ',']).any(|s| s.trim_end().ends_with(&format!("broke it open from {from}"))) {
                    named += 1;
                    for c in &m.chain {
                        assert!(!c.contains(&format!("{other} shield")) && !c.contains(&format!("from {other}")) && !c.contains(&format!("from the {other}")), "{} | {:?}", m.detail, m.chain);
                        assert!(!c.contains("holed") || !c.ends_with(&format!("{other} side.")) && !c.ends_with(&format!("towards the {other}.")), "{} | {:?}", m.detail, m.chain);
                    }
                    assert!(m.chain.iter().filter(|c| c.contains("shield failed")).all(|c| c.contains(&format!("{own} shield"))), "{} | {:?}", m.detail, m.chain);
                }
            }
            for c in &m.chain {
                for (a, b) in [("from port", "starboard side."), ("from starboard", " port side.")] {
                    assert!(!(c.contains(a) && c.ends_with(b)), "{c}");
                }
                assert!(!c.contains("front shield") && !c.contains("rear shield"), "bow and stern: {c}");
            }
        }
    }
    assert!(named > 10, "{named}");
}
#[test]
fn a_summary_names_the_ship_that_finished_it_and_owns_up_to_a_close_thing() {
    let (mut pairs, mut close) = (0, 0);
    let evens = (0..24).map(|k| {
        let mut s = one(crate::drafting::draft("cruiser_bastion", crate::drafting::Style::Gunline, &[], k), crate::drafting::draft("cruiser_bastion", crate::drafting::Style::Gunline, &[], k + 50));
        s.seed = k;
        s
    });
    for s in (0..150).map(|k| random_setup(k * 5 + 2)).chain(evens) {
        let r = run(&s);
        for m in &r.moments {
            let Some(names) = m.detail.split(". ").find(|s| s.contains(" and ") && s.contains(" broke it open")) else { continue };
            let Some(hole) = m.chain.iter().rev().find(|c| c.contains("holed")) else { continue };
            let by = hole.split(" by ").nth(1).and_then(|s| s.split(':').next()).unwrap_or("");
            pairs += 1;
            assert!(names.contains(by), "{} | {hole}", m.detail);
        }
        for a in &r.advice {
            let Some(p) = a.text.split("came through with ").nth(1).and_then(|s| s.split('%').next()).and_then(|s| s.parse::<f32>().ok()) else { continue };
            close += (p < 34.0) as i32;
            assert!(p > 34.0 || !a.fix.contains("Nothing here has to change") && !a.fix.contains("lead the line") && (a.code != "narrow" || a.fix.starts_with("That was close.")), "{} {}", a.text, a.fix);
        }
    }
    assert!(pairs > 10 && close > 0, "{pairs} {close}");
}
#[test]
fn power_is_a_key_moment_only_when_it_matters() {
    let (mut power, mut n) = (0, 0);
    for k in 0..60 {
        let r = run(&random_setup(k * 11 + 4));
        n += 1;
        power += r.moments.iter().any(|m| m.title.ends_with("lost power")) as i32;
        for m in r.moments.iter().filter(|m| m.title.ends_with("lost power")) {
            let e = &r.events[m.event as usize];
            let What::PowerShort { off } = &e.what else { panic!("{e:?}") };
            let back = r.events[m.event as usize..].iter().find(|x| x.ship == e.ship && matches!(&x.what, What::PowerBack { on } if on == off));
            assert!(back.is_none_or(|b| b.tick >= e.tick + 4 * TICKS_PER_SEC), "a flicker is no moment: {m:?}");
        }
    }
    assert!(power * 2 < n, "{power} of {n}");
}
#[test]
fn three_hundred_random_battles_keep_the_rules() {
    let fine = |v: V3| v.x.is_finite() && v.y.is_finite() && v.z.is_finite();
    let (mut worst, mut deep, mut close) = ([0u32; 2], 0.0f32, 99.0f32);
    let many = std::env::var("SD_BATTLES").ok().and_then(|n| n.parse().ok()).unwrap_or(300);
    for k in 0..many {
        let s = random_setup(k);
        let r = run(&s);
        let n = r.ships.len();
        assert!(!r.frames.is_empty() && r.outcome.ticks <= MAX_TICKS && r.outcome.ships.len() == n, "{k}");
        for (t, f) in r.frames.iter().enumerate() {
            for (i, x) in f.ships.iter().enumerate() {
                assert!(fine(x.pos) && x.yaw.is_finite() && x.pitch.abs() < 0.6, "battle {k} ship {i}");
                for v in [x.hull, x.ammo, x.power, x.thrust].into_iter().chain(x.shield) {
                    assert!((0.0..=1.0).contains(&v), "battle {k} ship {i}: {v}");
                }
                if t > 0 {
                    let p = &r.frames[t - 1].ships[i];
                    assert!(x.ammo <= p.ammo + 1e-5 && x.hull <= p.hull + 1e-6, "battle {k}: ammo and hull only go down");
                    // Smooth: no jumps, no snapping round.
                    assert!(x.pos.dist(p.pos) < 5.5, "battle {k} ship {i} jumped {} at {t}", x.pos.dist(p.pos));
                    if t > 1 {
                        let q = &r.frames[t - 2].ships[i];
                        let jerk = (x.pos + q.pos - p.pos * 2.0).len();
                        let touching = (0..n).any(|j| j != i && apart(&s, &r, f, i, j) < 4.0);
                        let w = &mut worst[touching as usize];
                        *w = (*w).max((jerk * 1000.0) as u32);
                    }
                    assert!(wrap(x.yaw - p.yaw).abs() < 0.12, "battle {k} ship {i} spun at {t}");
                    // Rocks are solid. A hard knock may dent, never swallow.
                    for o in r.obstacles.iter().filter(|o| x.state != ShipState::Gone && o.kind < 48) {
                        let nose = s.sides[r.ships[i].0 as usize].ships[r.ships[i].1 as usize].design.hull().unwrap().length as f32 * 0.45;
                        deep = deep.max(o.radius + nose - o.pos.dist(x.pos));
                    }
                }
            }
            for i in 0..n {
                for j in i + 1..n {
                    let (a, b) = (&f.ships[i], &f.ships[j]);
                    if a.state != ShipState::Gone || b.state != ShipState::Gone {
                        let gap = apart(&s, &r, f, i, j);
                        close = close.min(gap);
                    }
                }
            }
            assert!(f.fighters.iter().all(|x| fine(x.pos) && fine(x.vel)));
        }
        for (id, e) in r.events.iter().enumerate() {
            assert_eq!(e.id as usize, id);
            if let Some(c) = e.cause {
                assert!((c as usize) < id && r.events[c as usize].tick <= e.tick, "battle {k} event {id}");
            }
            if matches!(e.what, What::AmmoExploded { .. } | What::AmmoCut { .. } | What::ComputerLost { .. } | What::BackupOn { .. } | What::FireOut { .. }) {
                assert!(e.cause.is_some(), "battle {k}: {:?} has no cause", e.what);
            }
            let told = explain(&r, id as u32);
            assert!(!told.is_empty() && told.iter().all(|t| t.ends_with('.') && !t.contains("  ")), "{told:?}");
        }
        for x in &r.shots {
            assert!(fine(x.p0) && fine(x.p1) && x.t1 >= x.t0 && x.path.iter().all(|p| fine(*p)), "battle {k}: {x:?}");
        }
        for x in &r.outcome.ships {
            let c = &x.condition;
            assert!(c.rooms.iter().chain(&c.mounts).chain([&c.hull, &c.ammo, &c.fuel]).all(|v| (0.0..=1.0).contains(v)), "battle {k}");
            assert!(c.bombs >= 0 && c.fighters >= 0);
        }
        assert!(r.moments.len() <= 10 && r.moments.windows(2).all(|m| m[0].tick < m[1].tick), "battle {k}");
        assert!(r.moments.iter().all(|m| !m.chain.is_empty() && !m.title.is_empty() && (0.0..=1.0).contains(&m.weight)));
        for side in 0..2 {
            let ids: Vec<u32> = s.sides[side].ships.iter().map(|x| x.id).collect();
            let tips = r.advice.iter().filter(|a| ids.contains(&a.ship)).count();
            assert!(tips <= 3 && (ids.is_empty() || tips >= 1), "battle {k} side {side}: {tips} tips");
        }
    }
    // Only touching another ship changes a ship's pace by much in a tenth of a second.
    assert!(worst[0] < 900 && worst[1] < 1600, "{worst:?}");
    assert!(deep < 6.0, "{deep}");
    // The ellipsoids are a little fuller than the hulls, so a knock may press them together without the plating meeting.
    assert!(close > -6.0, "{close}");
    println!("worst change of pace {worst:?} thousandths, deepest into a rock {deep:.1}, closest two ships {close:.1}");
}
#[test]
fn fleet_battles_have_four_to_ten_moments() {
    for k in 0..30 {
        let r = run(&samples::setup(k, Env::Clear, &["bastion", "lark", "wren"], &["anselm", "tern", "dart"]));
        assert!((4..=10).contains(&r.moments.len()), "{k}: {}", r.moments.len());
    }
}
#[test]
fn hostile_or_empty_setups_do_not_crash() {
    let mut d = lark();
    d.inside.push(put("nonsense", 99, -5, i32::MAX));
    d.inside.push(put("ammo_l", 77, 50, 50));
    d.outside.push(Mounted { mount: "nowhere".into(), part: "gun_l".into() });
    d.main = Some(4000);
    d.power_order.clear();
    let mut s = one(d.clone(), Design::new("x", "no_such_hull"));
    s.sides[0].ships[0].condition = Some(Condition { hull: f32::NAN, rooms: vec![f32::INFINITY], mounts: vec![], ammo: -4.0, fuel: 9.0, bombs: -7, fighters: 9999 });
    s.base = Some(BaseSetup { name: String::new(), walls: f32::NAN, guns: vec![9.0; 300], tier: 200 });
    s.withdraw = vec![Withdraw { tick: 5, side: 77 }];
    s.ambush = Some(9);
    let r = run(&s);
    assert!(r.frames.iter().all(|f| f.ships.iter().all(|x| x.pos.x.is_finite() && x.hull.is_finite())));
    let e = run(&samples::setup(0, Env::Clear, &[], &[]));
    assert!(e.outcome.verdict == Verdict::Draw && e.outcome.ticks <= 100);
}

// ---- found in review ---
#[test]
fn a_ship_between_computers_still_hears_the_order_to_withdraw() {
    let mut d = bare(&[put("ammo_m", 1, 6, 2)], &[("top1", "gun_m")]);
    d.inside.push(put("computer_s", 1, 4, 0));
    assert!(d.check().buildable(), "{:?}", d.check().problems);
    let s = one(d, lark());
    let mut w = run::begin(&s);
    w.hurt_room(0, 0, 999.0, None, 1, false);
    assert_eq!(w.ships[0].state, ShipState::Rebooting);
    w.call_off(0);
    for k in 0..60 {
        w.tick = k;
        w.t = k as f32 * DT;
        w.step();
    }
    assert_eq!(w.ships[0].state, ShipState::Withdrawing);
}
#[test]
fn a_lost_store_does_not_take_shots_out_of_the_others_in_the_next_battle() {
    let d = bare(&[put("ammo_m", 1, 6, 2), put("ammo_m", 0, 6, 2)], &[("top1", "gun_m")]);
    let mut c = Condition::fresh(&d);
    // One of two stores is gone and the other is full: half of what the design can carry.
    let k = d.inside.len() - 1;
    c.rooms[k] = 0.0;
    c.ammo = 0.5;
    let mut s = one(d, lark());
    s.sides[0].ships[0].condition = Some(c);
    let w = run::begin(&s);
    assert!((w.ships[0].ammo_part() - 0.5).abs() < 1e-4, "{}", w.ships[0].ammo_part());
}
#[test]
fn hits_and_shots_count_the_same_things() {
    // One round, one missile, one bomb or one burn of a beam: each is one shot, and at most one hit. Point defence is neither.
    for s in golden().into_iter().chain((0..24).map(random_setup)) {
        let r = run(&s);
        for (i, o) in r.outcome.ships.iter().enumerate() {
            let mine: Vec<&Shot> = r.shots.iter().filter(|x| x.from as usize == i && x.kind != ShotKind::Pd).collect();
            let hits = mine.iter().filter(|x| matches!(x.outcome, Outcome::Shield | Outcome::Armour | Outcome::Hull | Outcome::Base | Outcome::Fighter)).count();
            assert_eq!((o.shots as usize, o.hits as usize), (mine.len(), hits), "seed {} ship {i}", s.seed);
        }
    }
}

// ---- the same everywhere -------------------------------------------------------------------------
fn golden() -> Vec<Setup> {
    let mut v = vec![
        samples::setup(1, Env::Clear, &["lark"], &["lark"]),
        samples::setup(2, Env::Dust, &["bastion", "wren", "wren"], &["anselm", "dart", "tern"]),
        samples::setup(3, Env::Rocks, &["rookery", "shrike"], &["gantry", "halberd"]),
        samples::setup(4, Env::Ice, &["tern", "kestrel", "drover"], &["lark", "anvil", "wren"]),
        samples::setup(5, Env::Giant, &["halberd", "lark"], &["bastion", "shrike"]),
        samples::setup(6, Env::Wreckfield, &["lark", "wren", "dart"], &["tern", "wren", "dart"]),
    ];
    let mut raid = samples::setup(7, Env::Clear, &["anvil", "anvil", "lark"], &["wren"]);
    raid.base = Some(BaseSetup { name: "Kiln".into(), walls: 1.0, guns: vec![1.0; 4], tier: 2 });
    v.push(raid);
    v
}
#[test]
fn the_same_battle_twice_is_the_same_battle() {
    for s in golden() {
        let (a, b) = (run(&s), run(&s));
        assert!(a == b);
        // And through text, as saves and share codes send it.
        let t: Setup = serde_json::from_str(&serde_json::to_string(&s).unwrap()).unwrap();
        assert_eq!(run(&t).hash, a.hash);
        let mut other = s.clone();
        other.seed += 1;
        assert_ne!(run(&other).hash, a.hash);
    }
}
/// These numbers must be the same on Windows and Linux, and belong to one `RULES_VERSION`. `golden.txt` has a line for
/// each version, and lines already there are never changed: that is what keeps an old replay from playing out differently.
#[test]
fn golden_hashes() {
    let got = golden().iter().map(|s| format!("{:016x}", run(s).hash)).collect::<Vec<_>>().join(" ");
    let mut last = 0;
    let mut want = None;
    for l in include_str!("golden.txt").lines().filter(|l| !l.starts_with('#') && !l.trim().is_empty()) {
        let (v, h) = l.split_once(' ').expect("a version, then hashes");
        let v: u32 = v.parse().expect("a version number");
        assert_eq!(v, last + 1, "golden.txt has one line for each version, in order");
        last = v;
        want = (v == RULES_VERSION).then_some(h).or(want);
    }
    assert!(last <= RULES_VERSION, "golden.txt knows rules {last}, but RULES_VERSION is {RULES_VERSION}. It only ever goes up.");
    let next = RULES_VERSION + 1;
    match want {
        None => panic!("\nRULES_VERSION is {RULES_VERSION} and golden.txt has no line for it yet. Add this one:\n{RULES_VERSION} {got}\nthen keep a save of this version:\n  cargo test --release -p sd_core keep_saves_of_this_version -- --ignored\n"),
        Some(w) if w != got => panic!(
            "\nBattles play out differently, but RULES_VERSION is still {RULES_VERSION}. Kept replays would show another fight than the one that happened.\n\
             If the change is meant: set RULES_VERSION to {next} in core/src/battle/types.rs, leave the old lines of core/src/battle/golden.txt alone, and add this one:\n{next} {got}\n\
             then keep a save of the new version:\n  cargo test --release -p sd_core keep_saves_of_this_version -- --ignored\n\
             If it is not meant, something in core/ or data/catalog.json changed a battle by accident.\n"
        ),
        _ => {}
    }
}

// ---- what a player can see and use ----------------------------------------------------------------
/// The yard's Lark drawn around one computer.
fn around(comp: &str) -> Design {
    let mut d = Design::new("Test", "destroyer_lark");
    let h = d.hull().unwrap();
    let at = (0..h.decks.len()).flat_map(|k| (0..h.length).flat_map(move |x| (0..h.width).map(move |z| put(comp, k, x, z)))).filter(|p| d.cannot_place(p, None).is_none()).min_by_key(|p| ((2 * p.x - h.length).abs(), p.deck, p.z)).unwrap();
    d.inside.push(at);
    d.main = Some(0);
    let mut d = crate::drafting::autofill(&d, crate::drafting::Style::Balanced);
    d.orders = Orders::all(Order { movement: Move::HoldRange, target: Target::Nearest, fire: Fire::FireAll });
    d
}
#[test]
fn each_size_of_computer_shows_in_how_the_ship_moves() {
    // Metres a second of side slip, read off the recorded tracks, before anything is broken.
    let slip = |comp: &str| {
        let (mut sum, mut n) = (0.0, 0);
        for seed in 0..6 {
            let mut s = one(around(comp), lark());
            s.seed = seed;
            let r = run(&s);
            let end = r.events.iter().find(|e| matches!(e.what, What::RoomLost { .. } | What::ShipLost { .. })).map_or(r.frames.len(), |e| e.tick as usize / 3).min(r.frames.len());
            for k in 41..end {
                let (a, b) = (r.frames[k - 1].ships[0], r.frames[k].ships[0]);
                let v = (b.pos - a.pos) * 10.0;
                let bow = v3(cos(b.yaw), 0.0, sin(b.yaw));
                sum += (v - bow * v.dot(bow)).len();
                n += 1;
            }
        }
        sum / n as f32
    };
    let (s, m, l) = (slip("computer_s"), slip("computer_m"), slip("computer_l"));
    assert!(m > s * 1.5 && l > m * 1.4, "side slip, m/s: small {s:.2}, medium {m:.2}, large {l:.2}");
}
#[test]
fn light_guns_are_the_ones_to_shoot_fighters_with() {
    // The same carrier's wing against a ship with light guns, and with medium ones. Both told to shoot fighters.
    let downed = |gun: &str| {
        let mut n = 0;
        for seed in 0..4 {
            let mut d = bare(&[put("ammo_m", 1, 6, 2), put("computer_s", 0, 6, 2)], &[("top1", gun), ("top2", gun)]);
            d.orders = Orders::all(Order { movement: Move::HoldRange, target: Target::Fighters, fire: Fire::FireAll });
            let mut s = one(d, samples::get("rookery").unwrap());
            s.seed = seed;
            let r = run(&s);
            n += r.shots.iter().filter(|x| x.from == 0 && x.outcome == Outcome::Fighter).count() as i32;
            n += 5 * r.events.iter().filter(|e| matches!(e.what, What::FighterLost { .. }) && e.by == 0).count() as i32;
        }
        n
    };
    let (s, m) = (downed("gun_s"), downed("gun_m"));
    assert!(s > m, "light {s}, medium {m}");
    assert!(catalog().battle.swat > 1.0);
}
#[test]
fn plates_work_loose_late_in_a_fight() {
    let through = |t: f32| {
        let s = one(lark(), bare(&[], &[("port2", "armour_m")]));
        let mut w = run::begin(&s);
        w.t = t;
        w.ships[1].shield = [0.0; 4];
        let hp = w.ships[1].mounts[0].hp;
        poke(&mut w, 1, v3(-1.0, 0.5, -2.0), PORT, &hit(40.0, 0.0, 0.0));
        hp - w.ships[1].mounts[0].hp
    };
    let (early, late) = (through(5.0), through(100.0));
    assert!(early > late && late > 0.0, "stopped {early} early, {late} late");
}
#[test]
fn advice_can_be_taken_and_makes_a_flawed_ship_better() {
    use crate::drafting::{draft_for, Style};
    let c = catalog();
    let (mut taken, mut gain, mut n) = (0, 0.0f32, 0);
    for k in 0..14u64 {
        // A ship as someone might draw it on their second evening: too simple a computer, or half its guns forgotten.
        let mut d = draft_for(Faction::Halyard, "destroyer_lark", Style::FIGHTING[k as usize % Style::FIGHTING.len()], &[], k);
        match k % 2 {
            0 => d.inside.iter_mut().filter(|p| p.part.starts_with("computer_")).for_each(|p| p.part = "computer_s".into()),
            _ => {
                let mut left = 1;
                d.outside.retain(|o| c.outside(&o.part).is_none_or(|p| p.kind != OutsideKind::Gun) || { left -= 1; left >= 0 });
            }
        }
        d.main = None;
        let foe = draft_for(Faction::Ember, "destroyer_lark", Style::Balanced, &[], k + 50);
        let s = one(d, foe);
        let r = run(&s);
        for a in r.advice.iter().filter(|a| a.ship == s.sides[0].ships[0].id) {
            assert!(a.fix.ends_with('.') && !a.fix.contains("  "), "{}", a.fix);
            let Some(better) = follow(&r, a, &[]) else { continue };
            assert!(better.check().buildable(), "{}", a.fix);
            taken += 1;
            let score = |s: &Setup| {
                (0..6).map(|q| {
                    let mut s = s.clone();
                    s.seed = 100 + q;
                    match run(&s).outcome.verdict { Verdict::Side0 => 1.0, Verdict::Side1 => 0.0, _ => 0.5f32 }
                }).sum::<f32>() / 6.0
            };
            let mut t = s.clone();
            t.sides[0].ships[0].design = better;
            gain += score(&t) - score(&s);
            n += 1;
        }
    }
    let gain = 100.0 * gain / n as f32;
    println!("{taken} pieces of advice taken: {gain:+.0} points");
    assert!(taken >= 14 && gain > 4.0, "{taken} taken, {gain:+.1} points");
}
#[test]
fn a_shortage_of_power_names_the_generator_that_was_hit() {
    let mut seen = 0;
    for k in 0..24u64 {
        let d = |k| crate::drafting::draft_for(Faction::Halyard, ["bomber_anvil", "corvette_wren", "destroyer_shrike"][k as usize % 3], crate::drafting::Style::Balanced, &[], k);
        let mut s = one(d(k), d(k + 3));
        s.seed = k;
        let r = run(&s);
        for e in r.events.iter().filter(|e| matches!(e.what, What::PowerShort { .. })) {
            if let Some(c) = e.cause.and_then(|c| r.events.iter().find(|x| x.id == c)) {
                assert!(c.tick <= e.tick && c.ship == e.ship);
                seen += matches!(c.what, What::RoomDamaged { .. } | What::RoomLost { .. }) as i32;
            }
        }
    }
    assert!(seen > 0);
}

#[test]
fn time_out_leaves_both_sides_with_their_damage_and_no_winner() {
    // Two armed ships told to hold their fire: nobody falls, so the clock ends it.
    let quiet = || {
        let mut d = bare(&[put("ammo_m", 1, 6, 2)], &[("top1", "gun_m")]);
        d.orders = Orders::all(Order { fire: Fire::HoldFire, ..Order::default() });
        d
    };
    let mut s = one(quiet(), quiet());
    let mut worn = Condition::fresh(&s.sides[1].ships[0].design);
    worn.hull = 0.5;
    s.sides[1].ships[0].condition = Some(worn);
    let r = run(&s);
    assert!(r.outcome.verdict == Verdict::Draw && r.outcome.how == "time", "{:?} {}", r.outcome.verdict, r.outcome.how);
    assert_eq!(r.outcome.ticks, MAX_TICKS);
    assert_eq!(MAX_TICKS as f32 * DT, 120.0);
    assert_eq!(r.events.iter().filter(|e| matches!(e.what, What::TimeUp)).count(), 1);
    assert!(r.outcome.ships.iter().all(|x| x.state == ShipState::Fighting));
    assert!((r.outcome.ships[1].condition.hull - 0.5).abs() < 0.01, "what was broken stays broken");
}
#[test]
fn both_sides_destroyed_is_a_draw() {
    // Two ships that one shell would finish, muzzle to muzzle: sooner or later both fire before either falls.
    let gunner = || bare(&[put("ammo_m", 1, 6, 2)], &[("top1", "gun_l")]);
    let r = (0..400)
        .map(|seed| {
            let mut s = one(gunner(), gunner());
            s.seed = seed;
            for side in &mut s.sides {
                let mut c = Condition::fresh(&side.ships[0].design);
                c.hull = 0.01;
                side.ships[0].condition = Some(c);
            }
            run(&s)
        })
        .find(|r| r.outcome.ships.iter().all(|x| x.state == ShipState::Wreck))
        .expect("one of these ends with both gone");
    assert!(r.outcome.verdict == Verdict::Draw && r.outcome.how == "mutual", "{:?} {}", r.outcome.verdict, r.outcome.how);
    assert!(r.outcome.ticks < MAX_TICKS);
}
