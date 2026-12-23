# Margin

What your professions can craft for the most profit right now on WoW: Forever, priced from
[Auctionator](https://www.curseforge.com/wow/addons/auctionator)'s scans.

## Getting started

1. Scan the auction house with Auctionator (its full scan, or just browse; every price it sees counts).
2. Open each of your profession windows once. Forever doesn't let addons open them, so Margin reads your
   recipes when you do, and remembers them per character.
3. Visit a trade goods vendor once: Auctionator then knows vendor prices for thread, vials, flux and so on.

## Where it shows

- **Beside the profession window**: the profession that's open, best profit first. Click a recipe to select it
  in the window. Close it with its X; the coin tab on the window's edge brings it back.
- **In the auction house**: a **Margin** tab with every profession. Right-click a recipe to search for it and
  its reagents in Auctionator's Shopping tab.
- **In its own window**: `/margin`, or the addon button by the minimap.
- **On tooltips**: crafted items show what one craft earns. `/margin tooltip` turns that off.

## The numbers

- **Cost**: the reagents for one craft. Each reagent costs its vendor price if Auctionator knows one and it's
  cheaper, otherwise its last auction price.
- **Sells**: one craft's result (average yield) at its last auction price, less the auction house's 5% cut.
  Soulbound results, or ones never seen on the auction house, count at what a vendor pays (marked `v`).
- **Profit** = Sells - Cost. A `*` means the auction price is 3 or more days old.
- **%**: profit as a share of the cost.
- **Can**: how many your bags have reagents for. **Listed**: how many were up at Auctionator's last scan of the
  item; a high number means competition.

Filters: **Priced** hides recipes missing a price; **In bags** shows only what you can craft right now.
Click a column head to sort by it. Hover a recipe for the full breakdown.

The menu at the top left switches between professions, and between your characters once they have opened a
profession window.

Enchanting recipes are skipped: they make no item to sell.

## Commands

- `/margin`: the window.
- `/margin tooltip`: tooltip lines on or off.
- `/margin forget`: drop this character's recipes (open the windows again to read them).
