//! What one side may know. The screen and the strategic computer get exactly this and nothing else.
use super::*;

/// See `docs/VIEW.md` for a real sample.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct View {
    pub side: u8,
    /// Map seconds.
    pub t: f32,
    pub status: Status,
    pub why: String,
    pub map: String,
    pub name: String,
    pub conquest: bool,
    /// Width (x) and depth (z).
    pub size: [f32; 2],
    /// The two sides' names and factions; no secrets.
    pub names: [(String, Faction); 2],
    pub fog: Fog,
    pub sight: Vec<Sight>,
    /// Clouds, rocks and ice are too big to hide: everyone has them on the chart.
    pub zones: Vec<ZoneSpec>,
    pub squads: Vec<OwnSquad>,
    pub bases: Vec<OwnBase>,
    pub enemies: Vec<EnemySquad>,
    /// Bases of others that have been seen.
    pub sites: Vec<Site>,
    pub signals: Vec<Signal>,
    pub wrecks: Vec<SeenWreck>,
    pub drones: Vec<Drone>,
    /// Own mines, and those of the enemy that have been spotted.
    pub mines: Vec<Mine>,
    pub objectives: Vec<Objective>,
    pub notices: Vec<Notice>,
    pub story: Vec<Line>,
    pub choice: Option<Choice>,
    /// (words, seconds left)
    pub clock: Option<(String, f32)>,
    pub unlocked: Vec<String>,
    pub tokens: u8,
    /// The battle that has to be fought before time goes on.
    pub battle: Option<BattleCard>,
    /// The battle that a Redraft token could still replace.
    pub redraft: Option<Id>,
    pub known: Vec<Known>,
    /// Salvaged computers that remember something: (part, traits).
    pub computers: Vec<(String, Vec<Trait>)>,
    pub tally: Tally,
    /// Seconds left to take a base, in Conquest, when there is none.
    pub baseless: Option<f32>,
    /// Every design used by own ships and queues, by `ShipSum::key`. Empty in `view_light`.
    pub designs: BTreeMap<String, Design>,
}
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Fog {
    pub w: usize,
    pub h: usize,
    /// base64 of w*h bytes, row by row from z = 0: 0 never seen, 1 seen before, 2 in sight now.
    pub cells: String,
}
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct OwnSquad {
    pub id: Id,
    pub name: String,
    pub pos: V3,
    pub heading: f32,
    /// Map units a second here and now; 0 when it is holding still.
    pub speed: f32,
    pub task: Task,
    /// What it is doing, in a few words: "Going to Kiln".
    pub doing: String,
    /// Points still ahead, for the dashed course line.
    pub course: Vec<V3>,
    /// Seconds to the end of the course.
    pub eta: Option<f32>,
    pub docked: Option<Id>,
    pub fuel: f32,
    pub ammo: f32,
    /// Map units left in the tanks.
    pub range: f32,
    /// Seconds for which nobody can attack it.
    pub safe: f32,
    pub drones: i32,
    pub mines: i32,
    pub locked: bool,
    /// Has a standing order to bring stock, and nothing to load just now.
    #[serde(default)]
    pub waiting: bool,
    /// Lying low where it is hard to see.
    pub hidden: bool,
    pub env: Env,
    /// Fighting worth, in scrap.
    pub worth: f32,
    pub cargo: Stock,
    pub cargo_room: f32,
    pub ships: Vec<OwnShip>,
}
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct OwnShip {
    pub id: Id,
    pub name: String,
    pub hull: String,
    /// Key into `View::designs`.
    pub design: String,
    pub design_name: String,
    pub class: String,
    pub armed: bool,
    pub cargo_room: f32,
    pub speed: f32,
    pub scrap: f32,
    pub condition: Condition,
    pub wear: f32,
    pub traits: Vec<Trait>,
    pub battles: u32,
    pub kills: u32,
    /// Has a computer that works.
    pub awake: bool,
}
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct OwnBase {
    pub id: Id,
    pub name: String,
    pub kind: BaseKind,
    pub pos: V3,
    pub stock: Stock,
    pub walls: f32,
    pub guns: Vec<f32>,
    pub queue: Vec<QueueItem>,
    pub berth: Vec<OwnShip>,
    /// Someone else is taking it: 0..1.
    pub capture: f32,
    /// Walls down and enemy warships overhead: the queue stands still.
    pub besieged: bool,
    /// Seconds until a hostile squad in sight could be here.
    pub threat: Option<f32>,
    /// Scrap is kept for building.
    #[serde(default)]
    pub saving: bool,
}
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct QueueItem {
    pub name: String,
    /// Key into `View::designs`.
    pub design: String,
    pub hull: String,
    pub class: String,
    pub refit: Option<Id>,
    pub left: f32,
    pub total: f32,
}
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct EnemySquad {
    pub id: Id,
    /// "Unknown ships" until seen close.
    pub name: String,
    /// "3 ships, 0:25 away"
    pub text: String,
    pub pos: V3,
    pub heading: f32,
    pub speed: f32,
    pub count: u32,
    /// In sight now; if not, this is where it was last seen.
    pub now: bool,
    /// Seconds since it was last seen.
    pub age: f32,
    /// Empty until seen close.
    pub ships: Vec<GhostShip>,
    /// Seconds to the nearest own squad or base if it came straight here.
    pub eta: Option<f32>,
    pub near: Option<Id>,
}
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Site {
    pub id: Id,
    pub name: String,
    pub kind: BaseKind,
    /// 0, 1 or 2 for nobody.
    pub owner: u8,
    pub pos: V3,
    pub walls: f32,
    pub guns: u32,
    pub guards: u32,
    pub now: bool,
    pub age: f32,
    /// How far our own capture has got.
    pub capture: f32,
    /// "Weakly guarded"
    pub text: String,
}
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Signal {
    pub id: Id,
    pub pos: V3,
    /// "Signal, unexplored"
    pub title: String,
    /// "Probably a base"
    pub text: String,
    pub base: bool,
}
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct SeenWreck {
    pub id: Id,
    pub pos: V3,
    pub name: String,
    pub from_side: u8,
    /// Its worth in scrap, parts and all.
    pub worth: f32,
    pub parts: i32,
    /// "6 parts, 120 scrap"
    pub text: String,
    pub computer: bool,
}
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct BattleCard {
    pub id: Id,
    pub at: V3,
    pub env: Env,
    /// Which side of the setup is ours.
    pub we: u8,
    /// False when others fight it (the other side raiding a base that is nobody's): settle it without a word.
    pub ours: bool,
    pub base: Option<Id>,
    pub title: String,
    /// "ours", "theirs" or none.
    pub ambush: Option<String>,
    pub redone: bool,
}

fn own_ship(s: &Ship) -> OwnShip {
    OwnShip {
        id: s.id, name: s.name.clone(), hull: s.design.hull.clone(), design: s.sum.key.clone(), design_name: s.design.name.clone(), class: s.sum.class.clone(),
        armed: s.sum.armed, cargo_room: s.sum.cargo, speed: s.sum.speed, scrap: s.sum.scrap, condition: s.condition.clone(), wear: s.wear(), traits: s.traits.clone(),
        battles: s.battles, kills: s.kills, awake: s.has_computer(),
    }
}
pub(crate) fn wreck_card(w: &Wreck) -> SeenWreck {
    let parts: i32 = w.stock.parts.values().sum::<i32>() + w.computer.is_some() as i32;
    SeenWreck {
        id: w.id, pos: w.pos, name: w.name.clone(), from_side: w.from_side, worth: stock_worth(&w.stock), parts, computer: w.computer.is_some(),
        text: format!("{parts} {}, {:.0} scrap", if parts == 1 { "part" } else { "parts" }, w.stock.scrap),
    }
}
pub(crate) fn stock_worth(s: &Stock) -> f32 {
    s.scrap + s.fuel * 0.3 + s.ammo * 0.1 + s.parts.iter().map(|(k, n)| part_scrap(k) * *n as f32).sum::<f32>()
}

impl War {
    fn place_name(&self, side: u8, id: Id) -> String {
        match self.base(id) {
            Some(b) if b.side == side || self.sides[side as usize].base_seen.contains_key(&id) => b.name.clone(),
            _ => "the signal".into(),
        }
    }
    /// (words, course)
    fn doing(&self, q: &Squad) -> (String, Vec<V3>) {
        let base = |id: Id| self.base(id).map(|b| b.pos).into_iter().collect::<Vec<_>>();
        let home = || self.nearest_base(q.side, q.pos).map(|b| b.pos).into_iter().collect::<Vec<_>>();
        let who = |id: Id| self.squad(id).filter(|o| o.side == q.side).map(|o| o.name.clone()).unwrap_or_default();
        match &q.task {
            Task::Idle => (if q.docked.is_some() { "In dock".into() } else { "Holding".into() }, vec![]),
            Task::Go { path } => ("Under way".into(), path.clone()),
            Task::Attack { squad } => {
                let g = self.sides[q.side as usize].ghosts.get(squad);
                (format!("Hunting {}", g.map_or("nobody", |g| if g.close { &g.name } else { "unknown ships" })), g.map(|g| g.pos).into_iter().collect())
            }
            Task::Raid { base: b } => (format!("Raiding {}", self.place_name(q.side, *b)), base(*b)),
            Task::Salvage { wreck } => match self.sides[q.side as usize].wreck_seen.get(wreck) {
                Some(w) if q.cargo().weight() < q.cargo_room() * 0.95 => {
                    (if q.work > 0.0 { "Cutting up a wreck".into() } else { "Going to a wreck".into() }, if q.work > 0.0 { vec![] } else { vec![w.pos] })
                }
                _ => ("Bringing salvage home".into(), home()),
            },
            Task::Capture { base: b } => (format!("Taking {}", self.place_name(q.side, *b)), base(*b)),
            Task::Haul { from, .. } if self.stalled(q) => (format!("Waiting at {}: no load to spare", self.place_name(q.side, *from)), vec![]),
            Task::Haul { from, to, .. } => {
                let loaded = !q.cargo().is_empty();
                let b = if loaded { *to } else { *from };
                (format!("{} {}", if loaded { "Carrying stock to" } else { "Loading at" }, self.place_name(q.side, b)), base(b))
            }
            Task::Dock { base: b } => {
                if q.docked == Some(*b) { (format!("In dock at {}", self.place_name(q.side, *b)), vec![]) } else { (format!("Going to {}", self.place_name(q.side, *b)), base(*b)) }
            }
            Task::Ambush => ("Lying in wait".into(), vec![]),
            Task::Escort { squad } => (format!("Escorting {}", who(*squad)), vec![]),
            Task::LayMines { at } => ("Going to lay mines".into(), vec![*at]),
        }
    }
    pub fn view(&self, side: u8) -> View {
        let mut v = self.view_light(side);
        let mut put = |k: &String, d: &Design| {
            if !v.designs.contains_key(k) {
                v.designs.insert(k.clone(), d.clone());
            }
        };
        for q in self.squads.iter().filter(|q| q.side == side) {
            q.ships.iter().for_each(|s| put(&s.sum.key, &s.design));
        }
        for b in self.bases.iter().filter(|b| b.side == side) {
            b.berth.iter().for_each(|s| put(&s.sum.key, &s.design));
            b.queue.iter().for_each(|q| put(&design_key(&q.design), &q.design));
        }
        v
    }
    /// The view without the drawings, for frequent refreshes.
    pub fn view_light(&self, side: u8) -> View {
        let side = side.min(1);
        let me = &self.sides[side as usize];
        let t = self.t();
        let zones = &self.spec.zones;
        let sight = self.sight_of(side);
        // Fog.
        let mut cells = me.explored.clone();
        let (cw, ch) = (self.spec.size[0] / FOG_W as f32, self.spec.size[1] / FOG_H as f32);
        for (i, c) in cells.iter_mut().enumerate() {
            let p = v3(((i % FOG_W) as f32 + 0.5) * cw, 0.0, ((i / FOG_W) as f32 + 0.5) * ch);
            if sight.iter().any(|s| (s.pos.x - p.x) * (s.pos.x - p.x) + (s.pos.z - p.z) * (s.pos.z - p.z) <= s.r * s.r) {
                *c = 2;
            }
        }
        // Own things.
        let mut squads = vec![];
        for q in self.squads.iter().filter(|q| q.side == side) {
            let (doing, course) = self.doing(q);
            let moving = q.still <= TICK && q.docked.is_none() && !course.is_empty();
            let pace = self.pace(q);
            let mut len = 0.0;
            let mut at = q.pos;
            for p in &course {
                len += at.dist(*p);
                at = *p;
            }
            squads.push(OwnSquad {
                id: q.id, name: q.name.clone(), pos: q.pos, heading: q.heading, speed: if moving { pace } else { 0.0 }, task: q.task.clone(), doing,
                eta: if course.is_empty() { None } else { Some(len / pace.max(0.1)) }, course, docked: q.docked, fuel: q.fuel, ammo: q.ammo, range: q.range(),
                safe: (q.safe_until - t).max(0.0), drones: q.drones, mines: q.mines, locked: q.locked, waiting: self.stalled(q), hidden: q.docked.is_none() && showing(zones, q) < 0.5,
                env: self.env_at(q.pos), worth: q.worth(), cargo: q.cargo(), cargo_room: q.cargo_room(), ships: q.ships.iter().map(own_ship).collect(),
            });
        }
        let mine = |id: &u32| self.base(*id).is_some_and(|b| b.side == side);
        // Others, only as far as this side knows.
        let mut enemies = vec![];
        for (id, g) in &me.ghosts {
            let spots = squads.iter().map(|q| (q.id, q.pos)).chain(self.bases.iter().filter(|b| mine(&b.id)).map(|b| (b.id, b.pos)));
            let near = spots.map(|(i, p)| (i, p.dist(g.pos))).min_by(|a, b| a.1.total_cmp(&b.1));
            // A squad holding still is timed at an ordinary pace: what matters is how soon it could be here.
            let eta = near.map(|(_, d)| (d - CONTACT).max(0.0) / if g.speed > 0.5 { g.speed } else { 4.5 });
            let n = format!("{} {}", g.count, if g.count == 1 { "ship" } else { "ships" });
            let text = if g.now { eta.map_or(n.clone(), |e| format!("{n}, {} away", clock_text(e))) } else { format!("{n}, seen {} ago", clock_text(t - g.t)) };
            enemies.push(EnemySquad {
                id: *id, name: g.name.clone(), text, pos: g.pos, heading: g.heading, speed: g.speed, count: g.count, now: g.now, age: t - g.t, ships: g.ships.clone(), eta,
                near: near.map(|n| n.0),
            });
        }
        let mut sites = vec![];
        for (id, s) in &me.base_seen {
            let Some(b) = self.base(*id) else { continue };
            let text = if s.kind == BaseKind::Lifeboat {
                "Nobody fires on it"
            } else if s.walls <= 0.05 {
                if s.side == 2 { "Nobody home" } else { "Walls down" }
            } else if s.guns + s.guards * 2 <= 2 {
                "Weakly guarded"
            } else if s.guns + s.guards * 2 <= 5 {
                "Guarded"
            } else {
                "Heavily guarded"
            };
            sites.push(Site {
                id: *id, name: s.name.clone(), kind: s.kind, owner: s.side, pos: b.pos, walls: s.walls, guns: s.guns, guards: s.guards, now: s.now, age: t - s.t,
                capture: if b.capturer == Some(side) { b.capture } else { 0.0 }, text: text.into(),
            });
        }
        // Bases are noisy: everyone hears them across the belt, but a signal does not say whose it is.
        let mut signals: Vec<Signal> = self
            .bases
            .iter()
            .filter(|b| b.side != side && !me.base_seen.contains_key(&b.id))
            .map(|b| Signal { id: b.id, pos: b.pos, title: "Signal, unexplored".into(), text: "Probably a base".into(), base: true })
            .collect();
        // Engines just out of sight can be heard too, roughly. Ships lying still cannot.
        for q in self.squads.iter().filter(|q| q.side != side && q.docked.is_none() && q.still < 1.0) {
            if me.ghosts.get(&q.id).is_some_and(|g| g.now) {
                continue;
            }
            let k = showing(zones, q);
            if sight.iter().any(|s| s.pos.dist(q.pos) <= s.r * k * 1.5) {
                let rough = |x: f32| (x / 24.0).round() * 24.0;
                signals.push(Signal { id: q.id, pos: v3(rough(q.pos.x), 0.0, rough(q.pos.z)), title: "Signal, moving".into(), text: "Probably ships".into(), base: false });
            }
        }
        let wrecks = me.wreck_seen.values().cloned().collect();
        let bases = self
            .bases
            .iter()
            .enumerate()
            .filter(|(_, b)| b.side == side)
            .map(|(i, b)| OwnBase {
                saving: b.saving,
                besieged: self.besieged(i),
                id: b.id, name: b.name.clone(), kind: b.kind, pos: b.pos, stock: b.stock.clone(), walls: b.walls, guns: b.guns.clone(),
                queue: b.queue.iter().map(|q| QueueItem {
                    name: q.name.clone(), design: design_key(&q.design), hull: q.design.hull.clone(), class: q.design.hull().map_or("", |h| class_word(h.class)).into(), refit: q.refit, left: q.left, total: q.total,
                }).collect(),
                berth: b.berth.iter().map(own_ship).collect(),
                capture: if b.capturer.is_some_and(|c| c != side) { b.capture } else { 0.0 },
                threat: me.ghosts.values().filter(|g| g.now && g.speed > 0.0).map(|g| (g.pos.dist(b.pos) - CONTACT).max(0.0) / g.speed.max(0.5)).filter(|e| *e < 60.0).min_by(f32::total_cmp),
            })
            .collect();
        let battle = self.pending.as_ref().map(|p| {
            let we = p.sides.iter().position(|s| *s == side).unwrap_or(0);
            BattleCard {
                id: p.id, at: p.at, env: p.setup.env, we: we as u8, ours: p.sides.contains(&side), base: p.base, redone: p.redone,
                title: format!("{} against {}", p.setup.sides[we].name, p.setup.sides[1 - we].name),
                ambush: p.setup.ambush.map(|a| if a as usize == we { "ours".into() } else { "theirs".into() }),
            }
        });
        View {
            side,
            t,
            status: self.status,
            why: self.why.clone(),
            map: self.spec.id.clone(),
            name: self.spec.name.clone(),
            conquest: self.spec.kind == MapKind::Conquest,
            size: self.spec.size,
            names: [0, 1].map(|i| (self.sides[i].name.clone(), self.sides[i].faction)),
            fog: Fog { w: FOG_W, h: FOG_H, cells: base64(&cells) },
            sight,
            zones: zones.clone(),
            squads,
            bases,
            enemies,
            sites,
            signals,
            wrecks,
            drones: self.drones.iter().filter(|d| d.side == side || War::spot(&self.sight_of(side), d.pos, 0.7) > 0).cloned().collect(),
            mines: self.mines.iter().filter(|m| m.side == side || me.mine_seen.contains(&m.id)).cloned().collect(),
            objectives: if side == 0 { self.objectives.iter().filter(|o| o.state != GoalState::Hidden).cloned().collect() } else { vec![] },
            notices: me.notices.clone(),
            story: if side == 0 { self.story.clone() } else { vec![] },
            choice: if side == 0 { self.choice.clone() } else { None },
            clock: if side == 0 { self.clock.as_ref().map(|c| (c.0.clone(), (c.1 - t).max(0.0))) } else { None },
            unlocked: me.unlocked.clone(),
            tokens: me.tokens,
            battle,
            redraft: if self.can_redraft(side).is_ok() { self.last.as_ref().map(|l| l.id) } else { None },
            known: me.known.clone(),
            computers: me.computers.clone(),
            tally: me.tally.clone(),
            baseless: if self.spec.kind == MapKind::Conquest { me.baseless.map(|b| (BASELESS - (t - b)).max(0.0)) } else { None },
            designs: BTreeMap::new(),
        }
    }
}
