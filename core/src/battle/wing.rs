//! Fighters: launched from hangars, they dogfight, harass ships and come home to rearm.
use super::sim::*;
use super::*;
use crate::catalog::*;
use crate::math::*;

/// How much longer a fighter takes between bursts in burning dust.
const DUST_WING: f32 = 1.5;
const BURSTS: i32 = 8;

impl World<'_> {
    /// Each carrier flies what its deck crews can handle, and a side no more than `wing_side`, shared out one by one.
    pub fn crew_hangars(&mut self) {
        let mut want = vec![0i32; self.ships.len()];
        for (i, s) in self.ships.iter().enumerate() {
            let room: f32 = s.rooms.iter().filter(|r| r.part.kind == InsideKind::Hangar && r.alive()).map(|r| r.part.output).sum();
            let room = (room as i32).min(s.hull.wing);
            want[i] = s.set.condition.as_ref().map_or(room, |c| c.fighters.clamp(0, room));
        }
        let mut have = vec![0i32; self.ships.len()];
        for side in 0..2 {
            let mut left = self.n.wing_side.min(120);
            while left > 0 {
                let mut any = false;
                for i in 0..self.ships.len() {
                    if self.ships[i].side == side && have[i] < want[i] && left > 0 {
                        have[i] += 1;
                        left -= 1;
                        any = true;
                    }
                }
                if !any {
                    break;
                }
            }
        }
        for i in 0..self.ships.len() {
            for _ in 0..have[i] {
                self.craft.push(Craft {
                    owner: i, side: self.ships[i].side, pos: self.ships[i].pos, vel: V3::ZERO, hp: self.c.fighter.hp, alive: true, out: false, cool: 0.0,
                    bursts: BURSTS, ready_at: 1.0, aim: Aim::None, look_at: 0.0, away: 0.0, away_to: V3::ZERO, weave: 0.0,
                });
            }
        }
    }
    fn hangar(&self, i: usize) -> bool {
        let s = &self.ships[i];
        s.able() && s.rooms.iter().any(|r| r.part.kind == InsideKind::Hangar && r.alive())
    }
    pub fn launch_craft(&mut self) {
        for i in 0..self.ships.len() {
            if self.t < self.ships[i].launch_at || !self.ships[i].thinking() || self.t < self.ships[i].wait || !self.hangar(i) {
                continue;
            }
            if self.ships[i].state == ShipState::Withdrawing || self.nearest_foe(i) > 235.0 {
                continue;
            }
            let Some(k) = (0..self.craft.len()).find(|k| {
                let c = &self.craft[*k];
                c.owner == i && c.alive && !c.out && c.ready_at <= self.t
            }) else {
                continue;
            };
            let first = !self.craft.iter().any(|c| c.owner == i && c.out);
            let (a, b) = (self.rng.range(-0.4, 0.4), self.rng.range(-0.3, 0.3));
            let s = &mut self.ships[i];
            s.launch_at = self.t + 0.35;
            let hand = if k % 2 == 0 { 1.0 } else { -1.0 };
            let from = s.world(v3(s.half.x * 0.2, 0.0, hand * (s.half.z + 1.0)));
            let vel = s.vel + s.axes.2 * (hand * 16.0) + s.axes.0 * 14.0 + v3(0.0, b * 20.0, a * 10.0);
            let c = &mut self.craft[k];
            (c.out, c.pos, c.vel, c.hp, c.bursts) = (true, from, vel, self.c.fighter.hp, BURSTS);
            c.look_at = self.t;
            c.away = 0.0;
            if first {
                let n = self.craft.iter().filter(|c| c.owner == i && c.alive).count() as u16;
                self.event(i, NOBODY, What::FightersOut { n }, None);
            }
        }
    }
    pub fn fly_craft(&mut self) {
        for s in &mut self.ships {
            s.pestered = 0.0;
        }
        let f = &self.c.fighter;
        for k in 0..self.craft.len() {
            if !self.craft[k].alive || !self.craft[k].out {
                continue;
            }
            let (owner, side, pos) = (self.craft[k].owner, self.craft[k].side, self.craft[k].pos);
            if self.t >= self.craft[k].look_at || !self.aim_ok(self.craft[k].aim) {
                let aim = self.craft_aim(k);
                let c = &mut self.craft[k];
                c.aim = aim;
                c.look_at = self.t + 0.8;
                c.weave = self.rng.range(-1.0, 1.0);
            }
            let c = &self.craft[k];
            let home = (c.bursts <= 0 || self.ships[owner].state == ShipState::Withdrawing) && self.hangar(owner);
            let mut fast = 1.0;
            let mut fire = false;
            let goal;
            if home {
                goal = self.ships[owner].pos;
                if goal.dist(pos) < self.ships[owner].radius + 5.0 {
                    let c = &mut self.craft[k];
                    c.out = false;
                    c.vel = V3::ZERO;
                    c.ready_at = self.t + 4.0;
                    continue;
                }
            } else if self.t < c.away {
                goal = c.away_to;
            } else if let Some((p, v)) = self.aim_pos(c.aim) {
                let d = p.dist(pos);
                let lead = p + v * (d / 90.0).min(1.0);
                let close = match c.aim {
                    Aim::Ship(j) => self.ships[j].radius + 8.0,
                    Aim::Base => 22.0,
                    _ => 5.0,
                };
                if d < close {
                    // Past the target: break, climb or dive, and come round again.
                    let long = matches!(c.aim, Aim::Craft(_));
                    let (x, y, z) = (self.rng.range(-1.0, 1.0), self.rng.range(-0.6, 0.8), self.rng.range(-1.0, 1.0));
                    let c = &mut self.craft[k];
                    let out = if long { 22.0 } else { 46.0 };
                    c.away_to = pos + c.vel.norm() * out * 0.7 + v3(x, y, z) * out;
                    c.away = self.t + if long { 0.7 } else { 1.5 };
                    goal = c.away_to;
                } else {
                    goal = lead;
                    let ahead = c.vel.norm().dot((lead - pos).norm());
                    fire = d < f.range && ahead > 0.93;
                    if d < 30.0 && matches!(c.aim, Aim::Craft(_)) {
                        fast = 0.85;
                    }
                }
            } else {
                // Nothing to do: circle the carrier.
                goal = self.ships[owner].pos + v3(cos(self.t * 0.7 + k as f32), 0.3, sin(self.t * 0.7 + k as f32)) * 34.0;
                fast = 0.7;
            }
            let c = &self.craft[k];
            let mut dir = (goal - pos).norm();
            // Weave, and mind the hulls.
            let phase = self.t * 2.6 + k as f32 * 1.9;
            let side_ = v3(-dir.z, 0.0, dir.x).norm();
            dir += side_ * (sin(phase) * 0.22 + c.weave * 0.12) + v3(0.0, cos(phase * 0.8) * 0.16, 0.0);
            for o in &self.ships {
                if o.state == ShipState::Gone {
                    continue;
                }
                let d = pos - o.pos;
                let l = d.len();
                let r = o.radius + 7.0;
                if l < r && !(home && std::ptr::eq(o, &self.ships[owner])) {
                    dir += d.norm() * (2.2 * (r - l) / 7.0);
                }
            }
            for (r, o) in self.rocks.iter().enumerate() {
                let d = pos - o.pos;
                let l = d.len();
                if self.rock_hp[r] >= 0.0 && l < o.radius + 8.0 {
                    dir += d.norm() * (2.5 * (o.radius + 8.0 - l) / 8.0);
                }
            }
            let want = dir.norm() * (f.speed * fast);
            let c = &mut self.craft[k];
            let d = want - c.vel;
            let cap = 62.0 * DT;
            c.vel += if d.len() > cap { d.norm() * cap } else { d };
            c.pos += c.vel * DT;
            c.cool -= DT;
            if let Aim::Ship(j) = c.aim {
                if c.pos.dist(self.ships[j].pos) < 48.0 {
                    // Fighters in the face spoil a gunner's aim.
                    self.ships[j].pestered += 1.1;
                }
            }
            if fire && self.craft[k].cool <= 0.0 {
                let aim = self.craft[k].aim;
                let (p, v) = self.aim_pos(aim).unwrap();
                let c = &mut self.craft[k];
                // Pilots lose their target in burning dust and have to line up again.
                c.cool = f.reload * if self.setup.env == Env::Dust { DUST_WING } else { 1.0 };
                c.bursts -= 1;
                let (from, nose) = (c.pos, c.vel.norm());
                let dist = from.dist(p);
                let sigma = match aim {
                    Aim::Craft(_) => 1.9,
                    _ => 1.6,
                };
                let hit = Hit { by: owner as u8, kind: ShotKind::Fighter, damage: f.damage / 2.0, weight: f.damage, pierce: f.pierce, burst: 0.0, from_dist: dist };
                for r in 0..2 {
                    let miss = v3(self.gauss(), self.gauss(), self.gauss()) * sigma;
                    self.fire_bullet(from + nose, p + v * (dist / 190.0) + miss, 190.0, 80.0, self.t + r as f32 * 0.024, aim, hit, owner as u8, k as u8, 0);
                }
            }
            let _ = side;
        }
    }
    /// Half the wing hunts fighters while there are any; the rest go for a ship.
    fn craft_aim(&mut self, k: usize) -> Aim {
        let c = &self.craft[k];
        let mut foe: Option<(f32, usize)> = None;
        let mut foes = 0;
        for (j, o) in self.craft.iter().enumerate() {
            if o.side != c.side && o.alive && o.out {
                foes += 1;
                let d = o.pos.dist(c.pos) + if c.aim == Aim::Craft(j) { -12.0 } else { 0.0 };
                if foe.map_or(true, |f| d < f.0) {
                    foe = Some((d, j));
                }
            }
        }
        if let Some((d, j)) = foe {
            if k % 2 == 0 && foes > 0 && d < 130.0 || d < 26.0 {
                return Aim::Craft(j);
            }
        }
        let own = self.ships[c.owner].target;
        let mut best: Option<(f32, Aim)> = None;
        for (j, o) in self.ships.iter().enumerate() {
            if o.side == c.side || !o.able() {
                continue;
            }
            let aim = Aim::Ship(j);
            let v = o.pos.dist(c.pos) - if own == aim { 60.0 } else { 0.0 } - if c.aim == aim { 25.0 } else { 0.0 };
            if best.map_or(true, |b| v < b.0) {
                best = Some((v, aim));
            }
        }
        if c.side == 0 && self.aim_ok(Aim::Base) {
            let v = self.base.as_ref().unwrap().pos.dist(c.pos);
            if best.map_or(true, |b| v < b.0) {
                best = Some((v, Aim::Base));
            }
        }
        best.map_or(Aim::None, |b| b.1)
    }
}
