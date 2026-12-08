-- Beacon.lua
local addonName, addonTable = ...
local Beacon = addonTable.Beacon
local Engine = addonTable.Engine
local PathPlanner = addonTable.PathPlanner
local Helpers = addonTable.Helpers
local Brand = addonTable.BrandStyle
local Compass = addonTable.FamilyCompass

local frame = nil
local compass = nil -- the family arrow (FamilyCompass.lua)
local walker = nil -- Shortest Path's walk to the stop, when it is installed (ShortestRoute.lua)
local updateInterval = 0.05 -- 20 FPS for smoothness

local PATH_CHECK_INTERVAL = 0.5 -- how often to judge "closer or farther", not every tick (avoids jitter)
local PATH_DEADBAND_YARDS = 1.5 -- ignore tiny fluctuations smaller than this
local pathCheckTimer = 0
local lastPathDistance = nil
local isOnPath = true
local ON_PATH_COLOR = { 0.25, 0.95, 0.35 }
local OFF_PATH_COLOR = { 0.95, 0.25, 0.25 }

-- The three family arrows (FamilyCompass.LOOKS). A style saved by an older version
-- (the medallion compass, chevron and so on) becomes Open arc.
Beacon.ARROW_STYLES, Beacon.ARROW_STYLE_LABELS = {}, {}
for _, look in ipairs(Compass.LOOKS) do
    Beacon.ARROW_STYLES[#Beacon.ARROW_STYLES + 1] = look.key
    Beacon.ARROW_STYLE_LABELS[look.key] = look.name
end

function Beacon:ArrowLook()
    local saved = XalsXRDB and XalsXRDB.compassArrowStyle
    return Beacon.ARROW_STYLE_LABELS[saved] and saved or Beacon.ARROW_STYLES[1]
end

-- The silver art keeps its own color unless progress coloring tints it.
local function Tint(color)
    if color then
        compass.head:SetVertexColor(color[1], color[2], color[3])
    else
        compass.head:SetVertexColor(1, 1, 1)
    end
end

local ARROW_AREA = 122 -- the arrow's square at 100%, which is also what you drag

-- Applies whichever arrow style, scale and text size are picked. Safe to call any time,
-- including before the frame exists yet (no-op in that case).
function Beacon:ApplyArrowStyle()
    if not compass then return end
    local scale = (XalsXRDB and XalsXRDB.arrowScale) or 1
    frame:SetSize(ARROW_AREA * scale, ARROW_AREA * scale)
    compass:Reset()
    compass:Layout(scale, (XalsXRDB and XalsXRDB.arrowTextScale) or 1)
    compass:SetLook(self:ArrowLook())
    self:Retarget()
end

function Beacon:ApplyTextScale()
    self:ApplyArrowStyle()
end

function Beacon:Init()
    if frame then return end
    
    -- Create the main frame
    frame = CreateFrame("Frame", "XalsXRCompassFrame", UIParent, "BackdropTemplate")
    frame:SetSize(70, 70)
    
    -- Configure dragging and position
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    
    local pos = XalsXRDB.compassPosition
    if pos and pos.y == 100 and pos.x == 0 and pos.point == "CENTER" then
        pos.y = 180
    end
    pos = Helpers.SanitizePoint(pos, { point = "CENTER", x = 0, y = 180 })
    XalsXRDB.compassPosition = pos
    frame:ClearAllPoints()
    frame:SetPoint(pos.point, UIParent, pos.point, pos.x, pos.y)
    
    frame:SetScript("OnDragStart", function(self)
        self:StartMoving()
    end)
    
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, _, x, y = self:GetPoint()
        if Helpers.IsValidPoint({ point = point, x = x, y = y }) then
            XalsXRDB.compassPosition = { point = point, x = x, y = y }
        end
        -- If GetPoint() came back malformed (interrupted drag), leave the last
        -- known-good saved position alone rather than saving something broken.
    end)
    
    -- Right-click to skip the current node
    frame:SetScript("OnMouseUp", function(self, button)
        if button == "RightButton" then
            PathPlanner:SkipPin()
        end
    end)
    
    -- Explanatory tooltip
    frame:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("|cff00ccffXal's XR: Beacon|r")
        GameTooltip:AddLine("Drag with |cff00ff00Left-Click|r to move.")
        GameTooltip:AddLine("|cffff9900Right-Click|r to skip this node.")
        GameTooltip:Show()
    end)
    frame:SetScript("OnLeave", function(self)
        GameTooltip:Hide()
    end)
    
    compass = Compass.New(frame, Compass.ROUTE_CENTER, true)
    Beacon:ApplyArrowStyle()

    frame:Hide()

    -- Update loop runs on its OWN frame, deliberately never hidden - if it lived
    -- on `frame` itself, WoW simply stops firing OnUpdate on a hidden frame,
    -- which would silently stop route progression (the auto-advance check)
    -- entirely whenever the arrow itself is hidden, e.g. while TomTom is
    -- handling navigation instead. The visual arrow updates inside
    -- RunUpdateLoop still only apply while `frame` is actually shown; only the
    -- distance-check/auto-advance logic needs to keep running regardless.
    local driver = CreateFrame("Frame")
    local elapsedTimer = 0
    driver:SetScript("OnUpdate", function(self, elapsed)
        elapsedTimer = elapsedTimer + elapsed
        if elapsedTimer >= updateInterval then
            elapsedTimer = 0
            Beacon:RunUpdateLoop()
        end
    end)
end

function Beacon:Show()
    if not frame then self:Init() end
    frame:Show()
    self:Retarget()
end

function Beacon:Hide()
    if not frame then self:Init() end
    if walker then walker:Clear() end
    frame:Hide()
end

-- the bends of the walk being followed, for the route line
function Beacon:WalkBends(mapID)
    return walker and walker:Bends(mapID) or {}
end

function Beacon:Retarget()
    if not frame or not frame:IsShown() then return end

    local target = PathPlanner:CurrentStop()
    if not target then
        self:Hide()
        return
    end
    
    local NODE_LABELS = { mixed = "Mixed", mine = "Mine", herb = "Herb", lumber = "Lumber" }
    local nodeLabel = NODE_LABELS[target.type] or "Node"
    local total = #PathPlanner.currentPath
    local index = PathPlanner.stopCursor
    local memberCount = target.members and #target.members or 1
    local text
    if memberCount > 1 then
        text = string.format("%s (%d/%d)  ·  %d known nodes", nodeLabel, index, total, memberCount)
    else
        text = string.format("%s (%d/%d)", nodeLabel, index, total)
    end
    compass:SetName(text)
    
    -- New target: don't judge progress against the previous node's distance
    lastPathDistance = nil
    pathCheckTimer = 0
end

function Beacon:RunUpdateLoop()
    if not PathPlanner:InProgress() then
        self:Hide()
        return
    end

    local mapID = C_Map.GetBestMapForUnit("player")
    if not mapID then return end

    -- Redundant, tick-level safety net (don't rely solely on the zone-change
    -- EVENT to catch this) - if the player's current map no longer matches
    -- the map the route was actually plotted under, every distance/bearing
    -- calculation below would be comparing two different coordinate spaces,
    -- producing a nonsense number instead of erroring outright. PAUSES
    -- rather than cancels (see PathPlanner:CheckZone) - a brief zone-boundary
    -- clip shouldn't force a full replot.
    PathPlanner:CheckZone()
    if PathPlanner.paused then
        return
    end

    local px, py = nil, nil
    if Engine.HBD then
        px, py = Engine.HBD:GetPlayerZonePosition()
    end
    
    if not px or not py then
        local position = C_Map.GetPlayerMapPosition(mapID, "player")
        if position then
            px, py = position:GetXY()
        end
    end
    
    if not px or not py then return end
    
    local target = PathPlanner:CurrentStop()
    if not target then return end
    
    local distance = nil
    local deltaX, deltaY = nil, nil
    
    -- Raw normalized-coordinate delta, computed regardless of whether
    -- HereBeDragons is installed - doubles as the fallback below AND as a
    -- sanity check on HBD's own answer.
    local rawDeltaX, rawDeltaY = target.x - px, py - target.y
    local approxDistance = math.sqrt(rawDeltaX^2 + rawDeltaY^2) * Helpers.FALLBACK_YARDS_PER_UNIT

    -- Preferred source (2026-10-23): Blizzard's own map-to-world conversion,
    -- which no other addon's bundled library can interfere with. Already in
    -- real yards and built from the same coordinates as the raw delta, so the
    -- HereBeDragons sanity checks below don't apply to it.
    local fromBlizzard = false
    do
        local zd, zdx, zdy = Helpers.ZoneVector(mapID, px, py, target.x, target.y)
        if zd then
            distance, deltaX, deltaY = zd, zdx, zdy
            fromBlizzard = true
        end
    end

    if not fromBlizzard and Engine.HBD then
        -- Was missing the destination zone ID (GetZoneDistance takes
        -- oZone, oX, oY, dZone, dX, dY - 6 args) - target.x was silently
        -- sliding into the dZone slot instead. Always fell through to the
        -- yards-per-unit fallback below instead of HereBeDragons' real
        -- calc. mapID for both sides is correct here: PathPlanner:CheckZone
        -- (called just above) already pauses the route the moment the
        -- player's map diverges from the one the route was plotted under,
        -- so by this point they're guaranteed to match. Found during the
        -- 2026-08-17 border audit, fixed on request.
        distance, deltaX, deltaY = Engine.HBD:GetZoneDistance(mapID, px, py, mapID, target.x, target.y)
    end

    -- Sanity check confirmed needed 2026-09-30, same root cause as
    -- PathPlanner.lua's MAX_CLUSTER_COORD_DELTA cap: HBD's per-zone
    -- calibration can be missing or badly wrong for a given zone (a real
    -- player report on Classic Era Hardcore showed the arrow pointing
    -- thousands of yards toward nothing, and distance climbing while
    -- walking toward the target instead of shrinking - exactly what a bad
    -- yards-per-unit conversion for that specific zone would produce). If
    -- HBD's answer and the raw-coordinate approximation disagree by more
    -- than 3x in either direction, HBD's number for this zone can't be
    -- trusted - fall back to the approximation instead, which is always at
    -- least internally consistent (monotonic as you approach the target)
    -- even if less precise.
    -- Skipped when approxDistance is tiny (near-arrival) - a 3x ratio check
    -- is meaningless noise at that range and would reject a genuinely
    -- correct, small HBD distance for no reason.
    if not fromBlizzard and distance and approxDistance > 15
        and (distance > approxDistance * 3 or distance < approxDistance / 3) then
        distance = nil
    end

    -- Direction check, same idea (2026-10-11): a second Classic player report
    -- showed the arrow pointing the wrong way, not just a bad distance, with
    -- any of several unrelated addons loaded (all of which bundle their own
    -- copy of HereBeDragons, so whichever copy loads can be a stale one with
    -- bad Classic zone data). A wrong-way vector can still have a believable
    -- length, so the distance test alone misses it. Compare HBD's heading
    -- against the raw-coordinate heading: zones aren't square so the two
    -- never match exactly (a few tens of degrees at worst), but past ~72
    -- degrees apart HBD's answer is garbage.
    if not fromBlizzard and distance and deltaX and deltaY and approxDistance > 15 then
        local hbdLen = math.sqrt(deltaX^2 + deltaY^2)
        local rawLen = math.sqrt(rawDeltaX^2 + rawDeltaY^2)
        if hbdLen > 0 and rawLen > 0
            and (deltaX * rawDeltaX + deltaY * rawDeltaY) / (hbdLen * rawLen) < 0.3 then
            distance = nil
        end
    end

    -- Fallback if HereBeDragons can't calculate distances, or its answer
    -- failed the sanity check above.
    if not distance or not deltaX or not deltaY then
        deltaX, deltaY = rawDeltaX, rawDeltaY
        distance = approxDistance
    end
    
    -- Arrival check runs regardless of whether the arrow itself is visible -
    -- route progression can't depend on the visual arrow being shown, since
    -- e.g. TomTom may be handling navigation instead while this stays hidden.
    local advanceDistance = (XalsXRDB and XalsXRDB.autoAdvanceDistance) or 50
    -- A route built from live nodes only counts a stop as reached once you're within
    -- the node highlight's reach; at the normal distance every live node near you
    -- would be skipped at once and the route would end before you got anywhere.
    if PathPlanner.pathTypeFilter and PathPlanner.pathTypeFilter.live then
        advanceDistance = math.min(advanceDistance, 15)
    end
    if distance <= advanceDistance then
        -- Arriving at a live node: if it isn't gathered in a few seconds it was never there.
        if PathPlanner.pathTypeFilter and PathPlanner.pathTypeFilter.live then
            local reached = PathPlanner:CurrentStop()
            if reached and PathPlanner.pathMapID and addonTable.Markers.ExpectGatherAt then
                addonTable.Markers:ExpectGatherAt(PathPlanner.pathMapID, reached.x, reached.y)
            end
        end
        PathPlanner:StepForward()
        return
    end
    
    -- Everything below here is purely visual (arrow color/rotation, distance
    -- text) - only worth doing while the arrow is actually shown.
    if not frame or not frame:IsShown() then return end
    
    -- With a walk to follow, point at its next bend and count the yards along it.
    if not walker and addonTable.ShortestRoute.Follower then
        walker = addonTable.ShortestRoute:Follower("XalsXpeditedRoutes-Compass")
    end
    if walker then
        local north, west, after = walker:Step(mapID, target.x, target.y)
        if north then
            deltaX, deltaY = -west, north
            distance = math.sqrt(north * north + west * west) + after
        end
    end

    -- Display the distance in yards
    compass:SetYards(string.format("%.0f yd", distance))
    
    -- Green when the distance to target is shrinking (on path), red when it's
    -- growing (off path) - checked every half-second rather than every tick so
    -- normal minor position jitter doesn't flicker the color back and forth.
    if XalsXRDB and XalsXRDB.arrowProgressColor ~= false then
        pathCheckTimer = pathCheckTimer + updateInterval
        if pathCheckTimer >= PATH_CHECK_INTERVAL then
            pathCheckTimer = 0
            if lastPathDistance then
                local delta = distance - lastPathDistance
                if delta < -PATH_DEADBAND_YARDS then
                    isOnPath = true
                elseif delta > PATH_DEADBAND_YARDS then
                    isOnPath = false
                end
                -- else: no significant change - keep whatever state it already was
            end
            lastPathDistance = distance
            Tint(isOnPath and ON_PATH_COLOR or OFF_PATH_COLOR)
        end
    else
        Tint(nil)
    end
    
    -- The arrow texture points "up" (north, 0 degrees) by default. SetRotation()
    -- spins textures counterclockwise for positive radians, and both
    -- GetPlayerFacing() and our own bearing-to-target calculation increase
    -- counterclockwise too - so pointing the arrow at the target means undoing
    -- both of those rotations together.
    local playerFacing = GetPlayerFacing()
    if not playerFacing then return end
    
    local bearingToTarget = math.atan2(deltaX, deltaY)
    local totalRotationNeeded = playerFacing + bearingToTarget
    compass:Point(-totalRotationNeeded)
end
