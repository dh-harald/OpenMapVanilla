--------------------------------------------------------------------------------
-- The minimap: the client's own minimap tiles (Textures\Minimap\<md5>, listed
-- in Data/Minimap.lua by cell), over the stitched map as the view closes in on
-- the ground: over the last few wheel steps, all of it at the closest zoom
-- (MINI_FADE). Pyramid.lua calls it per continent with the view on its map.
--------------------------------------------------------------------------------

local OM = OpenMapVanilla
local S = OM.state
local floor = OM.floor

local frame = OM.Layer(40)

local pool = {}

-- continent d's minimap tiles over its rect x1..x2, y1..y2 and one round it (continent units) at opacity a (0 or nil:
-- none of them)
function OM.UpdateMinimap(d, a, x1, y1, x2, y2)
	local m = OpenMapVanillaMinimap and OpenMapVanillaMinimap[d.id]
	if not m then return end
	if not m.on then m.on, m.laid = {}, {} end
	local keep = {}
	if a and a > 0 then
		local Z, ox, oy = S.zoom * d.ws, d.wx * S.zoom, d.wy * S.zoom
		local i1, i2 = math.max(0, floor((x1 - m.x0) / m.cw) - 1), math.min(63, floor((x2 - m.x0) / m.cw) + 1)
		local j1, j2 = math.max(0, floor((y1 - m.y0) / m.ch) - 1), math.min(63, floor((y2 - m.y0) / m.ch) + 1)
		for i = i1, i2 do
			for j = j1, j2 do
				local key = i * 64 + j
				local md5 = m.tiles[key]
				if md5 then
					local t = m.on[key]
					if not t then
						t = table.remove(pool)
						if not t then
							t = frame:CreateTexture(nil, "ARTWORK")
							S.textures = S.textures + 1
						end
						t:SetTexture("Textures\\Minimap\\" .. md5)
						t.omA = nil
						m.laid[key] = nil
						m.on[key] = t
					end
					if m.laid[key] ~= Z then
						t:SetPoint("TOPLEFT", OM.canvas, "TOPLEFT", ox + (m.x0 + i * m.cw) * Z, -oy - (m.y0 + j * m.ch) * Z)
						t:SetWidth(m.cw * Z)
						t:SetHeight(m.ch * Z)
						m.laid[key] = Z
					end
					if t.omA ~= a then
						t:SetAlpha(a)
						t.omA = a
					end
					t:Show()
					keep[key] = true
					S.miniTiles = (S.miniTiles or 0) + 1
				end
			end
		end
	end
	for key, t in pairs(m.on) do
		if not keep[key] then
			t:Hide()
			m.on[key], m.laid[key] = nil, nil
			OM.tinsert(pool, t)
		end
	end
end
