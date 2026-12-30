//! Twenty-four problems for the drawing table: a fixed enemy, a few rules about what may be sent, and three medals.
//! Every part is available. The dice are fixed too, so a drawing that wins, wins again.
use super::*;
use crate::battle::{BaseSetup, Record, Setup, ShipState, Side, Verdict, RULES_VERSION, TICKS_PER_SEC};
use std::sync::OnceLock;

const FILE: &str = include_str!("../../../data/challenges.json");

#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct Limits {
    /// Most ships.
    pub ships: usize,
    /// Most scrap for the whole fleet.
    pub scrap: Option<i32>,
    /// Classes allowed; empty means any.
    pub classes: Vec<String>,
    /// Kinds of part that may not be fitted: "gun", "beam", "missile", "pd", "shield_core", "armour", "repair", "ammo", "hangar", "bomb_bay"...
    pub without: Vec<String>,
    /// Kinds of part every ship must have at least one of.
    pub with: Vec<String>,
    /// Most computers in one ship.
    pub computers: Option<usize>,
    /// Every ship from the same drawing.
    pub one_design: bool,
}
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(tag = "k", rename_all = "snake_case")]
pub enum Target {
    Win,
    /// The fleet cost no more than this.
    Scrap { most: i32 },
    /// Won within this many seconds.
    Time { most: f32 },
    /// No more ships lost than this.
    Lost { most: usize },
    /// Average hull left, counting lost ships as nothing.
    Hull { least: f32 },
}
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Challenge {
    pub id: String,
    pub name: String,
    /// Who set it (a cast id).
    pub who: String,
    pub text: String,
    /// Shown when asked for, or after a few losses.
    pub hint: String,
    pub enemy: Vec<ShipSpec>,
    #[serde(default)]
    pub enemy_name: String,
    #[serde(default)]
    pub env: Env,
    /// Which side lies in wait, if any: 0 is the player.
    #[serde(default)]
    pub ambush: Option<u8>,
    #[serde(default)]
    pub base: Option<BaseSetup>,
    pub seed: u64,
    pub limits: Limits,
    /// Bronze is always a win. Each medal also needs the ones before it.
    pub silver: Vec<Target>,
    pub gold: Vec<Target>,
}
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, PartialOrd, Ord, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum Medal {
    #[default]
    None,
    Bronze,
    Silver,
    Gold,
}
/// How one attempt went, line by line, for the report.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Judged {
    pub medal: Medal,
    pub won: bool,
    pub scrap: i32,
    pub secs: f32,
    pub lost: usize,
    pub hull: f32,
    /// Every target in words, which medal it belongs to, and whether it was met.
    pub lines: Vec<(Medal, String, bool)>,
}

pub fn challenges() -> &'static [Challenge] {
    static C: OnceLock<Vec<Challenge>> = OnceLock::new();
    C.get_or_init(|| serde_json::from_str(FILE).expect("data/challenges.json is valid"))
}
pub fn challenge(id: &str) -> Option<&'static Challenge> {
    challenges().iter().find(|c| c.id == id)
}
fn kinds(d: &Design) -> Vec<String> {
    let c = catalog();
    let word = |k: serde_json::Value| k.as_str().unwrap_or("").to_string();
    d.inside
        .iter()
        .filter_map(|p| c.inside(&p.part))
        .map(|p| word(serde_json::json!(p.kind)))
        .chain(d.outside.iter().filter_map(|p| c.outside(&p.part)).map(|p| word(serde_json::json!(p.kind))))
        .collect()
}
fn kind_words(k: &str) -> &str {
    match k {
        "gun" => "guns",
        "beam" => "beams",
        "missile" => "missiles or torpedoes",
        "pd" => "point defence",
        "shield_core" => "shields",
        "armour" => "armour",
        "repair" => "repair bays",
        "ammo" => "ammo stores",
        "hangar" => "fighters",
        "bomb_bay" => "bombs",
        "booster" => "boosters",
        "sensor" => "sensors",
        "computer" => "computers",
        _ => "that part",
    }
}
fn plural(n: usize, w: &str) -> String {
    if n == 1 { format!("1 {w}") } else { format!("{n} {w}s") }
}
impl Target {
    /// `ships` is how many may be sent: one ship has one hull.
    pub fn words(&self, ships: usize) -> String {
        match self {
            Target::Win => "Win".into(),
            Target::Scrap { most } => format!("Spend no more than {most} scrap"),
            Target::Time { most } => format!("Win within {}", clock_text(*most)),
            Target::Lost { most: 0 } if ships == 1 => "Bring your ship home".into(),
            Target::Lost { most: 0 } => "Lose no ships".into(),
            Target::Lost { most } => format!("Lose no more than {}", plural(*most, "ship")),
            Target::Hull { least } if ships == 1 => format!("Finish with at least {:.0}% of your hull left", least * 100.0),
            Target::Hull { least } => format!("Finish with at least {:.0}% of all your hulls left", least * 100.0),
        }
    }
    fn met(&self, j: &Judged) -> bool {
        j.won
            && match self {
                Target::Win => true,
                Target::Scrap { most } => j.scrap <= *most,
                Target::Time { most } => j.secs <= *most,
                Target::Lost { most } => j.lost <= *most,
                Target::Hull { least } => j.hull >= *least,
            }
    }
}
impl Limits {
    /// The rules in words, one line each.
    pub fn words(&self) -> Vec<String> {
        let mut o = vec![if self.ships == 1 { "One ship".to_string() } else { format!("Up to {} ships", self.ships) }];
        if let Some(s) = self.scrap {
            o.push(format!("No more than {s} scrap in all"));
        }
        if !self.classes.is_empty() {
            o.push(format!("Only {}", self.classes.iter().map(|c| format!("{c}s")).collect::<Vec<_>>().join(" and ")));
        }
        if !self.without.is_empty() {
            o.push(format!("No {}", self.without.iter().map(|k| kind_words(k)).collect::<Vec<_>>().join(", no ")));
        }
        for k in &self.with {
            o.push(format!("Every ship carries {}", kind_words(k)));
        }
        if let Some(n) = self.computers {
            o.push(format!("No more than {} in each ship", plural(n, "computer")));
        }
        if self.one_design {
            o.push("Every ship from the same drawing".into());
        }
        o
    }
}
impl Challenge {
    /// What keeps this fleet from being sent, in plain words. Empty means it may go.
    pub fn refuse(&self, fleet: &[Design]) -> Vec<String> {
        let l = &self.limits;
        let mut o = vec![];
        if fleet.is_empty() {
            return vec!["Choose at least one ship.".into()];
        }
        if fleet.len() > l.ships {
            o.push(format!("That is {}; this one allows {}.", plural(fleet.len(), "ship"), l.ships));
        }
        let cost = scrap(fleet);
        if let Some(s) = l.scrap.filter(|s| cost > *s) {
            o.push(format!("That fleet costs {cost} scrap; the limit is {s}."));
        }
        for d in fleet {
            if !d.check().buildable() {
                o.push(format!("{} cannot be built as it is drawn.", d.name));
                continue;
            }
            let class = d.hull().map_or("", |h| class_word(h.class));
            if !l.classes.is_empty() && !l.classes.iter().any(|c| c == class) {
                o.push(format!("{} is a {class}; only {} may go.", d.name, l.classes.iter().map(|c| format!("{c}s")).collect::<Vec<_>>().join(" and ")));
            }
            let k = kinds(d);
            for w in l.without.iter().filter(|w| k.contains(w)) {
                o.push(format!("{} carries {}. Take them off for this one.", d.name, kind_words(w)));
            }
            for w in l.with.iter().filter(|w| !k.contains(w)) {
                o.push(format!("{} needs {} for this one.", d.name, kind_words(w)));
            }
            if l.computers.is_some_and(|n| k.iter().filter(|k| *k == "computer").count() > n) {
                o.push(format!("{} has more than {}.", d.name, plural(l.computers.unwrap(), "computer")));
            }
        }
        if l.one_design && fleet.iter().any(|d| d.hull != fleet[0].hull || d.inside != fleet[0].inside || d.outside != fleet[0].outside) {
            o.push("Every ship has to come from the same drawing.".into());
        }
        o.dedup();
        o
    }
    pub fn enemy_ships(&self) -> Vec<Design> {
        self.enemy
            .iter()
            .flat_map(|s| {
                let d = s.design.clone().or_else(|| s.stock.as_ref().and_then(|id| draw::stock(id))).unwrap_or_else(|| draw::draft(Faction::Ember, &s.hull, s.style, &[], s.seed));
                (0..s.n.unwrap_or(1)).map(move |_| d.clone())
            })
            .collect()
    }
    /// The enemy fleet as it will sail, each ship with the name it goes by.
    pub fn enemy_named(&self) -> Vec<(String, Design)> {
        let names = self.enemy.iter().flat_map(|s| (0..s.n.unwrap_or(1)).map(move |i| if i == 0 { s.name.clone() } else { format!("{} {}", s.name, i + 1) }));
        self.enemy_ships().into_iter().zip(names).map(|(d, n)| (if n.is_empty() || n.starts_with(' ') { d.name.clone() } else { n }, d)).collect()
    }
    pub fn setup(&self, fleet: &[Design]) -> Result<Setup, String> {
        if let Some(why) = self.refuse(fleet).into_iter().next() {
            return Err(why);
        }
        let mut them = gen::fleet(&self.enemy_ships(), 101);
        them.iter_mut().zip(self.enemy_named()).for_each(|(s, (name, _))| s.name = name);
        Ok(Setup {
            rules: RULES_VERSION,
            seed: self.seed,
            env: self.env,
            sides: [
                Side { faction: Faction::Halyard, name: "Your ships".into(), ships: gen::fleet(fleet, 1) },
                Side { faction: Faction::Ember, name: if self.enemy_name.is_empty() { "Their ships".into() } else { self.enemy_name.clone() }, ships: them },
            ],
            ambush: self.ambush,
            base: self.base.clone(),
            withdraw: vec![],
        })
    }
    /// The medal, and why. It reads only the record, so a replay is judged the same way.
    pub fn judge(&self, r: &Record) -> Judged {
        let fleet: Vec<Design> = r.setup.sides[0].ships.iter().map(|s| s.design.clone()).collect();
        let own: Vec<_> = r.outcome.ships.iter().filter(|s| s.side == 0).collect();
        let gone = |s: &&&crate::battle::ShipResult| s.state == ShipState::Wreck;
        let mut j = Judged {
            medal: Medal::None,
            won: r.outcome.verdict == Verdict::Side0,
            scrap: scrap(&fleet),
            secs: r.outcome.ticks as f32 / TICKS_PER_SEC as f32,
            lost: own.iter().filter(gone).count(),
            hull: own.iter().map(|s| if s.state == ShipState::Wreck { 0.0 } else { s.condition.hull.max(0.0) }).sum::<f32>() / own.len().max(1) as f32,
            lines: vec![],
        };
        let all = [(Medal::Bronze, vec![Target::Win]), (Medal::Silver, self.silver.clone()), (Medal::Gold, self.gold.clone())];
        let mut going = true;
        for (m, t) in all {
            for t in &t {
                let ok = t.met(&j);
                j.lines.push((m, t.words(self.limits.ships), ok));
                going &= ok;
            }
            if going {
                j.medal = m;
            }
        }
        j
    }
}
pub fn scrap(fleet: &[Design]) -> i32 {
    fleet.iter().map(|d| d.check().stats.scrap).sum()
}
