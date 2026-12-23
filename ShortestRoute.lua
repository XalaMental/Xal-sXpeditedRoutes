-- ShortestRoute.lua
-- Xal's Xpedited Routes
--
-- Optional: asks Xal's Bearings (XalsBearingsAPI.WalkPath) to work out the walk, or PathLab
-- (PathlabAPI.FindWorldPath) when Bearings isn't installed, or Shortest Path Forever
-- (ShortestPathForever.API.WalkPath) after that. No journey is started there: our own arrow
-- points along the walk, and our own route line draws it.
--
-- A walk is worked out on the map you are standing on. Until the destination is on it, or
-- while no answer has come, the arrow points straight there.
--
-- Setting: XalsXRDB.spfRoute (on unless false).
local addonName, addonTable = ...
local ShortestRoute = addonTable.ShortestRoute

local PLAN_WAIT = 5     -- seconds between asks
local PLAN_GIVE_UP = 20 -- seconds before an unanswered ask is dropped
local OFF_WALK = 25     -- yards from the walk before a new one is asked for
local REACHED = 8       -- yards from a bend before the arrow takes the next

-- journeys an earlier version of this addon started in Shortest Path
local OLD_OWNERS = { "XalsXpeditedRoutes-Gathering", "XalsXpeditedRoutes" }

local WorldOf -- continent, north, west for a spot on a map (below)

-- Who works out the walk: Xal's Bearings first, PathLab when Bearings isn't installed, then
-- Shortest Path Forever. Each answers WalkPath(owner, "player", { map, x, y }, done) the same way.
local function API()
    local bearings = _G.XalsBearingsAPI
    if type(bearings) == "table" and type(bearings.WalkPath) == "function" then
        return { WalkPath = function(owner, _, spot, done)
            local continent, north, west = WorldOf(spot.map, spot.x, spot.y)
            if not continent then return nil end
            return bearings.WalkPath(owner, continent, north, west, done)
        end }
    end
    local pathlab = _G.PathlabAPI
    if type(pathlab) == "table" and type(pathlab.FindWorldPath) == "function" then
        return { WalkPath = function(_, _, spot, done)
            local continent, north, west = WorldOf(spot.map, spot.x, spot.y)
            local fromNorth, fromWest, _, here = UnitPosition("player")
            if not (continent and fromNorth) or here ~= continent then return nil end
            local dropped = false
            local accepted = pathlab.FindWorldPath(continent, fromNorth, fromWest, north, west, function(path, reason)
                if dropped then return end
                if not path then done(nil, reason) return end
                local points = {}
                for _, p in ipairs(path.points or {}) do -- yards north and west, as UnitPosition gives them
                    points[#points + 1] = { continent = path.map or continent, north = p.x, west = p.y }
                end
                done({ points = points })
            end)
            if not accepted then return nil end
            return function() dropped = true end
        end }
    end
    local spf = _G.ShortestPathForever
    local api = type(spf) == "table" and spf.API
    if type(api) == "table" and type(api.WalkPath) == "function" then return api end
    return nil
end

function ShortestRoute:Available()
    return API() ~= nil
end

function ShortestRoute:IsEnabled()
    return not (XalsXRDB and XalsXRDB.spfRoute == false)
end

function ShortestRoute:SetEnabled(on)
    if not XalsXRDB then return end
    XalsXRDB.spfRoute = (not on) and false or nil
end

-- continent, yards north, yards west for a spot on a map
function WorldOf(map, x, y)
    local ok, continent, world = pcall(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(x, y))
    if not (ok and continent and world) then return nil end
    local north, west = world:GetXY()
    return continent, north, west
end

-- the same spot as fractions of another map
local function OnMap(point, map)
    local ok, shown, position = pcall(C_Map.GetMapPosFromWorldPos, point.continent,
        CreateVector2D(point.north, point.west), map)
    if ok and shown == map and position then return position:GetXY() end
end

local function Yards(north, west, point)
    return math.sqrt((point.north - north) ^ 2 + (point.west - west) ^ 2)
end

--------------------------------------------------------------------------------
-- One walk being followed
--------------------------------------------------------------------------------
local Follower = {}
Follower.__index = Follower

-- owner keeps each arrow's asks apart in Shortest Path
function ShortestRoute:Follower(owner)
    return setmetatable({ owner = owner, asked = 0 }, Follower)
end

function Follower:Clear()
    if self.cancel then pcall(self.cancel) end
    self.asked = self.asked + 1 -- an answer still on its way is ignored
    self.key, self.goal, self.walk, self.cancel = nil, nil, nil, nil
    self.nextPoint, self.planning, self.planned = 1, false, 0
end

function Follower:Take(path)
    local points = {}
    for _, p in ipairs(path.points or {}) do -- a walk from Bearings or PathLab, already in world yards
        points[#points + 1] = { continent = p.continent, north = p.north, west = p.west }
    end
    if #points > 0 and Yards(self.goal.north, self.goal.west, points[#points]) < 1 then points[#points] = nil end
    for _, waypoint in ipairs(path.waypoints or {}) do
        local continent, north, west = WorldOf(waypoint.map, waypoint.x, waypoint.y)
        if continent then
            points[#points + 1] = { continent = continent, north = north, west = west }
        end
    end
    points[#points + 1] = { continent = self.goal.continent, north = self.goal.north, west = self.goal.west }
    -- the yards still to walk once each point is reached
    points[#points].after = 0
    for i = #points - 1, 1, -1 do
        points[i].after = points[i + 1].after + Yards(points[i].north, points[i].west, points[i + 1])
    end
    self.walk, self.nextPoint = points, 1
end

function Follower:Plan()
    local api = API()
    local map = C_Map.GetBestMapForUnit("player")
    if not (api and map) then return end
    self.planned = GetTime()
    local x, y = OnMap(self.goal, map)
    if not x or x < 0 or x > 1 or y < 0 or y > 1 then return end
    self.asked = self.asked + 1
    local asked = self.asked
    self.planning = true
    local ok, cancel = pcall(api.WalkPath, self.owner, "player", { map = map, x = x, y = y }, function(path)
        if asked ~= self.asked then return end
        self.planning = false
        if path then self:Take(path) end
    end)
    if ok and cancel then
        self.cancel = cancel
    else
        self.planning = false -- refused (in combat, no data): asked again later
    end
end

-- Call while pointing at a spot (x, y from 0 to 1 on mapID). Returns yards north and west
-- to the next bend and the yards still to walk past it, or nil when there is no walk.
function Follower:Step(mapID, x, y)
    if not (ShortestRoute:IsEnabled() and API()) then
        if self.key then self:Clear() end
        return nil
    end
    local key = mapID .. ":" .. x .. ":" .. y
    if key ~= self.key then
        self:Clear()
        self.key = key
        local continent, north, west = WorldOf(mapID, x, y)
        if continent then self.goal = { continent = continent, north = north, west = west } end
    end
    if not self.goal then return nil end

    local north, west, _, continent = UnitPosition("player")
    if not north or continent ~= self.goal.continent then return nil end

    -- asking again drops the walk being worked out, so one in progress is left to finish
    local waited = GetTime() - self.planned >= (self.planning and PLAN_GIVE_UP or PLAN_WAIT)
    local walk = self.walk
    if not walk then
        if waited then self:Plan() end
        return nil
    end

    local nearest, ahead = Yards(north, west, walk[1]), 1
    for i = 2, #walk do
        local a, b = walk[i - 1], walk[i]
        local dn, dw = b.north - a.north, b.west - a.west
        local length = dn * dn + dw * dw
        local t = length > 0 and math.max(0, math.min(1, ((north - a.north) * dn + (west - a.west) * dw) / length)) or 0
        local off = math.sqrt((a.north + t * dn - north) ^ 2 + (a.west + t * dw - west) ^ 2)
        if off <= nearest then
            nearest, ahead = off, i
        end
    end
    while ahead < #walk and Yards(north, west, walk[ahead]) < REACHED do
        ahead = ahead + 1
    end
    self.nextPoint = ahead
    if nearest > OFF_WALK and waited then self:Plan() end
    local bend = walk[ahead]
    return bend.north - north, bend.west - west, bend.after
end

-- the bends still ahead, short of the destination, as fractions of mapID (for the route line)
function Follower:Bends(mapID)
    local bends = {}
    local walk = self.walk
    if not walk then return bends end
    for i = self.nextPoint, #walk - 1 do
        local x, y = OnMap(walk[i], mapID)
        if x then bends[#bends + 1] = { x = x, y = y } end
    end
    return bends
end

function ShortestRoute:Init()
    if self.cleared then return end
    self.cleared = true
    C_Timer.After(5, function()
        local spf = _G.ShortestPathForever
        local api = type(spf) == "table" and spf.API
        if type(api) ~= "table" or not api.Cancel then return end
        for _, owner in ipairs(OLD_OWNERS) do pcall(api.Cancel, owner) end
    end)
end
