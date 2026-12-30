//! Bases: stock, building, refits, repairs, capture, and the rule that nobody is ever stuck.
use super::*;
use crate::design::Severity;

/// What a build or refit would take, before asking for it.
#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
pub struct Quote {
    /// Scrap for the hull and for parts that have to be made.
    pub scrap: f32,
    pub have: f32,
    pub seconds: f32,
    /// Taken from the shelf.
    pub from_stock: BTreeMap<String, i32>,
    /// Made from scrap.
    pub made: BTreeMap<String, i32>,
    /// Coming off the ship and back into stock (refits).
    pub back: BTreeMap<String, i32>,
    /// Why it cannot be done right now; empty if it can.
    pub problem: String,
}
fn count_parts(d: &Design) -> BTreeMap<String, i32> {
    let mut m = BTreeMap::new();
    for p in d.inside.iter().map(|p| &p.part).chain(d.outside.iter().map(|o| &o.part)) {
        *m.entry(p.clone()).or_insert(0) += 1;
    }
    m
}

impl War {
    fn known_part(&self, side: u8, id: &str) -> bool {
        part_unlock(id).map_or(true, |k| self.sides[side as usize].unlocked.iter().any(|u| u == k))
    }
    /// The price of a new ship, or of a refit when `ship` names one docked here.
    pub fn quote(&self, side: u8, base: Id, design: &Design, ship: Option<Id>) -> Result<Quote, String> {
        let i = self.base_ix(base).filter(|i| self.bases[*i].side == side).ok_or("That base is not yours.")?;
        let b = &self.bases[i];
        let mut q = Quote { have: b.stock.scrap, ..Default::default() };
        let Some(hull) = design.hull() else { return Err("This hull is not known.".into()) };
        if let Some(p) = design.check().problems.iter().find(|p| p.severity == Severity::Error) {
            return Err(format!("{} {}", p.text, p.fix));
        }
        let mut need = count_parts(design);
        if let Some(id) = ship {
            let s = self.docked_ship(i, id).ok_or("That ship is not docked here.")?;
            if s.design.hull != design.hull {
                return Err("A refit keeps the hull. Build a new ship for a different one.".into());
            }
            if b.kind == BaseKind::Depot {
                return Err("A depot has no crane. Refit at a slip or a yard.".into());
            }
            for (k, n) in count_parts(&s.design) {
                let e = need.entry(k.clone()).or_insert(0);
                *e -= n.min(*e);
            }
            for (k, _) in carried(s, design).2.into_iter().filter(|(_, left)| *left > 0.35) {
                *q.back.entry(k).or_insert(0) += 1;
            }
            let moved = design.inside.iter().filter(|p| !s.design.inside.contains(p)).count() + design.outside.iter().filter(|p| !s.design.outside.contains(p)).count();
            q.seconds = 3.0 + moved as f32 * 0.6;
        } else {
            if !b.kind.builds(hull.class) {
                return Err(match b.kind {
                    BaseKind::Depot => "A depot cannot build ships. Use a slip or a yard.".into(),
                    BaseKind::Lifeboat => "The lifeboat can only build corvettes and haulers.".to_string(),
                    _ => format!("{} is too small for a {}. That takes a yard.", b.name, class_word(hull.class)),
                });
            }
            if let Some(k) = hull.unlock.as_deref().filter(|k| !self.sides[side as usize].unlocked.iter().any(|u| u == k)) {
                return Err(format!("Nobody here has drawings for {} yet.", unlock_name(k)));
            }
            q.scrap += hull.cost.scrap as f32;
            q.seconds = 8.0 + hull.cost.scrap as f32 * 0.04;
        }
        for (k, n) in need.into_iter().filter(|(_, n)| *n > 0) {
            let shelf = b.stock.count(&k).min(n);
            if shelf > 0 {
                q.from_stock.insert(k.clone(), shelf);
                q.seconds += part_scrap(&k) * 0.004 * shelf as f32;
            }
            if n > shelf {
                if !self.known_part(side, &k) {
                    q.problem = format!("There is no {} in stock, and no drawings to make one.", part_name(&k).to_lowercase());
                }
                q.made.insert(k.clone(), n - shelf);
                q.scrap += part_scrap(&k) * (n - shelf) as f32;
                q.seconds += part_scrap(&k) * 0.018 * (n - shelf) as f32;
            }
        }
        if q.problem.is_empty() && q.scrap > q.have {
            q.problem = format!("This needs {:.0} scrap and there is {:.0}. Bring in a wreck, melt spare parts, or wait.", q.scrap.ceil(), q.have.floor());
        }
        Ok(q)
    }
    fn docked_ship(&self, base: usize, id: Id) -> Option<&Ship> {
        let b = &self.bases[base];
        b.berth.iter().chain(self.squads.iter().filter(|q| q.docked == Some(b.id)).flat_map(|q| &q.ships)).find(|s| s.id == id)
    }
    fn docked_ship_mut(&mut self, base: usize, id: Id) -> Option<&mut Ship> {
        let b = &mut self.bases[base];
        let bid = b.id;
        b.berth.iter_mut().chain(self.squads.iter_mut().filter(|q| q.docked == Some(bid)).flat_map(|q| &mut q.ships)).find(|s| s.id == id)
    }
    fn pay(&mut self, i: usize, q: &Quote) -> Result<Stock, String> {
        if !q.problem.is_empty() {
            return Err(q.problem.clone());
        }
        let spent = Stock { scrap: q.scrap, fuel: 0.0, ammo: 0.0, parts: q.from_stock.clone() };
        let b = &mut self.bases[i];
        b.stock.scrap -= q.scrap;
        for (k, n) in &q.from_stock {
            b.stock.add_part(k, -n);
        }
        let side = b.side as usize;
        self.sides[side].tally.scrap_spent += q.scrap;
        Ok(spent)
    }
    pub(crate) fn start_build(&mut self, i: usize, design: Design, name: String) -> Result<(), String> {
        let b = &self.bases[i];
        let (side, id) = (b.side, b.id);
        if b.queue.len() >= 6 {
            return Err("The queue is full.".into());
        }
        if b.berth.len() + b.queue.iter().filter(|q| q.refit.is_none()).count() >= BERTHS {
            return Err("The berth is full. Send some ships out first.".into());
        }
        let q = self.quote(side, id, &design, None)?;
        let spent = self.pay(i, &q)?;
        let name: String = name.trim().chars().filter(|c| !c.is_control()).take(24).collect();
        let name = if name.is_empty() { self.ship_name(side) } else { self.sole_name(name, &[]) };
        self.bases[i].queue.push(Build { design, name, left: q.seconds, total: q.seconds, refit: None, spent, back: Stock::default() });
        Ok(())
    }
    pub(crate) fn start_refit(&mut self, i: usize, ship: Id, design: Design) -> Result<(), String> {
        let (side, id) = (self.bases[i].side, self.bases[i].id);
        if self.bases[i].queue.iter().any(|q| q.refit == Some(ship)) {
            return Err("That ship is already being refitted.".into());
        }
        if self.bases[i].queue.len() >= 6 {
            return Err("The queue is full.".into());
        }
        let q = self.quote(side, id, &design, Some(ship))?;
        let spent = self.pay(i, &q)?;
        let name = self.docked_ship(i, ship).map(|s| s.name.clone()).unwrap_or_default();
        // What was wrecked comes off as scrap, as it would from a dead ship.
        let scrap = self.docked_ship(i, ship).map_or(0.0, |s| carried(s, &design).2.iter().filter(|(_, left)| *left <= 0.35).map(|(k, _)| part_scrap(k) * 0.25).sum());
        let back = Stock { scrap, parts: q.back.clone(), ..Default::default() };
        self.bases[i].queue.push(Build { design, name, left: q.seconds, total: q.seconds, refit: Some(ship), spent, back });
        Ok(())
    }
    pub(crate) fn form_squad(&mut self, i: usize, ids: Vec<Id>, name: String, into: Option<Id>) -> Result<(), String> {
        let (bid, side, pos) = (self.bases[i].id, self.bases[i].side, self.bases[i].pos);
        let mut ids = ids;
        ids.sort();
        ids.dedup();
        if ids.is_empty() {
            return Err("Pick at least one ship.".into());
        }
        if ids.iter().any(|id| self.docked_ship(i, *id).is_none() || self.squads.iter().any(|q| q.locked && q.ships.iter().any(|s| s.id == *id))) {
            return Err("One of those ships is not in the dock.".into());
        }
        if self.bases[i].queue.iter().any(|q| q.refit.is_some_and(|r| ids.contains(&r))) {
            return Err("One of those ships is being refitted.".into());
        }
        let already = match into {
            Some(q) => {
                let q = self.squad(q).filter(|q| q.side == side && q.docked == Some(bid) && !q.locked).ok_or("That squad is not docked here.")?;
                q.ships.iter().filter(|s| !ids.contains(&s.id)).count()
            }
            None => 0,
        };
        if already + ids.len() > SQUAD_SIZE {
            return Err("A squad holds six ships.".into());
        }
        if into.is_none() {
            // Squads that this order empties do not count.
            let n = self.squads.iter().filter(|q| q.side == side && !q.locked && q.ships.iter().any(|s| !ids.contains(&s.id))).count();
            if n >= MAX_SQUADS {
                return Err("Five squads is all we can direct at once. Add these ships to one of them.".into());
            }
        }
        let mut taken = vec![];
        for id in &ids {
            if let Some(k) = self.bases[i].berth.iter().position(|s| s.id == *id) {
                taken.push(self.bases[i].berth.remove(k));
                continue;
            }
            for q in self.squads.iter_mut().filter(|q| q.docked == Some(bid) && q.side == side) {
                if let Some(k) = q.ships.iter().position(|s| s.id == *id) {
                    taken.push(q.ships.remove(k));
                    break;
                }
            }
        }
        match into.and_then(|q| self.squad_ix(q)) {
            Some(q) => self.squads[q].ships.extend(taken),
            None => {
                let id = self.id();
                let name: String = name.trim().chars().filter(|c| !c.is_control()).take(24).collect();
                let name = if name.is_empty() {
                    let used: Vec<String> = self.squads.iter().map(|q| q.name.clone()).collect();
                    draw::names::new_squad_name(self.sides[side as usize].faction, &used, self.seed ^ id as u64)
                } else {
                    name
                };
                self.squads.push(Squad {
                    id, side, name, ships: taken, pos, heading: 0.0, speed: 0.0, task: Task::Idle, docked: Some(bid), fuel: 0.0, ammo: 0.0, safe_until: 0.0,
                    drones: 1, mines: 0, still: 0.0, work: 0.0, locked: false,
                });
            }
        }
        self.squads.retain(|q| !q.ships.is_empty());
        self.squads.iter_mut().filter(|q| q.docked == Some(bid)).for_each(Squad::refresh);
        Ok(())
    }

    pub(crate) fn bases_tick(&mut self) {
        let t = self.t();
        for i in 0..self.bases.len() {
            // A lifeboat may have been put away while a base changed hands.
            let Some(b) = self.bases.get_mut(i) else { break };
            if b.side < 2 {
                let (s, f, a) = b.kind.makes();
                let road = 1.0 - self.sides[b.side as usize].cut;
                b.stock.scrap += s * b.flow.min(road) * TICK;
                // Tanks and magazines have a brim; scrap can always be piled higher.
                if b.stock.fuel < BRIM.0 && !b.dry {
                    // The emptier the tanks, the harder the pumps run: a fleet may have to wait, never for ever.
                    b.stock.fuel += f * road * TICK * if b.stock.fuel < DREGS.0 { 3.0 } else { 1.0 };
                }
                if b.stock.ammo < BRIM.1 && !b.dry {
                    b.stock.ammo += a * road * TICK * if b.stock.ammo < DREGS.1 { 3.0 } else { 1.0 };
                }
                if t - b.raided > 120.0 {
                    // What is lower than it could be mends; what is higher is left alone.
                    let most = 1.0 - b.gone;
                    b.walls = b.walls.max((b.walls + TICK / 900.0).min(most));
                    for g in &mut b.guns {
                        *g = g.max((*g + TICK / 700.0).min(most));
                    }
                }
            }
            self.build_tick(i);
            if self.ticks % 4 == 0 && self.bases[i].side < 2 {
                self.service(i, 1.0);
            }
            self.capture_tick(i);
        }
        if self.ticks % 4 == 0 {
            self.comeback(0);
            self.comeback(1);
        }
    }
    /// The walls are down and hostile warships stand over the dock: nothing is built or finished until they are driven off.
    pub(crate) fn besieged(&self, i: usize) -> bool {
        let b = &self.bases[i];
        b.side < 2 && b.open() && self.squads.iter().any(|q| q.side != b.side && q.armed() && q.pos.dist(b.pos) <= SIEGE)
    }
    fn build_tick(&mut self, i: usize) {
        if self.bases[i].queue.is_empty() || self.besieged(i) {
            return;
        }
        let Some(q) = self.bases[i].queue.first_mut() else { return };
        q.left -= TICK;
        if q.left > 0.0 {
            return;
        }
        let q = self.bases[i].queue.remove(0);
        let (side, at, place) = (self.bases[i].side, self.bases[i].pos, self.bases[i].name.clone());
        if side > 1 {
            return;
        }
        if let Some(id) = q.refit {
            let Some(s) = self.docked_ship_mut(i, id) else {
                // It was lost while the parts were being cut. They go back on the shelf.
                self.bases[i].stock.add(&q.spent);
                return;
            };
            refit(s, q.design);
            let name = s.name.clone();
            self.bases[i].stock.add(&q.back);
            self.squads.iter_mut().for_each(|q| if q.docked.is_some() { q.refresh() });
            self.tell(side, NoticeKind::Base, format!("{name} is out of the dock at {place}, refitted."), Some(at));
            return;
        }
        let mut s = Ship::new(self.id(), &q.name, q.design);
        // A salvaged computer brings what it learned to the ship it is fitted in.
        if let Some(m) = s.design.best_computer(|_| true).map(|m| s.design.inside[m].part.clone()) {
            if q.spent.count(&m) > 0 {
                let c = &mut self.sides[side as usize].computers;
                if let Some(k) = c.iter().position(|c| c.0 == m) {
                    s.traits = c.remove(k).1;
                }
            }
        }
        // It launches on what the base can spare, and never on nothing.
        let st = &mut self.bases[i].stock;
        for (c, cap, have) in [(&mut s.condition.fuel, s.sum.fuel, &mut st.fuel), (&mut s.condition.ammo, s.sum.ammo, &mut st.ammo)] {
            let get = (cap * 0.75).min(have.max(0.0));
            *have -= get;
            *c = if cap > 0.0 { 0.25 + get / cap } else { 1.0 };
        }
        *self.sides[side as usize].tally.built.entry(s.sum.class.clone()).or_insert(0) += 1;
        self.tell(side, NoticeKind::Base, format!("{} is ready at {place}.", s.name), Some(at));
        self.bases[i].berth.push(s);
    }
    /// Refuel, rearm and repair everything in this dock, out of its stock.
    fn service(&mut self, i: usize, dt: f32) {
        let b = &mut self.bases[i];
        let id = b.id;
        let (saving, place, here, whose) = (b.saving, b.name.clone(), b.pos, b.side);
        let st = &mut b.stock;
        let busy: Vec<Id> = b.queue.first().and_then(|q| q.refit).into_iter().collect();
        for s in b.berth.iter_mut().chain(self.squads.iter_mut().filter(|q| q.docked == Some(id)).flat_map(|q| &mut q.ships)) {
            if !busy.contains(&s.id) {
                mend(s, st, dt, saving);
            }
        }
        let mut told = vec![];
        for q in self.squads.iter_mut().filter(|q| q.docked == Some(id)) {
            let was = ready(q);
            if q.armed() {
                if q.drones < 2 && st.scrap >= 10.0 {
                    q.drones += 1;
                    st.scrap -= 10.0;
                }
                if q.mines < 6 && st.ammo >= 200.0 && st.scrap >= 200.0 {
                    q.mines += 1;
                    st.ammo -= 30.0;
                    st.scrap -= 15.0;
                }
            }
            q.refresh();
            if !was && ready(q) && q.armed() {
                told.push((q.side, q.name.clone(), q.pos));
            }
        }
        for (side, name, at) in told {
            self.tell(side, NoticeKind::Info, format!("{name} is mended, fuelled and loaded."), Some(at));
        }
        // Nobody should sit in a dock wondering why nothing happens.
        let st = &self.bases[i].stock;
        let want = |f: fn(&Ship) -> bool| self.squads.iter().any(|q| q.docked == Some(id) && q.ships.iter().any(f));
        let what = if st.fuel < 9.0 && want(|s| s.condition.fuel < 0.6) {
            Some("fuel")
        } else if st.ammo < 60.0 && want(|s| s.sum.ammo > 0.0 && s.condition.ammo < 0.6) {
            Some("ammo")
        } else {
            None
        };
        if let Some(what) = what.filter(|_| self.t() - self.bases[i].told > 180.0) {
            self.bases[i].told = self.t();
            self.tell(whose, NoticeKind::Warning, format!("{place} is out of {what}. Haul some in, dock somewhere fuller, or send ships out on what they have."), Some(here));
        }
    }
    fn capture_tick(&mut self, i: usize) {
        let (id, pos, side, open, name) = { let b = &self.bases[i]; (b.id, b.pos, b.side, b.open(), b.name.clone()) };
        if self.bases[i].kind == BaseKind::Lifeboat {
            return;
        }
        let by = self.squads.iter().find(|q| q.side != side && matches!(q.task, Task::Capture { base } if base == id) && q.pos.dist(pos) <= 8.0);
        let Some(q) = by else {
            let b = &mut self.bases[i];
            b.capture = (b.capture - TICK / CAPTURE_SECS).max(0.0);
            if b.capture <= 0.0 {
                b.capturer = None;
            }
            return;
        };
        let (taker, qid, qname) = (q.side, q.id, q.name.clone());
        let able = q.ships.iter().any(|s| s.is_hauler() && s.has_computer());
        let guards = self.squads.iter().any(|o| o.side == side && o.docked == Some(id) && o.armed());
        let why = if !able {
            Some(format!("{qname} has no working computer to talk to the tower at {name}."))
        } else if !open {
            Some(format!("The walls at {name} are still up. Bring them down first."))
        } else if guards {
            Some(format!("There are still warships in the dock at {name}."))
        } else {
            None
        };
        if let Some(why) = why {
            let k = self.squad_ix(qid).unwrap();
            self.squads[k].task = Task::Idle;
            self.tell(taker, NoticeKind::Warning, why, Some(pos));
            return;
        }
        let b = &mut self.bases[i];
        if b.capturer != Some(taker) {
            b.capture = 0.0;
            b.capturer = Some(taker);
            self.tell(side, NoticeKind::Warning, format!("Someone is at the tower of {name}. You have {CAPTURE_SECS:.0} seconds."), Some(pos));
        }
        let b = &mut self.bases[i];
        b.capture += TICK / CAPTURE_SECS;
        if b.capture >= 1.0 {
            self.hand_over(i, taker);
            self.sides[taker as usize].tally.captured += 1;
            if let Some(k) = self.squad_ix(qid) {
                self.squads[k].task = Task::Dock { base: id };
            }
        }
    }
    /// The base changes hands with its stock, its half-built hulls and whatever is in the berth.
    pub(crate) fn hand_over(&mut self, i: usize, to: u8) {
        let b = &mut self.bases[i];
        let (from, pos, name, id) = (b.side, b.pos, b.name.clone(), b.id);
        for q in std::mem::take(&mut b.queue) {
            b.stock.add(&q.spent);
        }
        b.side = to;
        b.capture = 0.0;
        b.capturer = None;
        b.flow = 1.0;
        b.gone = 0.0;
        b.saving = false;
        b.walls = b.walls.max(0.3);
        b.raided = -999.0;
        self.squads.iter_mut().filter(|q| q.docked == Some(id) && q.side != to).for_each(|q| q.docked = None);
        self.tell(to, NoticeKind::Good, format!("{name} is ours, with everything in it."), Some(pos));
        self.tell(from, NoticeKind::Warning, format!("{name} has been taken."), Some(pos));
        if to < 2 {
            self.sides[to as usize].had_base = true;
            // The lifeboat's stores come ashore once there is somewhere to build again.
            let slip = self.bases[i].kind != BaseKind::Depot;
            if let Some(k) = self.bases.iter().position(|b| slip && b.kind == BaseKind::Lifeboat && b.side == to) {
                let l = self.bases.remove(k);
                if let Some(b) = self.bases.iter_mut().find(|b| b.id == id) {
                    b.stock.add(&l.stock);
                    b.queue.extend(l.queue);
                    b.berth.extend(l.berth);
                }
                self.squads.iter_mut().filter(|q| q.docked == Some(l.id)).for_each(|q| q.docked = None);
            }
        }
    }
    /// Once a second. A depot builds nothing, so it does not count here. A side's last base, or its lifeboat if it has none, always finds scrap for a corvette and a hauler.
    fn comeback(&mut self, side: u8) {
        let s = &self.sides[side as usize];
        let held: Vec<usize> = (0..self.bases.len()).filter(|i| self.bases[*i].side == side && self.bases[*i].kind != BaseKind::Depot).collect();
        if held.is_empty() {
            // A side that never builds has no use for one: when its last dock goes, its ships have nowhere left to mend.
            if s.ai.as_ref().is_some_and(|a| a.spec.no_building) {
                return;
            }
            // Before a mission's first base it only comes if the last hauler is gone.
            let hauler = self.squads.iter().any(|q| q.side == side && q.ships.iter().any(Ship::is_hauler));
            if (s.had_base || side == 0 && !hauler) && self.t() > 2.0 {
                self.launch_lifeboat(side);
            }
            return;
        }
        if held.len() > 1 {
            return;
        }
        let ships = || self.bases[held[0]].berth.iter().chain(self.squads.iter().filter(|q| q.side == side).flat_map(|q| &q.ships));
        let fighters = ships().filter(|s| s.sum.armed && !s.is_hauler()).count();
        let haulers = ships().filter(|s| s.is_hauler()).count();
        let b = &mut self.bases[held[0]];
        if (fighters < 2 || haulers < 1) && b.stock.scrap < 1250.0 {
            // Help comes down the same road as everything else: a base that has been starved gets little of it.
            b.stock.scrap += 4.5 * b.flow.min(1.0 - self.sides[side as usize].cut);
            b.stock.fuel = b.stock.fuel.max(60.0);
            b.stock.ammo = b.stock.ammo.max(120.0);
        }
    }
    fn launch_lifeboat(&mut self, side: u8) {
        let home = self.sides[side as usize].home;
        let (w, h) = (self.spec.size[0], self.spec.size[1]);
        // The spot near an edge that is furthest from anything hostile.
        let mut best = (f32::MIN, home);
        for k in 0..12 {
            let a = k as f32 * crate::math::PI / 6.0;
            let p = v3(w * (0.5 + 0.44 * crate::math::cos(a)), 0.0, h * (0.5 + 0.44 * crate::math::sin(a)));
            let far = self.bases.iter().filter(|b| b.side != side).map(|b| b.pos.dist(p)).fold(400.0, f32::min);
            let score = far - home.dist(p) * 0.6;
            if score > best.0 {
                best = (score, p);
            }
        }
        let pos = best.1;
        let id = self.id();
        self.bases.push(Base {
            id, name: "The lifeboat".into(), kind: BaseKind::Lifeboat, side, pos, stock: Stock::new(700.0, 200.0, 400.0), walls: 1.0, guns: vec![], queue: vec![],
            berth: vec![], capture: 0.0, capturer: None, raided: -999.0, flow: 1.0, dry: false, gone: 0.0, saving: false, told: -999.0,
        });
        self.tell(side, NoticeKind::Warning, "Nowhere left to build. The lifeboat has put its lights on: it can make corvettes and haulers. Take a slip or a yard with them.", Some(pos));
    }
}
fn ready(q: &Squad) -> bool {
    q.fuel > 0.97 && q.ammo > 0.97 && q.ships.iter().all(|s| s.wear() < 0.03)
}
/// One ship, `dt` seconds of dock work. With no scrap the crew still mends, at a quarter of the pace.
fn mend(s: &mut Ship, st: &mut Stock, dt: f32, saving: bool) {
    let fill = |c: &mut f32, cap: f32, have: &mut f32, rate: f32| {
        if *c < 1.0 && cap > 0.0 {
            let n = ((1.0 - *c) * cap).min(rate * dt).min(have.max(0.0));
            *have -= n;
            *c = (*c + n / cap).min(1.0);
            if *c > 0.9995 {
                *c = 1.0;
            }
        }
    };
    fill(&mut s.condition.fuel, s.sum.fuel, &mut st.fuel, 9.0);
    fill(&mut s.condition.ammo, s.sum.ammo, &mut st.ammo, 60.0);
    let mut fix = |v: &mut f32, price: f32, rate: f32| {
        if *v >= 1.0 {
            return;
        }
        let want = (1.0 - *v).min(rate * dt);
        let cost = want * price;
        if st.scrap >= cost && !saving {
            st.scrap -= cost;
            *v += want;
        } else {
            *v += want * 0.25;
        }
        if *v > 0.9995 {
            *v = 1.0;
        }
    };
    let hull = s.design.hull().map_or(100.0, |h| h.cost.scrap as f32);
    fix(&mut s.condition.hull, hull * 0.4, 0.02);
    let ids = s.design.inside.iter().map(|p| &p.part).chain(s.design.outside.iter().map(|o| &o.part));
    for (v, id) in s.condition.rooms.iter_mut().chain(s.condition.mounts.iter_mut()).zip(ids) {
        fix(v, part_scrap(id) * 0.4, 0.03);
    }
    let c = catalog();
    if !saving && s.condition.fighters < s.sum.fighters && st.scrap >= c.fighter.scrap as f32 {
        s.condition.fighters += 1;
        st.scrap -= c.fighter.scrap as f32;
    }
    if s.condition.bombs < s.sum.bombs && st.ammo >= 10.0 {
        s.condition.bombs += 1;
        st.ammo -= 10.0;
    }
}
/// Which of its old parts a ship keeps in a new drawing: the state of each room and mount, and the parts left over.
/// Parts that stay put are matched first, then parts that only moved, soundest first. Whatever is not matched is new.
fn carried(s: &Ship, d: &Design) -> (Vec<f32>, Vec<f32>, Vec<(String, f32)>) {
    fn pair<T: PartialEq>(old: &[T], was: &[f32], new: &[T], id: fn(&T) -> &String, over: &mut Vec<(String, f32)>) -> Vec<f32> {
        let mut free: Vec<Option<f32>> = (0..old.len()).map(|i| Some(was.get(i).copied().unwrap_or(1.0))).collect();
        let mut out: Vec<Option<f32>> = new.iter().map(|n| (0..old.len()).find(|i| free[*i].is_some() && old[*i] == *n).and_then(|i| free[i].take())).collect();
        for (n, v) in new.iter().zip(&mut out).filter(|(_, v)| v.is_none()) {
            let best = (0..old.len()).filter(|i| free[*i].is_some() && id(&old[*i]) == id(n)).max_by(|a, b| free[*a].unwrap_or(0.0).total_cmp(&free[*b].unwrap_or(0.0)));
            *v = best.and_then(|i| free[i].take());
        }
        over.extend(old.iter().zip(free).filter_map(|(o, f)| f.map(|f| (id(o).clone(), f))));
        out.into_iter().map(|v| v.unwrap_or(1.0)).collect()
    }
    let mut over = vec![];
    let rooms = pair(&s.design.inside, &s.condition.rooms, &d.inside, |p| &p.part, &mut over);
    let mounts = pair(&s.design.outside, &s.condition.mounts, &d.outside, |p| &p.part, &mut over);
    (rooms, mounts, over)
}
/// The same ship to a new drawing. Parts keep their damage wherever they go: that is what repairs are for.
pub(crate) fn refit(s: &mut Ship, d: Design) {
    let was = s.condition.clone();
    let (rooms, mounts, _) = carried(s, &d);
    s.design = d;
    let c = &mut s.condition;
    (c.rooms, c.mounts) = (rooms, mounts);
    let (f, a) = (s.sum.fuel, s.sum.ammo);
    s.sum = sum_up(&s.design);
    // Fuel and shots are moved over, as far as the new tanks and stores hold them.
    c.fuel = (was.fuel * f / s.sum.fuel.max(1.0)).min(1.0);
    c.ammo = if s.sum.ammo > 0.0 { if a > 0.0 { (was.ammo * a / s.sum.ammo).min(1.0) } else { was.ammo } } else { 1.0 };
    c.bombs = was.bombs.min(s.sum.bombs);
    c.fighters = was.fighters.min(s.sum.fighters);
}
