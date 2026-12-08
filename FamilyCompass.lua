-- FamilyCompass.lua
-- SHARED between Xal's Xpedited Routes and Xal's Places. MASTER COPY:
-- D:\WoW_Addons\Dev\Assets\Places\ - edit it there, then run sync.ps1. Anything that
-- differs between the two addons comes from each one's PlacesHost.lua.
--
-- The family compass's look, shared by the route arrow (Beacon.lua) and the Places arrow
-- (PlacesArrow.lua): a medallion in its own ornate ring, an arrowhead in the ring's metal
-- circling it, and the yards and a name underneath. Nothing sits behind the medallion (the
-- way Xal's North Star was finished); the art is made by
-- mockups\XalsXpeditedRoutes\make_compass_textures.ps1.
local addonName, addonTable = ...
local FamilyCompass = {}
addonTable.FamilyCompass = FamilyCompass

local TEXTURES = "Interface\\AddOns\\" .. addonName .. "\\Textures\\Arrow\\"
local FONT = "Interface\\AddOns\\" .. addonName .. "\\Fonts\\Inter-SemiBold.ttf"

FamilyCompass.SIZE = 84 -- the medallion, at 100%
FamilyCompass.PLACES_CENTER = "Centerpiece"  -- the Routes map
FamilyCompass.ROUTE_CENTER = "CenterRoute"   -- the bronze medallion

-- The arrowhead matches each medallion's ring.
local GOLD = { 1, 0.80, 0.24 }
local HEAD_COLORS = { Centerpiece = GOLD, CenterRoute = { 0.90, 0.68, 0.38 } }

local RADIUS = 63 -- how far the arrowhead circles from the middle
local HEAD_SIZE = 41.5 -- the arrowhead's texture, padding included
local TURN_EASE = 12 -- higher turns the arrow to a new bearing faster

-- The Places arrowhead's color, which its path on the maps shares.
function FamilyCompass.LineColor()
    return GOLD[1], GOLD[2], GOLD[3]
end

-- The silver arrows (art from Dev\Assets\Arrows). Each picture is a square whose middle is
-- the point the arrow turns around, so the pointer turns in place over a still centre. An
-- addon uses them by carrying the art and calling view:SetLook.
FamilyCompass.LOOKS = {
    { key = "arc", name = "Open arc", pointer = "OpenArcPointer", center = "OpenArcCenter", yardsTop = -54 },
    { key = "needle", name = "Needle", pointer = "NeedlePointer", yardsTop = -48 },
    { key = "ring", name = "Ring", pointer = "GemRingPointer", center = "GemRingCenter", inside = true, nameTop = -62 },
}
local LOOK_SIZE = 122 -- the square, at 100%

local View = {}
View.__index = View

-- A color for the arrowhead in place of the ring's (progress coloring), or nil.
function View:SetHeadColor(color)
    if self.look then return self.head:SetVertexColor(1, 1, 1) end -- painted art keeps its own
    color = color or self.ringColor
    self.head:SetVertexColor(color[1], color[2], color[3])
end

-- angle is counter-clockwise from straight ahead.
local function Draw(self, angle)
    if self.look then
        self.head:SetRotation(angle)
        self.head:ClearAllPoints()
        self.head:SetPoint("CENTER", self.holder, "CENTER")
        return
    end
    local radius = RADIUS * self.scale
    local x, y = -math.sin(angle) * radius, math.cos(angle) * radius
    for _, texture in ipairs({ self.head, self.shine }) do
        texture:SetRotation(angle)
        texture:ClearAllPoints()
        texture:SetPoint("CENTER", self.holder, "CENTER", x, y)
    end
end

-- Turns the arrowhead to a bearing; it eases there over a few frames.
function View:Point(angle)
    self.target = angle
    if not self.angle then
        self.angle = angle
        Draw(self, angle)
    end
end

-- The next bearing is taken at once, with no swing from the old one.
function View:Reset()
    self.angle, self.target = nil, nil
end

function View:SetYards(text)
    if not self.yards then return end
    text = text or ""
    if self.look and self.look.inside then text = text:gsub(" yd", "\nyd") end
    self.yards:SetText(text)
end

-- Swaps in one of the silver arrows (a key from FamilyCompass.LOOKS).
function View:SetLook(key)
    for _, look in ipairs(FamilyCompass.LOOKS) do
        if look.key == key then
            self.look = look
            self.head:SetTexture(TEXTURES .. look.pointer)
            self.head:SetVertexColor(1, 1, 1)
            self.shine:Hide()
            if look.center then self.picture:SetTexture(TEXTURES .. look.center) end
            self.picture:SetShown(look.center ~= nil)
            self:Layout(self.scale, self.textScale)
            if self.yards then
                local shown = self.yards:GetText()
                if shown then self:SetYards((shown:gsub("\n", " "))) end
            end
        end
    end
end

function View:SetName(text)
    if self.name then self.name:SetText(text or "") end
end

function View:SetShown(shown)
    self.holder:SetShown(shown)
end

-- Sizes everything: scale for the compass, textScale for the writing under it.
function View:Layout(scale, textScale)
    self.scale = scale or 1
    local s = self.scale
    self.textScale = textScale
    local look = self.look
    local size = (look and LOOK_SIZE or FamilyCompass.SIZE) * s
    self.picture:SetSize(size, size)
    self.picture:ClearAllPoints()
    self.picture:SetPoint("CENTER", self.holder, "CENTER")
    for _, texture in ipairs({ self.head, self.shine }) do
        local head = (look and LOOK_SIZE or HEAD_SIZE) * s
        texture:SetSize(head, head)
    end
    Draw(self, self.angle or 0)
    if self.yards then
        local t = textScale or 1
        self.yards:SetFont(FONT, 16 * t, "OUTLINE")
        self.yards:ClearAllPoints()
        if look and look.inside then
            self.yards:SetPoint("CENTER", self.holder, "CENTER")
        else
            self.yards:SetPoint("TOP", self.holder, "CENTER", 0, (look and look.yardsTop or -84) * s)
        end
        self.name:ClearAllPoints()
        if look and look.inside then
            self.name:SetPoint("TOP", self.holder, "CENTER", 0, look.nameTop * s)
        else
            self.name:SetPoint("TOP", self.yards, "BOTTOM", 0, -3)
        end
        self.name:SetFont(FONT, 13 * t, "OUTLINE")
        self.name:SetWidth(240 * t)
    end
end

-- Builds a compass in the middle of parent. picture is one of the CENTER paths above;
-- withText adds the yards and name underneath (a settings preview goes without).
function FamilyCompass.New(parent, picture, withText)
    local view = setmetatable({ scale = 1, ringColor = HEAD_COLORS[picture] or GOLD }, View)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetAllPoints(parent)
    view.holder = holder

    local function Layer(layer, sublevel, file)
        local texture = holder:CreateTexture(nil, layer, nil, sublevel)
        texture:SetTexture(TEXTURES .. file)
        return texture
    end
    view.picture = Layer("ARTWORK", 0, picture)
    view.head = Layer("OVERLAY", 1, "ArrowHead")
    view.shine = Layer("OVERLAY", 2, "ArrowShine")

    if withText then
        local function Writing()
            local text = holder:CreateFontString(nil, "OVERLAY")
            text:SetFont(FONT, 13, "OUTLINE")
            text:SetShadowOffset(1, -2)
            text:SetShadowColor(0, 0, 0, 0.8)
            text:SetTextColor(1, 1, 1)
            return text
        end
        view.yards = Writing()
        view.name = Writing()
        view.name:SetPoint("TOP", view.yards, "BOTTOM", 0, -3)
        view.name:SetJustifyH("CENTER")
        view.name:SetWordWrap(true)
        view.name:SetMaxLines(2)
    end

    holder:SetScript("OnUpdate", function(_, elapsed)
        if not (view.angle and view.target) then return end
        -- the shortest way round
        local delta = (view.target - view.angle + math.pi) % (2 * math.pi) - math.pi
        view.angle = view.angle + delta * (1 - math.exp(-TURN_EASE * elapsed))
        Draw(view, view.angle)
    end)

    view:Layout(1, 1)
    view:SetHeadColor(nil)
    return view
end
