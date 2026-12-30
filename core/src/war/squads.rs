//! Squads: moving, burning fuel, and doing what they were told.
use super::*;

/// Seconds in the dock before a load goes aboard.
const LOADING: f32 = 5.0;
/// How much more than a job wants a standing order brings.
const SPILL: f32 = 25.0;
/// What a job wants at a base.
pub(crate) struct Ask {
    pub item: String,
    pub amount: f32,
    pub met: bool,
}
/// What a base keeps back for its own ships when a standing order draws on it.
pub(crate) fn kept(item: &str) -> f32 {
    match item {
        "fuel" => KEEP.0,
        "ammo" => KEEP.1,
        _ => 0.0,
    }
}

impl War {
    pub(crate) fn task_of(&self, t: &TaskSpec) -> Task {
        let k = |s: &String| self.keys.get(s).copied().unwrap_or(0);
        match t {
            TaskSpec::Idle => Task::Idle,
            TaskSpec::Go { path } => Task::Go { path: path.iter().map(|p| p3(*p)).collect() },
            TaskSpec::Attack { squad } => Task::Attack { squad: k(squad) },
            TaskSpec::Raid { base } => Task::Raid { base: k(base) },
            TaskSpec::Salvage { wreck } => Task::Salvage { wreck: k(wreck) },
            TaskSpec::Capture { base } => Task::Capture { base: k(base) },
            TaskSpec::Haul { from, to } => Task::Haul { from: k(from), to: k(to), repeat: true },
            TaskSpec::Dock { base } => Task::Dock { base: k(base) },
            TaskSpec::Ambush => Task::Ambush,
            TaskSpec::Escort { squad } => Task::Escort { squad: k(squad) },
        }
    }
    /// Why this squad cannot take this task, in plain words. Only uses what the side knows.
    pub(crate) fn check_task(&self, side: u8, i: usize, task: &Task) -> Result<(), String> {
        let q = &self.squads[i];
        let me = &self.sides[side as usize];
        let hauler = q.cargo_room() > 0.0;
        if !matches!(task, Task::Idle | Task::Dock { .. }) {
            for b in &self.bases {
                for r in b.queue.iter().take(1).filter(|r| r.refit.is_some_and(|id| q.ships.iter().any(|s| s.id == id))) {
                    return Err(format!("A ship of this squad is in the dock for another {}. Wait, or cancel the refit.", clock_text(r.left)));
                }
            }
        }
        let mine = |id: Id| self.base(id).is_some_and(|b| b.side == side);
        match task {
            Task::Go { path } if path.is_empty() || path.len() > 32 => Err("Pick at least one point.".into()),
            Task::Attack { squad } => {
                if !me.ghosts.contains_key(squad) {
                    return Err("Nobody knows where they are.".into());
                }
                if !q.ships.iter().any(|s| s.sum.armed) { Err("This squad has nothing to fight with.".into()) } else { Ok(()) }
            }
            Task::Raid { base } => match self.base(*base) {
                Some(b) if b.side == side => Err("That base is already yours.".into()),
                Some(b) if b.kind == BaseKind::Lifeboat => Err("Nobody fires on a lifeboat.".into()),
                None => Err("There is no base there.".into()),
                _ if !q.ships.iter().any(|s| s.sum.armed) => Err("This squad has nothing to fight with.".into()),
                _ => Ok(()),
            },
            Task::Salvage { wreck } => {
                if !hauler {
                    return Err("Only haulers can bring a wreck home.".into());
                }
                if !me.wreck_seen.contains_key(wreck) {
                    return Err("That wreck has gone.".into());
                }
                Ok(())
            }
            Task::Capture { base } => match self.base(*base) {
                Some(b) if b.side == side => Err("That base is already yours.".into()),
                Some(b) if b.kind == BaseKind::Lifeboat => Err("Nobody may take a lifeboat.".into()),
                None => Err("There is no base there.".into()),
                _ if !hauler => Err("Capturing takes a hauler: it carries the crew's drones and plugs into the tower.".into()),
                _ => Ok(()),
            },
            Task::Haul { from, to, .. } => {
                if !hauler {
                    Err("Only haulers can carry stock.".into())
                } else if from == to || !mine(*from) || !mine(*to) {
                    Err("Pick two different bases of your own.".into())
                } else {
                    Ok(())
                }
            }
            Task::Dock { base } if !mine(*base) => Err("That base is not yours.".into()),
            Task::Escort { squad } if *squad == q.id || !self.squad(*squad).is_some_and(|o| o.side == side) => Err("Pick another squad of your own to escort.".into()),
            Task::LayMines { .. } if q.mines <= 0 => Err("This squad carries no mines. It takes them on at a base.".into()),
            Task::Ambush if !matches!(self.env_at(q.pos), Env::Dust | Env::Rocks | Env::Ice | Env::Wreckfield) => {
                Err("There is nowhere to hide here. Try rocks, dust, ice or a wreckfield.".into())
            }
            Task::Ambush if above(q.pos) && self.env_at(q.pos) != Env::Dust => Err("Come down among the rocks first. Up here everyone can see you.".into()),
            _ => Ok(()),
        }
    }
    pub(crate) fn set_task(&mut self, i: usize, mut task: Task) {
        match &mut task {
            Task::Go { path } => path.iter_mut().for_each(|p| *p = self.clamp(*p)),
            Task::LayMines { at } => *at = self.clamp(*at),
            _ => {}
        }
        let q = &mut self.squads[i];
        if q.task == task {
            return;
        }
        let stays = matches!(&task, Task::Idle) || matches!(&task, Task::Dock { base } | Task::Haul { from: base, .. } if q.docked == Some(*base));
        if !stays {
            q.docked = None;
        }
        q.work = 0.0;
        q.task = task;
    }
    /// Speed here, after rocks and an empty tank.
    pub(crate) fn pace(&self, q: &Squad) -> f32 {
        let slow = match self.env_at(q.pos) {
            _ if above(q.pos) => 1.0,
            Env::Rocks => 0.6,
            Env::Wreckfield => 0.75,
            Env::Ice => 0.8,
            _ => 1.0,
        };
        q.speed * slow
    }
    /// Moves a squad towards a point. True once it is within `stop`.
    fn go(&mut self, i: usize, to: V3, stop: f32) -> bool {
        let q = &self.squads[i];
        let d = q.pos.dist(to);
        if d <= stop.max(0.05) {
            return true;
        }
        let step = (self.pace(q) * TICK).min(d);
        // Close to the planet the climb out costs more.
        let burn = if self.env_at(q.pos) == Env::Giant { if q.pos.y < -20.0 { 1.6 } else if q.pos.y < 20.0 { 1.25 } else { 1.0 } } else { 1.0 };
        let q = &mut self.squads[i];
        let from = q.pos;
        q.heading = heading(from, to);
        q.pos = from + (to - from) * (step / d);
        q.still = 0.0;
        let mut dry = false;
        if q.ships.iter().any(|s| s.condition.fuel < 0.05) && q.range() > 20.0 {
            q.share_fuel();
        }
        for s in &mut q.ships {
            let before = s.condition.fuel;
            let used = step * burn * s.sum.mass / 100.0 / RANGE_K / s.sum.fuel.max(1.0);
            s.condition.fuel = (before - used).max(0.0);
            dry |= before > 0.0 && s.condition.fuel <= 0.0;
        }
        let low = q.fuel;
        let n = q.ships.len().max(1) as f32;
        q.fuel = q.ships.iter().map(|s| s.condition.fuel).sum::<f32>() / n;
        let (side, name, pos, now) = (q.side, q.name.clone(), q.pos, q.fuel);
        if dry {
            q.refresh();
            self.tell(side, NoticeKind::Warning, format!("{name} is out of fuel and crawling. It will still get home."), Some(pos));
        } else if low >= 0.25 && now < 0.25 {
            self.tell(side, NoticeKind::Warning, format!("{name} is down to a quarter tank."), Some(pos));
        }
        d - step <= stop.max(0.05)
    }
    /// Nearly dry, or in a dock with fuel in it and not yet full.
    fn thirsty(&self, i: usize) -> bool {
        let q = &self.squads[i];
        match q.docked.and_then(|b| self.base(b)) {
            Some(b) => q.fuel < 0.9 && b.stock.fuel > 5.0,
            None => q.fuel < 0.25 && self.nearest_base(q.side, q.pos).is_some(),
        }
    }
    fn idle(&mut self, i: usize) {
        self.squads[i].task = Task::Idle;
        self.squads[i].work = 0.0;
    }
    /// Squads sent by a mission to raid or attack do not stand about when they are done: they go again if there is
    /// still something to fight, and otherwise go home. Gone home counts as beaten.
    fn errands(&mut self) {
        let jobs: Vec<(Id, V3, Task)> = self
            .spec
            .squads
            .iter()
            .filter(|q| q.locked && self.sides[q.side.min(1) as usize].ai.is_some())
            .filter_map(|q| Some((*self.keys.get(&q.key)?, p3(q.at), self.task_of(&q.task))))
            .filter(|j| matches!(j.2, Task::Raid { .. } | Task::Attack { .. }))
            .collect();
        for (id, from, job) in jobs {
            let Some(i) = self.squad_ix(id) else { continue };
            let q = &self.squads[i];
            let (side, still) = (q.side, q.still);
            let stuck = matches!(&job, Task::Attack { squad } if q.task == job && still > 150.0 && self.squad(*squad).is_some_and(|t| t.docked.is_some()));
            if !q.locked || !(q.task == Task::Idle && still > 40.0 || stuck) || q.docked.is_some() {
                continue;
            }
            let worth = match job {
                Task::Raid { base } => self.base(base).is_some_and(|b| b.side != side && (!b.open() || self.squads.iter().any(|g| g.docked == Some(base) && g.side != side))),
                Task::Attack { squad } => !stuck && self.squad(squad).is_some(),
                _ => false,
            };
            if worth && q.fuel > 0.05 && q.ammo > 0.15 {
                self.set_task(i, job);
            } else if q.pos.dist(from) > 6.0 {
                self.set_task(i, Task::Go { path: vec![from] });
            } else {
                let (name, at) = (q.name.clone(), q.pos);
                self.squads.remove(i);
                self.tell(1 - side, NoticeKind::Info, format!("{name} has given up and gone home."), Some(at));
            }
        }
    }
    pub(crate) fn squads_tick(&mut self) {
        self.errands();
        for i in 0..self.squads.len() {
            self.squads[i].still += TICK;
            if self.squads[i].still > 9999.0 {
                self.squads[i].still = 9999.0;
            }
            let (side, name) = (self.squads[i].side, self.squads[i].name.clone());
            match self.squads[i].task.clone() {
                Task::Idle | Task::Ambush => {}
                Task::Go { mut path } => {
                    if path.is_empty() {
                        self.idle(i);
                    } else if self.go(i, path[0], 0.5) {
                        path.remove(0);
                        self.squads[i].task = if path.is_empty() { Task::Idle } else { Task::Go { path } };
                    }
                }
                Task::Attack { squad } => {
                    // Squads on the mission's own orders have been told where a marked ship is. A commander never is.
                    if self.squads[i].locked {
                        match self.squad(squad).map(|q| q.pos) {
                            Some(p) => {
                                self.go(i, p, CONTACT * 0.5);
                            }
                            None => self.idle(i),
                        }
                        continue;
                    }
                    let known = self.sides[side as usize].ghosts.get(&squad).map(|g| (g.pos, g.now));
                    match known {
                        None => {
                            let at = self.squads[i].pos;
                            self.tell(side, NoticeKind::Info, format!("{name} has lost its target."), Some(at));
                            self.idle(i);
                        }
                        Some((p, now)) if now && self.squads[i].pos.dist(p) <= CONTACT && self.squad(squad).is_some_and(|q| q.docked.is_some()) => {
                            let at = self.squads[i].pos;
                            self.tell(side, NoticeKind::Info, format!("{name} cannot reach them in the dock. Raid the base to get at them."), Some(at));
                            self.idle(i);
                        }
                        Some((p, now)) => {
                            if self.go(i, p, if now { CONTACT * 0.5 } else { 4.0 }) && !now {
                                self.sides[side as usize].ghosts.remove(&squad);
                            }
                        }
                    }
                }
                Task::Raid { base } => match self.base(base).map(|b| (b.pos, b.side, b.name.clone())) {
                    Some((p, s, _)) if s != side => {
                        self.go(i, p, CONTACT * 0.8);
                    }
                    _ => self.idle(i),
                },
                Task::Dock { base } => match self.base(base).map(|b| (b.pos, b.side)) {
                    Some((p, s)) if s == side => {
                        if self.squads[i].docked != Some(base) && self.go(i, p, 5.0) {
                            self.dock(i, base);
                        }
                    }
                    _ => match self.nearest_base(side, self.squads[i].pos).map(|b| b.id) {
                        Some(b) => self.squads[i].task = Task::Dock { base: b },
                        None => self.idle(i),
                    },
                },
                Task::Salvage { wreck } => self.salvage(i, wreck),
                Task::Haul { from, to, repeat } => self.haul(i, from, to, repeat),
                Task::Capture { base } => {
                    if let Some((p, s)) = self.base(base).map(|b| (b.pos, b.side)) {
                        if s == side {
                            self.squads[i].task = Task::Dock { base };
                        } else {
                            self.go(i, p, 6.0);
                        }
                    } else {
                        self.idle(i);
                    }
                }
                // Nobody can send a mission's own escort home to refuel, so it sees to that itself and then catches up.
                Task::Escort { .. } if self.squads[i].locked && self.thirsty(i) => {
                    if let Some((b, p)) = self.nearest_base(side, self.squads[i].pos).map(|b| (b.id, b.pos)) {
                        if self.squads[i].docked != Some(b) {
                            self.squads[i].docked = None;
                            if self.go(i, p, 5.0) {
                                self.dock(i, b);
                            }
                        }
                    }
                }
                Task::Escort { squad } => match self.squad(squad).map(|o| (o.pos, o.heading, o.docked)) {
                    Some((p, h, None)) => {
                        let at = p + v3(-crate::math::sin(h), 0.0, crate::math::cos(h)) * 7.0;
                        if self.squads[i].docked.is_some() {
                            self.squads[i].docked = None;
                        }
                        self.go(i, self.clamp(at), 1.0);
                    }
                    Some((_, _, Some(b))) => {
                        let at = self.base(b).map_or(self.squads[i].pos, |x| x.pos);
                        if self.squads[i].docked != Some(b) && self.go(i, at, 5.0) {
                            self.squads[i].docked = Some(b);
                        }
                    }
                    None => self.idle(i),
                },
                Task::LayMines { at } => {
                    if self.go(i, at, 2.0) {
                        let n = self.squads[i].mines;
                        for k in 0..n {
                            let a = k as f32 * 2.4;
                            let r = 3.0 + 1.6 * k as f32;
                            let pos = self.clamp(at + v3(crate::math::cos(a) * r, 0.0, crate::math::sin(a) * r));
                            let id = self.id();
                            self.mines.push(Mine { id, side, pos });
                        }
                        self.squads[i].mines = 0;
                        self.tell(side, NoticeKind::Info, format!("{name} has laid {n} mines."), Some(at));
                        self.idle(i);
                    }
                }
            }
        }
        self.drones_tick();
        self.mines_tick();
    }
    fn dock(&mut self, i: usize, base: Id) {
        self.squads[i].docked = Some(base);
        self.squads[i].still = 0.0;
        self.unload(i, base);
    }
    /// Everything in the holds goes into stock, with whatever was learned along the way.
    fn unload(&mut self, i: usize, base: Id) {
        let c = self.squads[i].cargo();
        if c.is_empty() {
            return;
        }
        self.squads[i].ships.iter_mut().for_each(|s| s.cargo = Stock::default());
        let Some(b) = self.base_ix(base) else { return };
        self.bases[b].stock.add(&c);
        let parts: i32 = c.parts.values().sum();
        let mut had: Vec<String> = [(c.scrap, "scrap"), (c.fuel, "fuel"), (c.ammo, "ammo")].iter().filter(|x| x.0 >= 0.5).map(|x| format!("{:.0} {}", x.0, x.1)).collect();
        if parts > 0 {
            had.push(format!("{parts} {}", if parts == 1 { "part" } else { "parts" }));
        }
        let last = had.pop().unwrap_or_default();
        let text = format!("{} unloaded {}", self.squads[i].name, if had.is_empty() { last } else { format!("{} and {last}", had.join(", ")) });
        let (side, at) = (self.squads[i].side, self.bases[b].pos);
        self.tell(side, NoticeKind::Salvage, format!("{text} at {}.", self.bases[b].name), Some(at));
    }
    fn salvage(&mut self, i: usize, wreck: Id) {
        let side = self.squads[i].side;
        let room = self.squads[i].cargo_room();
        let load = self.squads[i].cargo().weight();
        let there = self.wrecks.iter().position(|w| w.id == wreck);
        if there.is_none() && load < 0.1 {
            // Someone was here first, but we only find out when we get there.
            if let Some(p) = self.sides[side as usize].wreck_seen.get(&wreck).map(|w| w.pos) {
                if self.go(i, p, 4.0) {
                    self.sides[side as usize].wreck_seen.remove(&wreck);
                    let name = self.squads[i].name.clone();
                    self.tell(side, NoticeKind::Info, format!("{name} found the wreck already stripped."), Some(p));
                }
                return;
            }
        }
        let full = load >= room * 0.95;
        if there.is_none() || full {
            // Home with it; come back for the rest if there is any.
            let at = self.squads[i].pos;
            let Some((b, p)) = self.nearest_base(side, at).map(|b| (b.id, b.pos)) else {
                if there.is_none() {
                    self.idle(i);
                }
                return;
            };
            if load < 0.1 {
                self.squads[i].task = Task::Dock { base: b };
            } else if self.go(i, p, 5.0) {
                self.unload(i, b);
                if there.is_none() {
                    self.squads[i].task = Task::Dock { base: b };
                    self.squads[i].docked = Some(b);
                }
            }
            return;
        }
        let k = there.unwrap();
        if !self.go(i, self.wrecks[k].pos, 4.0) {
            self.squads[i].work = 0.0;
            return;
        }
        self.squads[i].work += TICK;
        if self.squads[i].work < 6.0 {
            return;
        }
        self.squads[i].work = 0.0;
        let mut w = self.wrecks.remove(k);
        let want = w.stock.clone();
        self.squads[i].load(&mut w.stock, &want);
        if let Some((part, traits)) = w.computer.take() {
            if let Some(s) = self.squads[i].ships.iter_mut().find(|s| s.sum.cargo > 0.0) {
                s.cargo.add_part(&part, 1);
            }
            if !traits.is_empty() {
                self.tell(side, NoticeKind::Salvage, format!("{} still works, and it remembers how it fought.", part_name(&part)), Some(w.pos));
                self.sides[side as usize].computers.push((part, traits));
            }
        }
        if let Some(d) = w.blueprint.take() {
            self.learn_blueprint(side, d, w.pos);
        }
        if w.stock.weight() > 6.0 {
            self.wrecks.insert(k, w);
        } else {
            self.sides[side as usize].tally.salvaged += 1;
            self.fetched.insert(w.id, side);
            self.stripped[(side as usize).min(1)].push(w.name);
        }
    }
    /// A wreck shows how its ship was built, including parts we could not make before.
    fn learn_blueprint(&mut self, side: u8, d: Design, at: V3) {
        let t = self.t();
        let keys: Vec<String> = d.hull().and_then(|h| h.unlock.clone()).into_iter()
            .chain(d.inside.iter().map(|p| &p.part).chain(d.outside.iter().map(|o| &o.part)).filter_map(|p| part_unlock(p)).map(String::from)).collect();
        for k in keys {
            self.unlock(side, &k, at);
        }
        let known = &mut self.sides[side as usize].known;
        if let Some(k) = known.iter_mut().find(|k| k.design == d) {
            k.salvaged = true;
        } else {
            known.push(Known { design: d, met: 0, kills: 0, salvaged: true, last: t });
        }
    }
    pub(crate) fn unlock(&mut self, side: u8, key: &str, at: V3) {
        let me = &mut self.sides[side as usize];
        if !me.unlocked.iter().any(|u| u == key) {
            me.unlocked.push(key.into());
            let what = unlock_name(key);
            self.tell(side, NoticeKind::Unlock, format!("New drawing: {what}. You can build it now."), Some(at));
        }
    }
    fn haul(&mut self, i: usize, from: Id, to: Id, repeat: bool) {
        let side = self.squads[i].side;
        let (Some(f), Some(t)) = (self.base_ix(from), self.base_ix(to)) else { return self.idle(i) };
        if self.bases[f].side != side || self.bases[t].side != side {
            let b = self.nearest_base(side, self.squads[i].pos).map(|b| b.id);
            self.squads[i].task = b.map_or(Task::Idle, |base| Task::Dock { base });
            return;
        }
        if self.squads[i].cargo().is_empty() {
            let p = self.bases[f].pos;
            if self.squads[i].docked != Some(from) {
                if !self.go(i, p, 5.0) {
                    return;
                }
                self.squads[i].docked = Some(from);
            }
            if repeat {
                return self.standing_load(i, f, t);
            }
            self.squads[i].work += TICK;
            if self.squads[i].work >= 5.0 {
                self.squads[i].work = 0.0;
                // Even the two bases out: half of what `from` has more of.
                let (a, b) = (&self.bases[f].stock, &self.bases[t].stock);
                let mut want = Stock::new(((a.scrap - b.scrap) / 2.0).max(0.0), ((a.fuel - b.fuel) / 2.0).max(0.0), ((a.ammo - b.ammo) / 2.0).max(0.0));
                for (k, n) in &a.parts {
                    let d = (n - b.count(k)) / 2;
                    if d > 0 {
                        want.parts.insert(k.clone(), d);
                    }
                }
                // For a player, one load to a base with a job is what that job wants, and no more.
                if self.sides[side as usize].ai.is_none() && self.asks(side, to).iter().any(|a| !a.met) {
                    want = self.standing_want(side, f, t);
                }
                // Fuel and shells go first: nobody ever lost a base for want of spare armour.
                self.squads[i].load(&mut self.bases[f].stock, &Stock::new(0.0, want.fuel, want.ammo));
                want.fuel = 0.0;
                want.ammo = 0.0;
                self.squads[i].load(&mut self.bases[f].stock, &want);
                if !self.squads[i].cargo().is_empty() {
                    self.squads[i].docked = None;
                } else {
                    let name = self.squads[i].name.clone();
                    self.tell(side, NoticeKind::Info, format!("{name} found nothing worth moving."), Some(p));
                    self.squads[i].task = Task::Dock { base: from };
                }
            }
        } else {
            self.squads[i].docked = None;
            if self.go(i, self.bases[t].pos, 5.0) {
                let short = |w: &War| w.asks(side, to).iter().any(|a| !a.met);
                let job = short(self) && (repeat || self.sides[side as usize].ai.is_none());
                self.unload(i, to);
                if job {
                    // Counted at once, before the ships in this dock drink from it.
                    self.mission_tick();
                }
                self.squads[i].work = 0.0;
                if repeat && job && !short(self) {
                    self.all_brought(side, to);
                }
                if !repeat && job && self.bases[t].dry {
                    self.squads[i].task = Task::Dock { base: from };
                } else if !repeat {
                    self.squads[i].docked = Some(to);
                    self.squads[i].task = Task::Dock { base: to };
                }
            }
        }
    }
    /// What the mission's jobs want at a base, met or not.
    pub(crate) fn asks(&self, side: u8, base: Id) -> Vec<Ask> {
        let have = |item: &str| self.base(base).map_or(0.0, |b| b.stock.item(item));
        let wanted = self.objectives.iter().filter(|o| side == 0 && matches!(o.state, GoalState::Open | GoalState::Done));
        wanted
            .filter_map(|o| match &o.goal {
                Goal::Supply { base: b, item, amount } if *b == base => Some(Ask { item: item.clone(), amount: *amount, met: o.state == GoalState::Done || have(item) >= *amount }),
                _ => None,
            })
            .collect()
    }
    /// How much of an item a standing order may take from a base. The rest is for its own ships, or for a job there.
    pub(crate) fn spare(&self, side: u8, base: Id, item: &str) -> f32 {
        let asked = self.asks(side, base).iter().filter(|a| a.item == item).map(|a| a.amount).fold(0.0, f32::max);
        self.base(base).map_or(0.0, |b| (b.stock.item(item) - asked.max(kept(item))).max(0.0))
    }
    /// The next load of "Keep bringing stock". What a job wants at `to` comes first and alone. With no job there it fills the tanks
    /// and magazines as far as the pumps would, and evens out scrap and parts.
    fn standing_want(&self, side: u8, f: usize, t: usize) -> Stock {
        let (from, to) = (&self.bases[f], &self.bases[t]);
        let (a, b) = (&from.stock, &to.stock);
        let asks = self.asks(side, to.id);
        let mut want = Stock::default();
        if asks.iter().any(|a| !a.met) {
            for ask in asks.iter().filter(|a| !a.met) {
                // A little over: ships in that dock go on drinking while the load is on its way. A town takes what it asked for.
                let n = (ask.amount + if to.dry { 1.0 } else { SPILL } - b.item(&ask.item)).min(self.spare(side, from.id, &ask.item)).max(0.0);
                match ask.item.as_str() {
                    "scrap" => want.scrap = n,
                    "fuel" => want.fuel = n,
                    "ammo" => want.ammo = n,
                    p => want.add_part(p, n as i32),
                }
            }
            return want;
        }
        let even = |item: &str| ((a.item(item) - b.item(item)) / 2.0).max(0.0);
        let fill = |item: &str, brim: f32| {
            let elsewhere = self.objectives.iter().any(|o| side == 0 && o.state == GoalState::Open && matches!(&o.goal, Goal::Supply { base, item: i, .. } if *base != to.id && i == item));
            let here = asks.iter().find(|a| a.item == item).map(|a| a.amount);
            let spare = self.spare(side, from.id, item);
            if self.asks(side, from.id).iter().any(|a| a.item == item) || here.is_some() {
                // Never below what a job wants here, nor above what one wanted there.
                (here.unwrap_or(brim) - b.item(item)).max(0.0).min(spare)
            } else if elsewhere {
                even(item)
            } else {
                even(item).max((brim - b.item(item)).min(spare))
            }
        };
        want.fuel = fill("fuel", BRIM.0);
        want.ammo = fill("ammo", BRIM.1);
        want.scrap = even("scrap");
        for (k, n) in &a.parts {
            let d = (n - b.count(k)) / 2;
            if d > 0 {
                want.parts.insert(k.clone(), d);
            }
        }
        want
    }
    /// In the dock at `f` with empty holds and a standing order to `t`: load and go, or wait and say why.
    fn standing_load(&mut self, i: usize, f: usize, t: usize) {
        let (side, from) = (self.squads[i].side, self.bases[f].id);
        let work = self.squads[i].work + TICK;
        // Waiting (`work` past `LOADING`), it looks again once a second.
        if work < LOADING || work > LOADING + TICK && self.ticks % 4 != 0 {
            self.squads[i].work = if work < LOADING { work } else { LOADING + 2.0 * TICK };
            return;
        }
        // Tanks first. A route that never stops would run them dry a little more each time.
        if self.squads[i].fuel < 0.6 && self.bases[f].stock.fuel > 5.0 {
            self.squads[i].work = LOADING - TICK;
            return;
        }
        let want = self.standing_want(side, f, t);
        let room = self.squads[i].cargo_room();
        // Hardly anything to carry is not worth the fuel of the trip, unless it is the last of what a job wants.
        let last = { let a = self.asks(side, self.bases[t].id); a.iter().any(|a| !a.met) && a.iter().filter(|a| !a.met).all(|a| want.item(&a.item) + self.bases[t].stock.item(&a.item) >= a.amount) };
        let go = last || !want.parts.is_empty() || want.weight() >= room * 0.25;
        for (key, text) in self.cannot_bring(i, f, t, go) {
            let t0 = self.t();
            if !self.sides[side as usize].notices.iter().any(|n| n.text.starts_with(&key) && t0 - n.t < 600.0) {
                let at = self.bases[f].pos;
                self.tell(side, NoticeKind::Warning, format!("{key}{text}"), Some(at));
            }
        }
        if !go {
            self.squads[i].work = LOADING + 2.0 * TICK;
            return;
        }
        self.squads[i].work = 0.0;
        self.squads[i].load(&mut self.bases[f].stock, &Stock::new(0.0, want.fuel, want.ammo));
        self.squads[i].load(&mut self.bases[f].stock, &Stock { fuel: 0.0, ammo: 0.0, ..want });
        self.squads[i].docked = if self.squads[i].cargo().is_empty() { Some(from) } else { None };
    }
    /// What a standing order cannot do (any more), and why: the beginning by which it is known again, and the rest.
    fn cannot_bring(&self, i: usize, f: usize, t: usize, goes: bool) -> Vec<(String, String)> {
        let side = self.squads[i].side;
        let (from, to, name) = (&self.bases[f], &self.bases[t], &self.squads[i].name);
        let open: Vec<Ask> = self.asks(side, to.id).into_iter().filter(|a| !a.met).collect();
        if open.is_empty() {
            if goes {
                return vec![];
            }
            let full = to.stock.fuel >= BRIM.0 * 0.9 && to.stock.ammo >= BRIM.1 * 0.9;
            let why = if full { "It has all the fuel and ammo this order brings.".to_string() } else { format!("{} has too little to spare.", from.name) };
            return vec![(format!("{name} has nothing to bring to {} now.", to.name), format!(" {why} It waits at {} and goes on when there is a load.", from.name))];
        }
        let mut out = vec![];
        for a in open {
            if goes && self.spare(side, from.id, &a.item) >= 25.0 {
                continue;
            }
            let mut better: Vec<&Base> = self.bases.iter().filter(|b| b.side == side && b.id != to.id && b.id != from.id && self.spare(side, b.id, &a.item) > 150.0).collect();
            better.sort_by(|x, y| self.spare(side, y.id, &a.item).total_cmp(&self.spare(side, x.id, &a.item)));
            let keeps = if from.dry { "It makes none.".to_string() } else { match self.asks(side, from.id).iter().find(|x| x.item == a.item) {
                Some(x) => format!("It needs {:.0} itself.", x.amount),
                None => format!("It keeps {:.0} for its own ships.", kept(&a.item)),
            } };
            let next = match better.first() {
                Some(b) => format!("{} has some: bring it from there.", b.name),
                None if !from.dry => "No other base has any over. The next load goes when there is enough of it.".into(),
                None => "No other base has any over.".into(),
            };
            out.push((format!("{} has no more {} to spare for {}.", from.name, a.item, to.name), format!(" {keeps} {next}")));
        }
        out
    }
    /// The jobs at a base have what they wanted: whoever was bringing it is free again.
    fn all_brought(&mut self, side: u8, to: Id) {
        let dry = self.base(to).is_some_and(|b| b.dry);
        let mut free = vec![];
        for q in self.squads.iter_mut().filter(|q| q.side == side) {
            if let Task::Haul { from, to: x, repeat: true } = q.task {
                if x == to {
                    // A load on its way still arrives. A town keeps what it was sent: nobody fills up there.
                    q.task = Task::Dock { base: if q.cargo().is_empty() && (q.docked == Some(from) || dry) { from } else { to } };
                    q.work = 0.0;
                    free.push(q.name.clone());
                }
            }
        }
        let Some((name, at)) = self.base(to).map(|b| (b.name.clone(), b.pos)) else { return };
        let who = match free.as_slice() {
            [] => return,
            [a] => format!("{a} is"),
            [a @ .., b] => format!("{} and {b} are", a.join(", ")),
        };
        self.tell(side, NoticeKind::Good, format!("{name} has everything it was waiting for. {who} free for other work."), Some(at));
    }
    /// Holding a standing order that has nothing to carry just now.
    pub(crate) fn stalled(&self, q: &Squad) -> bool {
        matches!(q.task, Task::Haul { from, repeat: true, .. } if q.docked == Some(from)) && q.work > LOADING && q.cargo().is_empty()
    }
    fn drones_tick(&mut self) {
        for d in &mut self.drones {
            let l = d.pos.dist(d.to);
            if l > 0.1 {
                d.pos = d.pos + (d.to - d.pos) * ((12.0 * TICK).min(l) / l);
            }
            d.life -= TICK;
        }
        self.drones.retain(|d| d.life > 0.0);
    }
    /// The first hostile squad through a minefield sets off everything near it.
    fn mines_tick(&mut self) {
        if self.mines.is_empty() {
            return;
        }
        for i in 0..self.squads.len() {
            let (side, pos, still) = (self.squads[i].side, self.squads[i].pos, self.squads[i].still);
            if still > 0.0 || self.squads[i].docked.is_some() || !self.mines.iter().any(|m| m.side != side && m.pos.dist(pos) < 9.0) {
                continue;
            }
            let n = self.mines.iter().filter(|m| m.side != side && m.pos.dist(pos) < 20.0).count();
            self.mines.retain(|m| m.side == side || m.pos.dist(pos) >= 20.0);
            for _ in 0..n {
                let k = self.rng.below(self.squads[i].ships.len());
                let r = self.rng.unit();
                let s = &mut self.squads[i].ships[k];
                // Mines cripple; they never finish a ship off.
                let hit = 45.0 / s.design.hull().map_or(100.0, |h| h.strength);
                s.condition.hull = (s.condition.hull - hit).max(0.08);
                if !s.condition.mounts.is_empty() {
                    let m = ((r * s.condition.mounts.len() as f32) as usize).min(s.condition.mounts.len() - 1);
                    s.condition.mounts[m] = (s.condition.mounts[m] - 0.6).max(0.0);
                }
            }
            self.squads[i].refresh();
            let name = self.squads[i].name.clone();
            self.tell(side, NoticeKind::Warning, format!("{name} ran into {n} {}.", if n == 1 { "mine" } else { "mines" }), Some(pos));
            self.tell(1 - side, NoticeKind::Good, format!("Something ran into your mines. {n} went off."), Some(pos));
        }
    }
}
/// Plain name for an unlock key.
pub fn unlock_name(key: &str) -> String {
    let c = catalog();
    if let Some(h) = c.hulls.iter().find(|h| h.unlock.as_deref() == Some(key)) {
        return format!("the {} {}", h.name, class_word(h.class));
    }
    let i = c.inside.iter().find(|p| p.unlock.as_deref() == Some(key)).map(|p| p.name.clone());
    let o = c.outside.iter().find(|p| p.unlock.as_deref() == Some(key)).map(|p| p.name.clone());
    i.or(o).unwrap_or_else(|| key.into())
}
