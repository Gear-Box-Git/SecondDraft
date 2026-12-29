# Playthrough
A scripted player (`game/tests/player.gd`) plays through the screens, headless. It reads only the map screen's own view and gives only commands the buttons give: it drafts with the yard's drawings and auto-fill, builds, salvages, captures, hauls, and answers the story's questions. Every battle is settled with "Just tell me how it ends".

Run it again: `tools/play.sh campaign --fresh`, `tools/play.sh conquest`, `MISSION=kiln tools/play.sh mission`. Options are at the top of `tools/play.sh`. A campaign can be played in stretches (`COUNT=3`): the next run goes on from the game's own saves.

- Map time is time on the map. It leaves out drawing, pauses, talk and watching battles, so it says nothing about how long a person takes. **No person has timed or played this.**
- "Least fuel / ammo / scrap" is the lowest total over all bases at any moment.
- Two runs with the same seed differ a little, because orders land on slightly different moments. Read these as samples, one run each.

## Campaign: Journeyman, the first answer to every question (cores shared)
Ends in **The Open Yard**.

| Mission | Map time | Battles (won) | Ships lost / beaten | Least fuel / ammo / scrap | Redrafts | Retries | Optional jobs done |
|---|---|---|---|---|---|---|---|
| Clocking Off | 2:13 | 2 (2) | 0 / 3 | 600 / 2225 / 53 | 0 | 0 | clean |
| Slip Four | 9:21 | 3 (3) | 2 / 8 | 652 / 2134 / 29 | 0 | 0 | barge |
| Finders | 7:37 | 2 (1) | 2 / 4 | 882 / 2292 / 16 | 0 | 0 | print |
| Kiln | 7:32 | 4 (3) | 3 / 12 | 1300 / 3728 / 659 | 0 | 0 |  |
| Dust Rules | 7:32 | 4 (3) | 3 / 12 | 2293 / 6535 / 446 | 0 | 0 | clean |
| Dead Weight | 7:16 | 4 (4) | 1 / 10 | 1375 / 3459 / 265 | 0 | 0 | ferry |
| Marked Drawings | 5:55 | 4 (3) | 4 / 10 | 3892 / 10296 / 1806 | 0 | 0 | evidence |
| Two Kettles | 14:27 | 5 (4) | 1 / 11 | 3151 / 9327 / 470 | 1 | 0 | shelter |
| The Foreman | 6:04 | 9 (8) | 2 / 12 | 1668 / 5132 / 1363 | 0 | 0 | spike |
| The Night Shift | 8:35 | 3 (3) | 3 / 9 | 1045 / 5838 / 1059 | 0 | 0 | lights |
| Short Commons | 17:31 | 8 (4) | 3 / 8 | 5343 / 20000 / 2112 | 1 | 2 | tallow, larder |
| The Crucible | 12:28 | 19 (13) | 12 / 18 | 6519 / 15301 / 2332 | 3 | 0 | bellows, coke |

## Campaign: Journeyman, the second answer to every question (cores taken)
Ends in **New Owners**.

| Mission | Map time | Battles (won) | Ships lost / beaten | Least fuel / ammo / scrap | Redrafts | Retries | Optional jobs done |
|---|---|---|---|---|---|---|---|
| Clocking Off | 2:13 | 2 (2) | 0 / 3 | 600 / 2225 / 53 | 0 | 0 | clean |
| Slip Four | 9:21 | 3 (3) | 2 / 8 | 652 / 2134 / 29 | 0 | 0 | barge |
| Finders | 7:37 | 2 (1) | 2 / 4 | 882 / 2292 / 16 | 0 | 0 | print |
| Kiln | 7:33 | 4 (3) | 5 / 12 | 1300 / 3728 / 1337 | 1 | 0 |  |
| Dust Rules | 7:32 | 3 (3) | 4 / 12 | 2293 / 6535 / 446 | 0 | 0 |  |
| Dead Weight | 7:16 | 4 (4) | 1 / 10 | 1375 / 3951 / 265 | 0 | 0 | ferry |
| Marked Drawings | 25:28 | 8 (3) | 14 / 11 | 3892 / 10296 / 931 | 2 | 0 | evidence |
| Two Kettles | 11:53 | 5 (4) | 3 / 14 | 3151 / 9327 / 847 | 0 | 0 |  |
| The Foreman | 7:39 | 8 (6) | 3 / 13 | 1668 / 5132 / 1368 | 0 | 0 | spike |
| The Night Shift | 8:34 | 4 (4) | 4 / 12 | 924 / 5838 / 1419 | 0 | 0 | lights |
| Short Commons | 11:00 | 6 (5) | 2 / 10 | 3680 / 16973 / 1443 | 1 | 0 | tallow, dark, larder |
| The Crucible | 13:09 | 22 (16) | 9 / 23 | 6500 / 15873 / 1784 | 2 | 0 | bellows, coke, copyroom |

## Campaign: Apprentice, first answers
Ends in **The Open Yard**.

| Mission | Map time | Battles (won) | Ships lost / beaten | Least fuel / ammo / scrap | Redrafts | Retries | Optional jobs done |
|---|---|---|---|---|---|---|---|
| Clocking Off | 2:13 | 2 (2) | 0 / 3 | 600 / 2225 / 53 | 0 | 0 | clean |
| Slip Four | 9:21 | 3 (3) | 2 / 8 | 652 / 2134 / 29 | 0 | 0 | barge |
| Finders | 7:37 | 2 (1) | 2 / 4 | 882 / 2292 / 16 | 0 | 0 | print |
| Kiln | 9:19 | 9 (5) | 3 / 14 | 1300 / 3728 / 782 | 0 | 0 |  |
| Dust Rules | 7:24 | 3 (3) | 2 / 12 | 2293 / 6535 / 420 | 0 | 0 |  |
| Dead Weight | 7:16 | 4 (4) | 1 / 10 | 1375 / 3459 / 265 | 0 | 0 | ferry |
| Marked Drawings | 7:38 | 5 (5) | 4 / 10 | 3892 / 10296 / 1819 | 0 | 0 | evidence |
| Two Kettles | 14:22 | 5 (4) | 3 / 11 | 3151 / 9327 / 461 | 0 | 0 | shelter |
| The Foreman | 7:42 | 12 (11) | 2 / 14 | 1669 / 5133 / 1355 | 0 | 0 | spike |
| The Night Shift | 8:35 | 3 (3) | 1 / 9 | 1047 / 5838 / 991 | 0 | 0 | lights |
| Short Commons | 12:11 | 6 (4) | 1 / 8 | 5330 / 19185 / 2251 | 0 | 0 | tallow, larder |
| The Crucible | 12:06 | 14 (10) | 5 / 20 | 6035 / 15686 / 2249 | 1 | 0 | bellows, coke, night_bell |

## Campaign: Master, first answers
Ends in **The Open Yard**.

| Mission | Map time | Battles (won) | Ships lost / beaten | Least fuel / ammo / scrap | Redrafts | Retries | Optional jobs done |
|---|---|---|---|---|---|---|---|
| Clocking Off | 2:13 | 2 (2) | 0 / 3 | 600 / 2225 / 53 | 0 | 0 | clean |
| Slip Four | 8:09 | 3 (3) | 1 / 8 | 652 / 2068 / 31 | 0 | 0 | barge |
| Finders | 7:37 | 2 (1) | 1 / 4 | 882 / 2292 / 16 | 0 | 0 | print |
| Kiln | 7:33 | 6 (3) | 5 / 12 | 1300 / 3728 / 562 | 0 | 0 |  |
| Dust Rules | 7:32 | 4 (3) | 3 / 12 | 2293 / 6535 / 446 | 0 | 0 | clean |
| Dead Weight | 7:16 | 4 (4) | 1 / 10 | 1349 / 3430 / 265 | 0 | 0 | ferry |
| Marked Drawings | 6:48 | 7 (5) | 7 / 11 | 3892 / 10296 / 1801 | 1 | 0 | evidence |
| Two Kettles | 12:27 | 9 (6) | 4 / 15 | 3151 / 9327 / 847 | 0 | 0 | shelter |
| The Foreman | 7:22 | 11 (9) | 4 / 15 | 1663 / 5127 / 1352 | 0 | 0 | spike |
| The Night Shift | 8:35 | 3 (3) | 1 / 9 | 1047 / 5838 / 705 | 0 | 0 | lights |
| Short Commons | 13:45 | 7 (4) | 0 / 8 | 5331 / 19196 / 2219 | 0 | 0 | tallow, larder |
| The Crucible | 10:12 | 13 (11) | 4 / 18 | 6678 / 15777 / 2815 | 1 | 0 | bellows, coke |

## Campaign: Foreman, first answers
Ends in **The Open Yard**.

| Mission | Map time | Battles (won) | Ships lost / beaten | Least fuel / ammo / scrap | Redrafts | Retries | Optional jobs done |
|---|---|---|---|---|---|---|---|
| Clocking Off | 2:13 | 2 (2) | 0 / 3 | 600 / 2225 / 53 | 0 | 0 | clean |
| Slip Four | 8:09 | 3 (3) | 1 / 8 | 651 / 2068 / 31 | 0 | 0 | barge |
| Finders | 7:37 | 2 (1) | 1 / 4 | 882 / 2292 / 16 | 0 | 0 | print |
| Kiln | 7:33 | 6 (3) | 5 / 12 | 1300 / 3728 / 625 | 0 | 0 |  |
| Dust Rules | 7:32 | 4 (3) | 3 / 12 | 2293 / 6535 / 446 | 0 | 0 | clean |
| Dead Weight | 7:16 | 4 (4) | 1 / 10 | 1331 / 3430 / 265 | 0 | 0 | ferry |
| Marked Drawings | 10:35 | 6 (3) | 8 / 13 | 3892 / 10296 / 1748 | 1 | 0 | evidence |
| Two Kettles | 12:29 | 9 (6) | 4 / 15 | 3151 / 9327 / 847 | 0 | 0 | shelter |
| The Foreman | 9:13 | 16 (13) | 5 / 19 | 1576 / 4997 / 1368 | 0 | 0 | spike |
| The Night Shift | 8:35 | 3 (3) | 1 / 9 | 1049 / 5838 / 705 | 0 | 0 | lights |
| Short Commons | 14:55 | 10 (4) | 2 / 8 | 5335 / 20000 / 2247 | 1 | 1 | tallow, larder |
| The Crucible | 10:40 | 17 (11) | 9 / 15 | 6627 / 14384 / 2265 | 2 | 0 | bellows, coke |

## Conquest
| Side | Size | Level | Seed | Result | Map time | Battles | Ships lost / beaten | Redrafts |
|---|---|---|---|---|---|---|---|---|
| Halyard | small | Journeyman | 3 | won | 20:03 | 16 | 7 / 20 | 1 |
| Ember | small | Journeyman | 3 | won | 20:10 | 16 | 6 / 20 | 1 |
| Halyard | medium | Journeyman | 3 | won | 20:47 | 25 | 6 / 18 | 0 |
| Ember | medium | Journeyman | 4 | won | 38:18 | 43 | 4 / 34 | 1 |
| Halyard | large | Journeyman | 3 | won | 68:43 | 104 | 14 / 79 | 1 |
| Halyard | small | Apprentice | 3 | won | 11:25 | 15 | 3 / 12 | 0 |
| Ember | small | Master | 4 | won | 13:32 | 14 | 8 / 10 | 0 |
| Halyard | small | Foreman | 3 | won | 15:44 | 21 | 6 / 19 | 1 |

The first version of the player lost both small wars at Journeyman: it sent corvettes out in ones and twos at whatever it could not count. It wins since it waits for one strong squad.

## What it found, and what was changed
- **A battle that came up while the map was being left** put its card over the next screen, whose buttons then did nothing. Fixed.
- **Clocking Off** could be lost while Stubborn was still far from the hauler. The second patrol now waits for her.
- **Marked Drawings** took from 17 minutes to over an hour: the yard was 400 units from the nearest fuel. There is now a depot halfway, a counter-attack on it, and the yard runs dry in two steps.
- **Short Commons** opened with a battle at 0:29, and its last fleet came 100 seconds after the stores were full. The garrison stays home now, and the fleet takes 210 seconds.
- **Dead Weight** was lost most often of all (nine times in five campaigns). Its bombers are more worn. Redrafting the battle that loses Patience does the rest.
- **A mission's own escort** ran out of fuel and crawled. It now goes home to refuel.

## What is still soft
- Short Commons is the hardest mission for this player at every level: two retries at Journeyman, one at Foreman.
- Difficulty hardly shows in the missions, because most of their enemies are written in and the same at every level. Master and Foreman were no harder than Journeyman in these runs.
- Fuel and ammunition never ran short across all bases. Single squads do run dry; the stores do not.
- Nobody caught Tanker Six (Kiln's optional job). The script does not try, so whether it can be done is not shown.
