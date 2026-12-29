//! What the difficulty setting changes: how much each side starts with, how many ships Ember sends, how worn they are, how
//! well they are drawn against yours, and when they come. All of it can be seen on the map. Never stats, sight or dice.
use super::draw;
use super::*;

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Terms {
    /// The computer's starting stock, and the player's in a mission.
    pub theirs: f32,
    pub yours: f32,
    /// Times the wear a mission's enemy ships arrive with, and wear on top of that.
    pub worn: f32,
    pub tired: f32,
    /// Ships more (or fewer) in each of a mission's enemy squads of three and over.
    pub ships: i32,
    /// Times the most warships a mission lets Ember keep.
    pub fleet: f32,
    /// Times the waits before a mission's enemy squads set out.
    pub wait: f32,
    /// How many ships of each arriving squad are drawn to answer what Ember has met.
    pub answers: usize,
    /// Practice battles behind each of those drawings: ideas tried, as anybody could on the test range.
    pub tries: usize,
}
impl Difficulty {
    pub fn terms(self) -> Terms {
        match self {
            Difficulty::Apprentice => Terms { theirs: 0.6, yours: 1.3, worn: 1.3, tired: 0.12, fleet: 0.6, ships: -1, wait: 1.2, answers: 0, tries: 0 },
            Difficulty::Journeyman => Terms { theirs: 1.0, yours: 1.0, worn: 1.0, tired: 0.0, fleet: 1.0, ships: 0, wait: 1.0, answers: 0, tries: 0 },
            Difficulty::Master => Terms { theirs: 1.3, yours: 0.9, worn: 0.75, tired: 0.0, fleet: 1.1, ships: 0, wait: 0.92, answers: 1, tries: 0 },
            Difficulty::Foreman => Terms { theirs: 1.6, yours: 0.8, worn: 0.5, tired: 0.0, fleet: 1.25, ships: 1, wait: 0.85, answers: 2, tries: 1 },
        }
    }
}

fn class_of(s: &ShipSpec) -> Option<HullClass> {
    s.design.as_ref().and_then(|d| d.hull()).map(|h| h.class).or_else(|| s.stock.as_deref().and_then(draw::stock).and_then(|d| d.hull().map(|h| h.class))).or_else(|| catalog().hull(&s.hull).map(|h| h.class))
}
fn warship(s: &ShipSpec) -> bool {
    class_of(s).is_some_and(|c| c != HullClass::Hauler)
}
fn count(q: &SquadSpec) -> usize {
    q.ships.iter().map(|s| s.n.unwrap_or(1) as usize).sum()
}
fn number(n: usize) -> &'static str {
    ["no", "one", "two", "three", "four", "five", "six"][n.min(6)]
}
/// `{n:key}` is the number of ships in that squad, in words; `{N:key}` the same to start a sentence.
fn numbers(text: &mut String, squads: &[SquadSpec]) {
    if !text.contains(":") || !text.contains('{') {
        return;
    }
    for q in squads {
        let w = number(count(q));
        *text = text.replace(&format!("{{n:{}}}", q.key), w).replace(&format!("{{N:{}}}", q.key), &format!("{}{}", w[..1].to_uppercase(), &w[1..]));
    }
}

impl MapSpec {
    /// The map as this setting has it. Conquest keeps its even start: there only stock and planning differ.
    pub fn at_level(&self, level: Difficulty) -> MapSpec {
        let mut m = self.clone();
        if m.levelled {
            return m;
        }
        m.levelled = true;
        let k = level.terms();
        if m.kind == MapKind::Mission && m.sides[1].ai.is_some() {
            if let Some(most) = m.sides[1].ai.as_mut().and_then(|a| a.most.as_mut()) {
                *most = ((*most as f32 * k.fleet).round() as usize).max(2);
            }
            for q in m.squads.iter_mut().filter(|q| q.side == 1 && !q.steady) {
                let guns = q.ships.iter().filter(|s| warship(s)).map(|s| s.n.unwrap_or(1)).sum::<u32>();
                if k.ships < 0 && guns >= 3 {
                    // One of several alike goes first, or else the last named.
                    let i = q.ships.iter().rposition(|s| warship(s) && s.n.unwrap_or(1) > 1).or(q.ships.iter().rposition(warship));
                    if let Some(i) = i {
                        match q.ships[i].n {
                            Some(n) if n > 1 => q.ships[i].n = Some(n - 1),
                            _ => { q.ships.remove(i); }
                        }
                    }
                }
                if k.ships > 0 && guns >= 3 && count(q) < SQUAD_SIZE {
                    if let Some(i) = q.ships.iter().rposition(warship) {
                        q.ships[i].n = Some(q.ships[i].n.unwrap_or(1) + 1);
                    }
                }
                for s in q.ships.iter_mut().filter(|s| warship(s)) {
                    s.hurt = (s.hurt * k.worn + k.tired).min(0.8);
                }
                let mut left = k.answers;
                for s in q.ships.iter_mut().filter(|s| warship(s) && s.after.is_none() && s.design.is_none() && class_of(s) != Some(HullClass::Bomber)) {
                    if left == 0 {
                        break;
                    }
                    left -= 1;
                    s.after = Some(After::Counter);
                }
            }
            let theirs: BTreeSet<&str> = m.squads.iter().filter(|q| q.side == 1 && !q.steady).map(|q| q.key.as_str()).collect();
            for t in &mut m.triggers {
                if !t.steady && t.then.iter().any(|a| matches!(a, Act::Arrive { squad } if theirs.contains(squad.as_str()))) {
                    t.when.iter_mut().for_each(|c| sooner(c, k.wait));
                }
            }
            // A countdown to somebody's arrival says when that is.
            let due: BTreeMap<String, f32> = m.triggers.iter().filter_map(|t| t.when.iter().find_map(|c| if let Cond::Time { s } = c { Some((t.id.clone(), *s)) } else { None })).collect();
            for t in &mut m.triggers {
                let from = t.when.iter().find_map(|c| if let Cond::Time { s } = c { Some(*s) } else { None }).unwrap_or(0.0);
                for a in &mut t.then {
                    if let Act::Clock { s, until: Some(u), .. } = a {
                        *s = due.get(u).map_or(*s, |d| (d - from).max(1.0));
                    }
                }
            }
        }
        let squads = m.squads.clone();
        m.brief.iter_mut().chain(&mut m.debrief).for_each(|l| numbers(&mut l.text, &squads));
        for o in &mut m.objectives {
            numbers(&mut o.text, &squads);
            numbers(&mut o.hint, &squads);
        }
        for a in m.triggers.iter_mut().flat_map(|t| &mut t.then) {
            if let Act::Say { text, .. } | Act::Notice { text } = a {
                numbers(text, &squads);
            }
        }
        m
    }
}
fn sooner(c: &mut Cond, k: f32) {
    match c {
        Cond::Time { s } | Cond::After { s, .. } => *s = (*s * k).round(),
        Cond::Any { of } => of.iter_mut().for_each(|c| sooner(c, k)),
        _ => {}
    }
}
