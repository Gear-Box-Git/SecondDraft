//! What a hit does: shield arc, armour on that face, then the real squares along its path.
use super::sim::*;
use super::*;
use crate::catalog::*;
use crate::math::*;

impl World<'_> {
    /// Follows a shot that starts at `p` (world), flies along `dir` for `reach`, and may meet ship `i`.
    /// Returns what stopped it and where, or `None` if it passes by.
    pub fn strike(&mut self, i: usize, p: V3, dir: V3, reach: f32, hit: &Hit) -> Option<(Outcome, V3)> {
        let s = &self.ships[i];
        let lp = s.local_dir(p - s.pos);
        let ld = s.local_dir(dir);
        let (t0, t1) = through_box(lp, ld, s.half, reach)?;
        // First solid square on the way in: the hull is not a box, so shots can still slip past the bow.
        let mut at = None;
        let mut k = t0;
        while k <= t1 {
            let q = lp + ld * k;
            let (d, x, z) = self.square(i, q);
            if self.ships[i].cell(d, x, z) != OUT {
                at = Some(k);
                break;
            }
            k += 0.4;
        }
        let k = at?;
        let entry = lp + ld * k;
        let arc = arc_of(-ld);
        let mut left = hit.damage;
        let s = &mut self.ships[i];
        s.rattled += hit.damage / s.hp_max;

        // 1. The shield over that side.
        if s.shield[arc] > 0.0 {
            let soak = left.min(s.shield[arc]);
            left -= soak;
            let s = &mut self.ships[i];
            s.shield[arc] -= soak;
            s.tally.taken += soak * 0.25;
            if s.shield[arc] <= 0.01 {
                s.shield[arc] = 0.0;
                s.fails[arc] += 1;
                s.down_until[arc] = self.t + self.n.shield_wait;
                let e = self.event(i, hit.by, What::ShieldArcDown { arc: arc as u8 }, None);
                self.ships[i].down_ev[arc] = Some(e);
            }
            self.credit(hit.by, soak * 0.25);
            if left < hit.damage * 0.25 {
                let s = &self.ships[i];
                return Some((Outcome::Shield, s.world(entry - ld * 1.5)));
            }
        }
        let point = self.ships[i].world(entry);
        let mut cause = self.ships[i].down_ev[arc];

        // 2. Something bolted to the outside may be in the way.
        let s = &self.ships[i];
        let mut met = None;
        for (m, mt) in s.mounts.iter().enumerate() {
            if !mt.alive() || mt.part.kind == OutsideKind::Armour {
                continue;
            }
            let r = match mt.part.size {
                Size::S => 0.8,
                Size::M => 1.15,
                _ => 1.6,
            } + hit.burst * 0.5;
            let along = (mt.pos - lp).dot(ld);
            if along > 0.0 && along < k + 1.5 && (lp + ld * along - mt.pos).len() < r {
                met = Some(m);
                break;
            }
        }
        if let Some(m) = met {
            let took = (left * 0.65).min(self.ships[i].mounts[m].hp);
            left -= took;
            self.hurt_mount(i, m, took, cause, hit.by);
        }

        // 3. Armour on the face it came through.
        let face = self.face_of(i, entry, ld);
        let side_on = ld.x.abs() < 0.85;
        let mut plate = 0.0;
        let mut first = None;
        for (m, mt) in self.ships[i].mounts.iter().enumerate() {
            if mt.part.kind == OutsideKind::Armour && mt.face == face && mt.alive() {
                plate += mt.part.armour;
                first = first.or(Some(m));
            }
        }
        if let Some(m) = first {
            // Late in a fight the bolts have worked loose.
            let loose = if self.t > self.n.shield_tires { self.n.plate_tired } else { 1.0 };
            let a = plate * self.n.armour * loose * if side_on { 1.0 } else { 0.5 };
            let stop = left * a / (a + hit.weight);
            let mt = &mut self.ships[i].mounts[m];
            let stop = stop.min(mt.hp);
            mt.hp -= stop;
            left -= stop;
            let gone = mt.hp <= 0.0;
            self.credit(hit.by, stop * 0.25);
            if gone {
                self.ships[i].mounts[m].hp = 0.0;
                let e = self.event(i, hit.by, What::PlateGone { mount: m as u16 }, cause);
                self.ships[i].plate_ev[face as usize] = Some(e);
                self.ships[i].dirty = true;
            }
            if left < hit.damage * 0.3 {
                return Some((Outcome::Armour, point));
            }
        } else if let Some(e) = self.ships[i].plate_ev[face as usize] {
            cause = Some(cause.map_or(e, |c| c.max(e)));
        }

        // 4. Inside. A burst sends several thinner rays; a slug sends one.
        let rays: &[(f32, f32)] = if hit.burst >= 1.5 {
            &[(0.0, 0.0), (1.4, 0.0), (-1.4, 0.0), (0.0, 1.0), (0.0, -1.0), (2.4, 0.6), (-2.4, -0.6)]
        } else if hit.burst >= 0.5 {
            &[(0.0, 0.0), (1.2, 0.0), (-1.2, 0.0), (0.0, 0.9), (0.0, -0.9)]
        } else {
            &[(0.0, 0.0)]
        };
        let side = if ld.x.abs() > 0.7 { v3(0.0, 0.0, 1.0) } else { v3(1.0, 0.0, 0.0) };
        let up = ld.cross(side).norm();
        let across = up.cross(ld).norm();
        let hole = self.hole(i, entry, ld, left);
        let mut cells: Vec<(i8, i8)> = vec![];
        let deck = self.square(i, entry).0.max(0) as u8;
        let before = self.ships[i].holes[hole].ev;
        // Give the hole its event first when it is big enough, so that later damage can point at it.
        let grown = self.ships[i].holes[hole].sum;
        let told = self.ships[i].holes[hole].told;
        let tell = grown >= 5.0 && (before.is_none() || grown > told * 2.6);
        let mut ev = before.or(cause);
        if tell {
            self.path_cells(i, entry, ld, left, hit.pierce, &mut cells);
            let e = self.event(
                i,
                hit.by,
                What::Breach { at: entry, dir: ld, deck, cells, size: (0.45 + grown.sqrt() * 0.16).min(3.2) },
                cause,
            );
            let h = &mut self.ships[i].holes[hole];
            h.ev = Some(e);
            h.told = grown;
            ev = Some(e);
        }
        let each = left / rays.len() as f32;
        for (a, b) in rays {
            self.walk(i, entry + across * *a + up * *b, ld, each, hit, ev);
            if !self.ships[i].here() {
                break;
            }
        }
        Some((Outcome::Hull, point))
    }

    fn square(&self, i: usize, q: V3) -> (i32, i32, i32) {
        let s = &self.ships[i];
        let h = self.c.deck_height;
        // A hair inside, so that a hit on the plating counts for the deck behind it.
        let y = (q.y * 0.999 + s.half.y) / h;
        let x = q.x * 0.999 + s.half.x;
        let z = q.z * 0.999 + s.half.z;
        (y.floor() as i32, x.floor() as i32, z.floor() as i32)
    }
    fn face_of(&self, i: usize, e: V3, d: V3) -> Face {
        let s = &self.ships[i];
        let (_, x, _) = self.square(i, e);
        let w = s.hull.decks.iter().map(|k| { let c = x - k.offset; if c >= 0 { k.widths.get(c as usize).copied().unwrap_or(0) } else { 0 } }).max().unwrap_or(2).max(1) as f32;
        let (ny, nz) = (e.y / s.half.y, e.z / (w * 0.5));
        let top = ny.abs() > nz.abs() && d.y.abs() > 0.12 && d.y * e.y < 0.0;
        match (top, e.y > 0.0, e.z < 0.0) {
            (true, true, _) => Face::Top,
            (true, false, _) => Face::Bottom,
            (false, _, true) => Face::Port,
            _ => Face::Starboard,
        }
    }
    fn hole(&mut self, i: usize, at: V3, dir: V3, dmg: f32) -> usize {
        let deck = self.square(i, at).0.max(0) as usize;
        let s = &mut self.ships[i];
        let _ = dir;
        let near = s.holes.iter().position(|h| h.deck == deck && (h.at - at).len() < 1.9);
        let k = near.unwrap_or_else(|| {
            s.holes.push(Hole { at, deck, sum: 0.0, told: 0.0, ev: None });
            s.holes.len() - 1
        });
        s.holes[k].sum += dmg;
        k
    }
    fn path_cells(&self, i: usize, at: V3, dir: V3, dmg: f32, pierce: f32, out: &mut Vec<(i8, i8)>) {
        let (deck, ..) = self.square(i, at);
        let (mut q, mut left, mut last) = (at, dmg.max(4.0), (OUT as i32, 0, 0));
        for _ in 0..60 {
            let c = self.square(i, q);
            if c != last {
                last = c;
                let k = self.ships[i].cell(c.0, c.1, c.2);
                if k == OUT || left <= 0.0 || out.len() >= 14 {
                    break;
                }
                if c.0 == deck {
                    out.push((c.1 as i8, c.2 as i8));
                }
                left -= self.soak(i, k, pierce);
            }
            q += dir * 0.35;
        }
    }
    /// How much one square can take out of a shot.
    fn soak(&self, i: usize, k: u16, pierce: f32) -> f32 {
        if k >= EMPTY {
            return self.n.empty_soak / pierce;
        }
        let r = &self.ships[i].rooms[k as usize];
        if r.alive() {
            r.max / r.cells.len().max(1) as f32 * self.n.soak / pierce
        } else {
            self.n.empty_soak * 0.6 / pierce
        }
    }
    /// One ray through the squares.
    fn walk(&mut self, i: usize, at: V3, dir: V3, dmg: f32, hit: &Hit, ev: Option<u32>) {
        let (mut q, mut left, mut last) = (at, dmg, (i32::MIN, 0, 0));
        let mut inside = false;
        let mut hull = 0.0;
        for _ in 0..90 {
            let c = self.square(i, q);
            q += dir * 0.35;
            if c == last {
                continue;
            }
            last = c;
            let k = self.ships[i].cell(c.0, c.1, c.2);
            if k == OUT {
                if inside {
                    break;
                }
                continue;
            }
            if !inside {
                // A thick hull stops part of every shot in its plating, before any room.
                let skin = left * self.ships[i].hull.skin;
                left -= skin;
                hull += skin * self.n.hull_empty;
            }
            inside = true;
            let take = left.min(self.soak(i, k, hit.pierce));
            left -= take;
            if k < EMPTY && self.ships[i].rooms[k as usize].alive() {
                hull += take * self.n.hull_room;
                self.hurt_room(i, k as usize, take, ev, hit.by, false);
                let room = &self.ships[i].rooms[k as usize];
                if room.alive() {
                    let hot = match room.part.kind {
                        InsideKind::Fuel => 5.0,
                        InsideKind::Ammo => 2.0,
                        _ => 1.0,
                    } * if hit.burst > 0.0 { 1.6 } else { 1.0 };
                    if self.rng.chance(take * self.n.fire_chance * hot) {
                        self.ignite(i, k as usize, ev);
                    }
                }
            } else {
                hull += take * self.n.hull_empty;
            }
            if left <= 0.01 || !self.ships[i].here() {
                break;
            }
        }
        // A ray of a burst that never met the hull still scorches it.
        hull += left * self.n.hull_through;
        self.credit(hit.by, dmg);
        self.ships[i].tally.taken += dmg;
        self.hurt_hull(i, hull, ev, hit.by, "hull gave way");
    }
    pub fn credit(&mut self, by: u8, d: f32) {
        if let Some(s) = self.ships.get_mut(by as usize) {
            s.tally.dealt += d;
        }
    }
    pub fn hurt_room(&mut self, i: usize, r: usize, dmg: f32, cause: Option<u32>, by: u8, quiet: bool) {
        let s = &mut self.ships[i];
        let room = &mut s.rooms[r];
        if !room.alive() || dmg <= 0.0 {
            return;
        }
        let was = room.eff();
        room.hp -= dmg;
        room.hurt_ev = cause.or(room.hurt_ev);
        if room.hp > 0.0 {
            let now = (room.hp / room.max * 4.0).ceil() as i32;
            if (room.eff() - was).abs() > 0.02 || quiet && self.tick % 10 == 0 {
                s.dirty = true;
            }
            if now < room.step {
                room.step = now;
                let left = room.hp / room.max;
                let makes = room.part.kind == InsideKind::Generator;
                let e = self.event(i, by, What::RoomDamaged { room: r as u16, left }, cause);
                if makes {
                    self.ships[i].power_ev = Some(e);
                }
            }
            return;
        }
        room.hp = 0.0;
        room.step = 0;
        s.dirty = true;
        let kind = room.part.kind;
        let load = room.load;
        let e = self.event(i, by, What::RoomLost { room: r as u16 }, cause);
        let s = &mut self.ships[i];
        s.rooms[r].hurt_ev = Some(e);
        match kind {
            InsideKind::Generator | InsideKind::Battery => s.power_ev = Some(e),
            InsideKind::Ammo => {
                let second = s.blasts > 0;
                let fed = s.fed.clone();
                s.rooms[r].load = 0.0;
                s.ammo_ev = Some(e);
                if load >= 6.0 {
                    if second {
                        // A store set off by another takes a moment to cook.
                        let at = self.t + self.rng.range(0.4, 1.3);
                        self.ships[i].cook.push(Cook { at, room: r, shots: load, cause: e, by });
                    } else {
                        self.blast(i, r, load, e, by);
                    }
                }
                // Stores that only reached the lift through this one go silent.
                let s = &mut self.ships[i];
                s.refresh();
                let cut: Vec<u16> = fed.iter().filter(|k| s.rooms[**k].alive() && !s.fed.contains(k)).map(|k| *k as u16).collect();
                if !cut.is_empty() && s.here() {
                    let e = self.event(i, by, What::AmmoCut { rooms: cut }, Some(e));
                    self.ships[i].ammo_ev = Some(e);
                }
            }
            InsideKind::Fuel => {
                // Burning fuel runs into the next room.
                if load > 4.0 && !s.rooms[r].part.inert {
                    s.rooms[r].load = 0.0;
                    let near = self.neighbours(i, r);
                    if !near.is_empty() {
                        let k = near[self.rng.below(near.len())];
                        self.ignite(i, k, Some(e));
                    }
                }
            }
            InsideKind::Computer if s.comp == Some(r) => {
                let s = &mut self.ships[i];
                s.aim_before = s.rooms[r].part.aim + if s.on[5] { s.sensor_aim } else { 0.0 };
                s.comp = None;
                let c = self.event(i, by, What::ComputerLost { room: r as u16 }, Some(e));
                let s = &mut self.ships[i];
                s.brain_ev = Some(c);
                let backup = s.set.design.best_computer(|k| s.rooms.get(k).is_some_and(|r| r.alive()));
                if s.state != ShipState::Drifting {
                    if backup.is_some() {
                        s.state = ShipState::Rebooting;
                        s.reboot_at = self.t + if s.has(Trait::ColdStart) { 0.75 } else { 1.5 };
                    } else {
                        self.drift(i, Some(c));
                    }
                }
            }
            InsideKind::BombBay => {
                // Bombs in a wrecked bay are gone with it.
                let all: f32 = s.rooms.iter().filter(|r| r.part.kind == InsideKind::BombBay).map(|r| if r.alive() { r.part.output } else { 0.0 }).sum();
                s.bombs = s.bombs.min(all as i32);
                s.set_armed();
            }
            _ => {}
        }
    }
    pub fn cook_off(&mut self, i: usize) {
        while let Some(k) = self.ships[i].cook.iter().position(|c| c.at <= self.t) {
            let c = self.ships[i].cook.remove(k);
            self.blast(i, c.room, c.shots, c.cause, c.by);
        }
    }
    /// An ammo store goes up. Vaulted stores send most of it out through the plating.
    fn blast(&mut self, i: usize, r: usize, shots: f32, cause: u32, by: u8) {
        let vents = self.ships[i].rooms[r].part.vents;
        // Each further explosion finds less left to break.
        let tired = pow(0.8, self.ships[i].blasts as f32);
        self.ships[i].blasts += 1;
        let force = (8.0 + 0.6 * pow(shots, 0.75)) * tired;
        let e = self.event(i, by, What::AmmoExploded { room: r as u16, shots }, Some(cause));
        self.ships[i].ammo_ev = Some(e);
        let cap = self.ships[i].hp_max * self.n.blast_cap;
        if vents {
            self.hurt_hull(i, (force * self.n.blast_hull * 0.3).min(cap), Some(e), by, "ammo exploded");
            return;
        }
        for k in self.neighbours(i, r) {
            let f = self.rng.range(0.7, 1.15);
            self.hurt_room(i, k, force * self.n.blast_rooms * f, Some(e), by, false);
            if self.ships[i].rooms[k].alive() && self.rng.chance(0.35) {
                self.ignite(i, k, Some(e));
            }
        }
        // Whatever is bolted on above or beside it takes some too.
        let c = self.centre(i, r);
        for m in 0..self.ships[i].mounts.len() {
            if (self.ships[i].mounts[m].pos - c).len() < 4.0 {
                self.hurt_mount(i, m, force * 0.35, Some(e), by);
            }
        }
        self.hurt_hull(i, (force * self.n.blast_hull).min(cap), Some(e), by, "ammo exploded");
    }
    pub fn centre(&self, i: usize, r: usize) -> V3 {
        room_centre(self.ships[i].hull, &self.ships[i].rooms[r].cells, self.ships[i].rooms[r].deck)
    }
    pub fn hurt_mount(&mut self, i: usize, m: usize, dmg: f32, cause: Option<u32>, by: u8) {
        let mt = &mut self.ships[i].mounts[m];
        if !mt.alive() || mt.part.kind == OutsideKind::Armour {
            return;
        }
        mt.hp -= dmg;
        if mt.hp > 0.0 {
            return;
        }
        mt.hp = 0.0;
        mt.left = 0;
        self.ships[i].dirty = true;
        let e = self.event(i, by, What::MountLost { mount: m as u16 }, cause);
        self.ships[i].mounts[m].quiet = Quiet::Lost;
        self.ships[i].mounts[m].quiet_ev = Some(e);
        // Losing the only emitter over a side drops that side at once.
        if self.ships[i].mounts[m].part.kind == OutsideKind::Emitter {
            let had = self.ships[i].shield;
            self.ships[i].refresh();
            for a in 0..4 {
                if had[a] > 0.0 && self.ships[i].shield_max[a] <= 0.0 {
                    let d = self.event(i, by, What::ShieldArcDown { arc: a as u8 }, Some(e));
                    self.ships[i].down_ev[a] = Some(d);
                }
            }
        }
    }
    pub fn hurt_hull(&mut self, i: usize, dmg: f32, cause: Option<u32>, by: u8, how: &str) {
        let s = &mut self.ships[i];
        if !s.here() || dmg <= 0.0 {
            return;
        }
        // Frames that have been hammered for a minute and more give way sooner.
        s.hp -= dmg * (1.0 + (self.n.strain - 1.0) * ((self.t - self.n.shield_tires) / 30.0).clamp(0.0, 1.0));
        if s.hp > 0.0 {
            return;
        }
        s.hp = 0.0;
        s.state = ShipState::Wreck;
        s.target = Aim::None;
        self.event(i, by, What::ShipLost { how: how.into() }, cause);
        let (class, side, pos) = (self.ships[i].hull.squares, self.ships[i].side, self.ships[i].pos);
        if let Some(k) = self.ships.get_mut(by as usize) {
            if k.side != side {
                k.tally.kills += 1;
                k.tally.big_kill |= class > k.hull.squares;
                k.tally.near_kill |= k.pos.dist(pos) < 90.0;
            }
        }
    }
    /// Damage to the base at a point: the walls take most of it until they are down.
    pub fn hurt_base(&mut self, at: V3, hit: &Hit) {
        // Rock and plate shrug off shells. Bombs and torpedoes are made for this.
        let heavy = matches!(hit.kind, ShotKind::Bomb | ShotKind::Torpedo);
        let (dmg, by) = (hit.damage * if heavy { self.n.wall_bombs } else { self.n.wall_shells }, hit.by);
        let Some(b) = self.base.as_mut() else { return };
        let near = (0..b.guns.len()).filter(|g| b.guns[*g].hp > 0.0).fold(None, |m: Option<usize>, g| match m {
            Some(k) if b.guns[k].pos.dist(at) <= b.guns[g].pos.dist(at) => Some(k),
            _ => Some(g),
        });
        let share = if b.walls > 0.0 { 0.3 } else { 1.0 };
        let mut lost = None;
        if let Some(g) = near {
            b.guns[g].hp -= dmg * share;
            if b.guns[g].hp <= 0.0 {
                b.guns[g].hp = 0.0;
                lost = Some(g);
            }
        }
        let mut down = false;
        if b.walls > 0.0 {
            b.walls -= dmg * (1.0 - if near.is_some() { share } else { 0.0 });
            down = b.walls <= 0.0;
            b.walls = b.walls.max(0.0);
        }
        let walls_ev = b.walls_ev;
        self.credit(by, dmg);
        if down {
            let e = self.event(BASE as usize, by, What::BaseWallsDown, None);
            self.base.as_mut().unwrap().walls_ev = Some(e);
        }
        if let Some(g) = lost {
            self.event(BASE as usize, by, What::BaseGunLost { gun: g as u8 }, walls_ev);
        }
    }
}

pub(super) fn room_centre(hull: &Hull, cells: &[(i32, i32)], deck: usize) -> V3 {
    let mut c = V3::ZERO;
    for (x, z) in cells {
        c += hull.cell_pos(deck, *x, *z);
    }
    c * (1.0 / cells.len().max(1) as f32) + v3(0.0, 1.0, 0.0)
}
/// Which shield arc faces this ship-local direction: 0 fore, 1 aft, 2 port, 3 starboard.
pub(super) fn arc_of(d: V3) -> usize {
    if d.x.abs() >= d.z.abs() {
        if d.x >= 0.0 { 0 } else { 1 }
    } else if d.z < 0.0 {
        2
    } else {
        3
    }
}
fn through_box(p: V3, d: V3, h: V3, reach: f32) -> Option<(f32, f32)> {
    let (mut lo, mut hi) = (0.0f32, reach);
    for (p, d, h) in [(p.x, d.x, h.x), (p.y, d.y, h.y), (p.z, d.z, h.z)] {
        if d.abs() < 1e-6 {
            if p.abs() > h {
                return None;
            }
            continue;
        }
        let (a, b) = ((-h - p) / d, (h - p) / d);
        lo = lo.max(a.min(b));
        hi = hi.min(a.max(b));
        if lo > hi {
            return None;
        }
    }
    Some((lo, hi))
}
