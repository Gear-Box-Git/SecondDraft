//! Thin bridge between Godot and the rules engine.
//!
//! Cold data crosses as JSON text; everything drawn each frame crosses as packed floats.
//! No panic ever reaches Godot: each call is caught and becomes a plain sentence.
mod battle;
pub use battle::SdBattle;

use godot::prelude::*;
use sd_core::design::{Design, Placed};
use sd_core::drafting::{self, Style};
use sd_core::{battle as rules, catalog::catalog, codes};
use serde::{de::DeserializeOwned, Serialize};
use serde_json::{json, Value};
use sd_core::war::{self, War};
use std::panic::{catch_unwind, AssertUnwindSafe};
use std::sync::mpsc::{channel, Receiver, TryRecvError};

struct SecondDraft;
#[gdextension]
unsafe impl ExtensionLibrary for SecondDraft {}

/// Anything longer than this is not something the game wrote.
const MAX_JSON: usize = 64 << 20;
const OOPS: &str = "Something went wrong in the rules engine. Nothing was changed.";
const SPOILT: &str = "Something went wrong in the game, and this war cannot go on from here.";

pub(crate) type Res<T> = Result<T, String>;

pub(crate) fn guard<T>(f: impl FnOnce() -> Res<T>) -> Res<T> {
    catch_unwind(AssertUnwindSafe(f)).unwrap_or_else(|_| Err(OOPS.into()))
}
/// Runs `f` and wraps its result as `{"ok":true,"v":..}` or `{"ok":false,"error":".."}`.
pub(crate) fn reply<T: Serialize>(f: impl FnOnce() -> Res<T>) -> GString {
    let out = guard(|| serde_json::to_value(f()?).map_err(|_| crate::OOPS.to_string()));
    let v: Value = match out {
        Ok(mut v) => {
            tag_big(&mut v); json!({"ok": true, "v": v})
        }
        Err(e) => json!({"ok": false, "error": e}),
    };
    GString::from(v.to_string().as_str())
}
/// As JSON with numbers written the short way, 0.35 and not 0.3499999940395355, so that a file read and written again stays the same.
fn short<T: Serialize>(v: &T) -> Res<Value> {
    serde_json::to_string(v).and_then(|s| serde_json::from_str(&s)).map_err(|_| OOPS.to_string())
}
/// Godot reads every JSON number as a 64-bit float, which would spoil seeds. Whole numbers too big for that travel as `"u64:.."`.
fn tag_big(v: &mut Value) {
    match v {
        Value::Number(n) if n.as_u64().is_some_and(|n| n > 1 << 53) => *v = Value::String(format!("u64:{n}")),
        Value::Array(a) => a.iter_mut().for_each(tag_big),
        Value::Object(o) => o.values_mut().for_each(tag_big),
        _ => {}
    }
}
/// Only seeds are ever that big. Anything else that starts with `u64:` is a name somebody typed.
fn untag_big(v: &mut Value) {
    match v {
        Value::Array(a) => a.iter_mut().for_each(untag_big),
        Value::Object(o) => {
            for (k, v) in o {
                match v {
                    Value::String(s) if k == "seed" => {
                        if let Some(n) = s.strip_prefix("u64:").and_then(|n| n.parse::<u64>().ok()) {
                            *v = n.into();
                        }
                    }
                    v => untag_big(v),
                }
            }
        }
        _ => {}
    }
}
pub(crate) fn parse<T: DeserializeOwned>(what: &str, s: &GString) -> Res<T> {
    let s = s.to_string();
    if s.len() > MAX_JSON {
        return Err(format!("This {what} is too large to read."));
    }
    let bad = |e: serde_json::Error| unreadable(what, &e);
    let mut v: Value = serde_json::from_str(&s).map_err(bad)?;
    untag_big(&mut v);
    serde_json::from_value(v).map_err(bad)
}
fn skip(i: i64) -> Option<usize> {
    usize::try_from(i).ok()
}

/// What the engine says about data in the wrong shape, without the parser's own words, which mean nothing to a player.
fn unreadable(what: &str, e: &serde_json::Error) -> String {
    #[cfg(debug_assertions)]
    eprintln!("{what}: {e}");
    let _ = e;
    format!("This {what} could not be read. It may be damaged, or from another version of the game.")
}

/// The rules engine. Make one and keep it; it holds the current war.
#[derive(GodotClass)]
#[class(init, base=RefCounted)]
pub struct SdCore {
    base: Base<RefCounted>,
    war: Option<War>,
    /// A change to the war broke off half way. It may not be played, seen or saved any more, only replaced.
    spoilt: bool,
    /// For tests: the next change to the war breaks off.
    trip: bool,
    campaign: Option<war::campaign::Campaign>,
    jobs: Vec<(i64, Receiver<Res<rules::Record>>)>,
    next_job: i64,
}

#[godot_api]
impl SdCore {
    #[func]
    fn version(&self) -> GString {
        reply(|| Ok(json!({"game": env!("CARGO_PKG_VERSION"), "rules": rules::RULES_VERSION})))
    }
    #[func]
    fn catalog(&self) -> GString {
        reply(|| Ok(catalog()))
    }

    /// Asks the system to put a file on the disk now, so that a power cut cannot leave it empty. False when it could not.
    #[func]
    fn settle_file(&self, path: GString) -> bool {
        std::fs::OpenOptions::new().write(true).open(path.to_string()).and_then(|f| f.sync_all()).is_ok()
    }

    // ---- designs ----
    /// A design read from the player's own library, whole and in shape, without parts this version does not have.
    #[func]
    fn design_today(&self, design: GString) -> GString {
        reply(|| short(&war::design_today(parse::<Design>("drawing", &design)?).ok_or("This version has no such hull.")?))
    }
    /// Numbers, problems, fed ammo stores, main computer, and whether it can be built.
    #[func]
    fn check(&self, design: GString) -> GString {
        reply(|| {
            let c = parse::<Design>("design", &design)?.check();
            let buildable = c.buildable();
            let mut v = serde_json::to_value(c).map_err(|_| crate::OOPS.to_string())?;
            v["buildable"] = buildable.into();
            Ok(v)
        })
    }
    /// `v` is null when the part fits, or the plain reason it does not. `skip` is the index of the part being moved, or -1.
    #[func]
    fn cannot_place(&self, design: GString, placed: GString, skip_index: i64) -> GString {
        reply(|| Ok(parse::<Design>("design", &design)?.cannot_place(&parse::<Placed>("part", &placed)?, skip(skip_index))))
    }
    /// Every anchor on one deck at once: `[[x, z, null | reason], ..]`, so the screen can light the squares without asking again.
    #[func]
    fn places(&self, design: GString, part: GString, deck: i64, rot: bool, skip_index: i64) -> GString {
        reply(|| {
            let d = parse::<Design>("design", &design)?;
            let hull = d.hull().ok_or("This hull is not known.")?;
            let deck = usize::try_from(deck).ok().filter(|k| *k < hull.decks.len()).ok_or("There is no such deck.")?;
            let mut out = vec![];
            for x in 0..hull.length {
                for z in 0..hull.width {
                    let p = Placed { part: part.to_string(), deck, x, z, rot };
                    out.push(json!([x, z, d.cannot_place(&p, skip(skip_index))]));
                }
            }
            Ok(out)
        })
    }
    /// `v` is null when the part fits this mount, or the plain reason it does not.
    #[func]
    fn cannot_mount(&self, design: GString, mount: GString, part: GString) -> GString {
        reply(|| Ok(parse::<Design>("design", &design)?.cannot_mount(&mount.to_string(), &part.to_string())))
    }
    /// Keeps what is placed and fills the rest. `unlocked` is a JSON list of unlock names.
    #[func]
    fn autofill(&self, design: GString, style: GString, unlocked: GString) -> GString {
        reply(|| Ok(drafting::autofill_with(&parse("design", &design)?, parse_style(&style.to_string())?, &parse::<Vec<String>>("list", &unlocked)?)))
    }
    /// A ship meant to beat the designs in `seen`: `{design, why}`.
    #[func]
    fn counter(&self, seen: GString, hull: GString, unlocked: GString, seed: i64) -> GString {
        reply(|| {
            let hull = hull.to_string();
            catalog().hull(&hull).ok_or("This hull is not known.")?;
            Ok(drafting::counter(&parse::<Vec<Design>>("list", &seen)?, &hull, &parse::<Vec<String>>("list", &unlocked)?, seed as u64))
        })
    }
    /// One of the designs in `seen` (best first), improved: `{design, why}`.
    #[func]
    fn foreman(&self, seen: GString, unlocked: GString, seed: i64) -> GString {
        reply(|| Ok(drafting::foreman(&parse::<Vec<Design>>("list", &seen)?, &parse::<Vec<String>>("list", &unlocked)?, seed as u64)))
    }
    #[func]
    fn draft(&self, hull: GString, style: GString, unlocked: GString, seed: i64) -> GString {
        reply(|| {
            let hull = hull.to_string();
            catalog().hull(&hull).ok_or("This hull is not known.")?;
            Ok(drafting::draft(&hull, parse_style(&style.to_string())?, &parse::<Vec<String>>("list", &unlocked)?, seed as u64))
        })
    }
    /// The next most useful part: `{inside, outside, why}`, or null when the ship wants for nothing.
    #[func]
    fn suggest(&self, design: GString) -> GString {
        reply(|| Ok(drafting::suggest(&parse::<Design>("design", &design)?)))
    }
    /// `[{id, name, blurb, for}]`; `for` is the hull class a style belongs to, or null for any fighting ship.
    #[func]
    fn styles(&self) -> GString {
        reply(|| {
            let own = |s: Style| match s {
                Style::Carrier => Some("carrier"),
                Style::Bomber => Some("bomber"),
                Style::Hauler => Some("hauler"),
                _ => None,
            };
            Ok(Style::ALL.iter().map(|s| json!({"id": s, "name": s.name(), "blurb": s.blurb(), "for": own(*s)})).collect::<Vec<_>>())
        })
    }
    /// The designs every yard starts with.
    #[func]
    fn stock_designs(&self) -> GString {
        reply(|| Ok(drafting::stock_designs()))
    }
    /// A ship name not in `taken` (a JSON list).
    #[func]
    fn ship_name(&self, taken: GString, seed: i64) -> GString {
        reply(|| Ok(drafting::names::new_ship_name(rules::Faction::Halyard, &parse::<Vec<String>>("list", &taken)?, seed as u64)))
    }

    // ---- share codes ----
    /// `kind` is `design`, `fleet` or `setup`.
    #[func]
    fn to_code(&self, kind: GString, data: GString) -> GString {
        reply(|| {
            let v: Value = parse("file", &data)?;
            codes::to_code(&kind.to_string(), &v.to_string())
        })
    }
    #[func]
    fn from_code(&self, kind: GString, code: GString) -> GString {
        reply(|| serde_json::from_str::<Value>(&codes::from_code(&kind.to_string(), &code.to_string())?).map_err(|e| unreadable("code", &e)))
    }
    /// Which kind of code this looks like: `design`, `fleet` or `setup`.
    #[func]
    fn code_kind(&self, code: GString) -> GString {
        reply(|| Ok(format!("{:?}", codes::kind_of(&code.to_string())?).to_lowercase().replace("replay", "setup")))
    }

    // ---- battles ----
    /// A kept battle, whole and in shape, for a screen to show. `rules` in it still says which rules it was fought under.
    #[func]
    fn setup_today(&self, setup: GString) -> GString {
        reply(|| short(&war::setup_today(parse("battle", &setup)?).ok_or("This battle is damaged.")?))
    }
    /// Runs a battle and waits for it. Returns null on failure; `last_error` then says why.
    #[func]
    fn run_battle(&mut self, setup: GString) -> Option<Gd<SdBattle>> {
        let r = guard(|| Ok(rules::run(&battle(&setup)?)));
        self.finish(r)
    }
    /// Starts a battle on its own thread and returns a ticket for `poll_battle`.
    #[func]
    fn start_battle(&mut self, setup: GString) -> i64 {
        let (tx, rx) = channel();
        let setup = battle(&setup);
        std::thread::spawn(move || {
            let _ = tx.send(guard(|| Ok(rules::run(&setup?))));
        });
        self.next_job += 1;
        self.jobs.push((self.next_job, rx));
        self.next_job
    }
    /// Dictionary: `{done: bool, battle: SdBattle or null, error: String}`.
    #[func]
    fn poll_battle(&mut self, ticket: i64) -> VarDictionary {
        let mut d = VarDictionary::new();
        let r = match self.jobs.iter().find(|j| j.0 == ticket).map(|j| j.1.try_recv()) {
            Some(Err(TryRecvError::Empty)) => {
                d.set("done", false);
                return d;
            }
            Some(Ok(r)) => r,
            _ => Err(OOPS.into()),
        };
        self.jobs.retain(|j| j.0 != ticket);
        d.set("done", true);
        match r {
            Ok(rec) => d.set("battle", &SdBattle::wrap(rec)),
            Err(e) => d.set("error", e.as_str()),
        }
        d
    }

    // ---- challenges ----
    /// Every challenge with its rules and goals in words: the `Challenge` plus `rules`, `goals` (`[medal, words]`, easiest first),
    /// `ships` (the enemy fleet as `{name, design}`), `enemy_scrap` and `who_name`.
    #[func]
    fn challenges(&self) -> GString {
        reply(|| {
            let cast = |id: &str| war::campaign::book().cast.iter().find(|c| c.id == id).map_or(String::new(), |c| c.name.clone());
            let mut out = vec![];
            for c in war::challenges::challenges() {
                let mut v = serde_json::to_value(c).map_err(|_| crate::OOPS.to_string())?;
                let ships = c.enemy_named();
                let designs: Vec<Design> = ships.iter().map(|s| s.1.clone()).collect();
                let goals: Vec<Value> = std::iter::once(json!(["bronze", "Win"]))
                    .chain(c.silver.iter().map(|t| json!(["silver", t.words(c.limits.ships)])))
                    .chain(c.gold.iter().map(|t| json!(["gold", t.words(c.limits.ships)])))
                    .collect();
                v["rules"] = json!(c.limits.words());
                v["goals"] = goals.into();
                v["who_name"] = cast(&c.who).into();
                v["enemy_scrap"] = war::challenges::scrap(&designs).into();
                v["ships"] = ships.iter().map(|(n, d)| json!({"name": n, "design": d})).collect::<Vec<_>>().into();
                out.push(v);
            }
            Ok(out)
        })
    }
    /// What keeps this fleet (a list of designs) from being sent, one plain sentence each. An empty list means it may go.
    #[func]
    fn challenge_refuse(&self, id: GString, fleet: GString) -> GString {
        reply(|| Ok(challenge(&id)?.refuse(&parse::<Vec<Design>>("fleet", &fleet)?)))
    }
    /// The battle to run for this fleet.
    #[func]
    fn challenge_setup(&self, id: GString, fleet: GString) -> GString {
        reply(|| challenge(&id)?.setup(&parse::<Vec<Design>>("fleet", &fleet)?))
    }
    /// How it went: `{medal, won, scrap, secs, lost, hull, lines: [[medal, words, met]]}`.
    #[func]
    fn challenge_judge(&self, id: GString, battle: Gd<SdBattle>) -> GString {
        reply(|| {
            let c = challenge(&id)?;
            Ok(c.judge(battle.bind().record()))
        })
    }

    // ---- the war map ----
    /// `veterans` is a JSON list of ships carried over from the last mission, or `[]`.
    #[func]
    fn war_new(&mut self, spec: GString, seed: i64, difficulty: GString, veterans: GString) -> GString {
        reply(|| {
            let d = serde_json::from_value(Value::String(difficulty.to_string())).map_err(|_| "This difficulty is not known.")?;
            let past = war::Past { veterans: parse("list", &veterans)?, ..Default::default() };
            let w = War::with_past(&parse("map", &spec)?, seed as u64, d, past);
            self.take_up(w);
            Ok(())
        })
    }
    /// A map for Conquest from a `ConquestSetup`: `{size, density, faction, seed, wealth}`.
    #[func]
    fn conquest_map(&self, setup: GString) -> GString {
        reply(|| Ok(war::gen::conquest(&parse("setup", &setup)?)))
    }
    /// The map of a campaign mission, by its id.
    #[func]
    fn mission_map(&self, id: GString) -> GString {
        reply(|| war::campaign::mission(&id.to_string()).ok_or_else(|| "This mission is not known.".into()))
    }
    // ---- the campaign ----
    #[func]
    fn campaign_new(&mut self, seed: i64, difficulty: GString) -> GString {
        reply(|| {
            let d = serde_json::from_value(Value::String(difficulty.to_string())).map_err(|_| "This difficulty is not known.")?;
            self.campaign = Some(war::campaign::Campaign::new(seed as u64, d));
            Ok(())
        })
    }
    #[func]
    fn campaign_load(&mut self, save: GString) -> GString {
        reply(|| {
            self.campaign = Some(war::campaign::Campaign::from_save(&save.to_string())?);
            Ok(())
        })
    }
    /// Text to be written to disk and handed back to `campaign_load` untouched.
    #[func]
    fn campaign_save(&self) -> GString {
        reply(|| self.campaign()?.to_save())
    }
    /// The cast, the acts, the endings and what is said after a defeat. Needs no campaign.
    #[func]
    fn campaign_book(&self) -> GString {
        reply(|| Ok(war::campaign::book()))
    }
    /// `{book, next, count, missions: [{id, name}], briefing: MapSpec or null, done, unlocked, veterans, flags, tries, ending}`.
    #[func]
    fn campaign_view(&self) -> GString {
        reply(|| {
            let c = self.campaign()?;
            let all: Vec<Value> = war::campaign::missions().iter().map(|m| serde_json::json!({"id": m.id, "name": m.name})).collect();
            Ok(serde_json::json!({"book": war::campaign::book(), "next": c.next, "count": all.len(), "missions": all, "briefing": c.briefing(), "done": c.done,
                "unlocked": c.unlocked, "veterans": c.veterans, "flags": c.flags, "tries": c.tries, "ending": c.ending, "difficulty": c.difficulty}))
        })
    }
    /// Starts the mission in hand as the war being played.
    #[func]
    fn campaign_start(&mut self) -> GString {
        reply(|| {
            let w = self.campaign()?.start().ok_or("The campaign is over.")?;
            self.take_up(w);
            Ok(())
        })
    }
    /// Takes the finished mission into the campaign. `v` is the `Debrief`.
    #[func]
    fn campaign_finish(&mut self) -> GString {
        reply(|| {
            // On a copy, so that a campaign is never left half finished.
            let mut c = self.campaign()?.clone();
            let d = c.finish(self.w()?)?;
            self.campaign = Some(c);
            Ok(d)
        })
    }
    #[func]
    fn war_load(&mut self, save: GString) -> GString {
        reply(|| {
            let w = War::from_save(&save.to_string())?;
            self.take_up(w);
            Ok(())
        })
    }
    /// `v` is the save as one piece of JSON text, to be written to disk and handed back to `war_load` untouched.
    #[func]
    fn war_save(&mut self) -> GString {
        reply(|| {
            let text = self.w()?.to_save();
            self.spoilt |= text.is_err();
            text
        })
    }
    #[func]
    fn war_close(&mut self) {
        self.war = None;
        self.spoilt = false;
    }
    /// True once a change to the war broke off half way: load a save, nothing else will work.
    #[func]
    fn war_spoilt(&self) -> bool {
        self.spoilt
    }
    /// For tests: the next step, command or result breaks off half way.
    #[func]
    fn war_trip(&mut self) {
        self.trip = true;
    }
    #[func]
    fn war_step(&mut self, dt: f64) -> GString {
        self.change(|w| {
            w.step(dt as f32);
            Ok(())
        })
    }
    #[func]
    fn war_command(&mut self, side: i64, command: GString) -> GString {
        self.change(|w| w.command(side as u8, parse("command", &command)?))
    }
    /// For a list of tasks, `[null | reason, ..]`: which of them this squad could take now. Changes nothing.
    #[func]
    fn war_may(&self, side: i64, squad: i64, tasks: GString) -> GString {
        reply(|| {
            let (w, tasks) = (self.w()?, parse::<Vec<war::Task>>("list", &tasks)?);
            Ok(tasks.iter().map(|t| w.may(side as u8, squad as _, t).err()).collect::<Vec<_>>())
        })
    }
    #[func]
    fn war_view(&self, side: i64) -> GString {
        reply(|| Ok(self.w()?.view(side as u8)))
    }
    /// The view without the drawings, for refreshing often.
    #[func]
    fn war_view_light(&self, side: i64) -> GString {
        reply(|| Ok(self.w()?.view_light(side as u8)))
    }
    /// "What to do next" for the player: a `Step` of `war::advice`, or null when there is nothing to say.
    #[func]
    fn war_advice(&self) -> GString {
        reply(|| Ok(war::advice::next(&self.w()?.view_light(0))))
    }
    /// What a build would take, or a refit when `ship` is not -1: `{scrap, have, seconds, from_stock, made, back, problem}`.
    #[func]
    fn war_quote(&self, side: i64, base: i64, design: GString, ship: i64) -> GString {
        reply(|| self.w()?.quote(side as u8, base as _, &parse("design", &design)?, u32::try_from(ship).ok()))
    }
    /// `v` is null when no battle is waiting.
    #[func]
    fn war_pending(&self) -> GString {
        reply(|| Ok(self.w()?.pending()))
    }
    #[func]
    fn war_resolve(&mut self, battle_id: i64, battle: Gd<SdBattle>) -> GString {
        let b = battle.bind();
        self.change(|w| w.resolve(battle_id as _, b.record()))
    }
}
impl SdCore {
    fn campaign(&self) -> Res<&war::campaign::Campaign> {
        self.campaign.as_ref().ok_or_else(|| "No campaign is loaded.".into())
    }
    fn w(&self) -> Res<&War> {
        if self.spoilt {
            return Err(SPOILT.into());
        }
        self.war.as_ref().ok_or_else(|| "No war is loaded.".into())
    }
    fn take_up(&mut self, w: War) {
        self.war = Some(w);
        self.spoilt = false;
    }
    /// Every change to the war comes through here. If it breaks off, nobody knows what state the war is in.
    fn change(&mut self, f: impl FnOnce(&mut War) -> Res<()>) -> GString {
        reply(|| {
            self.w()?;
            let trip = std::mem::take(&mut self.trip);
            let w = self.war.as_mut().expect("looked at just now");
            catch_unwind(AssertUnwindSafe(|| {
                let r = f(w);
                assert!(!trip, "tripped by a test");
                r
            }))
            .unwrap_or_else(|_| {
                self.spoilt = true;
                Err(SPOILT.into())
            })
        })
    }
    fn finish(&mut self, r: Res<rules::Record>) -> Option<Gd<SdBattle>> {
        match r {
            Ok(rec) => Some(SdBattle::wrap(rec)),
            Err(e) => {
                godot_error!("{e}");
                None
            }
        }
    }
}
/// A battle to fight, or to watch again. One from other rules would play out as a different battle, so it is refused.
fn battle(text: &GString) -> Res<rules::Setup> {
    let s: rules::Setup = parse("battle", text)?;
    codes::same_rules(s.rules)?;
    Ok(s)
}
fn challenge(id: &GString) -> Res<&'static war::challenges::Challenge> {
    war::challenges::challenge(&id.to_string()).ok_or_else(|| "This challenge is not known.".into())
}
fn parse_style(s: &str) -> Res<Style> {
    serde_json::from_value(Value::String(s.into())).map_err(|_| "This style is not known.".into())
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn big_seeds_cross_the_bridge_and_names_are_left_alone() {
        let start = json!({"seed": u64::MAX, "sides": [{"seed": 7, "name": "u64:12"}]});
        let mut v = start.clone();
        tag_big(&mut v);
        assert_eq!(v["seed"], format!("u64:{}", u64::MAX));
        untag_big(&mut v);
        assert_eq!(v, start);
    }
}
