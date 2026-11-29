# Xal's Xpedited Routes

Keeps track of the herbs, ore and lumber you gather, routes you back through them, and on WoW: Forever shows the way to town services, vendors and trainers.

Runs on **Retail**, **WoW: Forever**, **MoP Classic** and **Classic Era**.

* Download: [CurseForge](https://www.curseforge.com/wow/addons/xals-xpedited-routes)
* Talk: [Discord](https://discord.gg/9SwrQDJeCe)

## How routing works

| Step | Detail |
|---|---|
| Record | A gathered node is stored in saved variables; later visits nudge it toward its true spot. |
| Plan | Nearest-first order tidied by 2-opt. Close nodes merge, recent ones can be skipped, types can combine. |
| Draw | Remaining stops are linked on minimap and world map without covering the nodes. [Shortest Path Forever](https://www.curseforge.com/wow/addons/shortest-path-forever), if present, adds the walking path. |
| Guide | Routes compass by default; Chevron, top-down and Blizzard arrows selectable. Advances on arrival; right-click skips. TomTom optional. |

## Floating button

Appears for characters with a gathering profession; movable and scalable from 50% to 200%. Recording does not depend on it.

* **Forever:** a letter (M, H, D). Left-click switches tracking; right-click opens route buttons, counts and the Gather Tally. Bordered or free floating. Effects: Orbiting pieces, Racing light, Spinning compass, Heartbeat glow, Twinkling sparks, Pulse rings.
* **Other versions:** one icon per gathering type, clicked to add or remove from the route.

## Places (Forever)

The tavern sign opens a honeycomb. The nearest spot on your continent that serves your faction is chosen.

* Services: Inn, Flight, Stable, Bank, Auction, Mailbox
* Crafting: Forge, Anvil, Fire
* Shopping: Repair; Vendors (general goods, food and drink including innkeepers, reagents, ammo)
* Training: Class; Weapons (by skill, filtered to your class); Pets (hunters); Profession by rank: Apprentice 75, Journeyman 150, Expert 225, Artisan 300. Higher teachers cover lower ranks; the upper ranks of Cooking, First Aid and Fishing come from a book seller or quest giver. If nobody on your continent qualifies, chat names where to go.

The Places compass (map medallion, distance, destination, line or dotted path on both maps) can be dragged, right-clicked to cancel, or switched off in favor of the earlier waypoint behavior. Data covers 52 zones and is collected from existing sources, so reports of wrong spots help.

## Other features

**Forever:** tracking restore after death and Dual rotation (2-30 seconds, off by default); Node Highlight on the Interact target (green, orange, violet-blue; nine looks; about 15 yards); about 22,600 built-in Classic nodes across 46 zones; the addon's own map layer. The live node scan has not worked since Blizzard's November 2026 change.

**Everywhere:** eleven marker styles (Hollow X, Hollow star, Ring, Bullseye, Crosshair, Dotted ring, Brackets, Diamond, Sparkle, Hex gem, Pin); six skins (Crimson, Ember, Bronze ledger, Midnight, Indigo slate, Parchment); sounds; Gather Tally and timers; opt-in node sharing; Lumberjacking (Retail); Xperimental Dungeon Nav for Season 2 Mythic+ with Silvermoon portal routing (King's Rest, Temple of Sethraliss, Ruby Life Pools).

## Commands

Both `/xxr` and `/xalmoras` work.

| Command | Result |
|---|---|
| `/xxr` | Toggle markers |
| `/xxr route` / `route skip` / `route stop` | Control the route |
| `/xxr haul` / `haul on` / `haul off` | Gather Tally |
| `/xxr go <place>` | Forever: `inn`, `stable`, `repair`, `food`, `reagents`, `ammo`, `general goods`, `pet`, `daggers`, `mining` and so on |
| `/xxr button` / `button reset` | Floating button |
| `/xxr options` | Settings window |
| `/xxr stats` / `cleanup` | Node totals / merge duplicates |
| `/xxr dungeon` | Season 2 waypoint |
| `/xxr sound` | Sound test |
| `/xxr scan` / `scan debug` | Live scan (not working) |
| `/xxr maplayer` | Map layer in use |
| `/xxr help` | Full command list |

Route and scan key bindings are under the game's AddOns key bindings.

## Settings

Open from `/xxr options`, the minimap button or the AddOns list: General, Floating Button (also Places and its cells), Waypoint, Map Markers, Gather Tally, Node Highlight, Live Nodes, Database, Integrations.

## Dependencies

* [HereBeDragons](https://www.curseforge.com/wow/addons/herebedragons): needed for map markers outside Forever; not bundled. Without it distances are approximate.
* Shortest Path Forever and TomTom: optional.

## Source install

Copy the folder, named `XalsXpeditedRoutes`, into `Interface\AddOns` for `_retail_`, `_forever_`, `_classic_` or `_classic_era_`, and restart the game.

## Layout

| Area | Files |
|---|---|
| Core | `Bootstrap.lua`, `BrandStyle.lua`, `XalsSkins.lua`, `Xals3D.lua`, `WhatsNew.lua`, `Helpers.lua`, `Engine.lua` |
| Node data | `API.lua`, `NodeLogger.lua`, `Sync.lua`, `ForeverNodeData.lua`, `ForeverImport.lua` |
| Guidance | `PathPlanner.lua`, `FamilyCompass.lua`, `Beacon.lua`, `RouteLine.lua`, `ShortestRoute.lua`, `TomTomBridge.lua`, `DungeonBeacon.lua`, `DungeonNav.lua` |
| Map | `ForeverMapLayer.lua`, `MarkerRenderer.lua`, `Markers.lua` |
| Button | `QuickButton.lua`, `LetterButton.lua`, `RouteEffects.lua`, `TrackingRestore.lua` |
| Places | `PlacesData.lua`, `PlacesArrow.lua`, `Places.lua`, `PlacesComb.lua` |
| Rest | `Sounds.lua`, `SettingsPanel.lua`, `RunTracker.lua`, `MinimapButton.lua`, `NodeHighlight.lua`, `LiveScan.lua`, `ChatCommands.lua` |

Load order is in the `.toc` files. `ArtSource` is excluded from the packaged addon.

## Credits and license

Made by **XalaMental**. The idea of combining node tracking with routing was inspired by GatherMate2, Gatherer and Routes, without using their code, data or assets. Includes LibStub, CallbackHandler-1.0, LibDataBroker-1.1 and LibDBIcon-1.0; HereBeDragons (Nevcairiel) is not included.

Some of the artwork in this addon was made with the help of AI tools.

All Rights Reserved: see [LICENSE.md](LICENSE.md), which also lists parts under their own terms (bundled fonts and libraries).
