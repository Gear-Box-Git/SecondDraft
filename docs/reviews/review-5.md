# Review 5: pull request 3, and is it 1.0?

Reviewed at `2102986` against `origin/main` by somebody who wrote none of it. Only this file was added.

## Verdict
1. **Merge PR 3: yes**, once its own checks are green (not looked at here). No fault was found that it brings in.
2. **Call it 1.0: not yet.** The game is whole and looks finished in stills. But nobody has played, heard or timed it on a real machine, and P3 and P4 below should be mended first.

## What was run (Linux, no graphics card, software Vulkan)
| | Result |
|---|---|
| `cargo test --release` for `sd_core`, `sd_ext`, `sdsim` | 172 passed, 0 failed, 13 ignored |
| `tools/export.sh linux`, copied elsewhere, `--smoke`, all groups | 3,199 checks, 0 failed |
| `tools/export.sh windows` | Builds. Not started |
| A real beta, built from `origin/main`, played by its script and killed in the middle of a mission; its saves then opened and played on by this version | Killed in mission 12: finished, The Open Yard. Killed in mission 5: finished, New Owners |
| A beta Conquest, killed at 11:37 | Opens and runs on for 6 minutes (no battle came up in them) |
| A replay and codes made by that beta | Drawing and fleet codes open. Replay code, battle code and kept battle are refused: "This battle was fought under older rules. Today it would play out differently, so it is not shown." The fleets of the kept battle still read |
| Nobody at the controls: small Conquest, seeds 1 to 4, Journeyman and Foreman, 90 minutes of map time | 3 of 8 never ended (P4). The beta: 2 of 8 |
| Pictures at 1920x1080 | About 60, looked at mostly four or six to a sheet |

The menu, the choice of level, the first briefing and the opening of mission 1 were pictured in the exported game. The other pictures come from the same commit run in Godot with a script of my own.
The endings were opened directly for their pictures.

## The pull request
- **Beam:** a beam aimed at a fighter now harms that fighter only, spread over the time it burns, and only if its aim error is under 1.9, the reach shells already had. Sound.
- **Tests and limits:** nothing was removed or loosened. The changed lines in tests are additions, one `await`, and a balance table moved into a function of its own. The old golden line is untouched.
- **Campaign saves:** read path by path. The cases tried were put aside, asked about or refused as described. One rare hole is left (P6).

## Findings
| | Grade | Finding | Where |
|---|---|---|---|
| P1 | Blocks 1.0 | No person has played it, no speed was measured on a graphics card, nobody has listened to it or used a real gamepad, and nobody here has seen the download run on Windows. Ten boxes of `CHECKLIST.md` are open, mostly for this | `docs/CHECKLIST.md` |
| P2 | Blocks 1.0, small | The game still calls itself 0.9.0-beta.1 and the notes say "Unreleased" | Main menu, Credits, `CHANGELOG.md` |
| P3 | Should fix | **Opening an older Conquest save replaces the war in progress without a word.** Tried: the game's own save stood at 17:37, an older save from 13:37 was opened from the Conquest page, no question came, and the game's save then stood at 13:38. The later one is left only as a backup file that the game does not offer. From inside a war the question says the war in hand "is left where its last save was", which stops being true at the next automatic save. Older than this PR, which mends the same thing for campaigns only | `war/sheets.gd` `loads`, `war_game.gd` `load_from` |
| P4 | Should fix | **Ember can win every battle and never finish.** Seed 3: from about 15 minutes to the end of that run at 50, the player's yard has no walls, one corvette waits beside it, and Ember's haulers carry stock and never come to take it. In the 90-minute run Ember won all 59 battles. Older than this PR | Conquest, strategic computer |
| P5 | Should fix | Credits name nobody as the maker of the game | Credits |
| P6 | Minor | `_put_aside` trusts a file because it exists. With a damaged file under that name the old save opened and the later campaign was not kept. It takes a damaged file and the very same campaign twice | `war_game.gd` `_put_aside` |
| P7 | Minor | "This one is put away for good" means deleted, while "put aside" elsewhere means kept | New campaign question |
| P8 | Minor | In the first lesson the panel says "Next: small ammo store" while the note says to slide the store that is there. Once it is done, a second note repeats the lesson, lies over the deck, and stays on the Outside page | Drawing board, mission 1 |
| P9 | Minor | The "Sending a squad" note lies against the edge of the screen and touches the talk panel | Map, mission 1 and Conquest |
| P10 | Minor | Room labels of a wrecked ship pile up and hide the rooms | See inside, after a loss |
| P11 | Minor | The last view after a defeat can be mostly the engines of an enemy cruiser, cut by the edge | Aftermath |
| P12 | Minor | The plume of the ship on show runs behind the cards | Your designs |
| P13 | Minor | A slider at 100% stops short of its end | Settings, Sharpness and Shaking |
| P14 | Minor | Some pairings are still far from even, and `BALANCE.md` says so: Dart rails 92% and Bastion rails 82% against their sisters | `docs/BALANCE.md` |

## Beside the thirteen concept pictures
Every scene is there and can be recognised, and no placeholder was seen. Outside, stack, edit, part sizes, computers, map, home and breach are close.
Weaker: **hero** is seen from behind the ships and loses the two lines facing each other; **duel** has no broadside along the length of the hulls; **raid** shows the approach, not bombs going off; hulls are taller and shorter than the long ships of the concept.

## Not checked
Motion, sound, frame rate, Windows, gamepads, file dialogs, a long session, a full disk, a person's first three minutes, and the checks on GitHub. Challenges, skirmish, test range and duel were played only by the self-test; I looked at their opening screens. A beta save with a battle waiting was not made by hand.
