--------------------------------------------------------------------------------
-- OpenMapVanilla: OpenMap's stitched map for WoW 1.12.1 (Lua 5.0) and Unreal
-- Azeroth (Lua 5.1). Every file shares the OpenMapVanilla table (the 1.12 client
-- gives an addon's files no private namespace). No #, no ..., no % operator, no
-- string.match anywhere in the addon.
--
-- Units: "continent units" are pixels of a continent map's 1002x668 detail area,
-- "world units" the same of the world map (Blizzard's painting of both continents).
-- A zone covers its WorldMapArea rectangle (Data/Zones.lua) on it. The map is the
-- continent baked whole, OpenMap's way, into a pyramid of
-- 256-px tiles, level s at s px a continent unit (Data/Tiles.lua, Tiles/).
--
-- Unreal Azeroth behaviour this is built around (probed on the prototype):
--  * the mouse wheel only reaches a ScrollFrame, so the view is one (it also
--    clips the map to the view);
--  * SetVerticalScroll offsets the child by (child height - frame height) once
--    called, so the view never scrolls: a canvas frame inside the scroll child
--    is re-anchored to pan;
--  * SetScale is unreliable, so a zoom re-sizes and re-anchors every tile in view
--    (panning moves only the canvas);
--  * one wheel notch can arrive as two events, close together: events within
--    WHEEL_DEBOUNCE seconds of the last step are dropped.
--------------------------------------------------------------------------------

OpenMapVanilla = OpenMapVanilla or {}
local OM = OpenMapVanilla

OM.DW, OM.DH = 1002, 668        -- a map's detail area, in its own pixels (continent units)
OM.WINDOW_W, OM.WINDOW_H = 900, 600   -- the windowed view, in UI units
OM.MAX_ZOOM = 50                -- times the zoom where the world map fits the view
OM.CONT_FADE = { 1.0, 2.0 }     -- ... where the continent maps fade in over it (smoothstep between: three wheel steps)
OM.FEATHER = 24                 -- continent units over which a continent map fades out at its frame
                                -- (baked into its edge tiles)
OM.ZOOM_SPEED = 14              -- the zoom eases toward where the wheel set it: this share a second
OM.WHEEL_STEP = 1.25
OM.WHEEL_DEBOUNCE = 0.04
-- ... where the minimap fades in: over the last four wheel steps, all of it at the closest zoom
OM.MINI_FADE = { OM.MAX_ZOOM / (OM.WHEEL_STEP * OM.WHEEL_STEP * OM.WHEEL_STEP * OM.WHEEL_STEP), OM.MAX_ZOOM }
OM.POLL = 0.5                   -- seconds between player position reads
OM.TILE_QUALITY = 1             -- tile px per screen px wanted (lower: a coarser level sooner)
OM.TILE_DIR = "Interface\\AddOns\\OpenMapVanilla\\Tiles\\"

-- which client this is; one whose maps aren't quite 1.12's by a name (its differences: Map/Client.lua)
local _, _, _, interface = GetBuildInfo()
OM.UA = (GetUECvar or tonumber(interface) == 5875) and true or false        -- (1.12 says 11200)
OM.CLIENT = OM.UA and "UA" or nil

OM.floor, OM.ceil = math.floor, math.ceil
OM.tinsert, OM.tgetn = table.insert, table.getn
-- (its unit is the client's: ms on Unreal Azeroth, not on 1.12 with ClassicAPI)
OM.clock = debugprofilestop or function() return GetTime() * 1000 end
local clock0, time0 = OM.clock(), GetTime()
function OM.ToMs(span)
	local rate = (OM.clock() - clock0) / (GetTime() - time0) / 1000
	return rate > 0 and span / rate or 0
end

-- the view's state; global (OpenMapVanilla.state) for /run inspection. S.zoom, S.cx, S.cy are in world
-- units; S.map is the map off the continents it is on (OwnMaps.lua; nil: the world); S.cont is the continent at the view's centre (the title's, the tile level's), S.fade the
-- continent maps' opacity.
OM.state = { zoom = 1, fit = 1, cx = 0, cy = 0, fade = 0, w = OM.WINDOW_W, h = OM.WINDOW_H,
	lastWheel = 0, nextPoll = 0, nextHover = 0, tiles = 0, level = 0, layoutMs = 0, textures = 0 }

-- 0 below range[1], 1 above range[2], smoothstep between
function OM.Smooth(range, v)
	local t = (v - range[1]) / (range[2] - range[1])
	if t <= 0 then return 0 elseif t >= 1 then return 1 end
	return t * t * (3 - 2 * t)
end

function OM.Print(msg)
	DEFAULT_CHAT_FRAME:AddMessage("|cffe6b85cOpenMap|r: " .. tostring(msg))
end

-- What every plugin (Plugins/) asks first: whether it has an addon to work for, one of these (folder
-- names). It may load after this one, and what the client says of it before that isn't to be relied on:
-- false only where it's surely not coming, not in the client's list or disabled there. (A plugin too many
-- does no harm: each looks for its addon's own globals before it does anything.)
-- OM.asked: what it said, for /openmap plugins.
OM.asked = {}

function OM.HasAddOn(a, b, c)
	local n = GetNumAddOns and GetNumAddOns() or 0
	local has = false
	for _, name in pairs({ a, b, c }) do
		local loaded = IsAddOnLoaded(name)
		local found, said
		for i = 1, n do
			local ok, folder, title, notes, enabled, r5, r6, r7 = pcall(GetAddOnInfo, i)
			if ok and type(folder) == "string" and string.lower(folder) == string.lower(name) then
				found = enabled ~= "DISABLED" and r5 ~= "DISABLED" and r6 ~= "DISABLED" and r7 ~= "DISABLED"
				said = tostring(enabled) .. " " .. tostring(r5) .. " " .. tostring(r6) .. " " .. tostring(r7)
			end
		end
		local yes = loaded or found or n == 0
		if yes then has = true end
		OM.tinsert(OM.asked, { name = name, yes = yes and true or false, disabled = found == false, said = "loaded " .. tostring(loaded) .. ", "
			.. (said and "list: " .. said or "not in the list of " .. n) })
	end
	return has
end

-- The world map (Interface\WorldMap\World\World1..12, 1002x668 like a continent's) in yards, and
-- where each continent map's top-left sits on it, in yards (Astrolabe-0.2's table, from Questie;
-- it puts both continent maps over the painted continents within a few pixels: checked 2026-12-18)
OM.WORLD_YW, OM.WORLD_YH = 44531.82907938571, 29687.90575403711
OM.WORLD_AT = { [1] = { -8310.0, 1815.0 }, [2] = { 16625.0, 2470.0 } }

-- every continent's zones in continent units, and its place on the world map (world units: the
-- world map's 1002x668 pixels; a continent unit is d.ws of them, its top-left at d.wx, d.wy); once more if the
-- client has other zones
OM.data = OpenMapVanillaData
function OM.PlaceZones()
	for c, d in pairs(OM.data) do
		local kx, ky = OM.DW / d.w, OM.DH / d.h
		local at = OM.WORLD_AT[c]
		d.id, d.byFile = c, {}
		d.ws = d.w / OM.WORLD_YW
		d.wx, d.wy = at[1] * OM.DW / OM.WORLD_YW, at[2] * OM.DH / OM.WORLD_YH
		for _, z in ipairs(d.zones) do
			z.ux, z.uy, z.uw, z.uh = z.x * kx, z.y * ky, z.w * kx, z.h * ky
			z.lfile = string.lower(z.file)
			d.byFile[z.file] = z
		end
	end
end
OM.PlaceZones()
