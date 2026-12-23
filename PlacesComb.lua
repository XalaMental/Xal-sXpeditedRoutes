-- PlacesComb.lua
-- SHARED between Xal's Xpedited Routes and Xal's Places. MASTER COPY:
-- D:\WoW_Addons\Dev\Assets\Places\ - edit it there, then run sync.ps1. Anything that
-- differs between the two addons comes from each one's PlacesHost.lua.
--
-- The Places button (Places.lua does the finding): a tavern sign you can drag anywhere. At
-- rest it is only the sign. Clicking it opens four small piles of cards to its RIGHT (Town,
-- Shops, Training, Workshop), so the sign can be parked against the left edge of the screen.
-- Pointing at a pile fans its cards out to the right, each with the distance to the nearest
-- one. Click a card to go there. Vendors, Weapon masters and Professions open a second row
-- of cards (with a Back card first), and a profession opens a third with one rank: yours, or the next once you can learn it.
-- Only the weapons your class can learn are shown (and the pet trainer only to hunters), the
-- professions you have learned get a gold edge. With both main professions picked, only your two
-- show, plus Cooking, First Aid and Fishing.
-- (The file keeps its old name from when this was a honeycomb.)
--
-- Art: Textures\Places\ (Blender sources in ArtSource\Blender\places_real.py; the card shape
-- is drawn by mockups\XalsPlaces\make_card_art.py). Each icon comes in two sizes ("_s" is the
-- small one) because the game doesn't shrink them smoothly.
local addonName, addonTable = ...
local Places = addonTable.Places
local Helpers = addonTable.Helpers
local Host = addonTable.PlacesHost

local PATH = "Interface\\AddOns\\" .. addonName .. "\\Textures\\Places\\"

-- Layout units
local CW, CH, GAP = 56, 76, 8       -- a card, and the space between cards
local STEP = CW + 4                 -- from one card in a row to the next
local PILE_X = 46                   -- the piles' left edge, from the middle of the sign
local ROW_GAP = 14                  -- between a pile and the cards fanned out from it
local ICON_FILL = 0.88              -- how much of an icon picture the object itself fills
local OPEN_TIME, CLOSE_TIME = 0.2, 0.15
local HOLD = 0.7                    -- seconds the cards stay once the pointer has left them
local BUTTON_W, BUTTON_H = 60, 56
local SIGN_SIZE = 60

local GROUPS = {
    { key = "town",  name = "Town",     color = { 0.435, 0.659, 1.0 }, icon = "inn",
      keys = { "inn", "flight", "stable", "bank", "auction", "mailbox" } },
    { key = "shop",  name = "Shops",    color = { 1.0, 0.784, 0.227 }, icon = "vendors",
      keys = { "vendor", "repair" } },
    { key = "train", name = "Training", color = { 0.71, 0.549, 1.0 }, icon = "class",
      keys = { "class", "pet", "weapon", "prof" } },
    { key = "craft", name = "Workshop", color = { 1.0, 0.541, 0.298 }, icon = "forge",
      keys = { "forge", "anvil", "fire" } },
}

local SHORT = {
    forge = "Forge", anvil = "Anvil", fire = "Cook fire", mailbox = "Mailbox", inn = "Inn", flight = "Flight",
    stable = "Stable", bank = "Bank", auction = "Auction", repair = "Repair", weapon = "Weapons", class = "Class", prof = "Profession",
    vendor = "Vendors", pet = "Pets",
}

-- pictures whose names differ from their card's key
local MAIN_ART = { vendor = "vendors", pet = "petmaster" }

-- the cards behind Vendors: picture, and its words on one or two lines
local VENDOR_ART = {
    any = { "vendors", "Nearest", "Vendor" },
    general = { "v_general", "General", "Goods" }, food = { "v_food", "Food and", "Drink" },
    reagent = { "v_reagent", "Reagents" }, ammo = { "v_ammo", "Ammo" },
}

local WEAPON_ART = {
    Bows = { "w_bow", "Bows" }, Crossbows = { "w_crossbow", "Crossbows" }, Daggers = { "w_daggers", "Daggers" },
    Fist = { "w_fist", "Fist", "Weapons" }, Guns = { "w_gun", "Guns" },
    Axes1H = { "w_axe1", "One-Hand", "Axes" }, Maces1H = { "w_mace1", "One-Hand", "Maces" },
    Swords1H = { "w_sword1", "One-Hand", "Swords" }, Polearms = { "w_polearm", "Polearms" },
    Staves = { "w_staff", "Staves" }, Thrown = { "w_thrown", "Thrown" },
    Axes2H = { "w_axe2", "Two-Hand", "Axes" }, Maces2H = { "w_mace2", "Two-Hand", "Maces" },
    Swords2H = { "w_sword2", "Two-Hand", "Swords" },
}

-- The weapon skills each class can learn on Forever (the same lists as the Polestar and
-- OneForAll addons for Forever).
local CLASS_WEAPONS = {
    WARRIOR = "Axes1H Axes2H Bows Guns Maces1H Maces2H Polearms Swords1H Swords2H Staves Fist Daggers Thrown Crossbows",
    PALADIN = "Axes1H Axes2H Maces1H Maces2H Polearms Swords1H Swords2H",
    HUNTER  = "Axes1H Axes2H Bows Guns Polearms Swords1H Swords2H Staves Fist Daggers Thrown Crossbows",
    ROGUE   = "Axes1H Bows Guns Maces1H Swords1H Fist Daggers Thrown Crossbows",
    PRIEST  = "Maces1H Staves Daggers",
    SHAMAN  = "Axes1H Axes2H Maces1H Maces2H Staves Fist Daggers",
    MAGE    = "Swords1H Staves Daggers",
    WARLOCK = "Swords1H Staves Daggers",
    DRUID   = "Maces1H Maces2H Polearms Staves Fist Daggers",
}

-- name = { picture, skill line }
local PROF_INFO = {
    ["Alchemy"] = { "p_alchemy", 171 }, ["Blacksmithing"] = { "p_blacksmithing", 164 },
    ["Cooking"] = { "p_cooking", 185 }, ["Enchanting"] = { "p_enchanting", 333 },
    ["Engineering"] = { "p_engineering", 202 }, ["First Aid"] = { "p_firstaid", 129 },
    ["Fishing"] = { "p_fishing", 356 }, ["Herbalism"] = { "p_herbalism", 182 },
    ["Leatherworking"] = { "p_leather", 165 }, ["Mining"] = { "p_mining", 186 },
    ["Skinning"] = { "p_skinning", 393 }, ["Tailoring"] = { "p_tailoring", 197 },
}

local button, comb, sign
local finder                        -- the box above the piles where a place can be typed
local FIND_W = 130
local piles, cards = {}, {}
local isOpen, progress = false, 0
local group, sub, tierProf          -- what is showing: a pile's key, a second row, a profession's ranks
local leftAt                        -- when the pointer last left every card
local rowFade = 1
local dirty = false

--------------------------------------------------------------------------------
-- What the character has
--------------------------------------------------------------------------------
local function Hidden(v)
    return issecretvalue ~= nil and issecretvalue(v) or false
end

local function HasRank(rank, most)
    if Hidden(rank) or Hidden(most) then return false end
    return (type(rank) == "number" and rank > 0) or (type(most) == "number" and most > 0)
end

-- { [profession name] = highest skill it can reach now } for the professions learned, and
-- { [profession name] = skill points now }
local function LearnedProfessions()
    local learned, points = {}, {}
    local function Learned(name, most, now)
        most = type(most) == "number" and most or 0
        learned[name] = math.max(learned[name] or 0, most)
        if type(now) == "number" and not Hidden(now) then points[name] = math.max(points[name] or 0, now) end
    end
    if C_SkillInfo and C_SkillInfo.GetSkillLineInfoByID then
        for name, info in pairs(PROF_INFO) do
            local ok, line = pcall(C_SkillInfo.GetSkillLineInfoByID, info[2])
            if ok and type(line) == "table" and not Hidden(line) and not line.isHeader
                and HasRank(line.rank, line.maxRank) then
                Learned(name, line.maxRank, line.rank)
            end
        end
    end
    if GetProfessions and GetProfessionInfo then
        local slots = { GetProfessions() }
        for i = 1, 6 do
            if slots[i] and not Hidden(slots[i]) then
                local _, _, rank, most, _, _, skillLine = GetProfessionInfo(slots[i])
                if HasRank(rank, most) and not Hidden(skillLine) then
                    for name, info in pairs(PROF_INFO) do
                        if info[2] == skillLine then Learned(name, most, rank) end
                    end
                end
            end
        end
    end
    return learned, points
end

-- The skill points it takes to learn Journeyman, Expert and Artisan. Cooking, First Aid and
-- Fishing take more for Artisan, and have character level needs the others don't list.
local RANK_POINTS = { [2] = 50, [3] = 125, [4] = 200 }

local function CanLearnRank(name, i, points)
    local need, level = RANK_POINTS[i], 0
    if Places.SECONDARY[name] then
        if i == 4 then need, level = 225, 35 end
        if i == 3 and name == "Fishing" then level = 20 end
    end
    return need ~= nil and (points or 0) >= need and (UnitLevel("player") or 0) >= level
end

-- The professions worth a card. With both of your main professions picked, the other main
-- ones are no use to you: your two are shown, plus Cooking, First Aid and Fishing, which
-- don't count toward the two.
local function UsefulProfessions(learned)
    local mains = 0
    for name in pairs(learned) do
        if not Places.SECONDARY[name] then mains = mains + 1 end
    end
    -- main professions first, then Cooking, First Aid and Fishing
    local list, extras = {}, {}
    for _, name in ipairs(Places.PROFESSIONS) do
        if Places.SECONDARY[name] then
            extras[#extras + 1] = name
        elseif mains < 2 or learned[name] then
            list[#list + 1] = name
        end
    end
    for _, name in ipairs(extras) do list[#list + 1] = name end
    return list
end

-- How many of the ranks a skill cap covers (75 is Apprentice ... 300 is Artisan).
local function RanksHeld(most)
    local held = 0
    for i, rank in ipairs(Places.RANKS) do
        if (most or 0) >= rank.cap then held = i end
    end
    return held
end

local function ClassWeapons()
    local token = UnitClass and select(2, UnitClass("player"))
    local list = token and CLASS_WEAPONS[token]
    local can = {}
    for _, w in ipairs(Places.WEAPONS) do
        if not list or (" " .. list .. " "):find(" " .. w.key .. " ", 1, true) then
            can[#can + 1] = w
        end
    end
    return can
end

local function IsHunter()
    return UnitClass and select(2, UnitClass("player")) == "HUNTER"
end

-- how far the nearest of a kind (or of a list of kinds) is, as the short text on a card
local function Distance(kind, want)
    local ok, mapID, x, _, yards = pcall(Places.Nearest, Places, kind, want)
    if not ok or not mapID or type(x) ~= "number" or type(yards) ~= "number" then return nil end
    if yards >= 1000 then return string.format("%.1fk yd", yards / 1000) end
    return string.format("%d yd", math.floor(yards + 0.5))
end

--------------------------------------------------------------------------------
-- Colors (from the skin)
--------------------------------------------------------------------------------
local function Mix(a, b, t)
    return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t }
end

local WHITE = { 1, 1, 1 }
local LIT = { 1, 0.784, 0.227 }

local function Colors()
    local Brand = addonTable.BrandStyle
    local key = Brand.skinKey or "current"
    local window, header, line, text = Brand.WINDOW_BG, Brand.HEADER_COLOR, Brand.DIVIDER_COLOR, Brand.TEXT_COLOR
    if key == "current" then
        -- the crimson look's own header and line are too dark to frame a small card
        header, line, text = { 0.753, 0.204, 0.227 }, { 0.165, 0.165, 0.282 }, { 0.925, 0.925, 0.98 }
    end
    local light = Brand.IS_LIGHT
    return {
        face = light and Mix(window, WHITE, 0.4) or Mix(window, line, 0.55),
        faceLit = light and Mix(window, WHITE, 0.7) or Mix(window, line, 0.9),
        learned = key == "bronze" and { 0.498, 0.878, 0.416 } or { 1, 0.812, 0.302 },
        header = header, text = text, light = light,
    }
end

local colors

--------------------------------------------------------------------------------
-- Pictures
--------------------------------------------------------------------------------
local function NewTexture(frame, layer, level)
    local tex = frame:CreateTexture(nil, layer, nil, level)
    if tex.SetSnapToPixelGrid then
        tex:SetSnapToPixelGrid(false)
        tex:SetTexelSnappingBias(0)
    end
    return tex
end

-- Picks the picture size nearest what will really be on screen.
local function SetArt(tex, frame, name, size)
    local _, high = GetPhysicalScreenSize()
    local pixels = size * frame:GetEffectiveScale() * (high or 768) / 768
    tex:SetTexture(PATH .. name .. (pixels <= 72 and "_s" or ""))
    tex:SetSize(size, size)
end

local function Tint(tex, c, alpha)
    tex:SetVertexColor(c[1], c[2], c[3], alpha or 1)
end

local function SetLabel(fs, text, size, most, y, alpha, color)
    local Brand = addonTable.BrandStyle
    local c = color or colors.text
    fs:SetFont(Brand.BODY_SEMIBOLD_FONT_PATH, size, "")
    fs:SetText(text)
    local wide = fs:GetStringWidth()
    if wide and wide > most then
        fs:SetFont(Brand.BODY_SEMIBOLD_FONT_PATH, size * most / wide, "")
    end
    fs:SetTextColor(c[1], c[2], c[3], alpha or 1)
    fs:SetShadowColor(0, 0, 0, colors.light and 0 or 0.95)
    fs:SetShadowOffset(1, -1)
    fs:ClearAllPoints()
    fs:SetPoint("CENTER", fs:GetParent(), "CENTER", 0, y)
    fs:Show()
end

local function NewCard(parent)
    local card = CreateFrame("Button", nil, parent)
    card:SetSize(CW, CH)
    -- the card shape: the pictures are 128x256 with the card in the middle (2 pixels a unit)
    card.glow = NewTexture(card, "BACKGROUND", 0)
    card.glow:SetTexture(PATH .. "CardGlow")
    card.glow:SetSize(64, 128)
    card.glow:SetPoint("CENTER")
    card.face = NewTexture(card, "BACKGROUND", 1)
    card.face:SetTexture(PATH .. "CardFill")
    card.face:SetSize(64, 128)
    card.face:SetPoint("CENTER")
    card.edge = NewTexture(card, "BORDER", 0)
    card.edge:SetTexture(PATH .. "CardEdge")
    card.edge:SetSize(64, 128)
    card.edge:SetPoint("CENTER")
    card.icon = NewTexture(card, "ARTWORK", 1)
    card.glyph = card:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    card.first = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    card.second = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    card.dist = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    card.plus = NewTexture(card, "OVERLAY", 1)
    card.plus:SetTexture(PATH .. "PlusDisc")
    card.plus:SetSize(14, 14)
    card.plus:SetPoint("CENTER", CW / 2 - 8, CH / 2 - 8)
    card.plusRing = NewTexture(card, "OVERLAY", 2)
    card.plusRing:SetTexture(PATH .. "PlusRing")
    card.plusRing:SetSize(14, 14)
    card.plusRing:SetPoint("CENTER", CW / 2 - 8, CH / 2 - 8)
    card.check = NewTexture(card, "OVERLAY", 3)
    card.check:SetTexture(PATH .. "CheckDisc")
    card.check:SetSize(14, 14)
    card.check:SetPoint("CENTER", CW / 2 - 8, CH / 2 - 8)
    return card
end

-- A pile is a card with two more peeking out from behind it.
local function NewPile(parent)
    local pile = NewCard(parent)
    pile.behind = {}
    for i = 1, 2 do
        local face = NewTexture(pile, "BACKGROUND", -i)
        face:SetTexture(PATH .. "CardFill")
        face:SetSize(64, 128)
        face:SetPoint("CENTER", 3 * i, 2 * i)
        local edge = NewTexture(pile, "BACKGROUND", -i)
        edge:SetTexture(PATH .. "CardEdge")
        edge:SetSize(64, 128)
        edge:SetPoint("CENTER", 3 * i, 2 * i)
        pile.behind[i] = { face = face, edge = edge }
    end
    return pile
end

-- e: { icon, first, second, dist, learned, done, more, back }; edge is the color of its edge
local function PaintCard(card, e, edge, lit)
    local fade = (e.done and not lit) and 0.55 or 1
    local ring = lit and LIT or (e.learned and colors.learned) or edge
    card.glow:SetVertexColor(ring[1], ring[2], ring[3], lit and 0.95 or 0.4 * fade)
    local face = lit and colors.faceLit or colors.face
    card.face:SetVertexColor(face[1], face[2], face[3], 0.97 * fade)
    card.edge:SetVertexColor(ring[1], ring[2], ring[3], fade * (lit and 1 or 0.9))
    for _, b in ipairs(card.behind or {}) do
        b.face:SetVertexColor(face[1], face[2], face[3], 0.9)
        b.edge:SetVertexColor(ring[1], ring[2], ring[3], 0.7)
    end

    card.icon:ClearAllPoints()
    card.glyph:Hide()
    if e.back then
        card.icon:Hide()
        card.glyph:SetFont(addonTable.BrandStyle.BODY_SEMIBOLD_FONT_PATH, 28, "")
        card.glyph:SetText("\226\128\185") -- the single left angle bracket
        card.glyph:SetTextColor(1, 1, 1, 1)
        card.glyph:ClearAllPoints()
        card.glyph:SetPoint("CENTER", 0, 10)
        card.glyph:Show()
    else
        card.icon:Show()
        local iconY = e.pile and 9 or 13
        SetArt(card.icon, card, "Icon_" .. e.icon, (e.pile and 40 or 37) / ICON_FILL)
        card.icon:SetAlpha(fade)
        card.icon:SetPoint("CENTER", 0, iconY)
    end

    if e.pile then
        SetLabel(card.first, e.first, 10.5, 52, -24, 1, edge)
        card.second:Hide()
        card.dist:Hide()
    elseif e.second then
        SetLabel(card.first, e.first, 9, 52, -11, fade)
        SetLabel(card.second, e.second, 9, 52, -21, fade)
    else
        SetLabel(card.first, e.first, 9.5, 52, -13, fade)
        card.second:Hide()
    end
    if not e.pile then
        if e.dist then
            SetLabel(card.dist, e.dist, 9, 52, e.second and -32 or -27, 0.62 * fade)
        else
            card.dist:Hide()
        end
    end
    card.check:SetShown(e.done and true or false)
    card.plus:SetShown(e.more and true or false)
    card.plusRing:SetShown(e.more and true or false)
    Tint(card.plusRing, colors.header)
end

--------------------------------------------------------------------------------
-- What the cards are
--------------------------------------------------------------------------------
local Fill -- defined below

local function GroupByKey(key)
    for i, g in ipairs(GROUPS) do
        if g.key == key then return g, i end
    end
end

local function PlaceKinds(key)
    -- the data kinds a card stands for, for the distance on it
    if key == "weapon" then
        local list = {}
        for _, w in ipairs(ClassWeapons()) do list[#list + 1] = "weapon_" .. w.key end
        return list
    elseif key == "prof" then
        local list = {}
        for _, name in ipairs(UsefulProfessions(LearnedProfessions())) do list[#list + 1] = "prof_" .. name end
        return list
    elseif key == "vendor" then
        return Places.VENDORS[1].kinds
    elseif key == "class" then
        local token = UnitClass and select(2, UnitClass("player"))
        return token and ("class_" .. token) or nil
    end
    for _, cat in ipairs(Places.CATEGORIES) do
        if cat.key == key then return cat.kind end
    end
    return nil
end

local function Shown(key)
    return Places:IsEnabled(key) and (key ~= "pet" or IsHunter())
end

local function GroupHasAny(g)
    for _, key in ipairs(g.keys) do
        if Shown(key) then return true end
    end
    return false
end

local function Back()
    return { back = true, first = "Back", click = function()
        if sub == "tier" then sub, tierProf = "prof", nil else sub = nil end
        Fill()
    end }
end

-- The cards in the row that is showing now.
local function Entries()
    local list = {}
    local g = GroupByKey(group)
    if not g then return list end
    if sub then list[1] = Back() end
    if sub == "weapon" then
        for _, w in ipairs(ClassWeapons()) do
            local art = WEAPON_ART[w.key]
            if art then
                list[#list + 1] = { icon = art[1], first = art[2], second = art[3], dist = Distance("weapon_" .. w.key),
                    click = function()
                        Places:GoToCategory("weapon", w)
                    end }
            end
        end
    elseif sub == "prof" then
        local learned = LearnedProfessions()
        for _, name in ipairs(UsefulProfessions(learned)) do
            local info = PROF_INFO[name]
            if info then
                list[#list + 1] = { icon = info[1], first = name, learned = learned[name] ~= nil, more = true,
                    dist = Distance("prof_" .. name), click = function()
                        tierProf, sub = name, "tier"
                        Fill()
                    end }
            end
        end
    elseif sub == "tier" then
        local name = tierProf
        local learned, points = LearnedProfessions()
        local held = RanksHeld(learned[name])
        -- one card: your rank (it still sells recipes) until you have the points for the
        -- next, then the next one takes its place. Not learned yet: Apprentice.
        local upNext = held == 0 or CanLearnRank(name, held + 1, points[name])
        local i = upNext and held + 1 or held
        local rank = Places.RANKS[i]
        local source = Places:RankSource(name, i)
        list[#list + 1] = { icon = PROF_INFO[name][1], first = rank.name,
            second = source and (source .. ", " .. rank.cap) or ("to " .. rank.cap),
            learned = upNext, click = function()
                Places:GoToCategory("prof", name, i)
            end }
    elseif sub == "vendor" then
        for _, v in ipairs(Places.VENDORS) do
            local art = VENDOR_ART[v.key]
            list[#list + 1] = { icon = art[1], first = art[2], second = art[3],
                dist = Distance(v.kinds or ("vendor_" .. v.key), v.key == "ammo" and Places:MyAmmo() or nil), click = function()
                    Places:GoToCategory("vendor", v)
                end }
        end
    else
        for _, key in ipairs(g.keys) do
            if Shown(key) then
                local more = key == "weapon" or key == "prof" or key == "vendor"
                list[#list + 1] = { icon = MAIN_ART[key] or key, first = SHORT[key], more = more,
                    dist = Distance(PlaceKinds(key)), click = function()
                        if more then
                            sub = key
                            Fill()
                        else
                            Places:GoToCategory(key)
                        end
                    end }
            end
        end
    end
    return list
end

--------------------------------------------------------------------------------
-- Layout and movement
--------------------------------------------------------------------------------
local shownGroups = {}

local function SmoothStep(t)
    return t * t * (3 - 2 * t)
end

local function PileY(index)
    return ((#shownGroups + 1) / 2 - index) * (CH + GAP)
end

local function PlaceCard(card, x, y, lit)
    card:ClearAllPoints()
    card:SetPoint("CENTER", comb, "CENTER", x, y + (lit and 10 or 0))
    card:SetFrameLevel(comb:GetFrameLevel() + (lit and 12 or 4))
end

local function Layout()
    local ease = SmoothStep(progress)
    if finder and #shownGroups > 0 then
        finder:ClearAllPoints()
        finder:SetPoint("BOTTOMLEFT", comb, "CENTER", PILE_X - (1 - ease) * 40, PileY(1) + CH / 2 + 10)
        finder:SetAlpha(math.min(1, progress * 1.5))
    end
    for index, g in ipairs(shownGroups) do
        local pile = piles[g.key]
        pile:SetAlpha(math.min(1, progress * 1.5))
        PlaceCard(pile, PILE_X + CW / 2 - (1 - ease) * 40, PileY(index), false)
    end
    local gi
    for index, g in ipairs(shownGroups) do
        if g.key == group then gi = index end
    end
    if not gi then return end
    local list = comb.list or {}
    local n = #list
    local cols = n > 8 and math.ceil(n / 2) or n
    local rows = math.ceil(n / math.max(cols, 1))
    local y0 = PileY(gi) + (rows - 1) * (CH + GAP) / 2
    local x0 = PILE_X + CW + ROW_GAP + CW / 2
    for i = 1, n do
        local card = cards[i]
        local col, row = (i - 1) % cols, math.floor((i - 1) / cols)
        PlaceCard(card, x0 + col * STEP, y0 - row * (CH + GAP), card.lit)
        card:SetAlpha(rowFade)
    end
end

local function AnyOver()
    if button and button:IsMouseOver() then return true end
    if finder and (finder:IsMouseOver() or finder:HasFocus()) then return true end
    for _, g in ipairs(shownGroups) do
        if piles[g.key]:IsMouseOver() then return true end
    end
    for i = 1, #(comb.list or {}) do
        if cards[i]:IsShown() and cards[i]:IsMouseOver() then return true end
    end
    return false
end

local function OnUpdate(_, elapsed)
    local goal = isOpen and 1 or 0
    if progress ~= goal then
        if isOpen then
            progress = math.min(1, progress + elapsed / OPEN_TIME)
        else
            progress = math.max(0, progress - elapsed / CLOSE_TIME)
        end
        dirty = true
    end
    if rowFade < 1 then
        rowFade = math.min(1, rowFade + elapsed / 0.12)
        dirty = true
    end
    -- the fanned-out cards close a moment after the pointer has left them all
    if isOpen and group then
        if AnyOver() then
            leftAt = nil
        else
            leftAt = (leftAt or 0) + elapsed
            if leftAt >= HOLD then
                leftAt = nil
                group, sub, tierProf = nil, nil, nil
                Fill()
            end
        end
    end
    if dirty then
        dirty = false
        Layout()
    end
    if not isOpen and progress == 0 then comb:Hide() end
end

--------------------------------------------------------------------------------
-- Building it
--------------------------------------------------------------------------------
local function Close()
    isOpen = false
    group, sub, tierProf = nil, nil, nil
    if comb and comb:IsShown() then
        for _, pile in pairs(piles) do pile:EnableMouse(false) end
        if finder then
            finder:ClearFocus()
            finder:EnableMouse(false)
        end
        for _, card in ipairs(cards) do card:Hide() end
        comb.list = {}
        dirty = true
    end
end

local function SetGroup(key)
    if group == key then return end
    group, sub, tierProf = key, nil, nil
    Fill()
end

local function BuildPile(g)
    local pile = NewPile(comb)
    pile.group = g
    pile:SetScript("OnEnter", function(self)
        SetGroup(g.key) -- repaints every pile, so light this one afterwards
        self.lit = true
        PaintCard(self, self.entry, g.color, true)
        dirty = true
    end)
    pile:SetScript("OnLeave", function(self)
        self.lit = false
        PaintCard(self, self.entry, g.color, false)
        dirty = true
    end)
    pile:SetScript("OnClick", function() SetGroup(g.key) end)
    piles[g.key] = pile
    return pile
end

local function BuildCard(index)
    local card = NewCard(comb)
    card:SetScript("OnEnter", function(self)
        self.lit = true
        PaintCard(self, self.entry, self.edgeColor, true)
        dirty = true
    end)
    card:SetScript("OnLeave", function(self)
        self.lit = false
        if self.entry then PaintCard(self, self.entry, self.edgeColor, false) end
        dirty = true
    end)
    card:SetScript("OnClick", function(self)
        if not self.entry then return end
        local e = self.entry
        local more = e.more or e.back
        e.click()
        if not more and not e.back then Close() end
    end)
    cards[index] = card
    return card
end

-- Puts the current piles and row of cards in place.
function Fill()
    colors = Colors()
    if finder then
        finder:EnableMouse(isOpen)
        local c = colors
        finder.fill:SetColorTexture(c.face[1], c.face[2], c.face[3], 0.97)
        for _, line in ipairs(finder.lines) do line:SetColorTexture(c.header[1], c.header[2], c.header[3], 0.9) end
        finder:SetTextColor(c.text[1], c.text[2], c.text[3], 1)
        finder.hint:SetTextColor(c.text[1], c.text[2], c.text[3], 0.5)
    end
    wipe(shownGroups)
    for _, g in ipairs(GROUPS) do
        if GroupHasAny(g) then shownGroups[#shownGroups + 1] = g end
    end
    for _, g in ipairs(GROUPS) do
        local pile = piles[g.key] or BuildPile(g)
        local visible = false
        for _, s in ipairs(shownGroups) do
            if s == g then visible = true end
        end
        pile:SetShown(visible)
        if visible then
            pile.entry = { pile = true, icon = g.icon, first = g.name }
            pile:EnableMouse(isOpen)
            pile.lit = false
            PaintCard(pile, pile.entry, g.color, false)
        end
    end
    if group and not GroupByKey(group) then group = nil end
    local list = group and Entries() or {}
    local g = GroupByKey(group)
    for i, entry in ipairs(list) do
        local card = cards[i] or BuildCard(i)
        card.entry, card.edgeColor = entry, g.color
        card.lit = false
        card:Show()
        PaintCard(card, entry, g.color, false)
    end
    for i = #list + 1, #cards do
        cards[i].entry = nil
        cards[i]:Hide()
    end
    comb.list = list
    rowFade = 0
    leftAt = nil
    dirty = true
    Layout()
end

-- The find box: type a place (the same words as the chat command, and "next") and press Enter.
local function BuildFinder()
    local Brand = addonTable.BrandStyle
    local font = Brand.BODY_SEMIBOLD_FONT_PATH
    finder = CreateFrame("EditBox", nil, comb)
    finder:SetSize(FIND_W, 22)
    finder:SetAutoFocus(false)
    finder:SetMaxLetters(40)
    finder:SetTextInsets(8, 8, 0, 0)
    finder:SetFont(font, 12, "")
    finder:SetFrameLevel(comb:GetFrameLevel() + 6)
    finder.fill = finder:CreateTexture(nil, "BACKGROUND")
    finder.fill:SetAllPoints()
    finder.lines = {}
    for _, edge in ipairs({ { "TOPLEFT", "TOPRIGHT", true }, { "BOTTOMLEFT", "BOTTOMRIGHT", true },
                            { "TOPLEFT", "BOTTOMLEFT", false }, { "TOPRIGHT", "BOTTOMRIGHT", false } }) do
        local line = finder:CreateTexture(nil, "BORDER")
        line:SetPoint(edge[1])
        line:SetPoint(edge[2])
        if edge[3] then line:SetHeight(1) else line:SetWidth(1) end
        finder.lines[#finder.lines + 1] = line
    end
    finder.hint = finder:CreateFontString(nil, "OVERLAY")
    finder.hint:SetFont(font, 12, "")
    finder.hint:SetPoint("LEFT", 8, 0)
    finder.hint:SetText("Type a place...")
    local function Hint()
        finder.hint:SetShown(finder:GetText() == "" and not finder:HasFocus())
    end
    finder:SetScript("OnTextChanged", Hint)
    finder:SetScript("OnEditFocusGained", Hint)
    finder:SetScript("OnEditFocusLost", Hint)
    finder:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    finder:SetScript("OnEnterPressed", function(self)
        local text = self:GetText()
        if text == "" then
            self:ClearFocus()
            return
        end
        if Places:GoByWord(text) then
            self:SetText("")
            self:ClearFocus()
            Close()
        end
    end)
    finder:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("|cff00ccff" .. Host.tooltip .. "|r")
        GameTooltip:AddLine("Type a place and press Enter: mailbox, forge, inn, bank, flight, repair, vendor, "
            .. "a profession such as mining, or next for the next nearest one.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    finder:SetScript("OnLeave", function() GameTooltip:Hide() end)
    Hint()
end

local function BuildComb()
    comb = CreateFrame("Frame", Host.frame .. "Menu", button)
    comb:SetSize(1, 1)
    comb:SetPoint("CENTER", button, "CENTER", 0, 0)
    comb:SetFrameStrata("DIALOG")
    comb:Hide()
    comb.list = {}
    comb:SetScript("OnUpdate", OnUpdate)
    -- Esc (or hiding the button) leaves it closed for next time.
    comb:SetScript("OnHide", function()
        isOpen, progress = false, 0
        group, sub, tierProf = nil, nil, nil
    end)
    if UISpecialFrames then table.insert(UISpecialFrames, Host.frame .. "Menu") end
    BuildFinder()
end

local function Open()
    if not comb then BuildComb() end
    isOpen = true
    group, sub, tierProf = nil, nil, nil
    comb:Show()
    Fill()
end

local function OnClick()
    GameTooltip:Hide()
    if isOpen then
        Close()
    else
        Open()
    end
end

--------------------------------------------------------------------------------
-- The button
--------------------------------------------------------------------------------
local DEFAULT_POS = { point = "CENTER", x = 140, y = 120 }

local function SavePosition(self)
    local db = Host.db()
    if not db then return end
    db.places = type(db.places) == "table" and db.places or {}
    local point, _, _, x, y = self:GetPoint()
    if Helpers.IsValidPoint({ point = point, x = x, y = y }) then
        db.places.pos = { point = point, x = x, y = y }
    end
end

function Places:ResetButtonPosition()
    local db = Host.db()
    if db and type(db.places) == "table" then db.places.pos = nil end
    if button then
        button:ClearAllPoints()
        button:SetPoint(DEFAULT_POS.point, UIParent, DEFAULT_POS.point, DEFAULT_POS.x, DEFAULT_POS.y)
    end
end

-- A new skin, or a place switched on or off in the settings.
function Places:Redraw()
    if not button then return end
    colors = Colors()
    if comb and comb:IsShown() and isOpen then Fill() end
end

function Places:Init()
    local db = Host.db()
    if not self.supported or self.standDown or button or not db then return end
    if not self:ButtonShown() then return end

    button = CreateFrame("Button", Host.frame .. "Button", UIParent)
    button:SetSize(BUTTON_W, BUTTON_H)
    button:SetMovable(true)
    button:SetClampedToScreen(true)
    button:EnableMouse(true)
    button:RegisterForClicks("LeftButtonUp")
    button:RegisterForDrag("LeftButton")

    local saved = type(db.places) == "table" and db.places.pos or nil
    local pos = Helpers.SanitizePoint(saved, DEFAULT_POS)
    button:ClearAllPoints()
    button:SetPoint(pos.point, UIParent, pos.point, pos.x, pos.y)

    sign = CreateFrame("Frame", nil, button)
    sign:SetAllPoints()
    sign.art = NewTexture(sign, "ARTWORK", 0)
    sign.art:SetPoint("CENTER", 0, 1)

    local function PaintSign(over)
        local size = SIGN_SIZE * (over and 1.08 or 1)
        SetArt(sign.art, sign, "Icon_innsign", size / ICON_FILL)
    end
    PaintSign(false)

    button:SetScript("OnDragStart", function(self) self:StartMoving() end)
    button:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        SavePosition(self)
    end)
    button:SetScript("OnEnter", function(self)
        PaintSign(true)
        if isOpen then return end -- a tooltip would cover the cards
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("|cff00ccff" .. Host.tooltip .. "|r")
        GameTooltip:AddLine("|cff00ff00Click|r: Go to the nearest forge, mailbox, trainer and more.")
        GameTooltip:AddLine("|cff888888Drag|r: Move this")
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function()
        PaintSign(false)
        GameTooltip:Hide()
    end)
    button:SetScript("OnClick", OnClick)

    self.button = button
end
