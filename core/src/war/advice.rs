//! "What to do next": the one thing the game would do now if it were the player, worked out from the same `View` as the screen.
//! It never gives anything away. The words are here; the screen adds which key or button to press (see `guide.gd`).
//! `by_the_book.rs` plays every mission by it.
use super::squads::kept;
use super::*;

/// An order to give: which squad, and what to point at.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Send {
    pub squad: Id,
    pub name: String,
    /// What to point at: "Kiln", "the yellow mark".
    pub to: String,
    /// "to raid it"
    pub why: String,
    /// The line to pick from the list of orders, when a plain right-click does something else.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub pick: Option<String>,
    pub task: Task,
    /// Once there: lie in wait.
    #[serde(default)]
    pub then_wait: bool,
}
#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
pub struct Step {
    /// What to say first. `{map_hold}` stands for a key.
    pub text: String,
    pub send: Option<Send>,
    /// The place it is about.
    pub at: Option<V3>,
    /// The base to open, and what to have built there: a class, or "warship".
    pub base: Option<Id>,
    pub build: Option<String>,
    /// Ships wait in its berth. They should join the squad `into`, or form one of their own.
    pub launch: bool,
    pub into: Option<Id>,
    /// The squad to take apart: its ships go into the berth.
    pub part: Option<Id>,
    /// To the drawing board: a gun cannot be fed.
    pub fix: bool,
}
fn say(text: impl Into<String>, at: Option<V3>) -> Step {
    Step { text: text.into(), at, ..Default::default() }
}
fn open(text: impl Into<String>, b: &OwnBase, build: Option<&str>) -> Step {
    Step { text: text.into(), at: Some(b.pos), base: Some(b.id), build: build.map(String::from), ..Default::default() }
}
fn send(text: impl Into<String>, q: &OwnSquad, to: &str, why: &str, at: V3, task: Task) -> Step {
    let send = Send { squad: q.id, name: q.name.clone(), to: to.into(), why: why.into(), pick: None, task, then_wait: false };
    Step { text: text.into(), at: Some(at), send: Some(send), ..Default::default() }
}
const MARK: &str = "the yellow mark";
const FASTER: &str = "Hold {map_hold} to speed up time.";
fn wait(q: &OwnSquad, doing: &str) -> Step {
    say(format!("{} is on its way{}{doing}. {FASTER}", q.name, if doing.is_empty() { "" } else { " " }), Some(q.pos))
}
fn fights(q: &OwnSquad) -> bool {
    q.ships.iter().any(|s| s.armed && s.class != "hauler")
}
fn flat(p: V3) -> V3 {
    v3(p.x, 0.0, p.z)
}
fn nearest<'a, T>(list: impl IntoIterator<Item = &'a T>, pos: fn(&T) -> V3, to: V3) -> Option<&'a T> {
    let mut best: Option<(&T, f32)> = None;
    for x in list {
        let d = pos(x).dist(to);
        if best.map_or(true, |b| d < b.1) {
            best = Some((x, d));
        }
    }
    best.map(|b| b.0)
}
fn near<'a>(guns: &[&'a OwnSquad], to: V3) -> Option<&'a OwnSquad> {
    nearest(guns.iter().copied(), |q| q.pos, to)
}

/// Mended and loaded well enough to be sent out.
fn whole(q: &OwnSquad) -> f32 {
    q.ships.iter().map(|s| s.condition.hull).sum::<f32>() / q.ships.len().max(1) as f32
}
/// Ships that count as a fleet: more than this and the advice stops asking for new ones.
const FLEET: usize = 14;

struct Guide<'a> {
    v: &'a View,
    guns: Vec<&'a OwnSquad>,
    mules: Vec<&'a OwnSquad>,
    /// Squads that an earlier job has use for.
    taken: std::cell::RefCell<Vec<Id>>,
}
/// `None` when there is nothing to say.
///
/// Two rules keep it steady. A squad that is seeing to one thing is not told to do another, unless a base is in danger or its
/// tanks are empty. And a job that only takes time does not hide the next one.
pub fn next(v: &View) -> Option<Step> {
    if v.status != Status::Running {
        return None;
    }
    let free: Vec<&OwnSquad> = v.squads.iter().filter(|q| !q.locked).collect();
    let g = Guide { v, guns: free.iter().copied().filter(|q| fights(q)).collect(), mules: free.iter().copied().filter(|q| q.cargo_room > 0.0).collect(), taken: Default::default() };
    g.next(&free)
}
impl<'a> Guide<'a> {
    fn base(&self, id: Id) -> Option<&'a OwnBase> {
        self.v.bases.iter().find(|b| b.id == id)
    }
    fn on(&self, task: &Task) -> Vec<&'a OwnSquad> {
        self.guns.iter().chain(&self.mules).copied().filter(|q| q.task == *task).collect()
    }
    fn open_jobs(&self) -> impl Iterator<Item = &'a Objective> + '_ {
        self.v.objectives.iter().filter(|o| o.state == GoalState::Open)
    }
    /// At a loose end, or guarding a hauler, which can wait.
    fn loose(&self, q: &OwnSquad) -> bool {
        match q.task {
            Task::Idle => true,
            Task::Dock { base } => q.docked == Some(base),
            Task::Escort { squad } => self.mules.iter().any(|m| m.id == squad),
            _ => false,
        }
    }
    /// Fuelled, loaded and mended, as far as the dock it lies in can see to that.
    fn ready(&self, q: &OwnSquad) -> bool {
        let dock = q.docked.and_then(|b| self.base(b));
        let fuel = if dock.is_some_and(|b| b.stock.fuel > 9.0) { 0.85 } else { 0.4 };
        let ammo = if dock.is_some_and(|b| b.stock.ammo > 60.0) { 0.85 } else { 0.4 };
        q.fuel > fuel && q.ammo > ammo && (dock.is_none() && whole(q) > 0.6 || whole(q) > 0.85)
    }
    /// Warships that can be sent now.
    fn idle(&self) -> Vec<&'a OwnSquad> {
        // Whoever stands in a dock with the enemy at the gate stays there.
        let needed = |q: &OwnSquad| q.docked.and_then(|b| self.base(b)).is_some_and(|b| b.besieged || b.threat.is_some());
        self.guns.iter().copied().filter(|q| self.loose(q) && !needed(q) && self.ready(q) && !self.taken.borrow().contains(&q.id)).collect()
    }
    /// Lost, it would lose the war or a job with it.
    fn dear(&self, b: &OwnBase) -> bool {
        self.open_jobs().any(|o| o.main && matches!(o.goal, Goal::Supply { base, .. } if base == b.id)) || b.kind != BaseKind::Depot && self.v.bases.iter().filter(|x| x.kind != BaseKind::Depot).count() == 1
    }
    fn soon(&self) -> bool {
        self.v.clock.as_ref().is_some_and(|c| c.1 < 240.0) && self.stand().is_some()
    }
    /// The base that the main jobs are about.
    fn stand(&self) -> Option<&'a OwnBase> {
        let known = self.v.objectives.iter().filter(|o| o.main && matches!(o.state, GoalState::Open | GoalState::Done));
        known.filter_map(|o| match o.goal { Goal::Hold { base } | Goal::Supply { base, .. } => self.base(base), _ => None }).last()
    }
    /// The fleet a job is about, when it is near the base that the main jobs are about and no squad can meet it alone.
    fn too_strong(&self) -> Option<&'a EnemySquad> {
        let (b, best) = (self.stand()?, self.guns.iter().map(|q| q.worth).fold(0.0, f32::max));
        let jobs: Vec<Id> = self.open_jobs().filter_map(|o| match o.goal { Goal::Destroy { squad } => Some(squad), _ => None }).collect();
        self.v.enemies.iter().find(|e| jobs.contains(&e.id) && best < ai::danger(e) * 2.0 && e.pos.dist(b.pos) < 300.0)
    }
    /// Everybody to one dock: the best six of all who are in it come out to fight, beside its guns.
    fn gather(&self, b: &OwnBase, why: &str) -> Option<Step> {
        let away: Vec<&OwnSquad> = self.guns.iter().copied().filter(|q| self.loose(q) && q.docked != Some(b.id)).collect();
        let q = near(&away, b.pos)?;
        Some(send(why, q, &b.name, "to fight beside its guns", b.pos, Task::Dock { base: b.id }))
    }
    /// The nearest base with something in its tanks, and rather not one that a job wants filled.
    fn home(&self, at: V3) -> Option<&'a OwnBase> {
        let asked = |b: &OwnBase| self.open_jobs().any(|o| matches!(&o.goal, Goal::Supply { base, item, .. } if *base == b.id && item == "fuel"));
        let full = |b: &&OwnBase| b.stock.fuel > 100.0;
        nearest(self.v.bases.iter().filter(full).filter(|b| !asked(b)), |b| b.pos, at).filter(|b| b.pos.dist(at) < 250.0).or(nearest(self.v.bases.iter().filter(full), |b| b.pos, at)).or(nearest(&self.v.bases, |b| b.pos, at))
    }
    fn take_up(&self, q: &OwnSquad) {
        self.taken.borrow_mut().push(q.id);
    }
    fn mending(&self) -> Option<Step> {
        let q = self.guns.iter().find(|q| matches!(q.task, Task::Dock { .. } | Task::Idle) && !self.ready(q))?;
        Some(say(format!("{} is making ready{}. {FASTER}", q.name, q.docked.and_then(|b| self.base(b)).map_or(String::new(), |b| format!(" at {}", b.name))), Some(q.pos)))
    }
    fn next(&self, free: &[&'a OwnSquad]) -> Option<Step> {
        let v = self.v;
        if self.open_jobs().any(|o| o.goal == Goal::FeedGuns) {
            return Some(Step { fix: true, ..say("Your guns are empty, because the ammo does not touch the lift. Press here, and slide it over.", None) });
        }
        let coming = self.stand().filter(|b| self.too_strong().is_some_and(|e| e.pos.dist(b.pos) < 200.0));
        for b in v.bases.iter().filter(|b| b.besieged || b.threat.is_some()) {
            if self.guns.iter().any(|q| q.docked == Some(b.id) || q.task == (Task::Dock { base: b.id }) && q.ammo > 0.15) {
                continue;
            }
            let safe_there = |q: &OwnSquad| !v.bases.iter().any(|x| x.id != b.id && (x.besieged || x.threat.is_some()) && (q.docked == Some(x.id) || q.task == Task::Dock { base: x.id }));
            let mut can: Vec<&OwnSquad> = self.guns.iter().copied().filter(|q| q.ammo > 0.3 && q.fuel > 0.1 && whole(q) > 0.4 && safe_there(q)).collect();
            // With the big fleet on its way, whoever is where it is going stays there.
            if let Some(s) = coming.filter(|s| s.id != b.id) {
                can.retain(|q| q.docked != Some(s.id) && q.task != Task::Dock { base: s.id });
            }
            // A hauler's guard, a raid or a hunt is called back only for a base with its walls down, or one that a job is about.
            let dear = self.open_jobs().any(|o| o.main && o.goal == Goal::Hold { base: b.id }) || b.besieged && self.dear(b);
            if can.iter().any(|q| self.loose(q) && !matches!(q.task, Task::Escort { .. })) || !(dear || b.besieged) {
                can.retain(|q| self.loose(q) && !matches!(q.task, Task::Escort { .. }));
            } else if !dear {
                can.retain(|q| self.loose(q));
            }
            if let Some(q) = near(&can, b.pos) {
                return Some(send(format!("Enemy ships are close to {}.", b.name), q, &b.name, "to defend it", b.pos, Task::Dock { base: b.id }));
            }
        }
        for q in free.iter().filter(|q| q.docked.is_none() && !matches!(q.task, Task::Dock { .. } | Task::Capture { .. })) {
            // The one ship that has to get through is not turned back at the door.
            if self.open_jobs().any(|o| o.main && matches!(o.goal, Goal::Reach { squad: Some(id), .. } if id == q.id)) {
                continue;
            }
            // Haulers on a standing route fill their own tanks.
            let gun = fights(q);
            let low = if q.fuel < 0.2 && !matches!(q.task, Task::Haul { .. }) {
                "is nearly out of fuel"
            } else if q.ammo < 0.12 && gun {
                "is nearly out of ammo"
            } else if gun && (whole(q) < 0.45 || self.loose(q) && (whole(q) < 0.6 || q.ammo < 0.4)) {
                "has taken a beating"
            } else {
                continue;
            };
            if let Some(h) = self.home(q.pos) {
                return Some(send(format!("{} {low}.", q.name), q, &h.name, "to fill up and mend", h.pos, Task::Dock { base: h.id }));
            }
        }
        let mut meanwhile = None;
        // Where everything is built, somebody stays, if there are enough to go round.
        if let Some(b) = v.bases.iter().find(|b| b.kind != BaseKind::Depot && self.dear(b)).filter(|_| self.guns.len() > 2) {
            let there = self.guns.iter().filter(|q| q.docked == Some(b.id)).min_by(|a, b| a.worth.total_cmp(&b.worth));
            there.iter().for_each(|q| self.take_up(q));
        }
        // Main jobs first, but a foundry wants its suppliers taken before it. What is only nice to have fills the time while those wait.
        let extra = || self.open_jobs().filter(|o| !o.main && !matches!(o.goal, Goal::Supply { .. }));
        let foundry = self.open_jobs().any(|o| o.main && matches!(o.goal, Goal::Capture { base } if v.sites.iter().any(|s| s.id == base && s.kind == BaseKind::Foundry && s.walls > 0.3)));
        if foundry {
            for s in extra().filter_map(|o| self.job(o)) {
                if s.send.is_some() || s.build.is_some() {
                    return Some(s);
                }
                meanwhile.get_or_insert(s);
            }
        }
        let suppliers = foundry && meanwhile.is_some();
        for o in self.open_jobs().filter(|o| o.main && !(suppliers && matches!(o.goal, Goal::Capture { .. }))) {
            match self.job(o) {
                Some(s) if s.send.is_none() && s.build.is_none() => {
                    meanwhile.get_or_insert(s);
                }
                Some(s) => return Some(s),
                None => {}
            }
        }
        // Somebody is coming, and the clock says when.
        if self.soon() {
            if let Some(b) = self.stand() {
                if let Some(s) = self.gather(b, &format!("{} will be here soon.", v.clock.as_ref().map_or("Ember", |c| c.0.as_str()))) {
                    return Some(s);
                }
            }
        }
        for s in extra().filter(|_| !foundry).filter_map(|o| self.job(o)) {
            if s.send.is_some() || s.build.is_some() {
                return Some(s);
            }
            meanwhile.get_or_insert(s);
        }
        if v.conquest {
            let from = self.guns.first().map(|q| q.pos).or(v.bases.first().map(|b| b.pos))?;
            if let Some(s) = nearest(v.sites.iter().filter(|s| s.kind != BaseKind::Lifeboat && s.owner != v.side), |s| s.pos, from) {
                match self.take(s) {
                    Some(x) if x.send.is_none() && x.build.is_none() => {
                        meanwhile.get_or_insert(x);
                    }
                    Some(x) => return Some(x),
                    None => {}
                }
            }
            if let (Some(s), Some(q)) = (nearest(v.signals.iter().filter(|s| s.base), |s| s.pos, from), self.idle().first()) {
                return Some(send("Nobody has looked at the signal nearby.", q, "it", "to look", s.pos, Task::Go { path: vec![flat(s.pos)] }));
            }
        }
        // Nothing better to do for a hauler: scrap builds the next ship.
        let poor = || !self.open_jobs().any(|o| matches!(o.goal, Goal::Supply { .. })) && v.bases.iter().any(|b| b.kind != BaseKind::Depot) && !v.bases.iter().any(|b| b.kind != BaseKind::Depot && b.stock.scrap >= 2400.0);
        if v.conquest || meanwhile.is_some() && poor() {
            if let Some(s) = self.salvage(None).filter(|s| s.send.is_some()) {
                return Some(s);
            }
        }
        // New ships are no use in a berth.
        if let Some(x) = v.bases.iter().find_map(|b| self.launch(b)) {
            return Some(x);
        }
        self.guard_the_road().or_else(|| self.grow()).or(meanwhile).or_else(|| self.mending())
    }
    /// Ships in a berth, and the squad they should join. Five squads is the most there can be, so two places are kept for haulers.
    fn launch(&self, b: &OwnBase) -> Option<Step> {
        // Without a hauler no base can be taken and no stock brought, so they go first.
        self.launch_kind(b, true).or_else(|| self.launch_kind(b, false)).or_else(|| self.make_room(b))
    }
    /// A hauler waits, there is no other, and five squads are out: the smallest squad of warships gives up its place.
    fn make_room(&self, b: &OwnBase) -> Option<Step> {
        if !self.mules.is_empty() || !b.berth.iter().any(|s| s.class == "hauler") || b.berth.len() + SQUAD_SIZE > BERTHS {
            return None;
        }
        let why = "Five squads is all we can direct, and a hauler has no place.";
        let q = self.guns.iter().filter(|q| self.loose(q)).min_by_key(|q| (q.docked != Some(b.id), q.ships.len()))?;
        if q.docked != Some(b.id) {
            return Some(send(why, q, &b.name, "to make room", b.pos, Task::Dock { base: b.id }));
        }
        Some(Step { part: Some(q.id), ..open(format!("{why} Press here, then Ships and squads, and break up {}.", q.name), b, None) })
    }
    fn launch_kind(&self, b: &OwnBase, hauler: bool) -> Option<Step> {
        let n = b.berth.iter().filter(|s| (s.class == "hauler") == hauler).count();
        if n == 0 {
            return None;
        }
        let (its, it) = if n == 1 { ("A new ship is waiting", "it") } else { ("New ships are waiting", "them") };
        let kin = if hauler { &self.mules } else { &self.guns };
        let most = if hauler { 2 } else { MAX_SQUADS - 2 };
        let into = kin.iter().filter(|q| q.docked == Some(b.id) && q.ships.len() < if hauler { 3 } else { SQUAD_SIZE }).max_by_key(|q| q.ships.len());
        let text = match into {
            Some(q) => format!("{its} in the berth at {}. Press here, then Ships and squads, and put {it} in {}.", b.name, q.name),
            None if kin.len() < most && self.v.squads.iter().filter(|q| !q.locked).count() < MAX_SQUADS => format!("{its} in the berth at {}. Press here, then Ships and squads, and make a squad of {it}.", b.name),
            None => return None,
        };
        Some(Step { launch: true, into: into.map(|q| q.id), ..open(text, b, None) })
    }
    /// A slip that stands idle with scrap to spare.
    fn grow(&self) -> Option<Step> {
        let v = self.v;
        let ships = || v.squads.iter().filter(|q| !q.locked).flat_map(|q| &q.ships).chain(v.bases.iter().flat_map(|b| &b.berth));
        // Warships drink what a job wants brought in.
        let supply = self.open_jobs().filter(|o| o.main && matches!(o.goal, Goal::Supply { .. })).count();
        let most = if supply > 0 { FLEET / 2 } else { FLEET };
        let coming = v.bases.iter().flat_map(|b| &b.queue).any(|q| q.class == "hauler");
        let class = if self.mules.len() < supply.clamp(1, 2) && !coming { "hauler" } else { "destroyer" };
        if class != "hauler" && ships().filter(|s| s.class != "hauler").count() >= most {
            return None;
        }
        let price = if class == "hauler" { 750.0 } else { 2400.0 };
        let b = v.bases.iter().find(|b| b.kind != BaseKind::Depot && b.kind != BaseKind::Lifeboat && b.queue.is_empty() && !b.besieged && b.berth.is_empty() && b.stock.scrap >= price)?;
        Some(open(format!("{} has scrap for another ship. Press here, then Build a ship, and pick a {class}.", b.name), b, Some(class)))
    }
    fn build(&self, what: &str, why: &str) -> Option<Step> {
        let yards = || self.v.bases.iter().filter(|b| b.kind != BaseKind::Depot);
        if let Some((b, q)) = yards().find_map(|b| b.queue.first().map(|q| (b, q))) {
            return Some(open(format!("{} is ready at {} in {}. {FASTER}", q.name, b.name, clock_text(q.left)), b, None));
        }
        if let Some(s) = yards().find_map(|b| self.launch(b)) {
            return Some(s);
        }
        let b = yards().max_by(|a, b| a.stock.scrap.total_cmp(&b.stock.scrap))?;
        Some(open(format!("{why} Press here, then Build a ship, and pick a {what}."), b, Some(what)))
    }
    fn take(&self, site: &Site) -> Option<Step> {
        if site.walls > 0.05 {
            let on = self.on(&Task::Raid { base: site.id });
            if self.guns.is_empty() {
                return self.build("warship", "You have no warships left.");
            }
            let idle = self.idle();
            // Nobody has been near enough to count who is in the dock: reckon with a few.
            let unseen = !site.now && site.age >= self.v.t - 1.0 && site.owner != 2;
            let need = ai::defence(site) + ai::keepers(self.v, site) + if unseen { 1500.0 * site.kind.tier() as f32 } else { 0.0 };
            let have: f32 = idle.iter().chain(&on).map(|q| q.worth).sum();
            // Together, or not yet: half a fleet at a time is only half a fleet lost at a time.
            if on.is_empty() && have < need {
                if let Some(s) = self.grow() {
                    return Some(Step { text: format!("{} is too strong for the ships you have ready. {}", site.name, s.text), ..s });
                }
                if let Some(s) = self.mending() {
                    return Some(Step { text: format!("{} is too strong for one squad. {}", site.name, s.text), ..s });
                }
                // With no clock running there is time to wait for more, and one new ship at a time only feeds their yard.
                let coming = self.v.bases.iter().any(|b| b.kind != BaseKind::Depot && (!b.queue.is_empty() || have < need * 0.5 && b.stock.scrap < 2400.0));
                if self.v.conquest || coming {
                    return Some(say(format!("{} is too strong for the ships you have. Keep them in dock while more are built. {FASTER}", site.name), Some(site.pos)));
                }
            }
            // One strong group near by goes at once. Otherwise all meet at the base nearest to it, so that they arrive together.
            let first = near(&idle, site.pos).map_or(0.0, |q| q.pos.dist(site.pos));
            let group: f32 = idle.iter().filter(|q| q.pos.dist(site.pos) < first + 60.0).map(|q| q.worth).sum();
            if on.is_empty() && group < need {
                if let Some(b) = nearest(self.v.bases.iter().filter(|b| b.stock.fuel > 60.0), |b| b.pos, site.pos) {
                    let d = b.pos.dist(site.pos) + 40.0;
                    if let Some(q) = idle.iter().find(|q| q.pos.dist(site.pos) > d) {
                        return Some(send(format!("{} is best raided by everybody at once.", site.name), q, &b.name, "to gather there", b.pos, Task::Dock { base: b.id }));
                    }
                    if let Some(q) = self.guns.iter().find(|q| q.task == (Task::Dock { base: b.id }) && q.docked != Some(b.id)) {
                        return Some(wait(q, &format!("to {}", b.name)));
                    }
                }
            }
            let sent: f32 = on.iter().map(|q| q.worth).sum();
            let idle: Vec<&OwnSquad> = if sent > need * 1.5 { vec![] } else { idle };
            if let Some(q) = near(&idle, site.pos) {
                let text = if on.is_empty() { format!("The walls of {} must come down first.", site.name) } else { format!("{} should not go to {} alone.", on[0].name, site.name) };
                return Some(send(text, q, &site.name, "to raid it", site.pos, Task::Raid { base: site.id }));
            }
            if let Some(q) = on.first() {
                return Some(wait(q, &format!("to raid {}", site.name)));
            }
            return self.mending();
        }
        // Somebody has to be there when the hauler comes, or whatever is in the dock comes out.
        let turned_away = self.mules.iter().any(|q| q.task == Task::Idle && q.pos.dist(site.pos) < 10.0);
        let looked = self.guns.iter().any(|q| q.pos.dist(site.pos) < 10.0 && !matches!(q.task, Task::Raid { .. }));
        if site.guards > 0 || turned_away && !looked && !self.idle().is_empty() {
            let on = self.on(&Task::Raid { base: site.id });
            if on.is_empty() {
                if let Some(q) = near(&self.idle(), site.pos) {
                    return Some(send(format!("There are still ships in the dock at {}.", site.name), q, &site.name, "to raid it again", site.pos, Task::Raid { base: site.id }));
                }
            }
            if let Some(q) = on.first() {
                return Some(wait(q, &format!("to raid {}", site.name)));
            }
        }
        if let Some(q) = self.on(&Task::Capture { base: site.id }).first() {
            return Some(wait(q, &format!("to take {}", site.name)));
        }
        if self.mules.is_empty() {
            return self.build("hauler", "Only a hauler can take a base.");
        }
        // One hauler, one base at a time.
        let free: Vec<&OwnSquad> = self.mules.iter().copied().filter(|q| !matches!(q.task, Task::Capture { .. })).collect();
        let Some(q) = near(&free, site.pos) else { return Some(wait(self.mules[0], "to take another base")) };
        Some(send(format!("The walls of {} are down.", site.name), q, &site.name, "to take it", site.pos, Task::Capture { base: site.id }))
    }
    /// Haulers out on the road want guns beside them.
    fn guard_the_road(&self) -> Option<Step> {
        if self.soon() || self.too_strong().is_some() {
            return None;
        }
        let idle: Vec<&OwnSquad> = self.idle().into_iter().filter(|q| !matches!(q.task, Task::Escort { .. })).collect();
        let alone = |h: &&&OwnSquad| matches!(h.task, Task::Haul { .. } | Task::Salvage { .. } | Task::Capture { .. }) && !h.waiting && !self.v.squads.iter().any(|g| g.task == Task::Escort { squad: h.id });
        let h = self.mules.iter().find(alone)?;
        let q = near(&idle, h.pos)?;
        Some(send(format!("{} is out alone.", h.name), q, &h.name, "to guard it", h.pos, Task::Escort { squad: h.id }))
    }
    /// What a base could give to a standing order for `to`, as the rules reckon it.
    fn spare(&self, b: &OwnBase, item: &str) -> f32 {
        let own = self.v.objectives.iter().filter(|o| matches!(o.state, GoalState::Open | GoalState::Done)).filter_map(|o| match &o.goal {
            Goal::Supply { base, item: i, amount } if *base == b.id && i == item => Some(*amount),
            _ => None,
        });
        (b.stock.item(item) - own.fold(kept(item), f32::max)).max(0.0)
    }
    fn supply(&self, to: &OwnBase, item: &str) -> Option<Step> {
        // Enough to fill a fair part of a hold.
        let worth = if item == "ammo" { 600.0 } else { 200.0 };
        let on_route = |q: &OwnSquad| match q.task { Task::Haul { from, to: t, repeat: true } if t == to.id => Some(from), _ => None };
        // A hauler sees to the first job that its depot can help with, so that two haulers do not do the same one.
        let first = |f: &OwnBase| self.open_jobs().filter_map(|o| match &o.goal { Goal::Supply { base, item, .. } if *base == to.id => Some(item.as_str()), _ => None }).find(|i| self.spare(f, i) > if *i == "ammo" { 600.0 } else { 200.0 });
        let helps = |q: &OwnSquad| on_route(q).and_then(|f| self.base(f)).is_some_and(|f| first(f) == Some(item));
        if let Some(q) = self.mules.iter().find(|q| on_route(q).is_some() && helps(q)) {
            return Some(wait(q, &format!("with stock for {}", to.name)));
        }
        if self.mules.is_empty() {
            return self.build("hauler", "Only a hauler can carry stock.");
        }
        // Whoever brings something else that a job wants is busy.
        let wants = |b: Id| self.v.objectives.iter().filter(move |o| o.state == GoalState::Open).filter_map(move |o| match &o.goal { Goal::Supply { base, item, .. } if *base == b => Some(item.as_str()), _ => None });
        let useful = |q: &OwnSquad| match q.task {
            Task::Haul { from, to, repeat: true } => !q.waiting && (!q.cargo.is_empty() || self.base(from).is_some_and(|f| wants(to).any(|i| self.spare(f, i) > 25.0))),
            Task::Haul { .. } | Task::Salvage { .. } | Task::Capture { .. } => true,
            _ => false,
        };
        let idle: Vec<&OwnSquad> = self.mules.iter().copied().filter(|q| !useful(q)).collect();
        let from = self.v.bases.iter().filter(|b| b.id != to.id && self.spare(b, item) > worth).max_by(|a, b| self.spare(a, item).total_cmp(&self.spare(b, item)));
        let (Some(f), Some(q)) = (from, from.and_then(|f| near(&idle, f.pos))) else {
            let on = self.mules.iter().find(|q| on_route(q).is_some());
            return Some(match on {
                Some(q) if q.waiting => say(format!("{} is waiting for a load, and no base has much {item} to spare. The pumps are making more. {FASTER}", q.name), Some(q.pos)),
                Some(q) => wait(q, &format!("with stock for {}", to.name)),
                None => say(format!("{} needs {item}, and no base has much to spare. The pumps are making more. {FASTER}", to.name), Some(to.pos)),
            });
        };
        let mut s = send(format!("{} needs {item}, and {} has the most to spare.", to.name, f.name), q, &to.name, "", to.pos, Task::Haul { from: f.id, to: to.id, repeat: true });
        s.send.as_mut().unwrap().pick = Some(format!("Keep bringing stock from {}", f.name));
        Some(s)
    }
    fn job(&self, o: &Objective) -> Option<Step> {
        let v = self.v;
        match &o.goal {
            Goal::Capture { base } => {
                if self.base(*base).is_some() {
                    return None;
                }
                if let Some(s) = v.sites.iter().find(|s| s.id == *base) {
                    return self.take(s);
                }
                let at = o.at?;
                self.look(at, "", MARK, "to find the base")
            }
            Goal::Destroy { squad } => {
                if self.guns.is_empty() {
                    return self.build("warship", "You have no warships left.");
                }
                let on = self.on(&Task::Attack { squad: *squad });
                if let Some(e) = v.enemies.iter().find(|e| e.id == *squad) {
                    if let Some(b) = self.stand().filter(|_| self.too_strong().is_some_and(|x| x.id == e.id)) {
                        return self.gather(b, &format!("{} is too strong to meet alone.", e.name)).or_else(|| Some(say(format!("Keep your warships at {}, and fight beside its guns.", b.name), Some(b.pos))));
                    }
                    let sent: f32 = on.iter().map(|q| q.worth).sum();
                    if on.is_empty() || sent < ai::danger(e) * 1.5 {
                        if let Some(q) = near(&self.idle(), e.pos) {
                            let text = on.first().map_or(String::new(), |x| format!("{} could do with company.", x.name));
                            return Some(send(text, q, &e.name, "to attack", e.pos, Task::Attack { squad: *squad }));
                        }
                    }
                    return on.first().map(|q| wait(q, "to attack")).or_else(|| self.mending());
                }
                if let Some(at) = o.at {
                    return self.look(at, "", MARK, "to meet them");
                }
                // Out of sight: look for them on the way to the job after this one, then at places nobody has looked at lately.
                let been = |p: V3| self.guns.iter().any(|q| flat(q.pos).dist(flat(p)) < 30.0 && !matches!(q.task, Task::Go { .. }));
                if let Some(at) = self.open_jobs().filter(|x| x.id != o.id && !matches!(x.goal, Goal::Hold { .. } | Goal::Capture { .. })).filter_map(|x| x.at).find(|p| !been(*p)) {
                    if !v.sites.iter().any(|s| s.age < v.t - 5.0 && s.owner == 2) {
                        return self.look(at, "They are out of sight.", "the next yellow mark", "to look for them");
                    }
                }
                let from = self.guns[0].pos;
                if let Some(s) = nearest(v.sites.iter().filter(|s| s.owner == 2 && s.age > 90.0), |s| s.pos, from) {
                    return self.look(s.pos, "They are out of sight.", &s.name, "to look for them");
                }
                if let Some(s) = nearest(v.signals.iter().filter(|s| s.base), |s| s.pos, from) {
                    return self.look(s.pos, "They are out of sight.", "the signal", "to look for them");
                }
                let at = self.open_jobs().filter(|x| x.id != o.id).filter_map(|x| x.at).find(|p| !been(*p))?;
                self.look(at, "They are out of sight.", "the next yellow mark", "to look for them")
            }
            Goal::Reach { at, r, squad } => {
                if let Some(id) = squad {
                    let q = v.squads.iter().find(|q| q.id == *id && !q.locked)?;
                    self.take_up(q);
                    if matches!(q.task, Task::Go { .. } | Task::Escort { .. }) {
                        return Some(wait(q, ""));
                    }
                    return Some(send("", q, MARK, "to go there", *at, Task::Go { path: vec![flat(*at)] }));
                }
                if self.guns.iter().any(|q| flat(q.pos).dist(flat(*at)) < *r) { None } else { self.look(*at, "", MARK, "to go there") }
            }
            Goal::Escort { squad } => {
                let it = v.squads.iter().find(|q| q.id == *squad)?;
                if !it.locked && !self.guns.iter().any(|q| q.id == it.id) {
                    let at = o.at.filter(|_| it.task == Task::Idle)?;
                    return Some(send("", it, MARK, "to go there", at, Task::Go { path: vec![flat(at)] }));
                }
                let on = self.on(&Task::Escort { squad: it.id });
                on.iter().for_each(|q| self.take_up(q));
                let others: Vec<&OwnSquad> = self.idle().into_iter().filter(|q| q.id != it.id).collect();
                if let Some(q) = near(&others, it.pos).filter(|_| on.len() < 2) {
                    self.take_up(q);
                    return Some(send("", q, &it.name, "to guard it", it.pos, Task::Escort { squad: it.id }));
                }
                if on.is_empty() { self.mending() } else { Some(say(format!("{} is well guarded. {FASTER}", it.name), Some(it.pos))) }
            }
            Goal::Salvage { .. } | Goal::Fetch { .. } => self.salvage(Some(o)),
            Goal::Hold { base } => {
                // Lost: a job to hold it is a job to get it back.
                let Some(b) = self.base(*base) else {
                    return match v.sites.iter().find(|s| s.id == *base) {
                        Some(s) => self.take(s),
                        None => self.look(o.at?, "That base has been lost.", MARK, "to see who has it"),
                    };
                };
                let there = self.guns.iter().find(|q| (q.docked == Some(b.id) || q.task == Task::Dock { base: b.id }) && !self.taken.borrow().contains(&q.id));
                if let Some(q) = there {
                    self.take_up(q);
                } else if let Some(q) = near(&self.idle(), b.pos) {
                    return Some(send("", q, &b.name, "to guard it", b.pos, Task::Dock { base: b.id }));
                }
                Some(say(format!("Keep your warships at {}. In dock they mend and rearm between fights.", b.name), Some(b.pos)))
            }
            Goal::Build { class } => self.build(class, &format!("You need a new {class}.")),
            Goal::Supply { base, item, .. } => self.supply(self.base(*base)?, item),
            Goal::Ambush { at } => {
                if let Some(q) = self.guns.iter().find(|q| q.task == Task::Ambush) {
                    return Some(say(format!("{} is lying in wait. {FASTER}", q.name), Some(q.pos)));
                }
                let mut s = self.look(*at, "", MARK, "")?;
                if let Some(x) = s.send.as_mut() {
                    x.pick = Some("Go there and lie in wait".into());
                    x.then_wait = true;
                }
                Some(s)
            }
            Goal::None | Goal::FeedGuns => None,
        }
    }
    /// Somebody with guns goes there, once.
    fn look(&self, at: V3, text: &str, to: &str, why: &str) -> Option<Step> {
        let task = Task::Go { path: vec![flat(at)] };
        if let Some(q) = self.guns.iter().find(|q| matches!(&q.task, Task::Go { path } if path.last().is_some_and(|p| flat(*p).dist(flat(at)) < 30.0))) {
            self.take_up(q);
            return Some(wait(q, ""));
        }
        if let Some(q) = self.guns.iter().find(|q| flat(q.pos).dist(flat(at)) < 6.0) {
            self.take_up(q);
            return Some(say(format!("{} is there. {FASTER}", q.name), Some(q.pos)));
        }
        let Some(q) = near(&self.idle(), at) else { return self.mending() };
        self.take_up(q);
        Some(send(text, q, to, why, at, task))
    }
    /// Wrecks: every hauler has one of its own to fetch.
    fn salvage(&self, o: Option<&Objective>) -> Option<Step> {
        let v = self.v;
        if self.mules.is_empty() {
            return self.build("hauler", "Only a hauler can bring wrecks home.");
        }
        let (done, all) = o.map_or((0.0, 0.0), |o| o.count);
        let lifts: usize = v.squads.iter().filter(|q| !q.locked).flat_map(|q| &q.ships).chain(v.bases.iter().flat_map(|b| &b.berth)).filter(|s| s.class == "hauler").count();
        let coming = v.bases.iter().flat_map(|b| &b.queue).any(|q| q.class == "hauler");
        if all - done > 1.0 && lifts < 2 && !coming {
            if let Some(b) = v.bases.iter().find(|b| b.kind != BaseKind::Depot && b.queue.is_empty() && b.stock.scrap > 750.0) {
                return Some(open("Two haulers bring in twice as much as one. Press here, then Build a ship, and pick a hauler.", b, Some("hauler")));
            }
        }
        let after = |w: &SeenWreck| v.squads.iter().any(|q| q.task == Task::Salvage { wreck: w.id });
        let named = |w: &&SeenWreck| match o {
            Some(Objective { goal: Goal::Fetch { wreck }, .. }) => w.id == *wreck,
            // A job about certain wrecks marks one of them.
            Some(o) => o.at.map_or(true, |at| w.pos.dist(at) < 1.0),
            // Not under the other side's guns.
            // In a mission the last hauler is worth more than any wreck, so only what lies close to home.
            None => w.worth > 20.0 && (v.conquest || !self.guns.is_empty() && v.bases.iter().any(|b| b.pos.dist(w.pos) < 60.0)) && !v.enemies.iter().any(|e| e.age < 60.0 && e.pos.dist(w.pos) < 75.0) && !v.sites.iter().any(|s| s.owner != 2 && s.owner != v.side && s.pos.dist(w.pos) < 60.0),
        };
        for q in self.mules.iter().filter(|q| matches!(q.task, Task::Idle | Task::Dock { .. }) && (q.docked.is_some() || q.cargo.is_empty() && q.fuel > 0.25) && !q.waiting) {
            if let Some(w) = nearest(v.wrecks.iter().filter(named).filter(|w| !after(w)), |w| w.pos, q.pos) {
                return Some(send("", q, &format!("the wreck of {}", w.name), "to bring it home", w.pos, Task::Salvage { wreck: w.id }));
            }
        }
        let q = self.mules.iter().find(|q| matches!(q.task, Task::Salvage { .. }) || !q.cargo.parts.is_empty())?;
        Some(wait(q, "with the wrecks"))
    }
}
