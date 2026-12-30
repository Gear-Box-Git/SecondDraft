//! Plays missions by the game's own advice and nothing else: whatever "What to do next" says is done, to the letter.
//! Real battles, no loading by hand, no plan of its own.
use super::*;

/// Somebody who does as told. What the advice leaves open (which drawing to build, which answer to give) is kept simple.
pub(crate) struct Reader {
    /// The answer given when the story asks something.
    pub option: usize,
    /// Lies in wait on arrival.
    ambush: Vec<Id>,
    /// Orders that the rules refused: advice must never give one.
    pub refused: Vec<String>,
    /// What was said, each line once, with the time it was first said.
    pub heard: Vec<(f32, String)>,
}
impl Reader {
    pub fn new(option: usize) -> Reader {
        Reader { option, ambush: vec![], refused: vec![], heard: vec![] }
    }
    fn tell(&mut self, w: &mut War, c: Command) {
        if let Err(e) = w.command(0, c.clone()) {
            let c = format!("{c:?}");
            self.refused.push(format!("{} {}: {e}", clock_text(w.t()), &c[..c.len().min(160)]));
        }
    }
    pub fn act(&mut self, w: &mut War) {
        if let Some(c) = w.choice.clone() {
            self.tell(w, Command::Choose { choice: c.id, option: self.option.min(c.options.len() - 1) });
        }
        for id in std::mem::take(&mut self.ambush) {
            match w.squad(id).map(|q| q.task.clone()) {
                Some(Task::Idle) => self.tell(w, Command::Task { squad: id, task: Task::Ambush }),
                Some(Task::Go { .. }) => self.ambush.push(id),
                _ => {}
            }
        }
        // One line at a time, but the next is read at once.
        for _ in 0..4 {
            let v = w.view(0);
            let Some(s) = advice::next(&v) else { return };
            let said = format!("{}{}", s.text, s.send.as_ref().map_or(String::new(), |x| format!(" [{} -> {} {} {}]", x.name, x.to, x.why, x.pick.clone().unwrap_or_default())));
            if self.heard.last().map(|h| &h.1) != Some(&said) {
                self.heard.push((w.t(), said));
            }
            if s.fix {
                self.feed_guns(w);
            } else if let Some(x) = s.send {
                if v.squads.iter().any(|q| q.id == x.squad && q.task == x.task) {
                    return;
                }
                if x.then_wait {
                    self.ambush.push(x.squad);
                }
                self.tell(w, Command::Task { squad: x.squad, task: x.task });
            } else if let Some(b) = s.base.and_then(|b| v.bases.iter().find(|x| x.id == b)) {
                if !b.berth.is_empty() {
                    if s.build.is_some() || !self.launch(w, b, s.into) {
                        return;
                    }
                } else if let Some(class) = s.build.filter(|_| b.queue.is_empty()) {
                    self.build(w, b, &class);
                    return;
                } else {
                    return;
                }
            } else {
                return;
            }
        }
    }
    fn feed_guns(&mut self, w: &mut War) {
        let v = w.view(0);
        for b in v.bases.iter().filter(|b| b.queue.is_empty()) {
            for s in v.squads.iter().filter(|q| q.docked == Some(b.id)).flat_map(|q| &q.ships) {
                if let Some(design) = v.designs.get(&s.design).and_then(ai::feed_guns) {
                    return self.tell(w, Command::Refit { base: b.id, ship: s.id, design });
                }
            }
        }
    }
    /// The best ready-made ship of that class that this base can pay for.
    fn build(&mut self, w: &mut War, b: &OwnBase, class: &str) {
        let wish: &[&str] = match class {
            "hauler" => &["mule_pack"],
            "corvette" => &["wren_picket"],
            "destroyer" => &["lark_standard"],
            _ => &["lark_standard", "wren_picket"],
        };
        for id in wish {
            let design = draw::stock(id).unwrap();
            if w.quote(0, b.id, &design, None).is_ok_and(|q| q.problem.is_empty()) {
                return self.tell(w, Command::Build { base: b.id, design, name: String::new() });
            }
        }
    }
    fn launch(&mut self, w: &mut War, b: &OwnBase, into: Option<Id>) -> bool {
        let hauler = b.berth[0].class == "hauler";
        let room = SQUAD_SIZE - into.and_then(|q| w.squad(q)).map_or(0, |q| q.ships.len());
        let ships = b.berth.iter().filter(|s| (s.class == "hauler") == hauler).map(|s| s.id).take(room).collect();
        self.tell(w, Command::FormSquad { base: b.id, ships, name: String::new(), into });
        self.refused.is_empty()
    }
}
/// Reads every two seconds until it is over or the time is up.
pub(crate) fn follow(w: &mut War, r: &mut Reader, minutes: f32) {
    w.set_ai(0, None, Difficulty::Journeyman);
    let end = w.t() + minutes * 60.0;
    while w.t() < end && w.status == Status::Running {
        if w.pending.is_some() {
            w.autoplay();
        } else {
            r.act(w);
            w.step(2.0);
        }
    }
}
fn mission(id: &str, flags: &[(&str, i32)], level: Difficulty, seed: u64) -> War {
    let flags: BTreeMap<String, i32> = flags.iter().map(|(k, n)| (k.to_string(), *n)).collect();
    War::with_past(&campaign::mission(id).unwrap().after(&flags), seed, level, Past { flags, ..Default::default() })
}
const LEVELS: [Difficulty; 4] = [Difficulty::Apprentice, Difficulty::Journeyman, Difficulty::Master, Difficulty::Foreman];
/// What was chosen at Timekeeping matters from then on.
fn ways(id: &str) -> Vec<(&'static str, i32)> {
    if matches!(id, "short_commons" | "the_crucible") { WAYS.to_vec() } else { WAYS[..1].to_vec() }
}
const WAYS: [(&str, i32); 2] = [("shared", 1), ("cut", 1)];

/// `BOOK=short_commons SEEDS=5 cargo test --release -p sd_core book_table -- --ignored --nocapture`; `SAY=1` prints what was said.
#[test]
#[ignore = "prints a table"]
fn book_table() {
    let only = std::env::var("BOOK").unwrap_or_default();
    let n: u64 = std::env::var("SEEDS").ok().and_then(|s| s.parse().ok()).unwrap_or(5);
    for m in campaign::missions().iter().filter(|m| only.is_empty() || only == m.id) {
        let few = std::env::var("LEVEL").unwrap_or_default().to_lowercase();
        for level in LEVELS.into_iter().filter(|l| few.is_empty() || format!("{l:?}").to_lowercase() == few) {
            for way in ways(&m.id) {
                let mut line = String::new();
                let mut won = 0;
                for seed in 1..=n {
                    let mut w = mission(&m.id, &[way], level, seed);
                    let mut r = Reader::new((way.0 == "cut") as usize);
                    follow(&mut w, &mut r, 90.0);
                    won += (w.status == Status::Won) as u64;
                    line += &format!(" {}{}", clock_text(w.t()), match w.status { Status::Won => "", Status::Lost => "L", _ => "?" });
                    if std::env::var("SAY").is_ok() {
                        r.heard.iter().for_each(|h| println!("   {} {}", clock_text(h.0), h.1));
                        w.sides[0].notices.iter().for_each(|n| println!("      {} {}", clock_text(n.t), n.text));
                        println!("   {:?} {} {:?}", w.status, w.why, w.objectives.iter().map(|o| (o.id.as_str(), o.state, o.count)).collect::<Vec<_>>());
                    }
                    if !r.refused.is_empty() {
                        println!("   refused {} e.g. {:?}", r.refused.len(), &r.refused[..r.refused.len().min(2)]);
                    }
                }
                println!("{:<16} {level:?} {}: won {won} of {n} {line}", m.id, way.0);
            }
        }
    }
}
