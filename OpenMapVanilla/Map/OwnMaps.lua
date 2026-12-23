--------------------------------------------------------------------------------
-- Maps of their own, off the continents (OM.maps: Unreal Azeroth's Winter Veil
-- Vale). Each has a place of its own on the canvas, far off the world map's east
-- edge, a world map's size, so pins, lines and the player's arrow go on it by
-- world points as everywhere; the view keeps to the world or to one of them
-- (S.map, OM.Clamp). Its painting is the client's own; closer in the client's
-- minimap of it comes in over that, half at most: the painting leads.
--
-- There: M while you're in it. Back to the world map: zooming out of it.
--------------------------------------------------------------------------------

local OM = OpenMapVanilla
local S = OM.state
local DW, DH = OM.DW, OM.DH

local AWAY = 3000               -- world units from one to the next, and from the world map
local MINI_FADE, MINI = { 1.5, 4 }, 0.5     -- the zoom (times the whole map) the minimap comes in over, and its most
local DEEP_YARDS, DEEP = 360, 4 -- the closest zoom shows this many yards across the map, and is this at least
OM.MAP_NEAR = 10                -- how close the whole of one counts for the pins' and dots' sizes (OM.Past): a zone's zoom

OM.maps = {}                    -- (Client.lua sets them)

function OM.PlaceMaps()
	for i, d in ipairs(OM.maps) do
		d.map, d.ws, d.wx, d.wy = true, 1, i * AWAY, 0
		d.deep = math.max(DEEP, math.max(d.w, d.h) / DEEP_YARDS)
		local z = { file = d.file, name = d.name, x = 0, y = 0, w = d.w, h = d.h, ux = 0, uy = 0, uw = DW, uh = DH,
			lfile = string.lower(d.file) }
		d.zones, d.byFile = { z }, { [d.file] = z }
	end
end

-- the one a world point is on or beside
function OM.MapAt(wx)
	return OM.maps[OM.floor(wx / AWAY)]
end

-- how close the view is: times the zoom where the world fits it
function OM.Past()
	return S.zoom / S.fit * (S.map and OM.MAP_NEAR or 1)
end

-- (Pyramid.lua's UpdateTiles, each layout)
function OM.UpdateOwnMaps()
	for _, d in ipairs(OM.maps) do
		local on = S.map == d
		if on and not d.art then
			d.art = OM.Painting("Interface\\WorldMap\\" .. d.file .. "\\" .. d.file, d.wx, d.wy)
		end
		if d.art then OM.ShowPainting(d.art, on) end
		if on then
			local a = MINI * OM.Smooth(MINI_FADE, S.zoom / S.fit)
			local x, y, hw, hh = S.cx - d.wx, S.cy - d.wy, S.w / 2 / S.zoom, S.h / 2 / S.zoom
			OM.UpdateMinimap(d, a, x - hw, y - hh, x + hw, y + hh)
			S.mini = a
		else
			OM.UpdateMinimap(d)
		end
	end
end

-- one of them, framed; nil: the world map
function OM.ShowMap(d)
	if not d then return OM.ShowWorld() end
	S.ease, S.drag = nil, nil
	S.map = d
	S.fit = math.min(S.w / DW, S.h / DH)
	S.zoom, S.cx, S.cy = S.fit, d.wx + DW / 2, d.wy + DH / 2
	OM.Clamp()
	OM.Relayout()
end
