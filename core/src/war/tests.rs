use super::gen::*;
use super::*;

fn small(seed: u64) -> War {
    War::new(&conquest(&ConquestSetup { size: MapSize::Small, seed, ..Default::default() }), seed, Difficulty::Journeyman)
}
fn play(w: &mut War, secs: f32) {
    let end = w.t() + secs;
    while w.t() < end && w.status == Status::Running {
        w.step(5.0);
        w.autoplay_with(standin::run);
    }
}
#[test]
fn wars_repeat_exactly_and_survive_saving() {
    let mut a = small(4);
    a.set_ai(0, Some(AiSpec::default()), Difficulty::Journeyman);
    let mut b = a.clone();
    play(&mut a, 200.0);
    play(&mut b, 90.0);
    b = War::from_save(&b.to_save().unwrap()).unwrap();
    while b.ticks < a.ticks {
        b.step(TICK);
        b.autoplay_with(standin::run);
    }
    b.last = None;
    a.last = None;
    assert_eq!(a.to_save().unwrap(), b.to_save().unwrap());
}

/// Fighting worth of everything a side has afloat, in scrap.
fn might(w: &War, side: u8) -> f32 {
    w.squads.iter().filter(|q| q.side == side).flat_map(|q| &q.ships).chain(w.bases.iter().filter(|b| b.side == side).flat_map(|b| &b.berth)).filter(|s| !s.is_hauler()).map(Ship::worth).sum()
}

// ---- a small board to try single rules on ---------------------------------------------------
fn board(j: serde_json::Value) -> War {
    let mut base = serde_json::json!({"id": "board", "name": "Board", "size": [600.0, 400.0], "sides": [{"name": "Halyard"}, {"name": "Ember", "faction": "ember"}]});
    for (k, v) in j.as_object().unwrap() {
        base[k] = v.clone();
    }
    War::new(&serde_json::from_value(base).unwrap(), 7, Difficulty::Journeyman)
}
fn sq(key: &str, side: u8, x: f32, z: f32, ships: &[&str]) -> serde_json::Value {
    let ships: Vec<_> = ships.iter().map(|s| serde_json::json!({"stock": s})).collect();
    serde_json::json!({"key": key, "side": side, "name": key, "at": [x, 0.0, z], "ships": ships})
}
fn base(key: &str, kind: &str, side: u8, x: f32, z: f32) -> serde_json::Value {
    serde_json::json!({"key": key, "name": key, "kind": kind, "side": side, "at": [x, 0.0, z], "stock": {"scrap": 5000.0, "fuel": 1500.0, "ammo": 4000.0}})
}
fn id(w: &War, k: &str) -> Id {
    w.keys[k]
}
fn squad<'a>(w: &'a War, k: &str) -> &'a Squad {
    w.squad(w.keys[k]).unwrap()
}
fn order(w: &mut War, k: &str, task: Task) -> Result<(), String> {
    let s = squad(w, k);
    let (squad, side) = (s.id, s.side);
    w.command(side, Command::Task { squad, task })
}
fn to(x: f32, z: f32) -> Task {
    Task::Go { path: vec![v3(x, 0.0, z)] }
}
fn run(w: &mut War, secs: f32) {
    for _ in 0..(secs / TICK) as u32 {
        w.step(TICK);
    }
}
fn stock(id: &str) -> Design {
    draw::stock(id).unwrap()
}
/// The waiting battle, played by the quick stand-in, with side 0 of the setup or side 1 made to win.
fn settle(w: &mut War) -> crate::battle::Record {
    let p = w.pending().expect("a battle is waiting");
    let r = standin::run(&p.setup);
    w.resolve(p.id, &r).unwrap();
    r
}

// ---- moving -----------------------------------------------------------------------------------
#[test]
fn a_squad_goes_at_the_pace_of_its_slowest_ship() {
    let mut w = board(serde_json::json!({"squads": [sq("fast", 0, 50.0, 50.0, &["wren_runner"]), sq("mixed", 0, 50.0, 200.0, &["wren_runner", "anvil_plated"]), sq("slow", 0, 50.0, 350.0, &["anvil_plated"])]}));
    for (k, z) in [("fast", 50.0), ("mixed", 200.0), ("slow", 350.0)] {
        order(&mut w, k, to(500.0, z)).unwrap();
    }
    run(&mut w, 40.0);
    let x = |k: &str| squad(&w, k).pos.x - 50.0;
    assert!((x("mixed") - x("slow")).abs() < 0.5 && x("fast") > x("mixed") * 1.5, "{} {} {}", x("fast"), x("mixed"), x("slow"));
}
#[test]
fn heavier_ships_burn_more_and_an_empty_squad_crawls_home() {
    let mut w = board(serde_json::json!({"squads": [sq("light", 0, 50.0, 50.0, &["wren_picket"]), sq("heavy", 0, 50.0, 200.0, &["bastion_town"]), sq("dry", 0, 50.0, 350.0, &["wren_picket"])]}));
    let i = w.squad_ix(id(&w, "dry")).unwrap();
    w.squads[i].ships[0].condition.fuel = 0.0;
    w.squads[i].refresh();
    for (k, z) in [("light", 50.0), ("heavy", 200.0), ("dry", 350.0)] {
        order(&mut w, k, to(500.0, z)).unwrap();
    }
    run(&mut w, 40.0);
    let burnt = |k: &str| { let q = squad(&w, k); (1.0 - q.ships[0].condition.fuel) * q.ships[0].sum.fuel / (q.pos.x - 50.0) };
    let ratio = burnt("heavy") / burnt("light");
    let mass = squad(&w, "heavy").ships[0].sum.mass / squad(&w, "light").ships[0].sum.mass;
    assert!((ratio - mass).abs() < 0.1 * mass, "burn {ratio} mass {mass}");
    let (a, b) = (squad(&w, "light").pos.x - 50.0, squad(&w, "dry").pos.x - 50.0);
    assert!((b / a - CRAWL).abs() < 0.02, "crawls at a quarter: {b} of {a}");
}
#[test]
fn rocks_slow_a_squad_unless_it_goes_over_them() {
    let mut w = board(serde_json::json!({"zones": [{"env": "rocks", "at": [300.0, 0.0, 200.0], "r": 250.0}], "squads": [sq("in", 0, 100.0, 200.0, &["wren_picket"]), sq("over", 0, 100.0, 210.0, &["wren_picket"])]}));
    let i = w.squad_ix(id(&w, "over")).unwrap();
    w.squads[i].pos.y = BANDS[2];
    order(&mut w, "in", to(500.0, 200.0)).unwrap();
    order(&mut w, "over", Task::Go { path: vec![v3(500.0, BANDS[2], 210.0)] }).unwrap();
    run(&mut w, 30.0);
    let (a, b) = (squad(&w, "in").pos.x - 100.0, squad(&w, "over").pos.x - 100.0);
    assert!((a / b - 0.6).abs() < 0.03, "{a} {b}");
}

// ---- seeing -----------------------------------------------------------------------------------
#[test]
fn dust_and_rocks_hide_and_what_was_seen_is_remembered_where_it_was() {
    let mut w = board(serde_json::json!({
        "zones": [{"env": "rocks", "at": [100.0, 0.0, 300.0], "r": 40.0}],
        "squads": [sq("eye", 0, 60.0, 100.0, &["wren_picket"]), sq("open", 1, 110.0, 100.0, &["wren_picket"]), sq("eye2", 0, 40.0, 300.0, &["wren_picket"]), sq("shy", 1, 100.0, 300.0, &["wren_picket"])]
    }));
    run(&mut w, 5.0);
    let v = w.view(0);
    assert_eq!(v.enemies.iter().map(|e| e.id).collect::<Vec<_>>(), vec![id(&w, "open")], "the one lying still among rocks is not seen from the same distance");
    let seen_at = squad(&w, "open").pos;
    order(&mut w, "open", to(560.0, 100.0)).unwrap();
    run(&mut w, 60.0);
    let v = w.view(0);
    let e = &v.enemies[0];
    assert!(!e.now && e.age > 5.0 && e.pos.dist(squad(&w, "open").pos) > 30.0 && e.pos.dist(seen_at) < 40.0, "a ghost stays where it was last seen: {e:?}");
}
#[test]
fn classes_show_only_from_close_by() {
    let mut w = board(serde_json::json!({"squads": [sq("eye", 0, 60.0, 100.0, &["wren_picket"]), sq("them", 1, 118.0, 100.0, &["lark_standard", "wren_picket"])]}));
    run(&mut w, 1.0);
    let e = w.view(0).enemies[0].clone();
    assert!(e.now && e.count == 2 && e.ships.is_empty() && e.name == "Unknown ships" && e.eta.is_some(), "{e:?}");
    let i = w.squad_ix(id(&w, "them")).unwrap();
    w.squads[i].pos.x = 90.0;
    run(&mut w, 0.5);
    let e = w.view(0).enemies[0].clone();
    assert_eq!(e.ships.iter().map(|s| s.class.as_str()).collect::<Vec<_>>(), ["destroyer", "corvette"]);
}
#[test]
fn the_fog_grid_keeps_what_was_explored() {
    let mut w = board(serde_json::json!({"bases": [base("home", "slip", 0, 40.0, 360.0)], "squads": [sq("eye", 0, 80.0, 80.0, &["wren_runner"])]}));
    order(&mut w, "eye", to(500.0, 300.0)).unwrap();
    run(&mut w, 1.0);
    let cell = |w: &War, x: f32, z: f32| { let v = w.view(0); let g = unbase64(&v.fog.cells); assert_eq!(g.len(), v.fog.w * v.fog.h); g[(z / 400.0 * FOG_H as f32) as usize * FOG_W + (x / 600.0 * FOG_W as f32) as usize] };
    assert_eq!((cell(&w, 80.0, 80.0), cell(&w, 500.0, 300.0)), (2, 0));
    run(&mut w, 240.0);
    assert_eq!((cell(&w, 80.0, 80.0), cell(&w, 500.0, 300.0)), (1, 2));
}
/// The one that matters: whatever the enemy does out of sight, the view, and so the computer's orders, stay the same.
#[test]
fn the_computer_cannot_see_hidden_things() {
    let mut a = small(11);
    a.set_ai(0, Some(AiSpec::default()), Difficulty::Foreman);
    play(&mut a, 260.0);
    a.pending = None;
    a.last = None;
    let mut b = a.clone();
    let mut changed = 0;
    let sight = b.sight_of(1);
    let seen_now: Vec<Id> = a.view(1).enemies.iter().filter(|e| e.now).map(|e| e.id).collect();
    // Everything of side 0 that side 1 cannot see right now is turned upside down.
    for q in b.squads.iter_mut().filter(|q| q.side == 0 && !seen_now.contains(&q.id)) {
        q.ships.push(Ship::new(90_000 + q.id, "Secret", stock("bastion_town")));
        q.ships.iter_mut().for_each(|s| s.condition.hull = 0.31);
        q.task = Task::Idle;
        q.name = "Hidden name".into();
        changed += 1;
    }
    for x in b.bases.iter_mut().filter(|x| x.side == 0 && sight.iter().all(|s| s.pos.dist(x.pos) > s.r)) {
        x.stock = Stock::new(9.0e5, 9.0e5, 9.0e5);
        x.walls = 0.2;
        x.queue.clear();
        x.berth.push(Ship::new(91_000 + x.id, "Secret", stock("bastion_fort")));
        changed += 1;
    }
    b.sides[0].unlocked.push("rail".into());
    b.sides[0].tokens = 9;
    b.mines.push(Mine { id: 99_999, side: 0, pos: v3(230.0, 0.0, 5.0) });
    b.drones.retain(|d| d.side == 1);
    a.drones.retain(|d| d.side == 1);
    assert!(changed >= 2, "the test has to hide something");
    assert_eq!(serde_json::to_string(&a.view(1)).unwrap(), serde_json::to_string(&b.view(1)).unwrap());
    let mut mind = a.sides[1].ai.clone().unwrap();
    let mut twin = b.sides[1].ai.clone().unwrap();
    assert_eq!(mind.think(&a.view(1)), twin.think(&b.view(1)));
    let s = serde_json::to_string(&b.view(1)).unwrap();
    assert!(!s.contains("Secret") && !s.contains("Hidden name"));
}
#[test]
fn difficulty_changes_thinking_and_stock_but_not_sight() {
    let spec = conquest(&ConquestSetup { size: MapSize::Small, seed: 3, ..Default::default() });
    let (a, b) = (War::new(&spec, 3, Difficulty::Apprentice), War::new(&spec, 3, Difficulty::Foreman));
    assert_eq!(a.sight_of(1), b.sight_of(1));
    assert_eq!(a.squads.iter().map(|q| q.ships.clone()).collect::<Vec<_>>(), b.squads.iter().map(|q| q.ships.clone()).collect::<Vec<_>>());
    let scrap = |w: &War, s: u8| w.bases.iter().find(|b| b.side == s).unwrap().stock.scrap;
    assert!(scrap(&a, 1) < scrap(&b, 1) && scrap(&a, 0) == scrap(&b, 0));
}

// ---- meeting ----------------------------------------------------------------------------------
#[test]
fn contact_makes_a_battle_with_conditions_and_surroundings_and_stops_the_clock() {
    let mut w = board(serde_json::json!({"zones": [{"env": "ice", "at": [200.0, 0.0, 200.0], "r": 60.0}], "squads": [sq("us", 0, 190.0, 200.0, &["lark_standard"]), sq("them", 1, 206.0, 200.0, &["wren_picket"])]}));
    let i = w.squad_ix(id(&w, "us")).unwrap();
    w.squads[i].ships[0].condition.hull = 0.5;
    order(&mut w, "us", to(206.0, 200.0)).unwrap();
    run(&mut w, 20.0);
    let p = w.pending().unwrap();
    assert_eq!((p.setup.env, p.setup.ambush, p.setup.base.is_none()), (Env::Ice, None, true));
    assert_eq!(p.setup.sides[0].ships[0].condition.as_ref().unwrap().hull, 0.5);
    let t = w.t();
    run(&mut w, 5.0);
    assert_eq!(w.t(), t, "time waits for the battle");
    assert!(w.view(0).battle.is_some() && w.view(1).battle.is_some());
}
#[test]
fn waiting_unseen_in_dust_is_an_ambush() {
    let mut w = board(serde_json::json!({"zones": [{"env": "dust", "at": [300.0, 0.0, 200.0], "r": 90.0}], "squads": [sq("us", 0, 300.0, 200.0, &["lark_standard"]), sq("them", 1, 420.0, 200.0, &["shrike_hunter"])]}));
    order(&mut w, "us", Task::Ambush).unwrap();
    run(&mut w, 5.0);
    order(&mut w, "them", to(180.0, 200.0)).unwrap();
    run(&mut w, 200.0);
    let p = w.pending().unwrap();
    assert_eq!((p.setup.ambush, p.setup.env), (Some(0), Env::Dust));
    let mut w = board(serde_json::json!({"squads": [sq("us", 0, 300.0, 200.0, &["lark_standard"])]}));
    assert!(order(&mut w, "us", Task::Ambush).unwrap_err().contains("nowhere to hide"));
}
#[test]
fn a_raid_brings_the_base_and_the_ships_in_its_dock() {
    let mut g = sq("guard", 1, 300.0, 200.0, &["wren_picket"]);
    g["dock"] = "target".into();
    let mut w = board(serde_json::json!({"bases": [base("home", "slip", 0, 60.0, 200.0), base("target", "yard", 1, 300.0, 200.0)], "squads": [sq("us", 0, 270.0, 200.0, &["anvil_drop", "lark_standard"]), g]}));
    let b = id(&w, "target");
    run(&mut w, 1.0);
    order(&mut w, "us", Task::Raid { base: b }).unwrap();
    run(&mut w, 60.0);
    let p = w.pending().unwrap();
    assert_eq!((p.base, p.sides, p.setup.sides[1].ships.len()), (Some(b), [0, 1], 1));
    assert_eq!((p.setup.base.as_ref().unwrap().tier, p.setup.base.as_ref().unwrap().guns.len()), (2, 4));
}
/// A mission's raiders go again when there is something to fight, and go home when they are spent. They never just stand there.
#[test]
fn raiders_go_again_and_then_go_home() {
    let start = |ammo: f32| {
        let mut r = sq("raid", 1, 300.0, 200.0, &["wren_picket"]);
        r["locked"] = true.into();
        r["task"] = serde_json::json!({"k": "raid", "base": "home"});
        let mut w = board(serde_json::json!({"bases": [base("home", "slip", 0, 60.0, 200.0)], "squads": [r]}));
        w.set_ai(1, Some(AiSpec { stance: Stance::Hold, ..Default::default() }), Difficulty::Journeyman);
        let i = w.squad_ix(id(&w, "raid")).unwrap();
        w.squads[i].task = Task::Idle;
        w.squads[i].ships[0].condition.ammo = ammo;
        w.squads[i].refresh();
        w
    };
    let mut w = start(1.0);
    run(&mut w, 30.0);
    assert_eq!(squad(&w, "raid").task, Task::Idle, "it waits a little first");
    run(&mut w, 15.0);
    assert!(matches!(squad(&w, "raid").task, Task::Raid { .. }));
    let mut w = start(0.0);
    run(&mut w, 60.0);
    assert!(w.squad(id(&w, "raid")).is_none(), "nothing left to shoot, and it is where it came in");
}
/// Whoever thinks second sees what the first has just done, so the sides take turns at being first.
#[test]
fn neither_side_always_moves_first() {
    // The same map with the two places exchanged: over many wars the first place must not be worth much.
    let mut won = [0, 0];
    for seed in 1..=24 {
        let mut w = small(seed);
        w.set_ai(0, Some(AiSpec::default()), Difficulty::Journeyman);
        play(&mut w, 5400.0);
        match w.status {
            Status::Won => won[0] += 1,
            Status::Lost => won[1] += 1,
            _ => {}
        }
    }
    assert!(won[0] >= 5 && won[1] >= 5, "{won:?}");
}
#[test]
fn an_escort_takes_the_fight_for_its_hauler() {
    let mut w = board(serde_json::json!({"squads": [sq("mule", 0, 200.0, 200.0, &["mule_pack"]), sq("guard", 0, 200.0, 212.0, &["lark_standard"]), sq("wolf", 1, 230.0, 200.0, &["wren_cutter"])]}));
    let (m, g) = (id(&w, "mule"), id(&w, "guard"));
    order(&mut w, "guard", Task::Escort { squad: m }).unwrap();
    run(&mut w, 1.0);
    order(&mut w, "wolf", Task::Attack { squad: m }).unwrap();
    run(&mut w, 60.0);
    assert_eq!(w.pending().unwrap().squads[0], vec![g]);
}
#[test]
fn a_missions_own_escort_goes_to_refuel_and_comes_back() {
    let mut w = board(serde_json::json!({"bases": [base("home", "slip", 0, 60.0, 200.0)], "squads": [sq("mule", 0, 200.0, 200.0, &["mule_pack"]),
        {"key": "guard", "side": 0, "name": "Guard", "at": [190.0, 0.0, 200.0], "ships": [{"stock": "wren_picket"}], "fuel": 0.2, "locked": true, "task": {"k": "escort", "squad": "mule"}}]}));
    let mut been = false;
    for _ in 0..200 {
        run(&mut w, 1.0);
        been |= squad(&w, "guard").docked.is_some();
    }
    assert!(been, "gone for fuel");
    let g = squad(&w, "guard");
    assert!(g.docked.is_none() && g.fuel > 0.5 && g.pos.dist(squad(&w, "mule").pos) < 12.0, "and back: {:?} fuel {}", g.pos, g.fuel);
}
#[test]
fn mines_hurt_but_never_kill() {
    let mut w = board(serde_json::json!({"squads": [sq("them", 1, 100.0, 200.0, &["wren_picket"])]}));
    for i in 0..12 {
        w.mines.push(Mine { id: 500 + i, side: 0, pos: v3(140.0, 0.0, 195.0 + i as f32) });
    }
    order(&mut w, "them", to(200.0, 200.0)).unwrap();
    run(&mut w, 60.0);
    let h = squad(&w, "them").ships[0].condition.hull;
    assert!(w.mines.is_empty() && h > 0.0 && h < 0.5, "hull {h}");
}

// ---- after a battle ---------------------------------------------------------------------------
fn clash() -> War {
    let mut w = board(serde_json::json!({"bases": [base("home", "slip", 0, 60.0, 200.0), base("far", "slip", 1, 540.0, 200.0)],
        "squads": [sq("us", 0, 290.0, 200.0, &["bastion_town", "lark_standard"]), sq("them", 1, 310.0, 200.0, &["wren_racks", "wren_picket"])]}));
    w.sides[0].tokens = 2;
    order(&mut w, "us", to(310.0, 200.0)).unwrap();
    run(&mut w, 10.0);
    w
}
#[test]
fn a_battle_leaves_wrecks_knowledge_conditions_and_a_breather() {
    let mut w = clash();
    let r = settle(&mut w);
    assert_eq!(w.wrecks.len(), 2, "both corvettes are gone");
    assert!(!w.keys.is_empty() && w.squad(id(&w, "them")).is_none());
    let us = squad(&w, "us");
    let x = r.outcome.ships.iter().find(|s| s.id == us.ships[0].id).unwrap();
    assert!((us.ships[0].condition.hull - x.condition.hull).abs() < 1e-6 && us.safe_until > w.t());
    // Only parts whose rooms lived are in the wreck.
    for k in &w.wrecks {
        let d = k.blueprint.as_ref().unwrap();
        let c = r.outcome.ships.iter().find(|s| s.side == 1 && r.setup.sides[1].ships.iter().any(|q| q.id == s.id && q.name == k.name)).unwrap();
        let alive = c.condition.rooms.iter().chain(&c.condition.mounts).filter(|v| **v > 0.35).count() as i32;
        assert_eq!(k.stock.parts.values().sum::<i32>() + k.computer.is_some() as i32, alive, "{}", d.name);
    }
    assert_eq!(w.sides[0].known.len(), 2);
    assert_eq!(w.sides[0].tally.kills, 2);
}
#[test]
fn the_first_result_is_the_one_that_counts() {
    let mut w = clash();
    let p = w.pending().unwrap();
    let r = standin::run(&p.setup);
    w.resolve(p.id, &r).unwrap();
    assert!(w.resolve(p.id, &r).is_err());
    let mut other = r.clone();
    other.setup.seed ^= 1;
    assert!(w.resolve(p.id, &other).is_err());
    // Loading the save does not open it again.
    let mut s = War::from_save(&w.to_save().unwrap()).unwrap();
    let mut out = r.clone();
    out.setup.withdraw = vec![crate::battle::Withdraw { tick: 100, side: 0 }];
    assert!(s.resolve(p.id, &out).is_err());
    // Before the map moves on, a withdrawal ordered while watching is accepted, once.
    w.resolve(p.id, &out).unwrap();
    run(&mut w, 1.0);
    assert!(w.resolve(p.id, &out).is_err());
    // A result for some other battle is not.
    let mut w = clash();
    let id = w.pending().unwrap().id;
    assert!(w.resolve(id, &other).is_err());
}
#[test]
fn a_redraft_token_buys_one_fresh_start_and_costs_a_token() {
    let mut w = clash();
    let before = w.pending().unwrap();
    settle(&mut w);
    assert_eq!(w.view(0).redraft, Some(before.id));
    w.command(0, Command::Redraft { battle: before.id }).unwrap();
    let again = w.pending().unwrap();
    assert!(again.setup.seed != before.setup.seed && again.setup.sides == before.setup.sides && w.sides[0].tokens == 1 && w.wrecks.is_empty());
    settle(&mut w);
    assert!(w.command(0, Command::Redraft { battle: again.id }).unwrap_err().contains("already"));
    assert_eq!(w.sides[0].tokens, 1);
}
#[test]
fn salvage_brings_parts_drawings_and_what_the_computer_knew() {
    let mut w = board(serde_json::json!({"bases": [base("home", "slip", 0, 60.0, 200.0)], "squads": [sq("mule", 0, 90.0, 200.0, &["mule_pack"]), sq("dog", 0, 90.0, 220.0, &["wren_picket"])],
        "wrecks": [{"key": "w", "name": "Old Sort", "at": [120.0, 0.0, 200.0], "stock": {"scrap": 100.0, "parts": {"rail_m": 1}}, "ship": {"stock": "shrike_lance"}, "computer": ["computer_m", ["thrifty"]]}]}));
    run(&mut w, 1.0);
    let k = id(&w, "w");
    assert!(order(&mut w, "dog", Task::Salvage { wreck: k }).is_err(), "only haulers can");
    let had = w.bases[0].stock.clone();
    order(&mut w, "mule", Task::Salvage { wreck: k }).unwrap();
    run(&mut w, 120.0);
    let s = &w.bases[0].stock;
    assert_eq!((s.count("rail_m") - had.count("rail_m"), w.wrecks.len(), w.sides[0].tally.salvaged), (1, 0, 1));
    assert_eq!(w.sides[0].computers, vec![("computer_m".to_string(), vec![Trait::Thrifty])]);
    assert!(w.sides[0].unlocked.contains(&"shrike".to_string()) && w.sides[0].known.iter().any(|k| k.salvaged), "a wreck shows how it was built");
}

// ---- bases ------------------------------------------------------------------------------------
fn yard() -> War {
    let mut q = sq("us", 0, 60.0, 200.0, &["lark_standard"]);
    q["dock"] = "home".into();
    board(serde_json::json!({"bases": [base("home", "slip", 0, 60.0, 200.0), base("tank", "depot", 0, 60.0, 60.0)], "squads": [q]}))
}
#[test]
fn building_uses_the_shelf_first_and_scrap_for_the_rest() {
    let mut w = yard();
    let b = id(&w, "home");
    let d = stock("wren_picket");
    let bare = w.quote(0, b, &d, None).unwrap();
    assert!((bare.scrap - d.check().stats.scrap as f32).abs() < 1.0 && bare.from_stock.is_empty());
    let part = d.outside[0].part.clone();
    w.bases[0].stock.add_part(&part, 1);
    let q = w.quote(0, b, &d, None).unwrap();
    assert!((bare.scrap - q.scrap - part_scrap(&part)).abs() < 0.01 && q.seconds < bare.seconds);
    let had = w.bases[0].stock.scrap;
    w.command(0, Command::Build { base: b, design: d.clone(), name: "New Broom".into() }).unwrap();
    assert!((had - w.bases[0].stock.scrap - q.scrap).abs() < 0.01 && w.bases[0].stock.count(&part) == 0);
    // Cancelling gives everything back.
    w.command(0, Command::CancelBuild { base: b, index: 0 }).unwrap();
    assert!((had - w.bases[0].stock.scrap).abs() < 0.01 && w.bases[0].stock.count(&part) == 1);
    w.command(0, Command::Build { base: b, design: d, name: "New Broom".into() }).unwrap();
    run(&mut w, q.seconds + 1.0);
    assert_eq!(w.bases[0].berth[0].name, "New Broom");
}
#[test]
fn a_base_builds_only_what_it_can_and_knows() {
    let mut w = yard();
    let (b, tank) = (id(&w, "home"), id(&w, "tank"));
    assert!(w.quote(0, tank, &stock("wren_picket"), None).unwrap_err().contains("depot"));
    assert!(w.quote(0, b, &stock("bastion_town"), None).unwrap_err().contains("yard"));
    assert!(w.quote(0, b, &stock("dart_twin"), None).unwrap_err().contains("drawings"));
    w.sides[0].unlocked.push("dart".into());
    assert!(w.quote(0, b, &stock("dart_twin"), None).is_ok());
    let mut d = stock("wren_picket");
    d.inside.clear();
    assert!(w.quote(0, b, &d, None).is_err(), "a ship without a computer is not built");
    w.bases[0].stock.scrap = 10.0;
    assert!(w.command(0, Command::Build { base: b, design: stock("wren_picket"), name: String::new() }).unwrap_err().contains("scrap"));
    assert!(w.command(1, Command::Build { base: b, design: stock("wren_picket"), name: String::new() }).is_err(), "not the other side's base");
}
#[test]
fn a_refit_costs_time_and_the_difference_and_gives_the_old_parts_back() {
    let mut w = yard();
    let (b, s) = (id(&w, "home"), squad(&w, "us").ships[0].clone());
    let same = w.quote(0, b, &s.design, Some(s.id)).unwrap();
    assert!(same.scrap == 0.0 && same.back.is_empty());
    let mut d = s.design.clone();
    let gone = d.outside.pop().unwrap();
    let q = w.quote(0, b, &d, Some(s.id)).unwrap();
    assert_eq!((q.scrap, q.back.get(&gone.part).copied()), (0.0, Some(1)));
    let i = w.squad_ix(id(&w, "us")).unwrap();
    w.squads[i].ships[0].condition.hull = 0.99;
    let had = w.bases[0].stock.count(&gone.part);
    w.command(0, Command::Refit { base: b, ship: s.id, design: d.clone() }).unwrap();
    assert!(order(&mut w, "us", to(200.0, 200.0)).unwrap_err().contains("refit"));
    run(&mut w, q.seconds + 1.0);
    assert_eq!((w.bases[0].stock.count(&gone.part) - had, &squad(&w, "us").ships[0].design), (1, &d));
    assert!(w.quote(0, b, &stock("wren_picket"), Some(s.id)).unwrap_err().contains("hull"));
    assert!(order(&mut w, "us", to(200.0, 200.0)).is_ok());
}
#[test]
fn a_dock_mends_fuels_and_loads_out_of_its_stock() {
    let mut w = yard();
    let i = w.squad_ix(id(&w, "us")).unwrap();
    let c = &mut w.squads[i].ships[0].condition;
    (c.hull, c.fuel, c.ammo) = (0.5, 0.1, 0.1);
    c.rooms[0] = 0.0;
    let had = w.bases[0].stock.clone();
    run(&mut w, 10.0);
    let mid = squad(&w, "us").ships[0].condition.clone();
    assert!(mid.fuel > 0.1 && mid.fuel < 1.0, "it takes time");
    run(&mut w, 110.0);
    let c = &squad(&w, "us").ships[0].condition;
    assert!(c.hull == 1.0 && c.fuel == 1.0 && c.ammo == 1.0 && c.rooms[0] == 1.0, "{c:?}");
    assert!(w.bases[0].stock.fuel < had.fuel + 120.0 * 2.0 && w.bases[0].stock.scrap < had.scrap + 120.0 * 4.0);
}
#[test]
fn walls_and_guns_grow_back_slowly_after_the_shooting_stops() {
    let mut w = yard();
    w.bases[0].walls = 0.0;
    w.bases[0].guns = vec![0.0; 3];
    w.bases[0].raided = w.t();
    run(&mut w, 100.0);
    assert_eq!(w.bases[0].walls, 0.0);
    run(&mut w, 470.0);
    assert!((w.bases[0].walls - 0.5).abs() < 0.01, "{}", w.bases[0].walls);
}
fn prize(walls: f32, guard: bool) -> War {
    let mut t = base("prize", "slip", 1, 200.0, 200.0);
    t["walls"] = walls.into();
    let mut g = sq("guard", 1, 200.0, 200.0, &["wren_picket"]);
    g["dock"] = "prize".into();
    let mut squads = vec![sq("mule", 0, 190.0, 200.0, &["mule_pack"]), sq("dog", 0, 60.0, 60.0, &["wren_picket"])];
    if guard {
        squads.push(g);
    }
    let mut w = board(serde_json::json!({"bases": [base("home", "slip", 0, 60.0, 60.0), t, base("other", "depot", 1, 560.0, 380.0)], "squads": squads}));
    run(&mut w, 0.5);
    w
}
#[test]
fn a_hauler_takes_an_open_base_in_twenty_seconds_with_all_it_holds() {
    let mut w = prize(0.0, false);
    let b = id(&w, "prize");
    assert!(order(&mut w, "dog", Task::Capture { base: b }).is_err(), "warships cannot");
    let scrap = w.base(b).unwrap().stock.scrap;
    order(&mut w, "mule", Task::Capture { base: b }).unwrap();
    run(&mut w, 15.0);
    assert_eq!(w.base(b).unwrap().side, 1);
    run(&mut w, 10.0);
    let x = w.base(b).unwrap();
    assert!(x.side == 0 && x.stock.scrap >= scrap && x.walls >= 0.3);
}
#[test]
fn walls_guards_or_a_dead_computer_stop_a_capture() {
    for (mut w, why) in [(prize(0.8, false), "walls"), (prize(0.0, true), "warships"), ({
        let mut w = prize(0.0, false);
        let i = w.squad_ix(id(&w, "mule")).unwrap();
        w.squads[i].ships[0].condition.rooms.iter_mut().for_each(|r| *r = 0.0);
        w.squads[i].refresh();
        w
    }, "computer")] {
        let b = id(&w, "prize");
        order(&mut w, "mule", Task::Capture { base: b }).unwrap();
        run(&mut w, 60.0);
        assert_eq!(w.base(b).unwrap().side, 1, "{why}");
        assert!(w.sides[0].notices.iter().any(|n| n.text.contains(why)), "says so: {why}");
    }
}
#[test]
fn an_open_base_under_guns_builds_nothing() {
    let mut w = prize(0.0, false);
    let i = w.base_ix(id(&w, "prize")).unwrap();
    w.start_build(i, stock("wren_picket"), String::new()).unwrap();
    let left = w.bases[i].queue[0].left;
    let q = w.squad_ix(id(&w, "dog")).unwrap();
    w.squads[q].pos = w.bases[i].pos + v3(20.0, 0.0, 0.0);
    run(&mut w, 5.0);
    assert!(w.bases[i].queue[0].left == left && w.view(1).bases.iter().any(|b| b.besieged));
    w.squads[q].pos = v3(60.0, 0.0, 60.0);
    run(&mut w, 5.0);
    assert!(w.bases[i].queue[0].left < left);
}
#[test]
fn nobody_is_ever_stuck() {
    // A last base with nothing left finds scrap for a corvette and a hauler.
    let mut w = board(serde_json::json!({"bases": [base("home", "slip", 0, 60.0, 200.0), base("far", "slip", 1, 540.0, 200.0)]}));
    w.bases[0].stock = Stock::default();
    run(&mut w, 200.0);
    assert!(w.bases[0].stock.scrap > 1150.0, "{}", w.bases[0].stock.scrap);
    // With no base at all there is a lifeboat, and nobody may touch it.
    w.hand_over(0, 1);
    run(&mut w, 5.0);
    let l = w.bases.iter().find(|b| b.side == 0).unwrap().clone();
    assert_eq!(l.kind, BaseKind::Lifeboat);
    w.command(0, Command::Build { base: l.id, design: stock("wren_picket"), name: String::new() }).unwrap();
    assert!(w.quote(0, l.id, &stock("lark_standard"), None).is_err());
    run(&mut w, 60.0);
    assert_eq!(w.bases.iter().find(|b| b.side == 0).unwrap().berth.len(), 1);
    // A depot is a base, but it cannot build, so the lifeboat stays.
    let id = w.id();
    let mut d = w.bases[0].clone();
    (d.id, d.kind, d.side) = (id, BaseKind::Depot, 1);
    w.bases.push(d);
    let k = w.base_ix(id).unwrap();
    w.hand_over(k, 0);
    run(&mut w, 5.0);
    assert!(w.bases.iter().any(|b| b.kind == BaseKind::Lifeboat));
    // It is put away when a slip is taken again, and its ships come ashore.
    w.hand_over(0, 0);
    assert!(w.bases.iter().all(|b| b.kind != BaseKind::Lifeboat) && w.bases[0].berth.len() == 1);
}
#[test]
fn squads_are_formed_in_dock_and_have_limits() {
    let mut w = yard();
    let b = id(&w, "home");
    for k in 0..8 {
        let s = Ship::new(700 + k, &format!("S{k}"), stock("wren_picket"));
        w.bases[0].berth.push(s);
    }
    assert!(w.command(0, Command::FormSquad { base: b, ships: (700..707).collect(), name: String::new(), into: None }).unwrap_err().contains("six"));
    w.command(0, Command::FormSquad { base: b, ships: vec![700, 701], name: "Pair".into(), into: None }).unwrap();
    let us = id(&w, "us");
    w.command(0, Command::FormSquad { base: b, ships: vec![700, 702], name: String::new(), into: Some(us) }).unwrap();
    assert_eq!((squad(&w, "us").ships.len(), w.bases[0].berth.len(), w.squads.len()), (3, 5, 2));
    for k in 703..706 {
        w.command(0, Command::FormSquad { base: b, ships: vec![k], name: String::new(), into: None }).unwrap();
    }
    assert!(w.command(0, Command::FormSquad { base: b, ships: vec![706], name: String::new(), into: None }).unwrap_err().contains("Five squads"));
}
#[test]
fn a_haul_route_moves_stock_until_told_otherwise() {
    let mut w = yard();
    let (a, b) = (id(&w, "tank"), id(&w, "home"));
    let mut m = Ship::new(800, "Mule", stock("mule_pack"));
    m.condition.fuel = 1.0;
    w.bases[0].berth.push(m);
    w.command(0, Command::FormSquad { base: b, ships: vec![800], name: "Mules".into(), into: None }).unwrap();
    w.bases[0].stock.fuel = 0.0;
    let q = w.squads.last().unwrap().id;
    w.command(0, Command::Task { squad: q, task: Task::Haul { from: a, to: b, repeat: true } }).unwrap();
    let had = w.bases[1].stock.fuel;
    run(&mut w, 400.0);
    assert!(had > 1000.0 && w.bases[0].stock.fuel > 900.0, "its own pumps would have reached about 400: {}", w.bases[0].stock.fuel);
    assert!(matches!(w.squad(q).unwrap().task, Task::Haul { .. }));
}

/// A depot with this much fuel and ammo, a yard with little, a hauler squad on a standing route, and maybe jobs at the yard.
fn route(fuel: f32, ammo: f32, jobs: &[(&str, f32)]) -> War {
    let (mut depot, mut yard) = (base("depot", "depot", 0, 100.0, 200.0), base("yard", "yard", 0, 200.0, 200.0));
    depot["stock"] = serde_json::json!({"scrap": 0.0, "fuel": fuel, "ammo": ammo});
    yard["stock"] = serde_json::json!({"scrap": 5000.0, "fuel": 100.0, "ammo": 100.0});
    (depot["dry"], yard["dry"]) = (true.into(), true.into());
    let jobs: Vec<_> = jobs.iter().map(|(item, n)| serde_json::json!({"id": item, "text": item, "shown": true, "goal": {"k": "supply", "base": "yard", "item": item, "amount": n}})).collect();
    let mut w = board(serde_json::json!({"bases": [depot, yard], "squads": [docked(sq("mules", 0, 100.0, 200.0, &["mule_pack", "mule_pack"]), "depot")], "objectives": jobs}));
    run(&mut w, 1.0);
    let task = Task::Haul { from: id(&w, "depot"), to: id(&w, "yard"), repeat: true };
    order(&mut w, "mules", task).unwrap();
    w
}
fn has(w: &War, k: &str, item: &str) -> f32 {
    w.base(id(w, k)).unwrap().stock.item(item)
}
fn told(w: &War, words: &str) -> usize {
    w.sides[0].notices.iter().filter(|n| n.text.contains(words)).count()
}
#[test]
fn a_standing_order_brings_what_the_job_asks_for_and_then_stops() {
    let mut w = route(4000.0, 2000.0, &[("fuel", 2500.0)]);
    run(&mut w, 600.0);
    assert!((2500.0..2540.0).contains(&has(&w, "yard", "fuel")), "{}", has(&w, "yard", "fuel"));
    assert_eq!(has(&w, "yard", "ammo"), 100.0, "nobody asked for ammo");
    assert!(matches!(squad(&w, "mules").task, Task::Dock { .. }));
    assert_eq!(told(&w, "has everything it was waiting for. mules is free"), 1);
}
#[test]
fn a_standing_order_leaves_the_depot_its_own_and_says_why_it_waits() {
    let mut w = route(1200.0, 1000.0, &[("fuel", 2500.0)]);
    run(&mut w, 900.0);
    // The haulers' own tanks are filled there too.
    assert!((KEEP.0 - 220.0..=KEEP.0).contains(&has(&w, "depot", "fuel")), "{}", has(&w, "depot", "fuel"));
    assert!(told(&w, "depot has no more fuel to spare for yard. It makes none.") >= 1 && told(&w, "no more fuel") <= 2, "said, but not over and over");
    let q = w.view(0).squads[0].clone();
    assert!(q.waiting && q.doing.starts_with("Waiting at depot"), "{}", q.doing);
    let i = w.base_ix(id(&w, "depot")).unwrap();
    w.bases[i].stock.fuel += 1500.0;
    run(&mut w, 60.0);
    assert!(has(&w, "yard", "fuel") > 1500.0, "it goes on by itself: {}", has(&w, "yard", "fuel"));
}
#[test]
fn a_standing_order_without_a_job_fills_the_tanks_and_no_further() {
    let mut w = route(4000.0, 9000.0, &[]);
    run(&mut w, 1200.0);
    // As far as pumps would, or level with the depot if that is more.
    assert!(has(&w, "yard", "fuel") >= BRIM.0 * 0.9 && has(&w, "yard", "ammo") >= BRIM.1 * 0.9);
    assert!(has(&w, "depot", "fuel") >= KEEP.0 && has(&w, "depot", "ammo") >= KEEP.1);
    let mut w = route(700.0, 1500.0, &[]);
    run(&mut w, 600.0);
    assert!(has(&w, "depot", "fuel") <= 400.0 && has(&w, "depot", "fuel") > KEEP.0 - 220.0, "{}", has(&w, "depot", "fuel"));
    assert_eq!(told(&w, "has nothing to bring to yard now"), 1);
}
#[test]
fn a_base_with_a_job_of_its_own_gives_nothing_away() {
    let mut w = route(100.0, 100.0, &[("fuel", 2500.0)]);
    let (d, y) = (id(&w, "depot"), id(&w, "yard"));
    let i = w.base_ix(y).unwrap();
    w.bases[i].stock.fuel = 2000.0;
    order(&mut w, "mules", Task::Haul { from: y, to: d, repeat: true }).unwrap();
    run(&mut w, 200.0);
    assert!(has(&w, "yard", "fuel") > 1750.0, "but for the haulers' own tanks: {}", has(&w, "yard", "fuel"));
}
#[test]
fn one_load_for_a_job_is_what_the_job_wants() {
    let mut w = route(4000.0, 4000.0, &[("fuel", 500.0)]);
    let task = Task::Haul { from: id(&w, "depot"), to: id(&w, "yard"), repeat: false };
    order(&mut w, "mules", task).unwrap();
    run(&mut w, 120.0);
    assert!((500.0..502.0).contains(&has(&w, "yard", "fuel")), "{}", has(&w, "yard", "fuel"));
    assert!(matches!(squad(&w, "mules").task, Task::Dock { .. }));
}

// ---- missions ---------------------------------------------------------------------------------
fn refs(v: &serde_json::Value, f: &mut dyn FnMut(&str, &serde_json::Value)) {
    match v {
        serde_json::Value::Object(m) => m.iter().for_each(|(k, v)| { f(k, v); refs(v, f) }),
        serde_json::Value::Array(a) => a.iter().for_each(|v| refs(v, f)),
        _ => {}
    }
}
#[test]
fn every_name_in_every_mission_exists() {
    let cast: Vec<&str> = campaign::book().cast.iter().map(|p| p.id.as_str()).collect();
    let c = catalog();
    let keys: BTreeSet<&str> = c.hulls.iter().filter_map(|h| h.unlock.as_deref()).chain(c.inside.iter().filter_map(|p| p.unlock.as_deref())).chain(c.outside.iter().filter_map(|p| p.unlock.as_deref())).collect();
    let mut given: BTreeSet<String> = BTreeSet::new();
    assert_eq!(campaign::missions().len(), 12);
    let ways: [&[&str]; 3] = [&[], &["shared"], &["cut"]];
    for (n, m, way) in campaign::missions().iter().enumerate().flat_map(|(n, m)| ways.iter().map(move |w| (n, m, w))) {
        let flags: BTreeMap<String, i32> = way.iter().map(|f| (f.to_string(), 1)).collect();
        let m = &m.after(&flags);
        let w = War::with_past(m, 1, Difficulty::Journeyman, Past { flags, ..Default::default() });
        let trig: Vec<&str> = m.triggers.iter().map(|t| t.id.as_str()).collect();
        assert_eq!(trig.iter().collect::<BTreeSet<_>>().len(), trig.len(), "{}: two triggers with one name", m.id);
        let known = |k: &str| m.squads.iter().any(|s| s.key == k) || m.bases.iter().any(|b| b.key == k) || m.wrecks.iter().any(|w| w.key == k);
        refs(&serde_json::to_value(m).unwrap(), &mut |k, v| {
            let Some(s) = v.as_str() else { return };
            let ok = match k {
                "who" => cast.contains(&s),
                "squad" | "base" | "wreck" | "dock" => known(s),
                "trigger" => trig.contains(&s),
                "part" => c.inside(s).is_some() || c.outside(s).is_some(),
                "stock" => draw::stock(s).is_some(),
                "hull" => s.is_empty() || c.hull(s).is_some(),
                _ => true,
            };
            assert!(ok, "{}: {k} \"{s}\" is not known", m.id);
        });
        for o in &m.objectives {
            assert!(!o.text.is_empty() && w.objectives.iter().any(|x| x.id == o.id));
        }
        for t in &m.triggers {
            for a in &t.then {
                match a {
                    Act::Goal { id, .. } => assert!(m.objectives.iter().any(|o| o.id == *id), "{}: goal {id}", m.id),
                    Act::Ask { choice } => assert!(m.choices.iter().any(|c| c.id == *choice), "{}: choice {choice}", m.id),
                    Act::Unlock { key } => { given.insert(key.clone()); }
                    _ => {}
                }
            }
        }
        for b in &m.bases {
            b.stock.parts.keys().for_each(|p| assert!(c.inside(p).is_some() || c.outside(p).is_some(), "{}: part {p}", m.id));
        }
        given.extend(m.rewards.iter().cloned());
        assert!(m.triggers.iter().any(|t| t.then.contains(&Act::Win)) && m.triggers.iter().any(|t| t.then.iter().any(|a| matches!(a, Act::Lose { .. }))), "{}: can be won and lost", m.id);
        assert!(m.squads.iter().filter(|s| s.side == 0 && s.present && !s.locked).count() <= MAX_SQUADS && m.minutes >= 10 && m.minutes < m.minutes_to && m.minutes_to <= 180, "mission {}", n + 1);
        assert!(!m.brief.is_empty() && !m.debrief.is_empty() && !m.teaches.is_empty());
    }
    let missing: Vec<_> = keys.iter().filter(|k| !given.contains(**k)).collect();
    assert!(missing.is_empty(), "nobody ever finds {missing:?}");
    assert!(given.iter().all(|k| keys.contains(k.as_str())), "{given:?}");
}
#[test]
fn the_first_ship_has_a_gun_that_cannot_be_fed_and_moving_the_store_mends_it() {
    let w = War::new(&campaign::mission("clocking_off").unwrap(), 1, Difficulty::Journeyman);
    let s = w.squads.iter().filter(|q| q.side == 0).flat_map(|q| &q.ships).find(|s| ai::feed_guns(&s.design).is_some()).expect("a ship with a hungry gun");
    let st = s.design.check().stats;
    assert!(st.ammo_total > 0.0 && st.ammo_fed < st.ammo_total);
    let fixed = ai::feed_guns(&s.design).unwrap();
    let after = fixed.check().stats;
    assert!(after.ammo_fed == after.ammo_total && ai::feed_guns(&fixed).is_none() && fixed.check().buildable());
    assert_eq!(fixed.inside.len(), s.design.inside.len());
}
#[test]
fn the_first_mission_can_be_won_and_fights_within_three_minutes() {
    let mut w = War::new(&campaign::mission("clocking_off").unwrap(), 2, Difficulty::Journeyman);
    w.set_ai(0, Some(AiSpec::default()), Difficulty::Journeyman);
    let mut first = None;
    while w.status == Status::Running && w.t() < 900.0 {
        w.step(1.0);
        if w.pending.is_some() {
            first = first.or(Some(w.t()));
            w.autoplay();
        }
    }
    assert_eq!(w.status, Status::Won, "{}", w.why);
    assert!(first.unwrap() < 180.0);
}
#[test]
fn triggers_objectives_and_choices_work() {
    let mut w = board(serde_json::json!({
        "bases": [base("home", "slip", 0, 60.0, 200.0)], "squads": [sq("us", 0, 60.0, 100.0, &["wren_picket"]), {"key": "late", "side": 1, "name": "Late", "at": [500.0, 0.0, 300.0], "ships": [{"stock": "wren_picket"}], "present": false}],
        "objectives": [{"id": "go", "text": "Go", "main": true, "shown": true, "goal": {"k": "reach", "at": [100.0, 0.0, 100.0], "r": 10.0}}, {"id": "side", "text": "Later", "main": false}],
        "choices": [{"id": "c", "who": "sefa", "text": "?", "options": [["A", "a"], ["B", "b"]]}],
        "triggers": [
            {"id": "there", "when": [{"k": "reach", "at": [100.0, 0.0, 100.0], "r": 10.0, "side": 0}], "then": [{"a": "goal", "id": "go", "state": "done"}, {"a": "goal", "id": "side", "state": "open"}, {"a": "arrive", "squad": "late"}, {"a": "ask", "choice": "c"}]},
            {"id": "b", "when": [{"k": "chose", "choice": "c", "option": 1}], "then": [{"a": "flag", "flag": "cold", "n": 2}, {"a": "unlock", "key": "rail"}, {"a": "clock", "text": "Tea", "s": 60.0}]},
            {"id": "end", "when": [{"k": "after", "trigger": "b", "s": 30.0}], "then": [{"a": "win"}]}]
    }));
    let state = |w: &War, k: &str| w.objectives.iter().find(|o| o.id == k).unwrap().state;
    run(&mut w, 2.0);
    assert!(w.view(0).objectives.len() == 1 && w.squads.len() == 1, "hidden things stay hidden");
    order(&mut w, "us", to(100.0, 100.0)).unwrap();
    run(&mut w, 60.0);
    assert_eq!((state(&w, "go"), state(&w, "side"), w.squads.len()), (GoalState::Done, GoalState::Open, 2));
    assert!(w.view(0).choice.is_some() && w.view(1).choice.is_none());
    assert!(w.command(0, Command::Choose { choice: "c".into(), option: 7 }).is_err());
    w.command(0, Command::Choose { choice: "c".into(), option: 1 }).unwrap();
    run(&mut w, 2.0);
    assert!(w.flags["cold"] == 2 && w.sides[0].unlocked.contains(&"rail".into()) && w.view(0).clock.is_some());
    run(&mut w, 31.0);
    assert_eq!(w.status, Status::Won);
}

/// Something of ours that has done well against Ember, for its Foreman to copy.
fn met(id: &str, kills: u32) -> Known {
    Known { design: stock(id), met: 2, kills, salvaged: false, last: 0.0 }
}
#[test]
fn the_choice_at_timekeeping_changes_the_maps_that_follow() {
    let map = |id: &str, f: &str| campaign::mission(id).unwrap().after(&[(f.to_string(), 1)].into());
    for id in ["short_commons", "the_crucible"] {
        let (a, b) = (map(id, "shared"), map(id, "cut"));
        let keys = |m: &MapSpec| m.bases.iter().map(|b| (b.key.clone(), b.side)).collect::<Vec<_>>();
        let jobs = |m: &MapSpec| m.objectives.iter().map(|o| (o.id.clone(), o.text.clone())).collect::<Vec<_>>();
        assert!(keys(&a) != keys(&b) && jobs(&a) != jobs(&b) && a.squads != b.squads, "{id}");
    }
    let helped = |m: &MapSpec| m.squads.iter().filter(|q| q.key == "night" && q.side == 0).count();
    assert_eq!((helped(&map("short_commons", "shared")), helped(&map("short_commons", "cut"))), (1, 0));
}
#[test]
fn the_foreman_fields_your_best_drawings_and_owns_up() {
    let past = Past { seen_by_ember: vec![met("lark_brawler", 0), met("shrike_hunter", 9), met("dart_twin", 3), met("mule_pack", 0)], ..Default::default() };
    let w = War::with_past(&campaign::mission("foreman").unwrap(), 3, Difficulty::Journeyman, past);
    let lead = &squad(&w, "copy").ships[0];
    assert_eq!((lead.design.hull.as_str(), lead.name.as_str(), lead.design.name.as_str()), ("destroyer_shrike", "Second Opinion, corrected", "Foreman's Second Opinion"));
    assert!(lead.design.check().buildable() && squad(&w, "copy").ships[1].design.hull == "corvette_dart");
    let said = |w: &War| w.story.iter().map(|l| l.text.clone()).collect::<Vec<_>>().join("\n");
    let mut w = w;
    run(&mut w, 2.0);
    assert!(said(&w).contains("Second Opinion, corrected") && said(&w).contains("This is your Second Opinion. I ") && !said(&w).contains('{'), "{}", said(&w));
    // With nothing to copy the mission stands as written.
    let mut w = War::new(&campaign::mission("foreman").unwrap(), 3, Difficulty::Journeyman);
    assert_eq!(squad(&w, "copy").ships[0].name, "Stubborn, corrected");
    run(&mut w, 2.0);
    assert!(!said(&w).contains('{'));
}
#[test]
fn a_copy_built_by_ember_is_recognised_once() {
    for (flag, who) in [("shared", "foreman"), ("cut", "sefa")] {
        let mut w = board(serde_json::json!({"squads": [sq("us", 0, 100.0, 100.0, &["wren_picket"]), sq("them", 1, 125.0, 100.0, &["wren_picket"])],
            "objectives": [{"id": "x", "text": "x"}]}));
        w.set_ai(1, Some(AiSpec { stance: Stance::Hold, ..Default::default() }), Difficulty::Journeyman);
        let key = squad(&w, "them").ships[0].sum.key.clone();
        w.sides[1].ai.as_mut().unwrap().notes.push((key, "This is your Doorstep. The Foreman filled the empty mount.".into()));
        w.flags.insert(flag.into(), 1);
        run(&mut w, 100.0);
        assert_eq!(w.story.len(), 1, "{:?}", w.story);
        assert!(w.story[0].who == who && w.story[0].text.contains("your Doorstep."), "{:?}", w.story[0]);
    }
}
#[test]
fn the_assay_yard_draws_against_what_it_has_seen() {
    let seen = |id: &str| {
        let w = War::with_past(&campaign::mission("marked_drawings").unwrap(), 3, Difficulty::Journeyman, Past { seen_by_ember: vec![met(id, 2)], ..Default::default() });
        (squad(&w, "red").ships[0].design.clone(), w.notes["counter"].clone())
    };
    let (a, b) = (seen("lark_racks"), seen("lark_wall"));
    assert!(a.0 != b.0 && a.1 != b.1, "{a:?} {b:?}");
}

// ---- campaign ---------------------------------------------------------------------------------
#[test]
fn the_campaign_carries_ships_drawings_and_choices_forward() {
    let mut c = campaign::Campaign::new(5, Difficulty::Journeyman);
    let mut w = c.start().unwrap();
    assert!(c.finish(&w).is_err(), "not while it runs");
    let mut lost = w.clone();
    lost.status = Status::Lost;
    let d = c.finish(&lost).unwrap();
    assert!(!d.won && c.next == 0 && c.tries == 1 && !d.lines.is_empty());
    let k = w.squads.iter().position(|q| q.side == 0 && q.armed()).unwrap();
    w.squads[k].ships[0].battles = 3;
    w.squads[k].ships[0].traits = vec![Trait::Slippery];
    w.squads[k].ships[0].condition.hull = 0.2;
    let vet = w.squads[k].ships[0].name.clone();
    w.flags.insert("conduct".into(), 1);
    w.status = Status::Won;
    w.sides[0].unlocked.push("dart".into());
    let d = c.finish(&w).unwrap();
    assert!(d.won && c.next == 1 && d.veterans == [vet.clone()] && d.unlocked == ["dart"]);
    let c = campaign::Campaign::from_save(&serde_json::to_string(&c).unwrap()).unwrap();
    let w = c.start().unwrap();
    let s = w.squads.iter().flat_map(|q| &q.ships).filter(|s| s.name == vet).collect::<Vec<_>>();
    assert!(s.len() == 1 && s[0].traits == [Trait::Slippery] && s[0].condition.hull == 1.0, "mended, remembered, and only one of it");
    assert!(w.flags["conduct"] == 1 && w.sides[0].unlocked.contains(&"dart".into()));
}
#[test]
fn twelve_missions_won_give_every_unlock_one_after_the_other() {
    let mut c = campaign::Campaign::new(5, Difficulty::Journeyman);
    let mut have: Vec<String> = vec![];
    for m in campaign::missions() {
        let mut w = c.start().unwrap();
        assert!(have.iter().all(|k| w.sides[0].unlocked.contains(k)), "{}: all that was earned is there", m.id);
        w.act(Act::Win);
        let d = c.finish(&w).unwrap();
        assert!(m.rewards.iter().all(|k| d.unlocked.contains(k) && !have.contains(k)), "{}: {:?}", m.id, d.unlocked);
        have.extend(d.unlocked);
    }
    let k = catalog();
    let mut all: Vec<&String> = k.hulls.iter().filter_map(|h| h.unlock.as_ref()).chain(k.inside.iter().filter_map(|p| p.unlock.as_ref())).chain(k.outside.iter().filter_map(|p| p.unlock.as_ref())).collect();
    all.sort();
    all.dedup();
    assert_eq!(all.len(), 14);
    for u in all {
        assert!(have.contains(u), "{u}");
    }
}
#[test]
fn both_endings_can_be_reached_and_depend_on_choice_and_conduct() {
    let f = |v: &[(&str, i32)]| campaign::ending(&v.iter().map(|(k, n)| (k.to_string(), *n)).collect());
    assert_eq!(f(&[("shared", 1), ("conduct", 4)]), "open_yard");
    assert_eq!(f(&[("shared", 1), ("conduct", 3)]), "new_owners");
    assert_eq!(f(&[("cut", 1), ("conduct", 6)]), "new_owners");
    assert_eq!(f(&[("cut", 1), ("conduct", 7)]), "open_yard");
    let b = campaign::book();
    for e in ["open_yard", "new_owners"] {
        assert!(b.endings.iter().any(|x| x.id == e && x.lines.len() > 4));
    }
    let most: i32 = campaign::missions().iter().flat_map(|m| &m.triggers).flat_map(|t| &t.then).filter_map(|a| if let Act::Flag { flag, n } = a { (flag == "conduct").then_some(*n) } else { None }).sum();
    assert!(most >= 9, "enough chances to behave well: {most}");
}

// ---- maps nobody drew -------------------------------------------------------------------------
#[test]
fn conquest_maps_are_fair_and_different() {
    for size in [MapSize::Small, MapSize::Medium, MapSize::Large] {
        let mut seen = BTreeSet::new();
        for seed in 0..20 {
            let m = conquest(&ConquestSetup { size, seed, density: (seed % 5) as f32 / 4.0, ..Default::default() });
            let turned = |p: P| [m.size[0] - p[0], p[1], m.size[1] - p[2]];
            for b in &m.bases {
                let o = m.bases.iter().find(|o| p3(o.at).dist(p3(turned(b.at))) < 1.0).unwrap_or_else(|| panic!("seed {seed}: {} has no twin", b.name));
                assert!(o.kind == b.kind && o.walls == b.walls && (b.side == 2) == (o.side == 2));
            }
            for z in &m.zones {
                assert!(m.zones.iter().any(|o| o.env == z.env && o.r == z.r && p3(o.at).dist(p3(turned(z.at))) < 1.0), "seed {seed}");
            }
            seen.insert(serde_json::to_string(&m.bases).unwrap());
        }
        assert_eq!(seen.len(), 20);
    }
    let e = conquest(&ConquestSetup { faction: Faction::Ember, ..Default::default() });
    assert!(e.sides[0].faction == Faction::Ember && e.sides[1].faction == Faction::Halyard && e.sides[0].ai.is_none());
}
#[test]
fn conquest_is_won_by_leaving_the_other_side_no_base() {
    let mut w = small(2);
    w.sides[1].ai = None;
    let k = w.bases.iter().position(|b| b.side == 1).unwrap();
    w.hand_over(k, 0);
    run(&mut w, 60.0);
    assert_eq!(w.status, Status::Running);
    assert!(w.view(1).baseless.is_some());
    run(&mut w, BASELESS);
    assert_eq!(w.status, Status::Won);
}
#[test]
fn skirmish_and_range_refuse_what_cannot_fight() {
    let d = stock("lark_standard");
    assert!(skirmish(&Skirmish::default()).is_err());
    assert!(skirmish(&Skirmish { fleets: [vec![d.clone(); 7], vec![d.clone()]], ..Default::default() }).is_err());
    let mut broken = d.clone();
    broken.inside.clear();
    assert!(test_range(&broken, RangeTarget::Hulk, Env::Clear, 1).is_err());
    for t in [RangeTarget::Hulk, RangeTarget::Runners, RangeTarget::Sparring, RangeTarget::Mirror] {
        let s = test_range(&d, t, Env::Clear, 1).unwrap();
        let armed = s.sides[1].ships.iter().any(|x| sum_up(&x.design).armed);
        assert_eq!(armed, matches!(t, RangeTarget::Sparring | RangeTarget::Mirror), "{t:?}");
    }
    let r = crate::battle::run(&test_range(&d, RangeTarget::Hulk, Env::Clear, 1).unwrap());
    assert!(r.outcome.ships.iter().filter(|s| s.side == 1).all(|s| s.damage_dealt == 0.0));
}

// ---- challenges -------------------------------------------------------------------------------
#[test]
fn challenge_enemies_sail_under_their_own_names() {
    for c in super::challenges::challenges() {
        let named = c.enemy_named();
        assert_eq!(named.iter().map(|n| n.1.clone()).collect::<Vec<_>>(), c.enemy_ships());
        assert!(named.iter().all(|n| !n.0.trim().is_empty()), "{}", c.id);
    }
    let c = super::challenges::challenge("three_small_problems").unwrap();
    assert_eq!(c.enemy_named().iter().map(|n| n.0.as_str()).collect::<Vec<_>>(), ["Problem", "Problem 2", "Problem 3"]);
}
#[test]
fn a_challenge_ship_has_a_name_of_its_own() {
    // Review 3, R21: "Second Opinion" was a stock Shrike, a squad in mission 7 and a missile Lark.
    use crate::drafting::{names, stock_designs};
    let mut taken: BTreeSet<String> = stock_designs().iter().map(|s| s.design.name.clone()).collect();
    for m in campaign::missions() {
        let v = serde_json::to_value(m).unwrap();
        fn walk(v: &serde_json::Value, out: &mut BTreeSet<String>) {
            match v {
                serde_json::Value::Object(o) => o.iter().for_each(|(k, x)| match x.as_str() {
                    Some(n) if k == "name" => drop(out.insert(n.into())),
                    _ => walk(x, out),
                }),
                serde_json::Value::Array(a) => a.iter().for_each(|x| walk(x, out)),
                _ => {}
            }
        }
        walk(&v, &mut taken);
    }
    taken.extend([names::HALYARD_SHIPS, names::EMBER_SHIPS, names::HALYARD_SQUADS, names::EMBER_SQUADS].concat().iter().map(|s| s.to_string()));
    taken.remove("");
    for c in super::challenges::challenges() {
        for e in &c.enemy {
            assert!(taken.insert(e.name.clone()), "{}: {} is used elsewhere", c.id, e.name);
        }
    }
}
#[test]
fn medal_words_know_how_many_ships_there_are() {
    use super::challenges::Target;
    assert_eq!(Target::Hull { least: 0.5 }.words(1), "Finish with at least 50% of your hull left");
    assert_eq!(Target::Hull { least: 0.5 }.words(4), "Finish with at least 50% of all your hulls left");
    assert_eq!(Target::Lost { most: 0 }.words(1), "Bring your ship home");
}
#[test]
fn twenty_four_challenges_with_rules_that_bite() {
    use super::challenges::*;
    let all = challenges();
    assert_eq!(all.len(), 24);
    assert_eq!(all.iter().map(|c| &c.id).collect::<BTreeSet<_>>().len(), 24);
    for c in all {
        assert!(campaign::book().cast.iter().any(|p| p.id == c.who) && !c.silver.is_empty() && !c.gold.is_empty() && !c.hint.is_empty(), "{}", c.id);
        assert!(c.enemy_ships().iter().all(|d| d.check().buildable()) && (c.base.is_some() || !c.enemy.is_empty()), "{}", c.id);
        assert!(c.limits.ships >= 1 && c.limits.ships <= SQUAD_SIZE && !c.limits.words().is_empty());
        assert!(!c.refuse(&[]).is_empty() && !c.refuse(&vec![stock("rookery_wings"); 7]).is_empty(), "{}", c.id);
    }
    let c = challenge("no_shells").unwrap();
    let why = c.refuse(&[stock("lark_standard")]);
    assert!(why.iter().any(|w| w.contains("guns")) && c.setup(&[stock("lark_standard")]).is_err());
    assert!(challenge("four_of_a_kind").unwrap().refuse(&[stock("lark_standard"), stock("lark_wall")]).iter().any(|w| w.contains("same drawing")));
}
#[test]
fn medals_follow_the_record() {
    use super::challenges::*;
    let c = challenge("three_small_problems").unwrap();
    let s = c.setup(&[stock("lark_standard")]).unwrap();
    let mut r = crate::battle::run(&s);
    let j = c.judge(&r);
    assert_eq!(j, c.judge(&crate::battle::run(&s)), "the same fleet gets the same medal");
    r.outcome.verdict = crate::battle::Verdict::Side0;
    r.outcome.ticks = 20 * 10;
    let j = c.judge(&r);
    assert!(j.medal >= Medal::Silver && j.lines[0].2, "{j:?}");
    r.outcome.ticks = 20 * 119;
    assert_eq!(c.judge(&r).medal, Medal::Bronze);
    r.outcome.verdict = crate::battle::Verdict::Draw;
    assert_eq!(c.judge(&r).medal, Medal::None);
}
#[test]
fn a_whole_small_war_ends() {
    let mut w = small(6);
    w.set_ai(0, Some(AiSpec::default()), Difficulty::Journeyman);
    play(&mut w, 9000.0);
    assert_ne!(w.status, Status::Running, "after {}", clock_text(w.t()));
}

// ---- found in review ---
#[test]
fn a_refit_that_finds_its_ship_gone_makes_no_parts_out_of_nothing() {
    let mut w = yard();
    let (b, s) = (id(&w, "home"), squad(&w, "us").ships[0].clone());
    let mut d = s.design.clone();
    let gone = d.outside.pop().unwrap();
    w.command(0, Command::Refit { base: b, ship: s.id, design: d }).unwrap();
    // The ship is lost before the crane is done with it.
    w.squads.clear();
    run(&mut w, 60.0);
    assert_eq!((w.bases[0].queue.len(), w.bases[0].stock.count(&gone.part)), (0, 0));
}
#[test]
fn a_refit_is_not_a_free_repair() {
    let mut w = yard();
    let (b, us) = (id(&w, "home"), id(&w, "us"));
    let i = w.squad_ix(us).unwrap();
    let mut s = w.squads[i].ships[0].clone();
    // A gun is shot away. Taking it off gives scrap, not a new gun.
    let gun = s.design.outside[0].part.clone();
    let same = s.design.outside.iter().filter(|o| o.part == gun).count() as i32;
    for (m, o) in s.design.outside.iter().enumerate() {
        if o.part == gun {
            s.condition.mounts[m] = 0.0;
        }
    }
    w.squads[i].ships[0].condition = s.condition.clone();
    let mut d = s.design.clone();
    d.outside.retain(|o| o.part != gun);
    let q = w.quote(0, b, &d, Some(s.id)).unwrap();
    assert!(same > 0 && !q.back.contains_key(&gun), "{:?}", q.back);
    // Moving a wrecked part one square along does not mend it.
    let k = (0..s.design.inside.len()).find_map(|k| {
        [(1, 0), (-1, 0), (0, 1), (0, -1)].iter().find_map(|(x, z)| {
            let mut p = s.design.inside[k].clone();
            p.x += x;
            p.z += z;
            s.design.cannot_place(&p, Some(k)).is_none().then_some((k, p))
        })
    });
    let (k, p) = k.expect("some part has room to move");
    let mut d = s.design.clone();
    d.inside[k] = p;
    let part = d.inside[k].part.clone();
    for (r, x) in s.design.inside.iter().enumerate() {
        if x.part == part {
            s.condition.rooms[r] = 0.0;
        }
    }
    let mut t = s.clone();
    bases::refit(&mut t, d);
    assert_eq!(t.condition.rooms[k], 0.0);
}
#[test]
fn ids_only_go_up_even_after_a_redraft() {
    let mut w = clash();
    let p = w.pending().unwrap();
    settle(&mut w);
    let last = w.view(0).notices.last().unwrap().id;
    w.command(0, Command::Redraft { battle: p.id }).unwrap();
    settle(&mut w);
    assert!(w.view(0).notices.last().unwrap().id > last, "the screen would not show the second result");
}
#[test]
fn a_broken_clock_does_not_spoil_the_save() {
    let mut w = small(3);
    w.step(f32::NAN);
    w.step(1.0);
    assert!(w.t() > 0.5);
    War::from_save(&w.to_save().unwrap()).unwrap();
}
// ---- what the map screen asks -------------------------------------------------------------------
#[test]
fn asking_whether_an_order_is_possible_changes_nothing_and_agrees_with_giving_it() {
    let mut w = prize(0.0, false);
    let before = w.to_save().unwrap();
    let b = id(&w, "prize");
    for k in ["mule", "dog"] {
        for task in [Task::Capture { base: b }, Task::Dock { base: b }, Task::Dock { base: id(&w, "home") }, Task::Raid { base: b }, to(90.0, 90.0), Task::Salvage { wreck: 999_999 }] {
            let s = id(&w, k);
            let asked = w.may(0, s, &task);
            assert_eq!(w.to_save().unwrap(), before, "asking is free");
            assert_eq!(asked, w.clone().command(0, Command::Task { squad: s, task }));
        }
    }
    let s = id(&w, "mule");
    assert!(w.may(1, s, &Task::Idle).is_err(), "not theirs to order");
    w.step(TICK);
}
#[test]
fn a_ship_in_the_queue_can_be_drawn_from_the_view() {
    let mut w = prize(0.0, false);
    let d = stock("wren_picket");
    w.command(0, Command::Build { base: id(&w, "home"), design: d.clone(), name: "New Broom".into() }).unwrap();
    let v = w.view(0);
    assert_eq!(v.designs[&v.bases[0].queue[0].design], d);
}
#[test]
fn a_fight_between_others_is_marked_as_none_of_ours() {
    let mut n = base("nobody", "depot", 2, 300.0, 200.0);
    n["walls"] = 0.6.into();
    let mut w = board(serde_json::json!({"bases": [base("home", "slip", 0, 60.0, 60.0), base("far", "slip", 1, 560.0, 380.0), n], "squads": [sq("dogs", 1, 330.0, 200.0, &["lark_standard"])]}));
    let b = id(&w, "nobody");
    order(&mut w, "dogs", Task::Raid { base: b }).unwrap();
    for _ in 0..400 {
        w.step(TICK);
        if w.pending().is_some() {
            break;
        }
    }
    let p = w.pending().expect("they meet the base's guns").clone();
    assert!(!p.sides.contains(&0));
    assert!(!w.view(0).battle.unwrap().ours && w.view(1).battle.unwrap().ours);
}
#[test]
fn scrap_can_be_kept_for_building() {
    let hurt = |on: bool| {
        let mut w = yard();
        let b = id(&w, "home");
        w.command(0, Command::SaveScrap { base: b, on }).unwrap();
        let i = w.squad_ix(id(&w, "us")).unwrap();
        w.squads[i].ships[0].condition.hull = 0.2;
        let had = w.bases[0].stock.scrap;
        run(&mut w, 20.0);
        (w.bases[0].stock.scrap - had, squad(&w, "us").ships[0].condition.hull)
    };
    let (spent, saved) = (hurt(false), hurt(true));
    assert!(saved.0 > spent.0 && saved.1 > 0.2 && saved.1 < spent.1, "{spent:?} {saved:?}");
}
#[test]
fn an_empty_base_says_so_once() {
    let mut w = yard();
    w.bases.retain(|b| b.kind != BaseKind::Depot);
    w.bases[0].stock.fuel = 0.0;
    let i = w.squad_ix(id(&w, "us")).unwrap();
    w.squads[i].ships.iter_mut().for_each(|s| s.condition.fuel = 0.0);
    run(&mut w, 60.0);
    assert_eq!(w.sides[0].notices.iter().filter(|n| n.text.contains("out of fuel. Haul")).count(), 1);
}
#[test]
fn the_setting_changes_what_comes_and_when_but_not_what_ships_are() {
    let levels = [Difficulty::Apprentice, Difficulty::Journeyman, Difficulty::Master, Difficulty::Foreman];
    let of = |m: &MapSpec, k: &str| m.squads.iter().find(|q| q.key == k).unwrap().clone();
    let all: Vec<MapSpec> = levels.iter().map(|l| campaign::mission("two_kettles").unwrap().at_level(*l)).collect();
    let n = |m: &MapSpec, k: &str| of(m, k).ships.iter().map(|s| s.n.unwrap_or(1)).sum::<u32>();
    assert_eq!(all.iter().map(|m| n(m, "a2")).collect::<Vec<_>>(), [3, 4, 4, 5]);
    assert!(all.windows(2).all(|m| of(&m[0], "a1").ships[1].hurt >= of(&m[1], "a1").ships[1].hurt));
    // Fitting a map twice changes nothing more.
    assert_eq!(all[3].at_level(Difficulty::Apprentice), all[3]);
    for m in &all {
        // A countdown ends when the squad it is about sets out, and what is said about its size is true.
        let due = |id: &str| m.triggers.iter().find(|t| t.id == id).unwrap().when.iter().find_map(|c| if let Cond::Time { s } = c { Some(*s) } else { None }).unwrap();
        let clock = |id: &str| m.triggers.iter().find(|t| t.id == id).unwrap().then.iter().find_map(|a| if let Act::Clock { s, .. } = a { Some(*s) } else { None }).unwrap();
        assert!((clock("open") - due("a1")).abs() < 1.5 && (clock("a1") + due("a1") - due("a2")).abs() < 1.5);
        assert!(due("a1") >= 60.0);
        let says = serde_json::to_string(&m.triggers).unwrap();
        assert!(says.contains(&format!("First wave. {}.", ["", "One", "Two", "Three", "Four"][n(m, "a1") as usize])), "{says}");
    }
    // A ship of the same drawing is the same ship on every setting.
    let ships: Vec<ShipSum> = levels[..2].iter().map(|l| { let mut w = War::new(&campaign::mission("two_kettles").unwrap(), 4, *l); let q = of(&w.spec, "a1"); w.bring_in(&q); w.squads.last().unwrap().ships[0].sum.clone() }).collect();
    assert_eq!(ships[0], ships[1]);
    // Nothing in the words is left unfilled, in any mission.
    for m in campaign::missions() {
        for l in levels {
            let t = serde_json::to_string(&m.at_level(l)).unwrap();
            assert!(!t.contains("{n:") && !t.contains("{N:"), "{}", m.id);
        }
    }
}
/// Kiln's side job, with nothing but the orders a player has: go to the rocks it is said to rest by, and attack what is seen there.
#[test]
fn tanker_six_can_be_caught_from_home_and_from_kiln() {
    for level in [Difficulty::Apprentice, Difficulty::Journeyman, Difficulty::Master, Difficulty::Foreman] {
        for from in [[80.0, 0.0, 200.0], [470.0, 0.0, 150.0]] {
            let mut w = War::new(&campaign::mission("kiln").unwrap(), 3, level);
            let i = w.squad_ix(id(&w, "lark")).unwrap();
            let lark = w.squads[i].id;
            w.command(0, Command::Task { squad: lark, task: Task::Go { path: vec![p3(from)] } }).unwrap();
            // Out of reach of Kiln's own guard while it waits.
            w.squads.retain(|q| q.name != "Kiln guard");
            while !w.fired.contains_key("tanker") {
                w.step(1.0);
                w.autoplay();
            }
            assert!(w.objectives.iter().any(|o| o.id == "tanker" && o.state == GoalState::Open && o.at.is_some()));
            // Ten seconds to think about it.
            run(&mut w, 10.0);
            let i = w.squad_ix(lark).unwrap();
            w.squads[i].pos = p3(from);
            w.command(0, Command::Task { squad: lark, task: to(300.0, 340.0) }).unwrap();
            while w.status == Status::Running && w.t() < 700.0 && w.objectives.iter().any(|o| o.id == "tanker" && o.state == GoalState::Open) {
                w.step(1.0);
                w.autoplay();
                let v = w.view(0);
                if let Some(e) = v.enemies.iter().find(|e| e.now && e.name == "Tanker Six") {
                    let _ = w.command(0, Command::Task { squad: lark, task: Task::Attack { squad: e.id } });
                }
            }
            assert!(w.objectives.iter().any(|o| o.id == "tanker" && o.state == GoalState::Done), "{level:?} from {from:?}");
        }
    }
}
#[test]
fn a_wreck_asked_for_by_name_counts_only_for_whoever_strips_it() {
    let mut w = War::new(&campaign::mission("finders").unwrap(), 3, Difficulty::Journeyman);
    let k = id(&w, "partner");
    assert!(!w.sides[0].wreck_seen.contains_key(&k), "nobody knows of it at first");
    w.sides[0].tally.salvaged = 5;
    run(&mut w, 10.0);
    w.squads.retain(|q| q.name != "Weights and Measures");
    run(&mut w, 5.0);
    assert!(w.objectives.iter().any(|o| o.id == "partner" && o.state == GoalState::Open && o.at.is_some()));
    w.fetched.insert(k, 1);
    run(&mut w, 1.0);
    assert!(w.objectives.iter().any(|o| o.id == "partner" && o.state == GoalState::Failed));
    run(&mut w, 5.0);
    assert_eq!(w.status, Status::Won, "the night still counts");
}
#[test]
fn no_two_ships_share_a_name() {
    let once = |w: &War, what: &str| {
        let all: Vec<&String> = w.squads.iter().flat_map(|q| &q.ships).chain(w.bases.iter().flat_map(|b| &b.berth)).map(|s| &s.name).chain(w.bases.iter().flat_map(|b| &b.queue).filter(|q| q.refit.is_none()).map(|q| &q.name)).collect();
        for (i, n) in all.iter().enumerate() {
            assert!(!n.is_empty() && !all[..i].contains(n), "{what}: two ships called {n}");
        }
    };
    for m in campaign::missions() {
        for seed in 0..6 {
            // Veterans with the names the mission had in mind, in an awkward order.
            let veterans = ["Spare Oar", "Stubborn", "Early Bus", "Heavy Hand"].iter().enumerate().map(|(i, n)| Ship::new(900 + i as Id, n, stock(if i == 1 { "lark_gunline" } else { "wren_picket" }))).collect();
            let mut w = War::with_past(m, seed, Difficulty::Foreman, Past { veterans, seen_by_ember: vec![met("lark_standard", 3), met("wren_picket", 1)], ..Default::default() });
            for q in w.spec.squads.clone() {
                if !w.keys.contains_key(&q.key) {
                    w.bring_in(&q);
                }
            }
            once(&w, &m.id);
        }
    }
    let mut w = yard();
    let b = id(&w, "home");
    w.bases[0].stock.scrap = 9000.0;
    for _ in 0..3 {
        w.command(0, Command::Build { base: b, design: stock("wren_picket"), name: "Umbrella".into() }).unwrap();
    }
    assert_eq!(w.bases[0].queue.iter().map(|q| q.name.as_str()).collect::<Vec<_>>(), ["Umbrella", "Umbrella II", "Umbrella III"]);
}

/// A war can be turned: a side that was nearly out of warships, against a strong enemy with as many bases or more, wins in the end.
#[test]
fn a_side_that_was_nearly_beaten_can_still_win_the_war() {
    let mut told = vec![];
    for seed in 0..60 {
        let mut w = small(seed);
        w.set_ai(0, Some(AiSpec::default()), Difficulty::Journeyman);
        let mut worst = None;
        while w.t() < 9000.0 && w.status == Status::Running {
            play(&mut w, 30.0);
            let held = |s: u8| w.bases.iter().filter(|b| b.side == s && b.kind != BaseKind::Lifeboat).count();
            let (us, them) = (might(&w, 0), might(&w, 1));
            if them > 1500.0 && us < them * 0.2 && held(0) <= held(1) {
                worst.get_or_insert((w.t(), us, them));
            }
        }
        told.push((seed, w.status, worst));
        if w.status == Status::Won && worst.is_some() {
            return;
        }
    }
    panic!("nobody ever came back: {told:?}");
}
/// The comeback rule, all the way: no base, no ships, and still a slip is taken with what the lifeboat builds.
#[test]
fn a_lifeboat_alone_is_enough_to_take_a_slip_back() {
    let mut w = board(serde_json::json!({"bases": [base("home", "slip", 0, 60.0, 200.0), base("far", "slip", 1, 540.0, 200.0)]}));
    w.hand_over(0, 1);
    w.bases[0].walls = 0.0;
    w.bases[0].guns.clear();
    w.bases[0].berth.clear();
    let home = w.bases[0].id;
    run(&mut w, 5.0);
    let boat = w.bases.iter().find(|b| b.side == 0).unwrap().id;
    assert!(w.squads.iter().all(|q| q.side != 0) && w.base(boat).unwrap().kind == BaseKind::Lifeboat);
    let mut wait = 0;
    for d in ["wren_picket", "mule_quick"] {
        while w.command(0, Command::Build { base: boat, design: stock(d), name: String::new() }).is_err() {
            run(&mut w, 5.0);
            wait += 1;
            assert!(wait < 200, "the lifeboat never finds the scrap for {d}");
        }
        run(&mut w, 200.0);
    }
    let ships: Vec<Id> = w.base(boat).unwrap().berth.iter().map(|s| s.id).collect();
    assert_eq!(ships.len(), 2);
    w.command(0, Command::FormSquad { base: boat, ships, name: "Again".into(), into: None }).unwrap();
    let q = w.squads.iter().find(|q| q.side == 0).unwrap().id;
    // The walls have been mended a little since; a raid is another test's business.
    let k = w.base_ix(home).unwrap();
    w.bases[k].walls = 0.0;
    w.bases[k].guns.clear();
    w.command(0, Command::Task { squad: q, task: Task::Capture { base: home } }).unwrap();
    for _ in 0..60 {
        let (k, t) = (w.base_ix(home).unwrap(), w.t());
        w.bases[k].raided = t;
        run(&mut w, 10.0);
    }
    assert_eq!(w.base(home).unwrap().side, 0, "{:?}", w.squads.iter().map(|q| (&q.name, q.pos)).collect::<Vec<_>>());
    assert!(w.bases.iter().all(|b| b.kind != BaseKind::Lifeboat));
}

// ---- a war that is won has to end ------------------------------------------------------------
/// Nobody plays side 0. Its yard keeps one good ship in the dock, which used to beat a long line of lone corvettes for ever.
#[test]
fn a_war_against_nobody_ends() {
    for (size, seed) in [(MapSize::Small, 1), (MapSize::Small, 3), (MapSize::Small, 5), (MapSize::Medium, 1), (MapSize::Large, 1)] {
        for level in [Difficulty::Journeyman, Difficulty::Foreman] {
            let mut w = War::new(&conquest(&ConquestSetup { size, seed, ..Default::default() }), seed, level);
            while w.t() < 5400.0 && w.status == Status::Running {
                w.step(5.0);
                w.autoplay();
            }
            assert_eq!(w.status, Status::Lost, "{size:?} {seed} {level:?} after {}: built {:?}, lost {}", clock_text(w.t()), w.sides[1].tally.built, w.sides[1].tally.ships_lost);
        }
    }
}
/// Two quiet minutes in, side 1 thinks once about a slip of side 0 with its walls down.
fn thoughts(j: serde_json::Value) -> (War, Vec<Command>) {
    let mut w = board(j);
    run(&mut w, 120.0);
    let k = w.base_ix(id(&w, "home")).unwrap();
    let t = w.t();
    w.bases[k].walls = 0.0;
    w.bases[k].raided = t;
    run(&mut w, 1.0);
    let v = w.view(1);
    let c = ai::Ai::new(AiSpec::default(), Difficulty::Journeyman, 3).think(&v);
    (w, c)
}
fn docked(mut q: serde_json::Value, at: &str) -> serde_json::Value {
    q["dock"] = at.into();
    q
}
fn tasks(c: &[Command]) -> String {
    format!("{:?}", c.iter().filter(|c| matches!(c, Command::Task { .. })).collect::<Vec<_>>())
}
fn raiders(w: &War, c: &[Command]) -> Vec<String> {
    c.iter().filter_map(|c| if let Command::Task { squad, task: Task::Raid { .. } } = c { w.squad(*squad).map(|q| q.name.clone()) } else { None }).collect()
}
#[test]
fn the_computer_goes_for_a_guarded_dock_together_or_not_at_all() {
    let bases = serde_json::json!([base("home", "slip", 0, 100.0, 200.0), base("far", "yard", 1, 520.0, 200.0)]);
    let guard = docked(sq("guard", 0, 100.0, 200.0, &["lark_standard"]), "home");
    let three = ["wren_picket"; 3];
    let side = |b: serde_json::Value| thoughts(serde_json::json!({"bases": bases, "squads": [guard, sq("a", 1, 135.0, 190.0, &three), b]}));
    // Two squads side by side can wear the guard down between them.
    let (w, c) = side(sq("b", 1, 135.0, 210.0, &three));
    assert_eq!(raiders(&w, &c), ["a", "b"], "{}", tasks(&c));
    // The same two, one of them still at home: the first waits for the second.
    let (w, c) = side(docked(sq("b", 1, 520.0, 200.0, &three), "far"));
    assert!(raiders(&w, &c).is_empty(), "{}", tasks(&c));
    assert!(c.iter().any(|c| matches!(c, Command::Task { squad, task: Task::Dock { base } } if *squad == id(&w, "a") && *base == id(&w, "far"))), "{}", tasks(&c));
}
#[test]
fn the_computer_counts_ships_that_stand_beside_a_base() {
    let bases = serde_json::json!([base("home", "slip", 0, 100.0, 200.0), base("far", "yard", 1, 520.0, 200.0)]);
    let guard = docked(sq("guard", 0, 100.0, 200.0, &["wren_picket"]), "home");
    let ours = sq("a", 1, 150.0, 200.0, &["lark_gunline"]);
    let (w, c) = thoughts(serde_json::json!({"bases": bases, "squads": [guard, ours]}));
    assert_eq!(raiders(&w, &c), ["a"], "{}", tasks(&c));
    let (w, c) = thoughts(serde_json::json!({"bases": bases, "squads": [guard, ours, sq("watch", 0, 115.0, 200.0, &["bastion_town"])]}));
    assert!(raiders(&w, &c).is_empty(), "{}", tasks(&c));
}
#[test]
fn the_computer_saves_for_a_ship_that_can_beat_the_guard() {
    let mut far = base("far", "yard", 1, 520.0, 200.0);
    far["stock"]["scrap"] = 200.0.into();
    let guard = docked(sq("guard", 0, 100.0, 200.0, &["lark_standard"]), "home");
    let squads = serde_json::json!([guard, docked(sq("a", 1, 520.0, 200.0, &["wren_picket", "wren_picket"]), "far"), sq("eye", 1, 150.0, 200.0, &["mule_pack"]), docked(sq("m", 1, 520.0, 200.0, &["mule_pack"]), "far")]);
    let built = |c: &[Command]| c.iter().filter_map(|c| if let Command::Build { design, .. } = c { design.hull().map(|h| class_word(h.class)) } else { None }).collect::<Vec<_>>();
    // Another corvette could be had at once, and would change nothing.
    let (_, c) = thoughts(serde_json::json!({"bases": [base("home", "slip", 0, 100.0, 200.0), far.clone()], "squads": squads}));
    assert!(built(&c).is_empty(), "{:?}", built(&c));
    far["stock"]["scrap"] = 5000.0.into();
    let (_, c) = thoughts(serde_json::json!({"bases": [base("home", "slip", 0, 100.0, 200.0), far], "squads": squads}));
    assert_eq!(built(&c), ["destroyer"]);
}
#[test]
fn the_computers_bombers_follow_ships_with_guns() {
    let builds = |ships: &[&str]| {
        let mut w = board(serde_json::json!({"bases": [base("home", "slip", 0, 100.0, 200.0), base("far", "slip", 1, 520.0, 200.0)], "squads": [
            docked(sq("a", 1, 520.0, 200.0, ships), "far"), docked(sq("m", 1, 520.0, 200.0, &["mule_pack"]), "far"), sq("eye", 1, 150.0, 200.0, &["mule_pack"])]}));
        run(&mut w, 1.0);
        let c = ai::Ai::new(AiSpec::default(), Difficulty::Journeyman, 3).think(&w.view(1));
        c.iter().find_map(|c| if let Command::Build { design, .. } = c { design.hull().map(|h| class_word(h.class)) } else { None })
    };
    assert_eq!(builds(&["anvil_drop"]), Some("destroyer"));
    assert_eq!(builds(&["anvil_drop", "lark_standard"]), Some("bomber"));
}
#[test]
fn the_computers_haulers_drop_everything_for_an_open_base() {
    let bases = serde_json::json!([base("home", "slip", 0, 100.0, 200.0), base("far", "yard", 1, 520.0, 200.0), base("mid", "depot", 1, 300.0, 200.0)]);
    let mut mules = sq("mules", 1, 300.0, 230.0, &["mule_pack"]);
    mules["task"] = serde_json::json!({"k": "haul", "from": "mid", "to": "far"});
    let ours = sq("a", 1, 115.0, 200.0, &["lark_standard", "lark_standard"]);
    let takes = |guard: &[&str]| {
        let mut squads = vec![mules.clone(), ours.clone()];
        if !guard.is_empty() {
            squads.push(docked(sq("guard", 0, 100.0, 200.0, guard), "home"));
        }
        let (w, c) = thoughts(serde_json::json!({"bases": bases, "squads": squads}));
        assert!(matches!(squad(&w, "mules").task, Task::Haul { .. }));
        c.iter().any(|c| matches!(c, Command::Task { squad, task: Task::Capture { base } } if *squad == id(&w, "mules") && *base == id(&w, "home")))
    };
    assert!(takes(&[]));
    // One fresh corvette is no reason to stay away when the warships are there to see to it. Three cruisers are.
    assert!(takes(&["wren_picket"]));
    assert!(!takes(&["bastion_town"; 3]));
}
#[test]
fn the_computer_fills_up_before_a_raid_and_brings_fuel_to_a_dry_dock() {
    let mut dry = base("far", "yard", 1, 400.0, 200.0);
    dry["stock"]["fuel"] = 0.0.into();
    let bases = serde_json::json!([base("home", "slip", 0, 100.0, 200.0), dry, base("mid", "depot", 1, 300.0, 330.0)]);
    let at = |fuel: f32| {
        let mut ours = sq("a", 1, 160.0, 200.0, &["lark_standard", "lark_gunline"]);
        ours["fuel"] = fuel.into();
        let guard = docked(sq("guard", 0, 100.0, 200.0, &["wren_picket"]), "home");
        let resting = docked(sq("b", 1, 400.0, 200.0, &["wren_picket"]), "far");
        thoughts(serde_json::json!({"bases": bases, "squads": [guard, ours, resting, docked(sq("mules", 1, 400.0, 200.0, &["mule_pack"]), "far")]}))
    };
    let (w, c) = at(1.0);
    assert_eq!(raiders(&w, &c), ["a"], "{}", tasks(&c));
    assert!(c.iter().any(|c| matches!(c, Command::Task { task: Task::Haul { from, to, .. }, .. } if *from == id(&w, "mid") && *to == id(&w, "far"))), "{}", tasks(&c));
    let (w, c) = at(0.33);
    assert!(raiders(&w, &c).is_empty(), "{:?} {}", squad(&w, "a").range(), tasks(&c));
}
#[test]
fn a_raid_that_is_nearly_there_does_not_turn_back_for_fuel() {
    let out = |x: f32| {
        let mut ours = sq("a", 1, x, 200.0, &["lark_standard", "lark_gunline"]);
        ours["fuel"] = 0.3.into();
        ours["task"] = serde_json::json!({"k": "raid", "base": "home"});
        let w = board(serde_json::json!({"bases": [base("home", "slip", 0, 100.0, 200.0), base("far", "yard", 1, 520.0, 200.0)], "squads": [ours, sq("eye", 1, 120.0, 230.0, &["mule_pack"])]}));
        let c = ai::Ai::new(AiSpec::default(), Difficulty::Journeyman, 3).think(&w.view(1));
        !c.iter().any(|c| matches!(c, Command::Task { squad, task: Task::Dock { .. } } if *squad == id(&w, "a")))
    };
    assert!(out(200.0));
    assert!(!out(400.0));
}
/// A yard behind a stream of single pickets is still a yard: a raid that met one on the way goes on to the walls.
#[test]
fn a_picket_met_on_the_way_does_not_call_off_a_raid() {
    let mut w = board(serde_json::json!({"bases": [base("home", "slip", 0, 100.0, 200.0), base("far", "yard", 1, 520.0, 200.0)], "squads": [
        docked(sq("a", 1, 520.0, 200.0, &["lark_gunline"; 6]), "far"), sq("picket", 0, 330.0, 200.0, &["wren_picket"])]}));
    let k = id(&w, "home");
    w.sides[1].base_seen.insert(k, BaseSeen { name: "home".into(), kind: BaseKind::Slip, side: 0, walls: 1.0, guns: 3, guards: 0, t: 0.0, now: false });
    let mut a = ai::Ai::new(AiSpec { no_building: true, ..Default::default() }, Difficulty::Journeyman, 3);
    let mut met = false;
    for _ in 0..200 {
        for c in a.think(&w.view(1)) {
            // It would sooner chase the picket; here it is on its way to the slip.
            if !matches!(c, Command::Task { task: Task::Attack { .. }, .. }) {
                let _ = w.command(1, c);
            }
        }
        run(&mut w, 4.0);
        if w.pending().is_some() {
            settle(&mut w);
            met = true;
            break;
        }
    }
    assert!(met && w.base(k).unwrap().walls == 1.0);
    w.squads.retain(|q| q.side == 1);
    w.sides[1].ghosts.clear();
    run(&mut w, 1.0);
    // Two thoughts: one to judge the raid, one to act on it.
    for _ in 0..2 {
        for c in a.think(&w.view(1)) {
            let _ = w.command(1, c);
        }
    }
    assert_eq!(squad(&w, "a").task, Task::Raid { base: k });
}

// ---- nothing drags on: what ends a mission that has worn both sides out ---------------------------
fn acts(j: serde_json::Value) -> Vec<Act> {
    serde_json::from_value(j).unwrap()
}
/// A mission with nobody giving orders on either side, and nothing out there that could start a fight by itself.
fn quiet(id: &str, flags: &[(&str, i32)], level: Difficulty) -> War {
    let flags: BTreeMap<String, i32> = flags.iter().map(|(k, n)| (k.to_string(), *n)).collect();
    let mut w = War::with_past(&campaign::mission(id).unwrap().after(&flags), 3, level, Past { flags, ..Default::default() });
    run(&mut w, 1.0);
    w.squads.retain(|q| q.docked.is_some() && q.side == 0);
    w
}
/// Time passes, without the ships that Ember would build meanwhile.
fn calm(w: &mut War, secs: f32) {
    for _ in 0..(secs / TICK) as u32 {
        let (keys, spec) = (&w.keys, &w.spec);
        w.squads.retain(|q| q.side == 0 || spec.squads.iter().any(|s| keys.get(&s.key) == Some(&q.id)));
        w.step(TICK);
    }
}
/// So much later, with everybody where they were.
fn later(w: &mut War, secs: f32) {
    w.ticks += (secs / TICK) as u32;
    calm(w, 1.0);
}
fn fired(w: &War, k: &str) -> bool {
    w.fired.contains_key(k)
}
fn hold(w: &mut War, k: &str, side: u8) {
    let i = w.base_ix(id(w, k)).unwrap();
    w.hand_over(i, side);
    calm(w, 1.0);
}
fn state(w: &War, k: &str) -> GoalState {
    w.objectives.iter().find(|o| o.id == k).unwrap().state
}
fn walls(w: &War, k: &str) -> f32 {
    w.base(id(w, k)).unwrap().walls
}
fn put(w: &mut War, k: &str, x: f32, z: f32) {
    let i = w.squad_ix(id(w, k)).unwrap();
    w.squads[i].pos = v3(x, 0.0, z);
    w.squads[i].docked = None;
    w.squads[i].task = Task::Idle;
    calm(w, 1.0);
}
fn sink(w: &mut War, k: &str) {
    let gone = id(w, k);
    w.pending = None;
    w.squads.retain(|q| q.id != gone);
    calm(w, 1.0);
}
#[test]
fn walls_that_were_taken_apart_stay_down_until_somebody_else_moves_in() {
    let mut w = yard();
    for a in acts(serde_json::json!([{"a": "weaken", "base": "home", "walls": 0.4, "stays": true}])) {
        w.act(a);
    }
    w.bases[0].guns = vec![0.1; 3];
    run(&mut w, 900.0);
    assert!((w.bases[0].walls - 0.4).abs() < 0.01 && w.bases[0].guns.iter().all(|g| (g - 0.4).abs() < 0.01), "{} {:?}", w.bases[0].walls, w.bases[0].guns);
    // A lighter word later puts nothing back.
    for a in acts(serde_json::json!([{"a": "weaken", "base": "home", "walls": 0.8, "stays": true}])) {
        w.act(a);
    }
    run(&mut w, 300.0);
    assert!(w.bases[0].walls < 0.41);
    w.hand_over(0, 1);
    run(&mut w, 900.0);
    assert!(w.bases[0].walls > 0.9);
}
#[test]
fn a_cut_road_starves_every_base_even_one_taken_back() {
    let made = |cut: Option<f32>| {
        let mut w = board(serde_json::json!({"bases": [base("home", "slip", 0, 60.0, 200.0), base("far", "yard", 1, 520.0, 200.0)]}));
        if let Some(f) = cut {
            for a in acts(serde_json::json!([{"a": "cut", "side": 1, "flow": f}])) {
                w.act(a);
            }
        }
        // Lost and taken back: a new owner starts with a full road, but not with more road than there is.
        w.hand_over(1, 0);
        w.hand_over(1, 1);
        for b in &mut w.bases {
            b.stock = Stock::new(3000.0, 500.0, 1000.0);
        }
        run(&mut w, 100.0);
        let s = |i: usize| (w.bases[i].stock.scrap - 3000.0, w.bases[i].stock.fuel - 500.0, w.bases[i].stock.ammo - 1000.0);
        (s(0), s(1))
    };
    let (open, cut) = (made(None), made(Some(0.25)));
    assert_eq!(open.0, cut.0, "nobody else notices");
    for (a, b) in [(open.1.0, cut.1.0), (open.1.1, cut.1.1), (open.1.2, cut.1.2)] {
        assert!(a > 0.0 && (b - a * 0.25).abs() < 0.02 * a, "{open:?} {cut:?}");
    }
}
#[test]
fn a_side_told_to_stop_building_or_salvaging_does_and_gets_no_lifeboat() {
    let mut w = board(serde_json::json!({"bases": [base("home", "slip", 0, 60.0, 200.0), base("far", "slip", 1, 520.0, 200.0)],
        "squads": [docked(sq("m", 1, 520.0, 200.0, &["mule_pack"]), "far"), sq("eye", 1, 460.0, 200.0, &["wren_picket"])], "wrecks": [{"key": "w", "name": "W", "at": [470.0, 0.0, 200.0], "stock": {"scrap": 900.0}}]}));
    run(&mut w, 1.0);
    w.set_ai(1, Some(AiSpec::default()), Difficulty::Journeyman);
    let plan = |w: &War| ai::Ai::new(w.sides[1].ai.as_ref().unwrap().spec.clone(), Difficulty::Journeyman, 3).think(&w.view(1));
    let builds = |c: &[Command]| c.iter().any(|c| matches!(c, Command::Build { .. }));
    let cuts = |c: &[Command]| c.iter().any(|c| matches!(c, Command::Task { task: Task::Salvage { .. }, .. }));
    let c = plan(&w);
    assert!(builds(&c) && cuts(&c), "{c:?}");
    for a in acts(serde_json::json!([{"a": "no_building", "side": 1}, {"a": "no_salvage", "side": 1}])) {
        w.act(a);
    }
    let c = plan(&w);
    assert!(!builds(&c) && !cuts(&c), "{c:?}");
    hold(&mut w, "far", 0);
    run(&mut w, 30.0);
    assert!(!w.bases.iter().any(|b| b.kind == BaseKind::Lifeboat), "ships without a dock, and that is the end of it");
}
#[test]
fn a_hauler_finishes_the_capture_it_started_and_takes_the_wanted_base_first() {
    // Two open bases, the nearer one of no account: the mission asks for the other.
    let think = |walls: f32, on: Option<&str>| {
        let open = |mut b: serde_json::Value| { b["walls"] = walls.into(); b };
        let mut m = sq("m", 0, 300.0, 200.0, &["mule_pack"]);
        if let Some(b) = on {
            m["task"] = serde_json::json!({"k": "capture", "base": b});
        }
        let mut w = board(serde_json::json!({"bases": [base("home", "slip", 0, 60.0, 200.0), open(base("near", "depot", 1, 320.0, 150.0)), open(base("prize", "yard", 1, 360.0, 260.0))],
            "squads": [m, sq("guns", 0, 350.0, 235.0, &["lark_standard", "lark_standard"]), sq("eye", 0, 320.0, 170.0, &["lark_standard"])],
            "objectives": [{"id": "o", "text": "Take it", "main": true, "shown": true, "goal": {"k": "capture", "base": "prize"}}]}));
        run(&mut w, 0.5);
        let c = ai::Ai::new(AiSpec::default(), Difficulty::Journeyman, 3).think(&w.view(0));
        let told = c.iter().find_map(|c| if let Command::Task { squad, task } = c { (*squad == id(&w, "m")).then(|| task.clone()) } else { None });
        (told, id(&w, "prize"))
    };
    let (told, prize) = think(0.0, None);
    assert_eq!(told, Some(Task::Capture { base: prize }));
    // Walls that have begun to mend under our own guns are no reason to turn round.
    let (told, _) = think(0.2, Some("prize"));
    assert_eq!(told, None);
}
#[test]
fn a_supply_run_loads_where_it_stands() {
    let depot = |k: &str, x: f32, fuel: f32| { let mut b = base(k, "depot", 0, x, 300.0); b["stock"]["fuel"] = fuel.into(); b };
    let mut yard = base("bell", "yard", 0, 500.0, 200.0);
    yard["stock"]["fuel"] = 100.0.into();
    let from = |here: f32| {
        let mut w = board(serde_json::json!({"bases": [yard, depot("a", 100.0, here), depot("b", 250.0, 990.0)], "squads": [docked(sq("m", 0, 100.0, 300.0, &["mule_pack"]), "a")],
            "objectives": [{"id": "o", "text": "Fill it", "main": true, "shown": true, "goal": {"k": "supply", "base": "bell", "item": "fuel", "amount": 2500.0}}]}));
        run(&mut w, 0.5);
        let c = ai::Ai::new(AiSpec::default(), Difficulty::Journeyman, 3).think(&w.view(0));
        let loads = c.iter().any(|c| matches!(c, Command::Load { squad, stock } if *squad == id(&w, "m") && stock.fuel > 0.0));
        loads
    };
    assert!(from(900.0), "a little less than the other depot has, and no journey to get it");
    assert!(!from(90.0));
}
#[test]
fn dust_rules_cannot_be_lost_once_the_wages_are_taken() {
    for won in [true, false] {
        let mut w = quiet("dust_rules", &[], Difficulty::Foreman);
        later(&mut w, 300.0);
        assert!(fired(&w, "convoy"));
        let c = w.squad_ix(id(&w, "convoy")).unwrap();
        if won {
            w.squads[c].ships.retain(|s| !s.is_hauler());
            calm(&mut w, 1.0);
        }
        assert_eq!(fired(&w, "won"), won);
        let c = w.squad_ix(id(&w, "convoy")).unwrap();
        w.squads[c].pos = v3(12.0, 0.0, 350.0);
        calm(&mut w, 2.0);
        assert_eq!(w.status == Status::Lost, !won, "the escort may go home without them");
    }
}
#[test]
fn the_convoy_stops_to_count_once_it_has_been_met_and_then_goes_on() {
    let mut w = quiet("dust_rules", &[], Difficulty::Journeyman);
    later(&mut w, 300.0);
    let c = id(&w, "convoy");
    let here = |w: &mut War| { let i = w.squad_ix(c).unwrap(); w.squads[i].pos = v3(225.0, 0.0, 255.0); run(w, 1.0); };
    here(&mut w);
    assert!(!fired(&w, "rest"), "nobody has touched it");
    // Met: a ship of its escort is gone.
    let i = w.squad_ix(c).unwrap();
    w.squads[i].ships[0].battles = 1;
    here(&mut w);
    assert!(fired(&w, "rest") && w.clock.is_some());
    calm(&mut w, 120.0);
    assert!(squad(&w, "convoy").pos.dist(v3(205.0, 0.0, 270.0)) < 12.0);
    calm(&mut w, 100.0);
    assert!(fired(&w, "onward") && squad(&w, "convoy").pos.dist(v3(205.0, 0.0, 270.0)) > 12.0);
}
#[test]
fn marked_drawings_comes_to_a_head() {
    let mut w = quiet("marked_drawings", &[], Difficulty::Foreman);
    calm(&mut w, 1.0);
    assert!(fired(&w, "beat"));
    for (k, wait) in [("thin", 420.0), ("bare", 300.0), ("walkout", 420.0), ("sortie", 90.0), ("back", 240.0)] {
        assert!(!fired(&w, k), "{k} too soon");
        later(&mut w, wait);
        assert!(fired(&w, k), "{k}");
    }
    let ai = &w.sides[1].ai.as_ref().unwrap().spec;
    assert!(ai.no_building && ai.stance == Stance::Full && state(&w, "shelves") == GoalState::Open);
    later(&mut w, 900.0);
    assert_eq!((walls(&w, "assay"), w.status), (0.0, Status::Running), "the door is open, and nobody has won by waiting");
    let yard = id(&w, "assay");
    assert!(squad(&w, "back").ships.iter().any(Ship::is_hauler));
    order(&mut w, "back", Task::Capture { base: yard }).unwrap();
    calm(&mut w, 240.0);
    assert!(fired(&w, "won") && w.base(yard).unwrap().side == 0);
    later(&mut w, 80.0);
    assert!(fired(&w, "third") && w.status == Status::Running);
    sink(&mut w, "third");
    calm(&mut w, 6.0);
    assert_eq!(w.status, Status::Won);
}
#[test]
fn the_foremans_yard_empties_step_by_step() {
    let mut w = quiet("foreman", &[], Difficulty::Foreman);
    later(&mut w, 1080.0);
    assert!(fired(&w, "tired") && w.sides[1].ai.as_ref().unwrap().spec.no_salvage && !fired(&w, "gate"));
    later(&mut w, 240.0);
    assert!(state(&w, "apprentices") == GoalState::Open && walls(&w, "bell") > 0.9);
    // Nothing happens until somebody fetches them.
    later(&mut w, 100.0);
    assert!(!fired(&w, "gate"));
    put(&mut w, "apprentices", 300.0, 225.0);
    assert!(fired(&w, "gate") && w.sides[1].ai.as_ref().unwrap().spec.no_building && walls(&w, "bell") <= 0.41);
    later(&mut w, 330.0);
    assert!(fired(&w, "patience") && squad(&w, "patience").side == 0);
    let i = w.base_ix(id(&w, "bell")).unwrap();
    w.bases[i].walls = 0.0;
    calm(&mut w, 1.0);
    assert!(fired(&w, "open_up"));
    calm(&mut w, 300.0);
    assert_eq!((walls(&w, "bell"), w.status), (0.0, Status::Running));
    hold(&mut w, "bell", 0);
    calm(&mut w, 6.0);
    assert_eq!(w.status, Status::Won);
}
#[test]
fn the_spring_fleet_comes_when_the_clock_says_and_a_second_van_follows_the_first() {
    let mut w = quiet("short_commons", &[("shared", 1)], Difficulty::Foreman);
    let i = w.base_ix(id(&w, "bell")).unwrap();
    w.bases[i].stock = Stock::new(500.0, 2600.0, 6100.0);
    calm(&mut w, 1.0);
    assert!(fired(&w, "full") && !fired(&w, "fleet"));
    let left = w.clock.as_ref().unwrap().1 - w.t();
    assert!((295.0..=300.0).contains(&left), "{left}");
    calm(&mut w, 25.0);
    assert!(fired(&w, "patience") && squad(&w, "patience").docked == Some(id(&w, "bell")), "Patience is there before the fleet is");
    later(&mut w, 280.0);
    assert!(fired(&w, "fleet"));
    // It is kept out of reach, so that only the vans are told of here.
    let f = w.squad_ix(id(&w, "fleet")).unwrap();
    w.squads[f].locked = true;
    w.squads[f].task = Task::Idle;
    later(&mut w, 230.0);
    assert!(fired(&w, "van"));
    later(&mut w, 430.0);
    assert!(!fired(&w, "van2"), "one van at a time");
    sink(&mut w, "van");
    assert!(fired(&w, "van2") && squad(&w, "van2").ships.iter().all(Ship::is_hauler));
    assert_eq!(w.status, Status::Running);
    let mut lost = w.clone();
    hold(&mut lost, "bell", 1);
    assert_eq!(lost.status, Status::Lost);
    sink(&mut w, "fleet");
    assert_eq!(w.status, Status::Won);
}
#[test]
fn the_larder_feeds_every_ember_ship_in_short_commons() {
    let mut w = quiet("short_commons", &[("shared", 1)], Difficulty::Journeyman);
    assert_eq!(w.sides[1].cut, 0.0);
    hold(&mut w, "larder", 0);
    assert!((w.sides[1].cut - 0.8).abs() < 0.01);
}
#[test]
fn the_crucible_empties_when_its_day_shift_sees_you() {
    for flags in [[("shared", 1)], [("cut", 1)]] {
        let mut w = quiet("the_crucible", &flags, Difficulty::Foreman);
        w.set_ai(0, None, Difficulty::Journeyman);
        later(&mut w, 1500.0);
        assert!(fired(&w, "alone") && w.sides[1].cut > 0.6);
        later(&mut w, 300.0);
        assert!(fired(&w, "everybody") && state(&w, "windows") == GoalState::Open);
        later(&mut w, 600.0);
        assert!(!fired(&w, "windows") && walls(&w, "crucible") > 0.9, "it waits until somebody goes there");
        put(&mut w, "everybody", 500.0, 250.0);
        assert!(fired(&w, "windows") && w.sides[1].ai.as_ref().unwrap().spec.no_building);
        put(&mut w, "everybody", 40.0, 300.0);
        later(&mut w, 550.0);
        assert!(fired(&w, "goods") && squad(&w, "goods").ships.iter().any(Ship::is_hauler));
        assert!(walls(&w, "crucible") <= 0.41 && w.status == Status::Running);
        let i = w.base_ix(id(&w, "crucible")).unwrap();
        w.bases[i].walls = 0.0;
        calm(&mut w, 1.0);
        w.command(0, Command::Choose { choice: "coats".into(), option: 0 }).unwrap();
        calm(&mut w, 300.0);
        assert!(fired(&w, "open_up") && walls(&w, "crucible") == 0.0);
        hold(&mut w, "crucible", 0);
        calm(&mut w, 7.0);
        assert_eq!(w.status, Status::Won);
    }
}
#[test]
fn sorrel_walks_out_to_be_met_and_is_not_left_standing_there() {
    let mut w = War::with_past(&campaign::mission("the_crucible").unwrap().after(&[("shared".to_string(), 1)].into()), 3, Difficulty::Journeyman, Past { flags: [("shared".to_string(), 1)].into(), ..Default::default() });
    calm(&mut w, 1.0);
    let m = id(&w, "marshal");
    w.squads.retain(|q| q.side == 0 || q.id == m);
    let i = w.squad_ix(m).unwrap();
    assert!(w.squads[i].locked);
    w.fired.insert("windows".into(), w.t() - 300.0);
    calm(&mut w, 1.0);
    let bell = id(&w, "bell");
    assert!(state(&w, "sorrel") == GoalState::Open && squad(&w, "marshal").task == Task::Raid { base: bell });
    let i = w.squad_ix(m).unwrap();
    w.squads[i].pos = v3(400.0, 0.0, 30.0);
    w.fired.insert("sorrel".into(), w.t() - 240.0);
    calm(&mut w, 1.0);
    assert!(!squad(&w, "marshal").locked, "dry and far from home, it goes back to a dock like anybody else");
    sink(&mut w, "marshal");
    assert_eq!(state(&w, "sorrel"), GoalState::Done);
}

// ---- nobody says what is not so, however fast or slow the player is ------------------------------------
fn said(w: &War, words: &str) -> usize {
    w.story.iter().filter(|l| l.text.contains(words)).count()
}
fn left(w: &War) -> Option<f32> {
    w.clock.as_ref().map(|c| c.1 - w.t())
}
fn yard_full(w: &mut War) {
    let i = w.base_ix(id(w, "bell")).unwrap();
    w.bases[i].stock.fuel = 2600.0;
    w.bases[i].stock.ammo = 6100.0;
    calm(w, 1.0);
    assert!(fired(w, "full"));
}
/// Short Commons with the clock at `t`, Bell Yard not full yet, and the fleet (once it is there) standing still.
fn commons(t: f32, level: Difficulty) -> War {
    let mut w = quiet("short_commons", &[("shared", 1)], level);
    let i = w.base_ix(id(&w, "bell")).unwrap();
    w.bases[i].stock = Stock::new(500.0, 0.0, 0.0);
    let gap = t - w.t();
    later(&mut w, gap - 1.0);
    if let Some(i) = w.squad_ix(w.keys.get("fleet").copied().unwrap_or(0)) {
        w.squads[i].task = Task::Idle;
    }
    w
}
const LEVELS: [Difficulty; 4] = [Difficulty::Apprentice, Difficulty::Journeyman, Difficulty::Master, Difficulty::Foreman];
#[test]
fn bell_yard_filled_early_brings_the_fleet_in_five_minutes() {
    for level in LEVELS {
        for t in [60.0, 900.0, 1790.0] {
            let mut w = commons(t, level);
            yard_full(&mut w);
            assert!(said(&w, "Five minutes") == 1 && (298.0..=300.0).contains(&left(&w).unwrap()), "{level:?} {t}: {:?}", w.clock);
            let due = w.clock.as_ref().unwrap().1;
            // The raiders on the road are not what this is about.
            later(&mut w, 285.0);
            w.pending = None;
            w.squads.retain(|q| q.side == 0);
            assert!(!fired(&w, "fleet") && w.clock.is_some());
            calm(&mut w, 15.0);
            assert!((w.fired["fleet"] - due).abs() <= 1.0 && w.clock.is_none(), "{level:?} {t}");
            assert_eq!((said(&w, "last battle early"), said(&w, "not full yet")), (1, 0));
        }
    }
}
#[test]
fn bell_yard_filled_after_thirty_minutes_leaves_the_clock_alone() {
    for level in LEVELS {
        for t in [1801.0, 2080.0] {
            let mut w = commons(t, level);
            let due = w.clock.as_ref().unwrap().1;
            yard_full(&mut w);
            assert!(w.clock.as_ref().unwrap().1 == due && due == 2100.0, "the fleet comes no sooner and no later");
            assert_eq!((said(&w, "Five minutes"), said(&w, "That clock still stands")), (0, 1));
            let wait = left(&w).unwrap();
            later(&mut w, wait);
            assert!((w.fired["fleet"] - due).abs() <= 1.0 && said(&w, "Five minutes") == 0 && w.clock.is_none(), "{level:?} {t}");
        }
    }
}
#[test]
fn bell_yard_filled_with_the_fleet_there_starts_no_clock() {
    let mut w = commons(2105.0, Difficulty::Journeyman);
    assert!(fired(&w, "fleet") && said(&w, "not full yet") == 1 && said(&w, "last battle early") == 0);
    yard_full(&mut w);
    assert!(w.clock.is_none());
    assert_eq!((said(&w, "Five minutes"), said(&w, "still out there"), state(&w, "spring")), (0, 1, GoalState::Open));
    sink(&mut w, "fleet");
    assert_eq!((w.status, state(&w, "spring"), said(&w, "fill the yard.")), (Status::Won, GoalState::Done, 1), "said once, when the fleet came");
}
#[test]
fn bell_yard_filled_with_the_fleet_beaten_ends_it() {
    let mut w = commons(2105.0, Difficulty::Journeyman);
    sink(&mut w, "fleet");
    assert_eq!((w.status, state(&w, "spring"), said(&w, "All we've got to do now is fill the yard")), (Status::Running, GoalState::Done, 1));
    later(&mut w, 230.0);
    assert!(fired(&w, "van") && said(&w, "behind them") == 0 && said(&w, "all on its own") == 1);
    yard_full(&mut w);
    assert_eq!((w.status, said(&w, "Five minutes"), said(&w, "still out there"), w.clock.is_none()), (Status::Won, 0, 0, true));
}
/// Every countdown to somebody's coming ends when they do come, at every setting.
#[test]
fn clocks_end_when_they_say() {
    for level in LEVELS {
        let ends = |w: &mut War, k: &str, by: f32| {
            let due = w.clock.as_ref().unwrap_or_else(|| panic!("a clock before {k}")).1;
            later(w, due - w.t() - 5.0);
            assert!(!fired(w, k), "{level:?} {k} too soon");
            calm(w, 6.0);
            assert!((w.fired[k] - due).abs() <= by, "{level:?} {k}: {} for {due}", w.fired[k]);
        };
        let mut w = quiet("two_kettles", &[], level);
        calm(&mut w, 30.0);
        w.command(0, Command::Choose { choice: "shelter".into(), option: 0 }).unwrap();
        for k in ["a1", "a2", "a3"] {
            ends(&mut w, k, 1.0);
        }
        let mut w = quiet("dust_rules", &[], level);
        ends(&mut w, "scouts", 1.0);
    }
}
#[test]
fn slip_fours_raid_is_there_when_the_clock_says_and_the_clock_goes_with_it() {
    for level in LEVELS {
        let mut w = quiet("slip_four", &[], level);
        hold(&mut w, "slip4", 0);
        w.squads.clear();
        later(&mut w, 260.0);
        let due = w.clock.as_ref().unwrap().1;
        let raid = id(&w, "raid");
        let p = w.base(id(&w, "slip4")).unwrap().pos;
        while w.pending.is_none() && w.squad(raid).unwrap().pos.dist(p) > 16.0 {
            w.step(TICK);
        }
        assert!((w.t() - due).abs() < 8.0, "{level:?}: there at {}, and the clock says {due}", w.t());
        // Beaten on the way in, it takes the clock with it.
        w.clock = Some(("Raid arrives".into(), w.t() + 30.0));
        sink(&mut w, "raid");
        assert!(fired(&w, "beaten") && w.clock.is_none());
    }
}
/// A mission as it opens, with everybody on the map and nobody moving.
fn opened(id: &str, flags: &[(&str, i32)]) -> War {
    let flags: BTreeMap<String, i32> = flags.iter().map(|(k, n)| (k.to_string(), *n)).collect();
    let mut w = War::with_past(&campaign::mission(id).unwrap().after(&flags), 3, Difficulty::Journeyman, Past { flags, ..Default::default() });
    if let Some(a) = &mut w.sides[1].ai {
        a.spec.stance = Stance::Hold;
    }
    calm(&mut w, 1.0);
    w
}
fn cut_up(w: &mut War, name: &str, side: u8) {
    let known: Vec<Id> = w.wrecks.iter().filter(|x| x.name == name).map(|x| x.id).collect();
    w.wrecks.retain(|x| x.name != name);
    known.iter().for_each(|k| { w.fetched.insert(*k, side); });
    w.stripped[side as usize].push(name.into());
    w.sides[side as usize].tally.salvaged += 1;
    calm(w, 1.0);
}
#[test]
fn clocking_off_told_as_it_happens() {
    for late in [false, true] {
        let mut w = opened("clocking_off", &[]);
        if late {
            later(&mut w, 140.0);
            assert!(fired(&w, "late"));
        }
        let i = w.squad_ix(id(&w, "stubborn")).unwrap();
        let d = ai::feed_guns(&w.squads[i].ships[0].design).unwrap();
        w.squads[i].ships[0] = Ship::new(w.squads[i].ships[0].id, "Stubborn", d);
        calm(&mut w, 1.0);
        assert_eq!((said(&w, "Contact. One corvette"), said(&w, "still at the door")), (!late as usize, late as usize));
        // The bailiffs first and the patrol after: the hauler is still told to go all the way.
        put(&mut w, "stubborn", 185.0, 165.0);
        sink(&mut w, "bailiffs");
        assert!(fired(&w, "ahead") && !fired(&w, "won2"));
        sink(&mut w, "clerks");
        assert!(fired(&w, "won1") && fired(&w, "won2") && matches!(&squad(&w, "mule").task, Task::Go { path } if path.last().unwrap().x > 380.0));
    }
}
#[test]
fn slip_four_told_as_it_happens() {
    let mut w = opened("slip_four", &[]);
    cut_up(&mut w, "Somebody Else", 0);
    hold(&mut w, "slip4", 0);
    sink(&mut w, "gleaners");
    assert!(fired(&w, "cleared") && said(&w, "Send the Mule in") == 0, "it is there already");
    assert_eq!(state(&w, "barge"), GoalState::Open, "that was another wreck");
    cut_up(&mut w, "Old crane barge", 0);
    assert_eq!(state(&w, "barge"), GoalState::Done);
    for way in ["asleep", "empty", "taken"] {
        let mut w = w.clone();
        if way == "taken" {
            hold(&mut w, "shed", 0);
        }
        if way != "asleep" {
            sink(&mut w, "shedders");
        }
        later(&mut w, 215.0);
        sink(&mut w, "raid");
        assert!(fired(&w, "beaten"));
        assert_eq!((said(&w, "crew at home"), said(&w, "nobody at home")), ((way == "asleep") as usize, (way == "empty") as usize));
        // Won without building anything: the job is dropped, and nobody says it was done.
        hold(&mut w, "shed", 0);
        later(&mut w, 175.0);
        assert_eq!((w.status, state(&w, "build")), (Status::Won, GoalState::Hidden));
    }
}
#[test]
fn finders_told_as_it_happens() {
    // The tenth wreck found and taken long before anybody mentions it does not end the night, and is not announced again.
    let mut w = opened("finders", &[]);
    sink(&mut w, "print");
    cut_up(&mut w, "Quiet Partner", 0);
    later(&mut w, 110.0);
    assert!(said(&w, "Small Print's crossing") == 0 && state(&w, "print") == GoalState::Failed && w.status == Status::Running);
    cut_up(&mut w, "Second Mortgage", 1);
    assert_eq!(state(&w, "brain"), GoalState::Failed);
    w.sides[0].tally.salvaged = 5;
    calm(&mut w, 1.0);
    later(&mut w, 10.0);
    sink(&mut w, "weigh");
    calm(&mut w, 5.0);
    assert_eq!((w.status, said(&w, "There's a tenth"), w.flags.get("small_print")), (Status::Won, 0, None));
    // Ember finding the tenth is news only to somebody who has heard of it.
    for heard in [true, false] {
        let mut w = opened("finders", &[]);
        if !heard {
            cut_up(&mut w, "Quiet Partner", 1);
        }
        later(&mut w, 110.0);
        w.sides[0].tally.salvaged = 5;
        calm(&mut w, 1.0);
        later(&mut w, 10.0);
        sink(&mut w, "weigh");
        calm(&mut w, 4.0);
        if heard {
            cut_up(&mut w, "Quiet Partner", 1);
        }
        calm(&mut w, 4.0);
        let n = heard as usize;
        assert_eq!((w.status, said(&w, "There's a tenth"), said(&w, "whispering's stopped")), (Status::Won, n, n));
        assert_eq!(state(&w, "partner"), if heard { GoalState::Failed } else { GoalState::Hidden });
    }
    // Small Print shot down after the fifth wreck sends no thanks.
    for spared in [true, false] {
        let mut w = opened("finders", &[]);
        later(&mut w, 110.0);
        w.sides[0].tally.salvaged = 5;
        calm(&mut w, 1.0);
        later(&mut w, 10.0);
        sink(&mut w, "weigh");
        if !spared {
            sink(&mut w, "print");
        }
        calm(&mut w, 4.0);
        cut_up(&mut w, "Quiet Partner", 0);
        calm(&mut w, 4.0);
        assert_eq!((w.status, w.flags.contains_key("small_print"), state(&w, "print") == GoalState::Done), (Status::Won, spared, spared));
    }
}
#[test]
fn kilns_tanker_is_stopped_when_the_tanker_is() {
    let mut w = quiet("kiln", &[], Difficulty::Journeyman);
    later(&mut w, 285.0);
    let i = w.squad_ix(id(&w, "tanker")).unwrap();
    assert_eq!(state(&w, "tanker"), GoalState::Open);
    w.squads[i].ships.retain(|s| !s.is_hauler());
    put(&mut w, "tanker", 300.0, 352.0);
    put(&mut w, "tanker", 10.0, 372.0);
    assert_eq!((state(&w, "tanker"), said(&w, "Tanker Six has stopped"), said(&w, "Tanker's away")), (GoalState::Done, 0, 0), "its escort is not the tanker");
}
#[test]
fn dust_rules_told_as_it_happens() {
    let start = || {
        let mut w = quiet("dust_rules", &[], Difficulty::Journeyman);
        cut_up(&mut w, "Outrider", 0);
        later(&mut w, 300.0);
        w
    };
    let wages = |w: &mut War| {
        let c = w.squad_ix(id(w, "convoy")).unwrap();
        w.squads[c].ships.retain(|s| !s.is_hauler());
        calm(w, 1.0);
    };
    for crates in [true, false] {
        let mut w = start();
        // Struck once: it stops to count, and the clock for that goes when it is beaten.
        let c = w.squad_ix(id(&w, "convoy")).unwrap();
        w.squads[c].ships[0].battles = 1;
        put(&mut w, "convoy", 225.0, 255.0);
        assert!(fired(&w, "rest") && w.clock.is_some());
        wages(&mut w);
        assert!(fired(&w, "won") && w.clock.is_none() && state(&w, "crates") == GoalState::Open, "an outrider carries no wages");
        sink(&mut w, "convoy");
        later(&mut w, 35.0);
        sink(&mut w, "coll");
        if crates {
            cut_up(&mut w, "Wages, South", 0);
            assert_eq!(state(&w, "crates"), GoalState::Done);
        }
        later(&mut w, 570.0);
        assert!(fired(&w, "half"));
        assert_eq!((said(&w, "Hang on. These crates"), said(&w, "Ember's pay list")), (crates as usize, !crates as usize));
        assert!((left(&w).unwrap() - 100.0).abs() < 2.0);
        later(&mut w, 100.0);
        put(&mut w, "barge", 12.0, 350.0);
        assert_eq!((said(&w, "half by us"), said(&w, "paid by Ember after all")), (crates as usize, !crates as usize));
        let end = campaign::said(&w.spec.debrief, &w.flags);
        assert_eq!(end.iter().filter(|l| l.text.starts_with("The pay was real")).count(), 1);
        assert_eq!(end.iter().any(|l| l.text.contains("Crates of it")), crates);
    }
}
/// The beta's script never raised the flag that its new closing talk asks for.
#[test]
fn a_beta_save_of_dust_rules_ends_with_what_happened() {
    for home in ["crates", "barge", ""] {
        let mut c = campaign::Campaign::new(5, Difficulty::Journeyman);
        c.next = campaign::missions().iter().position(|m| m.id == "dust_rules").unwrap();
        let mut w = c.start().unwrap();
        w.spec.triggers.iter_mut().for_each(|t| t.then.retain(|a| !matches!(a, Act::Flag { flag, .. } if flag == "crates")));
        w.objectives.iter_mut().filter(|o| o.id == home).for_each(|o| o.state = GoalState::Done);
        w.act(Act::Win);
        let end = c.finish(&w).unwrap().lines;
        assert_eq!(end.iter().filter(|l| l.text.starts_with("The pay was real")).count(), 1);
        assert_eq!(end.iter().any(|l| l.text.contains("still out there")), home.is_empty(), "{home}");
    }
}
#[test]
fn the_ferry_can_be_helped_as_long_as_it_is_there() {
    let mut w = opened("dead_weight", &[]);
    later(&mut w, 340.0);
    w.pending = None;
    w.squads.retain(|q| q.side == 0);
    put(&mut w, "patience", 690.0, 190.0);
    assert!(fired(&w, "home") && state(&w, "ferry") == GoalState::Open);
    put(&mut w, "lark", 430.0, 322.0);
    assert_eq!((state(&w, "ferry"), w.flags["ferry_safe"]), (GoalState::Done, 1));
}
#[test]
fn marked_drawings_told_as_it_happens() {
    let mut w = opened("marked_drawings", &[]);
    cut_up(&mut w, "Somebody Else", 0);
    assert_eq!(state(&w, "evidence"), GoalState::Open);
    let mut slow = w.clone();
    sink(&mut slow, "red");
    assert_eq!(said(&slow, "nobody home"), 1);
    hold(&mut slow, "tanks", 0);
    assert!(fired(&slow, "second"));
    // The yard first, then the tanks: nobody comes out of a yard that is ours.
    hold(&mut w, "assay", 0);
    assert_eq!((state(&w, "first"), state(&w, "new")), (GoalState::Hidden, GoalState::Hidden), "not done, and not needed any more");
    hold(&mut w, "tanks", 0);
    sink(&mut w, "red");
    assert!(fired(&w, "beat") && !fired(&w, "second") && said(&w, "nobody home") == 0);
}
#[test]
fn two_kettles_told_as_it_happens() {
    for held in [true, false] {
        let mut w = quiet("two_kettles", &[], Difficulty::Journeyman);
        calm(&mut w, 30.0);
        w.command(0, Command::Choose { choice: "shelter".into(), option: 1 }).unwrap();
        for _ in 0..3 {
            later(&mut w, 180.0);
        }
        assert!(fired(&w, "a4"));
        for k in ["a1", "a2", "a4", "a3"] {
            if held || k != "a3" {
                sink(&mut w, k);
            }
        }
        assert_eq!((said(&w, "One left"), said(&w, "all four waves")), (0, held as usize));
        if held {
            continue;
        }
        hold(&mut w, "kiln", 1);
        later(&mut w, 600.0);
        assert!(fired(&w, "tired") && said(&w, "break off") == 0 && w.status == Status::Running, "the fight for Kiln goes on");
        hold(&mut w, "kiln", 0);
        calm(&mut w, 5.0);
        assert_eq!((w.status, said(&w, "break off")), (Status::Won, 1));
    }
}
#[test]
fn the_spike_turns_barges_round_only_while_there_are_some() {
    for t in [100.0, 1100.0] {
        let mut w = quiet("foreman", &[], Difficulty::Journeyman);
        later(&mut w, t);
        hold(&mut w, "spike", 0);
        assert!(state(&w, "spike") == GoalState::Done && said(&w, "just turned round") == (t < 1000.0) as usize);
    }
}
#[test]
fn night_shift_told_as_it_happens() {
    for when in ["before", "in time", "too late"] {
        let mut w = opened("night_shift", &[]);
        w.squads.retain(|q| q.side == 0);
        let i = w.base_ix(id(&w, "time")).unwrap();
        w.bases[i].stock.fuel = 500.0;
        calm(&mut w, 1.0);
        assert!(!fired(&w, "lights"), "nobody has asked for it yet");
        if when == "before" {
            hold(&mut w, "office", 0);
        }
        put(&mut w, "lark", 310.0, 180.0);
        w.command(0, Command::Choose { choice: "foreman".into(), option: 0 }).unwrap();
        calm(&mut w, 1.0);
        assert!(fired(&w, "lights"));
        put(&mut w, "lark", 75.0, 190.0);
        put(&mut w, "night", 75.0, 190.0);
        for wait in [56.0, 13.0, 100.0, 130.0] {
            if when == "in time" && wait == 100.0 {
                hold(&mut w, "office", 0);
            }
            later(&mut w, wait);
            w.pending = None;
            w.squads.retain(|q| q.side == 0);
        }
        assert_eq!(said(&w, "I know where they're coming from"), (when != "before") as usize);
        assert_eq!((fired(&w, "b3"), fired(&w, "b3s")), (when == "too late", when != "too late"));
        if when == "too late" {
            hold(&mut w, "office", 0);
        }
        assert_eq!((said(&w, "only wanted a signature"), said(&w, "Signed.")), ((when != "too late") as usize, (when == "too late") as usize));
    }
}
#[test]
fn the_larder_is_not_found_twice_and_tallow_is_lit_by_us() {
    // Nobody lights a town by waiting.
    let mut w = quiet("short_commons", &[("shared", 1)], Difficulty::Apprentice);
    w.squads.clear();
    calm(&mut w, 900.0);
    let b = w.base(id(&w, "tallow")).unwrap();
    assert!(b.stock.fuel == 0.0 && b.stock.scrap > 100.0 && state(&w, "tallow") == GoalState::Open);
    let mut w = opened("short_commons", &[("shared", 1)]);
    hold(&mut w, "larder", 0);
    w.squads.retain(|q| q.side == 0);
    hold(&mut w, "tallow", 1);
    let i = w.base_ix(id(&w, "tallow")).unwrap();
    w.bases[i].stock.fuel = 700.0;
    later(&mut w, 290.0);
    assert!(state(&w, "larder") == GoalState::Done && said(&w, "Found where they eat") == 0 && !fired(&w, "tallow"));
    hold(&mut w, "tallow", 0);
    assert!(fired(&w, "tallow"));
}
#[test]
fn sorrel_goes_home_when_she_is_let_go() {
    let mut w = opened("the_crucible", &[("shared", 1)]);
    let m = id(&w, "marshal");
    w.squads.retain(|q| q.side == 0 || q.id == m);
    w.fired.insert("windows".into(), w.t() - 300.0);
    calm(&mut w, 1.0);
    assert_eq!(state(&w, "sorrel"), GoalState::Open);
    let i = w.base_ix(id(&w, "crucible")).unwrap();
    w.bases[i].walls = 0.0;
    calm(&mut w, 1.0);
    w.command(0, Command::Choose { choice: "terms".into(), option: 0 }).unwrap();
    calm(&mut w, 1.0);
    assert_eq!(state(&w, "sorrel"), GoalState::Hidden, "there is nobody left to meet");
    later(&mut w, 300.0);
    assert!(squad(&w, "marshal").locked, "nobody calls her back");
    sink(&mut w, "marshal");
    assert_eq!(said(&w, "a proper fight. Thank you"), 0);
    // The other way round from the bellows: both held, then one lost and taken back.
    let mut w = opened("the_crucible", &[("shared", 1)]);
    w.squads.retain(|q| q.side == 0);
    hold(&mut w, "coke", 0);
    hold(&mut w, "bellows", 0);
    assert!(fired(&w, "starved"));
    hold(&mut w, "coke", 1);
    assert_eq!(said(&w, "The Bellows is ours"), 0, "that is old news");
}
