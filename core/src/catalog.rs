//! Hulls and parts, read from `data/catalog.json` (the only place numbers live).
use crate::math::{v3, V3};
use serde::{Deserialize, Serialize};
use std::sync::OnceLock;

pub const CATALOG_JSON: &str = include_str!("../../data/catalog.json");

#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Serialize, Deserialize)]
pub enum Size {
    S,
    M,
    L,
    #[serde(rename = "long")]
    Long,
}
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum HullClass {
    Corvette,
    Bomber,
    Destroyer,
    Cruiser,
    Carrier,
    Hauler,
}
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum Face {
    Top,
    Bottom,
    Port,
    Starboard,
}
#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct Deck {
    pub name: String,
    /// First column, counted from the stern of the longest deck.
    pub offset: i32,
    pub widths: Vec<i32>,
}
#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct Mount {
    pub id: String,
    pub face: Face,
    pub size: Size,
    pub pos: V3Arr,
}
#[derive(Clone, Copy, Debug, Serialize, Deserialize)]
pub struct V3Arr(pub f32, pub f32, pub f32);
impl V3Arr {
    pub fn v(self) -> V3 {
        v3(self.0, self.1, self.2)
    }
}
#[derive(Clone, Copy, Debug, Serialize, Deserialize)]
pub struct Lift {
    pub x: i32,
    pub z: i32,
}
/// Opposite corners of the box round a hull's model.
#[derive(Clone, Copy, Debug, Serialize, Deserialize)]
pub struct Body {
    pub low: V3Arr,
    pub high: V3Arr,
}
#[derive(Clone, Copy, Debug, Serialize, Deserialize)]
pub struct Cost {
    pub scrap: i32,
}
#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct Hull {
    pub id: String,
    pub class: HullClass,
    pub name: String,
    pub blurb: String,
    pub squares: i32,
    pub length: i32,
    pub width: i32,
    pub mass: f32,
    pub strength: f32,
    pub evade: f32,
    /// The hull as it is modelled, ship-local: engines, wings and masts reach well past the decks. Only for keeping ships apart.
    pub body: Body,
    pub lift: Lift,
    pub decks: Vec<Deck>,
    pub mounts: Vec<Mount>,
    pub cost: Cost,
    /// Most fighters its deck crews can keep flying; hangars beyond that stay shut.
    #[serde(default)]
    pub wing: i32,
    /// Share of a shot that thick plating stops before it reaches any room. The hull still feels it. 0 for most.
    #[serde(default)]
    pub skin: f32,
    #[serde(default)]
    pub unlock: Option<String>,
}
impl Hull {
    /// Is (x,z) a square of this deck? x counts from the stern, z from port, both on the hull-wide grid.
    pub fn has(&self, deck: usize, x: i32, z: i32) -> bool {
        let Some(d) = self.decks.get(deck) else { return false };
        let c = x - d.offset;
        if c < 0 || c as usize >= d.widths.len() {
            return false;
        }
        let w = d.widths[c as usize];
        let z0 = (self.width - w) / 2;
        z >= z0 && z < z0 + w
    }
    pub fn is_lift(&self, x: i32, z: i32) -> bool {
        x == self.lift.x && z == self.lift.z
    }
    /// Ship-local centre of a square, at floor height.
    pub fn cell_pos(&self, deck: usize, x: i32, z: i32) -> V3 {
        let h = catalog().deck_height;
        v3(
            x as f32 + 0.5 - self.length as f32 / 2.0,
            deck as f32 * h - self.decks.len() as f32 * h / 2.0,
            z as f32 + 0.5 - self.width as f32 / 2.0,
        )
    }
    pub fn mount(&self, id: &str) -> Option<&Mount> {
        self.mounts.iter().find(|m| m.id == id)
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum InsideKind {
    Generator,
    Battery,
    Engine,
    Fuel,
    ShieldCore,
    Ammo,
    Computer,
    Repair,
    Hangar,
    BombBay,
    Cargo,
}
#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct InsidePart {
    pub id: String,
    pub kind: InsideKind,
    pub size: Size,
    pub name: String,
    pub blurb: String,
    /// Squares along x and along z before rotation.
    pub w: i32,
    pub d: i32,
    /// Power, storage, thrust, fuel, shield strength, shots, repair/s, fighters, bombs or cargo, by kind.
    pub output: f32,
    pub mass: f32,
    pub hp: f32,
    pub draw: f32,
    pub scrap: i32,
    #[serde(default)]
    pub unlock: Option<String>,
    #[serde(default)]
    pub only: Vec<HullClass>,
    #[serde(default)]
    pub aim: f32,
    #[serde(default)]
    pub dodge: f32,
    #[serde(default)]
    pub manoeuvre: f32,
    #[serde(default)]
    pub orders: u8,
    /// Ammo that explodes outward instead of into its neighbours.
    #[serde(default)]
    pub vents: bool,
    /// Fuel that does not burn.
    #[serde(default)]
    pub inert: bool,
    /// Fuel use multiplier for engines.
    #[serde(default = "one")]
    pub burn: f32,
}
fn one() -> f32 {
    1.0
}
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum OutsideKind {
    Gun,
    Beam,
    Pd,
    Missile,
    Booster,
    Emitter,
    Sensor,
    Armour,
}
impl OutsideKind {
    pub fn is_weapon(self) -> bool {
        matches!(self, Self::Gun | Self::Beam | Self::Pd | Self::Missile)
    }
}
#[derive(Clone, Debug, Serialize, Deserialize)]
#[serde(default)]
pub struct OutsidePart {
    pub id: String,
    pub kind: OutsideKind,
    pub size: Size,
    pub name: String,
    pub blurb: String,
    pub mass: f32,
    pub hp: f32,
    pub draw: f32,
    pub scrap: i32,
    pub unlock: Option<String>,
    pub faces: Vec<Face>,
    pub barrels: i32,
    pub tubes: i32,
    /// Tracers each barrel sends per firing. They share `damage` between them.
    pub rounds: i32,
    /// Per barrel, tube, or beam firing.
    pub damage: f32,
    /// How far damage carries on into the ship: each square on the path soaks room hp / pierce.
    pub pierce: f32,
    pub reload: f32,
    pub range: f32,
    pub speed: f32,
    /// Shots taken from the fed pool per firing (per tube for missiles).
    pub ammo: f32,
    pub spread: f32,
    /// Degrees/s for turrets, radians/s for missiles.
    pub turn: f32,
    pub hold: f32,
    pub burst: f32,
    pub intercept: f32,
    pub thrust: f32,
    pub burn: f32,
    pub cover: f32,
    pub sight: f32,
    pub aim: f32,
    pub armour: f32,
    pub plate: f32,
}
impl Default for OutsidePart {
    fn default() -> Self {
        OutsidePart {
            id: String::new(), kind: OutsideKind::Armour, size: Size::S, name: String::new(), blurb: String::new(), mass: 0.0, hp: 0.0,
            draw: 0.0, scrap: 0, unlock: None, faces: vec![], barrels: 0, tubes: 0, rounds: 1, damage: 0.0, pierce: 1.0, reload: 1.0, range: 0.0,
            speed: 0.0, ammo: 0.0, spread: 1.0, turn: 0.0, hold: 0.0, burst: 0.0, intercept: 0.0, thrust: 0.0, burn: 0.0, cover: 0.0,
            sight: 0.0, aim: 0.0, armour: 0.0, plate: 0.0,
        }
    }
}
#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct Fighter {
    pub hp: f32,
    pub speed: f32,
    pub damage: f32,
    pub reload: f32,
    pub range: f32,
    pub scrap: i32,
    pub pierce: f32,
}
#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct Bomb {
    pub damage: f32,
    pub pierce: f32,
    pub burst: f32,
    pub speed: f32,
    pub range: f32,
    pub reload: f32,
}
/// Numbers the battle uses that belong to no single part.
#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct BattleNumbers {
    /// Distance between fleets at the start.
    pub start_apart: f32,
    /// Spread in radians with perfect aim, and what is added at no aim at all.
    pub aim_base: f32,
    pub aim_miss: f32,
    /// How far (units per second of flight) a nimble, dodging hull throws off a shot.
    pub evade: f32,
    /// How far a ship with no sensors can see in clear space.
    pub sight: f32,
    /// Strength of one shield arc per unit of core output.
    pub shield: f32,
    /// Share of the core output given back each second, over all arcs.
    pub shield_regen: f32,
    /// Seconds before a failed arc can form again.
    pub shield_wait: f32,
    /// Seconds into a battle after which a failed arc stays down.
    pub shield_tires: f32,
    /// How much a slow turret loses against a nimble target: spread from dodging grows with (45 / turn) to this power.
    pub track: f32,
    /// How much harder a light gun or beam cutter hits a fighter: fused shells, and crews who train for it.
    #[serde(default = "one")]
    pub swat: f32,
    /// Aim a ship loses while it is being hit hard, and the share of its hull that must land in a few seconds to cost it half of that.
    pub rattle: f32,
    pub rattle_at: f32,
    /// How much more a ship weaves for each enemy beyond the first that has it as a target.
    pub hunted: f32,
    /// Reload when only one kind of weapon is allowed to fire: the other crews help.
    pub one_kind: f32,
    /// A beam has no flight time; a dodging hull spoils it as if it took this many seconds.
    pub beam_lag: f32,
    /// Share of their speed that repair bays keep once shields have tired.
    pub repair_tired: f32,
    /// Share of its stopping power that plate keeps by then.
    #[serde(default = "one")]
    pub plate_tired: f32,
    /// Frames give under long fire: from when shields tire, blows cost the hull more and more, up to this many times.
    #[serde(default = "one")]
    pub strain: f32,
    /// How far a dodging ship can be from where a bomb was thrown, squares a second.
    pub bomb_dodge: f32,
    /// Battles draw ships this much larger than their squares (`BattleWorld.SCALE`), so ships keep apart by that size.
    #[serde(default = "one")]
    pub drawn: f32,
    /// Reload of the racks of a ship told to use missiles only: every hand passes missiles.
    pub one_missiles: f32,
    /// How much each point of sensor aim tightens a ship's fire.
    pub mast: f32,
    /// How much truer shots fall from above, at most.
    pub high_ground: f32,
    /// How steeply a ship told to get above or below goes, as a share of its distance.
    pub climb: f32,
    /// Seconds an ambushed ship with a small computer takes to answer, and the shield it is caught with.
    pub surprise: f32,
    pub surprise_shield: f32,
    /// Most fighters one side can have in a battle.
    pub wing_side: i32,
    /// Plate stops armour*this / (armour*this + weapon damage) of each hit.
    pub armour: f32,
    /// Room squares soak hp per square * this / pierce.
    pub soak: f32,
    pub empty_soak: f32,
    /// Hull strength lost per point soaked by a room, by an empty square, and per point that leaves the far side.
    pub hull_room: f32,
    pub hull_empty: f32,
    pub hull_through: f32,
    /// Chance of fire per point of damage to an ordinary room; fuel and ammo multiply it.
    pub fire_chance: f32,
    pub fire_damage: f32,
    pub fire_time: f32,
    pub blast_rooms: f32,
    pub blast_hull: f32,
    /// One explosion never takes more than this share of the hull.
    pub blast_cap: f32,
    pub repair: f32,
    pub engine_burn: f32,
    pub booster_burn: f32,
    /// Base walls, per tier.
    pub wall_hp: f32,
    /// Share of its damage a shell, beam or small missile does to a base.
    pub wall_shells: f32,
    /// The same for a bomb or torpedo.
    pub wall_bombs: f32,
    pub turret_hp: f32,
    pub turret_damage: f32,
    pub turret_reload: f32,
    pub turret_range: f32,
}
#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct Catalog {
    pub version: u32,
    pub deck_height: f32,
    pub hulls: Vec<Hull>,
    pub inside: Vec<InsidePart>,
    pub outside: Vec<OutsidePart>,
    pub fighter: Fighter,
    pub bomb: Bomb,
    pub battle: BattleNumbers,
}
impl Catalog {
    pub fn hull(&self, id: &str) -> Option<&Hull> {
        self.hulls.iter().find(|h| h.id == id)
    }
    pub fn inside(&self, id: &str) -> Option<&InsidePart> {
        self.inside.iter().find(|p| p.id == id)
    }
    pub fn outside(&self, id: &str) -> Option<&OutsidePart> {
        self.outside.iter().find(|p| p.id == id)
    }
}
static C: OnceLock<Catalog> = OnceLock::new();
/// For the balance tool only: uses other numbers than the built-in ones. Works once, before the first `catalog()`.
/// The game never calls this; saves and replays are only true under the built-in catalogue.
pub fn try_numbers(json: &str) -> Result<(), String> {
    let c = serde_json::from_str(json).map_err(|e| e.to_string())?;
    C.set(c).map_err(|_| "The catalogue is already in use.".to_string())
}
pub fn catalog() -> &'static Catalog {
    C.get_or_init(|| serde_json::from_str(CATALOG_JSON).expect("data/catalog.json is valid"))
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn hull_square_counts_match_the_brief() {
        for h in &catalog().hulls {
            let (decks, squares) = match h.class {
                HullClass::Corvette => (2, 48),
                HullClass::Bomber => (2, 70),
                HullClass::Destroyer => (3, 160),
                HullClass::Cruiser => (4, 300),
                HullClass::Carrier => (4, 340),
                HullClass::Hauler => (2, 90),
            };
            let mut n = 0;
            for d in 0..h.decks.len() {
                assert!(h.has(d, h.lift.x, h.lift.z), "{} lift missing on deck {d}", h.id);
                for x in 0..h.length {
                    n += (0..h.width).filter(|z| h.has(d, x, *z)).count();
                }
            }
            assert_eq!((h.decks.len(), n as i32, h.squares), (decks, squares, squares), "{}", h.id);
        }
        assert_eq!(catalog().hulls.len(), 12);
    }
}
