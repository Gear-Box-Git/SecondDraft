# Review 1: PR 1, by an independent reviewer

Reviewed at `a7fc104`. Code fixes are the ten commits after it on `wip/battle`.

**Verdict: safe to merge to main as an unfinished but working state, once the fixes on `wip/battle` go with it.**
Expect the `windows-download` check to fail until O1 is fixed. That is a fault in the check, not in the rules.
It is not ready to hand to players: O1 to O5 come first.

What was run, on Linux only: `sd_core` tests 112 passed, 12 ignored, 0 failed; `sd_ext` 1 passed; `tools/smoke.sh` 172 checks, 0 failed.
Golden battle hashes did not change. **Nothing here was run on Windows.**

## Fixed (each with a regression test unless noted)

| | Weight | Fault | Before the fix | Commit |
|---|---|---|---|---|
| F1 | High | A ship told to withdraw forgot the order while changing computers, and went back to fight | test fails on old code | `6bbf9ff` |
| F2 | High | Refits could mend or make parts for nothing: a ship that had left still put parts in stock; moving a wrecked part one square made it new | tests fail on old code | `01780a2` |
| F3 | High | After a redraft or late withdrawal, ids went backwards, so a screen would miss new notices (`VIEW.md` promises they only go up) | test fails | `e3c39e3` |
| F4 | High | A NaN time step froze the war for good and would have made its save unreadable | test fails | `a50dfd1` |
| F5 | Medium | Ammo and fuel were halved twice when a store was lost in an earlier battle | 0.25 left, not 0.5 | `1063b2c` |
| F6 | Medium | Parts placed absurdly far out (from a share code) "fitted", because the sum wrapped round | x = 2147483647 was accepted | `774c753` |
| F7 | Medium | A ship or design named `u64:12` could not be read by the bridge | test fails | `a9ccf38` |
| F8 | Low | Accuracy could pass 100% | "358 hits from 47 shots" | `425bb29` |
| F9 | Low | `powi` in drafting: Rust does not promise the same rounding everywhere | no difference seen, no test | `1d8b14e` |

**A changed test, for the integrator to check.** `265e9e2` changes the limit in an existing test, `three_hundred_random_battles_keep_the_rules`.
F5 shifted the random battles, and one jerk reached 1.353 against a limit of 1.3. It was a wreck touching another ship.
The single limit became two: 0.9 when clear of other ships (stricter), 1.6 when touching (looser).

## Open: code

| | Weight | Finding | Evidence | Who |
|---|---|---|---|---|
| O1 | High | The Windows build leaves out `tests/*`, but CI runs that build with `--smoke`, which needs `res://tests/smoke.gd`. It then sits there: no job has a time limit | Exported the Windows pack and ran it on Linux: "File not found", then hung until stopped at 60 s | CI/export owner |
| O2 | Medium | A save can go missing quietly. `saves.gd` falls back to an older copy without saying so, and `list()`/`exists()` do not show a save whose main file is gone | Code reading, not reproduced | Shell |
| O3 | Medium | Saving can hand back "" on failure (`to_save` uses `unwrap_or_default`). A caller that writes it would replace a good save | Code reading | Shell; bridge |
| O4 | Medium | After a panic in `war_step`, `war_command` or `war_resolve` the player reads "Nothing was changed", but the war may be half changed. Reload from the last save instead | Code reading | Bridge |
| O5 | Medium | Bad codes show raw parser text to the player ("invalid type...") | Code reading | Bridge |
| O6 | Medium | `DESIGN.md` says difficulty changes the amount of hints. Nothing does | Search | Modes |
| O7 | Low | `DESIGN.md` says 2 redrafts a mission; mission 12 and large Conquest give 3 | Data | Design |
| O8 | Low | The bridge has no calls for challenges, skirmish or `counter_tried` | Search | Modes |
| O9 | Low | `sd_ext` tests do not run in CI; actions are pinned by tag; Godot is downloaded without a checksum | `ci.yml` | CI |
| O10 | Low | In battle, both sides' computers steer by the true place of ships they cannot see. It is even-handed, but not what "unseen" suggests | Code reading | Design |
| O11 | Low | `Withdraw` in the first `resolve` accepts the enemy side too; ammo in wrecks is understated after a lost store; a wreck's computer gives its trait before the hauler is home | Code reading | War |
| O12 | Low | No box in `CHECKLIST.md` is ticked and `docs/evidence/` does not exist. `STATUS.md` lists known balance soft spots | Files | Integrator |

### Looked for and not found
- **Hidden cheating by the war computer:** none. It is given only `view(side)` and answers with ordinary commands. Extra starting stock by difficulty is documented, as are the scripted chasers in missions.
- **Crashes from damaged saves:** 4,442 saves, each with one value damaged, were loaded and run on (up to 200 s of war time, battles included in 605 of them). 1,185 were refused, 3,257 ran, none panicked or stalled. Damage to several values at once, and to the fog map, was not tried.
- **Clocks, hash maps or system trig in the rules:** none.
- **Secrets or personal data:** none found by search. **Licences:** present for the font, Godot and the libraries; the art is made by script.
- **Workflow safety:** read-only token, plain `pull_request`, no secrets.

## Open: designer (screens owner)

Seen at 1600x900: Lark, Wren and Rookery.

| | Weight | Finding |
|---|---|---|
| D1 | High | A ship with no problems shows an **empty orange box** instead of "Ready to build". `problems.gd`: `_last` starts as `[]`, so an empty list looks unchanged and the title is never set |
| D2 | High | Fitting a needed shield emitter looks like a pure loss. Every changed number is orange (speed, range, weight, cost); Shields stays at 352 with or without an emitter, and cover is not shown. Show the sides covered, and count shields as 0 with no emitter |
| D3 | Medium | The large-computer Orders sheet overflows at 1600x900: the buttons are cut at the foot and "But if" wraps on to a second row |
| D4 | Medium | The first hint covers the ship outside, and covers the deck list in All decks, with the old words showing through |
| D5 | Medium | The near gantry post crosses the bow in every outside picture. In `outside.jpg` the frame stays clear of the ship |
| D6 | Medium | Two buttons say "Computers" (sheet above, shelf below) and do different things |
| D7 | Medium | In the Computers sheet all three are drawn the same size, so the point of `cores.jpg` (1, 4 and 9 squares) is lost |
| D8 | Low | The same emitter is "Medium" on the shelf and "Wide emitter" in the hand |
| D9 | Low | "0.23 to 0.23" is marked as worse; an unarmed ship's "Shots last" says "no limit"; "71 / 71 / 33" is explained only in a tip |
| D10 | Low | The close cross sits below its own line on every sheet. A one-order sheet is half empty and its picture is off centre |
| D11 | Low | On four-deck ships "Outside" drops to a second row of tabs |
| D12 | Low | A held part's note covers room labels; "nothing need go off" is stiff |

Good, and worth keeping: the note that says "Fits here" or why not, live numbers before you commit, the suggested next part, the plain problem list, and the call-outs in All decks. They are close to `edit.jpg` and `stack.jpg`.

## Open: art (art owner)

| | Weight | Finding |
|---|---|---|
| A1 | High | **Fat hulls.** The concept ships are long and low. The Lark, Wren and Rookery are eggs with a cone on the front. The twelve share one body and differ mostly by nose and fins; at battle distance the Lark, Bastion and carriers will be hard to tell apart |
| A2 | High | **Orange edges on Halyard ships.** Seams and ribs glow orange all over, where the concept keeps orange to a few bow faces. It muddies "white and blue against black and orange", the main way to tell sides |
| A3 | Medium | **Too much small plating of one size.** Panels, vents and windows cover everything evenly. The concept has large calm plates above and one deep row of blocks along the side |
| A4 | Medium | **Flat light.** Hull tops and sides are nearly the same grey. The concept has a bright top, dark belly and warm bow |
| A5 | Medium | **Small guns.** Turrets read as bumps and barrels as wires beside `outside.jpg` and `hero.jpg` |
| A6 | Medium | **Busy decks.** Copper walls, engines, fuel and ammo are all orange-brown, and full carrier decks turn to noise. In `stack.jpg` walls and floors are quiet grey and only the parts have colour |
| A7 | Low | The Halberd's hammer bow, the Gantry's cranes and the Mule's containers are strong shapes. Push the others that far |

The Ember ships, the sky and the planet in the hero sheet are the closest to the concept.

## Order of work
1. O1, so the Windows check means something. 2. D1 and D2. 3. O2 to O5. 4. A1 and A2, before more art is built on these hulls.
