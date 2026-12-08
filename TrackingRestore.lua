-- TrackingRestore.lua
-- Xal's Xpedited Routes
--
-- WoW: Forever drops Find Herbs / Find Minerals now and then (when you die, and at other
-- times too). With this option on, a check every few seconds (and whenever the game
-- changes its tracking) turns the tracking back on if neither one is on. After a death it
-- is also brought back as soon as you're alive again.
--
-- Forever also allows only one tracking at a time. Dual switches between the two every few
-- seconds, for a character that has both.
--
-- Settings:
--   XalsXRDB.trackAfterDeath        false = switched off (on by default)
--   XalsXRDB.trackAfterDeathChoice  "herb", "ore", or nil = the one you last had on
--   XalsXRDB.trackDual              true = switch between the two (off by default)
--   XalsXRDB.trackDualSeconds       seconds between Dual's switches (default 10)
--   XalsXRCharDB.lastFinder         the one this character last had on ("herb" or "ore")
local addonName, addonTable = ...
local TrackingRestore = addonTable.TrackingRestore

TrackingRestore.supported = WOW_PROJECT_CAMELOT ~= nil and WOW_PROJECT_ID == WOW_PROJECT_CAMELOT

TrackingRestore.CHOICES = { "last", "herb", "ore" }
TrackingRestore.LABELS = { last = "Last one used", herb = "Find Herbs", ore = "Find Minerals" }

-- The tracking spells (both IDs the game's own minimap menu knows for each).
local FINDERS = { [2383] = "herb", [8387] = "herb", [2580] = "ore", [8388] = "ore" }

local FIRST_TRY = 1     -- seconds after coming back to life
local RETRY = 1.5       -- seconds between tries
local TRIES = 6         -- requests before giving up (combat and casting don't count)
local DUAL_POLL = 0.5   -- seconds between Dual's looks at the tracking
local KEEP_POLL = 3      -- seconds between looks at whether any tracking is on

-- How long Dual leaves each tracking on (seconds). Not under 2: switching is a spell.
TrackingRestore.MIN_SECONDS, TrackingRestore.MAX_SECONDS = 2, 30
TrackingRestore.DEFAULT_SECONDS = 10

local died = false      -- dead, or a ghost, since the tracking was last restored
local run = 0           -- the restore in progress; a newer one (or a death) cancels it
local looting = false
local dual = {}         -- ticker, shown (the tracking last seen on), since, asked

local function Say(text)
    print("|cff00ccffXal's XR:|r " .. text)
end

local function Secret(v)
    return issecretvalue and issecretvalue(v) or false
end

local function Dead()
    return UnitIsDeadOrGhost("player") and true or false
end

-- ── The card ─────────────────────────────────────────────────────────────────────────
-- A small card at the top of the screen when this addon turns a tracking back on for you
-- (or can't). Same look as the Xal's North Star quest cards: a dark 1 px edge, a dark
-- translucent fill, and a soft 12 px glow around it, here in the tracking's own color
-- (M magenta, H green, red when it couldn't). A ringed letter medallion, a title and one
-- line under it. It slides in, stays, fades; a click closes it.
local CARD_W, CARD_TOP = 300, -150
local CARD_SLIDE_IN, CARD_FADE = 0.25, 0.6
local CARD_STAYS, CARD_STAYS_BAD = 3, 6
local CARD_COLORS = { herb = { 0.2, 1, 0.25 }, ore = { 1, 0.22, 0.95 }, bad = { 0.8, 0.19, 0.21 } }
local CARD_LETTER = { herb = "H", ore = "M" }
local TEX = "Interface\\AddOns\\" .. addonName .. "\\Textures\\"
local FLAT = "Interface\\Buttons\\WHITE8x8"
local CARD_REACH, CARD_INNER, CA, CB = 12, 3, 15 / 32, 17 / 32
local card
local lastCard = { kind = nil, bad = nil, at = 0 }

-- The glow: one soft picture stretched around the card in eight pieces (the quest cards' way).
local function BuildGlow(f)
    local parts = {}
    local function Piece(l, r, t, b)
        local tex = f:CreateTexture(nil, "BACKGROUND", nil, -8)
        tex:SetTexture(TEX .. "TrackCardGlow.tga")
        tex:SetTexCoord(l, r, t, b)
        parts[#parts + 1] = tex
        return tex
    end
    local function Corner(point, dx, dy, l, r, t, b)
        local tex = Piece(l, r, t, b)
        tex:SetSize(CARD_REACH + CARD_INNER, CARD_REACH + CARD_INNER)
        tex:SetPoint(point, f, point, dx * CARD_REACH, dy * CARD_REACH)
        return tex
    end
    local tl = Corner("TOPLEFT", -1, 1, 0, CA, 0, CA)
    local tr = Corner("TOPRIGHT", 1, 1, CB, 1, 0, CA)
    local bl = Corner("BOTTOMLEFT", -1, -1, 0, CA, CB, 1)
    local br = Corner("BOTTOMRIGHT", 1, -1, CB, 1, CB, 1)
    local function Between(a, aPoint, b, bPoint, ...)
        local tex = Piece(...)
        tex:SetPoint("TOPLEFT", a, aPoint, 0, 0)
        tex:SetPoint("BOTTOMRIGHT", b, bPoint, 0, 0)
    end
    Between(tl, "TOPRIGHT", tr, "BOTTOMLEFT", CA, CB, 0, CA)
    Between(bl, "TOPRIGHT", br, "BOTTOMLEFT", CA, CB, CB, 1)
    Between(tl, "BOTTOMLEFT", bl, "TOPRIGHT", 0, CA, CA, CB)
    Between(tr, "BOTTOMLEFT", br, "TOPRIGHT", CB, 1, CA, CB)
    return parts
end

local function BuildCard()
    local Brand = addonTable.BrandStyle
    local f = CreateFrame("Button", nil, UIParent)
    f:SetSize(CARD_W, 64)
    f:SetFrameStrata("HIGH")
    f:Hide()

    f.glowParts = BuildGlow(f)
    f.edge = f:CreateTexture(nil, "BACKGROUND", nil, -6)
    f.edge:SetTexture(FLAT)
    f.edge:SetAllPoints()
    f.edge:SetVertexColor(0, 0, 0, 0.45)
    f.fill = f:CreateTexture(nil, "BACKGROUND", nil, -5)
    f.fill:SetTexture(FLAT)
    f.fill:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
    f.fill:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -1, 1)
    f.fill:SetVertexColor(0.090, 0.102, 0.122, 0.82)

    -- The medallion: the dark round disc with its ring, and the letter.
    f.disc = f:CreateTexture(nil, "ARTWORK", nil, 1)
    f.disc:SetTexture(TEX .. "Float\\PieceDiscOff.tga")
    f.disc:SetSize(42, 42)
    f.disc:SetPoint("CENTER", f, "LEFT", 33, 0)
    f.letter = Brand.FS(f, "M", Brand.TITLE_FONT_PATH, 20, "", 1, 1, 1)
    f.letter:SetPoint("CENTER", f, "LEFT", 33, 0)

    f.title = Brand.FS(f, "", Brand.BODY_SEMIBOLD_FONT_PATH, 15, "", 1, 1, 1)
    f.title:SetJustifyH("LEFT")
    f.sub = Brand.FS(f, "", Brand.BODY_FONT_PATH, 12.5, "", 1, 1, 1)
    f.sub:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -1)
    f.sub:SetWidth(CARD_W - 66 - 16)
    f.sub:SetJustifyH("LEFT")
    f.sub:SetWordWrap(true)

    f:SetScript("OnClick", function(self) self:Hide() end)
    f:SetScript("OnUpdate", function(self, elapsed)
        self.t = self.t + elapsed
        local t = self.t
        local out = CARD_SLIDE_IN + self.stays
        local alpha, drop = 1, 0
        if t < CARD_SLIDE_IN then
            alpha = t / CARD_SLIDE_IN
            drop = 10 * (1 - alpha)
        elseif t >= out then
            if t >= out + CARD_FADE then self:Hide() return end
            alpha = 1 - (t - out) / CARD_FADE
        end
        self:SetAlpha(alpha)
        self:ClearAllPoints()
        self:SetPoint("TOP", UIParent, "TOP", 0, CARD_TOP + drop)
    end)
    return f
end

-- kind: "herb" or "ore" (picks the letter and color); sub: the line under the title; bad:
-- the red "couldn't" version.
local function ShowCard(kind, sub, bad)
    if not (kind and TrackingRestore.LABELS[kind]) then return end
    local now = GetTime()
    -- The same card twice in a row (two ways of noticing the same thing) shows once.
    if lastCard.kind == kind and lastCard.bad == bad and now - lastCard.at < 4 then return end
    lastCard.kind, lastCard.bad, lastCard.at = kind, bad, now

    if not card then card = BuildCard() end
    local Brand = addonTable.BrandStyle
    local body, desc = Brand.BODY_COLOR, Brand.DESC_COLOR
    local c = bad and CARD_COLORS.bad or CARD_COLORS[kind]

    for _, tex in ipairs(card.glowParts) do tex:SetVertexColor(c[1], c[2], c[3], 0.80) end
    card.disc:SetVertexColor(math.min(c[1] * 1.3, 1), math.min(c[2] * 1.3, 1), math.min(c[3] * 1.3, 1), 1)
    card.letter:SetText(bad and "!" or CARD_LETTER[kind])
    card.letter:SetTextColor(c[1], c[2], c[3], 1)
    card.title:SetText(TrackingRestore.LABELS[kind])
    card.title:SetTextColor(body[1], body[2], body[3], 1)
    card.sub:SetText(sub)
    card.sub:SetTextColor(desc[1], desc[2], desc[3], 1)

    -- Height from the text (the medallion makes it at least 64), then the text block
    -- centered on the medallion.
    local block = card.title:GetStringHeight() + 1 + card.sub:GetStringHeight()
    local height = math.max(64, block + 22)
    card:SetHeight(height)
    card.title:ClearAllPoints()
    card.title:SetPoint("TOPLEFT", card, "TOPLEFT", 66, -(height - block) / 2)

    card.t, card.stays = 0, bad and CARD_STAYS_BAD or CARD_STAYS
    card:SetAlpha(0)
    card:Show()
end

-- What the game lists: listed[kind] = index in its tracking list, on = the gathering
-- tracking that is active (or nil), other = another tracking spell is active.
-- Returns nil when the game won't say.
local function ReadTracking()
    if not (C_Minimap and C_Minimap.GetNumTrackingTypes and C_Minimap.GetTrackingInfo and C_Minimap.SetTracking) then
        return nil
    end
    local ok, listed, on, other = pcall(function()
        local found, active, another = {}, nil, false
        for i = 1, C_Minimap.GetNumTrackingTypes() do
            local info = C_Minimap.GetTrackingInfo(i)
            if type(info) == "table" and not Secret(info.spellID) and not Secret(info.active) then
                local kind = info.spellID and FINDERS[info.spellID]
                if kind then
                    found[kind] = i
                    if info.active then active = kind end
                elseif info.active and info.type == "spell" then
                    another = true
                end
            end
        end
        return found, active, another
    end)
    if not ok then return nil end
    return listed, on, other
end

-- Notes which gathering tracking this character has on, while alive.
local function Remember()
    if died or Dead() or not XalsXRCharDB then return end
    local _, on = ReadTracking()
    if on then XalsXRCharDB.lastFinder = on end
end

-- Which of the listed trackings to turn on. A character that only has one gets that one.
local function Wanted(listed)
    local choice = XalsXRDB and XalsXRDB.trackAfterDeathChoice
    local kind = choice or (XalsXRCharDB and XalsXRCharDB.lastFinder)
    if kind and listed[kind] then return kind end
    if listed.herb and not listed.ore then return "herb" end
    if listed.ore and not listed.herb then return "ore" end
    return nil
end

-- On unless the player has switched it off (nothing saved yet counts as on).
function TrackingRestore:IsEnabled()
    return not (XalsXRDB and XalsXRDB.trackAfterDeath == false)
end

function TrackingRestore:SetEnabled(on)
    if not XalsXRDB then return end
    XalsXRDB.trackAfterDeath = on and true or false
    if on then Remember() end
end

function TrackingRestore:GetChoice()
    return (XalsXRDB and XalsXRDB.trackAfterDeathChoice) or "last"
end

function TrackingRestore:SetChoice(choice)
    if not XalsXRDB then return end
    XalsXRDB.trackAfterDeathChoice = (choice == "herb" or choice == "ore") and choice or nil
end

-- Switching tracking casts a spell: not during a fight, another cast, looting, aiming a
-- spell or a flight.
local function Busy()
    if InCombatLockdown() then return true end
    return looting
        or (UnitCastingInfo("player") and true)
        or (UnitChannelInfo("player") and true)
        or (SpellIsTargeting and SpellIsTargeting())
        or (UnitOnTaxi and UnitOnTaxi("player"))
        or false
end

local function DualTick()
    if Dead() then return end
    local listed, on, other = ReadTracking()
    if not (listed and listed.herb and listed.ore) then return end -- needs both

    local now = GetTime()
    if on ~= dual.shown then dual.shown, dual.since = on, now end -- switched, by us or by you
    if other then return end -- another tracking spell is on: that was your pick
    if on and now - dual.since < TrackingRestore:GetSeconds() then return end
    if dual.asked and now - dual.asked < RETRY then return end -- give the last request time
    if Busy() then return end

    local nextKind
    if on then
        nextKind = on == "herb" and "ore" or "herb"
    else
        nextKind = (XalsXRCharDB and XalsXRCharDB.lastFinder) or "herb"
    end
    dual.asked = now
    pcall(C_Minimap.SetTracking, listed[nextKind], true)
end

function TrackingRestore:IsDual()
    return XalsXRDB and XalsXRDB.trackDual == true or false
end

-- The floating letter button's side of tracking (LetterButton.lua).
local picked = nil  -- "ore"/"herb" asked for by a click and not on yet
local pickRun = 0   -- the newest click wins

-- listed[kind] = index in the game's tracking list, on = the active gathering tracking
function TrackingRestore:GetTracking()
    if not self.supported then return nil end
    return ReadTracking()
end

function TrackingRestore:IsTracking()
    if self:IsDual() or picked then return true end
    local _, on = self:GetTracking()
    return on ~= nil
end

-- What the button should show: "ore", "herb", "dual", or nil when nothing is known yet.
function TrackingRestore:GetShown()
    local listed, on = self:GetTracking()
    if self:IsDual() and (not listed or (listed.herb and listed.ore)) then return "dual" end
    if picked then return picked end
    if on then return on end
    local last = XalsXRCharDB and XalsXRCharDB.lastFinder
    if last and listed and listed[last] then return last end
    return nil
end

local function AttemptPick(token, kind, tries)
    if token ~= pickRun then return end
    local function Again(nextTries)
        C_Timer.After(RETRY, function() AttemptPick(token, kind, nextTries) end)
    end
    if Dead() or Busy() then -- waits out a fight, a cast or a flight
        Again(tries)
        return
    end
    local listed, on = ReadTracking()
    if on == kind then
        picked = nil
        return
    end
    if tries >= TRIES or not (listed and listed[kind]) then
        picked = nil
        ShowCard(kind, "couldn't be turned on. Use the tracking button on your minimap.", true)
        return
    end
    pcall(C_Minimap.SetTracking, listed[kind], true)
    Again(tries + 1)
end

-- "ore" or "herb" turns that tracking on (and Dual off); "dual" turns Dual on.
function TrackingRestore:Pick(kind)
    if not self.supported or not XalsXRDB then return end
    pickRun = pickRun + 1
    picked = nil
    if kind == "dual" then
        self:SetDual(true)
        return
    end
    if self:IsDual() then self:SetDual(false) end
    if XalsXRCharDB then XalsXRCharDB.lastFinder = kind end
    picked = kind
    AttemptPick(pickRun, kind, 0)
end

function TrackingRestore:GetSeconds()
    local v = XalsXRDB and tonumber(XalsXRDB.trackDualSeconds) or self.DEFAULT_SECONDS
    return math.min(math.max(v, self.MIN_SECONDS), self.MAX_SECONDS)
end

function TrackingRestore:SetSeconds(v)
    if XalsXRDB then XalsXRDB.trackDualSeconds = v end
end

-- Starts or stops Dual to match the setting.
function TrackingRestore:UpdateDual()
    if dual.ticker then dual.ticker:Cancel() end
    dual.ticker, dual.shown, dual.since, dual.asked = nil, nil, nil, nil
    if self.supported and self:IsDual() then
        dual.ticker = C_Timer.NewTicker(DUAL_POLL, DualTick)
    end
end

function TrackingRestore:SetDual(on)
    if not XalsXRDB then return end
    XalsXRDB.trackDual = on and true or nil
    self:UpdateDual()
end

local function Attempt(token, tries, asked)
    if token ~= run or not TrackingRestore:IsEnabled() or Dead() then return end
    if TrackingRestore:IsDual() then
        local both = ReadTracking()
        if both and both.herb and both.ore then return end -- Dual brings it back itself
    end

    local function Again(nextTries, nextAsked)
        C_Timer.After(RETRY, function() Attempt(token, nextTries, nextAsked) end)
    end

    -- Switching tracking casts a spell: wait out a fight or another cast.
    if InCombatLockdown() or UnitCastingInfo("player") or UnitChannelInfo("player") then
        Again(tries, asked)
        return
    end

    local listed, on, other = ReadTracking()
    if on then
        if asked then ShowCard(on, "turned back on") end
        return
    end
    if other then return end -- another tracking spell is on: that was your pick
    if tries >= TRIES then
        if asked then ShowCard(asked, "couldn't be turned on. Use the tracking button on your minimap.", true) end
        return
    end

    local kind = listed and Wanted(listed)
    if not kind then
        if listed and listed.herb and listed.ore then
            Say("Pick Find Herbs or Find Minerals in the options, or turn one on once, so I know which to bring back.")
            return
        end
        Again(tries + 1, asked) -- the list isn't ready yet, or this character has neither
        return
    end
    pcall(C_Minimap.SetTracking, listed[kind], true)
    Again(tries + 1, kind)
end

local function Restore()
    died = false
    run = run + 1
    local token = run
    C_Timer.After(FIRST_TRY, function() Attempt(token, 0, nil) end)
end

-- Keeps the tracking on for whatever reason it went off (a death, a loading screen, a
-- mount, anything): looks at the game's tracking list and, if neither Find Herbs nor Find
-- Minerals is on, asks for the wanted one. Runs on a short timer and whenever the game
-- says its tracking changed. Quiet: the button shows what's on. Never fights another
-- tracking spell you picked, and waits out a fight, a cast, looting or a flight.
local keepAsked = nil   -- when this last asked the game to turn a tracking on
local keepKind = nil    -- which one it asked for, until the game says it is on

local function KeepTick()
    if not TrackingRestore:IsEnabled() or died or Dead() or picked then return end
    local listed, on, other = ReadTracking()
    if not listed or on or other then return end
    if TrackingRestore:IsDual() and listed.herb and listed.ore then return end -- Dual does it
    local now = GetTime()
    if keepAsked and now - keepAsked < RETRY then return end -- give the last request time
    if Busy() then return end
    local kind = Wanted(listed)
    if not kind then return end
    keepAsked, keepKind = now, kind
    pcall(C_Minimap.SetTracking, listed[kind], true)
end

-- Called when the game changes its tracking: if it is the one KeepTick just asked for,
-- the card says so.
local function KeepConfirm()
    if not keepKind or not keepAsked then return end
    if GetTime() - keepAsked > 8 then keepKind = nil return end
    local _, on = ReadTracking()
    if on == keepKind then
        local kind = keepKind
        keepKind = nil
        ShowCard(kind, "turned back on")
    end
end

function TrackingRestore:Init()
    if not self.supported or self.frame then return end
    local frame = CreateFrame("Frame")
    self.frame = frame
    for _, event in ipairs({ "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST", "PLAYER_ENTERING_WORLD",
        "MINIMAP_UPDATE_TRACKING", "LOOT_OPENED", "LOOT_CLOSED" }) do
        pcall(frame.RegisterEvent, frame, event)
    end
    self:UpdateDual()
    self.keepTicker = C_Timer.NewTicker(KEEP_POLL, KeepTick)
    frame:SetScript("OnEvent", function(_, event)
        if event == "LOOT_OPENED" then
            looting = true
        elseif event == "LOOT_CLOSED" then
            looting = false
        elseif event == "PLAYER_DEAD" then
            died = true
            run = run + 1
        elseif event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST" then
            -- PLAYER_ALIVE also fires when you release your spirit; you're a ghost then.
            if died and not Dead() then Restore() end
        elseif event == "PLAYER_ENTERING_WORLD" then
            looting = false
            if Dead() then
                died = true -- logged in or zoned while dead
            else
                C_Timer.After(2, Remember)
                C_Timer.After(3, KeepTick)
            end
        else
            -- MINIMAP_UPDATE_TRACKING: the game changed its tracking.
            Remember()
            KeepConfirm()
            C_Timer.After(1, KeepTick)
        end
    end)
end
