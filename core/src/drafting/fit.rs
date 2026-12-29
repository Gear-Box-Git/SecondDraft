//! Puts parts into a hull. Works only by adding, so whatever was there before stays exactly where it was.
use super::plan::{Plan, Role};
use crate::catalog::*;
use crate::design::*;
use crate::math::v3;
use crate::rng::Rng;

const MAX_X: usize = 20;
const MAX_Z: usize = 16;
#[derive(Clone, Copy, PartialEq)]
enum Sq {
    Outside,
    Lift,
    Free,
    Room(InsideKind),
}
/// One deck, with a border of `Outside` squares.
type Grid = [[Sq; MAX_Z]; MAX_X];

pub(super) struct Fitter {
    pub d: Design,
    pub hull: &'static Hull,
    unlocked: Vec<String>,
    rng: Rng,
    /// No dice in the placing: auto-fill should look deliberate.
    pub calm: bool,
    /// Refuse places where a computer and something explosive would share a wall or a floor.
    strict: bool,
}

fn explosive(k: InsideKind) -> bool {
    matches!(k, InsideKind::Ammo | InsideKind::Fuel | InsideKind::BombBay)
}
fn vital(k: InsideKind) -> bool {
    matches!(k, InsideKind::Computer | InsideKind::Generator | InsideKind::ShieldCore)
}

/// How badly two rooms want to be apart, per square they share a wall along.
fn risk(a: InsideKind, b: InsideKind) -> f32 {
    use InsideKind::*;
    match (a, b) {
        (Ammo, Fuel) | (Fuel, Ammo) => 1.5,
        _ if (explosive(a) && vital(b)) || (explosive(b) && vital(a)) => {
            if a == Computer || b == Computer { 4.0 } else { 1.0 }
        }
        _ => 0.0,
    }
}

impl Fitter {
    pub fn new(d: Design, hull: &'static Hull, unlocked: &[String], rng: Rng) -> Self {
        Fitter { d, hull, unlocked: unlocked.to_vec(), rng, calm: false, strict: false }
    }
    fn open(&self, unlock: &Option<String>) -> bool {
        unlock.as_ref().map_or(true, |u| self.unlocked.contains(u))
    }
    pub fn stats(&self) -> Stats {
        self.d.check().stats
    }
    pub fn free_squares(&self) -> i32 {
        let s = self.stats();
        s.squares_total - s.squares_used
    }

    // ---- outside ----

    /// The best part for a job on this mount.
    pub fn part_for(&mut self, role: Role, m: &Mount, plan: Option<&Plan>) -> Option<&'static OutsidePart> {
        let mut best: Option<&'static OutsidePart> = None;
        for p in &catalog().outside {
            if p.kind != role || p.size > m.size || !p.faces.contains(&m.face) || !self.open(&p.unlock) {
                continue;
            }
            let special = p.unlock.is_some();
            let want_special = plan.is_some_and(|pl| if role == Role::Missile { pl.torpedoes } else { pl.rails });
            if special && !want_special {
                continue;
            }
            if best.map_or(true, |b| p.size > b.size || (p.size == b.size && special)) {
                best = Some(p);
            }
        }
        best
    }
    fn at(&self, mount: &str) -> Option<&'static OutsidePart> {
        self.d.outside.iter().find(|o| o.mount == mount).and_then(|o| catalog().outside(&o.part))
    }
    pub fn free_mounts(&self, side: bool) -> Vec<&'static Mount> {
        self.hull.mounts.iter().filter(|m| matches!(m.face, Face::Port | Face::Starboard) == side && !self.d.outside.iter().any(|o| o.mount == m.id)).collect()
    }
    /// The mount across the keel.
    pub fn mate(&self, m: &Mount) -> Option<&'static Mount> {
        let (from, to) = match m.face {
            Face::Port => ("port", "starboard"),
            Face::Starboard => ("starboard", "port"),
            _ => return None,
        };
        self.hull.mount(&m.id.replacen(from, to, 1))
    }
    pub fn mount(&mut self, m: &Mount, part: &OutsidePart) -> bool {
        if self.d.outside.iter().any(|o| o.mount == m.id) || self.d.cannot_mount(&m.id, &part.id).is_some() {
            return false;
        }
        self.d.outside.push(Mounted { mount: m.id.clone(), part: part.id.clone() });
        true
    }
    fn count_inside(&self, k: InsideKind) -> usize {
        self.d.inside.iter().filter(|p| catalog().inside(&p.part).is_some_and(|q| q.kind == k)).count()
    }
    fn has_outside(&self, k: OutsideKind) -> bool {
        self.d.outside.iter().any(|o| catalog().outside(&o.part).is_some_and(|p| p.kind == k))
    }
    fn fit_outside(&mut self, plan: &Plan) {
        // Finish pairs first: a lone emitter or booster wants its twin.
        for m in self.free_mounts(true) {
            if let Some(p) = self.mate(m).and_then(|o| self.at(&o.id)) {
                self.mount(m, p);
            }
        }
        for side in [false, true] {
            let mut jobs = if side { plan.side.clone() } else { plan.top.clone() };
            for o in &self.d.outside {
                let here = self.hull.mount(&o.mount).filter(|m| matches!(m.face, Face::Port | Face::Starboard) == side && m.face != Face::Starboard);
                if let (Some(_), Some(p)) = (here, catalog().outside(&o.part)) {
                    if let Some(i) = jobs.iter().position(|j| *j == p.kind) {
                        jobs.remove(i);
                    }
                }
            }
            if jobs.is_empty() {
                jobs = if side { plan.side.clone() } else { plan.top.clone() };
            }
            // A core already inside is no use without an emitter.
            if side && self.count_inside(InsideKind::ShieldCore) > 0 && !self.has_outside(Role::Emitter) {
                jobs.retain(|j| *j != Role::Emitter);
                jobs.insert(0, Role::Emitter);
            }
            let mut free: Vec<&Mount> = self.free_mounts(side).into_iter().filter(|m| m.face != Face::Starboard).collect();
            if side {
                // A starboard mount whose port twin was refused a part still needs one.
                free.extend(self.free_mounts(true).into_iter().filter(|m| m.face == Face::Starboard && self.mate(m).map_or(true, |o| self.at(&o.id).is_some())));
            }
            let mut mine: Vec<Role> = (0..free.len()).map(|i| jobs[i % jobs.len()]).collect();
            // Jobs that make most of a big mount choose first.
            let hunger = |r: &Role| match r {
                Role::Gun | Role::Beam | Role::Missile => 0,
                Role::Booster => 1,
                Role::Emitter | Role::Pd => 2,
                Role::Armour | Role::Sensor => 3,
            };
            mine.sort_by_key(hunger);
            for role in mine {
                let Some(top) = free.iter().map(|m| m.size).max() else { break };
                // Boosters push from the stern; plate guards the bow end.
                let aft = role == Role::Booster;
                let mut pick = 0;
                for (i, m) in free.iter().enumerate() {
                    let (a, b) = (m.pos.0, free[pick].pos.0);
                    if free[pick].size != top || (m.size == top && if aft { a < b } else { a > b }) {
                        pick = i;
                    }
                }
                let m = free.remove(pick);
                // A light gun is little help to a big ship. Eyes are.
                let eyes = plan.mast && !side && m.size == Size::S && self.hull.squares >= 160 && !self.has_outside(Role::Sensor);
                let role = if eyes { Role::Sensor } else { role };
                let Some(p) = self.part_for(role, m, Some(plan)) else { continue };
                self.mount(m, p);
                if let Some(o) = self.mate(m) {
                    self.mount(o, p);
                }
            }
        }
    }

    // ---- inside ----

    fn grid(&self, deck: usize) -> Grid {
        let mut g = [[Sq::Outside; MAX_Z]; MAX_X];
        for x in 0..self.hull.length {
            for z in 0..self.hull.width {
                if self.hull.has(deck, x, z) {
                    g[x as usize + 1][z as usize + 1] = if self.hull.is_lift(x, z) { Sq::Lift } else { Sq::Free };
                }
            }
        }
        for p in self.d.inside.iter().filter(|p| p.deck == deck) {
            if let Some(q) = catalog().inside(&p.part) {
                for (x, z) in p.cells(q) {
                    if (0..self.hull.length).contains(&x) && (0..self.hull.width).contains(&z) {
                        g[x as usize + 1][z as usize + 1] = Sq::Room(q.kind);
                    }
                }
            }
        }
        g
    }
    /// The best place for a part, or `None` if it does not fit anywhere useful.
    pub fn find(&mut self, part: &InsidePart) -> Option<Placed> {
        if !part.only.is_empty() && !part.only.contains(&self.hull.class) {
            return None;
        }
        let c = catalog();
        let (len, wid) = (self.hull.length, self.hull.width);
        let fed = if part.kind == InsideKind::Ammo { self.d.fed_ammo(|_| true) } else { vec![] };
        // Where things sit that this part should keep clear of: other computers, and anything that explodes.
        let computers: Vec<(f32, f32, f32)> = if part.kind == InsideKind::Computer {
            self.d.inside.iter().filter_map(|p| c.inside(&p.part).filter(|q| q.kind == InsideKind::Computer).map(|q| centre(p, q))).collect()
        } else {
            vec![]
        };
        let mut best: Option<(f32, Placed)> = None;
        let grids: Vec<Grid> = (0..self.hull.decks.len()).map(|k| self.grid(k)).collect();
        for deck in 0..self.hull.decks.len() {
            let g = &grids[deck];
            let mut near_fed = [[false; MAX_Z]; MAX_X];
            if part.kind == InsideKind::Ammo {
                let mut mark = |x: i32, z: i32| {
                    for (dx, dz) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
                        near_fed[(x + 1 + dx) as usize][(z + 1 + dz) as usize] = true;
                    }
                };
                mark(self.hull.lift.x, self.hull.lift.z);
                for i in &fed {
                    let p = &self.d.inside[*i];
                    if p.deck == deck {
                        for (x, z) in c.inside(&p.part).map(|q| p.cells(q)).unwrap_or_default() {
                            mark(x, z);
                        }
                    }
                }
            }
            for rot in [false, true] {
                if rot && part.w == part.d {
                    continue;
                }
                let (w, d) = if rot { (part.d, part.w) } else { (part.w, part.d) };
                for x in 0..=len - w {
                    for z in 0..=wid - d {
                        let cells = || (x..x + w).flat_map(move |a| (z..z + d).map(move |b| (a as usize + 1, b as usize + 1)));
                        if cells().any(|(a, b)| g[a][b] != Sq::Free) {
                            continue;
                        }
                        if part.kind == InsideKind::Ammo && !cells().any(|(a, b)| near_fed[a][b]) {
                            continue;
                        }
                        let p = Placed { part: part.id.clone(), deck, x, z, rot };
                        let s = self.score(part, &p, &grids, &computers);
                        if best.as_ref().map_or(true, |b| s > b.0) {
                            best = Some((s, p));
                        }
                    }
                }
            }
        }
        best.filter(|b| b.0 > -1e5).map(|b| b.1)
    }
    fn score(&mut self, part: &InsidePart, p: &Placed, grids: &[Grid], computers: &[(f32, f32, f32)]) -> f32 {
        use InsideKind::*;
        let g = &grids[p.deck];
        let (w, d) = p.extent(part);
        let (x0, z0) = (p.x as usize + 1, p.z as usize + 1);
        let (x1, z1) = (x0 + w as usize, z0 + d as usize);
        let inside = |a: usize, b: usize| (x0..x1).contains(&a) && (z0..z1).contains(&b);
        let ring = (x0..x1).flat_map(|a| [(a, z0 - 1), (a, z1)]).chain((z0..z1).flat_map(|b| [(x0 - 1, b), (x1, b)]));
        let (mut touch, mut behind) = (false, false);
        let (mut snug, mut danger, mut n, mut outer, mut holes, mut by_lift) = (0.0, 0.0, 0.0, 0.0, 0.0, 0.0);
        for (a, b) in ring {
            n += 1.0;
            match g[a][b] {
                Sq::Free => {
                    let open = [(a + 1, b), (a.wrapping_sub(1), b), (a, b + 1), (a, b.wrapping_sub(1))];
                    if !open.iter().any(|(u, v)| *u < MAX_X && *v < MAX_Z && !inside(*u, *v) && g[*u][*v] == Sq::Free) {
                        holes += 1.0;
                    }
                }
                Sq::Room(k) => {
                    behind |= part.kind == Ammo && k == Ammo;
                    snug += 1.0;
                    danger += risk(k, part.kind);
                    touch |= risk(k, part.kind) >= 4.0;
                }
                Sq::Outside => {
                    snug += 1.0;
                    outer += 1.0;
                }
                Sq::Lift => {
                    snug += 0.5;
                    by_lift += 1.0;
                }
            }
        }
        behind &= by_lift <= 0.0;
        // Blasts and fires also go through the floor and the ceiling.
        for near in [p.deck.wrapping_sub(1), p.deck + 1] {
            if let Some(o) = grids.get(near) {
                for a in x0..x1 {
                    for b in z0..z1 {
                        if let Sq::Room(k) = o[a][b] {
                            danger += 0.7 * risk(k, part.kind);
                            touch |= risk(k, part.kind) >= 4.0;
                        }
                    }
                }
            }
        }
        // Squares between this part and the nearest side of the ship: that is what a shot has to get through.
        let mid = x0 + (x1 - x0) / 2;
        let port = (1..z0).filter(|b| g[mid][*b] != Sq::Outside).count();
        let star = (z1..MAX_Z).filter(|b| g[mid][*b] != Sq::Outside).count();
        let depth = port.min(star) as f32;
        let row = z0 + (z1 - z0) / 2;
        let aft = (1..x0).filter(|a| g[*a][row] != Sq::Outside).count();
        let fore = (x1..MAX_X).filter(|a| g[*a][row] != Sq::Outside).count();
        let ends = aft.min(fore).min(3) as f32;
        let decks = self.hull.decks.len() as f32;
        // Decks with another deck above and below.
        let between = if p.deck > 0 && p.deck + 1 < self.hull.decks.len() { 1.0 } else { 0.0 };
        let stern = 1.0 - (p.x as f32 + w as f32 / 2.0) / self.hull.length as f32;
        let low = 1.0 - p.deck as f32 / (decks - 1.0).max(1.0);
        let area = (w * d) as f32;
        let mut s = 1.6 * snug / n - 0.5 * holes / area.max(2.0) - 0.7 * danger / area.sqrt() - if !touch { 0.0 } else if self.strict { 1e6 } else { 1.6 };
        s += match part.kind {
            Computer => {
                let me = centre(p, part);
                let far = computers.iter().map(|o| v3(me.0 - o.0, me.1 - o.1, me.2 - o.2).len()).fold(f32::MAX, f32::min);
                // Far enough that one hit cannot take both, but not out in the bow, where it would be the first thing to go.
                let apart = if computers.is_empty() { 0.0 } else { 0.5 * far.min(6.0) - 2.0 * (5.5 - far).max(0.0) };
                let deep = if computers.is_empty() { 0.55 * depth + 0.25 * ends + 0.5 * between } else { 0.45 * depth + 0.45 * ends + 0.4 * between };
                // Ammo gathers round the lift on every deck, so leave it room.
                let (lx, lz) = (self.hull.lift.x as f32 + 0.5 - me.0, self.hull.lift.z as f32 + 0.5 - me.2);
                let crowd = (w as f32 / 2.0 + 2.6 - lx.abs().max(lz.abs())).max(0.0);
                deep - 0.5 * crowd - 0.8 * outer / n - 0.3 * by_lift + apart
            }
            // One store by the lift feeds the ones behind it. That leaves the lift clear, and a link that can be shot out.
            Ammo => 0.45 * depth + 0.3 * between - 0.5 * outer / n + if behind { 0.35 } else { 0.2 * by_lift.min(1.0) },
            Generator => 0.3 * depth - 0.3 * outer / n - 0.5 * by_lift,
            ShieldCore => 0.2 * depth - 0.5 * by_lift,
            Engine => 1.8 * stern - 0.5 * by_lift,
            Fuel => 0.7 * stern + 0.3 * low - 0.5 * by_lift,
            BombBay => 0.8 * low - 0.8 * by_lift,
            Hangar => 0.5 * outer / n + 0.3 * low - 0.5 * by_lift,
            Cargo => 0.3 * low - 0.2 * by_lift,
            Battery | Repair => -0.3 * by_lift,
        };
        if self.calm {
            s
        } else {
            s + self.rng.range(0.0, 0.45)
        }
    }
    pub fn place(&mut self, p: Placed) -> bool {
        if self.d.cannot_place(&p, None).is_some() {
            return false;
        }
        self.d.inside.push(p);
        true
    }
    /// Parts of a kind, largest first. Special versions come first when unlocked and picked by the dice.
    pub fn choices(&mut self, kind: InsideKind) -> Vec<&'static InsidePart> {
        let special = self.rng.chance(0.6);
        let mut v: Vec<&'static InsidePart> =
            catalog().inside.iter().filter(|p| p.kind == kind && self.open(&p.unlock) && (p.unlock.is_none() || special) && (p.only.is_empty() || p.only.contains(&self.hull.class))).collect();
        v.sort_by_key(|p| (-(p.w * p.d), p.unlock.is_none()));
        v
    }
    fn short_of_power(&self) -> f32 {
        let s = self.stats();
        s.power_used - s.power_made
    }
    /// Adds generators until nothing runs short. Leaves the design alone and says no if it cannot.
    pub fn balance_power(&mut self) -> bool {
        let keep = self.d.inside.len();
        loop {
            let short = self.short_of_power();
            if short <= 0.0 {
                return true;
            }
            if !self.add_plain(InsideKind::Generator, short) {
                self.d.inside.truncate(keep);
                return false;
            }
        }
    }
    /// Adds one part of about the size wanted, without looking at power.
    pub fn add_plain(&mut self, kind: InsideKind, want: f32) -> bool {
        // A smaller store out of the way beats a large one against the computer.
        if explosive(kind) && !self.strict {
            self.strict = true;
            let done = self.add_plain(kind, want);
            self.strict = false;
            if done {
                return true;
            }
        }
        // No more fighters than the deck crews can fly.
        let berths = if kind == InsideKind::Hangar {
            let have: f32 = self.d.inside.iter().filter_map(|p| catalog().inside(&p.part)).filter(|p| p.kind == kind).map(|p| p.output).sum();
            self.hull.wing as f32 - have
        } else {
            f32::MAX
        };
        // Big hulls are better off with fewer, larger rooms than with crumbs.
        let slack = if self.hull.squares >= 150 { 2.6 } else { 1.4 };
        for p in self.choices(kind) {
            let over = if p.w * p.d <= 4 { slack } else { 1.4 };
            if p.output > want * over && p.w * p.d > 1 || p.output > berths {
                continue;
            }
            if let Some(at) = self.find(p) {
                return self.place(at);
            }
        }
        // Nothing small enough fits: take the smallest that does.
        for p in self.choices(kind).into_iter().rev().filter(|p| p.output <= berths) {
            if let Some(at) = self.find(p) {
                return self.place(at);
            }
        }
        false
    }
    /// Adds one part and whatever power it needs, or nothing.
    pub fn add(&mut self, kind: InsideKind, want: f32) -> bool {
        let keep = self.d.inside.len();
        let mut limit = want;
        for _ in 0..3 {
            if !self.add_plain(kind, limit) {
                return false;
            }
            let part = catalog().inside(&self.d.inside[keep].part);
            if part.is_some_and(|p| p.draw <= 0.0) || self.balance_power() {
                return true;
            }
            self.d.inside.truncate(keep);
            limit = part.map_or(0.0, |p| p.output * 0.5);
        }
        false
    }
    fn add_computer(&mut self, sizes: &[Size]) -> bool {
        for size in sizes {
            let c = catalog();
            let mut opts: Vec<&InsidePart> = c.inside.iter().filter(|p| p.kind == InsideKind::Computer && p.size == *size && self.open(&p.unlock)).collect();
            if opts.len() > 1 {
                let i = self.rng.below(opts.len());
                opts.swap(0, i);
            }
            for p in opts {
                let keep = self.d.inside.len();
                if let Some(at) = self.find(p) {
                    self.place(at);
                    if self.balance_power() {
                        return true;
                    }
                    self.d.inside.truncate(keep);
                }
            }
        }
        false
    }
    /// The next small store that would help an unfed one reach the lift.
    pub fn link(&self) -> Option<Placed> {
        let c = catalog();
        let fed = self.d.fed_ammo(|_| true);
        let mut best: Option<(usize, Placed)> = None;
        for (i, p) in self.d.inside.iter().enumerate() {
            let Some(q) = c.inside(&p.part).filter(|q| q.kind == InsideKind::Ammo && !fed.contains(&i)) else { continue };
            let g = self.grid(p.deck);
            // Walk outwards from the store through free squares until one touches something fed.
            let mut goal = [[false; MAX_Z]; MAX_X];
            let mut sources = vec![(self.hull.lift.x, self.hull.lift.z)];
            for f in &fed {
                let s = &self.d.inside[*f];
                if s.deck == p.deck {
                    sources.extend(c.inside(&s.part).map(|q| s.cells(q)).unwrap_or_default());
                }
            }
            let around = |x: i32, z: i32| [(x + 1, z), (x - 1, z), (x, z + 1), (x, z - 1)];
            for (x, z) in sources {
                for (a, b) in around(x, z) {
                    goal[(a + 1) as usize][(b + 1) as usize] = true;
                }
            }
            let mut seen = [[false; MAX_Z]; MAX_X];
            let mut queue: Vec<((i32, i32), usize)> = p.cells(q).into_iter().map(|c| (c, 0)).collect();
            let mut at = 0;
            while at < queue.len() {
                let ((x, z), n) = queue[at];
                at += 1;
                if n > 0 && goal[(x + 1) as usize][(z + 1) as usize] {
                    if best.as_ref().map_or(true, |b| n < b.0) {
                        best = Some((n, Placed { part: "ammo_s".into(), deck: p.deck, x, z, rot: false }));
                    }
                    break;
                }
                for (a, b) in around(x, z) {
                    if a < 0 || b < 0 || a >= self.hull.length || b >= self.hull.width {
                        continue;
                    }
                    let (u, v) = ((a + 1) as usize, (b + 1) as usize);
                    if !seen[u][v] && g[u][v] == Sq::Free {
                        seen[u][v] = true;
                        queue.push(((a, b), n + 1));
                    }
                }
            }
        }
        best.map(|b| b.1)
    }

    /// Everything, in order of how badly the ship needs it.
    pub fn fill(&mut self, plan: &Plan) {
        while let Some(p) = self.link() {
            if !self.place(p) {
                break;
            }
        }
        self.fit_outside(plan);
        self.essentials();
        // Main computer, then the spare as far from it as the hull allows.
        let s = self.stats();
        let have = self.d.best_computer(|_| true);
        let size = have.and_then(|m| catalog().inside(&self.d.inside[m].part)).map(|p| p.size);
        let better: Vec<Size> = plan.computer.iter().copied().filter(|w| size.map_or(true, |h| *w > h)).collect();
        if s.computers == 0 || (s.computers == 1 && self.d.main.is_none() && !better.is_empty()) {
            self.add_computer(&better);
        }
        if self.stats().computers < 2 {
            self.add_computer(&[Size::S]);
        }
        self.balance_power();
        self.rooms(plan);
        self.last_resort();
    }
    /// Without these it is not a ship. Small parts first go in only if larger ones will not fit later.
    fn essentials(&mut self) {
        let s = self.stats();
        // Very full drawings: grab single squares for the musts before anything else can take them.
        if s.squares_total - s.squares_used <= 12 {
            if s.computers == 0 {
                self.add_plain(InsideKind::Computer, 0.0);
            }
            if s.power_made <= 0.0 && s.battery <= 0.0 {
                self.add_plain(InsideKind::Generator, 0.0);
            }
            if s.thrust <= 0.0 {
                self.add_plain(InsideKind::Engine, 0.0);
            }
            if s.fuel <= 0.0 {
                self.add_plain(InsideKind::Fuel, 0.0);
            }
        }
    }
    fn rooms(&mut self, plan: &Plan) {
        use InsideKind::*;
        let s0 = self.stats();
        let squares = self.hull.squares as f32;
        let room = plan.fill * s0.squares_total as f32 - s0.squares_used as f32;
        let bay = match self.hull.class {
            HullClass::Carrier => Some((Hangar, 0.87)),
            HullClass::Bomber => Some((BombBay, 0.8)),
            HullClass::Hauler => Some((Cargo, 10.7)),
            _ => None,
        };
        // Shots per second with everything firing.
        let rate: f32 = self.d.outside.iter().filter_map(|o| catalog().outside(&o.part)).filter(|p| p.kind.is_weapon()).map(|p| p.ammo * p.tubes.max(1) as f32 / p.reload).sum();
        let cover = s0.shield_cover.iter().any(|c| *c > 0.0);
        let mass = self.hull.mass + 2.4 * squares + self.d.outside.iter().filter_map(|o| catalog().outside(&o.part)).map(|p| p.mass).sum::<f32>();
        let bolted: f32 = self.d.outside.iter().filter_map(|o| catalog().outside(&o.part)).map(|p| p.thrust).sum();
        // (kind, target amount, amount per square, least and most the mix may be scaled)
        let mut needs: Vec<(InsideKind, f32, f32, f32, f32)> = vec![
            (Ammo, rate * plan.ammo, 43.0, 0.85, 1.4),
            (Engine, (plan.speed * mass / SPEED_K - bolted).max(0.12 * plan.speed * mass / SPEED_K), 7.2, 0.5, 1.9),
            (ShieldCore, if cover { plan.shield * squares } else { 0.0 }, 10.5, 0.2, 2.0),
            (Fuel, plan.fuel * mass / 100.0, 12.5, 0.4, 2.2),
            (Repair, plan.repair * squares / 100.0, 1.1, 0.2, 2.6),
            (Battery, plan.battery * squares, 11.0, 0.0, 4.0),
        ];
        if let Some((k, per)) = bay {
            needs.insert(1, (k, plan.bay * squares * per, per, 0.8, 1.2));
        }
        needs.retain(|n| n.1 > 0.0);
        // Scale the mix until the squares it takes, generators included, match the room there is.
        let have = |s: &Stats, k: InsideKind| match k {
            Ammo => s.ammo_fed,
            Engine => s.thrust - bolted,
            ShieldCore => s.shield,
            Fuel => s.fuel,
            Repair => s.repair,
            Battery => s.battery,
            Hangar => s.fighters as f32,
            BombBay => s.bombs as f32,
            Cargo => s.cargo,
            _ => 0.0,
        };
        let draw = |k: InsideKind| match k {
            Engine => 0.105,
            ShieldCore => 0.21,
            Repair => 1.35,
            Hangar => 0.8,
            _ => 0.0,
        };
        let cost = |scale: f32| -> f32 {
            let mut power = s0.power_used - s0.power_made;
            let mut sq = 0.0;
            for (k, want, per, lo, hi) in &needs {
                let more = (want * scale.clamp(*lo, *hi) - have(&s0, *k)).max(0.0);
                sq += more / per;
                power += more * draw(*k);
            }
            sq + power.max(0.0) / 9.8
        };
        let mut scale = 0.2;
        while scale < 4.0 && cost(scale) < room {
            scale += 0.02;
        }
        for n in &mut needs {
            n.1 *= scale.clamp(n.3, n.4);
        }
        // Most of the power up front, while there is still room for big generators.
        let more: f32 = needs.iter().map(|n| (n.1 - have(&s0, n.0)).max(0.0) * draw(n.0)).sum();
        let mut short = s0.power_used + more - s0.power_made;
        while short > 24.0 && self.add_plain(Generator, short) {
            let s = self.stats();
            short = s0.power_used + more - s.power_made;
        }
        for round in 0..16 {
            let mut open = vec![true; needs.len()];
            loop {
                let s = self.stats();
                if s.squares_used as f32 >= plan.fill * s.squares_total as f32 {
                    return;
                }
                let next = (0..needs.len()).filter(|i| open[*i]).map(|i| (have(&s, needs[i].0) / needs[i].1, i)).filter(|r| r.0 < 0.97).fold(None, |b: Option<(f32, usize)>, r| if b.map_or(true, |b| r.0 < b.0) { Some(r) } else { b });
                let Some((_, i)) = next else { break };
                let want = needs[i].1 - have(&s, needs[i].0);
                if !self.add(needs[i].0, want) {
                    open[i] = false;
                }
            }
            // Still space: more of what matters, not a pile of leftovers.
            for n in &mut needs {
                n.1 *= match n.0 {
                    ShieldCore => 1.09,
                    Engine => 1.12,
                    Hangar | BombBay => 1.0,
                    Cargo => 1.12,
                    Repair if round == 0 => 1.2,
                    Ammo => 1.0,
                    _ => 1.06,
                };
            }
        }
    }
    /// When squares ran out, get what must be there from somewhere else.
    fn last_resort(&mut self) {
        let s = self.stats();
        if s.computers == 0 {
            self.add_plain(InsideKind::Computer, 0.0);
        }
        if s.fuel <= 0.0 {
            self.add_plain(InsideKind::Fuel, 0.0);
        }
        if s.power_made <= 0.0 && s.battery <= 0.0 && !self.add_plain(InsideKind::Generator, 0.0) {
            self.add_plain(InsideKind::Battery, 0.0);
        }
        if s.thrust <= 0.0 && !self.add_plain(InsideKind::Engine, 0.0) {
            for m in self.free_mounts(true) {
                if let Some(p) = self.part_for(Role::Booster, m, None) {
                    self.mount(m, p);
                }
            }
        }
        while self.stats().power_lasts < 120.0 && self.add_plain(InsideKind::Generator, self.short_of_power()) {}
        // Batteries can carry a small shortage through a whole battle.
        while self.stats().power_lasts < 120.0 {
            if !self.add_plain(InsideKind::Battery, self.short_of_power() * 120.0 - self.stats().battery) {
                break;
            }
        }
    }
}

fn centre(p: &Placed, part: &InsidePart) -> (f32, f32, f32) {
    let (w, d) = p.extent(part);
    (p.x as f32 + w as f32 / 2.0, p.deck as f32 * catalog().deck_height, p.z as f32 + d as f32 / 2.0)
}
