--------------------------------------------------------------------------------
-- Plugin: TomTom (the Ace3v one, on both clients). The world map pins of the
-- library it brings, LibHereBeDragons-Pins-1.0 (its own, and what else uses the
-- library then): every one at once, wherever it is (the library shows only the
-- ones on the zone the game's map is on). Its
-- pins are kept in world coordinates (pins.worldmapPins: instance, x, y in
-- yards); while this map is up they are lent to it, and they go back to the
-- library's anchor when it closes (giveBack). The library leaves them alone
-- meanwhile: it lays them out only while its anchor (the game's map) is shown.
-- And TomTom's way of adding a waypoint on the map: its modifiers (Ctrl by
-- default) and a right click.
-- Through OpenMapVanilla.API (API.md), as any addon could.
--------------------------------------------------------------------------------

if not OpenMapVanilla.HasAddOn("TomTom") then return end

local OM = OpenMapVanilla
local API = OM.API
local ME = "HereBeDragonsPins"

local function Lib()
	return LibStub and LibStub("LibHereBeDragons-Pins-1.0", true)
end

local seen = {}
local function Update()
	local lib = Lib()
	if not lib or not lib.worldmapPins then return end
	local back = lib.worldmapAnchor or WorldMapButton
	for icon, data in pairs(lib.worldmapPins) do
		local wx, wy = API:WorldPointFromYards(data.instanceID, data.x, data.y)
		if wx then
			-- (over pfQuest's nodes, under your arrow)
			API:AddPinWorld(ME, icon, wx, wy, { level = 80, giveBack = back })
		else
			API:RemovePin(ME, icon)
		end
	end
	-- (gone from the library: its owner removed it)
	for icon in pairs(API:GetPins(ME)) do
		if not lib.worldmapPins[icon] then seen[icon] = true end
	end
	for icon in pairs(seen) do
		API:RemovePin(ME, icon)
		seen[icon] = nil
	end
end

API:RegisterCallback(ME, "Update", Update)

-- TomTom: a waypoint where you right-click with its modifiers held (TomTom.db.profile.worldmap.create_modifier:
-- "A", "C", "S" letters, as its own world map hook reads them)
local MODS = {
	A = function() return IsAltKeyDown() end,
	C = function() return IsControlKeyDown() end,
	S = function() return IsShiftKeyDown() end,
}

API:RegisterCallback("TomTom", "Click", function(owner, button, info)
	if button ~= "RightButton" or not (TomTom and TomTom.AddMFWaypoint and TomTom.db) then return end
	local mods = TomTom.db.profile and TomTom.db.profile.worldmap and TomTom.db.profile.worldmap.create_modifier
	if not mods or mods == "" then return end
	local held = true
	string.gsub(mods, "(%S)", function(m)
		if not MODS[m] or not MODS[m]() then held = false end
	end)
	if not held then return end
	local HBD = LibStub and LibStub("LibHereBeDragons-1.0", true)
	local mapID = HBD and info.zone and HBD:GetMapIDFromFile(info.zone)
	if not mapID or not info.x then return end
	TomTom:AddMFWaypoint(mapID, nil, info.x, info.y)
	return true
end)
