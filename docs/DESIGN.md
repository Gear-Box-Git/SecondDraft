# Second Draft: rules of the game

This is the rule book the code follows. Numbers live in `data/catalog.json`; this file says what they mean.
If code and this file disagree, fix one of them in the same change.

## Promise
Design beats fast hands. Every loss is explained. Every hit damages a real place. Supplies force choices but never
stall you. The enemy never cheats: it uses the same hulls, parts, stock, fog and rules as you.

## Ship space
Units: 1 = one deck square. Ship-local axes: **+x bow, +y up, +z starboard**. Deck 0 is the lowest; deck floors are
`deck_height` = 2.0 apart. The hull origin is the centre of the longest deck, half-way up the stack.
A deck is a list of column widths from stern to bow, centred on the keel, plus a stern offset. The **lift shaft** is one
square at the same x,z on every deck. The published square counts include the lift square.

## Inside parts
S 1x1, M 2x2, L 3x3, "long" 2x3 (can be rotated). Two parts never overlap, never cover the lift, never leave the deck.
- **Generator** makes power. **Battery** stores it for peaks. **Engine** gives thrust; loses 0 for position. **Fuel** gives
  range on the map and burns if hit. **Shield core** gives shield strength (only with a working emitter).
  **Ammo** holds shots; it explodes into neighbouring squares, scaled by shots left.
- **Computer** flies the ship. The largest is the main one unless the player picks another; any other is a backup.
- **Repair bay**: drones restore damaged (not destroyed) rooms, put out fires, slowly. **Hangar** (carrier) holds fighters.
  **Bomb bay** (bomber) holds bombs. **Cargo bay** (hauler) holds salvage.
- **Ammo rule**: a store feeds weapons only when it touches the lift square orthogonally on its own deck, or touches another
  ammo store that is fed. Unfed ammo is flagged with a plain-words fix. All fed stores form one pool. If the store linking
  others is destroyed, the ones behind it go silent, and the battle report says so.
- No wiring. No heat.

## Outside parts
Mounts are S/M/L and face top, bottom, port, starboard. A part fits its size or a larger mount.
Top/bottom: guns, beam lances, point defence, sensors, armour. Sides: missile racks, boosters, shield emitters, sensors, armour.
A ship told to use one kind of weapon only serves it faster: guns a little, missiles about twice as fast. "Save ammo" shoots slower and truer.
**Size matters both ways.** Heavy turrets turn slowly and lose a nimble hull; light ones follow it. Small guns and beams turn on fighters by themselves when
fighters bother the ship, and light shells do them more than twice the harm. So light guns answer corvettes and bombers, and heavy guns answer cruisers. Beams reach at once, but a dodging hull still spoils them a little. Dodging works at speed: a ship that has nearly stopped is a mark. Sensors sharpen aim and shorten an ambush.
Top weapons cannot depress more than 15 degrees below the deck plane; bottom weapons mirror that. So height matters.

## Power
Demand = computer + weapons + emitters + repair + sensors. Supply = generators, then batteries. When both run short, groups are
switched off from the bottom of the player's shutdown list (`computer, shields, weapons, engines, repair, sensors`, any order).
Boosters and engines burn fuel, and engines need a little power.

## Mass
Hull + parts + remaining ammo/fuel. Acceleration and turn rate = thrust / mass. Boosters add thrust and fuel burn.

## Computers
| | aim | dodge | manoeuvre | power | orders |
|---|---|---|---|---|---|
| S | 40 | 15 | 20 | 4 | 1 |
| M | 65 | 40 | 50 | 14 | 2: far, near |
| L | 85 | 70 | 80 | 34 | 3: far, middle, near, plus one "if" |

The difference must be visible: S flies straight, turns late, shoots where the target was; L leads targets, jinks, turns its
strongest shield to the threat and keeps weapons in arc. Side slip at least doubles with each size (`sdsim balance motion`). Any working computer jinks a little; how much depends on dodge. If the main computer dies, the best working backup takes over after 1.5 s.
Computers are fragile for their size, and more so the medium and large ones, so losing the main one is a turn a fight often takes. The ship flies on with the backup's aim, dodge and orders.
Where they sit decides it: deep inside, away from the plating, the main one is lost far less often (`sdsim turns place`). A backup is worth most when it is deep too and well away from the main one, so one hole does not take both.
With none, the ship drifts and cannot fire. Computers earn small traits (max 2) and can be salvaged with them.

## Orders
Each band has: **movement** `close_in, hold_range, keep_away, flank, get_above, get_below, escort`,
**target** `nearest, biggest, weakest, most_dangerous, fighters, same_as_leader`, **weapons** `fire_all, save_ammo, guns_only, missiles_only, hold_fire`.
Large computers add one condition: `shields_down, hull_below_half, ammo_low, outnumbered` -> a replacement band order.
No target order is best everywhere. A ship with several enemies on it weaves harder, so piling on one ship is worth less each time; ships being hit hard lose
aim. "Escort" keeps by the leader and shoots whoever is nearest to it. Shots fired downwards are a little truer; near the giant, height also saves engines.
Bands: near < 90, middle 90-180, far > 180. For M: near < 130 <= far.

## Battle
At most 120 s, 20 ticks/s, fully automatic. The player controls camera, playback and squad withdrawal only.
A withdrawal is recorded as an input at a tick; same inputs, same battle, bit for bit, on every machine.
Hit resolution: did it hit (aim, range, target size, target dodge, crossing speed) -> **shield arc** (fore, aft, port, starboard; arcs with a
working emitter hold shared-core strength) -> **armour** on that face -> **the squares along the shot's path** on the deck it struck,
each room soaking damage until it is spent. Empty squares soak little and reduce hull strength. Beams go deep and narrow, guns are balanced,
missiles burst over several squares, bombs only hurt slow or static targets well (`bomb_dodge`: how far a weaving hull throws them off).
After 75 s shields are tired: an arc that fails stays down, and repair bays work at under a third of their speed; plates have worked loose and stop half as much. Over the next 30 s frames tire as well, until each hit costs the hull four times as much (`strain`). So battles end.
**Room to fly**: every hull has its true outline (`body` in the catalogue, taken from its model, at the size battles draw it). Ships look ahead and steer round one another, over or under if that is shorter. Those that come too close slide past each other, and only a fast collision does harm.
**Fighters** fly from hangars. A hull can look after only so many: Rookery 40, Gantry 24, and 120 on one side. The design check warns when hangars hold more than that.
In burning dust they need longer between attacks.
**Thick plating**: a hull may stop part of every shot before it reaches a room (`skin` in the catalogue; the Anvil has 0.35). The frame still feels all of it.
**Ambush**: the hidden side starts close, a little above and on the other's quarter, and fires first. Good computers and sensors answer sooner. At equal strength it wins about six or seven times in ten.
A ship is lost when hull strength reaches 0, or it breaks up through an explosion. Dead ships become wrecks holding their surviving parts.
Ends when a side has no ship able to fight, all of a side has withdrawn, or time runs out: both sides then disengage and keep
their damage. Both destroyed = draw.

## Explaining
Every event carries the id of the event that caused it. Key moments tell how the fight turned: the first blow that mattered, the turning points in between, and how it ended. What
counts is how much a side's strength moved, and how long the ship fought on afterwards. A repair bay or sensor going dark is never one. Each can be read
as a chain in plain words: "Rear gun stopped: ammo store hit after port shield failed". Sides are always bow, stern, port and starboard. The report ends with one to three suggested changes
that come from what actually happened. Each is a change that was made to that drawing and fits it (`drafting::mend`), so it can be taken as it stands. Practice refits from a finished battle are free and never change the map.
The first result counts, unless a **Redraft token** (2 per mission) replaces it. The first result is saved before it is shown, so quitting never
gives a retry.

## Map
Pausable real-time 3D asteroid belt (x,z plane plus height bands y). Up to 5 squads of 6 per side. Fog: you see what your ships, scout drones and
bases see. Asteroid fields slow and hide squads; dust cuts sensor range and makes ambushes possible (an ambusher picks starting positions close in and
fires first). Mines hurt the first squad through. When hostile squads touch, a battle starts.
Supplies: **scrap, parts, fuel, ammo**. Squads burn fuel moving. With no fuel they crawl at 25% speed and never strand.
Bases hold real stock, build, repair, refuel and have defences. Building uses the stocked parts; missing parts can be made from scrap.
Stores are small: fuel stands at 1,000 and ammo at 3,000 in a full base, and pumps slow to a trickle above that. Below 80 fuel or 240 ammo they
run three times as fast, so nobody is stuck. Mending uses scrap; "Save scrap" at a base mends at a quarter of the pace and uses none.
Haulers move stock, and collect wrecks (either side can take a contested wreck).
**Capture**: bomb the defences down, then bring a hauler with a working computer to the tower and hold for 20 s.
**Comeback rule**: each side's last base, or the "lifeboat" if none, always trickles enough scrap for a corvette and a hauler.

**Squads sent by a mission** to raid or attack go again while there is something to fight. When they are spent, or the job is done, they go home, and that counts as beaten.
A base whose supplies are cut gets less of everything, that help included.

## Modes
Campaign (12 missions, two endings), Conquest (generated maps, either side), 24 Challenges with medals, Skirmish, Test range, Local duel,
Workshop (share codes/files, replays). Four difficulties: Apprentice, Journeyman, Master, Foreman. Difficulty changes AI planning depth, starting stock and
hint amount (Apprentice: always the next step; Journeyman: short notes, once; Master and Foreman: very few); in missions also how many ships a squad brings, how worn they are, how soon it comes and how well it answers what you flew last.
Never hidden stats, sight, or dice.

## Environments
1 **Clear space**: none. 2 **Burning dust**: sensors and aim down past middle range, beams a little weaker and less sure (still a poor place for them), fires last longer. 3 **Dense rocks**: cover blocks shots, collisions matter.
4 **Ice ring**: hides emissions (ambush), missiles lose lock easily. 5 **Gas giant's edge**: pull toward the planet, low altitude burns extra fuel; getting above pays.
6 **Wreckfield**: drifting hulks as cover, live ammo in some of them explodes.
