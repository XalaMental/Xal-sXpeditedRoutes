# Xal's Xpedited Routes

Remembers the herb, ore and lumber nodes you gather, then turns them into a route you can follow: drawn on your map, with an arrow on screen to lead you from stop to stop.

For Retail, WoW: Forever, MoP Classic and Classic Era.

[Download on CurseForge](https://www.curseforge.com/wow/addons/xals-xpedited-routes) · [Join the Discord](https://discord.gg/9SwrQDJeCe)

## What it does

### Recording and routing

* Every node you gather is saved to your own saved variables. Gathering a saved spot again moves its marker closer to the real position, without a chat message.
* A route is built nearest-first and then tightened with a 2-opt pass. Nodes close together count as one stop, and recently gathered ones can be left out. Gathering types can be combined.
* The whole route is drawn as a line on the minimap and the world map. It stops short of each stop so the node stays visible.
* With [Shortest Path Forever](https://www.curseforge.com/wow/addons/shortest-path-forever) installed (optional), the walking path through the route is drawn too.
* A movable arrow shows distance and direction, advances on its own as you arrive, and turns green or red as you close in or drift away. Right-click it to skip a node.
* If TomTom is installed its arrow follows the route (on by default; switch it off on the Integrations page).

### Floating button

The button only appears on characters with a gathering profession. It can be dragged anywhere and sized from 50% to 200%. Hiding it never stops nodes being recorded.

**WoW: Forever** shows a single letter: **M** (Mining), **H** (Herbs) or **D** (Dual).

* Left-click switches tracking.
* Right-click pops out the mining route and herb route buttons, each with the zone's node count, plus the Gather Tally.
* Two styles: Bordered (default) and Free floating.
* Six route effects: Orbiting pieces, Racing light, Spinning compass, Heartbeat glow, Twinkling sparks and Pulse rings.

**Other versions** show one icon for each gathering type you have. Click one to start or add to a route; click a lit icon to take that type out.

### WoW: Forever extras

| Feature | What you get |
|---|---|
| Places | A tavern sign that opens a honeycomb to its right: forge, anvil, cooking fire, mailbox, inn, flight master, stable master, bank, auction house, repair vendor, weapon master, class trainer and profession trainers. The arrow points to the nearest one on your continent. Weapons are limited to what your class can learn, and your learned professions have a gold border. |
| Tracking | Turns Find Herbs or Find Minerals back on after a death, and Dual alternates between them every 2 to 30 seconds. Both are off by default. Dual waits during combat, casting, looting and flights. |
| Node Highlight | The node chosen by the Interact key glows: green for herbs, orange for ore, violet-blue for quest objects and chests. Herbs and ore need the matching profession. Nine looks, about 15 yards of reach, one object at a time. |
| Built-in nodes | About 22,600 Classic herb and ore nodes in 46 zones, added at first login next to your own. |
| Map markers | Drawn by the addon's own map layer. |
| Arrival sound | Plays when you reach a herb or ore. |

Place positions cover about 52 Classic zones and may not all be right yet.

**Live node scan:** not working at the moment. Blizzard's November 2026 update stopped addons from reading the minimap dots it relied on. It stays in, off by default, with a notice on its settings page.

### Everything else

* Eleven marker styles (Hollow X, Hollow star, Ring, Bullseye, Crosshair, Dotted ring, Brackets, Diamond, Sparkle, Hex gem, Pin) with size, opacity and glow settings, and switches for the minimap and world map.
* Six skins: Crimson, Ember, Bronze ledger, Midnight, Indigo slate and Parchment.
* Sounds for a new node and for finishing a route, picked from the game's own sounds.
* Gather Tally: a live count of your haul, with optional timers.
* Node sharing with other players running the addon (off by default).
* Lumberjacking on Retail.
* Dungeon Nav (Xperimental): waypoints to Season 2 Mythic+ entrances, with portal routing through Silvermoon for King's Rest, Temple of Sethraliss and Ruby Life Pools.

## Requirements

| Addon | Needed? |
|---|---|
| [HereBeDragons](https://www.curseforge.com/wow/addons/herebedragons) | Required for map and minimap markers on Retail, MoP Classic and Classic Era. Not used on WoW: Forever. Not bundled. |
| Shortest Path Forever | Optional: walking paths for routes and Places. |
| TomTom | Optional: its arrow follows your route. |

Without HereBeDragons on those three versions, recording, routing, the arrow and the floating button still work, with approximate distances.

## Commands

`/xxr` and `/xalmoras` are interchangeable.

| Command | Action |
|---|---|
| `/xxr` | Show or hide the gathering markers |
| `/xxr route`, `route skip`, `route stop` | Start, skip a stop, end |
| `/xxr haul`, `haul on`, `haul off` | Gather Tally window and live tally |
| `/xxr go <place>` | Nearest place, for example `forge`, `stable`, `daggers` or `mining` (Forever) |
| `/xxr button`, `button reset` | Show, hide or reset the floating button |
| `/xxr options` | Settings |
| `/xxr stats`, `cleanup` | Saved node count, merge duplicates |
| `/xxr dungeon` | Season 2 dungeon waypoint |
| `/xxr sound` | Play the addon's sounds |
| `/xxr scan`, `scan debug` | Live node scan (Forever; not working) |
| `/xxr maplayer` | Which map layer is running |
| `/xxr help` | Full list, including marker, arrow, distance and freshness tuning |

Key bindings for route start, stop, skip and live scan are under Escape → Options → Key Bindings → AddOns.

## Settings

Open with `/xxr options`, the minimap button, or the game's AddOns options.

| Page | Contents |
|---|---|
| General | Skin, minimap button, auto-advance distance, Lumberjacking (Retail), gathering tracking (Forever) |
| Floating Button | The button and its size; on Forever its style, route effect and the Places button |
| Waypoint | Arrow style and scale, route line, walking route, sounds |
| Map Markers | Style, size, opacity, glow, visibility, close-range hiding |
| Gather Tally | Live window, timers, dungeon button |
| Node Highlight | Forever: on/off, quest and chest glow, look, range |
| Live Nodes | Forever: scanner settings |
| Database | Stats, duplicate distance (5-50 yards), node freshness (0-60 minutes), sharing, cleanup |
| Integrations | TomTom |

## Installing from source

1. Download or clone this repository.
2. Put the folder in `Interface\AddOns` for your version (`_retail_`, `_forever_`, `_classic_` or `_classic_era_`).
3. Name it exactly `XalsXpeditedRoutes`.
4. Restart the game fully so new files in the `.toc` are picked up.

## Code layout

Load order is set in the `.toc` files.

| Area | Files |
|---|---|
| Foundation | `Bootstrap.lua`, `BrandStyle.lua`, `XalsSkins.lua`, `Xals3D.lua`, `WhatsNew.lua`, `Helpers.lua`, `Engine.lua` |
| Data | `API.lua` (public node import, used by Xal's Routes Data), `NodeLogger.lua`, `Sync.lua`, `ForeverNodeData.lua`, `ForeverImport.lua` |
| Routing and guidance | `PathPlanner.lua`, `Beacon.lua`, `RouteLine.lua`, `ShortestRoute.lua`, `TomTomBridge.lua`, `DungeonBeacon.lua`, `DungeonNav.lua` |
| Maps | `ForeverMapLayer.lua`, `MarkerRenderer.lua`, `Markers.lua` |
| Floating button | `QuickButton.lua`, `LetterButton.lua`, `RouteEffects.lua`, `TrackingRestore.lua` |
| Places | `PlacesData.lua`, `Places.lua`, `PlacesComb.lua` |
| Other | `Sounds.lua`, `SettingsPanel.lua`, `RunTracker.lua`, `MinimapButton.lua`, `NodeHighlight.lua`, `LiveScan.lua`, `ChatCommands.lua` |

Art sources live in `ArtSource` and are left out of the packaged addon.

## Credits and license

Made by **XalaMental**. The idea of putting node tracking and route optimization in one addon was inspired by GatherMate2, Gatherer and Routes; no code, data or assets from them are used.

Bundled libraries: LibStub, CallbackHandler-1.0, LibDataBroker-1.1 and LibDBIcon-1.0. HereBeDragons, by Nevcairiel, is not bundled.

All Rights Reserved. [LICENSE.md](LICENSE.md) sets out the terms, including the parts that carry their own (bundled fonts and libraries).
