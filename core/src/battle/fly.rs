//! Flying: where everyone starts, who they fight, which way they turn.
//!
//! What a computer is good for shows here. A small one decides about once a second, chases the spot
//! where the enemy is, ignores height and holds a straight course. A large one decides several times a
//! second, weaves, keeps its better side to the enemy, matches height to keep its guns in arc, and sees
//! a collision coming long before it happens.
use super::sim::*;
use super::*;
use crate::catalog::*;
use crate::design::*;
use crate::math::*;

/// How far a ship may stray from the middle of the battle.
const EDGE: f32 = 250.0;
const CEILING: f32 = 85.0;

fn flat(v: V3) -> V3 {
    v3(v.x, 0.0, v.z)
}

impl World<'_> {
    pub fn place(&mut self) {
        let apart = if self.setup.base.is_some() { self.n.start_apart * 0.92 } else { self.n.start_apart };
        for side in 0..2 {
            let hunter = self.setup.ambush == Some(side as u8);
            let hunted = self.setup.ambush == Some(1 - side as u8);
            let n = self.setup.sides[side].ships.len();
            let dir = if side == 0 { 1.0 } else { -1.0 };
            for i in 0..self.ships.len() {
                if self.ships[i].side != side {
                    continue;
                }
                let k = self.ships[i].slot;
                // Leader in the middle, others alternately to either hand, a little behind and at different heights.
                let hand = if k % 2 == 1 { 1.0 } else { -1.0 };
                let rank = ((k + 1) / 2) as f32;
                let gap = if hunted { 44.0 } else if n > 6 { 30.0 } else { 38.0 };
                let mut p = v3(-dir * (apart * 0.5 + rank * 5.0), hand * rank * 7.0 + self.rng.range(-3.0, 3.0), hand * rank * gap + self.rng.range(-4.0, 4.0));
                let mut yaw = if side == 0 { 0.0 } else { PI };
                if hunter {
                    // Close in, behind the other fleet, looking at its quarter.
                    p.x = -dir * (95.0 + rank * 8.0);
                    p.y += 4.0;
                }
                if hunted {
                    p.x = -dir * (32.0 + rank * 8.0);
                    yaw = wrap(yaw + PI * 0.6);
                }
                let wait = if hunted {
                    // A clever computer wakes sooner, and a good mast saw something coming.
                    self.n.surprise / self.ships[i].sight.max(1.0) * match self.ships[i].orders() {
                        0 | 1 => 1.0,
                        2 => 0.8,
                        _ => 0.6,
                    }
                } else {
                    0.0
                };
                if side == 1 && self.base.is_some() {
                    p.x += 24.0;
                    p.y += 16.0;
                }
                let s = &mut self.ships[i];
                s.pos = p;
                s.yaw = yaw;
                s.wait = wait;
                if hunted {
                    // Caught with shields at cruising strength.
                    s.shield = s.shield.map(|x| x * self.n.surprise_shield);
                }
                s.want_y = p.y;
                s.sense = 1.0;
                s.throttle = 0.6;
                s.axes = s.att().axes();
                s.want = s.axes.0;
                s.vel = s.axes.0 * (s.top_speed() * 0.5);
            }
        }
        // Both fleets circle the same way round, so that they pass broadside to broadside.
        let sense = if self.rng.chance(0.5) { 1.0 } else { -1.0 };
        for s in &mut self.ships {
            s.sense = sense;
        }
        // Nobody starts inside a rock.
        for i in 0..self.ships.len() {
            for r in 0..self.rocks.len() {
                let (rp, rr) = (self.rocks[r].pos, self.rocks[r].radius + self.ships[i].body.x.max(self.ships[i].body.z) + 4.0);
                let d = self.ships[i].pos - rp;
                if d.len() < rr {
                    self.ships[i].pos = rp + d.norm() * rr;
                    self.ships[i].want_y = self.ships[i].pos.y;
                }
            }
        }
    }

    /// Rocks, ice or hulks for the place this battle happens in.
    pub fn scatter(&mut self) {
        if let Some(b) = &self.setup.base {
            let r = 26.0 + 5.0 * b.tier.clamp(1, 3) as f32;
            let pos = v3(self.n.start_apart * 0.5 + 30.0, -10.0, 0.0);
            self.rocks.push(Obstacle { pos: pos - v3(0.0, r + 1.0, 0.0), radius: r, kind: 100 });
            self.rock_hp.push(f32::MAX);
        }
        let (n, lo, hi, kind) = match self.setup.env {
            Env::Rocks => (22, 5.0, 17.0, 0),
            Env::Ice => (12, 3.5, 11.0, 16),
            Env::Wreckfield => (13, 5.5, 9.5, 32),
            Env::Dust => (4, 3.0, 7.0, 0),
            _ => return,
        };
        let mut tries = 0;
        while self.rocks.len() < n && tries < 400 {
            tries += 1;
            let r = lo + (hi - lo) * pow(self.rng.unit(), 1.6);
            let p = v3(self.rng.range(-150.0, 150.0), self.rng.range(-38.0, 38.0), self.rng.range(-125.0, 125.0));
            if self.rocks.iter().any(|o| o.pos.dist(p) < o.radius + r + 22.0) {
                continue;
            }
            let look = self.rng.below(8) as u8;
            let live = kind == 32 && self.rng.chance(0.4);
            self.rocks.push(Obstacle { pos: p, radius: r, kind: if live { 48 + look } else { kind + look } });
            self.rock_hp.push(if live { 45.0 } else { f32::MAX });
        }
    }

    pub fn sight(&self, i: usize) -> f32 {
        let s = &self.ships[i];
        let k = match self.setup.env {
            Env::Dust => 0.55,
            Env::Ice => 0.68,
            _ => 1.0,
        };
        let k = if s.has(Trait::DustBorn) { (1.0 + k) * 0.5 } else { k };
        self.n.sight * k * if s.on[5] { s.sight } else { 1.0 }
    }
    /// A fleet shares what its ships see.
    pub fn look(&mut self) {
        for i in 0..self.ships.len() {
            let me = Aim::Ship(i);
            self.ships[i].hunters = self.ships.iter().filter(|o| o.side != self.ships[i].side && o.able() && o.target == me).count() as i32;
        }
        for i in 0..self.ships.len() {
            let s = &self.ships[i];
            let was = s.seen;
            let seen = s.here() && {
                let mut any = false;
                for j in 0..self.ships.len() {
                    if self.ships[j].side != s.side && self.ships[j].able() {
                        let far = self.sight(j) * if was { 1.08 } else { 1.0 };
                        any |= self.ships[j].pos.dist(s.pos) < far;
                    }
                }
                if s.side == 0 {
                    if let Some(b) = &self.base {
                        any |= b.standing() && b.pos.dist(s.pos) < self.n.sight;
                    }
                }
                any
            };
            self.ships[i].seen = seen;
        }
    }

    fn order_now(&mut self, i: usize, dist: f32) {
        let t = self.t;
        let s = &self.ships[i];
        let n = s.orders();
        let mates = self.ships.iter().filter(|o| o.side == s.side && o.able()).count();
        let foes = self.ships.iter().filter(|o| o.side != s.side && o.able()).count();
        let o = &s.set.design.orders;
        let mut band = match n {
            0 | 1 => 0,
            2 => if dist < 130.0 { 2 } else { 0 },
            _ => if dist < 90.0 { 2 } else if dist <= 180.0 { 1 } else { 0 },
        };
        // A little stickiness, so that nobody dithers on the line between two orders.
        if s.band != 3 && band != s.band && t - s.band_at < 2.5 {
            band = s.band;
        }
        let mut order = match band {
            0 => o.far,
            1 => o.middle,
            _ => o.near,
        };
        if n >= 3 {
            if let Some((when, then)) = o.condition {
                let full: f32 = s.shield_max.iter().sum();
                let yes = match when {
                    When::ShieldsDown => full <= 0.0 && s.set.design.carries_core() || full > 0.0 && s.shield.iter().sum::<f32>() < full * if s.band == 3 { 0.5 } else { 0.25 },
                    When::HullBelowHalf => s.hp < s.hp_max * 0.5,
                    When::AmmoLow => s.ammo_full > 0.0 && s.ammo_part() < 0.25,
                    When::Outnumbered => foes > mates,
                };
                if yes || s.band == 3 && t - s.band_at < 2.5 {
                    band = 3;
                    order = then;
                }
            }
        }
        let s = &mut self.ships[i];
        s.order = order;
        if band != s.band {
            s.band = band;
            s.band_at = t;
            if n >= 2 && t > 1.0 {
                self.event(i, NOBODY, What::OrderChanged { band }, None);
            }
        }
    }

    /// Rough worth of an enemy as a danger: what it can still throw.
    fn danger(&self, j: usize) -> f32 {
        let s = &self.ships[j];
        s.mounts.iter().filter(|m| m.hurts_ships()).map(|m| m.part.damage * m.part.barrels.max(m.part.tubes).max(1) as f32 / m.part.reload).sum::<f32>()
            + s.bombs as f32 * 4.0
            + self.craft.iter().filter(|c| c.owner == j && c.alive).count() as f32 * 2.0
    }
    pub fn choose(&mut self, i: usize) {
        let s = &self.ships[i];
        let order = s.order;
        let bomber = s.hull.class == HullClass::Bomber && s.bombs > 0;
        if order.movement == Move::Escort && order.target != Target::SameAsLeader {
            // An escort shoots whatever is closest to the ship it looks after.
            let lead = self.ships.iter().position(|o| o.side == s.side && o.able()).filter(|l| *l != i);
            if let Some(l) = lead {
                let mut near: Option<(f32, usize)> = None;
                for (j, o) in self.ships.iter().enumerate() {
                    if o.side != s.side && o.able() && o.armed && o.seen {
                        let d = o.pos.dist(self.ships[l].pos) - if s.target == Aim::Ship(j) { 25.0 } else { 0.0 };
                        if near.map_or(true, |n| d < n.0) {
                            near = Some((d, j));
                        }
                    }
                }
                if let Some((_, j)) = near {
                    self.ships[i].target = Aim::Ship(j);
                    return;
                }
            }
        }
        if order.target == Target::SameAsLeader {
            let lead = self.ships.iter().position(|o| o.side == s.side && o.able());
            if let Some(l) = lead {
                if l != i && self.aim_ok(self.ships[l].target) {
                    self.ships[i].target = self.ships[l].target;
                    return;
                }
            }
        }
        let mut best: Option<(f32, Aim)> = None;
        for j in 0..self.ships.len() {
            let o = &self.ships[j];
            if o.side == s.side || !o.here() {
                continue;
            }
            let d = o.pos.dist(s.pos);
            let mut v = match order.target {
                Target::Nearest | Target::Fighters | Target::SameAsLeader => -d,
                Target::Biggest => o.hull.squares as f32 * 1.2 - d * 0.6,
                // The most battered first; between two fresh ones, the slighter. Not too much, or a fleet chases corvettes while cruisers shoot.
                Target::Weakest => 190.0 * (1.0 - o.hp / o.hp_max) - o.hp * 0.035 - o.shield.iter().sum::<f32>() * 0.05 - d * 1.5,
                Target::MostDangerous => self.danger(j) * 2.0 - d * 0.6,
            };
            if s.target == Aim::Ship(j) {
                v += 45.0; // Finish what you started.
            } else if order.target != Target::Weakest {
                // Spread out over the enemy line; better computers do it more.
                v -= if s.orders() >= 2 { 14.0 } else { 6.0 } * self.ships.iter().filter(|m| m.side == s.side && m.able() && m.target == Aim::Ship(j)).count() as f32;
            }
            if !o.able() {
                v -= 500.0;
            } else if !o.armed {
                v -= 120.0;
            }
            if !o.seen {
                v -= 150.0;
            }
            if best.map_or(true, |b| v > b.0) {
                best = Some((v, Aim::Ship(j)));
            }
        }
        if s.side == 0 {
            if let Some(b) = self.base.as_ref().filter(|b| b.standing()) {
                let v = if bomber { 400.0 } else { -b.pos.dist(s.pos) - 60.0 + if order.target == Target::Biggest { 260.0 } else { 0.0 } };
                if best.map_or(true, |x| v > x.0) {
                    best = Some((v, Aim::Base));
                }
            }
        }
        self.ships[i].target = best.map_or(Aim::None, |b| b.1);
    }

    /// Decide where to go. Called often for a good computer and seldom for a poor one.
    fn think(&mut self, i: usize) {
        let t = self.t;
        let skill = self.ships[i].flying(false);
        let gap = if skill < 35.0 { 1.0 } else if skill < 65.0 { 0.4 } else { 0.1 };
        self.ships[i].think_at = t + gap;
        if t >= self.ships[i].target_at || !self.aim_ok(self.ships[i].target) {
            self.choose(i);
            self.ships[i].target_at = t + if skill < 35.0 { 3.0 } else { 1.0 };
        }
        let near = self.nearest_foe(i);
        let goal = self.aim_pos(self.ships[i].target);
        let dist = goal.map_or(400.0, |g| g.0.dist(self.ships[i].pos));
        self.order_now(i, near.min(dist));

        let s = &self.ships[i];
        let me = s.pos;
        let agile = ((skill - 20.0) / 60.0).clamp(0.0, 1.0);
        let mut dir;
        let mut speed;
        let mut y = s.want_y;
        let (mut sense, mut sense_at) = (s.sense, s.sense_at);

        if s.state == ShipState::Withdrawing || !s.armed {
            // Run from the enemy's middle, and out.
            let (mut c, mut n) = (V3::ZERO, 0.0);
            for o in self.ships.iter().filter(|o| o.side != s.side && o.able()) {
                let w = 1.0 / (30.0 + o.pos.dist(me));
                c += o.pos * w;
                n += w;
            }
            if let (Some(b), 0) = (&self.base, s.side) {
                c += b.pos * 0.02;
                n += 0.02;
            }
            let from = if n > 0.0 { c * (1.0 / n) } else { V3::ZERO };
            dir = flat(me - from).norm();
            // Weaving a little is still quicker than being hit.
            speed = 1.0;
        } else if let Some((gp, gv)) = goal {
            let to = flat(gp - me);
            let d = to.len().max(1.0);
            let r = to * (1.0 / d);
            let big = match s.target {
                Aim::Ship(j) => self.ships[j].radius,
                Aim::Base => self.base.as_ref().map_or(0.0, |b| b.radius),
                _ => 0.0,
            };
            let bombing = s.bombs > 0 && s.hull.class == HullClass::Bomber;
            let hold = (s.reach * 0.44).clamp(45.0, 112.0);
            let stay = match s.order.movement {
                Move::CloseIn => if bombing { 14.0 } else { (s.reach * 0.25).clamp(30.0, 52.0) },
                Move::HoldRange | Move::Escort => hold,
                Move::KeepAway => (s.reach_max * 0.6).clamp(80.0, 155.0),
                Move::Flank => (s.reach * 0.38).clamp(36.0, 85.0),
                Move::GetAbove | Move::GetBelow => (s.reach * 0.36).clamp(36.0, 75.0),
            } + (big + s.radius) * 0.5;
            // A hurt fight goes stale if everyone keeps their distance: late on, captains press closer.
            let stay = stay * (1.0 - ((t - 50.0) / 50.0).clamp(0.0, 1.0) * 0.45);
            let e = ((d - stay) / (stay * 0.45).max(22.0)).clamp(-1.0, 1.0);

            // Which side to show: a good computer turns its stronger shield and its racks to the enemy.
            if agile > 0.35 && t - sense_at > if agile > 0.8 { 5.0 } else { 11.0 } && d < stay * 1.6 {
                let (port, star) = (self.side_worth(i, true), self.side_worth(i, false));
                // sense +1 keeps the enemy to starboard.
                let (now, other) = if sense > 0.0 { (star, port) } else { (port, star) };
                if other > now + if agile > 0.8 { 0.3 } else { 0.6 } {
                    sense = -sense;
                    sense_at = t;
                }
            }
            // Around the enemy, with it on the chosen beam. Forward f with starboard s = (-f.z, f.x): enemy at +s.
            let around = v3(r.z, 0.0, -r.x) * sense;
            dir = if s.order.movement == Move::Flank && goal.is_some() {
                // Make for the enemy's quarter rather than its broadside.
                let tail = match s.target {
                    Aim::Ship(j) => flat(self.ships[j].axes.0) * -1.0,
                    _ => around,
                };
                let spot = gp + tail * stay + gv * 1.0;
                let k = flat(spot - me);
                if k.len() > 25.0 && d > stay * 0.7 {
                    (k.norm() + around * 0.35).norm()
                } else {
                    r * e + around * (1.0 - e.abs() * 0.8)
                }
            } else {
                r * e + around * (1.0 - e.abs() * 0.85)
            };
            speed = if e > 0.6 { 1.0 } else if bombing { 0.9 } else { 0.62 };
            if s.order.movement == Move::KeepAway && e < 0.0 {
                speed = 1.0;
            }
            if matches!(s.order.movement, Move::Flank) {
                speed = 0.95;
            }
            // Height.
            let lean = stay.min(d).max(20.0);
            let slot = ((s.slot as f32 * 1.7) % 3.0 - 1.0) * 8.0;
            let (top, bottom) = self.gun_lines(i);
            // A decent computer will not climb so far that its own guns cannot follow.
            let climb = |bad: bool| if bad && agile > 0.2 { (lean * 0.21).clamp(8.0, 20.0) } else { (lean * self.n.climb).clamp(12.0, 34.0) };
            // Which way the enemy has got out of reach of the heavier guns, if it has.
            let steep = (gp.y - me.y) / d.max(25.0);
            let masked = d < 170.0 && (top > bottom * 1.3 && steep < -0.2 || bottom > top * 1.3 && steep > 0.2);
            y = match s.order.movement {
                // A base sits on its rock: come at it from above, but not so high that top guns cannot reach down.
                _ if s.target == Aim::Base && !bombing => gp.y + (d * 0.2).clamp(12.0, 24.0),
                Move::GetAbove => gp.y + climb(top > bottom * 1.3),
                Move::GetBelow => gp.y - climb(bottom > top * 1.3),
                _ if bombing && dist < 120.0 => gp.y + 13.0 + big * 0.5,
                _ if agile > 0.2 => {
                    // Keep the heavier gun line clear of the 15 degree stop.
                    let tilt = if top > bottom * 1.3 { -0.06 } else if bottom > top * 1.3 { 0.06 } else { 0.0 };
                    let want = gp.y * if masked { 1.0 } else { 0.6 } + d.min(140.0) * tilt * agile + if masked { 0.0 } else { slot * 0.8 };
                    // Above everyone else at the planet's edge, height is worth having for its own sake.
                    if self.setup.env == Env::Giant { want.max(4.0) } else { want }
                }
                _ => s.want_y * 0.88 + gp.y * 0.08,
            };
            if s.order.movement == Move::Escort {
                if let Some(l) = self.ships.iter().position(|o| o.side == s.side && o.able()).filter(|l| *l != i) {
                    let lead = &self.ships[l];
                    let hand = if s.slot % 2 == 1 { 1.0 } else { -1.0 };
                    let spot = lead.pos + flat(lead.axes.2).norm() * (hand * 30.0) - flat(lead.axes.0).norm() * 12.0;
                    let k = flat(spot + lead.vel * 1.5 - me);
                    dir = if k.len() > 14.0 { k.norm() } else { flat(lead.axes.0) };
                    speed = (lead.vel.len() / s.top_speed().max(1.0) + k.len() * 0.02).clamp(0.3, 1.0);
                    y = lead.pos.y + hand * 9.0;
                }
            } else if d > 185.0 && agile > 0.2 {
                // Still closing: hold formation with the squad.
                let pace = self.ships.iter().filter(|o| o.side == s.side && o.able() && o.armed).map(|o| o.top_speed()).fold(1e9, f32::min);
                speed = (pace * 1.12 / s.top_speed().max(1.0)).clamp(0.45, 1.0);
            }
        } else {
            dir = s.want;
            speed = 0.4;
        }

        // Keep room. Good computers look further ahead.
        let ahead = 1.8 + 4.5 * agile;
        let mut push = V3::ZERO;
        let mut lift = 0.0;
        for (j, o) in self.ships.iter().enumerate() {
            if j == i || o.state == ShipState::Gone {
                continue;
            }
            let rel = o.mid() - s.mid();
            let rv = o.vel - s.vel;
            let when = (-(rel.dot(rv)) / rv.dot(rv).max(0.5)).clamp(0.0, ahead);
            let then = rel + rv * when;
            let gap = then.len();
            let way = if gap > 0.5 { then * (1.0 / gap) } else { v3(0.0, 1.0, 0.0) };
            let room = (o.span(way) + s.span(way)) * if o.side == s.side { 1.45 } else { 1.25 } + 3.0;
            if gap < room {
                let k = (room - gap) / room;
                let f = flat(then);
                push += if f.len() > 0.5 { f.norm() * (-1.5 * k) } else { v3(-dir.z, 0.0, dir.x) * k };
                lift += if (rel.y - 0.01 * (i as f32 - j as f32)) > 0.0 { -k } else { k } * 20.0;
            }
        }
        for (k, o) in self.rocks.iter().enumerate() {
            if self.rock_hp[k] < 0.0 {
                continue;
            }
            let rel = o.pos - me;
            let way = dir * s.vel.len().max(3.0) * 0.5 + s.vel * 0.5;
            let when = (rel.dot(way) / way.dot(way).max(0.5)).clamp(0.0, ahead + 1.0);
            let then = rel - way * when;
            let room = o.radius + s.span(then * (1.0 / then.len().max(0.1))) * 0.9 + 3.0;
            let gap = then.len();
            if gap < room {
                let k = 0.5 + (room - gap) / room;
                let f = flat(then);
                push += if f.len() > 0.5 { f.norm() * (-1.7 * k) } else { v3(-dir.z, 0.0, dir.x) * k };
                lift += if o.kind == 100 || rel.y < 0.0 { k } else { -k } * 13.0;
            }
        }
        // Keep with the squad: nobody wins a fight alone on the far side of it.
        if s.state != ShipState::Withdrawing && s.armed && agile > 0.2 {
            let (mut c, mut n) = (V3::ZERO, 0.0);
            for o in self.ships.iter().filter(|o| o.side == s.side && o.able() && o.armed) {
                c += o.pos;
                n += 1.0;
            }
            let off = flat(c * (1.0 / f32::max(n, 1.0)) - me);
            let l = off.len();
            if n > 1.5 && l > 45.0 {
                push += off.norm() * (((l - 45.0) / 70.0).min(1.0) * 0.6);
            }
        }
        // Stay in the fight's own piece of sky, unless leaving it.
        let far = flat(me).len();
        if s.state != ShipState::Withdrawing && s.armed && far > 40.0 {
            let gentle = ((far - 40.0) / 120.0).min(1.0) * 0.6;
            let firm = ((far - EDGE + 60.0) / 60.0).clamp(0.0, 1.4);
            push += flat(me).norm() * -(gentle + firm);
        }
        dir = dir + push;
        dir.y = 0.0;
        let dir = if dir.len() > 0.05 { dir.norm() } else { flat(s.axes.0).norm() };
        // A small computer steers in coarse steps.
        let dir = if skill < 35.0 {
            let a = atan2(dir.z, dir.x);
            let a = (a * 8.0 / PI + 0.5).floor() * PI / 8.0;
            v3(cos(a), 0.0, sin(a))
        } else {
            dir
        };
        let s = &mut self.ships[i];
        (s.sense, s.sense_at) = (sense, sense_at);
        s.want = dir;
        s.speed = speed;
        s.want_y = (y + lift).clamp(-CEILING, CEILING);
        s.think_at = t + gap;
    }
    /// How much a ship would like to have this side towards the enemy.
    fn side_worth(&self, i: usize, port: bool) -> f32 {
        let s = &self.ships[i];
        let a = if port { 2 } else { 3 };
        let full = s.shield_max[2].max(s.shield_max[3]).max(1.0);
        let mut v = s.shield[a] / full;
        for m in &s.mounts {
            let here = m.face == if port { Face::Port } else { Face::Starboard };
            if here && m.alive() {
                v += match m.part.kind {
                    OutsideKind::Missile if s.ammo >= m.part.ammo => 0.14 + 0.16 * (1.0 - m.cool / m.part.reload).clamp(0.0, 1.0),
                    OutsideKind::Armour => 0.3 * m.hp / m.max,
                    _ => 0.03,
                };
            }
        }
        v
    }
    fn gun_lines(&self, i: usize) -> (f32, f32) {
        let mut v = (0.0, 0.0);
        for m in self.ships[i].mounts.iter().filter(|m| m.hurts_ships()) {
            let w = m.part.damage * m.part.barrels.max(1) as f32 / m.part.reload;
            match m.face {
                Face::Top => v.0 += w,
                Face::Bottom => v.1 += w,
                _ => {}
            }
        }
        v
    }
    pub fn nearest_foe(&self, i: usize) -> f32 {
        let s = &self.ships[i];
        let mut d = 1e9f32;
        for o in self.ships.iter().filter(|o| o.side != s.side && o.able()) {
            d = d.min(o.pos.dist(s.pos));
        }
        if let (Some(b), 0) = (&self.base, s.side) {
            if b.standing() {
                d = d.min(b.pos.dist(s.pos));
            }
        }
        d
    }

    /// One step of motion for ship `i`: turn, throttle, slip, drift.
    pub fn fly(&mut self, i: usize) {
        if self.ships[i].state == ShipState::Gone {
            // Out of the fight, still under way.
            let s = &mut self.ships[i];
            s.pos += s.vel * DT;
            return;
        }
        let t = self.t;
        if self.ships[i].thinking() && t >= self.ships[i].wait && t >= self.ships[i].think_at {
            self.think(i);
        }
        let env = self.setup.env;
        let near = self.ships[i].thinking() && self.nearest_foe(i) < 90.0;
        let (roll_x, roll_y, roll_t) = if t >= self.ships[i].jink_at { (self.rng.range(-1.0, 1.0), self.rng.range(-1.0, 1.0), self.rng.range(1.0, 2.2)) } else { (0.0, 0.0, 0.0) };
        let s = &mut self.ships[i];
        let live = s.thinking() && t >= s.wait;
        let power = if !s.on[3] { 0.2 } else if s.fuel <= 0.0 && s.fuel_full > 0.0 { 0.35 } else { 1.0 };
        let top = (s.top_speed() * power).min(42.0) * if s.state == ShipState::Withdrawing { 1.15 } else { 1.0 };
        let skill = s.flying(near) / 80.0;

        // Turning. Rates and their changes are both limited, so tracks are always smooth.
        let turn_max = TURN_K * s.thrust / s.mass / (1.0 + s.hull.length as f32 / 14.0) * power * (0.6 + 0.4 * skill.min(1.1)) * 1.15;
        let turn_max = turn_max.clamp(0.02, 0.9);
        let want_rate = if live {
            let e = wrap(atan2(s.want.z, s.want.x) - s.yaw);
            (e * 1.3).clamp(-turn_max, turn_max)
        } else if s.able() {
            0.0
        } else {
            // Adrift: whatever spin it had, slowly fading.
            s.yaw_rate * 0.999
        };
        let grip = if live { turn_max * 1.9 * DT } else { 0.25 * DT };
        s.yaw_rate += (want_rate - s.yaw_rate).clamp(-grip, grip);
        s.yaw = wrap(s.yaw + s.yaw_rate * DT);

        let want_throttle = if live { s.speed } else if s.able() { 0.4 } else { 0.0 };
        s.throttle += (want_throttle - s.throttle).clamp(-0.6 * DT, 0.6 * DT);

        // Climb and pitch.
        let climb = if live { ((s.want_y - s.pos.y) * 0.22).clamp(-0.42 * top - 1.0, 0.42 * top + 1.0) } else { 0.0 };
        let mut climb = climb;
        if env == Env::Giant && s.state != ShipState::Gone {
            // The planet pulls. Weak engines sag; dead ships fall away.
            let pull = 2.4 + (-s.pos.y * 0.02).clamp(0.0, 1.2);
            climb -= if live { (pull - top * 0.16).max(0.0) } else { pull * 1.8 };
        }
        let want_pitch = if live { (climb / top.max(4.0) * 0.55).clamp(-0.3, 0.3) } else { s.pitch * 0.999 };
        s.pitch += (want_pitch - s.pitch).clamp(-0.22 * DT, 0.22 * DT);
        s.axes = s.att().axes();

        // Weaving: only computers that dodge do it, and only light ships do it well.
        let dodge = ((s.dodge_stat() - 18.0) / 55.0).clamp(0.0, 1.1);
        let light = (s.hull.evade * s.thrust / s.mass * 6.0).clamp(0.2, 1.8);
        let amp = dodge * light * 6.6 * power;
        if t >= s.jink_at {
            s.jink_at = t + roll_t;
            let far = if live { 1.0 } else { 0.0 };
            s.jink_to = v3(0.0, roll_y * 0.7, if roll_x.abs() < 0.35 { roll_x.signum() * 0.6 } else { roll_x }) * far;
        }
        let step = 1.6 * DT;
        s.jink.z += (s.jink_to.z - s.jink.z).clamp(-step, step);
        s.jink.y += (s.jink_to.y - s.jink.y).clamp(-step, step);
        let slip = s.axes.2 * (s.jink.z * amp) + v3(0.0, s.jink.y * amp, 0.0);

        let f = flat(s.axes.0).norm();
        if s.able() {
            let want = f * (top * s.throttle) + v3(0.0, climb, 0.0) + if live { slip } else { V3::ZERO };
            // Speed along the bow builds with thrust; sideways drift bleeds off faster with a better hand.
            let d = want - s.vel;
            let along = f * d.dot(f);
            let rest = d - along;
            let a_max = (top * 0.35 + 1.0) * DT;
            let b_max = (top * (0.45 + 0.5 * skill) + 2.0 + amp) * DT;
            let cap = |v: V3, m: f32| if v.len() > m { v.norm() * m } else { v };
            s.vel += cap(along, a_max) + cap(rest * 0.25, b_max);
        } else {
            s.vel = s.vel * 0.9985;
            if env == Env::Giant {
                s.vel.y = (s.vel.y - 0.9 * DT).max(-7.0);
            }
        }
        s.pos += s.vel * DT;
    }

    /// Ships and rocks never share the same space. The push starts early and grows with the speed they close at, so that hulls
    /// slide past each other; what still touches is hurt.
    pub fn part_company(&mut self) {
        let n = self.ships.len();
        for i in 0..n {
            for j in i + 1..n {
                let (a, b) = (&self.ships[i], &self.ships[j]);
                if a.state == ShipState::Gone && b.state == ShipState::Gone {
                    continue;
                }
                let d = b.mid() - a.mid();
                let l = d.len();
                if l > 130.0 {
                    continue;
                }
                let away = if l > 0.01 { d * (1.0 / l) } else { v3(0.0, 1.0, 0.0) };
                let touch = a.span(away) + b.span(away);
                let rv = a.vel - b.vel;
                let closing = rv.dot(away);
                let (gap, room) = (l - touch, 5.0 + closing.max(0.0) * 0.9);
                if gap > room {
                    continue;
                }
                let (wi, wj) = (b.mass / (a.mass + b.mass), a.mass / (a.mass + b.mass));
                let k = (1.0 - gap / room).clamp(0.0, 1.0);
                // Enough to stop in the room that is left, and a shove along the way they are already passing.
                let brake = if closing > 0.0 { closing * closing / (2.0 * gap.max(2.0)) } else { 0.0 };
                let push = (k * k * 24.0 + k * brake + (-gap).max(0.0) * 6.0).min(85.0) * DT;
                let past = rv - away * closing;
                let past = if past.len() > 0.5 { past.norm() } else { v3(-away.z, 0.6, away.x).norm() } * (push * 0.45 * (closing / 12.0).clamp(0.0, 1.0));
                let shove = away * push - past;
                self.ships[i].vel -= shove * wi;
                self.ships[j].vel += shove * wj;
                if gap < 0.0 {
                    let fix = (-gap * 0.2).min(0.45);
                    self.ships[i].pos -= away * (fix * wi);
                    self.ships[j].pos += away * (fix * wj);
                    if closing > 6.0 && gap < -0.05 * touch && self.ships[i].state != ShipState::Gone && self.ships[j].state != ShipState::Gone {
                        self.bump(i, j as u8, closing * 1.2);
                        self.bump(j, i as u8, closing * 1.2);
                    }
                }
            }
            if self.ships[i].state == ShipState::Gone {
                continue;
            }
            for r in 0..self.rocks.len() {
                if self.rock_hp[r] < 0.0 {
                    continue;
                }
                let d = self.ships[i].mid() - self.rocks[r].pos;
                let l = d.len();
                let touch = self.rocks[r].radius + self.ships[i].span(d * (1.0 / l.max(0.01))) * 0.92;
                if l > touch + 8.0 {
                    continue;
                }
                let away = if l > 0.01 { d * (1.0 / l) } else { v3(0.0, 1.0, 0.0) };
                let s = &mut self.ships[i];
                let closing = -s.vel.dot(away);
                let k = ((touch + 8.0 - l) / 8.0).clamp(0.0, 1.0);
                // Everything goes through the speed, and never faster than 60 squares a second a second: shoving the hull itself
                // out of the rock was seen as a jolt. The deeper it has got, the harder it is pushed.
                let deep = (touch - l).max(0.0);
                s.vel += away * ((k * k * 34.0 + deep * 9.0) * DT + closing.max(0.0) * k * 0.09).min(60.0 * DT);
                if l < touch {
                    s.pos += away * (deep * 0.15).min(0.05);
                    if closing > 3.0 {
                        self.bump(i, NOBODY, closing * 2.0);
                    }
                }
            }
        }
    }
    fn bump(&mut self, i: usize, with: u8, hard: f32) {
        if self.t < self.ships[i].bump_at || !self.ships[i].here() {
            return;
        }
        self.ships[i].bump_at = self.t + 2.5;
        let e = self.event(i, NOBODY, What::Collided { with }, None);
        let share = self.ships[i].hp_max * 0.004 * hard.min(20.0);
        self.hurt_hull(i, share, Some(e), NOBODY, "wrecked in a collision");
    }

    /// Ships that are leaving, or have nothing left to fight with, get away once they are far enough.
    pub fn leave(&mut self, i: usize) {
        let s = &self.ships[i];
        // Between computers nobody changes their mind: an order to withdraw waits for the backup.
        if !s.able() || s.state == ShipState::Rebooting {
            return;
        }
        if s.armed && s.state != ShipState::Withdrawing {
            self.ships[i].flee_at = 0.0;
            return;
        }
        if s.flee_at <= 0.0 {
            self.ships[i].flee_at = self.t;
            return;
        }
        let d = self.nearest_foe(i);
        let long = self.t - s.flee_at;
        if s.state != ShipState::Withdrawing && long < 4.0 {
            return;
        }
        if d > 290.0 || d > 170.0 && long > 14.0 || long > 40.0 && d > 110.0 {
            let s = &mut self.ships[i];
            s.state = ShipState::Gone;
            s.target = Aim::None;
            self.event(i, NOBODY, What::Withdrew, None);
        }
    }
}
impl Design {
    fn carries_core(&self) -> bool {
        self.inside.iter().any(|p| p.part.starts_with("shield_core"))
    }
}
