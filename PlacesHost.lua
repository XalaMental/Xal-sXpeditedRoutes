-- PlacesHost.lua
-- Xal's Xpedited Routes
--
-- What the shared Places files need to know about the addon carrying them. Xal's Places
-- (the standalone) has its own version of this file.
local addonName, addonTable = ...

addonTable.PlacesHost = {
    standalone = false,                    -- Routes runs Places when both are installed
    chat = "Xal's XR",                     -- the name in front of chat lines
    title = "Xal's Xpedited Routes",       -- the name given to Shortest Path for walks
    tooltip = "Xal's XR: Places",
    owner = "XalsXpeditedRoutes",          -- the owner given to Shortest Path for routes
    ownArrow = true,                       -- our arrow always, never Shortest Path's journey
    command = "/xxr go",
    frame = "XalsXRPlaces",                -- start of the on-screen frames' names
    db = function() return XalsXRDB end,
}
