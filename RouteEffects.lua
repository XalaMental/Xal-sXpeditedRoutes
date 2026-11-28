-- RouteEffects.lua
-- Xal's Xpedited Routes
--
-- The gathering letter (M, H or D) and the six "route running" effects that play around it.
-- Used by the floating button (LetterButton.lua) and by the previews in the settings menu,
-- so what the menu shows is what the button does.
--
-- Everything is measured on the same 230-unit letter box the artwork was laid out on, with
-- x to the right and y DOWN from the letter's middle, then scaled to the size asked for.
local addonName, addonTable = ...
local RouteEffects = addonTable.RouteEffects

local PATH = "Interface\\AddOns\\XalsXpeditedRoutes\\Textures\\Float\\"
local LETTER = 230 -- units across the letter box
local SHADOW_SPAN = 2.4 -- how many letter boxes wide the shadow picture is
local SMALL_UP_TO = 76 -- screen pixels up to which the small letter picture is used
local PI, TAU = math.pi, math.pi * 2
local sin, cos, max, min, exp = math.sin, math.cos, math.max, math.min, math.exp

-- State 1 = Mining, 2 = Herbs, 3 = Dual
local LETTERS = { "M", "H", "D" }
local COLORS = { { "M", "M" }, { "G", "G" }, { "M", "G" } }
local ITEMS = { { "Shard", "Shard" }, { "Blade", "Blade" }, { "Shard", "Blade" } }

-- Points on each letter where a twinkle can sit (on a 200-unit grid over the letter art).
local SPOTS = {
    { {166,30}, {160,89}, {39,100}, {166,181}, {44,166}, {152,125}, {57,36}, {114,86}, {68,76} },
    { {34,135}, {37,27}, {165,169}, {35,70}, {157,69}, {151,26}, {193,21}, {62,110}, {102,99} },
    { {56,64}, {147,104}, {73,167}, {83,32}, {183,120}, {149,26}, {41,107}, {145,63}, {19,168} },
}

RouteEffects.ORDER = { "orbit", "race", "compass", "beat", "twinkle", "pulse" }
RouteEffects.LABELS = {
    orbit = "Orbiting pieces",
    race = "Racing light",
    compass = "Spinning compass",
    beat = "Heartbeat glow",
    twinkle = "Twinkling sparks",
    pulse = "Pulse rings",
}
RouteEffects.DEFAULT = "pulse"

function RouteEffects.Get()
    local key = XalsXRDB and XalsXRDB.routeEffect
    return RouteEffects.LABELS[key] and key or RouteEffects.DEFAULT
end

local Display = {}
Display.__index = Display

-- One texture from a layer's pool, placed and styled for this frame.
function Display:Put(layer, name, x, y, w, h, rot, alpha, add, sub)
    local pool = self.pools[layer]
    pool.used = pool.used + 1
    local tex = pool[pool.used]
    if not tex then
        tex = self.layers[layer]:CreateTexture(nil, "ARTWORK")
        pool[pool.used] = tex
    end
    if tex.name ~= name then
        tex:SetTexture(PATH .. name)
        tex.name = name
    end
    local k = self.k
    tex:SetDrawLayer("ARTWORK", sub or 0)
    tex:SetBlendMode(add and "ADD" or "BLEND")
    tex:ClearAllPoints()
    tex:SetPoint("CENTER", self.root, "CENTER", x * k, -y * k)
    tex:SetSize(max(w * k, 0.1), max(h * k, 0.1))
    tex:SetRotation(-(rot or 0)) -- the game turns the other way round
    tex:SetAlpha(max(0, min(1, alpha or 1)))
    tex:Show()
end

function Display:Letter(scale)
    local size = LETTER * self.k * scale * (self.pop or 1)
    self.letter:SetSize(size, size)
    local span = self.shadowSpan or SHADOW_SPAN
    self.shadow:SetSize(size * span, size * span)
end

-- There are two sizes of each letter. Drawing the one closest to the real pixel size
-- keeps it crisp: the game has no smaller copies of its own to fall back on.
local function LetterFile(display, state)
    local file = "Letter" .. LETTERS[state]
    local _, high = GetPhysicalScreenSize()
    local pixels = LETTER * display.k * display.root:GetEffectiveScale() * (high or 768) / 768
    if pixels <= SMALL_UP_TO then file = file .. "Small" end
    return file
end

local EFFECTS = {}

function EFFECTS.orbit(d, t, s)
    local c = COLORS[s]
    for i = 0, 4 do
        local a = t * 1.1 + i / 5 * TAU
        local z = sin(a)
        local layer = z < 0 and 1 or 3
        for trail = 5, 1, -1 do
            local b = a - trail * 0.09
            local size = 36 - trail * 4
            d:Put(layer, "Dot" .. c[i % 2 + 1], cos(b) * 142, 18 + sin(b) * 52 - cos(b) * 18, size, size, 0, 0.5 - trail * 0.07, true, 0)
        end
        local size = 84 + z * 24
        d:Put(layer, ITEMS[s][i % 2 + 1], cos(a) * 142, 18 + z * 52 - cos(a) * 18, size, size,
            sin(t * 2 + i) * 0.35, z < 0 and 0.7 or 1, false, 1)
    end
    d:Letter(1)
end

function EFFECTS.race(d, t, s)
    local c, R, head = COLORS[s], 130, t * 2.2
    d:Put(1, "Dotted" .. c[1], 0, 0, R * 2.38, R * 2.38, t * 0.12, 0.75, false, -1)
    for n = 1, 2 do
        local from = head + (n - 1) * PI
        for i = 26, 0, -1 do
            local a = from - i * 0.055
            local size = 58 - i * 1.8
            d:Put(1, "Dot" .. c[n], cos(a) * R * 0.99, sin(a) * R * 0.99, size, size, 0, 1 - i / 28, true, 0)
        end
        d:Put(1, "Star" .. c[n], cos(from) * R * 0.99, sin(from) * R * 0.99, 74, 74, t * 3, 1, true, 1)
    end
    d:Letter(0.92)
end

function EFFECTS.compass(d, t, s)
    d:Put(1, "Compass" .. COLORS[s][1], 0, 0, 300, 300, t * 0.35, 1, false, 0)
    if s == 3 then
        d:Put(1, "CompassG", 0, 0, 300, 300, t * 0.35 + TAU / 16, 0.45, false, 1)
    end
    d:Letter(0.86)
end

function EFFECTS.beat(d, t, s)
    local c = (t % 1.6) / 1.6
    local beat = exp(-((c - 0.12) * 11) ^ 2) + 0.75 * exp(-((c - 0.36) * 11) ^ 2)
    local halo = "Halo" .. LETTERS[s]
    local w = LETTER / 0.6 * (1 + beat * 0.1)
    d:Put(1, halo, 0, 0, w, w, 0, 0.25 + beat * 0.85, true, 0)
    d:Put(3, halo, 0, 0, LETTER / 0.6, LETTER / 0.6, 0, beat * 0.22, true, 0)
    d:Letter(1 + beat * 0.07)
end

function EFFECTS.twinkle(d, t, s)
    local colors = COLORS[s]
    for i, spot in ipairs(SPOTS[s]) do
        local n = i - 1
        local c = (t * 0.75 + n * 0.37) % 1
        local a = max(0, sin(c * TAU)) ^ 3
        local size = 28 + a * 62
        d:Put(3, "Star" .. colors[n % 2 + 1], (spot[1] - 100) / 200 * LETTER, (spot[2] - 100) / 200 * LETTER,
            size, size, c * 1.5, a, true, 1)
    end
    for i = 0, 9 do
        local c = (t * 0.35 + i * 0.1) % 1
        local x = -100 + ((i * 73) % 200) + sin(t * 2 + i) * 8
        d:Put(3, "Dot" .. colors[i % 2 + 1], x, 110 - c * 230, 26, 26, 0, sin(c * PI), true, 0)
    end
    d:Letter(1)
end

function EFFECTS.pulse(d, t, s)
    local c = COLORS[s]
    for i = 0, 2 do
        local p = (t * 0.55 + i / 3) % 1
        local w = 150 + p * 200
        d:Put(1, "Ripple" .. c[i % 2 + 1], 0, 0, w, w, 0, min(1, p * 5) * (1 - p) ^ 1.1, true, 0)
    end
    d:Put(1, "Dot" .. c[1], 0, 0, 230, 230, 0, 0.22 + 0.12 * sin(t * 6.9), false, 1)
    d:Letter(0.92)
end

-- state 1-3; effect = a key from ORDER, or nil for the plain letter; t = seconds
function Display:Draw(state, effect, t)
    local file = LetterFile(self, state)
    if self.file ~= file then
        self.file = file
        self.letter:SetTexture(PATH .. file)
        self.shadow:SetTexture(PATH .. "Shadow" .. LETTERS[state])
    end
    for _, pool in ipairs(self.pools) do pool.used = 0 end
    local fn = effect and EFFECTS[effect]
    if fn then
        fn(self, t, state)
    else
        self:Letter(1)
    end
    for _, pool in ipairs(self.pools) do
        for i = pool.used + 1, #pool do pool[i]:Hide() end
    end
end

-- Builds the three stacked layers (behind the letter, the letter, in front of it) on `parent`,
-- centered at (x, y), with a letter box `size` pixels across.
function RouteEffects:Create(parent, size, x, y)
    local d = setmetatable({ k = size / LETTER, layers = {}, pools = { { used = 0 }, { used = 0 }, { used = 0 } } }, Display)
    local root = CreateFrame("Frame", nil, parent)
    root:SetSize(size, size)
    root:SetPoint("CENTER", parent, "CENTER", x or 0, y or 0)
    d.root = root
    for i = 1, 3 do
        local layer = CreateFrame("Frame", nil, root)
        layer:SetAllPoints(root)
        layer:SetFrameLevel(root:GetFrameLevel() + i)
        d.layers[i] = layer
    end
    -- The shadow sits behind everything, effects included, so the letter stands off the world.
    d.shadow = d.layers[1]:CreateTexture(nil, "BACKGROUND")
    d.shadow:SetPoint("CENTER", root, "CENTER", 0, 0)
    d.shadow:SetSize(size * SHADOW_SPAN, size * SHADOW_SPAN)
    d.letter = d.layers[2]:CreateTexture(nil, "ARTWORK")
    d.letter:SetPoint("CENTER", root, "CENTER", 0, 0)
    d.letter:SetSize(size, size)
    if d.letter.SetSnapToPixelGrid then -- smoother at small sizes
        d.letter:SetSnapToPixelGrid(false)
        d.letter:SetTexelSnappingBias(0)
    end
    return d
end
