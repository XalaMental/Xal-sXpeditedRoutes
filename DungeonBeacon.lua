-- DungeonBeacon.lua
-- Xal's Xpedited Routes
--
-- Dungeon nav's own on-screen compass arrow - fully independent from
-- Beacon.lua (the gathering-route arrow). They used to share one frame,
-- which meant the two systems had to actively negotiate who "owns" it (a
-- HasFixedTarget/supersede check) - a real bug surfaced live 2026-08-17
-- where the mining route's own zone-pause logic was hiding the dungeon
-- arrow just because dungeon-nav travel crossed a zone unrelated to the
-- mining route. Splitting them into separate widgets removes that whole
-- class of bug: there's nothing shared left to fight over. Seeing both
-- arrows on screen at once (a gathering route AND a dungeon trip active
-- together) is fine and expected, not a bug - confirmed 2026-08-17.
local addonName, addonTable = ...
local DungeonBeacon = addonTable.DungeonBeacon
local Engine = addonTable.Engine
local Helpers = addonTable.Helpers
local Brand = addonTable.BrandStyle

local frame, compass, textDistance, textNode
local walker = nil -- Shortest Path's walk, when it is installed (ShortestRoute.lua)
local target = nil -- { uiMapID, x, y, label }
local updateInterval = 0.05 -- matches Beacon's own tick rate

local ARROW_AREA = 122 -- the family arrow's square
local ARRIVAL_YARDS = 15

function DungeonBeacon:Init()
    if frame then return end

    frame = CreateFrame("Frame", "XalsXRDungeonCompassFrame", UIParent)
    frame:SetSize(ARROW_AREA, ARROW_AREA)

    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")

    -- Own saved position, offset from the gathering compass's own default
    -- (y=180) so the two don't spawn stacked directly on top of each other
    -- the first time both are ever shown together.
    local pos = Helpers.SanitizePoint(XalsXRDB and XalsXRDB.dungeonCompassPosition,
        { point = "CENTER", x = 0, y = 100 })
    if XalsXRDB then XalsXRDB.dungeonCompassPosition = pos end
    frame:ClearAllPoints()
    frame:SetPoint(pos.point, UIParent, pos.point, pos.x, pos.y)

    frame:SetScript("OnDragStart", function(self) self:StartMoving() end)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, _, x, y = self:GetPoint()
        if Helpers.IsValidPoint({ point = point, x = x, y = y }) then
            XalsXRDB.dungeonCompassPosition = { point = point, x = x, y = y }
        end
    end)

    -- Right-click cancels the dungeon waypoint entirely, same gesture the
    -- gathering compass uses for "skip" - the dungeon equivalent of that is
    -- just giving up on the trip.
    frame:SetScript("OnMouseUp", function(self, button)
        if button == "RightButton" then
            addonTable.DungeonNav:ClearWaypoint(target, true)
        end
    end)

    frame:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("|cff00ccffXal's XR: Dungeon Nav|r")
        GameTooltip:AddLine("Drag with |cff00ff00Left-Click|r to move.")
        GameTooltip:AddLine("|cffff9900Right-Click|r to cancel.")
        GameTooltip:Show()
    end)
    frame:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- the family's Open arc arrow, the dungeon's name over it and the yards under it
    local Compass = addonTable.FamilyCompass
    compass = Compass.New(frame, Compass.ROUTE_CENTER, false)
    compass:SetLook("arc")

    local function Words(size, r, g, b)
        local text = compass.holder:CreateFontString(nil, "OVERLAY")
        text:SetFont(Brand.BODY_SEMIBOLD_FONT_PATH, size, "OUTLINE")
        text:SetShadowOffset(2, -2)
        text:SetShadowColor(0, 0, 0, 1)
        text:SetTextColor(r, g, b, 1)
        return text
    end
    textNode = Words(13, 0.5, 0.94, 0.93)
    textNode:SetPoint("BOTTOM", frame, "TOP", 0, -4)
    textDistance = Words(16, 1, 1, 1)
    textDistance:SetPoint("TOP", frame, "BOTTOM", 0, 6)

    frame:Hide()

    local driver = CreateFrame("Frame")
    local elapsedTimer = 0
    driver:SetScript("OnUpdate", function(self, elapsed)
        elapsedTimer = elapsedTimer + elapsed
        if elapsedTimer >= updateInterval then
            elapsedTimer = 0
            DungeonBeacon:RunUpdateLoop()
        end
    end)
end

-- Points the arrow at a single stationary destination. uiMapID/x/y match the
-- normalized (0-1) map position convention used everywhere else in the addon.
function DungeonBeacon:Show(uiMapID, x, y, label)
    if not frame then self:Init() end
    target = { uiMapID = uiMapID, x = x, y = y, label = label }
    textNode:SetText(label or "Waypoint")
    textDistance:SetText("")
    compass:Reset()
    frame:Show()
end

function DungeonBeacon:Clear()
    target = nil
    if walker then walker:Clear() end
    if frame then frame:Hide() end
end

function DungeonBeacon:HasTarget()
    return target ~= nil
end

function DungeonBeacon:RunUpdateLoop()
    if not target then return end
    if not frame or not frame:IsShown() then return end

    local mapID = C_Map.GetBestMapForUnit("player")
    if not mapID then return end

    local px, py = nil, nil
    if Engine.HBD then
        px, py = Engine.HBD:GetPlayerZonePosition()
    end
    if not px or not py then
        local position = C_Map.GetPlayerMapPosition(mapID, "player")
        if position then px, py = position:GetXY() end
    end
    if not px or not py then return end

    -- Both ends in the game's own world coordinates, so a door in another zone is
    -- measured as truly as one in this zone.
    local here, from = C_Map.GetWorldPosFromMapPos(mapID, CreateVector2D(px, py))
    local there, to = C_Map.GetWorldPosFromMapPos(target.uiMapID, CreateVector2D(target.x, target.y))
    if not (from and to) then
        textDistance:SetText("--")
        return
    end
    if here ~= there then
        textDistance:SetText("Another continent")
        return
    end
    -- world x runs north and world y runs west
    local deltaX, deltaY = from.y - to.y, to.x - from.x
    local distance = math.sqrt(deltaX * deltaX + deltaY * deltaY)

    if distance <= ARRIVAL_YARDS then
        print(string.format("|cff00ff00Xal's XR:|r Arrived at %s.", target.label or "the waypoint"))
        addonTable.DungeonNav:ClearWaypoint(target)
        return
    end

    -- With a walk to follow, point at its next bend and count the yards along it.
    if not walker and addonTable.ShortestRoute.Follower then
        walker = addonTable.ShortestRoute:Follower("XalsXpeditedRoutes-Dungeon")
    end
    if walker then
        local north, west, after = walker:Step(target.uiMapID, target.x, target.y)
        if north then
            deltaX, deltaY = -west, north
            distance = math.sqrt(north * north + west * west) + after
        end
    end

    textDistance:SetText(string.format("%.0f yd", distance))

    local playerFacing = GetPlayerFacing()
    if not playerFacing then return end
    local bearingToTarget = math.atan2(deltaX, deltaY)
    compass:Point(-(playerFacing + bearingToTarget))
end
