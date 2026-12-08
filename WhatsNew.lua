-- WhatsNew.lua
-- Xal's Xpedited Routes
--
-- Shows a "what's new" splash automatically the FIRST time a player logs in
-- after the addon has been updated to a new version - never during normal,
-- unchanged play. Compares the addon's real installed version (read from the
-- .toc at runtime) against the last version this player actually saw, and
-- only pops up when they differ.
--
-- CHANGELOG.md already gets written by hand before every release, in Dev,
-- before Jason ever commits/pushes anything - same moment, update WHATS_NEW
-- below (the "date" field and the intro/sections content) to match. It's
-- one more file touched during normal release prep, nothing extra for Jason
-- to remember or do - same as Routes Changelog.md / routes_changelog_dev.md
-- already get updated every release. A WoW addon can't read the external
-- CHANGELOG.md file live at runtime (Blizzard's addon sandbox has no file
-- access) - which is exactly why this gets written by hand at prep time
-- instead, not because it's some separate manual chore layered on top.
-- The version NUMBER shown on the splash does NOT need updating here - it's
-- read live from the real installed .toc version, same value used for the
-- update-check itself, so there's only ever one place that can go stale.
local addonName, addonTable = ...
addonTable.WhatsNew = {}
local W = addonTable.WhatsNew
local Brand = addonTable.BrandStyle

-- ── Update this block every release to match CHANGELOG.md ──────
-- (no "version" field here on purpose - see note above)
W.WHATS_NEW = {
    date = "December 8, 2026",
    intro = "",
    sections = {
        { heading = "New", items = {
            "A new look: settings window, floating button, Gather Tally, pop-ups and minimap button.",
            "Three silver arrows (Open arc, Needle, Ring) and four new map markers.",
            "Dungeon list (WoW: Forever): only what your level has reached, with Alliance and Horde tabs.",
            "Herb or ore tracking turns itself back on if it drops off, and a small card tells you (WoW: Forever).",
            "Places opens piles of cards that show how far the nearest one is, plus Nearest Vendor (WoW: Forever).",
            "Three new node glows: Wisps, Crystal shards and Aurora (WoW: Forever).",
        } },
        { heading = "Fixed", items = {
            "Our arrow stays up with TomTom sync or Shortest Path installed.",
            "A cancelled dungeon waypoint no longer comes back, and right-click removes the map pin.",
            "The dungeon list columns no longer overlap.",
        } },
    },
}
-- ── Version check ────────────────────────────────────────────
-- C_AddOns.GetAddOnMetadata is the current namespaced API (available on
-- Retail, MoP Classic, and Classic Era alike since Dragonflight); the bare
-- global is kept as a fallback only, same defensive pattern used elsewhere
-- in Jason's addons for other C_* namespaces.
local function GetInstalledVersion()
    local v
    if C_AddOns and C_AddOns.GetAddOnMetadata then
        v = C_AddOns.GetAddOnMetadata(addonName, "Version")
    elseif _G.GetAddOnMetadata then
        v = _G.GetAddOnMetadata(addonName, "Version")
    end
    -- The .toc's "@project-version@" token only gets replaced with a real
    -- number by the packager, which only runs on an actual tagged release.
    -- Testing straight from local files (no tag pushed) leaves it as this
    -- literal, unsubstituted text - show a friendly fallback instead of the
    -- broken-looking placeholder string.
    if v == "@project-version@" then
        return "dev"
    end
    return v
end

local FW = 500
local BANNER_H = 132
local NOTES_MAX = 360 -- longer notes scroll
local CARD_W = FW - 40

-- the notes themselves; returns how tall they came out
local function Notes(body, data, Art)
    local y = 4
    if data.intro and data.intro ~= "" then
        local intro = Art.Paragraph(body, data.intro, 13, "text", CARD_W)
        intro:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -(y + 8))
        y = y + math.ceil(intro:GetStringHeight()) + 12
    end
    for _, section in ipairs(data.sections or {}) do
        local name = Art.Raised(body, section.heading, 18)
        name:SetPoint("TOPLEFT", body, "TOPLEFT", -2, -(y + 8))
        local line = Art.Rule(body, 2)
        line:SetPoint("LEFT", name, "RIGHT", 8, 0)
        line:SetPoint("RIGHT", body, "RIGHT", 0, 0)
        y = y + 40
        local card, height = Art.Points(body, section.items or {}, CARD_W)
        card:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -y)
        y = y + height + 4
    end
    return y + 4
end

local function BuildFrame(installedVersion)
    local Art = addonTable.MenuArt
    local data = W.WHATS_NEW

    local f = CreateFrame("Frame", "XalsXRWhatsNewFrame", UIParent)
    f:SetSize(FW, 360) -- the real height is set once the notes are laid out
    -- a little off dead centre, so it doesn't sit on the character
    f:SetPoint("CENTER", UIParent, "CENTER", 180, 100)
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetClampedToScreen(true)
    Art.Slice(f, "Window", 12)

    -- the banner: the scene fading into the window, the bundle, the name and version
    local banner = Art.Picture(f, "Banner", nil, nil, "BORDER")
    banner:SetPoint("TOPLEFT", f, "TOPLEFT", 3, -3)
    banner:SetSize(FW - 6, BANNER_H)
    banner:SetTexCoord(0, 1, 0.3, 0.65)
    local fade = f:CreateTexture(nil, "BORDER", nil, 1)
    fade:SetColorTexture(1, 1, 1, 1)
    fade:SetPoint("BOTTOMLEFT", banner, "BOTTOMLEFT")
    fade:SetPoint("BOTTOMRIGHT", banner, "BOTTOMRIGHT")
    fade:SetHeight(72)
    local r, g, b = Art.RGB("window")
    fade:SetGradient("VERTICAL", CreateColor(r, g, b, 1), CreateColor(r, g, b, 0))

    local bundle = Art.Picture(f, "Bundle", 122, 122)
    bundle:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -8)
    local title = Art.Picture(f, "Title", 230, 230 * 158 / 1250)
    title:SetPoint("TOPLEFT", f, "TOPLEFT", 150, -30)
    local head = Art.Raised(f, "What's New", 32)
    head:SetPoint("TOPLEFT", title, "BOTTOMLEFT", -2, -2)
    local version = Art.Words(f, "Version " .. installedVersion
        .. (data.date and ("  \194\183  " .. data.date) or ""), 12, "blurb", true)
    version:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 4, -4)

    local discord = Brand.MakeDiscordLogoLink(f, 100)
    discord:SetPoint("TOPRIGHT", f, "TOPRIGHT", -14, -12)

    local line = Art.Picture(f, "HeaderLine")
    line:SetPoint("TOPLEFT", f, "TOPLEFT", 18, -(BANNER_H + 3))
    line:SetPoint("TOPRIGHT", f, "TOPRIGHT", -18, -(BANNER_H + 3))
    line:SetHeight(2)

    local scroll = CreateFrame("ScrollFrame", nil, f)
    scroll:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -(BANNER_H + 5))
    scroll:SetWidth(CARD_W)
    local body = CreateFrame("Frame", nil, scroll)
    body:SetSize(CARD_W, 10)
    scroll:SetScrollChild(body)
    local tall = Notes(body, data, Art)
    local shown = math.min(tall, NOTES_MAX)
    body:SetHeight(tall)
    scroll:SetHeight(shown)

    if tall > shown then
        local thumb = f:CreateTexture(nil, "OVERLAY")
        thumb:SetColorTexture(0.42, 0.43, 0.47, 1)
        thumb:SetSize(4, math.max(30, shown * shown / tall))
        local function Place(offset)
            thumb:ClearAllPoints()
            thumb:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 8,
                -(shown - thumb:GetHeight()) * offset / (tall - shown))
        end
        Place(0)
        scroll:EnableMouseWheel(true)
        scroll:SetScript("OnMouseWheel", function(self, delta)
            local offset = math.max(0, math.min(tall - shown, self:GetVerticalScroll() - delta * 40))
            self:SetVerticalScroll(offset)
            Place(offset)
        end)
    end

    -- A second button for a version where the player has something to go and do.
    local action = data.actionButton
    local row = CreateFrame("Frame", nil, f)
    row:SetHeight(32)
    row:SetPoint("BOTTOM", f, "BOTTOM", 0, 16)
    local close = Art.Button(row, "Got it", function() f:Hide() end)
    close:SetWidth(math.max(120, close:GetWidth()))
    close:SetPoint("RIGHT", row, "RIGHT")
    local width = close:GetWidth()
    if action then
        local go = Art.Button(row, action.label, function()
            f:Hide()
            if action.onClick then action.onClick() end
        end)
        go:SetPoint("LEFT", row, "LEFT")
        width = width + go:GetWidth() + 14
    end
    row:SetWidth(width)

    f:SetHeight(BANNER_H + 5 + shown + 60)
    return f
end

-- Call this from Engine's Init - checks the version and shows the splash
-- only when it's genuinely changed since this player last saw it.
function W:CheckAndShow()
    local installed = GetInstalledVersion()
    if not installed then return end -- metadata unavailable, don't error, just skip

    -- Uses the addon's account-wide DB - XalsXRDB - same table every other
    -- saved setting lives in, so no extra SavedVariables entry needs
    -- registering in the .toc.
    local db = _G["XalsXRDB"]
    if not db then return end

    if db.lastSeenVersion ~= installed then
        db.lastSeenVersion = installed
        -- pcall so a bad edit to WHATS_NEW (typo, missing field) can never
        -- break the rest of the addon's login - worst case, the splash just
        -- silently doesn't show that one time.
        local ok, frame = pcall(BuildFrame, installed)
        if ok and frame then frame:Show() end
    end
end
