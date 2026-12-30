use crate::battle::{Condition, Env, Trait};
use crate::design::Design;
use crate::math::V3;
use serde::{Deserialize, Serialize};
use std::collections::BTreeMap;

pub type Id = u32;
pub const MAX_SQUADS: usize = 5;
pub const SQUAD_SIZE: usize = 6;

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, PartialOrd, Ord, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum Difficulty {
    Apprentice,
    #[default]
    Journeyman,
    Master,
    Foreman,
}
/// `parts` counts finished parts by part id.
#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
pub struct Stock {
    pub scrap: f32,
    pub fuel: f32,
    pub ammo: f32,
    pub parts: BTreeMap<String, i32>,
}
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Ship {
    pub id: Id,
    pub name: String,
    pub design: Design,
    pub condition: Condition,
    pub traits: Vec<Trait>,
    pub battles: u32,
    pub kills: u32,
    /// Salvage aboard (haulers).
    #[serde(default)]
    pub cargo: Stock,
    /// Worked out from the design once, so the map does not check designs every tick.
    #[serde(default)]
    pub sum: ShipSum,
}
/// What the map needs to know about a design.
#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
pub struct ShipSum {
    /// Same design, same key: looks up `View::designs`.
    pub key: String,
    pub class: String,
    pub mass: f32,
    /// Map units a second.
    pub speed: f32,
    pub fuel: f32,
    pub ammo: f32,
    pub cargo: f32,
    pub sight: f32,
    pub scrap: f32,
    /// Has something that hurts.
    pub armed: bool,
    pub fighters: i32,
    pub bombs: i32,
}
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(tag = "k", rename_all = "snake_case")]
pub enum Task {
    Idle,
    /// Follow these points, then hold.
    Go { path: Vec<V3> },
    /// Chase a squad while it can be seen.
    Attack { squad: Id },
    /// Fight a base's defences.
    Raid { base: Id },
    /// Haulers: pick up a wreck, then take it to the nearest own base.
    Salvage { wreck: Id },
    /// Haulers: hold at the tower of a base with no defences.
    Capture { base: Id },
    /// Move stock between own bases, once or as a standing route.
    Haul { from: Id, to: Id, repeat: bool },
    /// Refuel, rearm and repair, then stay docked.
    Dock { base: Id },
    /// Sit still in rocks, dust or ice and wait to strike first.
    Ambush,
    Escort { squad: Id },
    LayMines { at: V3 },
}
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Squad {
    pub id: Id,
    pub side: u8,
    pub name: String,
    pub ships: Vec<Ship>,
    pub pos: V3,
    pub heading: f32,
    pub speed: f32,
    pub task: Task,
    pub docked: Option<Id>,
    /// Average 0..1.
    pub fuel: f32,
    pub ammo: f32,
    /// Cannot be attacked again until this map time (after a battle).
    pub safe_until: f32,
    pub drones: i32,
    pub mines: i32,
    /// Seconds since it last moved.
    #[serde(default)]
    pub still: f32,
    /// Seconds spent on the job at hand (loading, cutting up a wreck).
    #[serde(default)]
    pub work: f32,
    /// Follows the mission's orders, not the commander's.
    #[serde(default)]
    pub locked: bool,
}
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Build {
    pub design: Design,
    pub name: String,
    /// Seconds left.
    pub left: f32,
    pub total: f32,
    /// Refit of a docked ship instead of a new hull.
    pub refit: Option<Id>,
    /// What was taken from stock, so cancelling gives it all back.
    #[serde(default)]
    pub spent: Stock,
    /// Parts coming off a ship being refitted; they reach the stock when the refit is done.
    #[serde(default)]
    pub back: Stock,
}
#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum BaseKind {
    /// Fuel, ammo, light guns.
    Depot,
    /// Can build small hulls.
    Slip,
    /// Builds everything.
    Yard,
    Foundry,
    /// What a side has when it has nothing else. Nobody may fire on it. Builds corvettes and haulers.
    Lifeboat,
}
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Base {
    pub id: Id,
    pub name: String,
    pub kind: BaseKind,
    /// 0, 1, or 2 for nobody.
    pub side: u8,
    pub pos: V3,
    pub stock: Stock,
    pub walls: f32,
    pub guns: Vec<f32>,
    pub queue: Vec<Build>,
    /// Ships waiting for a squad.
    pub berth: Vec<Ship>,
    /// 0..1, and by whom.
    pub capture: f32,
    pub capturer: Option<u8>,
    /// Map time of the last raid; walls and guns start to regrow a while after.
    #[serde(default)]
    pub raided: f32,
    /// How much of its usual scrap comes in; 1 unless a mission says that somebody is short of it.
    #[serde(default = "usual")]
    pub flow: f32,
    /// Makes no fuel and no shells of its own.
    #[serde(default)]
    pub dry: bool,
    /// Part of the walls and guns that nobody here can put back; 0 unless a mission has people walk out. Ends when it changes hands.
    #[serde(default)]
    pub gone: f32,
    /// Scrap is kept for building: ships are mended without it, at a quarter of the pace.
    #[serde(default)]
    pub saving: bool,
    /// Map time when its side was last told that something has run out here.
    #[serde(default)]
    pub told: f32,
}
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Wreck {
    pub id: Id,
    pub pos: V3,
    pub name: String,
    pub from_side: u8,
    pub stock: Stock,
    /// A surviving computer, with what it learned.
    pub computer: Option<(String, Vec<Trait>)>,
    /// Design knowledge gained on salvage.
    pub blueprint: Option<Design>,
}
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Zone {
    pub env: Env,
    pub pos: V3,
    pub radius: f32,
}
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Drone {
    pub id: Id,
    pub side: u8,
    pub pos: V3,
    pub to: V3,
    pub life: f32,
}
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Mine {
    pub id: Id,
    pub side: u8,
    pub pos: V3,
}
/// Everything a player or the AI may ask for. The AI has no other way to act.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(tag = "c", rename_all = "snake_case")]
pub enum Command {
    Task { squad: Id, task: Task },
    Build { base: Id, design: Design, name: String },
    Refit { base: Id, ship: Id, design: Design },
    CancelBuild { base: Id, index: usize },
    /// Ships from the berth (or another docked squad) into a new or existing docked squad.
    FormSquad { base: Id, ships: Vec<Id>, name: String, into: Option<Id> },
    Disband { squad: Id },
    LaunchDrone { from: Id, to: V3 },
    /// Turn a spare part back into scrap.
    Melt { base: Id, part: String, n: i32 },
    /// Load a hauler with chosen stock while docked.
    Load { squad: Id, stock: Stock },
    /// Use a Redraft token on the last battle.
    Redraft { battle: Id },
    Choose { choice: String, option: usize },
    Rename { squad: Id, name: String },
    /// Take a ship in the berth apart: its good parts and a little scrap go into stock.
    Dismantle { base: Id, ship: Id },
    /// Keep this base's scrap for building (or go back to spending it on mending too).
    SaveScrap { base: Id, on: bool },
}
#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum Status {
    Running,
    Won,
    Lost,
}

// ---------------------------------------------------------------------------------------------
// Things the war remembers, and things it tells the screen.

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum NoticeKind {
    #[default]
    Info,
    Good,
    /// Shown in orange with an icon.
    Warning,
    Contact,
    Battle,
    Salvage,
    Base,
    Unlock,
}
/// One line in the message list. Ids only ever go up, so the screen can tell what is new.
#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
pub struct Notice {
    pub id: u32,
    pub t: f32,
    pub kind: NoticeKind,
    pub text: String,
    pub at: Option<V3>,
}
/// Something said by one of the cast.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Line {
    pub id: u32,
    pub t: f32,
    /// Key into the cast list.
    pub who: String,
    pub text: String,
}
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum GoalState {
    /// Not shown yet.
    #[default]
    Hidden,
    Open,
    Done,
    Failed,
}
/// A job, with the thing it points at so that the screen can mark it and the computer can play it.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Objective {
    pub id: String,
    pub text: String,
    #[serde(default)]
    pub hint: String,
    /// False = optional.
    pub main: bool,
    pub state: GoalState,
    /// Done so far, and how many are needed; (0, 0) when it is not a count.
    pub count: (f32, f32),
    pub goal: Goal,
    /// Where to point.
    pub at: Option<V3>,
}
/// What an objective is about, in terms the map understands. Ids are map ids.
#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
#[serde(tag = "k", rename_all = "snake_case")]
pub enum Goal {
    #[default]
    None,
    /// Get a warship (or this squad) to a place.
    Reach { at: V3, r: f32, squad: Option<Id> },
    Capture { base: Id },
    Destroy { squad: Id },
    Salvage { n: u32 },
    Escort { squad: Id },
    Hold { base: Id },
    Build { class: String },
    /// Bring stock to a base.
    Supply { base: Id, item: String, amount: f32 },
    /// Move an ammo store so that it can feed the guns.
    FeedGuns,
    Ambush { at: V3 },
    Fetch { wreck: Id },
}
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Choice {
    pub id: String,
    pub who: String,
    pub text: String,
    /// (what the button says, what it means in one sentence)
    pub options: Vec<(String, String)>,
}
/// A design the other side has shown us, by fighting us with it or leaving it behind.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Known {
    pub design: Design,
    /// Ships of this design met in battle.
    pub met: u32,
    /// Kills those ships made against us.
    pub kills: u32,
    pub salvaged: bool,
    pub last: f32,
}
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct PendingBattle {
    pub id: Id,
    pub setup: crate::battle::Setup,
    /// Map side (0 or 1) of each side of the setup. A raided base is always setup side 1.
    pub sides: [u8; 2],
    pub squads: [Vec<Id>; 2],
    pub base: Option<Id>,
    pub at: V3,
    /// This is the second go paid for with a Redraft token.
    pub redone: bool,
}
impl Known {
    /// How much this drawing has cost whoever met it.
    pub fn score(&self) -> f32 {
        self.kills as f32 / self.met.max(1) as f32 + self.met as f32 * 0.1
    }
}
impl Default for Task {
    fn default() -> Self {
        Task::Idle
    }
}

fn usual() -> f32 {
    1.0
}
