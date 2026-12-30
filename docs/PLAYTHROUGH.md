# Playthrough
A scripted player (`game/tests/player.gd`) plays through the screens, headless. It reads only the map screen's own view and gives only commands the buttons give: it drafts with the yard's drawings and auto-fill, builds, salvages, captures, hauls, and answers the story's questions. Every battle is settled with "Just tell me how it ends".

Run it again: `tools/play.sh campaign --fresh`, `tools/play.sh conquest`, `MISSION=kiln tools/play.sh mission`. Options are at the top of `tools/play.sh`. A campaign can be played in stretches (`COUNT=3`): the next run goes on from the game's own saves.

- Map time is time on the map. It leaves out drawing, pauses, talk and watching battles, so it says nothing about how long a person takes. **No person has timed or played this.**
- Two runs with the same seed differ a little, because orders land on slightly different moments. Read these as samples.

## The campaign at four settings
Eighteen whole campaigns, seeds 3 to 8, all played after the last pushes were put into the missions (see `DECISIONS.md`). Even seeds share the cores and end in **The Open Yard**; odd seeds take them and end in **New Owners**. All eighteen finished. Figures are for one campaign on average.

| Setting | Campaigns | Tries | Ships lost | Ships beaten | Map time | Battles | Redrafts |
|---|---|---|---|---|---|---|---|
| Apprentice | 4 of 4 finished | no mission lost | 39 | 117 | 153 min | 76 | 4 |
| Journeyman | 6 of 6 finished | no mission lost | 58 | 141 | 151 min | 82 | 7 |
| Master | 4 of 4 finished | 2 missions lost and played again | 72 | 154 | 156 min | 95 | 8 |
| Foreman | 4 of 4 finished | 3 missions lost and played again | 108 | 187 | 206 min | 109 | 13 |

Ship losses rise at every step. Missions lost hardly separate the settings for this player: there are too few of them, and it redrafts a battle that goes badly.

The computer's own Journeyman player takes no redrafts, so it shows the settings better. It played whole campaigns on seeds nobody had looked at while the missions were changed (`sdsim war levels --n 96 --seed 1001`): every mission 96 times at each setting, half with each answer. "Before" is the beta's missions with the same seeds.

| Setting | Won at the first try, before | now | Tries a mission | Ships lost a mission | Battles | Map time | Plays over an hour, before | now |
|---|---|---|---|---|---|---|---|---|
| Apprentice | 99% | 100% | 1.00 | 3.6 | 6.9 | 10.6 min | 1 | 0 |
| Journeyman | 96% | 98% | 1.02 | 6.6 | 8.9 | 13.2 min | 15 | 1 |
| Master | 94% | 98% | 1.03 | 7.8 | 9.5 | 13.8 min | 24 | 1 |
| Foreman | 89% | 96% | 1.05 | 10.5 | 11.1 | 15.6 min | 53 | 4 |

The hardest missions, won at the first try, before and now:

| Setting | Dust Rules | Dead Weight | The Foreman | Short Commons | The Crucible |
|---|---|---|---|---|---|
| Apprentice | 100%, 100% | 96%, 99% | 100%, 100% | 100%, 100% | 99%, 98% |
| Journeyman | 95%, 99% | 92%, 93% | 89%, 100% | 100%, 96% | 90%, 98% |
| Master | 92%, 99% | 84%, 91% | 75%, 92% | 97%, 98% | 79%, 97% |
| Foreman | 76%, 96% | 65%, 91% | 68%, 90% | 90%, 84% | 67%, 98% |

With 96 plays a figure near 90% may be 6 points out either way. Short Commons at Foreman was once given as 67%, from 12 plays. Over all 144 plays, the 48 used for tuning among them, it was 86% before and is 85% now, so it has not become easier or harder; it only ends sooner.

What changes between settings is in `core/src/war/level.rs`: how many ships a squad brings, how worn they are, how soon it comes, how well it answers what you flew last, and your own opening stock. A ship is the same ship at every setting.

## What ran short
How often the scripted player wanted something and the base could not give it, and for how long in all, by mission.

| Setting | Fuel | Ammo | Scrap for mending | Scrap for a ship |
|---|---|---|---|---|
| Apprentice | 33% of missions, 49 s | 19% of missions, 7 s | 6% of missions, 0 s | 100% of missions, 291 s |
| Journeyman | 29% of missions, 28 s | 36% of missions, 21 s | 1% of missions, 0 s | 100% of missions, 309 s |
| Master | 34% of missions, 39 s | 30% of missions, 22 s | 2% of missions, 0 s | 100% of missions, 316 s |
| Foreman | 35% of missions, 30 s | 43% of missions, 50 s | 12% of missions, 4 s | 100% of missions, 418 s |

Scrap is what one chooses with: nearly every mission has five to seven minutes in which the next ship is wanted and not yet paid for. Fuel and ammo hold up a sortie in about a fifth to two fifths of missions, for under two minutes in all. No wait was endless: a nearly dry base pumps three times as fast.

## How long a person might take
**An estimate. No person has timed it.** Map time and battles were measured (Journeyman, six campaigns). The rest is assumed:

- low: map time x 1.4 for pauses, 1.3 minutes a battle (some skipped), half the drawing time, 4 minutes of talk and base work;
- likely: map time x 1.6, 1.8 minutes a battle (40 seconds of battle, the contact card, the report, a look back), 12 minutes of drawing, 7 of talk and base work;
- high: map time x 2, 2.5 minutes a battle, 18 minutes of drawing, 12 of talk and base work.

Ships lost are at Apprentice / Journeyman / Master / Foreman.

| Mission | Map min | Battles | Ships lost | Person, low | Person, likely | Person, high |
|---|---|---|---|---|---|---|
| Clocking Off | 2 | 2 | 0 / 0 / 0 / 0 | 14 | 21 | 32 |
| Slip Four | 8 | 3 | 0 / 1 / 4 / 3 | 25 | 37 | 54 |
| Finders | 14 | 3 | 3 / 3 / 2 / 6 | 33 | 46 | 64 |
| Kiln | 8 | 5 | 4 / 4 / 7 / 10 | 28 | 41 | 59 |
| Dust Rules | 14 | 4 | 2 / 3 / 3 / 4 | 33 | 46 | 65 |
| Dead Weight | 11 | 6 | 2 / 3 / 2 / 4 | 34 | 49 | 68 |
| Marked Drawings | 14 | 8 | 4 / 8 / 4 / 10 | 39 | 55 | 77 |
| Two Kettles | 17 | 6 | 4 / 4 / 6 / 7 | 42 | 58 | 81 |
| The Foreman | 8 | 8 | 2 / 4 / 19 / 24 | 32 | 47 | 67 |
| The Night Shift | 9 | 6 | 2 / 4 / 4 / 9 | 30 | 44 | 62 |
| Short Commons | 23 | 10 | 4 / 4 / 5 / 14 | 55 | 74 | 102 |
| The Crucible | 21 | 21 | 13 / 19 / 15 / 17 | 71 | 97 | 134 |
| **All** | 151 | 82 | | **7.3 h** | **10.3 h** | **14.4 h** |

The target is 10 to 15 hours. The likely figure is only just inside it; somebody who skips battles and keeps the yard's drawings will be done sooner. The Crucible is by far the longest. Clocking Off is short on purpose.

## Tanker Six
It can be caught. A core test sends a Lark squad after it from Slip Four and from beside Kiln, at all four settings, with Kiln's guard taken away. In whole campaigns the scripted player caught it in 3 of 18.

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
- **Short Commons** opened with a battle at 0:29, and its last fleet came 100 seconds after the stores were full. The garrison stays home now, and the fleet takes 300 seconds, with a clock on the screen.
- **Dead Weight** was lost most often of all (nine times in five campaigns). Its bombers are more worn. Redrafting the battle that loses Patience does the rest.
- **A mission's own escort** ran out of fuel and crawled. It now goes home to refuel.
- **Finders** ran for an hour and a half when the last wreck was contested. The race for it now ends by itself after eight minutes.
- **Marked Drawings** took 89 minutes in one Journeyman campaign: the player kept sending single ships at the yard. There is now a last push, with four ships on loan, when it drags on. The same seed then took 29 minutes; that first run is not in the tables.
- **Missions that never ended.** In the beta 93 of 4,608 plays by the computer took over an hour, 83 of them in The Crucible. Now it is 6. What was wrong, and what each mission does about it, is in `DECISIONS.md`.
- **Marked Drawings** took 61 minutes in the Journeyman campaign with seed 5. The same campaign now takes 28 minutes over it. The longest of the eighteen is 37 minutes, at Foreman.

## What is still soft
- Six plays of 4,608 still took over an hour: three in The Crucible, one each in Marked Drawings, The Foreman and Short Commons. Two of the six had not ended after 90 minutes. In the one looked at (Marked Drawings, Journeyman) the door of the Assay Yard stood open, but the computer's player kept sending out single corvettes against the last four ships. A person who waits for a whole squad can end it.
- The Foreman is much the dearest mission from Master up: about 20 ships, and all but one of the five missions that the scripted player lost there.
- Short Commons is the mission most often lost at Foreman, 84% at the first try.
- In Conquest the settings change only the other side's stock and planning, and the scripted player won the four wars above, played with rules version 1. Over more maps it does lose: with rules version 2 it won 5 of 12 (see `BALANCE.md`).
- Losses jump most between Journeyman and Apprentice, and between Foreman and Master. Journeyman and Master lie closer together.
