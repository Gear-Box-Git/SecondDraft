//! Where the map meets the battle: who fights, what they bring, and what is left afterwards.
use super::*;
use crate::battle::{BaseSetup, Record, Setup, ShipSetup, ShipState, Side, Verdict, RULES_VERSION};

/// The latest battle, and the map as it was before it.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct LastBattle {
    pub id: Id,
    /// Map time.
    pub t: f32,
    pub before: Box<War>,
    pub hash: u64,
    /// Redraft was already used on it.
    pub redone: bool,
    /// The map has not moved since, so the player may still withdraw while watching.
    pub open: bool,
}

/// What a dead or broken-up ship leaves: stores and parts that still work, scrap from the hull, and the main computer if it lived.
pub(crate) fn parts_of(s: &Ship, hull_share: f32) -> (Stock, Option<(String, Vec<Trait>)>) {
    let c = catalog();
    let mut st = Stock { scrap: s.design.hull().map_or(0.0, |h| h.cost.scrap as f32) * hull_share, ..Default::default() };
    let main = s.design.best_computer(|i| s.condition.rooms.get(i).map_or(true, |r| *r > 0.0));
    let mut computer = None;
    for (i, p) in s.design.inside.iter().enumerate() {
        let left = s.condition.rooms.get(i).copied().unwrap_or(1.0);
        let Some(k) = c.inside(&p.part) else { continue };
        if left > 0.35 {
            match k.kind {
                InsideKind::Ammo => st.ammo += k.output * s.condition.ammo,
                InsideKind::Fuel => st.fuel += k.output * s.condition.fuel,
                _ => {}
            }
            if Some(i) == main {
                computer = Some((p.part.clone(), s.traits.clone()));
            } else {
                st.add_part(&p.part, 1);
            }
        } else {
            st.scrap += k.scrap as f32 * 0.25;
        }
    }
    for (i, o) in s.design.outside.iter().enumerate() {
        let left = s.condition.mounts.get(i).copied().unwrap_or(1.0);
        if left > 0.35 {
            st.add_part(&o.part, 1);
        } else {
            st.scrap += part_scrap(&o.part) * 0.25;
        }
    }
    (st, computer)
}

impl War {
    pub fn pending(&self) -> Option<PendingBattle> {
        self.pending.clone()
    }
    /// An escort close by takes the fight in place of the squad it guards.
    fn guard_of(&self, i: usize) -> usize {
        let q = &self.squads[i];
        self.squads
            .iter()
            .position(|e| {
                e.side == q.side && e.docked.is_none() && e.safe_until <= self.t() && e.armed() && matches!(e.task, Task::Escort { squad } if squad == q.id) && e.pos.dist(q.pos) < 25.0
            })
            .unwrap_or(i)
    }
    /// Starts at most one battle a tick: the lowest ids first, so it never depends on luck.
    pub(crate) fn contacts(&mut self) {
        if self.pending.is_some() {
            return;
        }
        let t = self.t();
        let n = self.squads.len();
        for i in 0..n {
            let a = &self.squads[i];
            if a.docked.is_some() || a.safe_until > t || a.ships.is_empty() {
                continue;
            }
            if let Task::Raid { base } = a.task {
                if let Some(b) = self.base_ix(base).filter(|b| self.bases[*b].side != a.side && self.bases[*b].pos.dist(a.pos) <= CONTACT) {
                    let guards = self.squads.iter().any(|q| q.docked == Some(base) && q.side != a.side && q.safe_until <= t);
                    if self.bases[b].kind == BaseKind::Lifeboat {
                        self.squads[i].task = Task::Idle;
                        continue;
                    }
                    if self.bases[b].open() && !guards {
                        self.squads[i].task = Task::Idle;
                        let (s, p, name) = (self.squads[i].side, self.squads[i].pos, self.bases[b].name.clone());
                        self.tell(s, NoticeKind::Info, format!("{name} has nothing left to fight with. Bring a hauler to take it."), Some(p));
                        continue;
                    }
                    self.begin_raid(i, b);
                    return;
                }
            }
            for j in i + 1..n {
                let (a, b) = (&self.squads[i], &self.squads[j]);
                if b.side == a.side || b.docked.is_some() || b.safe_until > t || b.ships.is_empty() || !(a.armed() || b.armed()) {
                    continue;
                }
                let d = a.pos.dist(b.pos);
                let waits = |x: &Squad, y: &Squad| x.task == Task::Ambush && x.still >= 3.0 && d < STRIKE && x.armed() && self.env_at(x.pos) != Env::Clear && !self.sees(y.side, x);
                let trap = if waits(a, b) { Some(i) } else if waits(b, a) { Some(j) } else { None };
                if d < CONTACT || trap.is_some() {
                    let (x, y) = (if trap == Some(i) { i } else { self.guard_of(i) }, if trap == Some(j) { j } else { self.guard_of(j) });
                    let trap = trap.map(|k| if k == i { x } else { y });
                    self.begin_pair(x, y, trap);
                    return;
                }
            }
        }
    }
    fn begin_pair(&mut self, x: usize, y: usize, ambush: Option<usize>) {
        let (a, b) = if self.squads[x].side == 0 { (x, y) } else { (y, x) };
        let am = ambush.map(|k| if k == a { 0u8 } else { 1u8 });
        self.make_pending([vec![a], vec![b]], [0, 1], None, am);
    }
    fn begin_raid(&mut self, attacker: usize, b: usize) {
        let (bid, side) = (self.bases[b].id, self.squads[attacker].side);
        let t = self.t();
        let guards: Vec<usize> = (0..self.squads.len()).filter(|k| self.squads[*k].docked == Some(bid) && self.squads[*k].side != side && self.squads[*k].safe_until <= t).collect();
        self.make_pending([vec![attacker], guards], [side, self.bases[b].side], Some(b), None);
    }
    fn make_pending(&mut self, squads: [Vec<usize>; 2], sides: [u8; 2], base: Option<usize>, ambush: Option<u8>) {
        let at = base.map_or(self.squads[squads[0][0]].pos, |b| self.bases[b].pos);
        let make = |w: &War, k: usize| -> Side {
            // Defenders may be several docked squads; the best six come out.
            let mut ships: Vec<&Ship> = squads[k].iter().flat_map(|i| &w.squads[*i].ships).collect();
            if ships.len() > SQUAD_SIZE {
                ships.sort_by(|a, b| b.worth().total_cmp(&a.worth()));
                ships.truncate(SQUAD_SIZE);
            }
            let faction = if sides[k] < 2 { w.sides[sides[k] as usize].faction } else if w.sides[sides[1 - k] as usize].faction == Faction::Halyard { Faction::Ember } else { Faction::Halyard };
            Side {
                faction,
                name: squads[k].first().map(|i| w.squads[*i].name.clone()).or(base.map(|b| w.bases[b].name.clone())).unwrap_or_default(),
                ships: ships.iter().map(|s| ShipSetup { id: s.id, name: s.name.clone(), design: s.design.clone(), condition: Some(s.condition.clone()), traits: s.traits.clone() }).collect(),
            }
        };
        let two = [make(self, 0), make(self, 1)];
        let id = self.id();
        let setup = Setup {
            rules: RULES_VERSION,
            seed: self.rng.next_u64(),
            env: self.env_at(at),
            sides: two,
            ambush,
            base: base.map(|b| {
                let b = &self.bases[b];
                BaseSetup { name: b.name.clone(), walls: b.walls, guns: b.guns.clone(), tier: b.kind.tier() }
            }),
            withdraw: vec![],
        };
        let ids = squads.map(|v| v.iter().map(|i| self.squads[*i].id).collect());
        let base = base.map(|b| self.bases[b].id);
        self.pending = Some(PendingBattle { id, setup, sides, squads: ids, base, at, redone: false });
    }

    /// Applies a battle's result. Call it before showing anything, then save: from then on the result counts.
    ///
    /// While the map has not moved, the same battle may be handed in again with a withdrawal added for side 0:
    /// the player pulled out while watching.
    pub fn resolve(&mut self, battle_id: Id, r: &Record) -> Result<(), String> {
        let mut redone = false;
        if self.pending.is_none() {
            let l = self.last.as_ref().filter(|l| l.id == battle_id && l.open).ok_or("That battle is already settled.")?;
            let was = l.before.pending.as_ref().unwrap();
            let me = was.sides.iter().position(|s| *s == 0).unwrap_or(0) as u8;
            let same = Setup { withdraw: vec![], ..r.setup.clone() } == was.setup;
            if !same || r.setup.withdraw.len() != 1 || r.setup.withdraw[0].side != me {
                return Err("That battle is already settled.".into());
            }
            redone = l.redone;
            let before = l.before.clone();
            self.go_back(*before);
        }
        let p = self.pending.clone().filter(|p| p.id == battle_id).ok_or("That battle is already settled.")?;
        if (Setup { withdraw: vec![], ..r.setup.clone() }) != p.setup {
            return Err("That is the result of a different battle.".into());
        }
        let mut before = self.clone();
        before.last = None;
        self.last = Some(LastBattle { id: p.id, t: self.t(), before: Box::new(before), hash: r.hash, redone: redone || p.redone, open: true });
        self.pending = None;
        self.apply(&p, r);
        // The mission looks at the result at once, so that a decisive battle is felt as one.
        self.look();
        self.mission_tick();
        Ok(())
    }
    /// Plays the waiting battle and applies it. For wars with nobody watching.
    pub fn autoplay(&mut self) -> Option<Record> {
        self.autoplay_with(draw::run)
    }
    pub(crate) fn autoplay_with(&mut self, run: fn(&Setup) -> Record) -> Option<Record> {
        let p = self.pending()?;
        let r = run(&p.setup);
        self.resolve(p.id, &r).ok()?;
        Some(r)
    }
    /// Can `side` take the last battle again?
    pub fn can_redraft(&self, side: u8) -> Result<(), String> {
        let l = self.last.as_ref().ok_or("There is no battle to redraft.")?;
        if self.sides[side as usize].ai.is_some() {
            return Err("Only a player can redraft.".into());
        }
        if self.sides[side as usize].tokens == 0 {
            return Err("There are no Redraft tokens left on this mission.".into());
        }
        if l.redone {
            return Err("This battle has already been redrafted once.".into());
        }
        if self.pending.is_some() || self.t() - l.t > 20.0 {
            return Err("Too much has happened since that battle.".into());
        }
        Ok(())
    }
    /// Spends a token: the map goes back to the moment before the battle, which will be fought afresh.
    pub(crate) fn redraft(&mut self, side: u8, battle: Id) -> Result<(), String> {
        self.can_redraft(side)?;
        let l = self.last.as_ref().unwrap();
        if l.id != battle {
            return Err("That battle can no longer be redrafted.".into());
        }
        let before = l.before.clone();
        self.go_back(*before);
        self.sides[side as usize].tokens -= 1;
        let seed = self.rng.next_u64();
        let p = self.pending.as_mut().unwrap();
        p.redone = true;
        p.setup.seed = seed;
        Ok(())
    }

    /// Back to an earlier map. Ids still only go up, or the screen would take new messages for old ones.
    fn go_back(&mut self, before: War) {
        let next = self.next_id;
        *self = before;
        self.next_id = self.next_id.max(next);
    }
    fn apply(&mut self, p: &PendingBattle, r: &Record) {
        let t = self.t();
        let winner: Option<u8> = match r.outcome.verdict {
            Verdict::Side0 => Some(p.sides[0]),
            Verdict::Side1 => Some(p.sides[1]),
            Verdict::Draw => None,
        };
        let fled = |s: usize| r.setup.withdraw.iter().any(|w| w.side as usize == s);
        // What each side saw of the other.
        for k in 0..2 {
            let me = p.sides[1 - k];
            if me > 1 {
                continue;
            }
            for s in &p.setup.sides[k].ships {
                let kills = r.outcome.ships.iter().find(|x| x.id == s.id).map_or(0, |x| x.kills);
                let known = &mut self.sides[me as usize].known;
                match known.iter_mut().find(|n| n.design == s.design) {
                    Some(n) => {
                        n.met += 1;
                        n.kills += kills;
                        n.last = t;
                    }
                    None => known.push(Known { design: s.design.clone(), met: 1, kills, salvaged: false, last: t }),
                }
                if known.len() > 40 {
                    let old = (0..known.len()).min_by(|a, b| known[*a].last.total_cmp(&known[*b].last)).unwrap();
                    known.remove(old);
                }
            }
        }
        let mut lost = [0u32; 2];
        let mut kills = [0u32; 2];
        for x in &r.outcome.ships {
            let k = (x.side as usize).min(1);
            let Some((qi, si)) = self.squads.iter().enumerate().find_map(|(i, q)| q.ships.iter().position(|s| s.id == x.id).map(|j| (i, j))) else { continue };
            // A ship left drifting on a field its side has lost belongs to whoever tows it.
            let beaten = winner.is_some() && winner != Some(p.sides[k]);
            let gone = x.state == ShipState::Wreck || x.condition.hull <= 0.0 || (x.state == ShipState::Drifting && beaten);
            let s = &mut self.squads[qi].ships[si];
            let (nr, nm) = (s.design.inside.len(), s.design.outside.len());
            s.condition = x.condition.clone();
            s.condition.rooms.resize(nr, 1.0);
            s.condition.mounts.resize(nm, 1.0);
            for v in [&mut s.condition.hull, &mut s.condition.fuel, &mut s.condition.ammo].into_iter().chain(s.condition.rooms.iter_mut()).chain(s.condition.mounts.iter_mut()) {
                *v = if v.is_finite() { v.clamp(0.0, 1.0) } else { 0.0 };
            }
            s.battles += 1;
            s.kills += x.kills;
            if !gone {
                if let Some(e) = x.earned.filter(|e| s.traits.len() < 2 && !s.traits.contains(e)) {
                    s.traits.push(e);
                    let (side, text) = (self.squads[qi].side, format!("{} has learned something: {}.", self.squads[qi].ships[si].name, trait_name(e)));
                    self.tell(side, NoticeKind::Good, text, Some(p.at));
                }
                continue;
            }
            lost[k] += 1;
            kills[1 - k] += 1;
            let s = self.squads[qi].ships.remove(si);
            let (mut stock, computer) = parts_of(&s, 0.35);
            stock.add(&s.cargo);
            // Tugs know better than to pile wrecks on one spot.
            let a = self.rng.range(0.0, 2.0 * crate::math::PI);
            let d = self.rng.range(4.0, 11.0);
            let mut pos = p.at + v3(crate::math::cos(a) * d, 0.0, crate::math::sin(a) * d);
            pos = self.clamp(pos);
            let id = self.id();
            let w = Wreck { id, pos, name: s.name.clone(), from_side: p.sides[k], stock, computer, blueprint: Some(s.design) };
            for s in &mut self.sides {
                s.wreck_seen.insert(id, wreck_card(&w));
            }
            self.wrecks.push(w);
        }
        if let (Some(b), Some(res)) = (p.base.and_then(|b| self.base_ix(b)), &r.outcome.base) {
            let b = &mut self.bases[b];
            b.walls = if res.walls.is_finite() { res.walls.clamp(0.0, 1.0) } else { 0.0 };
            for (g, n) in b.guns.iter_mut().zip(&res.guns) {
                *g = if n.is_finite() { n.clamp(0.0, 1.0) } else { 0.0 };
            }
            b.raided = t;
            if b.open() {
                b.walls = 0.0;
                b.guns.iter_mut().for_each(|g| *g = 0.0);
                let (name, pos, side, by) = (b.name.clone(), b.pos, b.side, p.sides[0]);
                self.tell(by, NoticeKind::Good, format!("The walls of {name} are down. A hauler can take it now."), Some(pos));
                self.tell(side, NoticeKind::Warning, format!("The walls of {name} are down."), Some(pos));
            }
        }
        for k in 0..2 {
            let side = p.sides[k];
            if side > 1 {
                continue;
            }
            let won = winner == Some(side);
            let beaten = winner.is_some() && !won;
            let tally = &mut self.sides[side as usize].tally;
            tally.fought += 1;
            tally.won += won as u32;
            tally.lost_battles += beaten as u32;
            tally.ships_lost += lost[k];
            tally.kills += kills[k];
            for id in &p.squads[k] {
                let Some(i) = self.squad_ix(*id) else { continue };
                if self.squads[i].ships.is_empty() {
                    continue;
                }
                self.squads[i].refresh();
                self.squads[i].safe_until = t + if won { SAFE.0 } else { SAFE.1 };
                self.squads[i].still = 0.0;
                if self.squads[i].docked.is_some() {
                    continue;
                }
                let locked = self.squads[i].locked;
                let raiding = p.base.is_some();
                if beaten || fled(k) || (winner.is_none() && !raiding) {
                    let back = self.nearest_base(side, p.at).map(|b| (b.id, b.pos));
                    let to = back.map_or(self.sides[side as usize].home, |b| b.1);
                    let d = to.dist(p.at).max(0.1);
                    let step = (if beaten || fled(k) { 34.0f32 } else { 18.0 }).min(d);
                    let away = p.at + (to - p.at) * (step / d);
                    self.squads[i].pos = self.clamp(away);
                    if !locked {
                        self.squads[i].task = if beaten || fled(k) { back.map_or(Task::Idle, |b| Task::Dock { base: b.0 }) } else { Task::Idle };
                    }
                }
            }
            let who = p.setup.sides[k].name.clone();
            let ships = |n: u32| format!("{n} {}", if n == 1 { "ship" } else { "ships" });
            let head = if won { format!("{who} won") } else if beaten { format!("{who} was beaten") } else { format!("{who} broke off, undecided") };
            let tail = match (kills[k], lost[k]) {
                (0, 0) => "No ships lost on either side.".to_string(),
                (a, 0) => format!("They lost {}, we lost none.", ships(a)),
                (0, b) => format!("We lost {}, they lost none.", ships(b)),
                (a, b) => format!("They lost {}, we lost {b}.", ships(a)),
            };
            self.tell(side, NoticeKind::Battle, format!("{head}. {tail}"), Some(p.at));
        }
        self.squads.retain(|q| !q.ships.is_empty());
    }
}
pub fn trait_name(t: Trait) -> &'static str {
    match t {
        Trait::GiantKiller => "Giant killer",
        Trait::Slippery => "Slippery",
        Trait::ColdStart => "Cold start",
        Trait::Thrifty => "Thrifty",
        Trait::Tinkerer => "Tinkerer",
        Trait::LongEye => "Long eye",
        Trait::Brawler => "Brawler",
        Trait::DustBorn => "Dust-born",
    }
}
