# Status
Updated by whoever finishes a piece of work. Newest first.

- Balance: battle numbers, drafting styles, answers and the Foreman tuned from thousands of battles; `docs/BALANCE.md` has the tables and what is still soft. Missions 2, 3, 4, 5 and 11 have second stages; the computer finishes every campaign. Not yet done: a person timing the campaign.
- Skirmish, challenges, local duel and workshop play from end to end with the battle screen (`SMOKE=modes tools/smoke.sh`). Large text, gamepad reach and small screens checked over the shell and designer. Not tried: real gamepads (two at once in a duel), the native file dialog, dropping a file from a desktop.
- Game shell, UI kit, designer, design library, menu, settings, credits, bridge and export scripts done. `tools/smoke.sh`, `tools/shot.sh`, `tools/export.sh`. Not yet run on a real Windows machine: Wine 9 here crashes on Godot's own export template.
- War: map, fog, squads, bases, strategic computer, 12 missions, conquest, skirmish, range and 24 challenges work headless. `View` is in `docs/VIEW.md`. Run `sdsim war` for the checks.
- Battle: full simulation, explanations, key moments, advice, 14 sample designs, `sdsim duel` and `sdsim mass`. Soft spots are listed in `docs/BALANCE.md`.
- Foundations: catalogue, design checks, battle/war types and docs written. Next: parallel areas (battle, drafting, war, art, audio, game shell).
