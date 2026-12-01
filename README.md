# Skin to Win

An addon for **World of Warcraft: Forever** for anyone who likes to kill and skin beasts for XP and gold. It lists every skinnable beast in your level range, ranked by the gold an hour it's likely worth, and puts the one you pick on your map.

## Usage

Click the minimap button or type `/skin` to open the list. It shows every skinnable beast from the lowest level that still gives you XP up to 3 levels above you (the `-` and `+` buttons change how far above).

Each row shows:

- **Per hour**: gold an hour at the beast's best spot, a kill's worth times the kills you'd likely make in an hour. This is the default ranking.
- **A kill**: every skin and every drop at its chance, priced at your auction house (after the cut, and only as often as it actually sells) or at the vendor, whichever pays more. World drops (gear, recipes, bags, potions) aren't counted.
- **XP/h**: XP an hour at its best spot.
- **Spot**: how many of the beast stand within 150 yards of its best spot.

Some things sell slowly: an auction house may buy only a few dozen of a scale or a meat a day. Per hour counts each item at the auction price only up to half of what your auction house buys a day, spread over the hours you farm (the "Farm N h a day" setting, 2 by default); the rest counts at what a vendor pays. Leather sells by the hundreds and is never held back.

Kills an hour start as an estimate: about 30 seconds to kill, loot and skin a beast your level (longer for higher levels), plus the walk to the next one, and never more than the spot's beasts can respawn. Once you've killed a few, the addon uses your own pace instead. A **~** marks an estimate.

The top three per hour and per kill are gold; the top three for XP an hour are blue. You can rank by any of them, or by level. Rares, elites and beasts your Skinning is too low for are hidden unless you tick them.

Hover a beast for the full breakdown: each item's chance and price, the Skinning it needs, where its best spot is and the way there.

**Click a beast to hunt it.** Its spawn points and its three best spots go on your world map and minimap (OpenMap too). Shift-click it, or press "Arrow to spot", for an arrow there. The "Target macro" button makes a "Skin Target" macro: it keeps a live enemy you've already targeted, otherwise it targets the beast you're hunting by name (with a corpse of it targeted, the next one). Then it puts a skull over the target, sends your pet at it and starts your own attack (Auto Shot for a hunter, melee otherwise).

**Quests:** a beast with a quest you can still do for it has the yellow quest-giver **!** on its icon: full yellow when you can pick it up now (or have it), grey when you need a level or an earlier quest first. A line under the header counts them. Click the ! for a step-by-step guide beside the list: earlier quests in the chain, picking it up, the kills, handing in. Steps tick themselves off, and a click on one points the arrow there.

**Your own numbers:** the addon notes the beasts you kill, loot and skin, the XP they give, and how long you take from one kill to the next. After 10 timed kills it uses your own pace; after 30 kills or skins of a beast, its chances come from your own kills instead of the built-in data, and its XP from what you actually got.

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
- Auction prices: your own Auctionator scans. The price used is the one you'd likely sell at, so the cheapest recent listing counts, not an average.

Spawn points aren't live beasts: how many are up depends on respawns and other players.

## Install

Copy the `SkinToWin` folder into your WoW `Interface/AddOns` folder, then restart the game.

## Feedback

Anything that's wrong or missing: open an issue on GitHub.

## License

MIT
