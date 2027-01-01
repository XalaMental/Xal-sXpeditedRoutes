-- RunTracker.lua
-- Xal's Xpedited Routes
--
-- Shows a small, movable "haul window" that tallies what you gather during a
-- route. It opens when a route starts (if enabled in Options), updates live as
-- you gather, and - deliberately - stays open after the route ends so you can
-- read or copy the totals down. You close it yourself with its X button; it
-- never auto-closes. Also summonable anytime with /xxr haul.
--
-- A "run" is bounded by PathPlanner: PlotCourse() starts one and CancelPath()
-- ends one, so this module just gets told StartRun()/EndRun() from there.
--
-- Item counts come from loot: gathering fires UNIT_SPELLCAST_SUCCEEDED (the same
-- signal NodeLogger records nodes from), and the loot lands a beat later as
-- CHAT_MSG_LOOT lines. Each successful gather opens a short "attribution window",
-- and any of YOUR loot inside that window is counted - EXCEPT anything that isn't
-- actually a known gathering material for that type (see KNOWN_MATERIAL_ITEMS) -
-- mob loot (a killed critter, a fish catch) landing in the same few seconds as a
-- real gather doesn't get counted just because of timing. Loot outside a window
-- (a mob killed between nodes, a quest reward) or a group member's loot is
-- ignored regardless.
local addonName, addonTable = ...
local RunTracker = addonTable.RunTracker
local Helpers = addonTable.Helpers
local Brand = addonTable.BrandStyle

-- Seconds after a successful gather during which incoming loot is counted toward
-- the haul. Generous enough to cover auto-loot lag and multi-item nodes, short
-- enough that unrelated loot between nodes almost never lands inside it.
local GATHER_LOOT_WINDOW = 2.5

-- Runtime state for the current run. tally is keyed by itemID so the same item
-- gathered repeatedly just increments one entry.
RunTracker.active = false
RunTracker.tally = {}
RunTracker.startTime = 0
RunTracker.runDuration = nil -- set when a run ends, so the window can show the final time
RunTracker.lootWindowUntil = 0
RunTracker.sessionKind = nil -- "route" (started by PathPlanner) or "manual" (Gather button)
RunTracker.lastKind = nil    -- remembers the kind after a session ends, for the final timer

local frame -- the haul window, built lazily the first time it's shown

-- CHAT_MSG_LOOT fires for everyone's loot, not just yours ("Xal receives loot:").
-- The self-only lines use the LOOT_ITEM_SELF* / LOOT_ITEM_PUSHED_SELF* global
-- format strings, which all start with a fixed literal prefix ("You receive
-- loot: " on enUS). Pulling that literal out of the format string keeps the
-- self-check locale-correct without hardcoding English. If none could be
-- resolved, IsSelfLoot falls back to accepting everything - better to slightly
-- over-count your own runs than to silently tally nothing.
local SELF_LOOT_PREFIXES = {}
do
    local formats = { "LOOT_ITEM_SELF", "LOOT_ITEM_SELF_MULTIPLE",
                      "LOOT_ITEM_PUSHED_SELF", "LOOT_ITEM_PUSHED_SELF_MULTIPLE" }
    for _, name in ipairs(formats) do
        local fmt = _G[name]
        local prefix = fmt and fmt:match("^(.-)%%s")
        if prefix and prefix ~= "" then
            SELF_LOOT_PREFIXES[#SELF_LOOT_PREFIXES + 1] = prefix
        end
    end
end

local function IsSelfLoot(msg)
    if #SELF_LOOT_PREFIXES == 0 then return true end
    for _, prefix in ipairs(SELF_LOOT_PREFIXES) do
        if msg:sub(1, #prefix) == prefix then return true end
    end
    return false
end

-- Version-safe item-info lookup: C_Item.* is the modern namespaced form (retail),
-- the bare global is what older Classic clients expose.
local function GetInstant(itemLink)
    if C_Item and C_Item.GetItemInfoInstant then
        return C_Item.GetItemInfoInstant(itemLink)
    elseif _G.GetItemInfoInstant then
        return _G.GetItemInfoInstant(itemLink)
    end
end

local function FormatDuration(seconds)
    seconds = math.max(0, math.floor(seconds + 0.5))
    if seconds >= 60 then
        return string.format("%dm %ds", math.floor(seconds / 60), seconds % 60)
    end
    return string.format("%ds", seconds)
end

-- What one of this item sells to a vendor for, in copper (0 when the game has not
-- loaded the item yet or it has no vendor price). The sell price is the 11th value
-- either lookup returns.
local function VendorPrice(link)
    local lookup = (C_Item and C_Item.GetItemInfo) or _G.GetItemInfo
    if not lookup then return 0 end
    local price = select(11, lookup(link))
    return tonumber(price) or 0
end

-- What one of this item is worth on the auction house, in copper, from Trade Skill
-- Master's market value when that add-on is installed (nil when it is not, the item
-- has no price, or the player turned this off). TSM_API is called with dots, never colons.
local function MarketPrice(link)
    if XalsXRDB and XalsXRDB.haulUseTSM == false then return nil end
    local tsm = _G.TSM_API
    if type(tsm) ~= "table" or not tsm.ToItemString or not tsm.GetCustomPriceValue then return nil end
    local ok, itemString = pcall(tsm.ToItemString, link)
    if not ok or not itemString then return nil end
    local ok2, value = pcall(tsm.GetCustomPriceValue, "DBMarket", itemString)
    if ok2 and type(value) == "number" and value > 0 then return value end
    return nil
end

-- the price used for the tally: auction value when there is one, else the vendor price
local function ItemPrice(link)
    return MarketPrice(link) or VendorPrice(link)
end

--------------------------------------------------------------------------------
-- Item goals: a target count per item, set by right-clicking its row. Saved in
-- XalsXRDB.haulGoals (item key -> number); "Item goals" switch turns them off.
--------------------------------------------------------------------------------
local function GoalsOn()
    return not XalsXRDB or XalsXRDB.haulItemGoals ~= false
end

local function GoalFor(key)
    if not key or not GoalsOn() or not XalsXRDB or type(XalsXRDB.haulGoals) ~= "table" then return nil end
    local goal = tonumber(XalsXRDB.haulGoals[key])
    if goal and goal > 0 then return goal end
    return nil
end

-- tells the player once when an item's count reaches its goal
function RunTracker:CheckGoal(entry)
    local goal = GoalFor(entry.key)
    if not goal then entry.goalMet = nil return end
    if entry.count >= goal then
        if not entry.goalMet then
            entry.goalMet = true
            print("|cff00ccffXal's XR:|r Goal reached: " .. entry.count .. " / " .. goal .. " "
                .. (entry.link or "") .. ".")
            if SOUNDKIT and SOUNDKIT.READY_CHECK then pcall(PlaySound, SOUNDKIT.READY_CHECK, "Master") end
        end
    else
        entry.goalMet = nil
    end
end

function RunTracker:SetGoal(key, text)
    if not key or not XalsXRDB then return end
    if type(XalsXRDB.haulGoals) ~= "table" then XalsXRDB.haulGoals = {} end
    local goal = math.floor(tonumber(text) or 0)
    XalsXRDB.haulGoals[key] = goal > 0 and goal or nil
    local entry = self.tally and self.tally[key]
    if entry then entry.goalMet = nil self:CheckGoal(entry) end
    self:Render()
end

local function ApplyGoalPopup(popup)
    local box = popup.editBox or popup.EditBox
    if box and popup.data then RunTracker:SetGoal(popup.data, box:GetText()) end
end

if StaticPopupDialogs then
    StaticPopupDialogs["XXR_SET_GOAL"] = {
        text = "How many %s do you want? Leave it empty to clear the goal.",
        button1 = ACCEPT or "OK",
        button2 = CANCEL or "Cancel",
        hasEditBox = 1,
        maxLetters = 6,
        timeout = 0,
        whileDead = 1,
        hideOnEscape = 1,
        OnShow = function(self)
            local box = self.editBox or self.EditBox
            if not box then return end
            local current = GoalFor(self.data)
            box:SetText(current and tostring(current) or "")
            box:HighlightText()
        end,
        OnAccept = function(self) ApplyGoalPopup(self) end,
        EditBoxOnEnterPressed = function(self)
            local parent = self:GetParent()
            ApplyGoalPopup(parent)
            parent:Hide()
        end,
        EditBoxOnEscapePressed = function(self) self:GetParent():Hide() end,
    }
end

-- copper as "12g 40s" (zero parts left out)
local function FormatMoney(copper)
    copper = math.max(0, math.floor(copper + 0.5))
    local gold = math.floor(copper / 10000)
    local silver = math.floor((copper % 10000) / 100)
    local rest = copper % 100
    local parts = {}
    if gold > 0 then parts[#parts + 1] = gold .. "g" end
    if silver > 0 then parts[#parts + 1] = silver .. "s" end
    if rest > 0 and gold == 0 then parts[#parts + 1] = rest .. "c" end
    if #parts == 0 then return "0c" end
    return table.concat(parts, " ")
end

--------------------------------------------------------------------------------
-- Tally capture
--------------------------------------------------------------------------------

-- Known gathering-material item IDs, keyed by type - the tally only counts a
-- gather-attributed item if it's actually in this list. Mob loot (a killed
-- critter, a fish catch) landing within the same attribution window as a
-- real gather was getting miscounted otherwise - confirmed live 2026-08-17
-- (a Fetid Eye and a fur, both real mob loot, ended up in the Lumberjacking
-- section). A GUID-based fix (matching the loot window's real source
-- against the gathered node) was tried first and didn't reliably solve it,
-- so this replaces that approach with an explicit allowlist instead - a fur
-- will never come from an ore node, full stop, regardless of any targeting/
-- timing ambiguity a GUID check depends on.
-- RETAIL ONLY, and only a backstop - IsMaterialBySubclass() below is the
-- main check and covers every expansion's herbs and ore. VERIFY BEFORE RELEASE
-- / EXTEND AS NEEDED: only covers materials confirmed in-game or via
-- Wowhead so far (current Midnight tier). Add a new material's item ID here
-- the first time it's confirmed to actually be a gather drop - same
-- maintenance model as Helpers.lua's KNOWN_GATHER_SPELLS.
local KNOWN_MATERIAL_ITEMS = {
    mine = {
        [237359] = true, -- Refulgent Copper Ore
        [237362] = true, -- Umbral Tin Ore (lower-quality variant)
        [237363] = true, -- Umbral Tin Ore
        [237364] = true, -- Brilliant Silver Ore
        [237366] = true, -- Dazzling Thorium
        [236949] = true, -- Mote of Light (bonus proc, also obtainable via Herbalism/Skinning)
    },
    herb = {
        [236761] = true, -- Tranquility Bloom
        [236776] = true, -- Argentleaf
        [236774] = true, -- Azeroot
        [236778] = true, -- Mana Lily
        [236770] = true, -- Sanguithorn
        [236780] = true, -- Nocturnal Lotus (rare bonus proc)
        [236949] = true, -- Mote of Light (bonus proc)
        -- Dragonflight herb bonus drops, confirmed live 2026-10-07 right after a
        -- Frigid Hochenblume pick. Neither is filed as an Herb by the game
        -- (Misc/Other and Tradeskill/Elemental), so the category check
        -- alone would drop them.
        [200677] = true, -- Dreambloom Petal
        [190328] = true, -- Rousing Frost
    },
    lumber = {
        [256963] = true, -- Thalassian Lumber
    },
}

-- CLASSIC ERA ONLY: Era files every herb and ore under plain Trade Goods
-- (subclass 0), not Herb/Metal & Stone, so IsMaterialBySubclass() can't see
-- them there - checked 2026-10-08 against the Era 1.15.9 item database
-- (Peacebloom, Earthroot, Copper Ore and Tin Ore all subclass 0; on MoP
-- Classic they're 9 and 7). Every ID and name below was confirmed against that
-- same database. MoP Classic and Retail don't use this list.
local ERA_MATERIAL_ITEMS = {
    mine = {
        [2770] = true,  -- Copper Ore
        [2771] = true,  -- Tin Ore
        [2772] = true,  -- Iron Ore
        [2775] = true,  -- Silver Ore
        [2776] = true,  -- Gold Ore
        [3858] = true,  -- Mithril Ore
        [7911] = true,  -- Truesilver Ore
        [10620] = true, -- Thorium Ore
        [11370] = true, -- Dark Iron Ore
        [2835] = true,  -- Rough Stone
        [2836] = true,  -- Coarse Stone
        [2838] = true,  -- Heavy Stone
    },
    herb = {
        [765] = true,   -- Silverleaf
        [785] = true,   -- Mageroyal
        [2447] = true,  -- Peacebloom
        [2449] = true,  -- Earthroot
        [2450] = true,  -- Briarthorn
        [2453] = true,  -- Bruiseweed
        [3355] = true,  -- Wild Steelbloom
        [3356] = true,  -- Kingsblood
        [3357] = true,  -- Liferoot
        [3358] = true,  -- Khadgar's Whisker
        [3369] = true,  -- Grave Moss
        [3818] = true,  -- Fadeleaf
        [3819] = true,  -- Wintersbite
        [3820] = true,  -- Stranglekelp
        [3821] = true,  -- Goldthorn
        [4625] = true,  -- Firebloom
        [8831] = true,  -- Purple Lotus
        [8836] = true,  -- Arthas' Tears
        [8838] = true,  -- Sungrass
        [8839] = true,  -- Blindweed
        [8845] = true,  -- Ghost Mushroom
        [8846] = true,  -- Gromsblood
        [13463] = true, -- Dreamfoil
        [13464] = true, -- Golden Sansam
        [13465] = true, -- Mountain Silversage
        [13466] = true, -- Plaguebloom
        [13467] = true, -- Icecap
        [13468] = true, -- Black Lotus
    },
}
local IS_CLASSIC_ERA = WOW_PROJECT_ID ~= nil and WOW_PROJECT_CLASSIC ~= nil
    and WOW_PROJECT_ID == WOW_PROJECT_CLASSIC

-- Trade Goods class/subclass IDs, confirmed 2026-09-30 against Warcraft Wiki's
-- item API docs - stable, long-standing Blizzard enum values, not something
-- that varies by client version.
local ITEM_CLASS_TRADE_GOODS = 7
local ITEM_SUBCLASS_METAL_STONE = 7 -- mining ore/stone
local ITEM_SUBCLASS_HERB = 9

-- Material check by the game's own item category, used on EVERY flavor: the
-- only check on Classic (Era/MoP), and alongside KNOWN_MATERIAL_ITEMS on
-- Retail. Only covers mine/herb - Lumberjacking has no such category and is
-- Retail-only. MoP Classic's Trade Goods subclass data separates "Metal & Stone"
-- from "Herb" from plain "Trade Goods" properly on MoP Classic, so this works
-- for every ore/herb there without a maintained list. Classic ERA does not
-- (see ERA_MATERIAL_ITEMS above).
-- Retail's subclassing is less trustworthy (that's why the ID allowlist
-- exists), but as an additional way IN rather than the only one it can only
-- add coverage, never remove it.
local function IsMaterialBySubclass(gatherType, classID, subClassID)
    if classID ~= ITEM_CLASS_TRADE_GOODS then return false end
    if gatherType == "mine" then return subClassID == ITEM_SUBCLASS_METAL_STONE end
    if gatherType == "herb" then return subClassID == ITEM_SUBCLASS_HERB end
    return false
end

-- Pulls the item link and quantity out of a loot chat line and adds it to the
-- tally. The colored item link is stored verbatim so the window can show it with
-- its real quality color (and hover for a tooltip) for free. Quantity is read as
-- the first number after the link ("...|h|rx3."), locale-independently.
local function AddLoot(msg, gatherType)
    -- Retail switched item-link coloring from |cffRRGGBB to |cnIQ<quality>:, so
    -- match any color escape (|c.-) rather than assuming hex digits - the old
    -- hex-only pattern silently matched nothing on modern retail. Fall back to a
    -- bare hyperlink if there's somehow no color wrapper at all.
    local link = msg:match("(|c.-|Hitem:.-|h.-|h|r)")
        or msg:match("(|Hitem:.-|h.-|h)")
    if not link then return end

    local count = 1
    local _, linkEnd = msg:find(link, 1, true)
    if linkEnd then
        local trailing = msg:sub(linkEnd + 1)
        local n = tonumber(trailing:match("(%d+)"))
        if n then count = n end
    end

    local itemID, _, _, _, icon, classID, subClassID = GetInstant(link)

    -- Reject anything that isn't actually a known material for this gather
    -- type - mob loot (a killed critter, a fish catch) landing in the same
    -- attribution window as a real gather doesn't get counted just because
    -- of timing. Only rejects when we have a resolved itemID to check -
    -- never blocks something we simply couldn't identify.
    if gatherType and itemID then
        -- An item counts if it's on the exact-ID list (current Midnight tier,
        -- Retail only) OR the game itself files it as an herb / ore. The
        -- second check is what lets older-expansion materials (Dragonflight's
        -- Hochenblume and so on) count on Retail without a list that needs a
        -- new entry every expansion; the list stays as a backstop for any
        -- item the game files under a generic Trade Goods subclass.
        local onList = Helpers.IsRetail() and KNOWN_MATERIAL_ITEMS[gatherType]
            and KNOWN_MATERIAL_ITEMS[gatherType][itemID]
        local onEraList = IS_CLASSIC_ERA and ERA_MATERIAL_ITEMS[gatherType]
            and ERA_MATERIAL_ITEMS[gatherType][itemID]
        if not onList and not onEraList
            and not IsMaterialBySubclass(gatherType, classID, subClassID) then
            return
        end
    end

    local key = itemID or link -- fall back to the link itself if the ID isn't resolvable

    local entry = RunTracker.tally[key]
    if entry then
        entry.count = entry.count + count
    else
        -- type is whichever gathering skill was active when the loot window
        -- opened (see OnGatherSucceeded) - "mine"/"herb"/nil, used to group
        -- the tally window's display. nil is a real possibility (loot from
        -- something Helpers.DetectGatherType doesn't recognize) and gets its
        -- own fallback section rather than being dropped.
        entry = { link = link, icon = icon, count = count, type = gatherType, key = key }
        RunTracker.tally[key] = entry
    end
    RunTracker:CheckGoal(entry)
end

function RunTracker:OnGatherSucceeded(spellID)
    local gatherType = Helpers.DetectGatherType(spellID)
    if not gatherType then return end
    -- A successful, recognized gather always counts, even if nothing was
    -- already tracking (no active route, never clicked Gather) - see
    -- ResumeOrStartTracking above.
    if not self.active then
        self:ResumeOrStartTracking()
    end
    -- Open (or extend) the window during which loot counts toward the haul,
    -- and remember which profession triggered it so the loot that follows
    -- gets tagged with the right type for grouping.
    self.lootWindowUntil = GetTime() + GATHER_LOOT_WINDOW
    self.lootWindowType = gatherType
end

function RunTracker:OnLoot(msg)
    if not self.active then return end
    if GetTime() > self.lootWindowUntil then return end
    if not IsSelfLoot(msg) then return end
    AddLoot(msg, self.lootWindowType)
    if frame and frame:IsShown() then
        self:Render()
    end
end

--------------------------------------------------------------------------------
-- Run lifecycle (called from PathPlanner)
--------------------------------------------------------------------------------

-- PlotCourse can be called repeatedly within a single run (the helper button
-- re-plots when you toggle a profession on/off), so only a fresh start - one
-- where no run is currently active - resets the tally. A re-plot mid-run keeps
-- everything gathered so far.
function RunTracker:StartRun()
    if self.active then
        -- A manual (Gather-button) session may already be tallying; let the route
        -- take it over so route timing applies, but keep everything gathered so far.
        if self.sessionKind == "manual" then self.sessionKind = "route" end
        return
    end
    self.active = true
    self.sessionKind = "route"
    self.tally = {}
    self.startTime = time()
    self.runDuration = nil
    self.lootWindowUntil = 0
    if not XalsXRDB or XalsXRDB.showHaulSummary ~= false then
        self:ShowWindow()
    end
end

-- Started by the floating Gather button: begins tallying (and timing) outside of
-- a route. If something's already tracking, just surface the window instead.
function RunTracker:StartManualSession()
    if self.active then
        self:ShowWindow()
        return
    end
    self.active = true
    self.sessionKind = "manual"
    self.tally = {}
    self.startTime = time()
    self.runDuration = nil
    self.lootWindowUntil = 0
    self:ShowWindow()
end

-- Called from OnGatherSucceeded when nothing is currently active - resumes
-- tallying into whatever's already there (a route that just completed, a
-- manual session that already ended, or a genuinely fresh empty tally)
-- instead of requiring the player to already be mid-route or have
-- remembered to click Gather first. Deliberately does NOT clear self.tally
-- like StartRun/StartManualSession do - continuing the same haul, not
-- starting a new one. Confirmed 2026-08-17: gathering something should
-- always show up in the tally, not just gathering "on the clock" - mining/
-- herb rarely hit this gap since a route usually stays active the whole
-- session, but lumber nodes are sparse enough that gathering one with
-- nothing active is the common case, not an edge case.
function RunTracker:ResumeOrStartTracking()
    if self.active then return end
    self.active = true
    self.sessionKind = "manual"
    if not self.startTime then
        self.startTime = time()
    end
    self.runDuration = nil
    self.lootWindowUntil = 0
    if not XalsXRDB or XalsXRDB.showHaulSummary ~= false then
        self:ShowWindow()
    end
end

function RunTracker:EndRun()
    if not self.active then return end
    self.active = false
    self.runDuration = time() - self.startTime
    self.lastKind = self.sessionKind
    self.sessionKind = nil
    -- Deliberately do NOT hide the window - leave it up so the player can read or
    -- copy the totals, and close it themselves. Just refresh it to its final
    -- state if it happens to be open.
    if frame and frame:IsShown() then
        self:Render()
    end
end

--------------------------------------------------------------------------------
-- Haul window
--
-- No backdrop: the bundle and "Gather Tally" at the top, a silver line, then one row
-- per item floating over the world, edged in its quality color. Words carry a dark
-- outline and shadow so they stand off any ground.
--------------------------------------------------------------------------------

local FRAME_WIDTH = 270
local HEADER_HEIGHT = 52
local ROWS_TOP = HEADER_HEIGHT + 11
local ROW_HEIGHT = 36
local MAX_ROWS = 15 -- cap the list; anything past this collapses into a "+N more" line
local FADE_END = 148 -- where a row's top edge reaches full strength
local CHAMFER = 8
local FLASH_TIME = 0.5

local WHITE = { 1, 1, 1 }
local EMERALD = { 0.31, 0.78, 0.47 }

-- Whether the window is folded to just its header - toggled by clicking the title.
-- Not saved; resets each login.
local folded = false

-- Pulls the item-quality color out of a colored item link - either the
-- classic |cffRRGGBB hex form or the newer |cnIQ<n>: indexed form (looked
-- up against Blizzard's own ITEM_QUALITY_COLORS table). Falls back to
-- white if neither pattern is found rather than guessing.
local function GetLinkColor(link)
    if not link then return 1, 1, 1 end
    local hex = link:match("|cff(%x%x%x%x%x%x)")
    if hex then
        local r = tonumber(hex:sub(1, 2), 16) / 255
        local g = tonumber(hex:sub(3, 4), 16) / 255
        local b = tonumber(hex:sub(5, 6), 16) / 255
        return r, g, b
    end
    local qIndex = link:match("|cnIQ(%d+):")
    qIndex = qIndex and tonumber(qIndex)
    if qIndex and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[qIndex] then
        local c = ITEM_QUALITY_COLORS[qIndex]
        return c.r, c.g, c.b
    end
    return 1, 1, 1
end

-- Pulls the plain visible name out of a colored item link ("[Refulgent
-- Copper Ore]" -> "Refulgent Copper Ore"); the row colors it itself.
local function GetItemNameFromLink(link)
    if not link then return nil end
    return link:match("%[(.-)%]")
end

-- words that float over the world
local function Floating(parent, font, size, color)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFont(font, size, "OUTLINE")
    fs:SetTextColor(color[1], color[2], color[3], 1)
    fs:SetShadowColor(0, 0, 0, 1)
    fs:SetShadowOffset(2, -2)
    fs:SetJustifyH("LEFT")
    return fs
end

-- The bundle, the raised emerald title, the time and item count, and the silver line.
local function BuildHeader(parent)
    local Art = addonTable.MenuArt
    local head = {}

    head.bundle = Art.Picture(parent, "Bundle", HEADER_HEIGHT, HEADER_HEIGHT)
    head.bundle:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)

    -- two dark green copies under the title give its letters some depth
    local function Title(color, drop, flags)
        local fs = parent:CreateFontString(nil, "OVERLAY")
        fs:SetFont(Brand.TITLE_FONT_PATH, 19, flags or "")
        fs:SetTextColor(color[1], color[2], color[3], 1)
        fs:SetText("Gather Tally")
        fs:SetPoint("TOPLEFT", parent, "TOPLEFT", 61, -7 - drop)
        return fs
    end
    local shadow = Title({ 0, 0, 0 }, 3, "THICKOUTLINE")
    shadow:SetAlpha(0.8)
    Title({ 0.05, 0.18, 0.11 }, 2)
    head.title = Title(EMERALD, 0, "OUTLINE")

    head.time = Floating(parent, Brand.BODY_SEMIBOLD_FONT_PATH, 12, { 0.91, 0.93, 0.95 })
    head.time:SetPoint("TOPLEFT", parent, "TOPLEFT", 61, -33)
    head.diamond = parent:CreateTexture(nil, "OVERLAY")
    head.diamond:SetColorTexture(EMERALD[1], EMERALD[2], EMERALD[3], 1)
    head.diamond:SetSize(5, 5)
    head.diamond:SetRotation(math.pi / 4)
    head.diamond:SetPoint("LEFT", head.time, "RIGHT", 9, 0)
    head.count = Floating(parent, Brand.BODY_SEMIBOLD_FONT_PATH, 12, { 0.91, 0.93, 0.95 })

    head.line = Art.Rule(parent, 2)
    head.line:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -(HEADER_HEIGHT + 6))
    head.line:SetWidth(FRAME_WIDTH)

    -- time is left out when it is nil
    function head:Set(time, total)
        self.time:SetText(time or "")
        self.time:SetShown(time ~= nil)
        self.diamond:SetShown(time ~= nil)
        self.count:ClearAllPoints()
        if time then
            self.count:SetPoint("LEFT", self.time, "RIGHT", 24, 0)
        else
            self.count:SetPoint("TOPLEFT", parent, "TOPLEFT", 61, -33)
        end
        self.count:SetText(string.format("%d item%s", total, total == 1 and "" or "s"))
    end

    return head
end

-- one edge segment of a row, from (x1,y1) to (x2,y2) off its top left corner
local function EdgeBar(row, x1, y1, x2, y2)
    local tex = row:CreateTexture(nil, "ARTWORK")
    local dx, dy = x2 - x1, y2 - y1
    tex:SetSize(math.max(math.sqrt(dx * dx + dy * dy), 0.1), 2)
    tex:SetPoint("CENTER", row, "TOPLEFT", (x1 + x2) / 2, (y1 + y2) / 2)
    tex:SetColorTexture(1, 1, 1, 1)
    tex:SetRotation(math.atan2(dy, dx))
    return tex
end

local function Shade(tex, direction, from, fromAlpha, to, toAlpha)
    tex:SetGradient(direction, CreateColor(from[1], from[2], from[3], fromAlpha), CreateColor(to[1], to[2], to[3], toAlpha))
end

-- A row: the item's icon in a square of its quality color, its name, and how many.
-- The quality color also runs across the top, cuts the corner and drops down the right.
local function BuildRow(parent)
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(FRAME_WIDTH, ROW_HEIGHT)

    local fade = row:CreateTexture(nil, "ARTWORK")
    fade:SetColorTexture(1, 1, 1, 1)
    fade:SetPoint("TOPLEFT", row, "TOPLEFT", 2, -1)
    fade:SetSize(FADE_END - 2, 2)
    local right = FRAME_WIDTH - 1
    local solid = EdgeBar(row, FADE_END, -2, right - CHAMFER, -2)
    local corner = EdgeBar(row, right - CHAMFER, -2, right, -2 - CHAMFER)
    local drop = EdgeBar(row, right, -2 - CHAMFER, right, -19)

    local ring = row:CreateTexture(nil, "BACKGROUND")
    ring:SetColorTexture(1, 1, 1, 1)
    ring:SetSize(28, 28)
    ring:SetPoint("TOPLEFT", row, "TOPLEFT", 3, -6)
    local back = row:CreateTexture(nil, "BORDER")
    back:SetColorTexture(0.05, 0.06, 0.07, 1)
    back:SetSize(24, 24)
    back:SetPoint("CENTER", ring, "CENTER")
    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetSize(22, 22)
    icon:SetPoint("CENTER", ring, "CENTER")

    local count = Floating(row, Brand.BODY_SEMIBOLD_FONT_PATH, 15, WHITE)
    count:SetPoint("RIGHT", row, "TOPRIGHT", -8, -20)
    local name = Floating(row, Brand.BODY_FONT_PATH, 13, WHITE)
    name:SetPoint("LEFT", ring, "RIGHT", 9, 0)
    name:SetPoint("RIGHT", count, "LEFT", -8, 0)
    name:SetWordWrap(false)

    local parts = { fade, solid, corner, drop, ring, back, icon }

    function row:SetItem(texture, text, number, r, g, b, crop)
        for _, part in ipairs(parts) do part:Show() end
        local q = { r, g, b }
        Shade(fade, "HORIZONTAL", q, 0, q, 1)
        for _, bar in ipairs({ solid, corner, drop }) do bar:SetVertexColor(r, g, b, 1) end
        Shade(ring, "VERTICAL", { r * 0.35, g * 0.35, b * 0.35 }, 1, { (r + 1) / 2, (g + 1) / 2, (b + 1) / 2 }, 1)
        icon:SetTexture(texture)
        if crop then icon:SetTexCoord(0.07, 0.93, 0.07, 0.93) else icon:SetTexCoord(0, 1, 0, 1) end
        name:ClearAllPoints()
        name:SetPoint("LEFT", ring, "RIGHT", 9, 0)
        name:SetPoint("RIGHT", count, "LEFT", -8, 0)
        name:SetTextColor(r, g, b)
        name:SetText(text)
        count:SetText("x" .. number)
    end

    -- a line of words alone: "nothing yet" and "+N more"
    function row:SetPlain(text)
        for _, part in ipairs(parts) do part:Hide() end
        name:ClearAllPoints()
        name:SetPoint("LEFT", row, "LEFT", 5, 0)
        name:SetPoint("RIGHT", row, "RIGHT", -4, 0)
        name:SetTextColor(0.76, 0.78, 0.82)
        name:SetText(text)
        count:SetText("")
        self.link = nil
        self.key = nil
    end

    -- the number turns emerald for a moment when it goes up
    function row:Flash()
        local began = GetTime()
        count:SetTextColor(EMERALD[1], EMERALD[2], EMERALD[3])
        self:SetScript("OnUpdate", function(me)
            local t = (GetTime() - began) / FLASH_TIME
            if t < 1 then return end
            count:SetTextColor(1, 1, 1)
            me:SetScript("OnUpdate", nil)
        end)
    end

    return row
end

local function CloseText(parent, onClick)
    local close = CreateFrame("Button", nil, parent)
    local label = Floating(close, Brand.TITLE_FONT_PATH, 12, { 0.89, 0.91, 0.93 })
    label:SetText("Close")
    label:SetPoint("CENTER")
    close:SetSize(math.ceil(label:GetStringWidth()) + 6, 18)
    close:SetScript("OnEnter", function() label:SetTextColor(EMERALD[1], EMERALD[2], EMERALD[3]) end)
    close:SetScript("OnLeave", function() label:SetTextColor(0.89, 0.91, 0.93) end)
    close:SetScript("OnClick", onClick)
    close:SetPoint("TOPRIGHT", parent, "TOPRIGHT", 0, -6)
    return close
end

local function BuildFrame()
    frame = CreateFrame("Frame", "XalsXRHaulFrame", UIParent)
    frame:SetSize(FRAME_WIDTH, ROWS_TOP)
    frame:SetFrameStrata("HIGH")
    frame:SetClampedToScreen(true)

    -- Draggable, with the position remembered between runs (same approach as the
    -- helper button).
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, _, x, y = self:GetPoint()
        if Helpers.IsValidPoint({ point = point, x = x, y = y }) then
            XalsXRDB.haulFramePosition = { point = point, x = x, y = y }
        end
    end)

    local pos = Helpers.SanitizePoint(XalsXRDB and XalsXRDB.haulFramePosition,
        { point = "CENTER", x = 0, y = 60 })
    if XalsXRDB then XalsXRDB.haulFramePosition = pos end
    frame:ClearAllPoints()
    frame:SetPoint(pos.point, UIParent, pos.point, pos.x, pos.y)

    frame.head = BuildHeader(frame)

    -- Clicking the title folds the list away and back. A FontString can't take
    -- clicks, so a see-through button sits over it.
    local fold = CreateFrame("Button", nil, frame)
    fold:SetPoint("TOPLEFT", frame.head.title, "TOPLEFT", 0, 2)
    fold:SetSize(math.max(1, frame.head.title:GetStringWidth()), 22)
    fold:SetScript("OnClick", function()
        folded = not folded
        RunTracker:Render()
    end)

    CloseText(frame, function()
        -- Closing a manual (Gather-button) session ends it - stops tallying/timing.
        -- A route session just hides; PathPlanner is what ends that one.
        if RunTracker.sessionKind == "manual" then RunTracker:EndRun() end
        frame:Hide()
    end)

    -- Ticks the live timer while a session is active and the window is open.
    frame:SetScript("OnUpdate", function(self, elapsed)
        self._timerTick = (self._timerTick or 0) + elapsed
        if self._timerTick >= 0.5 then
            self._timerTick = 0
            if RunTracker.active and self:IsShown() then
                RunTracker:Render()
            end
        end
    end)

    frame.rows = {}
    return frame
end

local function AcquireRow(index)
    local row = frame.rows[index]
    if row then return row end

    row = BuildRow(frame)
    row:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -(ROWS_TOP + (index - 1) * ROW_HEIGHT))
    row:EnableMouse(true)
    row:SetScript("OnEnter", function(self)
        if not self.link then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetHyperlink(self.link)
        if GoalsOn() and self.key then
            GameTooltip:AddLine("Right-click to set a goal", 0.76, 0.78, 0.82)
        end
        GameTooltip:Show()
    end)
    row:SetScript("OnMouseUp", function(self, button)
        if button ~= "RightButton" or not self.key or not GoalsOn() or not StaticPopupDialogs then return end
        local name = GetItemNameFromLink(self.link) or "of these"
        local popup = StaticPopup_Show("XXR_SET_GOAL", name)
        if popup then popup.data = self.key end
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- rows are dragged along with the window
    row:RegisterForDrag("LeftButton")
    row:SetScript("OnDragStart", function() frame:StartMoving() end)
    row:SetScript("OnDragStop", function() frame:GetScript("OnDragStop")(frame) end)

    frame.rows[index] = row
    return row
end

-- the timer's text, when the player turned that timer on
local function TimerText()
    local kind = (RunTracker.active and RunTracker.sessionKind) or RunTracker.lastKind
    local showTimer = (kind == "route" and XalsXRDB and XalsXRDB.haulRouteTimer)
        or (kind == "manual" and XalsXRDB and XalsXRDB.haulGatherTimer)
    if not showTimer then return nil end
    return FormatDuration(RunTracker.active and (time() - RunTracker.startTime) or (RunTracker.runDuration or 0))
end

-- Repaints the window from the current tally. Called live on each gather, on a
-- half-second tick while active (so the timer moves), and once when a run ends.
function RunTracker:Render()
    if not frame then return end

    local flat = {}
    local total = 0
    local worth = 0 -- what the whole haul sells to a vendor for, in copper
    for _, entry in pairs(self.tally) do
        table.insert(flat, entry)
        total = total + entry.count
        if entry.link then
            -- an item the game had not loaded yet is looked up again on the next repaint
            if not entry.price or entry.price == 0 then entry.price = ItemPrice(entry.link) end
            worth = worth + entry.price * entry.count
        end
    end
    table.sort(flat, function(a, b)
        if a.count ~= b.count then return a.count > b.count end
        return (a.link or "") < (b.link or "")
    end)

    frame.head:Set(TimerText(), total)
    frame.head.line:SetShown(not folded)

    local used = 0
    if not folded then
        for i = 1, math.min(#flat, MAX_ROWS) do
            local entry = flat[i]
            local row = AcquireRow(i)
            local r, g, b = GetLinkColor(entry.link)
            local goal = GoalFor(entry.key)
            row:SetItem(entry.icon or 134400, GetItemNameFromLink(entry.link) or "?",
                goal and (entry.count .. " / " .. goal) or entry.count, r, g, b, true)
            row.link = entry.link
            row.key = entry.key
            if entry.drawn and entry.count > entry.drawn then row:Flash() end
            entry.drawn = entry.count
            row:Show()
            used = i
        end
        -- what the haul sells for, and per hour once there are a few minutes of it to go by
        if worth > 0 and (not XalsXRDB or XalsXRDB.haulGoldPerHour ~= false) then
            local seconds = self.active and (time() - self.startTime) or (self.runDuration or 0)
            local text = "Worth " .. FormatMoney(worth)
            if seconds >= 60 then
                text = text .. "  |  " .. FormatMoney(worth * 3600 / seconds) .. "/hr"
            end
            used = used + 1
            local row = AcquireRow(used)
            row:SetPlain(text)
            row:Show()
        end
        local plain
        if #flat == 0 then
            plain = "Nothing gathered yet..."
        elseif #flat > MAX_ROWS then
            plain = "+" .. (#flat - MAX_ROWS) .. " more"
        end
        if plain then
            used = used + 1
            local row = AcquireRow(used)
            row:SetPlain(plain)
            row:Show()
        end
    end
    for i = used + 1, #frame.rows do
        frame.rows[i]:Hide()
    end

    frame:SetHeight(folded and HEADER_HEIGHT or ROWS_TOP + used * ROW_HEIGHT)
end

-- forget the prices worked out so far, so a changed price setting takes hold
function RunTracker:ResetPrices()
    for _, entry in pairs(self.tally) do entry.price = nil end
end

-- A still window with a few items, for the settings page. Fills holder from the top and
-- returns the height it used.
function RunTracker:Sample(holder)
    local picture = CreateFrame("Frame", nil, holder)
    local items = {
        { "TrackOre", "Refulgent Copper Ore", 7, 1, 1, 1 },
        { "TrackOre", "Umbral Tin Ore", 5, 0.18, 0.88, 0.35 },
        { "TrackHerb", "Tranquility Bloom", 4, 1, 1, 1 },
        { "TrackHerb", "Sanguithorn", 3, 0.18, 0.88, 0.35 },
    }
    local height = ROWS_TOP + #items * ROW_HEIGHT
    picture:SetSize(FRAME_WIDTH, height)
    picture:SetPoint("TOP", holder, "TOP", 0, -6)
    BuildHeader(picture):Set("4m 12s", 19)
    CloseText(picture, nil)
    for i, item in ipairs(items) do
        local row = BuildRow(picture)
        row:SetPoint("TOPLEFT", picture, "TOPLEFT", 0, -(ROWS_TOP + (i - 1) * ROW_HEIGHT))
        row:SetItem(addonTable.MenuArt.PATH .. item[1], item[2], item[3], item[4], item[5], item[6])
    end
    return height + 12
end

function RunTracker:ShowWindow()
    if not frame then BuildFrame() end
    frame:Show()
    self:Render()
end

-- Called by the Options checkbox: hide immediately when turned off; if turned on
-- mid-route, pop the window up right away.
function RunTracker:OnSettingChanged()
    if XalsXRDB and XalsXRDB.showHaulSummary == false then
        if frame then frame:Hide() end
    elseif self.active then
        self:ShowWindow()
    end
end

-- Backing "/xxr haul": show the window for the current run, or the last one that
-- hasn't been overwritten yet; otherwise say there's nothing.
function RunTracker:ShowHaulCommand()
    if self.active or next(self.tally) ~= nil then
        self:ShowWindow()
    else
        local letter = addonTable.LetterButton and addonTable.LetterButton.Supported and addonTable.LetterButton.Supported()
        print("|cff00ccffXal's XR:|r Nothing tracked yet - "
            .. (letter and "right-click the floating button and hit the bag" or "hit the Gather button") .. ", or start a route.")
    end
end

--------------------------------------------------------------------------------
-- Init
--------------------------------------------------------------------------------

function RunTracker:Init()
    local eventFrame = CreateFrame("Frame")
    eventFrame:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
    eventFrame:RegisterEvent("CHAT_MSG_LOOT")
    eventFrame:SetScript("OnEvent", function(_, event, ...)
        if event == "UNIT_SPELLCAST_SUCCEEDED" then
            local unit, _, spellID = ...
            if unit == "player" then
                RunTracker:OnGatherSucceeded(spellID)
            end
        elseif event == "CHAT_MSG_LOOT" then
            local msg = ...
            RunTracker:OnLoot(msg)
        end
    end)
end
