-- LetterButton.lua
-- Xal's Xpedited Routes
--
-- The floating button on WoW: Forever: one letter, and round buttons when you right-click.
-- Two styles, picked on the Floating Button settings page: "bordered" (the default: a
-- raised rim and dark background that grows to hold what pops out) and "floating"
-- (just the art, over the world).
--   Left-click   switch tracking: M (Mining), H (Herbs), D (Dual)
--   Right-click  three round buttons pop out - mining route on the letter's left, herb
--                route on its right (each with its node count underneath) and the Gather
--                Tally below. Right-click again to tuck them away.
--   Drag         move it
-- While a route is running, the effect picked on the Floating Button settings page plays
-- around the letter.
--
-- QuickButton.lua owns the movable frame (position, scale, fade, show/hide) and hands this
-- file what it needs through `api`. Other game versions keep the older floating button.
local addonName, addonTable = ...
local LetterButton = addonTable.LetterButton

local PATH = "Interface\\AddOns\\XalsXpeditedRoutes\\Textures\\Float\\"

LetterButton.SIZE = 44   -- the letter's box; the letter itself fills about 75% of it
local HIT_SIZE = 40
local PIECE_SIZE = 28
local RIM_INSET = 1.05    -- from a round button's frame edge to the edge of its drawn ring

-- The node counts are drawn from digit pictures (Textures\Float\Digits.tga), not text, so
-- their edges land exactly where they're put. Each digit sits in a 25 x 32 cell; these are
-- the left and right edges of its colored part inside that cell.
local DIGIT_EDGES = {
    ["0"] = { 4.5, 20.5 }, ["1"] = { 7.25, 16 }, ["2"] = { 5.5, 19.75 }, ["3"] = { 5, 20 },
    ["4"] = { 4.5, 20.5 }, ["5"] = { 5.5, 20 }, ["6"] = { 4.75, 20.25 }, ["7"] = { 5.5, 19.5 },
    ["8"] = { 4.75, 20.25 }, ["9"] = { 5, 20.25 },
}
local DIGIT_SCALE = 0.61  -- button units per cell pixel (digits come out about 13 tall)
local DIGIT_TOP = 5.25    -- the colored part starts this far down the cell
local DIGIT_GAP = 2.25    -- space between two digits
local DIGIT_DROP = 0.8    -- space between the circle and the digits
local OPEN_TIME = 0.22
local POP_TIME = 0.35
local IDLE_POLL = 0.25   -- seconds between looks at tracking/route while nothing moves

local STATE = { ore = 1, herb = 2, dual = 3 }
local NAMES = { ore = "Mining", herb = "Herbs", dual = "Dual" }

-- Where each round button ends up, from the letter's middle
local PIECES = {
    { key = "mine",  art = "PieceMine",  x = -38, y = 0,   color = { 1, 0.22, 0.95 } },
    { key = "tally", art = "PieceTally", x = 0,   y = -34 },
    { key = "herb",  art = "PieceHerb",  x = 38,  y = 0,   color = { 0.2, 1, 0.25 } },
}

-- The bordered style's panel, in button units from the letter's middle: half width and
-- height when closed, and how far the sides and bottom reach when open. The room between
-- the rim and what's inside is deliberate.
local PANEL = { closedW = 39, closedH = 37, openW = 76, openB = 66 }
local PANEL_CORNER = 17

local api, display, hit, highlight, panel = nil, nil, nil, nil, nil
local pieces = {}
local shown = "ore"
local open, progress = false, 0
local popAt = nil
local poll = 0
local running = false

function LetterButton.Supported()
    local tracking = addonTable.TrackingRestore
    return (tracking and tracking.supported and addonTable.RouteEffects.Create) and true or false
end

function LetterButton:IsOpen()
    return open
end

LetterButton.STYLES = { "bordered", "floating" }
LetterButton.STYLE_LABELS = { bordered = "Bordered", floating = "Free floating" }

function LetterButton.Style()
    return (XalsXRDB and XalsXRDB.buttonStyle == "floating") and "floating" or "bordered"
end

-- The raised rim and dark background, in the skin's colors.
local function MakePanel(parent)
    local Brand = addonTable.BrandStyle
    local frame = CreateFrame("Button", nil, parent)
    local function Inside(layer)
        local tex = frame:CreateTexture(nil, layer)
        tex:SetPoint("TOPLEFT", 4.5, -4.5)
        tex:SetPoint("BOTTOMRIGHT", -4.5, 4.5)
        return tex
    end
    local fill = Inside("BACKGROUND")
    local shade = Inside("BORDER") -- a little light at the top, a little dark at the bottom
    shade:SetColorTexture(1, 1, 1, 1)
    if shade.SetGradient and CreateColor then
        shade:SetGradient("VERTICAL", CreateColor(0, 0, 0, 0.22), CreateColor(1, 1, 1, 0.09))
    else
        shade:Hide()
    end
    local rim = Brand.Rim(frame, "outer", frame, 0, PANEL_CORNER)
    function frame:Color()
        fill:SetColorTexture(Brand.WINDOW_BG[1], Brand.WINDOW_BG[2], Brand.WINDOW_BG[3], 0.93)
        rim:SetKind("outer")
    end
    function frame:Fit(anchor, left, right, top, bottom)
        self:ClearAllPoints()
        self:SetPoint("TOPLEFT", anchor, "CENTER", left, top)
        self:SetPoint("BOTTOMRIGHT", anchor, "CENTER", right, bottom)
    end
    frame:Color()
    return frame
end

-- The panel's edges when it is `p` of the way open (0 to 1). It only widens toward the
-- sides that have a round button.
local function PanelBounds(p, mine, herb)
    local e = p * p * (3 - 2 * p)
    local wide = PANEL.closedW + (PANEL.openW - PANEL.closedW) * e
    local left = mine and wide or PANEL.closedW
    local right = herb and wide or PANEL.closedW
    local low = PANEL.closedH + (PANEL.openB - PANEL.closedH) * e
    return -left, right, PANEL.closedH, -low
end

-- The letter currently on the button (1 = M, 2 = H, 3 = D), for the settings previews
function LetterButton:State()
    return STATE[shown] or 1
end

-- What this character can switch between, in click order
local function Choices()
    local listed = addonTable.TrackingRestore:GetTracking()
    local ore, herb
    if listed then
        ore, herb = listed.ore ~= nil, listed.herb ~= nil
    end
    if not ore and not herb then
        local hasMining, hasHerb = api.Known()
        ore, herb = hasMining, hasHerb
    end
    local list = {}
    if ore then list[#list + 1] = "ore" end
    if herb then list[#list + 1] = "herb" end
    if ore and herb then list[#list + 1] = "dual" end
    return list
end

local function ReadShown()
    local kind = addonTable.TrackingRestore:GetShown()
    if kind then return kind end
    return Choices()[1] or "ore"
end

local function Click()
    local list = Choices()
    if #list == 0 then return end
    local tracking = addonTable.TrackingRestore
    local nextKind = list[1]
    for i, kind in ipairs(list) do
        if kind == shown then
            -- Nothing on yet: the first click turns on the letter you see.
            if tracking:IsTracking() then
                nextKind = list[i % #list + 1]
            else
                nextKind = kind
            end
            break
        end
    end
    shown = nextKind
    popAt = GetTime()
    tracking:Pick(nextKind)
end

local function LetterTooltip(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine("|cff00ccffXal's Xpedited Routes|r")
    if #Choices() == 0 then
        GameTooltip:AddLine("No Find Herbs or Find Minerals on this character.")
    else
        GameTooltip:AddLine("Tracking: |cffffffff" .. NAMES[shown] .. "|r")
        GameTooltip:AddLine("|cff00ff00Left-click|r: Switch tracking")
    end
    GameTooltip:AddLine("|cff00ff00Right-click|r: Routes and Gather Tally")
    if running then
        local path = addonTable.PathPlanner
        GameTooltip:AddLine("Route active: |cffffffff" .. path.stopCursor .. "/" .. #path.currentPath .. "|r")
    end
    GameTooltip:AddLine("|cff888888Drag|r: Move this")
    GameTooltip:Show()
end

local function PieceTooltip(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine("|cff00ccffXal's Xpedited Routes|r")
    if self.key == "tally" then
        GameTooltip:AddLine("|cff00ff00Click|r: Open the Gather Tally and start tracking your haul.")
    else
        local label = self.key == "mine" and "Mining" or "Herbalism"
        if api.IsTypeOn(self.key) then
            GameTooltip:AddLine("|cff00ff00Click|r: Remove " .. label .. " from the active route")
        else
            GameTooltip:AddLine("|cff00ff00Click|r: Add " .. label .. " to the route (starts one if none is active)")
        end
        GameTooltip:AddLine(label .. " nodes saved in this zone: |cffffffff" .. api.NodeCount(self.key) .. "|r")
    end
    GameTooltip:Show()
end

-- Draws `value` under a round button. The mining number ENDS at its circle's right edge;
-- the herb number STARTS at its circle's left edge.
local function SetCount(piece, value)
    local text = tostring(value)
    local s = DIGIT_SCALE
    local widths, total = {}, 0
    for i = 1, #text do
        local edges = DIGIT_EDGES[text:sub(i, i)]
        widths[i] = edges and (edges[2] - edges[1]) * s or 0
        total = total + widths[i] + (i > 1 and DIGIT_GAP or 0)
    end
    local endsAtRight = piece.homeX < 0
    local corner = endsAtRight and "BOTTOMRIGHT" or "BOTTOMLEFT"
    local cursor = endsAtRight and (-RIM_INSET - total) or RIM_INSET
    -- the picture size nearest the real pixel size stays crisp
    local _, high = GetPhysicalScreenSize()
    local pixels = 32 * s * piece:GetEffectiveScale() * (high or 768) / 768
    local file = PATH .. (pixels <= 20 and "DigitsSmall" or "Digits")
    for i = 1, math.max(#text, #piece.digits) do
        local tex = piece.digits[i]
        local char = text:sub(i, i)
        local edges = DIGIT_EDGES[char]
        if edges then
            if not tex then
                tex = piece:CreateTexture(nil, "OVERLAY")
                if tex.SetSnapToPixelGrid then
                    tex:SetSnapToPixelGrid(false)
                    tex:SetTexelSnappingBias(0)
                end
                piece.digits[i] = tex
            end
            local cell = tonumber(char) * 25
            tex:SetTexture(file)
            tex:SetTexCoord(cell / 256, (cell + 25) / 256, 0, 1)
            tex:SetVertexColor(piece.color[1], piece.color[2], piece.color[3], 1)
            tex:SetSize(25 * s, 32 * s)
            tex:ClearAllPoints()
            tex:SetPoint("TOPLEFT", piece, corner, cursor - edges[1] * s, DIGIT_TOP * s - DIGIT_DROP)
            tex:Show()
            cursor = cursor + widths[i] + DIGIT_GAP
        elseif tex then
            tex:Hide()
        end
    end
end

-- Which round buttons show, and whether each route is on. Mining and herbs are separate:
-- M shows only the mining one, H only the herb one, D both.
local function RefreshPieces()
    local hasMining, hasHerb = api.Known()
    local wantsMine = shown ~= "herb"
    local wantsHerb = shown ~= "ore"
    for _, piece in ipairs(pieces) do
        piece.known = (piece.key == "tally") or (piece.key == "mine" and hasMining and wantsMine)
            or (piece.key == "herb" and hasHerb and wantsHerb)
        if piece.key ~= "tally" then
            -- Off keeps the picture bright and readable: only the ring turns grey
            local on = api.IsTypeOn(piece.key)
            piece.disc:SetTexture(PATH .. (on and "PieceDisc" or "PieceDiscOff"))
            if piece.art.SetDesaturation then piece.art:SetDesaturation(on and 0 or 0.1) end
            local tint = on and 1 or 0.95
            piece.art:SetVertexColor(tint, tint, tint, 1)
            SetCount(piece, api.NodeCount(piece.key))
        end
    end
end

-- Places the round buttons for the current point of the open/close slide
local function LayoutPieces()
    -- A touch of overshoot on the way out
    local p = progress - 1
    local ease = 1 + 2.4 * p * p * p + 1.4 * p * p
    for _, piece in ipairs(pieces) do
        if piece.known and progress > 0 then
            local size = PIECE_SIZE * (0.2 + 0.8 * ease)
            piece:SetSize(size, size)
            piece:ClearAllPoints()
            piece:SetPoint("CENTER", display.root, "CENTER", piece.homeX * ease, piece.homeY * ease)
            piece:SetAlpha(progress)
            piece:Show()
        else
            piece:Hide()
        end
    end
    if panel and panel:IsShown() then
        local mine, herb = false, false
        for _, piece in ipairs(pieces) do
            if piece.known and piece.key == "mine" then mine = true end
            if piece.known and piece.key == "herb" then herb = true end
        end
        panel:Fit(display.root, PanelBounds(progress, mine, herb))
    end
end

local function Look()
    shown = ReadShown()
    running = addonTable.PathPlanner:InProgress() and true or false
    local usable = #Choices() > 0
    display.letter:SetDesaturated(not usable)
    highlight:SetTexture(PATH .. "Letter" .. ({ "M", "H", "D" })[LetterButton:State()])
    if open then
        RefreshPieces()
        LayoutPieces()
    end
end

local function Draw()
    local effect = running and addonTable.RouteEffects.Get() or nil
    display:Draw(LetterButton:State(), effect, GetTime())
    local w, h = display.letter:GetSize()
    highlight:SetSize(w, h)
end

local function OnUpdate(_, elapsed)
    local moving = running
    if popAt then
        local p = (GetTime() - popAt) / POP_TIME
        if p >= 1 then
            popAt, display.pop = nil, 1
        elseif p < 0.55 then
            display.pop = 0.85 + (1.12 - 0.85) * (p / 0.55)
        else
            display.pop = 1.12 - 0.12 * ((p - 0.55) / 0.45)
        end
        moving = true
    end
    local goal = open and 1 or 0
    if progress ~= goal then
        local step = elapsed / OPEN_TIME
        progress = open and math.min(1, progress + step) or math.max(0, progress - step)
        LayoutPieces()
    end
    poll = poll + elapsed
    if poll >= IDLE_POLL then
        poll = 0
        Look()
        moving = true
    end
    if moving then Draw() end
end

-- The circle and picture of one round button (also used by the settings previews).
local function DressPiece(piece, info)
    piece.key = info.key
    piece.homeX, piece.homeY = info.x, info.y
    piece.disc = piece:CreateTexture(nil, "BACKGROUND")
    piece.disc:SetAllPoints()
    piece.disc:SetTexture(PATH .. "PieceDisc")
    piece.art = piece:CreateTexture(nil, "ARTWORK")
    piece.art:SetAllPoints()
    piece.art:SetTexture(PATH .. info.art)
    -- The crystal and leaf are added over themselves, faintly, so their color stands out.
    -- Not the bag: that washes its browns and gold out.
    if info.key ~= "tally" then
        local boost = piece:CreateTexture(nil, "ARTWORK", nil, 1)
        boost:SetAllPoints()
        boost:SetTexture(PATH .. info.art)
        boost:SetBlendMode("ADD")
        boost:SetAlpha(0.3)
    end
    if info.key == "tally" then
        piece.disc:Hide() -- the bag's picture carries its own black circle and gold ring
    end
    piece.color, piece.digits = info.color, {}
end

local function CreatePiece(container, info)
    local piece = CreateFrame("Button", nil, container)
    piece:SetFrameLevel(container:GetFrameLevel() + 12)
    DressPiece(piece, info)
    local glow = piece:CreateTexture(nil, "HIGHLIGHT")
    glow:SetAllPoints()
    glow:SetTexture(PATH .. info.art)
    glow:SetBlendMode("ADD")
    glow:SetAlpha(info.key == "tally" and 0.15 or 0.35)
    piece:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    piece:SetScript("OnClick", function(self, button)
        if button == "RightButton" then
            open = false
            return
        end
        if self.key == "tally" then
            if addonTable.RunTracker and addonTable.RunTracker.StartManualSession then
                addonTable.RunTracker:StartManualSession()
            end
        else
            api.ToggleType(self.key)
        end
        Look()
        Draw()
        if GameTooltip:IsOwned(self) then PieceTooltip(self) end
    end)
    piece:SetScript("OnEnter", PieceTooltip)
    piece:SetScript("OnLeave", function() GameTooltip:Hide() end)
    piece:HookScript("OnEnter", api.HoverEnter)
    piece:HookScript("OnLeave", api.HoverLeave)
    piece:Hide()
    return piece
end

local function ToggleOpen()
    open = not open
    if open then
        RefreshPieces()
        LayoutPieces()
    end
end

-- Shows the style picked in the settings.
function LetterButton:ApplyStyle()
    if not display then return end
    local bordered = LetterButton.Style() == "bordered"
    panel:SetShown(bordered)
    display.shadowSpan = bordered and 2.0 or nil
    display.shadow:SetAlpha(bordered and 0.7 or 1)
    LayoutPieces()
    Draw()
end

function LetterButton:ApplySkin()
    if panel then panel:Color() end
end

-- A still picture of the open button in one style, for the settings page. Built around the
-- letter's middle on its own frame; returns that frame so the caller can place it.
function LetterButton:Preview(parent, style)
    local picture = CreateFrame("Frame", nil, parent)
    picture:SetSize(1, 1)
    if style == "bordered" then
        local back = MakePanel(picture)
        back:SetFrameLevel(picture:GetFrameLevel())
        back:EnableMouse(false)
        back:Fit(picture, PanelBounds(1, true, true))
    end
    local art = addonTable.RouteEffects:Create(picture, self.SIZE)
    if style == "bordered" then
        art.shadowSpan = 2.0
        art.shadow:SetAlpha(0.7)
    end
    art:Draw(3, nil, 0)
    for _, info in ipairs(PIECES) do
        local piece = CreateFrame("Frame", nil, picture)
        piece:SetFrameLevel(picture:GetFrameLevel() + 12)
        piece:SetSize(PIECE_SIZE, PIECE_SIZE)
        piece:SetPoint("CENTER", picture, "CENTER", info.x, info.y)
        DressPiece(piece, info)
        if info.key ~= "tally" then SetCount(piece, info.key == "mine" and 172 or 241) end
    end
    return picture
end

-- Builds the button inside QuickButton's movable frame.
function LetterButton:Attach(container, callbacks)
    api = callbacks
    container:SetSize(self.SIZE, self.SIZE)
    display = addonTable.RouteEffects:Create(container, self.SIZE)

    -- Behind everything; it also drags the button, and right-clicking it opens or closes
    panel = MakePanel(container)
    panel:SetFrameLevel(container:GetFrameLevel())
    panel:RegisterForClicks("RightButtonUp")
    panel:SetScript("OnClick", function()
        ToggleOpen()
        Draw()
    end)
    panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart", api.DragStart)
    panel:SetScript("OnDragStop", api.DragStop)
    panel:HookScript("OnEnter", api.HoverEnter)
    panel:HookScript("OnLeave", api.HoverLeave)

    hit = CreateFrame("Button", nil, container)
    hit:SetSize(HIT_SIZE, HIT_SIZE)
    hit:SetPoint("CENTER", container, "CENTER", 0, 0)
    hit:SetFrameLevel(container:GetFrameLevel() + 10)
    highlight = hit:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetPoint("CENTER")
    highlight:SetBlendMode("ADD")
    highlight:SetAlpha(0.18)
    hit:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    hit:SetScript("OnClick", function(self, button)
        if button == "RightButton" then
            ToggleOpen()
        else
            Click()
            if open then -- the new letter shows its own round buttons right away
                RefreshPieces()
                LayoutPieces()
            end
        end
        Draw()
        if GameTooltip:IsOwned(self) then LetterTooltip(self) end
    end)
    hit:RegisterForDrag("LeftButton")
    hit:SetScript("OnDragStart", api.DragStart)
    hit:SetScript("OnDragStop", api.DragStop)
    hit:SetScript("OnEnter", LetterTooltip)
    hit:SetScript("OnLeave", function() GameTooltip:Hide() end)
    hit:HookScript("OnEnter", api.HoverEnter)
    hit:HookScript("OnLeave", api.HoverLeave)

    for i, info in ipairs(PIECES) do
        pieces[i] = CreatePiece(container, info)
    end

    container:SetScript("OnUpdate", OnUpdate)
    Look()
    self:ApplyStyle()
end

function LetterButton:Refresh()
    if not display then return end
    Look()
    Draw()
end
