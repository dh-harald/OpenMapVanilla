--------------------------------------------------------------------------------
-- Continuous lines (the API's style.solid). Neither client draws a line, so it's a row of square
-- stamps overlapping by more than half their width: they merge into one stroke (unrealQuest's way,
-- whose patrol routes are drawn with it). Only what's in and around the view is stamped (MARGIN),
-- again when the zoom or the lines change or the view leaves that: panning moves the canvas, not them.
--
-- A set (OM.Strokes) has a number of stamps at most: where its lines need more, they come further
-- apart, all of them alike, and grow to still touch (to style.maxSize).
--
-- A line can answer the mouse (style.onEnter, onLeave) though a texture takes none: the cursor is
-- looked up against the lines' points. So it takes no drag, click or wheel from the map, and
-- whatever pin is over the line goes first.
--------------------------------------------------------------------------------

local OM = OpenMapVanilla
local S = OM.state

local MARGIN = 1.5              -- stamped this many times the view's size
local OVERLAP = 0.4             -- the stamps' distance, in their width
local HOVER = 0.05              -- seconds between looks at the cursor
local WHITE = "Interface\\Buttons\\WHITE8X8"

local sets = {}
local Strokes = {}

function OM.Strokes(level, max)
	local o = { frame = OM.Layer(level), max = max, lines = {}, tex = {}, of = {}, size = {}, look = {},
		shown = 0, width = 0 }
	for name, fn in pairs(Strokes) do o[name] = fn end
	OM.tinsert(sets, o)
	return o
end

-- l: { pts, style }, drawn from now on
function Strokes.Add(o, l)
	local x1, y1, x2, y2
	for i = 1, table.getn(l.pts) do
		local p = l.pts[i]
		if p then
			x1, y1 = math.min(x1 or p[1], p[1]), math.min(y1 or p[2], p[2])
			x2, y2 = math.max(x2 or p[1], p[1]), math.max(y2 or p[2], p[2])
		end
	end
	l.x1, l.y1, l.x2, l.y2 = x1, y1, x2, y2
	for i = 1, table.getn(o.lines) do
		if o.lines[i] == l then
			o.stale = true
			return
		end
	end
	OM.tinsert(o.lines, l)
	o.stale = true
end

function Strokes.Remove(o, l)
	for i = table.getn(o.lines), 1, -1 do
		if o.lines[i] == l then
			table.remove(o.lines, i)
			o.stale = true
		end
	end
end

-- a stamp as its line's style has it
local function Dress(o, n, l)
	local t, st = o.tex[n], l.style
	local size = (o.width + (st.grow or 0)) * o.k
	if o.size[n] ~= size then
		t:SetWidth(size)
		t:SetHeight(size)
		o.size[n] = size
	end
	if o.look[n] ~= st then
		t:SetVertexColor(st.r or 1, st.g or 1, st.b or 1)
		t:SetAlpha(st.a or 1)
		o.look[n] = st
	end
end

-- the line's style changed (its colour, grow): its stamps where they are
function Strokes.Restyle(o, l)
	for n = 1, o.shown do
		if o.of[n] == l then Dress(o, n, l) end
	end
end

-- the part of a + t * d (t1..t2) between lo and hi
local function Clip(a, d, lo, hi, t1, t2)
	if d == 0 then
		if a < lo or a > hi then return 1, 0 end
		return t1, t2
	end
	local p, q = (lo - a) / d, (hi - a) / d
	if p > q then p, q = q, p end
	return math.max(t1, p), math.min(t2, q)
end

-- fn(l, x, y, dx, dy, len, t1, t2, first) for each segment with a part in the box: that part's t1..t2,
-- first where it doesn't go on from the one before
local function Segments(o, fn)
	local hw, hh = S.w / 2 / S.zoom * MARGIN, S.h / 2 / S.zoom * MARGIN
	local x1, y1, x2, y2 = S.cx - hw, S.cy - hh, S.cx + hw, S.cy + hh
	for _, l in ipairs(o.lines) do
		if l.x1 and l.x1 <= x2 and l.x2 >= x1 and l.y1 <= y2 and l.y2 >= y1 then
			local first = true
			for i = 2, table.getn(l.pts) do
				local a, b = l.pts[i - 1], l.pts[i]
				if a and b then
					local dx, dy = b[1] - a[1], b[2] - a[2]
					local len = math.sqrt(dx * dx + dy * dy)
					if len > 0 then
						local t1, t2 = Clip(a[1], dx, x1, x2, 0, 1)
						t1, t2 = Clip(a[2], dy, y1, y2, t1, t2)
						if t1 <= t2 then
							fn(l, a[1], a[2], dx, dy, len, t1, t2, first)
							first = t2 < 1
						else
							first = true
						end
					end
				else
					first = true
				end
			end
		end
	end
end

local function Lay(o)
	local Z, k = S.zoom, OM.IconScale()
	o.k = k
	o.cx, o.cy, o.zoom, o.vw, o.vh, o.stale = S.cx, S.cy, Z, S.w, S.h, nil
	-- how much line there is, and in how many pieces: each costs a stamp whatever their distance
	local total, pieces, base, most = 0, 0, 0, 0
	Segments(o, function(l, x, y, dx, dy, len, t1, t2, first)
		total = total + len * (t2 - t1)
		if first then pieces = pieces + 1 end
		base, most = math.max(base, l.style.size or 3), math.max(most, l.style.maxSize or 6)
	end)
	-- (px at the pins' scale)
	local step = base * OVERLAP
	total = total * Z / k
	if o.max > pieces then step = math.max(step, total / (o.max - pieces)) end
	o.width = math.max(base, math.min(most, step))
	local n, left = 0, 0
	if total > 0 then
		step = step * k / Z
		local tex, of, frame, canvas = o.tex, o.of, o.frame, OM.canvas
		-- (Unreal Azeroth makes a new function of every method looked up: once, for all)
		local SetPoint, Show
		Segments(o, function(l, x, y, dx, dy, len, t1, t2, first)
			if first then left = 0 end
			local at, to = t1 * len + left, t2 * len
			while at <= to and n < o.max do
				n = n + 1
				local t = tex[n]
				if not t then
					t = frame:CreateTexture(nil, "ARTWORK")
					t:SetTexture(WHITE)
					tex[n] = t
				end
				SetPoint, Show = SetPoint or t.SetPoint, Show or t.Show
				of[n] = l
				Dress(o, n, l)
				SetPoint(t, "CENTER", canvas, "TOPLEFT", (x + dx * at / len) * Z, -(y + dy * at / len) * Z)
				if n > o.shown then Show(t) end
				at = at + step
			end
			left = at - to
		end)
	end
	for i = n + 1, o.shown do o.tex[i]:Hide() end
	o.shown = n
end

-- (each layout and a few times a second: API.lua)
function OM.UpdateStrokes()
	for _, o in ipairs(sets) do
		if S.fade < 0.02 then
			if not o.hidden then o.frame:Hide() end
			o.hidden = true
		elseif o.lines[1] or o.shown > 0 then
			if o.hidden then o.frame:Show() end
			o.hidden = nil
			if o.alpha ~= S.fade then
				o.frame:SetAlpha(S.fade)
				o.alpha = S.fade
			end
			local spare = (MARGIN - 1) / 2 / S.zoom
			if o.stale or o.zoom ~= S.zoom or o.vw ~= S.w or o.vh ~= S.h
				or math.abs(S.cx - o.cx) > S.w * spare or math.abs(S.cy - o.cy) > S.h * spare then
				Lay(o)
			end
		end
	end
end

--------------------------------------------------------------------------------
-- The mouse on them
--------------------------------------------------------------------------------

-- what the line's owner hangs its tooltip on: where the cursor met the line
local spot = OM.Layer(59)
local over                      -- the line under the cursor, or the area (Patches.lua) where there's none
local sx, sy                    -- the spot (world units)
local trusted                   -- GetMouseFocus has once named the view: its word is taken from then on

-- the nearest point of a line within r (world units) of (x, y)
local function Nearest(l, x, y, r)
	local best, bx, by = r * r
	if not l.x1 or x < l.x1 - r or x > l.x2 + r or y < l.y1 - r or y > l.y2 + r then return end
	for i = 2, table.getn(l.pts) do
		local a, b = l.pts[i - 1], l.pts[i]
		if a and b then
			local dx, dy = b[1] - a[1], b[2] - a[2]
			local q = dx * dx + dy * dy
			local t = q > 0 and math.max(0, math.min(1, ((x - a[1]) * dx + (y - a[2]) * dy) / q)) or 0
			local px, py = a[1] + t * dx, a[2] + t * dy
			local d = (px - x) * (px - x) + (py - y) * (py - y)
			if d <= best then best, bx, by = d, px, py end
		end
	end
	return bx, by, best
end

-- whether something over the map has the mouse: a pin, a window
local function Covered(vx, vy)
	if OM.PinAt(vx, vy) then return true end
	local focus = GetMouseFocus and GetMouseFocus()
	if focus and focus == OM.view then trusted = true end
	return trusted and focus and focus ~= OM.view
end

local function Leave()
	if not over then return end
	local l = over
	over = nil
	OM.Call(l.style.onLeave, l.owner, l.id, spot)
end

-- (l gone, or nil: the map closed)
function OM.StrokeGone(l)
	if over and (not l or over == l) then Leave() end
end

local function Look()
	if S.fade < 0.02 or (S.drag and S.drag.moved) then return Leave() end
	local vx, vy, inside = OM.CursorInView()
	if not inside then return Leave() end
	local k = OM.IconScale()
	local x, y = S.cx + (vx - S.w / 2) / S.zoom, S.cy + (vy - S.h / 2) / S.zoom
	local found, fx, fy, near
	for _, o in ipairs(sets) do
		for _, l in ipairs(o.lines) do
			if l.style.onEnter then
				local px, py, d = Nearest(l, x, y, (l.style.hit or 8) / 2 * k / S.zoom)
				-- (the one it's on keeps it where two cross)
				if px and l == over then d = -1 end
				if px and (not near or d < near) then found, fx, fy, near = l, px, py, d end
			end
		end
	end
	local area = not found and OM.AreaAt(x, y, over)
	if not (found or area) or Covered(vx, vy) then return Leave() end
	if area then
		-- (its spot goes with the cursor)
		spot:ClearAllPoints()
		spot:SetPoint("CENTER", OM.canvas, "TOPLEFT", x * S.zoom, -y * S.zoom)
		if area == over then return end
		Leave()
		over = area
		spot:SetWidth(1)
		spot:SetHeight(1)
		OM.Call(area.style.onEnter, area.owner, area.id, spot, x, y)
		return
	end
	local size = (found.style.hit or 8) * k
	if found == over and math.abs(fx - sx) * S.zoom < size and math.abs(fy - sy) * S.zoom < size then return end
	if found ~= over then Leave() end
	over, sx, sy = found, fx, fy
	spot:SetWidth(size)
	spot:SetHeight(size)
	spot:ClearAllPoints()
	spot:SetPoint("CENTER", OM.canvas, "TOPLEFT", fx * S.zoom, -fy * S.zoom)
	OM.Call(found.style.onEnter, found.owner, found.id, spot, fx, fy)
end

-- (a click on the map: an area's first)
function OM.AreaClick(button)
	if over and over.rects and over.style.onClick then
		return OM.Call(over.style.onClick, over.owner, over.id, button)
	end
end

local ticker = CreateFrame("Frame", nil, OM.canvas)
local nextLook = 0
ticker:SetScript("OnUpdate", function()
	local now = GetTime()
	if now < nextLook or not S.live then return end
	nextLook = now + HOVER
	Look()
end)
