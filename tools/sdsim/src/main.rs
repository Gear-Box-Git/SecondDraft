//! Balance and simulation tool. `sdsim help` lists the commands.
mod battle;
mod war;
fn main() {
    let args: Vec<String> = std::env::args().skip(1).collect();
    match args.first().map(|s| s.as_str()) {
        Some("duel") => battle::duel(&args[1..]),
        Some("mass") => battle::mass(&args[1..]),
        Some("war") => war::run(&args[1..]),
        _ => println!("{}\n{}", battle::HELP, war::HELP),
    }
}
