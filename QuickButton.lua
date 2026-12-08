-- QuickButton.lua
-- Xal's Xpedited Routes
--
-- A small, draggable floating control for one-click route control, for players who
-- don't want to remember /xxr chat commands. It adapts to what THIS character can
-- actually gather:
--   - Mining, Herbalism, Lumberjacking - each an independent on/off toggle. Any
--     combination lit builds one combined route through those types; all off = no
--     route.
--   - A profession this character doesn't know still gets its fixed slot position,
--     just hidden, so the layout never shifts around based on what's learned.
--   - Knows none of the three -> the button stays off the screen altogether.
--
-- One layout: Gather as a glowing text link on top, the three X's stacked in
-- one left-aligned column below it, each smaller with its node-count centered
-- inside the X instead of hanging below it. Confirmed 2026-09-01 as the
-- replacement for the old triangle+boxed-button look ("the whole thing is
-- blocky"); the old "Classic" alternate layout was removed entirely
-- 2026-09-24 - this is the only look now.
--
-- The dungeon-waypoint shortcut is its OWN separate draggable frame (not part of
-- this cluster at all) so it can be tucked somewhere out of the way independently
-- of wherever the profession/Gather cluster lives - confirmed 2026-09-01.
--
-- Each X is drawn with MarkerRenderer (the same shape system used for map/minimap
-- pins), so it always matches whatever marker style is selected in Settings instead
-- of being a generic shape of its own.
--
-- Click an X: flips that type's toggle and regenerates the route to match whichever
-- type(s) are now on (or clears it if all end up off).
-- Drag the cluster or the dungeon shortcut: reposition (each position is saved
-- separately).
-- On WoW: Forever the cluster described above is replaced by a single letter button
-- (LetterButton.lua); this file still owns its movable frame.
local addonName, addonTable = ...
local QuickButton = addonTable.QuickButton
local PathPlanner = addonTable.PathPlanner
local Helpers = addonTable.Helpers
local MarkerRenderer = addonTable.MarkerRenderer
local Brand = addonTable.BrandStyle

local container = nil -- outer draggable frame for the profession cluster + Gather
local slotMine, slotHerb, slotLumber = nil, nil, nil
local gatherBtn = nil -- opens the Gather Tally; plain text link
local dungeonContainer, dungeonMenu = nil, nil -- fully independent draggable piece

local function OnDragStartShared()
    container:StartMoving()
end

local function OnDragStopShared()
    container:StopMovingOrSizing()
    local point, _, _, x, y = container:GetPoint()
    if Helpers.IsValidPoint({ point = point, x = x, y = y }) then
        XalsXRDB.helperButtonPosition = { point = point, x = x, y = y }
    end
    -- If GetPoint() came back malformed (interrupted drag), leave the last
    -- known-good saved position alone rather than saving something broken.
end

local function OnDungeonDragStart()
    dungeonContainer:StartMoving()
end

local function OnDungeonDragStop()
    dungeonContainer:StopMovingOrSizing()
    local point, _, _, x, y = dungeonContainer:GetPoint()
    if Helpers.IsValidPoint({ point = point, x = x, y = y }) then
        XalsXRDB.dungeonButtonPosition = { point = point, x = x, y = y }
    end
end

-- Fade-when-idle - OFF by default (explicit request 2026-08-16: "I don't
-- want to put a fade on the floating button by default... but do put a fade
-- into it as a toggle in settings"). Same hold/fade shape as Compendium's
-- tracker window (5s hold, 0.4s fade), gated entirely behind the setting so
-- it's a no-op unless the player turns it on themselves.
local HOVER_FADE_HOLD = 5
local HOVER_FADE_DURATION = 0.4
local fadeOutToken = nil

local function IsFadeEnabled()
    return XalsXRDB and XalsXRDB.helperButtonFadeWhenIdle == true
end

local function HandleHoverEnter()
    if not container then return end
    fadeOutToken = nil
    container:SetAlpha(1)
end

local function HandleHoverLeave()
    if not container or not IsFadeEnabled() then return end
    local token = {}
    fadeOutToken = token
    C_Timer.After(HOVER_FADE_HOLD, function()
        if fadeOutToken ~= token then return end
        if container:IsMouseOver() then return end
        -- The letter button's round buttons sit outside the frame: no fading while they're out.
        if addonTable.LetterButton and addonTable.LetterButton.IsOpen and addonTable.LetterButton:IsOpen() then return end
        UIFrameFadeOut(container, HOVER_FADE_DURATION, container:GetAlpha(), 0)
    end)
end

-- Called by the Settings checkbox - snaps back to fully visible immediately
-- when turned off (so it doesn't stay faded from a previous idle state).
function QuickButton:ApplyFadeSetting()
    if container and not IsFadeEnabled() then
        fadeOutToken = nil
        container:SetAlpha(1)
    end
end

-- Slot sizing - smaller hit area/mark, count sits inside the X instead of
-- needing space below it, confirmed 2026-09-01.
local COMPACT_PIN_SIZE = 26
-- The drawn X fills almost the entire frame, so a 0px icon-to-icon gap
-- actually reads as the icons touching instead of hiding a margin per side.
local COMPACT_HIT_PADDING = 2
local COMPACT_SLOT_SIZE = COMPACT_PIN_SIZE + COMPACT_HIT_PADDING
local COMPACT_GATHER_HEIGHT = 18

local COMPACT_GAP = 6 -- Gather-to-first-X gap
local COMPACT_ICON_GAP = 0 -- X-to-X gap - tighter than the Gather gap, confirmed 2026-09-01

-- Independent now (2026-09-01) - no longer forced to match the profession X
-- icons' size since it's not visually stacked with them anymore.
local DUNGEON_BTN_SIZE = 48
local refreshInterval = 0.5
local refreshTimer = 0

local LABELS = { mine = "Mining", herb = "Herbalism", lumber = "Lumberjacking" }

-- Whether a given type is currently included in the active route - true whenever
-- that type is running solo OR as part of an unrestricted (combined) route.
local function IsTypeOn(nodeType)
    if not PathPlanner:InProgress() then return false end
    local filter = PathPlanner.pathTypeFilter
    return filter == nil or filter[nodeType] == true
end

local function GetZoneNodeCount(nodeType)
    local mapID = C_Map.GetBestMapForUnit("player")
    local count = 0
    if mapID and XalsXRDB and XalsXRDB[mapID] then
        for _, node in ipairs(XalsXRDB[mapID]) do
            if node.type == nodeType then
                count = count + 1
            end
        end
    end
    return count
end

-- Flips one type's toggle and regenerates the route to match the resulting
-- combination of on/off states.
local function ToggleType(nodeType)
    -- Only the types this character can actually gather count. Without this, a
    -- route with no type filter reads as "mining, herbs and lumber all on", so
    -- clicking Herbs on a herbalist asked for a route of the two types the
    -- character can't gather and got "No routable node types".
    local known = {
        mine = Helpers.HasGatheringProfession(Helpers.MINING_SKILL_LINE, Helpers.MINING_NAMES),
        herb = Helpers.HasGatheringProfession(Helpers.HERBALISM_SKILL_LINE, Helpers.HERBALISM_NAMES),
        lumber = Helpers.HasLumberjacking(),
    }
    if not known.mine and not known.herb and not known.lumber then
        known = { mine = true, herb = true, lumber = true } -- same detection-glitch safety net as the rest of the addon
    end

    local on = { mine = IsTypeOn("mine"), herb = IsTypeOn("herb"), lumber = IsTypeOn("lumber") }
    on[nodeType] = not on[nodeType]
    local allKnownOn, anyOn = true, false
    for kind, isKnown in pairs(known) do
        if not isKnown then
            on[kind] = false
        elseif on[kind] then
            anyOn = true
        else
            allKnownOn = false
        end
    end

    if anyOn and allKnownOn then
        PathPlanner:PlotCourse()
    elseif anyOn then
        PathPlanner:PlotCourse(on)
    else
        PathPlanner:CancelPath()
    end
end

-- Builds one slot button: a clickable area, rendered as a Compact X, with the
-- node-count label centered inside it. Called once per slot at Init - after
-- that, ConfigureSlot() just repaints/rebinds it.
local function CreateSlot(parent)
    local slot = CreateFrame("Button", nil, parent)
    slot:SetSize(COMPACT_SLOT_SIZE, COMPACT_SLOT_SIZE)

    local countText = slot:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    countText:SetTextColor(1, 1, 1, 1)
    -- Drop shadow so the count reads clearly over any world/terrain behind it.
    countText:SetShadowColor(0, 0, 0, 1)
    countText:SetShadowOffset(1.5, -1.5)
    slot.countText = countText

    slot:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("|cff00ccffXal's Xpedited Routes|r")
        if self.nodeType then
            local label = LABELS[self.nodeType]
            if IsTypeOn(self.nodeType) then
                GameTooltip:AddLine("|cff00ff00Click|r: Remove " .. label .. " from the active route")
                GameTooltip:AddLine("Route active: |cffffffff" .. PathPlanner.stopCursor .. "/" .. #PathPlanner.currentPath .. "|r")
            else
                GameTooltip:AddLine("|cff00ff00Click|r: Add " .. label .. " to the route (starts one if none is active)")
            end
            GameTooltip:AddLine(label .. " nodes saved in this zone: |cffffffff" .. GetZoneNodeCount(self.nodeType) .. "|r")
            local visibleSlots = 0
            for _, s in ipairs({ slotMine, slotHerb, slotLumber }) do
                if s and s:IsShown() then visibleSlots = visibleSlots + 1 end
            end
            if visibleSlots > 1 then
                GameTooltip:AddLine("|cff888888Tip: light up multiple icons for one combined route.|r")
            end
        else
            GameTooltip:AddLine("No gathering professions known on this character.")
            GameTooltip:AddLine("|cff888888Learn Mining, Herbalism, or Lumberjacking to use this.|r")
        end
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("|cff888888Drag|r: Move this")
        GameTooltip:Show()
    end)
    slot:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    slot:RegisterForClicks("LeftButtonUp")
    slot:SetScript("OnClick", function(self)
        if not self.nodeType then return end
        ToggleType(self.nodeType)
    end)

    -- Slots fully cover the container, so dragging has to be handled here too -
    -- otherwise the container's own drag scripts would never get a chance to fire.
    slot:RegisterForDrag("LeftButton")
    slot:SetScript("OnDragStart", OnDragStartShared)
    slot:SetScript("OnDragStop", OnDragStopShared)

    return slot
end

-- Compact's X shape - fully self-contained (2026-09-01, replacing the earlier
-- version that called into MarkerRenderer, the map/minimap pin system). That
-- reuse was a shortcut and a mistake: it silently inherited map-pin settings
-- (the marker opacity slider, the glow toggle, the pin-style picker) that
-- have nothing to do with this button, and should never have been touched.
-- This shape, its colors, and its rendering are entirely private to
-- QuickButton.lua - nothing here reads from or calls into MarkerRenderer or
-- any Settings key that also affects the map/minimap.
local COMPACT_X_POINTS = {
    {-0.445,0.757}, {0.000,0.311}, {0.445,0.757}, {0.757,0.445},
    {0.311,-0.000}, {0.757,-0.445}, {0.445,-0.757}, {-0.000,-0.311},
    {-0.445,-0.757}, {-0.757,-0.445}, {-0.311,0.000}, {-0.757,0.445},
}
-- Bright magenta/lime/cyan - originally a visibility diagnostic, kept as the
-- real Compact palette per direct request 2026-09-01 ("I like the bright
-- colors... don't revert them").
local COMPACT_COLORS = {
    mine = { 1, 0, 1 },
    herb = { 0, 1, 0 },
    lumber = { 0, 1, 1 },
}
local COMPACT_DISABLED_COLOR = { 0.4, 0.4, 0.4 }

-- The original muted red/green/blue, from before Compact's line color became
-- bright neon - used ONLY as the active-route glow, never as the line itself.
-- Confirmed 2026-09-02: using the same bright color for both would just wash
-- the line out instead of standing apart from it.
local GLOW_COLORS = {
    mine = { 0.85, 0.2, 0.2 },
    herb = { 0.15, 0.85, 0.25 },
    lumber = { 0.15, 0.3, 0.75 },
}

-- Creates the (initially hidden) texture parts a slot needs to draw the
-- Compact X. Safe to call repeatedly - only builds them once per slot.
local function EnsureCompactXParts(slot)
    if slot.compactSeg then return end
    slot.compactSeg = {}
    for i = 1, #COMPACT_X_POINTS do
        local tex = slot:CreateTexture(nil, "ARTWORK")
        tex:Hide()
        slot.compactSeg[i] = tex
    end
    -- Active-route glow - BACKGROUND layer so it sits behind the line
    -- segments (ARTWORK). Reuses the addon's existing glow art asset (the
    -- same one the old rune icons/map pins use), just tinted per-profession
    -- here - not calling into MarkerRenderer or reading any of its settings.
    local glow = slot:CreateTexture(nil, "BACKGROUND")
    glow:SetTexture("Interface\\AddOns\\XalsXpeditedRoutes\\Textures\\Glow")
    glow:Hide()
    slot.compactGlow = glow
    -- The picture used by the round marker styles.
    slot.compactShape = slot:CreateTexture(nil, "ARTWORK")
    slot.compactShape:Hide()
end

-- Positions+rotates a texture to form a line from (x1,y1) to (x2,y2), both
-- offsets relative to the slot's own center. Solid color, always full alpha -
-- Compact never fades, regardless of any other setting in the addon.
local function PlaceCompactSegment(slot, tex, x1, y1, x2, y2, thickness, color)
    local dx, dy = x2 - x1, y2 - y1
    local length = math.max(math.sqrt(dx * dx + dy * dy), 0.1)
    local angle = math.atan2(dy, dx)
    tex:ClearAllPoints()
    tex:SetSize(length, thickness)
    tex:SetPoint("CENTER", slot, "CENTER", (x1 + x2) / 2, (y1 + y2) / 2)
    tex:SetRotation(angle)
    tex:SetColorTexture(color[1], color[2], color[3], 1)
    tex:Show()
end

-- Draws the Compact X onto `slot` - the line itself is always solid color,
-- full opacity, no glow. isTarget (the active route target) adds a soft
-- glow behind it in glowColor (the muted original palette), not the line's
-- own bright color.
local function DrawCompactX(slot, color, size, thickness, isTarget, glowColor)
    EnsureCompactXParts(slot)
    local half = size / 2
    -- The shape follows the marker style picked on the Map Markers page (only the shape:
    -- the colors, solid look and no opacity/glow settings stay this button's own).
    local styleKey = (XalsXRDB and XalsXRDB.pinStyle) or "hollowx"
    local MR = addonTable.MarkerRenderer
    local textureStyle = MR and MR.TEXTURE_STYLES and MR.TEXTURE_STYLES[styleKey]
    local shape = MR and MR.SHAPES and MR.SHAPES[styleKey]
    local pts = shape and shape.points or COMPACT_X_POINTS
    for _, seg in ipairs(slot.compactSeg) do seg:Hide() end
    slot.compactShape:Hide()
    if textureStyle then
        slot.compactShape:ClearAllPoints()
        slot.compactShape:SetSize(size, size)
        slot.compactShape:SetPoint("CENTER", slot, "CENTER", 0, 0)
        slot.compactShape:SetTexture(textureStyle)
        slot.compactShape:SetVertexColor(color[1], color[2], color[3], 1)
        slot.compactShape:Show()
    else
        local n = #pts
        for i = 1, n do
            local p1, p2 = pts[i], pts[(i % n) + 1]
            PlaceCompactSegment(slot, slot.compactSeg[i],
                p1[1] * half, p1[2] * half, p2[1] * half, p2[2] * half, thickness, color)
        end
    end
    if isTarget and glowColor then
        local glowSize = size * 2.2
        slot.compactGlow:ClearAllPoints()
        slot.compactGlow:SetSize(glowSize, glowSize)
        slot.compactGlow:SetPoint("CENTER", slot, "CENTER", 0, 0)
        slot.compactGlow:SetVertexColor(glowColor[1], glowColor[2], glowColor[3], 0.8)
        slot.compactGlow:Show()
    else
        slot.compactGlow:Hide()
    end
end

-- Repaints a slot for a given node type ("mine"/"herb"/"lumber"), or nil for
-- the disabled "no professions known" placeholder - the thin X above, with
-- the count centered inside it.
local function ConfigureSlot(slot, nodeType, pinSize)
    slot.nodeType = nodeType
    slot:SetSize(pinSize + COMPACT_HIT_PADDING, pinSize + COMPACT_HIT_PADDING)

    local color = nodeType and (COMPACT_COLORS[nodeType] or COMPACT_COLORS.herb) or COMPACT_DISABLED_COLOR
    local glowColor = nodeType and GLOW_COLORS[nodeType]
    -- Fixed thin thickness, not scaled up with size - at the shape's narrow
    -- waist, a thickness that scales with pinSize touches itself and merges
    -- into a solid blob instead of staying a hollow outline.
    local thickness = 1.5
    DrawCompactX(slot, color, pinSize, thickness, nodeType and IsTypeOn(nodeType), glowColor)

    slot.countText:ClearAllPoints()
    slot.countText:SetJustifyH("CENTER")
    -- Nudged slightly right - it was reading consistently left of center.
    slot.countText:SetPoint("CENTER", slot, "CENTER", 1.5, 0)
    local font = slot.countText:GetFont()
    slot.countText:SetFont(font, math.max(9, math.floor(pinSize * 0.42)), "OUTLINE")
    -- Zeroed - the 1.5px shadow set on creation visibly drags the digit off
    -- its true centered anchor at this small size.
    slot.countText:SetShadowOffset(0, 0)

    if nodeType then
        slot.countText:SetText(tostring(GetZoneNodeCount(nodeType)))
        slot.countText:Show()
    else
        slot.countText:Hide()
    end
end

-- Xperimental dungeon-waypoint button: a stone archway, and a list that floats over the
-- world with nothing behind it.
local function DungeonNavAvailable()
    local nav = addonTable.DungeonNav
    return (nav and nav.Available and nav:Available()) and true or false
end

local SIDE_COLORS = { a = { 0.31, 0.64, 1 }, h = { 1, 0.55, 0.18 } }
local SIDE_NAMES = { a = "|cff4fa3ff(Alliance)|r", h = "|cffff8c2e(Horde)|r" }
local DOOR_ROW = 21
local DOOR_COLUMN = 240

local function FloatingWords(parent, font, size, color)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFont(font, size, "OUTLINE")
    fs:SetTextColor(color[1], color[2], color[3], 1)
    fs:SetShadowColor(0, 0, 0, 1)
    fs:SetShadowOffset(2, -2)
    return fs
end

local function DungeonRow(menu, dungeon)
    local Brand = addonTable.BrandStyle
    local row = CreateFrame("Button", nil, menu)
    row:SetHeight(DOOR_ROW)

    local mark = row:CreateTexture(nil, "ARTWORK")
    mark:SetSize(6, 6)
    mark:SetPoint("LEFT", row, "LEFT", 2, 0)
    mark:SetRotation(math.pi / 4)
    mark:SetColorTexture(0.55, 0.58, 0.63, 1)

    local color = SIDE_COLORS[dungeon.side] or { 0.9, 0.91, 0.93 }
    local name = FloatingWords(row, Brand.BODY_FONT_PATH, 13, color)
    name:SetPoint("LEFT", row, "LEFT", 15, 0)
    name:SetText(dungeon.name)
    local levels = FloatingWords(row, Brand.BODY_FONT_PATH, 11, { 0.73, 0.75, 0.8 })
    levels:SetPoint("RIGHT", row, "RIGHT", -2, 0)
    levels:SetText(dungeon.levels or "")

    row.wide = 15 + name:GetStringWidth() + (dungeon.levels and levels:GetStringWidth() + 14 or 0) + 4

    row:SetScript("OnEnter", function(self)
        mark:SetColorTexture(0.31, 0.88, 0.88, 1)
        local info = dungeon.mapID and C_Map.GetMapInfo(dungeon.zoneID or dungeon.mapID)
        if info then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(info.name .. " " .. (SIDE_NAMES[dungeon.side] or "(Contested)"), 1, 1, 1)
            GameTooltip:Show()
        end
    end)
    row:SetScript("OnLeave", function()
        mark:SetColorTexture(0.55, 0.58, 0.63, 1)
        GameTooltip:Hide()
    end)
    row:SetScript("OnClick", function()
        addonTable.DungeonNav:Command(dungeon.name)
        menu:Hide()
    end)
    return row
end

local function BuildDungeonMenu()
    local Brand = addonTable.BrandStyle
    local menu = CreateFrame("Frame", "XalsXRDungeonMenu", UIParent)
    menu:SetFrameStrata("DIALOG")
    menu:SetClampedToScreen(true)
    menu:Hide()

    local header = FloatingWords(menu, Brand.TITLE_FONT_PATH, 15, { 0.31, 0.78, 0.47 })
    header:SetPoint("TOPLEFT", menu, "TOPLEFT", 0, 0)
    header:SetText("Waypoint to dungeon")
    local line = addonTable.MenuArt.Rule(menu, 2)
    line:SetPoint("TOPLEFT", menu, "TOPLEFT", 0, -20)
    line:SetWidth(190)

    local none = FloatingWords(menu, Brand.BODY_FONT_PATH, 13, { 0.73, 0.75, 0.8 })
    none:SetPoint("TOPLEFT", menu, "TOPLEFT", 0, -28)
    none:SetText("No dungeons at your level yet.")

    local all = {}
    for i, dungeon in ipairs(addonTable.DungeonNav:List()) do
        local row = DungeonRow(menu, dungeon)
        row.minLevel = dungeon.levels and tonumber(dungeon.levels:match("^%d+"))
        row.side = dungeon.side
        all[i] = row
    end

    -- Alliance / Horde tabs under the title. Your own faction's view holds its dungeons and
    -- the contested ones; the other tab holds only the ones in that faction's areas.
    local mine = ({ Alliance = "a", Horde = "h" })[UnitFactionGroup("player") or ""]
    local sided = false
    for _, row in ipairs(all) do
        if row.side then sided = true end
    end
    local tabs = {}
    if mine and sided then
        local order = mine == "a" and { "a", "h" } or { "h", "a" }
        local x = 0
        for _, side in ipairs(order) do
            local tab = CreateFrame("Button", nil, menu)
            tab.side = side
            tab.words = FloatingWords(tab, Brand.BODY_SEMIBOLD_FONT_PATH, 13, SIDE_COLORS[side])
            tab.words:SetPoint("TOPLEFT", tab, "TOPLEFT", 0, 0)
            tab.words:SetText(side == "a" and "Alliance" or "Horde")
            -- (the game can report no text width the first time a font is used)
            local wide = math.max(math.ceil(tab.words:GetStringWidth()), side == "a" and 56 or 44)
            tab:SetSize(wide, 19)
            tab:SetPoint("TOPLEFT", menu, "TOPLEFT", x, -26)
            tab.under = tab:CreateTexture(nil, "ARTWORK")
            tab.under:SetColorTexture(SIDE_COLORS[side][1], SIDE_COLORS[side][2], SIDE_COLORS[side][3], 1)
            tab.under:SetPoint("BOTTOMLEFT", tab, "BOTTOMLEFT", 0, 0)
            tab.under:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", 0, 0)
            tab.under:SetHeight(2)
            tab:SetScript("OnClick", function(self)
                menu.view = self.side
                menu:Layout()
            end)
            tabs[#tabs + 1] = tab
            x = x + wide + 18
        end
    end
    local top = #tabs > 0 and 50 or 26
    none:ClearAllPoints()
    none:SetPoint("TOPLEFT", menu, "TOPLEFT", 0, -top - 2)

    -- Only the dungeons your level has reached; re-done on every open, since you level up.
    function menu:Layout()
        local level = UnitLevel("player")
        local view = self.view or mine
        for _, tab in ipairs(tabs) do
            local on = tab.side == view
            local color = on and SIDE_COLORS[tab.side] or { 0.73, 0.75, 0.8 }
            tab.words:SetTextColor(color[1], color[2], color[3], 1)
            tab.under:SetShown(on)
        end
        local rows = {}
        for _, row in ipairs(all) do
            local usable = not row.minLevel or level >= row.minLevel
            if usable and #tabs > 0 then
                if view == mine then
                    usable = not row.side or row.side == mine
                else
                    usable = row.side == view
                end
            end
            row:SetShown(usable)
            if usable then rows[#rows + 1] = row end
        end

        -- a long list runs in two columns
        local per = #rows > 14 and math.ceil(#rows / 2) or math.max(#rows, 1)
        local widths = {}
        for i, row in ipairs(rows) do
            row.column, row.line = math.ceil(i / per), (i - 1) % per
            -- Never narrower than DOOR_COLUMN: the game can report no text width the first
            -- time a font is used, which stacked the two columns on top of each other.
            widths[row.column] = math.max(widths[row.column] or DOOR_COLUMN, math.ceil(row.wide))
        end
        for _, row in ipairs(rows) do
            local x = row.column == 1 and 0 or widths[1] + 22
            row:SetWidth(widths[row.column])
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", self, "TOPLEFT", x, -top - row.line * DOOR_ROW)
        end

        none:SetShown(#rows == 0)
        local width = (widths[1] or DOOR_COLUMN) + (widths[2] and widths[2] + 22 or 0)
        self:SetSize(math.max(width, 190), top + per * DOOR_ROW)
    end
    return menu
end

-- Fully independent draggable frame - not parented to or positioned relative to
-- the profession/Gather cluster at all, confirmed 2026-09-01, so it can sit
-- tucked somewhere inconspicuous instead of always hanging off Gather.
local function CreateDungeonContainer()
    local frame = CreateFrame("Button", "XalsXRDungeonButton", UIParent)
    frame:SetSize(DUNGEON_BTN_SIZE, DUNGEON_BTN_SIZE)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForClicks("LeftButtonUp")
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", OnDungeonDragStart)
    frame:SetScript("OnDragStop", OnDungeonDragStop)

    local tex = frame:CreateTexture(nil, "ARTWORK")
    tex:SetAllPoints()
    tex:SetTexture("Interface\\AddOns\\XalsXpeditedRoutes\\Textures\\Menu\\DungeonArch")
    frame.tex = tex
    local hl = frame:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetTexture("Interface\\AddOns\\XalsXpeditedRoutes\\Textures\\Menu\\DungeonArch")
    hl:SetBlendMode("ADD")
    hl:SetAlpha(0.35)

    frame:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("|cff00ccffXal's XR: Dungeon waypoint |cff888888(Xperimental)|r")
        GameTooltip:AddLine("|cff00ff00Click|r: pick a dungeon to waypoint to.")
        GameTooltip:AddLine("|cff888888Drag|r: Move this")
        GameTooltip:Show()
    end)
    frame:SetScript("OnLeave", function() GameTooltip:Hide() end)
    frame:SetScript("OnClick", function(self)
        if not dungeonMenu then dungeonMenu = BuildDungeonMenu() end
        if dungeonMenu:IsShown() then
            dungeonMenu:Hide()
        else
            dungeonMenu:ClearAllPoints()
            dungeonMenu:SetPoint("TOPLEFT", self, "BOTTOMLEFT", 0, -2)
            dungeonMenu.view = nil -- always opens on your own faction
            dungeonMenu:Layout()
            dungeonMenu:Show()
        end
    end)

    return frame
end

-- The "Gather" text link: plain text in the one accent color, no box, no
-- background image. Uses Brand.Title() - the same font and shadow as the
-- Gather Tally window's header - instead of a plain fontstring, confirmed
-- 2026-09-02 ("use the same title font on the floating helper button,
-- gather tally" - the floating helper is what changes to match Gather
-- Tally, not the other way around).
local function CreateCompactGatherButton(parent)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(60, COMPACT_GATHER_HEIGHT)

    local label = Brand.Title(btn, "Gather", 15, "CENTER", btn, "CENTER", 0, 0)
    label:SetTextColor(Brand.HEADER_COLOR[1], Brand.HEADER_COLOR[2], Brand.HEADER_COLOR[3])
    btn.label = label

    -- White on hover, same convention as every other text link in the addon
    -- (Close, sidebar tabs, etc.).
    btn:SetScript("OnEnter", function()
        label:SetTextColor(1, 1, 1, 1)
    end)
    btn:SetScript("OnLeave", function()
        label:SetTextColor(Brand.HEADER_COLOR[1], Brand.HEADER_COLOR[2], Brand.HEADER_COLOR[3], 1)
    end)
    btn:SetScript("OnClick", function()
        if addonTable.RunTracker and addonTable.RunTracker.StartManualSession then
            addonTable.RunTracker:StartManualSession()
        end
    end)

    return btn
end

local function CreateGatherButton(parent)
    local btn = CreateCompactGatherButton(parent)
    btn:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("|cff00ccffXal's Xpedited Routes|r")
        GameTooltip:AddLine("|cff00ff00Click|r: Open the Gather Tally and start tracking your haul.")
        GameTooltip:AddLine("|cff888888Drag|r: Move this")
        GameTooltip:Show()
    end)
    btn:HookScript("OnLeave", function(self)
        GameTooltip:Hide()
    end)
    btn:RegisterForDrag("LeftButton")
    btn:SetScript("OnDragStart", OnDragStartShared)
    btn:SetScript("OnDragStop", OnDragStopShared)
    return btn
end

-- Positions Gather text link on top, then the KNOWN profession X's stacked
-- directly under it with no gaps - a profession this character doesn't have
-- just isn't in the stack at all, rather than leaving its old fixed slot
-- empty. Confirmed 2026-09-01 ("it should automatically populate up if
-- there's nothing in the other space").
local function LayoutCompact(visibleSlots)
    local iconRowHeight = COMPACT_SLOT_SIZE + COMPACT_ICON_GAP

    gatherBtn:ClearAllPoints()
    gatherBtn:SetPoint("TOPLEFT", container, "TOPLEFT", 0, 0)

    local y = -(COMPACT_GATHER_HEIGHT + COMPACT_GAP)
    for _, slot in ipairs(visibleSlots) do
        slot:ClearAllPoints()
        slot:SetPoint("TOPLEFT", container, "TOPLEFT", 0, y)
        y = y - iconRowHeight
    end

    local width = math.max(COMPACT_SLOT_SIZE, gatherBtn:GetWidth())
    local iconsHeight = #visibleSlots > 0 and (iconRowHeight * #visibleSlots - COMPACT_ICON_GAP) or 0
    local height = COMPACT_GATHER_HEIGHT + COMPACT_GAP + iconsHeight
    container:SetSize(width, height)
end

-- WoW: Forever draws one letter instead of the Gather link and X's (LetterButton.lua).
local function UsesLetterButton()
    local letter = addonTable.LetterButton
    return (letter and letter.Supported and letter.Supported()) and true or false
end

-- Which gathering professions this character has, for the letter button.
local function KnownGathering()
    local hasMining = Helpers.HasGatheringProfession(Helpers.MINING_SKILL_LINE, Helpers.MINING_NAMES)
    local hasHerb = Helpers.HasGatheringProfession(Helpers.HERBALISM_SKILL_LINE, Helpers.HERBALISM_NAMES)
    if not hasMining and not hasHerb and not Helpers.IsProfessionDetectionConfirmed() then
        return true, true -- same detection-glitch safety net as below
    end
    return hasMining, hasHerb
end

-- A character with no Mining, Herbalism or Lumberjacking has nothing to route, so the
-- button takes no screen space. It still shows while profession data is loading.
local function HasSomethingToGather()
    if Helpers.HasGatheringProfession(Helpers.MINING_SKILL_LINE, Helpers.MINING_NAMES)
        or Helpers.HasGatheringProfession(Helpers.HERBALISM_SKILL_LINE, Helpers.HERBALISM_NAMES)
        or Helpers.HasLumberjacking() then
        return true
    end
    return not Helpers.IsProfessionDetectionConfirmed()
end

-- Shown only if the player wants it AND has something to gather. Runs on its own
-- ticker too, because a hidden frame gets no updates to bring itself back.
local function UpdateVisibility()
    if not container then return end
    local wanted = not (XalsXRDB and XalsXRDB.showHelperButton == false)
    container:SetShown(wanted and HasSomethingToGather())
end

local function UpdateDungeonButton()
    if not dungeonContainer then return end
    if DungeonNavAvailable() and XalsXRDB and XalsXRDB.dungeonButtonEnabled then
        dungeonContainer:Show()
    else
        dungeonContainer:Hide()
        if dungeonMenu then dungeonMenu:Hide() end
    end
end

-- Recomputes which professions this character knows and lays the slot(s) out
-- accordingly. Cheap enough to call on every refresh tick so it self-corrects if
-- the character learns a new profession mid-session.
local function UpdateLayout()
    if not container then return end
    UpdateVisibility()

    if UsesLetterButton() then
        addonTable.LetterButton:Refresh()
        UpdateDungeonButton()
        return
    end

    local hasMining = Helpers.HasGatheringProfession(Helpers.MINING_SKILL_LINE, Helpers.MINING_NAMES)
    local hasHerb = Helpers.HasGatheringProfession(Helpers.HERBALISM_SKILL_LINE, Helpers.HERBALISM_NAMES)
    local hasLumber = Helpers.HasLumberjacking()

    -- Safety net: same detection-glitch guard as Markers.lua - only while detection is
    -- still unconfirmed.
    if not hasMining and not hasHerb and not hasLumber and not Helpers.IsProfessionDetectionConfirmed() then
        hasMining, hasHerb, hasLumber = true, true, true
    end

    local visibleSlots = {}
    if hasMining then
        ConfigureSlot(slotMine, "mine", COMPACT_PIN_SIZE); slotMine:Show()
        table.insert(visibleSlots, slotMine)
    else slotMine:Hide() end
    if hasHerb then
        ConfigureSlot(slotHerb, "herb", COMPACT_PIN_SIZE); slotHerb:Show()
        table.insert(visibleSlots, slotHerb)
    else slotHerb:Hide() end
    if hasLumber then
        ConfigureSlot(slotLumber, "lumber", COMPACT_PIN_SIZE); slotLumber:Show()
        table.insert(visibleSlots, slotLumber)
    else slotLumber:Hide() end

    LayoutCompact(visibleSlots)
    UpdateDungeonButton()
end

-- Called when the skin changes: the "Gather" text takes the new accent color now.
function QuickButton:ApplySkin()
    if addonTable.LetterButton and addonTable.LetterButton.ApplySkin then addonTable.LetterButton:ApplySkin() end
    if gatherBtn and gatherBtn.label then
        gatherBtn.label:SetTextColor(Brand.HEADER_COLOR[1], Brand.HEADER_COLOR[2], Brand.HEADER_COLOR[3], 1)
    end
end

function QuickButton:Init()
    if container then return end
    if XalsXRDB and XalsXRDB.showHelperButton == false then return end

    container = CreateFrame("Frame", "XalsXRHelperButton", UIParent)
    container:SetSize(COMPACT_SLOT_SIZE, COMPACT_SLOT_SIZE)
    container:SetMovable(true)
    container:EnableMouse(true)
    container:RegisterForDrag("LeftButton")

    local pos = Helpers.SanitizePoint(XalsXRDB and XalsXRDB.helperButtonPosition,
        { point = "CENTER", x = 100, y = 180 })
    if XalsXRDB then
        XalsXRDB.helperButtonPosition = pos
    end
    container:ClearAllPoints()
    container:SetPoint(pos.point, UIParent, pos.point, pos.x, pos.y)

    container:SetScript("OnDragStart", OnDragStartShared)
    container:SetScript("OnDragStop", OnDragStopShared)
    container:SetScript("OnEnter", HandleHoverEnter)
    container:SetScript("OnLeave", HandleHoverLeave)

    local letterButton = UsesLetterButton()
    if not letterButton then
        slotMine = CreateSlot(container)
        slotHerb = CreateSlot(container)
        slotLumber = CreateSlot(container)
        gatherBtn = CreateGatherButton(container)
    end

    dungeonContainer = CreateDungeonContainer()
    local dungeonPos = Helpers.SanitizePoint(XalsXRDB and XalsXRDB.dungeonButtonPosition,
        { point = "CENTER", x = 0, y = 0 })
    if XalsXRDB then
        XalsXRDB.dungeonButtonPosition = dungeonPos
    end
    dungeonContainer:ClearAllPoints()
    dungeonContainer:SetPoint(dungeonPos.point, UIParent, dungeonPos.point, dungeonPos.x, dungeonPos.y)

    -- HookScript (not SetScript) on every child button - each already has
    -- its own OnEnter/OnLeave for tooltips, which a plain SetScript here
    -- would silently replace. Hooking means hovering ANY slot/button in the
    -- cluster correctly counts as "still active" for the fade timer, not
    -- just the container frame's own (smaller) hit area.
    for _, btn in ipairs({ slotMine, slotHerb, slotLumber, gatherBtn }) do
        if btn then
            btn:HookScript("OnEnter", HandleHoverEnter)
            btn:HookScript("OnLeave", HandleHoverLeave)
        end
    end

    container:SetScale((XalsXRDB and XalsXRDB.helperButtonScale) or 1)

    -- Picks up a profession learned or dropped mid-session.
    C_Timer.NewTicker(1, UpdateVisibility)

    if letterButton then
        addonTable.LetterButton:Attach(container, {
            Known = KnownGathering,
            IsTypeOn = IsTypeOn,
            ToggleType = ToggleType,
            NodeCount = GetZoneNodeCount,
            DragStart = OnDragStartShared,
            DragStop = OnDragStopShared,
            HoverEnter = HandleHoverEnter,
            HoverLeave = HandleHoverLeave,
        })
        UpdateDungeonButton()
        UpdateVisibility()
        return -- the letter button runs the frame's own updates
    end

    UpdateLayout()

    container:SetScript("OnUpdate", function(self, elapsed)
        refreshTimer = refreshTimer + elapsed
        if refreshTimer >= refreshInterval then
            refreshTimer = 0
            UpdateLayout()
        end
    end)
end

function QuickButton:Show()
    if not container then
        XalsXRDB.showHelperButton = true
        self:Init()
    end
    XalsXRDB.showHelperButton = true
    UpdateVisibility()
end

function QuickButton:Hide()
    if container then container:Hide() end
    if dungeonMenu then dungeonMenu:Hide() end
    XalsXRDB.showHelperButton = false
end

function QuickButton:Toggle()
    -- Goes by the player's setting: the button can also be hidden for having no profession.
    if container and XalsXRDB.showHelperButton ~= false then
        self:Hide()
    else
        self:Show()
    end
end

function QuickButton:Refresh()
    UpdateLayout()
end

-- Called by the Floating Button settings panel's scale slider (and its
-- Defaults reset) - live-applies without needing a reload.
function QuickButton:ApplyScale()
    if container then
        container:SetScale((XalsXRDB and XalsXRDB.helperButtonScale) or 1)
    end
end

function QuickButton:ResetPosition()
    XalsXRDB.helperButtonPosition = { point = "CENTER", x = 100, y = 180 }
    if container then
        container:ClearAllPoints()
        container:SetPoint("CENTER", UIParent, "CENTER", 100, 180)
    end
end

function QuickButton:ResetDungeonPosition()
    XalsXRDB.dungeonButtonPosition = { point = "CENTER", x = 0, y = 0 }
    if dungeonContainer then
        dungeonContainer:ClearAllPoints()
        dungeonContainer:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    end
end
