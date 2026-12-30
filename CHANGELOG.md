# What is new
The newest version comes first.

## Unreleased

### Your progress is safer
- Opening an old save of a mission no longer writes over a campaign that has gone further. The later one is put aside whole, with its half done mission, and can be had back under Load on the campaign page. The game asks first.
- If the campaign's own file cannot be read, the copy inside a mission's save is offered. Starting a new campaign puts that copy aside instead of deleting it.
- Between missions, "Continue" opens the campaign, not the last save of a mission already done.
- A finished mission that could not be written yet is written before another save is opened.
- A settings file that cannot be read is kept beside the new one, and the game says so.
- Two drawings kept within the same second can no longer take each other's place.

### Balance
- Small beams now harm the fighters they aim at. Before, they fired at them and did nothing.
- The Anvil costs more. The Dart and the Kestrel are stronger. Rails and great rails do a little less damage.
- Battles play out differently from the beta, so replays shared from the beta no longer open. Campaigns, wars and drawings from the beta do.

### Picture
- The planet behind the front line shows its ring.
- The battle camera shows ships side on, with both sides in the picture, and is seldom behind them.
- In a raid the camera is on the base whenever bombs strike it, and bombs go off with a proper blast.
- The view behind the result shows the ship that was lost and who beat it, clear of the panels.
- See inside: room names stand beside the decks instead of piling up over them, and the panel counts the wrecked and damaged rooms.

## 0.9.0-beta.1
The first beta. The whole game is here; what it lacks is players.

### What there is
- A drawing board for twelve hulls, inside and out, with undo, a way to fill in the rest, older versions of each drawing and plain warnings that say what to do.
- Battles that fly themselves and always play out the same way, with rewind, a look inside any ship, and a report that explains what decided the fight and offers changes to the drawing.
- A campaign of twelve missions with a choice that lasts and two endings. Four levels of difficulty.
- Conquest on a new map every time, from either side.
- Twenty-four challenges with medals, skirmish, a test range and a duel for two at one computer.
- Ships, fleets and replays can be shared as a code or a file.
- Mouse and keyboard or gamepad, with every control changeable. Text size, colour choices, captions, less flashing and less movement.

### Picture
- Low, Medium and High quality, or your own mix of shadows, smooth edges, glow, models and sparks. The first start picks one to suit your graphics card.
- A choice of monitor, window, sharpness, smooth frames and frame limit.
- "Measure speed" plays a fixed battle of 12 ships and 40 fighters and says whether your computer keeps up with 60 pictures a second.
- If Vulkan will not start, the game tries Direct3D 12, then OpenGL.

### Good to know
- The program is not signed, so Windows shows a warning the first time. "How to play" says what that means and how to check your download.
- Most testing so far was done by scripts. Speed on real graphics cards, real gamepads and the length of missions still need people to try them.
- Saves and replays from this beta may not work in later versions.
