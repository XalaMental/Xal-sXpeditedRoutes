-- RouteLine.lua
-- Xal's Xpedited Routes
--
-- The whole route as a line on the minimap and the world map: you, then every stop still
-- ahead, joined in order. It stops short of each stop so nothing covers a node. With
-- Shortest Path Forever, the way to the next stop follows its walk.
--
-- FarmHud (the minimap blown up in the middle of the screen) moves other addons' minimap
-- frames off to a stand-in and fades the map itself. So while FarmHud is up the lines go on
-- the layer it gives other addons (FarmHud.cluster).
--
-- Setting: XalsXRDB.showTrailLine (on unless false).
local addonName, addonTable = ...
local RouteLine = addonTable.RouteLine
local PathPlanner = addonTable.PathPlanner
local Helpers = addonTable.Helpers
local Engine = addonTable.Engine

local COLOR = { 1, 0.82, 0.1, 0.8 } -- the gold of the original route trail
local THICKNESS = 3
local MIN_GAP = 7          -- pixels left open around you and around each stop
local MAX_SEGMENTS = 400
local WORLD_LEVEL = 2011   -- above the world map's tiles, under our own pins
local INTERVAL = 0.05      -- often enough to turn smoothly with a rotating minimap

local pools = {}           -- host frame -> its Line objects
local activeHost = nil
local holder = nil         -- our own sheet over the ordinary minimap

local function Usable(v)
    return type(v) == "number" and v == v and not (issecretvalue and issecretvalue(v))
end

-- The frame the lines belong on right now: FarmHud's layer for other addons while its
-- big center map is up, otherwise our own frame laid over the minimap.
local function Host()
    local hud = _G.FarmHud
    if hud and hud.cluster and hud:IsShown() then return hud.cluster end
    if not holder then
        holder = CreateFrame("Frame", nil, Minimap)
        holder:SetAllPoints(Minimap)
        holder:SetFrameLevel(Minimap:GetFrameLevel() + 1)
    end
    return holder
end

local function HideFrom(host, first)
    local pool = host and pools[host]
    if not pool then return end
    for i = first, #pool do pool[i]:Hide() end
end

local function Segment(host, index, x1, y1, x2, y2, anchor, thickness)
    local pool = pools[host]
    local line = pool[index]
    if not line then
        line = host:CreateLine(nil, "OVERLAY")
        line:SetColorTexture(COLOR[1], COLOR[2], COLOR[3], COLOR[4])
        pool[index] = line
    end
    line:SetThickness(thickness or THICKNESS)
    line:SetStartPoint(anchor or "CENTER", host, x1, y1)
    line:SetEndPoint(anchor or "CENTER", host, x2, y2)
    line:Show()
end

-- The part of the segment that lies on the map: a circle of radius r, or a square of half
-- width r. Returns nil when none of it does.
local function Clip(x1, y1, x2, y2, r, square)
    local dx, dy = x2 - x1, y2 - y1
    local from, to = 0, 1
    if square then
        for _, side in ipairs({ { -dx, x1 + r }, { dx, r - x1 }, { -dy, y1 + r }, { dy, r - y1 } }) do
            local p, q = side[1], side[2]
            if p == 0 then
                if q < 0 then return nil end
            elseif p < 0 then
                from = math.max(from, q / p)
            else
                to = math.min(to, q / p)
            end
        end
    else
        local a = dx * dx + dy * dy
        local b = 2 * (x1 * dx + y1 * dy)
        local c = x1 * x1 + y1 * y1 - r * r
        local root = b * b - 4 * a * c
        if a == 0 or root <= 0 then return nil end
        root = math.sqrt(root)
        from = math.max(from, (-b - root) / (2 * a))
        to = math.min(to, (-b + root) / (2 * a))
    end
    if from >= to then return nil end
    return x1 + dx * from, y1 + dy * from, x1 + dx * to, y1 + dy * to
end

local function PlayerSpot()
    local px, py, mapID
    if Engine.HBD then px, py, mapID = Engine.HBD:GetPlayerZonePosition() end
    if not (px and mapID) then
        mapID = C_Map.GetBestMapForUnit("player")
        local position = mapID and C_Map.GetPlayerMapPosition(mapID, "player")
        if position then px, py = position:GetXY() end
    end
    return px, py, mapID
end

-- What the line runs through after you: the walk's bends, then every stop still ahead.
local function Ahead()
    local points = {}
    local beacon = addonTable.Beacon
    for _, bend in ipairs(beacon.WalkBends and beacon:WalkBends(PathPlanner.pathMapID) or {}) do
        points[#points + 1] = { x = bend.x, y = bend.y, bend = true }
    end
    local path = PathPlanner.currentPath
    for i = PathPlanner.stopCursor, #path do points[#points + 1] = path[i] end
    return points
end

-- Draws the route on `host`. Returns how many segments are showing.
local function Draw(host)
    if XalsXRDB and XalsXRDB.showTrailLine == false then return 0 end
    if not PathPlanner:InProgress() or PathPlanner.paused then return 0 end
    local px, py, mapID = PlayerSpot()
    if not px or mapID ~= PathPlanner.pathMapID then return 0 end
    local size = Helpers.ZoneSize(mapID)
    local yards = C_Minimap and C_Minimap.GetViewRadius and C_Minimap.GetViewRadius()
    local radius = host:GetWidth() / 2
    if not (size and Usable(yards) and yards > 0 and radius > 0) then return 0 end

    local scale = radius / yards
    local sinF, cosF
    if GetCVar and GetCVar("rotateMinimap") == "1" and GetPlayerFacing then
        local ok, facing = pcall(GetPlayerFacing)
        if ok and Usable(facing) then sinF, cosF = math.sin(facing), math.cos(facing) end
    end
    local square = GetMinimapShape and GetMinimapShape() == "SQUARE" and host == holder
    local gap = math.max(MIN_GAP, radius * 0.035)

    local count = 0
    local ax, ay = 0, 0 -- you are the middle of the map
    local startGap = gap
    for _, stop in ipairs(Ahead()) do
        local x = (stop.x - px) * size.w
        local y = (py - stop.y) * size.h
        if sinF then x, y = x * cosF + y * sinF, -x * sinF + y * cosF end
        local bx, by = x * scale, y * scale
        local dx, dy = bx - ax, by - ay
        local length = math.sqrt(dx * dx + dy * dy)
        -- room is left around you and the stops, none at a bend
        local endGap = stop.bend and 0 or gap
        if length > startGap + endGap then
            local ux, uy = dx / length, dy / length
            local x1, y1, x2, y2 = Clip(ax + ux * startGap, ay + uy * startGap,
                bx - ux * endGap, by - uy * endGap, radius, square)
            if x1 and count < MAX_SEGMENTS then
                count = count + 1
                Segment(host, count, x1, y1, x2, y2)
            end
        end
        ax, ay, startGap = bx, by, endGap
    end
    return count
end

-- The world map: the same route, while the map you're looking at is the route's zone.
local worldHolder = nil

local function DrawWorld()
    if XalsXRDB and XalsXRDB.showTrailLine == false then return 0 end
    if not PathPlanner:InProgress() or PathPlanner.paused then return 0 end
    if WorldMapFrame:GetMapID() ~= PathPlanner.pathMapID then return 0 end
    local w, h = worldHolder:GetWidth(), worldHolder:GetHeight()
    if not (w > 0 and h > 0) then return 0 end
    -- The map is zoomed by scaling it, so sizes are divided back out to stay the same on screen.
    local ok, zoom = pcall(WorldMapFrame.GetCanvasScale, WorldMapFrame)
    if not (ok and Usable(zoom) and zoom > 0) then zoom = 1 end
    local gap, thickness = MIN_GAP / zoom, THICKNESS / zoom

    local ax, ay = nil, nil
    local px, py, mapID = PlayerSpot()
    if px and mapID == PathPlanner.pathMapID then ax, ay = px * w, -py * h end

    local count = 0
    local startGap = gap
    for _, stop in ipairs(Ahead()) do
        local bx, by = stop.x * w, -stop.y * h
        local endGap = stop.bend and 0 or gap
        if ax then
            local dx, dy = bx - ax, by - ay
            local length = math.sqrt(dx * dx + dy * dy)
            if length > startGap + endGap and count < MAX_SEGMENTS then
                local ux, uy = dx / length, dy / length
                count = count + 1
                Segment(worldHolder, count, ax + ux * startGap, ay + uy * startGap,
                    bx - ux * endGap, by - uy * endGap, "TOPLEFT", thickness)
            end
        end
        ax, ay, startGap = bx, by, endGap
    end
    return count
end

function RouteLine:UpdateWorld()
    if not (WorldMapFrame and WorldMapFrame:IsShown() and WorldMapFrame.GetCanvas) then return end
    if not worldHolder then
        local canvas = WorldMapFrame:GetCanvas()
        if not (canvas and canvas.CreateLine) then return end
        worldHolder = CreateFrame("Frame", nil, canvas)
        worldHolder:SetAllPoints(canvas)
        pcall(worldHolder.SetFrameLevel, worldHolder, WORLD_LEVEL)
        pools[worldHolder] = {}
    end
    HideFrom(worldHolder, DrawWorld() + 1)
end

function RouteLine:Update()
    local host = Host()
    pools[host] = pools[host] or {}
    if activeHost and activeHost ~= host then HideFrom(activeHost, 1) end
    activeHost = host
    HideFrom(host, Draw(host) + 1)
end

function RouteLine:Init()
    if self.driver or not (Minimap and Minimap.CreateLine) then return end
    local driver = CreateFrame("Frame")
    self.driver = driver
    local waited = 0
    driver:SetScript("OnUpdate", function(_, elapsed)
        waited = waited + elapsed
        if waited < INTERVAL then return end
        waited = 0
        RouteLine:Update()
        RouteLine:UpdateWorld()
    end)
end
