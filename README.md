# Skin to Win

An addon for **World of Warcraft: Forever** for anyone who likes to kill and skin beasts for XP and gold. It lists every skinnable beast in your level range, ranked by what clearing its best spot is likely worth, and puts the one you pick on your map.

## Usage

Click the minimap button or type `/skin` to open the list. It shows every skinnable beast from the lowest level that still gives you XP up to 3 levels above you (the `-` and `+` buttons change how far above).

Each row shows:

- **Per round**: what one sweep of the beast's best spot is likely worth (a kill's worth times the spawn points within 150 yards of that spot). This is the default ranking: a dense pack of decent beasts beats a rich one you have to run between.
- **A kill**: every skin and every drop at its chance, priced at your auction house (after the cut, and only as often as it actually sells) or at the vendor, whichever pays more. World drops (gear, recipes, bags, potions) aren't counted.
- **XP** a kill at your level.
- **Spot**: spawn points within 150 yards of its best spot.

The top three per round and per kill are gold; the top three for XP a round are blue. You can rank by any of them, or by level. Rares, elites and beasts your Skinning is too low for are hidden unless you tick them.

Hover a beast for the full breakdown: each item's chance and price, the Skinning it needs, where its best spot is and the way there.

**Click a beast to hunt it.** Its spawn points and its three best spots go on your world map and minimap (OpenMap too). Shift-click it, or press "Arrow to spot", for an arrow there. The "Target macro" button makes a "Skin Target" macro that targets the nearest one of the beast you're hunting.

**Quests:** a beast with a quest you can still do for it has a **!** on its icon: gold when you can pick it up now (or have it), grey when you need a level or an earlier quest first. Click the ! for a step-by-step guide beside the list: earlier quests in the chain, picking it up, the kills, handing in. Steps tick themselves off, and a click on one points the arrow there.

**Your own numbers:** the addon notes the beasts you kill, loot and skin, and the XP they give. Once you've killed or skinned 30 of a beast, its chances come from your own kills instead of the built-in data, and its XP from what you actually got.

- Right-click the minimap button to show or hide the map pins.
- `/skin pins`, `/skin macro`, `/skin go` (arrow to the best spot).

## Requirements

- **QuestieDB** (required): where beasts spawn, and the quests.
- **TomTom** or **DungeonJournal** (optional): the arrow. Without either, the addon tells you the coordinates.
- **Auctionator** (optional): auction prices from your own scans. Without auction data, items count at what vendors pay.

## Where the numbers come from

- Skinning and drop chances: Wowhead's WoW Forever database (players' own loot counts), built in.
- Items, zones and beast families: the game's own data tables.
- Spawn points and quests: QuestieDB, read in game.
- XP: Classic's formula until you've killed one yourself at your level.

Spawn points aren't live beasts: how many are up depends on respawns and other players.

## Install

Copy the `SkinToWin` folder into your WoW `Interface/AddOns` folder, then restart the game.

## Feedback

Anything that's wrong or missing: open an issue on GitHub.

## License

MIT
