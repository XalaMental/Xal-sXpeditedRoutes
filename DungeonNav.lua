-- DungeonNav.lua
-- Xal's Xpedited Routes
--
-- Xperimental (WIP): sets a navigation waypoint to a dungeon's entrance - every dungeon
-- on WoW: Forever, and the Mythic+ pool on Retail.
-- Where the entrance has been *discovered*, it reads the game's own dungeon-entrance
-- data, so those coordinates are always exactly right. A small hand-kept table is
-- the fallback for entrances you haven't visited yet - and it is deliberately left
-- empty until each coordinate is verified in-game, because a wrong waypoint is worse
-- than none. Waypoints use Blizzard's built-in super-tracked map pin (the on-screen
-- distance indicator), and mirror to TomTom if that sync option is on.
--
-- Forever and Retail only. Everything that may be missing on a client is guarded and
-- pcall-wrapped, so it can never error on load. The addon's own arrow (DungeonBeacon.lua)
-- does the pointing; the game's map pin is set as well where the client has one.
local addonName, addonTable = ...
local DungeonNav = addonTable.DungeonNav

-- Midnight Season 2 (patch 12.1) Mythic+ pool. `name` is matched against the live
-- dungeon-entrance data the game returns for discovered instances. uiMapID/x/y are
-- an optional fallback for undiscovered entrances - filled in only once verified.
-- Coords are normalized (0-1) map positions. Every uiMapID + coordinate below is
-- taken straight from Wowhead's own "/way #mapID x y" entrance data (authoritative).
-- The live discovered-entrance data still overrides these when available, and
-- "/xxr dungeon set" can pin any of them exactly in-game.
DungeonNav.SEASON2 = {
    { name = "Altar of Fangs",       uiMapID = 2509, x = 0.472, y = 0.676 }, -- The Coiled Isle (12.1)
    { name = "Murder Row",           uiMapID = 2393, x = 0.562, y = 0.611 }, -- Silvermoon City
    { name = "Den of Nalorakk",      uiMapID = 2437, x = 0.314, y = 0.839 }, -- Zul'Aman
    { name = "The Blinding Vale",    uiMapID = 2576, x = 0.278, y = 0.779 }, -- Harandar
    { name = "Voidscar Arena",       uiMapID = 2444, x = 0.536, y = 0.344 }, -- Voidstorm
    { name = "Ruby Life Pools",      uiMapID = 2022, x = 0.600, y = 0.758,
      portal = { uiMapID = 2266, x = 0.761, y = 0.616 } }, -- The Waking Shores / Millennia's Threshold
    { name = "Temple of Sethraliss", uiMapID = 864,  x = 0.519, y = 0.267,
      portal = { uiMapID = 2266, x = 0.701, y = 0.714 } }, -- Vol'dun / Millennia's Threshold
    { name = "King's Rest",          uiMapID = 862,  x = 0.376, y = 0.394,
      portal = { uiMapID = 2266, x = 0.733, y = 0.480 } }, -- Zuldazar / Millennia's Threshold
}

-- The instanced portal room in Silvermoon City ("Millennia's Threshold"), reached via
-- the Timeways portal, and the portal's own position in Silvermoon. Dungeons above
-- with a `.portal` field can be reached this way as an alternative to the real
-- open-world entrance: /xxr dungeon <name> points at the Silvermoon hub portal first,
-- then auto-switches to that dungeon's specific portal once you actually step inside
-- Millennia's Threshold (uiMapID 2266, confirmed via /run print(C_Map.GetBestMapForUnit).
DungeonNav.THRESHOLD_MAP_ID = 2266
DungeonNav.TIMEWAYS_HUB = { uiMapID = 2393, x = 0.421, y = 0.582 } -- Silvermoon City

-- The dungeon (by SEASON2 entry) we're waiting to auto-point at once the player steps
-- into Millennia's Threshold. Cleared once consumed or overwritten by a new /xxr
-- dungeon command.
DungeonNav.pendingPortalTarget = nil

-- The waypoint we most recently set. While there is one, the gathering route leaves
-- TomTom's single arrow alone (TomTomBridge.lua). Cleared on arrival or cancel.
DungeonNav.activeTarget = nil

local FOREVER_CLIENT = WOW_PROJECT_CAMELOT ~= nil and WOW_PROJECT_ID == WOW_PROJECT_CAMELOT

-- WoW: Forever, lowest level first. mapID is the zone holding the door; side is who holds
-- that zone ("a", "h", or nil when contested). The older dungeons give the door as the
-- instance's corpse point from the client's Map table (continent, north, west). Forever's
-- new ones have no such point, so theirs are map percentages (x, y) from published guides.
DungeonNav.FOREVER = {
    { name = "Ragefire Chasm",            levels = "13-18", mapID = 1454, side = "h", continent = 1, north = 1816.76,   west = -4423.37 },
    { name = "The Hall of Thanes",        levels = "13-18", mapID = 1455, side = "a", x = 27.8, y = 47.9 },
    { name = "Ruins of Lordaeron",        levels = "15-20", mapID = 1458, zoneID = 1420, side = "h", x = 72.4, y = 11.6 },
    { name = "Wailing Caverns",           levels = "15-24", mapID = 1413, side = "h", continent = 1, north = -751.13,   west = -2209.24 },
    { name = "Deadmines",                 levels = "17-26", mapID = 1436, side = "a", continent = 0, north = -11207.80, west = 1681.15 },
    { name = "Shadowfang Keep",           levels = "20-30", mapID = 1421, side = "h", continent = 0, north = -230.99,   west = 1571.57 },
    { name = "Blackfathom Deeps",         levels = "24-32", mapID = 1440, continent = 1, north = 4249.12,  west = 748.39 },
    { name = "Stormwind Stockade",        levels = "24-32", mapID = 1453, side = "a", continent = 0, north = -8762.38,  west = 848.01 },
    { name = "Excavation Site: Wetlands", levels = "26-31", mapID = 1437, x = 47.9, y = 56.5 },
    { name = "City of Dalaran",           levels = "28-33", mapID = 1416, x = 8.8, y = 59.6 },
    { name = "Razorfen Kraul",            levels = "29-38", mapID = 1413, side = "h", continent = 1, north = -4459.45,  west = -1660.21 },
    { name = "Gnomeregan",                levels = "29-38", mapID = 1426, side = "a", continent = 0, north = -5162.66,  west = 931.60 },
    { name = "Scarlet Monastery",         levels = "30-38", mapID = 1420, side = "h", continent = 0, north = 2892.24,   west = -811.26 },
    { name = "The Drowned City",          levels = "35-40", mapID = 1434, x = 21.4, y = 27.9 },
    { name = "Razorfen Downs",            levels = "37-46", mapID = 1413, side = "h", continent = 1, north = -4662.88,  west = -2535.87 },
    { name = "Krol'dok Stronghold",       levels = "40-45", mapID = 2548, x = 37.5, y = 37.4 },
    { name = "Uldaman",                   levels = "41-51", mapID = 1418, continent = 0, north = -6060.18, west = -2955.00 },
    { name = "Zul'Farrak",                levels = "44-54", mapID = 1446, continent = 1, north = -6790.58, west = -2891.28 },
    { name = "Maraudon",                  levels = "46-55", mapID = 1443, continent = 1, north = -1432.70, west = 2924.98 },
    { name = "Alcaz Prison",              levels = "48-53", mapID = 1445, x = 75.4, y = 13.9 },
    { name = "Sunken Temple",             levels = "50-60", mapID = 1435, continent = 0, north = -10170.10, west = -3995.97 },
    { name = "Blackrock Depths",          levels = "52-60", mapID = 1427, continent = 0, north = -7178.09, west = -928.64 },
    { name = "Dire Maul",                 levels = "54-60", mapID = 1444, continent = 1, north = -3908.03, west = 1130.00 },
    { name = "Blackrock Spire",           levels = "55-60", mapID = 1428, continent = 0, north = -7522.53, west = -1233.04 },
    { name = "Blackmaw Hold",             levels = "55-60", mapID = 1447, x = 38.7, y = 33.4 },
    { name = "The Shaper's Terrace",      levels = "58-60", mapID = 1449, x = 48.1, y = 6.1 },
    { name = "Scholomance",               levels = "58-60", mapID = 1422, continent = 0, north = 1274.78,  west = -2552.56 },
    { name = "Stratholme",                levels = "58-60", mapID = 1423, continent = 0, north = 3392.32,  west = -3378.48 },
}

function DungeonNav:IsForever()
    return FOREVER_CLIENT
end

function DungeonNav:Available()
    return (FOREVER_CLIENT or (C_Map and C_Map.SetUserWaypoint)) and true or false
end

-- the dungeons this client offers
function DungeonNav:List()
    return FOREVER_CLIENT and self.FOREVER or self.SEASON2
end

local function HasWaypointAPI()
    return C_Map and C_Map.SetUserWaypoint and CreateVector2D
end

local function HasEntranceAPI()
    return C_EncounterJournal and C_EncounterJournal.GetDungeonEntrancesForMap
        and C_Map and C_Map.GetMapInfo
end

-- Returns name -> {uiMapID, x, y} for every discovered dungeon/raid entrance on the
-- player's current continent. Fully guarded; returns an empty table on any client
-- that lacks the APIs, or if anything unexpected comes back.
local function CollectDiscoveredEntrances()
    local found = {}
    if not HasEntranceAPI() then return found end

    local ok = pcall(function()
        local here = C_Map.GetBestMapForUnit("player")
        if not here then return end

        -- Walk up to the continent (mapType 2), then scan it and its descendants.
        local continent = here
        local info = C_Map.GetMapInfo(here)
        while info and info.parentMapID and info.parentMapID > 0
            and info.mapType and info.mapType > 2 do
            continent = info.parentMapID
            info = C_Map.GetMapInfo(continent)
        end

        local maps = { continent, here }
        local children = C_Map.GetMapChildrenInfo(continent, nil, true)
        if children then
            for _, child in ipairs(children) do
                if child.mapID then maps[#maps + 1] = child.mapID end
            end
        end

        for _, mapID in ipairs(maps) do
            local entrances = C_EncounterJournal.GetDungeonEntrancesForMap(mapID)
            if entrances then
                for _, e in ipairs(entrances) do
                    if e.name and e.position and not found[e.name] then
                        local x, y = e.position:GetXY()
                        if x and y then
                            found[e.name] = { uiMapID = mapID, x = x, y = y }
                        end
                    end
                end
            end
        end
    end)
    if not ok then return {} end
    return found
end

-- Best available location for a Season 2 dungeon: the live discovered-entrance data
-- first (always accurate), then the verified fallback coords, else nil.
-- Resolves a zone's live uiMapID from its (localized enUS) name by scanning the
-- player's world-map tree. Cached on success; failures aren't cached, so it retries
-- once the player is somewhere the zone is in scope. No hardcoded ID = never wrong.
local mapIDCache = {}
local function ResolveMapIDByName(zoneName)
    if mapIDCache[zoneName] then return mapIDCache[zoneName] end
    if not (C_Map and C_Map.GetMapInfo and C_Map.GetMapChildrenInfo and C_Map.GetBestMapForUnit) then
        return nil
    end
    local result
    pcall(function()
        local top = C_Map.GetBestMapForUnit("player")
        if not top then return end
        local info = C_Map.GetMapInfo(top)
        while info and info.parentMapID and info.parentMapID > 0 and info.mapType and info.mapType > 1 do
            top = info.parentMapID
            info = C_Map.GetMapInfo(top)
        end
        local kids = C_Map.GetMapChildrenInfo(top, nil, true)
        if kids then
            for _, k in ipairs(kids) do
                if k.name == zoneName and k.mapID then result = k.mapID; return end
            end
        end
    end)
    if result then mapIDCache[zoneName] = result end
    return result
end

local function LocationFor(dungeon, discovered)
    if discovered[dungeon.name] then return discovered[dungeon.name] end
    if XalsXRDB and XalsXRDB.dungeonCoords and XalsXRDB.dungeonCoords[dungeon.name] then
        return XalsXRDB.dungeonCoords[dungeon.name]
    end
    if dungeon.continent then
        local _, position = C_Map.GetMapPosFromWorldPos(dungeon.continent,
            CreateVector2D(dungeon.north, dungeon.west), dungeon.mapID)
        if not position then return nil end
        local x, y = position:GetXY()
        return { uiMapID = dungeon.mapID, x = x, y = y }
    end
    if dungeon.mapID then
        return { uiMapID = dungeon.mapID, x = dungeon.x / 100, y = dungeon.y / 100 }
    end
    if dungeon.uiMapID and dungeon.x and dungeon.y then
        return { uiMapID = dungeon.uiMapID, x = dungeon.x, y = dungeon.y }
    end
    if dungeon.zone and dungeon.x and dungeon.y then
        local mid = ResolveMapIDByName(dungeon.zone)
        if mid then return { uiMapID = mid, x = dungeon.x, y = dungeon.y } end
    end
    return nil
end

-- Sets the native super-tracked waypoint (Blizzard map pin + on-screen distance),
-- and mirrors to TomTom when the sync option is enabled. `silent` skips the chat
-- line and the activeTarget bookkeeping - used when OnZoneChanged reasserts an
-- already-active target rather than setting a genuinely new one.
function DungeonNav:SetWaypoint(uiMapID, x, y, label, silent)
    if not self:Available() then
        print("|cffff9900Xal's XR:|r Dungeon waypoints aren't available on this client.")
        return false
    end
    -- The game's own pin as well, where the client has one. Not with Shortest Path
    -- installed: it takes a new pin as a journey of its own.
    if HasWaypointAPI() and not _G.ShortestPathForever then
        pcall(function()
            C_Map.SetUserWaypoint({ uiMapID = uiMapID, position = CreateVector2D(x, y) })
            if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
                C_SuperTrack.SetSuperTrackedUserWaypoint(true)
            end
        end)
    end
    -- TomTom gets the spot too when its sync is on. Our own arrow shows either way.
    if XalsXRDB and XalsXRDB.tomtomSyncEnabled and TomTom and TomTom.AddWaypoint then
        self:RemoveTomTom() -- only the newest of ours is ever left
        pcall(function()
            self.tomtomUID = TomTom:AddWaypoint(uiMapID, x, y,
                {
                    title = label, persistent = false, minimap = true, world = true, silent = true, crazy = true,
                    -- Explicit, small overrides - without these, TomTom falls
                    -- back to the player's own saved profile values for both,
                    -- which are tuned for gathering-route stops (a cluster of
                    -- nodes, fine to clear/arrive from further out) and were
                    -- clearing the ENTIRE waypoint - pin and arrow both -
                    -- well before actually reaching a precise dungeon portal.
                    -- cleardistance is the real culprit for "it just
                    -- disappeared" (confirmed against TomTom's real source,
                    -- TomTom_Config.lua) - it deletes the waypoint outright,
                    -- unlike arrivaldistance which only flips the arrow to
                    -- its "arrived" state.
                    cleardistance = 10,
                    arrivaldistance = 10,
                })
        end)
    end
    -- Own dedicated arrow (DungeonBeacon.lua) - fully independent from the
    -- gathering route's Beacon, so the two can never fight over one shared
    -- frame again. Clears itself (and DungeonNav.activeTarget) on arrival.
    if addonTable.DungeonBeacon and addonTable.DungeonBeacon.Show then
        addonTable.DungeonBeacon:Show(uiMapID, x, y, label)
    end
    if not silent then
        self.activeTarget = { uiMapID = uiMapID, x = x, y = y, label = label }
        print(string.format("|cff00ccffXal's XR:|r Waypoint set to |cff00ff00%s|r.", label or "the dungeon"))
    end
    return true
end

function DungeonNav:RemoveTomTom()
    local uid = self.tomtomUID
    self.tomtomUID = nil
    if uid and TomTom and TomTom.RemoveWaypoint then pcall(TomTom.RemoveWaypoint, TomTom, uid) end
end

-- the game's own map pin, the one a Ctrl-click on the map removes
local function ClearPin()
    if not (C_Map and C_Map.ClearUserWaypoint) then return end
    pcall(C_Map.ClearUserWaypoint)
    if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
        pcall(C_SuperTrack.SetSuperTrackedUserWaypoint, false)
    end
end

-- is the map pin sitting on this spot?
local function PinIsAt(target)
    if not (target and C_Map.GetUserWaypoint) then return false end
    local ok, there = pcall(function()
        local pin = C_Map.GetUserWaypoint()
        if not pin or pin.uiMapID ~= target.uiMapID then return false end
        local x, y = pin.position:GetXY()
        return math.abs(x - target.x) < 0.005 and math.abs(y - target.y) < 0.005
    end)
    return ok and there
end

-- Takes the whole waypoint away: our arrow, the map pin and TomTom's. A right-click on the
-- arrow (cancel) removes whatever pin is on the map; arriving removes only a pin on the
-- spot, so a pin you placed somewhere else stays.
function DungeonNav:ClearWaypoint(target, cancel)
    target = target or self.activeTarget
    self.activeTarget, self.pendingPortalTarget = nil, nil
    self:RemoveTomTom()
    if cancel or PinIsAt(target) then ClearPin() end
    -- the arrow may have been pointing at a Places spot
    local places = addonTable.Places
    if cancel and places and places.ClearTarget then places:ClearTarget() end
    if addonTable.DungeonBeacon.Clear then addonTable.DungeonBeacon:Clear() end
end

local function Slug(name)
    return name:lower():gsub("%s", "")
end

-- Backs "/xxr dungeon [name]". No name lists the pool + availability; a name (loose,
-- space-insensitive, partial ok) sets the waypoint.
function DungeonNav:Command(arg)
    if not self:Available() then
        print("|cffff9900Xal's XR:|r Dungeon navigation isn't available on this client.")
        return
    end
    arg = (arg or ""):gsub("^%s+", ""):gsub("%s+$", "")

    -- Capture mode: stand at a dungeon entrance and "/xxr dungeon set <name>" to
    -- record its exact map + position, so it waypoints for you from then on.
    local setName = arg:match("^set%s+(.+)$")
    if setName then
        self:CaptureHere(setName)
        return
    end

    local discovered = CollectDiscoveredEntrances()

    if arg == "" then
        print("|cff00ccffXal's Xpedited Routes - Dungeon nav |cff888888(Xperimental)|r|cff00ccff:|r")
        for _, d in ipairs(self:List()) do
            local ready = LocationFor(d, discovered) ~= nil
            print(string.format("  |cff00ff00/xxr dungeon %s|r - %s|r",
                Slug(d.name), ready and "|cff00ff00ready|r" or "|cff888888not set - visit it, or use 'set'|r"))
        end
        print("|cff888888Tip: stand at an entrance and |r|cff00ff00/xxr dungeon set <name>|r|cff888888 to record it exactly.|r")
        return
    end

    local want = arg:lower():gsub("%s", "")
    -- a whole name first, so a short one can't be swallowed by a longer one
    local matches = {}
    for _, d in ipairs(self:List()) do
        local slug = Slug(d.name)
        if slug == want then
            table.insert(matches, 1, d)
        elseif slug:find(want, 1, true) or d.name:lower():find(want, 1, true) then
            matches[#matches + 1] = d
        end
    end
    local d = matches[1]
    if d then
        if d.portal then
            local here = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
            if here == self.THRESHOLD_MAP_ID then
                self.pendingPortalTarget = nil
                self:SetWaypoint(d.portal.uiMapID, d.portal.x, d.portal.y, d.name .. " Portal")
            else
                self.pendingPortalTarget = d
                self:SetWaypoint(self.TIMEWAYS_HUB.uiMapID, self.TIMEWAYS_HUB.x, self.TIMEWAYS_HUB.y,
                    "Timeways Portal (" .. d.name .. ")")
            end
            return
        end
        local loc = LocationFor(d, discovered)
        if loc then
            self:SetWaypoint(loc.uiMapID, loc.x, loc.y, d.name)
        else
            print(string.format("|cffff9900Xal's XR:|r No entrance data for %s yet - visit it once in-game and it'll work from then on.", d.name))
        end
        return
    end
    print("|cffff9900Xal's XR:|r Unknown dungeon. Type |cff00ff00/xxr dungeon|r for the list.")
end

-- Called on zone change (see Engine.lua). If we sent the player to the Timeways hub
-- for a specific dungeon and they've now actually stepped into Millennia's Threshold,
-- swap the waypoint to that dungeon's own portal so the last stretch is covered too.
function DungeonNav:OnZoneChanged()
    if not (C_Map and C_Map.GetBestMapForUnit) then return end
    local here = C_Map.GetBestMapForUnit("player")

    if self.pendingPortalTarget and here == self.THRESHOLD_MAP_ID then
        local d = self.pendingPortalTarget
        self.pendingPortalTarget = nil
        self:SetWaypoint(d.portal.uiMapID, d.portal.x, d.portal.y, d.name .. " Portal")
        return
    end
    -- Nothing else is set again here. Our arrow stays up across zones by itself, and
    -- putting the pin or TomTom's waypoint back would undo a cancel.
end

-- Records the player's current map + position as a dungeon's entrance (persisted in
-- saved variables), so undiscovered dungeons can be set exactly by standing at the
-- door - no guessed coordinates, and it survives to every character on the account.
function DungeonNav:CaptureHere(name)
    local mapID = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    local pos = mapID and C_Map.GetPlayerMapPosition and C_Map.GetPlayerMapPosition(mapID, "player")
    if not mapID or not pos then
        print("|cffff9900Xal's XR:|r Couldn't read your position - stand out in the open zone (not inside the instance) and try again.")
        return
    end
    local x, y = pos:GetXY()
    if not x or not y then
        print("|cffff9900Xal's XR:|r Couldn't read your position - try again.")
        return
    end
    local want = name:lower():gsub("%s", "")
    local canonical = name
    for _, d in ipairs(self:List()) do
        local slug = Slug(d.name)
        if slug == want or slug:find(want, 1, true) or d.name:lower():find(want, 1, true) then
            canonical = d.name
            break
        end
    end
    XalsXRDB.dungeonCoords = XalsXRDB.dungeonCoords or {}
    XalsXRDB.dungeonCoords[canonical] = { uiMapID = mapID, x = x, y = y }
    print(string.format("|cff00ccffXal's XR:|r Saved |cff00ff00%s|r at map %d (%.1f, %.1f) - it'll waypoint from now on.",
        canonical, mapID, x * 100, y * 100))
end

function DungeonNav:Init()
    -- Command-driven for now; nothing to wire up at startup.
end
