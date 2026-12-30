//! Wars and campaigns as text, and back. A save is the state itself, so a change of rules never ends one: what was
//! saved goes on, and battles from then on are fought by today's rules. Only replays belong to one set of rules.
use super::campaign::Campaign;
use super::*;
use crate::battle::{Setup, RULES_VERSION};
use serde_json::Value;

const UNREADABLE: &str = "This save cannot be read.";
const DAMAGED: &str = "This save is damaged.";
const NEWER: &str = "This was saved by a newer version of the game. Update the game to go on with it.";
/// Far beyond anything the rules allow, near enough that arithmetic stays sound.
const FAR: f64 = 1e9;
const MOST_SQUADS: usize = 400;
const MOST_SHIPS: usize = 64;

/// Reads the text and refuses what a newer version wrote, whatever shape that has.
fn open(json: &str) -> Result<Value, String> {
    let v: Value = serde_json::from_str(json).map_err(|_| UNREADABLE.to_string())?;
    let rules = v.get("rules").and_then(Value::as_u64).ok_or(UNREADABLE)?;
    if rules > RULES_VERSION as u64 {
        return Err(NEWER.into());
    }
    if !sound(&v) {
        return Err(DAMAGED.into());
    }
    Ok(v)
}
/// No number is so large that sums with it stop working. Whole numbers are seeds, counts and ids, held by their types.
fn sound(v: &Value) -> bool {
    match v {
        Value::Number(n) => !n.is_f64() || n.as_f64().is_some_and(|x| x.abs() <= FAR),
        Value::Array(a) => a.iter().all(sound),
        Value::Object(o) => o.values().all(sound),
        _ => true,
    }
}
/// Makes a design from an older version fit the parts there are today. False when its hull is gone.
fn fit(d: &mut Design, c: Option<&mut Condition>) -> bool {
    let k = catalog();
    let Some(h) = d.hull() else { return false };
    let known_in: Vec<bool> = d.inside.iter().map(|p| k.inside(&p.part).is_some() && p.deck < h.decks.len() && (0..h.length).contains(&p.x) && (0..h.width).contains(&p.z)).collect();
    let known_out: Vec<bool> = d.outside.iter().map(|o| k.outside(&o.part).is_some() && h.mounts.iter().any(|m| m.id == o.mount)).collect();
    if let Some(c) = c {
        for (list, known) in [(&mut c.rooms, &known_in), (&mut c.mounts, &known_out)] {
            list.resize(known.len(), 1.0);
            let mut i = 0;
            list.retain(|_| { i += 1; known[i - 1] });
            list.iter_mut().for_each(|x| *x = x.clamp(0.0, 1.0));
        }
        for x in [&mut c.hull, &mut c.ammo, &mut c.fuel] {
            *x = x.clamp(0.0, 1.0);
        }
        c.bombs = c.bombs.clamp(0, 999);
        c.fighters = c.fighters.clamp(0, 999);
    }
    d.main = d.main.filter(|m| known_in.get(*m) == Some(&true)).map(|m| known_in[..m].iter().filter(|k| **k).count());
    let mut i = 0;
    d.inside.retain(|_| { i += 1; known_in[i - 1] });
    let mut i = 0;
    d.outside.retain(|_| { i += 1; known_out[i - 1] });
    true
}
/// A drawing from a saved library as this version can use it: parts it no longer has are left out. None when its hull is gone.
pub fn design_today(mut d: Design) -> Option<Design> {
    fit(&mut d, None).then_some(d)
}
/// A kept battle, checked so that a screen can show who fought. It keeps the rules it was fought under.
pub fn setup_today(mut s: Setup) -> Option<Setup> {
    let rules = s.rules;
    let good = fit_setup(&mut s);
    s.rules = rules;
    good.then_some(s)
}
fn fit_ship(s: &mut Ship) -> bool {
    let good = fit(&mut s.design, Some(&mut s.condition));
    if good {
        s.traits.truncate(2);
        s.cargo.parts.retain(|p, n| *n > 0 && part_known(p));
        // Sums are worked out from numbers that may have changed since.
        s.sum = sum_up(&s.design);
    }
    good
}
fn fit_setup(s: &mut Setup) -> bool {
    s.rules = RULES_VERSION;
    s.sides.iter_mut().all(|side| side.ships.len() <= SQUAD_SIZE && side.ships.iter_mut().all(|x| fit(&mut x.design, x.condition.as_mut())))
        && s.ambush.is_none_or(|a| a < 2)
        && s.base.as_ref().is_none_or(|b| b.guns.len() <= 24)
        && s.sides.iter().any(|x| !x.ships.is_empty())
}
fn part_known(id: &str) -> bool {
    catalog().inside(id).is_some() || catalog().outside(id).is_some()
}
/// `[known design].retain`, for lists where one gone hull is no loss.
fn fit_known(list: &mut Vec<Known>) {
    list.retain_mut(|k| fit(&mut k.design, None));
}

impl War {
    /// Loading a save. A result that was locked stays locked: quitting is not a retry.
    pub fn from_save(json: &str) -> Result<War, String> {
        let mut w: War = serde_json::from_value(open(json)?).map_err(|_| UNREADABLE.to_string())?;
        if !w.bring_up_to_date(false) {
            return Err(DAMAGED.into());
        }
        if let Some(l) = &mut w.last {
            l.open = false;
        }
        Ok(w)
    }
    /// Text that `from_save` reads back. Checked here, because a number gone bad would only be found out when it is too late.
    pub fn to_save(&self) -> Result<String, String> {
        let bad = |_| "This war has gone wrong and could not be saved.".to_string();
        let text = serde_json::to_string(self).map_err(bad)?;
        serde_json::from_str::<War>(&text).map_err(bad)?;
        Ok(text)
    }
    /// Checks what the rules take for granted, and gives the war today's rules. False when it cannot be a war.
    fn bring_up_to_date(&mut self, inner: bool) -> bool {
        self.rules = RULES_VERSION;
        let size = self.spec.size;
        let good = self.sides.iter().all(|s| s.explored.len() == FOG_W * FOG_H)
            && size.iter().all(|s| (1.0..=1e5).contains(s))
            && self.spec.sides.len() == 2
            && self.squads.len() <= MOST_SQUADS
            && self.bases.len() <= MOST_SQUADS
            && self.squads.iter().all(|q| q.side < 2 && q.ships.len() <= MOST_SHIPS)
            && self.bases.iter().all(|b| b.side <= 2 && b.capturer.is_none_or(|c| c < 2) && b.queue.len() <= 1000)
            && self.wrecks.iter().all(|w| w.from_side <= 2)
            && self.drones.iter().all(|d| d.side < 2)
            && self.mines.iter().all(|d| d.side < 2);
        if !good {
            return false;
        }
        let ships = self.squads.iter_mut().flat_map(|q| &mut q.ships).chain(self.bases.iter_mut().flat_map(|b| &mut b.berth)).chain(&mut self.reserve);
        for s in ships {
            if !fit_ship(s) {
                return false;
            }
        }
        for b in &mut self.bases {
            b.stock.parts.retain(|p, _| part_known(p));
            b.queue.retain_mut(|q| fit(&mut q.design, None));
        }
        for w in &mut self.wrecks {
            w.stock.parts.retain(|p, _| part_known(p));
            if w.blueprint.as_mut().is_some_and(|d| !fit(d, None)) {
                w.blueprint = None;
            }
            if w.computer.as_ref().is_some_and(|c| !part_known(&c.0)) {
                w.computer = None;
            }
        }
        for s in &mut self.sides {
            fit_known(&mut s.known);
            s.computers.retain(|c| part_known(&c.0));
        }
        if let Some(p) = &mut self.pending {
            if !fit_setup(&mut p.setup) || p.sides.iter().any(|s| *s > 2) || p.sides.iter().all(|s| *s > 1) {
                return false;
            }
        }
        // The map as it was before the last battle, kept for a redraft. Without it there is simply no redraft.
        if self.last.as_mut().is_some_and(|l| inner || l.before.pending.is_none() || l.before.last.is_some() || !l.before.bring_up_to_date(true)) {
            self.last = None;
        }
        true
    }
}
impl Campaign {
    pub fn from_save(json: &str) -> Result<Self, String> {
        let mut c: Campaign = serde_json::from_value(open(json)?).map_err(|_| "This campaign cannot be read.".to_string())?;
        c.rules = RULES_VERSION;
        if c.next > campaign::missions().len() || c.done.len() != c.next {
            return Err("This campaign is damaged.".into());
        }
        c.veterans.truncate(campaign::VETERANS);
        c.veterans.retain_mut(fit_ship);
        c.computers.retain(|x| part_known(&x.0));
        fit_known(&mut c.seen_by_ember);
        Ok(c)
    }
    pub fn to_save(&self) -> Result<String, String> {
        let bad = |_| "This campaign has gone wrong and could not be saved.".to_string();
        let text = serde_json::to_string(self).map_err(bad)?;
        serde_json::from_str::<Campaign>(&text).map_err(bad)?;
        Ok(text)
    }
}

#[cfg(test)]
mod tests;
