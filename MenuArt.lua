-- MenuArt.lua
-- Xal's Xpedited Routes - the pieces its windows are made of: charcoal panels with a
-- silver rim, raised silver lettering, switches, sliders and buttons. Used by the
-- settings window, the pop-ups, What's New and the Gather Tally.
local addonName, addonTable = ...
local Art = {}
addonTable.MenuArt = Art
local Brand = addonTable.BrandStyle

Art.PATH = "Interface\\AddOns\\" .. addonName .. "\\Textures\\Menu\\"
Art.HEAD_FONT = Brand.TITLE_FONT_PATH

local COLOR = {
    window = "17181d", page = "1b1c22", side = "15161a", text = "f1f2f5", desc = "9a9ea8",
    accent = "37c46c", value = "6fe09a", tab = "a7abb5", blurb = "b9bec8", silver = "c9ccd6",
    white = "ffffff", black = "000000", under = "3a3d47", face = "ccced8",
}

function Art.RGB(color)
    local hex = COLOR[color] or color
    return tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255
end

function Art.Fill(parent, color, layer, sub, alpha)
    local t = parent:CreateTexture(nil, layer or "BACKGROUND", nil, sub)
    local r, g, b = Art.RGB(color)
    t:SetColorTexture(r, g, b, alpha or 1)
    return t
end

-- file is a name in Textures\Menu, or a full Interface\ path
function Art.File(file)
    if file:find("\\") then return file end
    return Art.PATH .. file
end

function Art.Picture(parent, file, w, h, layer, sub)
    local t = parent:CreateTexture(nil, layer or "ARTWORK", nil, sub)
    t:SetTexture(Art.File(file))
    if w then t:SetSize(w, h) end
    return t
end

function Art.Words(parent, text, size, color, bold)
    local r, g, b = Art.RGB(color or "text")
    local fs = Brand.FS(parent, text, bold and Brand.BODY_SEMIBOLD_FONT_PATH or Brand.BODY_FONT_PATH, size, "", r, g, b)
    fs:SetJustifyH("LEFT")
    return fs
end

-- the serif lettering of labels and tabs
function Art.Serif(parent, text, size, color)
    local r, g, b = Art.RGB(color or "text")
    local fs = Brand.FS(parent, text, Art.HEAD_FONT, size, "", r, g, b)
    fs:SetShadowOffset(1, -2)
    fs:SetShadowColor(0, 0, 0, 0.9)
    fs:SetJustifyH("LEFT")
    return fs
end

-- a paragraph that wraps at width
function Art.Paragraph(parent, text, size, color, width)
    local fs = Art.Words(parent, "", size, color)
    fs:SetWidth(width)
    fs:SetWordWrap(true)
    fs:SetSpacing(3)
    fs:SetText(text)
    return fs
end

-- Raised silver lettering: a soft shadow, a dark side, a silver face and a bright top half.
function Art.Raised(parent, text, size)
    local holder = CreateFrame("Frame", nil, parent)

    local function Copy(host, color, dy, flags, alpha)
        local fs = host:CreateFontString(nil, "OVERLAY")
        fs:SetFont(Art.HEAD_FONT, size, flags or "")
        local r, g, b = Art.RGB(color)
        fs:SetTextColor(r, g, b, alpha or 1)
        fs:SetText(text)
        fs:SetPoint("TOPLEFT", holder, "TOPLEFT", 2, -3 + dy)
        return fs
    end

    Copy(holder, "black", -4, "", 0.6)
    Copy(holder, "under", -2)
    local face = Copy(holder, "face", 0, "OUTLINE")
    local top = CreateFrame("Frame", nil, holder)
    top:SetClipsChildren(true)
    top:SetPoint("TOPLEFT", holder, "TOPLEFT")
    Copy(top, "white", 0, "OUTLINE")

    local w = math.ceil(face:GetStringWidth()) + 6
    holder:SetSize(w, math.floor(size * 1.5 + 0.5))
    top:SetSize(w, math.floor(size * 0.55 + 3.5))
    return holder
end

--------------------------------------------------------------------------------
-- Stretchable panels
--------------------------------------------------------------------------------
-- A nine-piece panel filling frame: the corners keep their size, the rest stretches.
-- file is one of Window, Card, Tile, TileOn, Field.
function Art.Slice(frame, file, corner, layer, sub)
    corner = corner or 12
    local edge = 0.375 -- the corner's share of the picture
    local cuts = { { 0, edge }, { edge, 1 - edge }, { 1 - edge, 1 } }
    local pieces = {}
    for row = 1, 3 do
        for col = 1, 3 do
            local t = frame:CreateTexture(nil, layer or "BACKGROUND", nil, sub)
            t:SetTexture(Art.PATH .. file)
            t:SetTexCoord(cuts[col][1], cuts[col][2], cuts[row][1], cuts[row][2])
            local left = col == 1 and 0 or (col == 2 and corner or -corner)
            local right = col == 1 and corner or (col == 2 and -corner or 0)
            local top = row == 1 and 0 or (row == 2 and -corner or corner)
            local bottom = row == 1 and -corner or (row == 2 and corner or 0)
            t:SetPoint("TOPLEFT", frame, (row == 3 and "BOTTOM" or "TOP") .. (col == 3 and "RIGHT" or "LEFT"), left, top)
            t:SetPoint("BOTTOMRIGHT", frame, (row == 1 and "TOP" or "BOTTOM") .. (col == 1 and "LEFT" or "RIGHT"), right, bottom)
            pieces[#pieces + 1] = t
        end
    end
    local panel = {}
    function panel:SetFile(name)
        for _, t in ipairs(pieces) do t:SetTexture(Art.PATH .. name) end
    end
    function panel:SetShown(shown)
        for _, t in ipairs(pieces) do t:SetShown(shown) end
    end
    function panel:SetAlpha(alpha)
        for _, t in ipairs(pieces) do t:SetAlpha(alpha) end
    end
    return panel
end

-- a pill that stretches sideways (the button art): the ends keep their shape
local function ThreeSlice(frame, file, height, layer)
    local ends = height / 2
    local pieces = {}
    for i, cut in ipairs({ { 0, 0.125 }, { 0.125, 0.875 }, { 0.875, 1 } }) do
        local t = frame:CreateTexture(nil, layer)
        t:SetTexture(Art.PATH .. file)
        t:SetTexCoord(cut[1], cut[2], 0, 1)
        t:SetHeight(height)
        if i == 1 then
            t:SetPoint("LEFT", frame, "LEFT")
            t:SetWidth(ends)
        elseif i == 3 then
            t:SetPoint("RIGHT", frame, "RIGHT")
            t:SetWidth(ends)
        else
            t:SetPoint("LEFT", frame, "LEFT", ends, 0)
            t:SetPoint("RIGHT", frame, "RIGHT", -ends, 0)
        end
        pieces[i] = t
    end
    return pieces
end

--------------------------------------------------------------------------------
-- Controls
--------------------------------------------------------------------------------
-- a raised button, wide enough for its label unless width is given
function Art.Button(parent, label, onClick, width, height)
    height = height or 32
    local b = CreateFrame("Button", nil, parent)
    local face = ThreeSlice(b, "Button", height, "BACKGROUND")
    local glow = ThreeSlice(b, "Button", height, "HIGHLIGHT")
    for _, t in ipairs(glow) do
        t:SetBlendMode("ADD")
        t:SetAlpha(0.18)
    end
    local fs = Art.Serif(b, label, 13, "white")
    fs:SetPoint("CENTER", 0, 0)
    b:SetSize(width or math.ceil(fs:GetStringWidth()) + 38, height)
    b:SetScript("OnMouseDown", function() fs:SetPoint("CENTER", 0, -1) end)
    b:SetScript("OnMouseUp", function() fs:SetPoint("CENTER", 0, 0) end)
    if onClick then b:SetScript("OnClick", onClick) end
    b.label = fs
    function b:SetSelected(selected)
        for _, t in ipairs(face) do t:SetTexture(Art.PATH .. (selected and "ButtonOn" or "Button")) end
    end
    return b
end

-- the on/off switch picture; the row around it does the clicking
function Art.Switch(parent)
    local t = Art.Picture(parent, "SwitchOff", 50, 24)
    function t:SetOn(on)
        self:SetTexture(Art.PATH .. (on and "SwitchOn" or "SwitchOff"))
    end
    return t
end

function Art.Slider(parent, width, low, high, step)
    local slider = CreateFrame("Slider", nil, parent)
    slider:SetOrientation("HORIZONTAL")
    slider:SetSize(width, 20)
    slider:EnableMouse(true)

    local groove = CreateFrame("Frame", nil, slider)
    groove:SetPoint("LEFT")
    groove:SetPoint("RIGHT")
    groove:SetHeight(10)
    groove:SetFrameLevel(math.max(0, slider:GetFrameLevel() - 1))
    Art.Slice(groove, "Field", 5)

    slider:SetThumbTexture(Art.PATH .. "SliderThumb")
    slider:GetThumbTexture():SetSize(20, 20)
    slider:SetMinMaxValues(low, high)
    slider:SetValueStep(step)
    slider:SetObeyStepOnDrag(true)
    return slider
end

-- a red-free close cross
function Art.Close(parent, size, onClick)
    local close = CreateFrame("Button", nil, parent)
    close:SetSize(size, size)
    close:SetNormalTexture(Art.PATH .. "Close")
    close:SetHighlightTexture(Art.PATH .. "Close", "ADD")
    close:GetHighlightTexture():SetAlpha(0.3)
    close:SetScript("OnClick", onClick)
    return close
end

-- the silver line that fades out to the right, after a section name
function Art.Rule(parent, height)
    local t = Art.Picture(parent, "Rule")
    t:SetHeight(height or 2)
    return t
end

--------------------------------------------------------------------------------
-- Pop-ups
--------------------------------------------------------------------------------
local POP_W = 390
local popups = {}

-- a card of points, each with an emerald diamond; returns the card and its height
local function Points(parent, items, width)
    local card = CreateFrame("Frame", nil, parent)
    Art.Slice(card, "Card", 12)
    local y = 4
    for _, item in ipairs(items) do
        local mark = card:CreateTexture(nil, "ARTWORK")
        mark:SetSize(6, 6)
        mark:SetRotation(math.pi / 4)
        mark:SetColorTexture(Art.RGB("accent"))
        mark:SetPoint("TOPLEFT", card, "TOPLEFT", 14, -(y + 11))
        local words = Art.Paragraph(card, item, 13, "text", width - 40)
        words:SetPoint("TOPLEFT", card, "TOPLEFT", 30, -(y + 7))
        y = y + math.ceil(words:GetStringHeight()) + 14
    end
    card:SetSize(width, y + 4)
    return card, y + 4
end
Art.Points = Points

local function BuildPopup(name, spec)
    local f = CreateFrame("Frame", name, UIParent)
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:SetToplevel(true)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 160)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    Art.Slice(f, "Window", 12)
    f:Hide()
    tinsert(UISpecialFrames, name)

    local bundle = Art.Picture(f, "Bundle", 52, 52)
    bundle:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -10)
    local title = Art.Raised(f, spec.title, 20)
    title:SetPoint("LEFT", bundle, "RIGHT", 8, 0)
    local line = Art.Picture(f, "HeaderLine")
    line:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -70)
    line:SetPoint("TOPRIGHT", f, "TOPRIGHT", -16, -70)
    line:SetHeight(2)

    local y = 86
    local said = Art.Paragraph(f, spec.text, 13, "text", POP_W - 40)
    said:SetJustifyH(spec.align or "CENTER")
    said:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -y)
    y = y + math.ceil(said:GetStringHeight()) + 4

    if spec.items then
        local card, height = Points(f, spec.items, POP_W - 40)
        card:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -(y + 8))
        y = y + height + 8
    end

    if spec.edit then
        local field = CreateFrame("Frame", nil, f)
        field:SetSize(POP_W - 40, 32)
        field:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -(y + 10))
        Art.Slice(field, "Field", 10)
        local box = CreateFrame("EditBox", nil, field)
        box:SetPoint("TOPLEFT", 10, 0)
        box:SetPoint("BOTTOMRIGHT", -10, 0)
        box:SetAutoFocus(false)
        box:SetFont(Brand.BODY_SEMIBOLD_FONT_PATH, 13, "")
        box:SetTextColor(1, 1, 1)
        box:SetJustifyH("CENTER")
        local function Whole()
            box:SetText(f.link or spec.edit)
            box:HighlightText()
        end
        -- the link stays as it is, ready to copy
        box:SetScript("OnTextChanged", function(_, typed) if typed then Whole() end end)
        box:SetScript("OnMouseUp", Whole)
        box:SetScript("OnEscapePressed", function() f:Hide() end)
        f:SetScript("OnShow", function()
            Whole()
            box:SetFocus()
        end)
        y = y + 42
        local hint = Art.Words(f, "Press Ctrl+C to copy", 12, "desc")
        hint:SetPoint("TOP", f, "TOP", 0, -(y + 6))
        y = y + 20
    end

    local row = CreateFrame("Frame", nil, f)
    row:SetHeight(32)
    local x = 0
    for _, entry in ipairs(spec.buttons) do
        local button = Art.Button(row, entry[1], function()
            f:Hide()
            if entry[2] then entry[2]() end
        end)
        button:SetWidth(math.max(112, button:GetWidth()))
        button:SetPoint("LEFT", row, "LEFT", x, 0)
        x = x + button:GetWidth() + 14
    end
    row:SetWidth(x - 14)
    row:SetPoint("TOP", f, "TOP", 0, -(y + 12))

    f:SetSize(POP_W, y + 60)
    return f
end

-- spec: title, text, align, items (list), edit (a link to copy), buttons {{label, onClick}}
function Art.Popup(name, spec)
    local f = popups[name]
    if not f then
        f = BuildPopup(name, spec)
        popups[name] = f
    end
    f.link = spec.edit
    f:Hide()
    f:Show()
    f:Raise()
    return f
end

