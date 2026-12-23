--------------------------------------------------------------------------------
-- The capitals' own maps (OpenMap's way): each city's map, cut to the city
-- (Tiles/Cities/<City>_<i>_<j>, 4 x 3 tiles of its 1002 x 668
-- map), fades in over its zone's painting of it as the view closes in on it
-- (CITY_FADE: shares of the zoom where the city fills the view), with its
-- continent. They lie over the minimap, which shows through a city in the open as
-- it comes in, half at most: the city's own map leads (CITY_MINI, OpenMap's).
-- Undercity and Ironforge lie under the ground the minimap shows, so theirs stay
-- whole, and the minimap of their insides goes over them, as much (Interiors.lua).
--------------------------------------------------------------------------------

local OM = OpenMapVanilla
local S = OM.state

OM.CITY_FADE = { 0.2, 0.4 }     -- from a fifth of the zoom where the city fills the view to two fifths (~3 wheel steps)
OM.CITY_MINI = 0.5              -- the most the minimap shows over a city's own map (at the closest zoom)
local CITY_FILES = { Stormwind = true, Ogrimmar = true, Ironforge = true, ThunderBluff = true, Darnassis = true,
	Undercity = true }
OM.UNDERGROUND = { Undercity = true, Ironforge = true }

local cities
local function Cities()
	if cities then return cities end
	cities = {}
	for _, d in pairs(OM.data) do
		for _, z in ipairs(d.zones) do
			if CITY_FILES[z.file] then
				local f = OM.Layer(45)
				OM.tinsert(cities, { d = d, z = z, frame = f, under = OM.UNDERGROUND[z.file] })
			end
		end
	end
	return cities
end

-- one city's tiles at opacity a (0: hidden; made the first time it shows)
local function ShowCity(c, a)
	if a <= 0.003 then
		if c.shown then
			for _, t in ipairs(c.tex) do t:Hide() end
			c.shown = nil
		end
		return
	end
	if not c.tex then
		c.tex = {}
		for k = 0, 11 do
			local j = OM.floor(k / 4)
			local i = k - 4 * j
			local t = c.frame:CreateTexture(nil, "ARTWORK")
			t:SetTexture(OM.TILE_DIR .. "Cities\\" .. c.z.file .. "_" .. i .. "_" .. j)
			t.i, t.j = i, j
			c.tex[k + 1] = t
			S.textures = S.textures + 1
		end
	end
	local Z = S.zoom
	if c.laid ~= Z then
		local d, z = c.d, c.z
		local x, y = OM.ToWorld(d, z.ux, z.uy)
		local tw, th = 256 / OM.DW * z.uw * d.ws * Z, 256 / OM.DH * z.uh * d.ws * Z
		for _, t in ipairs(c.tex) do
			t:SetPoint("TOPLEFT", OM.canvas, "TOPLEFT", x * Z + t.i * tw, -y * Z - t.j * th)
			t:SetWidth(tw)
			t:SetHeight(th)
		end
		c.laid = Z
	end
	if c.alpha ~= a or not c.shown then
		for _, t in ipairs(c.tex) do
			t:SetAlpha(a)
			t:Show()
		end
		c.alpha, c.shown = a, true
	end
end

-- every city by the view: in view and faded in, or hidden
function OM.UpdateCities()
	local Z = S.zoom
	local mini = OM.Smooth(OM.MINI_FADE, Z / S.fit)
	local vx1, vx2 = S.cx - S.w / 2 / Z, S.cx + S.w / 2 / Z
	local vy1, vy2 = S.cy - S.h / 2 / Z, S.cy + S.h / 2 / Z
	for _, c in ipairs(Cities()) do
		local d, z = c.d, c.z
		local x1, y1 = OM.ToWorld(d, z.ux, z.uy)
		local x2, y2 = x1 + z.uw * d.ws, y1 + z.uh * d.ws
		local a = 0
		if S.fade > 0 and x2 > vx1 and x1 < vx2 and y2 > vy1 and y1 < vy2 then
			-- (the zoom where the city's map fills the view)
			local fill = math.min(S.w / (x2 - x1), S.h / (y2 - y1))
			a = S.fade * OM.Smooth({ OM.CITY_FADE[1] * fill, OM.CITY_FADE[2] * fill }, Z)
			if not c.under then a = a * (1 - OM.CITY_MINI * mini) end
		end
		ShowCity(c, a)
	end
end
