# What the finished game must meet
From the owner's concept page (13 pictures) and brief. A box is ticked only with a link to evidence (test, simulation output or screenshot in `docs/evidence/`).
Pictures were drawn in software on 29 and 30 December 2026 with the build of that day. An open box says what is still to be shown.

## Pictures to match
- [x] hero: white fleet in cold starlight, blue engines; black fleet out of burning orange dust; the styles meet at the front line; dashed tracers, thin missile arcs, red beam, ringed planet edge
  Evidence: [hero](evidence/hero.jpg), taken from a running battle with the panels off. The ring is drawn by the sky shader.
- [x] map: tilted 3D belt, blue-white fog edge line with hatched unknown, grid plane, labelled bases/squads/mines/drone/hauler, dashed course arrows, "Signal, unexplored", "3 ships, 0:25 away", hold to speed up
  Evidence: [map](evidence/map.jpg). The enemy squad reads "3 ships, 0:16 away".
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
  Open: outputs shown in [inside_sizes](evidence/inside_sizes.jpg); [hulls](evidence/hulls.jpg). Decks and squares have not been compared with the published ones one by one: the table they were published in is not in this repository.
- [x] ammo to lift rule, shared power with shutdown order, core + emitter, mass, fuel fire, ammo explosion, repair drones
  Evidence: [battle tests](../core/src/battle/tests.rs): `ammo_chains_through_other_stores_to_the_lift`, `power_runs_off_batteries_then_shuts_groups_from_the_bottom_of_the_list`, `losing_the_emitter_drops_its_side`, `fires_spread_and_drones_put_them_out`, `ammo_explodes_into_its_neighbours_by_shots_left`; mass: `heavier_ships_burn_more_and_an_empty_squad_crawls_home` in [war tests](../core/src/war/tests.rs).
- [ ] computer sizes visibly fly differently; backup takeover; drift; traits; salvage
  Open: measured in [battle tests](../core/src/battle/tests.rs) (`each_size_of_computer_shows_in_how_the_ship_moves`, `backup_takes_over_after_a_second_and_a_half_or_the_ship_drifts`); salvage in [war tests](../core/src/war/tests.rs) (`salvage_brings_parts_drawings_and_what_the_computer_knew`). Missing: somebody who watches it move and sees the difference.
- [x] orders by range and one condition for L
  Evidence: [battle tests](../core/src/battle/tests.rs): `orders_follow_the_range_and_the_computer`.
- [x] shield arc, armour, path damage; breaches; time-out; draw
  Evidence: [battle tests](../core/src/battle/tests.rs): `shield_then_armour_then_rooms`, `piercing_shots_reach_the_far_side_and_bursts_spread`, `only_the_struck_deck_suffers_from_a_flat_shot`, `time_out_leaves_both_sides_with_their_damage_and_no_winner`, `both_sides_destroyed_is_a_draw`; holes to be seen in [breach](evidence/breach.jpg).
- [x] identical inputs give identical battles on Windows and Linux
  `golden_hashes` passed on `windows-2022` and `ubuntu-24.04` in the checks of pull request 3 (rules version 2).
- [x] rewind, cutaway, key moments, cause chains, practice refit, Redraft tokens, no retry by quitting
  Evidence: [aftermath](evidence/aftermath.jpg), [cutaway](evidence/cutaway.jpg), [smoke](../game/tests/smoke.gd) groups `battle_screen` (rewind), `battle_after`, `battle_practice`, `war_thoughts` (tokens), `no_retry` (the game is ended at the contact and again three seconds into the battle: the same battle, the same result, and a second try still costs a token).
- [x] map: fog, drones, mines, ambush, rocks, dust, haulers, wrecks, 5 squads of 6, no stranding, bases, capture, comeback
  Evidence: [war tests](../core/src/war/tests.rs): `the_fog_grid_keeps_what_was_explored`, `mines_hurt_but_never_kill`, `waiting_unseen_in_dust_is_an_ambush`, `rocks_slow_a_squad_unless_it_goes_over_them`, `dust_and_rocks_hide_and_what_was_seen_is_remembered_where_it_was`, `a_haul_route_moves_stock_until_told_otherwise`, `a_battle_leaves_wrecks_knowledge_conditions_and_a_breather`, `squads_are_formed_in_dock_and_have_limits`, `nobody_is_ever_stuck`, `a_hauler_takes_an_open_base_in_twenty_seconds_with_all_it_holds`; comeback: `a_side_that_was_nearly_beaten_can_still_win_the_war`, `a_lifeboat_alone_is_enough_to_take_a_slip_back`; drones and mines from the screen in [smoke](../game/tests/smoke.gd) group `war_tools`.
- [x] AI uses the same view and commands as the player (tested)
  Evidence: [war tests](../core/src/war/tests.rs): `the_computer_cannot_see_hidden_things`, `difficulty_changes_thinking_and_stock_but_not_sight`.

## Content
- [x] 12 missions, lasting choice, two endings, Foreman fields versions of your designs
  Evidence: [war tests](../core/src/war/tests.rs): `both_endings_can_be_reached_and_depend_on_choice_and_conduct`, `the_choice_at_timekeeping_changes_the_maps_that_follow`, `the_foreman_fields_your_best_drawings_and_owns_up`; [playthrough](PLAYTHROUGH.md); [choice](evidence/choice.jpg), [ending_open_yard](evidence/ending_open_yard.jpg), [ending_new_owners](evidence/ending_new_owners.jpg).
- [x] Conquest as either side; 24 challenges with medals; skirmish; test range; local duel
  Evidence: [smoke](../game/tests/smoke.gd) groups `war_conquest`, `modes`, `test_range`; [playthrough](PLAYTHROUGH.md).
- [x] share fleets and replays by code and file; hostile imports rejected
  Evidence: [smoke](../game/tests/smoke.gd) group `modes`; `thousands_of_mutated_codes_never_panic`, `a_zip_bomb_is_not_opened` in core.
- [x] unlocks; four difficulties; six environments
  Evidence: [smoke](../game/tests/smoke.gd) groups `unlocks` (each of the 14: shut before, open after, fits a ship, has its card), `places` (a battle in each of the six), `war_guide` (hints by level); [war tests](../core/src/war/tests.rs): `twelve_missions_won_give_every_unlock_one_after_the_other`, `the_setting_changes_what_comes_and_when_but_not_what_ships_are`, `difficulty_changes_thinking_and_stock_but_not_sight`; [battle tests](../core/src/battle/tests.rs): `places_change_the_fight` (dust, ice, giant), `rocks_stop_shots`, `hulks_with_live_ammo_go_up_and_hurt_those_close_by`.

## Experience
- [ ] first battle within 3 minutes; taught through play
  Open: a script needs 132 s; no person has been timed.
- [x] undo, auto-fill, version history, every change's effect before placing; plain errors with fixes
  Evidence: [smoke](../game/tests/smoke.gd) groups `designer_edits`, `designer_mouse`, `bridge`; [edit](evidence/edit.jpg).
- [ ] clunk, recoil, dimming, breach fires; distinct sounds; adaptive music
  Open: built; nobody has listened to it or watched it move.
- [ ] mouse/keyboard and gamepad throughout
  Open: gamepad events drive the drawing board (`designer_pad`), the way into a campaign (`war_resume`), a battle and its result (`battle_screen`) and the dice of the test range (`modes`). Missing: a real gamepad, and the whole game played with one.
- [x] remapping, text scaling, colour-blind marks, captions, reduced flashing, less movement
  Evidence: [smoke](../game/tests/smoke.gd) groups `settings` (remapping, text size), `modes` (the smaller modes at the largest text, at 1280x720 and at 21:9; captions clear of the hints), `war_guide` (marks on the map), `access` (each choice of colours as four kinds of eyes see it, good and bad and the side marks told apart by shape, marks on and off, lamps with less flashing, what stands still with less movement); `war_text` (a full war map, with eight squads, every job, talk, news and a clock, at 80%, 100%, 125%, 140% and 160%, in four window sizes, for keys and gamepad: nothing leaves the picture or lies on another panel, and every squad and job is reached by mouse, keys and scripted gamepad events; orders, a base and its sheets at 160%). `tools/flashes.sh` films three scenes of three seconds and counts, in the worst third of the picture each way, how much of it flashes more than three times a second. The light and dark of moving ships is taken off first. With "Less flashing" it falls from 73% to 9% where a ship blows up close by, from 30% to 9% in a large battle, and from 99% to 22% where a ship blows up close by in ice. Counted as the picture is drawn, with the ships' movement left in, it is 51%, 31% and 46% with the setting on. So this shows that the setting takes most of the flashing of effects away. It does not show that the game meets WCAG 2.3.1, whose limit is 25% of what is seen: red flashes, which that rule treats apart, are not measured, and other battles may flash more; review 7 counted 76% with the setting on in an ice battle of its own, before sparks and shots were dimmed further, and that very scene was not found again. [colours and medal](evidence/colours_and_medal.jpg). This is a measurement of three scenes, not a medical test, and nobody who sees colours differently has tried it.
- [ ] 60 fps target scene (12 ships + 40 fighters) measured; autosave, backups, recovery
  Open: autosave, copies and recovery are proven by [smoke](../game/tests/smoke.gd) group `saves`. The speed has not been measured on a real graphics card. Settings, Picture, "Measure speed" (or `--bench`) plays that very scene and gives the figures.

## Release
- [ ] no design style above about 60%; every hull and size useful (simulation tables)
  Open: see [balance](BALANCE.md) for what is still outside.
- [ ] bad saves/imports, long session, clean-system run of the real download
  Open: bad saves and imports are tested; no long session, no clean run of the download seen.
- [ ] 1.0 with notes, checksums, then downloaded and played
  Open: not done.
