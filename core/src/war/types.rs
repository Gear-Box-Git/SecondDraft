use crate::battle::{Condition, Env, Faction, Trait};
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
}
#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum Status {
    Running,
    Won,
    Lost,
}
