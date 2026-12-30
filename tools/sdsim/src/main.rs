//! Balance and simulation tool. `sdsim help` lists the commands.
mod balance;
mod battle;
mod reports;
mod turns;
mod war;
fn main() {
    let args: Vec<String> = std::env::args().skip(1).collect();
    // Try out other numbers without building again: SD_NUMBERS=/tmp/catalog.json sdsim balance mixed
    if let Ok(f) = std::env::var("SD_NUMBERS") {
        let t = std::fs::read_to_string(&f).expect("cannot read SD_NUMBERS");
        sd_core::catalog::try_numbers(&t).expect("SD_NUMBERS is not a catalogue");
    }
    match args.first().map(|s| s.as_str()) {
        Some("duel") => battle::duel(&args[1..]),
        Some("mass") => battle::mass(&args[1..]),
        Some("war") => war::run(&args[1..]),
        Some("balance") => balance::run(&args[1..]),
        Some("advice") => reports::advice(&args[1..]),
        Some("turns") => turns::run(&args[1..]),
        Some("reports") => reports::run(&args[1..]),
        _ => println!("{}\n{}\n{}\n{}\n{}", balance::HELP, battle::HELP, reports::HELP, turns::HELP, war::HELP),
    }
}
