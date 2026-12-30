use super::super::{gen::*, standin};
use super::*;
use crate::rng::Rng;
use std::path::PathBuf;

/// A war that has everything in it: battles behind it and one waiting, wrecks, builds, an unanswered mission.
fn lived_in() -> War {
    let mut w = War::new(&conquest(&ConquestSetup { size: MapSize::Small, seed: 4, ..Default::default() }), 4, Difficulty::Journeyman);
    w.set_ai(0, Some(AiSpec::default()), Difficulty::Journeyman);
    for _ in 0..4000 {
        w.step(1.0);
        if w.pending.is_some() {
            if w.last.is_some() && !w.wrecks.is_empty() && w.bases.iter().any(|b| !b.queue.is_empty()) {
                return w;
            }
            w.autoplay_with(standin::run);
        }
    }
    panic!("no battle in this war");
}
fn half_a_campaign() -> Campaign {
    let mut c = Campaign::new(9, Difficulty::Journeyman);
    for _ in 0..5 {
        let mut w = c.start().unwrap();
        w.squads.iter_mut().filter(|q| q.side == 0).for_each(|q| q.ships[0].battles = 1);
        w.status = Status::Won;
        c.finish(&w).unwrap();
    }
    c
}
/// Plays on for a while and looks at it from both sides, as the screen would.
fn go_on(w: &mut War, secs: u32) {
    for _ in 0..secs {
        w.step(1.0);
        w.autoplay_with(standin::run);
        w.view(0);
        w.view(1);
    }
}
#[test]
fn a_war_from_older_rules_goes_on_under_todays() {
    let mut w = lived_in();
    let q = w.squads.iter().position(|q| !q.ships[0].design.inside.is_empty()).unwrap();
    let d = &mut w.squads[q].ships[0].design;
    d.main = d.best_computer(|_| true);
    w.squads[q].ships[0].sum = sum_up(&w.squads[q].ships[0].design);
    let mut v: Value = serde_json::from_str(&w.to_save().unwrap()).unwrap();
    v["rules"] = 0.into();
    v["pending"]["setup"]["rules"] = 0.into();
    v["last"]["before"]["rules"] = 0.into();
    v["last"]["before"]["pending"]["setup"]["rules"] = 0.into();
    // A part that has since been taken out of the game comes off its ship; the ship stays.
    let ship = &mut v["squads"][q]["ships"][0];
    let mut whistle = ship["design"]["inside"][0].clone();
    whistle["part"] = "steam_whistle".into();
    ship["design"]["inside"].as_array_mut().unwrap().insert(0, whistle);
    ship["condition"]["rooms"].as_array_mut().unwrap().insert(0, serde_json::json!(0.25));
    ship["design"]["main"] = (w.squads[q].ships[0].design.main.unwrap() + 1).into();
    let mut o = War::from_save(&v.to_string()).unwrap();
    assert!(o.squads[q].ships[0] == w.squads[q].ships[0], "the rest of the ship, its wounds and its main computer are as they were");
    assert!(o.rules == RULES_VERSION && o.last.as_ref().unwrap().before.rules == RULES_VERSION);
    let p = o.pending().unwrap();
    assert_eq!(p.setup.rules, RULES_VERSION);
    o.resolve(p.id, &crate::battle::run(&p.setup)).unwrap();
    go_on(&mut o, 60);
    let c = half_a_campaign();
    let mut v = serde_json::to_value(&c).unwrap();
    v["rules"] = 0.into();
    let o = Campaign::from_save(&v.to_string()).unwrap();
    assert!(o == c, "nothing of the campaign is lost");
    go_on(&mut o.start().unwrap(), 20);
}
#[test]
fn a_save_from_a_newer_version_is_refused_politely_whatever_its_shape() {
    for t in [serde_json::json!({"rules": RULES_VERSION + 1, "what": "ever"}).to_string(), format!("{{\"rules\":{}}}", u64::MAX)] {
        assert!(War::from_save(&t).unwrap_err().contains("newer version"));
        assert!(Campaign::from_save(&t).unwrap_err().contains("newer version"));
    }
}
#[test]
fn a_war_with_a_broken_number_is_never_written() {
    let mut w = lived_in();
    w.squads[0].pos.x = f32::NAN;
    assert!(w.to_save().is_err());
    w.squads[0].pos.x = 1.0;
    assert!(w.to_save().is_ok());
}

// ---- hostile files ------------------------------------------------------------------------------
fn count(v: &Value) -> usize {
    1 + match v {
        Value::Array(a) => a.iter().map(count).sum(),
        Value::Object(o) => o.values().map(count).sum(),
        _ => 0,
    }
}
fn nth<'a>(v: &'a mut Value, n: &mut usize) -> Option<&'a mut Value> {
    if *n == 0 {
        return Some(v);
    }
    *n -= 1;
    match v {
        Value::Array(a) => a.iter_mut().find_map(|x| nth(x, n)),
        Value::Object(o) => o.values_mut().find_map(|x| nth(x, n)),
        _ => None,
    }
}
fn harm(v: &mut Value, all: usize, rng: &mut Rng) {
    let mut at = rng.next_u64() as usize % all;
    let Some(x) = nth(v, &mut at) else { return };
    let k = rng.next_u64() % 12;
    match (k, &mut *x) {
        (0..=4, Value::Number(_)) => *x = [serde_json::json!(-1), 0.into(), 4_000_000_000u32.into(), serde_json::json!(1e30), serde_json::json!(-7.5e8), 255.into(), serde_json::json!(0.0001)][rng.next_u64() as usize % 7].clone(),
        (0..=2, Value::Array(a)) => a.clear(),
        (3..=5, Value::Array(a)) if !a.is_empty() => a.push(a[0].clone()),
        (6..=8, Value::Array(a)) => { a.pop(); }
        (0..=5, Value::Object(o)) => { if let Some(k) = o.keys().nth(rng.next_u64() as usize % o.len().max(1)).cloned() { o.remove(&k); } }
        (0..=6, Value::String(s)) => s.push_str("\u{202e}x"),
        (7, _) => *x = Value::Null,
        (8, _) => *x = "words".into(),
        (9, _) => *x = Value::Array(vec![]),
        (10, _) => *x = true.into(),
        _ => *x = serde_json::json!(3),
    }
}
fn torn(text: &str, rng: &mut Rng) -> String {
    let mut b = text.as_bytes().to_vec();
    if rng.next_u64() % 2 == 0 {
        b.truncate(rng.next_u64() as usize % b.len());
    }
    for _ in 0..rng.next_u64() % 4 {
        if !b.is_empty() {
            let i = rng.next_u64() as usize % b.len();
            b[i] = rng.next_u64() as u8;
        }
    }
    String::from_utf8_lossy(&b).into_owned()
}
fn plain(e: &str) {
    assert!(e.ends_with('.') && !e.contains("line ") && !e.contains('`') && !e.contains("column") && e.len() < 120, "not for a player: {e}");
}
/// `HARM=5000 cargo test --release hostile` looks further.
fn tries(n: u64) -> u64 {
    std::env::var("HARM").ok().and_then(|x| x.parse().ok()).unwrap_or(n)
}
#[test]
fn hostile_war_saves_are_refused_or_can_be_played() {
    let text = lived_in().to_save().unwrap();
    let whole: Value = serde_json::from_str(&text).unwrap();
    let all = count(&whole);
    let (mut refused, mut played, mut fell) = (0, 0, vec![]);
    for seed in 0..tries(300) {
        let mut rng = Rng::new(seed);
        let t = if seed % 5 == 0 { torn(&text, &mut rng) } else {
            let mut v = whole.clone();
            for _ in 0..1 + rng.next_u64() % 3 {
                harm(&mut v, all, &mut rng);
            }
            v.to_string()
        };
        let r = std::panic::catch_unwind(|| match War::from_save(&t) {
            Err(e) => { plain(&e); false }
            Ok(mut w) => {
                go_on(&mut w, 12);
                w.to_save().is_ok()
            }
        });
        match r {
            Ok(true) => played += 1,
            Ok(false) => refused += 1,
            Err(_) => fell.push(seed),
        }
    }
    println!("{refused} refused, {played} played");
    assert!(fell.is_empty(), "these seeds broke the rules engine: {fell:?}");
    assert!(refused > 0 && played > 0);
}
#[test]
fn hostile_campaign_saves_are_refused_or_can_be_played() {
    let text = half_a_campaign().to_save().unwrap();
    let whole: Value = serde_json::from_str(&text).unwrap();
    let all = count(&whole);
    let mut fell = vec![];
    for seed in 0..tries(150) {
        let mut rng = Rng::new(seed);
        let t = if seed % 5 == 0 { torn(&text, &mut rng) } else {
            let mut v = whole.clone();
            harm(&mut v, all, &mut rng);
            v.to_string()
        };
        let r = std::panic::catch_unwind(|| match Campaign::from_save(&t) {
            Err(e) => plain(&e),
            Ok(c) => {
                if let Some(mut w) = c.start() {
                    go_on(&mut w, 2);
                }
                c.briefing();
                c.to_save().unwrap();
            }
        });
        if r.is_err() {
            fell.push(seed);
        }
    }
    assert!(fell.is_empty(), "these seeds broke the rules engine: {fell:?}");
}

// ---- saves of every version ---------------------------------------------------------------------
// One war and one campaign written by each version of the rules, kept for good. A change that cannot read them would
// have ended somebody's campaign.
fn kept(rules: u32, what: &str) -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR")).join(format!("old_saves/{what}_{rules}.z"))
}
#[test]
fn saves_of_every_version_still_open() {
    for rules in 1..=RULES_VERSION {
        let read = |what: &str| -> String {
            let b = std::fs::read(kept(rules, what)).unwrap_or_else(|_| {
                panic!("\nThere is no kept save of rules {rules}. Run this once and commit what it writes to core/old_saves/:\n  cargo test --release -p sd_core keep_saves_of_this_version -- --ignored\n")
            });
            String::from_utf8(miniz_oxide::inflate::decompress_to_vec(&b).unwrap()).unwrap()
        };
        let help = "a save of an older version no longer opens. New fields need #[serde(default)], and old names must go on being understood";
        let mut w = War::from_save(&read("war")).unwrap_or_else(|e| panic!("rules {rules}: {e} {help}"));
        let p = w.pending().expect("it was saved with a battle waiting");
        w.resolve(p.id, &crate::battle::run(&p.setup)).unwrap();
        go_on(&mut w, 60);
        let c = Campaign::from_save(&read("campaign")).unwrap_or_else(|e| panic!("rules {rules}: {e} {help}"));
        assert!(c.next == 5 && !c.veterans.is_empty());
        go_on(&mut c.start().unwrap(), 10);
    }
}
#[test]
#[ignore = "writes files: only after raising RULES_VERSION"]
fn keep_saves_of_this_version() {
    for (what, text) in [("war", lived_in().to_save().unwrap()), ("campaign", half_a_campaign().to_save().unwrap())] {
        let to = kept(RULES_VERSION, what);
        assert!(!to.exists(), "{} is already kept, and stays as it is", to.display());
        std::fs::write(to, miniz_oxide::deflate::compress_to_vec(text.as_bytes(), 9)).unwrap();
    }
}
/// Missions half done, as the beta (0.9.0-beta.2) kept them. A save carries its own script, so changing a mission must not end it.
const BETA: [(&str, u32, bool); 5] = [("marked_drawings", 700, false), ("foreman", 600, false), ("short_commons", 500, true), ("the_crucible", 1600, true), ("the_crucible", 700, false)];
fn beta(id: &str, shared: bool) -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR")).join(format!("old_saves/beta2_{id}{}.z", if shared { "_shared" } else { "" }))
}
#[test]
#[ignore = "writes files: was run once, on the missions as the beta had them"]
fn keep_missions_of_the_beta() {
    for (id, secs, shared) in BETA {
        let to = beta(id, shared);
        assert!(!to.exists(), "{} is already kept, and stays as it is", to.display());
        let flags = if shared { [("shared".to_string(), 1)].into() } else { Default::default() };
        let map = campaign::mission(id).unwrap().after(&flags);
        let played = |seed| {
            let mut w = War::with_past(&map, seed, Difficulty::Journeyman, Past { flags: flags.clone(), ..Default::default() });
            w.set_ai(0, Some(AiSpec::default()), Difficulty::Journeyman);
            while w.t() < secs as f32 && w.status == Status::Running {
                w.step(1.0);
                w.autoplay();
            }
            w
        };
        let mut w = (5..40).map(played).find(|w| w.status == Status::Running).expect("one that is not over yet");
        w.set_ai(0, None, Difficulty::Journeyman);
        std::fs::write(to, miniz_oxide::deflate::compress_to_vec(w.to_save().unwrap().as_bytes(), 9)).unwrap();
    }
}
#[test]
fn a_beta_save_from_inside_a_mission_goes_on_by_its_own_script() {
    for (id, _, shared) in BETA {
        let b = std::fs::read(beta(id, shared)).unwrap();
        let text = String::from_utf8(miniz_oxide::inflate::decompress_to_vec(&b).unwrap()).unwrap();
        let mut w = War::from_save(&text).unwrap_or_else(|e| panic!("{id}: {e}"));
        let (script, t) = (w.spec.clone(), w.t());
        w.set_ai(0, Some(AiSpec::default()), Difficulty::Journeyman);
        go_on(&mut w, 600);
        assert!(w.t() > t && w.spec == script, "{id}: the mission it was saved in is the mission it goes on with");
        // Finished today, it counts for a campaign from the beta.
        let mut c = Campaign::new(5, Difficulty::Journeyman);
        c.next = campaign::missions().iter().position(|m| m.id == id).unwrap();
        w.status = Status::Won;
        assert!(c.finish(&w).unwrap().won);
    }
}
