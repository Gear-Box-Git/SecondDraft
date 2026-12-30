//! Maps that nobody drew by hand: Conquest, skirmish and the test range.
use super::*;
use crate::battle::{Setup, ShipSetup, Side, RULES_VERSION};

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum MapSize {
    Small,
    #[default]
    Medium,
    Large,
}
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct ConquestSetup {
    pub size: MapSize,
    /// 0..1: how much of the belt is rocks, dust, ice and wrecks.
    pub density: f32,
    /// Which faction the player leads.
    pub faction: Faction,
    pub seed: u64,
    /// Starting stock: 0.5 lean, 1 normal, 2 rich.
    pub wealth: f32,
}
impl Default for ConquestSetup {
    fn default() -> Self {
        ConquestSetup { size: MapSize::Medium, density: 0.5, faction: Faction::Halyard, seed: 1, wealth: 1.0 }
    }
}
const NAMES: [&str; 30] = [
    "Slip Two", "Candle Row", "Tin Harbour", "Lower Hook", "Wether", "Coldfinger", "Old Tally", "Bracket", "Salt Stair", "Pinch Point", "Hob End", "Rivet", "Long Acre", "Mooring Nine", "Gannet Rock", "The Shelf", "Quill",
    "Anker", "Three Lamps", "Hollow Way", "Sump", "Dunnage", "Kettle Bank", "Farthing", "The Cooper", "Halfpenny", "Marl", "Oxbow", "Tenter", "Lee Gate",
];

/// A fair map: the far half is the near half turned round, so neither side starts better off.
pub fn conquest(c: &ConquestSetup) -> MapSpec {
    let mut r = Rng::new(c.seed).fork(9);
    let (w, h, pairs, tokens) = match c.size {
        MapSize::Small => (460.0, 300.0, 1, 2),
        MapSize::Medium => (680.0, 440.0, 3, 2),
        MapSize::Large => (920.0, 600.0, 5, 3),
    };
    let turn = |p: P| [w - p[0], p[1], h - p[2]];
    let mut names: Vec<&str> = NAMES.to_vec();
    let mut name = |r: &mut Rng| names.remove(r.below(names.len())).to_string();
    let wealth = if c.wealth.is_finite() { c.wealth.clamp(0.25, 3.0) } else { 1.0 };
    let stock = |s: f32, f: f32, a: f32| StockSpec { scrap: (s * wealth).round(), fuel: (f * wealth).round(), ammo: (a * wealth).round(), parts: Default::default() };
    let mut spec = MapSpec {
        id: format!("conquest-{}", c.seed), name: "Conquest".into(), kind: MapKind::Conquest, minutes: match c.size { MapSize::Small => 40, MapSize::Medium => 75, MapSize::Large => 120 },
        blurb: "Take every base, or leave the other side without one for five minutes.".into(), size: [w, h], ..Default::default()
    };
    let other = if c.faction == Faction::Halyard { Faction::Ember } else { Faction::Halyard };
    let label = |f: Faction| if f == Faction::Halyard { "Halyard" } else { "Ember" }.to_string();
    spec.sides = [
        SideSpec { name: label(c.faction), faction: c.faction, tokens, ..Default::default() },
        SideSpec { name: label(other), faction: other, ai: Some(AiSpec::default()), ..Default::default() },
    ];
    // Homes.
    let home = [w * 0.1, 0.0, (h * r.range(0.3, 0.7)).round()];
    let mut taken: Vec<P> = vec![home, turn(home)];
    let hn = [name(&mut r), name(&mut r)];
    for (i, at) in [home, turn(home)].into_iter().enumerate() {
        spec.bases.push(BaseSpec {
            flow: 1.0,
            dry: false,
            key: format!("home{i}"), name: hn[i].clone(), kind: BaseKind::Yard, side: i as u8, at, stock: stock(2200.0, 300.0, 900.0), walls: 1.0, guns: None, berth: vec![], known: false, only_if: None,
        });
        spec.squads.push(SquadSpec {
            key: format!("first{i}"), side: i as u8, name: if spec.sides[i].faction == Faction::Halyard { "Lark squad" } else { "Ember patrol" }.into(), at,
            ships: vec![
                ShipSpec { stock: Some("lark_standard".into()), ..Default::default() },
                ShipSpec { stock: Some("wren_picket".into()), n: Some(2), ..Default::default() },
            ],
            task: TaskSpec::Idle, fuel: 1.0, ammo: 1.0, dock: Some(format!("home{i}")), present: true, locked: false, carry: 0, steady: false, only_if: None,
        });
        spec.squads.push(SquadSpec {
            key: format!("haul{i}"), side: i as u8, name: "Haulers".into(), at, ships: vec![ShipSpec { stock: Some("mule_pack".into()), ..Default::default() }],
            task: TaskSpec::Idle, fuel: 1.0, ammo: 1.0, dock: Some(format!("home{i}")), present: true, locked: false, carry: 0, steady: false, only_if: None,
        });
    }
    // Neutral ground: pairs of bases, and one in the middle that both sides will want.
    let far = |taken: &Vec<P>, p: P, d: f32| taken.iter().all(|t| p3(*t).dist(p3(p)) >= d);
    let mid = [w * 0.5, 0.0, h * 0.5];
    let kinds = [BaseKind::Depot, BaseKind::Slip, BaseKind::Depot, BaseKind::Yard, BaseKind::Slip];
    let mut put = |spec: &mut MapSpec, r: &mut Rng, key: String, kind: BaseKind, at: P, guarded: bool| {
        let n = name(r);
        spec.bases.push(BaseSpec {
            flow: 1.0,
            dry: false,
            key, name: n, kind, side: 2, at, stock: stock(400.0, 160.0, 350.0), walls: if guarded { 0.6 } else { 0.0 }, guns: None, berth: vec![], known: false, only_if: None,
        });
    };
    if c.size != MapSize::Small || r.chance(0.6) {
        taken.push(mid);
        put(&mut spec, &mut r, "mid".into(), if c.size == MapSize::Large { BaseKind::Foundry } else { BaseKind::Slip }, mid, true);
    }
    for i in 0..pairs {
        for (gap, tries) in [(130.0, 60), (95.0, 60), (60.0, 200)] {
            let found = (0..tries).find_map(|_| {
                let p = [r.range(w * 0.12, w * 0.5).round(), 0.0, r.range(h * 0.1, h * 0.9).round()];
                (far(&taken, p, gap) && p3(p).dist(p3(turn(p))) >= gap).then_some(p)
            });
            if let Some(p) = found {
                taken.push(p);
                taken.push(turn(p));
                let k = kinds[i % kinds.len()];
                put(&mut spec, &mut r, format!("n{i}a"), k, p, i > 0);
                put(&mut spec, &mut r, format!("n{i}b"), k, turn(p), i > 0);
                break;
            }
        }
    }
    // Weather.
    let density = if c.density.is_finite() { c.density.clamp(0.0, 1.0) } else { 0.5 };
    let zones = 1 + (density * w * h / 42000.0).round() as usize;
    for _ in 0..zones {
        let env = *r.pick(&[Env::Dust, Env::Rocks, Env::Rocks, Env::Ice, Env::Wreckfield]);
        let p = [r.range(w * 0.05, w * 0.55).round(), 0.0, r.range(h * 0.05, h * 0.95).round()];
        let rad = r.range(35.0, 75.0).round();
        // Nobody's yard opens inside a cloud.
        if p3(p).dist(p3(home)) < rad + 30.0 || p3(p).dist(p3(turn(home))) < rad + 30.0 {
            continue;
        }
        spec.zones.push(ZoneSpec { env, at: p, r: rad });
        spec.zones.push(ZoneSpec { env, at: turn(p), r: rad });
        if env == Env::Wreckfield {
            for (k, at) in [p, turn(p)].into_iter().enumerate() {
                let id = spec.wrecks.len();
                spec.wrecks.push(WreckSpec {
                    key: format!("w{id}"), name: "Old hulk".into(), at, from: 1 - k as u8, stock: StockSpec { scrap: 220.0, fuel: 60.0, ammo: 160.0, parts: [("engine_m".to_string(), 1), ("gun_m".to_string(), 1)].into() }, ship: None,
                    computer: None, known: false, only_if: None,
                });
            }
        }
    }
    if r.chance(0.35) {
        // The planet's edge along one long side, the same for both.
        for x in [0.2, 0.5, 0.8] {
            spec.zones.push(ZoneSpec { env: Env::Giant, at: [w * x, 0.0, h * 1.16], r: h * 0.3 });
            spec.zones.push(ZoneSpec { env: Env::Giant, at: [w * (1.0 - x), 0.0, -h * 0.16], r: h * 0.3 });
        }
    }
    spec
}

/// A single battle with fleets of the player's choosing.
#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct Skirmish {
    pub env: Env,
    pub seed: u64,
    pub fleets: [Vec<Design>; 2],
    pub factions: Option<[Faction; 2]>,
    pub names: Option<[String; 2]>,
    pub ambush: Option<u8>,
}
pub fn skirmish(s: &Skirmish) -> Result<Setup, String> {
    let factions = s.factions.unwrap_or([Faction::Halyard, Faction::Ember]);
    let mut sides: [Side; 2] = Default::default();
    for i in 0..2 {
        let f = &s.fleets[i];
        if f.is_empty() {
            return Err("Both sides need at least one ship.".into());
        }
        if f.len() > SQUAD_SIZE {
            return Err("Six ships a side is the most.".into());
        }
        if let Some(d) = f.iter().find(|d| !d.check().buildable()) {
            return Err(format!("{} cannot be built as it is drawn.", d.name));
        }
        sides[i] = Side {
            faction: factions[i],
            name: s.names.as_ref().map_or(if i == 0 { "Your ships" } else { "Their ships" }.to_string(), |n| n[i].clone()),
            ships: fleet(f, i as u32 * 100 + 1),
        };
    }
    if s.ambush.is_some_and(|a| a > 1) {
        return Err("Only one of the two sides can lie in ambush.".into());
    }
    Ok(Setup { rules: RULES_VERSION, seed: s.seed, env: s.env, sides, ambush: s.ambush, base: None, withdraw: vec![] })
}
pub(crate) fn fleet(f: &[Design], first: u32) -> Vec<ShipSetup> {
    f.iter()
        .enumerate()
        .map(|(i, d)| {
            let n = f[..i].iter().filter(|o| o.name == d.name).count();
            ShipSetup { id: first + i as u32, name: if n > 0 { format!("{} {}", d.name, n + 1) } else { d.name.clone() }, design: d.clone(), condition: None, traits: vec![] }
        })
        .collect()
}
/// What a design faces on the test range. Everything there is unarmed unless its name says otherwise.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum RangeTarget {
    /// One hulk that does not shoot back.
    #[default]
    Hulk,
    /// Three quick, unarmed corvettes: tests aim and turning.
    Runners,
    /// A destroyer of the same weight that does fight.
    Sparring,
    /// The same design, against itself.
    Mirror,
}
pub fn test_range(d: &Design, target: RangeTarget, env: Env, seed: u64) -> Result<Setup, String> {
    if !d.check().buildable() {
        return Err(format!("{} cannot be built as it is drawn.", d.name));
    }
    let unarmed = |hull: &str, name: &str| {
        let mut t = draw::draft(Faction::Ember, hull, Some(Style::Balanced), &[], 11);
        let c = catalog();
        t.outside.retain(|o| c.outside(&o.part).is_some_and(|p| !p.kind.is_weapon()));
        t.inside.retain(|i| c.inside(&i.part).is_some_and(|p| p.kind != InsideKind::Ammo));
        t.main = None;
        t.name = name.into();
        t
    };
    let them = match target {
        RangeTarget::Hulk => vec![unarmed("destroyer_lark", "Range hulk")],
        RangeTarget::Runners => vec![unarmed("corvette_wren", "Runner"); 3],
        RangeTarget::Sparring => vec![draw::draft(Faction::Ember, "destroyer_lark", Some(Style::Balanced), &[], 4)],
        RangeTarget::Mirror => vec![d.clone()],
    };
    skirmish(&Skirmish { env, seed, fleets: [vec![d.clone()], them], factions: None, names: Some(["Under test".into(), "The range".into()]), ambush: None })
}
