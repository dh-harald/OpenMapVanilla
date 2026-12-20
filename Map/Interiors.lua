--------------------------------------------------------------------------------
-- The game's minimap of places inside (Data/Interiors.lua,
-- Tiles/Interiors/<key>Inside_<i>_<j>, baked in place, east right and north up; every addon texture
-- needs a name of its own on Unreal Azeroth, which knows one by its name alone):
-- Undercity's and Ironforge's insides, where the minimap outside would show the
-- ground over them, and Orgrimmar, Stormwind and Darnassus, which it draws only
-- in patches. They come in with the minimap (MINI_FADE): the cities' in the open
-- under the city's own map, as the minimap is, which lets them through; the
-- underground ones' over it. Half at most shows either way (CITY_MINI, Cities.lua).
--------------------------------------------------------------------------------

local OM = OpenMapVanilla
local S = OM.state

local open, under = OM.Layer(42), OM.Layer(47)      -- (the cities' own maps: 45)

-- one baked place's tiles (Interiors here, Caves.lua's caves), on `frame`, at opacity a (0: hidden; made
-- the first time it shows): its box from (p.x, p.y) on continent p.c, tiles of side p.side (units), the files
-- TILE_DIR .. file .. i .. "_" .. j
function OM.ShowPlace(frame, p, a, file)
	if a <= 0.003 then
		if p.shown then
			for _, t in pairs(p.tex) do t:Hide() end
			p.shown = nil
		end
		return
	end
	if not p.tex then
		p.tex = {}
		for key in pairs(p.tiles) do
			local i = OM.floor(key / 64)
			local t = frame:CreateTexture(nil, "ARTWORK")
			t:SetTexture(OM.TILE_DIR .. file .. i .. "_" .. (key - 64 * i))
			t.i, t.j = i, key - 64 * i
			p.tex[key] = t
			S.textures = S.textures + 1
		end
	end
	local Z = S.zoom
	if p.laid ~= Z then
		local d = OM.data[p.c]
		local x, y = OM.ToWorld(d, p.x, p.y)
		local side = p.side * d.ws * Z
		for _, t in pairs(p.tex) do
			t:SetPoint("TOPLEFT", OM.canvas, "TOPLEFT", x * Z + t.i * side, -y * Z - t.j * side)
			t:SetWidth(side)
			t:SetHeight(side)
		end
		p.laid = Z
	end
	if p.alpha ~= a or not p.shown then
		for _, t in pairs(p.tex) do
			t:SetAlpha(a)
			t:Show()
		end
		p.alpha, p.shown = a, true
	end
end

-- every place by the view: in view and faded in with the minimap, or hidden
function OM.UpdateInteriors()
	if not OpenMapVanillaInteriors then return end
	local Z = S.zoom
	local a = S.fade * OM.Smooth(OM.MINI_FADE, Z / S.fit)
	local vx1, vx2 = S.cx - S.w / 2 / Z, S.cx + S.w / 2 / Z
	local vy1, vy2 = S.cy - S.h / 2 / Z, S.cy + S.h / 2 / Z
	for _, p in ipairs(OpenMapVanillaInteriors) do
		local d = OM.data[p.c]
		local x1, y1 = OM.ToWorld(d, p.x, p.y)
		local x2, y2 = x1 + p.w * d.ws, y1 + p.h * d.ws
		local below = OM.UNDERGROUND[p.key]
		OM.ShowPlace(below and under or open, p, (a > 0 and x2 > vx1 and x1 < vx2 and y2 > vy1 and y1 < vy2)
			and a * (below and OM.CITY_MINI or 1) or 0, "Interiors\\" .. p.key .. "Inside_")
	end
end
