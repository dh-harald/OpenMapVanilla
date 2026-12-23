--------------------------------------------------------------------------------
-- The player: read from the game's map (SetMapToCurrentZone, GetPlayerMapPosition:
-- the zone's map, 0..1), shown as the minimap's arrow turned the way you face.
--------------------------------------------------------------------------------

local OM = OpenMapVanilla
local S = OM.state

local ARROW = 24                -- the arrow's size (UI units)
local pin = OM.Layer(200)               -- (over pfQuest's nodes: 112 and up)
-- (the texture turned inside a square 1.41 times its own, so its corners stay in it)
pin:SetWidth(ARROW * 1.4142)
pin:SetHeight(ARROW * 1.4142)
local tex = pin:CreateTexture(nil, "OVERLAY")
tex:SetAllPoints(pin)
tex:SetTexture("Interface\\Minimap\\MinimapArrow")
pin:Hide()

-- the way you face (radians, counter-clockwise from north): the client's, else the minimap arrow's
-- (1.12 has no GetPlayerFacing; its minimap draws the arrow as a model that knows it)
local arrowModel
local function Facing()
	if GetPlayerFacing then
		local ok, f = pcall(GetPlayerFacing)
		if ok and type(f) == "number" then return f end
	end
	if arrowModel == nil then
		arrowModel = false
		local kids = { Minimap:GetChildren() }
		for _, v in ipairs(kids) do
			if v:IsObjectType("Model") and not v:GetName() then
				local ok, m = pcall(v.GetModel, v)
				if ok and type(m) == "string" and string.find(string.lower(m), "minimaparrow", 1, true) then
					arrowModel = v
					break
				end
			end
		end
	end
	if arrowModel then
		local ok, f = pcall(arrowModel.GetFacing, arrowModel)
		if ok and type(f) == "number" then return f end
	end
end

-- the arrow turned by `a` (counter-clockwise): its texture sampled from a square turned the other
-- way, of half side 0.5 / sqrt 2 (inside the texture whatever the turn). Without the eight-corner
-- SetTexCoord it stays pointing up.
local turns = true
local function Turn(a)
	if not turns or not a then return end
	local h = 0.35355
	local c, s = math.cos(a) * h, math.sin(a) * h
	-- corner (x, y) (y up) samples u = 0.5 + x c' + y s', v = 0.5 - (-x s' + y c') (c', s': unit cos, sin)
	local ok = pcall(tex.SetTexCoord, tex,
		0.5 - c + s, 0.5 - s - c,       -- upper left (-1, 1)
		0.5 - c - s, 0.5 - s + c,       -- lower left (-1, -1)
		0.5 + c + s, 0.5 + s - c,       -- upper right (1, 1)
		0.5 + c - s, 0.5 + s + c)       -- lower right (1, -1)
	if not ok then
		turns = false
		tex:SetTexCoord(0, 1, 0, 1)
	end
end

-- the player's zone and place in it; leaves the current map on the player's zone, so it
-- is skipped while Blizzard's map is open
function OM.ReadPlayer()
	if WorldMapFrame and WorldMapFrame:IsVisible() then return end
	SetMapToCurrentZone()
	local x, y = GetPlayerMapPosition("player")
	local c, file = GetCurrentMapContinent(), GetMapInfo()
	S.player, S.inMap = nil, nil
	file = file and string.lower(file)
	-- (a map off the continents: by its file, or by its id, the continent there less one: Unreal Azeroth
	-- gives no file in Winter Veil Vale, nor a place; you're on it without those too)
	local d = OM.data[c]
	for _, m in ipairs(OM.maps) do
		if m.zones[1].lfile == file or (m.id and c == m.id + 1) then
			d, S.inMap, file = m, m, m.zones[1].lfile
		end
	end
	if not d or not x or (x == 0 and y == 0) then return end
	for _, z in ipairs(d.zones) do
		if z.lfile == file then
			S.player = { d = d, z = z, x = x, y = y }
			return
		end
	end
end

function OM.PlacePlayer()
	local pl = S.player
	if not pl or not S.live then
		pin:Hide()
		return
	end
	local x, y = OM.ToWorld(pl.d, pl.z.ux + pl.x * pl.z.uw, pl.z.uy + pl.y * pl.z.uh)
	-- (grown with the zoom as the pins are: its anchor offset is in its own, scaled units)
	local k = OM.IconScale()
	if pin.k ~= k then
		pin:SetScale(k)
		pin.k = k
	end
	pin:ClearAllPoints()
	pin:SetPoint("CENTER", OM.canvas, "TOPLEFT", x * S.zoom / k, -y * S.zoom / k)
	pin:Show()
end

-- (turned with you, every frame the map is up)
pin:SetScript("OnUpdate", function()
	local f = Facing()
	if f ~= pin.facing then
		pin.facing = f
		Turn(f)
	end
end)

-- frame the player's zone, or the map off the continents the player is on
function OM.ShowPlayer()
	local pl = S.player
	if not pl then
		if S.inMap then return OM.ShowMap(S.inMap) end
		OM.Print("No position here (an instance, or Blizzard's map is open).")
		return
	end
	local d, z = pl.d, pl.z
	if d.map then return OM.ShowMap(d) end
	S.ease, S.map = nil, nil
	S.fit = math.min(S.w / OM.DW, S.h / OM.DH)
	S.zoom = math.min(S.fit * OM.MAX_ZOOM, math.min(S.w / (z.uw * d.ws), S.h / (z.uh * d.ws)) * 0.95)
	S.cx, S.cy = OM.ToWorld(d, z.ux + pl.x * z.uw, z.uy + pl.y * z.uh)
	OM.Clamp()
	OM.Relayout()
end
