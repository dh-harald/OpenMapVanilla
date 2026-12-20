--------------------------------------------------------------------------------
-- The world map: Blizzard's painting of both continents, the client's own twelve
-- 256-px tiles (Interface\WorldMap\World\World1..12, 4 x 3 of them over the
-- 1002x668 world units; the last column and row are cut to that). Shown while
-- the view is zoomed out past the continent maps (View.lua).
--------------------------------------------------------------------------------

local OM = OpenMapVanilla
local S = OM.state
local DW, DH = OM.DW, OM.DH

local frame = OM.Layer(1)

local art = {}
for k = 1, 12 do
	local j = OM.floor((k - 1) / 4)
	local i = k - 1 - 4 * j
	local t = frame:CreateTexture(nil, "BACKGROUND")
	t:SetTexture("Interface\\WorldMap\\World\\World" .. k)
	-- (the share of the tile inside the 1002x668 map)
	local u, v = math.min(256, DW - i * 256) / 256, math.min(256, DH - j * 256) / 256
	t:SetTexCoord(0, u, 0, v)
	t:Hide()
	art[k] = { tex = t, i = i, j = j, u = u, v = v }
end

-- the painting at the current zoom, or hidden (on: false)
function OM.ShowWorldArt(on)
	local Z = S.zoom
	for _, a in ipairs(art) do
		local t = a.tex
		if on then
			t:SetPoint("TOPLEFT", OM.canvas, "TOPLEFT", a.i * 256 * Z, -a.j * 256 * Z)
			t:SetWidth(256 * a.u * Z)
			t:SetHeight(256 * a.v * Z)
			t:Show()
		else
			t:Hide()
		end
	end
end
