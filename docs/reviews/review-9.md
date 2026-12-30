# Review 9: what came after review 8

Reviewed `git diff 5531f69` at `137aafc`, by somebody who wrote none of it. Only this file was added.

## Verdict
1. **Merge: yes.**
2. **1.0, software side: nothing found that still blocks it.** B1 is fixed. C1 should be put right in the words, C2 to C5 can wait.

## B1 to B7 of review 8
| | Now |
|---|---|
| B1 | **Fixed.** With only the two orders in the jobs' hints, and then only what the notices say, both main jobs were done in 8 of 8 (four settings, both answers, raiders taken away), by 18:00 at the latest. The old code stops at 2,154, 1,689, 1,534 and 1,379 fuel, as review 8 said, and says nothing |
| B2 | **Fixed.** 16 saves written by `origin/main` inside Dust Rules, in campaigns played up to it: 16 won, crates home in all, and all end with "Crates of it". The other ending is held by a unit test only |
| B3 | **Fixed**, but for C3 |
| B4 | **Fixed**, by reading: the hint says that Tallow makes no fuel, and that Kiln has it |
| B5 | **Fixed**, by reading the script and its new test |
| B6 | Unchanged: 600 seconds |
| B7 | Fixed |

## Findings
| | Grade | Finding | Where |
|---|---|---|---|
| C1 | Should fix, words | **"158 of 160" holds for the 20 seeds it was measured on, not for others.** Foreman, seeds 1 to 20: 39 of 40, as written. Foreman, 60 other seeds (101 to 120, 201 to 240): 52 of 60 with `shared`, 44 of 60 with `cut`. So about four in five, not nearly all. At the other three settings 119 of 120 on new seeds | `docs/DECISIONS.md` |
| C2 | Minor | **The allowance in the tests is fair, but the reason given is too narrow.** Of the 24 losses at Foreman on new seeds, 12 came with the ammo job still open: Bell Yard fell before the shells were there. It is not a job that cannot be done (see below), and the advice line is shown to an Apprentice only. The test looks at seeds 1 to 4. With seeds 101 to 104 it would fail for `cut` (1 of 4, and 3 are asked). It holds these plays in place and does not measure how often the advice wins | `by_the_book.rs` |
| C3 | Minor | **The tip of a tall ship can still be cut.** The camera and its test both use a box with 0.72 of the real height. Measured by the real points of the models: 75 battles in three window sizes, 3 of the 225 first views cut a mast, always on a Mule, by 4 to 18 pixels | `ship_body.gd` `half`, `director.gd` `_corners`, `battle_views.gd` `cut` |
| C4 | Minor | On new seeds the smoke check "ships are not made tiny" fails for a few plain battles (0.036 to 0.039 of the width, and 0.040 is asked). Now and then a ship lies under a panel (12 of 180 views, mostly one ship at one of five moments), or behind another. The changelog promises neither | `battle_smoke.gd` |
| C5 | Minor | "Bring a load", once, still answers only "found nothing worth moving" when the base keeps the rest for itself. It does not say why. The standing order does | `squads.rs` `haul` |

## What was run (Linux, no graphics card)
Tests of my own ran in copies outside the repository. The full suites were not repeated.

| | Result |
|---|---|
| Hints and notices only, raiders and all, real battles, two squads as guards, lost haulers replaced, 6 plays each | Apprentice 12 of 12 won, Journeyman 12 of 12, Foreman 6 of 6 with `shared` and 1 of 6 with `cut` |
| The same at Foreman with `cut`, but taking Timekeeping back first, as the job asks | 6 of 6 won |
| The advice alone, Short Commons, seeds 101 to 120, all settings | Apprentice 40 of 40, Journeyman 40 of 40, Master 39 of 40, Foreman 32 of 40 |
| The same, Foreman, seeds 1 to 20 and 201 to 240 | 39 of 40, and 64 of 80 |
| The advice alone, all 12 missions, seeds 301 to 304 | Journeyman 55 of 56, Foreman 54 of 56. One of those was not lost but still going at 90:00 (Marked Drawings, new ships beaten one at a time) |
| Standing orders on a small board, 2 hours, seven layouts, old code beside new | With one-way routes the new code leaves the source more: 173 fuel against 49. No squad was left without orders. Two haulers in a ring between bases that make no fuel burn it all, before and after |
| Two hauler squads for one job, a third for another | Both jobs done, all three told that they are free |
| Conquest, small map, 60 seeds, computer on both sides, one hauler squad held on standing orders | New: 13 won, 25 lost, 22 going at 60:00. Old: 14, 28, 18. The source never fell under 30 fuel, no hauler under half a tank |
| `SMOKE=battle_openings`, seeds 9000 to 9003, 9100 to 9103, 9200 to 9203 | 960 checks, 1 failed (C4). By its own measure nobody was cut in 180 first views, and every ship and the near side of the base were in them |
| One raid, drawn and looked at | Every ship in view is whole. One Ember ship is hidden behind another |

## Looked at and sound
- **The standing order:** triggers run in the middle of the squads' turn now, but none of them takes a squad or base out of the list, so no number points at the wrong one. The computer never gives this order.
- **Tests:** none removed. No limit in the diff was loosened. No order in the advice was refused in any play.
- **A lost source or target base** ends the order with the nearest dock, as before (read; routes ended 63 times in the 60 new Conquest runs, for this or because the haulers were lost).

## Not checked
Windows, a real graphics card or gamepad, sound, motion, a person playing, the checks on GitHub. B1 was tried in the rules, not by hand on the screen. B5 was not played.
