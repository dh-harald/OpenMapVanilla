--------------------------------------------------------------------------------
-- Painted areas (the API's SetArea): a shape put together from rectangles, each a piece of one texture.
-- unrealQuest's quest areas are such (AreaContours.lua: strips of a soft-edged profile, hundreds to a
-- shape). Each area has a frame of its own, so showing and hiding it is one call; a rectangle keeps its
-- texture, so a zoom step only places and sizes those in and around the view (MARGIN), and panning
-- moves the canvas, not them.
--
-- The mouse: as on a line (Strokes.lua), looked up, not taken: in the area's cells (style.cells).
--------------------------------------------------------------------------------

local OM = OpenMapVanilla
local S = OM.state

local LEVEL = 56
local MARGIN = 1.5

local areas = {}                -- in the order they came: { rects, style, frame, tex ... }

-- a: { rects = { { x1, y1, x2, y2, u1, u2, v1, v2 } ... } (world units), style }
function OM.AddArea(a)
	a.frame = OM.Layer(LEVEL)
	a.tex, a.up, a.n = {}, {}, 0
	OM.tinsert(areas, a)
end

function OM.SetAreaRects(a, rects)
	a.rects, a.stale, a.cut = rects, true, true
end

local function Paint(a, t)
	local st = a.style
	t:SetTexture(st.texture)
	t:SetVertexColor(st.r or 1, st.g or 1, st.b or 1, st.a or 1)
end

function OM.SetAreaStyle(a, style)
	local old = a.style
	a.style = style
	if old and (old.texture ~= style.texture or old.r ~= style.r or old.g ~= style.g or old.b ~= style.b
		or old.a ~= style.a) then
		for _, t in pairs(a.tex) do Paint(a, t) end
	end
end

-- (frames can't be destroyed: an area's is handed to the next one)
local spare = {}
function OM.RemoveArea(a)
	for i = table.getn(areas), 1, -1 do
		if areas[i] == a then table.remove(areas, i) end
	end
	a.frame:Hide()
	a.shown = false
	OM.tinsert(spare, a)
end

function OM.SpareArea()
	return table.remove(spare)
end

function OM.KeepArea(a)
	OM.tinsert(areas, a)
end

local function Lay(a)
	local Z = S.zoom
	local hw, hh = S.w / 2 / Z * MARGIN, S.h / 2 / Z * MARGIN
	local x1, y1, x2, y2 = S.cx - hw, S.cy - hh, S.cx + hw, S.cy + hh
	local rects, tex, up, canvas = a.rects, a.tex, a.up, OM.canvas
	-- (Unreal Azeroth makes a new function of every method looked up: once, for all)
	local SetPoint, SetWidth, SetHeight, SetTexCoord, Show, Hide
	local n = table.getn(rects)
	for i = 1, n do
		local r = rects[i]
		if r[1] < x2 and r[3] > x1 and r[2] < y2 and r[4] > y1 then
			local t = tex[i]
			if not t then
				t = a.frame:CreateTexture(nil, "ARTWORK")
				Paint(a, t)
				tex[i] = t
				up[i] = nil
			end
			if not SetPoint then
				SetPoint, SetWidth, SetHeight = t.SetPoint, t.SetWidth, t.SetHeight
				SetTexCoord, Show, Hide = t.SetTexCoord, t.Show, t.Hide
			end
			if up[i] == nil or a.cut then SetTexCoord(t, r[5], r[6], r[7], r[8]) end
			SetPoint(t, "TOPLEFT", canvas, "TOPLEFT", r[1] * Z, -r[2] * Z)
			SetWidth(t, math.max(0.1, (r[3] - r[1]) * Z))
			SetHeight(t, math.max(0.1, (r[4] - r[2]) * Z))
			if not up[i] then Show(t) end
			up[i] = true
		else
			if up[i] then
				tex[i]:Hide()
				up[i] = false
			end
			-- (another shape's rectangle now: its piece of the texture when it's next up)
			if a.cut then up[i] = nil end
		end
	end
	for i = n + 1, a.n do
		if up[i] then tex[i]:Hide() end
		up[i] = nil
	end
	a.n = n
	a.cx, a.cy, a.zoom, a.vw, a.vh, a.stale, a.cut = S.cx, S.cy, Z, S.w, S.h, nil, nil
end

-- (at once when its style changes, then each layout and a few times a second: API.lua)
function OM.UpdateArea(a)
	if a.style.hidden or S.fade < 0.02 then
		if a.shown ~= false then a.frame:Hide() end
		a.shown = false
		return
	end
	local room = (MARGIN - 1) / 2 / S.zoom
	if a.stale or a.zoom ~= S.zoom or a.vw ~= S.w or a.vh ~= S.h
		or math.abs(S.cx - a.cx) > S.w * room or math.abs(S.cy - a.cy) > S.h * room then
		Lay(a)
	end
	if a.alpha ~= S.fade then
		a.frame:SetAlpha(S.fade)
		a.alpha = S.fade
	end
	if not a.shown then a.frame:Show() end
	a.shown = true
end

function OM.UpdateAreas()
	for _, a in ipairs(areas) do OM.UpdateArea(a) end
end

-- the area with a cell under world point (x, y): keep, if it's one of them
function OM.AreaAt(x, y, keep)
	local found
	for _, a in ipairs(areas) do
		if not a.style.hidden and a.style.onEnter then
			for _, c in ipairs(a.style.cells or a.rects) do
				if x >= c[1] and x < c[3] and y >= c[2] and y < c[4] then
					if a == keep then return a end
					found = found or a
					break
				end
			end
		end
	end
	return found
end
