-- Places.lua
-- SHARED between Xal's Xpedited Routes and Xal's Places. MASTER COPY:
-- D:\WoW_Addons\Dev\Assets\Places\ - edit it there, then run sync.ps1. Anything that
-- differs between the two addons comes from each one's PlacesHost.lua.
--
-- "Go to the nearest ..." for places you keep needing: forge, anvil, cooking fire, mailbox, stable master,
-- innkeeper, flight master, bank, auction house, repair vendor, other vendors, pet trainer, weapon master, your class trainer and the
-- profession trainers. A tavern sign of its own opens piles of cards (PlacesComb.lua); picking a place points
-- your arrow at the nearest one in the zone you're standing in, the same way the Xperimental
-- dungeon waypoint does (Blizzard's map pin when the client has it, TomTom when its sync is
-- on, otherwise our own arrow).
--
-- Every place is a position in PlacesData.lua (zone, x, y, faction side, name). They are
-- facts only and NOT yet verified in the client. The nearest one anywhere on your continent
-- is found (not just in your zone), and a place that belongs to the other faction is skipped.
--
-- All settings live in one saved table, the host's db().places:
--   hide = true        the button is hidden
--   pos = {point,x,y}  where the button sits
--   off = { [key]=true }  categories switched off (everything is on by default)
local addonName, addonTable = ...
local Places = {}
addonTable.Places = Places

local Helpers = addonTable.Helpers
local Engine = addonTable.Engine
local Host = addonTable.PlacesHost

-- WoW: Forever only: the position data covers Classic zones, and the rest of this module
-- (the button, its settings, /xxr go) stays off everywhere else.
Places.supported = WOW_PROJECT_CAMELOT ~= nil and WOW_PROJECT_ID == WOW_PROJECT_CAMELOT

-- The categories, in menu order. kind is the key in PlacesData.lua ("class" and "prof" are
-- worked out from your class / the chosen profession).
Places.CATEGORIES = {
    { key = "forge",   label = "Forge",             kind = "forge" },
    { key = "anvil",   label = "Anvil",             kind = "anvil" },
    { key = "fire",    label = "Cooking fire",      kind = "fire" },
    { key = "mailbox", label = "Mailbox",           kind = "mailbox" },
    { key = "inn",     label = "Innkeeper",         kind = "inn" },
    { key = "flight",  label = "Flight master",     kind = "flight" },
    { key = "bank",    label = "Bank",              kind = "bank" },
    { key = "auction", label = "Auction house",     kind = "auction" },
    { key = "repair",  label = "Repair vendor",     kind = "repair" },
    { key = "vendor",  label = "Vendors" },
    { key = "pet",     label = "Pet trainer",       kind = "pet" },
    { key = "stable",  label = "Stable master",     kind = "stable" },
    { key = "weapon",  label = "Weapon master" },
    { key = "class",   label = "Class trainer" },
    { key = "prof",    label = "Profession trainer" },
}

Places.PROFESSIONS = {
    "Alchemy", "Blacksmithing", "Cooking", "Enchanting", "Engineering", "First Aid",
    "Fishing", "Herbalism", "Leatherworking", "Mining", "Skinning", "Tailoring",
}

-- The profession ranks, in order, with the skill each one takes you to. Cooking, First Aid
-- and Fishing learn the two upper ranks from a book seller and a quest giver.
Places.RANKS = {
    { name = "Apprentice", cap = 75 },
    { name = "Journeyman", cap = 150 },
    { name = "Expert",     cap = 225, secondary = "Book" },
    { name = "Artisan",    cap = 300, secondary = "Quest" },
}

Places.SECONDARY = { Cooking = true, ["First Aid"] = true, Fishing = true }

-- "Book" or "Quest" when that rank of a profession isn't taught by a trainer, else nil.
function Places:RankSource(profession, rank)
    return self.SECONDARY[profession] and self.RANKS[rank].secondary or nil
end

-- The weapon skills the weapon masters teach (each master teaches a different set, so you pick
-- the skill and get the nearest master who teaches it). key is the end of the PlacesData kind
-- ("weapon_<key>"); words are extra names /xxr go understands.
Places.WEAPONS = {
    { key = "Bows",      label = "Bows",              words = { "bows", "bow" } },
    { key = "Crossbows", label = "Crossbows",         words = { "crossbows", "crossbow" } },
    { key = "Daggers",   label = "Daggers",           words = { "daggers", "dagger" } },
    { key = "Fist",      label = "Fist Weapons",      words = { "fistweapons", "fist" } },
    { key = "Guns",      label = "Guns",              words = { "guns", "gun" } },
    { key = "Axes1H",    label = "One-Handed Axes",   words = { "onehandedaxes", "1haxes", "1haxe" } },
    { key = "Maces1H",   label = "One-Handed Maces",  words = { "onehandedmaces", "1hmaces", "1hmace" } },
    { key = "Swords1H",  label = "One-Handed Swords", words = { "onehandedswords", "1hswords", "1hsword" } },
    { key = "Polearms",  label = "Polearms",          words = { "polearms", "polearm" } },
    { key = "Staves",    label = "Staves",            words = { "staves", "staff" } },
    { key = "Thrown",    label = "Thrown",            words = { "thrown" } },
    { key = "Axes2H",    label = "Two-Handed Axes",   words = { "twohandedaxes", "2haxes", "2haxe" } },
    { key = "Maces2H",   label = "Two-Handed Maces",  words = { "twohandedmaces", "2hmaces", "2hmace" } },
    { key = "Swords2H",  label = "Two-Handed Swords", words = { "twohandedswords", "2hswords", "2hsword" } },
}

-- The vendors behind the Vendors choice. key is the end of the PlacesData kind
-- ("vendor_<key>"); words are the names /xxr go understands.
Places.VENDORS = {
    -- the nearest of any of the four kinds below, for when you only want somewhere to sell
    { key = "any",     label = "Vendor",                words = { "any", "anyvendor", "nearest", "nearestvendor", "sell" },
      kinds = { "vendor_general", "vendor_food", "vendor_reagent", "vendor_ammo" } },
    { key = "general", label = "General goods vendor",  words = { "general", "goods", "generalgoods" } },
    { key = "food",    label = "Food and drink vendor", words = { "food", "drink", "water", "foodanddrink" } },
    { key = "reagent", label = "Reagent vendor",        words = { "reagent", "reagents" } },
    { key = "ammo",    label = "Ammo vendor",           words = { "ammo", "ammunition", "arrows", "bullets" } },
}

-- The vendor a typed word names (for example "reagents" or "food and drink"), or nil.
local function VendorByWord(text)
    local word = (text or ""):lower():gsub("[%s%-]+", ""):gsub("vendors?$", "")
    for _, v in ipairs(Places.VENDORS) do
        for _, alias in ipairs(v.words) do
            if alias == word then return v end
        end
    end
    return nil
end

-- Words the /xxr go command understands, mapped to a category key.
local WORDS = {
    forge = "forge", smelt = "forge", smelting = "forge", anvil = "anvil",
    fire = "fire", cooking = "fire", campfire = "fire",
    mailbox = "mailbox", mail = "mailbox", post = "mailbox",
    inn = "inn", innkeeper = "inn", inkeeper = "inn",
    flight = "flight", flightmaster = "flight", taxi = "flight",
    bank = "bank", banker = "bank",
    auction = "auction", ah = "auction", auctioneer = "auction",
    repair = "repair", class = "class", trainer = "class",
    stable = "stable", stables = "stable", stablemaster = "stable",
    vendor = "vendor", vendors = "vendor", pet = "pet", pets = "pet", pettrainer = "pet",
    weapon = "weapon", weapons = "weapon", weaponmaster = "weapon", weaponmasters = "weapon", weaponskill = "weapon",
}

local function Squash(text)
    return (text or ""):lower():gsub("[%s%-]+", "")
end

-- The weapon skill a typed word names (for example "daggers" or "two-handed swords"), or nil.
local function WeaponByWord(text)
    local word = Squash(text)
    for _, w in ipairs(Places.WEAPONS) do
        if Squash(w.label) == word then return w end
        for _, alias in ipairs(w.words) do
            if alias == word then return w end
        end
    end
    return nil
end

local function Say(text)
    print("|cff00ccff" .. Host.chat .. ":|r " .. text)
end

--------------------------------------------------------------------------------
-- Settings (one table, defaults not stored until something changes)
--------------------------------------------------------------------------------
local function Saved()
    local db = Host.db()
    if not db then return nil end
    db.places = type(db.places) == "table" and db.places or {}
    return db.places
end

function Places:IsEnabled(key)
    local s = Saved()
    return not (s and s.off and s.off[key])
end

function Places:SetEnabled(key, on)
    local s = Saved()
    if not s then return end
    s.off = s.off or {}
    s.off[key] = (not on) or nil
    if self.Redraw then self:Redraw() end
end

function Places:ButtonShown()
    local s = Saved()
    return not (s and s.hide)
end

function Places:SetButtonShown(on)
    local s = Saved()
    if not s then return end
    s.hide = (not on) or nil
    if self.button then
        self.button:SetShown(on and true or false) -- the cards go with it
    elseif on then
        self:Init()
    end
end

--------------------------------------------------------------------------------
-- Finding the nearest place
--------------------------------------------------------------------------------
local function ZoneName(mapID)
    local ok, info = pcall(C_Map.GetMapInfo, mapID)
    if ok and type(info) == "table" and type(info.name) == "string" then return info.name end
    return "this zone"
end

local function MySide()
    local faction = UnitFactionGroup and UnitFactionGroup("player")
    if faction == "Alliance" then return "A" end
    if faction == "Horde" then return "H" end
    return nil
end

-- A point on a zone map as a point on the world (continent id, x, y in yards), through
-- Blizzard's own conversion. Nil when the client can't give it.
local function WorldPoint(mapID, x, y)
    if not (C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D) then return nil end
    local ok, continent, pos = pcall(C_Map.GetWorldPosFromMapPos, mapID, CreateVector2D(x, y))
    if not ok or not continent or not pos then return nil end
    local wx, wy = pos:GetXY()
    if not wx or not wy then return nil end
    return continent, wx, wy
end

-- mapID, x, y (0-1), yards, name of the nearest spot of `kind` ANYWHERE on the player's
-- continent (a town you pass through may not have one); or nil plus a short reason.
-- If the client can't turn map points into world points it falls back to the current zone.
-- want, when given, is a test a spot also has to pass.
-- skip, when given, is a set of spot keys (see SpotKey) that don't count: the ones already
-- visited by "next". A sixth result is the key of the spot found.
local function SpotKey(map, spot)
    return tostring(map) .. ":" .. tostring(spot[1]) .. ":" .. tostring(spot[2])
end

function Places:Nearest(kind, want, skip)
    if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition) then
        return nil, "this game version can't give your map position"
    end
    local mapID = C_Map.GetBestMapForUnit("player")
    if not mapID then return nil, "your position isn't known right now" end
    local position = C_Map.GetPlayerMapPosition(mapID, "player")
    if not position then return nil, "your position isn't known here" end
    local px, py = position:GetXY()
    if not px or not py or (px == 0 and py == 0) then return nil, "your position isn't known here" end
    if not addonTable.PLACES then return nil, "no place data loaded" end

    local side = MySide()
    local function Allowed(spot, map)
        if skip and skip[SpotKey(map, spot)] then return false end
        if want and not want(spot) then return false end
        return spot[3] == "N" or not side or spot[3] == side
    end

    -- kind may also be a list of kinds (the nearest of any of them)
    local kinds = type(kind) == "table" and kind or { kind }
    local playerContinent, pwx, pwy = WorldPoint(mapID, px, py)
    local best, bestYards, bestMap

    if playerContinent then
        for zoneMap, zone in pairs(addonTable.PLACES) do
            for _, oneKind in ipairs(kinds) do
                local spots = zone[oneKind]
                if spots then
                    for _, spot in ipairs(spots) do
                        if Allowed(spot, zoneMap) then
                            -- the world point of a spot never changes: worked out once and kept on the spot
                            if spot.wc == nil then
                                local c, wx, wy = WorldPoint(zoneMap, spot[1] / 100, spot[2] / 100)
                                spot.wc, spot.wx, spot.wy = c or false, wx, wy
                            end
                            if spot.wc == playerContinent then
                                local dx, dy = spot.wx - pwx, spot.wy - pwy
                                local yards = math.sqrt(dx * dx + dy * dy)
                                if not bestYards or yards < bestYards then
                                    best, bestYards, bestMap = spot, yards, zoneMap
                                end
                            end
                        end
                    end
                end
            end
        end
    else
        -- no world conversion on this client: only the zone you are in
        local zone = addonTable.PLACES[mapID]
        for _, oneKind in ipairs(kinds) do
            for _, spot in ipairs(zone and zone[oneKind] or {}) do
                if Allowed(spot, mapID) then
                    local yards = Helpers.NodeDistanceYards(Engine, mapID, px, py, spot[1] / 100, spot[2] / 100)
                    if yards and (not bestYards or yards < bestYards) then
                        best, bestYards, bestMap = spot, yards, mapID
                    end
                end
            end
        end
    end

    if not best then
        return nil, "none known on this continent for your faction"
    end
    return bestMap, best[1] / 100, best[2] / 100, bestYards, best[4], SpotKey(bestMap, best)
end

-- Shortest Path Forever (a separate addon, when installed) plans a walking route round
-- mountains and through gates, with flights and boats, and draws it itself. Its public
-- API (ShortestPathForever.API.Navigate) takes a destination; if it accepts, our straight
-- arrow stays off so there's only one guide.
function Places:UsesRouter()
    local s = Saved()
    if s and s.noRouter then return false end
    local spf = _G.ShortestPathForever
    return spf and type(spf.API) == "table" and type(spf.API.Navigate) == "function" or false
end

function Places:SetUseRouter(on)
    local s = Saved()
    if s then s.noRouter = (not on) or nil end
end

local ROUTER_OWNER = Host.owner

-- Returns true when Shortest Path Forever took the destination; otherwise false plus a short
-- reason (shown in chat so a refusal can be seen, not guessed).
local function SetTargetViaRouter(mapID, x, y, label)
    -- An addon with Host.ownArrow points with its own arrow and starts no journey there.
    if Host.ownArrow then return false, nil end
    local s = Saved()
    if s and s.noRouter then return false, nil end -- switched off: nothing to say
    -- Xal's Bearings, when it is installed, walks you there on its own map
    local bearings = _G.XalsBearingsAPI
    if type(bearings) == "table" and type(bearings.SetDestination) == "function" then
        if bearings.SetDestination(ROUTER_OWNER, mapID, x, y, label) then return true end
    end
    local spf = _G.ShortestPathForever
    if type(spf) ~= "table" then return false, "Shortest Path Forever isn't loaded (is it enabled for this character?)" end
    if type(spf.API) ~= "table" or type(spf.API.Navigate) ~= "function" then
        return false, "Shortest Path Forever is loaded but has no route function (API missing)"
    end
    if InCombatLockdown() then return false, "it won't plan a route while you're in combat" end
    local ok, started, why = pcall(spf.API.Navigate, ROUTER_OWNER, mapID, x, y, label)
    if not ok then return false, "its route call errored: " .. tostring(started) end
    if started == true then return true end
    return false, "it refused the route (answer: " .. tostring(started) .. (why and (", " .. tostring(why)) or "") .. ")"
end

-- What we put on the maps, so one right-click on the compass can take all of it away again.
local placed = {}

local function RemoveTomTom()
    local uid = placed.tomtom
    placed.tomtom = nil
    if uid and TomTom and TomTom.RemoveWaypoint then pcall(TomTom.RemoveWaypoint, TomTom, uid) end
end

-- Hands the spot to TomTom when its sync is on. True when TomTom took it.
local function SetTomTom(mapID, x, y, label)
    local db = Host.db()
    if not (db and db.tomtomSyncEnabled and TomTom and TomTom.AddWaypoint) then return false end
    RemoveTomTom() -- the last one of ours goes, so only the newest is ever left
    local ok, uid = pcall(TomTom.AddWaypoint, TomTom, mapID, x, y, {
        title = label, persistent = false, minimap = true, world = true, silent = true, crazy = true,
        cleardistance = 10, arrivaldistance = 10,
    })
    if ok and type(uid) == "table" then placed.tomtom = uid end
    return ok
end

-- Points the arrow at a spot.
local function SetTarget(mapID, x, y, label)
    -- The family compass (PlacesArrow.lua), unless switched off. It follows Shortest Path's
    -- walk without starting a journey and sets no map pin, so other guides carry on beside it.
    local compass = addonTable.PlacesArrow
    if compass and compass:IsEnabled() then
        local started, why = compass:Start(mapID, x, y, label)
        if started then
            local beacon = addonTable.DungeonBeacon
            if beacon and beacon.Clear then beacon:Clear() end
            SetTomTom(mapID, x, y, label)
            return true
        end
        Say("No compass: " .. tostring(why) .. ".")
    end

    local viaRouter, reason = SetTargetViaRouter(mapID, x, y, label)
    if viaRouter then return true end
    local fallback = addonTable.DungeonBeacon and "Straight arrow" or "Map pin"
    if reason then Say(fallback .. " instead: " .. reason .. ".") end
    pcall(function()
        -- no pin beside our own arrow with Shortest Path there: it would start a journey to it
        if C_Map.SetUserWaypoint and CreateVector2D and not (Host.ownArrow and _G.ShortestPathForever) then
            C_Map.SetUserWaypoint({ uiMapID = mapID, position = CreateVector2D(x, y) })
            if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
                C_SuperTrack.SetSuperTrackedUserWaypoint(true)
            end
            placed.userPin = true
        end
    end)

    local tomtomActive = SetTomTom(mapID, x, y, label)

    local beacon = addonTable.DungeonBeacon
    if beacon and beacon.Show then
        if tomtomActive and not Host.ownArrow then
            if beacon.Clear then beacon:Clear() end
        else
            beacon:Show(mapID, x, y, label)
        end
    end
end

-- Takes away everything Places has pointed at you: the compass, a walk Shortest Path was
-- asked for, TomTom's arrow and the map pin. Right-clicking the compass and /xplaces stop
-- both come here, so nobody has to open the world map to clear it.
function Places:ClearTarget()
    self.lastGo = nil
    local compass = addonTable.PlacesArrow
    if compass then compass:Stop() end

    local spf = _G.ShortestPathForever
    if type(spf) == "table" and type(spf.API) == "table" and type(spf.API.Cancel) == "function" then
        pcall(spf.API.Cancel, ROUTER_OWNER)
    end
    local bearings = _G.XalsBearingsAPI
    if type(bearings) == "table" and type(bearings.Clear) == "function" then pcall(bearings.Clear, ROUTER_OWNER) end

    RemoveTomTom()

    -- with Host.ownArrow, cancelling removes whatever pin is on the map
    if placed.userPin or Host.ownArrow then
        placed.userPin = false
        pcall(function()
            if C_Map.ClearUserWaypoint then C_Map.ClearUserWaypoint() end
            if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
                C_SuperTrack.SetSuperTrackedUserWaypoint(false)
            end
        end)
    end

    local beacon = addonTable.DungeonBeacon
    if beacon and beacon.Clear then beacon:Clear() end
end

-- Up to three "Name in Zone" for a kind anywhere in the world, for your faction.
local function Elsewhere(kind, want)
    local side = MySide()
    local found = {}
    for zoneMap, zone in pairs(addonTable.PLACES or {}) do
        for _, spot in ipairs(zone[kind] or {}) do
            if want(spot) and (spot[3] == "N" or not side or spot[3] == side) then
                found[#found + 1] = tostring(spot[4]) .. " in " .. ZoneName(zoneMap)
            end
        end
    end
    table.sort(found)
    while #found > 3 do table.remove(found) end
    return table.concat(found, ", ")
end

-- Goes to the nearest place of a data kind. label is what to call it in chat; want, when
-- given, narrows which spots count.
-- skip and again are for "next": the spots already led to, and that this is a second go.
function Places:GoToKind(kind, label, want, skip, again)
    local mapID, x, y, yards, name, key = self:Nearest(kind, want, skip)
    if not mapID or type(x) ~= "number" then
        if again then
            Say("That was the last " .. label:lower() .. " I know on this continent, so you are still heading to it.")
            return false
        end
        Say("No " .. label:lower() .. ": " .. tostring(x) .. ".")
        local others = want and Elsewhere(kind, want) or ""
        if others ~= "" then Say("You'll find one at: " .. others .. ".") end
        return false
    end
    -- Fixed objects (forge, anvil, fire, mailbox) are only named "Forge", "Campfire" and so on, which
    -- just repeats the label; only people (innkeepers, trainers ...) get their name added.
    local objectKind = kind == "forge" or kind == "anvil" or kind == "fire" or kind == "mailbox"
    local what = (name and not objectKind) and (label .. ", " .. name) or label
    local zone = ZoneName(mapID)
    SetTarget(mapID, x, y, what .. " (" .. zone .. ")")
    -- remembered, so "next" can lead to the one after this
    skip = skip or {}
    if key then skip[key] = true end
    self.lastGo = { kind = kind, label = label, want = want, skip = skip }
    Say(string.format("Heading to the %s %s in %s, about %d yards away.", again and "next nearest" or "nearest", what, zone,
        math.floor(yards + 0.5)))
    return true
end

-- Leads to the next nearest one of whatever you were last pointed at.
function Places:GoToNext()
    local last = self.lastGo
    if not last then
        Say("Nothing to skip yet: point yourself at a place first.")
        return false
    end
    return self:GoToKind(last.kind, last.label, last.want, last.skip, true)
end

-- Goes to the nearest teacher of one rank of a profession. A trainer of a higher rank
-- teaches the lower ones too; a book seller or quest giver teaches only its own.
function Places:GoToRank(profession, rank)
    local source = self:RankSource(profession, rank)
    local label = self.RANKS[rank].name .. " " .. profession .. " " .. (source and source:lower() or "trainer")
    return self:GoToKind("prof_" .. profession, label, function(spot)
        local most = spot[5] or 0
        if spot[6] then return most == rank end
        return most >= rank
    end)
end

-- The best ammo you can use: a test for the vendors that stock it, and its name. Nil with
-- no bow, crossbow or gun equipped (then any ammo vendor will do).
local AMMO = {
    a = { { 40, "Jagged Arrow" }, { 25, "Razor Arrow" }, { 10, "Sharp Arrow" }, { 1, "Rough Arrow" } },
    b = { { 40, "Accurate Slugs" }, { 25, "Solid Shot" }, { 10, "Heavy Shot" }, { 1, "Light Shot" } },
}
local USES = { [2] = "a", [18] = "a", [3] = "b" } -- bow, crossbow, gun

function Places:MyAmmo()
    local item = GetInventoryItemID and GetInventoryItemID("player", INVSLOT_RANGED or 18)
    if not item then return nil end
    local classID, subID = select(6, C_Item.GetItemInfoInstant(item))
    local field = classID == 2 and USES[subID]
    if not field then return nil end
    local level = UnitLevel("player") or 1
    for _, tier in ipairs(AMMO[field]) do
        if level >= tier[1] then
            return function(spot) return (spot[field] or 0) >= tier[1] end, tier[2]
        end
    end
end

-- Goes to the nearest place of a category (profession and rank are only used by "prof";
-- with no rank, any teacher of the profession counts).
function Places:GoToCategory(key, profession, rank)
    if key == "weapon" then
        -- here "profession" carries the weapon skill (a WEAPONS entry)
        if type(profession) ~= "table" then
            Say("Say which weapon, for example " .. Host.command .. " daggers or " .. Host.command .. " weapon two-handed swords.")
            return false
        end
        return self:GoToKind("weapon_" .. profession.key, profession.label .. " weapon master")
    elseif key == "vendor" then
        -- here "profession" carries the vendor (a VENDORS entry); with none, any vendor will do
        if type(profession) ~= "table" then profession = self.VENDORS[1] end
        if profession.key == "ammo" then
            local want, ammo = self:MyAmmo()
            if want then return self:GoToKind("vendor_ammo", ammo .. " vendor", want) end
        end
        return self:GoToKind(profession.kinds or ("vendor_" .. profession.key), profession.label)
    elseif key == "class" then
        local token = select(2, UnitClass("player"))
        if not token then Say("Couldn't tell your class.") return false end
        return self:GoToKind("class_" .. token, "Class trainer")
    elseif key == "prof" then
        if not profession then Say("Say which profession, for example " .. Host.command .. " mining.") return false end
        if rank then return self:GoToRank(profession, rank) end
        return self:GoToKind("prof_" .. profession, profession .. " trainer")
    end
    for _, cat in ipairs(self.CATEGORIES) do
        if cat.key == key and cat.kind then
            return self:GoToKind(cat.kind, cat.label)
        end
    end
    return false
end

-- Backs "<command> go <word>": a place word (forge, mailbox, inn ...) or a profession name.
function Places:GoByWord(text)
    if self.standDown then
        local routes = _G.XalsRoutesPlaces
        if routes then return routes:GoByWord(text) end
        Say("Xal's Xpedited Routes is running Places: use /xxr go " .. (text or ""))
        return false
    end
    if not self.supported then
        Say("Places only works on WoW: Forever.")
        return false
    end
    text = (text or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    if text == "next" or text == "next one" or text == "next nearest" then return self:GoToNext() end
    if text == "" then
        Say("Say where: forge, anvil, fire, mailbox, inn, flight, bank, auction, repair, vendor, general goods, food, reagents, ammo, pet, stable, weapon, class, or a profession (for example " .. Host.command .. " mining), or next for the next nearest one.")
        return false
    end
    -- "weapon daggers" / "weapon master daggers": the weapon words after the category word
    local rest = text:match("^weapon%s*masters?%s+(.+)$") or text:match("^weapons?%s+(.+)$")
    local weapon = WeaponByWord(rest or text)
    if weapon then return self:GoToCategory("weapon", weapon) end
    local vendor = VendorByWord(text)
    if vendor then return self:GoToCategory("vendor", vendor) end
    local key = WORDS[text:gsub("%s+", "")]
    if key then return self:GoToCategory(key) end
    for _, name in ipairs(self.PROFESSIONS) do
        if name:lower() == text or name:lower():gsub("%s+", "") == text:gsub("%s+", "") then
            return self:GoToCategory("prof", name)
        end
    end
    Say("I don't know \"" .. text .. "\". Try forge, anvil, fire, mailbox, inn, flight, bank, auction, repair, vendor, general goods, food, reagents, ammo, pet, stable, weapon, class, or a profession.")
    return false
end

--------------------------------------------------------------------------------
-- Living beside each other: Routes carries Places, and Xal's Places is the same thing on
-- its own. With both installed there is one tavern sign, run by Routes, and whichever of
-- the two has the newer locations supplies them.
--------------------------------------------------------------------------------
if Host.standalone then
    _G.XalsPlacesData = { version = addonTable.PLACES_VERSION, places = addonTable.PLACES }
else
    _G.XalsRoutesPlaces = Places
end

-- Decided at login, when every addon has loaded.
local function SettleWithTheOther()
    if Host.standalone then
        local loaded = C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("XalsXpeditedRoutes")
        Places.standDown = (loaded and Places.supported) and true or false
    else
        -- Xal's Places' settings window changes this compass too.
        Places.Arrow = addonTable.PlacesArrow
        local other = _G.XalsPlacesData
        if type(other) == "table" and type(other.places) == "table"
            and (other.version or 0) > (addonTable.PLACES_VERSION or 0) then
            addonTable.PLACES = other.places
        end
    end
end

-- The button and its cards are in PlacesComb.lua.
local loader = CreateFrame("Frame")
loader:RegisterEvent("PLAYER_LOGIN")
loader:SetScript("OnEvent", function()
    SettleWithTheOther()
    if not Places.standDown then Places:Init() end
end)
