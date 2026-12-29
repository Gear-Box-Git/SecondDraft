# Balance report

What wins, measured by the computer. Written from `sdsim balance report`; the first table was run longer (`sdsim balance mixed --n 4000`).
Every design here was drafted by the yard, not by a person, so this says how the rules lean, not how good a clever drawing can be.

## How to read it
- **Method.** Two random squads of about equal scrap fight; places and sides are swapped evenly. A Bradley-Terry fit gives each hull, style or order
  a strength, with the leftover difference in scrap taken out. "Win %" is the chance against the average rival at equal scrap, so 50 is fair.
- **Margin.** The number after ± is 95%. With 240 battles a row it is about 10 points, so a cell of 40 or 60 there may well be 50.
- Draws and time running out count as half a win each. Same seed, same table.
- Every run is about 15 to 35 seconds on two threads; `counters` takes two minutes. Ask for one table by name, more battles with `--n`, one hull with `--hull`.

## In short
- **Styles in mixed fleets** all sit between 41 and 58%. Bombers are lowest, and mean to be: they are for walls (see Raids).
- **On one hull against itself** styles spread wider, mostly 30 to 70%. That is the hull having a character. The far ends are listed below.
- **Ambush** wins 60 to 70% at equal strength. **Answers** from `counter_tried` win about 71% on average, against 42% for an ordinary draft in the same seat.
- **Orders** about where to go and whom to shoot lie between 42 and 55% overall, and change places with the fleet: "weakest" is best with beams and poor
  among mixed sizes, where "biggest" is best.
- **Small guns** are the thrifty answer to small ships, not a match for large ones ship for ship. Small point defence looks best against small ships, though the margin there is wide.

## Known soft spots
- Darts with beams (about 90%) and Wrens built as bulwarks (80%) are the strongest small ships. Shrikes as gun lines, Darts as skirmishers, and Rookeries
  or Gantries flown as lancers are poor.
- A ship with nothing but missiles or torpedoes loses on Larks, Bastions and Halberds (about 20%). Racks belong beside guns; "missiles only" is an order for far off.
- Fleets of Rookeries alone win about a third; the Gantry about half. In mixed fleets of 7,000 scrap carriers win about 70%.
- Halberd and large carrier battles run to time in 10 to 36% of duels, Kestrels up to a third against each other. Anvil duels are the shortest, about 42 s.
- The Foreman's version of a half-finished drawing wins 67 to 88%, of a finished one 58 to 68%.
- Five corvettes take depots and unguarded slips only.

## Tables

**Mixed squads.** 4000 battles between random squads of equal scrap (4,500, 7,000 or 10,000) in every place; median 85 s, 5% timed out, 6% drawn in all. Each number is the chance of a squad made only of that hull or style against the average squad. A tenth more scrap makes an even fight 78%.

| hull    | win %   |
| ------- | ------- |
| wren    | 64 ± 12 |
| dart    | 52 ± 12 |
| anvil   | 42 ± 10 |
| kestrel | 42 ± 10 |
| lark    | 47 ± 6  |
| shrike  | 58 ± 6  |
| bastion | 55 ± 5  |
| halberd | 47 ± 5  |
| rookery | 42 ± 5  |
| gantry  | 50 ± 4  |

| style        | win %  |
| ------------ | ------ |
| Balanced     | 57 ± 5 |
| Gun line     | 54 ± 5 |
| Lancer       | 44 ± 5 |
| Missile ship | 45 ± 6 |
| Brawler      | 52 ± 5 |
| Bulwark      | 58 ± 5 |
| Skirmisher   | 44 ± 5 |
| Carrier      | 55 ± 4 |
| Bomber       | 41 ± 8 |

**Hulls: fleets of one hull against fleets of another, at equal scrap, every place.** 900 battles, median 71 s, 4% timed out. Cells are plain shares and rough.

| hull    | win %  | wren | dart | anvil | kestrel | lark | shrike | bastion | halberd | rookery | gantry |
| ------- | ------ | ---- | ---- | ----- | ------- | ---- | ------ | ------- | ------- | ------- | ------ |
| wren    | 54 ± 8 | -    | 48   | 73    | 72      | 42   | 21     | 11      | 27      | 12      | 4      |
| dart    | 54 ± 8 | 52   | -    | 84    | 82      | 36   | 36     | 18      | 26      | 33      | 11     |
| anvil   | 45 ± 7 | 27   | 16   | -     | 54      | 54   | 28     | 52      | 57      | 56      | 65     |
| kestrel | 45 ± 7 | 28   | 18   | 46    | -       | 41   | 21     | 62      | 72      | 79      | 61     |
| lark    | 49 ± 7 | 58   | 64   | 46    | 59      | -    | 37     | 38      | 44      | 89      | 81     |
| shrike  | 58 ± 7 | 79   | 64   | 72    | 79      | 63   | -      | 50      | 74      | 50      | 33     |
| bastion | 63 ± 7 | 89   | 82   | 48    | 38      | 62   | 50     | -       | 95      | 79      | 63     |
| halberd | 50 ± 8 | 73   | 74   | 43    | 28      | 56   | 26     | 5       | -       | 82      | 40     |
| rookery | 34 ± 7 | 88   | 67   | 44    | 21      | 11   | 50     | 21      | 18      | -       | 50     |
| gantry  | 48 ± 8 | 96   | 89   | 35    | 39      | 19   | 67     | 37      | 60      | 50      | -      |

**Styles, on each hull against the same hull.** 240 battles a row.

| hull       | own trade | balanced | gun line | lancer  | missiles | brawler | bulwark | skirmisher | seconds | timed out |
| ---------- | --------- | -------- | -------- | ------- | -------- | ------- | ------- | ---------- | ------- | --------- |
| wren x5    |           | 44 ± 10  | 54 ± 11  | 64 ± 13 | 31 ± 10  | 44 ± 11 | 80 ± 10 | 30 ± 10    | 79      | 1%        |
| dart x5    |           | 44 ± 11  | 48 ± 11  | 82 ± 12 | 48 ± 11  | 26 ± 11 | 77 ± 11 | 21 ± 9     | 71      | 0%        |
| anvil x4   | 32 ± 11   | 46 ± 11  | 31 ± 11  | 63 ± 14 | 64 ± 12  | 72 ± 13 | 29 ± 10 | 63 ± 11    | 66      | 3%        |
| kestrel x4 | 38 ± 11   | 63 ± 11  | 32 ± 11  | 55 ± 12 | 60 ± 11  | 53 ± 15 | 39 ± 11 | 60 ± 11    | 102     | 34%       |
| lark x3    |           | 42 ± 10  | 60 ± 10  | 65 ± 12 | 33 ± 10  | 56 ± 11 | 43 ± 13 | 51 ± 12    | 57      | 0%        |
| shrike x3  |           | 68 ± 10  | 18 ± 8   | 57 ± 13 | 41 ± 12  | 69 ± 10 | 43 ± 13 | 59 ± 11    | 72      | 1%        |
| bastion x2 |           | 43 ± 10  | 60 ± 10  | 58 ± 12 | 44 ± 12  | 41 ± 11 | 35 ± 11 | 69 ± 10    | 60      | 0%        |
| halberd x2 |           | 34 ± 10  | 53 ± 10  | 59 ± 11 | 25 ± 9   | 69 ± 10 | 51 ± 13 | 61 ± 12    | 108     | 28%       |
| rookery x2 | 96 ± 6    | 40 ± 12  | 36 ± 12  | 20 ± 9  | 62 ± 13  | 24 ± 12 | 52 ± 12 | 47 ± 12    | 100     | 28%       |
| gantry x2  | 75 ± 10   | 59 ± 11  | 27 ± 10  | 28 ± 10 | 58 ± 11  | 44 ± 14 | 52 ± 11 | 57 ± 11    | 101     | 10%       |
| mule x4    | 8 ± 33    | 82 ± 15  | 21 ± 15  | 15 ± 14 | 95 ± 6   | 24 ± 18 | 24 ± 18 | 96 ± 6     | 72      | 20%       |
| drover x4  | 1 ± 15    | 75 ± 16  | 32 ± 19  | 33 ± 21 | 95 ± 5   | 16 ± 15 | 87 ± 10 | 85 ± 12    | 63      | 6%        |

**Weapon families**, same hull, same yard filling the inside, corrected to equal scrap. 240 battles a row. Rails and torpedoes need unlocking.

| hull    | guns    | rails   | beams   | missiles | torpedoes | mixed   |
| ------- | ------- | ------- | ------- | -------- | --------- | ------- |
| wren    | 59 ± 11 | 65 ± 10 | 46 ± 11 | 38 ± 9   | 40 ± 9    | 52 ± 11 |
| dart    | 52 ± 15 | 81 ± 10 | 90 ± 7  | 25 ± 10  | 17 ± 8    | 26 ± 10 |
| anvil   | 28 ± 11 | 52 ± 10 | 68 ± 9  | 56 ± 10  | 67 ± 13   | 29 ± 10 |
| kestrel | 43 ± 12 | 45 ± 10 | 57 ± 9  | 55 ± 10  | 61 ± 14   | 39 ± 11 |
| lark    | 47 ± 13 | 65 ± 12 | 65 ± 11 | 24 ± 11  | 43 ± 10   | 58 ± 10 |
| shrike  | 36 ± 12 | 50 ± 12 | 74 ± 10 | 24 ± 9   | 51 ± 10   | 66 ± 10 |
| bastion | 64 ± 11 | 78 ± 10 | 65 ± 12 | 17 ± 9   | 17 ± 8    | 66 ± 10 |
| halberd | 60 ± 11 | 74 ± 11 | 71 ± 11 | 20 ± 8   | 31 ± 11   | 45 ± 11 |
| rookery | 50 ± 10 | 47 ± 10 | 41 ± 9  | 53 ± 9   | 54 ± 9    | 56 ± 10 |
| gantry  | 54 ± 11 | 34 ± 10 | 34 ± 9  | 48 ± 10  | 71 ± 8    | 58 ± 10 |

**Part sizes.** One to three Larks whose mounts of one kind are filled with parts no larger than S, M or L, against fleets of about the same scrap; cost differences taken out. 150 battles a row. 50 = as good as the other sizes.

| part    | against      | S       | M       | L       |
| ------- | ------------ | ------- | ------- | ------- |
| gun     | small ships  | 40 ± 12 | 48 ± 12 | 62 ± 12 |
|         | same class   | 23 ± 11 | 64 ± 12 | 65 ± 13 |
|         | bigger ships | 6 ± 23  | 73 ± 25 | 84 ± 19 |
|         | carriers     | 2 ± 3   | 77 ± 28 | 94 ± 21 |
| beam    | small ships  | 20 ± 10 | 61 ± 12 | 72 ± 12 |
|         | same class   | 4 ± 18  | 73 ± 25 | 89 ± 15 |
|         | bigger ships | 16 ± 35 | 58 ± 32 | 79 ± 24 |
|         | carriers     | 57 ± 48 | 49 ± 47 | 45 ± 47 |
| missile | small ships  | 38 ± 12 | 62 ± 11 | 51 ± 12 |
|         | same class   | 17 ± 18 | 63 ± 18 | 74 ± 15 |
|         | bigger ships | 23 ± 38 | 57 ± 35 | 72 ± 30 |
|         | carriers     | 33 ± 24 | 51 ± 26 | 65 ± 26 |
| pd      | small ships  | 61 ± 16 | 50 ± 18 | 38 ± 19 |
|         | same class   | 50 ± 45 | 50 ± 45 | 50 ± 45 |
|         | bigger ships | 51 ± 45 | 49 ± 45 | 49 ± 45 |
|         | carriers     | 22 ± 21 | 71 ± 17 | 59 ± 20 |
| emitter | small ships  | 43 ± 12 | 52 ± 12 | 55 ± 12 |
|         | same class   | 36 ± 13 | 61 ± 12 | 53 ± 12 |
|         | bigger ships | 21 ± 38 | 54 ± 35 | 77 ± 27 |
|         | carriers     | 25 ± 22 | 60 ± 26 | 67 ± 26 |
| armour  | small ships  | 29 ± 10 | 56 ± 12 | 65 ± 11 |
|         | same class   | 18 ± 19 | 61 ± 19 | 74 ± 15 |
|         | bigger ships | 22 ± 38 | 65 ± 33 | 65 ± 33 |
|         | carriers     | 20 ± 11 | 77 ± 15 | 54 ± 18 |
| booster | small ships  | 51 ± 16 | 48 ± 15 | 51 ± 14 |
|         | same class   | 52 ± 45 | 49 ± 45 | 49 ± 45 |
|         | bigger ships | 52 ± 45 | 49 ± 45 | 49 ± 45 |
|         | carriers     | 54 ± 48 | 48 ± 47 | 48 ± 47 |
| sensor  | small ships  | 45 ± 18 | 51 ± 16 | 53 ± 16 |
|         | same class   | 51 ± 45 | 50 ± 45 | 50 ± 45 |
|         | bigger ships | 51 ± 45 | 49 ± 45 | 49 ± 45 |
|         | carriers     | 57 ± 28 | 42 ± 29 | 50 ± 28 |

**What each part is worth.** The same ships with and without every part of one kind and size, 60 battles a row. "wins" is how often the ships that kept it win; "dearer by" is what it added to their cost.

| part          | drafts using it  | wins    | dearer by % | scrap each |
| ------------- | ---------------- | ------- | ----------- | ---------- |
| generator_s   | 421              | 98 ± 6  | 3           | 8          |
| generator_m   | 328              | 95 ± 7  | 3           | 30         |
| generator_l   | 262              | 100 ± 4 | 5           | 70         |
| battery_s     | 332              | 56 ± 13 | 1           | 5          |
| battery_m     | 114              | 54 ± 13 | 1           | 18         |
| battery_l     | 24               | 57 ± 13 | 1           | 40         |
| battery_long  | 140              | 56 ± 13 | 1           | 27         |
| engine_s      | 417              | 59 ± 12 | 5           | 9          |
| engine_m      | 414              | 65 ± 12 | 7           | 34         |
| engine_l      | 328              | 75 ± 11 | 7           | 78         |
| fuel_s        | 344              | 48 ± 13 | 1           | 3          |
| fuel_m        | 269              | 38 ± 12 | 1           | 10         |
| fuel_l        | 192              | 52 ± 13 | 1           | 22         |
| fuel_long     | 111              | 55 ± 13 | 1           | 15         |
| shield_core_s | 370              | 64 ± 12 | 3           | 12         |
| shield_core_m | 397              | 80 ± 10 | 8           | 46         |
| shield_core_l | 288              | 91 ± 8  | 14          | 104        |
| ammo_s        | 114              | 64 ± 12 | 1           | 5          |
| ammo_m        | 139              | 62 ± 12 | 1           | 18         |
| ammo_l        | 217              | 94 ± 7  | 2           | 40         |
| ammo_long     | 180              | 77 ± 11 | 2           | 27         |
| computer_s    | 444              | 52 ± 13 | 1           | 20         |
| computer_m    | 180              | 92 ± 8  | 10          | 70         |
| computer_l    | 264              | 95 ± 7  | 5           | 160        |
| repair_s      | 415              | 51 ± 13 | 2           | 14         |
| repair_m      | 290              | 64 ± 12 | 6           | 50         |
| hangar_m      | 64               | 68 ± 12 | 1           | 55         |
| hangar_l      | 96               | 92 ± 8  | 8           | 120        |
| hangar_long   | no draft uses it |         |             |            |
| bomb_bay_m    | 36               | 54 ± 13 | 5           | 34         |
| bomb_bay_long | 96               | 62 ± 12 | 7           | 50         |
| gun_s         | 91               | 97 ± 6  | 2           | 14         |
| gun_m         | 294              | 88 ± 9  | 5           | 45         |
| gun_l         | 186              | 92 ± 8  | 6           | 110        |
| beam_s        | 70               | 98 ± 5  | 3           | 22         |
| beam_m        | 92               | 84 ± 10 | 4           | 70         |
| beam_l        | 81               | 96 ± 6  | 8           | 160        |
| pd_s          | 34               | 59 ± 12 | 1           | 16         |
| pd_m          | 116              | 72 ± 11 | 1           | 48         |
| missile_s     | 38               | 91 ± 8  | 6           | 18         |
| missile_m     | 130              | 99 ± 5  | 8           | 55         |
| missile_l     | 78               | 88 ± 9  | 8           | 130        |
| booster_s     | 30               | 68 ± 12 | 4           | 14         |
| booster_m     | 115              | 70 ± 12 | 3           | 44         |
| booster_l     | 45               | 84 ± 10 | 5           | 100        |
| emitter_s     | 153              | 90 ± 8  | 4           | 18         |
| emitter_m     | 236              | 94 ± 7  | 5           | 52         |
| emitter_l     | 51               | 98 ± 5  | 7           | 120        |
| sensor_s      | 36               | 61 ± 12 | 1           | 16         |
| sensor_m      | no draft uses it |         |             |            |
| sensor_l      | no draft uses it |         |             |            |
| armour_s      | 111              | 85 ± 10 | 2           | 10         |
| armour_m      | 105              | 78 ± 11 | 2           | 30         |
| armour_l      | 30               | 97 ± 6  | 4           | 70         |

**Computers**, same hull, the yard filling in around each, corrected to equal scrap. 240 battles a row.

| hull    | S       | M       | L       | gunner  | pilot  |
| ------- | ------- | ------- | ------- | ------- | ------ |
| wren    | 14 ± 8  | 68 ± 10 | 69 ± 12 | 36 ± 9  | 70 ± 8 |
| dart    | 5 ± 5   | 66 ± 11 | 87 ± 7  | 29 ± 10 | 76 ± 9 |
| anvil   | 29 ± 10 | 61 ± 9  | 55 ± 11 | 41 ± 8  | 65 ± 8 |
| kestrel | 27 ± 10 | 61 ± 9  | 58 ± 11 | 36 ± 8  | 69 ± 8 |
| lark    | 13 ± 7  | 62 ± 9  | 69 ± 8  | 50 ± 9  | 64 ± 8 |
| shrike  | 22 ± 8  | 55 ± 8  | 70 ± 8  | 47 ± 8  | 58 ± 8 |
| bastion | 42 ± 8  | 54 ± 8  | 58 ± 8  | 53 ± 8  | 43 ± 8 |
| halberd | 25 ± 8  | 53 ± 8  | 72 ± 8  | 46 ± 8  | 54 ± 8 |
| rookery | 23 ± 8  | 62 ± 8  | 69 ± 8  | 38 ± 8  | 60 ± 8 |
| gantry  | 16 ± 7  | 63 ± 9  | 78 ± 7  | 45 ± 9  | 53 ± 9 |

**Orders.** The same squad on both sides, each told something at random at every range. 1200 battles in the first column, 600 in each of the others.

| order      | any    | destroyers | corvettes | with carriers | gas giant | beams  | missiles | mixed sizes |
| ---------- | ------ | ---------- | --------- | ------------- | --------- | ------ | -------- | ----------- |
| close in   | 55 ± 6 | 58 ± 8     | 62 ± 8    | 70 ± 7        | 58 ± 7    | 59 ± 9 | 44 ± 8   | 47 ± 10     |
| hold range | 44 ± 5 | 47 ± 8     | 39 ± 9    | 51 ± 8        | 41 ± 7    | 46 ± 9 | 64 ± 8   | 58 ± 9      |
| keep away  | 43 ± 6 | 52 ± 8     | 46 ± 9    | 31 ± 8        | 43 ± 7    | 52 ± 9 | 48 ± 9   | 54 ± 8      |
| flank      | 55 ± 6 | 49 ± 8     | 63 ± 9    | 51 ± 8        | 53 ± 8    | 47 ± 8 | 38 ± 8   | 55 ± 9      |
| get above  | 53 ± 6 | 59 ± 8     | 55 ± 9    | 50 ± 8        | 57 ± 8    | 47 ± 9 | 51 ± 9   | 48 ± 8      |
| get below  | 55 ± 5 | 42 ± 9     | 43 ± 10   | 57 ± 9        | 54 ± 8    | 50 ± 8 | 53 ± 8   | 49 ± 9      |
| escort     | 45 ± 5 | 44 ± 8     | 41 ± 9    | 40 ± 8        | 44 ± 8    | 49 ± 9 | 51 ± 9   | 40 ± 9      |

| order          | any    | destroyers | corvettes | with carriers | gas giant | beams  | missiles | mixed sizes |
| -------------- | ------ | ---------- | --------- | ------------- | --------- | ------ | -------- | ----------- |
| nearest        | 51 ± 5 | 45 ± 7     | 52 ± 8    | 48 ± 8        | 49 ± 7    | 43 ± 8 | 53 ± 8   | 39 ± 8      |
| biggest        | 49 ± 5 | 40 ± 8     | 41 ± 8    | 54 ± 7        | 51 ± 7    | 42 ± 8 | 43 ± 8   | 78 ± 6      |
| weakest        | 47 ± 5 | 62 ± 7     | 58 ± 8    | 65 ± 7        | 49 ± 7    | 75 ± 7 | 57 ± 8   | 23 ± 6      |
| most dangerous | 53 ± 5 | 63 ± 8     | 58 ± 8    | 45 ± 8        | 54 ± 7    | 30 ± 7 | 49 ± 8   | 70 ± 7      |
| fighters       | 54 ± 5 | 43 ± 7     | 57 ± 8    | 48 ± 8        | 51 ± 7    | 49 ± 8 | 51 ± 8   | 44 ± 8      |
| same as leader | 47 ± 5 | 46 ± 7     | 34 ± 8    | 40 ± 8        | 46 ± 7    | 60 ± 7 | 46 ± 8   | 44 ± 8      |

| order         | any    | destroyers | corvettes | with carriers | gas giant | beams   | missiles | mixed sizes |
| ------------- | ------ | ---------- | --------- | ------------- | --------- | ------- | -------- | ----------- |
| fire all      | 73 ± 4 | 84 ± 13    | 87 ± 8    | 84 ± 7        | 74 ± 6    | 72 ± 18 | 84 ± 5   | 77 ± 8      |
| save ammo     | 62 ± 5 | 77 ± 17    | 42 ± 17   | 85 ± 7        | 67 ± 8    | 84 ± 13 | 82 ± 6   | 74 ± 10     |
| guns only     | 62 ± 6 | 88 ± 11    | 95 ± 4    | 54 ± 14       | 68 ± 8    | 93 ± 7  | 13 ± 8   | 81 ± 8      |
| missiles only | 12 ± 4 | 1 ± 5      | 1 ± 3     | 3 ± 5         | 8 ± 6     | 1 ± 4   | 21 ± 9   | 2 ± 3       |

**Places.** Mixed squads of 7,000 scrap, 400 battles in each place.

| style          | clear   | dust    | rocks   | ice     | giant   | wreckfield |
| -------------- | ------- | ------- | ------- | ------- | ------- | ---------- |
| Balanced       | 54 ± 17 | 60 ± 16 | 50 ± 17 | 46 ± 17 | 71 ± 15 | 60 ± 16    |
| Gun line       | 47 ± 18 | 50 ± 18 | 50 ± 18 | 66 ± 17 | 34 ± 17 | 48 ± 18    |
| Lancer         | 38 ± 18 | 17 ± 12 | 48 ± 19 | 50 ± 18 | 41 ± 18 | 41 ± 18    |
| Missile ship   | 45 ± 17 | 72 ± 15 | 39 ± 17 | 30 ± 15 | 48 ± 17 | 45 ± 17    |
| Brawler        | 58 ± 16 | 49 ± 16 | 64 ± 15 | 59 ± 16 | 55 ± 16 | 51 ± 16    |
| Bulwark        | 47 ± 18 | 63 ± 17 | 57 ± 18 | 65 ± 16 | 52 ± 18 | 64 ± 17    |
| Skirmisher     | 42 ± 17 | 33 ± 16 | 53 ± 18 | 48 ± 17 | 52 ± 17 | 36 ± 16    |
| Carrier        | 73 ± 10 | 72 ± 10 | 73 ± 10 | 65 ± 11 | 66 ± 11 | 77 ± 9     |
| Bomber         | 45 ± 25 | 38 ± 25 | 19 ± 18 | 24 ± 20 | 30 ± 23 | 27 ± 21    |
| median seconds | 81      | 96      | 86      | 88      | 81      | 82         |
| timed out %    | 1       | 12      | 3       | 6       | 2       | 2          |

**Ambush.** The same ships on both sides, one side lying in wait. 300 battles a row.

| place      | ships              | ambusher wins | seconds | timed out |
| ---------- | ------------------ | ------------- | ------- | --------- |
| dust       | one destroyer each | 63 ± 5        | 72      | 2%        |
| dust       | squads             | 60 ± 6        | 101     | 24%       |
| rocks      | one destroyer each | 64 ± 5        | 48      | 0%        |
| rocks      | squads             | 63 ± 5        | 92      | 11%       |
| ice        | one destroyer each | 64 ± 5        | 53      | 0%        |
| ice        | squads             | 60 ± 6        | 89      | 13%       |
| giant      | one destroyer each | 68 ± 5        | 49      | 0%        |
| giant      | squads             | 66 ± 5        | 81      | 11%       |
| wreckfield | one destroyer each | 66 ± 5        | 45      | 0%        |
| wreckfield | squads             | 70 ± 5        | 84      | 12%       |

**Raids in one pass.** How often the walls come down, and what is left of the raiders. 60 battles a cell. Guarded = one destroyer in the dock.

| raiders                      | scrap | depot or slip             | slip, guarded            | yard                     | yard, guarded            | foundry                  |
| ---------------------------- | ----- | ------------------------- | ------------------------ | ------------------------ | ------------------------ | ------------------------ |
| 2 bombers + destroyer        | 3982  | 100% down, 98% hull left  | 100% down, 61% hull left | 100% down, 79% hull left | 92% down, 31% hull left  | 97% down, 30% hull left  |
| 2 fast bombers + 2 corvettes | 3090  | 100% down, 98% hull left  | 100% down, 16% hull left | 100% down, 80% hull left | 67% down, 1% hull left   | 92% down, 18% hull left  |
| 4 bombers, no escort         | 3696  | 100% down, 99% hull left  | 100% down, 45% hull left | 100% down, 93% hull left | 100% down, 31% hull left | 100% down, 76% hull left |
| 2 destroyers                 | 4274  | 100% down, 98% hull left  | 100% down, 70% hull left | 100% down, 28% hull left | 62% down, 1% hull left   | 2% down, 0% hull left    |
| 2 lancers                    | 4539  | 100% down, 98% hull left  | 100% down, 76% hull left | 97% down, 9% hull left   | 12% down, 1% hull left   | 0% down, 0% hull left    |
| 2 missile destroyers         | 4309  | 100% down, 99% hull left  | 100% down, 71% hull left | 93% down, 48% hull left  | 52% down, 11% hull left  | 3% down, 0% hull left    |
| 5 corvettes                  | 3003  | 100% down, 72% hull left  | 23% down, 5% hull left   | 2% down, 1% hull left    | 0% down, 0% hull left    | 0% down, 1% hull left    |
| 1 cruiser                    | 3831  | 100% down, 100% hull left | 100% down, 65% hull left | 93% down, 11% hull left  | 5% down, 0% hull left    | 0% down, 0% hull left    |
| 1 carrier                    | 4063  | 100% down, 100% hull left | 100% down, 85% hull left | 100% down, 50% hull left | 3% down, 19% hull left   | 0% down, 1% hull left    |

**How long battles last**, seconds. 120 battles a row.

| battle        | shortest tenth | middle | longest tenth | timed out | draws |
| ------------- | -------------- | ------ | ------------- | --------- | ----- |
| wren 1 v 1    | 38             | 62     | 90            | 1%        | 2%    |
| wren 4 v 4    | 55             | 79     | 96            | 1%        | 1%    |
| dart 1 v 1    | 36             | 56     | 82            | 0%        | 2%    |
| dart 4 v 4    | 54             | 72     | 92            | 0%        | 1%    |
| anvil 1 v 1   | 26             | 42     | 62            | 0%        | 2%    |
| anvil 4 v 4   | 41             | 56     | 86            | 2%        | 2%    |
| kestrel 1 v 1 | 27             | 51     | 96            | 6%        | 10%   |
| kestrel 4 v 4 | 44             | 75     | 120           | 10%       | 10%   |
| lark 1 v 1    | 31             | 56     | 82            | 0%        | 8%    |
| lark 4 v 4    | 41             | 59     | 86            | 0%        | 2%    |
| shrike 1 v 1  | 41             | 66     | 99            | 3%        | 4%    |
| shrike 4 v 4  | 59             | 76     | 105           | 2%        | 2%    |
| bastion 1 v 1 | 27             | 55     | 80            | 0%        | 7%    |
| bastion 4 v 4 | 36             | 61     | 83            | 0%        | 0%    |
| halberd 1 v 1 | 69             | 104    | 120           | 26%       | 30%   |
| halberd 4 v 4 | 74             | 108    | 120           | 36%       | 36%   |
| rookery 1 v 1 | 66             | 98     | 120           | 18%       | 21%   |
| rookery 4 v 4 | 82             | 107    | 120           | 24%       | 25%   |
| gantry 1 v 1  | 80             | 107    | 120           | 11%       | 16%   |
| gantry 4 v 4  | 92             | 110    | 120           | 18%       | 18%   |

**Fair to both sides.** The same ships on both sides; how often side 0 wins. 1000 battles a row.

| battle        | side 0 wins |
| ------------- | ----------- |
| one ship each | 52 ± 3      |
| squads        | 52 ± 3      |

**Answers.** Drafts meant to beat a style they have seen, against an ordinary balanced draft; at equal scrap. 60 battles a cell.

| seen                 | balanced draft | `counter` | `counter_tried` |
| -------------------- | -------------- | --------- | --------------- |
| wren Balanced        | 48 ± 13        | 54 ± 13   | 75 ± 11         |
| wren Gun line        | 32 ± 12        | 40 ± 12   | 64 ± 12         |
| wren Lancer          | 67 ± 12        | 43 ± 12   | 80 ± 11         |
| wren Missile ship    | 50 ± 13        | 55 ± 13   | 75 ± 11         |
| wren Brawler         | 66 ± 12        | 48 ± 13   | 82 ± 10         |
| wren Bulwark         | 7 ± 8          | 6 ± 7     | 38 ± 12         |
| wren Skirmisher      | 39 ± 12        | 36 ± 12   | 70 ± 12         |
| lark Balanced        | 58 ± 13        | 87 ± 9    | 78 ± 10         |
| lark Gun line        | 32 ± 12        | 59 ± 12   | 58 ± 12         |
| lark Lancer          | 22 ± 10        | 43 ± 13   | 59 ± 12         |
| lark Missile ship    | 69 ± 12        | 62 ± 12   | 74 ± 11         |
| lark Brawler         | 31 ± 12        | 62 ± 12   | 58 ± 12         |
| lark Bulwark         | 34 ± 12        | 80 ± 10   | 92 ± 7          |
| lark Skirmisher      | 41 ± 12        | 37 ± 12   | 45 ± 13         |
| bastion Balanced     | 38 ± 12        | 49 ± 13   | 89 ± 8          |
| bastion Gun line     | 26 ± 11        | 49 ± 13   | 59 ± 12         |
| bastion Lancer       | 25 ± 11        | 56 ± 13   | 84 ± 10         |
| bastion Missile ship | 67 ± 12        | 46 ± 13   | 92 ± 8          |
| bastion Brawler      | 54 ± 13        | 64 ± 12   | 76 ± 11         |
| bastion Bulwark      | 29 ± 12        | 62 ± 12   | 69 ± 12         |
| bastion Skirmisher   | 41 ± 12        | 50 ± 13   | 67 ± 12         |
| mean                 | 42             | 52        | 71              |

**The Foreman's copies** against the ships they were copied from. 120 battles a row.

| copied from          | hull    | Foreman wins | costs more by |
| -------------------- | ------- | ------------ | ------------- |
| finished drafts      | wren    | 58 ± 9       | +3%           |
| finished drafts      | lark    | 60 ± 9       | +2%           |
| finished drafts      | bastion | 68 ± 8       | +2%           |
| half-finished drafts | wren    | 67 ± 8       | +10%          |
| half-finished drafts | lark    | 88 ± 6       | +10%          |
| half-finished drafts | bastion | 88 ± 6       | +11%          |

## The map
`sdsim war missions --n 12` and `sdsim war missions --campaign --n 12 --minutes 120`, journeyman, the computer on both sides.

- All twelve campaigns reached the end. No mission stands still. Lost missions were tried again, up to three times.
- Map minutes to win, shortest / middle / longest of twelve: Clocking Off 2/2/2, Slip Four 5/6/7, Finders 7/8/10, Kiln 8/10/14, Dust Rules 7/8/10, Dead Weight 6/7/7,
  Marked Drawings 8/30/44, Two Kettles 11/16/18, The Foreman 9/17/46, Night Shift 9/9/9, Short Commons 10/14/16, The Crucible 13/22/41.
  In campaigns the Crucible took up to 69 minutes.
- That is about two and a half hours of map time for the computer, which never pauses, draws or watches. The missions' own estimates for a person add up to
  eleven hours. **No person has timed them.**
- Won out of twelve: all twelve, but Dust Rules, Dead Weight and The Foreman 11 and Short Commons 10.
- **Conquest, who moves first.** 400 small wars, half with the two places exchanged: side 0 won 48 ± 5%. The place side 0 usually starts in won 45 ± 5%, so there may be a
  small lean left in the maps. 120 medium wars: 49 ± 9%. Before the fix side 0 won 22 of 60.
- **Challenges.** Bronze, silver and gold can each be won in all 24 by an ordinary draft; each was tried with more than 500 fleets.
