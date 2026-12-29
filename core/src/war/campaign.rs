//! The twelve missions, and what is carried from one to the next.
use super::*;
use std::sync::OnceLock;

const FILES: [&str; 12] = [
    include_str!("../../../data/missions/01_clocking_off.json"),
    include_str!("../../../data/missions/02_slip_four.json"),
    include_str!("../../../data/missions/03_finders.json"),
    include_str!("../../../data/missions/04_kiln.json"),
    include_str!("../../../data/missions/05_dust_rules.json"),
    include_str!("../../../data/missions/06_dead_weight.json"),
    include_str!("../../../data/missions/07_marked_drawings.json"),
    include_str!("../../../data/missions/08_two_kettles.json"),
    include_str!("../../../data/missions/09_foreman.json"),
    include_str!("../../../data/missions/10_night_shift.json"),
    include_str!("../../../data/missions/11_short_commons.json"),
    include_str!("../../../data/missions/12_the_crucible.json"),
];
const BOOK: &str = include_str!("../../../data/missions/campaign.json");

/// The cast, the acts and the endings.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Book {
    pub cast: Vec<Person>,
    pub acts: Vec<ActCard>,
    pub endings: Vec<Ending>,
    /// Said when the player loses a mission, one at a time.
    pub losses: Vec<LineSpec>,
}
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Person {
    pub id: String,
    pub name: String,
    pub role: String,
    pub faction: Faction,
    pub about: String,
}
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct ActCard {
    pub name: String,
    pub text: String,
}
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Ending {
    pub id: String,
    pub title: String,
    pub lines: Vec<LineSpec>,
}
pub fn book() -> &'static Book {
    static B: OnceLock<Book> = OnceLock::new();
    B.get_or_init(|| serde_json::from_str(BOOK).expect("data/missions/campaign.json is valid"))
}
pub fn missions() -> &'static [MapSpec] {
    static M: OnceLock<Vec<MapSpec>> = OnceLock::new();
    M.get_or_init(|| FILES.iter().map(|f| serde_json::from_str(f).unwrap_or_else(|e| panic!("mission file: {e}: {}", &f[..80.min(f.len())]))).collect())
}
pub fn mission(id: &str) -> Option<MapSpec> {
    missions().iter().find(|m| m.id == id).cloned()
}
/// Keeps the lines whose condition holds.
pub fn said(lines: &[LineSpec], flags: &BTreeMap<String, i32>) -> Vec<LineSpec> {
    let on = |f: &str| flags.get(f).copied().unwrap_or(0) > 0;
    lines.iter().filter(|l| l.only_if.as_ref().map_or(true, |f| f.strip_prefix('!').map_or_else(|| on(f), |n| !on(n)))).cloned().collect()
}

pub const VETERANS: usize = 12;

/// A campaign save, apart from the mission in play.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Campaign {
    pub rules: u32,
    pub seed: u64,
    pub difficulty: Difficulty,
    /// Index of the next mission; 12 when it is over.
    pub next: usize,
    pub unlocked: Vec<String>,
    /// Ships that have been in a battle and came back, best first.
    pub veterans: Vec<Ship>,
    pub computers: Vec<(String, Vec<Trait>)>,
    pub flags: BTreeMap<String, i32>,
    /// Your designs, as Ember has met them.
    pub seen_by_ember: Vec<Known>,
    pub done: Vec<Done>,
    /// Losses in a row on the mission in hand.
    pub tries: u32,
    pub ending: Option<String>,
}
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Done {
    pub id: String,
    /// Map time.
    pub t: f32,
    pub optional: Vec<String>,
    pub ships_lost: u32,
    pub kills: u32,
}
/// What the report after a mission shows.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Debrief {
    pub mission: String,
    pub won: bool,
    pub why: String,
    pub lines: Vec<LineSpec>,
    pub objectives: Vec<Objective>,
    pub unlocked: Vec<String>,
    /// Plain names of what was unlocked.
    pub unlocked_names: Vec<String>,
    pub veterans: Vec<String>,
    pub tally: Tally,
    pub ending: Option<Ending>,
}
impl Campaign {
    pub fn new(seed: u64, difficulty: Difficulty) -> Self {
        Campaign {
            rules: crate::battle::RULES_VERSION, seed, difficulty, next: 0, unlocked: vec![], veterans: vec![], computers: vec![], flags: BTreeMap::new(), seen_by_ember: vec![], done: vec![],
            tries: 0, ending: None,
        }
    }
    pub fn from_save(json: &str) -> Result<Self, String> {
        let c: Campaign = serde_json::from_str(json).map_err(|_| "This campaign cannot be read.".to_string())?;
        if c.rules != crate::battle::RULES_VERSION {
            return Err("This campaign was made by a version with different rules.".into());
        }
        Ok(c)
    }
    /// The mission in hand, with the briefing cut to what has happened.
    pub fn briefing(&self) -> Option<MapSpec> {
        let mut m = missions().get(self.next)?.clone();
        m.brief = said(&m.brief, &self.flags);
        m.debrief = said(&m.debrief, &self.flags);
        Some(m)
    }
    pub fn start(&self) -> Option<War> {
        let past = Past {
            veterans: self.veterans.clone(), unlocked: self.unlocked.clone(), flags: self.flags.clone(), computers: self.computers.clone(), seen_by_ember: self.seen_by_ember.clone(),
        };
        // A second try is a new day: other dice, same mission.
        let seed = self.seed ^ ((self.next as u64 + 1) << 20) ^ ((self.tries as u64) << 40);
        Some(War::with_past(&self.briefing()?, seed, self.difficulty, past))
    }
    /// Takes over what the mission changed. A lost mission changes nothing but the number of tries.
    pub fn finish(&mut self, w: &War) -> Result<Debrief, String> {
        let m = missions().get(self.next).filter(|m| m.id == w.spec.id).ok_or("That is not the mission in hand.")?;
        let mut out = Debrief {
            mission: m.id.clone(), won: w.status == Status::Won, why: w.why.clone(), lines: vec![], objectives: w.objectives.iter().filter(|o| o.state != GoalState::Hidden).cloned().collect(),
            unlocked: vec![], unlocked_names: vec![], veterans: vec![], tally: w.sides[0].tally.clone(), ending: None,
        };
        match w.status {
            Status::Running => return Err("That mission is not over yet.".into()),
            Status::Lost => {
                let l = &book().losses;
                out.lines = vec![l[self.tries as usize % l.len()].clone()];
                self.tries += 1;
                return Ok(out);
            }
            Status::Won => {}
        }
        self.tries = 0;
        out.unlocked = w.sides[0].unlocked.iter().filter(|k| !self.unlocked.contains(k)).cloned().collect();
        out.unlocked_names = out.unlocked.iter().map(|k| unlock_name(k)).collect();
        self.unlocked = w.sides[0].unlocked.clone();
        self.flags = w.flags.clone();
        self.computers = w.sides[0].computers.clone();
        self.computers.truncate(8);
        self.seen_by_ember = w.sides[1].known.clone();
        // Everyone who fought and came home, and those who sat this one out.
        let mut v: Vec<Ship> = w.squads.iter().filter(|q| q.side == 0 && !q.locked).flat_map(|q| &q.ships).chain(w.bases.iter().filter(|b| b.side == 0).flat_map(|b| &b.berth)).chain(&w.reserve).cloned().collect();
        v.retain(|s| s.battles > 0);
        v.sort_by(|a, b| (b.kills * 2 + b.battles).cmp(&(a.kills * 2 + a.battles)).then(a.id.cmp(&b.id)));
        v.truncate(VETERANS);
        for s in &mut v {
            s.condition = Condition::fresh(&s.design);
            s.cargo = Stock::default();
        }
        out.veterans = v.iter().map(|s| s.name.clone()).collect();
        self.veterans = v;
        self.done.push(Done {
            id: m.id.clone(), t: w.t(), optional: w.objectives.iter().filter(|o| !o.main && o.state == GoalState::Done).map(|o| o.id.clone()).collect(), ships_lost: w.sides[0].tally.ships_lost, kills: w.sides[0].tally.kills,
        });
        out.lines = said(&m.debrief, &self.flags);
        self.next += 1;
        if self.next == missions().len() {
            let id = ending(&self.flags);
            self.ending = Some(id.into());
            out.ending = book().endings.iter().find(|e| e.id == id).cloned().map(|mut e| {
                e.lines = said(&e.lines, &self.flags);
                e
            });
        }
        Ok(out)
    }
}
/// The yard is opened to everyone if the drawings were shared and people were treated decently on the way,
/// or if decency had to make up for having pulled the Foreman's plug.
pub fn ending(flags: &BTreeMap<String, i32>) -> &'static str {
    let f = |k: &str| flags.get(k).copied().unwrap_or(0);
    if f("shared") > 0 && f("conduct") >= 4 || f("conduct") >= 7 { "open_yard" } else { "new_owners" }
}
