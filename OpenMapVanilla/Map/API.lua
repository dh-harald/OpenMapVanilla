--------------------------------------------------------------------------------
-- The public API: OpenMapVanilla.API (API.md). Other addons put their pins and
-- lines on this map with it, and the plugins here (Plugins/) use it the same way.
--
--   places   a zone or continent by its map file ("Durotar"), its name (English, or the
--            client's language with LibHereBeDragons-1.0 loaded) or a LibHereBeDragons-1.0
--            mapID, and 0..1 on its map; or world points (API:WorldPoint...)
--   pins     an owner's frames, placed with the view (in view only; with the continents)
--   lines    an owner's dotted lines, growing with the zoom
--   events   Update (each layout and a few times a second while the map is up), Show,
--            Hide, Click (a click on the map; return true to keep the map from zooming)
--
-- A function given to it that fails is reported once and skipped, not breaking the map.
--------------------------------------------------------------------------------

local OM = OpenMapVanilla
local S = OM.state

local API = { version = 1 }
OM.API = API

local reported = {}
OM.Call = function(fn, a1, a2, a3, a4, a5)
	if not fn then return end
	local ok, r = pcall(fn, a1, a2, a3, a4, a5)
	if ok then return r end
	if not reported[fn] then
		reported[fn] = true
		OM.Print("an addon's map function failed: " .. tostring(r))
	end
end
local Call = OM.Call

--------------------------------------------------------------------------------
-- Places
--------------------------------------------------------------------------------

local places                    -- lower-case map file or name -> { d, z } (z nil: the continent)

-- (the zones aren't the same any more: Client.lua)
function OM.ForgetPlaces() places = nil end

local function HBD()
	return LibStub and LibStub("LibHereBeDragons-1.0", true)
end

local function Resolve(where)
	if not places then
		places = {}
		for _, d in pairs(OM.data) do
			places[string.lower(d.file)] = { d }
			places[string.lower(d.name)] = { d }
			for _, z in ipairs(d.zones) do
				places[z.lfile] = { d, z }
				places[string.lower(z.name)] = { d, z }
			end
		end
		for _, d in ipairs(OM.maps) do
			places[string.lower(d.file)] = { d, d.zones[1] }
			places[string.lower(d.name)] = { d, d.zones[1] }
		end
	end
	local hbd = HBD()
	if type(where) == "number" then
		where = hbd and hbd:GetMapFileFromID(where)
	end
	if type(where) ~= "string" then return end
	local key = string.lower(where)
	local r = places[key]
	if not r and hbd then
		-- (a name in the client's language)
		local id = hbd:GetMapIDFromZoneName(where)
		local file = id and hbd:GetMapFileFromID(id)
		r = file and places[string.lower(file)]
		if r then places[key] = r end
	end
	if r then return r[1], r[2] end
end

-- a zone's or city's map file by its area id (AreaTable.dbc: what quest databases name zones by),
-- or nil where it has no map of its own here
function API:AreaFile(area)
	return OpenMapVanillaAreas[area]
end

-- every one of them: area id -> map file (don't change the table)
function API:GetAreas()
	return OpenMapVanillaAreas
end

-- a place's point (0..1 on its map) on the world (world units), or nil
function API:WorldPoint(where, x, y)
	local d, z = Resolve(where)
	if not d or type(x) ~= "number" or type(y) ~= "number" then return end
	if z then return OM.ToWorld(d, z.ux + x * z.uw, z.uy + y * z.uh) end
	return OM.ToWorld(d, x * OM.DW, y * OM.DH)
end

-- yards from a continent map's top-left, y down (LibHereBeDragons-1.0's world coordinates on these
-- clients; instance 1 Kalimdor, 0 the Eastern Kingdoms) on the world
function API:WorldPointFromYards(instance, x, y)
	return OM.FromYards(instance, x, y)
end

-- a world point's zone (by the zones' borders; a city over its zone), else its continent: map file, name,
-- x, y (0..1 on its map), continent (1 Kalimdor, 2 the Eastern Kingdoms; a map off them: the game's map id)
function API:ZoneAt(wx, wy)
	if type(wx) ~= "number" or type(wy) ~= "number" then return end
	local d = OM.ContinentAt(wx)
	local px, py = OM.ToContinent(d, wx, wy)
	local z = OM.ZoneAt(d, px, py)
	if z then return z.file, z.name, (px - z.ux) / z.uw, (py - z.uy) / z.uh, d.id end
	return d.file, d.name, px / OM.DW, py / OM.DH, d.id
end

-- The zones' maps overlap, and quest databases name a place there once for every map it is on. coords:
-- one creature's or object's places as pfQuest's and VMaNGOS's databases have them, { x, y (0..100), area id }
-- each. Returns the ones that are on the map as another zone's already, { ["area|x|y"] = true }: of the
-- same spot's, the one whose zone it is in stays. Kept for as long as coords is the same table (read only).
local doubles = setmetatable({}, { __mode = "k" })
local SAME = 12 * OM.DW / OM.WORLD_YW           -- 12 yards: both are rounded to a tenth of a percent of their map

function API:GetDoubles(coords)
	local out = doubles[coords]
	if out then return out end
	out = {}
	doubles[coords] = out
	local pts, cells, first, several = {}, {}, nil, false
	for _, c in pairs(coords) do
		local file = type(c) == "table" and OpenMapVanillaAreas[c[3]]
		local wx, wy = nil, nil
		if file then wx, wy = API:WorldPoint(file, c[1] / 100, c[2] / 100) end
		if wx then
			first = first or c[3]
			several = several or c[3] ~= first
			OM.tinsert(pts, { c = c, file = file, x = wx, y = wy })
		end
	end
	if not several then return out end
	for _, p in ipairs(pts) do
		p.own = API:ZoneAt(p.x, p.y) == p.file
		p.cell = OM.floor(p.x / SAME) * 65536 + OM.floor(p.y / SAME)
		cells[p.cell] = cells[p.cell] or {}
		OM.tinsert(cells[p.cell], p)
	end
	for _, p in ipairs(pts) do
		for i = -1, 1 do
			for j = -1, 1 do
				for _, q in ipairs(cells[p.cell + i * 65536 + j] or {}) do
					local dx, dy = p.x - q.x, p.y - q.y
					if q.c[3] ~= p.c[3] and dx * dx + dy * dy <= SAME * SAME
						and (q.own and not p.own or q.own == p.own and q.c[3] < p.c[3]) then
						out[p.c[3] .. "|" .. p.c[1] .. "|" .. p.c[2]] = true
					end
				end
			end
		end
	end
	return out
end

-- the world point under the cursor, and whether the cursor is over the map
function API:GetCursorPoint()
	local vx, vy, over = OM.CursorInView()
	return S.cx + (vx - S.w / 2) / S.zoom, S.cy + (vy - S.h / 2) / S.zoom, over and OM.win:IsShown() and true or false
end

function API:IsShown()
	return OM.win:IsShown() and true or false
end

-- the view: centre (world units), zoom (screen units a world unit), and how far it has
-- faded from the world map to the continents' (0..1)
function API:GetView()
	return S.cx, S.cy, S.zoom, S.fade
end

--------------------------------------------------------------------------------
-- Pins
--------------------------------------------------------------------------------

local pinLayer = OM.Layer(70)
local pins = {}                 -- frame -> { owner, wx, wy, level, giveBack, anchored, x, y }
local owned = {}                -- owner -> { frame = true }

-- 1.12: a layer in it for each frame level (OM.Layer says why), up to the highest pins are on
local TOP = 85
local steps
if not OM.UA then
	steps = {}
	for i = 1, TOP do steps[i] = OM.NewLayer(pinLayer, pinLayer:GetFrameLevel() + i) end
end

-- the frame on the pins' layer, at its level
local function Adopt(frame, p)
	local to = steps and steps[math.max(1, math.min(TOP, p.level - pinLayer:GetFrameLevel()))] or pinLayer
	if frame:GetParent() == to then return end
	frame:SetParent(to)
	frame:SetFrameLevel(p.level)
	p.anchored = nil
	-- (1.12 leaves one from a hidden parent unseen until it's shown anew)
	if steps then frame:Hide() end
end

-- (the layer is scaled with the zoom, OM.IconScale: a pin's anchor offset is in its own, scaled units)
local function PlacePin(frame, p)
	if not OM.InView(p.wx, p.wy, 1.1) then
		frame:Hide()
		return
	end
	Adopt(frame, p)
	local z = S.zoom / (pinLayer.k or 1)
	local x, y = p.wx * z, -p.wy * z
	-- (its own anchors are cleared once: on 1.12 that's ten times the time of the rest)
	if not p.anchored then frame:ClearAllPoints() end
	if not p.anchored or p.x ~= x or p.y ~= y then
		frame:SetPoint("CENTER", OM.canvas, "TOPLEFT", x, y)
		p.anchored, p.x, p.y = true, x, y
	end
	frame:Show()
end

-- a frame of the owner's at a world point. opts: level (over the pins' layer, 1..), keepLevel (the
-- frame keeps its own level), giveBack (a frame it goes back to while this map is closed)
function API:AddPinWorld(owner, frame, wx, wy, opts)
	if owner == nil or type(frame) ~= "table" or not frame.SetPoint
		or type(wx) ~= "number" or type(wy) ~= "number" then
		return false
	end
	local p = pins[frame]
	if p and p.owner ~= owner and owned[p.owner] then owned[p.owner][frame] = nil end
	p = p or {}
	p.owner, p.wx, p.wy = owner, wx, wy
	p.level = opts and opts.keepLevel and frame:GetFrameLevel() or pinLayer:GetFrameLevel() + (opts and opts.level or 1)
	p.giveBack = opts and opts.giveBack
	pins[frame] = p
	owned[owner] = owned[owner] or {}
	owned[owner][frame] = true
	Adopt(frame, p)
	if S.live and OM.win:IsShown() then PlacePin(frame, p) else frame:Hide() end
	return true
end

-- ... at a place's point; false where the place isn't on this map
function API:AddPin(owner, frame, where, x, y, opts)
	local wx, wy = self:WorldPoint(where, x, y)
	if not wx then return false end
	return self:AddPinWorld(owner, frame, wx, wy, opts)
end

function API:RemovePin(owner, frame)
	local p = pins[frame]
	if not p or p.owner ~= owner then return end
	pins[frame] = nil
	if owned[owner] then owned[owner][frame] = nil end
	frame:Hide()
	if p.giveBack then frame:SetParent(p.giveBack) end
end

function API:RemoveAllPins(owner)
	local list = owned[owner]
	if not list then return end
	for frame in pairs(list) do self:RemovePin(owner, frame) end
end

-- the owner's pins: frame -> true (don't change the table)
function API:GetPins(owner)
	return owned[owner] or {}
end

-- the pin under view point (vx, vy), or nil
function OM.PinAt(vx, vy)
	local k = pinLayer.k or 1
	for frame, p in pairs(pins) do
		if OM.InView(p.wx, p.wy, 1.1) and frame:IsVisible() then
			local x, y = (p.wx - S.cx) * S.zoom + S.w / 2, (p.wy - S.cy) * S.zoom + S.h / 2
			if math.abs(x - vx) <= frame:GetWidth() * k / 2 and math.abs(y - vy) <= frame:GetHeight() * k / 2 then
				return frame
			end
		end
	end
end

--------------------------------------------------------------------------------
-- Lines
--------------------------------------------------------------------------------

local DOT = "Interface\\AddOns\\OpenMapVanilla\\Media\\OpenMapVanillaDot"
local lines = {}                -- owner -> id -> { pts, style, dots } or, solid, { pts, style, set, owner, id }
local solids = {}               -- owner -> group -> its solid lines' set (Strokes.lua)

local function SolidSet(owner, style)
	local group = style.group or ""
	solids[owner] = solids[owner] or {}
	local set = solids[owner][group]
	if not set then
		set = OM.Strokes(57, style.max or 2500)
		solids[owner][group] = set
	end
	return set
end

-- a dotted line of the owner's through world points ({ x, y } each; false breaks it there).
-- style: r, g, b, a (0..1), size and spacing (screen units at a zone's zoom; they grow with
-- it), clear (screen units left free at each point, for pins), max (dots at most: further
-- apart past it), texture (a round dot of this addon's)
-- or solid: one continuous line, size wide. Then grow (wider by this: a highlight), max (stamps at most
-- for all of the owner's solid lines of one group: they're widened to maxSize to still touch), group, and
-- onEnter(owner, id, spot, wx, wy), again as the cursor slides along it, and onLeave(owner, id, spot):
-- the mouse within hit / 2 of it and on no pin; spot is a frame there, for a tooltip
function API:SetLineWorld(owner, id, pts, style)
	if owner == nil or id == nil or type(pts) ~= "table" then return false end
	lines[owner] = lines[owner] or {}
	local l = lines[owner][id]
	style = style or {}
	if l and (l.set ~= nil) ~= (style.solid and true or false) then
		self:RemoveLine(owner, id)
		l = nil
	end
	if style.solid then
		local set = SolidSet(owner, style)
		if l and l.set ~= set then l.set:Remove(l) end
		l = l or { owner = owner, id = id }
		l.pts, l.style, l.set = pts, style, set
		set:Add(l)
		lines[owner][id] = l
		return true
	end
	local texture = style.texture or DOT
	if not l or l.texture ~= texture or l.size ~= (style.size or 4) then
		if l then
			l.dots:Begin()
			l.dots:End()
		end
		l = { texture = texture, size = style.size or 4 }
		l.dots = OM.Dots(58, texture, l.size)
		lines[owner][id] = l
	end
	l.pts, l.style = pts, style
	return true
end

-- another style for a line that's there, its points kept (a solid line's is seen at once and cheap:
-- for a highlight)
function API:SetLineStyle(owner, id, style)
	local l = lines[owner] and lines[owner][id]
	if not l or type(style) ~= "table" then return false end
	if not l.set or not style.solid or (style.group or "") ~= (l.style.group or "") then
		return self:SetLineWorld(owner, id, l.pts, style)
	end
	l.style = style
	l.set:Restyle(l)
	return true
end

-- ... through places' points ({ where, x, y } each)
function API:SetLine(owner, id, points, style)
	if type(points) ~= "table" then return false end
	local pts = {}
	for i = 1, table.getn(points) do
		local p = points[i]
		local wx, wy
		if type(p) == "table" then wx, wy = self:WorldPoint(p[1], p[2], p[3]) end
		pts[i] = wx and { wx, wy } or false
	end
	return self:SetLineWorld(owner, id, pts, style)
end

function API:RemoveLine(owner, id)
	local l = lines[owner] and lines[owner][id]
	if not l then return end
	lines[owner][id] = nil
	if l.set then
		l.set:Remove(l)
		OM.StrokeGone(l)
	else
		l.dots:Begin()
		l.dots:End()
	end
end

function API:CountLines(owner)
	local n = 0
	for _ in pairs(lines[owner] or {}) do n = n + 1 end
	return n
end

function API:RemoveAllLines(owner)
	if not lines[owner] then return end
	for id in pairs(lines[owner]) do self:RemoveLine(owner, id) end
end

local function DrawLine(l)
	local st, pts, dots = l.style, l.pts, l.dots
	dots:Begin()
	if S.fade > 0.02 then
		local n = table.getn(pts)
		local total = 0
		for i = 2, n do
			local a, b = pts[i - 1], pts[i]
			if a and b then
				local dx, dy = b[1] - a[1], b[2] - a[2]
				total = total + math.sqrt(dx * dx + dy * dy)
			end
		end
		local max = st.max or 800
		local step = math.max(st.spacing or 8, total * S.zoom / max / dots.scale)
		for i = 2, n do
			local a, b = pts[i - 1], pts[i]
			if a and b then
				dots:Line(a[1], a[2], b[1], b[2], st.r or 1, st.g or 1, st.b or 1, st.a or 1, step, st.clear or 0, max)
			end
		end
	end
	dots:End()
end

--------------------------------------------------------------------------------
-- Areas
--------------------------------------------------------------------------------

local areas = {}                -- owner -> id -> { rects, style, owner, id } (Patches.lua)

-- a shape of rectangles, { x1, y1, x2, y2 (world units), u1, u2, v1, v2 (of the texture) } each.
-- style: texture, r, g, b, a, hidden (kept, not shown), onEnter(owner, id, spot, wx, wy),
-- onLeave(owner, id, spot), onClick(owner, id, button) (true keeps the map from zooming) and cells
-- ({ x1, y1, x2, y2 } each: where the mouse is on it; the rectangles without)
function API:SetArea(owner, id, rects, style)
	if owner == nil or id == nil or type(rects) ~= "table" or type(style) ~= "table" then return false end
	areas[owner] = areas[owner] or {}
	local a = areas[owner][id]
	if not a then
		a = OM.SpareArea()
		if a then
			OM.KeepArea(a)
		else
			a = {}
			OM.AddArea(a)
		end
		a.owner, a.id = owner, id
		areas[owner][id] = a
	end
	if a.rects ~= rects then OM.SetAreaRects(a, rects) end
	OM.SetAreaStyle(a, style)
	if S.live and OM.win:IsShown() then OM.UpdateArea(a) end
	return true
end

function API:SetAreaStyle(owner, id, style)
	local a = areas[owner] and areas[owner][id]
	if not a or type(style) ~= "table" then return false end
	OM.SetAreaStyle(a, style)
	if S.live and OM.win:IsShown() then OM.UpdateArea(a) end
	if style.hidden then OM.StrokeGone(a) end
	return true
end

function API:RemoveArea(owner, id)
	local a = areas[owner] and areas[owner][id]
	if not a then return end
	OM.StrokeGone(a)
	areas[owner][id] = nil
	OM.RemoveArea(a)
end

function API:RemoveAllAreas(owner)
	for id in pairs(areas[owner] or {}) do self:RemoveArea(owner, id) end
end

--------------------------------------------------------------------------------
-- Frames over the map
--------------------------------------------------------------------------------

-- a frame (a menu or panel of the game's map) to another parent, strata and level, the frames in it keeping
-- their places over it; the same takes it back. Over this map, under its borders' buttons:
-- OpenMapVanillaFrame, its strata, API:TopLevel()
function API:MoveFrame(f, parent, strata, level)
	local list, levels = {}, {}
	local function Collect(g)
		OM.tinsert(list, g)
		OM.tinsert(levels, g:GetFrameLevel())
		for _, child in ipairs({ g:GetChildren() }) do Collect(child) end
	end
	Collect(f)
	local by = level - levels[1]
	f:SetParent(parent)
	-- (1.12 calls some frames' "UNKNOWN", and doesn't take it back: the parent's then. Each frame in it too:
	-- Unreal Azeroth's don't go with it, and OM.SetStrata had moved them: left under the map, unseen)
	if strata == "UNKNOWN" then strata = parent:GetFrameStrata() end
	for _, g in ipairs(list) do g:SetFrameStrata(strata) end
	for i, g in ipairs(list) do g:SetFrameLevel(math.max(0, levels[i] + by)) end
	-- (1.12 leaves one from a hidden parent unseen until it's shown anew)
	if f:IsShown() and not f:IsVisible() and parent:IsVisible() then
		f:Hide()
		f:Show()
	end
end

-- the frame level over everything on the map
function API:TopLevel()
	return OM.base + 130
end

--------------------------------------------------------------------------------
-- Events
--------------------------------------------------------------------------------

local events = { Update = {}, Show = {}, Hide = {}, Click = {} }

-- fn(owner) for Update, Show, Hide; fn(owner, button, info) for Click, info: zone (map file),
-- name, x, y (0..1 on it), continent, wx, wy (world units); true keeps the map from zooming
function API:RegisterCallback(owner, event, fn)
	if owner == nil or not events[event] or type(fn) ~= "function" then return false end
	events[event][owner] = fn
	return true
end

function API:UnregisterCallback(owner, event)
	if events[event] then events[event][owner] = nil end
end

-- redraw now (after changing pins or lines outside an Update)
function API:Refresh()
	if S.live and OM.win:IsShown() then OM.UpdateOverlays() end
end

OM.AddOverlay(function()
	for owner, fn in pairs(events.Update) do Call(fn, owner) end
	if S.fade < 0.02 then
		pinLayer:Hide()
	else
		pinLayer:Show()
		pinLayer:SetAlpha(S.fade)
		local k = OM.IconScale()
		if pinLayer.k ~= k then
			pinLayer:SetScale(k)
			pinLayer.k = k
		end
		for frame, p in pairs(pins) do PlacePin(frame, p) end
	end
	for _, list in pairs(lines) do
		for _, l in pairs(list) do
			if l.dots then DrawLine(l) end
		end
	end
	OM.UpdateAreas()
	OM.UpdateStrokes()
end)

-- (View.lua's OnMouseUp: a click, not a drag, before it zooms)
function OM.MapClick(button, vx, vy)
	local wx, wy = S.cx + (vx - S.w / 2) / S.zoom, S.cy + (vy - S.h / 2) / S.zoom
	local file, name, x, y, c = API:ZoneAt(wx, wy)
	local info = { zone = file, name = name, x = x, y = y, continent = c, wx = wx, wy = wy }
	local taken = OM.AreaClick(button)
	for owner, fn in pairs(events.Click) do
		if Call(fn, owner, button, info) then taken = true end
	end
	return taken
end

local onShow, onHide = OM.win:GetScript("OnShow"), OM.win:GetScript("OnHide")
OM.win:SetScript("OnShow", function()
	if onShow then onShow() end
	for owner, fn in pairs(events.Show) do Call(fn, owner) end
	OM.UpdateOverlays()
end)
OM.win:SetScript("OnHide", function()
	if onHide then onHide() end
	OM.StrokeGone()
	for frame, p in pairs(pins) do
		if p.giveBack then
			frame:Hide()
			frame:SetParent(p.giveBack)
		end
	end
	for owner, fn in pairs(events.Hide) do Call(fn, owner) end
end)
