//! Second Draft rules engine. No Godot, no I/O, no clocks, no global state.
//! Same inputs always give the same outputs on every platform: use `math` for
//! trigonometry, `rng` for chance, and never iterate a hash map.
pub mod battle;
pub mod codes;
pub mod war;
pub mod catalog;
pub mod design;
pub mod drafting;
pub mod math;
pub mod rng;
