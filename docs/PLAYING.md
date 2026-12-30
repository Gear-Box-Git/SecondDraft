# How to play Second Draft

This is a beta: the whole game is here, but few people have played it. Please keep that in mind, and say what went wrong.

## Installing
1. Unzip the whole folder somewhere you can write to, such as Documents or Games. Do not run it from inside the zip: the program needs the files beside it.
2. Open the folder and start `SecondDraft.exe`.
3. To remove the game, delete the folder. Your saves are kept elsewhere (see "Where your saves are").

You need 64-bit Windows 10 or 11 and a graphics card, or laptop graphics, with a driver that supports Vulkan or Direct3D 12. If neither will start, the game tries OpenGL, which looks a little plainer. The game needs no network.

### Windows says it does not know this program
Windows will probably show a blue box: "Windows protected your PC". That is because the program is not signed. A signature costs money every year and this game does not have one, so Windows cannot tell you who made the file. It has not found anything wrong; nor has it checked that nothing is.

If you downloaded it from the project's own release page and trust that, press **More info**, then **Run anyway**. If you got it anywhere else, do not run it.

To check that the download is the one that was published, open PowerShell where the zip is and type:

    Get-FileHash .\SecondDraft-*.zip

The long number should be the same as the one in the `.sha256` file on the release page. Capital letters do not matter.

## What you do
You draw warships. You do not fly them: the computers aboard do that. A good drawing wins, and when one loses, the game shows you why.

- **Campaign**: twelve missions, with a story. Start here. It teaches the game as it goes.
- **Conquest**: a new belt every time, from either side.
- **Challenges**: twenty-four short jobs with medals.
- **Skirmish**: pick two fleets and watch.
- **Test range**: shoot at things and read the figures.
- **Local duel**: two players in turn at one computer.
- **Your designs**: the drawing board, whenever you like.
- **Workshop**: share ships, fleets and replays as a code or a file.

## How a mission runs
1. **The briefing** says what is wanted and why.
2. **The map** shows your bases, your squads and what they can see. The jobs are listed at the side. Pause whenever you like; orders can still be given while time stands still.
3. **At a base** you build ships from drawings, put them into squads, refuel, rearm and mend. Parts on the shelf cost nothing; scrap makes the rest.
4. **When two squads meet**, there is a battle. Choose "To battle" to watch, or "Just tell me how it ends". Nobody steers. You may look round, slow down, and call the squad home.
5. **Afterwards** the report shows the moments that mattered, what caused them, and up to three changes to the drawing. You can try a change against the same enemy, free.
6. **The first result counts**, unless you spend a Redraft. You have two in each mission, and three in the last.
7. The mission ends when its main jobs are done. Lose, and you can play it again.

## Controls
All of these can be changed in Settings, Controls.

| | Mouse and keys | Gamepad (Xbox names) |
|---|---|---|
| Go back or cancel | Escape | B |
| Menu | F10 | Start |
| Turn and tilt the camera | A D W S, or drag | Right stick |
| Zoom | Wheel, or + and - | Triggers |
| Reset the camera | Home | Right stick, pressed |
| Between the picture and the panels | Tab | View |
| **Drawing board** | | |
| Move the cursor | Arrows, or the mouse | Left stick, D-pad |
| Pick up or put down | Click, or Space | A |
| Parts list | E | X |
| Turn the part | R, or middle click | Y |
| Remove the part | Delete, or X | Left stick, pressed |
| Undo, redo | Ctrl+Z, Ctrl+Y | |
| Deck above, deck below | Page Up, Page Down | RB, LB |
| Test fire | T | |
| **Battle** | | |
| Pause or play | Space | A |
| Faster, slower | . and , | RB, LB |
| See inside | C | Y |
| Next key moment, the one before | N, B | D-pad right, left |
| Next ship, the one before | Right, Left | D-pad up, down |
| **The map** | | |
| Move over the map | A D W S, drag, or the edge of the screen | Right stick |
| Faster, slower | . and , | LB |
| Choose what is under the cursor | Click, or Enter | A |
| Give an order | Right-click, or O for the list | X |
| Pause or go on | Space | Y |
| Hold to speed up time | F | RB |
| Next squad, next base, latest news | Right, B, N | D-pad right, up, down |

## Tips
- Guns take their shells from the lift shaft. An ammo store must touch the lift, or touch another store that does.
- The largest computer flies the ship. Put it deep inside, and a small backup well away from it.
- A shield needs two things: a core inside, and an emitter on each side you want covered.
- Weight matters. A ship that turns quickly is hit less, and heavy guns turn slowly.
- Light guns are for corvettes and fighters. Heavy guns are for cruisers.
- A ship with one kind of weapon serves it faster.
- "Fill the rest" keeps what you have placed and finishes the ship. It is a fair start, and a good way to see what a hull can hold.
- Keep a hauler safe. Wrecks are where new parts come from.
- To fill a base, open the orders list on it and pick "Keep bringing stock from" another base. The haulers go back and forth, and bring what a job asks for first. The base they fetch from keeps some for itself. When there is no more to spare, the game says so and names another base.
- A dry squad crawls, but it always gets home.
- A squad lying still in dust, rocks or ice is hard to see, and strikes first.

## If it runs slowly
Settings, Picture, **Measure speed** plays half a minute of a large battle and says whether your computer keeps up, and what to change if it does not. "Quality" does the most. "Sharpness" helps when the graphics card is the slow part. "Copy the figures" puts the result on the clipboard, for a report.

The first time you play, the game picks a quality from the kind of graphics card you have. That is a guess. "Choose for me" makes it again.

## If it does not start
- Unzip everything first, and keep `SecondDraft.pck` and `sd_ext.dll` beside the program.
- Update the driver of your graphics card.
- If the picture is wrong or missing, try another way of drawing. Make a shortcut to `SecondDraft.exe`, open its Properties, and add one of these at the end of "Target":
  - ` --rendering-driver d3d12`
  - ` --rendering-method gl_compatibility --rendering-driver opengl3`
- If a setting has left you unable to see the game, delete `settings.cfg` (below). Your saves are not touched.

## Where your saves are
Press Windows+R, type `%APPDATA%\SecondDraft` and press Enter.

- `saves`: your designs, medals, campaign and wars. Older copies are kept beside each file, and the game goes back to one if the newest is damaged. Copy this folder to back everything up or to move to another computer.
- `settings.cfg`: your settings. One that could not be read is kept as `settings_damaged.cfg`.
- `speed.txt`: the last result of Measure speed.
- `logs`: what the program wrote as it ran. Useful in a report.

The game saves by itself every few minutes, after every battle and when you leave the map. If you open an old save of a mission, the campaign you were playing is put aside, and you find it again under Load on the campaign page. Conquest does the same with the war in progress, which waits under Load on the Conquest page.

## Known limits
- The program is not signed, so Windows warns about it.
- There is only a Windows version to download.
- It is in English only.
- The game has been tested mostly by scripts. The balance, the length of missions and the difficulty have not been checked by many players.
- Speed has not been measured on many graphics cards.
- Gamepads were tested with made-up input, not with every real one. The local duel with two gamepads has not been tried on real ones.
- A saved game or a replay from this beta may not open, or may play out differently, in a later version.
- There is no play over a network.
