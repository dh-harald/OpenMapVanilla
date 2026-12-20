--------------------------------------------------------------------------------
-- What other addons put on the map: their pins and their dotted lines, in world
-- units over the map's layers. Each adapter (PfQuest.lua, Pins.lua, Zygor.lua)
-- registers an update, run on every layout (Pyramid.lua's UpdateTiles: zoom
-- steps, panning) and a few times a second while the map is up (TICK), as
-- things move. Lines are rows of dots: neither client draws a line, and Unreal
-- Azeroth has no rotated texture to stretch. They grow with the zoom (DOT_SCALE),
-- their spacing with them.
--------------------------------------------------------------------------------

local OM = OpenMapVanilla
local S = OM.state

local TICK = 0.25
local overlays = {}

function OM.AddOverlay(update)
	OM.tinsert(overlays, update)
end

function OM.UpdateOverlays()
	for _, update in ipairs(overlays) do update() end
end

local ticker = CreateFrame("Frame", nil, OM.canvas)
local tick = 0
ticker:SetScript("OnUpdate", function(a1, a2)
	local elapsed = type(a2) == "number" and a2 or type(a1) == "number" and a1 or arg1 or 0
	tick = tick + elapsed
	if tick < TICK then return end
	tick = 0
	if S.live then OM.UpdateOverlays() end
end)

-- the pins' and the player arrow's size: times (zoom / ICON_ZOOM) ^ 0.5, between the two limits (a
-- gentler range than the dots': an icon must stay an icon)
local ICON_ZOOM, ICON_SCALE = 10, { 0.6, 2 }
function OM.IconScale()
	local k = math.sqrt(S.zoom / S.fit / ICON_ZOOM)
	return math.max(ICON_SCALE[1], math.min(ICON_SCALE[2], k))
end

-- world point (x, y) in view, with a margin of `m` of the view's half size
function OM.InView(x, y, m)
	local Z = S.zoom
	return math.abs(x - S.cx) < S.w / 2 / Z * m and math.abs(y - S.cy) < S.h / 2 / Z * m
end

--------------------------------------------------------------------------------
-- Dots: OM.Dots(level, texture, size) makes a set; each layout Begin, Line for
-- every segment (world units), End (hides what's left over)
--------------------------------------------------------------------------------

local Dots = {}
-- the dots' size and spacing: times (zoom / DOT_ZOOM) ^ 0.5, between the two limits
local DOT_ZOOM, DOT_SCALE = 10, { 0.5, 2.5 }

function OM.Dots(level, texture, size)
	return { frame = OM.Layer(level), texture = texture, size = size, tex = {}, used = 0, shown = 0,
		Begin = Dots.Begin, Line = Dots.Line, End = Dots.End }
end

function Dots.Begin(o)
	o.shown = math.max(o.shown, o.used)
	o.used = 0
	local k = math.sqrt(S.zoom / S.fit / DOT_ZOOM)
	o.scale = math.max(DOT_SCALE[1], math.min(DOT_SCALE[2], k))
end

-- dots `step` screen units apart (at DOT_ZOOM) from world point 1 to 2, `clear` screen units left
-- free at both ends (the pins there), at most `limit` in the set
function Dots.Line(o, x1, y1, x2, y2, r, g, b, a, step, clear, limit)
	local Z = S.zoom
	step = step * o.scale
	local size = o.size * o.scale
	local dx, dy = (x2 - x1) * Z, (y2 - y1) * Z
	local len = math.sqrt(dx * dx + dy * dy)
	local n = OM.floor(len / step)
	-- (only the stretch of it in view: off it, nothing is placed)
	local hw, hh = S.w / 2 * 1.1, S.h / 2 * 1.1
	local cx, cy = S.cx * Z, S.cy * Z
	for i = 1, n - 1 do
		local t = i / n
		local x, y = x1 * Z + dx * t, y1 * Z + dy * t
		if t * len > clear and (1 - t) * len > clear and math.abs(x - cx) < hw and math.abs(y - cy) < hh
			and o.used < limit then
			o.used = o.used + 1
			local dot = o.tex[o.used]
			if not dot then
				dot = o.frame:CreateTexture(nil, "OVERLAY")
				dot:SetTexture(o.texture)
				o.tex[o.used] = dot
			end
			if dot.size ~= size then
				dot:SetWidth(size)
				dot:SetHeight(size)
				dot.size = size
			end
			dot:SetVertexColor(r, g, b, a)
			dot:SetPoint("CENTER", OM.canvas, "TOPLEFT", x, -y)
			dot:Show()
		end
	end
end

function Dots.End(o)
	for i = o.used + 1, o.shown do o.tex[i]:Hide() end
	o.shown = o.used
end

--------------------------------------------------------------------------------
-- LibHereBeDragons-1.0 positions (these clients' copies: Astrolabe's axes, yards from the
-- continent map's top-left, y down; instance 1 Kalimdor, 0 the Eastern Kingdoms) on the world
--------------------------------------------------------------------------------

local CONT_OF = { [1] = 1, [0] = 2 }

function OM.FromYards(instance, x, y)
	local d = OM.data[CONT_OF[instance] or 0]
	if not d or not x or not y then return end
	local k = OM.DW / d.w
	return OM.ToWorld(d, x * k, y * k)
end
