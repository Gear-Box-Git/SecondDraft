//! Ready-made designs in `data/designs`, the ones every yard starts with.
use crate::design::Design;
use serde::{Deserialize, Serialize};
use std::sync::OnceLock;

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct StockDesign {
    pub id: String,
    /// One line for the list.
    pub about: String,
    pub good_at: String,
    pub weak_at: String,
    /// `None` = in every yard from the first day; else the hull or part unlock it waits for.
    #[serde(default)]
    pub unlock: Option<String>,
    pub design: Design,
}
macro_rules! stock {
    ($($f:literal),* $(,)?) => { &[$(include_str!(concat!("../../../data/designs/", $f, ".json"))),*] };
}
const FILES: &[&str] = stock!["wren_picket", "wren_cutter", "wren_racks", "wren_runner", "dart_twin", "anvil_drop", "anvil_plated", "kestrel_dash", "lark_standard", "lark_gunline", "lark_lancer", "lark_racks", "lark_brawler", "lark_escort", "lark_wall", "shrike_hunter", "shrike_lance", "bastion_town", "bastion_fort", "bastion_racks", "halberd_side", "rookery_wings", "rookery_guard", "gantry_dock", "mule_pack", "mule_quick", "drover_armed"];

/// In the order the yard lists them: small hulls first.
pub fn stock_designs() -> &'static [StockDesign] {
    static S: OnceLock<Vec<StockDesign>> = OnceLock::new();
    S.get_or_init(|| FILES.iter().map(|f| serde_json::from_str(f).expect("data/designs is valid")).collect())
}
/// For the bridge.
pub fn stock_json() -> String {
    serde_json::to_string(stock_designs()).unwrap_or_else(|_| "[]".into())
}
