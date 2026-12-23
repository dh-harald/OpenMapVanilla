--------------------------------------------------------------------------------
-- The baked map: a pyramid of 256-px tiles per continent (Data/Tiles.lua lists
-- them). Level s is s px a continent unit. The
-- coarse levels have every tile; from 8 up only the tiles with land (the sea is
-- the finest complete level, under them); the finest (32) only over Orgrimmar.
-- Only the tiles in view and one more each side (there before panning brings them in) are shown,
-- from a pool per level; under them always the coarsest level, whole: what shows until the client
-- has loaded a new tile. (A tile's file name
-- carries its continent: Unreal Azeroth knows a texture by its name alone.) Both continents are
-- laid on the world map's canvas where they sit on it (d.wx, d.wy, d.ws), faded
-- in together (S.fade); the Eastern Kingdoms over Kalimdor where they overlap
-- (the sea between them, where each fades out at its frame).
--------------------------------------------------------------------------------

local OM = OpenMapVanilla
local S = OM.state
local floor, ceil = OM.floor, OM.ceil

-- screen pixels per UI unit at scale 1 (the UI is 768 units tall)
-- (the gxResolution setting, else the client's list of resolutions at its current one)
local function ScreenPx()
	if S.screenPx then return S.screenPx end
	local res = GetCVar and GetCVar("gxResolution")
	if (not res or res == "") and GetScreenResolutions and GetCurrentResolution then
		local list = { GetScreenResolutions() }
		res = list[GetCurrentResolution() or 0]
	end
	local _, _, h = string.find(res or "", "%d+x(%d+)")
	S.screenPx = (tonumber(h) or 768) / 768
	return S.screenPx
end
OM.ScreenPx = ScreenPx

-- a continent's tile set, once: per level its frame, its tiles' keys, whether it has them all, its pool
local function TileSet(d)
	if d.tset ~= nil then return d.tset end
	local t = OpenMapVanillaTiles and OpenMapVanillaTiles[d.file]
	d.tset = false
	if not t then return false end
	local set = { levels = t.levels, tile = t.tile, lv = {} }
	for n, s in ipairs(t.levels) do
		local f = OM.Layer(2 + 10 * (d.id == 2 and 1 or 0) + n)
		local nx, ny, count = ceil(OM.DW * s / t.tile), ceil(OM.DH * s / t.tile), 0
		for _ in pairs(t[s]) do count = count + 1 end
		set.lv[s] = { frame = f, has = t[s], full = count == nx * ny, count = count, nx = nx, ny = ny,
			span = t.tile / s, on = {}, laid = {}, pool = {}, dir = OM.TILE_DIR .. d.file .. "\\" .. d.file .. "_" .. s .. "_" }
		set.lv[s].d = d
		-- (the client's own of them: Client.lua)
		set.lv[s].own = t.own and t.own[s]
		set.lv[s].ownDir = "Interface\\AddOns\\" .. (OM.CLIENT_ADDON or "") .. "\\Tiles\\" .. (OM.CLIENT or "") .. "_" .. d.file .. "_" .. s .. "_"
	end
	d.tset = set
	return set
end

-- one level's tiles over continent rect x1..x2, y1..y2 and one round it (nil: none of them), at opacity a
local function ShowLevel(L, x1, y1, x2, y2, a)
	local d, span, keep, canvas = L.d, L.span, {}, OM.canvas
	local Z, ox, oy = S.zoom * d.ws, d.wx * S.zoom, d.wy * S.zoom   -- (px a continent unit, its corner)
	if x1 then
		local i1, i2 = math.max(0, floor(x1 / span) - 1), math.min(L.nx - 1, floor(x2 / span) + 1)
		local j1, j2 = math.max(0, floor(y1 / span) - 1), math.min(L.ny - 1, floor(y2 / span) + 1)
		for i = i1, i2 do
			for j = j1, j2 do
				local key = i * 256 + j
				if L.has[key] then
					local t = L.on[key]
					if not t then
						t = table.remove(L.pool)
						if not t then
							t = L.frame:CreateTexture(nil, "BACKGROUND")
							S.textures = S.textures + 1
						end
						t:SetTexture((L.own and L.own[key] and L.ownDir or L.dir) .. i .. "_" .. j)
						t.omA = nil
						L.laid[key] = nil
						L.on[key] = t
					end
					if L.laid[key] ~= Z then
						t:SetPoint("TOPLEFT", canvas, "TOPLEFT", ox + i * span * Z, -oy - j * span * Z)
						t:SetWidth(span * Z)
						t:SetHeight(span * Z)
						L.laid[key] = Z
					end
					if t.omA ~= a then
						t:SetAlpha(a)
						t.omA = a
					end
					t:Show()
					keep[key] = true
					S.tiles = S.tiles + 1
				end
			end
		end
	end
	for key, t in pairs(L.on) do
		if not keep[key] then
			t:Hide()
			L.on[key], L.laid[key] = nil, nil
			OM.tinsert(L.pool, t)
		end
	end
end

-- a continent's level for this zoom: the coarsest whose pixels are as fine as the screen's (or the
-- finest); under a level with only some tiles, the finest complete level (the sea), and the level just
-- below it where it covers less than that one (32 only over Orgrimmar: 16 round it)
local function UpdateContinent(d, a)
	local set = TileSet(d)
	if not set then return end
	-- the view on this continent's map, in its units (none: nothing of it in view, or faded out)
	local Z, k = S.zoom, d.ws
	local x1, x2 = (S.cx - S.w / 2 / Z - d.wx) / k, (S.cx + S.w / 2 / Z - d.wx) / k
	local y1, y2 = (S.cy - S.h / 2 / Z - d.wy) / k, (S.cy + S.h / 2 / Z - d.wy) / k
	if a <= 0 or x2 < 0 or x1 > OM.DW or y2 < 0 or y1 > OM.DH then
		for _, L in pairs(set.lv) do ShowLevel(L) end
		OM.UpdateMinimap(d)
		return
	end
	local need = Z * k * OM.view:GetEffectiveScale() * ScreenPx() * OM.TILE_QUALITY
	local pick
	for _, s in ipairs(set.levels) do
		pick = s
		if s >= need then break end
	end
	local under, below
	if not set.lv[pick].full then
		for _, s in ipairs(set.levels) do
			if s < pick then
				below = s
				if set.lv[s].full then under = s end
			end
		end
		local P, B = set.lv[pick], below and set.lv[below]
		if below == under or (B and P.count >= 0.9 * B.count * (pick / below) * (pick / below)) then below = nil end
	end
	if d == S.cont then S.level = pick end
	local base = set.levels[1]
	for s, L in pairs(set.lv) do
		if s == pick or s == under or s == below then
			ShowLevel(L, x1, y1, x2, y2, a)
		elseif s == base then
			-- (faded in later than the tiles over it, which are to look as they do alone)
			ShowLevel(L, 0, 0, OM.DW, OM.DH, a * a * a)
		else
			ShowLevel(L)
		end
	end
	local mini = OM.Smooth(OM.MINI_FADE, S.zoom / S.fit)
	OM.UpdateMinimap(d, a * mini, x1, y1, x2, y2)
	if d == S.cont then S.mini = mini end
end

function OM.UpdateTiles()
	S.tilesX, S.tilesY = S.cx, S.cy
	local t0 = OM.clock()
	S.tiles, S.miniTiles = 0, 0
	for _, d in pairs(OM.data) do UpdateContinent(d, S.map and 0 or S.fade) end
	OM.UpdateOwnMaps()
	OM.UpdateIsland()
	OM.UpdateCities()
	OM.UpdateInteriors()
	OM.UpdateCaves()
	OM.UpdateOverlays()
	S.layoutMs = OM.clock() - t0
end
