# Review 3: the whole merged state, before main

Reviewed at `8b2f2f1` by a reviewer who wrote none of it. Nothing was fixed; this file is the only change.

**Verdict: yes, fit to merge to main as a playable beta**, provided the pull request's own checks are green, the Windows job above all. I did not look at GitHub.
No crash, dead end or script error was found. **It is not 1.0**: see "Before 1.0".

## What was run (Linux, no graphics card)
| | Result |
|---|---|
| `cargo test --release` for `sd_core`, `sdsim`, `sd_ext` | 142 passed, 0 failed, 12 ignored |
| `tools/smoke.sh`, all groups | 2,715 checks, 0 failed |
| `tools/export.sh linux`, copied elsewhere with an empty save folder, then `--smoke` | 2,724 checks, 0 failed. The fault O1 of review 1 (tests left out of the build) is gone |
| `tools/export.sh windows` | Builds. **Not started: no Windows here** |
| `sdsim reports --n 60` | Read in part and counted |
| Pictures | About 35 at 1600x900, drawn in software, looked at one by one or four to a sheet |

**Not covered:** motion, frame rate, sound by ear, real gamepads, the file dialog, Windows, a person playing, a long session.
The challenge result was opened with made-up figures, and the endings and debriefs through the picture helpers, not by winning. Mines, drones and enemy courses on the map were not pictured.

## Findings
Nothing here blocks the beta. "High" means it blocks 1.0.

| | Weight | Finding | Evidence | Owner | Suggested fix |
|---|---|---|---|---|---|
| R1 | High | Nobody has run this on a graphics card or timed it. The 60 frames a second target is unmeasured | `STATUS.md`; no figure in `docs/` | Integrator | Measure 12 ships and 40 fighters on a real machine; have a person play missions 1 to 4 |
| R2 | High | `docs/evidence/` is out of date: hero, raid, duel and fleet show the hulls from before the redraw. No checklist box is ticked | Compare `duel.jpg` with the drawing board now | Integrator | Retake after the last art change, add map, inside_sizes and outparts, link each box |
| R3 | Medium | **"Side marks" does nothing.** No code reads `access/marks`. The bar ends in a point for Ember and a square for Halyard whether it is on or off, and that shape is about 6 pixels | Search; battle at 0:30 with it off | Battle screen, settings | Draw a clear shape by each name when on, or remove the switch |
| R4 | Medium | "Apprentice... Hints say what to do" is untrue. Nothing changes hints by difficulty (review 1, O6) | `war_game.gd:20`; search | War screens | Do it, or drop the sentence here and in `DESIGN.md` |
| R5 | Medium | A summary and its causes can disagree: "broke it open from the front", then "rear shield failed" and "holed... towards the stern" | Skirmish in dust, seed 5, Stubborn lost at 0:50 | Battle rules (`tell.rs`) | Take the side from the last links of the chain, or say "most of the harm came from the front" |
| R6 | Medium | Some advice is not worth taking: hit from every side, so add a core that lifts shields from 614 to 623. A failed front shield is answered with a repair bay | First report of `sdsim reports --n 60`; the skirmish above | Drafting (`mend`) | Skip a change under about 10% of the number it is meant to mend; say why a repair bay answers a shield |
| R7 | Medium | After a panic in `war_step`, `war_command` or `war_resolve` the player reads "Nothing was changed", though the war may be half changed (review 1, O4) | `ext/src/lib.rs`, code reading | Bridge | Mark the war as spoilt and reload the last save |
| R8 | Medium | `finish_mission` deletes the mission's save without checking that the campaign was saved. On a full disk that loses the mission | `war_game.gd`, code reading, not reproduced | War screens | Delete only if `campaign_keep()` gave true |
| R9 | Medium | A save whose main file is gone is not listed or offered, though older copies exist (review 1, O2) | `saves.gd`, `exists` and `list`, code reading | Shell | Count the copies too |
| R10 | Medium | The two endings look alike: words on the same dust and rocks as every campaign screen. It is the pay-off of twelve missions | Pictures of both | Campaign | One scene each: the lit hall or crowded gates, and the locked foundry |
| R11 | Medium | The first note in the base covers the base; at 160% it covers the name, walls and fuel, whose words show through (review 2, O7) | Base at 100% and 160% | War screens | Put it in the free band under the squads, on a solid panel |
| R12 | Medium | "Power ran short" is still a very common key moment: 46 in 60 battles. "Main computer hit" came up 4 times, up from none in review 2 | `sdsim reports --n 60` | Battle rules | Rank it below losses unless it stopped the guns |
| R13 | Medium | Mission times look too long: "About 25 minutes" for Clocking Off, which took the script 2:13 of map time. All twelve add up to 660 minutes. No person has timed them | `data/missions`, `PLAYTHROUGH.md` | Content | Time them, or leave the line out until then |
| R14 | Medium | `RULES_VERSION` is still 1, and saves and replays from other rules are refused. From the first public beta, forgetting to raise it makes replays play out differently; raising it ends every campaign in progress | `types.rs:10`, `War::from_save` | Integrator | Raise it with each change to the numbers. Let campaign progress survive, and say so in the notes |
| R15 | Low | In Conquest as Ember, changing the level brings back "Ember plans ahead..." for the enemy, who is Halyard | `conquest.gd`: the `replace` is only on the first drawing | Conquest | Use one function for both |
| R16 | Low | Conquest setup: Halyard and Ember still stand one above the other, the map covers the ship, and zone names pile up ("Ice Ice", "Planet" six times) | Picture; review 2, O9 | Conquest | Give the tabs width; name each kind of zone once |
| R17 | Low | "It also saves before and after every battle": there is no save before | `save_auto` calls | Shell or war screens | Save on contact, or change the words |
| R18 | Low | "Right shield" and "starboard side" are used for one thing in one chain (review 2, O10) | Aftermath | Battle rules | Choose one pair |
| R19 | Low | Notes for the gamepad say "Press A" and "Press X", wrong on other gamepads or after remapping | `teach.gd:21`, `designer.gd:517-520`, `base_sheets.gd` | Designer, war screens | Use the button pictures |
| R20 | Low | Words: "two of 4 shields up"; "and 1 more with it"; "Last key moment" for the one before; "Gas giant's edge", "The giant's edge" and "Giant's edge"; details under moments lack a full stop | Pictures, code | Battle screen, war screens, fleet | One form each |
| R21 | Low | Names reused for different things: "Second Opinion" is a stock Shrike, a mission 7 squad and a missile Lark in a challenge; "Paper Knife" is a stock Wren and an escort Lark | `data/` | Content | Rename the challenge ships |
| R22 | Low | Grey words lie straight on bright dust and are hard to read | Front line, line under the act | Campaign | A panel or a dark edge |
| R23 | Low | At 160% the talk panel covers the Mule squad's ammo, and deck names collide with room labels in the cutaway | Slip Four; cutaway | War screens, battle screen | Move the panel right; drop deck names when crowded |
| R24 | Low | An unarmed ship still says "Shots last: no limit" (review 2, O11) | Drawing board, empty hull | Designer | Show a dash |
| R25 | Low | Four models are never used: `lift_car`, `doorway`, `wall_corner`, `wall_tall` | Search | Art | Leave them out of the build |
| R26 | Low | The players' build holds the tests, the `kit` screen and the developer arguments. `--smoke` empties the designs in memory and turns saving on, so in a real save folder it might overwrite them | Code reading, not tried | Shell | Refuse `--smoke` unless the save folder is empty |
| R27 | Low | Leak warnings on exit remain (11 objects, 6 resources) | End of `tools/smoke.sh` | Shell | Trace with `--verbose` |

### Looked for and not found
- **Unfinished text:** no TODO, FIXME, placeholder, lorem or stub in shipped words or code. **Secrets:** none found by search.
- **American spelling:** none in the missions, challenges, designs, catalogue or screens. No typing mistakes seen.
- **Story facts:** lines about the Foreman follow the choice made; the copying time (7:40) and fuel figures in The Night Shift match its data.
- **Licences:** engine, bridge, libraries and font are in `SOURCES.md` and ship with the game. Models, textures and sounds have scripts in `art/` and `audio/`; the scripts were not run again. **One gap:** no script or note says how `game/ui/icon.png` and `icon.ico` were made.

## The checklist, line by line
"Partly" means something the line asks for is missing or was not shown.

### Pictures to match
| Item | State | Evidence |
|---|---|---|
| hero | Partly | Cold and burning sides, tracers, arcs, beam and planet are all there, but `hero.jpg` shows the old hulls |
| map | Partly | Seen: belt, fog edge, hatching, grid, tags, "Signal, unexplored", hold to speed up. Mines, drones and ambush pass `war_tools`. Mines, drone, courses and "0:25 away" not pictured |
| home | Met | Base as Ember and Halyard: tower, tanks, gantry, ship, bars, stock, hauler label. No launch timer in my pictures, as nothing was building |
| outside | Partly | Gantry, ringed mounts, tabs and count are there. The near post still crosses the bow. Cable and dashed line not pictured |
| outparts | Partly | Shelf says 1, 2, 4 barrels and 2, 6, 15 tubes. No picture shows all sizes together |
| stack | Met | `stack.jpg`: lifted decks, yellow walls, call-outs, deck list. Fuller and busier than the concept |
| edit | Partly | Deck tabs, power and computer bars, sizes. The evidence shows no carried part over lit squares |
| inside_sizes | Partly | Outputs match the concept (below), but there is no picture of the six rooms in three sizes |
| cores | Met | `cores.jpg`: three sizes, bars, orders followed |
| fleet | Met | `fleet.jpg`: clock, both orders, hull, ammo, fighters. Old hulls |
| duel | Partly | `duel.jpg` has both liveries, tracers one way only, and old hulls |
| breach | Partly | Torn plating, fire and a named cause look very good now. The computer moment exists (4 in 60 battles) but there is no picture of it |
| raid | Partly | Walls, guns, bombs left and bombers over the rock. The foundry is small, with no skyline |

### Rules
| Item | State | Evidence |
|---|---|---|
| 12 hulls, published outputs | Met | Catalogue: generator 8/36/96, battery 10/44/105, engine 6/27/70, fuel 12/50/120, core 9/40/100, ammo 40/170/400, as in the concept. Deck squares were not compared one by one |
| Ammo and lift, power, core and emitter, mass, fire, explosion, drones | Met | `ammo_chains_through_other_stores_to_the_lift`, `power_runs_off_batteries_then_shuts_groups...`, `losing_the_emitter_drops_its_side`, `heavier_ships_burn_more...`, `fires_spread_and_drones_put_them_out`, `ammo_explodes_into_its_neighbours...` |
| Computers, backup, drift, traits, salvage | Met | `each_size_of_computer_shows_in_how_the_ship_moves`, `backup_takes_over...or_the_ship_drifts`, `salvage_brings_parts_drawings_and_what_the_computer_knew`. "Visibly" was measured, not watched |
| Orders by range, one condition for L | Met | `orders_follow_the_range_and_the_computer` |
| Arcs, armour, path, breaches, time-out, draw | Met | `shield_then_armour_then_rooms`, `piercing_shots_reach_the_far_side...`; reports show time-outs and draws |
| Same battle on Windows and Linux | Partly | `golden_hashes` passes on Linux. CI runs it on Windows; I did not see a result |
| Rewind, cutaway, moments, chains, practice, Redraft, no retry | Met | `battle_after`, `battle_practice`; `a_redraft_token_buys...`, `the_first_result_is_the_one_that_counts`; pictures |
| Map rules | Met | `war_tools`; `nobody_is_ever_stuck`, `squads_are_formed_in_dock_and_have_limits`, `a_hauler_takes_an_open_base...`, `mines_hurt_but_never_kill` |
| AI uses the same view and commands | Met | `the_computer_cannot_see_hidden_things`, `difficulty_changes_thinking_and_stock_but_not_sight` |

### Content
| Item | State | Evidence |
|---|---|---|
| 12 missions, choice, two endings, Foreman's versions | Met | `both_endings_can_be_reached...`, `the_foreman_fields_your_best_drawings...`; whole campaigns in `PLAYTHROUGH.md` (not repeated) |
| Conquest, 24 challenges, skirmish, range, duel | Met | `war_conquest`, `modes`, `test_range`; Conquest won as either side in `PLAYTHROUGH.md` |
| Sharing, hostile imports refused | Met | `modes`, `thousands_of_mutated_codes_never_panic`, `a_zip_bomb_is_not_opened`; a broken code gives a plain sentence on screen |
| Unlocks, four difficulties, six environments | Partly | All exist. Missions are no harder at Master or Foreman than at Journeyman (`PLAYTHROUGH.md`), and hints do not change (R4) |

### Experience
| Item | State | Evidence |
|---|---|---|
| First battle within 3 minutes | Partly | Script: 132 s, with reading time assumed. No person has tried |
| Undo, auto-fill, versions, effects first, plain errors | Met | `designer_edits`, `designer_mouse`; "4 things stopping it", each with a fix |
| Clunk, recoil, dimming, fires, sounds, adaptive music | Partly | Built. Nobody has listened to it or watched it move |
| Input, remapping, text, marks, captions, flashing | Partly | Captions, palettes, 160% and remapping work. Side marks do not (R3). No real gamepad tried |
| 60 frames a second, autosave, backups, recovery | Partly | Damaged save falls back (`saves`). Frame rate not measured |

### Release
| Item | State | Evidence |
|---|---|---|
| No style above about 60%, every hull and size useful | Partly | Styles at most 59% in mixed squads and 61% on one hull. But Wrens win 71%, skirmishers 35%, small side plates about 24%, and no draft uses medium or large sensors (`BALANCE.md`) |
| Bad saves and imports, long session, clean run of the download | Partly | Bad input tested; the Linux build ran from a clean folder. No long session, no Windows run seen |
| 1.0 with notes and checksums, downloaded and played | Not met | Version 0.1.0. `tools/package.sh` makes the checksum; there are no notes |

**Count: 16 met, 17 partly, 1 not met.**

## Against the concept
- **As good or better:** the breach, base, main menu, map and new hulls. The tone of the words is the game's best feature: dry, warm and consistent.
- **Behind it:** the raid's scale, the crowded decks, the endings, and long dark sheets with little on them (settings, briefing).

## Before 1.0
1. R1: a real Windows machine with a graphics card, by a person, with frame rate, sound and gamepads noted.
2. R3 and R4: two promises on screen that are not kept.
3. R7, R8, R9 and R14: everything that could cost a player a campaign.
4. R5, R6 and R12: the report must be right, since "every loss is explained" is the promise of the game.
5. R10, R11 and R13, then the balance outliers: Wren, skirmisher, small plates and sensors.
6. R2, the checklist ticked with fresh evidence, and release notes.
