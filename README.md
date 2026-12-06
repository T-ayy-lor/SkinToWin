# Skin to Win

An addon for **World of Warcraft: Forever** for anyone who likes to kill and skin. Anything skinnable counts, beast or not (dragonkin, humanoids...). It's a guide to every skinning area in the game, at every level: each counts every skinnable enemy standing there, whatever it is, with how many of each kind of leather, hide and scale they give an hour, and the levels of the enemies there. The area you pick goes on your map.

## Usage

Click the minimap button or type `/skin` to open the list. It counts enemies of every level, whatever yours is; the Level column says how high the ones in each area are. The first time it opens it takes a moment to work everything out ("Working it out..."), after that it's at once.

**An area** is everything skinnable within 150 yards of a spot: farming there you kill whatever comes, so jaguars and crocolisks standing together are counted together. Areas are at least 300 yards apart.

**One column per skin type.** Each line is one area: its zone, levels and where it is on the map, then how many of each skin it gives an hour, every kind some area gives at least 3 of an hour, then All. There are about 30 kinds, so the **Leather**, **Hide** and **Scales** tabs say which show (Leather first). The window is as wide as those columns.

**Click a skin's heading** (Thick, Rugged, Turtle...) to rank the areas by that skin an hour: the list then shows the 100 best areas for it (the 100 with most skins of every kind until you do). **All** (the default) ranks them by every skin together. Level, Area and Where sort the list too. Click a heading again to turn it round. The three best for the column you sorted by are in gold.

**Kills an hour** come from your own time between kills: the typical gap (the median), with anything over 90 seconds counted as a break, not a kill. Until you've timed 10 kills it's an estimate: about 30 seconds to kill, loot and skin an enemy (three times that for an elite), plus the walk to the next one. Every enemy is timed as if it were your level, so the list is the same at any level: one far above you will take longer than it says. It's never more than the area's enemies can respawn. Hover an area to see which it's using.

Rares, elites and enemies your Skinning is too low for are left out unless you tick them in Options. Enemies with no known spawn points can't be placed in an area and aren't counted.

**Click an area to farm it.** It moves to the top of the list, and its middle and the spawn points of every enemy in it go on your world map and minimap (OpenMap too). Click it again to stop. Shift-click any area, or press "Arrow there", for an arrow. Right-click any area, or press "Show on map" for the one you farm, to open the world map on it with its pins (an area you don't farm keeps them only while the map is open). Hovering an area shows who stands there, kills and skins an hour and how far it is; hovering a beast's pin shows its likeliest skins, hovering a skin's heading the most any one area gives.

The "Pet macro" button makes a "Skin Target" macro: it puts a skull over your target and sends your pet at it. It doesn't pick a target for you.

**Your own numbers:** the addon notes the enemies you kill, loot and skin, and how long you take from one kill to the next. After 10 timed kills it uses your typical pace (and an enemy's own once you've killed 10 of it in a row); after 30 kills or skins of an enemy, its chances come from your own kills instead of the built-in data.

- Right-click the minimap button to show or hide the map pins.
- `/skin pins`, `/skin macro`, `/skin go` (arrow to the area you farm), `/skin map` (show it on the map).

## Requirements

- **QuestieDB** (required): where enemies spawn.
- **TomTom** or **DungeonJournal** (optional): the arrow. Without either, the addon tells you the coordinates.

## Where the numbers come from

- Skinning chances: Wowhead's WoW Forever database (players' own loot counts), built in.
- Items, zones and families: the game's own data tables.
- Spawn points: QuestieDB, read in game.

Spawn points aren't live enemies: how many are up depends on respawns and other players.

## Install

Copy the `SkinToWin` folder into your WoW `Interface/AddOns` folder, then restart the game.

## Feedback

Anything that's wrong or missing: open an issue on GitHub.

## License

MIT
