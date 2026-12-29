//! Who can see what. Sight is a set of circles round ships, bases and drones; hiding places shrink them.
use super::*;

pub const FOG_W: usize = 96;
pub const FOG_H: usize = 64;

/// Serialises the explored grid as text, one bit a cell.
pub(crate) mod packed {
    use super::*;
    use serde::{Deserializer, Serializer};
    pub fn serialize<S: Serializer>(v: &[u8], s: S) -> Result<S::Ok, S::Error> {
        let bits: Vec<u8> = v.chunks(8).map(|c| c.iter().enumerate().fold(0, |a, (i, b)| a | ((*b > 0) as u8) << i)).collect();
        s.serialize_str(&base64(&bits))
    }
    pub fn deserialize<'de, D: Deserializer<'de>>(d: D) -> Result<Vec<u8>, D::Error> {
        let t = String::deserialize(d)?;
        Ok(unbase64(&t).iter().flat_map(|b| (0..8).map(move |i| b >> i & 1)).collect())
    }
}
const B64: &[u8; 64] = b"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
pub fn base64(v: &[u8]) -> String {
    let mut o = String::with_capacity(v.len() * 4 / 3 + 4);
    for c in v.chunks(3) {
        let n = (c[0] as u32) << 16 | (*c.get(1).unwrap_or(&0) as u32) << 8 | *c.get(2).unwrap_or(&0) as u32;
        for i in 0..4 {
            o.push(if i <= c.len() { B64[(n >> (18 - 6 * i) & 63) as usize] as char } else { '=' });
        }
    }
    o
}
pub fn unbase64(s: &str) -> Vec<u8> {
    let (mut o, mut acc, mut bits) = (vec![], 0u32, 0);
    for b in s.bytes() {
        let Some(v) = B64.iter().position(|x| *x == b) else { continue };
        acc = acc << 6 | v as u32;
        bits += 6;
        if bits >= 8 {
            bits -= 8;
            o.push((acc >> bits) as u8);
            acc &= (1 << bits) - 1;
        }
    }
    o
}

/// One circle of sight.
#[derive(Clone, Copy, Debug, PartialEq, Serialize, Deserialize)]
pub struct Sight {
    pub pos: V3,
    pub r: f32,
}
/// Last known facts about an enemy squad.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Ghost {
    pub pos: V3,
    pub heading: f32,
    pub speed: f32,
    /// Map time it was last seen.
    pub t: f32,
    /// In sight at this moment.
    pub now: bool,
    /// Seen from close enough to tell what they are.
    pub close: bool,
    pub name: String,
    pub count: u32,
    /// Empty until seen close.
    pub ships: Vec<GhostShip>,
}
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct GhostShip {
    pub name: String,
    pub hull: String,
    pub class: String,
    /// "fresh", "marked", "badly hurt"
    pub state: String,
}
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct BaseSeen {
    pub name: String,
    pub kind: BaseKind,
    pub side: u8,
    pub walls: f32,
    pub guns: u32,
    /// Warships seen in the dock.
    pub guards: u32,
    pub t: f32,
    pub now: bool,
}

/// How far away a squad can be seen, as a share of the watcher's sight.
pub(crate) fn showing(zones: &[ZoneSpec], q: &Squad) -> f32 {
    let still = q.still >= 3.0;
    let k = match env_at(zones, q.pos) {
        Env::Dust => if still { 0.3 } else { 0.55 },
        Env::Rocks | Env::Ice | Env::Wreckfield if !above(q.pos) => if still { 0.35 } else { 0.75 },
        _ => 1.0,
    };
    if above(q.pos) && q.pos.y > 0.0 { k * 1.15 } else { k }
}

impl War {
    /// Every circle of sight a side has right now.
    pub fn sight_of(&self, side: u8) -> Vec<Sight> {
        let mut v = vec![];
        let mut put = |pos: V3, r: f32| {
            let k = if env_at(&self.spec.zones, pos) == Env::Dust { 0.55 } else { 1.0 };
            v.push(Sight { pos, r: r * k });
        };
        for q in self.squads.iter().filter(|q| q.side == side) {
            put(q.pos, SHIP_SIGHT * q.ships.iter().map(|s| s.sum.sight).fold(1.0, f32::max));
        }
        for b in self.bases.iter().filter(|b| b.side == side) {
            put(b.pos, if b.kind == BaseKind::Lifeboat { SHIP_SIGHT } else { BASE_SIGHT });
        }
        for d in self.drones.iter().filter(|d| d.side == side) {
            put(d.pos, DRONE_SIGHT);
        }
        v
    }
    /// 0 = not seen, 1 = seen, 2 = seen close. `showing` shrinks the watcher's reach.
    pub(crate) fn spot(sight: &[Sight], p: V3, showing: f32) -> u8 {
        let mut best = 0;
        for s in sight {
            let d = s.pos.dist(p);
            if d <= s.r * showing * 0.6 || d <= CONTACT {
                return 2;
            }
            if d <= s.r * showing {
                best = 1;
            }
        }
        best
    }
    /// Can `side` see this squad at this moment?
    pub fn sees(&self, side: u8, squad: &Squad) -> bool {
        squad.side == side || War::spot(&self.sight_of(side), squad.pos, showing(&self.spec.zones, squad)) > 0
    }
    /// Brings both sides' knowledge up to date.
    pub(crate) fn look(&mut self) {
        let t = self.t();
        for side in 0..2u8 {
            let sight = self.sight_of(side);
            let zones = &self.spec.zones;
            let me = &mut self.sides[side as usize];
            if self.ticks % 4 == 0 {
                let (cw, ch) = (self.spec.size[0] / FOG_W as f32, self.spec.size[1] / FOG_H as f32);
                for s in &sight {
                    let x0 = ((s.pos.x - s.r) / cw).max(0.0) as usize;
                    let x1 = (((s.pos.x + s.r) / cw).max(0.0) as usize).min(FOG_W - 1);
                    let z0 = ((s.pos.z - s.r) / ch).max(0.0) as usize;
                    let z1 = (((s.pos.z + s.r) / ch).max(0.0) as usize).min(FOG_H - 1);
                    for z in z0..=z1 {
                        for x in x0..=x1 {
                            let (dx, dz) = ((x as f32 + 0.5) * cw - s.pos.x, (z as f32 + 0.5) * ch - s.pos.z);
                            if dx * dx + dz * dz <= s.r * s.r {
                                me.explored[z * FOG_W + x] = 1;
                            }
                        }
                    }
                }
            }
            me.ghosts.values_mut().for_each(|g| g.now = false);
            let mut fresh = vec![];
            for q in self.squads.iter().filter(|q| q.side != side) {
                let level = War::spot(&sight, q.pos, showing(zones, q));
                if level == 0 {
                    continue;
                }
                let old = me.ghosts.get(&q.id);
                if old.map_or(true, |g| t - g.t > 60.0) && q.docked.is_none() {
                    fresh.push((q.pos, q.ships.len(), old.is_some_and(|g| g.close).then(|| q.name.clone())));
                }
                let close = level == 2 || old.is_some_and(|g| g.close);
                let g = Ghost {
                    pos: q.pos,
                    heading: q.heading,
                    speed: if q.still > 0.0 { 0.0 } else { q.speed },
                    t,
                    now: true,
                    close,
                    name: if close { q.name.clone() } else { "Unknown ships".into() },
                    count: q.ships.len() as u32,
                    ships: if !close {
                        vec![]
                    } else {
                        q.ships.iter().map(|s| GhostShip {
                            name: s.name.clone(),
                            hull: s.design.hull.clone(),
                            class: s.sum.class.clone(),
                            state: if s.condition.hull > 0.85 { "fresh" } else if s.condition.hull > 0.4 { "marked" } else { "badly hurt" }.into(),
                        }).collect()
                    },
                };
                me.ghosts.insert(q.id, g);
            }
            // Forget what is plainly no longer there, and what is long out of date.
            me.ghosts.retain(|_, g| g.now || (t - g.t < 300.0 && !(t - g.t > 2.0 && War::spot(&sight, g.pos, 0.55) > 0)));
            for b in &self.bases {
                let now = b.side != side && sight.iter().any(|s| s.pos.dist(b.pos) <= s.r);
                if now {
                    let guards = self.squads.iter().filter(|q| q.docked == Some(b.id)).flat_map(|q| &q.ships).filter(|s| s.sum.armed && !s.is_hauler()).count() as u32;
                    me.base_seen.insert(b.id, BaseSeen { name: b.name.clone(), kind: b.kind, side: b.side, walls: b.walls, guns: b.guns.iter().filter(|g| **g > 0.05).count() as u32, guards, t, now });
                } else if let Some(s) = me.base_seen.get_mut(&b.id) {
                    s.now = false;
                }
            }
            let bases = &self.bases;
            me.base_seen.retain(|id, _| bases.iter().any(|b| b.id == *id && b.side != side));
            for w in &self.wrecks {
                if sight.iter().any(|s| s.pos.dist(w.pos) <= s.r) {
                    me.wreck_seen.insert(w.id, wreck_card(w));
                }
            }
            // A wreck somebody else has taken is only missed once we look.
            let wrecks = &self.wrecks;
            me.wreck_seen.retain(|id, w| wrecks.iter().any(|x| x.id == *id) || !sight.iter().any(|s| s.pos.dist(w.pos) <= s.r));
            let keen: f32 = self.squads.iter().filter(|q| q.side == side).flat_map(|q| &q.ships).map(|s| s.sum.sight).fold(1.0, f32::max);
            let reach = if keen >= 1.3 { 0.8 } else { 0.4 };
            for m in self.mines.iter().filter(|m| m.side != side) {
                if War::spot(&sight, m.pos, reach) > 0 {
                    me.mine_seen.insert(m.id);
                }
            }
            for (pos, n, name) in fresh {
                let what = name.unwrap_or_else(|| "Unknown ships".into());
                self.tell(side, NoticeKind::Contact, format!("{what} sighted: {n} {}.", if n == 1 { "ship" } else { "ships" }), Some(pos));
            }
        }
        let m: BTreeSet<Id> = self.mines.iter().map(|w| w.id).collect();
        self.sides.iter_mut().for_each(|s| s.mine_seen.retain(|i| m.contains(i)));
    }
}
