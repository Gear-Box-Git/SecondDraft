//! Share codes and files for designs, fleets and replays. Imports are never trusted: size limits, then checks.
//!
//! A code is `SD1-` + kind letter + base64url(deflate(json)) + 5 letters of checksum. A shared file holds the same text.
//! Reading a code never panics: every failure is a plain sentence for the player.
use crate::battle::{Condition, Setup, RULES_VERSION};
use crate::catalog::{catalog, InsideKind};
use crate::design::{Design, Severity};
use crate::war::SQUAD_SIZE;
use serde::{de::DeserializeOwned, Deserialize, Serialize};

pub const PREFIX: &str = "SD1-";
/// Longest text that will be looked at.
pub const MAX_TEXT: usize = 120_000;
/// Longest JSON a code may unpack to.
pub const MAX_JSON: usize = 1_000_000;
pub const MAX_NAME: usize = 40;
/// A fleet is at most five squads of six.
pub const MAX_FLEET: usize = 30;
pub const MAX_WITHDRAW: usize = 8;
pub const MAX_BASE_GUNS: usize = 24;
const CHECK_LEN: usize = 5;
const LETTERS: &[u8; 64] = b"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_";

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct FleetShip {
    pub name: String,
    pub design: Design,
}
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Fleet {
    pub name: String,
    pub ships: Vec<FleetShip>,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Kind {
    Design,
    Fleet,
    /// A battle set-up: everything needed to play a battle again.
    Replay,
}
impl Kind {
    fn letter(self) -> char {
        match self {
            Kind::Design => 'D',
            Kind::Fleet => 'F',
            Kind::Replay => 'R',
        }
    }
    fn a(self) -> &'static str {
        match self {
            Kind::Design => "a single design",
            Kind::Fleet => "a whole fleet",
            Kind::Replay => "a battle replay",
        }
    }
    /// `design`, `fleet`, or `setup` / `replay`.
    pub fn from_word(w: &str) -> Option<Kind> {
        match w {
            "design" => Some(Kind::Design),
            "fleet" => Some(Kind::Fleet),
            "setup" | "replay" => Some(Kind::Replay),
            _ => None,
        }
    }
}

#[derive(Serialize)]
struct Out<'a, T> {
    rules: u32,
    catalog: u32,
    data: &'a T,
}
#[derive(Deserialize)]
struct In<T> {
    rules: u32,
    catalog: u32,
    data: T,
}

fn crc32(bytes: &[u8]) -> u32 {
    let mut c = !0u32;
    for b in bytes {
        c ^= *b as u32;
        for _ in 0..8 {
            c = if c & 1 == 1 { (c >> 1) ^ 0xEDB8_8320 } else { c >> 1 };
        }
    }
    !c
}
fn checksum(body: &str) -> String {
    let c = crc32(body.as_bytes());
    (0..CHECK_LEN).map(|i| LETTERS[(c >> (i * 6)) as usize & 63] as char).collect()
}
fn to_text(bytes: &[u8]) -> String {
    let mut out = String::with_capacity(bytes.len() * 4 / 3 + 3);
    for ch in bytes.chunks(3) {
        let n = (ch[0] as u32) << 16 | (*ch.get(1).unwrap_or(&0) as u32) << 8 | *ch.get(2).unwrap_or(&0) as u32;
        for i in 0..=ch.len() {
            out.push(LETTERS[(n >> (18 - 6 * i)) as usize & 63] as char);
        }
    }
    out
}
fn to_bytes(text: &str) -> Option<Vec<u8>> {
    let (mut out, mut acc, mut bits) = (Vec::with_capacity(text.len() * 3 / 4), 0u32, 0);
    if text.len() % 4 == 1 {
        return None;
    }
    for b in text.bytes() {
        let v = match b {
            b'A'..=b'Z' => b - b'A',
            b'a'..=b'z' => b - b'a' + 26,
            b'0'..=b'9' => b - b'0' + 52,
            b'-' => 62,
            b'_' => 63,
            _ => return None,
        };
        acc = (acc << 6 | v as u32) & 0xFF_FFFF;
        bits += 6;
        if bits >= 8 {
            bits -= 8;
            out.push((acc >> bits) as u8);
        }
    }
    Some(out)
}

fn pack<T: Serialize>(kind: Kind, data: &T) -> Result<String, String> {
    let json = serde_json::to_vec(&Out { rules: RULES_VERSION, catalog: catalog().version, data }).map_err(|_| "This could not be turned into a code.".to_string())?;
    if json.len() > MAX_JSON {
        return Err("This is too big to share.".into());
    }
    let body = format!("{}{}", kind.letter(), to_text(&miniz_oxide::deflate::compress_to_vec(&json, 9)));
    let text = format!("{PREFIX}{body}{}", checksum(&body));
    if text.len() > MAX_TEXT {
        return Err("This is too big to share.".into());
    }
    Ok(text)
}
/// Which kind of code this looks like, without unpacking it.
pub fn kind_of(text: &str) -> Result<Kind, String> {
    clean(text).map(|c| c.0)
}
/// Removes the white space that chat programs add, checks the frame, and returns the packed middle.
fn clean(text: &str) -> Result<(Kind, String), String> {
    if text.len() > MAX_TEXT + MAX_TEXT / 8 {
        return Err("This code is far too long to be real.".into());
    }
    let t: String = text.chars().filter(|c| !c.is_whitespace() && *c != '\u{feff}').collect();
    if t.is_empty() {
        return Err("There is no code here. Copy the whole code and paste it again.".into());
    }
    let Some(body) = t.strip_prefix(PREFIX) else {
        let newer = t.strip_prefix("SD").and_then(|r| r.split_once('-')).is_some_and(|(n, _)| !n.is_empty() && n.len() < 5 && n.bytes().all(|b| b.is_ascii_digit()));
        return Err(if newer { "This code was made by a different version of the game.".into() } else { "This is not a Second Draft code. They start with SD1-.".into() });
    };
    if !body.is_ascii() || body.len() < 1 + CHECK_LEN + 2 {
        return Err("Part of this code is missing or changed. Copy the whole code and try again.".into());
    }
    let (body, sum) = body.split_at(body.len() - CHECK_LEN);
    if checksum(body) != sum {
        return Err("Part of this code is missing or changed. Copy the whole code and try again.".into());
    }
    let kind = match body.as_bytes()[0] {
        b'D' => Kind::Design,
        b'F' => Kind::Fleet,
        b'R' => Kind::Replay,
        _ => return Err("This code holds something this version does not know.".into()),
    };
    Ok((kind, body[1..].to_string()))
}
fn unpack<T: DeserializeOwned>(want: Kind, text: &str) -> Result<T, String> {
    let damaged = || "This code is damaged and cannot be read.".to_string();
    let (kind, body) = clean(text)?;
    if kind != want {
        return Err(format!("This code holds {}, not {}.", kind.a(), want.a()));
    }
    let bytes = to_bytes(&body).ok_or_else(damaged)?;
    let json = miniz_oxide::inflate::decompress_to_vec_with_limit(&bytes, MAX_JSON).map_err(|e| {
        if e.status == miniz_oxide::inflate::TINFLStatus::HasMoreOutput {
            "This code unpacks to far more than it should. It was not opened.".to_string()
        } else {
            damaged()
        }
    })?;
    // Versions first, so an old replay says so even when its contents changed shape.
    #[derive(Deserialize)]
    struct Head {
        rules: u32,
        catalog: u32,
    }
    let head: Head = serde_json::from_slice(&json).map_err(|_| damaged())?;
    if head.catalog > catalog().version || head.rules > RULES_VERSION {
        return Err("This code was made by a newer version of the game.".into());
    }
    if want == Kind::Replay && (head.rules != RULES_VERSION || head.catalog != catalog().version) {
        return Err(OLD_RULES.into());
    }
    let all: In<T> = serde_json::from_slice(&json).map_err(|_| "This code does not hold a proper design. It may name something this version does not have.".to_string())?;
    let _ = (all.rules, all.catalog);
    Ok(all.data)
}

fn check_name(name: &str, what: &str) -> Result<(), String> {
    if name.chars().count() > MAX_NAME {
        return Err(format!("{what} has a name longer than {MAX_NAME} letters."));
    }
    // Control characters, and marks that reverse, hide or restyle nearby text.
    let odd = |c: char| c.is_control() || matches!(c, '\u{200b}'..='\u{200f}' | '\u{2028}'..='\u{202e}' | '\u{2060}'..='\u{206f}' | '\u{feff}' | '\u{fff0}'..='\u{ffff}' | '\u{e000}'..='\u{f8ff}' | '\u{e0000}'..='\u{10ffff}');
    if name.chars().any(odd) {
        return Err(format!("{what} has hidden characters in its name."));
    }
    Ok(())
}
/// Checks a design from outside. `ready` also asks that it could be built and flown.
pub fn check_design(d: &Design, ready: bool) -> Result<(), String> {
    check_name(&d.name, "This design")?;
    let Some(hull) = d.hull() else { return Err("This design uses a hull this version does not have.".into()) };
    if d.inside.len() > hull.squares as usize || d.outside.len() > hull.mounts.len() {
        return Err("This design has more parts than its hull can hold.".into());
    }
    let c = catalog();
    for p in &d.inside {
        if c.inside(&p.part).is_none() {
            return Err("This design uses a part this version does not have.".into());
        }
        if p.deck >= hull.decks.len() || !(0..hull.length).contains(&p.x) || !(0..hull.width).contains(&p.z) {
            return Err("This design has a part outside its hull.".into());
        }
    }
    if d.outside.iter().any(|o| c.outside(&o.part).is_none()) {
        return Err("This design uses a part this version does not have.".into());
    }
    if d.power_order.len() != 6 {
        return Err("This design has a broken shutdown list.".into());
    }
    if let Some(m) = d.main {
        if d.inside.get(m).and_then(|p| c.inside(&p.part)).map(|p| p.kind) != Some(InsideKind::Computer) {
            return Err("This design names a main computer that is not there.".into());
        }
    }
    for p in d.check().problems {
        let broken = matches!(p.code.as_str(), "part" | "place" | "mount" | "power_order" | "hull");
        if p.severity == Severity::Error && (ready || broken) {
            return Err(format!("This design cannot be built. {}", p.text));
        }
    }
    Ok(())
}
fn part_of_one(x: f32) -> bool {
    x.is_finite() && (0.0..=1.0).contains(&x)
}
fn check_condition(d: &Design, c: &Condition) -> Result<(), String> {
    let s = d.check().stats;
    let fine = c.rooms.len() == d.inside.len()
        && c.mounts.len() == d.outside.len()
        && [c.hull, c.ammo, c.fuel].iter().chain(&c.rooms).chain(&c.mounts).all(|x| part_of_one(*x))
        && (0..=s.bombs).contains(&c.bombs)
        && (0..=s.fighters).contains(&c.fighters);
    if fine {
        Ok(())
    } else {
        Err("This replay has a ship in an impossible state.".into())
    }
}
pub fn check_fleet(f: &Fleet) -> Result<(), String> {
    check_name(&f.name, "This fleet")?;
    if f.ships.is_empty() {
        return Err("This fleet has no ships.".into());
    }
    if f.ships.len() > MAX_FLEET {
        return Err(format!("This fleet has more than {MAX_FLEET} ships."));
    }
    for s in &f.ships {
        check_name(&s.name, "A ship")?;
        check_design(&s.design, true)?;
    }
    Ok(())
}
pub const OLD_RULES: &str = "This battle was fought under older rules. Today it would play out differently, so it is not shown.";
/// A battle belongs to the rules it was fought under.
pub fn same_rules(rules: u32) -> Result<(), String> {
    match rules.cmp(&RULES_VERSION) {
        std::cmp::Ordering::Equal => Ok(()),
        std::cmp::Ordering::Less => Err(OLD_RULES.into()),
        std::cmp::Ordering::Greater => Err("This battle was fought in a newer version of the game. Update the game to watch it.".into()),
    }
}
pub fn check_setup(s: &Setup) -> Result<(), String> {
    same_rules(s.rules)?;
    let mut ids = vec![];
    for (i, side) in s.sides.iter().enumerate() {
        check_name(&side.name, "A side")?;
        if side.ships.len() > SQUAD_SIZE || (side.ships.is_empty() && (i == 0 || s.base.is_none())) {
            return Err(format!("Each side of a battle has one to {SQUAD_SIZE} ships."));
        }
        for ship in &side.ships {
            check_name(&ship.name, "A ship")?;
            check_design(&ship.design, true)?;
            if ship.traits.len() > 2 {
                return Err("A computer in this replay knows too much. Two traits is the most.".into());
            }
            if let Some(c) = &ship.condition {
                check_condition(&ship.design, c)?;
            }
            if ids.contains(&ship.id) {
                return Err("Two ships in this replay share one number.".into());
            }
            ids.push(ship.id);
        }
    }
    if s.ambush.is_some_and(|a| a > 1) || s.withdraw.len() > MAX_WITHDRAW || s.withdraw.iter().any(|w| w.side > 1 || w.tick > crate::battle::MAX_TICKS) {
        return Err("This replay has orders for a side that is not there.".into());
    }
    if let Some(b) = &s.base {
        check_name(&b.name, "A base")?;
        if !part_of_one(b.walls) || b.guns.len() > MAX_BASE_GUNS || !b.guns.iter().all(|g| part_of_one(*g)) || !(1..=3).contains(&b.tier) {
            return Err("This replay has a base that could not exist.".into());
        }
    }
    Ok(())
}

/// Unfinished designs can be shared; broken ones cannot.
pub fn design_to_code(d: &Design) -> Result<String, String> {
    check_design(d, false)?;
    pack(Kind::Design, d)
}
pub fn design_from_code(text: &str) -> Result<Design, String> {
    let d: Design = unpack(Kind::Design, text)?;
    check_design(&d, false)?;
    Ok(d)
}
pub fn fleet_to_code(f: &Fleet) -> Result<String, String> {
    check_fleet(f)?;
    pack(Kind::Fleet, f)
}
pub fn fleet_from_code(text: &str) -> Result<Fleet, String> {
    let f: Fleet = unpack(Kind::Fleet, text)?;
    check_fleet(&f)?;
    Ok(f)
}
pub fn setup_to_code(s: &Setup) -> Result<String, String> {
    check_setup(s)?;
    pack(Kind::Replay, s)
}
pub fn setup_from_code(text: &str) -> Result<Setup, String> {
    let s: Setup = unpack(Kind::Replay, text)?;
    check_setup(&s)?;
    Ok(s)
}
/// For the bridge: `kind` is `design`, `fleet` or `setup`; `json` is that thing.
pub fn to_code(kind: &str, json: &str) -> Result<String, String> {
    fn read<T: DeserializeOwned>(json: &str) -> Result<T, String> {
        serde_json::from_str(json).map_err(|_| "This could not be turned into a code.".to_string())
    }
    match Kind::from_word(kind) {
        Some(Kind::Design) => design_to_code(&read(json)?),
        Some(Kind::Fleet) => fleet_to_code(&read(json)?),
        Some(Kind::Replay) => setup_to_code(&read(json)?),
        None => Err("This kind of code is not known.".into()),
    }
}
/// For the bridge: the JSON of what the code holds, already checked.
pub fn from_code(kind: &str, text: &str) -> Result<String, String> {
    fn write<T: Serialize>(x: T) -> Result<String, String> {
        serde_json::to_string(&x).map_err(|_| "This code is damaged and cannot be read.".to_string())
    }
    match Kind::from_word(kind) {
        Some(Kind::Design) => write(design_from_code(text)?),
        Some(Kind::Fleet) => write(fleet_from_code(text)?),
        Some(Kind::Replay) => write(setup_from_code(text)?),
        None => Err("This kind of code is not known.".into()),
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::battle::*;
    use crate::drafting::{draft, Style};
    use crate::rng::Rng;

    fn sample() -> Design {
        draft("destroyer_lark", Style::Balanced, &[], 3)
    }
    fn fleet() -> Fleet {
        let hulls = &catalog().hulls;
        Fleet { name: "Home Squad".into(), ships: (0..6).map(|i| FleetShip { name: format!("Ship {i}"), design: draft(&hulls[i].id, Style::ALL[i], &[], i as u64) }).collect() }
    }
    fn setup() -> Setup {
        let ship = |id: u32| {
            let design = draft("corvette_wren", Style::Skirmisher, &[], id as u64);
            ShipSetup { id, name: "Oar".into(), condition: Some(Condition::fresh(&design)), design, traits: vec![Trait::LongEye] }
        };
        Setup {
            rules: RULES_VERSION,
            seed: u64::MAX,
            env: Env::Ice,
            sides: [Side { faction: Faction::Halyard, name: "A".into(), ships: vec![ship(1), ship(2)] }, Side { faction: Faction::Ember, name: "B".into(), ships: vec![ship(3)] }],
            ambush: Some(1),
            base: Some(BaseSetup { name: "Kiln".into(), walls: 0.5, guns: vec![1.0, 0.25], tier: 2 }),
            withdraw: vec![Withdraw { tick: 90, side: 0 }],
        }
    }
    /// A well-formed frame around any JSON, as an attacker would make it.
    fn frame(letter: char, raw: &[u8]) -> String {
        let body = format!("{letter}{}", to_text(&miniz_oxide::deflate::compress_to_vec(raw, 6)));
        format!("{PREFIX}{body}{}", checksum(&body))
    }
    fn forged(letter: char, data: &serde_json::Value) -> String {
        frame(letter, serde_json::json!({"rules": RULES_VERSION, "catalog": catalog().version, "data": data}).to_string().as_bytes())
    }
    fn plain(e: &str) {
        assert!(e.ends_with('.') && e.len() < 200 && !e.contains("serde") && !e.contains("column") && !e.contains('`'), "{e}");
    }

    #[test]
    fn everything_round_trips() {
        let d = sample();
        let code = design_to_code(&d).unwrap();
        assert!(code.starts_with("SD1-D"));
        assert_eq!(design_from_code(&code).unwrap(), d);
        // Chat programs wrap lines and add spaces.
        let wrapped: String = code.as_bytes().chunks(60).map(|c| format!("  {}\r\n", std::str::from_utf8(c).unwrap())).collect();
        assert_eq!(design_from_code(&wrapped).unwrap(), d);
        let f = fleet();
        assert_eq!(fleet_from_code(&fleet_to_code(&f).unwrap()).unwrap(), f);
        let s = setup();
        assert_eq!(setup_from_code(&setup_to_code(&s).unwrap()).unwrap(), s);
        let j = from_code("setup", &to_code("setup", &serde_json::to_string(&s).unwrap()).unwrap()).unwrap();
        assert_eq!(serde_json::from_str::<Setup>(&j).unwrap(), s);
        for n in 0..20 {
            let b: Vec<u8> = (0..n).map(|i| (i * 37 + 200) as u8).collect();
            assert_eq!(to_bytes(&to_text(&b)).unwrap(), b);
        }
    }
    #[test]
    fn codes_are_short_enough_to_paste() {
        assert!(design_to_code(&sample()).unwrap().len() < 1500);
    }
    #[test]
    fn wrong_kind_and_version_say_so() {
        let e = fleet_from_code(&design_to_code(&sample()).unwrap()).unwrap_err();
        assert_eq!(e, "This code holds a single design, not a whole fleet.");
        assert!(design_from_code("SD2-Dabcdefgh").unwrap_err().contains("different version"));
        assert!(design_from_code("hello").unwrap_err().contains("SD1-"));
        assert!(design_from_code("").unwrap_err().contains("no code"));
        let old = frame('R', format!("{{\"rules\":{},\"catalog\":1,\"data\":{{}}}}", RULES_VERSION - 1).as_bytes());
        assert!(setup_from_code(&old).unwrap_err().contains("older rules"));
        let new = frame('D', b"{\"rules\":1,\"catalog\":999,\"data\":{}}");
        assert!(design_from_code(&new).unwrap_err().contains("newer"));
    }
    #[test]
    fn a_zip_bomb_is_not_opened() {
        let bomb = frame('D', &vec![b' '; 60_000_000]);
        assert!(bomb.len() < MAX_TEXT, "{}", bomb.len());
        assert!(design_from_code(&bomb).unwrap_err().contains("far more"));
        assert!(design_from_code(&"SD1-D".repeat(500_000)).unwrap_err().contains("too long"));
        plain(&design_from_code(&frame('D', "[".repeat(900_000).as_bytes())).unwrap_err());
    }
    #[test]
    fn hostile_values_are_refused() {
        let good = serde_json::to_value(sample()).unwrap();
        assert!(design_from_code(&forged('D', &good)).is_ok());
        let long = "x".repeat(41);
        let cases: Vec<(&str, serde_json::Value)> = vec![
            ("/name", long.into()),
            ("/name", "bad\u{0007}bell".into()),
            ("/name", "evil\u{202e}txt".into()),
            ("/hull", "../../etc/passwd".into()),
            ("/inside/0/part", "warp_core".into()),
            ("/inside/0/x", 2147483647.into()),
            ("/inside/0/x", (-2147483648i64).into()),
            ("/inside/0/z", (-1).into()),
            ("/inside/0/deck", u64::MAX.into()),
            ("/inside/1", good["inside"][0].clone()),
            ("/outside/0/part", "death_ray".into()),
            ("/outside/0/mount", "roof".into()),
            ("/outside/1", good["outside"][0].clone()),
            ("/power_order", serde_json::json!(["computer", "computer", "computer", "computer", "computer", "computer"])),
            ("/power_order", serde_json::json!([])),
            ("/main", 9999.into()),
            ("/inside", serde_json::Value::Array(vec![good["inside"][0].clone(); 5000])),
            ("/orders", 5.into()),
        ];
        for (at, v) in cases {
            let mut j = good.clone();
            *j.pointer_mut(at).unwrap() = v;
            plain(&design_from_code(&forged('D', &j)).expect_err(at));
        }
        let good = serde_json::to_value(setup()).unwrap();
        assert!(setup_from_code(&forged('R', &good)).is_ok());
        let cases: Vec<(&str, serde_json::Value)> = vec![
            ("/sides/0/ships/0/condition/hull", 1e300.into()),
            ("/sides/0/ships/0/condition/hull", (-0.5).into()),
            ("/sides/0/ships/0/condition/rooms", serde_json::json!([])),
            ("/sides/0/ships/0/condition/fighters", 100000.into()),
            ("/sides/0/ships", serde_json::json!([])),
            ("/sides/0/ships", serde_json::Value::Array(vec![good["sides"][0]["ships"][0].clone(); 7])),
            ("/sides/0/ships/1", good["sides"][0]["ships"][0].clone()),
            ("/sides/0/ships/0/traits", serde_json::json!(["thrifty", "thrifty", "thrifty"])),
            ("/ambush", 7.into()),
            ("/base/walls", 1e39.into()),
            ("/base/tier", 200.into()),
            ("/base/guns", serde_json::json!(vec![1.0; 4000])),
            ("/withdraw/0/side", 3.into()),
            ("/withdraw/0/tick", 4000000000u32.into()),
            ("/rules", 9.into()),
        ];
        for (at, v) in cases {
            let mut j = good.clone();
            *j.pointer_mut(at).unwrap() = v;
            plain(&setup_from_code(&forged('R', &j)).expect_err(at));
        }
        // Not a number, and numbers too big to hold.
        let text = serde_json::json!({"rules": RULES_VERSION, "catalog": catalog().version, "data": good}).to_string();
        for bad in ["NaN", "1e999", "-1e999", "Infinity", "null"] {
            plain(&setup_from_code(&frame('R', text.replacen("\"walls\":0.5", &format!("\"walls\":{bad}"), 1).as_bytes())).unwrap_err());
        }
    }
    #[test]
    fn thousands_of_mutated_codes_never_panic() {
        let mut r = Rng::new(77);
        let codes = [design_to_code(&sample()).unwrap(), fleet_to_code(&fleet()).unwrap(), setup_to_code(&setup()).unwrap()];
        let jsons = [serde_json::to_vec(&sample()).unwrap(), serde_json::to_vec(&fleet()).unwrap(), serde_json::to_vec(&setup()).unwrap()];
        let all = |t: &str| {
            for e in [design_from_code(t).err(), fleet_from_code(t).err(), setup_from_code(t).err()].into_iter().flatten() {
                plain(&e);
            }
        };
        let hurt = |r: &mut Rng, b: &mut Vec<u8>| {
            for _ in 0..1 + r.below(4) {
                if b.is_empty() {
                    return;
                }
                let i = r.below(b.len());
                match r.below(6) {
                    0 => b[i] = r.below(256) as u8,
                    1 => b[i] ^= 1 << r.below(8),
                    2 => drop(b.remove(i)),
                    3 => b.insert(i, b"0123456789-eE.,{}[]\"n"[r.below(21)]),
                    4 => b.truncate(i),
                    _ => {
                        let j = (i + r.below(40)).min(b.len());
                        let piece = b[i..j].to_vec();
                        let at = r.below(b.len());
                        b.splice(at..at, piece);
                    }
                }
            }
        };
        for i in 0..6000 {
            // 1: the text is damaged on the way.
            let mut b = codes[i % 3].clone().into_bytes();
            hurt(&mut r, &mut b);
            all(&String::from_utf8_lossy(&b));
            // 2: the packed bytes are damaged but the checksum is right.
            let k = i % 3;
            let mut z = to_bytes(&codes[k][5..codes[k].len() - CHECK_LEN]).unwrap();
            hurt(&mut r, &mut z);
            let body = format!("{}{}", ['D', 'F', 'R'][k], to_text(&z));
            all(&format!("{PREFIX}{body}{}", checksum(&body)));
            // 3: the JSON itself is changed.
            let mut j = jsons[k].clone();
            hurt(&mut r, &mut j);
            let mut t = format!("{{\"rules\":{RULES_VERSION},\"catalog\":{},\"data\":", catalog().version).into_bytes();
            t.extend(j);
            t.push(b'}');
            all(&frame(['D', 'F', 'R'][k], &t));
        }
    }
}
