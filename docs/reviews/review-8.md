# Review 8: what came after review 7

Reviewed `git diff 824013e` at `6e23bff`, by somebody who wrote none of it. Only this file was added.

## Verdict
1. **Merge: yes.** Nothing in this change makes the game worse than it was.
2. **1.0, software side: one thing still blocks it, B1.** It is older than this change (the beta has it) and earlier reviews missed it. B2 to B4 should be mended too.

## Findings
| | Grade | Finding | Where |
|---|---|---|---|
| B1 | **Blocks 1.0** (not the merge) | **In Short Commons the order the game recommends cannot finish the main job.** "What to do next" says: pick "Keep bringing stock". That order only evens out two stores, and pumps stop at 1,000 fuel and 3,000 ammo. With one hauler squad running from Kiln and one from Slip Four, Bell Yard's fuel stops at 2,154 of 2,500 (Apprentice), 1,689 (Journeyman) or 1,379 (Foreman), and ammo stops short of 6,000 too. Nothing changed up to 60:00, and nobody says why. The way out is to load the hold by hand under Stock at Kiln, then dock at Bell Yard; the scripted player and the computer do that. No hint in the mission or in that line says so | `core/src/war/squads.rs` `haul`, `game/screens/war/guide.gd` `supply`, `data/missions/11_short_commons.json` |
| B2 | Should fix | **A Dust Rules save from the beta ends with an untrue line.** The closing talk comes from the new mission, but the old script never sets the new flag `crates`. In 4 of 4 beta saves the crates were brought home, and Tarrow still said "It's still out there in the dust". Nothing is lost | `campaign.rs` `finish`, `05_dust_rules.json` |
| B3 | Should fix | **"The first view of a battle no longer cuts a ship off" is not true of raids and ambushes.** 40 made-up battles in three window sizes: none of 24 plain ones was cut, 7 of 10 with a base were, and 2 of 6 ambushes without one. The test looks at challenges only, with at most two ships of the player's | `director.gd`, `CHANGELOG.md` |
| B4 | Should fix, words | **Tallow's job does not say where the fuel is.** Nothing in the game says that Tallow makes none, or that Kiln is the place to fetch it. From Kiln one trip does it, in under a minute, at every setting. From Slip Four, at Journeyman and above, "Keep bringing stock" had not done it by 25:00. That trip also takes about half of Kiln's fuel, which the main job needs | `11_short_commons.json`, hints of `tallow` |
| B5 | Minor | If Ember cuts up Quiet Partner before anybody has spoken of it, Sefa says "They got it. The whispering's stopped" (read, not played) | `03_finders.json` `partnergone` |
| B6 | Minor | The smoke run's time limit went from 300 to 600 seconds. The commit gives the reason (more checks). It is the only limit that was loosened | `tools/smoke.sh` |
| B7 | Minor | One bullet on the film test stands twice | `docs/DECISIONS.md` |

A3 of review 7 (version number, "This is a beta", "In beta") is still open, for the release.

## What was run (Linux, no graphics card)
Tests of my own ran in copies outside the repository.

| | Result |
|---|---|
| `tools/play.sh campaign`, `WAY=0 SEED=11`, Journeyman | 12 of 12 won, no mission lost on the way; ending `open_yard` |
| Computer plays both sides: 12 missions, 4 settings, 2 sets of flags, 2 seeds | 192 of 192 won, the longest in 48:32 |
| Nobody at the controls, 90 minutes: 12 missions, 4 settings, 2 answers | 96 plays, none won: 38 lost, 58 still going. Tallow was never lit |
| Saves made by `origin/main` inside all 12 missions, at up to four moments; the computer goes on | 52 of 52 open and save again. 50 won, 1 lost, 1 still going at 90:00 (both The Crucible) |
| Supply runs in Short Commons, with raiders taken away | See B1 and B4. The same test on `origin/main` stops at the same figures |
| Short Commons in the real screen, Apprentice, the recommended order given | "2,153 of 2,500" at 3:18, where the rules' own test stops |
| `SMOKE=war_text,hulls,saves,access` | 6,838 checks, 0 failed |
| `tools/flashes.sh` | 9 checks, 0 failed. Worst third: 72% to 10%, 33% to 10%, ice 99% to 22%. With movement left in and the setting on: 51%, 30%, 47% |
| First views | See B3 |

The full suites were not repeated.

## Looked at and sound
- **Missions:** apart from B1, no way was found to win for free or to get stuck. The new triggers bar each other as they should. The clocks for the raid and the spring fleet are held by tests at all four settings.
- **Lists on the war map:** `war_text` uses real wheel, click, key and gamepad events at five text sizes, and checks four window sizes. Every squad and job was reached. The list of bases scrolls too, but no test walks through it.
- **Holes:** none too deep on any of the twelve hulls, by the test in `hulls`.
- **Flashing:** the words claim what was measured and no more, and say that the game is not shown to meet WCAG 2.3.1. My figures differ from the checklist's by one to three points.
- **Tests:** none removed or weakened, apart from the time limit in B6.
- **Changelog:** true where tried, except B3, and B2 against "goes on as it was when you began it".

## Not checked
Windows, a real graphics card or gamepad, sound, motion, a long session, a person playing, the checks on GitHub. The other ending was not played to. Holes were measured, not looked at.
