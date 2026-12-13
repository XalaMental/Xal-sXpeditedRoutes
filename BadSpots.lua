-- BadSpots.lua
-- Xal's Xpedited Routes (WoW: Forever)
--
-- Ground you can't walk on, found by walking it.
--   * When you run but get nowhere, or fall without jumping and get hurt, the spot is saved.
--   * Routes are planned around saved spots: a leg that would cross one costs extra, so the
--     stops you can reach come first. Walking through a spot three times clears it.
--   * Quietly passes the spots on to other players (same hidden channel as Xal's Bearings), and
--     can be switched off in Integrations -> Bad spots.
local _, addonTable = ...
local BadSpots = {}
addonTable.BadSpots = BadSpots

local Helpers = addonTable.Helpers

BadSpots.supported = WOW_PROJECT_CAMELOT ~= nil and WOW_PROJECT_ID == WOW_PROJECT_CAMELOT

local RADIUS = 12       -- yards a saved spot keeps off the route
local MOST = 20000      -- spots kept
local STEP = 0.1        -- seconds between looks at where you are
local AHEAD = 6         -- yards ahead of you the blocked ground is centered
local SPAN = 1.5        -- yards of intended running before judging
local GETTING = 0.6     -- less than this share of the intended distance is stuck
local COST = 300        -- yards added to a leg for each spot it crosses
local COST_MOST = 900

local function DB()
    return XalsXRDB
end

local function List()
    DB().badSpots = DB().badSpots or {}
    return DB().badSpots
end

local function Apart(n1, w1, n2, w2)
    return math.sqrt((n2 - n1) ^ 2 + (w2 - w1) ^ 2)
end

local function Readable(value)
    return value ~= nil and not (canaccessvalue and not canaccessvalue(value))
end

function BadSpots:Count()
    return #List()
end

--------------------------------------------------------------------------------
-- Where the saved spots sit on a zone map (for planning)
--------------------------------------------------------------------------------
local version = 0
local cache = {} -- mapID -> { version =, circles = { {X, Y, r} } }

local function Circles(mapID)
    local entry = cache[mapID]
    if entry and entry.version == version then return entry.circles end
    local list = {}
    local size = Helpers.ZoneSize(mapID)
    if size and C_Map and C_Map.GetMapPosFromWorldPos and CreateVector2D then
        for _, p in ipairs(List()) do
            if not p.disputed then
                local ok, _, pos = pcall(C_Map.GetMapPosFromWorldPos, p.continent,
                    CreateVector2D(p.north, p.west), mapID)
                if ok and pos then
                    local x, y = pos:GetXY()
                    if x and y and x > -0.05 and x < 1.05 and y > -0.05 and y < 1.05 then
                        list[#list + 1] = { X = x * size.w, Y = y * size.h, r = p.radius or RADIUS }
                    end
                end
            end
        end
    end
    cache[mapID] = { version = version, circles = list }
    return list
end

-- Yards to add to the leg from (ax, ay) to (bx, by) on a zone map: more for each saved spot it
-- would run through.
function BadSpots:Penalty(mapID, ax, ay, bx, by)
    if not self.supported or #List() == 0 then return 0 end
    local circles = Circles(mapID)
    if #circles == 0 then return 0 end
    local size = Helpers.ZoneSize(mapID)
    if not size then return 0 end
    local AX, AY, BX, BY = ax * size.w, ay * size.h, bx * size.w, by * size.h
    local dx, dy = BX - AX, BY - AY
    local length2 = dx * dx + dy * dy
    local cost = 0
    for _, c in ipairs(circles) do
        local t = 0
        if length2 > 0 then
            t = math.max(0, math.min(1, ((c.X - AX) * dx + (c.Y - AY) * dy) / length2))
        end
        local px, py = AX + t * dx - c.X, AY + t * dy - c.Y
        if px * px + py * py < c.r * c.r then
            cost = cost + COST
            if cost >= COST_MOST then return COST_MOST end
        end
    end
    return cost
end

local function Changed()
    version = version + 1
    local planner = addonTable.PathPlanner
    if planner and planner.Reorder then planner:Reorder() end
end

--------------------------------------------------------------------------------
-- Finding spots
--------------------------------------------------------------------------------
local grid = {}
local function Square(continent, north, west)
    return continent * 16777216 + (math.floor(north / 10) + 2048) * 4096 + (math.floor(west / 10) + 2048)
end

local function File(spot)
    local key = Square(spot.continent, spot.north, spot.west)
    local bucket = grid[key]
    if not bucket then
        bucket = {}
        grid[key] = bucket
    end
    bucket[#bucket + 1] = spot
end

local function Add(p)
    p.when, p.build = date("%Y-%m-%d %H:%M"), (select(2, GetBuildInfo()))
    local list = List()
    list[#list + 1] = p
    File(p)
    if #list > MOST then table.remove(list, 1) end
    Changed()
end

local function Near(continent, north, west, within)
    for _, p in ipairs(List()) do
        if p.continent == continent and Apart(north, west, p.north, p.west) < within then return true end
    end
    return false
end

-- You walked through a spot that was marked: it was not blocked. Three looks in a row.
local function Crossed(north, west, continent)
    local changed = false
    local sn, sw = math.floor(north / 10), math.floor(west / 10)
    for dn = -1, 1 do
        for dw = -1, 1 do
            local bucket = grid[Square(continent, (sn + dn) * 10, (sw + dw) * 10)]
            for _, p in ipairs(bucket or {}) do
                if not p.disputed and p.kind ~= "fell" and Apart(north, west, p.north, p.west) < 2.5 then
                    p.crossed = (p.crossed or 0) + 1
                    if p.crossed >= 3 then
                        p.disputed = true
                        changed = true
                    end
                end
            end
        end
    end
    if changed then Changed() end
end

local lastJump, wasFalling, fall = 0, false, nil
local holding, autorun = false, false
local lastSpeed = 7
local trackNorth, trackWest, trackTime, intended, got

if hooksecurefunc then
    if MoveForwardStart then hooksecurefunc("MoveForwardStart", function() holding = true end) end
    if MoveForwardStop then hooksecurefunc("MoveForwardStop", function() holding = false end) end
    if ToggleAutoRun then hooksecurefunc("ToggleAutoRun", function() autorun = not autorun end) end
    if MoveBackwardStart then hooksecurefunc("MoveBackwardStart", function() autorun = false end) end
    if JumpOrAscendStart then hooksecurefunc("JumpOrAscendStart", function() lastJump = GetTime() end) end
end

local function Stuck(north, west, continent)
    local facing = GetPlayerFacing()
    if not Readable(facing) or not facing then return end
    local n, w = north + math.cos(facing) * AHEAD, west + math.sin(facing) * AHEAD
    if Near(continent, n, w, 0.5) then return end
    Add({ kind = "stuck", continent = continent, north = n, west = w, radius = RADIUS,
        fromNorth = north, fromWest = west })
end

local function Fell(north, west, continent)
    if Near(continent, north, west, 0.5) then return end
    Add({ kind = "fell", continent = continent, north = north, west = west, radius = RADIUS })
end

local function Look()
    if UnitOnTaxi("player") or UnitIsDeadOrGhost("player") or (IsFlying and IsFlying()) then
        trackTime, wasFalling = nil, false
        return
    end
    local north, west, _, continent = UnitPosition("player")
    if not north or (continent ~= 0 and continent ~= 1) then return end
    local now = GetTime()
    local falling = (IsFalling and IsFalling()) and true or false
    local health = UnitHealth and UnitHealth("player")
    if not Readable(health) then health = nil end
    if falling and not wasFalling and now - lastJump > 0.6 and not (IsSwimming and IsSwimming()) then
        fall = { north = north, west = west, continent = continent, health = health }
    elseif falling and fall and health and fall.health and health > fall.health then
        fall.health = health
    end
    if wasFalling and not falling and fall then
        -- landed: it counts only if it hurt (a hop down a ledge doesn't)
        local hurt = fall.health and health and health < fall.health
        if hurt and not (UnitAffectingCombat and UnitAffectingCombat("player")) then
            Fell(fall.north, fall.west, fall.continent)
        end
        fall = nil
    end
    wasFalling = falling
    -- rooted, stunned or feared is not bad ground
    if (HasFullControl and not HasFullControl()) or (UnitAffectingCombat and UnitAffectingCombat("player")) then
        trackTime, intended, got = nil, 0, 0
        return
    end
    local speed = GetUnitSpeed("player")
    if not Readable(speed) or not speed then speed = 0 end
    if speed > 0 then lastSpeed = speed end
    if speed == 0 and (holding or autorun) then speed = lastSpeed end -- pushing, going nowhere
    if speed == 0 then
        trackTime, intended, got = nil, 0, 0
        return
    end
    if trackTime then
        local moved = Apart(north, west, trackNorth, trackWest)
        if moved >= 0.3 and moved <= 100 and not falling then Crossed(north, west, continent) end
        if moved > 100 then -- a teleport or a loading screen
            intended, got = 0, 0
        else
            intended = intended + speed * (now - trackTime)
            got = got + moved
        end
        if intended >= SPAN then
            if got < intended * GETTING then Stuck(north, west, continent) end
            intended, got = 0, 0
        end
    else
        intended, got = 0, 0
    end
    trackNorth, trackWest, trackTime = north, west, now
end

--------------------------------------------------------------------------------
-- Passing spots on
--------------------------------------------------------------------------------
local PREFIX = "XBEARINGS"
local CHANNEL = "XBearingsNet"
local PER_MESSAGE = 12
local GAP = 3
local HEARD_FOR = 900
local BATCHES_PER_HELLO = 20

local joinedAt, nextSend = 0, 0
local collectorAt
local pending
local sentSince = 0

function BadSpots:IsSharing()
    return DB().badSpotsShare ~= false
end

function BadSpots:SetSharing(on)
    DB().badSpotsShare = on and true or false
end

-- Xal's Bearings does the same sharing; one of us is enough.
local function BearingsHasIt()
    return C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("XalsBearings") or false
end

local function ChannelId()
    local id = GetChannelName and GetChannelName(CHANNEL)
    if Readable(id) and type(id) == "number" and id > 0 then return id end
    return 0
end

local function HideFromChat()
    for i = 1, (NUM_CHAT_WINDOWS or 10) do
        local frame = _G["ChatFrame" .. i]
        if type(frame) == "table" then
            if type(frame.RemoveChannel) == "function" then pcall(frame.RemoveChannel, frame, CHANNEL)
            elseif type(ChatFrame_RemoveChannel) == "function" then pcall(ChatFrame_RemoveChannel, frame, CHANNEL) end
        end
    end
end

local function Join()
    if ChannelId() > 0 then
        HideFromChat()
        return
    end
    if GetTime() - joinedAt < 20 then return end
    joinedAt = GetTime()
    local join = JoinPermanentChannel or JoinChannelByName
    if type(join) == "function" then pcall(join, CHANNEL) end
    C_Timer.After(2, HideFromChat)
end

local function Restricted()
    local f = C_ChatInfo and C_ChatInfo.AreOutgoingAddonChatMessagesRestricted
    if type(f) ~= "function" then return false end
    local ok, value = pcall(f)
    return ok and Readable(value) and value == true
end

local function Send(text)
    local id = ChannelId()
    if id == 0 or not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then return false end
    local ok, result = pcall(C_ChatInfo.SendAddonMessage, PREFIX, text, "CHANNEL", id)
    return ok and Readable(result) and result == 0
end

local function Body(spots)
    local parts = {}
    for _, p in ipairs(spots) do
        parts[#parts + 1] = string.format("%d,%.1f,%.1f", p.continent, p.north, p.west)
    end
    return table.concat(parts, ";")
end

local function SendSome()
    local now = GetTime()
    if pending then
        if now - pending.at < 20 then return end -- still waiting to hear it arrived
        pending.at = now
        Send("S1;" .. pending.id .. ";" .. Body(pending.spots))
        return
    end
    if sentSince >= BATCHES_PER_HELLO then return end
    local spots = {}
    for _, p in ipairs(List()) do
        if not p.sent then
            spots[#spots + 1] = p
            if #spots >= PER_MESSAGE then break end
        end
    end
    if #spots == 0 then return end
    local id = tostring(math.random(100000, 999999))
    if Send("S1;" .. id .. ";" .. Body(spots)) then
        pending = { id = id, spots = spots, at = now }
        sentSince = sentSince + 1
    end
end

local function Heard(text)
    local kind, rest = text:match("^(%u%d);?(.*)$")
    if kind == "H1" then
        collectorAt = GetTime()
        sentSince = 0
        nextSend = GetTime() + math.random(1, 20) -- not everyone at once
    elseif kind == "K1" then
        collectorAt = GetTime()
        if pending and pending.id == rest then
            for _, p in ipairs(pending.spots) do p.sent = true end
            pending = nil
            nextSend = GetTime() + GAP
        end
    end
end

--------------------------------------------------------------------------------
-- Running
--------------------------------------------------------------------------------
function BadSpots:Init()
    if not self.supported then return end
    for _, p in ipairs(List()) do File(p) end
    version = version + 1

    local clock, wait = CreateFrame("Frame"), 0
    clock:SetScript("OnUpdate", function(_, elapsed)
        wait = wait - elapsed
        if wait <= 0 then
            wait = STEP
            Look()
        end
    end)

    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
        pcall(C_ChatInfo.RegisterAddonMessagePrefix, PREFIX)
    end
    local frame = CreateFrame("Frame")
    frame:RegisterEvent("CHAT_MSG_ADDON")
    frame:SetScript("OnEvent", function(_, _, prefix, text, kind)
        if not self:IsSharing() or BearingsHasIt() then return end
        if not (Readable(prefix) and prefix == PREFIX and Readable(kind) and kind == "CHANNEL") then return end
        if Readable(text) and type(text) == "string" and text:sub(1, 1) ~= "S" then Heard(text) end
    end)
    local share = 8
    frame:SetScript("OnUpdate", function(_, elapsed)
        share = share - elapsed
        if share > 0 then return end
        share = 2
        if not self:IsSharing() or BearingsHasIt() then return end
        Join()
        local now = GetTime()
        if collectorAt and now - collectorAt < HEARD_FOR and now >= nextSend and not Restricted() then
            nextSend = now + GAP
            SendSome()
        end
    end)
end
