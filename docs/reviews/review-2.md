# Review 2: played as a newcomer, a veteran and an art director

Covers battle, test range, skirmish, challenges, duel, workshop, designer, menus and settings on `wip/modes`.
Other screens were looked at, and their faults are listed for their owners.

**How:** scripted mouse, keyboard and gamepad steps, and pictures in four rounds (before, then after each round of fixes).
The automatic camera was sampled every 6 s through four battles, 32 pictures in the last round.
**Not covered:** everything was drawn in software from still frames. Motion, frame rate on a real graphics card, sound timing by ear, real gamepads and the native file dialog were not tried.

## Fixed

| | Weight | Seen as | Fault | Now |
|---|---|---|---|---|
| F1 | High | Art | Shots looked like fat glowing bars. A least-width rule in the shader never worked, and nothing limited the greatest width | Thin dashed bursts and a slim beam ([hero](../evidence/hero.jpg)) |
| F2 | High | Art | Dust battles were orange everywhere, so Halyard's cold side was lost | Black space on Halyard's side blends into burning dust on Ember's, also when Ember is on the left ([fleet](../evidence/fleet.jpg), [duel](../evidence/duel.jpg)) |
| F3 | High | Art | The camera sat inside a bystander or behind a rock | Shots are checked for things in the way. In the last round one of 32 still has a rock over part of the fight (see O1) |
| F4 | High | Newcomer | Nothing said who was winning | A bar and plain words under the clock: "Even", "You are ahead", "You are well behind" |
| F5 | High | Newcomer | Two ships could both be "Umbrella" | The second becomes "Umbrella II", on tags and in the story |
| F6 | High | Newcomer | Names floated far from their ship, and could sit on the wrong one | Names sit on the plating, larger, and hide behind nearer ships and panels |
| F7 | High | Art | A white ball with a black dot appeared near wrecks | Torn plates use a plain material. Gone in the three pictures where it was seen |
| F8 | High | Newcomer | Orders sheet: the buttons that finish it were cut off at 900 high and on ultrawide | They stay under the scrolling part |
| F9 | High | Newcomer | Main menu needed scrolling, and Workshop was out of sight | All modes fit, also at 1280x800 with 160% text. Campaign is marked as the place to start |
| F10 | High | Newcomer | The first designer note spoke of something other than the job in hand | The note says what to move and where |
| F11 | Medium | Newcomer | Pressing "Next" showed a place but a second press did nothing | A second press puts the part down. This alone drew a whole destroyer that was ready to build |
| F12 | Medium | Veteran | A refit counted parts already aboard ("19 parts to make for 966 scrap") | "Refit: nothing to make" |
| F13 | Medium | Veteran | Drawing a fleet for a small budget left much of it unspent (706 of 1,200) | Topped up with small ships |
| F14 | Medium | Veteran | A raid called one side ahead before a shot was fired | Each side is measured against what it began with |
| F15 | Medium | Newcomer | After a defeat, the advice was not the first thing shown | "What to change" opens first |
| F16 | Medium | Art | Small, medium and large parts had pictures of one size | Drawn to scale on the shelf |
| F17 | Medium | Art | Giant and wreckfield skies washed out the ships | Darker and lower |
| F18 | Medium | Newcomer | Workshop and "Your designs" opened on empty space | A button to the drawing board; the yard's ships are shown first |
| F19 | Low | Art | Key hints could not be read over a white hull | Dark edge round the letters (one small change in `game/app/app.gd`) |
| F20 | Low | Newcomer | Arrows for ships out of view covered the first letter of the name | Name stands clear of the arrow |
| F21 | Low | Newcomer | Page Up went to the next challenge | Page Down does |
| F22 | Low | Newcomer | Workshop words ran off the picture at 160% | They wrap |

## Open

| | Weight | Finding | Evidence | Owner |
|---|---|---|---|---|
| O1 | Medium | A rock can still cover part of the fight for a moment | Dust, four against four, 0:09 | Battle screen |
| O2 | High | The concept's best moment, "Main computer hit, aim 85% down to 40%", did not come up once | 0 in 28 battles of two against two with yard designs. Ships are lost first: 54 "lost" moments | Battle rules, balance |
| O3 | Medium | Ships are drawn larger than the rules think, so in close fights they pass through each other | Close pictures of crowded fights | Battle rules, models |
| O4 | Medium | "Power ran short: repair drones off" is often picked as the first key moment. It is dull and hides the turning point | 15 in the same 28 battles | Battle rules (`tell.rs`) |
| O5 | Medium | The war can give two ships the same name. Only the battle screen tells them apart | `core/src/war/mod.rs`, naming of mission ships | War |
| O6 | Medium | War map: the first hint covers the Slip Nine tag, and time and scrap run on while it is being read | First mission | War screens |
| O7 | Medium | Base screen: the "Building" note covers the base the player has just opened | Base opened for the first time | War screens |
| O8 | Low | War map: tags pile up over a base with several squads | Kiln, 3 minutes in | War screens |
| O9 | Low | Conquest setup: Halyard and Ember stand one above the other instead of side by side, and the small map covers part of the ship | 1600x900 | Conquest screen |
| O10 | Low | Words: "Hull gave way after hull holed"; "right" and "starboard" used for one thing; "Finish with 50% of your hulls whole" for a single ship | Aftermath, challenge 1 | Battle rules, war rules |
| O11 | Low | Designer at 160% text: a passing notice touches the title. "Shots last: no limit" on a ship with no guns | 1280x800 | Designer |
| O12 | Low | The hull paint can give a broken colour on very small plates. Battle now avoids it, but other uses of the shader might not. The bad value is in `ALBEDO`; the exact cause was not found, and it may only happen when drawn in software | Swapping that one line cured it | Hull shader |
| O13 | Low | Tests end with "resources still in use" warnings | `SMOKE=modes` | Shell |

## Against the concept
Close: hero, fleet, duel, outside, stack, home. The cold-to-burning sky, thin tracers and quiet panels now match.
Further off:
- **breach** shows torn plating and a named cause, but not the computer glowing in the hole, because of O2.
- **raid** has a small base. The concept has a skyline behind a long rock, with bombers close over it.
- **edit** and **stack** have shorter, fuller decks than the concept, so single parts are harder to pick out.

## Pictures
All 1600x900, straight from the game: [hero](../evidence/hero.jpg), [fleet](../evidence/fleet.jpg), [breach](../evidence/breach.jpg), [raid](../evidence/raid.jpg), [duel](../evidence/duel.jpg), [outside](../evidence/outside.jpg), [stack](../evidence/stack.jpg), [edit](../evidence/edit.jpg), [cores](../evidence/cores.jpg), [home](../evidence/home.jpg).
The hero picture has the battle panels switched off for the shot, as the concept does. The others are as a player sees them.
