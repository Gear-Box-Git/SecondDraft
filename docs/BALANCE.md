# Balance report

What wins, measured by the computer. Written from `sdsim balance report`; mixed squads (6,000 battles), hulls (3,000), styles (800 a row), part sizes (700),
places (1,200) and the Foreman (400) were run longer with `--n`. Every design here was drafted by the yard, not by a person, so this says how the rules lean,
not how good a clever drawing can be.

## How to read it
- **Method.** Two random squads of about equal scrap fight; places and sides are swapped evenly. A Bradley-Terry fit gives each hull, style or order
  a strength, with the leftover difference in scrap taken out. "Win %" is the chance against the average rival at equal scrap, so 50 is fair.
- **Margin.** The number after ± is 95%. With 240 battles a row it is about 10 points, so a cell of 40 or 60 there may well be 50.
- Draws and time running out count as half a win each. Same seed, same table.
- **The yard was made even on purpose.** How it draws each hull in each style (`data/yard.json`) was searched for with `sdsim balance tune`, which picks the habit
  nearest to a fair fight, not the strongest. So the styles table shows the ships a player meets and gets from auto-fill. It does not show that the parts
  allow nothing better: the same search, asked for the strongest, found drawings that won 70 to 90% against their own hull. Finding those is the game.
- Ask for one table by name, more battles with `--n`, one hull with `--hull`.

## In short
- **Styles on one hull** (`Style::suits` says which are sensible): 61 of 64 cells lie between 40 and 60%. The others are Shrike lancers and Gantries as carriers
  (38% each) and Dart lancers (61%), all within the margin of the band.
- **Styles in mixed squads**: none above 59%. Skirmishers are weak there (35%).
- **Hulls**: 43 to 57% against each other. In mixed squads all lie between 42 and 54% but the Wren, at 71 ± 9%.
- **Carriers** no longer rule the 7,000-scrap battles: 41 to 49% in every place. Fleets of Rookeries alone win 46%, of Gantries 56%.
- **Light guns have a job.** On the same ship they beat bigger guns against corvettes and bombers (62 ± 6% against 44 ± 6%) and lose badly to cruisers (5%).
  They do more to each fighter they hit, but against whole carrier fleets the heavy guns still win, because the carrier is what has to die.
- **Computers show.** Side slip roughly doubles or trebles from small to medium and doubles again to large: 0.9, 2.5 and 5.4 m/s on a Lark. Large ones hit more and are hit less.
- **Orders** about where to go and whom to shoot lie between 43 and 59% overall, and change places with the fleet: "weakest" is best with beams and poor
  among mixed sizes, where "biggest" is best.
- **Ambush** wins 59 to 71% at equal strength. **Answers** from `counter_tried` win about 67% on average, against 55% for an ordinary draft in the same seat.
- **The Foreman** wins 50 to 61% against a finished drawing with the ship he copied from it, 62 to 73% against a half-finished one.
- **Advice helps those who need it.** Every piece of advice was taken, one at a time, and the battle fought again 12 times before and after. On half-finished squads
  one change to one ship raised the chance to win by 5.5 ± 1.1 points (200 battles, 892 changes) and by 8.4 ± 1.5 on other dice (650 changes). On squads that
  were already finished it was worth little: +0.7 ± 1.2 and +2.3 ± 1.2. Repeat with `sdsim advice --n 200 [--finished]`.

## Known soft spots
- Skirmishers in mixed squads (35%), and lancers in burning dust (20%).
- Weapons taken alone still lean by hull: Shrikes want beams (86%) and not guns (18%), Anvils do badly with rails (20%), Darts with torpedoes (27%). Ships with nothing
  but missiles or torpedoes now win 36 to 61% on Larks, Bastions and Halberds.
- Small side plates on a mount that would take larger ones are poor (about 25%).
- Kestrels against Kestrels run to time in about a third of four-a-side fights; Halberd fights in 9 to 18%, large carrier fights in up to 26%.
- Anvil duels are still the shortest: 34 s one against one, 49 s four against four.
- `counter`, without practice fights, is no better than an ordinary draft (53 against 55%). Use `counter_tried` where there is time.
- Five corvettes take depots and unguarded slips only.

## Tables

**Mixed squads.** 6000 battles between random squads of equal scrap (4,500, 7,000 or 10,000) in every place; median 82 s, 3% timed out, 5% drawn in all. Each number is the chance of a squad made only of that hull or style against the average squad. A tenth more scrap makes an even fight 79%.

| hull    | win %   |
| ------- | ------- |
| wren    | 71 ± 9  |
| dart    | 54 ± 11 |
| anvil   | 45 ± 8  |
| kestrel | 52 ± 8  |
| lark    | 44 ± 5  |
| shrike  | 46 ± 5  |
| bastion | 54 ± 4  |
| halberd | 45 ± 4  |
| rookery | 42 ± 4  |
| gantry  | 45 ± 4  |

| style        | win %  |
| ------------ | ------ |
| Balanced     | 59 ± 4 |
| Gun line     | 53 ± 4 |
| Lancer       | 43 ± 5 |
| Missile ship | 54 ± 4 |
| Brawler      | 53 ± 5 |
| Bulwark      | 58 ± 4 |
| Skirmisher   | 35 ± 5 |
| Carrier      | 43 ± 3 |
| Bomber       | 52 ± 6 |

**Hulls: fleets of one hull against fleets of another, at equal scrap, every place.** 3000 battles, median 71 s, 2% timed out. Cells are plain shares and rough.

| hull    | win %  | wren | dart | anvil | kestrel | lark | shrike | bastion | halberd | rookery | gantry |
| ------- | ------ | ---- | ---- | ----- | ------- | ---- | ------ | ------- | ------- | ------- | ------ |
| wren    | 57 ± 4 | -    | 74   | 43    | 77      | 35   | 49     | 28      | 16      | 24      | 17     |
| dart    | 49 ± 4 | 26   | -    | 30    | 63      | 40   | 48     | 51      | 27      | 27      | 21     |
| anvil   | 51 ± 4 | 57   | 70   | -     | 48      | 32   | 60     | 41      | 40      | 48      | 62     |
| kestrel | 43 ± 4 | 23   | 37   | 52    | -       | 40   | 33     | 51      | 60      | 58      | 42     |
| lark    | 53 ± 4 | 65   | 60   | 68    | 60      | -    | 46     | 57      | 50      | 59      | 38     |
| shrike  | 46 ± 4 | 51   | 52   | 40    | 67      | 54   | -      | 46      | 57      | 40      | 46     |
| bastion | 51 ± 4 | 72   | 49   | 59    | 49      | 43   | 54     | -       | 77      | 69      | 45     |
| halberd | 49 ± 4 | 84   | 73   | 60    | 40      | 50   | 43     | 23      | -       | 40      | 28     |
| rookery | 46 ± 4 | 76   | 73   | 52    | 42      | 41   | 60     | 31      | 60      | -       | 56     |
| gantry  | 56 ± 4 | 83   | 79   | 38    | 58      | 62   | 54     | 55      | 72      | 44      | -      |

**Styles, on each hull against the same hull.** 800 battles a row. Only the styles that suit the hull (`Style::suits`); haulers have one.

| hull       | own trade | balanced | gun line | lancer  | missiles | brawler | bulwark | skirmisher | seconds | timed out |
| ---------- | --------- | -------- | -------- | ------- | -------- | ------- | ------- | ---------- | ------- | --------- |
| wren x5    |           | 53 ± 8   | 50 ± 6   | 58 ± 7  | 46 ± 6   | 44 ± 6  | 49 ± 7  | 51 ± 7     | 59      | 0%        |
| dart x5    |           | 46 ± 8   | 51 ± 6   | 61 ± 13 | 51 ± 6   | 52 ± 7  | 46 ± 7  | 42 ± 6     | 65      | 1%        |
| anvil x4   | 52 ± 5    | 55 ± 5   | 49 ± 7   |         | 42 ± 5   | 53 ± 5  | 48 ± 6  |            | 67      | 2%        |
| kestrel x4 | 57 ± 5    | 47 ± 6   | 47 ± 5   |         | 51 ± 5   | 55 ± 8  | 43 ± 8  |            | 104     | 32%       |
| lark x3    |           | 50 ± 6   | 55 ± 8   | 46 ± 8  | 51 ± 6   | 45 ± 5  | 52 ± 7  | 51 ± 7     | 63      | 0%        |
| shrike x3  |           | 58 ± 6   | 46 ± 6   | 38 ± 10 | 59 ± 6   | 49 ± 6  | 53 ± 7  | 48 ± 6     | 78      | 2%        |
| bastion x2 |           | 52 ± 6   | 42 ± 6   | 47 ± 6  | 59 ± 6   | 54 ± 6  | 44 ± 6  | 51 ± 6     | 63      | 0%        |
| halberd x2 |           | 59 ± 6   | 57 ± 7   | 47 ± 6  | 41 ± 6   | 49 ± 6  | 51 ± 6  | 45 ± 8     | 90      | 9%        |
| rookery x2 | 44 ± 5    | 49 ± 4   | 52 ± 5   |         | 51 ± 4   |         | 54 ± 4  |            | 95      | 5%        |
| gantry x2  | 38 ± 7    | 45 ± 5   | 55 ± 5   |         | 53 ± 4   |         | 58 ± 6  |            | 97      | 6%        |

**Weapon families**, same hull, same yard filling the inside, corrected to equal scrap. 240 battles a row. Rails and torpedoes need unlocking.

| hull    | guns    | rails   | beams   | missiles | torpedoes | mixed   |
| ------- | ------- | ------- | ------- | -------- | --------- | ------- |
| wren    | 72 ± 11 | 66 ± 11 | 37 ± 10 | 40 ± 9   | 45 ± 9    | 39 ± 10 |
| dart    | 71 ± 10 | 56 ± 11 | 58 ± 14 | 39 ± 10  | 27 ± 9    | 49 ± 10 |
| anvil   | 31 ± 12 | 20 ± 8  | 78 ± 8  | 57 ± 10  | 71 ± 13   | 43 ± 11 |
| kestrel | 45 ± 12 | 36 ± 9  | 58 ± 9  | 48 ± 9   | 62 ± 15   | 51 ± 11 |
| lark    | 48 ± 13 | 54 ± 13 | 59 ± 11 | 36 ± 11  | 48 ± 10   | 54 ± 10 |
| shrike  | 18 ± 10 | 28 ± 11 | 86 ± 8  | 67 ± 10  | 30 ± 9    | 68 ± 11 |
| bastion | 43 ± 11 | 57 ± 12 | 61 ± 11 | 43 ± 10  | 36 ± 9    | 60 ± 10 |
| halberd | 43 ± 10 | 57 ± 12 | 58 ± 11 | 61 ± 9   | 39 ± 11   | 42 ± 10 |
| rookery | 47 ± 11 | 33 ± 10 | 39 ± 9  | 68 ± 9   | 63 ± 9    | 49 ± 10 |
| gantry  | 34 ± 11 | 26 ± 10 | 38 ± 10 | 64 ± 10  | 71 ± 9    | 67 ± 10 |

**Part sizes.** One to three Larks whose mounts of one kind are filled with parts no larger than S, M or L, against fleets of about the same scrap; cost differences taken out. 700 battles a row. 50 = as good as the other sizes.

| part    | against      | S       | M       | L       |
| ------- | ------------ | ------- | ------- | ------- |
| gun     | small ships  | 62 ± 6  | 44 ± 6  | 44 ± 6  |
|         | same class   | 42 ± 6  | 47 ± 6  | 62 ± 6  |
|         | bigger ships | 5 ± 17  | 75 ± 21 | 86 ± 15 |
|         | carriers     | 37 ± 8  | 41 ± 9  | 72 ± 10 |
| beam    | small ships  | 52 ± 7  | 47 ± 6  | 51 ± 6  |
|         | same class   | 16 ± 12 | 56 ± 13 | 81 ± 8  |
|         | bigger ships | 15 ± 32 | 43 ± 31 | 88 ± 15 |
|         | carriers     | 58 ± 47 | 48 ± 47 | 44 ± 46 |
| missile | small ships  | 38 ± 6  | 55 ± 6  | 58 ± 6  |
|         | same class   | 30 ± 6  | 60 ± 6  | 61 ± 6  |
|         | bigger ships | 37 ± 12 | 57 ± 10 | 56 ± 10 |
|         | carriers     | 34 ± 14 | 72 ± 17 | 43 ± 17 |
| pd      | small ships  | 54 ± 10 | 48 ± 10 | 47 ± 10 |
|         | same class   | 72 ± 33 | 39 ± 41 | 39 ± 41 |
|         | bigger ships | 51 ± 44 | 49 ± 44 | 49 ± 44 |
|         | carriers     | 17 ± 17 | 67 ± 15 | 70 ± 15 |
| emitter | small ships  | 46 ± 6  | 52 ± 6  | 52 ± 6  |
|         | same class   | 40 ± 6  | 51 ± 6  | 59 ± 6  |
|         | bigger ships | 45 ± 12 | 47 ± 11 | 59 ± 10 |
|         | carriers     | 45 ± 17 | 56 ± 19 | 49 ± 18 |
| armour  | small ships  | 24 ± 5  | 61 ± 6  | 67 ± 6  |
|         | same class   | 24 ± 6  | 62 ± 6  | 67 ± 6  |
|         | bigger ships | 19 ± 11 | 62 ± 10 | 72 ± 8  |
|         | carriers     | 25 ± 9  | 71 ± 13 | 55 ± 13 |
| booster | small ships  | 40 ± 8  | 53 ± 7  | 57 ± 7  |
|         | same class   | 42 ± 22 | 59 ± 16 | 48 ± 18 |
|         | bigger ships | 41 ± 42 | 38 ± 42 | 71 ± 34 |
|         | carriers     | 55 ± 47 | 47 ± 47 | 47 ± 47 |
| sensor  | small ships  | 47 ± 11 | 45 ± 11 | 58 ± 10 |
|         | same class   | 51 ± 43 | 50 ± 43 | 50 ± 43 |
|         | bigger ships | 52 ± 44 | 49 ± 43 | 49 ± 43 |
|         | carriers     | 52 ± 45 | 49 ± 45 | 49 ± 45 |

**What each part is worth.** The same ships with and without every part of one kind and size, 60 battles a row. "wins" is how often the ships that kept it win; "dearer by" is what it added to their cost.

| part          | drafts using it  | wins    | dearer by % | scrap each |
| ------------- | ---------------- | ------- | ----------- | ---------- |
| generator_s   | 730              | 88 ± 9  | 3           | 8          |
| generator_m   | 555              | 98 ± 5  | 4           | 30         |
| generator_l   | 456              | 100 ± 4 | 5           | 70         |
| battery_s     | 531              | 51 ± 13 | 0           | 5          |
| battery_m     | 194              | 50 ± 13 | 1           | 18         |
| battery_l     | 17               | 53 ± 13 | 1           | 40         |
| battery_long  | 216              | 52 ± 13 | 1           | 27         |
| engine_s      | 738              | 68 ± 12 | 3           | 9          |
| engine_m      | 716              | 75 ± 11 | 8           | 34         |
| engine_l      | 583              | 76 ± 11 | 8           | 78         |
| fuel_s        | 547              | 48 ± 13 | 1           | 3          |
| fuel_m        | 384              | 44 ± 13 | 0           | 10         |
| fuel_l        | 313              | 62 ± 12 | 1           | 22         |
| fuel_long     | 253              | 46 ± 13 | 1           | 15         |
| shield_core_s | 618              | 60 ± 12 | 4           | 12         |
| shield_core_m | 682              | 72 ± 12 | 8           | 46         |
| shield_core_l | 457              | 95 ± 7  | 14          | 104        |
| ammo_s        | 229              | 57 ± 13 | 1           | 5          |
| ammo_m        | 228              | 62 ± 12 | 1           | 18         |
| ammo_l        | 392              | 90 ± 8  | 2           | 40         |
| ammo_long     | 349              | 90 ± 8  | 3           | 27         |
| computer_s    | 768              | 51 ± 13 | 2           | 20         |
| computer_m    | 312              | 98 ± 6  | 10          | 70         |
| computer_l    | 456              | 88 ± 9  | 5           | 160        |
| repair_s      | 654              | 52 ± 13 | 2           | 14         |
| repair_m      | 497              | 72 ± 11 | 5           | 50         |
| hangar_m      | 19               | 74 ± 11 | 1           | 55         |
| hangar_l      | 120              | 99 ± 5  | 12          | 120        |
| hangar_long   | 18               | 82 ± 10 | 2           | 80         |
| bomb_bay_m    | 42               | 53 ± 13 | 4           | 34         |
| bomb_bay_long | 144              | 67 ± 12 | 6           | 50         |
| gun_s         | 230              | 89 ± 9  | 2           | 14         |
| gun_m         | 537              | 90 ± 8  | 4           | 45         |
| gun_l         | 325              | 100 ± 4 | 6           | 110        |
| beam_s        | 94               | 92 ± 8  | 3           | 22         |
| beam_m        | 180              | 88 ± 9  | 4           | 70         |
| beam_l        | 159              | 97 ± 6  | 7           | 160        |
| pd_s          | 35               | 66 ± 12 | 1           | 16         |
| pd_m          | 19               | 82 ± 10 | 1           | 48         |
| missile_s     | 88               | 89 ± 9  | 6           | 18         |
| missile_m     | 276              | 98 ± 6  | 9           | 55         |
| missile_l     | 180              | 94 ± 7  | 7           | 130        |
| booster_s     | 45               | 72 ± 12 | 4           | 14         |
| booster_m     | 86               | 76 ± 11 | 5           | 44         |
| booster_l     | 48               | 82 ± 10 | 5           | 100        |
| emitter_s     | 255              | 95 ± 7  | 4           | 18         |
| emitter_m     | 341              | 98 ± 6  | 5           | 52         |
| emitter_l     | 96               | 100 ± 4 | 7           | 120        |
| sensor_s      | 72               | 59 ± 12 | 1           | 16         |
| sensor_m      | no draft uses it |         |             |            |
| sensor_l      | no draft uses it |         |             |            |
| armour_s      | 268              | 78 ± 11 | 2           | 10         |
| armour_m      | 208              | 91 ± 8  | 2           | 30         |
| armour_l      | 62               | 96 ± 6  | 4           | 70         |

**Computers**, same hull, the yard filling in around each, corrected to equal scrap. 240 battles a row.

| hull    | S       | M       | L       | gunner  | pilot  |
| ------- | ------- | ------- | ------- | ------- | ------ |
| wren    | 8 ± 7   | 67 ± 11 | 83 ± 10 | 21 ± 9  | 82 ± 8 |
| dart    | 10 ± 7  | 55 ± 11 | 81 ± 9  | 36 ± 10 | 76 ± 8 |
| anvil   | 6 ± 6   | 70 ± 10 | 75 ± 10 | 36 ± 11 | 81 ± 7 |
| kestrel | 30 ± 10 | 60 ± 9  | 58 ± 11 | 36 ± 8  | 68 ± 8 |
| lark    | 17 ± 7  | 63 ± 8  | 69 ± 8  | 46 ± 9  | 61 ± 8 |
| shrike  | 19 ± 8  | 48 ± 9  | 79 ± 8  | 41 ± 9  | 65 ± 8 |
| bastion | 27 ± 8  | 55 ± 8  | 64 ± 8  | 56 ± 8  | 50 ± 8 |
| halberd | 15 ± 7  | 62 ± 9  | 77 ± 8  | 31 ± 9  | 70 ± 8 |
| rookery | 9 ± 6   | 71 ± 9  | 82 ± 7  | 29 ± 9  | 70 ± 9 |
| gantry  | 26 ± 8  | 64 ± 8  | 59 ± 8  | 47 ± 8  | 56 ± 8 |

**How computers fly.** The same ships with each computer against the same enemy, one against one, 30 battles a row, until the first computer is hit. "Leaves a straight line" is how far the ship is, after 1.5 seconds, from where its course pointed.

| hull    | computer        | leaves a straight line by | slips sideways at | its shots hit | shots at it hit |
| ------- | --------------- | ------------------------- | ----------------- | ------------- | --------------- |
| wren    | Small computer  | 8.8                       | 1.3               | 46%           | 53%             |
| wren    | Medium computer | 8.6                       | 3.1               | 48%           | 48%             |
| wren    | Large computer  | 10.4                      | 7.6               | 54%           | 47%             |
| wren    | Gunner computer | 7.2                       | 1.1               | 52%           | 57%             |
| wren    | Pilot computer  | 11.3                      | 6.7               | 47%           | 47%             |
| lark    | Small computer  | 5.0                       | 0.9               | 44%           | 53%             |
| lark    | Medium computer | 6.2                       | 2.5               | 49%           | 52%             |
| lark    | Large computer  | 8.0                       | 5.4               | 49%           | 50%             |
| lark    | Gunner computer | 5.1                       | 0.9               | 49%           | 52%             |
| lark    | Pilot computer  | 8.2                       | 5.0               | 44%           | 49%             |
| halberd | Small computer  | 4.2                       | 0.7               | 62%           | 73%             |
| halberd | Medium computer | 5.3                       | 1.9               | 66%           | 71%             |
| halberd | Large computer  | 6.7                       | 4.0               | 67%           | 68%             |
| halberd | Gunner computer | 4.2                       | 0.7               | 68%           | 72%             |
| halberd | Pilot computer  | 6.8                       | 3.8               | 62%           | 70%             |

**Orders.** The same squad on both sides, each told something at random at every range. 1200 battles in the first column, 600 in each of the others.

| order      | any    | destroyers | corvettes | with carriers | gas giant | beams  | missiles | mixed sizes |
| ---------- | ------ | ---------- | --------- | ------------- | --------- | ------ | -------- | ----------- |
| close in   | 59 ± 6 | 52 ± 8     | 53 ± 8    | 61 ± 8        | 61 ± 7    | 73 ± 7 | 50 ± 8   | 66 ± 9      |
| hold range | 43 ± 6 | 45 ± 8     | 29 ± 8    | 54 ± 8        | 45 ± 8    | 36 ± 8 | 54 ± 8   | 42 ± 9      |
| keep away  | 45 ± 6 | 51 ± 8     | 51 ± 9    | 37 ± 8        | 43 ± 8    | 46 ± 9 | 54 ± 9   | 61 ± 8      |
| flank      | 54 ± 6 | 55 ± 8     | 65 ± 8    | 53 ± 8        | 57 ± 8    | 64 ± 7 | 52 ± 9   | 51 ± 9      |
| get above  | 50 ± 6 | 53 ± 8     | 57 ± 9    | 45 ± 8        | 51 ± 8    | 45 ± 9 | 46 ± 9   | 45 ± 8      |
| get below  | 53 ± 6 | 52 ± 9     | 43 ± 10   | 59 ± 8        | 52 ± 8    | 42 ± 8 | 50 ± 8   | 47 ± 9      |
| escort     | 46 ± 5 | 42 ± 8     | 53 ± 9    | 41 ± 8        | 41 ± 8    | 42 ± 8 | 45 ± 9   | 39 ± 9      |

| order          | any    | destroyers | corvettes | with carriers | gas giant | beams  | missiles | mixed sizes |
| -------------- | ------ | ---------- | --------- | ------------- | --------- | ------ | -------- | ----------- |
| nearest        | 51 ± 5 | 43 ± 7     | 48 ± 8    | 40 ± 7        | 50 ± 7    | 39 ± 7 | 46 ± 8   | 44 ± 8      |
| biggest        | 54 ± 5 | 44 ± 8     | 32 ± 8    | 57 ± 7        | 61 ± 7    | 45 ± 8 | 46 ± 8   | 77 ± 6      |
| weakest        | 44 ± 5 | 56 ± 7     | 61 ± 8    | 58 ± 7        | 45 ± 7    | 68 ± 7 | 55 ± 8   | 32 ± 7      |
| most dangerous | 56 ± 5 | 62 ± 8     | 53 ± 8    | 64 ± 7        | 56 ± 7    | 48 ± 8 | 45 ± 8   | 67 ± 8      |
| fighters       | 53 ± 5 | 49 ± 7     | 56 ± 8    | 43 ± 8        | 44 ± 7    | 41 ± 8 | 53 ± 8   | 40 ± 8      |
| same as leader | 43 ± 5 | 47 ± 7     | 50 ± 8    | 38 ± 7        | 43 ± 7    | 59 ± 7 | 55 ± 8   | 37 ± 8      |

| order         | any    | destroyers | corvettes | with carriers | gas giant | beams   | missiles | mixed sizes |
| ------------- | ------ | ---------- | --------- | ------------- | --------- | ------- | -------- | ----------- |
| fire all      | 74 ± 4 | 82 ± 9     | 88 ± 7    | 81 ± 9        | 78 ± 7    | 74 ± 17 | 90 ± 5   | 88 ± 11     |
| save ammo     | 70 ± 5 | 74 ± 13    | 43 ± 17   | 84 ± 9        | 74 ± 9    | 87 ± 11 | 85 ± 7   | 79 ± 16     |
| guns only     | 59 ± 6 | 79 ± 11    | 95 ± 4    | 70 ± 14       | 69 ± 10   | 90 ± 9  | 16 ± 10  | 83 ± 14     |
| missiles only | 9 ± 4  | 2 ± 5      | 1 ± 3     | 2 ± 5         | 4 ± 5     | 1 ± 4   | 10 ± 7   | 1 ± 5       |

**Places.** Mixed squads of 7,000 scrap, 1200 battles in each place.

| style          | clear   | dust    | rocks   | ice     | giant   | wreckfield |
| -------------- | ------- | ------- | ------- | ------- | ------- | ---------- |
| Balanced       | 55 ± 10 | 54 ± 10 | 52 ± 10 | 50 ± 10 | 51 ± 10 | 51 ± 10    |
| Gun line       | 52 ± 10 | 65 ± 9  | 42 ± 9  | 45 ± 9  | 46 ± 9  | 50 ± 10    |
| Lancer         | 45 ± 11 | 20 ± 7  | 49 ± 11 | 54 ± 11 | 44 ± 11 | 49 ± 11    |
| Missile ship   | 61 ± 9  | 61 ± 10 | 53 ± 10 | 45 ± 10 | 67 ± 9  | 63 ± 9     |
| Brawler        | 36 ± 10 | 45 ± 11 | 47 ± 11 | 61 ± 10 | 34 ± 10 | 35 ± 10    |
| Bulwark        | 67 ± 9  | 70 ± 9  | 64 ± 9  | 58 ± 10 | 59 ± 10 | 55 ± 10    |
| Skirmisher     | 33 ± 10 | 31 ± 9  | 49 ± 11 | 46 ± 11 | 41 ± 10 | 38 ± 10    |
| Carrier        | 45 ± 7  | 41 ± 7  | 44 ± 7  | 49 ± 7  | 49 ± 7  | 42 ± 7     |
| Bomber         | 57 ± 14 | 66 ± 13 | 50 ± 14 | 42 ± 13 | 59 ± 13 | 68 ± 12    |
| median seconds | 80      | 95      | 87      | 89      | 81      | 82         |
| timed out %    | 2       | 9       | 4       | 6       | 2       | 2          |

**Ambush.** The same ships on both sides, one side lying in wait. 300 battles a row.

| place      | ships              | ambusher wins | seconds | timed out |
| ---------- | ------------------ | ------------- | ------- | --------- |
| dust       | one destroyer each | 70 ± 5        | 62      | 6%        |
| dust       | squads             | 59 ± 6        | 98      | 21%       |
| rocks      | one destroyer each | 71 ± 5        | 44      | 0%        |
| rocks      | squads             | 61 ± 6        | 87      | 10%       |
| ice        | one destroyer each | 64 ± 5        | 48      | 0%        |
| ice        | squads             | 59 ± 6        | 89      | 12%       |
| giant      | one destroyer each | 68 ± 5        | 45      | 0%        |
| giant      | squads             | 69 ± 5        | 79      | 5%        |
| wreckfield | one destroyer each | 67 ± 5        | 41      | 0%        |
| wreckfield | squads             | 68 ± 5        | 83      | 6%        |

**Raids in one pass.** How often the walls come down, and what is left of the raiders. 60 battles a cell. Guarded = one destroyer in the dock.

| raiders                      | scrap | depot or slip             | slip, guarded            | yard                     | yard, guarded            | foundry                  |
| ---------------------------- | ----- | ------------------------- | ------------------------ | ------------------------ | ------------------------ | ------------------------ |
| 2 bombers + destroyer        | 4244  | 100% down, 97% hull left  | 100% down, 61% hull left | 100% down, 79% hull left | 100% down, 30% hull left | 100% down, 37% hull left |
| 2 fast bombers + 2 corvettes | 3066  | 100% down, 97% hull left  | 97% down, 17% hull left  | 100% down, 76% hull left | 50% down, 1% hull left   | 73% down, 11% hull left  |
| 4 bombers, no escort         | 4095  | 100% down, 98% hull left  | 100% down, 56% hull left | 100% down, 92% hull left | 100% down, 35% hull left | 100% down, 76% hull left |
| 2 destroyers                 | 4336  | 100% down, 100% hull left | 98% down, 77% hull left  | 100% down, 72% hull left | 90% down, 21% hull left  | 58% down, 2% hull left   |
| 2 lancers                    | 4610  | 100% down, 98% hull left  | 98% down, 70% hull left  | 87% down, 19% hull left  | 0% down, 7% hull left    | 0% down, 0% hull left    |
| 2 missile destroyers         | 4241  | 100% down, 97% hull left  | 100% down, 66% hull left | 100% down, 76% hull left | 67% down, 19% hull left  | 67% down, 9% hull left   |
| 5 corvettes                  | 3032  | 100% down, 82% hull left  | 48% down, 9% hull left   | 42% down, 1% hull left   | 0% down, 0% hull left    | 0% down, 0% hull left    |
| 1 cruiser                    | 3828  | 100% down, 100% hull left | 88% down, 48% hull left  | 98% down, 26% hull left  | 7% down, 1% hull left    | 2% down, 0% hull left    |
| 1 carrier                    | 4108  | 100% down, 100% hull left | 98% down, 79% hull left  | 100% down, 70% hull left | 8% down, 25% hull left   | 0% down, 2% hull left    |

**How long battles last**, seconds. 120 battles a row.

| battle        | shortest tenth | middle | longest tenth | timed out | draws |
| ------------- | -------------- | ------ | ------------- | --------- | ----- |
| wren 1 v 1    | 31             | 43     | 66            | 0%        | 7%    |
| wren 4 v 4    | 43             | 58     | 76            | 0%        | 1%    |
| dart 1 v 1    | 39             | 50     | 73            | 0%        | 8%    |
| dart 4 v 4    | 51             | 65     | 84            | 1%        | 1%    |
| anvil 1 v 1   | 20             | 34     | 63            | 2%        | 4%    |
| anvil 4 v 4   | 36             | 49     | 74            | 0%        | 2%    |
| kestrel 1 v 1 | 30             | 49     | 93            | 3%        | 6%    |
| kestrel 4 v 4 | 46             | 64     | 116           | 9%        | 12%   |
| lark 1 v 1    | 33             | 52     | 80            | 0%        | 5%    |
| lark 4 v 4    | 44             | 63     | 88            | 0%        | 0%    |
| shrike 1 v 1  | 40             | 58     | 81            | 0%        | 2%    |
| shrike 4 v 4  | 55             | 78     | 100           | 1%        | 1%    |
| bastion 1 v 1 | 31             | 47     | 76            | 0%        | 3%    |
| bastion 4 v 4 | 54             | 72     | 97            | 1%        | 3%    |
| halberd 1 v 1 | 56             | 83     | 103           | 1%        | 6%    |
| halberd 4 v 4 | 72             | 95     | 120           | 18%       | 18%   |
| rookery 1 v 1 | 74             | 94     | 116           | 4%        | 8%    |
| rookery 4 v 4 | 83             | 101    | 120           | 18%       | 18%   |
| gantry 1 v 1  | 78             | 95     | 111           | 2%        | 8%    |
| gantry 4 v 4  | 86             | 109    | 120           | 26%       | 27%   |

**Fair to both sides.** The same ships on both sides; how often side 0 wins. 1000 battles a row.

| battle        | side 0 wins |
| ------------- | ----------- |
| one ship each | 49 ± 3      |
| squads        | 50 ± 3      |

**Answers.** Drafts meant to beat a style they have seen, against an ordinary balanced draft; at equal scrap. 60 battles a cell.

| seen                 | balanced draft | `counter` | `counter_tried` |
| -------------------- | -------------- | --------- | --------------- |
| wren Balanced        | 48 ± 13        | 40 ± 12   | 57 ± 12         |
| wren Gun line        | 57 ± 13        | 62 ± 12   | 72 ± 12         |
| wren Lancer          | 53 ± 13        | 48 ± 13   | 57 ± 13         |
| wren Missile ship    | 71 ± 12        | 76 ± 11   | 76 ± 11         |
| wren Brawler         | 60 ± 12        | 69 ± 12   | 77 ± 11         |
| wren Bulwark         | 61 ± 12        | 51 ± 13   | 83 ± 10         |
| wren Skirmisher      | 67 ± 12        | 52 ± 13   | 61 ± 12         |
| lark Balanced        | 51 ± 13        | 66 ± 12   | 55 ± 13         |
| lark Gun line        | 57 ± 12        | 69 ± 11   | 67 ± 12         |
| lark Lancer          | 43 ± 12        | 52 ± 13   | 57 ± 13         |
| lark Missile ship    | 66 ± 12        | 41 ± 12   | 50 ± 13         |
| lark Brawler         | 58 ± 12        | 48 ± 13   | 55 ± 13         |
| lark Bulwark         | 54 ± 13        | 51 ± 13   | 60 ± 12         |
| lark Skirmisher      | 43 ± 12        | 40 ± 12   | 56 ± 13         |
| bastion Balanced     | 55 ± 13        | 34 ± 12   | 75 ± 11         |
| bastion Gun line     | 59 ± 12        | 62 ± 12   | 87 ± 9          |
| bastion Lancer       | 9 ± 8          | 11 ± 8    | 59 ± 12         |
| bastion Missile ship | 76 ± 11        | 81 ± 11   | 82 ± 10         |
| bastion Brawler      | 49 ± 13        | 54 ± 13   | 64 ± 12         |
| bastion Bulwark      | 65 ± 12        | 50 ± 13   | 97 ± 6          |
| bastion Skirmisher   | 45 ± 13        | 57 ± 13   | 67 ± 12         |
| mean                 | 55             | 53        | 67              |

**The Foreman's copies** against the ships they were copied from. 400 battles a row.

| copied from          | hull    | Foreman wins | costs more by |
| -------------------- | ------- | ------------ | ------------- |
| finished drafts      | wren    | 56 ± 5       | +2%           |
| finished drafts      | lark    | 50 ± 5       | +1%           |
| finished drafts      | bastion | 61 ± 5       | +1%           |
| half-finished drafts | wren    | 73 ± 4       | +9%           |
| half-finished drafts | lark    | 62 ± 5       | +4%           |
| half-finished drafts | bastion | 72 ± 4       | +4%           |

## The map
`sdsim war missions --n 12` and `sdsim war missions --campaign --n 12 --minutes 120`, journeyman, the computer on both sides.
The times and the conquest figures below are from before the last change of battle numbers. Since then: each mission was played twelve times and won at least ten,
all but Two Kettles (10), The Crucible, Dead Weight and Short Commons (11) every time; and two campaigns of two reached the end.

- All twelve campaigns reached the end. No mission stands still. Lost missions were tried again, up to three times.
- Map minutes to win, shortest / middle / longest of twelve: Clocking Off 2/2/2, Slip Four 5/6/7, Finders 7/8/10, Kiln 8/10/14, Dust Rules 7/8/10, Dead Weight 6/7/7,
  Marked Drawings 8/30/44, Two Kettles 11/16/18, The Foreman 9/17/46, Night Shift 9/9/9, Short Commons 10/14/16, The Crucible 13/22/41.
  In campaigns the Crucible took up to 69 minutes.
- That is about two and a half hours of map time for the computer, which never pauses, draws or watches. The missions' own estimates for a person add up to
  eleven hours. **No person has timed them.**
- Won out of twelve: all twelve, but Dust Rules, Dead Weight and The Foreman 11 and Short Commons 10.
- **Conquest, who moves first.** 400 small wars, half with the two places exchanged: side 0 won 48 ± 5%. The place side 0 usually starts in won 45 ± 5%, so there may be a
  small lean left in the maps. 120 medium wars: 49 ± 9%. Before the fix side 0 won 22 of 60.
- **Challenges.** Bronze, silver and gold can each be won in all 24 by an ordinary draft; each was tried with more than 500 fleets. After the last change of numbers
  First Coat, She Pulls to Port, The Long Arm and The Last Shift needed new limits or medals.
