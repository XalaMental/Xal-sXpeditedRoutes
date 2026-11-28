-- Xals3D.lua
-- Xal's addon family - the shared 3D look: raised rims, rounded bars, pill buttons,
-- pill switches and sliders, all tinted with the current skin (XalsSkins.lua).
--
-- MASTER COPY: D:\WoW_Addons\Dev\Assets\Skins\Xals3D.lua  (art: Assets\Skins\3D\)
-- A WoW addon can't read another addon's files, so every addon ships its OWN copy of
-- this file and of the art in Textures\3D\. Edit the master, then copy it into each
-- addon - never edit an addon's copy on its own.
--
-- To use it: list Xals3D.lua in the .toc after BrandStyle.lua and XalsSkins.lua. It
-- replaces these on addonTable.BrandStyle, so existing windows pick up the look:
--   DrawBorder, DrawDivider, DrawHeaderDivider, MakeButton, MakeCheckbox
-- and adds:
--   MakeSwitch(parent)                       pill switch (SetChecked/GetChecked/OnToggle)
--   MakeSlider(name, parent, width)          3D track and ball
--   Rim(host, kind, region, expand, size)    3D frame ("outer", "inner", "tile", "tileOn")
--   VBar(parent)                             upright divider
--
-- The art is grey; the colors come from the skin at the moment a widget is built.
local addonName, addonTable = ...
local Brand = addonTable.BrandStyle
if not Brand then return end

local PATH = "Interface\\AddOns\\" .. addonName .. "\\Textures\\3D\\"
local WHITE, BLACK = { 1, 1, 1 }, { 0, 0, 0 }

local function Blend(a, b, t)
    return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t }
end

-- Keeps a color bright enough to be seen on a dark skin.
local function Lift(c, floor)
    if Brand.IS_LIGHT then return c end
    local light = 0.299 * c[1] + 0.587 * c[2] + 0.114 * c[3]
    if light >= floor then return c end
    return Blend(c, WHITE, (floor - light) / (1 - light))
end

local function Colors()
    -- The fallbacks cover an addon whose BrandStyle has no skin color tables yet.
    local head = Brand.HEADER_COLOR or Brand.ACCENT
    local win = Brand.WINDOW_BG or Brand.BG
    local line = Brand.DIVIDER_COLOR or { 0.2, 0.2, 0.3 }
    local desc = Brand.DESC_COLOR or { 0.62, 0.62, 0.62 }
    local body = Brand.BODY_COLOR or { 0.85, 0.85, 0.85 }
    return {
        outer = Lift(Blend(head, line, 0.3), 0.30),
        inner = Lift(line, 0.20),
        tile = Lift(line, 0.20),
        tileOn = Lift(Blend(head, WHITE, 0.2), 0.55),
        bar = Lift(Blend(line, head, 0.4), 0.28),
        headBar = Lift(Blend(head, line, 0.2), 0.34),
        onFill = Blend(head, win, 0.28),
        onRim = Lift(Blend(head, WHITE, 0.15), 0.45),
        offFill = Blend(win, BLACK, Brand.IS_LIGHT and 0.05 or 0.35),
        offRim = Lift(line, 0.20),
        onKnob = Blend(head, WHITE, 0.78),
        offKnob = desc,
        knob = Blend(head, WHITE, 0.5),
        buttonFill = Blend(line, win, 0.25),
        buttonRim = Lift(Blend(head, line, 0.35), 0.28),
        pickedFill = Blend(head, win, 0.55),
        label = body,
    }
end

local function Art(host, file, layer, sub, color)
    local tex = host:CreateTexture(nil, layer, nil, sub)
    tex:SetTexture(PATH .. file)
    if color then tex:SetVertexColor(color[1], color[2], color[3], 1) end
    return tex
end

-- ── Rim(): a 3D frame cut in nine pieces (the middle is left open) ────────────────
local RIM_SIZE = { outer = 30, inner = 24, tile = 18, tileOn = 18 }
local CUT = 56 / 256

function Brand.Rim(host, kind, region, expand, size)
    local c = size or RIM_SIZE[kind] or 24
    region = region or host
    expand = expand or 0
    local parts = {}
    local function Piece(l, r, t, b)
        local tex = Art(host, "Frame", "ARTWORK", 4)
        tex:SetTexCoord(l, r, t, b)
        parts[#parts + 1] = tex
        return tex
    end
    local function Corner(point, dx, dy, ...)
        local tex = Piece(...)
        tex:SetSize(c, c)
        tex:SetPoint(point, region, point, dx * expand, dy * expand)
        return tex
    end
    local tl = Corner("TOPLEFT", -1, 1, 0, CUT, 0, CUT)
    local tr = Corner("TOPRIGHT", 1, 1, 1 - CUT, 1, 0, CUT)
    local bl = Corner("BOTTOMLEFT", -1, -1, 0, CUT, 1 - CUT, 1)
    local br = Corner("BOTTOMRIGHT", 1, -1, 1 - CUT, 1, 1 - CUT, 1)
    local function Edge(a, aPoint, b, bPoint, ...)
        local tex = Piece(...)
        tex:SetPoint("TOPLEFT", a, aPoint, 0, 0)
        tex:SetPoint("BOTTOMRIGHT", b, bPoint, 0, 0)
    end
    Edge(tl, "TOPRIGHT", tr, "BOTTOMLEFT", CUT, 1 - CUT, 0, CUT)
    Edge(bl, "TOPRIGHT", br, "BOTTOMLEFT", CUT, 1 - CUT, 1 - CUT, 1)
    Edge(tl, "BOTTOMLEFT", bl, "TOPRIGHT", 0, CUT, CUT, 1 - CUT)
    Edge(tr, "BOTTOMLEFT", br, "TOPRIGHT", 1 - CUT, 1, CUT, 1 - CUT)

    local rim = {}
    function rim:SetKind(newKind)
        local color = Colors()[newKind]
        for _, tex in ipairs(parts) do tex:SetVertexColor(color[1], color[2], color[3], 1) end
    end
    rim:SetKind(kind)
    return rim
end

-- ── Bars: rounded dividers ─────────────────────────────────────────────────────
local BAR_CAP = 32 / 512

local function Bar(parent, upright, color, thick)
    local bar = CreateFrame("Frame", nil, parent)
    local file = upright and "BarUp" or "BarFlat"
    local first, middle, last = Art(bar, file, "ARTWORK", 0, color), Art(bar, file, "ARTWORK", 0, color), Art(bar, file, "ARTWORK", 0, color)
    local cap = thick * 1.4
    if upright then
        bar:SetWidth(thick)
        first:SetTexCoord(0, 1, 0, BAR_CAP)
        middle:SetTexCoord(0, 1, BAR_CAP, 1 - BAR_CAP)
        last:SetTexCoord(0, 1, 1 - BAR_CAP, 1)
        first:SetPoint("TOPLEFT")
        first:SetPoint("TOPRIGHT")
        first:SetHeight(cap)
        last:SetPoint("BOTTOMLEFT")
        last:SetPoint("BOTTOMRIGHT")
        last:SetHeight(cap)
        middle:SetPoint("TOPLEFT", first, "BOTTOMLEFT")
        middle:SetPoint("BOTTOMRIGHT", last, "TOPRIGHT")
    else
        bar:SetHeight(thick)
        first:SetTexCoord(0, BAR_CAP, 0, 1)
        middle:SetTexCoord(BAR_CAP, 1 - BAR_CAP, 0, 1)
        last:SetTexCoord(1 - BAR_CAP, 1, 0, 1)
        first:SetPoint("TOPLEFT")
        first:SetPoint("BOTTOMLEFT")
        first:SetWidth(cap)
        last:SetPoint("TOPRIGHT")
        last:SetPoint("BOTTOMRIGHT")
        last:SetWidth(cap)
        middle:SetPoint("TOPLEFT", first, "TOPRIGHT")
        middle:SetPoint("BOTTOMRIGHT", last, "BOTTOMLEFT")
    end
    return bar
end

function Brand.VBar(parent, thick)
    return Bar(parent, true, Colors().bar, thick or 10)
end

function Brand.DrawBorder(f)
    return Brand.Rim(f, "outer", f, 8)
end

function Brand.DrawDivider(parent, x, y, width)
    local bar = Bar(parent, false, Colors().bar, 10)
    bar:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
    bar:SetWidth(width)
    return bar
end

function Brand.DrawHeaderDivider(parent, x, y, width)
    local bar = Bar(parent, false, Colors().headBar, 13)
    bar:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
    bar:SetWidth(width)
    return bar
end

-- ── Pill: a fill and a rim, stretched without bending the round ends ─────────────
local PILL_CAP = 70 / 256

local function Pill(host, height, layer)
    local pill = { fill = {}, rim = {} }
    local cap = height * 70 / 128
    for n, spec in ipairs({ { "fill", "PillFill", 0 }, { "rim", "PillRim", 1 } }) do
        local key, file, sub = spec[1], spec[2], spec[3]
        local left, middle, right = Art(host, file, layer, sub), Art(host, file, layer, sub), Art(host, file, layer, sub)
        left:SetTexCoord(0, PILL_CAP, 0, 1)
        middle:SetTexCoord(PILL_CAP, 1 - PILL_CAP, 0, 1)
        right:SetTexCoord(1 - PILL_CAP, 1, 0, 1)
        left:SetSize(cap, height)
        right:SetSize(cap, height)
        left:SetPoint("LEFT", host, "LEFT", 0, 0)
        right:SetPoint("RIGHT", host, "RIGHT", 0, 0)
        middle:SetPoint("TOPLEFT", left, "TOPRIGHT")
        middle:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT")
        pill[key] = { left, middle, right }
        pill[n] = pill[key]
    end
    function pill:Paint(fill, rim, alpha)
        for i = 1, 3 do
            self.fill[i]:SetVertexColor(fill[1], fill[2], fill[3], 1)
            self.rim[i]:SetVertexColor(rim[1], rim[2], rim[3], 1)
            self.fill[i]:SetAlpha(alpha or 1)
            self.rim[i]:SetAlpha(alpha or 1)
        end
    end
    return pill
end

-- ── Buttons ────────────────────────────────────────────────────────────────────
-- SetSelected(bool) lights the button; SetBorderColor(r, g, b) tints its label;
-- SetPlain(true) shows the pill only while selected or hovered (sidebar tabs).
function Brand.MakeButton(parent, text, w, h, onClick)
    local btn = CreateFrame("Button", nil, parent)
    PixelUtil.SetSize(btn, w, h)
    local pill = Pill(btn, h, "BACKGROUND")

    local label = btn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetPoint("CENTER")
    label:SetText(text)
    btn.label = label

    local plain, over, own = false, false, nil
    local function Draw()
        local c = Colors()
        local color = own or c.label
        label:SetTextColor(color[1], color[2], color[3], 1)
        local fill = btn.selected and c.pickedFill or c.buttonFill
        local rim = btn.selected and c.tileOn or c.buttonRim
        if over and not btn.selected then rim = Blend(rim, WHITE, 0.3) end
        local alpha = 1
        if plain and not btn.selected then alpha = over and 0.45 or 0 end
        pill:Paint(fill, rim, alpha)
    end
    Draw()

    btn:SetScript("OnEnter", function() over = true; Draw() end)
    btn:SetScript("OnLeave", function() over = false; Draw() end)
    if onClick then btn:SetScript("OnClick", onClick) end

    function btn:SetSelected(selected)
        self.selected = selected
        Draw()
    end
    function btn:SetBorderColor(r, g, b)
        own = { r, g, b }
        Draw()
    end
    function btn:SetPlain(on)
        plain = on
        Draw()
    end
    return btn
end

-- ── Switch ─────────────────────────────────────────────────────────────────────
local PILL_W, PILL_H, KNOB, TRAVEL = 40, 20, 16, 9
local SLIDE_TIME = 0.12

function Brand.MakeSwitch(parent)
    local c = Colors()
    local sw = CreateFrame("Button", nil, parent)
    PixelUtil.SetSize(sw, PILL_W, PILL_H)

    local function Part(layer, sub, file, w, h, color)
        local tex = Art(sw, file, layer, sub, color)
        tex:SetSize(w, h)
        tex:SetPoint("CENTER", sw, "CENTER", 0, 0)
        return tex
    end

    Part("BACKGROUND", 0, "PillFill", PILL_W, PILL_H, c.offFill)
    local onFill = Part("BACKGROUND", 1, "PillFill", PILL_W, PILL_H, c.onFill)
    Part("BORDER", 0, "PillRim", PILL_W, PILL_H, c.offRim)
    local onRim = Part("BORDER", 1, "PillRim", PILL_W, PILL_H, c.onRim)
    local shadow = Part("ARTWORK", 0, "PillKnob", KNOB, KNOB, BLACK)
    local offKnob = Part("ARTWORK", 2, "PillKnob", KNOB, KNOB, c.offKnob)
    local onKnob = Part("ARTWORK", 3, "PillKnob", KNOB, KNOB, c.onKnob)

    local hover = Art(sw, "PillFill", "HIGHLIGHT", 0)
    hover:SetAllPoints()
    hover:SetBlendMode("ADD")
    hover:SetAlpha(0.08)

    sw.checked = false
    local position = 0 -- 0 = off, 1 = on
    local function Draw()
        local x = -TRAVEL + 2 * TRAVEL * position
        shadow:ClearAllPoints()
        shadow:SetPoint("CENTER", sw, "CENTER", x, -1.5)
        offKnob:ClearAllPoints()
        offKnob:SetPoint("CENTER", sw, "CENTER", x, 0)
        onKnob:ClearAllPoints()
        onKnob:SetPoint("CENTER", sw, "CENTER", x, 0)
        onFill:SetAlpha(position)
        onRim:SetAlpha(position)
        onKnob:SetAlpha(position)
        shadow:SetAlpha(0.6)
    end
    Draw()

    local function Slide(self, elapsed)
        local goal = self.checked and 1 or 0
        local step = elapsed / SLIDE_TIME
        position = goal > position and math.min(goal, position + step) or math.max(goal, position - step)
        Draw()
        if position == goal then self:SetScript("OnUpdate", nil) end
    end

    -- Set from code (a page opening, a reset): jumps straight there.
    function sw:SetChecked(state)
        self.checked = state and true or false
        position = self.checked and 1 or 0
        self:SetScript("OnUpdate", nil)
        Draw()
    end
    function sw:GetChecked()
        return self.checked
    end
    sw:SetScript("OnClick", function(self)
        self.checked = not self.checked
        self:SetScript("OnUpdate", Slide)
        if self.OnToggle then self.OnToggle(self) end
    end)
    return sw
end

function Brand.MakeCheckbox(parent)
    return Brand.MakeSwitch(parent)
end

-- ── Slider ─────────────────────────────────────────────────────────────────────
function Brand.MakeSlider(name, parent, width)
    local c = Colors()
    local slider = CreateFrame("Slider", name, parent)
    slider:SetOrientation("HORIZONTAL")
    slider:SetSize(width or 220, 18)
    slider:EnableMouse(true)

    local groove = CreateFrame("Frame", nil, slider)
    groove:SetPoint("LEFT")
    groove:SetPoint("RIGHT")
    groove:SetHeight(12)
    groove:SetFrameLevel(math.max(0, slider:GetFrameLevel() - 1))
    Pill(groove, 12, "BACKGROUND"):Paint(c.offFill, c.offRim)

    slider:SetThumbTexture(PATH .. "PillKnob")
    local thumb = slider:GetThumbTexture()
    thumb:SetSize(20, 20)
    thumb:SetVertexColor(c.knob[1], c.knob[2], c.knob[3], 1)
    return slider
end
