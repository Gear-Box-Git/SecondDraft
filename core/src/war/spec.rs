//! What a map, mission or conquest is made of. This is the shape of `data/missions/*.json`.
use super::types::*;
use crate::battle::{Env, Faction, Trait};
use crate::design::Design;
use super::draw::Style;
use crate::math::{v3, V3};
use serde::{Deserialize, Serialize};
use std::collections::BTreeMap;

/// x, height, z.
pub type P = [f32; 3];
pub fn p3(p: P) -> V3 {
    v3(p[0], p[1], p[2])
}
fn yes() -> bool {
    true
}
fn full() -> f32 {
    1.0
}
fn nobody() -> u8 {
    2
}

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum MapKind {
    /// Won and lost by its triggers.
    #[default]
    Mission,
    /// Won by holding every base; lost by holding none for too long.
    Conquest,
}
#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct MapSpec {
    pub id: String,
    pub name: String,
    pub act: u8,
    pub kind: MapKind,
    /// One sentence for the mission list.
    pub blurb: String,
    /// What this mission teaches or twists.
    pub teaches: String,
    /// How long a person might take, all in: from (`minutes`) and to. An estimate, worked out in docs/PLAYTHROUGH.md.
    pub minutes: u32,
    #[serde(default)]
    pub minutes_to: u32,
    /// Said over the briefing screen, before the clock starts.
    pub brief: Vec<LineSpec>,
    /// Said over the report, after a win.
    pub debrief: Vec<LineSpec>,
    /// Width (x) and depth (z). The map runs from 0,0.
    pub size: [f32; 2],
    pub sides: [SideSpec; 2],
    pub zones: Vec<ZoneSpec>,
    pub bases: Vec<BaseSpec>,
    pub squads: Vec<SquadSpec>,
    pub wrecks: Vec<WreckSpec>,
    pub objectives: Vec<ObjectiveSpec>,
    pub choices: Vec<Choice>,
    pub triggers: Vec<Trigger>,
    /// Unlock keys given for winning.
    pub rewards: Vec<String>,
    /// Already fitted to a difficulty setting (`at_level`), so not to be fitted again.
    #[serde(skip_serializing_if = "std::ops::Not::not")]
    pub levelled: bool,
}
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct LineSpec {
    pub who: String,
    pub text: String,
    /// Only said if this campaign flag is above zero; "!flag" means only if it is not.
    #[serde(default, rename = "if")]
    pub only_if: Option<String>,
}
#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct SideSpec {
    pub name: String,
    pub faction: Faction,
    pub unlocked: Vec<String>,
    /// Who plays it. `None` = the player.
    pub ai: Option<AiSpec>,
    /// Redraft tokens.
    pub tokens: u8,
}
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum Stance {
    /// Everything: scouts, takes bases, raids, salvages.
    #[default]
    Full,
    /// Keeps to its own ground and answers what it sees there.
    Guard,
    /// Builds and mends, but only moves when the mission says so.
    Hold,
}
#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct AiSpec {
    pub stance: Stance,
    /// Fields its own versions of the best designs it has met.
    pub foreman: bool,
    /// Draws ships to beat what it has met, even on the easier settings.
    pub counters: bool,
    /// Keeps no more warships than this.
    pub most: Option<usize>,
    /// Never builds a new hull.
    pub no_building: bool,
    /// Builds no haulers: it neither salvages nor takes bases.
    pub no_haulers: bool,
    /// Its haulers leave wrecks alone.
    pub no_salvage: bool,
    /// Hulls it prefers, best first.
    pub likes: Vec<String>,
}
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct ZoneSpec {
    pub env: Env,
    pub at: P,
    pub r: f32,
}
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct BaseSpec {
    pub key: String,
    pub name: String,
    pub kind: BaseKind,
    #[serde(default = "nobody")]
    pub side: u8,
    pub at: P,
    #[serde(default)]
    pub stock: StockSpec,
    #[serde(default = "full")]
    pub walls: f32,
    /// Working guns; the kind decides how many there can be.
    #[serde(default)]
    pub guns: Option<usize>,
    /// Ships waiting in the berth.
    #[serde(default)]
    pub berth: Vec<ShipSpec>,
    /// Knowing this base is part of the briefing.
    #[serde(default)]
    pub known: bool,
    /// Part of the usual scrap income that reaches it, until it changes hands.
    #[serde(default = "full")]
    pub flow: f32,
    /// Makes no fuel and no shells of its own: what is there was brought.
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub dry: bool,
    /// Only part of this mission if the campaign flag is above zero; "!flag" means only if it is not.
    #[serde(default, rename = "if", skip_serializing_if = "Option::is_none")]
    pub only_if: Option<String>,
}
#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct StockSpec {
    pub scrap: f32,
    pub fuel: f32,
    pub ammo: f32,
    pub parts: BTreeMap<String, i32>,
}
impl StockSpec {
    pub fn stock(&self) -> Stock {
        Stock { scrap: self.scrap, fuel: self.fuel, ammo: self.ammo, parts: self.parts.clone() }
    }
}
/// A ship by exact design, or drafted by hull and style.
#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct ShipSpec {
    pub name: String,
    pub hull: String,
    /// `None` = what the hull was built for.
    pub style: Option<Style>,
    /// A ready-made design from `data/designs`, by id.
    pub stock: Option<String>,
    pub seed: u64,
    pub design: Option<Design>,
    pub n: Option<u32>,
    pub hurt: f32,
    pub traits: Vec<Trait>,
    /// Drawn from what this side has met, once it has met something; until then the lines above stand.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub after: Option<After>,
}
/// How a mission's ship leans on the other side's drawings.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum After {
    /// One of their best, corrected by the Foreman.
    Copy,
    /// Something to beat them.
    Counter,
}
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct SquadSpec {
    pub key: String,
    #[serde(default)]
    pub side: u8,
    pub name: String,
    #[serde(default)]
    pub at: P,
    #[serde(default)]
    pub ships: Vec<ShipSpec>,
    #[serde(default)]
    pub task: TaskSpec,
    #[serde(default = "full")]
    pub fuel: f32,
    #[serde(default = "full")]
    pub ammo: f32,
    /// Starts in this dock.
    #[serde(default)]
    pub dock: Option<String>,
    /// There from the start; otherwise a trigger brings it in.
    #[serde(default = "yes")]
    pub present: bool,
    #[serde(default)]
    pub locked: bool,
    /// Up to this many of the player's veterans take the places of the ships listed, first ones first.
    #[serde(default)]
    pub carry: usize,
    /// The same at every difficulty.
    #[serde(default)]
    pub steady: bool,
    /// Only part of this mission if the campaign flag is above zero; "!flag" means only if it is not.
    #[serde(default, rename = "if", skip_serializing_if = "Option::is_none")]
    pub only_if: Option<String>,
}
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct WreckSpec {
    pub key: String,
    pub name: String,
    pub at: P,
    #[serde(default)]
    pub from: u8,
    #[serde(default)]
    pub stock: StockSpec,
    /// Drafted ship this used to be, for what can be learned from it.
    #[serde(default)]
    pub ship: Option<ShipSpec>,
    #[serde(default)]
    pub computer: Option<(String, Vec<Trait>)>,
    #[serde(default = "yes")]
    pub known: bool,
    /// Only part of this mission if the campaign flag is above zero; "!flag" means only if it is not.
    #[serde(default, rename = "if", skip_serializing_if = "Option::is_none")]
    pub only_if: Option<String>,
}
/// `Task`, with names instead of ids.
#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
#[serde(tag = "k", rename_all = "snake_case")]
pub enum TaskSpec {
    #[default]
    Idle,
    Go { path: Vec<P> },
    Attack { squad: String },
    Raid { base: String },
    Salvage { wreck: String },
    Capture { base: String },
    Haul { from: String, to: String },
    Dock { base: String },
    Ambush,
    Escort { squad: String },
}
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct ObjectiveSpec {
    pub id: String,
    pub text: String,
    #[serde(default)]
    pub hint: String,
    #[serde(default = "yes")]
    pub main: bool,
    #[serde(default)]
    pub shown: bool,
    #[serde(default)]
    pub goal: GoalSpec,
    /// Only part of this mission if the campaign flag is above zero; "!flag" means only if it is not.
    #[serde(default, rename = "if", skip_serializing_if = "Option::is_none")]
    pub only_if: Option<String>,
}
#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
#[serde(tag = "k", rename_all = "snake_case")]
pub enum GoalSpec {
    #[default]
    None,
    Reach { at: P, r: f32, #[serde(default)] squad: Option<String> },
    Capture { base: String },
    Destroy { squad: String },
    /// With `from`: only wrecks of these names count.
    Salvage { n: u32, #[serde(default, skip_serializing_if = "Vec::is_empty")] from: Vec<String> },
    Escort { squad: String },
    Hold { base: String },
    Build { class: String },
    Supply { base: String, item: String, amount: f32 },
    FeedGuns,
    Ambush { at: P },
    /// Bring home this very wreck.
    Fetch { wreck: String },
}
/// When every line of `when` is true, `then` happens, once.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Trigger {
    pub id: String,
    pub when: Vec<Cond>,
    pub then: Vec<Act>,
    /// Its waits are the same at every difficulty.
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub steady: bool,
    /// Only part of this mission if the campaign flag is above zero; "!flag" means only if it is not.
    #[serde(default, rename = "if", skip_serializing_if = "Option::is_none")]
    pub only_if: Option<String>,
}
/// Does what is marked with this condition belong, given what happened earlier in the campaign?
pub fn belongs(only_if: &Option<String>, flags: &BTreeMap<String, i32>) -> bool {
    let on = |f: &str| flags.get(f).copied().unwrap_or(0) > 0;
    only_if.as_ref().map_or(true, |f| f.strip_prefix('!').map_or_else(|| on(f), |n| !on(n)))
}
impl MapSpec {
    /// The map as the campaign so far has left it.
    pub fn after(&self, flags: &BTreeMap<String, i32>) -> MapSpec {
        let mut m = self.clone();
        m.bases.retain(|x| belongs(&x.only_if, flags));
        m.squads.retain(|x| belongs(&x.only_if, flags));
        m.wrecks.retain(|x| belongs(&x.only_if, flags));
        m.objectives.retain(|x| belongs(&x.only_if, flags));
        m.triggers.retain(|x| belongs(&x.only_if, flags));
        m
    }
}
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(tag = "k", rename_all = "snake_case")]
pub enum Cond {
    Time { s: f32 },
    /// Seconds after another trigger fired.
    After { trigger: String, #[serde(default)] s: f32 },
    /// Any squad of the side (or this one) inside a circle.
    Reach { at: P, r: f32, #[serde(default)] side: u8, #[serde(default)] squad: Option<String> },
    /// `side` can see this squad or base right now.
    Seen { what: String, #[serde(default)] side: u8 },
    /// `side` has won (or lost) at least `n` battles.
    BattlesWon { #[serde(default)] side: u8, n: u32 },
    BattlesFought { n: u32 },
    /// This base is held by `side`.
    Held { base: String, side: u8 },
    /// `side` holds at least `n` bases.
    Bases { side: u8, n: u32 },
    /// Walls down: it can be captured.
    Open { base: String },
    /// This squad has been in a battle.
    Met { squad: String },
    /// The ship of this name is no longer in the squad.
    ShipLost { squad: String, ship: String },
    /// Every ship of the squad is gone.
    Lost { squad: String },
    /// The squad is docked at the base.
    Docked { squad: String, base: String },
    /// Total stock of `side` in all its bases: scrap, fuel, ammo, or a part id.
    Stock { #[serde(default)] side: u8, item: String, n: f32 },
    BaseStock { base: String, item: String, n: f32 },
    /// Wrecks `side` has cut up and brought home.
    Salvaged { #[serde(default)] side: u8, n: u32 },
    /// This wreck has been cut up by `side`.
    Fetched { wreck: String, #[serde(default)] side: u8 },
    /// `side` has cut up a wreck of one of these names: one from the map, or a ship lost in this mission.
    Stripped { from: Vec<String>, #[serde(default)] side: u8 },
    /// Ships of a class (or "any") finished by `side`.
    Built { #[serde(default)] side: u8, class: String, n: u32 },
    Kills { #[serde(default)] side: u8, n: u32 },
    /// No ship in the squad has an ammo store the guns cannot reach.
    GunsFed { squad: String },
    Chose { choice: String, option: usize },
    Flag { flag: String, #[serde(default = "one")] n: i32 },
    Objective { id: String },
    Not { of: Box<Cond> },
    Any { of: Vec<Cond> },
}
fn one() -> i32 {
    1
}
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(tag = "a", rename_all = "snake_case")]
pub enum Act {
    /// `{copy}` and `{counter}` stand for what was drawn after the player's own ships (see `After`).
    Say {
        who: String,
        text: String,
        #[serde(default, rename = "if", skip_serializing_if = "Option::is_none")]
        only_if: Option<String>,
    },
    /// Show, finish or fail an objective.
    Goal { id: String, state: GoalState },
    /// Bring in a squad marked `present: false`.
    Arrive { squad: String },
    /// Give a scripted squad new orders.
    Order { squad: String, task: TaskSpec },
    /// Hand a scripted squad to its side's commander.
    Release { squad: String },
    Give { base: String, stock: StockSpec },
    /// Walls down to this much at most. If it `stays`, walls and guns are never mended beyond that while the same side holds it.
    Weaken { base: String, #[serde(default = "full")] walls: f32, #[serde(default)] flow: Option<f32>, #[serde(default, skip_serializing_if = "std::ops::Not::not")] stays: bool },
    /// The road is cut: from now on at most this part of the usual scrap, fuel and ammo reaches any base this side holds, or takes.
    Cut { side: u8, flow: f32 },
    /// This side's haulers cut up no more wrecks: it lives on what it has and what still reaches it. They will still take a base.
    NoSalvage { side: u8 },
    /// Nobody is left to build for this side: what it has now is all it will have. Mending goes on.
    NoBuilding { side: u8 },
    Unlock { key: String },
    /// A computer that remembers something, for the next ship the player fits one like it in.
    Computer { part: String, traits: Vec<Trait> },
    Ask { choice: String },
    /// Adds to a campaign flag (it may go down).
    Flag { flag: String, #[serde(default = "one")] n: i32 },
    /// Everything in this circle is known to the player's side from now on.
    Reveal { at: P, r: f32 },
    /// Somebody reports where an enemy squad is right now, as if a drone had passed it.
    Spot { squad: String },
    Notice { text: String },
    /// Countdown shown on screen; 0 takes it away.
    /// With `until`, it runs to the moment that (timed) trigger fires, whatever the difficulty made of it.
    Clock { text: String, s: f32, #[serde(default, skip_serializing_if = "Option::is_none")] until: Option<String> },
    Stance { side: u8, stance: Stance },
    /// This side's commander starts (or stops) fielding copies of what it has met.
    Copies { side: u8, on: bool },
    Hand { base: String, side: u8 },
    Win,
    Lose { text: String },
}
