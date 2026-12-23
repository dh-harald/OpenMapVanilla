--------------------------------------------------------------------------------
-- The game's own maps as it draws them: twelve 256-px tiles, 4 x 3 of them over
-- 1002x668 world units (the last column and row are cut to that). The world map
-- is one, Blizzard's painting of both continents (Interface\WorldMap\World\
-- World1..12), shown while the view is zoomed out past the continent maps
-- (View.lua); the maps off the continents are the others (OwnMaps.lua).
--------------------------------------------------------------------------------

local OM = OpenMapVanilla
local S = OM.state
local DW, DH = OM.DW, OM.DH

local frame = OM.Layer(1)

-- the tiles `path`1..12, their top-left at (wx, wy); hidden until they're shown
function OM.Painting(path, wx, wy)
	local art = { x = wx, y = wy }
	for k = 1, 12 do
		local j = OM.floor((k - 1) / 4)
		local i = k - 1 - 4 * j
		local t = frame:CreateTexture(nil, "BACKGROUND")
		t:SetTexture(path .. k)
		-- (the share of the tile inside the 1002x668 map)
		local u, v = math.min(256, DW - i * 256) / 256, math.min(256, DH - j * 256) / 256
		t:SetTexCoord(0, u, 0, v)
		t:Hide()
		art[k] = { tex = t, i = i, j = j, u = u, v = v }
	end
	return art
end

-- a painting at the current zoom, or hidden (on: false)
function OM.ShowPainting(art, on)
	local Z = S.zoom
	for _, a in ipairs(art) do
		local t = a.tex
		if on then
			t:SetPoint("TOPLEFT", OM.canvas, "TOPLEFT", (art.x + a.i * 256) * Z, -(art.y + a.j * 256) * Z)
			t:SetWidth(256 * a.u * Z)
			t:SetHeight(256 * a.v * Z)
			t:Show()
		else
			t:Hide()
		end
	end
end

local world = OM.Painting("Interface\\WorldMap\\World\\World", 0, 0)

function OM.ShowWorldArt(on)
	OM.ShowPainting(world, on)
end
