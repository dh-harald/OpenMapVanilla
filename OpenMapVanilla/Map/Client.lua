--------------------------------------------------------------------------------
-- What this client's maps have that 1.12's don't or have otherwise. The data here
-- is 1.12's; another client's differences are an addon of their own next to this
-- one, OpenMapVanilla_<OM.CLIENT>, loaded on demand: on that client only. They go
-- over 1.12's: new and changed zones, minimap cells and tiles of the continents,
-- area ids. Maps off the continents go to OM.maps (OwnMaps.lua).
--
-- Another client: a name for it in OM.CLIENT (Init.lua), and that addon, whose
-- Data.lua sets OpenMapVanillaClients.<name>.
--------------------------------------------------------------------------------

local OM = OpenMapVanilla

function OM.ApplyClient(client)
	OM.maps = client.maps or {}
	for area, file in pairs(client.areas or {}) do OpenMapVanillaAreas[area] = file end
	for c, d in pairs(OM.data) do
		local new, zones = {}, {}
		for _, z in ipairs(client.zones and client.zones[c] or {}) do new[z.file] = z end
		for _, z in ipairs(d.zones) do
			if new[z.file] then
				OM.tinsert(zones, new[z.file])
				new[z.file] = nil
			elseif not (client.gone and client.gone[z.file]) then
				OM.tinsert(zones, z)
			end
		end
		-- (one 1.12 doesn't have isn't in Data/Borders.lua: OM.ZoneAt, View.lua)
		for _, z in pairs(new) do
			z.unbordered = true
			OM.tinsert(zones, z)
		end
		d.zones = zones
		local mini = OpenMapVanillaMinimap and OpenMapVanillaMinimap[c]
		for key, md5 in pairs(mini and client.minimap and client.minimap[c] or {}) do mini.tiles[key] = md5 or nil end
	end
	for _, m in ipairs(OM.maps) do
		if m.minimap and OpenMapVanillaMinimap then OpenMapVanillaMinimap[m.id] = m.minimap end
	end
	-- (which tiles are the client's own, by level: Pyramid.lua)
	for file, levels in pairs(client.tiles or {}) do
		if OpenMapVanillaTiles and OpenMapVanillaTiles[file] then OpenMapVanillaTiles[file].own = levels end
	end
	OM.PlaceZones()
	OM.PlaceMaps()
	OM.ForgetPlaces()
end

-- As soon as this addon is in, or at the login, or at the latest as the map opens: whichever the client lets it
-- load at first. OM.clientState: what came of it, for /openmap plugins.
OM.CLIENT_ADDON = OM.CLIENT and "OpenMapVanilla_" .. OM.CLIENT
local done
function OM.LoadClient()
	if done or not OM.CLIENT then return end
	local function Data() return OpenMapVanillaClients and OpenMapVanillaClients[OM.CLIENT] end
	if not Data() and LoadAddOn then
		local ok, loaded, reason = pcall(LoadAddOn, OM.CLIENT_ADDON)
		OM.clientState = tostring(ok and reason or loaded)
	end
	if Data() then
		done = true
		OM.clientState = "loaded"
		OM.ApplyClient(Data())
	end
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:RegisterEvent("PLAYER_LOGIN")
loader:SetScript("OnEvent", function()
	if event == "ADDON_LOADED" and arg1 ~= "OpenMapVanilla" then return end
	OM.LoadClient()
	if done or not OM.CLIENT or event == "PLAYER_LOGIN" then loader:UnregisterAllEvents() end
end)
