//! The two-minute automatic battle.
//!
//! `run` takes a `Setup` and returns a complete `Record`: everything the screen needs to show any
//! moment, forwards or backwards, without simulating again.
pub mod types;
pub use types::*;
pub mod samples;
mod fire;
mod fly;
mod hurt;
mod run;
mod sim;
mod tell;
#[cfg(test)]
mod tests;
mod wing;
pub use tell::explain;

/// Fights the whole battle and returns everything there is to know about it.
pub fn run(setup: &Setup) -> Record {
    run::run(setup)
}
