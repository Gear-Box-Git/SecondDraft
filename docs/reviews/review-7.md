# Review 7: pull request 5, and is anything left before 1.0?

Reviewed at `824013e` against `origin/main` by somebody who wrote none of it. Only this file was added.

## Verdict
1. **Merge: yes**, once its own checks on GitHub are green (not looked at here). Nothing found blocks it.
2. **Call it 1.0, software side: nearly.** No fault was found that stops a game or loses one. Mend A1 and A2 and change the words in A3 first. What only a person or real hardware can tell is left aside, and is still open.

## What was run (Linux, no graphics card, software Vulkan)
| | Result |
|---|---|
| `tools/export.sh linux` | Builds; the exported game was used for every picture below unless noted |
| `SMOKE=saves,access,hulls` | 1,115 checks, 0 failed |
| `tools/flashes.sh` | Its own six checks pass: worst third 73% to 15%, and 30% to 8%. The run ended with failures of my own making (a bad `KEEP` folder) |
| Own core tests, in a copy | See Missions |
| Own Godot scripts, in a copy, also against `origin/main` | See Hulls, A5 |
| The five changed missions played through the screens at Foreman, seeds 3 and 11, headless | 10 of 10 won, 10 to 46 minutes of map time |
| Twelve challenges played to their result in the exported game at 1920x1080 | 11 gold, 1 lost on purpose |

The full suites were not repeated.

## Hulls
- All mounts of all twelve hulls: the drawing board finds the right one when clicked where it is drawn.
- Rooms: 1,811 looked at, on all twelve hulls. Each has plating on all six sides.
- Holes: 1,202 breaches, compared with `origin/main`. The median distance from the plating to the middle of a hole is 0.13 to 0.73 by hull (0.11 to 0.73 before). Holes further from the plating than their own size, so hardly seen: 241, against 214 before. Worst change: the Lark, 34 of 113 against 14. See A6.
- Both liveries use the same model. Turrets, racks, emitters, shields, the dock and the ships on the map sat right in the pictures. An Ember ship in a dock was not pictured.

## Missions
- **Nobody at the controls**, 90 minutes, Apprentice and Foreman, both answers, 3 seeds (60 plays): none won. Dust Rules is lost at 7 to 8 minutes, Short Commons sometimes at Foreman, the rest go on.
- **A mission that is over stays as it was**: same result and no new lines ten minutes later, in all 60.
- **All ships taken away at 21:40**, then the computer plays on (12 plays at Foreman): 11 won, 1 lost. None stuck.
- **The five beta saves, played to the end:** all won, by their own script.
- Wording: true and clear where tried, except A2.

## Save change
Sound. A damaged last save is refused before anything is asked, and the war in hand goes on. Two fleets kept in one second get different names; keeping one under its own name still replaces it.

## "Less flashing"
- **The limit is right.** A quarter of a window a third of the picture each way, and more than three flashes in a second, is what WCAG 2.3.1 says. Changing a guess for the published figure was not a weakening, and `DECISIONS.md` tells of it.
- **The setting works.** It is plainly calmer to look at, and passes at 2x and 4x speed too (19% and 11%).
- **The measurement says less than the checklist does**, see A4.

## Tests and limits
No check was removed or loosened. The changed lines in tests are additions: window sizes, groups, and longer lists.

## Findings
| | Grade | Finding | Where |
|---|---|---|---|
| A1 | Should fix, before 1.0 | **The list of squads runs off the picture late in The Crucible.** At 1920x1080 and usual text the sixth squad is cut by the lower edge. At 140% text three of six can be read whole, the fourth is cut and two are out of the picture. The sixth here is "Goods entrance", the Mule sent to end the mission. The list does not scroll. The new squads and jobs of this pull request make it more common. They can still be reached with Right or on the map | War map, `game/screens/war/hud.gd` |
| A2 | Should fix | **Short Commons can say what is not so.** Fill Bell Yard after 30:00 and Sefa says "Five minutes" and the clock is set to 5:00, but the fleet still comes at 35:00 (tried at 34:40: 18 s later). Fill it after 35:00, with the fleet there already, and the same line and clock appear. The core test tries an early fill only. The computer never filled it that late (90 plays, latest 24:44); a slow person may | `data/missions/11_short_commons.json`, `full` and `fleet` |
| A3 | Should fix, at the release | The game calls itself 0.9.0-beta.2; "How to play" says "This is a beta" and "from this beta"; the README says "In beta"; the changelog says "Unreleased". Credits still name nobody as the maker (P5 of review 5) | Menu, Credits, `docs/PLAYING.md`, `README.md` |
| A4 | Should fix, words only | **The checklist line on flashing leaves out two things.** Light and dark from moving ships is taken off before counting. Counted as the picture is, the two scenes come to 51% and 30% with the setting on, both over 25%; most of that is ships moving, not flashes. And the two scenes are both in burning dust: a ship lost close by in an ice battle comes to 76% with the setting on, by the test's own way of counting (99% with it off). Part of that is smoke over bright plating that moves, which the subtraction does not cancel. Red flashes, which WCAG treats apart, are not measured. Do not set the figures beside "WCAG allows 25%" as if the game met it | `docs/CHECKLIST.md`, `game/tests/flashes.gd` |
| A5 | Minor, new here | A button pressed and let go within one frame stays 3.5% small. On `origin/main` it springs back. A tap on a touchpad may do it | `game/ui/ui.gd` `alive` |
| A6 | Minor | About a fifth of holes open too deep to show well, more on the Lark than before | `ship_body.gd` `_tear` |
| A7 | Minor | "Nothing here has to change. Try it against something bigger." has a button "Try it on ..." that fights the same battle again "with your change" | Battle result, What to change |
| A8 | Minor | After a loss "Spend no more than 7,900 scrap" is crossed out although 1,146 was spent | Challenge result |
| A9 | Minor | A ship can be cut by the edge in the first view of a battle | Paper Planes |
| A10 | Minor | `access.gd.uid` and `flashes.gd.uid` are not in the repository, so every import leaves them behind as new files | `game/tests/` |

The box for text scaling is ticked. Its tests cover the smaller modes at the largest text, not a full war map (A1).

## Beside the concept pictures
Hulls are now long and low, and hero, duel, fleet, raid and breach are much nearer than in review 5: the two lines face each other and the raid shows hits on the base. Still different: Halyard's tracers look cream more than blue-white, and a hit on a shield can wash out half a ship.

## Seen in the exported game
Challenges: Knock First (base), Somebody Behind You and After You (ambush, either way), Paper Planes (carrier), Heavy Weather (giant), Low Ceiling (rocks), Long Arm (missiles), No Shells (beams), Four of a Kind (one drawing), Big and Slow (bombers), The Attic (wrecks), The Night Bell (foundry, lost). "See the battle again" came back to the same result. The winning fleets were found by a program, and the shelves opened by hand.
Late moments of Marked Drawings, Short Commons and The Crucible, opened from saves. Both endings (opened directly, two lines each), Credits, Comfort settings, Workshop, the campaign page. "How to play" is a text file only and was read in part.

## Not checked
Motion, sound, frame rate, Windows, a real gamepad, a long session, the checks on GitHub, a person playing. Cold Store, the ice challenge, was not played. The Foreman's and Dust Rules' new lines were not pictured, because both missions were won before most of them. The balance and playthrough tables were read, not made again.
