# Skin to Win

An addon for **World of Warcraft: Forever** for anyone who likes to kill and skin beasts for XP and gold. It lists every skinnable beast in your level range, ranked by the gold an hour it's likely worth, and puts the one you pick on your map.

## Usage

Click the minimap button or type `/skin` to open the list. It shows every skinnable beast from the lowest level that still gives you XP up to 3 levels above you, one line each, in WoW Forever's own interface art:

- **Beast**, **Level** (colored against yours) and **Zone**.
- **Skins**: its likeliest skin and the chance a corpse gives it (in red, the Skinning it needs when yours is too low).
- **Gold** an hour at its best spot: a kill's worth (every skin and drop at its chance, priced at your auction house after the cut, and only as often as it actually sells, or at the vendor, whichever pays more; no world drops) times the kills you'd likely make in an hour.
- **XP** an hour at its best spot.

Click a column heading to sort by it; click again to turn it round. The three best for gold an hour are in gold (for XP, when you sort by XP). The beast you're hunting stays on top. The **With quests** tab shows only the beasts that have a quest for you. Under the list: your Skinning and your level, as bars. Drag the window's corner to make it taller.

The **Options** tab holds the settings: rares and elites, beasts your Skinning is too low for, how many levels above you, and how many hours a day you farm. Some things sell slowly: an auction house may buy only a few dozen of a scale or a meat a day, so gold an hour counts each item at the auction price only up to half of what your auction house buys a day, spread over the hours you farm (2 by default); the rest counts at what a vendor pays. Leather sells by the hundreds and is never held back.

Kills an hour start as an estimate: about 30 seconds to kill, loot and skin a beast your level (longer for higher levels), plus the walk to the next one, and never more than the spot's beasts can respawn. Once you've killed a few, the addon uses your own pace instead. Hover the count of beasts above the list for where the numbers come from.

Hover a beast for the full breakdown: each item's chance and price, the Skinning it needs, where its best spot is and the way there.

**Click a beast to hunt it.** Its spawn points and its three best spots go on your world map and minimap (OpenMap too). Shift-click it, or press "Arrow to spot", for an arrow there. The "Target macro" button makes a "Skin Target" macro: it keeps a live enemy you've already targeted, otherwise it targets the beast you're hunting by name (with a corpse of it targeted, the next one). Then it puts a skull over the target, sends your pet at it and starts your own attack (Auto Shot for a hunter, melee otherwise).

**Quests:** a beast with a quest you can still do for it has the yellow quest-giver **!** at the start of its line: full yellow when you can pick it up now (or have it), grey when you need a level or an earlier quest first. Click the ! for a guide beside the list: its quests, then numbered steps for the one you pick (earlier quests in the chain, picking it up, the kills, handing in). Steps tick themselves off, the one to do now is lit, and a click on one points the arrow there.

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
