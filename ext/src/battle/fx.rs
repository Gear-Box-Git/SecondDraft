//! What a battle looks like at any moment: where the drawn ships stand, how their turrets lie, and every tracer, spark,
//! flame, wreck piece and shield flash as a pure function of `t`. Nothing is remembered between calls, so running
//! backwards or jumping about shows exactly what running forwards showed.
//!
//! Ships are drawn larger than the rules have them (`Look::k`), or a fight at two hundred squares would be a fight between
//! specks. Their decks are drawn closer together (`Look::rise`), or hulls would be as tall as they are long. Every shot is
//! moved to match: it leaves the drawn muzzle and lands on the drawn plate, at the same deck and square as in the record.
use sd_core::battle::*;
use sd_core::catalog::{catalog, Face};
use sd_core::math::*;

/// Seconds between a ship being lost and its hull coming apart.
pub const SPLIT: f32 = 1.5;
const FPS: f32 = TICKS_PER_SEC as f32 / FRAME_EVERY as f32;
const NEVER: f32 = 1e9;

#[derive(Clone, Copy)]
pub struct Pose {
    pub pos: V3,
    pub f: V3,
    pub u: V3,
    pub s: V3,
}
impl Pose {
    pub fn out(&self, l: V3) -> V3 {
        self.pos + self.dir(l)
    }
    pub fn dir(&self, l: V3) -> V3 {
        self.f * l.x + self.u * l.y + self.s * l.z
    }
}
struct Vis {
    q0: V3,
    q1: V3,
    /// Where it landed, in the drawn frame of the ship it hit.
    on: Option<V3>,
    /// Which way it was going when it landed, in that ship's frame (or the world's).
    way: V3,
}
#[derive(Clone, Copy)]
struct Laid {
    t: f32,
    yaw: f32,
    pitch: f32,
}
#[derive(Clone, Copy, PartialEq)]
enum BoomKind {
    Breach,
    Ammo,
    Room,
    Mount,
    Lost,
    Hulk,
    Gun,
    Walls,
    Fighter,
}
struct Boom {
    t: f32,
    kind: BoomKind,
    /// Ship index, or 255 when `at` is a place in the world.
    ship: usize,
    at: V3,
    way: V3,
    size: f32,
}
struct Fire {
    ship: usize,
    t0: f32,
    t1: f32,
    at: V3,
    way: V3,
    size: f32,
}
pub struct Look {
    k: f32,
    rise: f32,
    half: Vec<V3>,
    base_k: f32,
    vis: Vec<Vis>,
    by_end: Vec<u32>,
    longest: f32,
    laid: Vec<Vec<Vec<Laid>>>,
    booms: Vec<Boom>,
    fires: Vec<Fire>,
    /// Fires on the base: where, since when, how large.
    base_fires: Vec<(V3, f32, f32)>,
    lost: Vec<f32>,
    adrift: Vec<f32>,
}

// ---- small helpers ----
fn hash(a: u32, b: u32) -> f32 {
    let mut x = a.wrapping_mul(0x9E37_79B9) ^ b.wrapping_mul(0x85EB_CA6B).wrapping_add(0x1234_5678);
    x ^= x >> 15;
    x = x.wrapping_mul(0x2C1B_3C6D);
    x ^= x >> 12;
    x = x.wrapping_mul(0x297A_2D39);
    x ^= x >> 15;
    (x >> 8) as f32 / 16_777_216.0
}
fn sway(a: u32, b: u32) -> f32 {
    hash(a, b) * 2.0 - 1.0
}
fn any_dir(a: u32, b: u32) -> V3 {
    let z = sway(a, b);
    let w = hash(a, b ^ 0x5555) * 2.0 * PI;
    let r = (1.0 - z * z).max(0.0).sqrt();
    v3(r * cos(w), z, r * sin(w))
}
fn smooth(a: f32, b: f32, x: f32) -> f32 {
    let k = ((x - a) / (b - a)).clamp(0.0, 1.0);
    k * k * (3.0 - 2.0 * k)
}
fn mix(a: V3, b: V3, k: f32) -> V3 {
    a + (b - a) * k
}
fn secs(tick: u32) -> f32 {
    tick as f32 / TICKS_PER_SEC as f32
}
/// Ship-local direction to the frame of a mount, as the turret models are built: barrels along +x, +y away from the hull.
fn to_mount(face: Face, d: V3) -> V3 {
    match face {
        Face::Bottom => v3(d.x, -d.y, -d.z),
        _ => d,
    }
}
fn angles(d: V3) -> (f32, f32) {
    (atan2(-d.z, d.x), asin(d.y))
}

// ---- instance buffers ----
/// Rows for a MultiMesh: transform 12, colour 4, and custom 4 where the mesh needs it.
struct Out {
    v: Vec<f32>,
    stride: usize,
    cap: usize,
}
impl Out {
    fn new(stride: usize, cap: usize) -> Self {
        Out { v: Vec::with_capacity(stride * 256), stride, cap }
    }
    fn full(&self) -> bool {
        self.v.len() >= self.cap * self.stride
    }
    /// Padded with nothing-sized copies to a round number, so the MultiMesh is seldom given a new size.
    fn done(mut self) -> Vec<f32> {
        let n = self.v.len() / self.stride;
        let want = n.div_ceil(256).max(1) * 256;
        self.v.resize(want.min(self.cap.max(256)) * self.stride, 0.0);
        self.v
    }
    fn row(&mut self, x: V3, y: V3, z: V3, o: V3) {
        self.v.extend_from_slice(&[x.x, y.x, z.x, o.x, x.y, y.y, z.y, o.y, x.z, y.z, z.z, o.z]);
    }
}
#[derive(Clone, Copy)]
struct Tint(f32, f32, f32);
impl Tint {
    fn by(self, k: f32) -> Tint {
        Tint(self.0 * k, self.1 * k, self.2 * k)
    }
}
/// Seconds between the tracers of one burst.
const BURST: f32 = 0.055;
const WHITE_BLUE: Tint = Tint(0.62, 0.78, 1.0);
const GOLD: Tint = Tint(1.0, 0.52, 0.09);
const SPARK: Tint = Tint(1.0, 0.66, 0.22);
const EMBERS: Tint = Tint(1.0, 0.30, 0.05);

struct Streaks(Out);
impl Streaks {
    /// A bright line from `a` to `b`. `wa`, `wb` half widths; `kind` 0 dash, 1 beam, 2 thin trail, 3 spark.
    fn line(&mut self, a: V3, b: V3, wa: f32, wb: f32, kind: f32, c: Tint, alpha: f32) {
        if self.0.full() || alpha <= 0.003 {
            return;
        }
        self.0.row(b - a, v3(wa, wb, kind), V3::ZERO, a);
        self.0.v.extend_from_slice(&[c.0, c.1, c.2, alpha]);
    }
}
struct Puffs(Out);
/// Puff looks, matched in `world/battle/puff.gdshader`.
const GLOW: f32 = 0.0;
const STAR: f32 = 1.0;
const FIRE: f32 = 2.0;
const SMOKE: f32 = 3.0;
const RING: f32 = 4.0;
impl Puffs {
    #[allow(clippy::too_many_arguments)]
    fn put(&mut self, at: V3, size: f32, kind: f32, seed: u32, age: f32, c: Tint, alpha: f32) {
        if self.0.full() || alpha <= 0.003 || size <= 0.0 {
            return;
        }
        self.0.row(v3(size, 0.0, 0.0), v3(0.0, size, 0.0), v3(0.0, 0.0, size), at);
        self.0.v.extend_from_slice(&[c.0, c.1, c.2, alpha, kind, hash(seed, 77), age, 0.0]);
    }
}

impl Look {
    /// `rise`: drawn height of a deck, as a share of the rules'. `half`: half extents of each drawn hull before scaling. `muzzles`: where the drawn base's guns are.
    pub fn new(r: &Record, k: f32, rise: f32, half: Vec<V3>, muzzles: &[V3], base_k: f32) -> Look {
        let n = r.ships.len();
        let mut l = Look {
            k, rise, base_k,
            half: (0..n).map(|i| half.get(i).copied().unwrap_or(v3(8.0, 5.0, 5.0)) * k).collect(),
            vis: Vec::with_capacity(r.shots.len()), by_end: (0..r.shots.len() as u32).collect(),
            longest: r.shots.iter().map(|s| s.t1 - s.t0).fold(0.0, f32::max),
            laid: r.ships.iter().map(|(s, i)| vec![vec![]; r.setup.sides[*s as usize].ships[*i as usize].design.outside.len()]).collect(),
            booms: vec![], fires: vec![], base_fires: vec![], lost: vec![NEVER; n], adrift: vec![NEVER; n],
        };
        l.by_end.sort_by(|a, b| r.shots[*a as usize].t1.total_cmp(&r.shots[*b as usize].t1));
        for e in &r.events {
            let i = e.ship as usize;
            match e.what {
                What::ShipLost { .. } if i < n => l.lost[i] = l.lost[i].min(secs(e.tick)),
                What::Drifting if i < n => l.adrift[i] = l.adrift[i].min(secs(e.tick)),
                _ => {}
            }
        }
        for s in &r.shots {
            let v = l.place(r, s, muzzles);
            l.vis.push(v);
        }
        l.lay(r);
        l.gather(r, muzzles);
        if r.setup.base.is_some() {
            const N: usize = 480;
            let curve = l.walls(r, N);
            let end = secs(r.outcome.ticks).max(0.1);
            for (n, level) in [0.88, 0.74, 0.6, 0.46, 0.32, 0.18, 0.06].into_iter().enumerate() {
                let Some(k) = curve.iter().position(|w| *w < level) else { break };
                let when = k as f32 / (N - 1) as f32 * end;
                let hit = l.by_end.iter().rev().find(|i| r.shots[**i as usize].t1 <= when && r.shots[**i as usize].outcome == Outcome::Base);
                if let Some(i) = hit {
                    l.base_fires.push((l.vis[*i as usize].q1, when, (0.8 + 0.55 * hash(n as u32, 77)) * base_k));
                }
            }
        }
        l
    }
    fn frame<'a>(&self, r: &'a Record, i: usize, k: isize) -> &'a ShipFrame {
        &r.frames[k.clamp(0, r.frames.len() as isize - 1) as usize].ships[i]
    }
    /// The drawn ship's place and axes (unit length). Banks into turns; a dead ship slowly tumbles.
    pub fn pose(&self, r: &Record, i: usize, t: f32) -> Pose {
        let f = (t * FPS).clamp(0.0, (r.frames.len() - 1) as f32);
        let a = f.floor() as isize;
        let q = f - a as f32;
        let g = |k: isize| self.frame(r, i, a + k);
        let pos = super::curve([g(-1).pos, g(0).pos, g(1).pos, g(2).pos], q);
        let yaw = g(0).yaw + wrap(g(1).yaw - g(0).yaw) * q;
        let mut pitch = g(0).pitch + (g(1).pitch - g(0).pitch) * q;
        let mut turn = 0.0;
        for k in -4..=4 {
            turn += (g(k).turn + (g(k + 1).turn - g(k).turn) * q) / 9.0;
        }
        let mut roll = turn * 0.34;
        let dead = (t - self.lost[i]).max(0.0);
        let loose = (t - self.adrift[i].min(self.lost[i])).max(0.0);
        let hand = if hash(i as u32, 9) < 0.5 { -1.0 } else { 1.0 };
        roll += hand * (loose - 3.0 * (1.0 - exp(-loose / 3.0))) * 0.035 + hand * (dead - 2.0 * (1.0 - exp(-dead / 2.0))) * 0.06;
        pitch -= (dead - 3.0 * (1.0 - exp(-dead / 3.0))) * 0.02;
        let (f, u, s) = Attitude { yaw, pitch }.axes();
        let (c, d) = (cos(roll), sin(roll));
        Pose { pos, f, u: u * c + s * d, s: s * c - u * d }
    }
    pub fn poses(&self, r: &Record, t: f32) -> Vec<Pose> {
        (0..r.ships.len()).map(|i| self.pose(r, i, t)).collect()
    }
    /// A world point near a ship in the rules, to ship-local rules units.
    fn local(&self, r: &Record, i: usize, t: f32, p: V3) -> V3 {
        let f = (t * FPS).clamp(0.0, (r.frames.len() - 1) as f32);
        let a = f.floor() as isize;
        let (g, h) = (self.frame(r, i, a), self.frame(r, i, a + 1));
        let q = f - a as f32;
        let pos = g.pos + (h.pos - g.pos) * q;
        Attitude { yaw: g.yaw + wrap(h.yaw - g.yaw) * q, pitch: g.pitch + (h.pitch - g.pitch) * q }.to_local(p - pos)
    }
    /// A ship-local place in the rules, where it is drawn on the ship.
    fn drawn(&self, l: V3) -> V3 {
        v3(l.x, l.y * self.rise, l.z) * self.k
    }
    fn on_shield(&self, i: usize, l: V3) -> V3 {
        let h = self.half[i] * 1.12;
        let q = v3(l.x / h.x, l.y / h.y, l.z / h.z);
        let n = q.len().max(0.05);
        v3(l.x / n, l.y / n, l.z / n)
    }
    fn place(&self, r: &Record, s: &Shot, muzzles: &[V3]) -> Vis {
        let n = r.ships.len();
        let from = s.from as usize;
        let own = from < n && s.kind != ShotKind::Fighter;
        let q0 = if own {
            self.pose(r, from, s.t0).out(self.drawn(self.local(r, from, s.t0, s.p0)))
        } else if s.kind == ShotKind::BaseGun && !muzzles.is_empty() {
            muzzles[s.mount as usize % muzzles.len()]
        } else {
            s.p0
        };
        let to = s.to as usize;
        let way = if let Some(p) = s.path.last().filter(|_| s.kind != ShotKind::Beam) { (s.p1 - *p).norm() } else { (s.p1 - s.p0).norm() };
        let mut v = Vis { q0, q1: s.p1, on: None, way };
        if let (Outcome::Base, Some(c)) = (s.outcome, r.base_pos) {
            let at = self.base_at(r).unwrap_or(c);
            // The drawn base is longer and taller than the rules' ball: hits spread along its deck and up its towers.
            let (off, q) = (s.p1 - c, s.t1.to_bits());
            let up = if matches!(s.kind, ShotKind::Bomb | ShotKind::Torpedo) { 0.5 + 9.0 * hash(q, 3) * hash(q, 4) } else { 0.5 + 6.0 * hash(q, 3) };
            v.q1 = at + v3(off.x * 0.7 + 5.0 + sway(q, 1) * 13.0, up, off.z * 0.6 + sway(q, 2) * 3.0) * self.base_k;
        }
        if to < n {
            let p = self.pose(r, to, s.t1);
            let l = self.local(r, to, s.t1, s.p1);
            let lw = v3(way.dot(p.f), way.dot(p.u), way.dot(p.s));
            match s.outcome {
                Outcome::Shield | Outcome::Armour | Outcome::Hull => {
                    let on = if s.outcome == Outcome::Shield { self.on_shield(to, self.drawn(l) - lw * (1.5 * self.k)) } else { self.drawn(l) - lw * (0.9 * self.k) };
                    v.on = Some(on);
                    v.way = lw;
                    v.q1 = p.out(on);
                }
                Outcome::Miss if s.path.is_empty() || s.kind == ShotKind::Beam => {
                    // A near miss of the rules' ship must also miss the drawn one: push the line out by the same share.
                    let d = s.p1 - s.p0;
                    let len = d.len().max(0.1);
                    let dir = d * (1.0 / len);
                    let along = (p.pos - s.p0).dot(dir).clamp(0.0, len);
                    let when = s.t0 + (s.t1 - s.t0) * along / len;
                    let c = self.pose(r, to, when);
                    let near = s.p0 + dir * along;
                    let off = near - c.pos;
                    if along > len * 0.15 && off.len() < 40.0 {
                        let wide = near + off * (self.k - 1.0);
                        v.q1 = q0 + (wide - q0) * (len / along);
                    }
                }
                _ => {}
            }
        }
        v
    }
    /// When and where each turret was pointing each time it fired.
    fn lay(&mut self, r: &Record) {
        for (n, s) in r.shots.iter().enumerate() {
            let i = s.from as usize;
            if i >= r.ships.len() || !matches!(s.kind, ShotKind::Gun | ShotKind::Rail | ShotKind::Beam | ShotKind::Pd) {
                continue;
            }
            let Some(face) = self.face(r, i, s.mount as usize) else { continue };
            let end = if s.outcome == Outcome::Base { self.vis[n].q1 } else { s.p1 };
            let d = self.local(r, i, s.t0, end) - self.local(r, i, s.t0, s.p0);
            let (yaw, pitch) = angles(to_mount(face, d).norm());
            self.laid[i][s.mount as usize].push(Laid { t: s.t0, yaw, pitch });
        }
        for l in self.laid.iter_mut().flatten() {
            l.sort_by(|a, b| a.t.total_cmp(&b.t));
        }
    }
    /// Where the drawn base stands: lower and further back than the rules' ball, because it is drawn larger and ships pass over
    /// that ball. `BattleWorld.BASE_OFF` says the same.
    fn base_at(&self, r: &Record) -> Option<V3> {
        r.base_pos.map(|p| p + v3(12.0, -13.0, -2.0) * self.base_k)
    }
    fn face(&self, r: &Record, i: usize, m: usize) -> Option<Face> {
        let (s, k) = *r.ships.get(i)?;
        let d = &r.setup.sides[s as usize].ships[k as usize].design;
        Some(d.hull()?.mount(&d.outside.get(m)?.mount)?.face)
    }
    /// For each outside part: turn about its own up, tilt, and recoil 0..1.
    pub fn turrets(&self, r: &Record, i: usize, t: f32) -> Vec<f32> {
        let n = self.laid.get(i).map_or(0, |l| l.len());
        let mut out = vec![0.0; n * 3];
        if n == 0 {
            return out;
        }
        let t = t.min(self.lost[i]).min(self.adrift[i]);
        let f = self.frame(r, i, (t * FPS) as isize);
        let goal = if (f.target as usize) < r.ships.len() {
            Some(self.pose(r, f.target as usize, t).pos)
        } else if f.target == 254 {
            self.base_at(r)
        } else {
            None
        };
        for (m, l) in self.laid[i].iter().enumerate() {
            let Some(face) = self.face(r, i, m) else { continue };
            let (mut yaw, mut pitch) = (0.0, 0.04);
            if let Some(g) = goal {
                let (y, p) = angles(to_mount(face, self.local(r, i, t, g)).norm());
                (yaw, pitch) = (y, p.max(-0.26));
            }
            let k = l.partition_point(|x| x.t <= t);
            let mut kick = 0.0;
            if k > 0 {
                let p = l[k - 1];
                let w = 1.0 - smooth(0.4, 1.3, t - p.t);
                yaw += wrap(p.yaw - yaw) * w;
                pitch += (p.pitch - pitch) * w;
                kick = exp(-(t - p.t) * 9.0);
            }
            if let Some(q) = l.get(k) {
                let w = smooth(1.1, 0.12, q.t - t);
                yaw += wrap(q.yaw - yaw) * w;
                pitch += (q.pitch - pitch) * w;
            }
            out[m * 3] = wrap(yaw);
            out[m * 3 + 1] = pitch;
            out[m * 3 + 2] = kick;
        }
        out
    }
    fn gather(&mut self, r: &Record, muzzles: &[V3]) {
        let n = r.ships.len();
        let base = self.base_at(r).unwrap_or(V3::ZERO);
        let design = |i: usize| {
            let (s, k) = r.ships[i];
            &r.setup.sides[s as usize].ships[k as usize].design
        };
        // Middle of a room, ship-local, drawn.
        let room = |i: usize, room: u16| -> V3 {
            let d = design(i);
            let (Some(p), Some(h)) = (d.inside.get(room as usize), d.hull()) else { return V3::ZERO };
            let Some(k) = catalog().inside(&p.part) else { return V3::ZERO };
            let c = p.cells(k);
            let mut m = V3::ZERO;
            for (x, z) in &c {
                m += h.cell_pos(p.deck, *x, *z);
            }
            self.drawn(m * (1.0 / c.len().max(1) as f32) + v3(0.0, 0.9, 0.0))
        };
        let mut holes: Vec<Vec<(f32, V3, V3, f32)>> = vec![vec![]; n];
        let mut booms = vec![];
        let mut fires: Vec<Fire> = vec![];
        let mut burning: Vec<(usize, u16, usize)> = vec![];
        for e in &r.events {
            let t = secs(e.tick);
            let i = e.ship as usize;
            let mut boom = |kind, ship, at, way, size| booms.push(Boom { t, kind, ship, at, way, size });
            match &e.what {
                What::Breach { at, dir, size, .. } if i < n => {
                    // The rules' point lies on the deck's edge; the plating is a little further out.
                    let at = self.drawn(*at) - *dir * 0.6;
                    holes[i].push((t, at, *dir * -1.0, *size));
                    boom(BoomKind::Breach, i, at, *dir * -1.0, *size);
                }
                What::AmmoExploded { room: q, shots } if i < n => boom(BoomKind::Ammo, i, room(i, *q), V3::ZERO, (shots / 120.0).clamp(0.5, 2.6)),
                What::RoomLost { room: q } if i < n => boom(BoomKind::Room, i, room(i, *q), V3::ZERO, 0.7),
                What::MountLost { mount } if i < n => {
                    let d = design(i);
                    if let Some(m) = d.outside.get(*mount as usize).and_then(|o| d.hull()?.mount(&o.mount)) {
                        let at = self.drawn(v3(m.pos.0, m.pos.1, m.pos.2));
                        boom(BoomKind::Mount, i, at, at.norm(), 1.0);
                    }
                }
                What::ShipLost { .. } if i < n => boom(BoomKind::Lost, i, V3::ZERO, V3::ZERO, self.half[i].x / 14.0),
                What::HulkExploded { hulk } => {
                    if let Some(o) = r.obstacles.get(*hulk as usize) {
                        boom(BoomKind::Hulk, 255, o.pos, V3::ZERO, o.radius / 5.0);
                    }
                }
                What::BaseGunLost { gun } => boom(BoomKind::Gun, 255, muzzles.get(*gun as usize).copied().unwrap_or(base), v3(0.0, 1.0, 0.0), 1.6),
                What::BaseWallsDown => boom(BoomKind::Walls, 255, base, v3(0.0, 1.0, 0.0), 2.0),
                What::FireStarted { room: q } if i < n => {
                    let c = room(i, *q);
                    // Flames come out where the hull is open, or lick through the nearest side.
                    let near = holes[i].iter().filter(|h| h.0 <= t + 0.1).min_by(|a, b| a.1.dist(c).total_cmp(&b.1.dist(c)));
                    let (at, way) = match near.filter(|h| h.1.dist(c) < 7.0 * self.k) {
                        Some(h) => (h.1 + (c - h.1) * 0.25, h.2),
                        None => {
                            let side = if c.z < 0.0 { -1.0 } else { 1.0 };
                            (v3(c.x, c.y, side * self.half[i].z * 0.72), v3(0.0, 0.2, side))
                        }
                    };
                    burning.push((i, *q, fires.len()));
                    fires.push(Fire { ship: i, t0: t, t1: NEVER, at, way, size: 1.0 });
                }
                What::FireOut { room: q } if i < n => {
                    if let Some(k) = burning.iter().position(|b| b.0 == i && b.1 == *q) {
                        fires[burning.remove(k).2].t1 = t;
                    }
                }
                _ => {}
            }
        }
        // Wrecks burn for a while in several places, then gutter out.
        for i in 0..n {
            if self.lost[i] < NEVER {
                for f in fires.iter_mut().filter(|f| f.ship == i && f.t1 >= self.lost[i]) {
                    f.t1 = self.lost[i] + 9.0;
                }
                let h = self.half[i];
                for k in 0..5u32 {
                    let a = i as u32 * 31 + k;
                    let at = v3(sway(a, 1) * h.x * 0.6, sway(a, 2) * h.y * 0.5, if hash(a, 3) < 0.5 { -1.0 } else { 1.0 } * h.z * 0.6);
                    fires.push(Fire { ship: i, t0: self.lost[i] + k as f32 * 0.3, t1: self.lost[i] + 8.0 + 9.0 * hash(a, 4), at, way: v3(0.0, 0.3, at.z).norm(), size: 1.5 });
                }
            }
        }
        // Fighters are lost without a place in the record: find where each one stopped.
        for k in 0..r.fighters.len() {
            for f in 1..r.frames.len() {
                let (a, b) = (&r.frames[f - 1].fighters[k], &r.frames[f].fighters[k]);
                if a.alive && !b.alive {
                    if a.out {
                        booms.push(Boom { t: f as f32 / FPS, kind: BoomKind::Fighter, ship: 255, at: a.pos, way: a.vel, size: 0.8 });
                    }
                    break;
                }
            }
        }
        booms.sort_by(|a, b| a.t.total_cmp(&b.t));
        self.booms = booms;
        self.fires = fires;
    }
    fn side_of(r: &Record, i: usize) -> Faction {
        r.ships.get(i).map_or(r.setup.sides[1].faction, |s| r.setup.sides[s.0 as usize].faction)
    }
    /// Where shot `i` is drawn at `t`.
    pub fn at(&self, s: &Shot, i: usize, t: f32) -> V3 {
        let v = &self.vis[i];
        let k = if s.t1 > s.t0 { ((t - s.t0) / (s.t1 - s.t0)).clamp(0.0, 1.0) } else { 1.0 };
        if s.path.is_empty() || s.kind == ShotKind::Beam {
            return mix(v.q0, v.q1, k);
        }
        // Seekers jerk about as they correct; averaged over a moment either side they fly the smooth arc one expects.
        let w = 1.1f32.min(t - s.t0).min(s.t1 - t).max(0.0);
        let mut p = V3::ZERO;
        for (off, part) in [(-1.0, 0.04), (-0.75, 0.09), (-0.5, 0.15), (-0.25, 0.14), (0.0, 0.16), (0.25, 0.14), (0.5, 0.15), (0.75, 0.09), (1.0, 0.04)] {
            p = p + super::along(s, t + w * off).0 * part;
        }
        let (a, b) = ((1.0 - k) * (1.0 - k) * (1.0 - k), k * k * k);
        p + (v.q0 - s.p0) * a + (v.q1 - s.p1) * b
    }
    /// Both ends of a beam at `t`: they follow the ships.
    fn beam(&self, r: &Record, s: &Shot, i: usize, t: f32, poses: &[Pose]) -> (V3, V3) {
        let v = &self.vis[i];
        let from = s.from as usize;
        let a = match poses.get(from) {
            Some(p) => {
                let (d, h) = { let (s_, k) = r.ships[from]; let d = &r.setup.sides[s_ as usize].ships[k as usize].design; (d, d.hull()) };
                match d.outside.get(s.mount as usize).and_then(|o| h?.mount(&o.mount)) {
                    Some(m) => {
                        let up = match m.face { Face::Top => 1.0, Face::Bottom => -1.0, _ => 0.0 };
                        p.out(self.drawn(v3(m.pos.0, m.pos.1, m.pos.2)) + v3(0.0, up * 0.8 * self.k, 0.0))
                    }
                    None => v.q0,
                }
            }
            None => v.q0,
        };
        let k = ((t - s.t0) / (s.t1 - s.t0).max(0.01)).clamp(0.0, 1.0);
        let end = s.path.get(1).copied().unwrap_or(s.p1);
        let b = match (v.on, poses.get(s.to as usize)) {
            (Some(l), Some(p)) => {
                // The spot walks along the hull as the beam burns.
                let l1 = self.drawn(self.local(r, s.to as usize, s.t1, end));
                p.out(l + v3((l1.x - l.x).clamp(-4.0, 4.0) * k, 0.0, 0.0))
            }
            _ => v.q1 + (end - s.p1) * k,
        };
        (a, b)
    }

    // ---- everything that glows in lines ----
    pub fn streaks(&self, r: &Record, order: &[u32], t: f32, cap: usize) -> Vec<f32> {
        let mut o = Streaks(Out::new(16, cap));
        let poses = self.poses(r, t);
        let from = order.partition_point(|i| r.shots[*i as usize].t0 < t - self.longest - 3.2);
        for &i in &order[from..] {
            let s = &r.shots[i as usize];
            if s.t0 > t {
                break;
            }
            self.shot_lines(r, s, i as usize, t, &poses, &mut o);
        }
        // Sparks from every hit in the last second.
        let a = self.by_end.partition_point(|i| r.shots[*i as usize].t1 < t - 1.7);
        for &i in &self.by_end[a..] {
            let s = &r.shots[i as usize];
            if s.t1 < t - 1.0 && !Self::blast(s) {
                continue;
            }
            if s.t1 > t && s.kind != ShotKind::Beam {
                if s.t1 > t + 1.2 { break }
                continue;
            }
            let (n, power) = match (s.kind, s.outcome) {
                (_, Outcome::Miss | Outcome::Shield) => continue,
                (ShotKind::Pd | ShotKind::Fighter, _) => (2, 0.5),
                (ShotKind::Gun, _) => (4 + 2 * s.size as i32, 0.7 + 0.25 * s.size as f32),
                (ShotKind::BaseGun, _) => (7, 1.2),
                (ShotKind::Rail, _) => (22, 2.0),
                (ShotKind::Beam, _) => continue,
                (ShotKind::Missile, _) => (10, 1.3),
                (ShotKind::Torpedo | ShotKind::Bomb, _) => (26, 2.2),
            };
            let n = if s.outcome == Outcome::Intercepted { n.min(8) } else { n };
            let (at, way, vel) = self.landing(s, i as usize, &poses);
            if Self::blast(s) {
                self.spray(&mut o, i, 44, at, v3(0.0, -0.8, 0.0), vel, t - s.t1, 3.4, 1.3);
                continue;
            }
            self.spray(&mut o, i, n, at, way, vel, t - s.t1, power, 0.85);
        }
        for b in self.recent(t, 3.5) {
            self.boom_lines(b, t, &poses, &mut o);
        }
        self.craft_lines(r, t, &mut o);
        o.0.done()
    }
    /// A bomb or torpedo that struck a base: the loudest thing a raid has to show, so it gets a blast of its own.
    fn blast(s: &Shot) -> bool {
        s.outcome == Outcome::Base && matches!(s.kind, ShotKind::Bomb | ShotKind::Torpedo)
    }
    /// Where a shot landed, as it is now: the mark moves with the ship.
    fn landing(&self, s: &Shot, i: usize, poses: &[Pose]) -> (V3, V3, V3) {
        let v = &self.vis[i];
        match (v.on, poses.get(s.to as usize)) {
            (Some(l), Some(p)) => (p.out(l), p.dir(v.way), V3::ZERO),
            _ => (v.q1, v.way, v.way * if s.outcome == Outcome::Fighter { 20.0 } else { 0.0 }),
        }
    }
    #[allow(clippy::too_many_arguments)]
    fn spray(&self, o: &mut Streaks, seed: u32, n: i32, at: V3, way: V3, vel: V3, age: f32, power: f32, life: f32) {
        if age < 0.0 || age > life * 1.3 {
            return;
        }
        for k in 0..n {
            let q = seed.wrapping_mul(131).wrapping_add(k as u32);
            let life = life * (0.45 + 0.85 * hash(q, 1));
            if age > life {
                continue;
            }
            let dir = (any_dir(q, 2) - way * 0.75).norm();
            let v = (10.0 + 34.0 * hash(q, 3)) * (0.55 + 0.45 * power);
            let drag = 1.7;
            let gone = |a: f32| v * (1.0 - exp(-drag * a)) / drag;
            let tail = (age - 0.11).max(0.0);
            let base = at + vel * age;
            let fade = 1.0 - age / life;
            let w = 0.022 + 0.014 * power;
            o.line(base + dir * gone(tail), base + dir * gone(age), w * 0.4, w, 3.0, SPARK.by(1.6 + 1.6 * fade), fade);
        }
    }
    fn shot_lines(&self, r: &Record, s: &Shot, i: usize, t: f32, poses: &[Pose], o: &mut Streaks) {
        let v = &self.vis[i];
        let cool = Self::side_of(r, s.from as usize) == Faction::Halyard;
        let c = if cool { WHITE_BLUE } else { GOLD };
        match s.kind {
            ShotKind::Gun | ShotKind::BaseGun | ShotKind::Fighter | ShotKind::Pd => {
                // A gun speaks in short bursts: the shot itself, and tracers close behind it on the same line.
                let burst = if matches!(s.kind, ShotKind::Gun | ShotKind::BaseGun) { 3 } else { 1 };
                if t > s.t1 + BURST * (burst - 1) as f32 {
                    return;
                }
                let (len, w, glow): (f32, f32, f32) = match (s.kind, s.size) {
                    (ShotKind::Fighter, _) => (2.6, 0.05, 2.2),
                    (ShotKind::Pd, 0 | 1) => (3.2, 0.045, 2.0),
                    (ShotKind::Pd, _) => (2.4, 0.08, 2.0),
                    (_, 0) => (5.0, 0.07, 1.9),
                    (_, 1) => (6.5, 0.095, 2.0),
                    _ => (8.0, 0.13, 2.2),
                };
                let dir = (v.q1 - v.q0).norm();
                for k in 0..burst {
                    let then = t - BURST * k as f32;
                    if then < s.t0 || then > s.t1 {
                        continue;
                    }
                    let head = self.at(s, i, then);
                    let gone = (head - v.q0).dot(dir);
                    o.line(head - dir * len.min(gone.max(0.05)), head, w, w, 0.0, c.by(glow), 1.0);
                }
            }
            ShotKind::Rail => {
                let head = self.at(s, i, t);
                let dir = (v.q1 - v.q0).norm();
                let big = if s.size >= 2 { 1.5 } else { 1.0 };
                if t <= s.t1 {
                    let gone = (head - v.q0).dot(dir);
                    o.line(head - dir * f32::min(34.0 * big, gone.max(0.05)), head, 0.03, 0.30 * big, 1.0, c.by(4.5), 1.0);
                }
                // The scorched line it leaves hangs a moment, thinning from the muzzle.
                let age = t - s.t0;
                if age < 1.1 {
                    let f = 1.0 - age / 1.1;
                    o.line(v.q0, head, 0.10 * big * f, 0.16 * big * f, 1.0, c.by(1.3), f * f);
                }
            }
            ShotKind::Beam => {
                if t > s.t1 + 0.12 {
                    return;
                }
                let (a, b) = self.beam(r, s, i, t, poses);
                let on = smooth(0.0, 0.07, t - s.t0) * (1.0 - smooth(-0.05, 0.12, t - s.t1));
                let w = [0.16, 0.27, 0.46][(s.size as usize).min(2)];
                let shiver = 1.0 + 0.12 * sin(t * 71.0 + i as f32) + 0.06 * sin(t * 137.0);
                let c = if cool { Tint(1.0, 0.13, 0.07) } else { Tint(1.0, 0.34, 0.03) };
                o.line(a, b, w * shiver * on, w * shiver * on * 0.92, 1.0, c.by(3.6), on);
                o.line(a, b, w * 4.2 * on, w * 4.2 * on, 2.0, c.by(0.40), on * 0.4);
                if s.outcome != Outcome::Miss && s.outcome != Outcome::Shield {
                    let way = (b - a).norm();
                    let age = t - s.t0;
                    let step = 0.07;
                    let n = ((s.t1 - s.t0) / step) as i32;
                    for k in 0..=n {
                        let born = k as f32 * step;
                        if born <= age {
                            self.spray(o, i as u32 * 17 + k as u32, 2 + s.size as i32, b, way, V3::ZERO, age - born, 0.8 + 0.3 * s.size as f32, 0.6);
                        }
                    }
                }
            }
            ShotKind::Missile | ShotKind::Torpedo | ShotKind::Bomb => {
                let (life, w, seg) = match s.kind { ShotKind::Missile => (2.6, 0.055, 0.1), ShotKind::Torpedo => (3.2, 0.12, 0.13), _ => (2.4, 0.05, 0.2) };
                let old = (t - life).max(s.t0);
                let new = t.min(s.t1);
                if new <= old {
                    return;
                }
                let n = ((new - old) / seg).ceil().max(1.0) as i32;
                // Joints stay put in time, so the line does not crawl.
                let mut a = old;
                let mut p = self.at(s, i, a);
                let tint = if cool { Tint(0.80, 0.84, 0.92) } else { Tint(0.95, 0.80, 0.66) };
                let first = (old / seg).floor() as i32 + 1;
                for k in 0..=n {
                    let b = ((first + k) as f32 * seg).min(new);
                    if b <= a {
                        continue;
                    }
                    let q = self.at(s, i, b);
                    let f = 1.0 - (t - b) / life;
                    o.line(p, q, w, w, 2.0, tint.by(0.55), f.max(0.0) * 0.62);
                    (a, p) = (b, q);
                }
                if t <= s.t1 && s.kind != ShotKind::Bomb {
                    let d = (p - self.at(s, i, t - 0.03)).norm();
                    let big = if s.kind == ShotKind::Torpedo { 2.0 } else { 1.0 };
                    o.line(p - d * (1.5 * big), p + d * (0.35 * big), 0.05, 0.16 * big, 0.0, Tint(1.0, 0.86, 0.5).by(3.4), 1.0);
                }
            }
        }
    }
    fn craft_lines(&self, r: &Record, t: f32, o: &mut Streaks) {
        let f = (t * FPS).clamp(0.0, (r.frames.len() - 1) as f32);
        let a = f.floor() as usize;
        let b = (a + 1).min(r.frames.len() - 1);
        for (k, c) in r.frames[a].fighters.iter().enumerate() {
            let d = &r.frames[b].fighters[k];
            if !c.out || !d.out {
                continue;
            }
            let p = mix(c.pos, d.pos, f - a as f32);
            let v = mix(c.vel, d.vel, f - a as f32).norm();
            let cool = Self::side_of(r, r.fighters[k] as usize) == Faction::Halyard;
            let c = if cool { Tint(0.35, 0.62, 1.0) } else { Tint(1.0, 0.42, 0.08) };
            o.line(p - v * 4.4, p - v * 1.2, 0.02, 0.17, 1.0, c.by(3.0), 0.9);
        }
    }
    fn recent(&self, t: f32, back: f32) -> &[Boom] {
        let a = self.booms.partition_point(|b| b.t < t - back);
        let b = self.booms.partition_point(|b| b.t <= t);
        &self.booms[a..b]
    }
    fn boom_place(&self, b: &Boom, poses: &[Pose], t: f32) -> (V3, V3) {
        match poses.get(b.ship) {
            Some(p) => (p.out(b.at), p.dir(b.way)),
            None if b.kind == BoomKind::Fighter => (b.at + b.way * ((1.0 - exp(-(t - b.t) * 1.2)) / 1.2), b.way.norm()),
            None => (b.at, b.way),
        }
    }
    fn boom_lines(&self, b: &Boom, t: f32, poses: &[Pose], o: &mut Streaks) {
        let age = t - b.t;
        let (at, way) = self.boom_place(b, poses, t);
        let seed = (b.t * 977.0) as u32 + b.ship as u32 * 7919;
        let z = V3::ZERO;
        match b.kind {
            BoomKind::Breach => self.spray(o, seed, (8.0 + b.size * 7.0) as i32, at, way * -1.0, z, age, 1.2 + b.size * 0.4, 1.3),
            BoomKind::Ammo => {
                self.spray(o, seed, 34, at, z, z, age, 2.4 * b.size.max(0.8), 1.6);
                // Rounds cooking off, each its own little rocket.
                for k in 0..(10.0 * b.size) as u32 {
                    let q = seed + k * 13;
                    let born = hash(q, 5) * 1.4;
                    let (a, life) = (age - born, 0.5 + 0.7 * hash(q, 6));
                    if a > 0.0 && a < life {
                        let d = any_dir(q, 7);
                        let v = 26.0 + 30.0 * hash(q, 8);
                        o.line(at + d * (v * (a - 0.09).max(0.0)), at + d * (v * a), 0.03, 0.11, 3.0, GOLD.by(3.4), 1.0 - a / life);
                    }
                }
            }
            BoomKind::Room => self.spray(o, seed, 6, at, z, z, age, 0.9, 0.8),
            BoomKind::Mount | BoomKind::Gun => self.spray(o, seed, 18, at, way * -1.0, z, age, 1.6, 1.2),
            BoomKind::Fighter => self.spray(o, seed, 9, at, z, z, age, 0.9, 0.9),
            BoomKind::Hulk => self.spray(o, seed, 60, at, z, z, age, 4.0, 2.2),
            BoomKind::Walls => {
                for k in 0..10u32 {
                    let c = at + v3(sway(seed, k) * 20.0, 3.0 + 9.0 * hash(seed, k + 40), sway(seed, k + 80) * 12.0) * self.base_k;
                    self.spray(o, seed + k, 16, c, v3(0.0, -1.0, 0.0), z, age - k as f32 * 0.22, 2.2, 1.4);
                }
            }
            BoomKind::Lost => {
                for k in 0..7u32 {
                    let (l, when) = self.crack(b.ship, k);
                    self.spray(o, seed + k, 12, poses[b.ship].out(l), z, z, age - when, 1.5, 1.1);
                }
                self.spray(o, seed + 99, 70, at, z, z, age - SPLIT, 3.0 + b.size, 2.0);
            }
        }
    }
    /// The small blasts that run along a dying hull before it goes.
    fn crack(&self, i: usize, k: u32) -> (V3, f32) {
        let (h, a) = (self.half[i], i as u32 * 71 + k);
        (v3((k as f32 / 6.0 * 1.6 - 0.8) * h.x * if hash(i as u32, 3) < 0.5 { -1.0 } else { 1.0 }, sway(a, 1) * h.y * 0.5, sway(a, 2) * h.z * 0.8), k as f32 * 0.21)
    }

    // ---- everything that glows or drifts as a cloud ----
    pub fn puffs(&self, r: &Record, order: &[u32], t: f32, cap: usize) -> Vec<f32> {
        let mut o = Puffs(Out::new(20, cap));
        let poses = self.poses(r, t);
        self.smoke(r, t, &poses, &mut o);
        // Muzzle flashes, beam ends and missile lights.
        let from = order.partition_point(|i| r.shots[*i as usize].t0 < t - self.longest - 0.2);
        for &i in &order[from..] {
            let s = &r.shots[i as usize];
            if s.t0 > t {
                break;
            }
            let k = i as usize;
            let cool = Self::side_of(r, s.from as usize) == Faction::Halyard;
            let c = if cool { WHITE_BLUE } else { GOLD };
            let age = t - s.t0;
            let dir = (self.vis[k].q1 - self.vis[k].q0).norm();
            match s.kind {
                ShotKind::Gun | ShotKind::BaseGun | ShotKind::Rail => {
                    let big = [1.0, 1.6, 2.5][(s.size as usize).min(2)] * if s.kind == ShotKind::Rail { 1.7 } else { 1.0 };
                    if age < 0.10 {
                        let f = 1.0 - age / 0.10;
                        o.put(self.muzzle(r, s, k, &poses) + dir * (big * 0.5), big * (0.8 + 0.5 * f), STAR, i, age * 5.0, c.by(2.4), f);
                    }
                }
                ShotKind::Beam if t < s.t1 + 0.2 => {
                    let (a, b) = self.beam(r, s, k, t, &poses);
                    let on = 1.0 - smooth(-0.02, 0.2, t - s.t1);
                    let w = [1.0, 1.6, 2.6][(s.size as usize).min(2)];
                    let red = if cool { Tint(1.0, 0.16, 0.08) } else { Tint(1.0, 0.38, 0.05) };
                    let shiver = 1.0 + 0.15 * sin(t * 90.0 + i as f32);
                    o.put(a, w * 0.9 * shiver, GLOW, i, 0.0, red.by(2.5), on * 0.8);
                    if s.outcome != Outcome::Miss {
                        o.put(b, w * 1.9 * shiver, GLOW, i, 0.0, red.by(2.8), on);
                        if s.outcome != Outcome::Shield {
                            o.put(b, w * 2.1, FIRE, i + (t * 24.0) as u32, 0.25, SPARK.by(1.8), on * 0.9);
                        }
                    }
                }
                ShotKind::Missile | ShotKind::Torpedo if t <= s.t1 => {
                    let big = if s.kind == ShotKind::Torpedo { 1.9 } else { 1.0 };
                    o.put(self.at(s, k, t), 0.8 * big, GLOW, i, 0.0, Tint(1.0, 0.80, 0.42).by(1.7), 0.85);
                    if age < 0.35 {
                        o.put(self.vis[k].q0, big * (1.0 + 4.0 * age), SMOKE, i, age / 0.35, Tint(0.5, 0.5, 0.52), 0.35 * (1.0 - age / 0.35));
                    }
                }
                // The fuse light of a falling bomb: something to follow down.
                ShotKind::Bomb if t <= s.t1 => o.put(self.at(s, k, t), 0.7, GLOW, i, 0.0, Tint(1.0, 0.72, 0.30).by(1.5), 0.8),
                _ => {}
            }
        }
        // Hits.
        let a = self.by_end.partition_point(|i| r.shots[*i as usize].t1 < t - 6.0);
        for &i in &self.by_end[a..] {
            let s = &r.shots[i as usize];
            if s.t1 > t {
                break;
            }
            if Self::blast(s) {
                let (at, age) = (self.vis[i as usize].q1, t - s.t1);
                self.fireball(&mut o, at + v3(0.0, 1.2, 0.0), 2.7 * self.base_k, i, age, 1.9);
                self.fireball(&mut o, at + v3(sway(i, 21) * 4.0, 2.5, sway(i, 22) * 3.0) * self.base_k, 1.7 * self.base_k, i + 7, age - 0.18, 1.6);
                self.ring(&mut o, at, 10.0 * self.base_k, i, age, 0.7, 0.9);
                // What it leaves: a pillar of smoke, lit from below while the fire lasts.
                for k in 0..6u32 {
                    let (a, life) = (age - 0.35 * k as f32 - 0.3, 3.6);
                    if a > 0.0 && a < life {
                        let up = v3(sway(i, k + 30) * 1.2 + a * 0.5, 1.0 + a * 2.6, sway(i, k + 40)) * self.base_k;
                        o.put(at + up, self.base_k * (1.3 + 0.9 * a), SMOKE, i + k, a / life, Tint(0.075, 0.055, 0.045), 0.6 * smooth(0.0, 0.2, a / life) * (1.0 - a / life));
                    }
                }
                if age < 2.6 {
                    o.put(at + v3(0.0, 0.8, 0.0), 4.0 * self.base_k, GLOW, i, 0.0, EMBERS.by(1.1), 0.8 * (1.0 - age / 2.6));
                }
                continue;
            }
            if s.t1 < t - 1.6 {
                continue;
            }
            if s.outcome == Outcome::Miss && s.kind != ShotKind::Pd || s.kind == ShotKind::Beam {
                continue;
            }
            let age = t - s.t1;
            let (at, way, _) = self.landing(s, i as usize, &poses);
            let big = match s.kind {
                ShotKind::Gun => [0.9, 1.25, 1.8][(s.size as usize).min(2)],
                ShotKind::BaseGun => 1.8,
                ShotKind::Rail => 2.6 + 0.9 * s.size as f32,
                ShotKind::Missile => 2.7,
                ShotKind::Torpedo => 6.0,
                ShotKind::Bomb => 5.2,
                ShotKind::Fighter => 0.55,
                _ => if s.size >= 1 { 1.5 } else { 0.5 },
            };
            let heavy = big > 2.4;
            match s.outcome {
                Outcome::Shield => {
                    let cool = Self::side_of(r, s.to as usize) == Faction::Halyard;
                    let c = if cool { Tint(0.45, 0.75, 1.0) } else { Tint(1.0, 0.55, 0.2) };
                    if age < 0.22 {
                        o.put(at, big * (1.0 + age * 3.0), GLOW, i, 0.0, c.by(1.8), 1.0 - age / 0.22);
                    }
                    if heavy && age < 0.55 {
                        o.put(at, big * (0.8 + age), FIRE, i, age / 0.55, SPARK.by(2.2), 1.0 - age / 0.55);
                    }
                }
                Outcome::Rock => {
                    let life = 1.3;
                    if age < life {
                        o.put(at - way * age, big * (0.8 + age * 1.6), SMOKE, i, age / life, Tint(0.42, 0.38, 0.33), 0.5 * (1.0 - age / life));
                    }
                }
                Outcome::Miss => {
                    // Flak that found nothing still bursts.
                    if s.size >= 1 && age < 0.7 {
                        o.put(at, 0.8 + age, SMOKE, i, age / 0.7, Tint(0.35, 0.32, 0.30), 0.5 * (1.0 - age / 0.7));
                        if age < 0.1 {
                            o.put(at, 1.1, STAR, i, 0.2, GOLD.by(1.8), 1.0 - age / 0.1);
                        }
                    }
                }
                _ => {
                    let flash = if heavy { 0.20 } else { 0.13 };
                    if age < flash {
                        let f = 1.0 - age / flash;
                        o.put(at - way * 0.4, big * (1.5 + 0.5 * f), STAR, i, age / flash, SPARK.by(3.2), f);
                    }
                    let life = if heavy { 0.95 } else { 0.42 };
                    if age < life {
                        o.put(at - way * (0.3 + age), big * (0.75 + 0.9 * (age / life).sqrt()), FIRE, i, age / life, GOLD.by(2.2), 1.0);
                    }
                    if heavy && age < 1.6 {
                        o.put(at - way * (0.6 + age * 1.5), big * (0.8 + age * 0.9), SMOKE, i + 5, age / 1.6, Tint(0.10, 0.085, 0.075), 0.7 * (1.0 - age / 1.6));
                    }
                }
            }
        }
        for b in self.recent(t, 6.0) {
            self.boom_puffs(b, t, &poses, &mut o);
        }
        o.0.done()
    }
    fn muzzle(&self, r: &Record, s: &Shot, i: usize, poses: &[Pose]) -> V3 {
        // Flashes stay on the barrel while the ship moves on.
        match poses.get(s.from as usize) {
            Some(p) if s.kind != ShotKind::Fighter => self.vis[i].q0 + (p.pos - self.pose(r, s.from as usize, s.t0).pos),
            _ => self.vis[i].q0,
        }
    }
    fn fireball(&self, o: &mut Puffs, at: V3, size: f32, seed: u32, age: f32, life: f32) {
        if age < 0.0 {
            return;
        }
        if age < 0.16 {
            let f = 1.0 - age / 0.16;
            o.put(at, size.min(3.0 + size * 0.35) * (1.2 + f), STAR, seed, age / 0.16, Tint(1.0, 0.86, 0.6).by(4.0 / (1.0 + 0.16 * size)), f);
        }
        let g = age / (life * 0.35);
        if g < 1.0 {
            o.put(at, size * 2.3, GLOW, seed, 0.0, GOLD.by(1.1 / (1.0 + 0.12 * size)), (1.0 - g) * 0.8);
        }
        for k in 0..4u32 {
            let q = seed * 7 + k;
            let late = 0.07 * k as f32 * size.sqrt();
            let (a, life) = (age - late, life * (0.55 + 0.6 * hash(q, 1)));
            if a > 0.0 && a < life {
                let d = any_dir(q, 2) * (size * (0.25 + 0.75 * (a / life).sqrt()));
                o.put(at + d, size * (0.55 + 0.75 * (a / life).sqrt()), FIRE, q, a / life, GOLD.by(2.6), 1.0);
            }
        }
        for k in 0..3u32 {
            let q = seed * 11 + k;
            let (a, life) = (age - life * 0.25, life * (1.3 + hash(q, 1)));
            if a > 0.0 && a < life {
                let d = any_dir(q, 2) * (size * (0.4 + 0.9 * a / life));
                o.put(at + d, size * (0.9 + 1.1 * a / life), SMOKE, q, a / life, Tint(0.075, 0.06, 0.05), 0.75 * smooth(0.0, 0.2, a / life) * (1.0 - a / life));
            }
        }
    }
    fn boom_puffs(&self, b: &Boom, t: f32, poses: &[Pose], o: &mut Puffs) {
        let age = t - b.t;
        let (at, way) = self.boom_place(b, poses, t);
        let seed = (b.t * 977.0) as u32 + b.ship as u32 * 7919;
        match b.kind {
            BoomKind::Breach => {
                self.fireball(o, at + way * 0.6, 0.9 + b.size * 0.7, seed, age, 0.6);
                // Air and scraps blowing out of the hole.
                for k in 0..7u32 {
                    let (a, life) = (age - 0.08 * k as f32, 0.9 + 0.5 * hash(seed, k));
                    if a > 0.0 && a < life {
                        let d = (way + any_dir(seed, k + 9) * 0.35).norm();
                        o.put(at + d * (7.0 * (1.0 - exp(-a * 2.0))), 0.5 + 2.2 * a, SMOKE, seed + k, a / life, Tint(0.60, 0.58, 0.55), 0.30 * (1.0 - a / life));
                    }
                }
            }
            BoomKind::Ammo => {
                self.fireball(o, at, 3.4 * b.size.sqrt() * self.k * 0.8, seed, age, 1.5);
                self.ring(o, at, 9.0 * b.size.sqrt() * self.k, seed, age, 0.6, 0.9);
            }
            BoomKind::Room => self.fireball(o, at, 1.2, seed, age, 0.6),
            BoomKind::Mount | BoomKind::Gun => self.fireball(o, at, 1.9 * b.size, seed, age, 0.95),
            BoomKind::Fighter => self.fireball(o, at, 1.25, seed, age, 0.65),
            BoomKind::Hulk => {
                self.fireball(o, at, 9.0 * b.size, seed, age, 2.2);
                self.fireball(o, at + any_dir(seed, 1) * 6.0, 6.0 * b.size, seed + 3, age - 0.3, 2.0);
                self.ring(o, at, 34.0 * b.size, seed, age, 1.1, 1.0);
            }
            BoomKind::Walls => {
                for k in 0..10u32 {
                    let c = at + v3(sway(seed, k) * 20.0, 3.0 + 9.0 * hash(seed, k + 40), sway(seed, k + 80) * 12.0) * self.base_k;
                    self.fireball(o, c, 4.5 + 3.0 * hash(seed, k + 7), seed + k * 5, age - k as f32 * 0.22, 1.8);
                }
            }
            BoomKind::Lost => {
                let p = &poses[b.ship];
                for k in 0..7u32 {
                    let (l, when) = self.crack(b.ship, k);
                    self.fireball(o, p.out(l), 2.2 * b.size.max(0.7), seed + k, age - when, 0.9);
                }
                let a = age - SPLIT;
                self.fireball(o, p.pos, 7.5 * b.size.max(0.6), seed + 50, a, 2.3);
                self.fireball(o, p.out(v3(self.half[b.ship].x * 0.4, 0.0, 0.0)), 4.5 * b.size.max(0.6), seed + 51, a - 0.2, 2.0);
                self.fireball(o, p.out(v3(self.half[b.ship].x * -0.45, 0.0, 0.0)), 5.0 * b.size.max(0.6), seed + 52, a - 0.35, 2.0);
                self.ring(o, p.pos, 30.0 * b.size.max(0.6), seed, a, 1.0, 1.0);
            }
        }
    }
    #[allow(clippy::too_many_arguments)]
    fn ring(&self, o: &mut Puffs, at: V3, size: f32, seed: u32, age: f32, life: f32, power: f32) {
        if age > 0.0 && age < life {
            let k = age / life;
            o.put(at, size * (0.15 + 0.85 * k.sqrt()), RING, seed, k, Tint(1.0, 0.62, 0.32).by(0.55), power * (1.0 - k) * (1.0 - k));
        }
    }
    /// Flames while rooms burn, and the smoke a badly hurt ship trails.
    fn smoke(&self, r: &Record, t: f32, poses: &[Pose], o: &mut Puffs) {
        for (n, f) in self.fires.iter().enumerate() {
            if t < f.t0 || t > f.t1 + 3.0 {
                continue;
            }
            let p = &poses[f.ship];
            let seed = n as u32 * 1009;
            let (rate, life) = (11.0, 0.62);
            let first = ((t - life).max(f.t0) * rate).ceil() as i32;
            for k in first..=(t.min(f.t1) * rate).floor() as i32 {
                let a = t - k as f32 / rate;
                let q = seed + k as u32;
                let d = (p.dir(f.way) + any_dir(q, 1) * 0.45).norm();
                let at = p.out(f.at) + d * (a * 4.0) + any_dir(q, 3) * 0.5;
                o.put(at, f.size * (0.8 + 1.3 * a) * (0.7 + 0.6 * hash(q, 2)), FIRE, q, a / life, GOLD.by(2.0), 0.95);
            }
            if t < f.t1 {
                o.put(p.out(f.at), f.size * 2.4, GLOW, seed, 0.0, EMBERS.by(0.9 + 0.35 * sin(t * 17.0 + n as f32) + 0.2 * sin(t * 31.0)), 0.7);
            }
            let (rate, life) = (3.2, 2.6);
            let first = ((t - life).max(f.t0) * rate).ceil() as i32;
            for k in first..=(t.min(f.t1) * rate).floor() as i32 {
                let born = k as f32 / rate;
                let a = t - born;
                let q = seed + 500 + k as u32;
                let was = self.pose(r, f.ship, born);
                let at = was.out(f.at) + (was.dir(f.way) * 1.6 + any_dir(q, 1) * 0.9) * (0.6 + a);
                o.put(at, f.size * (1.1 + 1.5 * a), SMOKE, q, a / life, Tint(0.07, 0.058, 0.05), 0.55 * smooth(0.0, 0.25, a / life) * (1.0 - a / life));
            }
        }
        // The base burns where it was struck, more and more of it as its walls go.
        for (n, (c, t0, size)) in self.base_fires.iter().enumerate() {
            let grown = smooth(0.0, 3.0, t - t0) * size;
            if t < *t0 {
                continue;
            }
            let seed = 200_000 + n as u32 * 3001;
            let (rate, life) = (5.0, 0.9);
            for k in (((t - life).max(*t0)) * rate).ceil() as i32..=(t * rate).floor() as i32 {
                let a = t - k as f32 / rate;
                let q = seed + (k as u32 & 1023);
                o.put(*c + v3(sway(q, 1) * 1.4, 0.6 + a * 4.5, sway(q, 2) * 1.4) * grown, grown * (1.5 + 1.2 * a), FIRE, q, a / life, GOLD.by(1.9), 0.95);
            }
            o.put(*c + v3(0.0, 1.0, 0.0), grown * 4.0, GLOW, seed, 0.0, EMBERS.by(0.9 + 0.3 * sin(t * 13.0 + n as f32)), 0.7);
            let (rate, life) = (1.6, 6.0);
            for k in (((t - life).max(*t0)) * rate).ceil() as i32..=(t * rate).floor() as i32 {
                let a = t - k as f32 / rate;
                let q = seed + 1500 + (k as u32 & 1023);
                o.put(*c + v3(a * 0.9 + sway(q, 1), 2.0 + a * 3.4, sway(q, 2) * 1.5) * grown, grown * (1.8 + 0.9 * a), SMOKE, q, a / life, Tint(0.06, 0.05, 0.045), 0.6 * smooth(0.0, 0.2, a / life) * (1.0 - a / life));
            }
        }
        // A trail that thickens as the hull goes: who is losing should show from across the sky.
        for i in 0..poses.len() {
            if t > self.lost[i] + 14.0 {
                continue;
            }
            let hull = self.frame(r, i, (t * FPS) as isize).hull;
            if hull > 0.55 {
                continue;
            }
            let seed = 90_000 + i as u32 * 4001;
            let (rate, life) = (4.0, 3.6);
            let h = self.half[i];
            let first = ((t - life).max(0.0) * rate).ceil() as i32;
            for k in first..=(t * rate).floor() as i32 {
                let born = k as f32 / rate;
                let g = self.frame(r, i, (born * FPS) as isize);
                if g.hull > 0.55 || g.state == ShipState::Gone {
                    continue;
                }
                let bad = ((0.55 - g.hull) / 0.45).clamp(0.0, 1.0);
                let a = t - born;
                let q = seed + k as u32;
                let was = self.pose(r, i, born);
                let from = v3(-h.x * (0.25 + 0.4 * hash(q, 4)), h.y * 0.45 * hash(q, 5), h.z * 0.5 * sway(q, 6));
                let at = was.out(from) + any_dir(q, 1) * (0.7 * a);
                o.put(at, h.y * (0.28 + 0.22 * a) * (0.7 + 0.5 * bad), SMOKE, q, a / life, Tint(0.085, 0.072, 0.065), (0.24 + 0.36 * bad) * smooth(0.0, 0.2, a / life) * (1.0 - a / life));
            }
        }
    }

    // ---- shield flashes ----
    /// Rows for the patch mesh: the ship's shield ellipsoid, a colour, and which way the hit came from, ship-local, with its age.
    pub fn shells(&self, r: &Record, t: f32) -> Vec<f32> {
        let mut o = Out::new(20, 256);
        let poses = self.poses(r, t);
        let mut put = |i: usize, l: V3, wide: f32, age: f32, power: f32| {
            if o.full() {
                return;
            }
            let (p, h) = (&poses[i], self.half[i] * 1.12);
            o.row(p.f * h.x, p.u * h.y, p.s * h.z, p.pos);
            let c = if Self::side_of(r, i) == Faction::Halyard { Tint(0.35, 0.68, 1.0) } else { Tint(1.0, 0.50, 0.16) };
            let d = v3(l.x / h.x, l.y / h.y, l.z / h.z).norm();
            o.v.extend_from_slice(&[c.0 * power, c.1 * power, c.2 * power, wide, d.x, d.y, d.z, age]);
        };
        let a = self.by_end.partition_point(|i| r.shots[*i as usize].t1 < t - 0.6);
        // Under a storm of hits each flash gives way a little, or the ship drowns in white.
        let mut busy = vec![0.0f32; poses.len()];
        for &i in &self.by_end[a..] {
            let s = &r.shots[i as usize];
            if s.t1 > t {
                break;
            }
            if let (Outcome::Shield, Some(b)) = (s.outcome, busy.get_mut(s.to as usize)) {
                *b += if matches!(s.kind, ShotKind::Missile | ShotKind::Torpedo) { 2.0 } else { 0.6 };
            }
        }
        for &i in &self.by_end[a..] {
            let s = &r.shots[i as usize];
            let beam = s.kind == ShotKind::Beam;
            if s.t1 > t && !(beam && s.t0 <= t) {
                if s.t1 > t + 1.2 { break }
                continue;
            }
            let (Outcome::Shield, Some(l)) = (s.outcome, self.vis[i as usize].on) else { continue };
            let (wide, power) = match (s.kind, s.size) {
                (ShotKind::Fighter | ShotKind::Pd, _) => (0.22, 0.6),
                (ShotKind::Gun, 0) => (0.34, 0.8),
                (ShotKind::Gun, 1) => (0.42, 1.0),
                (ShotKind::Beam, _) => (0.62, 1.5),
                (ShotKind::Gun | ShotKind::BaseGun, _) => (0.52, 1.25),
                _ => (0.8, 1.9),
            };
            let age = if beam { ((t - s.t1) / 0.6).max(0.12 + 0.05 * sin(t * 60.0)) } else { (t - s.t1) / 0.6 };
            put(s.to as usize, l, wide, age, power * (3.0 / (1.0 + busy.get(s.to as usize).copied().unwrap_or(0.0))).min(1.0));
        }
        for e in &r.events {
            let (a, up) = match e.what {
                What::ShieldArcDown { arc } => (arc, false),
                What::ShieldArcUp { arc } => (arc, true),
                _ => continue,
            };
            let age = t - secs(e.tick);
            if age < 0.0 {
                break;
            }
            if age < 1.0 && (e.ship as usize) < poses.len() {
                let d = [v3(1.0, 0.0, 0.0), v3(-1.0, 0.0, 0.0), v3(0.0, 0.0, -1.0), v3(0.0, 0.0, 1.0)][(a as usize).min(3)];
                let i = e.ship as usize;
                let l = v3(d.x * self.half[i].x, 0.0, d.z * self.half[i].z);
                put(i, l, if up { 1.15 } else { 1.35 }, if up { 1.0 - age * 0.9 } else { age }, if up { 0.45 } else { 2.2 });
            }
        }
        o.done()
    }

    // ---- solid bits ----
    /// Torn plating in the livery of `side`: transforms only.
    pub fn bits(&self, r: &Record, t: f32, side: usize) -> Vec<f32> {
        let mut o = Out::new(12, 512);
        for (n, b) in self.booms.iter().enumerate() {
            if b.t > t {
                break;
            }
            let s = r.ships.get(b.ship).map_or(1, |s| s.0 as usize);
            if s != side {
                continue;
            }
            let (count, life, speed, late) = match b.kind {
                BoomKind::Breach => ((5.0 + b.size * 5.0) as u32, 7.0, 5.5, 0.0),
                BoomKind::Ammo => (16, 9.0, 13.0, 0.0),
                BoomKind::Mount => (8, 8.0, 6.0, 0.0),
                BoomKind::Gun => (8, 5.0, 7.0, 0.0),
                BoomKind::Lost => (54, 40.0, 8.0, SPLIT),
                BoomKind::Hulk => (30, 20.0, 14.0, 0.0),
                BoomKind::Walls => (30, 12.0, 9.0, 0.6),
                BoomKind::Fighter => (3, 4.0, 5.0, 0.0),
                BoomKind::Room => continue,
            };
            let age = t - b.t - late;
            if age < 0.0 || age > life {
                continue;
            }
            let (origin, way, vel) = if b.ship < r.ships.len() {
                let p = self.pose(r, b.ship, b.t + late);
                let q = self.pose(r, b.ship, b.t + late - 0.1);
                (p, p.dir(b.way), (p.pos - q.pos) * 10.0)
            } else {
                (Pose { pos: b.at, f: v3(1.0, 0.0, 0.0), u: v3(0.0, 1.0, 0.0), s: v3(0.0, 0.0, 1.0) }, b.way, if b.kind == BoomKind::Fighter { b.way * 0.4 } else { V3::ZERO })
            };
            for k in 0..count {
                let q = n as u32 * 257 + k;
                let life = life * (0.55 + 0.45 * hash(q, 1));
                if age > life || o.full() {
                    continue;
                }
                let from = if b.ship < r.ships.len() {
                    if b.kind == BoomKind::Lost {
                        let h = self.half[b.ship];
                        origin.out(v3(sway(q, 11) * h.x * 0.7, sway(q, 12) * h.y * 0.6, sway(q, 13) * h.z * 0.7))
                    } else {
                        origin.out(b.at)
                    }
                } else {
                    b.at
                };
                let d = (any_dir(q, 2) + way * 0.9).norm();
                let v = speed * (0.25 + 0.95 * hash(q, 3));
                // Quick at first, then coasting for good: there is no air to stop it.
                let far = v * (0.45 * age + 0.55 * (1.0 - exp(-age * 1.5)) / 1.5);
                let at = from + vel * age + d * far;
                let small = if b.kind == BoomKind::Fighter { 0.5 } else { 1.0 };
                let size = small * self.k * (0.35 + 1.1 * hash(q, 4) * hash(q, 5)) * (1.0 - smooth(0.8, 1.0, age / life)) * smooth(0.0, 0.05, age);
                if size < 0.05 * self.k {
                    // Too small to see.
                    continue;
                }
                let ax = any_dir(q, 6);
                let w = (0.6 + 3.2 * hash(q, 7)) * (age + 3.0 * hash(q, 8));
                let e1 = ax.cross(v3(0.31, 0.9, 0.22)).norm();
                let e2 = ax.cross(e1);
                let (c, s) = (cos(w), sin(w));
                o.row((e1 * c + e2 * s) * size, (e2 * c - e1 * s) * (size * (0.5 + 0.9 * hash(q, 9))), ax * size, at);
            }
        }
        o.done()
    }
    /// Little craft: 0 and 1 fighters by side, 2 missiles, 3 torpedoes, 4 bombs. Transforms only.
    pub fn craft(&self, r: &Record, order: &[u32], t: f32, what: i64) -> Vec<f32> {
        let mut o = Out::new(12, 512);
        let mut put = |at: V3, d: V3, up: V3, k: f32| {
            let s = d.cross(up).norm();
            let u = s.cross(d);
            o.row(d * k, u * k, s * k, at);
        };
        if what < 2 {
            let f = (t * FPS).clamp(0.0, (r.frames.len() - 1) as f32);
            let a = f.floor() as isize;
            let q = f - a as f32;
            let g = |k: isize, n: usize| &r.frames[(a + k).clamp(0, r.frames.len() as isize - 1) as usize].fighters[n];
            for n in 0..r.fighters.len() {
                if r.ships[r.fighters[n] as usize].0 as i64 != what || !g(0, n).out || !g(1, n).out {
                    continue;
                }
                let p = super::curve([if g(-1, n).out { g(-1, n).pos } else { g(0, n).pos }, g(0, n).pos, g(1, n).pos, if g(2, n).out { g(2, n).pos } else { g(1, n).pos }], q);
                let v = mix(g(0, n).vel, g(1, n).vel, q);
                // Lean into the turn.
                let pull = mix(g(1, n).vel - g(0, n).vel, g(2, n).vel - g(1, n).vel, q);
                put(p, v.norm(), (v3(0.0, 1.0, 0.0) + pull * 0.16).norm(), self.k * 1.55);
            }
            return o.done();
        }
        let kind = [ShotKind::Missile, ShotKind::Torpedo, ShotKind::Bomb][(what - 2).clamp(0, 2) as usize];
        let from = order.partition_point(|i| r.shots[*i as usize].t0 < t - self.longest - 0.1);
        for &i in &order[from..] {
            let s = &r.shots[i as usize];
            if s.t0 > t {
                break;
            }
            if s.kind != kind || s.t1 < t {
                continue;
            }
            let p = self.at(s, i as usize, t);
            let d = (self.at(s, i as usize, t + 0.04) - self.at(s, i as usize, t - 0.04)).norm();
            put(p, d, v3(0.0, 1.0, 0.0), self.k * 1.4);
        }
        o.done()
    }
    /// The brightest things that should light the hulls near them, strongest first: x y z, r g b, energy, reach.
    pub fn lights(&self, r: &Record, order: &[u32], t: f32, eye: V3, most: usize) -> Vec<f32> {
        let poses = self.poses(r, t);
        let mut v: Vec<(f32, [f32; 8])> = vec![];
        let mut put = |at: V3, c: Tint, e: f32, reach: f32| {
            if e > 0.03 {
                v.push((e * reach / (30.0 + at.dist(eye)), [at.x, at.y, at.z, c.0, c.1, c.2, e, reach]));
            }
        };
        for b in self.recent(t, 4.0) {
            let (at, _) = self.boom_place(b, &poses, t);
            let age = t - b.t;
            let (e, reach, len) = match b.kind {
                BoomKind::Breach => (5.0, 16.0, 0.5),
                BoomKind::Ammo => (16.0, 46.0, 1.2),
                BoomKind::Lost => (22.0, 80.0, 1.6),
                BoomKind::Hulk => (24.0, 90.0, 1.6),
                BoomKind::Walls => (14.0, 70.0, 2.6),
                BoomKind::Mount | BoomKind::Gun => (7.0, 22.0, 0.8),
                _ => continue,
            };
            let age = if b.kind == BoomKind::Lost { age - SPLIT } else { age };
            if age > 0.0 && age < len {
                put(at + v3(0.0, 0.5, 0.0), Tint(1.0, 0.56, 0.2), e * (1.0 - age / len) * (1.0 - age / len), reach);
            }
        }
        for f in &self.fires {
            if t > f.t0 && t < f.t1 {
                let p = &poses[f.ship];
                put(p.out(f.at) + p.dir(f.way) * 1.6, Tint(1.0, 0.42, 0.1), f.size * (2.2 + 0.7 * sin(t * 19.0 + f.t0) + 0.4 * sin(t * 33.0)), 13.0);
            }
        }
        let from = order.partition_point(|i| r.shots[*i as usize].t0 < t - 1.2);
        for &i in &order[from..] {
            let s = &r.shots[i as usize];
            if s.t0 > t {
                break;
            }
            let c = if Self::side_of(r, s.from as usize) == Faction::Halyard { WHITE_BLUE } else { GOLD };
            let age = t - s.t0;
            match s.kind {
                ShotKind::Gun | ShotKind::Rail | ShotKind::BaseGun if age < 0.12 && s.size >= 1 => {
                    put(self.vis[i as usize].q0 + (self.vis[i as usize].q1 - self.vis[i as usize].q0).norm() * 1.5, c, (2.0 + 2.0 * s.size as f32) * (1.0 - age / 0.12), 16.0 + 6.0 * s.size as f32);
                }
                ShotKind::Beam if t < s.t1 && s.outcome != Outcome::Miss => {
                    let (a, b) = self.beam(r, s, i as usize, t, &poses);
                    put(b + (a - b).norm() * 1.6, Tint(1.0, 0.25, 0.1), 4.0 + 3.0 * s.size as f32, 20.0);
                }
                _ => {}
            }
        }
        let a = self.by_end.partition_point(|i| r.shots[*i as usize].t1 < t - 1.2);
        for &i in &self.by_end[a..] {
            let s = &r.shots[i as usize];
            if s.t1 > t {
                break;
            }
            if Self::blast(s) {
                let k = 1.0 - (t - s.t1) / 1.2;
                put(self.vis[i as usize].q1 + v3(0.0, 4.0, 4.0), Tint(1.0, 0.56, 0.2), 15.0 * k * k, 34.0 * self.base_k);
                continue;
            }
            if s.t1 < t - 0.4 {
                continue;
            }
            let e = match (s.kind, s.outcome) {
                (_, Outcome::Miss) => continue,
                (ShotKind::Rail | ShotKind::Torpedo | ShotKind::Bomb, _) => 10.0,
                (ShotKind::Missile, _) => 5.0,
                (ShotKind::Gun | ShotKind::BaseGun, _) => 1.5 + 1.2 * s.size as f32,
                _ => continue,
            };
            let (at, way, _) = self.landing(s, i as usize, &poses);
            let k = 1.0 - (t - s.t1) / 0.4;
            put(at - way * 1.4, if s.outcome == Outcome::Shield { Tint(0.5, 0.75, 1.0) } else { Tint(1.0, 0.62, 0.25) }, e * k * k, 10.0 + e * 2.0);
        }
        v.sort_by(|a, b| b.0.total_cmp(&a.0));
        v.truncate(most);
        v.into_iter().flat_map(|x| x.1).collect()
    }
    /// What there is to hear from `t0` up to `t1`: 0 fired or 1 landed, kind, size, outcome, from, to, x y z, seconds it lasts, shot index, when.
    pub fn heard(&self, r: &Record, order: &[u32], t0: f32, t1: f32) -> Vec<f32> {
        let mut out = vec![];
        let start = |i: &u32| r.shots[*i as usize].t0;
        let end = |i: &u32| r.shots[*i as usize].t1;
        for (what, list) in [(0.0, order), (1.0, &self.by_end[..])] {
            let key = |i: &u32| if what == 0.0 { start(i) } else { end(i) };
            let (a, b) = (list.partition_point(|i| key(i) < t0), list.partition_point(|i| key(i) < t1));
            for &i in &list[a.min(b)..b] {
                let s = &r.shots[i as usize];
                let p = if what == 0.0 { self.vis[i as usize].q0 } else { self.vis[i as usize].q1 };
                out.extend_from_slice(&[what, s.kind as u8 as f32, s.size as f32, s.outcome as u8 as f32, s.from as f32, s.to as f32, p.x, p.y, p.z, s.t1 - s.t0, i as f32, key(&i)]);
            }
        }
        out
    }
    /// How much is going on in each of `n` equal stretches of the battle, 0..1.
    pub fn busy(&self, r: &Record, n: usize) -> Vec<f32> {
        let end = secs(r.outcome.ticks).max(0.1);
        let mut v = vec![0.0f32; n.max(1)];
        let mut add = |t: f32, x: f32| v[((t / end * n as f32) as usize).min(n.max(1) - 1)] += x;
        for s in &r.shots {
            add(s.t1, match (s.kind, s.outcome) { (_, Outcome::Miss) => 0.3, (ShotKind::Fighter | ShotKind::Pd, _) => 0.4, (ShotKind::Gun, _) => 1.0, _ => 3.0 });
        }
        for b in &self.booms {
            add(b.t, match b.kind { BoomKind::Lost | BoomKind::Walls => 60.0, BoomKind::Ammo | BoomKind::Hulk => 30.0, BoomKind::Breach => 4.0, _ => 6.0 });
        }
        let mut sorted = v.clone();
        sorted.sort_by(f32::total_cmp);
        let top = sorted[(sorted.len() * 9 / 10).min(sorted.len() - 1)].max(1.0);
        v.iter().map(|x| (x / top).min(1.0)).collect()
    }
    /// Base walls 0..1 at `n` even steps. The record keeps only how they began and ended; the shots that struck say how fast.
    pub fn walls(&self, r: &Record, n: usize) -> Vec<f32> {
        let (Some(a), Some(b)) = (&r.setup.base, &r.outcome.base) else { return vec![0.0; n] };
        let c = catalog();
        let end = secs(r.outcome.ticks).max(0.1);
        let mut v = vec![0.0f32; n.max(2)];
        for s in r.shots.iter().filter(|s| s.outcome == Outcome::Base) {
            let part = r.ships.get(s.from as usize).and_then(|(q, k)| {
                let d = &r.setup.sides[*q as usize].ships[*k as usize].design;
                c.outside(&d.outside.get(s.mount as usize)?.part)
            });
            let worth = match s.kind {
                ShotKind::Bomb => c.bomb.damage * c.battle.wall_bombs,
                ShotKind::Fighter => c.fighter.damage * 0.5 * c.battle.wall_shells,
                ShotKind::Torpedo => part.map_or(0.0, |p| p.damage) * c.battle.wall_bombs,
                _ => part.map_or(0.0, |p| p.damage / p.rounds.max(1) as f32) * c.battle.wall_shells,
            };
            let k = (s.t1 / end * (v.len() - 1) as f32).ceil() as usize;
            let last = v.len() - 1;
            v[k.min(last)] += worth;
        }
        let all: f32 = v.iter().sum();
        let mut sum = 0.0;
        for x in &mut v {
            sum += *x;
            *x = a.walls + (b.walls - a.walls) * sum / all.max(0.001);
        }
        v
    }
    /// Hull left of each side at `n` even steps, 0..1 of what it could be, big ships counting for more: `n` for one side, then the other.
    pub fn hulls(&self, r: &Record, n: usize) -> Vec<f32> {
        let end = secs(r.outcome.ticks).max(0.1);
        let worth: Vec<f32> = r.ships.iter().map(|(s, k)| r.setup.sides[*s as usize].ships[*k as usize].design.hull().map_or(1.0, |h| h.strength as f32)).collect();
        let mut out = Vec::with_capacity(n * 2);
        for side in 0..2u8 {
            let all: f32 = r.ships.iter().zip(&worth).filter(|(s, _)| s.0 == side).map(|x| x.1).sum();
            for k in 0..n {
                let t = end * k as f32 / (n.max(2) - 1) as f32;
                let f = ((t * FPS) as usize).min(r.frames.len() - 1);
                let sum: f32 = (0..r.ships.len()).filter(|i| r.ships[*i].0 == side && t < self.lost[*i]).map(|i| r.frames[f].ships[i].hull * worth[i]).sum();
                out.push(sum / all.max(1.0));
            }
        }
        out
    }
}
