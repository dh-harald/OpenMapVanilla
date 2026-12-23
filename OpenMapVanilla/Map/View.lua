--------------------------------------------------------------------------------
-- The view: zoom (eased, anchored at the cursor), pan (drag), the view's size (a
-- window or the whole screen) and the title line.
--
-- One canvas, in world units: the world map (World.lua), Blizzard's painting of
-- both continents, always under; the continents' stitched maps (Pyramid.lua)
-- on it where each sits, fading in as the view closes in (CONT_FADE: from where
-- the world fits the view), each fading out at its own frame (FEATHER). Zoomed
-- in, the view keeps to the band both continent maps cover, so their frames stay
-- out of sight.
--------------------------------------------------------------------------------

local OM = OpenMapVanilla
local S = OM.state
local DW, DH = OM.DW, OM.DH
local floor = OM.floor
local view, canvas, child, win = OM.view, OM.canvas, OM.child, OM.win

-- the continent a world point belongs to (their maps overlap over the sea between them), or the map off them
function OM.ContinentAt(wx)
	return OM.MapAt(wx) or OM.data[wx < DW / 2 and 1 or 2]
end

-- a continent point on the world map, and back
function OM.ToWorld(d, px, py)
	return d.wx + px * d.ws, d.wy + py * d.ws
end

function OM.ToContinent(d, wx, wy)
	return (wx - d.wx) / d.ws, (wy - d.wy) / d.ws
end

-- the band (world units, top and bottom) inside both continent maps' frames and their fades
local bandTop, bandBottom = 0, DH
for _, d in pairs(OM.data) do
	local f = OM.FEATHER * d.ws
	bandTop = math.max(bandTop, d.wy + f)
	bandBottom = math.min(bandBottom, d.wy + DH * d.ws - f)
end

local Smooth = OM.Smooth
local PAN_STEP = 32             -- panned this far (UI units), the tiles are looked at again

-- the centre where the map fills the view between lo and hi on that axis, or the middle of them where
-- they are smaller than the view
local function ClampAxis(c, lo, hi, along)
	local half = along / 2 / S.zoom
	if (hi - lo) * S.zoom <= along then return (lo + hi) / 2 end
	if c < lo + half then return lo + half end
	if c > hi - half then return hi - half end
	return c
end

-- (the vertical bounds go from the world map's to the continents' band as they fade in)
-- (zoomed in, some way west too, and closer in out over the sea past the north-west corner, Island.lua: whichever
-- of the two is nearer. Both open up gradually: zooming out there leads back to the map)
local WEST_OPENS, PASSAGE_OPENS = { 240, 140 }, { 120, 80 }       -- the view's width, world units
function OM.Clamp()
	local m = S.map
	if m then
		S.cx, S.cy = ClampAxis(S.cx, m.wx, m.wx + DW, S.w), ClampAxis(S.cy, m.wy, m.wy + DH, S.h)
		return
	end
	local a = Smooth(OM.CONT_FADE, S.zoom / S.fit)
	local w, h, cx, cy = S.w / S.zoom, S.h / S.zoom, S.cx, S.cy
	local west, p = OM.WEST * Smooth(WEST_OPENS, w), OM.PASSAGE
	S.cx = ClampAxis(cx, west, DW, S.w)
	S.cy = ClampAxis(cy, bandTop * a, DH + (bandBottom - DH) * a, S.h)
	local k = Smooth(PASSAGE_OPENS, w)
	if k <= 0 then return end
	local left, top = west + (p[1] - west) * k, bandTop + (p[2] - bandTop) * k
	if p[3] - left < w or p[4] - top < h then return end
	local x, y = ClampAxis(cx, left, p[3], S.w), ClampAxis(cy, top, p[4], S.h)
	if (x - cx) * (x - cx) + (y - cy) * (y - cy) < (S.cx - cx) * (S.cx - cx) + (S.cy - cy) * (S.cy - cy) then
		S.cx, S.cy = x, y
	end
end

-- panning: only the canvas moves
function OM.Place()
	canvas:SetPoint("TOPLEFT", child, "TOPLEFT", S.w / 2 - S.cx * S.zoom, S.cy * S.zoom - S.h / 2)
end

-- the zone at a continent point (a city over its zone), by the zones' own borders (Data/Borders.lua:
-- runs of 3 digits a row): their maps overlap, Mulgore's reaches far into the Barrens
function OM.ZoneAt(d, px, py)
	if d.map then return px >= 0 and px < DW and py >= 0 and py < DH and d.zones[1] or nil end
	local b, n = OpenMapVanillaBorders, 0
	local x, byte = floor(px * b.cells), string.byte
	local row = x >= 0 and px < DW and b[d.id].rows[floor(py * b.cells) + 1]
	if not row then return end
	for i = 1, string.len(row), 3 do
		if (byte(row, i) - 35) * 57 + byte(row, i + 1) - 35 > x then break end
		n = byte(row, i + 2) - 35
	end
	local z = n > 0 and d.byFile[b[d.id].zones[n]] or nil
	-- (a zone only this client has isn't in them: its map's rectangle, over what 1.12 has there)
	for _, o in ipairs(d.zones) do
		if o.unbordered and px >= o.ux and px < o.ux + o.uw and py >= o.uy and py < o.uy + o.uh then z = o end
	end
	return z
end

-- the title: the continent in the middle of the view, the zoom, the zone under the cursor and the point (px, py)
-- on its map. From the window's OnUpdate alone, always whole: a second, shorter one now and then made it jump about.
function OM.UpdateTitle(z, px, py)
	local text = string.format("OpenMap  -  %s  -  %.1fx", S.fade > 0 and S.cont.name or "World", S.zoom / S.fit)
	if z then
		-- (a map off the continents is its own only zone: named already)
		text = string.format("%s  -  %s%.1f, %.1f", text, S.map and "" or z.name .. "  ", (px - z.ux) / z.uw * 100, (py - z.uy) / z.uh * 100)
	end
	if text ~= S.title then
		S.title = text
		OM.title:SetText(text)
	end
end

function OM.Relayout()
	S.live = true
	S.fade = S.map and 1 or Smooth(OM.CONT_FADE, S.zoom / S.fit)
	S.cont = OM.ContinentAt(S.cx)
	canvas:SetWidth(((S.map and S.map.wx or 0) + DW) * S.zoom)
	canvas:SetHeight(DH * S.zoom)
	OM.Place()
	OM.ShowWorldArt(not S.map)
	OM.UpdateTiles()
	OM.PlacePlayer()
end

-- the cursor in view units from the view's top-left, and whether it is over the view
function OM.CursorInView()
	local x, y = GetCursorPosition()
	local s, left, top = view:GetEffectiveScale(), view:GetLeft(), view:GetTop()
	if not left or not top then return S.w / 2, S.h / 2, false end
	x, y = x / s - left, top - y / s
	return x, y, x >= 0 and x <= S.w and y >= 0 and y <= S.h
end

-- the zoom kept between the world fitting the view and MAX_ZOOM; past that over a cave, round the map
-- point under view point (vx, vy), until it is all up (OM.CaveZoomAt, Caves.lua)
local function Limit(z, vx, vy)
	local lo, hi = S.fit, S.fit * (S.map and S.map.deep or OM.MAX_ZOOM)
	if z > hi and vx and not S.map then
		local cz = OM.CaveZoomAt(S.cx + (vx - S.w / 2) / S.zoom, S.cy + (vy - S.h / 2) / S.zoom)
		if cz and cz > hi then hi = cz end
	end
	if z < lo then return lo elseif z > hi then return hi end
	return z
end

-- zoom to newZ at once, keeping the map point under view point (vx, vy) where it is
function OM.ZoomAt(newZ, vx, vy)
	newZ = Limit(newZ, vx, vy)
	local px = S.cx + (vx - S.w / 2) / S.zoom
	local py = S.cy + (vy - S.h / 2) / S.zoom
	S.zoom = newZ
	S.cx = px - (vx - S.w / 2) / newZ
	S.cy = py - (vy - S.h / 2) / newZ
	OM.Clamp()
	OM.Relayout()
end

-- ... or eased there (the window's OnUpdate steps it): a wheel turn, a click. Turns while it eases add up.
function OM.ZoomTo(newZ, vx, vy)
	S.ease = { z = Limit(newZ, vx, vy), vx = vx, vy = vy }
end

-- zoomed out as far as a map off the continents goes, and once more: the world map
local function Leave(newZ)
	if not S.map or S.ease or newZ >= S.zoom or S.zoom > S.fit * 1.001 then return false end
	OM.ShowWorld()
	return true
end

local function Ease(elapsed)
	local e = S.ease
	local k = math.min(1, elapsed * OM.ZOOM_SPEED)
	local z = S.zoom * math.exp(math.log(e.z / S.zoom) * k)
	-- (close enough: there)
	if math.abs(z / e.z - 1) < 0.003 then
		z = e.z
		S.ease = nil
	end
	OM.ZoomAt(z, e.vx, e.vy)
end

-- the world map, framed
function OM.ShowWorld()
	S.ease, S.drag, S.map = nil, nil, nil
	S.fit = math.min(S.w / DW, S.h / DH)
	S.zoom, S.cx, S.cy = S.fit, DW / 2, DH / 2
	OM.Clamp()
	OM.Relayout()
end

-- the view's size (UI units); the zoom kept as much past fitting the map as it was
function OM.SetViewSize(w, h)
	S.w, S.h = OM.floor(w), OM.floor(h)
	OM.SizeFrames()
	if S.live then
		local past = S.zoom / S.fit
		S.fit = math.min(S.w / DW, S.h / DH)
		S.zoom = S.fit * math.max(1, past)
		S.ease = nil
		OM.Clamp()
		OM.Relayout()
	end
end

-- the layer of the map and everything in it. Full screen it's the game's own map's: over the action bars,
-- the experience bar's marks (DIALOG); in a window under the game's questions (DIALOG)
function OM.SetStrata(strata)
	local function Set(f)
		f:SetFrameStrata(strata)
		for _, child in ipairs({ f:GetChildren() }) do
			-- (a frame's children go with it: only where they didn't)
			if child:GetFrameStrata() ~= strata then Set(child) end
		end
	end
	if win:GetFrameStrata() ~= strata then Set(win) end
end

-- the whole screen, as vanilla's own world map (WorldMapFrame) is shown, or a window.
-- (UIParent's size from its edges: on Unreal Azeroth GetWidth gives 1365 at a 0.712 scale while its
-- right edge is at 1918 and a frame's size is drawn in those unscaled units; on 1.12 they agree)
function OM.SetFullScreen(on)
	S.full = on and true or nil
	OM.SetStrata(S.full and "FULLSCREEN" or "HIGH")
	OM.PlaceWindow()
	local u = UIParent
	local left, top, right, bottom = OM.BorderSize()
	local w = (u:GetRight() or u:GetWidth()) - (u:GetLeft() or 0) - left - right
	local h = (u:GetTop() or u:GetHeight()) - (u:GetBottom() or 0) - top - bottom
	if S.full then
		local x1, y1, x2, y2 = OM.BorderShadow()
		w, h = w + x1 + x2, h + y1 + y2
	else
		w, h = math.min(w, OM.WINDOW_W), math.min(h, OM.WINDOW_H)
	end
	OM.SetViewSize(w, h)
end

--------------------------------------------------------------------------------
-- Input
--------------------------------------------------------------------------------

view:EnableMouse(true)
view:EnableMouseWheel(true)

-- (the delta can come as an argument or as the global arg1, depending on the client; only its
-- sign is used: Unreal Azeroth's isn't 1)
view:SetScript("OnMouseWheel", function(a1, a2)
	local delta = type(a2) == "number" and a2 or type(a1) == "number" and a1 or arg1
	local now = GetTime()
	if type(delta) ~= "number" or delta == 0 or not S.live or now - S.lastWheel < OM.WHEEL_DEBOUNCE then return end
	S.lastWheel = now
	local vx, vy = OM.CursorInView()
	local z = S.ease and S.ease.z or S.zoom
	z = delta > 0 and z * OM.WHEEL_STEP or z / OM.WHEEL_STEP
	if not Leave(z) then OM.ZoomTo(z, vx, vy) end
end)

-- drags start from OnMouseDown: RegisterForDrag keeps OnMouseUp from arriving on Unreal Azeroth
view:SetScript("OnMouseDown", function()
	if arg1 ~= "LeftButton" or not S.live then return end
	local x, y = OM.CursorInView()
	S.ease = nil
	S.drag = { x = x, y = y, cx = S.cx, cy = S.cy }
end)

view:SetScript("OnMouseUp", function()
	if not S.live then return end
	local vx, vy = OM.CursorInView()
	-- (a click, not a drag: the API's Click callbacks first, which may keep it from zooming)
	local click = arg1 == "RightButton" or (S.drag and not S.drag.moved)
	if click and OM.MapClick and OM.MapClick(arg1, vx, vy) then
		S.drag = nil
		return
	end
	if arg1 == "RightButton" then
		if not Leave(S.zoom / 2) then OM.ZoomTo(S.zoom / 2, vx, vy) end
	elseif S.drag and not S.drag.moved then
		OM.ZoomTo(S.zoom * 2, vx, vy)
	elseif S.drag then
		OM.UpdateTiles()
		-- (dragged off a cave deep in: back out to where the view may be)
		local z = Limit(S.zoom, S.w / 2, S.h / 2)
		if z < S.zoom then OM.ZoomTo(z, S.w / 2, S.h / 2) end
	end
	S.drag = nil
end)

-- (the frame time comes as an argument or as the global arg1, depending on the client)
win:SetScript("OnUpdate", function(a1, a2)
	if not S.live then return end
	local elapsed = type(a2) == "number" and a2 or type(a1) == "number" and a1 or arg1 or 0
	local now = GetTime()
	if S.ease then Ease(elapsed) end
	local vx, vy, over = OM.CursorInView()
	local drag = S.drag
	if drag then
		local dx, dy = vx - drag.x, vy - drag.y
		if drag.moved or dx * dx + dy * dy > 16 then
			drag.moved = true
			S.cx, S.cy = drag.cx - dx / S.zoom, drag.cy - dy / S.zoom
			OM.Clamp()
			OM.Place()
			S.cont = OM.ContinentAt(S.cx)
			-- (the tiles round the view, before they come into it)
			if math.max(math.abs(S.cx - S.tilesX), math.abs(S.cy - S.tilesY)) * S.zoom > PAN_STEP then
				OM.UpdateTiles()
			end
		end
	end
	if now >= S.nextHover then
		S.nextHover = now + 0.05
		local px, py = S.cx + (vx - S.w / 2) / S.zoom, S.cy + (vy - S.h / 2) / S.zoom
		local d = OM.ContinentAt(px)
		px, py = OM.ToContinent(d, px, py)
		OM.UpdateTitle(over and OM.ZoneAt(d, px, py) or nil, px, py)
	end
	if now >= S.nextPoll then
		S.nextPoll = now + OM.POLL
		OM.ReadPlayer()
		OM.PlacePlayer()
	end
end)

win:SetScript("OnShow", function()
	OM.ReadPlayer()
	if S.player then
		OM.ShowPlayer()
	elseif S.inMap then
		OM.ShowMap(S.inMap)
	elseif not S.live then
		OM.ShowWorld()
	end
end)

win:SetScript("OnHide", function()
	S.drag, S.ease = nil, nil
end)
