//! The clock: sets the battle up, steps it, decides when it is over, and hands back the record.
use super::sim::*;
use super::*;
use crate::catalog::*;
use crate::math::*;
use crate::rng::Rng;

/// Seconds shown after the last blow, so that the end can be seen.
const AFTER: u32 = 3 * TICKS_PER_SEC;

pub(super) fn begin(setup: &Setup) -> World<'_> {
    let c = catalog();
    let mut w = World {
        setup, c, n: &c.battle, rng: Rng::new(setup.seed), tick: 0, t: 0.0, ships: vec![], craft: vec![], bullets: vec![], seekers: vec![], beams: vec![],
        base: None, rocks: vec![], rock_hp: vec![], shots: vec![], events: vec![], frames: Vec::with_capacity(1024), hash: 0xcbf2_9ce4_8422_2325,
    };
    for side in 0..2 {
        for (slot, s) in setup.sides[side].ships.iter().enumerate().take(100) {
            w.ships.push(Ship::build(side, slot, s));
        }
    }
    w.scatter();
    if let Some(b) = &setup.base {
        let tier = b.tier.clamp(1, 3) as f32;
        let pos = v3(w.n.start_apart * 0.5 + 30.0, -10.0, 0.0);
        let n = b.guns.len().min(24);
        let guns = (0..n)
            .map(|g| {
                let a = g as f32 / n.max(1) as f32 * 2.0 * PI + 0.4;
                let r = 8.0 + 2.5 * tier;
                Turret { pos: pos + v3(cos(a) * r, 2.0, sin(a) * r), hp: w.n.turret_hp * safe(b.guns[g]), cool: 1.0 + g as f32 * 0.4, left: 0, next: 0.0, aim: Aim::None }
            })
            .collect();
        let max = w.n.wall_hp * tier;
        w.base = Some(Base { pos, radius: 13.0 + 2.5 * tier, walls: max * safe(b.walls), walls_max: max, walls_ev: None, guns });
    }
    w.place();
    // Crews are not all ready on the same stroke, and nobody empties every rack at first sight.
    for i in 0..w.ships.len() {
        for m in 0..w.ships[i].mounts.len() {
            let part = w.ships[i].mounts[m].part;
            let k = if part.kind == OutsideKind::Missile { 0.55 } else { 0.8 };
            let k = if setup.ambush == Some(w.ships[i].side as u8) { k * 0.6 } else { k };
            w.ships[i].mounts[m].cool = part.reload * k * w.rng.unit();
        }
        w.ships[i].bomb_cool = w.rng.range(0.0, 2.0);
    }
    w.crew_hangars();
    w
}

pub(super) fn run(setup: &Setup) -> Record {
    let mut w = begin(setup);
    let mut end: Option<(u32, Verdict, &'static str)> = None;
    loop {
        w.t = w.tick as f32 * DT;
        w.fold();
        if w.tick % FRAME_EVERY == 0 {
            let f = w.frame();
            w.frames.push(f);
        }
        if end.is_none() {
            if let Some((v, how)) = w.over() {
                end = Some((w.tick, v, how));
            }
        }
        if end.is_some_and(|e| w.tick >= e.0 + AFTER) || w.tick >= MAX_TICKS {
            break;
        }
        for o in &setup.withdraw {
            if o.tick == w.tick && end.is_none() {
                w.call_off(o.side as usize);
            }
        }
        w.step();
        w.tick += 1;
    }
    let (verdict, how) = match end {
        Some((_, v, h)) => match (w.present(0), w.present(1), h) {
            (false, false, "destroyed") => (Verdict::Draw, "mutual"),
            _ => (v, h),
        },
        None => {
            w.event(NOBODY as usize, NOBODY, What::TimeUp, None);
            (Verdict::Draw, "time")
        }
    };
    // Anything still in the air when the lights go out keeps the track it had.
    for k in 0..w.seekers.len() {
        let at = w.seekers[k].pos;
        if !w.seekers[k].dead {
            w.finish(k, Outcome::Miss, at);
        }
    }
    w.report(verdict, how)
}

impl World<'_> {
    /// One tick for everybody, always in the same order.
    pub fn step(&mut self) {
        if self.tick % 5 == 0 {
            self.look();
        }
        for i in 0..self.ships.len() {
            self.upkeep(i);
        }
        self.launch_craft();
        for i in 0..self.ships.len() {
            self.guns(i);
        }
        self.base_guns();
        self.burn_beams();
        self.move_bullets();
        self.move_seekers();
        self.fly_craft();
        for i in 0..self.ships.len() {
            self.fly(i);
            self.leave(i);
        }
        self.part_company();
    }
    fn fold(&mut self) {
        let mut h = self.hash;
        let mut put = |x: u32| {
            h ^= x as u64;
            h = h.wrapping_mul(0x0000_0100_0000_01b3);
        };
        for s in &self.ships {
            for x in [s.pos.x, s.pos.y, s.pos.z, s.yaw, s.hp, s.shield[0], s.shield[1], s.shield[2], s.shield[3], s.ammo, s.battery] {
                put((x + 0.0).to_bits());
            }
            put(s.state as u32);
        }
        for c in &self.craft {
            put(c.pos.x.to_bits());
            put(c.pos.z.to_bits());
            put(c.alive as u32 + 2 * c.out as u32);
        }
        put(self.shots.len() as u32);
        put(self.events.len() as u32);
        put(self.rng.0 as u32);
        self.hash = h;
    }
    fn frame(&self) -> Frame {
        let ships = self
            .ships
            .iter()
            .map(|s| {
                let part = |a: usize| if s.shield_max[a] > 0.0 { (s.shield[a] / s.shield_max[a]).clamp(0.0, 1.0) } else { 0.0 };
                ShipFrame {
                    pos: s.pos,
                    yaw: s.yaw,
                    pitch: s.pitch,
                    turn: (s.yaw_rate * 3.2 + s.jink.z * 0.35).clamp(-1.0, 1.0),
                    thrust: if s.able() && s.on[3] { s.throttle.clamp(0.0, 1.0) } else { 0.0 },
                    hull: (s.hp / s.hp_max).clamp(0.0, 1.0),
                    shield: [part(0), part(1), part(2), part(3)],
                    ammo: s.ammo_part(),
                    power: if s.here() { s.power.clamp(0.0, 1.0) } else { 0.0 },
                    state: s.state,
                    target: match s.target {
                        Aim::Ship(j) => j as u8,
                        Aim::Base => BASE,
                        _ => NOBODY,
                    },
                    band: s.band,
                }
            })
            .collect();
        let fighters = self
            .craft
            .iter()
            .map(|c| FighterFrame { pos: if c.out { c.pos } else { self.ships[c.owner].pos }, vel: c.vel, alive: c.alive, out: c.out && c.alive })
            .collect();
        Frame { ships, fighters }
    }
    pub fn call_off(&mut self, side: usize) {
        for i in 0..self.ships.len() {
            let s = &mut self.ships[i];
            if s.side == side && matches!(s.state, ShipState::Fighting | ShipState::Rebooting) {
                if s.state == ShipState::Fighting {
                    s.state = ShipState::Withdrawing;
                }
                s.flee_at = self.t.max(0.01);
                s.think_at = 0.0;
                s.wait = 0.0;
            }
        }
    }
    /// Is anybody of this side still on the field and in control?
    fn present(&self, side: usize) -> bool {
        self.ships.iter().any(|s| s.side == side && s.able()) || side == 1 && self.base.as_ref().is_some_and(|b| b.standing())
    }
    fn over(&self) -> Option<(Verdict, &'static str)> {
        let (a, b) = (self.present(0), self.present(1));
        let left = |side: usize| self.ships.iter().any(|s| s.side == side && s.state == ShipState::Gone);
        match (a, b) {
            (false, false) => Some((Verdict::Draw, if left(0) || left(1) { "withdrew" } else { "destroyed" })),
            (false, true) => Some((Verdict::Side1, if left(0) { "withdrew" } else { "destroyed" })),
            (true, false) => Some((Verdict::Side0, if left(1) { "withdrew" } else { "destroyed" })),
            _ => {
                let sting = |side: usize| {
                    self.ships.iter().any(|s| s.side == side && s.able() && s.armed)
                        || side == 1 && self.base.as_ref().is_some_and(|b| b.aims())
                        || self.craft.iter().any(|c| c.side == side && c.alive && (c.out || self.ships[c.owner].able()))
                };
                (!sting(0) && !sting(1) && self.bullets.is_empty() && self.seekers.is_empty()).then_some((Verdict::Draw, "spent"))
            }
        }
    }
    fn report(mut self, verdict: Verdict, how: &str) -> Record {
        for s in &mut self.ships {
            if s.dirty {
                s.refresh();
            }
        }
        let ships = (0..self.ships.len())
            .map(|i| {
                let s = &self.ships[i];
                let d = &s.set.design;
                let lost = s.state == ShipState::Wreck;
                let craft = self.craft.iter().filter(|c| c.owner == i && c.alive).count() as i32;
                ShipResult {
                    id: s.set.id,
                    side: s.side as u8,
                    state: if s.state == ShipState::Rebooting { ShipState::Fighting } else { s.state },
                    condition: Condition {
                        hull: (s.hp / s.hp_max).clamp(0.0, 1.0),
                        rooms: (0..d.inside.len()).map(|r| s.rooms.get(r).map_or(0.0, |r| (r.hp / r.max.max(1e-3)).clamp(0.0, 1.0))).collect(),
                        mounts: (0..d.outside.len()).map(|m| s.mounts.get(m).map_or(0.0, |m| (m.hp / m.max.max(1e-3)).clamp(0.0, 1.0))).collect(),
                        ammo: s.ammo_part(),
                        fuel: if s.fuel_full > 0.0 { (s.fuel / s.fuel_full).clamp(0.0, 1.0) } else { 0.0 },
                        bombs: s.bombs,
                        fighters: if lost { 0 } else { craft },
                    },
                    damage_dealt: s.tally.dealt,
                    damage_taken: s.tally.taken,
                    kills: s.tally.kills,
                    shots: s.tally.shots,
                    hits: s.tally.hits,
                    earned: self.earned(i),
                }
            })
            .collect();
        let base = self.setup.base.as_ref().map(|b| {
            let now = self.base.as_ref().unwrap();
            BaseSetup {
                name: b.name.clone(),
                walls: (now.walls / now.walls_max).clamp(0.0, 1.0),
                guns: (0..b.guns.len()).map(|g| now.guns.get(g).map_or(0.0, |g| (g.hp / self.n.turret_hp).clamp(0.0, 1.0))).collect(),
                tier: b.tier,
            }
        });
        let mut rec = Record {
            setup: self.setup.clone(),
            ships: self.ships.iter().map(|s| (s.side as u8, s.slot as u8)).collect(),
            fighters: self.craft.iter().map(|c| c.owner as u8).collect(),
            obstacles: std::mem::take(&mut self.rocks),
            base_pos: self.base.as_ref().map(|b| b.pos),
            base_guns: self.base.as_ref().map_or(vec![], |b| b.guns.iter().map(|g| g.pos).collect()),
            frames: std::mem::take(&mut self.frames),
            shots: std::mem::take(&mut self.shots),
            events: std::mem::take(&mut self.events),
            moments: vec![],
            advice: vec![],
            outcome: Outcomes { verdict, how: how.into(), ticks: self.tick, ships, base },
            hash: self.hash,
        };
        rec.moments = tell::moments(&rec);
        rec.advice = tell::advice(&rec);
        rec
    }
    /// What this ship's computer may have learned today.
    fn earned(&self, i: usize) -> Option<Trait> {
        let s = &self.ships[i];
        if !s.here() && s.state != ShipState::Gone || s.set.traits.len() >= 2 || s.comp.is_none() {
            return None;
        }
        let y = &s.tally;
        let slipped = y.shot_at > 60 && (y.hit_by as f32) < y.shot_at as f32 * 0.22;
        let list = [
            (y.big_kill, Trait::GiantKiller),
            (y.used_backup, Trait::ColdStart),
            (slipped && s.hp > s.hp_max * 0.5, Trait::Slippery),
            (y.mended >= 3, Trait::Tinkerer),
            (y.far_hits >= 12, Trait::LongEye),
            (y.near_kill, Trait::Brawler),
            (matches!(self.setup.env, Env::Dust | Env::Ice) && y.kills > 0, Trait::DustBorn),
            (y.kills > 0 && s.ammo_full > 0.0 && s.ammo_part() > 0.5, Trait::Thrifty),
        ];
        list.into_iter().find(|(yes, t)| *yes && !s.has(*t)).map(|x| x.1)
    }
}
