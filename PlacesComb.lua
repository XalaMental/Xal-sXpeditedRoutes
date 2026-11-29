-- PlacesComb.lua
-- Xal's Xpedited Routes
--
-- The Places button (Places.lua does the finding): a tavern sign you can drag anywhere.
-- Clicking it opens a honeycomb to its RIGHT, with the sign as the middle-left cell, so the
-- button can be parked against the left side of the screen. Weapon master, Vendors and Profession
-- trainer open a second honeycomb in the same spot, and the sign's cell becomes Back.
-- Picking a profession opens a third with its four ranks.
-- Only the weapons your class can learn are shown (and the pet trainer only to hunters), and the professions you have learned get
-- a gold border (green on the Bronze skin, whose frames are already gold). Among the ranks,
-- the one you learn next has that border and the ones you have are faded and checked.
--
-- Art: Textures\Places\ (Blender sources in ArtSource\Blender\places_real.py). Each picture
-- comes in two sizes ("_s" is the small one) because the game doesn't shrink them smoothly.
local addonName, addonTable = ...
local Places = addonTable.Places
local Helpers = addonTable.Helpers

local PATH = "Interface\\AddOns\\XalsXpeditedRoutes\\Textures\\Places\\"

-- Layout units. The honeycomb is drawn at COMB_SCALE of these.
local R = 44                    -- cell radius (center to point)
local SQ = math.sqrt(3)
local COMB_SCALE = 0.9
local CELL_ART = 2 * (R - 1.2) / 0.99   -- size of the frame and face pictures
local ICON_FILL = 0.88          -- how much of an icon picture the object itself fills (the rest is shadow)
local OPEN_TIME, CLOSE_TIME = 0.24, 0.18
local BUTTON_W, BUTTON_H = 60, 56
local SIGN_SIZE = 60

-- Cells as {column, row} on the hex grid. The sign sits at {-2, 0}.
-- "stable" is first so that it takes an extra cell on top and the rest stay put.
local MAIN_ORDER = { "stable", "weapon", "auction", "repair", "vendor", "class", "pet", "bank", "forge", "mailbox", "anvil", "prof", "flight", "inn", "fire" }
local SHORT = {
    forge = "Forge", anvil = "Anvil", fire = "Fire", mailbox = "Mailbox", inn = "Inn", flight = "Flight",
    stable = "Stable", bank = "Bank", auction = "Auction", repair = "Repair", weapon = "Weapons", class = "Class", prof = "Profession",
    vendor = "Vendors", pet = "Pets",
}

-- pictures whose names differ from their cell's key
local MAIN_ART = { vendor = "vendors", pet = "petmaster" }

-- the cells behind Vendors: picture, and its words on one or two lines
local VENDOR_ART = {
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

local button, comb, home, sign
local cells = {}
local isOpen, sub, progress = false, nil, 0
local tierProf -- the profession whose ranks are showing (sub == "tier")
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

-- { [profession name] = highest skill it can reach now } for the professions learned
local function LearnedProfessions()
    local learned = {}
    local function Learned(name, most)
        most = type(most) == "number" and most or 0
        learned[name] = math.max(learned[name] or 0, most)
    end
    if C_SkillInfo and C_SkillInfo.GetSkillLineInfoByID then
        for name, info in pairs(PROF_INFO) do
            local ok, line = pcall(C_SkillInfo.GetSkillLineInfoByID, info[2])
            if ok and type(line) == "table" and not Hidden(line) and not line.isHeader
                and HasRank(line.rank, line.maxRank) then
                Learned(name, line.maxRank)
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
                        if info[2] == skillLine then Learned(name, most) end
                    end
                end
            end
        end
    end
    return learned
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
        -- the crimson look's own header and line are too dark to frame a small cell
        header, line, text = { 0.753, 0.204, 0.227 }, { 0.165, 0.165, 0.282 }, { 0.925, 0.925, 0.98 }
    end
    local light = Brand.IS_LIGHT
    return {
        face = light and Mix(window, WHITE, 0.25) or Mix(window, line, 0.14),
        faceLit = light and Mix(window, WHITE, 0.55) or Mix(window, line, 0.8),
        rim = Mix(header, line, 0.3),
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

local function SetLabel(fs, text, size, most, y)
    local Brand = addonTable.BrandStyle
    fs:SetFont(Brand.BODY_SEMIBOLD_FONT_PATH, size, "")
    fs:SetText(text)
    local wide = fs:GetStringWidth()
    if wide and wide > most then
        fs:SetFont(Brand.BODY_SEMIBOLD_FONT_PATH, size * most / wide, "")
    end
    fs:SetTextColor(colors.text[1], colors.text[2], colors.text[3])
    fs:SetShadowColor(0, 0, 0, colors.light and 0 or 0.95)
    fs:SetShadowOffset(1, -1)
    fs:ClearAllPoints()
    fs:SetPoint("CENTER", fs:GetParent(), "CENTER", 0, y)
    fs:Show()
end

-- The shadow, face and frame every cell is made of, plus what goes on it.
local function Dress(frame)
    frame.shadow = NewTexture(frame, "BACKGROUND", 0)
    frame.shadow:SetTexture(PATH .. "Glow")
    frame.shadow:SetSize(CELL_ART * 0.992 / 0.74, CELL_ART * 0.992 / 0.74)
    frame.face = NewTexture(frame, "BACKGROUND", 1)
    frame.face:SetPoint("CENTER")
    frame.rim = NewTexture(frame, "BORDER", 0)
    frame.rim:SetPoint("CENTER")
    frame.shine = NewTexture(frame, "BORDER", 1)
    frame.shine:SetPoint("CENTER")
    frame.shine:SetBlendMode("ADD")
    frame.halo = NewTexture(frame, "ARTWORK", 0)
    frame.halo:SetTexture(PATH .. "Halo")
    frame.icon = NewTexture(frame, "ARTWORK", 1)
    frame.first = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    frame.second = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
end

-- fade is below 1 for a rank you already have
local function PaintCell(frame, lit, learned, fade)
    fade = fade or 1
    SetArt(frame.face, frame, "Fill", CELL_ART)
    Tint(frame.face, lit and colors.faceLit or colors.face, 0.97 * fade)
    SetArt(frame.rim, frame, "Rim", CELL_ART)
    Tint(frame.rim, lit and LIT or learned and colors.learned or colors.rim, fade)
    frame.shadow:ClearAllPoints()
    if lit then
        frame.shadow:SetPoint("CENTER", 0, 0)
        frame.shadow:SetVertexColor(LIT[1], 0.77, 0.2, 0.85)
    else
        frame.shadow:SetPoint("CENTER", 0, -4)
        frame.shadow:SetVertexColor(0, 0, 0, 0.55 * fade)
    end
    if learned and not lit then
        SetArt(frame.shine, frame, "Rim", CELL_ART)
        Tint(frame.shine, colors.learned, 0.27)
        frame.shine:Show()
    else
        frame.shine:Hide()
    end
end

local function PaintContent(frame, icon, size, iconY, haloRadius, haloY, fade)
    fade = fade or 1
    frame.halo:SetSize(haloRadius * 2, haloRadius * 2)
    frame.halo:ClearAllPoints()
    frame.halo:SetPoint("CENTER", 0, haloY)
    frame.halo:SetAlpha((colors.light and 0.45 or 0.2) * fade)
    SetArt(frame.icon, frame, "Icon_" .. icon, size / ICON_FILL)
    frame.icon:SetAlpha(fade)
    frame.icon:ClearAllPoints()
    frame.icon:SetPoint("CENTER", 0, iconY)
end

local function PaintEntry(cell)
    local e = cell.entry
    local fade = (e.done and not cell.lit) and 0.55 or 1
    PaintCell(cell, cell.lit, e.learned, fade)
    if e.second then
        PaintContent(cell, e.icon, 37, 13, 24, 12, fade)
        SetLabel(cell.first, e.first, 9, 62, -11)
        SetLabel(cell.second, e.second, 9, 62, -21.5)
    else
        PaintContent(cell, e.icon, 47, 10, 29, 9, fade)
        local long = #e.first
        SetLabel(cell.first, e.first, long > 11 and 9 or 10.5, long > 13 and 58 or 62, -19)
        cell.second:Hide()
    end
    cell.first:SetAlpha(fade)
    cell.second:SetAlpha(fade)
    cell.check:SetShown(e.done and true or false)
    cell.plus:SetShown(e.more and true or false)
    cell.plusRing:SetShown(e.more and true or false)
    Tint(cell.plusRing, colors.header)
end

--------------------------------------------------------------------------------
-- Layout and movement
--------------------------------------------------------------------------------
-- Three rows opening to the right of the sign, as small as the list allows; more than
-- twelve adds a cell above and below, and a fifteenth a second one above.
local function Spots(count)
    local list = {}
    local function Add(column, row)
        list[#list + 1] = { x = R * SQ * (column + 2 + row / 2), y = -R * 1.5 * row, row = row }
    end
    local flat = math.min(count, 12)
    local side = math.floor(flat / 3 + 0.5)
    local middle = flat - 2 * side
    for i = 0, side - 1 do
        Add(-1 + i, -1)
        Add(-2 + i, 1)
    end
    for i = 0, middle - 1 do Add(-1 + i, 0) end
    if count > 12 then Add(1, -2) end
    if count > 13 then Add(-1, 2) end
    if count > 14 then Add(2, -2) end
    -- reading order: top row first, left to right
    table.sort(list, function(a, b)
        if a.row ~= b.row then return a.row < b.row end
        return a.x < b.x
    end)
    return list
end

-- The ranks read left to right in the middle row.
local function RankSpots(count)
    local list = {}
    for i = 1, count do
        list[i] = { x = R * SQ * i, y = 0, row = 0 }
    end
    return list
end

local function Place(cell, ease)
    local k = (0.35 + 0.65 * ease) * (cell.lit and 1.09 or 1)
    cell:SetScale(k)
    cell:ClearAllPoints()
    cell:SetPoint("CENTER", comb, "CENTER", cell.spot.x * ease / k, cell.spot.y * ease / k)
    cell:SetFrameLevel(comb:GetFrameLevel() + (cell.lit and 8 or 3))
    cell:SetAlpha(math.min(1, progress * 1.6))
end

-- The sign, and the cell under it (which turns into Back inside a second honeycomb)
local function PaintHome()
    local ease = progress * progress * (3 - 2 * progress)
    local over = button:IsMouseOver()
    if comb:IsShown() then
        PaintCell(home, over and isOpen, false)
        home:SetAlpha(sub and 1 or progress)
    end
    if sub then
        sign:Hide()
        local picture = sub == "tier" and PROF_INFO[tierProf][1] or MAIN_ART[sub] or sub
        PaintContent(home, picture, over and 47 or 44, 10, 28, 9)
        home.halo:Show()
        home.icon:Show()
        SetLabel(home.first, "Back", 11, 62, -19)
    else
        sign:Show()
        home.halo:Hide()
        home.icon:Hide()
        home.first:Hide()
        local size = (SIGN_SIZE - 4 * ease) * (over and 1.08 or 1) * COMB_SCALE
        SetArt(sign.art, sign, "Icon_innsign", size / ICON_FILL)
    end
    home.second:Hide()
end

local function Layout()
    local ease = progress * progress * (3 - 2 * progress)
    for _, cell in ipairs(cells) do
        if cell.entry then Place(cell, ease) end
    end
    PaintHome()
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
    local over = button:IsMouseOver()
    if over ~= comb.overHome then
        comb.overHome = over
        dirty = true
    end
    if dirty then
        dirty = false
        Layout()
    end
    if not isOpen and progress == 0 then comb:Hide() end
end

--------------------------------------------------------------------------------
-- Cells and what is in them
--------------------------------------------------------------------------------
local Fill -- defined below

local function Close()
    isOpen = false
    sub = nil
    if comb and comb:IsShown() then
        -- the cells slide back into the sign
        for _, cell in ipairs(cells) do cell:EnableMouse(false) end
        dirty = true
    end
end

local function NewCell(index)
    local cell = CreateFrame("Button", nil, comb)
    cell:SetSize(R * SQ, R * 2)
    cell:SetHitRectInsets(0, 0, R * 0.25, R * 0.25) -- rows meet without overlapping
    Dress(cell)
    cell.plus = NewTexture(cell, "OVERLAY", 1)
    cell.plus:SetTexture(PATH .. "PlusDisc")
    cell.plus:SetSize(16, 16)
    cell.plus:SetPoint("CENTER", 24, 22)
    cell.plusRing = NewTexture(cell, "OVERLAY", 2)
    cell.plusRing:SetTexture(PATH .. "PlusRing")
    cell.plusRing:SetSize(16, 16)
    cell.plusRing:SetPoint("CENTER", 24, 22)
    cell.check = NewTexture(cell, "OVERLAY", 3)
    cell.check:SetTexture(PATH .. "CheckDisc")
    cell.check:SetSize(16, 16)
    cell.check:SetPoint("CENTER", 24, 22)
    cell:SetScript("OnEnter", function(self)
        self.lit = true
        PaintEntry(self)
        dirty = true
    end)
    cell:SetScript("OnLeave", function(self)
        self.lit = false
        if self.entry then PaintEntry(self) end
        dirty = true
    end)
    cell:SetScript("OnClick", function(self)
        if self.entry then self.entry.click() end
    end)
    cells[index] = cell
    return cell
end

local function Entries()
    local list = {}
    if sub == "weapon" then
        for _, w in ipairs(ClassWeapons()) do
            local art = WEAPON_ART[w.key]
            if art then
                list[#list + 1] = { icon = art[1], first = art[2], second = art[3], click = function()
                    Close()
                    Places:GoToCategory("weapon", w)
                end }
            end
        end
    elseif sub == "prof" then
        local learned = LearnedProfessions()
        for _, name in ipairs(Places.PROFESSIONS) do
            local info = PROF_INFO[name]
            if info then
                list[#list + 1] = { icon = info[1], first = name, learned = learned[name] ~= nil, more = true, click = function()
                    tierProf, sub = name, "tier"
                    progress = 0.35
                    Fill()
                end }
            end
        end
    elseif sub == "tier" then
        local name = tierProf
        local held = RanksHeld(LearnedProfessions()[name])
        for i, rank in ipairs(Places.RANKS) do
            local source = Places:RankSource(name, i)
            list[#list + 1] = { icon = PROF_INFO[name][1], first = rank.name,
                second = source and (source .. ", " .. rank.cap) or ("to " .. rank.cap),
                learned = i == held + 1, done = i <= held, click = function()
                    Close()
                    Places:GoToCategory("prof", name, i)
                end }
        end
    elseif sub == "vendor" then
        for _, v in ipairs(Places.VENDORS) do
            local art = VENDOR_ART[v.key]
            list[#list + 1] = { icon = art[1], first = art[2], second = art[3], click = function()
                Close()
                Places:GoToCategory("vendor", v)
            end }
        end
    else
        local hunter = UnitClass and select(2, UnitClass("player")) == "HUNTER"
        for _, key in ipairs(MAIN_ORDER) do
            if Places:IsEnabled(key) and (key ~= "pet" or hunter) then
                local more = key == "weapon" or key == "prof" or key == "vendor"
                list[#list + 1] = { icon = MAIN_ART[key] or key, first = SHORT[key], more = more, click = function()
                    if more then
                        sub = key
                        progress = 0.35
                        Fill()
                    else
                        Close()
                        Places:GoToCategory(key)
                    end
                end }
            end
        end
    end
    return list
end

-- Puts the current honeycomb's contents into the cells.
function Fill()
    colors = Colors()
    local list = Entries()
    local spots = sub == "tier" and RankSpots(#list) or Spots(#list)
    for i, entry in ipairs(list) do
        local cell = cells[i] or NewCell(i)
        cell.entry, cell.spot = entry, spots[i]
        cell:Show()
        cell:EnableMouse(true)
        cell.lit = false
        PaintEntry(cell)
    end
    for i = #list + 1, #cells do
        cells[i].entry = nil
        cells[i]:Hide()
    end
    Layout()
end

local function BuildComb()
    comb = CreateFrame("Frame", "XalsXRPlacesMenu", button)
    comb:SetSize(1, 1)
    comb:SetScale(COMB_SCALE)
    comb:SetPoint("CENTER", button, "CENTER", 0, 0)
    comb:SetFrameStrata("DIALOG")
    comb:Hide()

    home = CreateFrame("Frame", nil, comb)
    home:SetSize(R * SQ, R * 2)
    home:SetPoint("CENTER", comb, "CENTER", 0, 0)
    home:SetFrameLevel(comb:GetFrameLevel() + 11)
    Dress(home)

    comb:SetScript("OnUpdate", OnUpdate)
    -- Esc (or hiding the button) leaves it closed for next time.
    comb:SetScript("OnHide", function()
        isOpen, sub, progress = false, nil, 0
        sign:SetFrameStrata(button:GetFrameStrata())
        sign:SetFrameLevel(button:GetFrameLevel() + 2)
        PaintHome()
    end)
    if UISpecialFrames then table.insert(UISpecialFrames, "XalsXRPlacesMenu") end
end

local function Open()
    if not comb then BuildComb() end
    isOpen, sub = true, nil
    comb:Show()
    -- the sign rides on top of its cell
    sign:SetFrameStrata("DIALOG")
    sign:SetFrameLevel(comb:GetFrameLevel() + 20)
    Fill()
end

local function OnClick()
    GameTooltip:Hide()
    if isOpen and sub then
        sub = sub == "tier" and "prof" or nil -- back one honeycomb
        progress = 0.35
        Fill()
    elseif isOpen then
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
    if not XalsXRDB then return end
    XalsXRDB.places = type(XalsXRDB.places) == "table" and XalsXRDB.places or {}
    local point, _, _, x, y = self:GetPoint()
    if Helpers.IsValidPoint({ point = point, x = x, y = y }) then
        XalsXRDB.places.pos = { point = point, x = x, y = y }
    end
end

function Places:ResetButtonPosition()
    if XalsXRDB and type(XalsXRDB.places) == "table" then XalsXRDB.places.pos = nil end
    if button then
        button:ClearAllPoints()
        button:SetPoint(DEFAULT_POS.point, UIParent, DEFAULT_POS.point, DEFAULT_POS.x, DEFAULT_POS.y)
    end
end

-- A new skin, or a place switched on or off in the settings.
function Places:Redraw()
    if not button then return end
    colors = Colors()
    if comb and comb:IsShown() and isOpen then
        Fill()
    elseif comb then
        PaintHome()
    end
end

function Places:Init()
    if not self.supported or button or not XalsXRDB then return end
    if not self:ButtonShown() then return end

    button = CreateFrame("Button", "XalsXRPlacesButton", UIParent)
    button:SetSize(BUTTON_W, BUTTON_H)
    button:SetMovable(true)
    button:SetClampedToScreen(true)
    button:EnableMouse(true)
    button:RegisterForClicks("LeftButtonUp")
    button:RegisterForDrag("LeftButton")

    local saved = type(XalsXRDB.places) == "table" and XalsXRDB.places.pos or nil
    local pos = Helpers.SanitizePoint(saved, DEFAULT_POS)
    button:ClearAllPoints()
    button:SetPoint(pos.point, UIParent, pos.point, pos.x, pos.y)

    sign = CreateFrame("Frame", nil, button)
    sign:SetAllPoints()
    sign.art = NewTexture(sign, "ARTWORK", 0)
    sign.art:SetPoint("CENTER", 0, 1)

    local function PaintSign(over)
        local size = SIGN_SIZE * (over and 1.08 or 1) * COMB_SCALE
        SetArt(sign.art, sign, "Icon_innsign", size / ICON_FILL)
    end
    PaintSign(false)

    button:SetScript("OnDragStart", function(self) self:StartMoving() end)
    button:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        SavePosition(self)
    end)
    button:SetScript("OnEnter", function(self)
        if isOpen then return end -- a tooltip would cover the honeycomb
        PaintSign(true)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("|cff00ccffXal's XR: Places|r")
        GameTooltip:AddLine("|cff00ff00Click|r: Go to the nearest forge, mailbox, trainer and more.")
        GameTooltip:AddLine("|cff888888Drag|r: Move this")
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function()
        if not isOpen then PaintSign(false) end
        GameTooltip:Hide()
    end)
    button:SetScript("OnClick", OnClick)

    self.button = button
end
