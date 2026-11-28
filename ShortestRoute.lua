-- ShortestRoute.lua
-- Xal's Xpedited Routes
--
-- Optional: with the Shortest Path Forever addon installed, hands it the whole gathering
-- route through its public API (ShortestPathForever.API.NavigateRoute), so it draws the
-- walking path from stop to stop, round hills and walls. It takes up to 64 stops at once;
-- as you move along, the next ones are sent.
--
-- It is asked for the line only (no stop pins), so nothing sits on top of a node. If you
-- send it somewhere else yourself (a map pin, a Places button), the gathering route leaves
-- it alone until you start a new route.
--
-- Setting: XalsXRDB.spfRoute (on unless false).
local addonName, addonTable = ...
local ShortestRoute = addonTable.ShortestRoute
local PathPlanner = addonTable.PathPlanner

local OWNER = "XalsXpeditedRoutes-Gathering"
local MAX_STOPS = 64
local INTERVAL = 1
local NAMES = { mine = "Ore", herb = "Herb", lumber = "Lumber", mixed = "Node" }

local sentPath, sentCursor, sentCount = nil, nil, nil -- what Shortest Path was last given
local leftAlone = nil -- the route it was taken away from
local warned = nil

local function API()
    local spf = _G.ShortestPathForever
    local api = type(spf) == "table" and spf.API
    if type(api) == "table" and type(api.NavigateRoute) == "function" then return api end
    return nil
end

function ShortestRoute:Available()
    return API() ~= nil
end

function ShortestRoute:IsEnabled()
    return not (XalsXRDB and XalsXRDB.spfRoute == false)
end

local function Drop()
    local api = API()
    if api and sentPath and api.Cancel then pcall(api.Cancel, OWNER) end
    sentPath, sentCursor, sentCount = nil, nil, nil
end

function ShortestRoute:SetEnabled(on)
    if not XalsXRDB then return end
    XalsXRDB.spfRoute = (not on) and false or nil
    leftAlone, warned = nil, nil
    if not on then Drop() end
end

local function Send(api, path)
    local stops = {}
    local total = #path
    for i = PathPlanner.stopCursor, math.min(total, PathPlanner.stopCursor + MAX_STOPS - 1) do
        local stop = path[i]
        stops[#stops + 1] = {
            map = PathPlanner.pathMapID, x = stop.x, y = stop.y,
            title = string.format("%s %d/%d", NAMES[stop.type] or "Node", i, total),
        }
    end
    if #stops == 0 then return end
    local ok, started = pcall(api.NavigateRoute, OWNER, stops,
        { policy = "walking", stopMarkers = false, fadeLaterLegs = false })
    if ok and started == true then
        sentPath, sentCursor, sentCount = path, PathPlanner.stopCursor, total
        warned = nil
    elseif warned ~= path and not InCombatLockdown() then
        warned = path
        print("|cff00ccffXal's XR:|r Shortest Path Forever didn't take the route yet. Check that its journey option is on.")
    end
end

local function Tick()
    local api = API()
    if not api then return end
    if not (ShortestRoute:IsEnabled() and PathPlanner:InProgress()) then
        if sentPath then Drop() end
        leftAlone = nil
        return
    end
    local path = PathPlanner.currentPath
    if PathPlanner.paused or InCombatLockdown() or leftAlone == path then return end

    -- Did something else take Shortest Path over since our last send?
    if sentPath == path and api.CurrentStop and api.CurrentStop(OWNER) == nil then
        local reason = api.Ended and api.Ended(OWNER)
        if reason == "replaced" or reason == "cancelled" or reason == "cleared" then
            leftAlone, sentPath = path, nil
            return
        end
        sentPath = nil -- it finished the stops it had: send the next ones
    end

    if sentPath ~= path or sentCursor ~= PathPlanner.stopCursor or sentCount ~= #path then
        Send(api, path)
    end
end

function ShortestRoute:Init()
    if self.ticker then return end
    self.ticker = C_Timer.NewTicker(INTERVAL, Tick)
end
