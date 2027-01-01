-- SettingsPanel.lua
-- Xal's Xpedited Routes - the settings window.
--
-- A raised title with a search box, a sidebar of pages with their own icons, and a window
-- as tall as the open page (scrolling past what fits on screen). Each page is a list of
-- sections, and each section a list of items: switches, sliders, buttons and picture
-- tiles. The window is the main way in (/xxr options and the minimap button); the game's
-- AddOns list has an entry that opens it.
local addonName, addonTable = ...
local SettingsPanel = addonTable.SettingsPanel
local Brand = addonTable.BrandStyle
local Art = addonTable.MenuArt

local PANEL_NAME = "Xal's Xpedited Routes"
local WINDOW_NAME = "XalsXRStandaloneOptions"

local TOP_H, SIDE_W, PAGE_W = 92, 196, 584
local WIN_W, MIN_H = SIDE_W + PAGE_W + 3, 652
local CARD_W = PAGE_W - 32
local ITEM_W = CARD_W - 12

local FLOAT = "Interface\\AddOns\\" .. addonName .. "\\Textures\\Float\\"
local PLACE_ICON = "Interface\\AddOns\\" .. addonName .. "\\Textures\\Places\\Icon_"

-- how wide each page-name picture was painted (96 tall)
local HEADS = {
    General = 454, Floating = 480, Waypoint = 516, MapMarkers = 692,
    GatherTally = 687, NodeHighlight = 768, Database = 482, Integrations = 669,
}

local window, scroll, thumb
local tabs, pages = {}, {}
local active = "Home"

local function DB()
    return XalsXRDB
end

--------------------------------------------------------------------------------
-- What is on each page
--------------------------------------------------------------------------------
local function Switch(label, desc, get, set, icon)
    return { kind = "switch", label = label, desc = desc, get = get, set = set, icon = icon }
end

local function Slide(label, low, high, step, unit, desc, get, set)
    return { kind = "slider", label = label, low = low, high = high, step = step, unit = unit, desc = desc, get = get, set = set }
end

local function Buttons(...)
    return { kind = "buttons", list = { ... } }
end

local function Note(text)
    return { kind = "note", text = text }
end

local function Pick(spec)
    spec.kind = "pick"
    return spec
end

-- a saved switch that starts on / starts off
local function OnByDefault(key, after)
    return function() return DB()[key] ~= false end, function(on)
        DB()[key] = on
        if after then after(on) end
    end
end

local function OffByDefault(key, after)
    return function() return DB()[key] and true or false end, function(on)
        DB()[key] = on
        if after then after(on) end
    end
end

local function Number(key, default, after)
    return function() return DB()[key] or default end, function(v)
        DB()[key] = v
        if after then after() end
    end
end

-- stored as a fraction, shown as a percentage
local function Percent(key, after)
    return function() return math.floor((DB()[key] or 1) * 100 + 0.5) end, function(v)
        DB()[key] = v / 100
        if after then after() end
    end
end

local function Pins()
    if addonTable.Markers.UpdatePins then addonTable.Markers:UpdatePins() end
end

local function Floating()
    return addonTable.QuickButton
end

local function PlacesOn()
    return addonTable.Places and addonTable.Places.supported
end

local function Tracker(method)
    local tracker = addonTable.RunTracker
    if tracker and tracker[method] then tracker[method](tracker) end
end

-- the walking-route switch, shown on two pages
local function WalkingRoute(label, desc)
    local router = addonTable.ShortestRoute
    return Switch(label, desc,
        function() return router:IsEnabled() end,
        function(on) router:SetEnabled(on) end)
end

local function GeneralPage()
    local sections = {}
    local tracking = addonTable.TrackingRestore
    if tracking and tracking.supported then
        local icons = { last = "TrackLast", herb = "TrackHerb", ore = "TrackOre" }
        local names = {}
        for i, key in ipairs(tracking.CHOICES) do names[i] = { key, tracking.LABELS[key] } end
        sections[#sections + 1] = { "Gathering tracking", {
            Switch("Keep herb or ore tracking turned on",
                "Turns your tracking back on whenever it drops off. Switch this off first if you want tracking off on purpose.",
                function() return tracking:IsEnabled() end,
                function(on) tracking:SetEnabled(on) end),
            Pick({ style = "track", cols = 3, height = 92, options = names,
                get = function() return tracking:GetChoice() end,
                set = function(key) tracking:SetChoice(key) end,
                draw = function(picture, key)
                    Art.Picture(picture, icons[key], 84, 84):SetPoint("CENTER")
                end }),
            Switch("Dual: switch between Find Herbs and Find Minerals",
                "For a character with both. It waits while you are in combat, casting, looting or flying.",
                function() return tracking:IsDual() end,
                function(on) tracking:SetDual(on) end),
            Slide("Seconds between switches", tracking.MIN_SECONDS, tracking.MAX_SECONDS, 1, " sec", nil,
                function() return tracking:GetSeconds() end,
                function(v) tracking:SetSeconds(v) end),
        } }
    end

    sections[#sections + 1] = { "Auto-advance", {
        Slide("Auto-advance distance", 10, 150, 5, " yd",
            "How close you need to be to a node before the compass moves to the next one.",
            Number("autoAdvanceDistance", 50)),
    } }
    sections[#sections + 1] = { "Minimap button", {
        Switch("Show the minimap button", "Left-click opens these settings, right-click opens the Gather Tally.",
            function() return not (DB().minimap and DB().minimap.hide) end,
            function(on) addonTable.MinimapButton:SetShown(on) end),
    } }
    if addonTable.Helpers.IsRetail() then
        sections[#sections + 1] = { "Lumberjacking", {
            Switch("Enable Lumberjacking gathering", "Retail only. Turn this off to hide lumber nodes, pins and the lumber icon.",
                OnByDefault("lumberEnabled", function()
                    Pins()
                    if Floating().Refresh then Floating():Refresh() end
                end)),
        } }
    end
    sections[#sections + 1] = { "Keybinds", {
        Note("Set these in the game's Options, Key Bindings, under Xal's Xpedited Routes: Start or Update Route, Stop Route, and Skip Current Node."),
    } }
    return sections
end

local function AskFloatingDefaults()
    Art.Popup("XalsXRResetPopup", {
        title = "Reset button?",
        text = "Reset the Floating Button panel to its defaults (shown, 100% scale)?",
        buttons = {
            { "Reset", function()
                DB().showHelperButton = nil
                DB().helperButtonScale = nil
                DB().routeEffect = nil
                Floating():Show()
                if Floating().ApplyScale then Floating():ApplyScale() end
                SettingsPanel:Refresh()
            end },
            { "Cancel" },
        },
    })
end

local function FloatingPage()
    local sections = {}
    local letters = addonTable.LetterButton
    local effects = addonTable.RouteEffects
    local lettered = letters and letters.Supported and letters.Supported()

    local helper = {
        Switch("Show the floating helper button",
            "Left-click to switch tracking. Right-click for your routes and the Gather Tally. Drag it to move it.",
            OnByDefault("showHelperButton", function(on)
                if on then Floating():Show() else Floating():Hide() end
            end)),
        Buttons({ "Reset button position", function() Floating():ResetPosition() end },
            { "Defaults", function() AskFloatingDefaults() end }),
    }
    if lettered then
        helper[#helper + 1] = Note("The button shows what you are tracking. Left-click to switch.")
        helper[#helper + 1] = Pick({ style = "show", cols = 3, height = 92,
            options = { { "M", "Mining" }, { "H", "Herbs" }, { "D", "Dual" } },
            draw = function(picture, key)
                Art.Picture(picture, FLOAT .. "Letter" .. key, 80, 80):SetPoint("CENTER")
            end })
    end
    sections[#sections + 1] = { "Floating helper", helper }

    if lettered and effects then
        local names = {}
        for i, key in ipairs(effects.ORDER) do names[i] = { key, effects.LABELS[key] } end
        sections[#sections + 1] = { "Route running effect", {
            Note("Plays around the button while a route is running."),
            Pick({ cols = 3, height = 112, options = names,
                get = function() return effects.Get() end,
                set = function(key) DB().routeEffect = key end,
                draw = function(picture, key)
                    local preview = effects:Create(picture, 76, 0, 0)
                    picture:SetScript("OnUpdate", function()
                        preview:Draw(letters:State(), key, GetTime())
                    end)
                end }),
        } }
    end

    sections[#sections + 1] = { "Size and fading", {
        Slide("Scale", 50, 200, 5, "%", nil, Percent("helperButtonScale", function()
            if Floating().ApplyScale then Floating():ApplyScale() end
        end)),
        Switch("Fade the button when you're not near it", "The button stays fully visible unless this is on.",
            OffByDefault("helperButtonFadeWhenIdle", function()
                if Floating().ApplyFadeSetting then Floating():ApplyFadeSetting() end
            end)),
    } }

    if PlacesOn() then
        local places, compass = addonTable.Places, addonTable.PlacesArrow
        local items = {
            Note("A tavern sign of its own. Click it and piles of cards open to its right; click a card and your arrow points to the nearest one."),
            Switch("Show the Places button", "Drag it anywhere to move it.",
                function() return places:ButtonShown() end,
                function(on) places:SetButtonShown(on) end),
            Buttons({ "Reset Places position", function() places:ResetButtonPosition() end }),
        }
        if compass then
            items[#items + 1] = Switch("Places compass",
                "An arrow circles the Routes map to point the way, and the walk is drawn on your maps. Right-click it to cancel.",
                function() return compass:IsEnabled() end,
                function(on) compass:SetEnabled(on) end)
            items[#items + 1] = Pick({ cols = 2, height = 44, options = { { "line", "Line" }, { "dots", "Dots" } },
                get = function() return compass:GetPathStyle() end,
                set = function(key) compass:SetPathStyle(key) end,
                draw = function(picture, key) compass:PreviewPath(picture, key) end })
        end
        sections[#sections + 1] = { "Places button", items }

        local cards = {}
        local icons = { vendor = "vendors", pet = "petmaster" }
        for _, category in ipairs(places.CATEGORIES) do
            local key = category.key
            cards[#cards + 1] = Switch(category.label, nil,
                function() return places:IsEnabled(key) end,
                function(on) places:SetEnabled(key, on) end,
                PLACE_ICON .. (icons[key] or key))
        end
        sections[#sections + 1] = { "Show in the cards", cards }
    end
    return sections
end

local function SoundSection(title, event, label, desc)
    local sounds = addonTable.Sounds
    local names = {}
    for i, key in ipairs(sounds.KEYS) do names[i] = { key, sounds.LABELS[key] } end
    return { title, {
        Switch(label, desc,
            function() return sounds:IsEnabled(event) end,
            function(on) sounds:SetEnabled(event, on) end),
        Pick({ style = "sound", cols = 2, options = names,
            get = function() return sounds:GetKey(event) end,
            set = function(key)
                sounds:SetKey(event, key)
                sounds:Preview(key)
            end }),
    } }
end

local function WaypointPage()
    local beacon, compass = addonTable.Beacon, addonTable.FamilyCompass
    local arrows = {}
    for i, look in ipairs(compass.LOOKS) do arrows[i] = { look.key, look.name } end

    local sections = {
        { "Arrow style", {
            Pick({ cols = 3, height = 112, options = arrows,
                get = function() return beacon:ArrowLook() end,
                set = function(key)
                    DB().compassArrowStyle = key
                    beacon:ApplyArrowStyle()
                end,
                draw = function(picture, key)
                    local view = compass.New(picture, compass.ROUTE_CENTER, false)
                    view:Layout(0.8)
                    view:SetLook(key)
                end }),
        } },
        { "Arrow", {
            Switch("Color the arrow by progress", "Green while you are closing in, red when you are moving away.",
                OnByDefault("arrowProgressColor")),
            Slide("Arrow scale", 50, 150, 5, "%", nil,
                Percent("arrowScale", function() beacon:ApplyArrowStyle() end)),
            Slide("Text size", 100, 250, 10, "%", "The distance and node name under the arrow.",
                Percent("arrowTextScale", function() beacon:ApplyTextScale() end)),
        } },
        { "Route line", {
            Switch("Show the whole route as a line",
                "On your minimap and world map, from you through every stop still ahead.",
                OnByDefault("showTrailLine")),
            WalkingRoute("Walking route",
                "Our arrow and route line go round hills and walls. Uses Xal's Bearings, or PathLab or Shortest Path Forever if Bearings isn't installed."),
        } },
    }

    if addonTable.Sounds then
        if WOW_PROJECT_CAMELOT ~= nil and WOW_PROJECT_ID == WOW_PROJECT_CAMELOT then
            sections[#sections + 1] = SoundSection("Arrival sound", "arrive", "Play a sound when you get to a node",
                "Needs Node Highlight turned on. Click a sound to hear it.")
        end
        sections[#sections + 1] = SoundSection("New node sound", "newnode", "Play a sound when a new node is saved",
            "Only for a node added to your database for the first time.")
        sections[#sections + 1] = SoundSection("Route finished sound", "finish", "Play a sound when you finish a route",
            "When you reach the last stop or skip it.")
    end
    return sections
end

local function MarkersPage()
    local renderer = addonTable.MarkerRenderer
    local styles = {}
    for i, key in ipairs(renderer.PIN_STYLES) do styles[i] = { key, renderer.PIN_STYLE_LABELS[key] } end

    return {
        { "Show markers", {
            Switch("Show markers on the minimap", "Your nodes are still recorded and routes still work when this is off.",
                OnByDefault("showMinimapMarkers", Pins)),
            Switch("Show markers on the world map", "Every saved node on the world map.",
                OnByDefault("showWorldMapMarkers", Pins)),
        } },
        { "Marker style", {
            Note("Every style keeps its middle open, so the game's own node dot shows through."),
            Pick({ cols = 3, height = 62, options = styles,
                get = function() return DB().pinStyle or "hollowx" end,
                set = function(key)
                    DB().pinStyle = key
                    Pins()
                end,
                draw = function(picture, key)
                    local pin = CreateFrame("Frame", nil, picture)
                    pin:SetSize(34, 34)
                    pin:SetPoint("CENTER")
                    renderer.EnsureParts(pin)
                    renderer.SetAppearance(pin, "mine", false, 34, key, 1)
                end }),
        } },
        { "Appearance", {
            Slide("Marker size", 8, 28, 2, "px", "Your current target is drawn about 40% larger.",
                Number("pinSize", 14, Pins)),
            Slide("Marker opacity", 30, 100, 5, "%", nil, Percent("pinAlpha", Pins)),
            Switch("Show a colored glow behind markers", "Green for herbs, red for ore.", OnByDefault("showGlow", Pins)),
        } },
        { "Distances", {
            Slide("Dim markers within", 5, 500, 5, " yd", "Close to a node its marker dims. Minimap only.",
                Number("proximityDistanceYards", 15)),
            Slide("Grouping distance", 50, 500, 10, " yd", "Nodes this close together become one stop, so routes flow.",
                Number("groupingDistanceYards", 240)),
        } },
    }
end

local function TallyPage()
    local sections = {}
    local tracker = addonTable.RunTracker
    if tracker and tracker.Sample then
        sections[#sections + 1] = { "The window", {
            { kind = "custom", words = "", build = function(holder) return tracker:Sample(holder) end },
        } }
    end
    sections[#sections + 1] = { "Window", {
        Note("Right-click the floating button and hit the bag, or type /xxr haul."),
        Switch("Show the live Gather Tally window during a route",
            "It stays open after the route ends. Close it with its X.",
            OnByDefault("showHaulSummary", function() Tracker("OnSettingChanged") end)),
    } }
    sections[#sections + 1] = { "Timers", {
        Switch("Gather timer", "Times the sessions you open from the bag.",
            OffByDefault("haulGatherTimer", function() Tracker("Render") end)),
        Switch("Route timer", "Times how long a route has run.",
            OffByDefault("haulRouteTimer", function() Tracker("Render") end)),
        Switch("Gold per hour", "Shows what your haul sells to a vendor for, and how much that is an hour.",
            OnByDefault("haulGoldPerHour", function() Tracker("Render") end)),
        Switch("Use Trade Skill Master prices", "If Trade Skill Master is installed, values the haul at its auction market price instead of the vendor price.",
            OnByDefault("haulUseTSM", function() Tracker("ResetPrices") Tracker("Render") end)),
        Switch("Item goals", "Right-click an item on the Gather Tally to set how many you want. The tally shows your progress and tells you when you get there.",
            OnByDefault("haulItemGoals", function() Tracker("Render") end)),
    } }
    sections[#sections + 1] = { "Dungeon Nav (Xperimental)", {
        Switch("Show a dungeon waypoint button", "Click it to pick a dungeon and drop a waypoint at its entrance.",
            OffByDefault("dungeonButtonEnabled", function()
                if Floating().Refresh then Floating():Refresh() end
            end)),
        Buttons({ "Reset dungeon button position", function() Floating():ResetDungeonPosition() end }),
    } }
    return sections
end

local function HighlightPage()
    local highlight = addonTable.NodeHighlight
    local looks = {}
    for i, key in ipairs(highlight.STYLES) do looks[i] = { key, highlight.STYLE_LABELS[key] } end
    local kinds = {}
    for i, key in ipairs(highlight.KINDS) do kinds[i] = { key, highlight.KIND_LABELS[key] } end
    local previews = {} -- the look pictures, recoloured to the kind being edited
    local editing = "herb" -- which kind the Look and Colour pickers below are changing

    local function Swatch(picture, r, g, b)
        local fill = picture:CreateTexture(nil, "ARTWORK")
        fill:SetPoint("TOPLEFT", picture, "TOPLEFT", 6, -4)
        fill:SetPoint("BOTTOMRIGHT", picture, "BOTTOMRIGHT", -6, 4)
        fill:SetColorTexture(r, g, b, 0.9)
    end

    return {
        { "Highlight", {
            Switch("Highlight herbs and ore",
                "Only what this character can gather. Game settings are put back when you turn it off.",
                function() return DB().nodeHighlightEnabled and true or false end,
                function(on) highlight:SetEnabled(on) end),
            Switch("Highlight skinning", "Skinnable animals, if this character has Skinning.",
                OnByDefault("nodeHighlightHide")),
            Switch("Highlight corpses with loot", "Dead animals with loot on them. Blue until they can be skinned, then the skinning colour.",
                OnByDefault("nodeHighlightCorpse")),            Switch("Highlight quest objects", "Objects tied to one of your active quests.",
                OnByDefault("nodeHighlightQuest")),
            Switch("Highlight chests and containers", "Chests, crates and barrels.",
                OnByDefault("nodeHighlightChest")),
            Switch("Fade nameplates on corpses", "Hides the nameplate over a dead creature so only the glow shows. Works with Platynator and the default nameplates.",
                OnByDefault("nodeHighlightFadeDead", function() highlight:SyncCorpseFade() end)),
        } },
        { "Look", {
            Note("Pick the kind of node, then the look it gets. Quest objects use the chest settings."),
            Pick({ cols = 4, height = 22, options = kinds, all = true,
                get = function() return editing end,
                set = function(key) editing = key end,
                draw = function(picture, key)
                    local c = highlight:ColorFor(key)
                    Swatch(picture, c[1], c[2], c[3])
                end }),
            Pick({ cols = 3, height = 118, options = looks,
                get = function()
                    for _, picture in ipairs(previews) do highlight:Recolor(picture, editing) end
                    return highlight:GetStyle(editing)
                end,
                set = function(key) highlight:SetStyle(editing, key) end,
                draw = function(picture, key)
                    previews[#previews + 1] = highlight:Preview(picture, key, 54, 22, editing)
                end }),
        } },
        { "Strength and size", {
            Slide("Intensity", 10, 100, 5, "%",
                "How bright the glow is. Lower it if it is too much.",
                Percent("nodeHighlightIntensity")),
            Slide("Size", 50, 150, 5, "%",
                "How big the glow is around the node.",
                Percent("nodeHighlightScale")),
            Slide("Glow lasts", 0, 30, 1, " s",
                "How long it stays on a node before fading. 0 keeps it while the node is picked.",
                Number("nodeHighlightStaySeconds", 0)),
        } },
        { "Range", {
            Slide("Highlight range", highlight.MIN_RANGE, highlight.MAX_RANGE, 1, " yd",
                "The game stops picking nodes at about 15 yards.",
                function() return highlight:GetRange() end,
                function(v)
                    DB().nodeHighlightRange = v
                    highlight:Apply()
                end),
        } },
    }
end
-- saved nodes: ore veins, herbs, and how many zones hold any
local function CountNodes()
    local ore, herbs, zones = 0, 0, 0
    for mapID, nodes in pairs(DB() or {}) do
        if type(mapID) == "number" and type(nodes) == "table" and #nodes > 0 then
            zones = zones + 1
            for _, node in ipairs(nodes) do
                if node.type == "mine" then
                    ore = ore + 1
                elseif node.type == "herb" then
                    herbs = herbs + 1
                end
            end
        end
    end
    return ore, herbs, zones
end

local function Stats(holder)
    local boxes = {}
    local wide = (ITEM_W - 16 - 20) / 3
    for i, name in ipairs({ "ore veins", "herbs", "zones" }) do
        local box = CreateFrame("Frame", nil, holder)
        box:SetSize(wide, 70)
        box:SetPoint("TOPLEFT", holder, "TOPLEFT", 8 + (i - 1) * (wide + 10), -6)
        Art.Slice(box, "Field", 8)
        local count = Art.Serif(box, "", 24)
        count:SetPoint("TOP", box, "TOP", 0, -12)
        local label = Art.Serif(box, name, 12, "desc")
        label:SetPoint("TOP", count, "BOTTOM", 0, -6)
        boxes[i] = count
    end
    local function Refresh()
        local ore, herbs, zones = CountNodes()
        boxes[1]:SetText(ore)
        boxes[2]:SetText(herbs)
        boxes[3]:SetText(zones)
    end
    Refresh()
    return 82, Refresh
end

local function DatabasePage()
    local sections = {
        { "Your nodes", {
            { kind = "custom", words = "ore veins herbs zones saved", build = Stats },
        } },
        { "Duplicates", {
            Slide("Duplicate detection distance", 5, 50, 5, " yd",
                "How close two saved nodes need to be to count as the same one.",
                Number("duplicateDistanceYards", 5)),
            Buttons({ "Cleanup duplicates", function()
                local removed = addonTable.NodeLogger.RemoveDuplicates()
                print("|cff00ccffXal's XR:|r Cleanup complete. Removed |cffff9900" .. removed .. "|r duplicates.")
                Pins()
                SettingsPanel:Refresh()
            end }),
        } },
        { "Node freshness", {
            Slide("Freshness window", 0, 60, 5, " min",
                "Skips nodes you gathered more recently than this. 0 turns it off.",
                Number("freshnessMinutes", addonTable.Helpers.DEFAULT_FRESHNESS_MINUTES)),
        } },
    }
    if addonTable.Sync and addonTable.Sync.SetEnabled then
        sections[#sections + 1] = { "Sharing", {
            Switch("Share nodes with other players",
                "Only nodes you gathered yourself are sent; strangers' nodes need several reports before they are added.",
                function() return DB().shareEnabled and true or false end,
                function(on) addonTable.Sync:SetEnabled(on) end),
        } }
    end
    return sections
end

local function IntegrationsPage()
    local router = {
        WalkingRoute("Draw the walking route",
            "Our arrow and route line go round hills and walls. Uses Xal's Bearings, or PathLab or Shortest Path Forever if Bearings isn't installed."),
    }
    local sections = {}
    local spots = addonTable.BadSpots
    if spots and spots.supported then
        sections[#sections + 1] = { "Bad spots", {
            Switch("Share what you find",
                "Ground you can't walk on is saved and routes go around it. Turn this on to quietly pass those spots to other players too, so everyone's routes get better.",
                function() return spots:IsSharing() end,
                function(on) spots:SetSharing(on) end),
        } }
    end
    sections[#sections + 1] = { "Walking route", router }
    sections[#sections + 1] = { "TomTom", {
        Switch("Sync TomTom's arrow to your route", "Does nothing if TomTom isn't installed.",
            OffByDefault("tomtomSyncEnabled", function(on)
                local bridge = addonTable.TomTomBridge
                if on then
                    if bridge.ShowIntegrationTip then bridge:ShowIntegrationTip() end
                elseif bridge.ClearWaypoints then
                    bridge:ClearWaypoints()
                end
            end)),
    } }
    return sections
end

local PAGES = {
    { name = "Home", icon = "IconHome" },
    { name = "General", icon = "IconGeneral", sections = GeneralPage },
    { name = "Floating", icon = "IconFloating", sections = FloatingPage },
    { name = "Waypoint", icon = "IconWaypoint", sections = WaypointPage },
    { name = "Map Markers", icon = "IconMarkers", sections = MarkersPage },
    { name = "Gather Tally", icon = "IconTally", sections = TallyPage },
    { name = "Node Highlight", icon = "IconHighlight", sections = HighlightPage,
        shown = function() return addonTable.NodeHighlight and addonTable.NodeHighlight.supported end },
    { name = "Database", icon = "IconDatabase", sections = DatabasePage },
    { name = "Integrations", icon = "IconIntegrations", sections = IntegrationsPage },
}

local function PageSpec(name)
    for _, spec in ipairs(PAGES) do
        if spec.name == name and (not spec.shown or spec.shown()) then return spec end
    end
end

--------------------------------------------------------------------------------
-- Building a page. Things go one under another; rows and the page itself are sized
-- from where their last line really ends, once drawn.
--------------------------------------------------------------------------------
local function Under(page, element, x, gap)
    element:SetPoint("TOPLEFT", page.last, "BOTTOMLEFT", x - page.lastX, -gap)
    page.last, page.lastX = element, x
end

local function ItemFrame(page, kind)
    local frame = CreateFrame(kind or "Frame", nil, page.frame)
    frame:SetFrameLevel(page.frame:GetFrameLevel() + 4)
    frame:SetWidth(ITEM_W)
    frame:SetHeight(30)
    return frame
end

local function Hover(row)
    local back = Art.Fill(row, "white", "BACKGROUND", 1, 0.045)
    back:SetAllPoints()
    back:Hide()
    row:SetScript("OnEnter", function() back:Show() end)
    row:SetScript("OnLeave", function() back:Hide() end)
end

-- a height that follows the wrapped text under it
local function SizeTo(page, frame, height)
    page.sizers[#page.sizers + 1] = function() frame:SetHeight(height()) end
    frame:SetHeight(height())
end

local BUILD = {}

function BUILD.switch(page, item)
    local row = ItemFrame(page, "Button")
    Hover(row)
    local switch = Art.Switch(row)
    switch:SetPoint("TOPLEFT", row, "TOPLEFT", 10, -8)

    local x = 73
    if item.icon then
        Art.Picture(row, item.icon, 32, 32):SetPoint("TOPLEFT", row, "TOPLEFT", 73, -4)
        x = 116
    end
    local label = Art.Serif(row, item.label, 14)
    label:SetPoint("TOPLEFT", row, "TOPLEFT", x, -13)

    if item.desc then
        local desc = Art.Paragraph(row, item.desc, 12, "desc", ITEM_W - x - 14)
        desc:SetPoint("TOPLEFT", row, "TOPLEFT", x, -33)
        SizeTo(page, row, function() return 33 + desc:GetStringHeight() + 9 end)
    else
        row:SetHeight(40)
    end

    local function Refresh() switch:SetOn(item.get()) end
    row:SetScript("OnClick", function()
        item.set(not item.get())
        Refresh()
    end)
    page.refreshers[#page.refreshers + 1] = Refresh
    return row
end

function BUILD.slider(page, item)
    local frame = ItemFrame(page)
    local label = Art.Serif(frame, item.label, 14)
    label:SetPoint("TOPLEFT", frame, "TOPLEFT", 10, -9)
    local value = Art.Serif(frame, "", 14, "value")
    value:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -10, -9)

    local slider = Art.Slider(frame, ITEM_W - 20, item.low, item.high, item.step)
    slider:SetPoint("TOPLEFT", frame, "TOPLEFT", 10, -30)

    local function Show(v) value:SetText(v .. item.unit) end
    local function Refresh()
        local v = item.get()
        slider.filling = true
        slider:SetValue(v)
        slider.filling = false
        Show(v)
    end
    slider:SetScript("OnValueChanged", function(self, v)
        if self.filling then return end
        v = item.low + math.floor((v - item.low) / item.step + 0.5) * item.step
        Show(v)
        if v ~= item.get() then item.set(v) end
    end)
    page.refreshers[#page.refreshers + 1] = Refresh

    if item.desc then
        local desc = Art.Paragraph(frame, item.desc, 12, "desc", ITEM_W - 20)
        desc:SetPoint("TOPLEFT", frame, "TOPLEFT", 10, -56)
        SizeTo(page, frame, function() return 56 + desc:GetStringHeight() + 8 end)
    else
        frame:SetHeight(58)
    end
    return frame
end

function BUILD.buttons(page, item)
    local frame = ItemFrame(page)
    local x = 10
    for _, spec in ipairs(item.list) do
        local button = Art.Button(frame, spec[1], spec[2])
        button:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -6)
        x = x + button:GetWidth() + 10
    end
    frame:SetHeight(44)
    return frame
end

function BUILD.note(page, item)
    local frame = ItemFrame(page)
    local text = Art.Paragraph(frame, item.text, 12, "desc", ITEM_W - 20)
    text:SetPoint("TOPLEFT", frame, "TOPLEFT", 10, -6)
    SizeTo(page, frame, function() return 6 + text:GetStringHeight() + 6 end)
    return frame
end

-- One tile of a picture picker. "sound" is a name with a play mark, "track" a bare icon
-- that lights up, "show" a plain picture that is not for picking.
local function Tile(frame, item, option, width, height)
    local key, name = option[1], option[2]
    local tile = CreateFrame(item.get and "Button" or "Frame", nil, frame)
    tile:SetSize(width, height)
    local bare = item.style == "track"
    local back = not bare and Art.Slice(tile, "Tile", 10)

    local label = Art.Serif(tile, name, 12.5, "tab")
    local picture, play
    if item.style == "sound" then
        play = Art.Picture(tile, "Play", 11, 11)
        play:SetPoint("LEFT", tile, "LEFT", 12, 0)
        label:SetPoint("LEFT", tile, "LEFT", 32, 0)
    else
        label:SetPoint("BOTTOM", tile, "BOTTOM", 0, 8)
        picture = CreateFrame("Frame", nil, tile)
        picture:SetPoint("TOPLEFT", tile, "TOPLEFT", 3, -3)
        picture:SetSize(width - 6, item.height)
        picture:SetClipsChildren(true)
        item.draw(picture, key)
    end

    if item.get then
        local shine = tile:CreateTexture(nil, "HIGHLIGHT")
        shine:SetPoint("TOPLEFT", tile, "TOPLEFT", 4, -4)
        shine:SetPoint("BOTTOMRIGHT", tile, "BOTTOMRIGHT", -4, 4)
        shine:SetColorTexture(1, 1, 1, 0.05)
    end

    function tile:Mark(selected)
        if back then back:SetFile(selected and "TileOn" or "Tile") end
        label:SetTextColor(Art.RGB(selected and (bare and "value" or "white") or "tab"))
        if play then play:SetVertexColor(Art.RGB(selected and "value" or "desc")) end
        if bare then
            for _, region in ipairs({ picture:GetRegions() }) do
                region:SetDesaturated(not selected)
                region:SetAlpha(selected and 1 or 0.65)
            end
        end
    end
    tile.key = key
    return tile
end

function BUILD.pick(page, item)
    local frame = ItemFrame(page)
    local width = (ITEM_W - 16 - (item.cols - 1) * 9) / item.cols
    local height = item.style == "sound" and 34 or item.height + 30
    local tiles = {}
    local function Mark()
        local picked = item.get and item.get()
        for _, tile in ipairs(tiles) do tile:Mark(item.get ~= nil and tile.key == picked) end
    end
    for i, option in ipairs(item.options) do
        local tile = Tile(frame, item, option, width, height)
        local col, row = (i - 1) % item.cols, math.floor((i - 1) / item.cols)
        tile:SetPoint("TOPLEFT", frame, "TOPLEFT", 8 + col * (width + 9), -6 - row * (height + 9))
        if item.get then
            tile:SetScript("OnClick", function()
                item.set(option[1])
                Mark()
                if item.all then -- other controls on the page follow this pick
                    for _, refresh in ipairs(page.refreshers) do refresh() end
                end
            end)
        end
        tiles[i] = tile
    end
    local rows = math.ceil(#item.options / item.cols)
    frame:SetHeight(6 + rows * (height + 9))
    page.refreshers[#page.refreshers + 1] = Mark
    return frame
end

function BUILD.custom(page, item)
    local frame = ItemFrame(page)
    local height, refresh = item.build(frame)
    frame:SetHeight(height)
    if refresh then page.refreshers[#page.refreshers + 1] = refresh end
    return frame
end

local function HomePage(page)
    local banner = Art.Picture(page.frame, "Banner", PAGE_W, 440, "BACKGROUND")
    banner:SetPoint("TOPLEFT", page.frame, "TOPLEFT", 0, 0)
    local bundle = Art.Picture(page.frame, "Bundle", 350, 350)
    bundle:SetPoint("TOP", banner, "TOP", 0, -22)
    local tagline = Art.Picture(page.frame, "Tagline", 540, 540 * 117 / 1250, "OVERLAY")
    tagline:SetPoint("BOTTOM", banner, "BOTTOM", 0, 12)

    local blurb = Art.Paragraph(page.frame,
        "Pick what you are gathering and Routes plans the loop for you, then points the way from one node to the next.",
        15, "blurb", PAGE_W - 96)
    blurb:SetJustifyH("CENTER")
    blurb:SetPoint("TOP", banner, "BOTTOM", 0, -14)
    page.last, page.lastX = blurb, 48
end

local function SectionPage(page, spec)
    local key = spec.name:gsub(" ", "")
    local strip = Art.Picture(page.frame, "Strip" .. key, PAGE_W, 118, "BACKGROUND")
    strip:SetPoint("TOPLEFT", page.frame, "TOPLEFT", 0, 0)
    local icon = Art.Picture(page.frame, spec.icon, 96, 96, "ARTWORK")
    icon:SetPoint("TOPLEFT", page.frame, "TOPLEFT", 14, -10)
    local head = Art.Picture(page.frame, "Head" .. key, HEADS[key] * 50 / 96, 50, "OVERLAY")
    head:SetPoint("TOPLEFT", page.frame, "TOPLEFT", 118, -34)
    page.last, page.lastX = strip, 0

    for s, section in ipairs(spec.sections()) do
        local title = Art.Raised(page.frame, section[1], 17)
        Under(page, title, 16, s == 1 and 4 or 24)
        local rule = Art.Rule(page.frame)
        rule:SetPoint("LEFT", title, "RIGHT", 8, 0)
        rule:SetPoint("RIGHT", page.frame, "RIGHT", -16, 0)
        page.entries[#page.entries + 1] = { section = s, frame = title }

        local card = CreateFrame("Frame", nil, page.frame)
        card:SetFrameLevel(page.frame:GetFrameLevel() + 1)
        card:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
        card:SetWidth(CARD_W)

        for i, item in ipairs(section[2]) do
            local frame = BUILD[item.kind](page, item)
            Under(page, frame, 22, i == 1 and 10 or 0)
            page.entries[#page.entries + 1] = { section = s, item = i, frame = frame }
        end
        card:SetPoint("BOTTOMLEFT", page.last, "BOTTOMLEFT", -6, -8)
        Art.Slice(card, "Card", 12)
    end
end

local function BuildPage(spec)
    local frame = CreateFrame("Frame", nil, scroll)
    frame:SetSize(PAGE_W, MIN_H - TOP_H)
    local page = { frame = frame, sizers = {}, refreshers = {}, entries = {}, range = 0 }
    if spec.sections then SectionPage(page, spec) else HomePage(page) end
    frame:Hide()
    return page
end

--------------------------------------------------------------------------------
-- Showing a page
--------------------------------------------------------------------------------
local function ScrollTo(page, offset)
    offset = math.max(0, math.min(page.range, offset))
    scroll:SetVerticalScroll(offset)
    if page.range <= 0 then
        thumb:Hide()
        return
    end
    local view = window:GetHeight() - TOP_H - 12
    local size = math.max(30, view * view / (view + page.range))
    thumb:SetHeight(size)
    thumb:ClearAllPoints()
    thumb:SetPoint("TOPRIGHT", scroll, "TOPRIGHT", -3, -(view - size) * offset / page.range)
    thumb:Show()
end

-- The window is as tall as the page, up to what fits on screen; past that the page
-- scrolls with the mouse wheel.
local function Fit(page)
    if not (window and page == pages[active] and page.last) then return end
    for _, size in ipairs(page.sizers) do size() end
    local top, bottom = page.frame:GetTop(), page.last:GetBottom()
    if not (top and bottom) then return end
    local total = top - bottom + 28
    local tallest = (UIParent:GetHeight() - 40) / window:GetScale()
    window:SetHeight(math.max(MIN_H, math.min(tallest, TOP_H + total)))
    local view = window:GetHeight() - TOP_H - 10
    page.frame:SetHeight(math.max(total, view))
    page.range = math.max(0, total - view)
    ScrollTo(page, scroll:GetVerticalScroll())
end

local function Show(name, after)
    local spec = PageSpec(name) or PageSpec("Home")
    name = spec.name
    if pages[active] then
        pages[active].frame:Hide()
        if pages[active].mark then pages[active].mark:Hide() end
    end
    active = name
    for key, tab in pairs(tabs) do tab:SetSelected(key == name) end

    local page = pages[name]
    if not page then
        page = BuildPage(spec)
        pages[name] = page
    end
    scroll:SetScrollChild(page.frame)
    scroll:SetVerticalScroll(0)
    page.frame:Show()
    for _, refresh in ipairs(page.refreshers) do refresh() end

    -- twice: heights are only known once the page has drawn
    C_Timer.After(0, function()
        Fit(page)
        C_Timer.After(0, function()
            Fit(page)
            if after and page == pages[active] then after(page) end
        end)
    end)
end

-- Redraws the open page's values (a reset or a cleanup changed them).
function SettingsPanel:Refresh()
    if window and window:IsShown() then Show(active) end
end

--------------------------------------------------------------------------------
-- Search: goes to the first section or item whose words hold the typed text
--------------------------------------------------------------------------------
local function Words(item)
    local words = { item.label, item.desc, item.text, item.words }
    for _, spec in ipairs(item.list or {}) do words[#words + 1] = spec[1] end
    for _, option in ipairs(item.options or {}) do words[#words + 1] = option[2] end
    local text = ""
    for _, word in pairs(words) do text = text .. " " .. word end
    return text:lower()
end

local function Find(text, spec)
    for s, section in ipairs(spec.sections()) do
        if section[1]:lower():find(text, 1, true) then return s end
        for i, item in ipairs(section[2]) do
            if Words(item):find(text, 1, true) then return s, i end
        end
    end
end

local function Mark(page, section, item)
    for _, entry in ipairs(page.entries) do
        if entry.section == section and entry.item == item then
            if not page.mark then
                page.mark = CreateFrame("Frame", nil, page.frame)
                page.mark:SetFrameLevel(page.frame:GetFrameLevel() + 3)
                Art.Fill(page.mark, "accent", "ARTWORK", 0, 0.14):SetAllPoints()
                local bar = Art.Fill(page.mark, "accent", "OVERLAY")
                bar:SetPoint("TOPLEFT")
                bar:SetPoint("BOTTOMLEFT")
                bar:SetWidth(3)
            end
            page.mark:ClearAllPoints()
            page.mark:SetAllPoints(entry.frame)
            page.mark:Show()
            local top, at = page.frame:GetTop(), entry.frame:GetTop()
            if top and at then ScrollTo(page, top - at - 160) end
            return
        end
    end
end

local function Search(text)
    text = (text or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    if pages[active] and pages[active].mark then pages[active].mark:Hide() end
    if text == "" then return end

    -- the open page first, then the rest in order
    local order = { PageSpec(active) }
    for _, spec in ipairs(PAGES) do order[#order + 1] = PageSpec(spec.name) end
    for _, spec in ipairs(order) do
        if spec.sections then
            local section, item = Find(text, spec)
            if section then
                local function After(page) Mark(page, section, item) end
                if spec.name == active then After(pages[active]) else Show(spec.name, After) end
                return
            end
        end
    end
end

--------------------------------------------------------------------------------
-- The window
--------------------------------------------------------------------------------
local function BuildTopBar(f)
    local title = Art.Picture(f, "Title", 440, 440 * 158 / 1250)
    title:SetPoint("TOPLEFT", f, "TOPLEFT", 22, -22)
    local line = Art.Picture(f, "HeaderLine", nil, nil, "OVERLAY")
    line:SetPoint("TOPLEFT", f, "TOPLEFT", 3, -(TOP_H - 2))
    line:SetPoint("TOPRIGHT", f, "TOPRIGHT", -3, -(TOP_H - 2))
    line:SetHeight(2)

    local box = CreateFrame("EditBox", nil, f)
    box:SetSize(172, 28)
    box:SetPoint("TOPRIGHT", f, "TOPRIGHT", -50, -32)
    box:SetAutoFocus(false)
    box:SetFont(Brand.BODY_FONT_PATH, 12, "")
    box:SetTextColor(Art.RGB("text"))
    box:SetTextInsets(12, 12, 0, 0)
    Art.Slice(box, "Field", 12)
    local hint = Art.Words(box, "Search settings", 12, "desc")
    hint:SetPoint("LEFT", box, "LEFT", 12, 0)
    box:SetScript("OnTextChanged", function(self, byUser)
        hint:SetShown(self:GetText() == "")
        if byUser then Search(self:GetText()) end
    end)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)

    local close = Art.Close(f, 26, function() f:Hide() end)
    close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -13, -33)
end

local function BuildTab(f, i, spec)
    local tab = CreateFrame("Button", nil, f)
    tab:SetSize(SIDE_W - 3, 54)
    tab:SetPoint("TOPLEFT", f, "TOPLEFT", 3, -(TOP_H + 16) - (i - 1) * 54)

    local fill = Art.Picture(tab, "TabFill", nil, nil, "BORDER")
    fill:SetAllPoints()
    local bar = Art.Fill(tab, "accent", "ARTWORK")
    bar:SetPoint("TOPLEFT")
    bar:SetPoint("BOTTOMLEFT")
    bar:SetWidth(3)

    local glow = Art.Picture(tab, "TabGlow", 66, 66, "ARTWORK")
    glow:SetPoint("CENTER", tab, "LEFT", 30, 0)
    local icon = Art.Picture(tab, spec.icon, 50, 50, "OVERLAY")
    icon:SetPoint("CENTER", tab, "LEFT", 30, 0)

    local label = Art.Serif(tab, spec.name, 13.5, "tab")
    label:SetPoint("LEFT", tab, "LEFT", 62, 0)

    function tab:SetSelected(selected)
        self.selected = selected
        fill:SetShown(selected)
        bar:SetShown(selected)
        glow:SetShown(selected)
        label:SetTextColor(Art.RGB(selected and "white" or "tab"))
    end
    tab:SetScript("OnEnter", function(self)
        if not self.selected then label:SetTextColor(Art.RGB("white")) end
    end)
    tab:SetScript("OnLeave", function(self)
        if not self.selected then label:SetTextColor(Art.RGB("tab")) end
    end)
    tab:SetScript("OnClick", function() Show(spec.name) end)
    return tab
end

local function Build()
    local f = CreateFrame("Frame", WINDOW_NAME, UIParent)
    f:SetSize(WIN_W, MIN_H)
    f:SetScale(math.min(1, (UIParent:GetHeight() - 20) / MIN_H))
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        -- kept by the top left corner, so a taller page grows downward
        local x, y = self:GetLeft(), self:GetTop()
        self:ClearAllPoints()
        self:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x, y)
        DB().optionsWindowPoint = { "TOPLEFT", "BOTTOMLEFT", x, y }
    end)

    -- its own default spot, so it doesn't land on another Xal's window
    local saved = DB().optionsWindowPoint
    if saved and saved[1] then
        f:SetPoint(saved[1], UIParent, saved[2], saved[3], saved[4])
    else
        f:SetPoint("TOP", UIParent, "TOP", 0, -20)
    end

    Art.Slice(f, "Window", 12)

    local side = Art.Fill(f, "side", "BORDER")
    side:SetPoint("TOPLEFT", f, "TOPLEFT", 3, -TOP_H)
    side:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 3, 8)
    side:SetWidth(SIDE_W - 3)
    local content = Art.Fill(f, "page", "BORDER")
    content:SetPoint("TOPLEFT", f, "TOPLEFT", SIDE_W, -TOP_H)
    content:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -3, 8)

    BuildTopBar(f)

    local i = 0
    for _, spec in ipairs(PAGES) do
        if PageSpec(spec.name) then
            i = i + 1
            tabs[spec.name] = BuildTab(f, i, spec)
        end
    end

    local discord = Brand.MakeDiscordLogoLink(f, 118)
    discord:SetPoint("BOTTOM", f, "BOTTOMLEFT", SIDE_W / 2, 16)

    scroll = CreateFrame("ScrollFrame", nil, f)
    scroll:SetPoint("TOPLEFT", f, "TOPLEFT", SIDE_W, -TOP_H)
    scroll:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -3, 8)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        if pages[active] then ScrollTo(pages[active], self:GetVerticalScroll() - delta * 50) end
    end)

    local over = CreateFrame("Frame", nil, f)
    over:SetAllPoints(scroll)
    over:SetFrameLevel(scroll:GetFrameLevel() + 20)
    thumb = Art.Fill(over, "silver", "OVERLAY", 0, 0.45)
    thumb:SetWidth(4)
    thumb:Hide()

    f:Hide()
    return f
end

local function Window()
    if not window then
        window = Build()
        if UISpecialFrames then table.insert(UISpecialFrames, WINDOW_NAME) end
    end
    return window
end

function SettingsPanel:Open()
    Window():Show()
    Show(active)
end

-- /xxr options and the minimap button. Starts on Home each time.
function SettingsPanel:ToggleStandalone()
    if window and window:IsShown() then
        window:Hide()
        return
    end
    Window():Show()
    Show("Home")
end

-- What's New sends players straight here.
function SettingsPanel:OpenIntegrations()
    Window():Show()
    Show("Integrations")
end

-- The entry in the game's AddOns list opens the window rather than repeating it.
function SettingsPanel:Init()
    if self.category or not (Settings and Settings.RegisterCanvasLayoutCategory) then return end
    local panel = CreateFrame("Frame")
    panel.name = PANEL_NAME

    local title = Art.Picture(panel, "Title", 400, 400 * 158 / 1250)
    title:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -16)

    local blurb = Art.Paragraph(panel, "Gathering routes, a compass to follow them, and every node you have found.",
        13, "text", 420)
    blurb:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -14)

    local open = Art.Button(panel, "Open options", function() SettingsPanel:Open() end)
    open:SetPoint("TOPLEFT", blurb, "BOTTOMLEFT", 0, -20)

    local category = Settings.RegisterCanvasLayoutCategory(panel, PANEL_NAME)
    Settings.RegisterAddOnCategory(category)
    self.category = category
end
