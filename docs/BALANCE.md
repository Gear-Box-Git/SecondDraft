# Balance report

What wins, measured by the computer. Written from `sdsim balance report`; mixed squads (6,000 battles), hulls (3,000), styles (800 a row), part sizes (700),
places (1,200) and the Foreman (400) were run longer with `--n`. Turning points come from `sdsim turns --n 300` and `sdsim turns place --n 200`. Every design here was drafted by the yard, not by a person, so this says how the rules lean,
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
- **Turning points happen.** In small fleet fights the main computer used to be lost in 22 to 43% of battles and was hardly ever told. Now it is lost in 42 to 71%, and
  "Main computer hit" is a key moment in 23 to 49%. In 23 to 47% the ship flew on for eight seconds or more on its backup, against an aim of about one in three.
- **Where the computer sits matters.** Deep inside, a Lark's is lost in 2% of duels, at the plating in 27%; a Bastion's 2 and 33%. The wins move less: 53 against 36% on a Bastion,
  4 to 6 points, within the margin, on Wrens and Shrikes, nothing on the others. Anvils lose theirs two times in three wherever it sits.
- **Ships keep apart.** Checked with the real models over 60 battles, one hull reached into another in 0.08% of moments, as grazes. Before, it was 10.3%.
- **Time runs out less.** Kestrel styles 17% (was 32), Halberds and Gantries 0% (were 9 and 6). Four a side, no hull is above 6% (was up to 26%).
- **Styles on one hull** (`Style::suits` says which are sensible): 61 of 64 cells lie between 40 and 60%. The others are Kestrel bombers (63%), Wren bulwarks (62%)
  and Dart bulwarks (38%), all within the margin of the band.
- **Hulls**: 41 to 56% against each other, 41 to 60% in mixed squads. The Wren there is at 60 ± 10% (was 71).
- **Styles in mixed squads**: 40 to 61%, Bulwarks at the top and Carriers at the bottom. Skirmishers 43% (was 35).
- **Light guns have a job.** On the same ship they beat bigger guns against corvettes and bombers (63 ± 6% against 38 and 49%) and lose badly to cruisers (8%).
- **Computers show.** Side slip roughly doubles or trebles from small to medium and doubles again to large: 1.0, 2.6 and 5.5 m/s on a Lark.
- **Orders** about where to go and whom to shoot lie between 45 and 58% overall, and change places with the fleet: "weakest" is best with beams and missiles and poor
  among mixed sizes, where "most dangerous" and "biggest" are best.
- **Ambush** wins 58 to 71% at equal strength. **Answers** from `counter_tried` win about 62% on average, against 46% for an ordinary draft in the same seat.
- **The Foreman** wins 50 to 59% against a finished drawing with the ship he copied from it, 63 to 69% against a half-finished one.
- **Advice helps those who need it.** Every piece of advice was taken, one at a time, and the battle fought again 12 times before and after. On half-finished squads
  one change to one ship raised the chance to win by 7.0 ± 1.3 points (200 battles, 909 changes) and by 7.1 ± 1.2 on other dice (906 changes). On squads that
  were already finished it was worth little or nothing: +1.5 ± 1.3 and -0.3 ± 1.2. Repeat with `sdsim advice --n 200 [--finished]`.
- **Challenges**: gold was reached on all 24 with drafted fleets, though on No Shells and Wasps at a Picnic only once in some 520 tries.

## Known soft spots
- By place, at 7,000 scrap: Bulwarks win 78% in burning dust and 75% in the wreckfield, Lancers 14% in dust, Carriers 32 to 40% everywhere, Skirmishers 32 to 40% but in ice.
- Weapons taken alone still lean by hull. Shrikes: guns 35% (was 18), beams 59% (was 86), but rails 28%. Wrens and Darts want guns or rails (75 to 90%) and do badly with
  missiles and torpedoes (24 to 32%). Anvils like beams (81%) and not rails (30%); Rookeries do badly with beams alone (19%, was 39), Bastions with torpedoes (20%).
- Small side plates on a mount that would take larger ones are poor (about 25%).
- Kestrel styles still run to time in 17% of fights.
- `counter`, without practice fights, is no better than an ordinary draft (48 against 46%). Use `counter_tried` where there is time.
- Five corvettes take depots and unguarded slips only, and two lancers seldom get through a yard (18%, was 87).

## Turning points
300 battles a column, in every place. "Before" is the rules as they stood at the second review.

| happened, before → after | one against one | two against two | four against four | squads of 4,500 | squads of 10,000 |
| --- | --- | --- | --- | --- | --- |
| main computer lost | 8% → 18% | 22% → 42% | 43% → 60% | 42% → 71% | 69% → 92% |
| stores cut off | 3% → 3% | 4% → 5% | 9% → 9% | 10% → 13% | 19% → 28% |
| store exploded | 50% → 47% | 79% → 85% | 98% → 99% | 79% → 83% | 99% → 99% |
| guns silent after a hit | 15% → 17% | 35% → 35% | 51% → 56% | 39% → 48% | 72% → 78% |
| power lost to a hit | 40% → 39% | 69% → 67% | 87% → 93% | 87% → 87% | 97% → 98% |
| adrift | 4% → 6% | 9% → 16% | 19% → 26% | 18% → 31% | 33% → 58% |
| time ran out | 2% → 0% | 3% → 0% | 3% → 0% | 2% → 0% | 2% → 0% |

| told as a key moment, before → after | one against one | two against two | four against four | squads of 4,500 | squads of 10,000 |
| --- | --- | --- | --- | --- | --- |
| main computer lost | 4% → 9% | 7% → 23% | 9% → 25% | 12% → 49% | 13% → 60% |
| stores cut off | 0% → 2% | 0% → 3% | 0% → 3% | 1% → 6% | 1% → 14% |
| store exploded | 30% → 22% | 46% → 49% | 44% → 66% | 45% → 44% | 52% → 64% |
| guns silent after a hit | 0% → 5% | 0% → 17% | 0% → 22% | 0% → 22% | 0% → 40% |
| power lost to a hit | 38% → 32% | 40% → 35% | 46% → 53% | 58% → 62% | 51% → 70% |
| adrift | 3% → 5% | 5% → 9% | 12% → 20% | 11% → 17% | 25% → 34% |

As they are now, in full:

**Turning points.** 300 battles a column, in every place. The first number is how often it happened to somebody; in brackets, how often it was picked as a key moment.

| in how many battles                      | one against one | two against two | four against four | squads of 4,500 | squads of 10,000 |
| ---------------------------------------- | --------------- | --------------- | ----------------- | --------------- | ---------------- |
| main computer lost                       | 18% (9%)        | 42% (23%)       | 60% (25%)         | 71% (49%)       | 92% (60%)        |
| backup, aim down 12 or more              | 9% (0%)         | 27% (0%)        | 36% (0%)          | 55% (0%)        | 72% (0%)         |
| no computer left                         | 5% (0%)         | 15% (0%)        | 25% (0%)          | 28% (0%)        | 53% (0%)         |
| store exploded                           | 47% (22%)       | 85% (49%)       | 99% (66%)         | 83% (44%)       | 99% (64%)        |
| stores cut off                           | 3% (2%)         | 5% (3%)         | 9% (3%)           | 13% (6%)        | 28% (14%)        |
| guns silent after a hit                  | 17% (5%)        | 35% (17%)       | 56% (22%)         | 48% (22%)       | 78% (40%)        |
| power lost to a hit                      | 39% (32%)       | 67% (35%)       | 93% (53%)         | 87% (62%)       | 98% (70%)        |
| adrift without power                     | 0% (0%)         | 1% (0%)         | 1% (0%)           | 4% (0%)         | 10% (0%)         |
| adrift                                   | 6% (5%)         | 16% (9%)        | 26% (20%)         | 31% (17%)       | 58% (34%)        |
| computer lost and the ship fought on 8 s | 11%             | 23%             | 30%               | 47%             | 63%              |
| computers lost, of all ships             | 9%              | 13%             | 12%               | 26%             | 25%              |
| ship fought on 8 s or more after that    | 61%             | 54%             | 42%               | 52%             | 41%              |
| the side that lost one first still won   | 6%              | 20%             | 32%               | 39%             | 44%              |
| time ran out                             | 0%              | 0%              | 0%                | 0%              | 0%               |

**The first key moment** is about:

| first moment    | one against one | two against two | four against four | squads of 4,500 | squads of 10,000 |
| --------------- | --------------- | --------------- | ----------------- | --------------- | ---------------- |
| power           | 4%              | 11%             | 15%               | 22%             | 24%              |
| main computer   | 0%              | 7%              | 5%                | 16%             | 19%              |
| a shield down   | 72%             | 32%             | 17%               | 23%             | 9%               |
| an explosion    | 7%              | 31%             | 45%               | 21%             | 28%              |
| a gun shot away | 1%              | 3%              | 0%                | 2%              | 0%               |
| fighters away   | 3%              | 1%              | 1%                | 1%              | 0%               |
| a ship lost     | 4%              | 1%              | 0%                | 0%              | 0%               |
| a ship adrift   | 0%              | 3%              | 4%                | 5%              | 6%               |
| a ship got away | 0%              | 0%              | 0%                | 0%              | 0%               |
| a collision     | 5%              | 2%              | 3%                | 0%              | 3%               |
| ammo cut off    | 0%              | 1%              | 1%                | 0%              | 2%               |
| something else  | 3%              | 9%              | 9%                | 9%              | 10%              |

**Where the computer sits.** The same ships against the same enemies, 200 battles a cell, with the main computer changed over with another room of its size: as deep, or as near the plating, as the drawing allows.

| hull    | lost, deep | lost, at the plating | won, deep | won, at the plating |
| ------- | ---------- | -------------------- | --------- | ------------------- |
| wren    | 32%        | 41%                  | 44%       | 38%                 |
| anvil   | 70%        | 66%                  | 43%       | 42%                 |
| lark    | 2%         | 27%                  | 43%       | 42%                 |
| shrike  | 8%         | 29%                  | 52%       | 48%                 |
| bastion | 2%         | 33%                  | 53%       | 36%                 |
| halberd | 1%         | 7%                   | 53%       | 54%                 |
| gantry  | 13%        | 22%                  | 52%       | 52%                 |

Before, with 150 battles a cell, the main computer was lost (deep, at the plating): Wren 11 and 17%, Anvil 34 and 45%, Lark 1 and 10%, Shrike 6 and 16%, Bastion 2 and 10%,
Halberd 0 and 3%, Gantry 1 and 6%.

## Tables

**Mixed squads.** 6000 battles between random squads of equal scrap (4,500, 7,000 or 10,000) in every place; median 82 s, 0% timed out, 2% drawn in all. Each number is the chance of a squad made only of that hull or style against the average squad. A tenth more scrap makes an even fight 79%.

| hull    | win %   |
| ------- | ------- |
| wren    | 60 ± 10 |
| dart    | 54 ± 11 |
| anvil   | 42 ± 8  |
| kestrel | 55 ± 9  |
| lark    | 49 ± 5  |
| shrike  | 54 ± 5  |
| bastion | 59 ± 4  |
| halberd | 44 ± 4  |
| rookery | 41 ± 4  |
| gantry  | 43 ± 4  |

| style        | win %  |
| ------------ | ------ |
| Balanced     | 57 ± 4 |
| Gun line     | 59 ± 4 |
| Lancer       | 45 ± 5 |
| Missile ship | 46 ± 4 |
| Brawler      | 51 ± 5 |
| Bulwark      | 61 ± 4 |
| Skirmisher   | 43 ± 5 |
| Carrier      | 40 ± 3 |
| Bomber       | 49 ± 6 |

**Hulls: fleets of one hull against fleets of another, at equal scrap, every place.** 3000 battles, median 71 s, 0% timed out. Cells are plain shares and rough.

| hull    | win %  | wren | dart | anvil | kestrel | lark | shrike | bastion | halberd | rookery | gantry |
| ------- | ------ | ---- | ---- | ----- | ------- | ---- | ------ | ------- | ------- | ------- | ------ |
| wren    | 51 ± 5 | -    | 68   | 56    | 70      | 23   | 31     | 10      | 9       | 17      | 7      |
| dart    | 48 ± 4 | 32   | -    | 60    | 70      | 29   | 25     | 19      | 21      | 37      | 21     |
| anvil   | 45 ± 4 | 44   | 40   | -     | 44      | 33   | 40     | 60      | 32      | 59      | 63     |
| kestrel | 41 ± 4 | 30   | 30   | 56    | -       | 52   | 27     | 45      | 52      | 50      | 59     |
| lark    | 51 ± 4 | 77   | 71   | 67    | 48      | -    | 57     | 51      | 36      | 40      | 33     |
| shrike  | 49 ± 4 | 69   | 75   | 60    | 73      | 43   | -      | 38      | 54      | 46      | 42     |
| bastion | 56 ± 4 | 90   | 81   | 40    | 55      | 49   | 62     | -       | 65      | 67      | 57     |
| halberd | 55 ± 4 | 91   | 79   | 68    | 48      | 64   | 46     | 35      | -       | 39      | 35     |
| rookery | 52 ± 4 | 83   | 63   | 41    | 50      | 60   | 54     | 33      | 61      | -       | 69     |
| gantry  | 52 ± 4 | 93   | 79   | 37    | 41      | 67   | 58     | 43      | 65      | 31      | -      |

**Styles, on each hull against the same hull.** 800 battles a row. Only the styles that suit the hull (`Style::suits`); haulers have one.

| hull       | own trade | balanced | gun line | lancer | missiles | brawler | bulwark | skirmisher | seconds | timed out |
| ---------- | --------- | -------- | -------- | ------ | -------- | ------- | ------- | ---------- | ------- | --------- |
| wren x5    |           | 44 ± 6   | 50 ± 6   | 43 ± 7 | 54 ± 6   | 49 ± 6  | 62 ± 7  | 49 ± 6     | 59      | 0%        |
| dart x5    |           | 47 ± 6   | 47 ± 6   | 56 ± 7 | 51 ± 6   | 55 ± 7  | 38 ± 6  | 55 ± 9     | 62      | 0%        |
| anvil x4   | 53 ± 7    | 49 ± 6   | 49 ± 5   |        | 49 ± 7   | 53 ± 5  | 47 ± 5  |            | 68      | 1%        |
| kestrel x4 | 63 ± 5    | 49 ± 5   | 43 ± 5   |        | 50 ± 5   | 49 ± 8  | 45 ± 9  |            | 98      | 17%       |
| lark x3    |           | 49 ± 6   | 57 ± 8   | 53 ± 8 | 48 ± 7   | 49 ± 6  | 42 ± 7  | 53 ± 6     | 64      | 0%        |
| shrike x3  |           | 48 ± 6   | 50 ± 6   | 58 ± 9 | 49 ± 6   | 51 ± 6  | 45 ± 6  | 49 ± 6     | 62      | 0%        |
| bastion x2 |           | 50 ± 6   | 60 ± 6   | 53 ± 6 | 44 ± 6   | 52 ± 6  | 41 ± 6  | 50 ± 6     | 61      | 0%        |
| halberd x2 |           | 57 ± 6   | 45 ± 7   | 47 ± 6 | 46 ± 6   | 48 ± 5  | 52 ± 6  | 55 ± 6     | 89      | 0%        |
| rookery x2 | 43 ± 5    | 44 ± 4   | 56 ± 5   |        | 51 ± 4   |         | 56 ± 5  |            | 95      | 3%        |
| gantry x2  | 45 ± 8    | 41 ± 4   | 55 ± 5   |        | 54 ± 4   |         | 54 ± 6  |            | 89      | 0%        |

**Weapon families**, same hull, same yard filling the inside, corrected to equal scrap. 240 battles a row. Rails and torpedoes need unlocking.

| hull    | guns    | rails   | beams   | missiles | torpedoes | mixed   |
| ------- | ------- | ------- | ------- | -------- | --------- | ------- |
| wren    | 85 ± 9  | 90 ± 7  | 26 ± 11 | 24 ± 9   | 30 ± 10   | 28 ± 10 |
| dart    | 75 ± 10 | 75 ± 9  | 51 ± 14 | 32 ± 9   | 28 ± 9    | 37 ± 10 |
| anvil   | 44 ± 13 | 30 ± 9  | 81 ± 8  | 46 ± 10  | 61 ± 14   | 34 ± 10 |
| kestrel | 31 ± 11 | 47 ± 10 | 61 ± 9  | 63 ± 9   | 65 ± 15   | 35 ± 11 |
| lark    | 44 ± 13 | 67 ± 12 | 47 ± 11 | 34 ± 11  | 58 ± 10   | 50 ± 10 |
| shrike  | 35 ± 12 | 28 ± 10 | 59 ± 12 | 63 ± 10  | 66 ± 9    | 50 ± 10 |
| bastion | 51 ± 12 | 74 ± 10 | 55 ± 11 | 50 ± 10  | 20 ± 8    | 52 ± 10 |
| halberd | 42 ± 10 | 69 ± 11 | 54 ± 11 | 51 ± 9   | 38 ± 11   | 46 ± 10 |
| rookery | 36 ± 11 | 58 ± 11 | 19 ± 8  | 73 ± 9   | 71 ± 9    | 45 ± 11 |
| gantry  | 52 ± 11 | 23 ± 9  | 45 ± 10 | 54 ± 11  | 67 ± 9    | 62 ± 10 |

**Part sizes.** One to three Larks whose mounts of one kind are filled with parts no larger than S, M or L, against fleets of about the same scrap; cost differences taken out. 700 battles a row. 50 = as good as the other sizes.

| part    | against      | S       | M       | L       |
| ------- | ------------ | ------- | ------- | ------- |
| gun     | small ships  | 63 ± 6  | 38 ± 6  | 49 ± 7  |
|         | same class   | 38 ± 6  | 47 ± 6  | 65 ± 6  |
|         | bigger ships | 8 ± 22  | 66 ± 25 | 86 ± 15 |
|         | carriers     | 36 ± 8  | 47 ± 9  | 67 ± 11 |
| beam    | small ships  | 48 ± 7  | 46 ± 6  | 56 ± 6  |
|         | same class   | 6 ± 19  | 59 ± 26 | 92 ± 10 |
|         | bigger ships | 28 ± 40 | 22 ± 37 | 90 ± 17 |
|         | carriers     | 58 ± 47 | 48 ± 47 | 44 ± 46 |
| missile | small ships  | 46 ± 6  | 49 ± 6  | 55 ± 6  |
|         | same class   | 37 ± 6  | 50 ± 6  | 63 ± 6  |
|         | bigger ships | 36 ± 12 | 63 ± 10 | 51 ± 11 |
|         | carriers     | 32 ± 17 | 62 ± 21 | 57 ± 21 |
| pd      | small ships  | 58 ± 8  | 43 ± 8  | 49 ± 8  |
|         | same class   | 50 ± 43 | 50 ± 43 | 50 ± 43 |
|         | bigger ships | 51 ± 44 | 49 ± 44 | 49 ± 44 |
|         | carriers     | 42 ± 23 | 47 ± 22 | 60 ± 19 |
| emitter | small ships  | 50 ± 6  | 45 ± 6  | 55 ± 6  |
|         | same class   | 42 ± 6  | 57 ± 6  | 51 ± 6  |
|         | bigger ships | 30 ± 12 | 64 ± 10 | 57 ± 10 |
|         | carriers     | 34 ± 18 | 62 ± 21 | 54 ± 21 |
| armour  | small ships  | 26 ± 5  | 65 ± 6  | 61 ± 6  |
|         | same class   | 24 ± 6  | 62 ± 6  | 67 ± 6  |
|         | bigger ships | 16 ± 13 | 66 ± 12 | 72 ± 11 |
|         | carriers     | 27 ± 14 | 66 ± 19 | 59 ± 19 |
| booster | small ships  | 41 ± 7  | 56 ± 6  | 53 ± 6  |
|         | same class   | 31 ± 25 | 60 ± 18 | 60 ± 18 |
|         | bigger ships | 24 ± 36 | 74 ± 26 | 52 ± 34 |
|         | carriers     | 56 ± 47 | 47 ± 46 | 47 ± 46 |
| sensor  | small ships  | 59 ± 8  | 45 ± 8  | 46 ± 8  |
|         | same class   | 40 ± 42 | 71 ± 34 | 38 ± 41 |
|         | bigger ships | 52 ± 44 | 49 ± 44 | 49 ± 44 |
|         | carriers     | 58 ± 38 | 65 ± 35 | 28 ± 41 |

**What each part is worth.** The same ships with and without every part of one kind and size, 60 battles a row. "wins" is how often the ships that kept it win; "dearer by" is what it added to their cost.

| part          | drafts using it  | wins    | dearer by % | scrap each |
| ------------- | ---------------- | ------- | ----------- | ---------- |
| generator_s   | 739              | 88 ± 9  | 2           | 8          |
| generator_m   | 578              | 95 ± 7  | 4           | 30         |
| generator_l   | 452              | 100 ± 4 | 6           | 70         |
| battery_s     | 516              | 58 ± 12 | 0           | 5          |
| battery_m     | 206              | 49 ± 13 | 1           | 18         |
| battery_l     | 20               | 68 ± 12 | 1           | 40         |
| battery_long  | 202              | 57 ± 13 | 1           | 27         |
| engine_s      | 728              | 57 ± 13 | 4           | 9          |
| engine_m      | 734              | 71 ± 12 | 6           | 34         |
| engine_l      | 555              | 73 ± 11 | 8           | 78         |
| fuel_s        | 540              | 47 ± 13 | 1           | 3          |
| fuel_m        | 421              | 43 ± 13 | 1           | 10         |
| fuel_l        | 299              | 50 ± 13 | 1           | 22         |
| fuel_long     | 244              | 49 ± 13 | 1           | 15         |
| shield_core_s | 643              | 61 ± 12 | 3           | 12         |
| shield_core_m | 706              | 73 ± 11 | 8           | 46         |
| shield_core_l | 460              | 90 ± 8  | 15          | 104        |
| ammo_s        | 257              | 52 ± 13 | 1           | 5          |
| ammo_m        | 240              | 53 ± 13 | 1           | 18         |
| ammo_l        | 333              | 97 ± 6  | 2           | 40         |
| ammo_long     | 414              | 84 ± 10 | 2           | 27         |
| computer_s    | 768              | 57 ± 13 | 2           | 20         |
| computer_m    | 312              | 98 ± 5  | 10          | 70         |
| computer_l    | 456              | 99 ± 5  | 5           | 160        |
| repair_s      | 658              | 61 ± 12 | 2           | 14         |
| repair_m      | 489              | 62 ± 12 | 6           | 50         |
| hangar_m      | 19               | 74 ± 11 | 1           | 55         |
| hangar_l      | 120              | 100 ± 4 | 12          | 120        |
| hangar_long   | 18               | 82 ± 10 | 2           | 80         |
| bomb_bay_m    | 38               | 56 ± 13 | 5           | 34         |
| bomb_bay_long | 144              | 70 ± 12 | 6           | 50         |
| gun_s         | 260              | 97 ± 6  | 3           | 14         |
| gun_m         | 508              | 93 ± 7  | 4           | 45         |
| gun_l         | 337              | 98 ± 5  | 6           | 110        |
| beam_s        | 68               | 98 ± 5  | 3           | 22         |
| beam_m        | 189              | 92 ± 8  | 7           | 70         |
| beam_l        | 129              | 95 ± 7  | 5           | 160        |
| pd_s          | 39               | 57 ± 13 | 1           | 16         |
| pd_m          | 15               | 82 ± 10 | 1           | 48         |
| missile_s     | 83               | 87 ± 9  | 5           | 18         |
| missile_m     | 281              | 97 ± 6  | 8           | 55         |
| missile_l     | 156              | 98 ± 5  | 7           | 130        |
| booster_s     | 41               | 78 ± 11 | 4           | 14         |
| booster_m     | 76               | 81 ± 10 | 5           | 44         |
| booster_l     | 48               | 92 ± 8  | 5           | 100        |
| emitter_s     | 264              | 87 ± 9  | 5           | 18         |
| emitter_m     | 343              | 88 ± 9  | 8           | 52         |
| emitter_l     | 108              | 100 ± 4 | 7           | 120        |
| sensor_s      | 72               | 78 ± 11 | 1           | 16         |
| sensor_m      | no draft uses it |         |             |            |
| sensor_l      | no draft uses it |         |             |            |
| armour_s      | 261              | 78 ± 11 | 2           | 10         |
| armour_m      | 205              | 86 ± 9  | 3           | 30         |
| armour_l      | 74               | 94 ± 7  | 4           | 70         |

**Computers**, same hull, the yard filling in around each, corrected to equal scrap. 240 battles a row.

| hull    | S       | M       | L       | gunner  | pilot  |
| ------- | ------- | ------- | ------- | ------- | ------ |
| wren    | 9 ± 8   | 74 ± 9  | 73 ± 12 | 24 ± 10 | 81 ± 8 |
| dart    | 12 ± 8  | 70 ± 9  | 70 ± 12 | 30 ± 9  | 76 ± 8 |
| anvil   | 9 ± 7   | 63 ± 9  | 69 ± 11 | 43 ± 10 | 79 ± 7 |
| kestrel | 23 ± 10 | 54 ± 10 | 64 ± 11 | 37 ± 9  | 74 ± 8 |
| lark    | 11 ± 6  | 57 ± 9  | 80 ± 7  | 42 ± 9  | 67 ± 8 |
| shrike  | 12 ± 6  | 58 ± 9  | 84 ± 7  | 38 ± 9  | 64 ± 9 |
| bastion | 21 ± 7  | 64 ± 8  | 66 ± 8  | 48 ± 8  | 54 ± 8 |
| halberd | 14 ± 6  | 58 ± 9  | 81 ± 7  | 30 ± 9  | 71 ± 8 |
| rookery | 17 ± 7  | 63 ± 9  | 77 ± 7  | 35 ± 9  | 61 ± 8 |
| gantry  | 27 ± 8  | 59 ± 8  | 56 ± 8  | 46 ± 8  | 63 ± 8 |

**How computers fly.** The same ships with each computer against the same enemy, one against one, 30 battles a row, until the first computer is hit. "Leaves a straight line" is how far the ship is, after 1.5 seconds, from where its course pointed.

| hull    | computer        | leaves a straight line by | slips sideways at | its shots hit | shots at it hit |
| ------- | --------------- | ------------------------- | ----------------- | ------------- | --------------- |
| wren    | Small computer  | 9.5                       | 1.4               | 45%           | 52%             |
| wren    | Medium computer | 8.5                       | 3.2               | 50%           | 49%             |
| wren    | Large computer  | 10.4                      | 7.2               | 54%           | 51%             |
| wren    | Gunner computer | 7.2                       | 1.1               | 50%           | 53%             |
| wren    | Pilot computer  | 11.7                      | 6.8               | 45%           | 43%             |
| lark    | Small computer  | 5.0                       | 1.0               | 45%           | 56%             |
| lark    | Medium computer | 6.5                       | 2.6               | 54%           | 58%             |
| lark    | Large computer  | 8.2                       | 5.5               | 52%           | 52%             |
| lark    | Gunner computer | 5.3                       | 1.0               | 51%           | 56%             |
| lark    | Pilot computer  | 8.6                       | 5.2               | 49%           | 55%             |
| halberd | Small computer  | 4.4                       | 0.8               | 63%           | 73%             |
| halberd | Medium computer | 5.2                       | 1.9               | 70%           | 75%             |
| halberd | Large computer  | 6.8                       | 3.9               | 70%           | 72%             |
| halberd | Gunner computer | 4.2                       | 0.8               | 71%           | 73%             |
| halberd | Pilot computer  | 6.9                       | 3.9               | 63%           | 70%             |

**Orders.** The same squad on both sides, each told something at random at every range. 1200 battles in the first column, 600 in each of the others.

| order      | any    | destroyers | corvettes | with carriers | gas giant | beams  | missiles | mixed sizes |
| ---------- | ------ | ---------- | --------- | ------------- | --------- | ------ | -------- | ----------- |
| close in   | 58 ± 6 | 53 ± 8     | 60 ± 8    | 58 ± 8        | 59 ± 7    | 71 ± 8 | 45 ± 9   | 67 ± 9      |
| hold range | 45 ± 6 | 49 ± 8     | 40 ± 9    | 55 ± 8        | 42 ± 8    | 41 ± 9 | 65 ± 8   | 45 ± 9      |
| keep away  | 47 ± 6 | 49 ± 8     | 43 ± 9    | 43 ± 8        | 42 ± 8    | 32 ± 8 | 54 ± 10  | 51 ± 8      |
| flank      | 50 ± 6 | 55 ± 8     | 58 ± 9    | 51 ± 8        | 65 ± 7    | 62 ± 8 | 38 ± 9   | 56 ± 9      |
| get above  | 52 ± 6 | 48 ± 8     | 68 ± 8    | 42 ± 8        | 51 ± 8    | 48 ± 9 | 48 ± 9   | 45 ± 9      |
| get below  | 53 ± 6 | 51 ± 8     | 34 ± 9    | 56 ± 8        | 43 ± 8    | 45 ± 8 | 45 ± 9   | 46 ± 9      |
| escort     | 45 ± 5 | 44 ± 8     | 46 ± 9    | 45 ± 8        | 47 ± 8    | 51 ± 9 | 55 ± 9   | 38 ± 9      |

| order          | any    | destroyers | corvettes | with carriers | gas giant | beams  | missiles | mixed sizes |
| -------------- | ------ | ---------- | --------- | ------------- | --------- | ------ | -------- | ----------- |
| nearest        | 50 ± 5 | 46 ± 7     | 57 ± 8    | 38 ± 7        | 51 ± 7    | 39 ± 8 | 34 ± 8   | 36 ± 8      |
| biggest        | 46 ± 5 | 44 ± 7     | 39 ± 8    | 58 ± 7        | 54 ± 7    | 36 ± 8 | 37 ± 8   | 70 ± 7      |
| weakest        | 53 ± 5 | 55 ± 7     | 57 ± 8    | 57 ± 7        | 48 ± 7    | 74 ± 7 | 68 ± 8   | 28 ± 7      |
| most dangerous | 51 ± 5 | 52 ± 8     | 52 ± 8    | 56 ± 7        | 49 ± 7    | 45 ± 8 | 58 ± 8   | 79 ± 7      |
| fighters       | 54 ± 5 | 45 ± 7     | 52 ± 8    | 52 ± 7        | 51 ± 7    | 45 ± 8 | 43 ± 8   | 46 ± 8      |
| same as leader | 45 ± 5 | 59 ± 7     | 44 ± 8    | 39 ± 7        | 46 ± 7    | 59 ± 7 | 60 ± 8   | 38 ± 8      |

| order         | any    | destroyers | corvettes | with carriers | gas giant | beams   | missiles | mixed sizes |
| ------------- | ------ | ---------- | --------- | ------------- | --------- | ------- | -------- | ----------- |
| fire all      | 78 ± 5 | 85 ± 13    | 88 ± 7    | 85 ± 13       | 80 ± 10   | 72 ± 18 | 90 ± 5   | 88 ± 10     |
| save ammo     | 73 ± 6 | 83 ± 14    | 40 ± 17   | 87 ± 12       | 77 ± 11   | 89 ± 10 | 88 ± 6   | 76 ± 17     |
| guns only     | 68 ± 7 | 81 ± 15    | 94 ± 4    | 76 ± 17       | 78 ± 11   | 92 ± 8  | 27 ± 12  | 87 ± 12     |
| missiles only | 5 ± 3  | 1 ± 6      | 1 ± 3     | 1 ± 6         | 2 ± 5     | 0 ± 3   | 4 ± 5    | 1 ± 4       |

**Places.** Mixed squads of 7,000 scrap, 1200 battles in each place.

| style          | clear   | dust    | rocks   | ice     | giant   | wreckfield |
| -------------- | ------- | ------- | ------- | ------- | ------- | ---------- |
| Balanced       | 51 ± 10 | 51 ± 10 | 50 ± 10 | 49 ± 10 | 49 ± 10 | 47 ± 10    |
| Gun line       | 48 ± 10 | 64 ± 9  | 66 ± 9  | 51 ± 9  | 60 ± 9  | 59 ± 10    |
| Lancer         | 46 ± 11 | 14 ± 6  | 44 ± 11 | 48 ± 10 | 42 ± 10 | 35 ± 10    |
| Missile ship   | 54 ± 10 | 62 ± 10 | 57 ± 10 | 48 ± 10 | 64 ± 10 | 58 ± 10    |
| Brawler        | 57 ± 11 | 54 ± 11 | 43 ± 11 | 65 ± 10 | 40 ± 11 | 42 ± 11    |
| Bulwark        | 59 ± 10 | 78 ± 7  | 66 ± 9  | 55 ± 10 | 56 ± 10 | 75 ± 8     |
| Skirmisher     | 34 ± 10 | 40 ± 11 | 35 ± 11 | 50 ± 11 | 35 ± 11 | 32 ± 10    |
| Carrier        | 35 ± 6  | 35 ± 7  | 36 ± 7  | 34 ± 6  | 40 ± 7  | 32 ± 6     |
| Bomber         | 66 ± 13 | 59 ± 14 | 53 ± 14 | 51 ± 14 | 64 ± 13 | 70 ± 13    |
| median seconds | 81      | 89      | 84      | 86      | 82      | 81         |
| timed out %    | 0       | 1       | 0       | 0       | 0       | 0          |

**Ambush.** The same ships on both sides, one side lying in wait. 300 battles a row.

| place      | ships              | ambusher wins | seconds | timed out |
| ---------- | ------------------ | ------------- | ------- | --------- |
| dust       | one destroyer each | 68 ± 5        | 59      | 0%        |
| dust       | squads             | 58 ± 6        | 92      | 4%        |
| rocks      | one destroyer each | 62 ± 5        | 46      | 0%        |
| rocks      | squads             | 62 ± 5        | 85      | 2%        |
| ice        | one destroyer each | 65 ± 5        | 46      | 0%        |
| ice        | squads             | 64 ± 5        | 88      | 3%        |
| giant      | one destroyer each | 68 ± 5        | 46      | 0%        |
| giant      | squads             | 60 ± 6        | 84      | 2%        |
| wreckfield | one destroyer each | 71 ± 5        | 44      | 0%        |
| wreckfield | squads             | 65 ± 5        | 84      | 1%        |

**Raids in one pass.** How often the walls come down, and what is left of the raiders. 60 battles a cell. Guarded = one destroyer in the dock.

| raiders                      | scrap | depot or slip             | slip, guarded            | yard                     | yard, guarded            | foundry                  |
| ---------------------------- | ----- | ------------------------- | ------------------------ | ------------------------ | ------------------------ | ------------------------ |
| 2 bombers + destroyer        | 4263  | 100% down, 98% hull left  | 100% down, 69% hull left | 100% down, 89% hull left | 95% down, 38% hull left  | 100% down, 56% hull left |
| 2 fast bombers + 2 corvettes | 2948  | 100% down, 97% hull left  | 100% down, 3% hull left  | 100% down, 77% hull left | 38% down, 2% hull left   | 73% down, 8% hull left   |
| 4 bombers, no escort         | 4160  | 100% down, 99% hull left  | 100% down, 53% hull left | 100% down, 95% hull left | 100% down, 29% hull left | 100% down, 86% hull left |
| 2 destroyers                 | 4351  | 100% down, 99% hull left  | 100% down, 78% hull left | 100% down, 69% hull left | 93% down, 16% hull left  | 72% down, 1% hull left   |
| 2 lancers                    | 4660  | 100% down, 96% hull left  | 98% down, 57% hull left  | 18% down, 0% hull left   | 0% down, 0% hull left    | 0% down, 0% hull left    |
| 2 missile destroyers         | 4479  | 100% down, 100% hull left | 100% down, 76% hull left | 100% down, 77% hull left | 78% down, 25% hull left  | 42% down, 4% hull left   |
| 5 corvettes                  | 2998  | 100% down, 75% hull left  | 12% down, 1% hull left   | 2% down, 0% hull left    | 0% down, 0% hull left    | 0% down, 0% hull left    |
| 1 cruiser                    | 3898  | 100% down, 100% hull left | 92% down, 50% hull left  | 93% down, 14% hull left  | 5% down, 0% hull left    | 0% down, 0% hull left    |
| 1 carrier                    | 4057  | 100% down, 100% hull left | 93% down, 74% hull left  | 100% down, 43% hull left | 3% down, 1% hull left    | 0% down, 0% hull left    |

**How long battles last**, seconds. 120 battles a row.

| battle        | shortest tenth | middle | longest tenth | timed out | draws |
| ------------- | -------------- | ------ | ------------- | --------- | ----- |
| wren 1 v 1    | 31             | 43     | 64            | 0%        | 6%    |
| wren 4 v 4    | 41             | 56     | 76            | 0%        | 0%    |
| dart 1 v 1    | 35             | 48     | 67            | 0%        | 6%    |
| dart 4 v 4    | 45             | 59     | 76            | 0%        | 2%    |
| anvil 1 v 1   | 25             | 46     | 78            | 1%        | 2%    |
| anvil 4 v 4   | 48             | 71     | 99            | 2%        | 2%    |
| kestrel 1 v 1 | 26             | 48     | 91            | 1%        | 3%    |
| kestrel 4 v 4 | 45             | 66     | 103           | 6%        | 6%    |
| lark 1 v 1    | 35             | 54     | 75            | 0%        | 6%    |
| lark 4 v 4    | 49             | 66     | 85            | 0%        | 1%    |
| shrike 1 v 1  | 35             | 50     | 70            | 0%        | 2%    |
| shrike 4 v 4  | 45             | 60     | 76            | 0%        | 0%    |
| bastion 1 v 1 | 29             | 46     | 77            | 0%        | 6%    |
| bastion 4 v 4 | 46             | 67     | 88            | 0%        | 1%    |
| halberd 1 v 1 | 56             | 80     | 98            | 0%        | 8%    |
| halberd 4 v 4 | 70             | 93     | 114           | 5%        | 8%    |
| rookery 1 v 1 | 79             | 92     | 102           | 0%        | 10%   |
| rookery 4 v 4 | 85             | 97     | 116           | 6%        | 7%    |
| gantry 1 v 1  | 72             | 87     | 99            | 0%        | 8%    |
| gantry 4 v 4  | 81             | 96     | 112           | 1%        | 2%    |

**Fair to both sides.** The same ships on both sides; how often side 0 wins. 1000 battles a row.

| battle        | side 0 wins |
| ------------- | ----------- |
| one ship each | 51 ± 3      |
| squads        | 52 ± 3      |

**Answers.** Drafts meant to beat a style they have seen, against an ordinary balanced draft; at equal scrap. 60 battles a cell.

| seen                 | balanced draft | `counter` | `counter_tried` |
| -------------------- | -------------- | --------- | --------------- |
| wren Balanced        | 50 ± 13        | 52 ± 13   | 76 ± 11         |
| wren Gun line        | 45 ± 13        | 48 ± 13   | 69 ± 12         |
| wren Lancer          | 53 ± 13        | 40 ± 12   | 69 ± 12         |
| wren Missile ship    | 49 ± 13        | 51 ± 13   | 61 ± 12         |
| wren Brawler         | 48 ± 13        | 54 ± 13   | 75 ± 11         |
| wren Bulwark         | 31 ± 12        | 31 ± 12   | 61 ± 12         |
| wren Skirmisher      | 49 ± 13        | 47 ± 13   | 49 ± 13         |
| lark Balanced        | 46 ± 13        | 63 ± 12   | 53 ± 13         |
| lark Gun line        | 36 ± 12        | 62 ± 12   | 57 ± 12         |
| lark Lancer          | 39 ± 12        | 49 ± 13   | 58 ± 13         |
| lark Missile ship    | 66 ± 12        | 31 ± 12   | 57 ± 13         |
| lark Brawler         | 53 ± 13        | 49 ± 13   | 57 ± 12         |
| lark Bulwark         | 60 ± 12        | 58 ± 12   | 50 ± 13         |
| lark Skirmisher      | 43 ± 12        | 40 ± 12   | 55 ± 13         |
| bastion Balanced     | 37 ± 12        | 45 ± 13   | 66 ± 12         |
| bastion Gun line     | 45 ± 13        | 48 ± 13   | 63 ± 12         |
| bastion Lancer       | 29 ± 11        | 34 ± 12   | 62 ± 12         |
| bastion Missile ship | 75 ± 11        | 80 ± 11   | 79 ± 11         |
| bastion Brawler      | 32 ± 12        | 50 ± 13   | 69 ± 12         |
| bastion Bulwark      | 38 ± 12        | 44 ± 13   | 63 ± 12         |
| bastion Skirmisher   | 40 ± 12        | 42 ± 12   | 45 ± 13         |
| mean                 | 46             | 48        | 62              |

**The Foreman's copies** against the ships they were copied from. 400 battles a row.

| copied from          | hull    | Foreman wins | costs more by |
| -------------------- | ------- | ------------ | ------------- |
| finished drafts      | wren    | 57 ± 5       | +2%           |
| finished drafts      | lark    | 50 ± 5       | +1%           |
| finished drafts      | bastion | 59 ± 5       | +1%           |
| half-finished drafts | wren    | 69 ± 5       | +9%           |
| half-finished drafts | lark    | 64 ± 5       | +4%           |
| half-finished drafts | bastion | 63 ± 5       | +4%           |

## The map
`sdsim war missions --n 12` and `sdsim war missions --campaign --n 12 --minutes 120`, journeyman, the computer on both sides.
On the present numbers each mission was won twelve times of twelve, but Dead Weight (10) and Short Commons (11). In Short Commons the van now comes two minutes later,
so that ships on the road can get home; without that it was won 5 of 12, with the old battle numbers as well.

- Map minutes to win, shortest / middle / longest of the wins: Clocking Off 2/2/2, Slip Four 5/6/6, Finders 6/6/6, Kiln 8/9/22, Dust Rules 8/8/11, Dead Weight 7/7/7,
  Marked Drawings 6/8/26, Two Kettles 12/17/18, The Foreman 11/19/25, Night Shift 8/8/8, Short Commons 16/18/29, The Crucible 13/23/58.

The campaign and conquest figures below are from before the last changes of battle numbers and were not run again.

- All twelve campaigns reached the end. No mission stands still. Lost missions were tried again, up to three times.
  In campaigns the Crucible took up to 69 minutes.
- That is about two and a half hours of map time for the computer, which never pauses, draws or watches. The missions' own estimates for a person add up to
  eleven hours. **No person has timed them.**
- Won out of twelve: all twelve, but Dust Rules, Dead Weight and The Foreman 11 and Short Commons 10.
- **Conquest, who moves first.** 400 small wars, half with the two places exchanged: side 0 won 48 ± 5%. The place side 0 usually starts in won 45 ± 5%, so there may be a
  small lean left in the maps. 120 medium wars: 49 ± 9%. Before the fix side 0 won 22 of 60.
- **Challenges.** Bronze, silver and gold can each be won in all 24 by an ordinary draft; each was tried with more than 500 fleets. After the last change of numbers
  Penny Wise and She Pulls to Port needed new limits.
