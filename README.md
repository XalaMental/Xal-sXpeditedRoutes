# Xal's Xpedited Routes

A World of Warcraft addon that saves where you gather herbs, ore and lumber, builds a route through those spots and guides you round it.

Supported: Retail, WoW: Forever, MoP Classic, Classic Era.

[CurseForge](https://www.curseforge.com/wow/addons/xals-xpedited-routes) · [Discord](https://discord.gg/9SwrQDJeCe)

## Routes

| Part | How it behaves |
|---|---|
| Recording | Each gathered node goes into your saved variables. Revisiting one nudges its marker toward the true spot, quietly. |
| Planning | Nearest-first ordering, refined by a 2-opt pass. Close nodes merge into one stop, recently farmed ones can be skipped, and gathering types can be combined. |
| Route line | Every remaining stop is joined on the minimap and world map, with a gap around each node. |
| Walking path | Drawn through the route when [Shortest Path Forever](https://www.curseforge.com/wow/addons/shortest-path-forever) is installed. |
| Arrow | The Routes compass by default (distance, stop, optional green/red progress color). Chevron, top-down and Blizzard styles are available. It advances as you arrive; right-click skips. |
| TomTom | Optional; its arrow follows the route and can be switched off on the Integrations page. |

## Floating button

Shown only on characters with a gathering profession. Drag it anywhere; scale 50% to 200%. Nodes are recorded whether or not it is visible.

* **WoW: Forever:** a letter, **M**, **H** or **D** (Dual). Left-click changes tracking. Right-click opens the mining and herb route buttons with zone node counts, plus the Gather Tally. Bordered or Free floating, with six route effects (Orbiting pieces, Racing light, Spinning compass, Heartbeat glow, Twinkling sparks, Pulse rings).
* **Elsewhere:** one icon per gathering type you have; click to start or extend a route, click a lit icon to drop that type.

## WoW: Forever

### Places

A tavern sign opens a honeycomb to its right: forge, anvil, cooking fire, mailbox, inn, flight master, stable master, bank, auction house, repair vendor, weapon master, class trainer, profession trainer. The nearest match for your faction on your continent wins.

* **Weapon masters** are listed per weapon, limited to what your class can learn.
* **Profession trainers** open a second step for the rank: Apprentice (75), Journeyman (150), Expert (225) or Artisan (300). A higher teacher also counts for lower ranks. Cooking, First Aid and Fishing upper ranks point to the book seller or quest giver. If your continent has none, chat names where to go. `/xxr go mining` ignores rank.
* **Places compass:** a map medallion with a circling arrowhead, yards and destination, plus the path on both maps (line or dots). Uses Shortest Path Forever's walking path when present, otherwise points straight. Right-click cancels. Switch it off on the Floating Button page to use the older waypoint behavior.

Positions cover about 52 Classic zones and some may be off.

### Other extras

| Feature | Details |
|---|---|
| Tracking help | Restore Find Herbs or Find Minerals after death; Dual swaps them every 2 to 30 seconds and pauses during combat, casting, looting and flights. Off by default. |
| Node Highlight | The Interact key's target glows (green herb, orange ore, violet-blue quest object or chest). Herbs and ore require the profession. Nine looks, about 15 yards, one object at a time. |
| Built-in nodes | About 22,600 Classic nodes across 46 zones, merged with yours at first login. |
| Map layer | The addon places its own markers. |
| Arrival sound | Played on reaching a herb or ore. |
| Live node scan | **Currently not working** since Blizzard's November 2026 change to minimap dot access. Off by default, with a notice in settings. |

## All versions

* Marker styles: Hollow X, Hollow star, Ring, Bullseye, Crosshair, Dotted ring, Brackets, Diamond, Sparkle, Hex gem, Pin; size, opacity, glow and per-map visibility.
* Skins: Crimson, Ember, Bronze ledger, Midnight, Indigo slate, Parchment.
* Sounds for new nodes and finished routes.
* Gather Tally with optional timers.
* Optional node sharing between users (off by default).
* Lumberjacking (Retail).
* Dungeon Nav (Xperimental): Season 2 Mythic+ entrance waypoints, with Silvermoon portal routing for King's Rest, Temple of Sethraliss and Ruby Life Pools.

## Dependencies

| Addon | Role |
|---|---|
| [HereBeDragons](https://www.curseforge.com/wow/addons/herebedragons) | Needed for map and minimap markers on Retail, MoP Classic and Classic Era; unused on Forever; not bundled. Without it, recording, routing, arrow and button still work with approximate distances. |
| Shortest Path Forever | Optional walking paths. |
| TomTom | Optional arrow. |

## Commands

`/xxr` and `/xalmoras` are equivalent.

| Command | Action |
|---|---|
| `/xxr` | Toggle gathering markers |
| `/xxr route`, `route skip`, `route stop` | Start, skip a stop, end |
| `/xxr haul`, `haul on`, `haul off` | Gather Tally window and live tally |
| `/xxr go <place>` | Nearest place, e.g. `forge`, `stable`, `daggers`, `mining` (Forever) |
| `/xxr button`, `button reset` | Toggle or reset the floating button |
| `/xxr options` | Settings |
| `/xxr stats`, `cleanup` | Node count, duplicate merge |
| `/xxr dungeon` | Season 2 dungeon waypoint |
| `/xxr sound` | Play the addon's sounds |
| `/xxr scan`, `scan debug` | Live node scan (not working) |
| `/xxr maplayer` | Report the active map layer |
| `/xxr help` | Everything, including tuning commands |

Route start, stop, skip and live scan can be bound under Escape → Options → Key Bindings → AddOns.

## Settings pages

Open with `/xxr options`, the minimap button or the game's AddOns list.

| Page | Holds |
|---|---|
| General | Skin, minimap button, auto-advance distance, Lumberjacking (Retail), gathering tracking (Forever) |
| Floating Button | Button and size; Forever style, effect, Places button and Places compass |
| Waypoint | Arrow style and scale, route line, walking route, sounds |
| Map Markers | Style, size, opacity, glow, visibility, close-range hiding |
| Gather Tally | Live window, timers, dungeon button |
| Node Highlight | Forever: toggle, quest and chest glow, look, range |
| Live Nodes | Forever: scanner |
| Database | Stats, duplicate distance (5-50 yd), freshness (0-60 min), sharing, cleanup |
| Integrations | TomTom |

## Install from source

1. Clone or download the repository.
2. Copy the folder to `Interface\AddOns` under `_retail_`, `_forever_`, `_classic_` or `_classic_era_`.
3. The folder name must be `XalsXpeditedRoutes`.
4. Fully restart the game.

## Files

Load order lives in the `.toc` files.

| Area | Files |
|---|---|
| Core | `Bootstrap.lua`, `BrandStyle.lua`, `XalsSkins.lua`, `Xals3D.lua`, `WhatsNew.lua`, `Helpers.lua`, `Engine.lua` |
| Node data | `API.lua` (public import, used by Xal's Routes Data), `NodeLogger.lua`, `Sync.lua`, `ForeverNodeData.lua`, `ForeverImport.lua` |
| Guidance | `PathPlanner.lua`, `FamilyCompass.lua`, `Beacon.lua`, `RouteLine.lua`, `ShortestRoute.lua`, `TomTomBridge.lua`, `DungeonBeacon.lua`, `DungeonNav.lua` |
| Maps | `ForeverMapLayer.lua`, `MarkerRenderer.lua`, `Markers.lua` |
| Button | `QuickButton.lua`, `LetterButton.lua`, `RouteEffects.lua`, `TrackingRestore.lua` |
| Places | `PlacesData.lua`, `PlacesArrow.lua`, `Places.lua`, `PlacesComb.lua` |
| Misc | `Sounds.lua`, `SettingsPanel.lua`, `RunTracker.lua`, `MinimapButton.lua`, `NodeHighlight.lua`, `LiveScan.lua`, `ChatCommands.lua` |

`ArtSource` holds art sources and is excluded from the packaged addon.

## Credits and license

By **XalaMental**. GatherMate2, Gatherer and Routes inspired putting node tracking and route optimization together; no code, data or assets of theirs are included.

Bundled libraries: LibStub, CallbackHandler-1.0, LibDataBroker-1.1, LibDBIcon-1.0. HereBeDragons (by Nevcairiel) is not bundled.

All Rights Reserved. See [LICENSE.md](LICENSE.md), including the parts under their own terms (bundled fonts and libraries).
