//! Shooting: turrets that slew, tracers that take time to arrive, missiles that curve, beams that burn,
//! bombs that fall where the target was going to be, and the point defence that spoils it all.
use super::sim::*;
use super::*;
use crate::catalog::*;
use crate::design::*;
use crate::math::*;

/// How far a top gun can point below its own deck, in radians (15 degrees). Bottom guns mirror it.
pub const DEPRESS: f32 = 0.2618;
/// Missile racks launch to their own side, up to this far off the beam.
const RACK: f32 = 1.75;
/// How near a shell or a beam must pass to harm a fighter.
const CRAFT: f32 = 1.9;

impl World<'_> {
    /// Can this mount point along a ship-local direction?
    pub fn bears(face: Face, d: V3) -> bool {
        let up = asin(d.y / d.len().max(1e-4));
        match face {
            Face::Top => up >= -DEPRESS,
            Face::Bottom => up <= DEPRESS,
            Face::Port => atan2(d.x, -d.z).abs() < RACK,
            Face::Starboard => atan2(d.x, d.z).abs() < RACK,
        }
    }
    /// First rock on a line, as (distance, index).
    pub fn rock_on(&self, p: V3, dir: V3, reach: f32) -> Option<(f32, usize)> {
        let mut best: Option<(f32, usize)> = None;
        for (k, o) in self.rocks.iter().enumerate() {
            if self.rock_hp[k] < 0.0 {
                continue;
            }
            let rel = o.pos - p;
            let along = rel.dot(dir);
            let miss2 = rel.dot(rel) - along * along;
            let r2 = o.radius * o.radius;
            if along < 0.0 || miss2 >= r2 {
                continue;
            }
            let at = along - (r2 - miss2).sqrt();
            if at > 0.0 && at < reach && best.map_or(true, |b| at < b.0) {
                best = Some((at, k));
            }
        }
        best
    }
    /// One-sigma miss distance, in units, for a shot of flight time `tof` over `dist`.
    pub fn scatter_of(&self, i: usize, aim: Aim, dist: f32, tof: f32, part: &OutsidePart) -> f32 {
        let s = &self.ships[i];
        let far = if dist > 180.0 && s.has(Trait::LongEye) { 6.0 } else { 0.0 };
        let (giant, dodge, hull) = match aim {
            Aim::Ship(j) => {
                let o = &self.ships[j];
                let big = if s.has(Trait::GiantKiller) && o.hull.squares >= s.hull.squares { 5.0 } else { 0.0 };
                // A hull fighting the planet's pull cannot jump about.
                let low = if self.setup.env == Env::Giant { 1.0 - (-o.pos.y / 80.0).clamp(0.0, 0.6) } else { 1.0 };
                let pace = o.pace() * o.hunted();
                (big, o.nimble() * low * pace, o.hull.evade)
            }
            _ => (0.0, 0.0, 0.0),
        };
        let a = ((s.aim_stat() + far + giant) / 100.0).clamp(0.0, 1.0);
        let mut w = self.n.aim_base + self.n.aim_miss * (1.0 - a);
        if self.setup.env == Env::Dust {
            let bad = ((dist - 80.0) / 100.0).clamp(0.0, 1.5) * 0.8;
            // A beam lights up its own path through the dust, so its gunner sees where it went.
            let bad = if part.kind == OutsideKind::Beam { bad * 0.6 } else { bad };
            w *= 1.0 + if s.has(Trait::DustBorn) { bad * 0.5 } else { bad };
        }
        // Past what this ship can see for itself it is shooting on someone else's word.
        if dist > self.sight(i) {
            w *= 1.3;
        }
        // A mast tells the gunners how far off they were.
        if s.on[5] {
            w /= 1.0 + self.n.mast * s.sensor_aim;
        }
        // A heavy turret cannot follow a nimble hull; a light one can.
        let track = pow(45.0 / part.turn.max(5.0), self.n.track);
        // Waiting for the good shot is worth something.
        let calm = if s.order.fire == Fire::SaveAmmo { 0.8 } else { 1.0 };
        // Looking down on a ship shows all of it, and shells fall truer.
        let down = match aim {
            Aim::Ship(j) => 1.0 - self.n.high_ground * ((s.pos.y - self.ships[j].pos.y) / dist.max(20.0) * 2.5).clamp(0.0, 1.0),
            _ => 1.0,
        };
        let (own, wild) = (dist * w * part.spread * calm * down, self.n.evade * dodge * hull * (tof + if part.kind == OutsideKind::Beam { self.n.beam_lag } else { 0.0 }) * track * down);
        (own * own + wild * wild).sqrt()
    }
    /// Rough chance to hit, used by captains who save their shots.
    fn chance(&self, aim: Aim, sigma: f32, lag: f32) -> f32 {
        let (h, l) = match aim {
            Aim::Ship(j) => (self.ships[j].half.y, self.ships[j].half.x * 0.75),
            Aim::Base => (8.0, 14.0),
            _ => (1.0, 1.0),
        };
        let f = |r: f32| r / (r * r + 1.6 * sigma * sigma).sqrt();
        f(h) * f((l - lag * 0.5).max(1.0))
    }
    fn lead(&self, i: usize) -> f32 {
        (0.5 + 0.5 * (self.ships[i].aim_stat() - 20.0) / 65.0).clamp(0.2, 1.0)
    }
    pub fn shot(&mut self, shot: Shot) -> usize {
        self.shots.push(shot);
        self.shots.len() - 1
    }

    pub fn guns(&mut self, i: usize) {
        let s = &self.ships[i];
        if !s.able() {
            return;
        }
        let ready = s.thinking() && s.on[2] && self.t >= s.wait;
        let (order, main) = (s.order, s.target);
        for m in 0..self.ships[i].mounts.len() {
            let mt = &mut self.ships[i].mounts[m];
            if !mt.armed() {
                continue;
            }
            mt.cool -= DT;
            if !ready {
                mt.left = 0;
                continue;
            }
            match mt.part.kind {
                OutsideKind::Pd => self.point_defence(i, m),
                OutsideKind::Missile => self.rack(i, m, order, main),
                _ => self.turret(i, m, order, main),
            }
        }
        if ready {
            self.drop_bombs(i, main);
        }
    }
    /// The best thing for one mount to shoot at. Better computers let guns that cannot bear on the
    /// main target pick another.
    pub fn mount_aim(&self, i: usize, m: usize, main: Aim, sweep: f32) -> Aim {
        let s = &self.ships[i];
        let mt = &s.mounts[m];
        let from = s.world(mt.pos);
        let ok = |a: Aim| -> Option<f32> {
            if !self.aim_ok(a) {
                return None;
            }
            if let Aim::Ship(j) = a {
                if !self.ships[j].seen {
                    return None;
                }
            }
            let (p, _) = self.aim_pos(a)?;
            let d = p - from;
            let l = d.len();
            (l < mt.part.range * sweep && Self::bears(mt.face, s.local_dir(d))).then_some(l)
        };
        // Light guns and cutters swat at fighters by themselves; bigger guns only when told to.
        let light = mt.part.size == Size::S && matches!(mt.part.kind, OutsideKind::Gun | OutsideKind::Beam);
        let told = s.order.target == Target::Fighters && mt.part.size <= Size::M && mt.part.kind == OutsideKind::Gun;
        if told || light && s.pestered > 2.0 {
            let far = if told { 110.0 } else { 55.0 };
            let mut best: Option<(f32, Aim)> = None;
            for (k, c) in self.craft.iter().enumerate() {
                if c.side != s.side && c.alive && c.out {
                    if let Some(l) = ok(Aim::Craft(k)) {
                        if l < far && best.map_or(true, |b| l < b.0) {
                            best = Some((l, Aim::Craft(k)));
                        }
                    }
                }
            }
            if let Some(b) = best {
                return b.1;
            }
        }
        if ok(main).is_some() {
            return main;
        }
        if s.orders() < 2 {
            return Aim::None;
        }
        let mut best: Option<(f32, Aim)> = None;
        for (j, o) in self.ships.iter().enumerate() {
            if o.side != s.side && o.able() {
                if let Some(l) = ok(Aim::Ship(j)) {
                    if best.map_or(true, |b| l < b.0) {
                        best = Some((l, Aim::Ship(j)));
                    }
                }
            }
        }
        if best.is_none() && s.side == 0 {
            if let Some(l) = ok(Aim::Base) {
                best = Some((l, Aim::Base));
            }
        }
        best.map_or(Aim::None, |b| b.1)
    }
    fn turret(&mut self, i: usize, m: usize, order: Order, main: Aim) {
        let part = self.ships[i].mounts[m].part;
        if matches!(order.fire, Fire::HoldFire | Fire::MissilesOnly) {
            self.ships[i].mounts[m].left = 0;
            return;
        }
        if (self.tick as usize + m) % 8 == 0 || !self.aim_ok(self.ships[i].mounts[m].aim) {
            let a = self.mount_aim(i, m, main, 1.0);
            self.ships[i].mounts[m].aim = a;
        }
        let aim = self.ships[i].mounts[m].aim;
        let Some((tp, tv)) = self.aim_pos(aim) else { return };
        let s = &self.ships[i];
        let from = s.world(s.mounts[m].pos);
        let dist = tp.dist(from).max(1.0);
        let beam = part.kind == OutsideKind::Beam;
        let tof = if beam { 0.0 } else { dist / part.speed };
        let lead = if beam { 0.0 } else { self.lead(i) };
        let spot = tp + tv * (tof * lead);
        let dir = (spot - from).norm();
        let ld = s.local_dir(dir);
        let (yaw, pitch) = (atan2(ld.z, ld.x), asin(ld.y));
        let mt = &mut self.ships[i].mounts[m];
        let step = part.turn * PI / 180.0 * DT;
        let off = wrap(yaw - mt.yaw);
        mt.yaw = wrap(mt.yaw + off.clamp(-step, step));
        mt.pitch += (pitch - mt.pitch).clamp(-step, step);
        let laid = wrap(yaw - mt.yaw).abs() < 0.03 && (pitch - mt.pitch).abs() < 0.03;
        let bears = Self::bears(mt.face, ld);

        if mt.left > 0 && !beam {
            // The rest of a burst follows the first round.
            while self.ships[i].mounts[m].left > 0 && self.ships[i].mounts[m].next < self.t + DT {
                let at = self.ships[i].mounts[m].next.max(self.t);
                let mt = &mut self.ships[i].mounts[m];
                mt.left -= 1;
                mt.next = at + 0.085;
                if bears {
                    self.volley(i, m, aim, at, dist, spot, tof);
                }
            }
            return;
        }
        if mt.cool > 0.0 || !laid || !bears || dist > part.range {
            return;
        }
        let sigma = self.scatter_of(i, aim, dist, tof, part);
        let lag = tv.len() * tof * (1.0 - lead);
        if order.fire == Fire::SaveAmmo && part.ammo > 0.0 && self.chance(aim, sigma, lag) < 0.42 {
            return;
        }
        // Anyone but the simplest computer holds fire while a rock is in the way.
        if self.ships[i].orders() >= 2 && !self.rocks.is_empty() && self.rock_on(from, dir, dist - 4.0).is_some() {
            return;
        }
        if part.ammo > 0.0 && !self.ships[i].take_ammo(part.ammo) {
            return;
        }
        let jitter = self.rng.range(0.94, 1.06);
        let mt = &mut self.ships[i].mounts[m];
        mt.cool = part.reload * jitter * if order.fire == Fire::GunsOnly { self.n.one_kind } else { 1.0 };
        if beam {
            self.light_beam(i, m, aim, from, tp, dist, sigma);
        } else {
            let t = self.t;
            let mt = &mut self.ships[i].mounts[m];
            mt.left = part.rounds.max(1) - 1;
            mt.next = t + 0.085;
            self.volley(i, m, aim, t, dist, spot, tof);
        }
    }
    /// One tracer from each barrel.
    fn volley(&mut self, i: usize, m: usize, aim: Aim, at: f32, dist: f32, spot: V3, tof: f32) {
        let s = &self.ships[i];
        let part = s.mounts[m].part;
        let sigma = self.scatter_of(i, aim, dist, tof, part);
        let half = match aim {
            Aim::Ship(j) => self.ships[j].half,
            Aim::Base => v3(8.0, 2.0, 8.0),
            _ => V3::ZERO,
        };
        let rail = part.speed > 350.0;
        // Aim for the body of the ship, not always its middle.
        let body = match aim {
            Aim::Ship(j) => {
                let (a, b, c) = (self.rng.range(-0.75, 0.6), self.rng.range(-0.6, 0.6), self.rng.range(-0.4, 0.4));
                self.ships[j].world(v3(a * half.x, b * half.y, c * half.z)) - self.ships[j].pos
            }
            _ => V3::ZERO,
        };
        let miss = v3(self.gauss(), self.gauss(), self.gauss()) * sigma;
        let s = &self.ships[i];
        let slip = s.vel * (at - self.t);
        let (yaw, pitch) = (s.mounts[m].yaw, s.mounts[m].pitch);
        let (_, lu, ls) = Attitude { yaw, pitch }.axes();
        let fwd = Attitude { yaw, pitch }.axes().0;
        let n = part.barrels.max(1);
        let rounds = part.rounds.max(1);
        let hit = Hit {
            by: i as u8,
            kind: if rail { ShotKind::Rail } else { ShotKind::Gun },
            damage: part.damage / rounds as f32,
            weight: part.damage,
            pierce: part.pierce,
            burst: 0.0,
            from_dist: dist,
        };
        for b in 0..n {
            let col = (b % 2) as f32 - if n > 1 { 0.5 } else { 0.0 };
            let row = (b / 2) as f32 - if n > 2 { 0.5 } else { 0.0 };
            let muzzle = s_world(&self.ships[i], self.ships[i].mounts[m].pos + fwd * 1.6 + ls * (col * 0.7) + lu * (row * 0.6)) + slip;
            // Barrels are laid parallel, so a pair straddles the point of aim.
            let to = spot + body + miss + self.ships[i].axes.2 * (col * 0.5);
            self.fire_bullet(muzzle, to, part.speed, part.range * 1.15 + 40.0, at, aim, hit, i as u8, m as u8, part.size as u8);
        }
    }
    #[allow(clippy::too_many_arguments)]
    pub fn fire_bullet(&mut self, p0: V3, to: V3, speed: f32, reach: f32, at: f32, aim: Aim, hit: Hit, from: u8, mount: u8, size: u8) {
        let dir = (to - p0).norm();
        let flight = (p0.dist(to) + 75.0).min(reach.max(20.0));
        let rock = self.rock_on(p0, dir, flight);
        let len = rock.map_or(flight, |r| r.0);
        let end = at + len / speed;
        if let Aim::Ship(j) = aim {
            self.ships[j].tally.shot_at += 1;
        }
        if let Some(s) = self.ships.get_mut(from as usize) {
            s.tally.shots += 1;
        }
        let shot = self.shot(Shot {
            kind: hit.kind, size, from, mount,
            to: match aim { Aim::Ship(j) => j as u8, Aim::Base => BASE, _ => NOBODY },
            t0: at, t1: end, p0, p1: p0 + dir * len, path: vec![], outcome: if rock.is_some() { Outcome::Rock } else { Outcome::Miss },
        });
        self.bullets.push(Bullet { shot, p0, dir, speed, t0: at, end, rock: rock.map(|r| r.1), aim, checked: false, hit });
    }
    pub fn move_bullets(&mut self) {
        let now = self.t + DT;
        let mut k = 0;
        while k < self.bullets.len() {
            let b = self.bullets[k];
            let mut done = false;
            if !b.checked {
                let at = match b.aim {
                    Aim::Ship(j) if self.ships[j].state != ShipState::Gone => Some(self.ships[j].pos),
                    Aim::Craft(j) if self.craft[j].alive && self.craft[j].out => Some(self.craft[j].pos),
                    Aim::Base => self.base.as_ref().map(|b| b.pos),
                    _ => None,
                };
                match at {
                    None => self.bullets[k].checked = true,
                    Some(p) => {
                        // The moment it draws level with its target settles the matter.
                        let along = (p - b.p0).dot(b.dir).max(0.0);
                        let when = b.t0 + along / b.speed;
                        if when < now && when <= b.end + 0.06 {
                            self.bullets[k].checked = true;
                            if let Some((out, q)) = self.meet(&b, p, along) {
                                let s = &mut self.shots[b.shot];
                                s.outcome = out;
                                s.t1 = (b.t0 + (q - b.p0).dot(b.dir).max(0.5) / b.speed).max(b.t0 + 0.01);
                                s.p1 = q;
                                done = true;
                                self.score(&b.hit);
                            }
                        } else if when > b.end + 0.06 {
                            self.bullets[k].checked = true;
                        }
                    }
                }
            }
            if !done && now >= b.end {
                if let Some(r) = b.rock {
                    self.hit_rock(r, b.hit.damage, b.hit.by);
                }
                done = true;
            }
            if done {
                self.bullets.swap_remove(k);
            } else {
                k += 1;
            }
        }
    }
    fn score(&mut self, h: &Hit) {
        if let Some(s) = self.ships.get_mut(h.by as usize) {
            s.tally.hits += 1;
            s.tally.far_hits += (h.from_dist > 180.0) as u32;
        }
    }
    fn meet(&mut self, b: &Bullet, p: V3, along: f32) -> Option<(Outcome, V3)> {
        match b.aim {
            Aim::Ship(j) => {
                let back = along.min(30.0);
                let from = b.p0 + b.dir * (along - back);
                let r = self.strike(j, from, b.dir, back + 30.0, &b.hit);
                if r.is_some() {
                    self.ships[j].tally.hit_by += 1;
                }
                r
            }
            Aim::Craft(j) => {
                let q = b.p0 + b.dir * along;
                // Light shells are fused to burst close by.
                let light = b.hit.kind == ShotKind::Gun && self.shots[b.shot].size == Size::S as u8;
                if q.dist(p) > if light { 2.6 } else { CRAFT } {
                    return None;
                }
                self.hurt_craft(j, b.hit.damage * if light { self.n.swat } else { 1.0 }, b.hit.by);
                Some((Outcome::Fighter, q))
            }
            Aim::Base => {
                let r = self.base.as_ref().map_or(0.0, |b| b.radius);
                let q = b.p0 + b.dir * along;
                if q.dist(p) > r {
                    return None;
                }
                self.hurt_base(q, &b.hit);
                Some((Outcome::Base, q))
            }
            Aim::None => None,
        }
    }
    pub fn hurt_craft(&mut self, k: usize, d: f32, by: u8) {
        let c = &mut self.craft[k];
        if !c.alive {
            return;
        }
        c.hp -= d;
        if c.hp <= 0.0 {
            c.alive = false;
            let o = c.owner;
            self.event(o, by, What::FighterLost, None);
        }
    }
    /// Hulks with live ammo aboard take a few hits, then take everyone nearby with them.
    pub fn hit_rock(&mut self, r: usize, dmg: f32, by: u8) {
        if self.rock_hp[r] < 0.0 || self.rocks[r].kind < 48 || self.rocks[r].kind >= 100 {
            return;
        }
        self.rock_hp[r] -= dmg;
        if self.rock_hp[r] >= 0.0 {
            return;
        }
        self.rock_hp[r] = -1.0;
        let (at, big) = (self.rocks[r].pos, self.rocks[r].radius);
        let e = self.event(NOBODY as usize, by, What::HulkExploded { hulk: r as u16 }, None);
        for i in 0..self.ships.len() {
            let d = self.ships[i].pos.dist(at);
            let reach = big + 42.0;
            if d < reach && self.ships[i].here() {
                let force = 60.0 * (1.0 - d / reach) + 14.0;
                let dir = (self.ships[i].pos - at).norm();
                let hit = Hit { by, kind: ShotKind::Missile, damage: force, weight: 20.0, pierce: 0.8, burst: 2.0, from_dist: d };
                let events = self.events.len();
                self.strike(i, at, dir, d + 30.0, &hit);
                // Whatever that broke, the hulk broke.
                for k in events..self.events.len() {
                    if self.events[k].cause.is_none() {
                        self.events[k].cause = Some(e);
                    }
                }
            }
        }
        for k in 0..self.craft.len() {
            if self.craft[k].alive && self.craft[k].out && self.craft[k].pos.dist(at) < big + 22.0 {
                self.hurt_craft(k, 30.0, by);
            }
        }
    }

    // ---- beams ------------------------------------------------------------------------------
    #[allow(clippy::too_many_arguments)]
    fn light_beam(&mut self, i: usize, m: usize, aim: Aim, from: V3, tp: V3, dist: f32, sigma: f32) {
        let part = self.ships[i].mounts[m].part;
        let half = match aim {
            Aim::Ship(j) => self.ships[j].half,
            Aim::Craft(_) => V3::ZERO,
            _ => v3(5.0, 1.0, 5.0),
        };
        let miss = v3(self.gauss(), self.gauss(), self.gauss()) * (sigma * 0.75);
        let at = v3(self.rng.range(-0.7, 0.55) * half.x, self.rng.range(-0.55, 0.55) * half.y, self.rng.range(-0.4, 0.4) * half.z)
            + match aim {
                Aim::Ship(j) => self.ships[j].local_dir(miss),
                _ => miss,
            };
        // Light spreads with distance, and burning dust eats it.
        let mut force = 1.0 - 0.28 * (dist / part.range).min(1.0);
        if self.setup.env == Env::Dust {
            force *= 0.92;
        }
        let hit = Hit { by: i as u8, kind: ShotKind::Beam, damage: part.damage * force * DT / part.hold.max(DT), weight: part.damage, pierce: part.pierce, burst: 0.0, from_dist: dist };
        self.ships[i].tally.shots += 1;
        let shot = self.shot(Shot {
            kind: ShotKind::Beam, size: part.size as u8, from: i as u8, mount: m as u8,
            to: match aim { Aim::Ship(j) => j as u8, Aim::Base => BASE, _ => NOBODY },
            t0: self.t, t1: self.t + part.hold, p0: from, p1: tp, path: vec![], outcome: Outcome::Miss,
        });
        if let Aim::Ship(j) = aim {
            self.ships[j].tally.shot_at += 1;
        }
        self.beams.push(Beam { shot, ship: i, mount: m, aim, at, until: self.t + part.hold, hit });
    }
    pub fn burn_beams(&mut self) {
        let mut k = 0;
        while k < self.beams.len() {
            let b = &self.beams[k];
            let (i, m, aim, at, shot, hit) = (b.ship, b.mount, b.aim, b.at, b.shot, b.hit);
            let s = &self.ships[i];
            let from = s.world(s.mounts[m].pos);
            let live = s.thinking() && s.on[2] && s.mounts[m].alive() && self.t < b.until - 1e-4 && self.aim_pos(aim).is_some();
            let to = match aim {
                Aim::Ship(j) => self.ships[j].world(at),
                Aim::Craft(j) => self.craft[j].pos,
                Aim::Base => self.base.as_ref().map_or(V3::ZERO, |b| b.pos) + at,
                Aim::None => from,
            };
            let dir = (to - from).norm();
            let dist = from.dist(to);
            let first = self.shots[shot].path.is_empty();
            let live = live && Self::bears(s.mounts[m].face, s.local_dir(dir));
            let mut end = to + dir * 60.0;
            let mut out = Outcome::Miss;
            if live {
                if let Some((q, r)) = self.rock_on(from, dir, dist) {
                    end = from + dir * q;
                    out = Outcome::Rock;
                    self.hit_rock(r, hit.damage, hit.by);
                } else {
                    let r = match aim {
                        Aim::Ship(j) if self.ships[j].state != ShipState::Gone => {
                            let back = dist.min(30.0);
                            self.strike(j, to - dir * back, dir, back + 30.0, &hit)
                        }
                        Aim::Base => {
                            let near = self.base.as_ref().is_some_and(|b| at.len() < b.radius && b.standing());
                            near.then(|| {
                                self.hurt_base(to, &hit);
                                (Outcome::Base, to)
                            })
                        }
                        // A fighter is hurt while the beam rests on it.
                        Aim::Craft(j) if at.len() < CRAFT && self.aim_ok(aim) => {
                            self.hurt_craft(j, hit.damage, hit.by);
                            Some((Outcome::Fighter, to))
                        }
                        _ => None,
                    };
                    if let Some((o, q)) = r {
                        end = q;
                        out = o;
                        // One beam, one hit, whenever it first bites.
                        if first || matches!(self.shots[shot].outcome, Outcome::Miss | Outcome::Rock) {
                            self.score(&hit);
                            if let Aim::Ship(j) = aim {
                                self.ships[j].tally.hit_by += 1;
                            }
                        }
                    }
                }
                let sh = &mut self.shots[shot];
                if first {
                    sh.p1 = end;
                }
                if first || out == Outcome::Hull || sh.outcome == Outcome::Miss || sh.outcome == Outcome::Rock && out != Outcome::Miss {
                    sh.outcome = out;
                }
                sh.path = vec![from, end];
                k += 1;
            } else {
                let t = self.t;
                let sh = &mut self.shots[shot];
                sh.t1 = t.max(sh.t0 + 0.05);
                if sh.path.is_empty() {
                    sh.path = vec![sh.p0, sh.p1];
                }
                self.beams.swap_remove(k);
            }
        }
    }

    // ---- missiles and bombs -----------------------------------------------------------------
    fn rack(&mut self, i: usize, m: usize, order: Order, main: Aim) {
        let part = self.ships[i].mounts[m].part;
        if self.ships[i].mounts[m].left > 0 {
            while self.ships[i].mounts[m].left > 0 && self.ships[i].mounts[m].next < self.t + DT {
                let at = self.ships[i].mounts[m].next.max(self.t);
                if !self.ships[i].take_ammo(part.ammo) {
                    self.ships[i].mounts[m].left = 0;
                    break;
                }
                let mt = &mut self.ships[i].mounts[m];
                mt.left -= 1;
                mt.next = at + if part.tubes > 8 { 0.09 } else { 0.14 };
                self.launch(i, m, at);
            }
            return;
        }
        if self.ships[i].mounts[m].cool > 0.0 || matches!(order.fire, Fire::HoldFire | Fire::GunsOnly) || self.ships[i].ammo < part.ammo {
            return;
        }
        if (self.tick as usize + m) % 4 != 0 {
            return;
        }
        let near = if order.fire == Fire::SaveAmmo { 0.6 } else { 0.92 };
        let a = self.mount_aim(i, m, main, near);
        if a == Aim::None {
            return;
        }
        let jitter = self.rng.range(0.94, 1.06);
        let (t, one) = (self.t, self.n.one_missiles);
        let s = &mut self.ships[i];
        let mt = &mut s.mounts[m];
        mt.aim = a;
        mt.left = part.tubes.max(1);
        mt.next = t;
        mt.cool = part.reload * jitter * if order.fire == Fire::MissilesOnly { one } else { 1.0 };
    }
    fn launch(&mut self, i: usize, m: usize, at: f32) {
        let s = &self.ships[i];
        let mt = &s.mounts[m];
        let part = mt.part;
        let aim = mt.aim;
        let out = if mt.face == Face::Port { -1.0 } else { 1.0 };
        let tube = mt.left as f32;
        let from = s.world(mt.pos + v3((tube % 4.0 - 1.5) * 0.35, ((tube * 0.5).floor() % 2.0 - 0.5) * 0.7, out * 0.5));
        // Away from the hull first, fanning a little; the seeker brings it round.
        let fan = v3(self.rng.range(0.15, 0.8), self.rng.range(-0.55, 0.65), out);
        let s = &self.ships[i];
        let (f, u, r) = s.axes;
        let dir = (f * fan.x + u * fan.y + r * fan.z).norm();
        let big = part.speed < 50.0;
        let vel = s.vel + dir * (part.speed * 0.35);
        let dist = self.aim_pos(aim).map_or(100.0, |a| a.0.dist(from));
        let hit = Hit {
            by: i as u8,
            kind: if big { ShotKind::Torpedo } else { ShotKind::Missile },
            damage: part.damage, weight: part.damage, pierce: part.pierce, burst: part.burst, from_dist: dist,
        };
        self.seeker(from, vel, part.speed, part.turn, part.range * 1.35 / part.speed, if big { 3.0 } else { 1.0 }, aim, hit, at, m as u8, part.size as u8);
    }
    #[allow(clippy::too_many_arguments)]
    fn seeker(&mut self, from: V3, vel: V3, speed: f32, turn: f32, life: f32, hp: f32, aim: Aim, hit: Hit, at: f32, mount: u8, size: u8) {
        if let Aim::Ship(j) = aim {
            self.ships[j].tally.shot_at += 1;
        }
        let shot = self.shot(Shot {
            kind: hit.kind, size, from: hit.by, mount,
            to: match aim { Aim::Ship(j) => j as u8, Aim::Base => BASE, _ => NOBODY },
            t0: at, t1: at, p0: from, p1: from, path: vec![], outcome: Outcome::Miss,
        });
        self.ships[hit.by as usize].tally.shots += 1;
        let side = self.ships[hit.by as usize].side;
        self.seekers.push(Seeker {
            shot, side, pos: from, vel, speed, turn, born: at, life, hp, lock: turn > 0.0, aim, trail: vec![from], hit, rolled: false, veer: None, dead: false,
        });
    }
    fn drop_bombs(&mut self, i: usize, main: Aim) {
        let s = &mut self.ships[i];
        s.bomb_cool -= DT;
        if s.bombs <= 0 || s.bomb_cool > 0.0 || !s.rooms.iter().any(|r| r.part.kind == InsideKind::BombBay && r.alive()) || s.order.fire == Fire::HoldFire {
            return;
        }
        let Some((tp, tv)) = self.aim_pos(main) else { return };
        if matches!(main, Aim::Craft(_)) || !self.aim_ok(main) {
            return;
        }
        let bomb = &self.c.bomb;
        let s = &self.ships[i];
        let from = s.pos - s.axes.1 * (s.half.y + 0.8);
        let dist = from.dist(tp);
        if dist > bomb.range {
            return;
        }
        // Bombs keep the ship's own speed and coast. Where will the target be?
        let lead = self.lead(i);
        let tof = dist / (bomb.speed + 6.0);
        let spot = tp + tv * (tof * lead);
        let slack = match main {
            Aim::Ship(j) => {
                let o = &self.ships[j];
                let wild = o.nimble() * o.hull.evade * self.n.bomb_dodge + tv.len() * (1.0 - lead);
                if self.ships[i].orders() >= 2 && wild * tof > o.half.x + 10.0 {
                    return; // No use throwing bombs at something that will not be there.
                }
                wild * tof * 0.5
            }
            _ => 2.0,
        };
        let miss = v3(self.gauss(), self.gauss() * 0.4, self.gauss()) * (slack * 0.5 + 1.0);
        let dir = (spot + miss - from).norm();
        let jitter = self.rng.range(0.9, 1.1);
        let s = &mut self.ships[i];
        s.bombs -= 1;
        s.bomb_cool = bomb.reload * jitter;
        if s.bombs == 0 {
            s.set_armed();
        }
        let hit = Hit { by: i as u8, kind: ShotKind::Bomb, damage: bomb.damage, weight: bomb.damage, pierce: bomb.pierce, burst: bomb.burst, from_dist: dist };
        self.seeker(from, dir * (bomb.speed + 6.0), bomb.speed + 6.0, 0.0, (dist + 30.0) / bomb.speed, 2.0, main, hit, self.t, NOBODY, 1);
    }
    pub fn move_seekers(&mut self) {
        let ice = self.setup.env == Env::Ice;
        for k in 0..self.seekers.len() {
            let q = &self.seekers[k];
            if q.dead {
                continue;
            }
            let (aim, age) = (q.aim, self.t - q.born);
            let goal = self.aim_pos(aim);
            let there = match aim {
                Aim::Ship(j) => self.ships[j].state != ShipState::Gone,
                a => self.aim_ok(a),
            };
            // Ice glints: seekers lose what they were following.
            let slip = ice && q.lock && self.tick % 20 == 0 && self.rng.chance(0.13);
            let q = &mut self.seekers[k];
            if !there || slip {
                q.lock = false;
            }
            let guided = q.turn > 0.0;
            if guided {
                let sp = (q.vel.len() + q.speed * 1.1 * DT).min(q.speed);
                let mut dir = q.vel.norm();
                let want = match (q.veer, goal) {
                    (Some(w), _) => Some((w, 1.5)),
                    (None, Some((p, v))) if q.lock && age > 0.35 => {
                        let d = p.dist(q.pos);
                        Some(((p + v * (d / q.speed).min(1.6) - q.pos).norm(), if age < 1.1 { 0.8 } else { 1.0 }))
                    }
                    _ => None,
                };
                if let Some((want, k)) = want {
                    let step = q.turn * DT * k;
                    let c = dir.dot(want).clamp(-1.0, 1.0);
                    let ang = atan2((1.0 - c * c).max(0.0).sqrt(), c);
                    if ang > 1e-3 {
                        let side = (want - dir * c).norm();
                        let a = ang.min(step);
                        dir = (dir * cos(a) + side * sin(a)).norm();
                    }
                }
                q.vel = dir * sp;
            }
            let (from, vel) = (q.pos, q.vel);
            let sp = vel.len().max(1.0);
            let dir = vel * (1.0 / sp);
            let step = sp * DT;
            q.pos = from + vel * DT;
            q.trail.push(q.pos);
            let (hit, pos) = (q.hit, q.pos);
            // Anything in the way?
            if let Some((at, r)) = self.rock_on(from, dir, step) {
                self.hit_rock(r, hit.damage, hit.by);
                self.finish(k, Outcome::Rock, from + dir * at);
                continue;
            }
            match aim {
                Aim::Ship(j) if there => {
                    let d = self.ships[j].pos.dist(pos);
                    let o = &self.ships[j];
                    if guided && !self.seekers[k].rolled && d < o.radius + 9.0 {
                        // Last moment: a nimble ship may slip it.
                        let p = (o.nimble() * o.hull.evade * 0.42 * o.hunted()).clamp(0.0, 0.7);
                        let gone = self.rng.chance(p);
                        let q = &mut self.seekers[k];
                        q.rolled = true;
                        if gone {
                            q.lock = false;
                            q.life = q.life.min(age + 1.2);
                            let a = if (q.shot & 1) == 0 { 0.5 } else { -0.5 };
                            let up = v3(0.0, 1.0, 0.0);
                            q.veer = Some((dir + up * (a * 1.6) + dir.cross(up) * (a * 2.0)).norm());
                            continue;
                        }
                    }
                    if d < self.ships[j].radius + step + 1.0 && self.seekers[k].lock | !guided {
                        if let Some((out, at)) = self.strike(j, from, dir, step + 0.6, &hit) {
                            self.ships[j].tally.hit_by += 1;
                            self.score(&hit);
                            self.finish(k, out, at);
                            continue;
                        }
                    }
                }
                Aim::Base => {
                    let near = self.base.as_ref().is_some_and(|b| b.pos.dist(pos) < b.radius * 0.6);
                    if near {
                        self.hurt_base(pos, &hit);
                        self.score(&hit);
                        self.finish(k, Outcome::Base, pos);
                        continue;
                    }
                }
                _ => {}
            }
            if age > self.seekers[k].life {
                self.finish(k, Outcome::Miss, pos);
            }
        }
        self.seekers.retain(|q| !q.dead);
    }
    /// Ends a missile's life and writes its track into the record.
    pub fn finish(&mut self, k: usize, out: Outcome, at: V3) {
        let now = self.t + DT;
        let q = &mut self.seekers[k];
        q.dead = true;
        *q.trail.last_mut().unwrap() = at;
        let sh = &mut self.shots[q.shot];
        sh.outcome = out;
        sh.p1 = at;
        // Trail points are a tick apart from the first full tick on.
        let first = now - (q.trail.len() - 1) as f32 * DT;
        sh.t0 = sh.t0.min(now - 0.01);
        sh.t1 = now;
        let n = (((sh.t1 - sh.t0) * 5.0).ceil() as usize).clamp(1, 60);
        let mut path = Vec::with_capacity(n);
        for j in 1..=n {
            let t = sh.t0 + (sh.t1 - sh.t0) * j as f32 / (n + 1) as f32;
            let u = ((t - first) / DT).clamp(0.0, (q.trail.len() - 1) as f32);
            let a = (u.floor() as usize).min(q.trail.len().saturating_sub(2));
            let f = u - a as f32;
            let (p, r) = (q.trail[a], q.trail[(a + 1).min(q.trail.len() - 1)]);
            path.push(p + (r - p) * f);
        }
        sh.path = path;
        q.trail = vec![V3::ZERO];
    }

    // ---- point defence ----------------------------------------------------------------------
    fn point_defence(&mut self, i: usize, m: usize) {
        if self.ships[i].mounts[m].cool > 0.0 {
            return;
        }
        let s = &self.ships[i];
        let mt = &s.mounts[m];
        let part = mt.part;
        if s.order.fire == Fire::HoldFire || s.ammo < part.ammo {
            return;
        }
        let from = s.world(mt.pos);
        let side = s.side;
        let mut best: Option<(f32, bool, usize)> = None;
        for (k, q) in self.seekers.iter().enumerate() {
            if q.side == side || q.dead {
                continue;
            }
            let d = q.pos - from;
            let l = d.len();
            // Those coming for this ship matter most.
            let v = l + if q.aim == Aim::Ship(i) { 0.0 } else { 40.0 };
            if l < part.range && Self::bears(mt.face, s.local_dir(d)) && best.map_or(true, |b| v < b.0) {
                best = Some((v, true, k));
            }
        }
        let fighters_first = s.order.target == Target::Fighters;
        if best.map_or(true, |b| b.0 > 45.0 || fighters_first) {
            for (k, c) in self.craft.iter().enumerate() {
                if c.side == side || !c.alive || !c.out {
                    continue;
                }
                let d = c.pos - from;
                let l = d.len();
                if l < part.range * 0.85 && Self::bears(mt.face, s.local_dir(d)) && best.map_or(true, |b| l < b.0) {
                    best = Some((l, false, k));
                }
            }
        }
        let Some((_, missile, k)) = best else { return };
        if !self.ships[i].take_ammo(part.ammo) {
            return;
        }
        let aim = self.ships[i].aim_stat() / 100.0;
        let to = if missile { self.seekers[k].pos } else { self.craft[k].pos };
        let dist = from.dist(to);
        let p = part.intercept * (0.55 + 0.55 * aim) * (1.0 - 0.45 * dist / part.range) * if missile { 0.62 } else { 0.42 };
        let good = self.rng.chance(p);
        let jitter = self.rng.range(0.85, 1.15);
        self.ships[i].mounts[m].cool = part.reload * jitter;
        let miss = if good { V3::ZERO } else { v3(self.gauss(), self.gauss(), self.gauss()) * 1.6 };
        let ahead = if missile { self.seekers[k].vel } else { self.craft[k].vel } * (dist / 320.0);
        self.shot(Shot {
            kind: ShotKind::Pd, size: part.size as u8, from: i as u8, mount: m as u8, to: NOBODY, t0: self.t, t1: self.t + (dist / 320.0).max(0.03), p0: from,
            p1: to + ahead + miss, path: vec![],
            outcome: if !good { Outcome::Miss } else if missile { Outcome::Intercepted } else { Outcome::Fighter },
        });
        if !good {
            return;
        }
        if missile {
            self.seekers[k].hp -= 1.0;
            if self.seekers[k].hp <= 0.0 {
                self.finish(k, Outcome::Intercepted, to);
            }
        } else {
            self.hurt_craft(k, part.damage * 1.4, i as u8);
            if part.burst > 0.0 {
                for j in 0..self.craft.len() {
                    if j != k && self.craft[j].side != side && self.craft[j].out && self.craft[j].pos.dist(to) < part.burst {
                        self.hurt_craft(j, part.damage * 0.8, i as u8);
                    }
                }
            }
        }
    }

    // ---- base turrets -----------------------------------------------------------------------
    pub fn base_guns(&mut self) {
        let Some(b) = self.base.as_ref() else { return };
        let n = b.guns.len();
        let reach = self.n.turret_range * if self.setup.env == Env::Dust { 0.8 } else { 1.0 };
        for g in 0..n {
            let b = self.base.as_mut().unwrap();
            let gun = &mut b.guns[g];
            if gun.hp <= 0.0 {
                continue;
            }
            gun.cool -= DT;
            let pos = gun.pos;
            if (self.tick as usize + g * 5) % 20 == 0 || !self.aim_ok(self.base.as_ref().unwrap().guns[g].aim) {
                let mut best: Option<(f32, usize)> = None;
                for (j, o) in self.ships.iter().enumerate() {
                    if o.side == 0 && o.able() {
                        let d = o.pos.dist(pos) - if o.hull.class == HullClass::Bomber { 40.0 } else { 0.0 } + (g as f32 * 7.0) % 20.0;
                        if d < reach && best.map_or(true, |b| d < b.0) && (o.pos - pos).norm().y > -0.35 {
                            best = Some((d, j));
                        }
                    }
                }
                self.base.as_mut().unwrap().guns[g].aim = best.map_or(Aim::None, |b| Aim::Ship(b.1));
            }
            let gun = &self.base.as_ref().unwrap().guns[g];
            let (aim, left, next, cool) = (gun.aim, gun.left, gun.next, gun.cool);
            let Aim::Ship(j) = aim else { continue };
            let fire = left > 0 && next < self.t + DT || left <= 0 && cool <= 0.0;
            if !fire {
                continue;
            }
            let at = if left > 0 { next.max(self.t) } else { self.t };
            let o = &self.ships[j];
            let dist = o.pos.dist(pos);
            let tof = dist / 200.0;
            let sigma = dist * (self.n.aim_base + self.n.aim_miss * 0.42) + self.n.evade * o.nimble() * o.hull.evade * tof;
            let miss = v3(self.gauss(), self.gauss(), self.gauss()) * sigma;
            let o = &self.ships[j];
            let spot = o.pos + o.vel * (tof * 0.7) + miss;
            let hit = Hit { by: BASE, kind: ShotKind::BaseGun, damage: self.n.turret_damage / 5.0, weight: self.n.turret_damage, pierce: 1.4, burst: 0.0, from_dist: dist };
            self.fire_bullet(pos + v3(0.0, 1.5, 0.0), spot, 200.0, 300.0, at, aim, hit, BASE, g as u8, 2);
            let reload = self.n.turret_reload * self.rng.range(0.9, 1.1);
            let gun = &mut self.base.as_mut().unwrap().guns[g];
            if left > 0 {
                gun.left -= 1;
            } else {
                gun.left = 4;
                gun.cool = reload;
            }
            gun.next = at + 0.09;
        }
    }
}
fn s_world(s: &Ship, l: V3) -> V3 {
    s.world(l)
}
