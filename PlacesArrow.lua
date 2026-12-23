-- PlacesArrow.lua
-- SHARED between Xal's Xpedited Routes and Xal's Places. MASTER COPY:
-- D:\WoW_Addons\Dev\Assets\Places\ - edit it there, then run sync.ps1. Anything that
-- differs between the two addons comes from each one's PlacesHost.lua.
--
-- The family compass for Places (the same arrow as Xal's Quest Compass, with the Routes
-- map in the middle): an arrowhead circling the map medallion to point the way, the yards and
-- the place underneath, and the walk drawn on the world map and the minimap. Xal's Bearings
-- works the walk out first (its public walk-path call), PathLab if Bearings isn't installed,
-- then Shortest Path Forever, all without starting a journey of their own, so Polestar's
-- arrow, and anyone else's, carries on beside ours. With none of them it points straight at
-- the place.
--
-- Settings, in the host's db().places:
--   compass = false    use the older waypoint behavior instead (the compass is on by default)
--   pathStyle          "line" (default) or "dots"
--   arrowPos = {x,y}   where the compass sits, from the middle of the screen
local addonName, addonTable = ...
local Arrow = {}
addonTable.PlacesArrow = Arrow

local Compass = addonTable.FamilyCompass -- the shared look (FamilyCompass.lua)

local Host = addonTable.PlacesHost
local OWNER = Host.title

local FOLLOW_EVERY = 0.1 -- seconds between checks of where you are on the walk
local REACHED = 8 -- yards: this close to a bend, the arrow moves on to the next
local ARRIVED = 15 -- yards: this close to the place, you're there
local OFF_WALK = 30 -- yards: this far from the walk, a new one is asked for
local PLAN_WAIT = 3 -- seconds between asking for a walk
local PLAN_GIVE_UP = 30 -- seconds to wait on one before asking again
local DEFAULT_X, DEFAULT_Y = -220, 160 -- left of the gathering compass's default spot

local WorldOf -- continent, north, west for a place on a map (below)
local routerName = "Shortest Path" -- who worked out the walk, for what is said in chat
local guide -- the frame on screen
local driver -- ticks while we're pointing the way
local place -- the destination as a map and 0-1 x, y, for asking for walks
local goal -- the destination in the world: continent, north, west
local title -- what's being walked to
local walk -- the walk's points from Shortest Path, ending at the goal
local nextPoint = 1 -- the point of the walk being headed to
local bend -- what the arrow points at now
local route = 0 -- counts destinations, so a late answer for an earlier one is ignored
local cancelPlan -- stops the walk being worked out
local plannedAt = 0
local planning = false -- a walk has been asked for and hasn't come yet
local toldWhy -- the last reason said in chat for having no walk
local mapLayer -- our path on the world map
local mapPool = { lines = {}, dots = {} }
local miniLayer -- our path on the minimap
local miniPool = { lines = {}, dots = {} }
local shownYards
local sinceFollow = 0

local function Say(text)
    print("|cff00ccff" .. Host.chat .. ":|r " .. text)
end

local function Saved()
    local db = Host.db()
    if not db then return nil end
    db.places = type(db.places) == "table" and db.places or {}
    return db.places
end

local function API()
    -- Xal's Bearings first, when it is installed: it works the walk out on its own good map, no trip started
    local bearings = _G.XalsBearingsAPI
    if type(bearings) == "table" and type(bearings.WalkPath) == "function" then
        routerName = "Xal's Bearings"
        return { WalkPath = function(owner, _, spot, done)
            local continent, north, west = WorldOf(spot)
            if not continent then return nil, "no world position" end
            return bearings.WalkPath(owner, continent, north, west, done)
        end }
    end
    -- PathLab next, when Bearings isn't installed: it plans on foot and hands back the walk in world yards
    local pathlab = _G.PathlabAPI
    if type(pathlab) == "table" and type(pathlab.FindWorldPath) == "function" then
        routerName = "PathLab"
        return { WalkPath = function(_, _, spot, done)
            local continent, north, west = WorldOf(spot)
            if not continent then return nil, "no world position" end
            local fromNorth, fromWest, _, here = UnitPosition("player")
            if not fromNorth or here ~= continent then return nil, "not on the same continent" end
            local dropped = false
            local ok, accepted, why = pcall(pathlab.FindWorldPath, continent, fromNorth, fromWest, north, west, function(path, reason)
                if dropped then return end
                if not path then done(nil, reason) return end
                local points = {}
                for _, p in ipairs(path.points or {}) do -- PathLab gives yards north and west, as UnitPosition does
                    points[#points + 1] = { continent = path.map or continent, north = p.x, west = p.y }
                end
                done({ points = points })
            end)
            if not ok then return nil, accepted end
            if not accepted then return nil, why end -- refused: why is the reason
            return function() dropped = true end
        end }
    end
    routerName = "Shortest Path"
    local spf = _G.ShortestPathForever
    local api = type(spf) == "table" and spf.API
    if type(api) == "table" and type(api.WalkPath) == "function" then return api end
    return nil
end

function Arrow:IsEnabled()
    local s = Saved()
    return not (s and s.compass == false)
end

function Arrow:IsActive()
    return goal ~= nil
end

function Arrow:GetPathStyle()
    local s = Saved()
    return (s and s.pathStyle == "dots") and "dots" or "line"
end

function Arrow:SetPathStyle(style)
    local s = Saved()
    if s then s.pathStyle = style == "dots" and "dots" or nil end
end

-- Which silver arrow is picked, in an addon that carries them (PlacesHost.arrowLooks).
function Arrow:GetLook()
    local s = Saved()
    for _, look in ipairs(Compass.LOOKS) do
        if s and s.look == look.key then return look.key end
    end
    return Compass.LOOKS[1].key
end

function Arrow:SetLook(key)
    local s = Saved()
    if s then s.look = key end
    if guide then guide.view:SetLook(self:GetLook()) end
end

--------------------------------------------------------------------------------
-- The frame on screen
--------------------------------------------------------------------------------

local function SavePosition(self)
    self:StopMovingOrSizing()
    local cx, cy = self:GetCenter()
    local ux, uy = UIParent:GetCenter()
    local s = Saved()
    if s and cx and ux then s.arrowPos = { x = cx - ux, y = cy - uy } end
end

local function CreateGuide()
    guide = CreateFrame("Frame", Host.frame .. "Compass", UIParent)
    guide:SetSize(Compass.SIZE, Compass.SIZE)
    guide:SetFrameStrata("MEDIUM")
    guide:SetMovable(true)
    guide:SetClampedToScreen(true)
    guide:EnableMouse(true)
    guide:RegisterForDrag("LeftButton")
    guide:SetScript("OnDragStart", guide.StartMoving)
    guide:SetScript("OnDragStop", SavePosition)
    guide:SetScript("OnMouseUp", function(_, button)
        if button ~= "RightButton" then return end
        local Places = addonTable.Places
        if Places and Places.ClearTarget then Places:ClearTarget() else Arrow:Stop() end -- clears the pin and TomTom too
    end)
    guide:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("|cff00ccff" .. Host.tooltip .. "|r")
        if title then GameTooltip:AddLine(title, 1, 1, 1, true) end
        GameTooltip:AddLine("Drag with |cff00ff00Left-Click|r to move.")
        GameTooltip:AddLine("|cffff9900Right-Click|r to cancel.")
        GameTooltip:Show()
    end)
    guide:SetScript("OnLeave", function() GameTooltip:Hide() end)
    guide:Hide()

    local s = Saved()
    local pos = s and s.arrowPos
    local x = pos and tonumber(pos.x) or DEFAULT_X
    local y = pos and tonumber(pos.y) or DEFAULT_Y
    guide:SetPoint("CENTER", UIParent, "CENTER", x, y)

    guide.view = Compass.New(guide, Compass.PLACES_CENTER, true)
    if Host.arrowLooks then guide.view:SetLook(Arrow:GetLook()) end

    -- "Next": lead me to the next nearest one of the same kind (Places:GoToNext)
    local Brand = addonTable.BrandStyle
    local skip = CreateFrame("Button", nil, guide)
    skip:SetSize(46, 22)
    skip:SetPoint("LEFT", guide, "RIGHT", 26, 0)
    local fill = skip:CreateTexture(nil, "BACKGROUND")
    fill:SetAllPoints()
    fill:SetColorTexture(0.05, 0.05, 0.07, 0.85)
    local lr, lg, lb = Compass.LineColor()
    for _, edge in ipairs({ { "TOPLEFT", "TOPRIGHT", true }, { "BOTTOMLEFT", "BOTTOMRIGHT", true },
                            { "TOPLEFT", "BOTTOMLEFT", false }, { "TOPRIGHT", "BOTTOMRIGHT", false } }) do
        local line = skip:CreateTexture(nil, "BORDER")
        line:SetColorTexture(lr, lg, lb, 0.9)
        line:SetPoint(edge[1])
        line:SetPoint(edge[2])
        if edge[3] then line:SetHeight(1) else line:SetWidth(1) end
    end
    local words = skip:CreateFontString(nil, "OVERLAY")
    words:SetFont((Brand and Brand.BODY_SEMIBOLD_FONT_PATH) or "Fonts\\FRIZQT__.TTF", 12, "")
    words:SetPoint("CENTER", 0, 0)
    words:SetText("Next")
    words:SetTextColor(1, 1, 1, 1)
    skip:SetScript("OnEnter", function(self)
        fill:SetColorTexture(0.16, 0.16, 0.2, 0.95)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("|cff00ccff" .. Host.tooltip .. "|r")
        GameTooltip:AddLine("Lead me to the next nearest one.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    skip:SetScript("OnLeave", function()
        fill:SetColorTexture(0.05, 0.05, 0.07, 0.85)
        GameTooltip:Hide()
    end)
    skip:SetScript("OnClick", function()
        local Places = addonTable.Places
        if Places and Places.GoToNext then Places:GoToNext() end
    end)
end

--------------------------------------------------------------------------------
-- Following the walk
--------------------------------------------------------------------------------

-- Continent, yards north, yards west for a place on a map.
function WorldOf(spot)
    if not (C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D) then return nil end
    local ok, continent, world = pcall(C_Map.GetWorldPosFromMapPos, spot.map, CreateVector2D(spot.x, spot.y))
    if not (ok and continent and world) then return nil end
    local north, west = world:GetXY()
    return continent, north, west
end

local function Yards(north, west, point)
    return math.sqrt((point.north - north) ^ 2 + (point.west - west) ^ 2)
end

-- Says in chat why there's no walk to follow, once for each new reason.
local function Report(why)
    if why == "combat" or why == "loading" or why == toldWhy then return end
    toldWhy = why
    Say(string.format("%s couldn't plan a walk (%s), so the compass points straight there.", routerName, tostring(why)))
end

-- Takes up a walk Shortest Path worked out.
local function TakeWalk(path)
    local points = {}
    for _, p in ipairs(path.points or {}) do -- a walk from Xal's Bearings, already in world yards
        points[#points + 1] = { continent = p.continent, north = p.north, west = p.west }
    end
    if #points > 0 and Yards(goal.north, goal.west, points[#points]) < 1 then points[#points] = nil end
    for _, waypoint in ipairs(path.waypoints or {}) do
        local continent, north, west = WorldOf(waypoint)
        if continent then
            points[#points + 1] = { continent = continent, north = north, west = west }
        end
    end
    points[#points + 1] = { continent = goal.continent, north = goal.north, west = goal.west }
    -- The yards still to walk once each point is reached.
    points[#points].after = 0
    for i = #points - 1, 1, -1 do
        points[i].after = points[i + 1].after + Yards(points[i].north, points[i].west, points[i + 1])
    end
    walk, nextPoint, toldWhy = points, 1, nil
end

-- Asks for a walk from where you stand to the place. It takes a moment, and is
-- refused in combat; until it comes the arrow points straight there.
local function Plan()
    local api = API()
    if not api then return end
    plannedAt = GetTime()
    local asked = route
    planning = true
    local ok, cancel, why = pcall(api.WalkPath, OWNER, "player", place, function(path, reason)
        if asked ~= route then return end
        planning = false
        if path then TakeWalk(path) else Report(reason) end
    end)
    if ok and cancel then
        cancelPlan = cancel
    else
        planning = false
        Report(ok and why or cancel)
    end
end

-- Finds where you are on the walk, and asks for a new one if you've left it.
local function Follow(north, west)
    -- Asking again drops the walk being worked out, so one in progress is left to finish.
    local waited = GetTime() - plannedAt >= (planning and PLAN_GIVE_UP or PLAN_WAIT)
    if not walk then
        bend = goal
        if waited then Plan() end
        return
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
    nextPoint, bend = ahead, walk[ahead]
    if nearest > OFF_WALK and waited then Plan() end
end

--------------------------------------------------------------------------------
-- Painting a path, as a line or as dots
--------------------------------------------------------------------------------

-- Screen units: the line and its dark edge, a dot and its rim, and from one dot to the next.
local MAP_SIZE = { line = 5, edge = 9, dot = 7, rim = 11, gap = 15 }
local MINI_SIZE = { line = 3, edge = 5, dot = 4, rim = 6, gap = 8 }
local MOST_DOTS = 600
local ROUND = "Interface\\CharacterFrame\\TempPortraitAlphaMask"

-- The trail's colors. Where the silver arrows are carried it is crimson with a silver edge
-- and ends in their gem; otherwise the arrowhead's gold with a dark edge.
local GEM_MARK = "Interface\\AddOns\\" .. addonName .. "\\Textures\\Arrow\\GemMark"
local EDGE = Host.arrowLooks and { 0.84, 0.86, 0.91 } or { 0.04, 0.03, 0.04 }

local function TrailColor()
    if Host.arrowLooks then return 0.78, 0.13, 0.19 end
    return Compass.LineColor()
end

-- The gem at the end of the trail.
local function MarkEnd(pool, layer, anchor, x, y, size)
    if not Host.arrowLooks then return end
    if not pool.mark then
        pool.mark = layer:CreateTexture(nil, "OVERLAY", nil, 3)
        pool.mark:SetTexture(GEM_MARK)
    end
    pool.mark:SetSize(size, size)
    pool.mark:ClearAllPoints()
    pool.mark:SetPoint("CENTER", layer, anchor, x, y)
    pool.mark:Show()
end

local function ClearPool(pool)
    if pool.mark then pool.mark:Hide() end
    for _, list in ipairs({ pool.lines, pool.dots }) do
        for _, pair in ipairs(list) do
            pair.edge:Hide()
            pair.line:Hide()
        end
    end
end

-- segments are { x1, y1, x2, y2 } from the layer's anchor point; unit turns a
-- screen unit into the layer's own.
local function Paint(pool, layer, anchor, segments, size, unit, style)
    ClearPool(pool)
    local r, g, b = TrailColor()
    local used = 0
    local function Dot(x, y, inner, outer)
        used = used + 1
        local pair = pool.dots[used]
        if not pair then
            pair = { edge = layer:CreateTexture(nil, "BORDER", nil, 1), line = layer:CreateTexture(nil, "OVERLAY", nil, 1) }
            pair.edge:SetTexture(ROUND)
            pair.line:SetTexture(ROUND)
            pool.dots[used] = pair
        end
        for _, part in ipairs({ { pair.edge, outer }, { pair.line, inner } }) do
            part[1]:SetSize(part[2] * unit, part[2] * unit)
            part[1]:ClearAllPoints()
            part[1]:SetPoint("CENTER", layer, anchor, x, y)
            part[1]:Show()
        end
        pair.edge:SetVertexColor(EDGE[1], EDGE[2], EDGE[3])
        pair.line:SetVertexColor(r, g, b)
    end

    if style == "dots" then
        local total = 0
        for _, s in ipairs(segments) do
            total = total + math.sqrt((s[3] - s[1]) ^ 2 + (s[4] - s[2]) ^ 2)
        end
        local gap = math.max(size.gap * unit, total / MOST_DOTS)
        -- Spaced from the far end, so the dots stay put as you walk.
        local at = 0
        for i = #segments, 1, -1 do
            local s = segments[i]
            local length = math.sqrt((s[3] - s[1]) ^ 2 + (s[4] - s[2]) ^ 2)
            while length > 0 and at <= length do
                local t = at / length
                Dot(s[3] + (s[1] - s[3]) * t, s[4] + (s[2] - s[4]) * t, size.dot, size.rim)
                at = at + gap
            end
            at = at - length
        end
        return
    end

    for i, s in ipairs(segments) do
        local pair = pool.lines[i]
        if not pair then
            pair = { edge = layer:CreateLine(nil, "BORDER"), line = layer:CreateLine(nil, "OVERLAY") }
            pool.lines[i] = pair
        end
        pair.edge:SetColorTexture(EDGE[1], EDGE[2], EDGE[3])
        pair.line:SetColorTexture(r, g, b)
        pair.edge:SetThickness(size.edge * unit)
        pair.line:SetThickness(size.line * unit)
        for _, piece in ipairs({ pair.edge, pair.line }) do
            piece:SetStartPoint(anchor, layer, s[1], s[2])
            piece:SetEndPoint(anchor, layer, s[3], s[4])
            piece:Show()
        end
        -- A round cap where pieces meet, so bends have no notches.
        Dot(s[1], s[2], size.line, size.edge)
        Dot(s[3], s[4], size.line, size.edge)
    end
end

-- A short sample of a path style, for the settings buttons.
function Arrow:PreviewPath(frame, style)
    frame.pool = frame.pool or { lines = {}, dots = {} }
    local points = { { -54, -10 }, { -32, -4 }, { -12, 10 }, { 12, 7 }, { 30, -9 }, { 54, 6 } }
    local segments = {}
    for i = 2, #points do
        segments[#segments + 1] = { points[i - 1][1], points[i - 1][2], points[i][1], points[i][2] }
    end
    Paint(frame.pool, frame, "CENTER", segments, MAP_SIZE, 1, style)
end

--------------------------------------------------------------------------------
-- The path on the world map
--------------------------------------------------------------------------------

-- Trims a segment, in map fractions, to the part on the map.
local function Clip(x1, y1, x2, y2)
    local from, to = 0, 1
    local dx, dy = x2 - x1, y2 - y1
    for _, side in ipairs({ { -dx, x1 }, { dx, 1 - x1 }, { -dy, y1 }, { dy, 1 - y1 } }) do
        local p, q = side[1], side[2]
        if p == 0 then
            if q < 0 then return nil end
        elseif p < 0 then
            from = math.max(from, q / p)
        else
            to = math.min(to, q / p)
        end
    end
    if from > to then return nil end
    return x1 + from * dx, y1 + from * dy, x1 + to * dx, y1 + to * dy
end

-- OpenMap (the seamless world map addon) places things its own way while it is
-- stitching zones together; its public API says where, and how high its art reaches.
local function Stitched()
    local api = _G.OpenMapAPI
    if type(api) == "table" and api.major == 1 and (api.version or 0) >= 2 and api.IsStitched and api.IsStitched() == true then
        return api
    end
end

-- Where a point sits on the map being shown, as fractions of it.
local function OnMap(point, mapID, stitched)
    if stitched then
        local ok, x, y = pcall(stitched.CanvasFromWorldPos, point.continent, point.north, point.west)
        if ok and type(x) == "number" and type(y) == "number" then return x, y end
        return nil
    end
    local shown, position = C_Map.GetMapPosFromWorldPos(point.continent, CreateVector2D(point.north, point.west), mapID)
    if shown == mapID and position then return position:GetXY() end
end

-- From you, along what's left of the walk (straight there until it comes).
local function Ahead(north, west, continent)
    local points = {}
    if north and continent == goal.continent then
        points[1] = { continent = continent, north = north, west = west }
    end
    if walk then
        for i = nextPoint, #walk do points[#points + 1] = walk[i] end
    else
        points[#points + 1] = goal
    end
    return points
end

local function DrawLine()
    ClearPool(mapPool)
    if not goal then return end
    local mapID = WorldMapFrame:GetMapID()
    local north, west, _, continent = UnitPosition("player")
    local scale = WorldMapFrame:GetCanvasScale()
    if not (mapID and scale and scale > 0) then return end
    local width, height = mapLayer:GetWidth(), mapLayer:GetHeight()
    local points = Ahead(north, west, continent)

    local stitched = Stitched()
    local art = stitched and stitched.ArtTopLevel and stitched.ArtTopLevel()
    if art and mapLayer:GetFrameLevel() <= art then mapLayer:SetFrameLevel(art + 1) end

    local segments = {}
    for i = 2, #points do
        local x1, y1 = OnMap(points[i - 1], mapID, stitched)
        local x2, y2 = OnMap(points[i], mapID, stitched)
        if x1 and x2 and points[i - 1].continent == points[i].continent then
            -- The stitched map runs past the canvas; the game's own map stops at it.
            local ax, ay, bx, by = x1, y1, x2, y2
            if not stitched then ax, ay, bx, by = Clip(x1, y1, x2, y2) end
            if ax then
                segments[#segments + 1] = { ax * width, -ay * height, bx * width, -by * height }
            end
        end
    end
    Paint(mapPool, mapLayer, "TOPLEFT", segments, MAP_SIZE, 1 / scale, Arrow:GetPathStyle())
    local gx, gy = OnMap(goal, mapID, stitched)
    if gx and (stitched or (gx >= 0 and gx <= 1 and gy >= 0 and gy <= 1)) then
        MarkEnd(mapPool, mapLayer, "TOPLEFT", gx * width, -gy * height, 18 / scale)
    end
end

-- A plain frame on the map's canvas, redrawn while the map is open. It sits
-- under the quest pins and your own marker.
local function CreateMapLayer()
    if mapLayer or not (WorldMapFrame and WorldMapFrame.GetCanvas and WorldMapFrame.GetCanvasScale) then return end
    local canvas = WorldMapFrame:GetCanvas()
    mapLayer = CreateFrame("Frame", nil, canvas)
    mapLayer:SetAllPoints(canvas)
    local levels = WorldMapFrame.GetPinFrameLevelsManager and WorldMapFrame:GetPinFrameLevelsManager()
    local level = levels and levels.GetValidFrameLevel and levels:GetValidFrameLevel("PIN_FRAME_LEVEL_AREA_POI")
    mapLayer:SetFrameLevel(level or canvas:GetFrameLevel() + 1)
    local since = 0
    mapLayer:SetScript("OnShow", function() since = 1 end)
    mapLayer:SetScript("OnUpdate", function(_, elapsed)
        since = since + elapsed
        if since < 0.1 then return end
        since = 0
        DrawLine()
    end)
end

--------------------------------------------------------------------------------
-- The path on the minimap
--------------------------------------------------------------------------------

-- Trims a segment, in screen units from the minimap's middle, to its round face.
local function ClipRound(x1, y1, x2, y2, radius)
    local dx, dy = x2 - x1, y2 - y1
    local a = dx * dx + dy * dy
    if a == 0 then return nil end
    local b = 2 * (x1 * dx + y1 * dy)
    local c = x1 * x1 + y1 * y1 - radius * radius
    local root = b * b - 4 * a * c
    if root <= 0 then return nil end
    root = math.sqrt(root)
    local from, to = math.max(0, (-b - root) / (2 * a)), math.min(1, (-b + root) / (2 * a))
    if from >= to then return nil end
    return x1 + from * dx, y1 + from * dy, x1 + to * dx, y1 + to * dy
end

local function CreateMiniLayer()
    if miniLayer or not (Minimap and C_Minimap and C_Minimap.GetViewRadius) then return end
    miniLayer = CreateFrame("Frame", nil, Minimap)
    miniLayer:SetAllPoints(Minimap)
    miniLayer:SetFrameLevel(Minimap:GetFrameLevel() + 4)
end

local function DrawMiniLine(north, west, continent, facing)
    ClearPool(miniPool)
    if not miniLayer then return end
    local view = C_Minimap.GetViewRadius()
    local radius = miniLayer:GetWidth() / 2
    if not (view and view > 0 and radius > 0) then return end
    local scale = radius / view -- screen units to a yard
    local turned = GetCVar("rotateMinimap") == "1"
    local cosine, sine = math.cos(turned and facing or 0), math.sin(turned and facing or 0)
    local square = _G.GetMinimapShape and _G.GetMinimapShape() == "SQUARE"

    local function Spot(point)
        local dn, dw = point.north - north, point.west - west
        return -(dw * cosine - dn * sine) * scale, (dn * cosine + dw * sine) * scale
    end

    local points = Ahead(north, west, continent)
    local segments = {}
    for i = 2, #points do
        local x1, y1 = Spot(points[i - 1])
        local x2, y2 = Spot(points[i])
        local ax, ay, bx, by
        if square then
            local size = radius * 2
            local u1, v1, u2, v2 = Clip(x1 / size + 0.5, y1 / size + 0.5, x2 / size + 0.5, y2 / size + 0.5)
            if u1 then
                ax, ay, bx, by = (u1 - 0.5) * size, (v1 - 0.5) * size, (u2 - 0.5) * size, (v2 - 0.5) * size
            end
        else
            ax, ay, bx, by = ClipRound(x1, y1, x2, y2, radius)
        end
        if ax then
            segments[#segments + 1] = { ax, ay, bx, by }
        end
    end
    Paint(miniPool, miniLayer, "CENTER", segments, MINI_SIZE, 1, Arrow:GetPathStyle())
    if continent ~= goal.continent then return end
    local x, y = Spot(goal)
    local inside
    if square then
        inside = math.abs(x) <= radius and math.abs(y) <= radius
    else
        inside = x * x + y * y <= radius * radius
    end
    if inside then MarkEnd(miniPool, miniLayer, "CENTER", x, y, 12) end
end

--------------------------------------------------------------------------------
-- Starting and stopping
--------------------------------------------------------------------------------

local function Hide()
    guide:Hide()
    ClearPool(miniPool)
    guide.view:Reset()
end

local function OnUpdate(_, elapsed)
    local north, west, _, continent = UnitPosition("player")
    local facing = GetPlayerFacing()
    -- No position or facing inside instances.
    if not north or not facing or (canaccessvalue and not canaccessvalue(facing)) or continent ~= goal.continent then
        return Hide()
    end
    if Yards(north, west, goal) <= ARRIVED then
        Say("Arrived at " .. (title or "the place") .. ".")
        Arrow:Stop()
        return
    end
    sinceFollow = sinceFollow + elapsed
    if sinceFollow >= FOLLOW_EVERY or not bend then
        sinceFollow = 0
        Follow(north, west)
    end
    DrawMiniLine(north, west, continent, facing)
    local dn, dw = bend.north - north, bend.west - west
    guide.view:Point(math.atan2(dw, dn) - facing)
    local yards = math.floor(math.sqrt(dn * dn + dw * dw) + bend.after)
    if yards ~= shownYards then
        shownYards = yards
        guide.view:SetYards(yards .. " yd")
    end
    guide:Show()
end

function Arrow:Stop()
    if not goal then return end
    route = route + 1
    if cancelPlan then pcall(cancelPlan) end
    cancelPlan, place, goal, walk, bend, title = nil, nil, nil, nil, nil, nil
    planning = false
    ClearPool(mapPool)
    ClearPool(miniPool)
    if driver then driver:SetScript("OnUpdate", nil) end
    if guide then guide:Hide() end
end

-- Starts pointing to a place on a map (x, y from 0 to 1). Returns false and the
-- reason when it can't, so the caller can fall back to another way of pointing.
function Arrow:Start(map, x, y, label)
    local continent, north, west = WorldOf({ map = map, x = x, y = y })
    if not continent then return false, "the place can't be placed in the world" end

    self:Stop()
    if not guide then CreateGuide() end
    CreateMapLayer()
    CreateMiniLayer()
    place = { map = map, x = x, y = y }
    goal = { continent = continent, north = north, west = west, after = 0 }
    title = label
    guide.view:Reset()
    guide.view:SetName(label)
    guide.view:SetYards("")
    toldWhy, shownYards, sinceFollow, plannedAt = nil, nil, 0, 0
    Plan()
    if not driver then driver = CreateFrame("Frame") end
    driver:SetScript("OnUpdate", OnUpdate)
    return true
end

function Arrow:SetEnabled(on)
    local s = Saved()
    if not s then return end
    s.compass = (not on) and false or nil
    if not on then self:Stop() end
end
