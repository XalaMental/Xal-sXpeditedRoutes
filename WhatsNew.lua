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
    date = "November 27, 2026",
    intro = "",
    sections = {
        { heading = "New", items = {
            "New floating button (WoW: Forever): one letter, M, H or D. Left-click switches tracking; right-click pops out your routes and the Gather Tally. Pick Bordered or Free floating, and one of six effects, on the Floating Button page.",
            "New Places button (WoW: Forever): a tavern sign that opens a honeycomb to its right, so park it on the left of your screen. Adds stable masters and weapon masters; your learned professions have a gold border.",
            "Your whole route is drawn as a line on the minimap and world map. With Shortest Path Forever installed it also draws the walking path.",
            "Tracking (WoW: Forever): turn herb or ore tracking back on after a death, or let Dual switch between the two.",
            "A new raised look for the settings windows, with pill switches.",
        } },
        { heading = "Fixed", items = {
            "The floating button stays off the screen on a character with no gathering profession.",
            "The node glow only lights up what your character can gather (WoW: Forever).",
            "No more chat message each time you gather a node you already have.",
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
local MAX_FH = 560 -- clamp so an unusually long release note can't run off-screen

local function BuildFrame(installedVersion)
    local f = CreateFrame("Frame", "XalsXRWhatsNewFrame", UIParent)
    f:SetSize(FW, 360) -- placeholder height; set for real below once content is laid out
    -- Staggered off dead-center - see the "Default window position" rule
    -- in the shared brand-style memory.
    f:SetPoint("CENTER", UIParent, "CENTER", 180, 160)
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetClampedToScreen(true)

    -- Solid dark indigo instead of the swirl background image, orange
    -- border/titles instead of bronze-gold - same treatment as the
    -- standalone Settings window, confirmed 2026-09-02 ("I think it looks
    -- better than the green background").
    local WINDOW_BG = Brand.WINDOW_BG -- a skin color (the original look is #08070f)
    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(WINDOW_BG[1], WINDOW_BG[2], WINDOW_BG[3], 1)

    -- Outer window border, at the family-wide inset (1, flush against the
    -- true outer edge) - color defaults to Brand.DIVIDER_COLOR now (2026-09-20
    -- standard), no override needed.
    Brand.DrawBorder(f, 1)

    local data = W.WHATS_NEW
    -- Recolored to Brand.HEADER_COLOR (2026-09-20 family-wide standard for a
    -- window's main title) - was Brand.ACCENT_ORANGE.
    local mainTitle = Brand.Title(f, "What's New", 26, "TOP", f, "TOP", 0, -24)
    mainTitle:SetTextColor(Brand.HEADER_COLOR[1], Brand.HEADER_COLOR[2], Brand.HEADER_COLOR[3])

    -- "installedVersion" is the REAL live version (from CheckAndShow), not a
    -- hand-typed field - it always matches whatever actually got tagged.
    local verLine = Brand.FS(f, "Version " .. installedVersion .. (data.date and ("  ·  " .. data.date) or ""),
        Brand.BODY_FONT_PATH, 12, "", Brand.DESC_COLOR[1], Brand.DESC_COLOR[2], Brand.DESC_COLOR[3])
    verLine:SetPoint("TOP", f, "TOP", 0, -58)
    verLine:SetJustifyH("CENTER")

    -- The ONE header divider directly under the main title - uses
    -- DrawHeaderDivider (2026-09-20), not the muted Brand.DrawDivider.
    Brand.DrawHeaderDivider(f, 30, 78, FW - 60)

    -- Standing link, every splash regardless of that version's content -
    -- not part of the release notes themselves.
    local discordLink = Brand.MakeDiscordLink(f)
    discordLink:SetPoint("TOPRIGHT", f, "TOPRIGHT", -20, -20)

    local y = 92
    if data.intro and data.intro ~= "" then
        local intro = Brand.FS(f, data.intro, Brand.BODY_FONT_PATH, 13, "",
            Brand.BODY_COLOR[1], Brand.BODY_COLOR[2], Brand.BODY_COLOR[3])
        intro:SetPoint("TOPLEFT", f, "TOPLEFT", 30, -y)
        intro:SetWidth(FW - 60)
        intro:SetJustifyH("LEFT")
        intro:SetWordWrap(true)
        y = y + (intro:GetStringHeight() or 18) + 14
    end

    for _, section in ipairs(data.sections or {}) do
        -- Genuinely bold - Brand.TITLE_FONT_PATH (Cinzel Bold) with the
        -- same drop-shadow treatment as the "What's New" title itself, not
        -- a regular-weight font with an "OUTLINE" flag (that draws a
        -- stroke, it doesn't make a font bold). Called out directly
        -- 2026-08-17 - the previous version LOOKED like styled text, not an
        -- actual bold heading.
        local sectionTitle = Brand.Title(f, section.heading, 18, "TOPLEFT", f, "TOPLEFT", 30, -y)
        sectionTitle:SetTextColor(Brand.HEADER_COLOR[1], Brand.HEADER_COLOR[2], Brand.HEADER_COLOR[3])
        y = y + 26
        Brand.DrawDivider(f, 30, y, FW - 60)
        y = y + 18 -- the 3D divider is 10 tall

        for _, item in ipairs(section.items or {}) do
            local bullet = Brand.FS(f, "-  " .. item, Brand.BODY_FONT_PATH, 13, "",
                Brand.BODY_COLOR[1], Brand.BODY_COLOR[2], Brand.BODY_COLOR[3])
            bullet:SetPoint("TOPLEFT", f, "TOPLEFT", 36, -y)
            bullet:SetWidth(FW - 76)
            bullet:SetJustifyH("LEFT")
            bullet:SetWordWrap(true)
            y = y + (bullet:GetStringHeight() or 18) + 6
        end
        y = y + 10
    end

    -- Optional second button for a version that needs the player to actually
    -- do something, not just read about it (e.g. the TomTom-default change).
    -- Same splash for everyone, new installs included - it's harmless for a
    -- new player to see "open TomTom Settings" even though they were
    -- already auto-defaulted, the checkbox is just already checked.
    -- Simplified 2026-08-17 - was conditional on tomtomSyncEnabled, cut
    -- because it doesn't need to be.
    local action = data.actionButton

    if action then
        local actionBtn = Brand.MakeButton(f, action.label, 190, 28, function()
            f:Hide()
            if action.onClick then action.onClick() end
        end)
        actionBtn:SetPoint("BOTTOM", f, "BOTTOM", -100, 18)

        local closeBtn = Brand.MakeButton(f, "Got it", 110, 28, function()
            f:Hide()
        end)
        closeBtn:SetPoint("BOTTOM", f, "BOTTOM", 100, 18)
    else
        local closeBtn = Brand.MakeButton(f, "Got it", 110, 28, function()
            f:Hide()
        end)
        closeBtn:SetPoint("BOTTOM", f, "BOTTOM", 0, 18)
    end

    -- Size the frame to its ACTUAL content (y = how far the layout got, plus
    -- room for the close button + bottom padding) instead of a guessed fixed
    -- height - a longer release's content would otherwise clip or overlap
    -- the button. BOTTOM-anchored elements (the button, the border/background,
    -- both resize-safe) re-settle automatically once the frame's real size
    -- is set.
    f:SetHeight(math.min(y + 56, MAX_FH))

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
