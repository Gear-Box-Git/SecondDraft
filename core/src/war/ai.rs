//! The strategic computer. It is handed a `View`, the same one a player's screen gets, and answers with `Command`s.
//! It has no other way to look or act. Difficulty changes how often it thinks and how far ahead, nothing else.
use super::draw;
use super::*;
use crate::design::Placed;

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Ai {
    pub spec: AiSpec,
    pub level: Difficulty,
    /// Which answer it gives when the story asks something.
    pub option: usize,
    pub rng: Rng,
    /// Map time of the next thought.
    next: f32,
    /// Battles so far, and when the last one was.
    fought: u32,
    last_fight: f32,
    /// How long each squad has been at what it is doing: (what, since).
    since: BTreeMap<Id, (String, f32)>,
    last_mines: f32,
    last_drone: f32,
    /// Places it has been to look at.
    looked: BTreeMap<Id, f32>,
    /// Raids in progress: squad -> (base, its walls before, battles fought so far).
    raids: BTreeMap<Id, (Id, f32, u32)>,
    /// Squads whose last raid did nothing to the walls, and when. They are given other work for a while.
    blunt: BTreeMap<Id, f32>,
    /// When each squad last lay down to wait. Nobody comes past for ever.
    #[serde(default)]
    lay: BTreeMap<Id, f32>,
    /// Copies it has drawn from what it met: design key, and what was changed.
    #[serde(default)]
    pub notes: Vec<(String, String)>,
}

fn flat(a: V3, b: V3) -> f32 {
    v3(a.x - b.x, 0.0, a.z - b.z).len()
}
/// What a ship of a class is usually worth in a fight.
fn guess(class: &str) -> f32 {
    match class {
        "corvette" => 500.0,
        "bomber" => 700.0,
        "destroyer" => 2000.0,
        "cruiser" => 3700.0,
        "carrier" => 4000.0,
        "hauler" => 90.0,
        _ => 1000.0,
    }
}
pub(crate) fn danger(e: &EnemySquad) -> f32 {
    if e.ships.is_empty() {
        return e.count as f32 * guess("");
    }
    e.ships.iter().map(|s| guess(&s.class) * match s.state.as_str() { "fresh" => 1.0, "marked" => 0.7, _ => 0.35 }).sum()
}
/// What it takes to break a base, in the same coin as `siege`. A raid may need several passes; walls stay down between them.
pub(crate) fn defence(s: &Site) -> f32 {
    let whole = [2200.0, 3500.0, 7500.0][s.kind.tier() as usize - 1];
    (if s.walls <= 0.05 { 0.0 } else { whole * (0.25 + 0.75 * s.walls) * 0.4 }) + s.guards as f32 * 700.0
}
/// Ships in the dock have to be fought, and bombs do not help with that. Those that have been seen close count for what they are;
/// the best six come out.
pub(crate) fn keepers(v: &View, s: &Site) -> f32 {
    // Squads standing beside the base join in as soon as anybody comes near.
    let by: f32 = v.enemies.iter().filter(|e| e.age < 180.0 && (7.0..50.0).contains(&flat(e.pos, s.pos))).map(danger).sum();
    let seen = v.enemies.iter().filter(|e| flat(e.pos, s.pos) < 7.0).flat_map(|e| &e.ships).filter(|x| x.class != "hauler");
    // Docks mend: what limps today is whole by the time anybody gets there.
    let mut all: Vec<f32> = seen.map(|x| guess(&x.class) * if x.state == "fresh" { 1.0 } else { 0.8 }).collect();
    all.sort_by(|a, b| b.total_cmp(a));
    all.truncate(s.guards as usize);
    all.resize(s.guards as usize, 1500.0);
    by + all.iter().take(SQUAD_SIZE).sum::<f32>()
}
/// Already on a raid there, with the fuel to arrive.
fn on_course(q: &OwnSquad, s: &Site) -> bool {
    q.task == (Task::Raid { base: s.id }) && q.range > flat(q.pos, s.pos)
}
/// The squads that would reach a base at about the same time, with those already on their way there. Whoever is out with too little
/// in the tanks for the trip and the road home fills up first: it would only turn round halfway.
fn party<'a>(v: &View, free: &[&'a OwnSquad], s: &Site) -> Vec<&'a OwnSquad> {
    let back = nearest(v, s.pos).map_or(0.0, |b| flat(b.pos, s.pos));
    let able: Vec<&OwnSquad> = free.iter().filter(|q| q.docked.is_some() || on_course(q, s) || v.bases.is_empty() || q.range > flat(q.pos, s.pos) + back).copied().collect();
    let near = able.iter().map(|q| flat(q.pos, s.pos)).fold(f32::MAX, f32::min);
    able.into_iter().filter(|q| q.task == (Task::Raid { base: s.id }) || flat(q.pos, s.pos) < near + 90.0).collect()
}
/// What goes for a guarded dock goes together: one good squad, or several that can wear the guards down between them.
fn enough(squads: &[f32], keepers: f32, nerve: f32) -> bool {
    let best = squads.iter().copied().fold(0.0, f32::max);
    best > keepers * nerve || squads.iter().sum::<f32>() > keepers * nerve * 1.6
}
/// How much a squad does to a base in one pass.
fn siege(q: &OwnSquad) -> f32 {
    q.ships
        .iter()
        .map(|s| {
            let k = match s.class.as_str() {
                "bomber" => if s.condition.bombs > 0 { 1500.0 } else { 100.0 },
                "destroyer" => 900.0,
                "cruiser" => 2200.0,
                "carrier" => 1500.0,
                "corvette" => 300.0,
                _ => 0.0,
            };
            k * (0.4 + 0.6 * s.condition.ammo) * (1.0 - s.wear * 0.7)
        })
        .sum()
}
/// Moves ammo stores that cannot reach the guns to the nearest place beside the lift. `None` if nothing needs or allows it.
pub fn feed_guns(d: &Design) -> Option<Design> {
    let c = catalog();
    let mut d = d.clone();
    let mut changed = false;
    for i in 0..d.inside.len() {
        let is_ammo = c.inside(&d.inside[i].part).is_some_and(|p| p.kind == InsideKind::Ammo);
        if !is_ammo || d.fed_ammo(|_| true).contains(&i) {
            continue;
        }
        let h = d.hull()?;
        let old = d.inside[i].clone();
        let mut best: Option<(i32, Placed)> = None;
        for deck in 0..h.decks.len() {
            for x in 0..h.length {
                for z in 0..h.width {
                    for rot in [false, true] {
                        let p = Placed { part: old.part.clone(), deck, x, z, rot };
                        if d.cannot_place(&p, Some(i)).is_some() {
                            continue;
                        }
                        let mut t = d.clone();
                        t.inside[i] = p.clone();
                        let far = (deck as i32 - old.deck as i32).abs() * 20 + (x - old.x).abs() + (z - old.z).abs() + (rot != old.rot) as i32;
                        if best.as_ref().map_or(true, |b| far < b.0) && t.fed_ammo(|_| true).contains(&i) {
                            best = Some((far, p));
                        }
                    }
                }
            }
        }
        if let Some((_, p)) = best {
            d.inside[i] = p;
            changed = true;
        }
    }
    changed.then_some(d)
}

impl Ai {
    pub fn new(spec: AiSpec, level: Difficulty, seed: u64) -> Ai {
        Ai { spec, level, option: 0, rng: Rng::new(seed).fork(77), next: 1.0, fought: 0, last_fight: 0.0, since: BTreeMap::new(), last_mines: 0.0, last_drone: 0.0, looked: BTreeMap::new(), raids: BTreeMap::new(), blunt: BTreeMap::new(), lay: BTreeMap::new(), notes: vec![] }
    }
    fn depth(&self) -> usize {
        self.level as usize
    }
    pub fn due(&self, t: f32) -> bool {
        t >= self.next
    }
    /// Seconds a squad has been at `what`.
    fn at_it(&mut self, id: Id, what: &str, t: f32) -> f32 {
        let e = self.since.entry(id).or_insert_with(|| (what.into(), t));
        if e.0 != what {
            *e = (what.into(), t);
        }
        t - e.1
    }

    /// How many warships it keeps at most.
    fn most(&self) -> usize {
        [10, 18, 22, 24][self.depth()].min(self.spec.most.unwrap_or(99))
    }
    /// Boldness against ships in a dock. Waiting makes it bolder about walls, which do not hit back for long. Guards do: every ship
    /// sent in alone is lost, and the next one has to be built from nothing. So while the fleet can still grow, it grows first.
    fn firm(&self, v: &View, nerve: f32, quiet: f32) -> f32 {
        let fleet = v.squads.iter().flat_map(|q| &q.ships).chain(v.bases.iter().flat_map(|b| &b.berth)).filter(|s| s.class != "hauler").count();
        let grows = !self.spec.no_building && fleet < self.most() && v.bases.iter().any(|b| b.kind != BaseKind::Depot);
        if grows { nerve.max((1.25 - quiet / 1400.0).clamp(0.5, 0.9)) } else { nerve }
    }
    pub fn think(&mut self, v: &View) -> Vec<Command> {
        self.next = v.t + [14.0, 8.0, 5.0, 3.0][self.depth()];
        if v.tally.fought != self.fought {
            self.fought = v.tally.fought;
            self.last_fight = v.t;
        }
        self.since.retain(|id, _| v.squads.iter().any(|q| q.id == *id));
        let mut out = vec![];
        if let Some(c) = &v.choice {
            out.push(Command::Choose { choice: c.id.clone(), option: self.option.min(c.options.len().saturating_sub(1)) });
        }
        self.dockyard(v, &mut out);
        self.muster(v, &mut out);
        if self.spec.stance != Stance::Hold {
            self.haulers(v, &mut out);
            self.warships(v, &mut out);
            self.drones(v, &mut out);
        }
        out
    }

    // ---- building -------------------------------------------------------------------------
    fn dockyard(&mut self, v: &View, out: &mut Vec<Command>) {
        // A gun that cannot be fed is put right before anything else.
        for b in v.bases.iter().filter(|b| b.kind != BaseKind::Depot && b.queue.is_empty()) {
            let docked = v.squads.iter().filter(|q| q.docked == Some(b.id)).flat_map(|q| &q.ships).chain(&b.berth);
            for s in docked {
                if let Some(d) = v.designs.get(&s.design).and_then(feed_guns) {
                    out.push(Command::Refit { base: b.id, ship: s.id, design: d });
                    return;
                }
            }
        }
        if self.spec.no_building {
            return;
        }
        // Shelves full of spares are scrap that has not been melted yet.
        for b in &v.bases {
            for (part, n) in &b.stock.parts {
                let keep = if part_scrap(part) >= 40.0 { 3 } else { 6 };
                if *n > keep {
                    out.push(Command::Melt { base: b.id, part: part.clone(), n: n - keep });
                }
            }
        }
        let ships = || v.squads.iter().flat_map(|q| &q.ships).chain(v.bases.iter().flat_map(|b| &b.berth));
        let coming = |c: &str| v.bases.iter().flat_map(|b| &b.queue).filter(|q| q.refit.is_none() && (q.class == c)).count();
        let haulers = ships().filter(|s| s.class == "hauler").count() + coming("hauler");
        let mut warships = ships().filter(|s| s.class != "hauler").count() + v.bases.iter().flat_map(|b| &b.queue).filter(|q| q.refit.is_none() && q.class != "hauler").count();
        let most = self.most();
        let wanted: Vec<&str> = v.objectives.iter().filter(|o| o.state == GoalState::Open).filter_map(|o| if let Goal::Build { class } = &o.goal { Some(class.as_str()) } else { None }).collect();
        let mut want_haulers = 1 + (v.bases.len() >= 2) as usize + (v.wrecks.len() >= 4) as usize;
        if v.objectives.iter().any(|o| o.state == GoalState::Open && matches!(o.goal, Goal::Salvage { .. } | Goal::Supply { .. })) {
            want_haulers = want_haulers.max(2);
        }
        if self.spec.no_haulers {
            want_haulers = 0;
        }
        let mut hauling = haulers;
        for b in v.bases.iter().filter(|b| b.kind != BaseKind::Depot) {
            if b.queue.len() >= 1 + (self.depth() >= 2) as usize || b.berth.len() >= BERTHS - 1 {
                continue;
            }
            let purse = b.stock.scrap;
            let mut try_build = |ai: &mut Ai, class: &str| -> bool {
                let Some(d) = ai.draw(v, b, class) else { return false };
                if price(&d, &b.stock) > purse {
                    return false;
                }
                out.push(Command::Build { base: b.id, design: d, name: String::new() });
                true
            };
            if let Some(c) = wanted.iter().find(|c| coming(c) == 0 && **c != "any") {
                if try_build(self, c) {
                    continue;
                }
            }
            if hauling < want_haulers && (warships > 0 || hauling == 0) {
                if try_build(self, "hauler") {
                    hauling += 1;
                }
                // Saving up for it: nothing can be captured or mended for long without one.
                if hauling == 0 || hauling < want_haulers && warships >= 3 {
                    continue;
                }
                if hauling >= want_haulers {
                    continue;
                }
            }
            if warships >= most {
                continue;
            }
            let enemy_base = v.sites.iter().any(|s| s.owner != v.side && s.kind != BaseKind::Lifeboat && s.walls > 0.05);
            let bombers = ships().filter(|s| s.class == "bomber").count() + coming("bomber");
            let big = matches!(b.kind, BaseKind::Yard | BaseKind::Foundry);
            // Thinking further ahead means saving for better ships while the fleet can wait.
            let save = warships >= 3 && self.depth() >= 1;
            let siege_on = v.objectives.iter().any(|o| o.state == GoalState::Open && matches!(o.goal, Goal::Capture { .. }));
            let mut plan: Vec<&str> = vec![];
            let line = ships().filter(|s| matches!(s.class.as_str(), "destroyer" | "cruiser" | "carrier")).count() + coming("destroyer") + coming("cruiser");
            let keep = v.sites.iter().filter(|s| s.owner != v.side && s.walls < 0.6).map(|s| s.guards as usize).max().unwrap_or(0);
            if (siege_on || keep > 0) && warships >= 2 && line < keep.min(3) + 1 && b.kind != BaseKind::Lifeboat {
                // The walls will come down; it is the ships behind them that need answering. Save up for it.
                if try_build(self, "destroyer") {
                    warships += 1;
                }
                continue;
            }
            // Bombers alone are shot down on the way: each one after the first follows a ship with guns.
            if enemy_base && bombers <= line && bombers < 2 + self.depth() + if siege_on { 3 } else { 0 } {
                plan.push("bomber");
            }
            if big && warships >= 4 && purse > 3600.0 {
                plan.push(if self.rng.chance(0.25) { "carrier" } else { "cruiser" });
            }
            if b.kind != BaseKind::Lifeboat {
                plan.push("destroyer");
            }
            if !save && !(siege_on && warships >= 2) || b.kind == BaseKind::Lifeboat {
                plan.push("corvette");
            }
            for c in plan {
                if try_build(self, c) {
                    warships += 1;
                    break;
                }
            }
        }
    }
    /// A design for this class, drawn the way this commander draws.
    fn draw(&mut self, v: &View, b: &OwnBase, class: &str) -> Option<Design> {
        let hulls: Vec<&crate::catalog::Hull> = catalog()
            .hulls
            .iter()
            .filter(|h| class_word(h.class) == class && b.kind.builds(h.class) && h.unlock.as_ref().map_or(true, |u| v.unlocked.contains(u)))
            .collect();
        let liked = self.spec.likes.iter().find_map(|l| hulls.iter().find(|h| h.id == *l));
        let hull = *liked.or_else(|| hulls.get(self.rng.below(hulls.len().max(1))))?;
        let seed = self.rng.next_u64() % 1000;
        let style = match class {
            "hauler" => Style::Hauler,
            "bomber" => Style::Bomber,
            "carrier" => Style::Carrier,
            _ => *self.rng.pick(&[Style::Balanced, Style::Gunline, Style::Lancer, Style::Missileer, Style::Brawler, Style::Bulwark, Style::Skirmisher]),
        };
        if class != "hauler" && !v.known.is_empty() {
            // Foreman copies what worked against it, then puts its own name on the drawing.
            if self.spec.foreman && self.rng.chance(0.6) {
                let mut best: Vec<&Known> = v
                    .known
                    .iter()
                    .filter(|k| k.design.hull().is_some_and(|h| class_word(h.class) == class && b.kind.builds(h.class)) && k.design.check().buildable())
                    .collect();
                best.sort_by(|a, b| b.score().total_cmp(&a.score()));
                if !best.is_empty() {
                    let best: Vec<Design> = best.iter().take(4).map(|k| k.design.clone()).collect();
                    let c = draw::foreman(&best, &v.unlocked, seed);
                    let key = design_key(&c.design);
                    if !self.notes.iter().any(|n| n.0 == key) {
                        self.notes.push((key, c.why));
                        if self.notes.len() > 24 {
                            self.notes.remove(0);
                        }
                    }
                    return Some(c.design);
                }
            }
            if (self.spec.counters || self.level >= Difficulty::Master) && class != "bomber" && self.rng.chance(0.75) {
                let mut seen: Vec<&Known> = v.known.iter().collect();
                seen.sort_by(|a, b| b.last.total_cmp(&a.last));
                let seen: Vec<Design> = seen.iter().take(6).map(|k| k.design.clone()).collect();
                return Some(draw::counter(&seen, &hull.id, &v.unlocked, seed).design);
            }
        }
        Some(draw::draft(v.names[v.side as usize].1, &hull.id, Some(style), &v.unlocked, seed))
    }
    /// Ships in the berth join squads; half-strength squads in the same dock join up.
    fn muster(&mut self, v: &View, out: &mut Vec<Command>) {
        let free = |q: &&OwnSquad| !q.locked;
        let mut count = v.squads.iter().filter(free).count();
        for b in &v.bases {
            let busy: Vec<Id> = b.queue.iter().filter_map(|q| q.refit).collect();
            let docked: Vec<&OwnSquad> = v.squads.iter().filter(|q| q.docked == Some(b.id) && !q.locked && !q.ships.iter().any(|s| busy.contains(&s.id))).collect();
            let is_war = |q: &OwnSquad| q.ships.iter().any(|s| s.class != "hauler");
            let (haul, war): (Vec<&OwnShip>, Vec<&OwnShip>) = b.berth.iter().filter(|s| !busy.contains(&s.id)).partition(|s| s.class == "hauler");
            if !war.is_empty() {
                let mut ids: Vec<Id> = war.iter().map(|s| s.id).collect();
                let into = docked.iter().filter(|q| is_war(q) && q.ships.len() < SQUAD_SIZE).max_by_key(|q| q.ships.len());
                if let Some(q) = into {
                    ids.truncate(SQUAD_SIZE - q.ships.len());
                    out.push(Command::FormSquad { base: b.id, ships: ids, name: String::new(), into: Some(q.id) });
                } else if count < MAX_SQUADS - 1 || (count < MAX_SQUADS && v.squads.iter().any(|q| !is_war(q))) {
                    ids.truncate(SQUAD_SIZE);
                    out.push(Command::FormSquad { base: b.id, ships: ids, name: String::new(), into: None });
                    count += 1;
                }
            } else {
                // Two small squads are weaker than one whole one.
                let w: Vec<&&OwnSquad> = docked.iter().filter(|q| is_war(q)).collect();
                if w.len() >= 2 {
                    let (a, c) = (w[0], w[1]);
                    if a.ships.len() + c.ships.len() <= SQUAD_SIZE {
                        out.push(Command::FormSquad { base: b.id, ships: c.ships.iter().map(|s| s.id).collect(), name: String::new(), into: Some(a.id) });
                        count -= 1;
                    }
                }
            }
            if !haul.is_empty() {
                let mut ids: Vec<Id> = haul.iter().map(|s| s.id).collect();
                ids.truncate(2);
                let into = docked.iter().find(|q| !is_war(q) && q.ships.len() + ids.len() <= 3);
                let hauls = v.squads.iter().filter(|q| !q.locked && !is_war(q)).count();
                if count < MAX_SQUADS && hauls < 2 {
                    out.push(Command::FormSquad { base: b.id, ships: ids, name: String::new(), into: None });
                    count += 1;
                } else if let Some(q) = into {
                    out.push(Command::FormSquad { base: b.id, ships: ids, name: String::new(), into: Some(q.id) });
                }
            }
        }
    }

    // ---- haulers --------------------------------------------------------------------------
    fn haulers(&mut self, v: &View, out: &mut Vec<Command>) {
        let mut taken: Vec<Id> = v.squads.iter().filter_map(|q| match q.task { Task::Salvage { wreck: x } | Task::Capture { base: x } => Some(x), _ => None }).collect();
        for q in v.squads.iter().filter(|q| !q.locked && q.cargo_room > 0.0 && !q.ships.iter().any(|s| s.class != "hauler")) {
            let home = nearest(v, q.pos);
            let foe = v.enemies.iter().filter(|e| e.age < 20.0 && danger(e) > 100.0).map(|e| flat(e.pos, q.pos)).fold(9999.0, f32::min);
            let cover = |p: V3| v.squads.iter().filter(|g| g.cargo_room <= 0.0 && flat(g.pos, p) < 45.0).map(|g| g.worth).sum::<f32>();
            let safe = |p: V3| v.enemies.iter().filter(|e| e.age < 60.0 && danger(e) > 100.0 && flat(e.pos, p) < 75.0).map(danger).sum::<f32>() <= cover(p) * 0.8;
            let guarded = v.squads.iter().any(|g| matches!(g.task, Task::Escort { squad } if squad == q.id) && flat(g.pos, q.pos) < 30.0);
            if foe < 70.0 && !guarded && !safe(q.pos) && self.depth() >= 1 && q.docked.is_none() && self.last_fight + 600.0 > v.t {
                if let Some(h) = home {
                    if !matches!(q.task, Task::Dock { .. }) && !matches!(q.task, Task::Capture { base } if v.sites.iter().any(|s| s.id == base && s.capture > 0.4)) {
                        out.push(Command::Task { squad: q.id, task: Task::Dock { base: h.id } });
                    }
                    continue;
                }
            }
            // A base that can simply be taken is worth more than any load.
            let held = |s: &Site| s.guards > 0 && cover(s.pos) <= keepers(v, s);
            let mut open: Vec<&Site> = vec![];
            if self.spec.stance == Stance::Full {
                open = v.sites.iter().filter(|s| s.owner != v.side && s.kind != BaseKind::Lifeboat && s.walls <= 0.05 && !held(s) && safe(s.pos) && !taken.contains(&s.id)).collect();
                open.sort_by(|a, b| flat(a.pos, q.pos).total_cmp(&flat(b.pos, q.pos)));
            }
            let working = match &q.task {
                // Only what was wrested from somebody: neutral ground does not run away.
                Task::Salvage { .. } if self.spec.no_salvage => false,
                Task::Salvage { .. } | Task::Haul { .. } => !open.iter().any(|s| s.owner != 2 && flat(s.pos, q.pos) < q.range),
                // A lone ship fresh from the slip is no reason to turn back, if the warships are still there to see to it.
                // Nor are walls that have begun to mend again, while there are guns there to knock them down: whoever turns back for that never arrives anywhere.
                Task::Capture { base } => v.sites.iter().any(|s| s.id == *base && s.owner != v.side && (s.walls <= 0.05 || s.walls <= 0.3 && cover(s.pos) > 0.0) && !held(s)),
                Task::Dock { .. } => q.docked.is_none(),
                _ => false,
            };
            if working {
                continue;
            }
            if q.docked.is_some() && (q.fuel < 0.6 && home.is_some_and(|h| h.stock.fuel > 30.0) || q.ships.iter().any(|s| s.wear > 0.4)) {
                continue;
            }
            // A base that the mission wants and that stands open: twenty seconds, and nobody can mend there again.
            let wanted = |s: &Site| v.objectives.iter().any(|o| o.state == GoalState::Open && o.goal == (Goal::Capture { base: s.id }));
            let main = |s: &Site| v.objectives.iter().any(|o| o.main && o.goal == (Goal::Capture { base: s.id }));
            if let Some(s) = open.iter().filter(|s| wanted(s) && flat(s.pos, q.pos) < q.range).max_by_key(|s| main(s)) {
                taken.push(s.id);
                out.push(Command::Task { squad: q.id, task: Task::Capture { base: s.id } });
                continue;
            }
            // Something the mission asked for comes first.
            let supply = v.objectives.iter().filter(|o| o.state == GoalState::Open).find_map(|o| match &o.goal {
                Goal::Supply { base, item, amount } if v.bases.iter().any(|b| b.id == *base && b.stock.item(item) < *amount) => Some((*base, item.clone(), *amount)),
                _ => None,
            });
            if let Some((to, item, amount)) = supply {
                // Where it stands, or where it is going, if there is a load to be had there: the fullest base changes from one minute to the next.
                let has = |b: &OwnBase| b.id != to && b.stock.item(&item) > 60.0;
                let here = |b: &OwnBase| q.docked == Some(b.id) || q.docked.is_none() && q.task == (Task::Dock { base: b.id });
                let from = v.bases.iter().find(|b| has(b) && here(b) && b.stock.item(&item) > 400.0).or_else(|| v.bases.iter().filter(|b| has(b)).max_by(|a, b| a.stock.item(&item).total_cmp(&b.stock.item(&item))));
                if let Some(f) = from {
                    if q.docked == Some(f.id) {
                        let n = amount;
                        let mut s = Stock::default();
                        match item.as_str() {
                            "scrap" => s.scrap = n,
                            "fuel" => s.fuel = n,
                            "ammo" => s.ammo = n,
                            _ => {}
                        }
                        out.push(Command::Load { squad: q.id, stock: s });
                        out.push(Command::Task { squad: q.id, task: Task::Dock { base: to } });
                    } else {
                        out.push(Command::Task { squad: q.id, task: Task::Dock { base: f.id } });
                    }
                    continue;
                }
            }
            if let Some(s) = open.first() {
                taken.push(s.id);
                out.push(Command::Task { squad: q.id, task: Task::Capture { base: s.id } });
                continue;
            }
            // Scrap in a depot builds nothing. Take it where the slips are before fetching more.
            let idle = v.bases.iter().find(|b| b.kind == BaseKind::Depot && b.stock.scrap > 1200.0);
            let poor = v.bases.iter().filter(|b| b.kind != BaseKind::Depot && b.stock.scrap < 2500.0).min_by(|a, b| flat(a.pos, q.pos).total_cmp(&flat(b.pos, q.pos)));
            if let (Some(f), Some(to)) = (idle, poor) {
                if safe(f.pos) && safe(to.pos) {
                    out.push(Command::Task { squad: q.id, task: Task::Haul { from: f.id, to: to.id, repeat: false } });
                    continue;
                }
            }
            // A fleet beside an empty tank wins nothing: fuel for it comes before more scrap.
            let thirsty = v.bases.iter().filter(|b| b.stock.fuel < 150.0 && v.squads.iter().any(|g| g.cargo_room <= 0.0 && (g.docked == Some(b.id) || g.task == Task::Dock { base: b.id }))).min_by(|a, b| flat(a.pos, q.pos).total_cmp(&flat(b.pos, q.pos)));
            if let Some(to) = thirsty.filter(|b| safe(b.pos)) {
                let from = v.bases.iter().filter(|b| b.stock.fuel > 600.0 && safe(b.pos)).min_by(|a, b| (flat(a.pos, q.pos) + flat(a.pos, to.pos)).total_cmp(&(flat(b.pos, q.pos) + flat(b.pos, to.pos))));
                if let Some(f) = from {
                    out.push(Command::Task { squad: q.id, task: Task::Haul { from: f.id, to: to.id, repeat: false } });
                    continue;
                }
            }
            let reach = if self.spec.stance == Stance::Guard { 95.0 } else { 100.0 + v.size[0] * 0.5 };
            let mut w: Vec<&SeenWreck> = v.wrecks.iter().filter(|w| !self.spec.no_salvage && w.worth > 20.0 && safe(w.pos) && !taken.contains(&w.id) && home.is_some_and(|h| flat(h.pos, w.pos) < reach)).collect();
            // A wreck that the mission named, or marked on the map.
            let asked = |w: &SeenWreck| v.objectives.iter().any(|o| o.state == GoalState::Open && (matches!(o.goal, Goal::Fetch { wreck } if wreck == w.id) || matches!(o.goal, Goal::Salvage { .. }) && o.at == Some(w.pos))) as u32 as f32 * 900.0;
            w.sort_by(|a, b| (flat(a.pos, q.pos) - a.worth * 0.15 - asked(a)).total_cmp(&(flat(b.pos, q.pos) - b.worth * 0.15 - asked(b))));
            if let Some(w) = w.first().filter(|_| home.is_some()) {
                taken.push(w.id);
                out.push(Command::Task { squad: q.id, task: Task::Salvage { wreck: w.id } });
                continue;
            }
            if v.bases.len() >= 2 {
                // Even out the worst shortage. Yards want scrap; everyone wants fuel.
                let need = |b: &OwnBase| (b.stock.fuel * 2.0).min(b.stock.ammo * 0.5).min(if b.kind == BaseKind::Depot { 9999.0 } else { b.stock.scrap });
                let to = v.bases.iter().min_by(|a, b| need(a).total_cmp(&need(b))).unwrap();
                let from = v.bases.iter().filter(|b| b.id != to.id).max_by(|a, b| {
                    let g = |b: &OwnBase| b.stock.scrap + b.stock.fuel + b.stock.ammo * 0.3;
                    g(a).total_cmp(&g(b))
                });
                if let Some(f) = from {
                    let gain = (f.stock.fuel - to.stock.fuel).max(0.0) + (f.stock.scrap - to.stock.scrap).max(0.0) + (f.stock.ammo - to.stock.ammo).max(0.0) * 0.3;
                    if gain > 500.0 && safe(f.pos) && safe(to.pos) {
                        out.push(Command::Task { squad: q.id, task: Task::Haul { from: f.id, to: to.id, repeat: false } });
                        continue;
                    }
                }
            }
            if q.docked.is_none() {
                if let Some(h) = home {
                    out.push(Command::Task { squad: q.id, task: Task::Dock { base: h.id } });
                }
            }
        }
    }

    // ---- warships -------------------------------------------------------------------------
    fn warships(&mut self, v: &View, out: &mut Vec<Command>) {
        // The longer nothing happens, the bolder it gets, so no war stands still.
        let quiet = v.t - self.last_fight;
        let nerve = (1.25 - quiet / 420.0).max(0.35);
        let busy: Vec<Id> = v.bases.iter().filter_map(|b| b.queue.first().and_then(|q| q.refit)).collect();
        let mut free: Vec<&OwnSquad> = vec![];
        for q in v.squads.iter().filter(|q| !q.locked && q.ships.iter().any(|s| s.armed && s.class != "hauler")) {
            if q.ships.iter().any(|s| busy.contains(&s.id)) {
                continue;
            }
            let wear = q.ships.iter().map(|s| s.wear).sum::<f32>() / q.ships.len() as f32;
            let home = nearest(v, q.pos);
            if let Some(b) = q.docked {
                let stock = v.bases.iter().find(|x| x.id == b).map(|b| &b.stock);
                let waited = self.at_it(q.id, "dock", v.t);
                let dry = stock.map_or(true, |s| s.fuel < 20.0 || s.ammo < 60.0);
                if dry && (q.fuel < 0.6 || q.ammo < 0.4) && waited > 20.0 {
                    // Better a walk to a full tank than a wait beside an empty one.
                    if let Some(h) = haven(v, q).filter(|h| h.id != b) {
                        out.push(Command::Task { squad: q.id, task: Task::Dock { base: h.id } });
                        continue;
                    }
                }
                let fit = q.fuel > 0.85 && q.ammo > 0.75 && wear < 0.12;
                if fit || waited > if dry { 60.0 } else { 150.0 } {
                    free.push(q);
                }
                continue;
            }
            self.at_it(q.id, "out", v.t);
            let far = home.map_or(0.0, |h| flat(h.pos, q.pos));
            // A ship that is leaving for good does not turn back to be mended.
            let leaving = v.objectives.iter().any(|o| o.state == GoalState::Open && o.main && matches!(o.goal, Goal::Reach { squad: Some(s), .. } if s == q.id));
            // Nor does a raid turn round when what it came for is nearer than home, and within reach.
            let nearly = matches!(q.task, Task::Raid { base } if v.sites.iter().any(|s| s.id == base && flat(s.pos, q.pos) < far.min(q.range)));
            let low = !leaving && (!nearly && q.range < far * 1.1 + 20.0 || q.ammo < 0.25 || wear > 0.4);
            if low && home.is_some() {
                if !matches!(q.task, Task::Dock { .. }) {
                    out.push(Command::Task { squad: q.id, task: Task::Dock { base: haven(v, q).or(home).unwrap().id } });
                }
                continue;
            }
            free.push(q);
        }
        free.sort_by(|a, b| b.worth.total_cmp(&a.worth).then(a.id.cmp(&b.id)));
        // Ships are waiting for a leader and every squad is out: the smallest comes home to take them on.
        if v.squads.iter().filter(|q| !q.locked).count() >= MAX_SQUADS - 1 {
            if let Some(b) = v.bases.iter().find(|b| b.berth.iter().filter(|s| s.class != "hauler").count() >= 2) {
                if !v.squads.iter().any(|q| q.docked == Some(b.id) && q.ships.len() < SQUAD_SIZE && q.ships.iter().any(|s| s.class != "hauler")) {
                    if let Some(i) = (0..free.len()).filter(|i| free[*i].ships.len() <= 3).min_by_key(|i| free[*i].ships.len()) {
                        let q = free.remove(i);
                        if q.task != (Task::Dock { base: b.id }) {
                            out.push(Command::Task { squad: q.id, task: Task::Dock { base: b.id } });
                        }
                    }
                }
            }
        }
        let go = |out: &mut Vec<Command>, q: &OwnSquad, task: Task| {
            if q.task != task {
                out.push(Command::Task { squad: q.id, task });
            }
        };
        let open: Vec<&Objective> = v.objectives.iter().filter(|o| o.state == GoalState::Open).collect();
        // Nothing moves until the guns are fed.
        if open.iter().any(|o| o.goal == Goal::FeedGuns) {
            return;
        }
        let firm = self.firm(v, nerve, quiet);
        // 1. Somebody is coming for a base.
        let mut threats: Vec<(&EnemySquad, f32)> = v
            .enemies
            .iter()
            .filter(|e| e.now && danger(e) > 100.0)
            .filter_map(|e| nearest(v, e.pos).map(|b| (e, flat(b.pos, e.pos))))
            .filter(|(_, d)| *d < 110.0)
            .collect();
        threats.sort_by(|a, b| a.1.total_cmp(&b.1));
        for (e, _) in threats {
            let d = danger(e);
            // A lone picket is a nuisance, not a reason to turn the fleet round.
            let walls = v.bases.iter().any(|b| flat(b.pos, e.pos) < 110.0 && b.walls > 0.5 && b.guns.iter().sum::<f32>() > 1.5);
            // The small squad that can do it, from nearby.
            let pick = (0..free.len()).filter(|i| free[*i].worth > d * nerve.min(1.0) * 0.8 && flat(free[*i].pos, e.pos) < 220.0 && !(walls && d < 700.0 && free[*i].worth > 4000.0)).min_by(|a, b| flat(free[*a].pos, e.pos).total_cmp(&flat(free[*b].pos, e.pos)));
            if let Some(i) = pick {
                let q = free.remove(i);
                go(out, q, Task::Attack { squad: e.id });
            }
        }
        // 2. The mission's own jobs (only a side with objectives has any).
        // Of several bases to take, the easiest comes first: each one shortens the road to the next.
        let easy = |o: &&&Objective| match &o.goal {
            Goal::Capture { base } => v.sites.iter().find(|s| s.id == *base).map_or(4000.0, |s| defence(s) + nearest(v, s.pos).map_or(0.0, |b| flat(b.pos, s.pos)) * 4.0),
            _ => f32::MAX,
        };
        let captures: Vec<&&Objective> = open.iter().filter(|o| matches!(o.goal, Goal::Capture { .. })).collect();
        let first = if captures.len() > 1 { captures.into_iter().min_by(|a, b| easy(a).total_cmp(&easy(b))) } else { None };
        for o in first.into_iter().chain(open.iter().filter(|o| o.main)).chain(open.iter().filter(|o| !o.main)) {
            if free.is_empty() {
                return;
            }
            self.pursue(v, o, &mut free, nerve, firm, out);
        }
        // 3. Haulers on a long errand get company.
        if self.depth() >= 1 && free.len() >= 2 {
            let errand = v.squads.iter().find(|h| {
                h.cargo_room > 0.0 && matches!(h.task, Task::Salvage { .. } | Task::Capture { .. }) && nearest(v, h.pos).map_or(true, |b| flat(b.pos, h.pos) > 40.0) && !v.squads.iter().any(|g| matches!(g.task, Task::Escort { squad } if squad == h.id))
            });
            // The smallest squad does. A whole one has better things to do, unless the fleet has several.
            if let Some(h) = errand.filter(|_| free.len() >= 3 || free.last().is_some_and(|q| q.ships.len() <= SQUAD_SIZE / 2)) {
                let q = free.pop().unwrap();
                go(out, q, Task::Escort { squad: h.id });
            }
        }
        let escorts = |q: &OwnSquad| matches!(q.task, Task::Escort { squad } if v.squads.iter().any(|h| h.id == squad && h.docked.is_none()));
        self.judge_raids(v);
        let slip = rally(v);
        let target = if self.spec.stance == Stance::Full { self.prize(v, &free, nerve, firm, quiet) } else { None };
        // Those who would come too late to help the others gather instead of trickling in.
        let sent: Vec<Id> = target.and_then(|id| v.sites.iter().find(|s| s.id == id)).map_or(vec![], |s| {
            let able: Vec<&OwnSquad> = free.iter().copied().filter(|q| siege(q) > 0.0 && !self.blunt.contains_key(&q.id)).collect();
            party(v, &able, s).iter().map(|q| q.id).collect()
        });
        let mut watched: Vec<Id> = vec![];
        for q in free {
            if escorts(q) {
                continue;
            }
            // 4. Prey in sight.
            // Ships in a dock can only be reached by raiding the base.
            let berthed = |e: &EnemySquad| v.sites.iter().any(|s| s.owner != v.side && flat(s.pos, e.pos) < 7.0);
            let prey = v.enemies.iter().filter(|e| e.age < 15.0 && !berthed(e) && (flat(e.pos, q.pos) < 120.0 || nearest(v, e.pos).is_some_and(|b| flat(b.pos, e.pos) < 40.0)) && q.worth > danger(e) * nerve && !(target.is_some() && siege(q) > 800.0 && danger(e) < q.worth * 0.35 && flat(e.pos, q.pos) > 30.0)).min_by(|a, b| flat(a.pos, q.pos).total_cmp(&flat(b.pos, q.pos)));
            if let Some(e) = prey {
                if self.spec.stance == Stance::Full || nearest(v, e.pos).is_some_and(|b| flat(b.pos, e.pos) < 150.0) {
                    go(out, q, Task::Attack { squad: e.id });
                    continue;
                }
            }
            if self.spec.stance == Stance::Guard {
                if q.docked.is_none() && !matches!(q.task, Task::Dock { .. }) {
                    if let Some(b) = nearest(v, q.pos) {
                        go(out, q, Task::Dock { base: b.id });
                    }
                }
                continue;
            }
            // 5. Lay mines on the way in, now and then.
            if self.depth() >= 1 && q.mines >= 4 && v.mines.iter().filter(|m| m.side == v.side).count() < 18 && q.docked.is_some() && v.t - self.last_mines > 200.0 && !v.enemies.iter().any(|e| e.now && flat(e.pos, q.pos) < 130.0 && danger(e) > q.worth) {
                let home = nearest(v, q.pos).unwrap();
                if let Some(foe) = v.enemies.iter().map(|e| e.pos).chain(v.sites.iter().filter(|s| s.owner != v.side && s.owner != 2).map(|s| s.pos)).min_by(|a, b| flat(*a, home.pos).total_cmp(&flat(*b, home.pos))) {
                    let d = flat(foe, home.pos).max(1.0);
                    self.last_mines = v.t;
                    go(out, q, Task::LayMines { at: home.pos + (foe - home.pos) * (45.0f32.min(d * 0.5) / d) });
                    continue;
                }
            }
            if matches!(q.task, Task::LayMines { .. }) {
                continue;
            }
            // 6. Wait in the dust for something bigger.
            if self.depth() >= 2 {
                if q.task == Task::Ambush {
                    if v.t - self.lay.get(&q.id).copied().unwrap_or(v.t) < 90.0 {
                        continue;
                    }
                } else if v.enemies.iter().any(|e| e.age < 60.0 && danger(e) > q.worth * nerve) && q.docked.is_none() && self.lay.get(&q.id).map_or(true, |t| v.t - t > 420.0) {
                    if q.hidden || matches!(q.env, Env::Dust | Env::Rocks | Env::Ice) && q.pos.y.abs() < 20.0 {
                        self.lay.insert(q.id, v.t);
                        go(out, q, Task::Ambush);
                        continue;
                    }
                }
            }
            // 7. The base everyone has agreed on.
            if let Some(s) = target.and_then(|id| v.sites.iter().find(|s| s.id == id)) {
                if sent.contains(&q.id) {
                    self.raids.entry(q.id).or_insert((s.id, s.walls, v.tally.fought));
                    go(out, q, Task::Raid { base: s.id });
                    continue;
                }
            }
            // 8. Go with the haulers to a base that has fallen open, or go and look at a signal.
            // Not to stand about under ships that are too many for it.
            if let Some(s) = v.sites.iter().find(|s| s.owner != v.side && s.kind != BaseKind::Lifeboat && s.walls <= 0.05 && q.worth > keepers(v, s) && !watched.contains(&s.id)) {
                watched.push(s.id);
                if flat(s.pos, q.pos) > 14.0 {
                    go(out, q, Task::Go { path: vec![beside(v, s.pos, 10.0)] });
                }
                continue;
            }
            let t = v.t;
            let looked = &self.looked;
            let sig = v.signals.iter().filter(|s| s.base && looked.get(&s.id).map_or(true, |l| t - l > 240.0)).min_by(|a, b| flat(a.pos, q.pos).total_cmp(&flat(b.pos, q.pos)));
            if let Some(s) = sig {
                if flat(s.pos, q.pos) < 30.0 {
                    self.looked.insert(s.id, t);
                }
                if q.docked.is_none() || q.fuel > 0.8 {
                    go(out, q, Task::Go { path: vec![s.pos] });
                }
                continue;
            }
            // 9. Nothing to do: small squads meet at one slip and become a whole one there; the rest go home and make ready.
            if let Some(b) = slip.filter(|b| self.spec.stance == Stance::Full && q.docked != Some(b.id) && q.ships.len() < SQUAD_SIZE && flat(b.pos, q.pos) < q.range) {
                go(out, q, Task::Dock { base: b.id });
                continue;
            }
            if q.docked.is_none() && !matches!(q.task, Task::Dock { .. } | Task::Go { .. }) {
                if let Some(b) = haven(v, q).or(nearest(v, q.pos)) {
                    go(out, q, Task::Dock { base: b.id });
                }
            }
        }
    }
    /// Notes which squads broke nothing on their last raid.
    fn judge_raids(&mut self, v: &View) {
        let t = v.t;
        self.blunt.retain(|_, since| t - *since < 300.0);
        let mut done = vec![];
        for (id, (base, walls, fought)) in &mut self.raids {
            let q = v.squads.iter().find(|q| q.id == *id);
            let site = v.sites.iter().find(|s| s.id == *base);
            match (q, site) {
                (Some(q), Some(s)) if matches!(q.task, Task::Raid { base: b } if b == *base) || q.safe > 0.0 => {
                    // A picket met on the way says nothing about the walls.
                    if flat(q.pos, s.pos) > CONTACT + 4.0 {
                        *fought = v.tally.fought;
                    } else if q.safe > 0.0 && v.tally.fought > *fought {
                        if s.walls > *walls - 0.03 && s.guards == 0 {
                            self.blunt.insert(*id, t);
                        }
                        done.push(*id);
                    }
                }
                _ => done.push(*id),
            }
        }
        done.iter().for_each(|id| {
            self.raids.remove(id);
        });
    }
    /// The base to go for: the best prize for the least fight, looking at everyone free to go.
    /// A deeper thinker also weighs the trip, and does not start what it cannot finish.
    fn prize(&self, v: &View, free: &[&OwnSquad], nerve: f32, firm: f32, quiet: f32) -> Option<Id> {
        let able: Vec<&OwnSquad> = free.iter().copied().filter(|q| siege(q) > 0.0 && !self.blunt.contains_key(&q.id)).collect();
        let lead = able.first()?;
        let fits = |s: &&Site| {
            let trip = flat(s.pos, lead.pos);
            let sent = party(v, &able, s);
            let force: f32 = sent.iter().map(|q| siege(q)).sum();
            let worth: Vec<f32> = sent.iter().map(|q| q.worth).collect();
            let back = nearest(v, s.pos).map_or(0.0, |b| flat(b.pos, s.pos));
            s.owner != v.side && s.kind != BaseKind::Lifeboat && (s.walls > 0.05 || s.guards > 0) && force > defence(s) * nerve && enough(&worth, keepers(v, s), firm) && (trip + back < lead.range || on_course(lead, s) || quiet > 150.0 && trip < lead.range || quiet > 400.0)
        };
        let cost = |s: &Site| defence(s) * 0.05 + flat(s.pos, lead.pos) * (0.5 + 0.5 * self.level as usize as f32) - s.kind.tier() as f32 * 60.0 - if s.owner == 2 { 40.0 } else { 0.0 };
        v.sites.iter().filter(fits).min_by(|a, b| cost(a).total_cmp(&cost(b)).then(a.id.cmp(&b.id))).map(|s| s.id)
    }
    /// Puts squads on one of the mission's jobs.
    fn pursue(&mut self, v: &View, o: &Objective, free: &mut Vec<&OwnSquad>, nerve: f32, firm: f32, out: &mut Vec<Command>) {
        let mut send = |q: &OwnSquad, task: Task| {
            if q.task != task {
                out.push(Command::Task { squad: q.id, task });
            }
        };
        let close = |free: &Vec<&OwnSquad>, p: V3| (0..free.len()).min_by(|a, b| flat(free[*a].pos, p).total_cmp(&flat(free[*b].pos, p))).unwrap();
        match &o.goal {
            Goal::Reach { at, squad, .. } => {
                let i = squad.and_then(|s| free.iter().position(|q| q.id == s)).unwrap_or_else(|| close(free, *at));
                if squad.is_some() && !free.iter().any(|q| Some(q.id) == *squad) {
                    return;
                }
                send(free.remove(i), Task::Go { path: vec![*at] });
            }
            Goal::Capture { base } => {
                let Some(s) = v.sites.iter().find(|s| s.id == *base) else {
                    // Not seen yet: go and look.
                    if let Some(p) = o.at {
                        let i = close(free, p);
                        send(free.remove(i), Task::Go { path: vec![p] });
                    }
                    return;
                };
                if s.owner == v.side {
                    return;
                }
                if s.walls > 0.05 || s.guards > 0 {
                    // Count only what will arrive together. Going in one squad at a time feeds the guns.
                    let sent = party(v, free, s);
                    let worth: Vec<f32> = sent.iter().map(|q| q.worth).collect();
                    if sent.iter().map(|q| siege(q)).sum::<f32>() > defence(s) * nerve.clamp(0.7, 1.0) && enough(&worth, keepers(v, s), firm.min(1.0)) {
                        free.retain(|q| !sent.iter().any(|x| x.id == q.id));
                        for q in sent {
                            send(q, Task::Raid { base: s.id });
                        }
                    }
                } else {
                    let i = close(free, s.pos);
                    let q = free.remove(i);
                    if flat(q.pos, s.pos) > 16.0 {
                        send(q, Task::Go { path: vec![beside(v, s.pos, 10.0)] });
                    }
                }
            }
            Goal::Destroy { squad } => {
                if let Some(e) = v.enemies.iter().find(|e| e.id == *squad) {
                    if let Some(s) = v.sites.iter().find(|s| s.owner != v.side && flat(s.pos, e.pos) < 7.0) {
                        let i = close(free, s.pos);
                        send(free.remove(i), Task::Raid { base: s.id });
                        return;
                    }
                    let i = close(free, e.pos);
                    if free[i].worth > danger(e) * nerve * 0.8 {
                        send(free.remove(i), Task::Attack { squad: e.id });
                    }
                }
            }
            Goal::Escort { squad } => {
                if let Some(h) = v.squads.iter().find(|q| q.id == *squad) {
                    let i = close(free, h.pos);
                    send(free.remove(i), Task::Escort { squad: h.id });
                }
            }
            Goal::Hold { base } => {
                if let Some(b) = v.bases.iter().find(|b| b.id == *base) {
                    let i = close(free, b.pos);
                    let q = free.remove(i);
                    if q.docked != Some(b.id) {
                        send(q, Task::Dock { base: b.id });
                    }
                } else if let Some(s) = v.sites.iter().find(|s| s.id == *base && s.owner != v.side && (s.walls > 0.05 || s.guards > 0)) {
                    send(free.remove(0), Task::Raid { base: s.id });
                }
            }
            Goal::Ambush { at } => {
                let i = close(free, *at);
                let q = free.remove(i);
                if flat(q.pos, *at) < 6.0 {
                    send(q, Task::Ambush);
                } else if q.task != Task::Ambush {
                    send(q, Task::Go { path: vec![*at] });
                }
            }
            Goal::None | Goal::Fetch { .. } | Goal::Salvage { .. } | Goal::Build { .. } | Goal::Supply { .. } | Goal::FeedGuns => {}
        }
    }
    fn drones(&mut self, v: &View, out: &mut Vec<Command>) {
        if v.t - self.last_drone < [120.0, 75.0, 50.0, 35.0][self.depth()] || v.drones.iter().filter(|d| d.side == v.side).count() >= 1 + self.depth() / 2 {
            return;
        }
        // Look at what is stalest: signals first, then places where the enemy was last seen.
        let looked = &self.looked;
        let spots = v.signals.iter().filter(|s| s.base).map(|s| (s.id, s.pos)).chain(v.sites.iter().filter(|s| s.owner != v.side && s.age > 40.0).map(|s| (s.id, s.pos)));
        let Some((id, p)) = spots.min_by(|a, b| {
            let k = |x: &(Id, V3)| looked.get(&x.0).copied().unwrap_or(-500.0) + nearest(v, x.1).map_or(0.0, |b| flat(b.pos, x.1)) * 0.5;
            k(a).total_cmp(&k(b))
        }) else { return };
        let from = v
            .squads
            .iter()
            .filter(|q| q.drones > 0 && !q.locked)
            .map(|q| (q.id, q.pos))
            .chain(v.bases.iter().filter(|b| b.stock.scrap > 200.0).map(|b| (b.id, b.pos)))
            .min_by(|a, b| flat(a.1, p).total_cmp(&flat(b.1, p)));
        if let Some((f, _)) = from {
            self.last_drone = v.t;
            self.looked.insert(id, v.t);
            out.push(Command::LaunchDrone { from: f, to: p });
        }
    }
}
fn nearest(v: &View, p: V3) -> Option<&OwnBase> {
    v.bases.iter().min_by(|a, b| flat(a.pos, p).total_cmp(&flat(b.pos, p)))
}
/// Where small squads meet: the slip or yard nearest to anything the enemy holds.
fn rally(v: &View) -> Option<&OwnBase> {
    let far = |b: &OwnBase| v.sites.iter().filter(|s| s.owner != v.side && s.owner != 2).map(|s| flat(s.pos, b.pos)).fold(9999.0, f32::min);
    let slips = || v.bases.iter().filter(|b| matches!(b.kind, BaseKind::Slip | BaseKind::Yard | BaseKind::Foundry));
    // One with something in its tanks, if there is one.
    let full = slips().any(|b| b.stock.fuel > 150.0);
    slips().filter(|b| !full || b.stock.fuel > 150.0).min_by(|a, b| far(a).total_cmp(&far(b)))
}
/// A place to wait beside `p`, on the side nearer home.
fn beside(v: &View, p: V3, r: f32) -> V3 {
    let to = nearest(v, p).map_or(V3::ZERO, |b| b.pos - p);
    p + if to.len() > 1.0 { to.norm() } else { v3(1.0, 0.0, 0.0) } * r
}
/// The nearest base with something in its tanks, counting how far it is against how empty the others are.
fn haven<'a>(v: &'a View, q: &OwnSquad) -> Option<&'a OwnBase> {
    v.bases.iter().filter(|b| b.stock.fuel > 150.0 && (b.stock.ammo > 300.0 || q.ammo > 0.6)).min_by(|a, b| flat(a.pos, q.pos).total_cmp(&flat(b.pos, q.pos)))
}
/// Scrap this would take with what is on the shelf.
fn price(d: &Design, s: &Stock) -> f32 {
    let mut left = s.parts.clone();
    let mut p = d.hull().map_or(9999.0, |h| h.cost.scrap as f32);
    for id in d.inside.iter().map(|p| &p.part).chain(d.outside.iter().map(|o| &o.part)) {
        match left.get_mut(id) {
            Some(n) if *n > 0 => *n -= 1,
            _ => p += part_scrap(id),
        }
    }
    p
}
