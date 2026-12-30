//! A finished battle, read at any moment. Nothing here simulates.
use crate::{reply, Res};
use godot::prelude::*;
use sd_core::battle::*;
use sd_core::math::{wrap, V3};
use serde_json::json;
mod fx;

/// `ships_at`: x y z, yaw, pitch, turn, thrust, hull, shield fore aft port starboard, ammo, power, state, target, band.
pub const SHIP_STRIDE: usize = 17;
/// `fighters_at`: x y z, vx vy vz, alive, out.
pub const FIGHTER_STRIDE: usize = 8;
/// `shots_*`: index, kind, size, from, mount, to, outcome, t0, t1, p0 xyz, p1 xyz, position xyz, direction xyz, path points.
pub const SHOT_STRIDE: usize = 22;
/// `breaches`: time, x y z, dx dy dz, deck, size, event id.
pub const BREACH_STRIDE: usize = 10;

#[derive(GodotClass)]
#[class(no_init, base=RefCounted)]
pub struct SdBattle {
    rec: Record,
    /// Shot indices by start time, and the longest shot, so `shots_alive` only looks at a short window.
    order: Vec<u32>,
    longest: f32,
    look: Option<fx::Look>,
}
fn secs(tick: u32) -> f32 {
    tick as f32 / TICKS_PER_SEC as f32
}
fn lerp(a: f32, b: f32, k: f32) -> f32 {
    a + (b - a) * k
}
/// Catmull-Rom, so ten frames a second look smooth from close up.
fn curve(p: [V3; 4], k: f32) -> V3 {
    let (k2, k3) = (k * k, k * k * k);
    (p[1] * 2.0 + (p[2] - p[0]) * k + (p[0] * 2.0 - p[1] * 5.0 + p[2] * 4.0 - p[3]) * k2 + (p[1] * 3.0 - p[0] - p[2] * 3.0 + p[3]) * k3) * 0.5
}
fn along(s: &Shot, t: f32) -> (V3, V3) {
    let k = if s.t1 > s.t0 { ((t - s.t0) / (s.t1 - s.t0)).clamp(0.0, 1.0) } else { 1.0 };
    let n = s.path.len();
    if n == 0 {
        return (s.p0 + (s.p1 - s.p0) * k, (s.p1 - s.p0).norm());
    }
    let at = |i: isize| if i <= 0 { s.p0 } else if i as usize > n { s.p1 } else { s.path[i as usize - 1] };
    let f = k * (n + 1) as f32;
    let i = (f.floor() as isize).min(n as isize);
    let q = f - i as f32;
    let p = [at(i - 1), at(i), at(i + 1), at(i + 2)];
    let here = curve(p, q);
    (here, (curve(p, (q + 0.05).min(1.05)) - here).norm())
}

impl SdBattle {
    pub fn wrap(rec: Record) -> Gd<Self> {
        let mut order: Vec<u32> = (0..rec.shots.len() as u32).collect();
        order.sort_by(|a, b| rec.shots[*a as usize].t0.total_cmp(&rec.shots[*b as usize].t0));
        let longest = rec.shots.iter().map(|s| s.t1 - s.t0).fold(0.0, f32::max);
        Gd::from_object(SdBattle { rec, order, longest, look: None })
    }
    pub fn record(&self) -> &Record {
        &self.rec
    }
    /// Frame index and how far on towards the next one.
    fn at(&self, t: f64) -> (usize, f32) {
        let f = (t as f32 * TICKS_PER_SEC as f32 / FRAME_EVERY as f32).max(0.0);
        let last = self.rec.frames.len().saturating_sub(1);
        let i = (f.floor() as usize).min(last);
        (i, if i == last { 0.0 } else { f - i as f32 })
    }
    fn frame(&self, i: isize) -> &Frame {
        &self.rec.frames[i.clamp(0, self.rec.frames.len() as isize - 1) as usize]
    }
    fn push_shot(&self, out: &mut Vec<f32>, i: u32, t: f32) {
        let s = &self.rec.shots[i as usize];
        let (p, d) = along(s, t);
        out.extend_from_slice(&[
            i as f32, s.kind as u8 as f32, s.size as f32, s.from as f32, s.mount as f32, s.to as f32, s.outcome as u8 as f32, s.t0, s.t1,
            s.p0.x, s.p0.y, s.p0.z, s.p1.x, s.p1.y, s.p1.z, p.x, p.y, p.z, d.x, d.y, d.z, s.path.len() as f32,
        ]);
    }
    fn first_after(&self, t: f32) -> usize {
        self.order.partition_point(|i| self.rec.shots[*i as usize].t0 < t)
    }
}

#[godot_api]
impl SdBattle {
    #[constant]
    const SHIP: i64 = SHIP_STRIDE as i64;
    #[constant]
    const FIGHTER: i64 = FIGHTER_STRIDE as i64;
    #[constant]
    const SHOT: i64 = SHOT_STRIDE as i64;
    #[constant]
    const BREACH: i64 = BREACH_STRIDE as i64;

    /// The record without frames and shots, plus `seconds`, the strides, and a `t` in seconds on every event and moment.
    #[func]
    fn info(&self) -> GString {
        reply(|| {
            let r = &self.rec;
            let mut events = serde_json::to_value(&r.events).map_err(|_| crate::OOPS.to_string())?;
            let mut moments = serde_json::to_value(&r.moments).map_err(|_| crate::OOPS.to_string())?;
            for v in [&mut events, &mut moments] {
                for e in v.as_array_mut().into_iter().flatten() {
                    e["t"] = (e["tick"].as_f64().unwrap_or(0.0) / TICKS_PER_SEC as f64).into();
                }
            }
            Ok(json!({
                "setup": r.setup, "ships": r.ships, "fighters": r.fighters, "obstacles": r.obstacles, "base_pos": r.base_pos,
                "base_guns": r.base_guns, "events": events, "moments": moments, "advice": r.advice, "outcome": r.outcome,
                "hash": format!("{:016x}", r.hash), "seconds": secs(r.outcome.ticks), "shots": r.shots.len(),
            }))
        })
    }
    /// Seconds from the first shot to the end.
    #[func]
    fn seconds(&self) -> f64 {
        secs(self.rec.outcome.ticks) as f64
    }
    #[func]
    fn ships_at(&self, t: f64) -> PackedFloat32Array {
        if self.rec.frames.is_empty() {
            return PackedFloat32Array::new();
        }
        let (i, k) = self.at(t);
        let i = i as isize;
        let f = [self.frame(i - 1), self.frame(i), self.frame(i + 1), self.frame(i + 2)];
        let mut out = Vec::with_capacity(f[1].ships.len() * SHIP_STRIDE);
        for (n, a) in f[1].ships.iter().enumerate() {
            let get = |j: usize| f[j].ships.get(n).unwrap_or(a);
            let b = get(2);
            let p = curve([get(0).pos, a.pos, b.pos, get(3).pos], k);
            out.extend_from_slice(&[p.x, p.y, p.z, a.yaw + wrap(b.yaw - a.yaw) * k]);
            for (u, v) in [(a.pitch, b.pitch), (a.turn, b.turn), (a.thrust, b.thrust), (a.hull, b.hull), (a.shield[0], b.shield[0]),
                (a.shield[1], b.shield[1]), (a.shield[2], b.shield[2]), (a.shield[3], b.shield[3]), (a.ammo, b.ammo), (a.power, b.power)] {
                out.push(lerp(u, v, k));
            }
            out.extend_from_slice(&[a.state as u8 as f32, a.target as f32, a.band as f32]);
        }
        PackedFloat32Array::from(out.as_slice())
    }
    #[func]
    fn fighters_at(&self, t: f64) -> PackedFloat32Array {
        if self.rec.frames.is_empty() {
            return PackedFloat32Array::new();
        }
        let (i, k) = self.at(t);
        let i = i as isize;
        let f = [self.frame(i - 1), self.frame(i), self.frame(i + 1), self.frame(i + 2)];
        let mut out = Vec::with_capacity(f[1].fighters.len() * FIGHTER_STRIDE);
        for (n, a) in f[1].fighters.iter().enumerate() {
            let get = |j: usize| f[j].fighters.get(n).filter(|q| q.out == a.out).unwrap_or(a);
            let p = curve([get(0).pos, a.pos, get(2).pos, get(3).pos], k);
            let v = a.vel + (get(2).vel - a.vel) * k;
            out.extend_from_slice(&[p.x, p.y, p.z, v.x, v.y, v.z, a.alive as u8 as f32, a.out as u8 as f32]);
        }
        PackedFloat32Array::from(out.as_slice())
    }
    /// Shots fired from `t0` up to but not including `t1`, each placed where it is at `t1`.
    #[func]
    fn shots_between(&self, t0: f64, t1: f64) -> PackedFloat32Array {
        let mut out = vec![];
        for i in &self.order[self.first_after(t0 as f32)..self.first_after(t1 as f32).max(self.first_after(t0 as f32))] {
            self.push_shot(&mut out, *i, t1 as f32);
        }
        PackedFloat32Array::from(out.as_slice())
    }
    /// Shots in flight at `t`, each placed where it is at `t`.
    #[func]
    fn shots_alive(&self, t: f64) -> PackedFloat32Array {
        let t = t as f32;
        let mut out = vec![];
        for i in &self.order[self.first_after(t - self.longest - 0.001)..] {
            let s = &self.rec.shots[*i as usize];
            if s.t0 > t {
                break;
            }
            if s.t1 >= t {
                self.push_shot(&mut out, *i, t);
            }
        }
        PackedFloat32Array::from(out.as_slice())
    }
    /// The whole path of one shot, for missile trails.
    #[func]
    fn shot_path(&self, index: i64) -> PackedVector3Array {
        let mut out = PackedVector3Array::new();
        if let Some(s) = usize::try_from(index).ok().and_then(|i| self.rec.shots.get(i)) {
            for p in std::iter::once(&s.p0).chain(&s.path).chain(std::iter::once(&s.p1)) {
                out.push(Vector3::new(p.x, p.y, p.z));
            }
        }
        out
    }
    /// 0..1 for each inside part, then each outside part, of this ship at `t`.
    #[func]
    fn room_state(&self, ship: i64, t: f64) -> PackedFloat32Array {
        PackedFloat32Array::from(self.rooms(ship, t).unwrap_or_default().as_slice())
    }
    /// Holes made in this ship up to `t`, oldest first, ship-local.
    #[func]
    fn breaches(&self, ship: i64, t: f64) -> PackedFloat32Array {
        let mut out = vec![];
        for e in &self.rec.events {
            if secs(e.tick) as f64 > t {
                break;
            }
            if e.ship as i64 != ship {
                continue;
            }
            if let What::Breach { at, dir, deck, size, .. } = &e.what {
                out.extend_from_slice(&[secs(e.tick), at.x, at.y, at.z, dir.x, dir.y, dir.z, *deck as f32, *size, e.id as f32]);
            }
        }
        PackedFloat32Array::from(out.as_slice())
    }
    /// Why this happened, oldest cause first.
    #[func]
    fn explain(&self, event_id: i64) -> GString {
        reply(|| Ok(sd_core::battle::explain(&self.rec, event_id as u32)))
    }

    // ---- the picture: see `battle/fx.rs`. Each call is a pure function of `t`; most give MultiMesh rows. ----
    /// Once, before the calls below. Ships are drawn `scale` times their size in the rules, their decks `rise` of that; `half` holds each hull's half extents,
    /// `muzzles` the drawn base guns, in the order of `base_guns`.
    #[func]
    fn set_look(&mut self, scale: f64, rise: f64, half: PackedVector3Array, muzzles: PackedVector3Array, base_scale: f64) {
        let v = |a: &PackedVector3Array| a.as_slice().iter().map(|p| sd_core::math::v3(p.x, p.y, p.z)).collect::<Vec<_>>();
        if !self.rec.frames.is_empty() {
            self.look = Some(fx::Look::new(&self.rec, scale as f32, rise as f32, v(&half), &v(&muzzles), base_scale as f32));
        }
    }
    /// 12 floats a ship: its drawn transform, row by row as in a MultiMesh, unscaled.
    #[func]
    fn poses(&self, t: f64) -> PackedFloat32Array {
        self.draw(|l| {
            l.poses(&self.rec, t as f32).iter().flat_map(|p| [p.f.x, p.u.x, p.s.x, p.pos.x, p.f.y, p.u.y, p.s.y, p.pos.y, p.f.z, p.u.z, p.s.z, p.pos.z]).collect()
        })
    }
    /// For each outside part of a ship: turn, tilt, recoil.
    #[func]
    fn turrets(&self, ship: i64, t: f64) -> PackedFloat32Array {
        self.draw(|l| if ship >= 0 && (ship as usize) < self.rec.ships.len() { l.turrets(&self.rec, ship as usize, t as f32) } else { vec![] })
    }
    /// Bright lines, 16 floats each: tracers, beams, trails, sparks, fighter exhausts.
    #[func]
    fn streaks(&self, t: f64, most: i64) -> PackedFloat32Array {
        self.draw(|l| l.streaks(&self.rec, &self.order, t as f32, most.max(1) as usize))
    }
    /// Clouds, 20 floats each: flashes, fireballs, flames, smoke, blast rings.
    #[func]
    fn puffs(&self, t: f64, most: i64) -> PackedFloat32Array {
        self.draw(|l| l.puffs(&self.rec, &self.order, t as f32, most.max(1) as usize))
    }
    /// Shield flashes, 20 floats each.
    #[func]
    fn shells(&self, t: f64) -> PackedFloat32Array {
        self.draw(|l| l.shells(&self.rec, t as f32))
    }
    /// Torn plating of one side, 12 floats each.
    #[func]
    fn bits(&self, t: f64, side: i64) -> PackedFloat32Array {
        self.draw(|l| l.bits(&self.rec, t as f32, side as usize))
    }
    /// 0 and 1 fighters by side, 2 missiles, 3 torpedoes, 4 bombs; 12 floats each.
    #[func]
    fn craft(&self, t: f64, what: i64) -> PackedFloat32Array {
        self.draw(|l| l.craft(&self.rec, &self.order, t as f32, what))
    }
    /// The strongest lights near `eye`, 8 floats each: x y z, r g b, energy, reach.
    #[func]
    fn lights(&self, t: f64, eye: Vector3, most: i64) -> PackedFloat32Array {
        self.draw(|l| l.lights(&self.rec, &self.order, t as f32, sd_core::math::v3(eye.x, eye.y, eye.z), most.max(0) as usize))
    }
    /// Shots fired and landed from `t0` up to `t1`, 12 floats each: 0 fired / 1 landed, kind, size, outcome, from, to, x y z, seconds, index, when.
    #[func]
    fn heard(&self, t0: f64, t1: f64) -> PackedFloat32Array {
        self.draw(|l| l.heard(&self.rec, &self.order, t0 as f32, t1 as f32))
    }
    /// How much is going on in each of `n` equal stretches, 0..1.
    #[func]
    fn busy(&self, n: i64) -> PackedFloat32Array {
        self.draw(|l| l.busy(&self.rec, n.clamp(1, 4096) as usize))
    }
    /// Base walls 0..1 at `n` even steps from start to end.
    #[func]
    fn walls(&self, n: i64) -> PackedFloat32Array {
        self.draw(|l| l.walls(&self.rec, n.clamp(2, 4096) as usize))
    }
    /// Hull left of side 0 at `n` even steps, then of side 1.
    #[func]
    fn hulls(&self, n: i64) -> PackedFloat32Array {
        self.draw(|l| l.hulls(&self.rec, n.clamp(2, 4096) as usize))
    }
    /// Seconds between a ship being lost and its hull parting.
    #[func]
    fn split_after(&self) -> f64 {
        fx::SPLIT as f64
    }
}
impl SdBattle {
    fn draw(&self, f: impl FnOnce(&fx::Look) -> Vec<f32>) -> PackedFloat32Array {
        let out = self.look.as_ref().and_then(|l| crate::guard(|| Ok(f(l))).ok()).unwrap_or_default();
        PackedFloat32Array::from(out.as_slice())
    }
}
impl SdBattle {
    fn rooms(&self, ship: i64, t: f64) -> Res<Vec<f32>> {
        let (side, n) = *usize::try_from(ship).ok().and_then(|i| self.rec.ships.get(i)).ok_or("No such ship.")?;
        let s = &self.rec.setup.sides[side as usize].ships[n as usize];
        let (inside, outside) = (s.design.inside.len(), s.design.outside.len());
        let mut out = vec![1.0; inside + outside];
        if let Some(c) = &s.condition {
            for (o, v) in out.iter_mut().zip(c.rooms.iter().take(inside)) {
                *o = *v;
            }
            for (o, v) in out[inside..].iter_mut().zip(&c.mounts) {
                *o = *v;
            }
        }
        let mut set = |i: usize, v: f32| {
            if let Some(o) = out.get_mut(i) {
                *o = v
            }
        };
        for e in &self.rec.events {
            if secs(e.tick) as f64 > t {
                break;
            }
            if e.ship as i64 != ship {
                continue;
            }
            match e.what {
                What::RoomDamaged { room, left } => set(room as usize, left),
                What::RoomLost { room } => set(room as usize, 0.0),
                What::RoomRepaired { room } => set(room as usize, 1.0),
                What::MountLost { mount } | What::PlateGone { mount } => set(inside + mount as usize, 0.0),
                _ => {}
            }
        }
        Ok(out)
    }
}
