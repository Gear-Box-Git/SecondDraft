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
Third round. The numbers in brackets are from the second round, unless another is named.
- **Hulls in mixed squads** lie between 44 and 58%, margins 4 to 10 (41 to 60). The Wren is at 58 ± 10%, so it may still be a little strong. It was 71% two rounds ago.
- **Styles in mixed squads** lie between 41 and 59% (40 to 61). Skirmishers are at 50 ± 5% (43, and 35 before that). Lancers are lowest, Bulwarks highest.
- **Fleets of a single hull are less even than they were**: Anvils win 66 ± 4%, Kestrels 35 and Darts 37 (all were within 41 to 56). Numbers were set for mixed squads, and this is the price.
- **Time runs out less.** Kestrel styles 4% (17), every other hull 2% or less; four a side, no hull is above 3%.
- **Anvils keep their computer more often**: lost in 30% of duels deep inside and 41% at the plating (70 and 66). Thick plating (`skin`) stops a third of each shot before it reaches a room; the hull still feels all of it.
- **Where the computer sits matters** on the other hulls as before: a Lark's is lost in 2% of duels deep inside, 27% at the plating; a Bastion's 4 and 38%, with wins 51 against 39%.
- **Small side plates** win 28 to 42% against larger ones (16 to 27). They are cheap and light, and still second best on a mount that takes more.
- **Larger sensors have a use.** The yard now draws them on some Larks, Shrikes, Gantries and others: 29 drafts of 768 use a medium one, 12 a large one, and ships that keep them win 84 and 91%.
- **Lancers in dust** win 33 ± 10% (14). Dust should still be a poor place for beams.
- **Styles on one hull**: 59 of 64 cells lie between 40 and 60%. The others are Dart, Shrike and Bastion lancers and Lark skirmishers (61 to 64%) and Gantry carriers (39%), all with the margin reaching 60 or 40.
- **Light guns have a job.** On the same ship they beat bigger guns against corvettes and bombers (63 ± 6% against 32 and 55%) and lose to cruisers (23 ± 22%, a rough figure).
- **Turning points still happen**, a little less often: in small fleet fights the main computer is lost in 37 to 66% of battles (42 to 71). A power cut is now told only when it lasted: in 19 to 28% of them (35 to 62).
- **Ambush** wins 57 to 70% at equal strength. **Answers** from `counter_tried` win 66% on average, against 48% for an ordinary draft in the same seat.
- **The Foreman** wins 52 to 58% against a finished drawing with the ship he copied from it, 59 to 64% against a half-finished one.
- **Advice helps those who need it.** Every change was made by itself and the battle fought again 12 times before and after. On half-finished squads one change to one ship raised the chance to win by
  7.2 ± 1.4 points (200 battles, 823 changes), on finished ones by 1.6 ± 1.4 (561 changes). A shield core, generator, store or repair bay is only advised if it adds a tenth or more.
- **Challenges**: gold was found on all 24 with drafted fleets, in about 520 tries each. The rarest were No Shells (3), Penny Wise, Big and Slow and Night Bell (4 each).

## Known soft spots
- Fleets of nothing but Anvils are too strong, and fleets of nothing but Darts or Kestrels too weak (see above).
- By place, at 7,000 scrap, bombers win 54 to 72% (margins 12 to 14), and Bulwarks 65 ± 9% in the wreckfield.
- Weapons taken alone still lean by hull. Bastion rails got stronger (88 ± 8%, was 74). Shrike rails are at 36 ± 11% (28), no worse than its guns. Rookeries with beams alone win 27 ± 9% (19): it is slow and
  has three medium mounts, and Lancer is not among its styles. Wrens and Darts do badly with missiles or torpedoes alone (8 to 10%, were 24 to 32), Bastions with torpedoes (13%), Anvils with a mixture (19%).
- A computer advised for a ship with a small one ("computer") did not help: -6 ± 7 points in 17 changes. Too few to say more.
- Lark lancers are hard to answer: `counter_tried` wins 37 ± 12% against them.
- `counter`, without practice fights, is no better than an ordinary draft (51 against 48%). Use `counter_tried` where there is time.
- Five corvettes take depots and unguarded slips only, and two lancers seldom get through a yard (18%).

## Turning points
300 battles a column, in every place. "Before" is the rules as they stood at the second review.

| happened, before → after | one against one | two against two | four against four | squads of 4,500 | squads of 10,000 |
| --- | --- | --- | --- | --- | --- |
| main computer lost | 8% → 14% | 22% → 37% | 43% → 56% | 42% → 66% | 69% → 90% |
| stores cut off | 3% → 1% | 4% → 4% | 9% → 9% | 10% → 11% | 19% → 19% |
| store exploded | 50% → 48% | 79% → 78% | 98% → 96% | 79% → 81% | 99% → 98% |
| guns silent after a hit | 15% → 13% | 35% → 30% | 51% → 49% | 39% → 41% | 72% → 69% |
| power lost to a hit | 40% → 30% | 69% → 66% | 87% → 90% | 87% → 85% | 97% → 98% |
| adrift | 4% → 2% | 9% → 9% | 19% → 14% | 18% → 22% | 33% → 42% |
| time ran out | 2% → 0% | 3% → 0% | 3% → 0% | 2% → 0% | 2% → 0% |

| told as a key moment, before → after | one against one | two against two | four against four | squads of 4,500 | squads of 10,000 |
| --- | --- | --- | --- | --- | --- |
| main computer lost | 4% → 9% | 7% → 18% | 9% → 32% | 12% → 43% | 13% → 59% |
| stores cut off | 0% → 0% | 0% → 2% | 0% → 3% | 1% → 5% | 1% → 9% |
| store exploded | 30% → 22% | 46% → 42% | 44% → 64% | 45% → 42% | 52% → 66% |
| guns silent after a hit | 0% → 4% | 0% → 14% | 0% → 16% | 0% → 18% | 0% → 24% |
| power lost to a hit | 38% → 11% | 40% → 21% | 46% → 19% | 58% → 28% | 51% → 30% |
| adrift | 3% → 2% | 5% → 5% | 12% → 9% | 11% → 14% | 25% → 26% |

As they are now, in full:

**Turning points.** 300 battles a column, in every place. The first number is how often it happened to somebody; in brackets, how often it was picked as a key moment.

| in how many battles                      | one against one | two against two | four against four | squads of 4,500 | squads of 10,000 |
| ---------------------------------------- | --------------- | --------------- | ----------------- | --------------- | ---------------- |
| main computer lost                       | 14% (9%)        | 37% (18%)       | 56% (32%)         | 66% (43%)       | 90% (59%)        |
| backup, aim down 12 or more              | 10% (0%)        | 22% (0%)        | 39% (0%)          | 50% (0%)        | 71% (0%)         |
| no computer left                         | 2% (0%)         | 9% (0%)         | 14% (0%)          | 21% (0%)        | 39% (0%)         |
| store exploded                           | 48% (22%)       | 78% (42%)       | 96% (64%)         | 81% (42%)       | 98% (66%)        |
| stores cut off                           | 1% (0%)         | 4% (2%)         | 9% (3%)           | 11% (5%)        | 19% (9%)         |
| guns silent after a hit                  | 13% (4%)        | 30% (14%)       | 49% (16%)         | 41% (18%)       | 69% (24%)        |
| power lost to a hit                      | 30% (11%)       | 66% (21%)       | 90% (19%)         | 85% (28%)       | 98% (30%)        |
| adrift without power                     | 0% (0%)         | 0% (0%)         | 0% (0%)           | 1% (0%)         | 3% (0%)          |
| adrift                                   | 2% (2%)         | 9% (5%)         | 14% (9%)          | 22% (14%)       | 42% (26%)        |
| computer lost and the ship fought on 8 s | 6%              | 15%             | 19%               | 34%             | 47%              |
| computers lost, of all ships             | 7%              | 10%             | 11%               | 21%             | 22%              |
| ship fought on 8 s or more after that    | 47%             | 39%             | 25%               | 37%             | 30%              |
| the side that lost one first still won   | 2%              | 20%             | 31%               | 44%             | 46%              |
| time ran out                             | 0%              | 0%              | 0%                | 0%              | 0%               |

**The first key moment** is about:

| first moment    | one against one | two against two | four against four | squads of 4,500 | squads of 10,000 |
| --------------- | --------------- | --------------- | ----------------- | --------------- | ---------------- |
| power           | 1%              | 6%              | 4%                | 6%              | 4%               |
| main computer   | 1%              | 7%              | 6%                | 20%             | 16%              |
| a shield down   | 72%             | 43%             | 25%               | 31%             | 27%              |
| an explosion    | 8%              | 25%             | 49%               | 18%             | 27%              |
| a gun shot away | 2%              | 3%              | 1%                | 3%              | 3%               |
| fighters away   | 3%              | 1%              | 1%                | 0%              | 0%               |
| a ship lost     | 4%              | 1%              | 0%                | 0%              | 0%               |
| a ship adrift   | 0%              | 2%              | 2%                | 6%              | 6%               |
| a ship got away | 0%              | 0%              | 0%                | 0%              | 0%               |
| a collision     | 6%              | 3%              | 2%                | 5%              | 6%               |
| ammo cut off    | 0%              | 1%              | 2%                | 2%              | 2%               |
| something else  | 3%              | 8%              | 9%                | 9%              | 9%               |

**Where the computer sits.** The same ships against the same enemies, 200 battles a cell, with the main computer changed over with another room of its size: as deep, or as near the plating, as the drawing allows.

| hull    | lost, deep | lost, at the plating | won, deep | won, at the plating |
| ------- | ---------- | -------------------- | --------- | ------------------- |
| wren    | 28%        | 39%                  | 42%       | 33%                 |
| anvil   | 30%        | 41%                  | 31%       | 32%                 |
| lark    | 2%         | 27%                  | 42%       | 38%                 |
| shrike  | 6%         | 35%                  | 55%       | 46%                 |
| bastion | 4%         | 38%                  | 51%       | 39%                 |
| halberd | 0%         | 6%                   | 50%       | 47%                 |
| gantry  | 9%         | 20%                  | 60%       | 60%                 |

## Five reports out of forty
`sdsim reports --n 40 --seed 9`, all read as a player would. Three things were put right on the way: a summary that named two ships while a third made the last hole, a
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

**Mixed squads.** 6000 battles between random squads of equal scrap (4,500, 7,000 or 10,000) in every place; median 81 s, 0% timed out, 3% drawn in all. Each number is the chance of a squad made only of that hull or style against the average squad. A tenth more scrap makes an even fight 78%.

| hull    | win %   |
| ------- | ------- |
| wren    | 58 ± 10 |
| dart    | 53 ± 10 |
| anvil   | 55 ± 7  |
| kestrel | 47 ± 9  |
| lark    | 44 ± 5  |
| shrike  | 49 ± 5  |
| bastion | 53 ± 4  |
| halberd | 45 ± 4  |
| rookery | 49 ± 4  |
| gantry  | 48 ± 4  |

| style        | win %  |
| ------------ | ------ |
| Balanced     | 52 ± 4 |
| Gun line     | 50 ± 4 |
| Lancer       | 41 ± 5 |
| Missile ship | 48 ± 4 |
| Brawler      | 51 ± 5 |
| Bulwark      | 59 ± 4 |
| Skirmisher   | 50 ± 5 |
| Carrier      | 50 ± 3 |
| Bomber       | 52 ± 6 |

**Hulls: fleets of one hull against fleets of another, at equal scrap, every place.** 3000 battles, median 70 s, 0% timed out. Cells are plain shares and rough.

| hull    | win %  | wren | dart | anvil | kestrel | lark | shrike | bastion | halberd | rookery | gantry |
| ------- | ------ | ---- | ---- | ----- | ------- | ---- | ------ | ------- | ------- | ------- | ------ |
| wren    | 46 ± 4 | -    | 70   | 27    | 82      | 20   | 27     | 20      | 10      | 23      | 12     |
| dart    | 37 ± 4 | 30   | -    | 16    | 66      | 19   | 21     | 24      | 23      | 34      | 21     |
| anvil   | 66 ± 4 | 73   | 84   | -     | 72      | 50   | 71     | 60      | 51      | 43      | 67     |
| kestrel | 35 ± 4 | 18   | 34   | 28    | -       | 43   | 29     | 55      | 37      | 49      | 50     |
| lark    | 54 ± 4 | 80   | 81   | 50    | 57      | -    | 59     | 53      | 46      | 33      | 44     |
| shrike  | 50 ± 4 | 73   | 79   | 29    | 71      | 41   | -      | 45      | 48      | 47      | 65     |
| bastion | 51 ± 4 | 80   | 76   | 40    | 45      | 47   | 55     | -       | 84      | 67      | 58     |
| halberd | 55 ± 4 | 90   | 77   | 49    | 63      | 54   | 52     | 16      | -       | 45      | 29     |
| rookery | 56 ± 4 | 77   | 66   | 57    | 51      | 67   | 53     | 33      | 55      | -       | 54     |
| gantry  | 50 ± 4 | 88   | 79   | 33    | 50      | 56   | 35     | 42      | 71      | 46      | -      |

**Styles, on each hull against the same hull.** 800 battles a row. Only the styles that suit the hull (`Style::suits`); haulers have one.

| hull       | own trade | balanced | gun line | lancer  | missiles | brawler | bulwark | skirmisher | seconds | timed out |
| ---------- | --------- | -------- | -------- | ------- | -------- | ------- | ------- | ---------- | ------- | --------- |
| wren x5    |           | 53 ± 6   | 53 ± 6   | 56 ± 7  | 48 ± 7   | 53 ± 6  | 45 ± 6  | 42 ± 6     | 56      | 0%        |
| dart x5    |           | 41 ± 6   | 42 ± 6   | 64 ± 10 | 43 ± 6   | 53 ± 9  | 53 ± 6  | 55 ± 8     | 67      | 0%        |
| anvil x4   | 59 ± 8    | 48 ± 5   | 40 ± 5   |         | 54 ± 6   | 58 ± 5  | 41 ± 8  |            | 80      | 1%        |
| kestrel x4 | 54 ± 5    | 44 ± 5   | 56 ± 5   |         | 46 ± 5   | 57 ± 8  | 44 ± 10 |            | 87      | 4%        |
| lark x3    |           | 40 ± 6   | 55 ± 9   | 56 ± 8  | 43 ± 7   | 51 ± 6  | 44 ± 7  | 61 ± 6     | 60      | 0%        |
| shrike x3  |           | 49 ± 6   | 44 ± 6   | 62 ± 9  | 42 ± 6   | 53 ± 6  | 52 ± 7  | 47 ± 6     | 61      | 0%        |
| bastion x2 |           | 49 ± 6   | 55 ± 6   | 61 ± 7  | 50 ± 6   | 53 ± 6  | 40 ± 6  | 43 ± 6     | 62      | 0%        |
| halberd x2 |           | 54 ± 6   | 48 ± 7   | 48 ± 6  | 41 ± 6   | 50 ± 5  | 53 ± 6  | 55 ± 6     | 87      | 0%        |
| rookery x2 | 46 ± 5    | 44 ± 4   | 54 ± 5   |         | 51 ± 4   |         | 55 ± 5  |            | 94      | 2%        |
| gantry x2  | 39 ± 6    | 56 ± 4   | 49 ± 4   |         | 51 ± 4   |         | 56 ± 6  |            | 88      | 0%        |

**Weapon families**, same hull, same yard filling the inside, corrected to equal scrap. 240 battles a row. Rails and torpedoes need unlocking.

| hull    | guns    | rails   | beams   | missiles | torpedoes | mixed   |
| ------- | ------- | ------- | ------- | -------- | --------- | ------- |
| wren    | 83 ± 9  | 83 ± 9  | 63 ± 13 | 8 ± 6    | 10 ± 7    | 71 ± 11 |
| dart    | 65 ± 15 | 93 ± 6  | 84 ± 9  | 10 ± 7   | 10 ± 6    | 39 ± 13 |
| anvil   | 44 ± 13 | 61 ± 10 | 67 ± 10 | 53 ± 10  | 61 ± 14   | 19 ± 8  |
| kestrel | 31 ± 12 | 44 ± 10 | 58 ± 9  | 61 ± 9   | 74 ± 14   | 32 ± 12 |
| lark    | 40 ± 12 | 77 ± 10 | 52 ± 11 | 34 ± 11  | 53 ± 10   | 41 ± 10 |
| shrike  | 36 ± 12 | 36 ± 11 | 64 ± 11 | 52 ± 10  | 63 ± 9    | 49 ± 10 |
| bastion | 46 ± 12 | 88 ± 8  | 57 ± 12 | 37 ± 11  | 13 ± 7    | 58 ± 11 |
| halberd | 43 ± 10 | 68 ± 11 | 57 ± 11 | 45 ± 9   | 36 ± 11   | 49 ± 10 |
| rookery | 38 ± 10 | 56 ± 10 | 27 ± 9  | 66 ± 9   | 64 ± 9    | 51 ± 10 |
| gantry  | 44 ± 11 | 36 ± 10 | 51 ± 10 | 49 ± 10  | 60 ± 9    | 60 ± 10 |

**Part sizes.** One to three Larks whose mounts of one kind are filled with parts no larger than S, M or L, against fleets of about the same scrap; cost differences taken out. 700 battles a row. 50 = as good as the other sizes.

| part    | against      | S       | M       | L       |
| ------- | ------------ | ------- | ------- | ------- |
| gun     | small ships  | 63 ± 6  | 32 ± 5  | 55 ± 6  |
|         | same class   | 48 ± 7  | 43 ± 6  | 59 ± 6  |
|         | bigger ships | 23 ± 22 | 57 ± 18 | 72 ± 15 |
|         | carriers     | 44 ± 10 | 47 ± 10 | 58 ± 10 |
| beam    | small ships  | 51 ± 7  | 49 ± 6  | 51 ± 6  |
|         | same class   | 4 ± 15  | 71 ± 23 | 90 ± 11 |
|         | bigger ships | 29 ± 40 | 23 ± 38 | 90 ± 18 |
|         | carriers     | 58 ± 47 | 48 ± 46 | 43 ± 46 |
| missile | small ships  | 46 ± 6  | 54 ± 6  | 50 ± 6  |
|         | same class   | 29 ± 5  | 59 ± 6  | 63 ± 6  |
|         | bigger ships | 30 ± 14 | 55 ± 12 | 66 ± 10 |
|         | carriers     | 52 ± 47 | 49 ± 46 | 49 ± 46 |
| pd      | small ships  | 54 ± 10 | 46 ± 10 | 49 ± 10 |
|         | same class   | 50 ± 43 | 50 ± 43 | 50 ± 43 |
|         | bigger ships | 51 ± 44 | 49 ± 44 | 49 ± 44 |
|         | carriers     | 52 ± 45 | 49 ± 45 | 49 ± 45 |
| emitter | small ships  | 47 ± 6  | 46 ± 6  | 58 ± 6  |
|         | same class   | 41 ± 6  | 57 ± 6  | 52 ± 6  |
|         | bigger ships | 29 ± 14 | 58 ± 12 | 64 ± 11 |
|         | carriers     | 52 ± 47 | 49 ± 46 | 49 ± 46 |
| armour  | small ships  | 42 ± 6  | 54 ± 6  | 54 ± 6  |
|         | same class   | 36 ± 6  | 58 ± 6  | 57 ± 6  |
|         | bigger ships | 28 ± 12 | 58 ± 11 | 65 ± 10 |
|         | carriers     | 32 ± 16 | 55 ± 18 | 64 ± 18 |
| booster | small ships  | 44 ± 7  | 51 ± 7  | 55 ± 6  |
|         | same class   | 13 ± 29 | 70 ± 25 | 75 ± 23 |
|         | bigger ships | 26 ± 37 | 53 ± 34 | 71 ± 28 |
|         | carriers     | 56 ± 46 | 47 ± 46 | 47 ± 46 |
| sensor  | small ships  | 50 ± 9  | 50 ± 8  | 50 ± 8  |
|         | same class   | 50 ± 43 | 50 ± 43 | 50 ± 43 |
|         | bigger ships | 51 ± 44 | 49 ± 43 | 49 ± 43 |
|         | carriers     | 53 ± 47 | 48 ± 46 | 48 ± 46 |

**What each part is worth.** The same ships with and without every part of one kind and size, 60 battles a row. "wins" is how often the ships that kept it win; "dearer by" is what it added to their cost.

| part          | drafts using it | wins    | dearer by % | scrap each |
| ------------- | --------------- | ------- | ----------- | ---------- |
| generator_s   | 729             | 100 ± 4 | 3           | 8          |
| generator_m   | 577             | 88 ± 9  | 4           | 30         |
| generator_l   | 452             | 100 ± 4 | 6           | 70         |
| battery_s     | 506             | 59 ± 12 | 1           | 5          |
| battery_m     | 197             | 38 ± 12 | 1           | 18         |
| battery_l     | 20              | 50 ± 13 | 1           | 40         |
| battery_long  | 200             | 48 ± 13 | 1           | 27         |
| engine_s      | 723             | 61 ± 12 | 5           | 9          |
| engine_m      | 730             | 68 ± 12 | 7           | 34         |
| engine_l      | 550             | 82 ± 10 | 9           | 78         |
| fuel_s        | 525             | 53 ± 13 | 1           | 3          |
| fuel_m        | 396             | 52 ± 13 | 1           | 10         |
| fuel_l        | 299             | 62 ± 12 | 1           | 22         |
| fuel_long     | 255             | 53 ± 13 | 1           | 15         |
| shield_core_s | 641             | 57 ± 13 | 3           | 12         |
| shield_core_m | 700             | 74 ± 11 | 8           | 46         |
| shield_core_l | 465             | 95 ± 7  | 15          | 104        |
| ammo_s        | 261             | 42 ± 12 | 1           | 5          |
| ammo_m        | 236             | 52 ± 13 | 1           | 18         |
| ammo_l        | 326             | 92 ± 8  | 2           | 40         |
| ammo_long     | 420             | 89 ± 9  | 3           | 27         |
| computer_s    | 768             | 58 ± 12 | 2           | 20         |
| computer_m    | 312             | 94 ± 7  | 10          | 70         |
| computer_l    | 456             | 97 ± 6  | 5           | 160        |
| repair_s      | 645             | 51 ± 13 | 2           | 14         |
| repair_m      | 502             | 71 ± 12 | 6           | 50         |
| hangar_m      | 19              | 72 ± 12 | 1           | 55         |
| hangar_l      | 120             | 100 ± 4 | 13          | 120        |
| hangar_long   | 18              | 86 ± 9  | 2           | 80         |
| bomb_bay_m    | 43              | 48 ± 13 | 4           | 34         |
| bomb_bay_long | 144             | 78 ± 11 | 6           | 50         |
| gun_s         | 251             | 94 ± 7  | 2           | 14         |
| gun_m         | 508             | 92 ± 8  | 4           | 45         |
| gun_l         | 337             | 98 ± 5  | 6           | 110        |
| beam_s        | 71              | 97 ± 6  | 3           | 22         |
| beam_m        | 189             | 96 ± 6  | 7           | 70         |
| beam_l        | 129             | 99 ± 5  | 5           | 160        |
| pd_s          | 37              | 57 ± 13 | 1           | 16         |
| pd_m          | 15              | 85 ± 10 | 1           | 48         |
| missile_s     | 84              | 93 ± 7  | 6           | 18         |
| missile_m     | 269             | 98 ± 6  | 8           | 55         |
| missile_l     | 156             | 96 ± 6  | 7           | 130        |
| booster_s     | 31              | 78 ± 11 | 5           | 14         |
| booster_m     | 48              | 87 ± 9  | 8           | 44         |
| booster_l     | 24              | 89 ± 9  | 5           | 100        |
| emitter_s     | 266             | 92 ± 8  | 5           | 18         |
| emitter_m     | 339             | 95 ± 7  | 5           | 52         |
| emitter_l     | 120             | 100 ± 4 | 7           | 120        |
| sensor_s      | 77              | 64 ± 12 | 1           | 16         |
| sensor_m      | 29              | 84 ± 10 | 3           | 48         |
| sensor_l      | 12              | 91 ± 8  | 6           | 100        |
| armour_s      | 243             | 82 ± 10 | 2           | 10         |
| armour_m      | 220             | 98 ± 6  | 4           | 30         |
| armour_l      | 74              | 96 ± 6  | 4           | 70         |

**Computers**, same hull, the yard filling in around each, corrected to equal scrap. 240 battles a row.

| hull    | S      | M       | L       | gunner  | pilot  |
| ------- | ------ | ------- | ------- | ------- | ------ |
| wren    | 10 ± 8 | 75 ± 9  | 62 ± 13 | 32 ± 10 | 79 ± 8 |
| dart    | 2 ± 4  | 81 ± 9  | 81 ± 11 | 24 ± 12 | 88 ± 6 |
| anvil   | 2 ± 4  | 75 ± 11 | 86 ± 8  | 32 ± 13 | 86 ± 7 |
| kestrel | 13 ± 8 | 62 ± 9  | 64 ± 12 | 35 ± 9  | 81 ± 7 |
| lark    | 10 ± 6 | 65 ± 9  | 72 ± 8  | 46 ± 10 | 69 ± 8 |
| shrike  | 9 ± 6  | 53 ± 10 | 86 ± 6  | 36 ± 10 | 71 ± 9 |
| bastion | 26 ± 8 | 52 ± 8  | 68 ± 8  | 51 ± 8  | 55 ± 8 |
| halberd | 13 ± 6 | 65 ± 9  | 76 ± 8  | 36 ± 9  | 66 ± 8 |
| rookery | 10 ± 6 | 66 ± 9  | 74 ± 8  | 39 ± 9  | 71 ± 8 |
| gantry  | 28 ± 8 | 59 ± 8  | 60 ± 8  | 50 ± 8  | 54 ± 8 |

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
| close in   | 60 ± 6 | 51 ± 8     | 55 ± 8    | 59 ± 8        | 63 ± 7    | 63 ± 8 | 47 ± 8   | 59 ± 9      |
| hold range | 42 ± 6 | 43 ± 8     | 39 ± 8    | 48 ± 8        | 52 ± 8    | 46 ± 8 | 61 ± 8   | 47 ± 9      |
| keep away  | 45 ± 6 | 50 ± 8     | 51 ± 9    | 47 ± 8        | 39 ± 8    | 43 ± 9 | 65 ± 9   | 47 ± 8      |
| flank      | 57 ± 6 | 55 ± 8     | 64 ± 8    | 55 ± 8        | 56 ± 8    | 57 ± 7 | 36 ± 9   | 61 ± 9      |
| get above  | 50 ± 6 | 51 ± 8     | 61 ± 8    | 37 ± 8        | 50 ± 8    | 49 ± 8 | 47 ± 9   | 47 ± 8      |
| get below  | 55 ± 6 | 49 ± 9     | 32 ± 8    | 61 ± 8        | 47 ± 8    | 49 ± 8 | 38 ± 8   | 51 ± 9      |
| escort     | 42 ± 5 | 51 ± 8     | 50 ± 8    | 42 ± 8        | 44 ± 8    | 44 ± 8 | 55 ± 9   | 38 ± 9      |

| order          | any    | destroyers | corvettes | with carriers | gas giant | beams  | missiles | mixed sizes |
| -------------- | ------ | ---------- | --------- | ------------- | --------- | ------ | -------- | ----------- |
| nearest        | 49 ± 5 | 47 ± 7     | 47 ± 8    | 47 ± 7        | 53 ± 7    | 51 ± 7 | 38 ± 8   | 45 ± 8      |
| biggest        | 52 ± 5 | 41 ± 7     | 47 ± 8    | 52 ± 7        | 60 ± 7    | 46 ± 7 | 38 ± 8   | 69 ± 7      |
| weakest        | 47 ± 5 | 54 ± 7     | 54 ± 8    | 57 ± 7        | 46 ± 7    | 63 ± 7 | 67 ± 8   | 31 ± 7      |
| most dangerous | 50 ± 5 | 58 ± 8     | 50 ± 8    | 54 ± 7        | 50 ± 7    | 40 ± 8 | 55 ± 8   | 68 ± 7      |
| fighters       | 59 ± 5 | 41 ± 7     | 54 ± 7    | 49 ± 8        | 45 ± 7    | 46 ± 8 | 42 ± 8   | 43 ± 8      |
| same as leader | 43 ± 5 | 59 ± 7     | 49 ± 8    | 40 ± 8        | 46 ± 7    | 54 ± 7 | 59 ± 8   | 43 ± 8      |

| order         | any    | destroyers | corvettes | with carriers | gas giant | beams   | missiles | mixed sizes |
| ------------- | ------ | ---------- | --------- | ------------- | --------- | ------- | -------- | ----------- |
| fire all      | 79 ± 4 | 84 ± 13    | 84 ± 7    | 84 ± 13       | 83 ± 14   | 73 ± 18 | 88 ± 5   | 85 ± 12     |
| save ammo     | 73 ± 6 | 84 ± 14    | 49 ± 14   | 89 ± 10       | 82 ± 15   | 88 ± 11 | 85 ± 7   | 78 ± 17     |
| guns only     | 66 ± 7 | 82 ± 14    | 90 ± 5    | 72 ± 19       | 82 ± 15   | 89 ± 10 | 39 ± 13  | 87 ± 12     |
| missiles only | 5 ± 3  | 1 ± 6      | 2 ± 4     | 1 ± 6         | 1 ± 7     | 1 ± 4   | 3 ± 5    | 1 ± 5       |

**Places.** Mixed squads of 7,000 scrap, 1200 battles in each place.

| style          | clear   | dust    | rocks   | ice     | giant   | wreckfield |
| -------------- | ------- | ------- | ------- | ------- | ------- | ---------- |
| Balanced       | 45 ± 10 | 52 ± 10 | 51 ± 10 | 41 ± 10 | 42 ± 10 | 50 ± 10    |
| Gun line       | 51 ± 10 | 48 ± 10 | 48 ± 10 | 48 ± 10 | 48 ± 10 | 41 ± 9     |
| Lancer         | 40 ± 10 | 33 ± 10 | 42 ± 11 | 41 ± 11 | 42 ± 11 | 52 ± 11    |
| Missile ship   | 55 ± 10 | 54 ± 10 | 59 ± 10 | 42 ± 10 | 66 ± 9  | 55 ± 10    |
| Brawler        | 46 ± 11 | 47 ± 11 | 38 ± 10 | 58 ± 11 | 41 ± 11 | 44 ± 11    |
| Bulwark        | 51 ± 10 | 55 ± 10 | 54 ± 10 | 57 ± 10 | 51 ± 10 | 65 ± 9     |
| Skirmisher     | 46 ± 12 | 53 ± 12 | 45 ± 12 | 44 ± 12 | 42 ± 12 | 41 ± 11    |
| Carrier        | 42 ± 7  | 45 ± 7  | 48 ± 7  | 49 ± 7  | 47 ± 7  | 47 ± 7     |
| Bomber         | 72 ± 12 | 63 ± 13 | 66 ± 13 | 69 ± 13 | 69 ± 12 | 54 ± 14    |
| median seconds | 81      | 87      | 83      | 85      | 80      | 81         |
| timed out %    | 0       | 0       | 0       | 0       | 0       | 0          |

**Ambush.** The same ships on both sides, one side lying in wait. 300 battles a row.

| place      | ships              | ambusher wins | seconds | timed out |
| ---------- | ------------------ | ------------- | ------- | --------- |
| dust       | one destroyer each | 66 ± 5        | 50      | 0%        |
| dust       | squads             | 57 ± 6        | 89      | 3%        |
| rocks      | one destroyer each | 64 ± 5        | 42      | 0%        |
| rocks      | squads             | 66 ± 5        | 82      | 0%        |
| ice        | one destroyer each | 65 ± 5        | 44      | 0%        |
| ice        | squads             | 65 ± 5        | 86      | 2%        |
| giant      | one destroyer each | 70 ± 5        | 40      | 0%        |
| giant      | squads             | 64 ± 5        | 82      | 1%        |
| wreckfield | one destroyer each | 70 ± 5        | 39      | 0%        |
| wreckfield | squads             | 60 ± 6        | 82      | 2%        |

**Raids in one pass.** How often the walls come down, and what is left of the raiders. 60 battles a cell. Guarded = one destroyer in the dock.

| raiders                      | scrap | depot or slip             | slip, guarded            | yard                     | yard, guarded            | foundry                  |
| ---------------------------- | ----- | ------------------------- | ------------------------ | ------------------------ | ------------------------ | ------------------------ |
| 2 bombers + destroyer        | 4308  | 100% down, 98% hull left  | 100% down, 69% hull left | 100% down, 88% hull left | 100% down, 46% hull left | 100% down, 58% hull left |
| 2 fast bombers + 2 corvettes | 2934  | 100% down, 97% hull left  | 97% down, 2% hull left   | 100% down, 75% hull left | 45% down, 1% hull left   | 73% down, 8% hull left   |
| 4 bombers, no escort         | 4287  | 100% down, 99% hull left  | 100% down, 59% hull left | 100% down, 96% hull left | 100% down, 46% hull left | 100% down, 88% hull left |
| 2 destroyers                 | 4307  | 100% down, 99% hull left  | 100% down, 78% hull left | 100% down, 71% hull left | 95% down, 20% hull left  | 60% down, 1% hull left   |
| 2 lancers                    | 4616  | 100% down, 97% hull left  | 100% down, 70% hull left | 18% down, 0% hull left   | 0% down, 0% hull left    | 0% down, 0% hull left    |
| 2 missile destroyers         | 4435  | 100% down, 99% hull left  | 100% down, 74% hull left | 100% down, 81% hull left | 82% down, 30% hull left  | 47% down, 4% hull left   |
| 5 corvettes                  | 3063  | 100% down, 76% hull left  | 5% down, 1% hull left    | 0% down, 0% hull left    | 0% down, 0% hull left    | 0% down, 0% hull left    |
| 1 cruiser                    | 3898  | 100% down, 100% hull left | 90% down, 54% hull left  | 80% down, 10% hull left  | 3% down, 0% hull left    | 0% down, 0% hull left    |
| 1 carrier                    | 3877  | 100% down, 100% hull left | 100% down, 77% hull left | 100% down, 39% hull left | 0% down, 1% hull left    | 0% down, 0% hull left    |

**How long battles last**, seconds. 120 battles a row.

| battle        | shortest tenth | middle | longest tenth | timed out | draws |
| ------------- | -------------- | ------ | ------------- | --------- | ----- |
| wren 1 v 1    | 28             | 37     | 56            | 0%        | 6%    |
| wren 4 v 4    | 39             | 52     | 76            | 0%        | 2%    |
| dart 1 v 1    | 31             | 48     | 72            | 0%        | 5%    |
| dart 4 v 4    | 51             | 65     | 83            | 0%        | 2%    |
| anvil 1 v 1   | 35             | 60     | 86            | 0%        | 2%    |
| anvil 4 v 4   | 64             | 88     | 104           | 1%        | 2%    |
| kestrel 1 v 1 | 28             | 43     | 87            | 1%        | 4%    |
| kestrel 4 v 4 | 42             | 62     | 102           | 2%        | 3%    |
| lark 1 v 1    | 33             | 50     | 69            | 0%        | 10%   |
| lark 4 v 4    | 47             | 62     | 83            | 0%        | 1%    |
| shrike 1 v 1  | 36             | 50     | 68            | 0%        | 4%    |
| shrike 4 v 4  | 46             | 62     | 82            | 0%        | 0%    |
| bastion 1 v 1 | 29             | 49     | 70            | 0%        | 11%   |
| bastion 4 v 4 | 49             | 68     | 88            | 0%        | 2%    |
| halberd 1 v 1 | 53             | 79     | 94            | 0%        | 6%    |
| halberd 4 v 4 | 68             | 90     | 108           | 3%        | 4%    |
| rookery 1 v 1 | 79             | 90     | 98            | 0%        | 7%    |
| rookery 4 v 4 | 86             | 97     | 109           | 2%        | 2%    |
| gantry 1 v 1  | 70             | 86     | 96            | 0%        | 6%    |
| gantry 4 v 4  | 81             | 92     | 110           | 2%        | 2%    |

**Fair to both sides.** The same ships on both sides; how often side 0 wins. 1000 battles a row.

| battle        | side 0 wins |
| ------------- | ----------- |
| one ship each | 49 ± 3      |
| squads        | 51 ± 3      |

**Answers.** Drafts meant to beat a style they have seen, against an ordinary balanced draft; at equal scrap. 60 battles a cell.

| seen                 | balanced draft | `counter` | `counter_tried` |
| -------------------- | -------------- | --------- | --------------- |
| wren Balanced        | 48 ± 13        | 43 ± 12   | 65 ± 12         |
| wren Gun line        | 45 ± 13        | 50 ± 13   | 82 ± 10         |
| wren Lancer          | 54 ± 13        | 38 ± 12   | 61 ± 12         |
| wren Missile ship    | 61 ± 12        | 44 ± 13   | 70 ± 12         |
| wren Brawler         | 52 ± 13        | 68 ± 12   | 71 ± 12         |
| wren Bulwark         | 44 ± 13        | 50 ± 13   | 87 ± 9          |
| wren Skirmisher      | 46 ± 13        | 51 ± 13   | 82 ± 10         |
| lark Balanced        | 46 ± 13        | 60 ± 12   | 69 ± 12         |
| lark Gun line        | 56 ± 12        | 83 ± 9    | 78 ± 10         |
| lark Lancer          | 28 ± 11        | 40 ± 12   | 37 ± 12         |
| lark Missile ship    | 66 ± 12        | 38 ± 12   | 55 ± 13         |
| lark Brawler         | 49 ± 13        | 42 ± 12   | 62 ± 12         |
| lark Bulwark         | 52 ± 13        | 62 ± 12   | 65 ± 12         |
| lark Skirmisher      | 32 ± 12        | 50 ± 13   | 42 ± 13         |
| bastion Balanced     | 42 ± 12        | 56 ± 13   | 59 ± 12         |
| bastion Gun line     | 54 ± 13        | 47 ± 13   | 72 ± 11         |
| bastion Lancer       | 35 ± 12        | 33 ± 12   | 55 ± 13         |
| bastion Missile ship | 80 ± 11        | 82 ± 10   | 87 ± 9          |
| bastion Brawler      | 36 ± 12        | 40 ± 12   | 60 ± 12         |
| bastion Bulwark      | 39 ± 12        | 47 ± 13   | 68 ± 12         |
| bastion Skirmisher   | 46 ± 13        | 56 ± 13   | 62 ± 12         |
| mean                 | 48             | 51        | 66              |

**The Foreman's copies** against the ships they were copied from. 400 battles a row.

| copied from          | hull    | Foreman wins | costs more by |
| -------------------- | ------- | ------------ | ------------- |
| finished drafts      | wren    | 58 ± 5       | +1%           |
| finished drafts      | lark    | 52 ± 5       | +1%           |
| finished drafts      | bastion | 57 ± 5       | +1%           |
| half-finished drafts | wren    | 62 ± 5       | +8%           |
| half-finished drafts | lark    | 59 ± 5       | +3%           |
| half-finished drafts | bastion | 64 ± 5       | +3%           |

## The map
`sdsim war missions --n 3`, journeyman, the computer on both sides, on the present numbers. Three plays each is a check that nothing broke, not a measure.

- Every mission was won three times of three, but the Crucible (two; the third was still going at 60 minutes). In six more plays of the Crucible it was won five times, again with one still going.
- **Dead Weight** was played twelve times more: won twelve of twelve in 11:27 to 11:48, losing one to six ships. Neither the result nor the time hangs on luck.
- Map minutes to win, shortest and longest: Clocking Off 2:29, Slip Four 4:59/5:36, Finders 8:40/10:14, Kiln 9:27/13:06, Dust Rules 12:59/15:16, Dead Weight 11:29/11:48, Marked Drawings 11:23/17:00, Two Kettles 10:50/17:18, The Foreman 7:42/18:48, Night Shift 8:37, Short Commons 20:02/24:14, The Crucible 20:13/31:21.
- **Conquest, who moves first.** 560 small wars, 220 of them with the two places exchanged: side 0 won 53 ± 4%. The place side 0 usually starts in won 47 ± 4%. One war was not finished in time. Medium wars were not run again.
- **Campaigns** (`--campaign`) were last played whole before these numbers: all twelve reached the end, with lost missions tried again up to three times. About two and a half hours of map time for the computer,
  which never pauses, draws or watches. The missions' own estimates for a person add up to eleven hours. **No person has timed them.**
- **Challenges** (`sdsim war challenges`): medals found per try, of some 520 fleets each. Penny Wise, No Shells and Big and Slow had their limits eased. With three times the tries, gold was found
  8 times on Penny Wise, 17 on No Shells, 16 on Big and Slow, 12 on Wasps at a Picnic, 23 on After You and 13 on Night Bell.

| challenge | tried | bronze | silver | gold |
| --- | --- | --- | --- | --- |
| First Coat | 520 | 408 | 253 | 88 |
| Three Small Problems | 520 | 498 | 419 | 79 |
| Penny Wise | 520 | 33 | 18 | 4 |
| No Shells | 534 | 105 | 48 | 3 |
| Cold Iron | 520 | 505 | 484 | 65 |
| One Idea at a Time | 534 | 257 | 193 | 53 |
| Knock First | 520 | 328 | 204 | 18 |
| Low Ceiling | 520 | 232 | 200 | 15 |
| Cold Store | 520 | 84 | 40 | 11 |
| Somebody Behind You | 526 | 147 | 76 | 25 |
| After You | 520 | 145 | 95 | 5 |
| Wasps at a Picnic | 520 | 253 | 174 | 7 |
| Heavy Weather | 532 | 161 | 90 | 22 |
| Paper Planes | 520 | 313 | 223 | 80 |
| Umbrella | 526 | 160 | 71 | 21 |
| She Pulls to Port | 520 | 140 | 66 | 39 |
| Big and Slow | 520 | 139 | 36 | 4 |
| The Shop Steward | 534 | 270 | 124 | 22 |
| The Long Arm | 520 | 134 | 64 | 13 |
| Four of a Kind | 534 | 113 | 74 | 28 |
| The Attic | 534 | 142 | 114 | 54 |
| The Night Bell | 534 | 291 | 105 | 4 |
| Corrected in Red | 534 | 96 | 32 | 9 |
| The Last Shift | 534 | 62 | 23 | 10 |
