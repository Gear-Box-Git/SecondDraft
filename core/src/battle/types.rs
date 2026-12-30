use crate::design::Design;
use crate::math::V3;
use serde::{Deserialize, Serialize};

pub const TICKS_PER_SEC: u32 = 20;
pub const MAX_TICKS: u32 = 120 * TICKS_PER_SEC;
/// A frame is stored every this many ticks (10 per second).
pub const FRAME_EVERY: u32 = 2;
/// Raise it with every change that makes a battle play out differently: rules or numbers. The test `golden_hashes` says when
/// and how. Replays of older rules are then refused; wars and campaigns go on (`war/save.rs`).
pub const RULES_VERSION: u32 = 2;

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, PartialOrd, Ord, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum Faction {
    #[default]
    Halyard,
    Ember,
}
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, PartialOrd, Ord, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum Env {
    #[default]
    Clear,
    Dust,
    Rocks,
    Ice,
    Giant,
    Wreckfield,
}
/// Small things a computer learns. At most two each.
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum Trait {
    /// +5 aim against ships of its own class or larger.
    GiantKiller,
    /// +6 dodge while hull is above half.
    Slippery,
    /// Backup takeover is twice as fast.
    ColdStart,
    /// Uses 15% less ammo.
    Thrifty,
    /// +15% repair.
    Tinkerer,
    /// +6 aim beyond 180.
    LongEye,
    /// +8 manoeuvre inside 90.
    Brawler,
    /// Sees through dust and ice penalties by half.
    DustBorn,
}

/// Damage and stores a ship carries between battles. Fractions are of the design's maximum.
#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
pub struct Condition {
    pub hull: f32,
    /// 0..1 per `design.inside`, then per `design.outside`.
    pub rooms: Vec<f32>,
    pub mounts: Vec<f32>,
    pub ammo: f32,
    pub fuel: f32,
    pub bombs: i32,
    pub fighters: i32,
}
impl Condition {
    pub fn fresh(d: &Design) -> Self {
        let s = d.check().stats;
        Condition { hull: 1.0, rooms: vec![1.0; d.inside.len()], mounts: vec![1.0; d.outside.len()], ammo: 1.0, fuel: 1.0, bombs: s.bombs, fighters: s.fighters }
    }
}
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct ShipSetup {
    /// Unique in this battle; the map uses it to hand results back.
    pub id: u32,
    pub name: String,
    pub design: Design,
    /// `None` = straight from the dock.
    #[serde(default)]
    pub condition: Option<Condition>,
    #[serde(default)]
    pub traits: Vec<Trait>,
}
#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
pub struct Side {
    pub faction: Faction,
    pub name: String,
    /// First ship is the leader.
    pub ships: Vec<ShipSetup>,
}
/// A base being raided. Always on side 1.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct BaseSetup {
    pub name: String,
    /// 0..1, carried from the map.
    pub walls: f32,
    /// One entry per turret, 0..1.
    pub guns: Vec<f32>,
    /// Foundries are larger and tougher than depots: 1..3.
    pub tier: u8,
}
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Withdraw {
    pub tick: u32,
    pub side: u8,
}
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Setup {
    pub rules: u32,
    pub seed: u64,
    #[serde(default)]
    pub env: Env,
    pub sides: [Side; 2],
    /// This side starts close, behind the other, and fires first.
    #[serde(default)]
    pub ambush: Option<u8>,
    #[serde(default)]
    pub base: Option<BaseSetup>,
    #[serde(default)]
    pub withdraw: Vec<Withdraw>,
}

/// One ship at one moment. World positions; attitude as in `math::Attitude`.
#[derive(Clone, Copy, Debug, Default, PartialEq, Serialize, Deserialize)]
pub struct ShipFrame {
    pub pos: V3,
    pub yaw: f32,
    pub pitch: f32,
    /// -1..1, how hard it is turning (for banking and side thrusters).
    pub turn: f32,
    /// 0..1, engine glow.
    pub thrust: f32,
    pub hull: f32,
    /// fore, aft, port, starboard, 0..1 of that arc's full strength.
    pub shield: [f32; 4],
    pub ammo: f32,
    /// 0..1 power met this moment; below 0.5 the lights dim.
    pub power: f32,
    pub state: ShipState,
    /// Index of the ship it is aiming at, or 255.
    pub target: u8,
    /// Which order is in force: 0 far, 1 middle, 2 near, 3 conditional.
    pub band: u8,
}
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum ShipState {
    #[default]
    Fighting,
    /// Between computers.
    Rebooting,
    Drifting,
    Withdrawing,
    /// Left the battle alive.
    Gone,
    Wreck,
}
#[derive(Clone, Copy, Debug, Default, PartialEq, Serialize, Deserialize)]
pub struct FighterFrame {
    pub pos: V3,
    pub vel: V3,
    pub alive: bool,
    pub out: bool,
}
#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
pub struct Frame {
    /// Same order as `Record::ships`.
    pub ships: Vec<ShipFrame>,
    pub fighters: Vec<FighterFrame>,
}
#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum ShotKind {
    Gun,
    Rail,
    Beam,
    Pd,
    Missile,
    Torpedo,
    Bomb,
    Fighter,
    BaseGun,
}
#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum Outcome {
    Miss,
    Shield,
    Armour,
    Hull,
    Intercepted,
    Rock,
    Base,
    Fighter,
}
/// A shot's whole life, so the screen can draw it at any time without simulating.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Shot {
    pub kind: ShotKind,
    pub size: u8,
    /// Ship index; 254 = the base, 255 = none.
    pub from: u8,
    /// Index into the ship's `design.outside`, or 255; for fighters, the fighter index.
    pub mount: u8,
    pub to: u8,
    pub t0: f32,
    pub t1: f32,
    pub p0: V3,
    pub p1: V3,
    /// Extra points at even time steps between p0 and p1, for things that curve.
    /// For beams: two points, where the line started and ended at `t1` (both ships move while it burns).
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub path: Vec<V3>,
    pub outcome: Outcome,
}
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(tag = "k", rename_all = "snake_case")]
pub enum What {
    ShieldArcDown { arc: u8 },
    ShieldArcUp { arc: u8 },
    /// A shot got inside: where (ship-local), which way it went, which deck and squares.
    Breach { at: V3, dir: V3, deck: u8, cells: Vec<(i8, i8)>, size: f32 },
    RoomDamaged { room: u16, left: f32 },
    RoomLost { room: u16 },
    RoomRepaired { room: u16 },
    MountLost { mount: u16 },
    PlateGone { mount: u16 },
    AmmoExploded { room: u16, shots: f32 },
    FireStarted { room: u16 },
    FireOut { room: u16 },
    /// A weapon stopped: `why` is ammo, power, lost, computer.
    WeaponSilent { mount: u16, why: String },
    WeaponBack { mount: u16 },
    AmmoCut { rooms: Vec<u16> },
    PowerShort { off: String },
    PowerBack { on: String },
    ComputerLost { room: u16 },
    BackupOn { room: u16, aim_from: f32, aim_to: f32 },
    Drifting,
    ShipLost { how: String },
    OrderChanged { band: u8 },
    Withdrew,
    FightersOut { n: u16 },
    FighterLost,
    BaseGunLost { gun: u8 },
    BaseWallsDown,
    /// A hulk (index into `Record::obstacles`) with live ammo went up. It is gone afterwards.
    HulkExploded { hulk: u16 },
    /// Hit a rock, a hulk or another ship (`with`: ship index, or 255).
    Collided { with: u8 },
    TimeUp,
}
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Event {
    pub id: u32,
    pub tick: u32,
    /// Ship index; 254 = the base, 255 = the battle.
    pub ship: u8,
    /// Who did it, if anyone.
    pub by: u8,
    pub what: What,
    /// The event that led directly to this one.
    pub cause: Option<u32>,
}
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Moment {
    pub tick: u32,
    pub event: u32,
    pub ship: u8,
    /// "Main computer hit"
    pub title: String,
    /// "On backup: aim 85% down to 40%"
    pub detail: String,
    /// Oldest cause first, one plain sentence each.
    pub chain: Vec<String>,
    /// 0..1 how much this mattered.
    pub weight: f32,
}
#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
pub struct Advice {
    pub ship: u32,
    /// What went wrong, then what to try.
    pub text: String,
    pub fix: String,
    /// The fault in one word, for `battle::follow` and `drafting::mend`.
    #[serde(default)]
    pub code: String,
}
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct ShipResult {
    pub id: u32,
    pub side: u8,
    pub state: ShipState,
    pub condition: Condition,
    pub damage_dealt: f32,
    pub damage_taken: f32,
    pub kills: u32,
    /// Everything that left a barrel, tube or bay, fighters' shots too; `hits` counts the same things.
    pub shots: u32,
    pub hits: u32,
    /// Traits it could earn from what it did; the map may grant one.
    pub earned: Option<Trait>,
}
#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum Verdict {
    Side0,
    Side1,
    /// Both destroyed, or time ran out.
    Draw,
}
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Outcomes {
    pub verdict: Verdict,
    /// "destroyed", "withdrew", "time", "mutual"; "spent" when nobody left could hurt anybody.
    pub how: String,
    pub ticks: u32,
    pub ships: Vec<ShipResult>,
    pub base: Option<BaseSetup>,
}
/// Drifting cover: rocks, ice, hulks. Fixed for the whole battle.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Obstacle {
    pub pos: V3,
    pub radius: f32,
    /// Look variation 0..7. Add 16 for ice, 32 for a dead hulk, 48 for a hulk with live ammo aboard.
    /// 100 is the rock a base stands on (always obstacle 0 when there is a base).
    pub kind: u8,
}
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Record {
    pub setup: Setup,
    /// (side, index in side) for each ship index used elsewhere.
    pub ships: Vec<(u8, u8)>,
    /// Owner ship index of each fighter.
    pub fighters: Vec<u8>,
    pub obstacles: Vec<Obstacle>,
    /// Middle of the base's yard, on top of its rock.
    pub base_pos: Option<V3>,
    /// Base turret positions, world.
    pub base_guns: Vec<V3>,
    pub frames: Vec<Frame>,
    pub shots: Vec<Shot>,
    pub events: Vec<Event>,
    pub moments: Vec<Moment>,
    /// One to three for each side that took harm; `Advice::ship` says whose.
    pub advice: Vec<Advice>,
    pub outcome: Outcomes,
    /// Hash of every tick's state; equal hashes mean equal battles.
    pub hash: u64,
}
