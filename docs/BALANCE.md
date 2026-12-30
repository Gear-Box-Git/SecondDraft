# Balance report

What wins, measured by the computer. Written from `sdsim balance`; mixed squads (12,000 battles), hulls (9,000), styles (1,000 a row), weapon families (480), part sizes (700),
places (1,200) and the Foreman (400) were run longer with `--n`. Every table was made on rules version 2 with seeds that were not used to choose the numbers (9001, weapons by enemy 9002).
Every design here was drafted by the yard, not by a person, so this says how the rules lean, not how good a clever drawing can be.

## How to read it
- **Method.** Two random squads of about equal scrap fight; places and sides are swapped evenly. A Bradley-Terry fit gives each hull, style or order
  a strength, with the leftover difference in scrap taken out. "Win %" is the chance against the average rival at equal scrap, so 50 is fair.
- **Margin.** The number after ± is 95%. With 240 battles a row it is about 10 points, so a cell of 40 or 60 there may well be 50.
- Draws and time running out count as half a win each. Same seed, same table.
- **The yard was made even on purpose.** How it draws each hull in each style (`data/yard.json`) was searched for with `sdsim balance tune`, which picks the habit
  nearest to a fair fight, not the strongest. So the styles table shows the ships a player meets and gets from auto-fill. It does not show that the parts
  allow nothing better: the same search, asked for the strongest, found drawings that won 70 to 90% against their own hull. Finding those is the game.
- Ask for one table by name, more battles with `--n`, one hull with `--hull`.

## The fourth round, for 1.0
Five numbers and one mistake in the rules. Both columns are the same seeds, picked after the numbers were settled.

| | before | after | what changed |
| --- | --- | --- | --- |
| fleets of Anvils | 64 ± 2 | 56 ± 2 | hull 285 to 320 scrap |
| fleets of Darts | 40 ± 2 | 46 ± 2 | hull strength 146 to 160 |
| fleets of Kestrels | 38 ± 2 | 42 ± 2 | hull strength 345 to 385 |
| Bastion with rails, one drawing against its sisters | 86 ± 6 | 82 ± 7 | rail damage 81 to 78, great rail 218 to 210 |
| the same, five drawings | 79 ± 8 | 71 ± 9 | |
| the same, against cruisers | 80 ± 9 | 74 ± 10 | |
| rails on nine hulls, mean over the four kinds of enemy | 59 | 54 | |
| Dart with beams, against carriers | 5 ± 4 | 18 ± 8 | beams now harm fighters |
| Shrike with beams, against carriers | 22 ± 9 | 45 ± 14 | the same |
| Rookery with beams alone | 26 ± 6 | 26 ± 6 | left |
| Wren with missiles alone | 13 ± 6 | 13 ± 6 | left |
| Dart with missiles alone | 10 ± 5 | 12 ± 5 | left |
| strongest style in mixed squads (Bulwark) | 60 ± 3 | 58 ± 3 | |
| weakest style in mixed squads (Lancer) | 43 ± 3 | 44 ± 3 | |

- **The mistake:** small beams turned on fighters by themselves, as the rules say they should, and did them no harm at all. A cutter was wasted for as long as fighters were near.
- **Why fleets of one hull leaned.** An Anvil's thick plating was worth more than its price once a whole fleet had it. Darts and Kestrels gave way too soon for theirs, and the Kestrel's hull already costs next to nothing (12), so it got strength and not a discount.
- **Why Bastion rails were strong.** The hull has three large gun mounts, and a rail shot of that weight goes through the big plates that stop a quad gun's shells. That is what rails are for, so they lost under 4% of their damage and no more. A larger cut (7%) was tried and left the Gantry's rails at 24 ± 8.
- **Tried and dropped:** weaker armour (made no difference to Bulwarks beyond the margin and hurt the Halberd), harder small beams (Wren beams went from 52 to 81% against their sisters), quicker twin racks (no clear gain).

## In short
- **Fleets of a single hull** lie between 42 and 56% (38 to 64 before), margins 2 to 3.
- **Hulls in mixed squads** lie between 41 and 59%, margins 3 to 7. Wren and Dart are highest at 59 ± 7, the Lark lowest at 41 ± 3.
- **Styles in mixed squads** lie between 44 and 58%.
- **Styles on one hull**: 57 of 64 cells lie between 40 and 60%. The others are Kestrel brawlers (68 ± 7), Lark skirmishers (64 ± 5) and Dart lancers (62 ± 10) above, and Kestrel (34 ± 8) and Bastion bulwarks (36 ± 5) and Halberd and Shrike missile ships (37 and 39) below.
- **Time runs out** in 6% of Kestrel style fights, 2% of Rookery ones and hardly ever elsewhere.
- **Where the computer sits** matters as before: a Lark's is lost in 4% of duels deep inside and 28% at the plating.
- **Ambush** wins 61 to 74% at equal strength. **Answers** from `counter_tried` win 65% on average, against 47% for an ordinary draft in the same seat.
- **The Foreman** wins 52 to 56% against a finished drawing with the ship he copied from it, 59 to 65% against a half-finished one.
- **Challenges**: gold was found on all 24 with drafted fleets, in about 520 tries each. The rarest were No Shells (3), Penny Wise, Big and Slow and Night Bell (4 each).
- Not measured again this round: what each piece of advice is worth (`sdsim advice`). Before, one change to one ship raised the chance to win by 7.2 ± 1.4 points on half-finished squads and 1.6 ± 1.4 on finished ones.

## Left as they are, and why
- **Missiles alone on a Wren or Dart** lose to their own sisters (12 to 13%): the twin racks take the place of the side plates, and corvettes slip missiles better than anything else. Against bigger ships the same Wren is an ordinary one for its weapons (68 ± 10 against destroyers, 60 ± 13 against cruisers, 53 ± 14 against carriers, where 50 is the mean of its weapons), and the yard's own missile corvettes hold 43 to 45% among their sisters. Light guns are still the Wren's best weapon against everybody.
- **Rookeries with beams alone** (26 ± 6 against their sisters, 20 to 46 against others). The hull is slow, has three medium mounts, and cannot close to where a beam is at its best. Lancer is not offered for it. Racks are its weapon: 79 ± 7.
- **Bastion rails** still win four fights in five against sisters drawn the same way with other weapons. Rails are the last weapon that the campaign unlocks. Against small ships, destroyers and carriers they stand at 65, 45 and 58.
- **Dart rails** (92 ± 4 against sisters, 74 as a mean over other enemies) are the strongest pairing of hull and weapon now, and **Gantry rails** (30 ± 7) a poor one.

## Known soft spots
- Kestrels in fleets of their own (42 ± 2) are still the weakest hull in that table, and Kestrel brawlers got a little better than other Kestrels (68 ± 7, was 65) and run out of time in 6% of fights (4).
- Beams do badly against carriers on small hulls, better than before but still 5 to 22%.
- Bastions with torpedoes alone (15 ± 5) and Anvils with a mixture (20 ± 7) are poor.
- Lark lancers and skirmishers are hard to answer: `counter_tried` wins 47 ± 13 and 39 ± 12% against them.
- `counter`, without practice fights, is little better than an ordinary draft (51 against 47%). Use `counter_tried` where there is time.
- Five corvettes take depots and unguarded slips only, and two lancers seldom get through a yard (25%).

## Turning points
Battles turn as often as they did before this round (`sdsim turns --n 300`, the same seed on both sets of numbers: every row within 8 points, most within 3). As they are now:

**Turning points.** 300 battles a column, in every place. The first number is how often it happened to somebody; in brackets, how often it was picked as a key moment.

| in how many battles                      | one against one | two against two | four against four | squads of 4,500 | squads of 10,000 |
| ---------------------------------------- | --------------- | --------------- | ----------------- | --------------- | ---------------- |
| main computer lost                       | 18% (12%)       | 30% (18%)       | 61% (31%)         | 68% (48%)       | 89% (58%)        |
| backup, aim down 12 or more              | 13% (0%)        | 19% (0%)        | 36% (0%)          | 54% (0%)        | 67% (0%)         |
| no computer left                         | 3% (0%)         | 6% (0%)         | 21% (0%)          | 26% (0%)        | 39% (0%)         |
| store exploded                           | 47% (25%)       | 77% (45%)       | 95% (64%)         | 84% (45%)       | 98% (62%)        |
| stores cut off                           | 2% (1%)         | 6% (3%)         | 10% (4%)          | 12% (7%)        | 20% (9%)         |
| guns silent after a hit                  | 13% (5%)        | 28% (13%)       | 50% (15%)         | 46% (21%)       | 68% (23%)        |
| power lost to a hit                      | 36% (15%)       | 64% (19%)       | 92% (23%)         | 85% (30%)       | 98% (30%)        |
| adrift without power                     | 0% (0%)         | 0% (0%)         | 0% (0%)           | 1% (0%)         | 2% (0%)          |
| adrift                                   | 3% (2%)         | 6% (4%)         | 22% (13%)         | 26% (17%)       | 41% (24%)        |
| computer lost and the ship fought on 8 s | 7%              | 12%             | 24%               | 38%             | 44%              |
| computers lost, of all ships             | 10%             | 9%              | 11%               | 23%             | 21%              |
| ship fought on 8 s or more after that    | 44%             | 38%             | 33%               | 40%             | 29%              |
| the side that lost one first still won   | 7%              | 21%             | 38%               | 37%             | 46%              |
| time ran out                             | 0%              | 0%              | 0%                | 0%              | 0%               |

**The first key moment** is about:

| first moment    | one against one | two against two | four against four | squads of 4,500 | squads of 10,000 |
| --------------- | --------------- | --------------- | ----------------- | --------------- | ---------------- |
| power           | 3%              | 8%              | 3%                | 6%              | 6%               |
| main computer   | 2%              | 7%              | 8%                | 24%             | 17%              |
| a shield down   | 75%             | 44%             | 24%               | 31%             | 27%              |
| an explosion    | 7%              | 23%             | 46%               | 18%             | 26%              |
| a gun shot away | 1%              | 3%              | 2%                | 3%              | 2%               |
| fighters away   | 4%              | 1%              | 1%                | 1%              | 0%               |
| a ship lost     | 5%              | 0%              | 0%                | 0%              | 0%               |
| a ship adrift   | 0%              | 2%              | 3%                | 6%              | 6%               |
| a ship got away | 0%              | 0%              | 0%                | 0%              | 0%               |
| a collision     | 1%              | 3%              | 5%                | 2%              | 6%               |
| ammo cut off    | 0%              | 1%              | 1%                | 3%              | 4%               |
| something else  | 2%              | 8%              | 6%                | 6%              | 5%               |

**Where the computer sits.** The same ships against the same enemies, 200 battles a cell, with the main computer changed over with another room of its size: as deep, or as near the plating, as the drawing allows.

| hull    | lost, deep | lost, at the plating | won, deep | won, at the plating |
| ------- | ---------- | -------------------- | --------- | ------------------- |
| wren    | 28%        | 40%                  | 45%       | 31%                 |
| anvil   | 34%        | 44%                  | 30%       | 28%                 |
| lark    | 4%         | 28%                  | 38%       | 37%                 |
| shrike  | 8%         | 32%                  | 53%       | 51%                 |
| bastion | 2%         | 35%                  | 50%       | 39%                 |
| halberd | 0%         | 7%                   | 49%       | 50%                 |
| gantry  | 10%        | 19%                  | 54%       | 54%                 |

## Five reports out of forty
`sdsim reports --n 40 --seed 9`, all read as a player would, on the numbers before the fourth round (rules version 1); the same seeds may play out differently now. Three things were put right on the way: a summary that named two ships while a third made the last hole, a
winner with 1% of its hull told that nothing had to change, and an emitter on one side said to carry down "the" emitter's shield on another. The first is shown whole, the others without the chain behind each moment.

```
Clear | Side0 (destroyed) after 67 s
   19.1s Starboard shield down | Cinder, under fire from Clear Water
            - Cinder's starboard shield failed under fire from Clear Water.
   25.5s Fair Wind lost | Cinder's guns broke it open. That left five against one
            - Fair Wind's bow shield failed under fire from Cinder.
            - Its starboard shield emitter was shot away.
            - Its starboard shield went down with that emitter.
            - Its hull was holed from starboard by Cinder: upper deck, towards the bow.
            - It was lost: the hull gave way after 133 hits.
   34.7s Ammo store exploded | Lantern: 40 shots went up. Hull holed, lower deck, port side
            - Lantern's hull was holed from the bow by Cinder: lower deck, port side.
            - Its small ammo store was destroyed (lower deck, port side).
            - 40 shots went up in the small ammo store and tore into the rooms around it.
   42.3s Main computer hit | Long Way Home on backup: aim 65% down to 40%
            - Long Way Home's hull was holed from port by Cinder: upper deck, towards the stern.
            - Its medium computer was destroyed (upper deck, towards the stern).
            - That was the computer it steered and aimed with.
   53.2s Lantern lost | Cinder's guns broke it open from the bow. That left four against one
            - Lantern's hull was holed from the bow by Cinder: lower deck, starboard side.
            - It was lost: the hull gave way after 244 hits.
   64.2s Cinder lost | Five were on it at once, Second Thought above all
            - Cinder's starboard shield failed under fire from Long Way Home.
            - Its hull was holed by Long Way Home: upper deck, starboard side.
            - It was lost: the hull gave way after 1384 hits.
  * for #1: Fair Wind's starboard shield failed at 0:09, and 79% of the harm came from that side. >> Add a small shield core on the upper deck, towards the bow. Shield strength goes from 76 to 85, on every side.
  * for #1: Fair Wind's small ammo store exploded at 0:22 and took the ammo store and the shield core with it. >> Move the small ammo store from the upper deck, towards the bow to the lower deck, amidships, away from the other ammo.
  * for #101: Cinder gave 3103 damage and took 6073: it was outgunned. >> Swap a pair of boosters for missile racks.
  * for #101: Cinder's starboard shield failed at 0:19, and 41% of the harm came from that side. >> Swap a pair of boosters for citadel plates. It will be slower, and last longer.
```

```
Dust | Side1 (destroyed) after 95 s
    8.8s Ammo store exploded | Clinker: 238 shots went up. Starboard shield failed
   15.1s Engines lost power | Lantern: generator damaged after stern shield failed
   21.2s Hard Bargain lost | Ammo store exploded after starboard shield failed. That left two against four
   27.8s Main computer hit | Lantern on backup: aim 85% down to 40%
   33.1s Lantern lost | On its backup computer since 0:27. Cinder's beams broke it open. That left three against one
   53.7s Starboard missile rack shot away | Cinder: starboard shield failed
   61.8s Long Way Home lost | Cinder's beams broke it open. That left two against one
   73.7s Top gun stopped | Plumb Line: ammo store exploded after bow shield failed
   80.9s Plumb Line lost | Cinder's beams broke it open. That left one against one
   91.8s Fair Wind lost | Cinder and Clinker did most of the harm, and Hard Bargain finished it. It was the last of them
  * for #1: Fair Wind's bow shield failed at 0:06, and 96% of the harm came from that side. >> Add a small shield core on the lower deck, amidships. Shield strength goes from 49 to 58, on every side.
  * for #1: Fair Wind's bottom gun fired only 23 times in the whole fight. >> Bottom guns cannot point far up. Order it to get above.
  * for #104: Red Ledger burned out. >> Add another repair bay on the upper deck, port side. Drones put fires out before anything else.
  * for #102: Hard Bargain's starboard shield failed at 0:14, and 82% of the harm came from that side. >> Its shield is as strong as the hull has room for, so mend what gets through: add a small repair bay on the upper deck, towards the bow.
  * for #103: Clinker's long ammo store exploded at 0:08 and took the shield core with it. >> It carried more shots than it could use. A medium ammo store is enough, and leaves room for another shield core. Shield strength goes from 58 to 67.
```

```
Wreckfield | Side0 (destroyed) after 55 s
   20.5s Starboard missile rack shot away | Fair Wind: starboard shield failed
   27.5s Cinder lost | Fair Wind's guns broke it open. That left one against one
   48.2s Ammo store exploded | Hard Bargain: 140 shots went up. Port plate used up after port shield failed
   52.1s Hard Bargain lost | Fair Wind's guns broke it open from port. It was the last of them
  * for #1: Fair Wind came through with 1% of its hull. >> That was close. Give it company next time: a ship on its own draws every gun.
  * for #102: Hard Bargain's medium ammo store exploded at 0:48 and took the ammo store, the shield core and 3 more with it. >> It carried more shots than it could use. A small ammo store is enough, and makes a smaller bang.
```

```
Rocks, ambush by side 1 | Side1 (destroyed) after 71 s
    6.8s Bow shield down | Cinder, under fire from Fair Wind
   15.6s Plumb Line lost | Cinder's guns broke it open from starboard. That left two against one
   33.3s Ammo cut off | Cinder: one store behind the lost one cannot reach the lift
   41.4s Shields lost power | Fair Wind: generator damaged after stern shield failed
   52.7s Fair Wind lost | Cinder's guns broke it open. That left one against one
   58.0s Ammo store exploded | Lantern: 27 shots went up. Bow shield failed
   67.9s Lantern lost | Cinder's guns broke it open from starboard. It was the last of them
  * for #2: Lantern's small ammo store exploded at 0:58 and took the fuel tank with it. >> Move the small ammo store from the lower deck, port side to the lower deck, starboard side, away from the generator.
  * for #2: Lantern's starboard shield failed at 0:55, and 67% of the harm came from that side. >> Add a small shield core on the lower deck, towards the bow. Shield strength goes from 85 to 94, on every side.
  * for #101: One hit at 0:33 cut Cinder's ammo off from the lift. >> Put a small ammo store beside the lift on the crown deck, towards the bow. Then one hit cannot silence every gun.
```

```
Giant | Draw (mutual) after 90 s
    6.3s Bow shield down | Hard Bargain, under fire from Fair Wind
   14.1s Hard Bargain lost | Fair Wind's guns broke it open. That left one against two
   25.2s Lantern lost | Ammo store exploded after bow shield failed. That left one against one
   64.0s Starboard shield down | Fair Wind, under fire from Cinder
   74.8s Starboard missile rack shot away | Cinder: starboard shield failed
   80.7s Ammo store exploded | Fair Wind: 191 shots went up. Bow shield failed
   89.1s Fair Wind lost | Burned out after fire in the shield core
  * for #1: Fair Wind's long ammo store exploded at 1:20 and took the repair bay and the fuel tank with it. >> It carried more shots than it could use. A small ammo store is enough, and makes a smaller bang.
  * for #2: Lantern's port shield failed at 0:15, and 53% of the harm came from that side. >> Add a small shield core on the upper deck, amidships. Shield strength goes from 85 to 94, on every side.
  * for #2: Missiles did 44% of the harm to Lantern, and it had nothing to stop them. >> It has no gun to spare for a turret, and nobody in the squad carries one. Give one ship point defence, and keep it close.
  * for #102: Hard Bargain's long ammo store exploded at 0:14 and took the shield core, the repair bay and 1 more with it. >> It carried more shots than it could use. A medium ammo store is enough, and leaves room for another shield core. Shield strength goes from 89 to 98.
  * for #102: Hard Bargain's starboard shield failed at 0:09, and 71% of the harm came from that side. >> Add a small shield core on the lower deck, starboard side. Shield strength goes from 89 to 98, on every side.
```

## Tables

**Mixed squads.** 12000 battles between random squads of equal scrap (4,500, 7,000 or 10,000) in every place; median 81 s, 0% timed out, 3% drawn in all. Each number is the chance of a squad made only of that hull or style against the average squad. A tenth more scrap makes an even fight 79%.

| hull    | win %  |
| ------- | ------ |
| wren    | 59 ± 7 |
| dart    | 59 ± 7 |
| anvil   | 53 ± 5 |
| kestrel | 56 ± 6 |
| lark    | 41 ± 3 |
| shrike  | 47 ± 4 |
| bastion | 50 ± 3 |
| halberd | 47 ± 3 |
| rookery | 44 ± 3 |
| gantry  | 44 ± 3 |

| style        | win %  |
| ------------ | ------ |
| Balanced     | 49 ± 3 |
| Gun line     | 48 ± 3 |
| Lancer       | 44 ± 3 |
| Missile ship | 46 ± 3 |
| Brawler      | 53 ± 3 |
| Bulwark      | 58 ± 3 |
| Skirmisher   | 50 ± 3 |
| Carrier      | 46 ± 2 |
| Bomber       | 55 ± 4 |

**Hulls: fleets of one hull against fleets of another, at equal scrap, every place.** 9000 battles, median 71 s, 0% timed out. Cells are plain shares and rough.

| hull    | win %  | wren | dart | anvil | kestrel | lark | shrike | bastion | halberd | rookery | gantry |
| ------- | ------ | ---- | ---- | ----- | ------- | ---- | ------ | ------- | ------- | ------- | ------ |
| wren    | 43 ± 3 | -    | 53   | 40    | 65      | 19   | 22     | 17      | 10      | 22      | 16     |
| dart    | 46 ± 2 | 47   | -    | 32    | 72      | 24   | 27     | 30      | 31      | 37      | 33     |
| anvil   | 56 ± 2 | 60   | 68   | -     | 63      | 46   | 57     | 49      | 32      | 45      | 48     |
| kestrel | 42 ± 2 | 35   | 28   | 37    | -       | 50   | 37     | 53      | 43      | 50      | 56     |
| lark    | 52 ± 2 | 81   | 76   | 54    | 50      | -    | 60     | 58      | 42      | 30      | 37     |
| shrike  | 51 ± 2 | 78   | 73   | 43    | 63      | 40   | -      | 46      | 48      | 53      | 57     |
| bastion | 49 ± 2 | 83   | 70   | 51    | 47      | 42   | 54     | -       | 72      | 69      | 48     |
| halberd | 56 ± 2 | 90   | 69   | 68    | 57      | 58   | 52     | 28      | -       | 45      | 28     |
| rookery | 53 ± 2 | 78   | 63   | 55    | 50      | 70   | 47     | 31      | 55      | -       | 46     |
| gantry  | 52 ± 2 | 84   | 67   | 52    | 44      | 63   | 43     | 52      | 72      | 54      | -      |

**Styles, on each hull against the same hull.** 1000 battles a row. Only the styles that suit the hull (`Style::suits`); haulers have one.

| hull       | own trade | balanced | gun line | lancer  | missiles | brawler | bulwark | skirmisher | seconds | timed out |
| ---------- | --------- | -------- | -------- | ------- | -------- | ------- | ------- | ---------- | ------- | --------- |
| wren x5    |           | 51 ± 5   | 55 ± 5   | 55 ± 6  | 43 ± 6   | 48 ± 6  | 51 ± 5  | 46 ± 5     | 55      | 0%        |
| dart x5    |           | 45 ± 5   | 44 ± 6   | 62 ± 10 | 45 ± 5   | 45 ± 8  | 55 ± 5  | 54 ± 8     | 70      | 0%        |
| anvil x4   | 55 ± 7    | 48 ± 5   | 42 ± 5   |         | 57 ± 5   | 53 ± 5  | 45 ± 7  |            | 79      | 0%        |
| kestrel x4 | 54 ± 5    | 44 ± 5   | 58 ± 4   |         | 41 ± 5   | 68 ± 7  | 34 ± 8  |            | 91      | 6%        |
| lark x3    |           | 40 ± 5   | 48 ± 8   | 60 ± 7  | 47 ± 7   | 46 ± 5  | 43 ± 6  | 64 ± 5     | 60      | 0%        |
| shrike x3  |           | 51 ± 5   | 43 ± 5   | 60 ± 9  | 39 ± 5   | 59 ± 5  | 48 ± 6  | 50 ± 5     | 61      | 0%        |
| bastion x2 |           | 51 ± 5   | 52 ± 5   | 60 ± 6  | 48 ± 5   | 51 ± 6  | 36 ± 5  | 50 ± 6     | 60      | 0%        |
| halberd x2 |           | 59 ± 5   | 44 ± 6   | 48 ± 5  | 37 ± 6   | 56 ± 5  | 52 ± 5  | 55 ± 5     | 87      | 0%        |
| rookery x2 | 44 ± 5    | 45 ± 4   | 56 ± 4   |         | 52 ± 4   |         | 53 ± 4  |            | 94      | 2%        |
| gantry x2  | 41 ± 5    | 54 ± 4   | 52 ± 4   |         | 51 ± 4   |         | 52 ± 5  |            | 89      | 0%        |

**Weapon families**, same hull, same yard filling the inside, corrected to equal scrap. 480 battles a row. Rails and torpedoes need unlocking.

| hull    | guns    | rails  | beams   | missiles | torpedoes | mixed   |
| ------- | ------- | ------ | ------- | -------- | --------- | ------- |
| wren    | 82 ± 6  | 81 ± 6 | 60 ± 11 | 13 ± 6   | 11 ± 5    | 67 ± 9  |
| dart    | 62 ± 11 | 92 ± 4 | 76 ± 9  | 12 ± 5   | 11 ± 5    | 49 ± 9  |
| anvil   | 46 ± 11 | 60 ± 6 | 56 ± 8  | 53 ± 8   | 69 ± 11   | 20 ± 7  |
| kestrel | 32 ± 10 | 44 ± 7 | 54 ± 7  | 64 ± 7   | 72 ± 13   | 32 ± 10 |
| lark    | 45 ± 10 | 73 ± 9 | 49 ± 9  | 31 ± 9   | 53 ± 8    | 47 ± 8  |
| shrike  | 32 ± 9  | 33 ± 8 | 60 ± 10 | 65 ± 8   | 56 ± 7    | 55 ± 8  |
| bastion | 51 ± 9  | 82 ± 7 | 60 ± 10 | 36 ± 8   | 15 ± 5    | 58 ± 8  |
| halberd | 48 ± 7  | 68 ± 9 | 54 ± 9  | 49 ± 7   | 34 ± 9    | 47 ± 7  |
| rookery | 39 ± 7  | 49 ± 8 | 26 ± 6  | 68 ± 7   | 65 ± 6    | 55 ± 8  |
| gantry  | 48 ± 8  | 30 ± 7 | 45 ± 8  | 60 ± 8   | 59 ± 7    | 60 ± 7  |

**Weapons, by who they meet.** One family of weapon on every mount that takes it, each drawn in five styles, corrected to equal scrap; 360 battles a cell group. 50 = as good as that hull's other weapons against the same enemy; in brackets, the plain share of battles won.

| hull    | weapon    | own hull | corvettes, bombers | destroyers   | cruisers     | carriers     |
| ------- | --------- | -------- | ------------------ | ------------ | ------------ | ------------ |
| wren    | guns      | 80 ± 6   | 78 ± 8 (83)        | 80 ± 7 (46)  | 84 ± 7 (47)  | 92 ± 4 (78)  |
|         | beams     | 54 ± 9   | 33 ± 9 (49)        | 14 ± 9 (6)   | 10 ± 11 (2)  | 5 ± 8 (1)    |
|         | missiles  | 14 ± 5   | 34 ± 8 (43)        | 68 ± 10 (34) | 60 ± 13 (20) | 53 ± 14 (24) |
|         | mixed     | 57 ± 6   | 52 ± 9 (64)        | 43 ± 12 (18) | 53 ± 14 (16) | 58 ± 14 (28) |
| dart    | guns      | 55 ± 12  | 47 ± 14 (75)       | 57 ± 11 (49) | 74 ± 11 (84) | 82 ± 12 (93) |
|         | rails     | 88 ± 5   | 89 ± 11 (97)       | 64 ± 10 (64) | 64 ± 12 (83) | 79 ± 12 (92) |
|         | beams     | 81 ± 9   | 46 ± 15 (78)       | 44 ± 11 (51) | 31 ± 10 (62) | 18 ± 8 (38)  |
|         | missiles  | 4 ± 4    | 20 ± 8 (47)        | 51 ± 11 (46) | 42 ± 11 (61) | 38 ± 11 (63) |
|         | mixed     | 36 ± 10  | 38 ± 12 (69)       | 34 ± 10 (32) | 38 ± 10 (58) | 29 ± 10 (54) |
| anvil   | guns      | 29 ± 10  | 52 ± 13 (66)       | 43 ± 12 (38) | 61 ± 13 (48) | 84 ± 11 (83) |
|         | rails     | 68 ± 8   | 54 ± 12 (68)       | 60 ± 12 (60) | 60 ± 13 (53) | 53 ± 15 (70) |
|         | beams     | 52 ± 10  | 43 ± 12 (57)       | 28 ± 10 (32) | 28 ± 11 (33) | 11 ± 6 (35)  |
|         | missiles  | 65 ± 8   | 67 ± 12 (78)       | 76 ± 10 (75) | 66 ± 12 (57) | 60 ± 15 (73) |
|         | torpedoes | 75 ± 11  | 60 ± 14 (73)       | 75 ± 12 (82) | 69 ± 12 (72) | 79 ± 14 (90) |
|         | mixed     | 16 ± 7   | 26 ± 9 (38)        | 19 ± 9 (18)  | 20 ± 10 (19) | 20 ± 9 (40)  |
| kestrel | guns      | 27 ± 10  | 16 ± 12 (6)        | 10 ± 12 (2)  | 42 ± 12 (24) | 29 ± 10 (33) |
|         | rails     | 38 ± 7   | 48 ± 12 (29)       | 54 ± 13 (26) | 57 ± 11 (47) | 53 ± 12 (68) |
|         | beams     | 49 ± 7   | 39 ± 12 (22)       | 39 ± 14 (16) | 31 ± 10 (24) | 22 ± 8 (35)  |
|         | missiles  | 65 ± 7   | 83 ± 7 (67)        | 71 ± 11 (40) | 61 ± 11 (48) | 59 ± 12 (71) |
|         | torpedoes | 71 ± 12  | 65 ± 14 (53)       | 84 ± 8 (70)  | 60 ± 12 (65) | 84 ± 12 (94) |
| lark    | guns      | 32 ± 10  | 55 ± 13 (61)       | 55 ± 12 (43) | 53 ± 12 (50) | 68 ± 13 (24) |
|         | rails     | 63 ± 11  | 49 ± 13 (68)       | 65 ± 12 (71) | 64 ± 13 (76) | 28 ± 13 (18) |
|         | beams     | 66 ± 11  | 69 ± 13 (82)       | 53 ± 12 (59) | 44 ± 12 (58) | 19 ± 12 (12) |
|         | missiles  | 35 ± 11  | 38 ± 12 (45)       | 27 ± 11 (19) | 32 ± 11 (30) | 42 ± 18 (11) |
|         | torpedoes | 53 ± 8   | 19 ± 8 (35)        | 40 ± 12 (42) | 54 ± 12 (63) | 83 ± 8 (61)  |
|         | mixed     | 51 ± 9   | 72 ± 12 (77)       | 61 ± 11 (53) | 54 ± 12 (54) | 60 ± 14 (23) |
| shrike  | guns      | 31 ± 9   | 51 ± 12 (55)       | 44 ± 13 (32) | 31 ± 11 (47) | 48 ± 14 (72) |
|         | rails     | 30 ± 9   | 50 ± 13 (68)       | 41 ± 12 (43) | 59 ± 15 (83) | 49 ± 14 (78) |
|         | beams     | 74 ± 9   | 42 ± 12 (62)       | 65 ± 11 (67) | 58 ± 15 (83) | 45 ± 14 (76) |
|         | missiles  | 47 ± 9   | 55 ± 12 (62)       | 46 ± 12 (36) | 49 ± 13 (68) | 43 ± 13 (69) |
|         | torpedoes | 61 ± 8   | 37 ± 11 (52)       | 48 ± 12 (45) | 41 ± 12 (67) | 56 ± 14 (82) |
|         | mixed     | 56 ± 9   | 65 ± 12 (72)       | 57 ± 12 (48) | 63 ± 13 (80) | 59 ± 14 (82) |
| bastion | guns      | 50 ± 9   | 64 ± 11 (57)       | 55 ± 13 (34) | 58 ± 13 (32) | 51 ± 12 (42) |
|         | rails     | 71 ± 9   | 65 ± 12 (69)       | 45 ± 12 (38) | 74 ± 10 (63) | 58 ± 12 (55) |
|         | beams     | 68 ± 10  | 47 ± 12 (52)       | 56 ± 12 (48) | 64 ± 12 (51) | 44 ± 12 (40) |
|         | missiles  | 32 ± 8   | 40 ± 12 (35)       | 45 ± 13 (28) | 19 ± 12 (8)  | 32 ± 11 (26) |
|         | torpedoes | 21 ± 7   | 22 ± 10 (19)       | 26 ± 12 (15) | 21 ± 12 (10) | 50 ± 12 (42) |
|         | mixed     | 61 ± 8   | 64 ± 11 (59)       | 73 ± 10 (56) | 69 ± 11 (47) | 66 ± 11 (59) |
| halberd | guns      | 54 ± 8   | 56 ± 12 (43)       | 38 ± 17 (10) | 45 ± 20 (8)  | 62 ± 15 (15) |
|         | rails     | 58 ± 10  | 39 ± 12 (38)       | 54 ± 15 (23) | 67 ± 14 (24) | 31 ± 19 (7)  |
|         | beams     | 54 ± 10  | 58 ± 12 (53)       | 65 ± 13 (32) | 55 ± 17 (16) | 32 ± 19 (7)  |
|         | missiles  | 49 ± 8   | 44 ± 12 (33)       | 60 ± 14 (22) | 57 ± 18 (12) | 62 ± 15 (15) |
|         | torpedoes | 33 ± 9   | 25 ± 12 (16)       | 16 ± 18 (2)  | 31 ± 24 (3)  | 59 ± 18 (11) |
|         | mixed     | 53 ± 8   | 77 ± 9 (65)        | 72 ± 11 (32) | 45 ± 20 (8)  | 55 ± 17 (12) |
| rookery | guns      | 36 ± 8   | 42 ± 13 (28)       | 37 ± 15 (14) | 67 ± 13 (26) | 34 ± 17 (9)  |
|         | rails     | 44 ± 8   | 61 ± 12 (51)       | 45 ± 14 (25) | 51 ± 15 (20) | 36 ± 16 (11) |
|         | beams     | 22 ± 7   | 46 ± 13 (38)       | 20 ± 12 (9)  | 21 ± 15 (6)  | 26 ± 16 (7)  |
|         | missiles  | 79 ± 7   | 56 ± 12 (42)       | 63 ± 12 (35) | 57 ± 14 (21) | 74 ± 10 (37) |
|         | torpedoes | 60 ± 8   | 35 ± 13 (27)       | 58 ± 13 (32) | 43 ± 16 (13) | 68 ± 11 (31) |
|         | mixed     | 60 ± 9   | 60 ± 12 (42)       | 78 ± 9 (48)  | 65 ± 13 (24) | 61 ± 14 (23) |
| gantry  | guns      | 36 ± 8   | 55 ± 13 (31)       | 30 ± 14 (13) | 35 ± 14 (14) | 34 ± 15 (12) |
|         | rails     | 31 ± 8   | 45 ± 13 (34)       | 43 ± 13 (32) | 49 ± 13 (30) | 34 ± 15 (12) |
|         | beams     | 49 ± 9   | 50 ± 12 (37)       | 55 ± 12 (40) | 57 ± 12 (36) | 63 ± 12 (32) |
|         | missiles  | 54 ± 9   | 58 ± 13 (32)       | 54 ± 13 (28) | 46 ± 14 (20) | 44 ± 15 (18) |
|         | torpedoes | 69 ± 7   | 43 ± 13 (28)       | 48 ± 13 (31) | 39 ± 14 (20) | 70 ± 10 (39) |
|         | mixed     | 62 ± 8   | 49 ± 13 (27)       | 69 ± 11 (42) | 73 ± 10 (44) | 55 ± 13 (26) |

**Part sizes.** One to three Larks whose mounts of one kind are filled with parts no larger than S, M or L, against fleets of about the same scrap; cost differences taken out. 700 battles a row. 50 = as good as the other sizes.

| part    | against      | S       | M       | L       |
| ------- | ------------ | ------- | ------- | ------- |
| gun     | small ships  | 62 ± 6  | 38 ± 6  | 50 ± 6  |
|         | same class   | 43 ± 7  | 45 ± 6  | 62 ± 6  |
|         | bigger ships | 21 ± 20 | 50 ± 19 | 79 ± 12 |
|         | carriers     | 38 ± 10 | 46 ± 10 | 66 ± 11 |
| beam    | small ships  | 42 ± 7  | 51 ± 6  | 57 ± 6  |
|         | same class   | 10 ± 12 | 56 ± 16 | 88 ± 7  |
|         | bigger ships | 18 ± 35 | 35 ± 32 | 89 ± 14 |
|         | carriers     | 58 ± 47 | 48 ± 46 | 43 ± 46 |
| missile | small ships  | 42 ± 6  | 56 ± 6  | 52 ± 6  |
|         | same class   | 32 ± 6  | 59 ± 6  | 59 ± 6  |
|         | bigger ships | 20 ± 15 | 64 ± 13 | 69 ± 12 |
|         | carriers     | 52 ± 47 | 49 ± 46 | 49 ± 46 |
| pd      | small ships  | 62 ± 9  | 45 ± 10 | 43 ± 10 |
|         | same class   | 79 ± 28 | 34 ± 40 | 34 ± 40 |
|         | bigger ships | 51 ± 44 | 49 ± 44 | 49 ± 44 |
|         | carriers     | 51 ± 45 | 49 ± 45 | 49 ± 45 |
| emitter | small ships  | 44 ± 6  | 54 ± 6  | 52 ± 6  |
|         | same class   | 41 ± 6  | 52 ± 6  | 57 ± 6  |
|         | bigger ships | 24 ± 13 | 63 ± 11 | 65 ± 11 |
|         | carriers     | 52 ± 47 | 49 ± 47 | 49 ± 47 |
| armour  | small ships  | 39 ± 6  | 55 ± 6  | 55 ± 6  |
|         | same class   | 34 ± 6  | 57 ± 6  | 59 ± 6  |
|         | bigger ships | 16 ± 13 | 74 ± 10 | 65 ± 12 |
|         | carriers     | 29 ± 16 | 62 ± 18 | 59 ± 18 |
| booster | small ships  | 44 ± 7  | 54 ± 6  | 51 ± 6  |
|         | same class   | 14 ± 31 | 68 ± 26 | 74 ± 24 |
|         | bigger ships | 42 ± 42 | 37 ± 42 | 70 ± 34 |
|         | carriers     | 56 ± 46 | 47 ± 46 | 47 ± 46 |
| sensor  | small ships  | 49 ± 9  | 53 ± 8  | 48 ± 9  |
|         | same class   | 36 ± 41 | 78 ± 29 | 34 ± 41 |
|         | bigger ships | 51 ± 44 | 49 ± 43 | 49 ± 43 |
|         | carriers     | 53 ± 47 | 48 ± 46 | 48 ± 46 |

**What each part is worth.** The same ships with and without every part of one kind and size, 60 battles a row. "wins" is how often the ships that kept it win; "dearer by" is what it added to their cost.

| part          | drafts using it | wins    | dearer by % | scrap each |
| ------------- | --------------- | ------- | ----------- | ---------- |
| generator_s   | 729             | 94 ± 7  | 2           | 8          |
| generator_m   | 577             | 100 ± 4 | 4           | 30         |
| generator_l   | 452             | 100 ± 4 | 6           | 70         |
| battery_s     | 506             | 56 ± 13 | 1           | 5          |
| battery_m     | 197             | 45 ± 13 | 1           | 18         |
| battery_l     | 20              | 67 ± 12 | 1           | 40         |
| battery_long  | 200             | 48 ± 13 | 1           | 27         |
| engine_s      | 723             | 64 ± 12 | 4           | 9          |
| engine_m      | 730             | 66 ± 12 | 8           | 34         |
| engine_l      | 550             | 69 ± 12 | 10          | 78         |
| fuel_s        | 525             | 45 ± 13 | 0           | 3          |
| fuel_m        | 396             | 48 ± 13 | 0           | 10         |
| fuel_l        | 299             | 59 ± 12 | 1           | 22         |
| fuel_long     | 255             | 53 ± 13 | 1           | 15         |
| shield_core_s | 641             | 52 ± 13 | 4           | 12         |
| shield_core_m | 700             | 84 ± 10 | 8           | 46         |
| shield_core_l | 465             | 87 ± 9  | 13          | 104        |
| ammo_s        | 261             | 57 ± 13 | 1           | 5          |
| ammo_m        | 236             | 76 ± 11 | 1           | 18         |
| ammo_l        | 326             | 94 ± 7  | 2           | 40         |
| ammo_long     | 420             | 81 ± 10 | 3           | 27         |
| computer_s    | 768             | 52 ± 13 | 1           | 20         |
| computer_m    | 312             | 98 ± 5  | 10          | 70         |
| computer_l    | 456             | 98 ± 5  | 6           | 160        |
| repair_s      | 645             | 57 ± 13 | 2           | 14         |
| repair_m      | 502             | 72 ± 11 | 6           | 50         |
| hangar_m      | 19              | 77 ± 11 | 1           | 55         |
| hangar_l      | 120             | 98 ± 5  | 11          | 120        |
| hangar_long   | 18              | 89 ± 9  | 2           | 80         |
| bomb_bay_m    | 43              | 53 ± 13 | 4           | 34         |
| bomb_bay_long | 144             | 74 ± 11 | 8           | 50         |
| gun_s         | 251             | 92 ± 8  | 2           | 14         |
| gun_m         | 508             | 95 ± 7  | 4           | 45         |
| gun_l         | 337             | 99 ± 5  | 7           | 110        |
| beam_s        | 71              | 95 ± 7  | 4           | 22         |
| beam_m        | 189             | 88 ± 9  | 5           | 70         |
| beam_l        | 129             | 95 ± 7  | 6           | 160        |
| pd_s          | 37              | 59 ± 12 | 0           | 16         |
| pd_m          | 15              | 89 ± 9  | 1           | 48         |
| missile_s     | 84              | 90 ± 8  | 6           | 18         |
| missile_m     | 269             | 100 ± 4 | 9           | 55         |
| missile_l     | 156             | 99 ± 5  | 8           | 130        |
| booster_s     | 31              | 68 ± 12 | 4           | 14         |
| booster_m     | 48              | 83 ± 10 | 6           | 44         |
| booster_l     | 24              | 90 ± 8  | 5           | 100        |
| emitter_s     | 266             | 86 ± 9  | 4           | 18         |
| emitter_m     | 339             | 79 ± 11 | 8           | 52         |
| emitter_l     | 120             | 97 ± 6  | 7           | 120        |
| sensor_s      | 77              | 70 ± 12 | 1           | 16         |
| sensor_m      | 29              | 88 ± 9  | 3           | 48         |
| sensor_l      | 12              | 96 ± 6  | 6           | 100        |
| armour_s      | 243             | 87 ± 9  | 2           | 10         |
| armour_m      | 220             | 91 ± 8  | 4           | 30         |
| armour_l      | 74              | 94 ± 7  | 4           | 70         |

**Computers**, same hull, the yard filling in around each, corrected to equal scrap. 240 battles a row.

| hull    | S      | M       | L       | gunner  | pilot   |
| ------- | ------ | ------- | ------- | ------- | ------- |
| wren    | 2 ± 4  | 83 ± 8  | 75 ± 12 | 40 ± 14 | 82 ± 9  |
| dart    | 3 ± 3  | 71 ± 12 | 74 ± 13 | 22 ± 11 | 95 ± 4  |
| anvil   | 5 ± 5  | 65 ± 11 | 82 ± 8  | 29 ± 11 | 85 ± 7  |
| kestrel | 12 ± 7 | 61 ± 9  | 61 ± 12 | 47 ± 10 | 79 ± 8  |
| lark    | 8 ± 6  | 69 ± 9  | 80 ± 7  | 38 ± 10 | 67 ± 10 |
| shrike  | 7 ± 5  | 65 ± 10 | 83 ± 7  | 29 ± 10 | 80 ± 8  |
| bastion | 20 ± 7 | 56 ± 9  | 70 ± 8  | 52 ± 9  | 56 ± 9  |
| halberd | 12 ± 6 | 66 ± 9  | 83 ± 7  | 39 ± 9  | 55 ± 10 |
| rookery | 19 ± 7 | 66 ± 8  | 75 ± 7  | 37 ± 9  | 55 ± 9  |
| gantry  | 34 ± 8 | 51 ± 8  | 70 ± 7  | 45 ± 8  | 50 ± 9  |

**How computers fly.** The same ships with each computer against the same enemy, one against one, 30 battles a row, until the first computer is hit. "Leaves a straight line" is how far the ship is, after 1.5 seconds, from where its course pointed.

| hull    | computer        | leaves a straight line by | slips sideways at | its shots hit | shots at it hit |
| ------- | --------------- | ------------------------- | ----------------- | ------------- | --------------- |
| wren    | Small computer  | 9.6                       | 1.5               | 45%           | 51%             |
| wren    | Medium computer | 8.8                       | 3.2               | 49%           | 48%             |
| wren    | Large computer  | 10.0                      | 6.9               | 53%           | 49%             |
| wren    | Gunner computer | 7.4                       | 1.2               | 51%           | 55%             |
| wren    | Pilot computer  | 11.2                      | 6.6               | 46%           | 47%             |
| lark    | Small computer  | 5.2                       | 1.0               | 45%           | 56%             |
| lark    | Medium computer | 6.5                       | 2.6               | 51%           | 55%             |
| lark    | Large computer  | 8.3                       | 5.5               | 52%           | 52%             |
| lark    | Gunner computer | 5.3                       | 1.0               | 51%           | 55%             |
| lark    | Pilot computer  | 8.3                       | 5.2               | 47%           | 52%             |
| halberd | Small computer  | 4.4                       | 0.8               | 63%           | 73%             |
| halberd | Medium computer | 5.2                       | 1.9               | 68%           | 74%             |
| halberd | Large computer  | 6.8                       | 4.0               | 70%           | 72%             |
| halberd | Gunner computer | 4.3                       | 0.8               | 71%           | 73%             |
| halberd | Pilot computer  | 7.0                       | 3.8               | 63%           | 70%             |

**Orders.** The same squad on both sides, each told something at random at every range. 1200 battles in the first column, 600 in each of the others.

| order      | any    | destroyers | corvettes | with carriers | gas giant | beams  | missiles | mixed sizes |
| ---------- | ------ | ---------- | --------- | ------------- | --------- | ------ | -------- | ----------- |
| close in   | 60 ± 5 | 57 ± 7     | 60 ± 8    | 57 ± 8        | 54 ± 8    | 64 ± 8 | 43 ± 9   | 58 ± 8      |
| hold range | 43 ± 6 | 44 ± 8     | 39 ± 8    | 45 ± 8        | 49 ± 9    | 40 ± 8 | 64 ± 8   | 47 ± 8      |
| keep away  | 43 ± 6 | 49 ± 8     | 52 ± 9    | 45 ± 8        | 52 ± 8    | 47 ± 7 | 72 ± 8   | 52 ± 8      |
| flank      | 58 ± 6 | 53 ± 8     | 57 ± 8    | 56 ± 8        | 61 ± 8    | 63 ± 8 | 40 ± 9   | 51 ± 8      |
| get above  | 54 ± 6 | 54 ± 8     | 60 ± 8    | 46 ± 8        | 47 ± 8    | 47 ± 8 | 44 ± 9   | 48 ± 8      |
| get below  | 56 ± 6 | 48 ± 8     | 41 ± 8    | 62 ± 7        | 45 ± 8    | 43 ± 8 | 41 ± 9   | 46 ± 9      |
| escort     | 37 ± 6 | 46 ± 8     | 40 ± 8    | 41 ± 8        | 42 ± 8    | 46 ± 9 | 45 ± 9   | 47 ± 9      |

| order          | any    | destroyers | corvettes | with carriers | gas giant | beams  | missiles | mixed sizes |
| -------------- | ------ | ---------- | --------- | ------------- | --------- | ------ | -------- | ----------- |
| nearest        | 48 ± 5 | 45 ± 8     | 47 ± 8    | 50 ± 7        | 41 ± 7    | 46 ± 8 | 28 ± 8   | 45 ± 7      |
| biggest        | 58 ± 5 | 40 ± 7     | 49 ± 8    | 57 ± 7        | 62 ± 8    | 43 ± 8 | 35 ± 8   | 72 ± 7      |
| weakest        | 49 ± 5 | 60 ± 7     | 61 ± 7    | 59 ± 7        | 48 ± 7    | 66 ± 7 | 61 ± 8   | 33 ± 7      |
| most dangerous | 52 ± 5 | 59 ± 7     | 50 ± 7    | 53 ± 8        | 67 ± 7    | 42 ± 7 | 63 ± 8   | 66 ± 7      |
| fighters       | 53 ± 5 | 41 ± 7     | 56 ± 8    | 38 ± 7        | 41 ± 7    | 47 ± 8 | 46 ± 9   | 41 ± 7      |
| same as leader | 40 ± 5 | 56 ± 7     | 39 ± 7    | 42 ± 7        | 41 ± 7    | 55 ± 8 | 67 ± 7   | 42 ± 8      |

| order         | any    | destroyers | corvettes | with carriers | gas giant | beams   | missiles | mixed sizes |
| ------------- | ------ | ---------- | --------- | ------------- | --------- | ------- | -------- | ----------- |
| fire all      | 82 ± 7 | 84 ± 13    | 87 ± 11   | 84 ± 13       | 81 ± 8    | 73 ± 18 | 90 ± 5   | 86 ± 12     |
| save ammo     | 80 ± 8 | 84 ± 13    | 66 ± 21   | 86 ± 13       | 78 ± 9    | 87 ± 12 | 85 ± 8   | 80 ± 16     |
| guns only     | 76 ± 9 | 82 ± 15    | 90 ± 9    | 78 ± 17       | 67 ± 12   | 91 ± 9  | 43 ± 15  | 84 ± 13     |
| missiles only | 2 ± 3  | 1 ± 6      | 1 ± 6     | 1 ± 7         | 3 ± 5     | 1 ± 4   | 2 ± 4    | 1 ± 5       |

**Places.** Mixed squads of 7,000 scrap, 1200 battles in each place.

| style          | clear   | dust    | rocks   | ice     | giant   | wreckfield |
| -------------- | ------- | ------- | ------- | ------- | ------- | ---------- |
| Balanced       | 59 ± 10 | 52 ± 10 | 46 ± 10 | 54 ± 10 | 56 ± 10 | 50 ± 10    |
| Gun line       | 53 ± 10 | 58 ± 10 | 53 ± 10 | 49 ± 10 | 44 ± 10 | 54 ± 10    |
| Lancer         | 39 ± 10 | 37 ± 10 | 41 ± 11 | 43 ± 11 | 56 ± 11 | 41 ± 11    |
| Missile ship   | 52 ± 10 | 57 ± 10 | 53 ± 10 | 39 ± 9  | 57 ± 10 | 64 ± 9     |
| Brawler        | 48 ± 11 | 44 ± 11 | 48 ± 11 | 55 ± 11 | 38 ± 10 | 41 ± 11    |
| Bulwark        | 51 ± 10 | 56 ± 10 | 57 ± 10 | 52 ± 10 | 51 ± 10 | 55 ± 10    |
| Skirmisher     | 55 ± 11 | 52 ± 11 | 53 ± 11 | 49 ± 11 | 43 ± 11 | 49 ± 11    |
| Carrier        | 47 ± 7  | 44 ± 7  | 50 ± 7  | 46 ± 7  | 43 ± 7  | 41 ± 7     |
| Bomber         | 47 ± 15 | 51 ± 15 | 50 ± 15 | 63 ± 14 | 62 ± 14 | 56 ± 15    |
| median seconds | 80      | 87      | 82      | 85      | 80      | 80         |
| timed out %    | 0       | 0       | 0       | 0       | 0       | 0          |

**Ambush.** The same ships on both sides, one side lying in wait. 300 battles a row.

| place      | ships              | ambusher wins | seconds | timed out |
| ---------- | ------------------ | ------------- | ------- | --------- |
| dust       | one destroyer each | 61 ± 6        | 49      | 0%        |
| dust       | squads             | 61 ± 6        | 89      | 2%        |
| rocks      | one destroyer each | 67 ± 5        | 40      | 0%        |
| rocks      | squads             | 63 ± 5        | 84      | 1%        |
| ice        | one destroyer each | 69 ± 5        | 40      | 0%        |
| ice        | squads             | 62 ± 5        | 84      | 1%        |
| giant      | one destroyer each | 69 ± 5        | 42      | 0%        |
| giant      | squads             | 64 ± 5        | 81      | 0%        |
| wreckfield | one destroyer each | 74 ± 5        | 38      | 0%        |
| wreckfield | squads             | 63 ± 5        | 82      | 1%        |

**Raids in one pass.** How often the walls come down, and what is left of the raiders. 60 battles a cell. Guarded = one destroyer in the dock.

| raiders                      | scrap | depot or slip             | slip, guarded            | yard                     | yard, guarded            | foundry                  |
| ---------------------------- | ----- | ------------------------- | ------------------------ | ------------------------ | ------------------------ | ------------------------ |
| 2 bombers + destroyer        | 4465  | 100% down, 98% hull left  | 100% down, 67% hull left | 100% down, 88% hull left | 100% down, 43% hull left | 100% down, 61% hull left |
| 2 fast bombers + 2 corvettes | 2850  | 100% down, 97% hull left  | 100% down, 6% hull left  | 100% down, 79% hull left | 50% down, 2% hull left   | 78% down, 7% hull left   |
| 4 bombers, no escort         | 4462  | 100% down, 99% hull left  | 100% down, 60% hull left | 100% down, 96% hull left | 100% down, 51% hull left | 100% down, 88% hull left |
| 2 destroyers                 | 4478  | 100% down, 100% hull left | 100% down, 76% hull left | 100% down, 72% hull left | 88% down, 16% hull left  | 58% down, 0% hull left   |
| 2 lancers                    | 4600  | 100% down, 97% hull left  | 100% down, 67% hull left | 25% down, 0% hull left   | 2% down, 0% hull left    | 0% down, 0% hull left    |
| 2 missile destroyers         | 4576  | 100% down, 99% hull left  | 100% down, 77% hull left | 100% down, 76% hull left | 85% down, 27% hull left  | 50% down, 5% hull left   |
| 5 corvettes                  | 3125  | 100% down, 76% hull left  | 13% down, 1% hull left   | 0% down, 0% hull left    | 0% down, 0% hull left    | 0% down, 0% hull left    |
| 1 cruiser                    | 4030  | 100% down, 100% hull left | 87% down, 51% hull left  | 92% down, 15% hull left  | 5% down, 0% hull left    | 0% down, 0% hull left    |
| 1 carrier                    | 3711  | 100% down, 100% hull left | 97% down, 76% hull left  | 100% down, 39% hull left | 2% down, 0% hull left    | 0% down, 0% hull left    |

**How long battles last**, seconds. 120 battles a row.

| battle        | shortest tenth | middle | longest tenth | timed out | draws |
| ------------- | -------------- | ------ | ------------- | --------- | ----- |
| wren 1 v 1    | 29             | 43     | 72            | 0%        | 10%   |
| wren 4 v 4    | 38             | 53     | 73            | 0%        | 0%    |
| dart 1 v 1    | 30             | 46     | 72            | 0%        | 6%    |
| dart 4 v 4    | 51             | 64     | 87            | 0%        | 1%    |
| anvil 1 v 1   | 37             | 64     | 88            | 0%        | 3%    |
| anvil 4 v 4   | 66             | 86     | 105           | 1%        | 3%    |
| kestrel 1 v 1 | 30             | 48     | 71            | 0%        | 0%    |
| kestrel 4 v 4 | 44             | 65     | 88            | 0%        | 0%    |
| lark 1 v 1    | 37             | 54     | 70            | 0%        | 5%    |
| lark 4 v 4    | 48             | 63     | 82            | 0%        | 1%    |
| shrike 1 v 1  | 36             | 49     | 70            | 0%        | 5%    |
| shrike 4 v 4  | 49             | 66     | 84            | 0%        | 0%    |
| bastion 1 v 1 | 30             | 50     | 69            | 0%        | 6%    |
| bastion 4 v 4 | 49             | 69     | 88            | 0%        | 2%    |
| halberd 1 v 1 | 57             | 82     | 96            | 0%        | 6%    |
| halberd 4 v 4 | 69             | 93     | 111           | 2%        | 7%    |
| rookery 1 v 1 | 83             | 91     | 98            | 0%        | 12%   |
| rookery 4 v 4 | 85             | 99     | 111           | 1%        | 2%    |
| gantry 1 v 1  | 71             | 85     | 96            | 0%        | 5%    |
| gantry 4 v 4  | 81             | 94     | 106           | 0%        | 1%    |

**Fair to both sides.** The same ships on both sides; how often side 0 wins. 1000 battles a row.

| battle        | side 0 wins |
| ------------- | ----------- |
| one ship each | 47 ± 3      |
| squads        | 51 ± 3      |

**Answers.** Drafts meant to beat a style they have seen, against an ordinary balanced draft; at equal scrap. 60 battles a cell.

| seen                 | balanced draft | `counter` | `counter_tried` |
| -------------------- | -------------- | --------- | --------------- |
| wren Balanced        | 48 ± 13        | 40 ± 12   | 75 ± 11         |
| wren Gun line        | 46 ± 13        | 56 ± 13   | 85 ± 10         |
| wren Lancer          | 53 ± 13        | 45 ± 12   | 62 ± 12         |
| wren Missile ship    | 52 ± 13        | 40 ± 12   | 72 ± 11         |
| wren Brawler         | 53 ± 13        | 53 ± 13   | 80 ± 10         |
| wren Bulwark         | 56 ± 13        | 55 ± 13   | 78 ± 11         |
| wren Skirmisher      | 54 ± 13        | 44 ± 13   | 77 ± 11         |
| lark Balanced        | 45 ± 13        | 66 ± 12   | 63 ± 12         |
| lark Gun line        | 47 ± 13        | 76 ± 10   | 67 ± 12         |
| lark Lancer          | 30 ± 11        | 45 ± 13   | 47 ± 13         |
| lark Missile ship    | 60 ± 13        | 34 ± 12   | 60 ± 13         |
| lark Brawler         | 57 ± 13        | 39 ± 12   | 56 ± 12         |
| lark Bulwark         | 53 ± 13        | 56 ± 12   | 66 ± 12         |
| lark Skirmisher      | 38 ± 12        | 45 ± 13   | 39 ± 12         |
| bastion Balanced     | 35 ± 12        | 51 ± 13   | 62 ± 12         |
| bastion Gun line     | 40 ± 12        | 54 ± 13   | 68 ± 12         |
| bastion Lancer       | 31 ± 12        | 33 ± 12   | 45 ± 13         |
| bastion Missile ship | 71 ± 12        | 81 ± 10   | 74 ± 11         |
| bastion Brawler      | 32 ± 12        | 60 ± 13   | 64 ± 12         |
| bastion Bulwark      | 43 ± 13        | 48 ± 13   | 67 ± 12         |
| bastion Skirmisher   | 42 ± 13        | 46 ± 13   | 57 ± 12         |
| mean                 | 47             | 51        | 65              |

**The Foreman's copies** against the ships they were copied from. 400 battles a row.

| copied from          | hull    | Foreman wins | costs more by |
| -------------------- | ------- | ------------ | ------------- |
| finished drafts      | wren    | 56 ± 5       | +1%           |
| finished drafts      | lark    | 52 ± 5       | +1%           |
| finished drafts      | bastion | 56 ± 5       | +1%           |
| half-finished drafts | wren    | 65 ± 5       | +8%           |
| half-finished drafts | lark    | 59 ± 5       | +3%           |
| half-finished drafts | bastion | 63 ± 5       | +4%           |

## The map
All on rules version 2.

The strategic computer changed after the battle tables above were made. Battles did not. "Before" and "after" are the same seeds.

**Conquest with nobody at the controls** (`sdsim war conquest --idle`): the computer should win, and before it often never did. Limits: 90, 120 and 150 minutes of map time for small, medium and large. The first seeds were used while working on it; the fresh ones (301 and up) were not looked at until it was done.

| wars | before | after |
| --- | --- | --- |
| small, first seeds, all levels but Master, places and factions exchanged | 59 of 112 ended | 112 of 112 |
| small, fresh seeds, all four levels, places and factions exchanged | 92 of 160 | 160 of 160 |
| medium | 40 of 40 | 40 of 40 |
| large | 20 of 20 | 20 of 20 |

A small one now takes about 20 minutes.

**Conquest, computer against computer:**

| wars | before | after |
| --- | --- | --- |
| small, 120 minutes | 529 of 530 ended | 529 of 530 |
| medium, 120 minutes | 39 of 40 | 40 of 40 |
| large, 150 minutes | 24 of 30 | 30 of 30 |

- The one small war still going (seed 1247) was a close one and ended at 122:35.
- **Coming back:** of 300 small wars (seeds 1001 to 1300) 7 were won by a side that had had under a fifth of the other's warships and no more bases; 5 before. Side 0 won 142, 140 before. In 230 others it was 4, and 8 before. Too few either way to call a difference.

After the last pushes were put into the missions, haulers changed a little too: they no longer turn back from an open base when its walls begin to mend. So the wars were tried once more. With nobody at the controls 160 of 160 small wars ended (seeds 301 to 340, places and factions exchanged, Journeyman). Computer against computer, 150 small wars on fresh seeds (2001 to 2150): 150 ended and side 0 won 76, both before and after. The other tables above were not made again.

**Campaign, computer against computer** (`sdsim war missions --campaign`, no redrafts, Journeyman, a mission counts as stopped after 60 minutes). "Beta" is beta 2; "now" has the last pushes in the missions:

| campaigns that reached an ending | before | beta | now |
| --- | --- | --- | --- |
| seeds 1 to 12 | 6 of 12 | 12 of 12 | not played again |
| seeds 21 to 32, each with both answers | 9 of 24 | 23 of 24 | not played again |
| seeds 41 to 88, half with each answer | 27 of 48 | 41 of 48 | 46 of 48 |
| seeds 201 to 248 (fresh), half with each answer | not played | 44 of 48 | 47 of 48 |

- **In the beta** 7 of the 48 campaigns from seed 41 did not end, 6 of them stopped at 60 minutes.
- **Now** one mission in the 96 was still going after 60 minutes, in The Crucible. The other two campaigns lost one mission three times.
- Whole campaigns at all four settings, 96 at each, are in `PLAYTHROUGH.md`.

**Played through the screens** by the scripted player:

- **Campaign**, Journeyman, once with each answer: all twelve missions won both times at the first try, with redrafts used, ending in **The Open Yard** (seed 4) and **New Owners** (seed 5).
- **Conquest**, six small maps from each side: it took 5 of 12 (6 of 12 before). Seeds 6, 7 and 8 are lost from both sides, and seed 9 from one. So Conquest can be won, but not by this player on every map.

Also:

- **No person has timed any of it.**
- **Challenges** (`sdsim war challenges`): medals found per try, of some 520 fleets each.

| challenge | tried | bronze | silver | gold |
| --- | --- | --- | --- | --- |
| First Coat | 520 | 417 | 275 | 88 |
| Three Small Problems | 520 | 484 | 387 | 79 |
| Penny Wise | 520 | 38 | 18 | 4 |
| No Shells | 534 | 105 | 48 | 3 |
| Cold Iron | 520 | 505 | 484 | 47 |
| One Idea at a Time | 534 | 259 | 192 | 53 |
| Knock First | 520 | 327 | 196 | 18 |
| Low Ceiling | 520 | 227 | 186 | 12 |
| Cold Store | 520 | 77 | 34 | 6 |
| Somebody Behind You | 526 | 142 | 69 | 18 |
| After You | 520 | 146 | 79 | 5 |
| Wasps at a Picnic | 520 | 253 | 177 | 6 |
| Heavy Weather | 532 | 157 | 90 | 25 |
| Paper Planes | 520 | 300 | 207 | 59 |
| Umbrella | 526 | 158 | 66 | 21 |
| She Pulls to Port | 520 | 122 | 66 | 39 |
| Big and Slow | 520 | 129 | 34 | 4 |
| The Shop Steward | 534 | 266 | 121 | 23 |
| The Long Arm | 520 | 128 | 66 | 16 |
| Four of a Kind | 534 | 107 | 59 | 27 |
| The Attic | 534 | 142 | 112 | 54 |
| The Night Bell | 534 | 288 | 103 | 4 |
| Corrected in Red | 534 | 83 | 30 | 10 |
| The Last Shift | 534 | 61 | 27 | 14 |
