-- TrackingRestore.lua
-- Xal's Xpedited Routes
--
-- WoW: Forever drops Find Herbs / Find Minerals when you die. With this option on, the
-- tracking is turned back on once you're alive again.
--
-- Forever also allows only one tracking at a time. Dual switches between the two every few
-- seconds, for a character that has both.
--
-- Settings:
--   XalsXRDB.trackAfterDeath        true = on (off by default)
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

function TrackingRestore:IsEnabled()
    return XalsXRDB and XalsXRDB.trackAfterDeath == true or false
end

function TrackingRestore:SetEnabled(on)
    if not XalsXRDB then return end
    XalsXRDB.trackAfterDeath = on and true or nil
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
        Say("Couldn't turn " .. TrackingRestore.LABELS[kind] .. " on - use the tracking button on your minimap.")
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
        if asked then Say(TrackingRestore.LABELS[on] .. " is back on.") end
        return
    end
    if other then return end -- another tracking spell is on: that was your pick
    if tries >= TRIES then
        if asked then Say("Couldn't turn " .. TrackingRestore.LABELS[asked] .. " back on - use the tracking button on your minimap.") end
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

function TrackingRestore:Init()
    if not self.supported or self.frame then return end
    local frame = CreateFrame("Frame")
    self.frame = frame
    for _, event in ipairs({ "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST", "PLAYER_ENTERING_WORLD",
        "MINIMAP_UPDATE_TRACKING", "LOOT_OPENED", "LOOT_CLOSED" }) do
        pcall(frame.RegisterEvent, frame, event)
    end
    self:UpdateDual()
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
            end
        else
            Remember()
        end
    end)
end
