//! Runs a mission's script: objectives, triggers, talk, choices.
use super::*;

impl War {
    fn key(&self, k: &str) -> Id {
        self.keys.get(k).copied().unwrap_or(0)
    }
    fn goal_of(&self, g: &GoalSpec) -> Goal {
        match g {
            GoalSpec::None => Goal::None,
            GoalSpec::Reach { at, r, squad } => Goal::Reach { at: p3(*at), r: *r, squad: squad.as_ref().map(|s| self.key(s)) },
            GoalSpec::Capture { base } => Goal::Capture { base: self.key(base) },
            GoalSpec::Destroy { squad } => Goal::Destroy { squad: self.key(squad) },
            GoalSpec::Salvage { n, .. } => Goal::Salvage { n: *n },
            GoalSpec::Escort { squad } => Goal::Escort { squad: self.key(squad) },
            GoalSpec::Hold { base } => Goal::Hold { base: self.key(base) },
            GoalSpec::Build { class } => Goal::Build { class: class.clone() },
            GoalSpec::Supply { base, item, amount } => Goal::Supply { base: self.key(base), item: item.clone(), amount: *amount },
            GoalSpec::FeedGuns => Goal::FeedGuns,
            GoalSpec::Ambush { at } => Goal::Ambush { at: p3(*at) },
            GoalSpec::Fetch { wreck } => Goal::Fetch { wreck: self.key(wreck) },
        }
    }
    pub(crate) fn start_objectives(&mut self) {
        self.objectives = self
            .spec
            .objectives
            .iter()
            .map(|o| Objective {
                id: o.id.clone(), text: o.text.clone(), hint: o.hint.clone(), main: o.main, state: if o.shown { GoalState::Open } else { GoalState::Hidden },
                count: (0.0, 0.0), goal: Goal::None, at: None,
            })
            .collect();
    }
    /// Keeps markers and counts true.
    fn track(&mut self) {
        for i in 0..self.objectives.len() {
            if self.objectives[i].state != GoalState::Open {
                continue;
            }
            // Squads may arrive after the objective is written down, so names are looked up afresh.
            let goal = self.goal_of(&self.spec.objectives[i].goal);
            let base = |w: &War, id: Id| w.base(id).map(|b| b.pos);
            let (at, count) = match &goal {
                Goal::Reach { at, .. } | Goal::Ambush { at } => (Some(*at), (0.0, 0.0)),
                Goal::Capture { base: b } | Goal::Hold { base: b } => (base(self, *b), (0.0, 0.0)),
                // An enemy is marked where it was last seen, not where it is.
                Goal::Destroy { squad } => (self.sides[0].ghosts.get(squad).map(|g| g.pos), (0.0, 0.0)),
                Goal::Fetch { wreck } => (self.sides[0].wreck_seen.get(wreck).map(|w| w.pos), (0.0, 0.0)),
                Goal::Escort { squad } => (self.squad(*squad).map(|q| q.pos), (0.0, 0.0)),
                Goal::Salvage { n } => match &self.spec.objectives[i].goal {
                    GoalSpec::Salvage { from, .. } if !from.is_empty() => {
                        let done = self.stripped[0].iter().filter(|x| from.contains(x)).count();
                        (self.sides[0].wreck_seen.values().find(|w| from.contains(&w.name)).map(|w| w.pos), (done as f32, *n as f32))
                    }
                    _ => (None, (self.sides[0].tally.salvaged as f32, *n as f32)),
                },
                Goal::Supply { base: b, item, amount } => (base(self, *b), (self.base(*b).map_or(0.0, |b| b.stock.item(item)).min(*amount), *amount)),
                _ => (None, (0.0, 0.0)),
            };
            let o = &mut self.objectives[i];
            o.goal = goal;
            o.at = at;
            o.count = count;
        }
    }
    fn holds(&self, c: &Cond) -> bool {
        let side = |s: u8| &self.sides[(s as usize).min(1)];
        match c {
            Cond::Time { s } => self.t() >= *s,
            Cond::After { trigger, s } => self.fired.get(trigger).is_some_and(|t| self.t() - t >= *s),
            Cond::Reach { at, r, side, squad } => {
                let id = squad.as_ref().map(|k| self.key(k));
                self.squads.iter().any(|q| id.map_or(q.side == *side, |i| q.id == i) && (id.is_some() || q.armed()) && v3(q.pos.x - at[0], 0.0, q.pos.z - at[2]).len() <= *r)
            }
            Cond::Seen { what, side: s } => {
                let id = self.key(what);
                side(*s).ghosts.get(&id).is_some_and(|g| g.now) || side(*s).base_seen.get(&id).is_some_and(|b| b.now)
            }
            Cond::BattlesWon { side: s, n } => side(*s).tally.won >= *n,
            Cond::BattlesFought { n } => self.sides[0].tally.fought >= *n,
            Cond::Held { base, side } => self.base(self.key(base)).is_some_and(|b| b.side == *side),
            Cond::Bases { side, n } => self.bases.iter().filter(|b| b.side == *side && b.kind != BaseKind::Lifeboat).count() as u32 >= *n,
            Cond::Open { base } => self.base(self.key(base)).is_some_and(|b| b.open()),
            Cond::Lost { squad } => self.keys.get(squad).is_some_and(|id| self.squad(*id).is_none()),
            Cond::Met { squad } => self.keys.get(squad).is_some_and(|id| self.squad(*id).map_or(true, |q| q.ships.iter().any(|s| s.battles > 0))),
            Cond::ShipLost { squad, ship } => self.keys.get(squad).is_some_and(|id| self.squad(*id).map_or(true, |q| q.ships.iter().all(|s| s.name != *ship))),
            Cond::Docked { squad, base } => self.squad(self.key(squad)).is_some_and(|q| q.docked == Some(self.key(base))),
            Cond::Stock { side, item, n } => self.bases.iter().filter(|b| b.side == *side).map(|b| b.stock.item(item)).sum::<f32>() >= *n,
            Cond::BaseStock { base, item, n } => self.base(self.key(base)).is_some_and(|b| b.stock.item(item) >= *n),
            Cond::Salvaged { side: s, n } => side(*s).tally.salvaged >= *n,
            Cond::Fetched { wreck, side } => self.fetched.get(&self.key(wreck)) == Some(side),
            Cond::Stripped { from, side } => self.stripped[(*side as usize).min(1)].iter().any(|x| from.contains(x)),
            Cond::Built { side: s, class, n } => {
                let b = &side(*s).tally.built;
                (if class == "any" { b.values().sum() } else { b.get(class).copied().unwrap_or(0) }) >= *n
            }
            Cond::Kills { side: s, n } => side(*s).tally.kills >= *n,
            Cond::GunsFed { squad } => self.squad(self.key(squad)).is_some_and(|q| {
                q.ships.iter().all(|s| {
                    let c = s.design.check();
                    c.stats.ammo_fed > 0.0 && c.problems.iter().all(|p| p.code != "unfed")
                })
            }),
            Cond::Chose { choice, option } => self.chosen.get(choice) == Some(option),
            Cond::Flag { flag, n } => self.flags.get(flag).copied().unwrap_or(0) >= *n,
            Cond::Objective { id } => self.objectives.iter().any(|o| o.id == *id && o.state == GoalState::Done),
            Cond::Not { of } => !self.holds(of),
            Cond::Any { of } => of.iter().any(|c| self.holds(c)),
        }
    }
    pub(crate) fn mission_tick(&mut self) {
        if self.spec.triggers.is_empty() && self.objectives.is_empty() {
            return;
        }
        for i in 0..self.spec.triggers.len() {
            if self.status != Status::Running || self.fired.contains_key(&self.spec.triggers[i].id) {
                continue;
            }
            if self.spec.triggers[i].when.iter().all(|c| self.holds(c)) {
                let t = self.spec.triggers[i].clone();
                self.fired.insert(t.id, self.t());
                for a in t.then {
                    self.act(a);
                }
            }
        }
        self.own_up();
        if self.clock.as_ref().is_some_and(|c| self.t() > c.1) {
            self.clock = None;
        }
        self.track();
    }
    fn fill_in(&self, text: String) -> String {
        let of = |k: &str, none: &str| self.notes.get(k).cloned().unwrap_or_else(|| none.into());
        text.replace("{copy}", &of("copy", "This is your Stubborn, near enough. I tidied the wiring."))
            .replace("{lead}", &of("lead", "Stubborn, corrected"))
            .replace("{counter}", &of("counter", "You draw what you know, so this one is drawn for what you know."))
    }
    /// When a copy built by Ember comes close enough to be recognised, somebody says whose drawing it was.
    fn own_up(&mut self) {
        let t = self.t();
        if self.told.last().is_some_and(|x| t - x.1 < 75.0) {
            return;
        }
        let Some(ai) = &self.sides[1].ai else { return };
        if ai.notes.is_empty() {
            return;
        }
        let near = |id: &Id| self.sides[0].ghosts.get(id).is_some_and(|g| g.now && g.close);
        let found = self.squads.iter().filter(|q| q.side == 1 && near(&q.id)).flat_map(|q| &q.ships).find_map(|s| ai.notes.iter().find(|n| n.0 == s.sum.key && !self.told.iter().any(|x| x.0 == n.0)).cloned());
        let Some((key, why)) = found else { return };
        self.told.push((key, t));
        let gone = self.flags.get("cut").copied().unwrap_or(0) > 0;
        let (who, text) = if gone {
            ("sefa", why.replacen("This is your", "That one's your", 1).replace("The Foreman", "Somebody"))
        } else {
            ("foreman", in_first_person(&why))
        };
        let id = self.id();
        self.story.push(Line { id, t, who: who.into(), text });
    }
    pub(super) fn act(&mut self, a: Act) {
        let t = self.t();
        match a {
            Act::Say { who, text, only_if } => {
                if !belongs(&only_if, &self.flags) {
                    return;
                }
                let text = self.fill_in(text);
                let id = self.id();
                self.story.push(Line { id, t, who, text });
            }
            Act::Goal { id, state } => {
                if let Some(o) = self.objectives.iter_mut().find(|o| o.id == id) {
                    // Once settled, a job stays settled.
                    if matches!(o.state, GoalState::Hidden | GoalState::Open) && o.state != state {
                        o.state = state;
                        let text = match state {
                            GoalState::Open => format!("New job: {}", o.text),
                            GoalState::Done => format!("Done: {}", o.text),
                            GoalState::Failed => format!("No longer possible: {}", o.text),
                            GoalState::Hidden => return,
                        };
                        let kind = if state == GoalState::Failed { NoticeKind::Warning } else if state == GoalState::Done { NoticeKind::Good } else { NoticeKind::Info };
                        self.tell(0, kind, text, None);
                    }
                }
            }
            Act::Arrive { squad } => {
                if !self.keys.contains_key(&squad) {
                    if let Some(q) = self.spec.squads.iter().find(|q| q.key == squad).cloned() {
                        self.bring_in(&q);
                    }
                }
            }
            Act::Order { squad, task } => {
                let task = self.task_of(&task);
                if let Some(i) = self.squad_ix(self.key(&squad)) {
                    self.set_task(i, task);
                }
            }
            Act::Release { squad } => {
                if let Some(i) = self.squad_ix(self.key(&squad)) {
                    self.squads[i].locked = false;
                }
            }
            Act::Give { base, stock } => {
                if let Some(i) = self.base_ix(self.key(&base)) {
                    let s = &mut self.bases[i].stock;
                    s.add(&stock.stock());
                    s.scrap = s.scrap.max(0.0);
                    s.fuel = s.fuel.max(0.0);
                    s.ammo = s.ammo.max(0.0);
                }
            }
            Act::Weaken { base, walls, flow, stays } => {
                if let Some(i) = self.base_ix(self.key(&base)) {
                    if stays {
                        self.bases[i].gone = self.bases[i].gone.max(1.0 - walls.clamp(0.0, 1.0));
                    }
                    self.bases[i].walls = self.bases[i].walls.min(walls.clamp(0.0, 1.0));
                    if let Some(f) = flow {
                        self.bases[i].flow = f.max(0.0);
                    }
                }
            }
            Act::Cut { side, flow } => {
                let s = &mut self.sides[(side as usize).min(1)];
                s.cut = s.cut.max(1.0 - flow.clamp(0.0, 1.0));
            }
            Act::NoBuilding { side } => {
                if let Some(a) = &mut self.sides[(side as usize).min(1)].ai {
                    a.spec.no_building = true;
                }
            }
            Act::NoSalvage { side } => {
                if let Some(a) = &mut self.sides[(side as usize).min(1)].ai {
                    a.spec.no_salvage = true;
                }
            }
            Act::Unlock { key } => {
                let at = self.sides[0].home;
                self.unlock(0, &key, at);
            }
            Act::Computer { part, traits } => self.sides[0].computers.push((part, traits)),
            Act::Ask { choice } => self.choice = self.spec.choices.iter().find(|c| c.id == choice).cloned(),
            Act::Flag { flag, n } => *self.flags.entry(flag).or_insert(0) += n,
            Act::Reveal { at, r } => {
                let (cw, ch) = (self.spec.size[0] / FOG_W as f32, self.spec.size[1] / FOG_H as f32);
                for z in 0..FOG_H {
                    for x in 0..FOG_W {
                        if v3((x as f32 + 0.5) * cw - at[0], 0.0, (z as f32 + 0.5) * ch - at[2]).len() <= r {
                            self.sides[0].explored[z * FOG_W + x] = 1;
                        }
                    }
                }
                let near = |p: V3| v3(p.x - at[0], 0.0, p.z - at[2]).len() <= r;
                for b in self.bases.iter().filter(|b| b.side != 0 && near(b.pos)) {
                    let guns = b.guns.iter().filter(|g| **g > 0.05).count() as u32;
                    self.sides[0].base_seen.entry(b.id).or_insert(BaseSeen { name: b.name.clone(), kind: b.kind, side: b.side, walls: b.walls, guns, guards: 0, t, now: false });
                }
                for w in self.wrecks.iter().filter(|w| near(w.pos)) {
                    self.sides[0].wreck_seen.insert(w.id, wreck_card(w));
                }
            }
            Act::Spot { squad } => {
                if let Some(q) = self.squad(self.key(&squad)).filter(|q| q.side == 1) {
                    let (id, g) = (q.id, Ghost { pos: q.pos, heading: q.heading, speed: q.speed, t, now: false, close: true, name: q.name.clone(), count: q.ships.len() as u32, ships: q.ships.iter().map(fog::ghost_ship).collect() });
                    let g = match self.sides[0].ghosts.get(&id) {
                        Some(old) => Ghost { now: old.now, ..g },
                        None => g,
                    };
                    self.sides[0].ghosts.insert(id, g);
                }
            }
            Act::Notice { text } => self.tell(0, NoticeKind::Info, text, None),
            Act::Clock { text, s, .. } => self.clock = if s > 0.0 { Some((text, t + s)) } else { None },
            Act::Stance { side, stance } => {
                if let Some(a) = &mut self.sides[(side as usize).min(1)].ai {
                    a.spec.stance = stance;
                }
            }
            Act::Copies { side, on } => {
                if let Some(a) = &mut self.sides[(side as usize).min(1)].ai {
                    a.spec.foreman = on;
                }
            }
            Act::Hand { base, side } => {
                if let Some(i) = self.base_ix(self.key(&base)) {
                    self.hand_over(i, side.min(2));
                }
            }
            Act::Win => {
                for o in self.objectives.iter_mut().filter(|o| o.state == GoalState::Open && !o.main) {
                    o.state = GoalState::Failed;
                }
                self.status = Status::Won;
                for k in self.spec.rewards.clone() {
                    let at = self.sides[0].home;
                    self.unlock(0, &k, at);
                }
            }
            Act::Lose { text } => {
                self.status = Status::Lost;
                self.why = text;
            }
        }
    }
}
/// The Foreman reading its own note aloud.
pub(crate) fn in_first_person(why: &str) -> String {
    why.replace("The Foreman", "I")
}
