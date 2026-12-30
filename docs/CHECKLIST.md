# What the finished game must meet
From the owner's concept page (13 pictures) and brief. A box is ticked only with a link to evidence (test, simulation output or screenshot in `docs/evidence/`).
Pictures were drawn in software on 29 and 30 December 2026 with the build of that day. An open box says what is still to be shown.

## Pictures to match
- [ ] hero: white fleet in cold starlight, blue engines; black fleet out of burning orange dust; the styles meet at the front line; dashed tracers, thin missile arcs, red beam, ringed planet edge
  Open: nearly: [hero](evidence/hero.jpg). The planet shows no ring.
- [ ] map: tilted 3D belt, blue-white fog edge line with hatched unknown, grid plane, labelled bases/squads/mines/drone/hauler, dashed course arrows, "Signal, unexplored", "3 ships, 0:25 away", hold to speed up
  Open: nearly: [map](evidence/map.jpg). Missing from the picture: an enemy squad with "3 ships, 0:25 away".
- [x] home: base on an asteroid with tower, tanks, turrets, gantry dock and the ship under construction; walls/fuel bars; stock panel; launch timer; hauler label
  Evidence: [home](evidence/home.jpg).
- [x] outside: hull in the gantry, ringed empty mounts, part hanging from a cable while carried, dashed line to its mount, category tabs, "4 of 8 mounts filled", see inside
  Evidence: [outside](evidence/outside.jpg) (part on its cable, dashed line to the mount; this hull has ten mounts).
- [x] outparts: S/M/L boosters, guns 1/2/4 barrels, racks 2/6/15 tubes, emitters with wider rings
  Evidence: [outparts](evidence/outparts.jpg) (drawing board, More, Part sizes).
- [x] stack: decks lifted apart, isometric, yellow wall tops, lift shaft through all decks, call-out labels, deck contents list
  Evidence: [stack](evidence/stack.jpg).
- [x] edit: one deck, floating part over lit squares, deck tabs, power bar, live computer bars, S/M/L picker
  Evidence: [edit](evidence/edit.jpg).
- [x] inside_sizes: S/M/L of six rooms, readable at a glance
  Evidence: [inside_sizes](evidence/inside_sizes.jpg).
- [x] cores: S/M/L computers, bars for aim/dodge/manoeuvre/power, orders followed
  Evidence: [cores](evidence/cores.jpg).
- [x] fleet: clock, both fleets' order, hull and ammo; fighters; missiles; beam
  Evidence: [fleet](evidence/fleet.jpg); the beam is in [hero](evidence/hero.jpg).
- [x] duel: same hull in both liveries, broadside of tracers
  Evidence: [duel](evidence/duel.jpg).
- [x] breach: hole in plating with the real wrecked rooms lit inside, debris, call-out "Main computer hit / On backup: aim 85% down to 40%"
  Evidence: [breach](evidence/breach.jpg) (the call-out), [breach_rooms](evidence/breach_rooms.jpg) (rooms lit inside).
- [x] raid: bombers over an Ember foundry on a rock, walls/guns bars, bombs left
  Evidence: [raid](evidence/raid.jpg).

## Rules
- [ ] 12 hulls with the published decks/squares; S/M/L outputs as published
  Open: outputs shown in [inside_sizes](evidence/inside_sizes.jpg); [hulls](evidence/hulls.jpg). Decks and squares have not been compared with the published ones one by one.
- [x] ammo to lift rule, shared power with shutdown order, core + emitter, mass, fuel fire, ammo explosion, repair drones
  Evidence: [battle tests](../core/src/battle/tests.rs): `ammo_chains_through_other_stores_to_the_lift`, `power_runs_off_batteries_then_shuts_groups_from_the_bottom_of_the_list`, `losing_the_emitter_drops_its_side`, `fires_spread_and_drones_put_them_out`, `ammo_explodes_into_its_neighbours_by_shots_left`; mass: `heavier_ships_burn_more_and_an_empty_squad_crawls_home` in [war tests](../core/src/war/tests.rs).
- [ ] computer sizes visibly fly differently; backup takeover; drift; traits; salvage
  Open: measured in [battle tests](../core/src/battle/tests.rs) (`each_size_of_computer_shows_in_how_the_ship_moves`, `backup_takes_over_after_a_second_and_a_half_or_the_ship_drifts`); nobody has watched it move.
- [x] orders by range and one condition for L
  Evidence: [battle tests](../core/src/battle/tests.rs): `orders_follow_the_range_and_the_computer`.
- [ ] shield arc, armour, path damage; breaches; time-out; draw
  Open: arcs, armour, path and breaches are tested in [battle tests](../core/src/battle/tests.rs); there is no test by name for time-out and draw.
- [ ] identical inputs give identical battles on Windows and Linux
  Open: `golden_hashes` passes on Linux; no result from Windows has been seen here.
- [ ] rewind, cutaway, key moments, cause chains, practice refit, Redraft tokens, no retry by quitting
  Open: shown or tested: [aftermath](evidence/aftermath.jpg), [cutaway](evidence/cutaway.jpg), [smoke](../game/tests/smoke.gd) groups `battle_after`, `battle_practice`, `war_thoughts`. Not proven: no retry by quitting.
- [ ] map: fog, drones, mines, ambush, rocks, dust, haulers, wrecks, 5 squads of 6, no stranding, bases, capture, comeback
  Open: most are in [war tests](../core/src/war/tests.rs) and [smoke](../game/tests/smoke.gd) group `war_tools`; "comeback" has no evidence of its own.
- [x] AI uses the same view and commands as the player (tested)
  Evidence: [war tests](../core/src/war/tests.rs): `the_computer_cannot_see_hidden_things`, `difficulty_changes_thinking_and_stock_but_not_sight`.

## Content
- [x] 12 missions, lasting choice, two endings, Foreman fields versions of your designs
  Evidence: [war tests](../core/src/war/tests.rs): `both_endings_can_be_reached_and_depend_on_choice_and_conduct`, `the_choice_at_timekeeping_changes_the_maps_that_follow`, `the_foreman_fields_your_best_drawings_and_owns_up`; [playthrough](PLAYTHROUGH.md); [choice](evidence/choice.jpg), [ending_open_yard](evidence/ending_open_yard.jpg), [ending_new_owners](evidence/ending_new_owners.jpg).
- [x] Conquest as either side; 24 challenges with medals; skirmish; test range; local duel
  Evidence: [smoke](../game/tests/smoke.gd) groups `war_conquest`, `modes`, `test_range`; [playthrough](PLAYTHROUGH.md).
- [x] share fleets and replays by code and file; hostile imports rejected
  Evidence: [smoke](../game/tests/smoke.gd) group `modes`; `thousands_of_mutated_codes_never_panic`, `a_zip_bomb_is_not_opened` in core.
- [ ] unlocks; four difficulties; six environments
  Open: each exists; hints by level are in [smoke](../game/tests/smoke.gd) group `war_guide`. Unlocks and all six environments have not been gone through one by one here.

## Experience
- [ ] first battle within 3 minutes; taught through play
  Open: a script needs 132 s; no person has been timed.
- [x] undo, auto-fill, version history, every change's effect before placing; plain errors with fixes
  Evidence: [smoke](../game/tests/smoke.gd) groups `designer_edits`, `designer_mouse`, `bridge`; [edit](evidence/edit.jpg).
- [ ] clunk, recoil, dimming, breach fires; distinct sounds; adaptive music
  Open: built; nobody has listened to it or watched it move.
- [ ] mouse/keyboard and gamepad throughout, remapping, text scaling, colour-blind marks, captions, reduced flashing
  Open: side marks now work (`war_guide`); no real gamepad has been tried.
- [ ] 60 fps target scene (12 ships + 40 fighters) measured; autosave, backups, recovery
  Open: not measured on a real graphics card. Settings, Picture, "Measure speed" (or `--bench`) plays that very scene and gives the figures.

## Release
- [ ] no design style above about 60%; every hull and size useful (simulation tables)
  Open: see [balance](BALANCE.md) for what is still outside.
- [ ] bad saves/imports, long session, clean-system run of the real download
  Open: bad saves and imports are tested; no long session, no clean run of the download seen.
- [ ] 1.0 with notes, checksums, then downloaded and played
  Open: not done.
