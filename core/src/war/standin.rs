//! A battle in a microsecond, for tests of the map's own rules.
use crate::battle::*;
use crate::math::V3;
use crate::rng::Rng;

/// Strength against strength with a little luck. Good enough to move a war along.
pub fn run(setup: &Setup) -> Record {
    let mut rng = Rng::new(setup.seed);
    let worth = |s: &ShipSetup| -> f32 {
        let c = s.design.check().stats;
        let k = s.condition.as_ref().map_or(1.0, |c| c.hull * (0.3 + 0.7 * c.ammo));
        (c.firepower.iter().sum::<f32>() * 4.0 + c.bombs as f32 * 8.0 + c.fighters as f32 * 9.0 + c.hull_strength * 0.2) * k
    };
    let mut p = [0.0f32; 2];
    for i in 0..2 {
        p[i] = setup.sides[i].ships.iter().map(worth).sum::<f32>() * rng.range(0.85, 1.15);
        if setup.ambush == Some(i as u8) {
            p[i] *= 1.35;
        }
    }
    if let Some(b) = &setup.base {
        p[1] += 250.0 * b.tier as f32 * b.walls + 90.0 * b.guns.iter().sum::<f32>();
    }
    let total = (p[0] + p[1]).max(1.0);
    let win = if p[0] >= p[1] { 0 } else { 1 };
    let left = [if win == 0 { (p[0] - p[1]) / total } else { 0.0 }, if win == 1 { (p[1] - p[0]) / total } else { 0.0 }];
    let (mut ships, mut out) = (vec![], vec![]);
    for side in 0..2 {
        let n = setup.sides[side].ships.len();
        for (i, s) in setup.sides[side].ships.iter().enumerate() {
            let mut c = s.condition.clone().unwrap_or_else(|| Condition::fresh(&s.design));
            let keep = (left[side] * 1.6 + 0.1).min(1.0);
            let dead = side != win || i as f32 >= (n as f32 * keep).ceil();
            c.hull = if dead { 0.0 } else { (c.hull * rng.range(0.4, 0.9)).max(0.1) };
            c.ammo *= 0.6;
            c.fuel *= 0.95;
            for r in c.rooms.iter_mut().chain(c.mounts.iter_mut()) {
                if rng.chance(if dead { 0.5 } else { 0.12 }) {
                    *r = 0.0;
                }
            }
            ships.push((side as u8, i as u8));
            out.push(ShipResult {
                id: s.id, side: side as u8, state: if dead { ShipState::Wreck } else { ShipState::Fighting }, condition: c, damage_dealt: 0.0,
                damage_taken: 0.0, kills: 0, shots: 0, hits: 0, earned: if !dead && rng.chance(0.3) { Some(Trait::Thrifty) } else { None },
            });
        }
    }
    let base = setup.base.clone().map(|mut b| {
        if win == 0 {
            b.walls = 0.0;
            b.guns.iter_mut().for_each(|g| *g = 0.0);
        }
        b
    });
    Record {
        setup: setup.clone(), ships, fighters: vec![], obstacles: vec![], base_pos: setup.base.as_ref().map(|_| V3::ZERO), base_guns: vec![],
        frames: vec![], shots: vec![], events: vec![], moments: vec![], advice: vec![],
        outcome: Outcomes { verdict: if win == 0 { Verdict::Side0 } else { Verdict::Side1 }, how: "destroyed".into(), ticks: 1200, ships: out, base },
        hash: rng.next_u64(),
    }
}
