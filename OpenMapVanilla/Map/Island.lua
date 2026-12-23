--------------------------------------------------------------------------------
-- There's something off the north-west corner of Kalimdor's map, where the game
-- has it: past the map's frame, so with a sea of its own to get there. Zoomed
-- in close, the view may leave the map at that corner (OM.Clamp, View.lua).
--------------------------------------------------------------------------------

local OM = OpenMapVanilla
local S = OM.state
local d = OM.data[1]

local U, V, SPAN, NX, NY = -40, -180, 64, 4, 5      -- the sea's tiles, in continent units
local ISLE_U, ISLE_V, ISLE = 12.7048, -101.2016, 14.5218
local DIR = OM.TILE_DIR .. "NWSea\\NWSea_"

-- world units: how far west the view goes zoomed in, and the sea past the corner: its left, top, right, bottom
OM.WEST = -162
OM.PASSAGE = { -215, -105, -12, 156 }

local frame = OM.Layer(2)
local art

-- (its minimap tiles would be a bright square on this sea: the painted one is as fine)
local mini = OpenMapVanillaMinimap and OpenMapVanillaMinimap[1]
if mini then
	for i = 0, 2 do
		for j = 0, 2 do mini.tiles[i * 64 + j] = nil end
	end
end

local function Add(name, u, v, size, layer)
	local t = frame:CreateTexture(nil, layer)
	t:SetTexture(DIR .. name)
	OM.tinsert(art, { tex = t, u = u, v = v, size = size })
end

-- shown while the view reaches past the world map's left edge, or nearly (64 px: before panning brings it in)
function OM.UpdateIsland()
	if S.fade < 1 or S.cx - (S.w / 2 + 64) / S.zoom >= 0 then
		if frame:IsShown() then frame:Hide() end
		return
	end
	if not art then
		art = {}
		for i = 0, NX - 1 do
			for j = 0, NY - 1 do Add(i .. "_" .. j, U + i * SPAN, V + j * SPAN, SPAN, "BACKGROUND") end
		end
		Add("Island", ISLE_U, ISLE_V, ISLE, "ARTWORK")
	end
	if frame.omZ ~= S.zoom then
		frame.omZ = S.zoom
		local Z = S.zoom * d.ws
		for _, a in ipairs(art) do
			a.tex:SetPoint("TOPLEFT", OM.canvas, "TOPLEFT", d.wx * S.zoom + a.u * Z, -d.wy * S.zoom - a.v * Z)
			a.tex:SetWidth(a.size * Z)
			a.tex:SetHeight(a.size * Z)
		end
	end
	if not frame:IsShown() then frame:Show() end
end
