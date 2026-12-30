# Playthrough
A scripted player (`game/tests/player.gd`) plays through the screens, headless. It reads only the map screen's own view and gives only commands the buttons give: it drafts with the yard's drawings and auto-fill, builds, salvages, captures, hauls, and answers the story's questions. Every battle is settled with "Just tell me how it ends".

Run it again: `tools/play.sh campaign --fresh`, `tools/play.sh conquest`, `MISSION=kiln tools/play.sh mission`. Options are at the top of `tools/play.sh`. A campaign can be played in stretches (`COUNT=3`): the next run goes on from the game's own saves.

- Map time is time on the map. It leaves out drawing, pauses, talk and watching battles, so it says nothing about how long a person takes. **No person has timed or played this.**
- Two runs with the same seed differ a little, because orders land on slightly different moments. Read these as samples.

## The campaign at four settings
Eighteen whole campaigns, seeds 3 to 8. Even seeds share the cores and end in **The Open Yard**; odd seeds take them and end in **New Owners**. All eighteen finished. Figures are for one campaign on average. The last push in Marked Drawings (below) was added after all but three of these were played, and after the table that follows.

| Setting | Campaigns | Tries | Ships lost | Ships beaten | Map time | Battles | Redrafts |
|---|---|---|---|---|---|---|---|
| Apprentice | 4 of 4 finished | 3 missions lost and played again | 44 | 124 | 157 min | 89 | 5 |
| Journeyman | 6 of 6 finished | 5 missions lost and played again | 54 | 154 | 160 min | 96 | 6 |
| Master | 4 of 4 finished | 2 missions lost and played again | 60 | 155 | 153 min | 99 | 8 |
| Foreman | 4 of 4 finished | 4 missions lost and played again | 111 | 224 | 224 min | 145 | 13 |

Ship losses rise at every step. Missions lost do not separate the settings for this player: there are too few of them, and it redrafts a battle that goes badly.

The computer's own Journeyman player (`sdsim war levels --n 12`) takes no redrafts, so it shows the settings better. It played each mission twelve times at each setting:

| Setting | Won at the first try | Tries a mission | Ships lost a mission | Battles | Waits for fuel / ammo / scrap for a ship | Short Commons | The Crucible |
|---|---|---|---|---|---|---|---|
| Apprentice | 99% | 1.01 | 3.6 | 7.4 | 6 / 24 / 249 s | 100%, 1.00 | 100%, 1.00 |
| Journeyman | 94% | 1.07 | 7.5 | 10.5 | 18 / 33 / 399 s | 100%, 1.00 | 75%, 1.42 |
| Master | 95% | 1.10 | 9.8 | 11.9 | 11 / 32 / 487 s | 100%, 1.00 | 92%, 1.08 |
| Foreman | 88% | 1.19 | 13.1 | 14.2 | 26 / 38 / 629 s | 67%, 1.33 | 75%, 1.42 |

This table was measured again after the strategic computer learned to finish wars. The tables of the eighteen campaigns were not. The last two columns are wins at the first try, and tries needed. What changes between settings is in `core/src/war/level.rs`: how many ships a squad brings, how worn they are, how soon it comes, how well it answers what you flew last, and your own opening stock. A ship is the same ship at every setting.

## What ran short
How often the scripted player wanted something and the base could not give it, and for how long in all, by mission.

| Setting | Fuel | Ammo | Scrap for mending | Scrap for a ship |
|---|---|---|---|---|
| Apprentice | 29% of missions, 30 s | 27% of missions, 21 s | 8% of missions, 2 s | 100% of missions, 305 s |
| Journeyman | 34% of missions, 39 s | 43% of missions, 35 s | 4% of missions, 0 s | 100% of missions, 322 s |
| Master | 34% of missions, 28 s | 40% of missions, 30 s | 2% of missions, 0 s | 100% of missions, 328 s |
| Foreman | 46% of missions, 36 s | 48% of missions, 78 s | 13% of missions, 3 s | 100% of missions, 454 s |

Scrap is what one chooses with: nearly every mission has five minutes in which the next ship is wanted and not yet paid for. Fuel and ammo hold up a sortie in about a third to a half of missions, for under two minutes in all. No wait was endless: a nearly dry base pumps three times as fast.

## How long a person might take
**An estimate. No person has timed it.** Map time and battles were measured (Journeyman, six campaigns). The rest is assumed:

- low: map time x 1.4 for pauses, 1.3 minutes a battle (some skipped), half the drawing time, 4 minutes of talk and base work;
- likely: map time x 1.6, 1.8 minutes a battle (40 seconds of battle, the contact card, the report, a look back), 12 minutes of drawing, 7 of talk and base work;
- high: map time x 2, 2.5 minutes a battle, 18 minutes of drawing, 12 of talk and base work.

Ships lost are at Apprentice / Journeyman / Master / Foreman.

| Mission | Map min | Battles | Ships lost | Person, low | Person, likely | Person, high |
|---|---|---|---|---|---|---|
| Clocking Off | 2 | 2 | 0 / 0 / 0 / 0 | 13 | 20 | 31 |
| Slip Four | 9 | 3 | 0 / 1 / 2 / 2 | 26 | 38 | 55 |
| Finders | 13 | 3 | 2 / 3 / 4 / 4 | 31 | 44 | 62 |
| Kiln | 8 | 5 | 3 / 3 / 8 / 12 | 28 | 41 | 59 |
| Dust Rules | 14 | 4 | 3 / 3 / 4 / 6 | 34 | 47 | 66 |
| Dead Weight | 13 | 7 | 2 / 2 / 4 / 4 | 37 | 53 | 74 |
| Marked Drawings | 12 | 7 | 3 / 7 / 4 / 5 | 36 | 51 | 72 |
| Two Kettles | 17 | 6 | 5 / 4 / 6 / 9 | 42 | 58 | 80 |
| The Foreman | 8 | 10 | 2 / 3 / 2 / 7 | 35 | 51 | 72 |
| The Night Shift | 9 | 5 | 2 / 2 / 2 / 8 | 29 | 43 | 61 |
| Short Commons | 25 | 12 | 4 / 6 / 6 / 6 | 60 | 80 | 110 |
| The Crucible | 29 | 32 | 13 / 14 / 13 / 30 | 96 | 129 | 176 |
| **All** | 160 | 96 | | **7.8 h** | **10.9 h** | **15.3 h** |

The target is 10 to 15 hours. The likely figure is inside it, near the lower end; somebody who skips battles and keeps the yard's drawings will be done sooner. The Crucible is by far the longest. Clocking Off is short on purpose.

## Tanker Six
It can be caught. A core test sends a Lark squad after it from Slip Four and from beside Kiln, at all four settings, with Kiln's guard taken away. In whole campaigns the scripted player caught it in 5 of 18.

## Conquest
| Side | Size | Level | Seed | Result | Map time | Battles | Ships lost / beaten | Redrafts |
|---|---|---|---|---|---|---|---|---|
| Halyard | small | Journeyman | 4 | won | 14:34 | 14 | 5 / 13 | 0 |
| Ember | small | Foreman | 4 | won | 14:40 | 13 | 4 / 14 | 0 |
| Ember | medium | Journeyman | 4 | won | 24:34 | 24 | 6 / 18 | 1 |
| Halyard | medium | Apprentice | 4 | won | 27:37 | 28 | 4 / 27 | 0 |

These four were played before the strategic computer learned to finish wars. Since then it took 5 of 12 small wars at Journeyman, seeds 4 to 9 from each side.

Computer against computer, and with nobody at the controls: see `BALANCE.md`.

## What it found, and what was changed
- **A battle that came up while the map was being left** put its card over the next screen, whose buttons then did nothing. Fixed.
- **Clocking Off** could be lost while Stubborn was still far from the hauler. The second patrol now waits for her.
- **Marked Drawings** took from 17 minutes to over an hour: the yard was 400 units from the nearest fuel. There is now a depot halfway, a counter-attack on it, and the yard runs dry in two steps.
- **Short Commons** opened with a battle at 0:29, and its last fleet came 100 seconds after the stores were full. The garrison stays home now, and the fleet takes 210 seconds.
- **Dead Weight** was lost most often of all (nine times in five campaigns). Its bombers are more worn. Redrafting the battle that loses Patience does the rest.
- **A mission's own escort** ran out of fuel and crawled. It now goes home to refuel.
- **Finders** ran for an hour and a half when the last wreck was contested. The race for it now ends by itself after eight minutes.
- **Marked Drawings** took 89 minutes in one Journeyman campaign: the player kept sending single ships at the yard. There is now a last push, with four ships on loan, when it drags on. The same seed then took 29 minutes; that first run is not in the tables.

## What is still soft
- Short Commons and The Crucible are much the hardest. At Foreman the computer's player wins them at the first try in 67% and 75% of plays.
- One of the last two scripted campaigns (seed 5) took 61 minutes and 29 ships over Marked Drawings, in spite of the last push. The other took 8 minutes.
- In Conquest the settings change only the other side's stock and planning, and the scripted player won the four wars above, played with rules version 1. Over more maps it does lose: with rules version 2 it won 5 of 12 (see `BALANCE.md`).
- Losses jump most between Master and Foreman; the first three settings lie closer together.
