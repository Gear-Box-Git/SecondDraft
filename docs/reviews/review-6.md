# Review 6: pull request 4, and may 0.9.0-beta.2 be published?

Reviewed at `81c5e65` against `origin/main` (`1e3d93b`) by somebody who wrote none of it. Only this file was added.

## Verdict
1. **Merge: yes**, once its own checks on GitHub are green (not looked at here).
2. **Publish as the pre-release 0.9.0-beta.2: yes**, after the merge, once C1 has been looked up. Nothing found blocks it. Read W1 before running a failed release again.

## What was run (Linux, no graphics card, at most two heavy processes)
| | Result |
|---|---|
| `cargo test --release -p sd_core war::` | 82 passed, 0 failed, 1 ignored |
| `SMOKE=saves,war_conquest,battle_screen,battle_views,battle_after,battle_withdraw,battle_practice,modes` | 2,503 checks, 0 failed |
| Own script against the saves, in a copy of the game | See below |
| Own program: 80 wars on seeds 9001 and up, 16 on 9101 and up; the same seeds on `origin/main`, except four large ones at Foreman that ran out of time there | See below |
| Own script: the camera in 38 odd and random battles | See below |
| The publish step with a stand-in for `gh`; `actionlint` on both workflows | See below; `actionlint` clean |

The full suites were not repeated.

## Saves
- **P3 is mended.** Game's own save at 4:40, slot at 0:40, slot opened from the Conquest page: it asks and names the war at 4:40, and that war is then under Load. The disk follows to 0:40.
- The same two wars swapped to and fro six times: always one in use and one put aside, nothing lost and nothing doubled. The same slot twice puts nothing more aside.
- A damaged aside does not open and leaves the war on the disk untouched, byte for byte.
- An aside is opened but the game's own save cannot be written: the aside stays.
- In a war with a save that cannot be written, Load opens nothing and the war goes on in hand.
- The newest file torn, an older copy sound: the war in hand is put aside, to the second.
- A war with a battle waiting comes back the same, battle and all.
- One hole is left: S1.

## Conquest computer
- It is handed only a `View` and answers only with commands. No timer or gift was found in the change.
- **Deterministic:** one war in each of the 10 groups was played twice, and once more with a save and load every five minutes. All ended exactly alike.
- **Ends (135 minutes of map time):** with nobody at the controls 40 of 40; on `origin/main` 27 of 40. Computer against computer, small: 32 of 32 on both. Large: 21 of 24. The 16 large ones on seeds 9101 and up: 15, against 8 before.
- **Not stranded:** the longest time a squad stood still away from a dock was 171 s, with fuel for the way. The longest crawl on empty tanks was 656 s, once, on a large map; other groups on large maps had up to 449 s, and up to 547 s before. Empty squads go on crawling: 77 s at most without moving.
- **Speed:** a second of map time costs 0.2 to 2.7 ms on average; 10 ms on large maps at Foreman, with both sides played by the computer. Worst single step 90 ms, on a shared machine.

## Battle camera
Looked at four times a second, then backwards, then steered by hand: one ship alone, six against one, haulers, carriers, ambushes, raids with no defenders, with no guns and by nobody, squads called home at 0, 1 and 20 s, and 14 random battles. No crash; no broken numbers; backwards gave the same view every time. No empty picture while a ship was there, except for under 2 s when both sides leave at 1 s, and one quarter second when both leave at 0 s. In 5 of the 38 a ship is cut by the edge behind the result.
A battle with no ships at all opens, and taking the camera by hand then writes an error to the log. The fleet pages were not seen to offer such a battle.

## Release workflow
- Tag alone: creates the release with both files. Release made by hand: adds the files, title and notes. `0.9.0-beta.2` gets `--prerelease`, `1.0.0` gets `--prerelease=false`, both ways.
- A tag that differs from the version is refused, and so are two tags with shell commands in them, which were not run. A commit that is not on main is refused.
- Only the publish job may write. Tag and version reach the shell as quoted variables. Actions are pinned.
- **Cannot be proven without running it:** that the tag made on GitHub's page starts it, that the token may write under this repository's settings, that settings such as immutable releases do not refuse files added later, and the Windows jobs.

## Findings
| | Grade | Finding | Where |
|---|---|---|---|
| S1 | Should fix | **A war in hand can still be lost if every copy of its own save is damaged.** Tried: a war at 5:32, both copies damaged, that save opened from inside. The question said "This save is the war in hand, just as it is now." The save did not open, the war in hand was gone and nothing was put aside. In a mission the question does say that what came after is lost, but nothing opens and the mission is gone. Try the save out before letting go of the war. Rare: it needs a damaged disk | `game/screens/war/war_game.gd` `_other_war`, `leave_hand`; `sheets.gd` `open_save` |
| W1 | Should fix | **A release that failed half way cannot be run again.** `gh release upload` has no `--clobber`, so a second run stops at files that are there already, and a release whose last step failed keeps its old title, notes and pre-release mark. Until then: delete the two files by hand | `.github/workflows/release.yml` |
| C1 | Check first | "The first beta on GitHub. Beta 1 was only handed round as a zip": this copy of the repository has a tag `v0.9.0-beta.1`, on the merge of pull request 2. If a release was published from it, the line is untrue. Not looked up | `CHANGELOG.md` |
| M1 | Minor | Two fleets put on the shelf together can get the same name, and one is lost: 5 times in 20,000. "Take it there" does just that. Drawings are guarded against it | `game/screens/fleet/fleet_ships.gd` `keep` |
| M2 | Minor | A release saved as a draft would be filled in and stay a draft, with the run green (read, not tried) | `release.yml` |
| M3 | Minor | A release made by hand is public without files until the checks pass, and stays so if they fail. The README says the first half. Tick "pre-release" by hand | `README.md` |
| M4 | Minor | Wars put aside pile up; Load has no way to delete one | `sheets.gd` `loads` |

## Changelog, tests and limits
Apart from C1, what was tried bears the changelog out; S1 is the exception to "puts the war in progress aside". No test was removed and no check or time limit loosened: the changed lines in tests are additions and a longer list of files to clean up.

## Not checked
The checks on GitHub, among them the claim in `CHECKLIST.md` that the golden battles passed on Windows. Windows itself, a real graphics card, sound, motion, a truly full disk, and a person playing. The new pictures, the balance tables and the first-lesson changes were not gone through one by one.
