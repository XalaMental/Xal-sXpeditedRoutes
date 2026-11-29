# Xal's Xpedited Routes

Gathering memory and routing for World of Warcraft: it stores the herb, ore and lumber nodes you collect and leads you round them again. On WoW: Forever it also guides you to vendors, trainers and town services.

**Game versions:** Retail, WoW: Forever, MoP Classic, Classic Era
**Links:** [CurseForge](https://www.curseforge.com/wow/addons/xals-xpedited-routes) · [Discord](https://discord.gg/9SwrQDJeCe)

## Gathering and routing

* Nodes are saved to your saved variables as you gather. A repeat visit moves the marker closer to the real position.
* Routes are built nearest-first with a 2-opt cleanup. Tight groups become one stop, recently gathered nodes can be excluded, and multiple gathering types can run together.
* The remaining route is drawn on the minimap and world map, stopping short of each node. With [Shortest Path Forever](https://www.curseforge.com/wow/addons/shortest-path-forever) installed, a walking path is drawn as well.
* The default arrow is the Routes compass (distance, stop name, optional green/red progress color). Chevron, top-down and Blizzard styles can be picked instead. Right-click skips a node.
* TomTom's arrow can follow along (Integrations page).

## The floating button

Visible only on characters with a gathering profession, draggable, 50% to 200% size. Hidden or not, recording continues.

| Version | Button |
|---|---|
| WoW: Forever | One letter: M, H or D. Left-click switches tracking; right-click shows both route buttons with node counts and the Gather Tally. Bordered or Free floating; effects: Orbiting pieces, Racing light, Spinning compass, Heartbeat glow, Twinkling sparks, Pulse rings. |
| Others | An icon per gathering type. Click to start or extend a route; click a lit one to remove that type. |

## Places (WoW: Forever)

A tavern sign that opens a honeycomb to its right. A choice sends you to the nearest match on your continent for your faction. If a profession rank has no teacher on your continent, chat tells you where one is.

| Cell | Finds |
|---|---|
| Forge, Anvil, Fire, Mailbox | World objects |
| Inn, Flight, Stable, Bank, Auction, Repair | Town services |
| Vendors | General goods, food and drink (innkeepers included), reagents, ammo |
| Pets | Pet trainer (hunters only) |
| Class | Your class trainer |
| Weapons | A weapon master for the skill you choose, limited to your class |
| Profession | Choose the profession, then Apprentice (75), Journeyman (150), Expert (225) or Artisan (300). Higher teachers cover lower ranks. Upper ranks of Cooking, First Aid and Fishing point to the book seller or quest giver. |

The **Places compass** shows a map medallion with a circling arrowhead, distance and destination, and draws the path on both maps as a line or dots. It follows Shortest Path Forever's walk when available. Right-click cancels. It can be switched off, which restores the older waypoint behavior.

Positions span 52 zones and come from collected data, so a spot can still be wrong or missing. Reports are welcome.

## More Forever features

* **Tracking help:** restore herb or ore tracking after death; Dual alternates them every 2 to 30 seconds. Off by default.
* **Node Highlight:** the Interact key target glows (herb green, ore orange, quest object or chest violet-blue); nine looks, about 15 yards.
* **Built-in nodes:** about 22,600 Classic nodes in 46 zones, imported at first login beside your own.
* **Own map layer** for markers.
* **Live node scan:** not working since Blizzard's November 2026 change; off by default.

## All versions

Eleven marker styles (Hollow X, Hollow star, Ring, Bullseye, Crosshair, Dotted ring, Brackets, Diamond, Sparkle, Hex gem, Pin) · six skins (Crimson, Ember, Bronze ledger, Midnight, Indigo slate, Parchment) · sounds for new nodes and finished routes · Gather Tally with timers · optional node sharing · Lumberjacking on Retail · Xperimental Dungeon Nav for Season 2 Mythic+ entrances with Silvermoon portal routing for King's Rest, Temple of Sethraliss and Ruby Life Pools.

## Commands

`/xxr` or `/xalmoras`

| Command | Does |
|---|---|
| `/xxr` | Markers on or off |
| `/xxr route`, `route skip`, `route stop` | Route control |
| `/xxr haul`, `haul on`, `haul off` | Gather Tally |
| `/xxr go <place>` | Nearest place: `forge`, `stable`, `general goods`, `food`, `reagents`, `ammo`, `pet`, `daggers`, `mining` ... (Forever) |
| `/xxr button`, `button reset` | Floating button |
| `/xxr options` | Settings |
| `/xxr stats`, `cleanup` | Node count; merge duplicates |
| `/xxr dungeon` | Season 2 waypoint |
| `/xxr sound` | Play sounds |
| `/xxr scan`, `scan debug` | Live scan (not working) |
| `/xxr maplayer` | Active map layer |
| `/xxr help` | All commands |

Key bindings (route start, stop, skip, live scan) are in the game's Key Bindings under AddOns.

## Settings

Via `/xxr options`, the minimap button or the AddOns list.

| Page | Contents |
|---|---|
| General | Skin, minimap button, auto-advance, Lumberjacking (Retail), tracking (Forever) |
| Floating Button | Button, size, Forever style and effect, Places button, compass and which cells show |
| Waypoint | Arrow, route line, walking route, sounds |
| Map Markers | Style, size, opacity, glow, visibility |
| Gather Tally | Window, timers, dungeon button |
| Node Highlight | Forever |
| Live Nodes | Forever |
| Database | Stats, duplicate distance, freshness, sharing, cleanup |
| Integrations | TomTom |

## Requirements

[HereBeDragons](https://www.curseforge.com/wow/addons/herebedragons) is needed for map markers on Retail, MoP Classic and Classic Era (without it, distances are approximate and markers are absent). Forever does not use it. It is not bundled. Shortest Path Forever and TomTom are optional.

## Building from source

Put the folder in your version's `Interface\AddOns` (`_retail_`, `_forever_`, `_classic_`, `_classic_era_`) under the exact name `XalsXpeditedRoutes`, then restart the game.

## Source map

| Area | Files |
|---|---|
| Core | `Bootstrap.lua`, `BrandStyle.lua`, `XalsSkins.lua`, `Xals3D.lua`, `WhatsNew.lua`, `Helpers.lua`, `Engine.lua` |
| Nodes | `API.lua`, `NodeLogger.lua`, `Sync.lua`, `ForeverNodeData.lua`, `ForeverImport.lua` |
| Guidance | `PathPlanner.lua`, `FamilyCompass.lua`, `Beacon.lua`, `RouteLine.lua`, `ShortestRoute.lua`, `TomTomBridge.lua`, `DungeonBeacon.lua`, `DungeonNav.lua` |
| Maps | `ForeverMapLayer.lua`, `MarkerRenderer.lua`, `Markers.lua` |
| Button | `QuickButton.lua`, `LetterButton.lua`, `RouteEffects.lua`, `TrackingRestore.lua` |
| Places | `PlacesData.lua`, `PlacesArrow.lua`, `Places.lua`, `PlacesComb.lua` |
| Other | `Sounds.lua`, `SettingsPanel.lua`, `RunTracker.lua`, `MinimapButton.lua`, `NodeHighlight.lua`, `LiveScan.lua`, `ChatCommands.lua` |

`.toc` files set load order. `ArtSource` (art scripts and renders) is left out of the package.

## Credits and license

**XalaMental.** Inspired, as an idea, by GatherMate2, Gatherer and Routes; no code, data or assets from them. Bundled libraries: LibStub, CallbackHandler-1.0, LibDataBroker-1.1, LibDBIcon-1.0. HereBeDragons by Nevcairiel is not bundled.

All Rights Reserved. See [LICENSE.md](LICENSE.md), including separately licensed parts (bundled fonts and libraries).
