# Xal's Xpedited Routes

An addon for people who gather. It remembers every herb, ore and lumber node you take, turns them into a loop you can follow, and on WoW: Forever it also walks you to the nearest forge, mailbox, vendor or trainer.

Works on **Retail**, **WoW: Forever**, **MoP Classic** and **Classic Era**.

* Download: [CurseForge](https://www.curseforge.com/wow/addons/xals-xpedited-routes)
* Questions and bug reports: [Discord](https://discord.gg/9SwrQDJeCe)

## From a node to a route

| Stage | What happens |
|---|---|
| Remember | Each node you gather goes into saved variables. Gathering it again moves it a little closer to where it really is. |
| Plan | Stops are put in nearest-first order, then smoothed with a 2-opt pass. Nodes close together share one stop, freshly taken ones can be skipped, and herbs, ore and lumber can be mixed. |
| Show | The rest of the route is drawn on the minimap and world map as a line, kept clear of the nodes so none is hidden. If [Shortest Path Forever](https://www.curseforge.com/wow/addons/shortest-path-forever) is installed it works out the walk, and our own arrow and line follow it. |
| Guide | A silver arrow points the way: Open arc, Needle or Ring. It moves on when you arrive; right-click skips a stop. TomTom can be given the same stop. |

## The floating button

Only characters with a gathering profession get one. It can be moved and scaled between 50% and 200%, and your nodes are recorded whether it is showing or not.

* **Forever:** a single letter (M, H or D) for what you are tracking. A left-click switches tracking, and a right-click opens route buttons, node counts and the Gather Tally. It floats with nothing behind it, with six effects: Orbiting pieces, Racing light, Spinning compass, Heartbeat glow, Twinkling sparks and Pulse rings.
* **Everything else:** one icon per gathering type; click an icon to add that type to your route or take it out.

## Places (Forever)

A tavern sign opens four piles of cards (Town, Shops, Training, Workshop). Point at a pile to fan it out, see how far the nearest one is, and click a card to be sent to the closest match on your continent that welcomes your faction.

* **Town:** inn, flight master, stable master, bank, auction house, mailbox
* **Workshop:** forge, anvil, cooking fire
* **Shopping:** repair, and a Vendors card for the nearest vendor of any kind, or general goods, food and drink (innkeepers count), reagents and ammo on their own
* **Training:** class trainer, weapon masters (only what your class can learn), pet trainer for hunters, and professions by rank: Apprentice 75, Journeyman 150, Expert 225, Artisan 300. A teacher of a higher rank also covers the lower ones. The top ranks of Cooking, First Aid and Fishing come from a book seller or a quest giver instead. When nobody on your continent fits, chat tells you where to go.

The Places compass is an arrow circling the Routes map, showing the distance and the destination, with a line or dotted path on both maps. Drag it where you want it, right-click to dismiss it, or switch it off to get the older waypoint behavior. The data covers 52 zones and was gathered from existing sources, so a report of a wrong spot is welcome.

### Places on its own

The Places files are shared between Routes and **Xal's Places**, a separate addon that is the same finder without the gathering part. With both installed there is still one tavern sign, run by Routes, and whichever addon carries the newer list of locations supplies it.

## More features

**Forever:**
* Tracking stays on: if herb or ore tracking drops off, it is turned back on and a small card says so (on by default). Dual rotates between herbs and ore every 2 to 30 seconds.
* Node Highlight lights up the node your Interact key picks: green for herbs, orange for ore, violet-blue for quest objects and chests. There are twelve looks and it reaches about 15 yards.
* Dungeon Nav lists the Forever dungeons your level has reached, with Alliance and Horde tabs, and points you to the door.
* Around 22,600 Classic herb and ore nodes across 46 zones are added at first login.
* Map markers come from the addon's own map layer, so no extra map addon is needed.

**Every version:**
* Fifteen marker styles: Hollow X, Hollow star, Ring, Bullseye, Crosshair, Dotted ring, Brackets, Diamond, Sparkle, Hex gem, Pin, Chevrons, Starburst, Swirl and Laurel.
* Sounds for a new node, for finishing a route and, on Forever, for reaching a node.
* A Gather Tally that floats over the world, with optional timers.
* Optional node sharing between players.
* Lumberjacking on Retail.
* Dungeon Nav on Retail (Xperimental): guidance to Season 2 Mythic+ entrances, going through the Silvermoon portals for King's Rest, Temple of Sethraliss and Ruby Life Pools.

## Commands

`/xxr` and `/xalmoras` do the same thing.

| Command | What it does |
|---|---|
| `/xxr` | Show or hide the markers |
| `/xxr route`, `route skip`, `route stop` | Run the route |
| `/xxr haul`, `haul on`, `haul off` | The Gather Tally |
| `/xxr go <place>` | Forever: `inn`, `stable`, `repair`, `vendor`, `food`, `reagents`, `ammo`, `general goods`, `pet`, `daggers`, `mining` and the rest |
| `/xxr button`, `button reset` | The floating button |
| `/xxr options` | The settings window |
| `/xxr stats`, `cleanup` | Count your nodes, merge duplicates |
| `/xxr dungeon` | Waypoint a dungeon |
| `/xxr sound` | Hear the sounds |
| `/xxr maplayer` | Which map layer is running |
| `/xxr help` | Every command |

Key bindings for the route are in the game's AddOns key bindings.

## Settings

Open them with `/xxr options`, the minimap button or the AddOns list. The pages are Home, General, Floating (Places is here too), Waypoint, Map Markers, Gather Tally, Node Highlight, Database and Integrations, with a search box at the top.

## What it needs

* [HereBeDragons](https://www.curseforge.com/wow/addons/herebedragons) for map markers on every version except Forever. It is not bundled, and without it distances are only approximate.
* Shortest Path Forever, TomTom and Xal's Places are optional.

## Installing from source

Put the `XalsXpeditedRoutes` folder in `Interface\AddOns` under `_retail_`, `_forever_`, `_classic_` or `_classic_era_`, then restart the game.

## Files

| Area | Files |
|---|---|
| Core | `Bootstrap.lua`, `BrandStyle.lua`, `XalsSkins.lua`, `Xals3D.lua`, `MenuArt.lua`, `WhatsNew.lua`, `Helpers.lua`, `Engine.lua` |
| Node data | `API.lua`, `NodeLogger.lua`, `Sync.lua`, `ForeverNodeData.lua`, `ForeverImport.lua` |
| Guidance | `PathPlanner.lua`, `FamilyCompass.lua`, `Beacon.lua`, `RouteLine.lua`, `ShortestRoute.lua`, `TomTomBridge.lua`, `DungeonBeacon.lua`, `DungeonNav.lua` |
| Map | `ForeverMapLayer.lua`, `MarkerRenderer.lua`, `Markers.lua` |
| Button | `QuickButton.lua`, `LetterButton.lua`, `RouteEffects.lua`, `TrackingRestore.lua` |
| Places | `PlacesHost.lua`, `PlacesData.lua`, `PlacesArrow.lua`, `Places.lua`, `PlacesComb.lua` |
| Everything else | `Sounds.lua`, `SettingsPanel.lua`, `RunTracker.lua`, `MinimapButton.lua`, `NodeHighlight.lua`, `LiveScan.lua`, `ChatCommands.lua` |

The load order is in the `.toc` files. The Places files (except `PlacesHost.lua`) are shared with Xal's Places. `ArtSource` is left out of the packaged addon.

## Credits and license

Made by **XalaMental**. GatherMate2, Gatherer and Routes inspired the idea of putting node tracking and routing together; none of their code, data or assets is used. The addon includes LibStub, CallbackHandler-1.0, LibDataBroker-1.1 and LibDBIcon-1.0. HereBeDragons, by Nevcairiel, is not included.

Some of the artwork in this addon was made with the help of AI tools.

All Rights Reserved: see [LICENSE.md](LICENSE.md), which also lists the parts under their own terms (the bundled fonts and libraries).
