# Ingame Editor Redux for Civilization V

![Ingame Editor Redux](publishing/cover-square.jpg)

Change terrain, units, cities, technologies, policies and diplomacy while you play, from one docked sidebar with a
search.

Based on **InGame Editor+ v47** by N.Core and axatin, which continues **Ingame Editor** by DonQuiche.
Translations by Ne Ko Chan, Yche2990, al Qamar, Emerald Viper, Error404, Zodiak69 and CJ_GOROH.
New interface by nevi0, with ideas from [Cheat Studio for Civilization VI](https://github.com/virtualFrog/civ6-cheat-studio).

## Features

- **Terrain:** paint terrain, features, resources, improvements, roads and rivers, with larger brushes, undo and redo.
- **Cities:** found cities on the map or with your settler, add buildings and wonders, change population, religion and status, take over cities.
- **Units:** place any unit at any level; heal, promote, teleport or remove the units on a tile.
- **Empire:** gold, culture, faith and more, and diplomacy between any two players.
- **Technologies and policies:** add or remove them for any civilization.
- **Search:** finds anything in every tab. Keep what you use often on the keys 1 to 9.

## Pictures

Drawn by the test bench with the game's artwork, not captured in a game.

| | |
| --- | --- |
| ![Terrain](publishing/screenshots/01-terrain.jpg)<br>Terrain | ![Cities at the start of a game](publishing/screenshots/02-cities.jpg)<br>Cities at the start of a game |
| ![A city](publishing/screenshots/03-city.jpg)<br>A city | ![Units, with one in the hand](publishing/screenshots/04-units.jpg)<br>Units, with one in the hand |
| ![Diplomacy](publishing/screenshots/05-diplomacy.jpg)<br>Diplomacy | ![Technologies](publishing/screenshots/06-technologies.jpg)<br>Technologies |
| ![Policies](publishing/screenshots/07-policies.jpg)<br>Policies | ![Search](publishing/screenshots/08-search.jpg)<br>Search |

## Install

Subscribe on the [Steam Workshop](https://steamcommunity.com/sharedfiles/filedetails/?id=3867780136), or install it by hand:

1. Download the zip from the [latest release](https://github.com/virtualFrog/civ5-ingame-editor-redux/releases/latest) and unzip it.
2. Copy the folder `Ingame Editor Redux (v 3)` into `Documents\My Games\Sid Meier's Civilization 5\MODS`. Delete older versions of it there.
3. Start the game and open *Mods*. Enable *Ingame Editor Redux*, and disable Ingame Editor and InGame Editor+.
4. Click *Next* and start or load a game from there.

## Use

Open it with **Ctrl + I** or the IGE button in the top bar.

Left-click chooses, right-click puts, Ctrl + click copies: the same in every tab that uses the map. The bar below the
tile summary shows what is in your hand and what the mouse does now. A gold frame marks what is in your hand, a check
mark what is already there. Dim icons are against the rules of the game but work, dark ones do nothing here.

| Input | Effect |
| --- | --- |
| Click an icon | take it in the hand. If a tile is selected in the terrain tab, the tile is changed as well |
| Click the hand itself | empty it |
| Right-click the map | place what is in the hand. Terrain can also be dragged |
| Left-click the map | select a tile, a unit or a city. Click it again to deselect it |
| Ctrl + left-click the map | take what is on the tile (terrain and units). Click again for what lies below |
| 1 to 9 | quick slots, while the mouse is over the map |
| Right-click an icon | pin it to a quick slot, or release it |
| Ctrl + F | search. The tools at the left show how many matches the other tabs have |
| F1, F2, F4, F6, F7, F8 | terrain, cities, units, empire, technologies, policies |
| F3 | terrain, without a selected tile |
| Shift + right-click a building | remove all copies (with Ctrl: the free ones) |
| Ctrl + Z / Ctrl + Y | undo / redo terrain changes |

Units and buildings of other civilizations are hidden until you switch them on below the list, but a search always
finds them. The options can show names beside all icons.

## Good to know

- Changes are for good. Save first.
- The Terrain, Cities and Units tabs have been used in a real game with Brave New World. Empire, Technologies and Policies have only run in the test bench so far.
- The newest texts are in English and German; the other languages show them in English. Corrections are welcome.

## Other mods

* Files, texts, events and stored settings have names of their own (`IGR_`), and no table of the game is changed
  except the texts. Only Ingame Editor / InGame Editor+ must be off. Savegames do not depend on this mod.
* Community Patch and Vox Populi: every engine function and table that the editor uses was looked up by name in
  the source of release 5.5.1. What does not exist there is left out (embargo, additional moves).
* Tables, units, resources and windows that another mod removed are skipped instead of stopping the editor.
* Not possible: multiplayer. Not tested in the game: Vox Populi, EUI and total conversions.

## Reporting a problem

Say what you clicked and which mods were on. Set `LoggingEnabled = 1` in
`Documents\My Games\Sid Meier's Civilization 5\config.ini`, repeat it, and attach `Logs\Lua.log` from the same folder
before you start the game again. Check the log for personal details before you post it.

## Development

The build needs PowerShell 7.

    .\build.ps1            # into build\
    .\build.ps1 -Install   # and into the game's MODS folder
    .\build.ps1 -Package   # and as a zip into dist\

`publishing\publish.ps1` updates the Steam Workshop item without ModBuddy. It needs the Civilization V SDK and a
`.civ5mod` package in `dist`, which is a 7z archive of the built folder's contents.

New texts are in `mod/Localization/strings.txt`. Files starting with `_` are pieces that the build inserts.

The tests need Windows and your own copy of the game, started once. They run in the 32-bit PowerShell:

    C:\Windows\SysWOW64\WindowsPowerShell\v1.0\powershell.exe -ExecutionPolicy Bypass -File tests\run.ps1

This plays a session with the game's own Lua library and database against a stand-in for the engine, and draws every
tab as a picture in `%TEMP%\igr-tests`. `-Profile vp` offers only the functions and tables of Vox Populi,
`-Profile bare` a game in which mods have removed common things. It does not cover the files in `mod/BulkUI`, nor how
the real engine reacts. If the game is not found, set `CIV5_PATH` to its folder.

## Design

No tab may be empty: without a city, a unit or a slot there is a line that says what to do next.

Every group is one row, name at the left and icons at the right, so that a tab fits on one screen. Whatever takes a line
of its own costs scrolling in every use. The test bench reports the height of each tab next to the room it has.

## Licence

GNU GPL v3, see [LICENSE](LICENSE), like the editor it is based on. This is an unofficial fan project, not affiliated
with or endorsed by Firaxis Games or 2K. As in the original editor, some files in `mod/BulkUI` and
`mod/Core/IGR_InfoToolTipInclude.lua` are adapted from the interface scripts of the game; the rights to those parts
remain with their owners.
