--------------------------------------------------------------------------------
-- Underground: caves, mines, crypts, tunnels and pre-instance areas, as the
-- game's minimap draws them inside (Data/Caves.lua,
-- Tiles/Caves/Cave<n>_<i>_<j>, baked in place). OpenMap's way: zoom right in on
-- one and its map surfaces in at its real place while the surface above dims;
-- zoom back out and it sinks. A cave surfaces by how much of the view it fills
-- (UNDER_RANGE), once the minimap is in (UNDER_ZOOM); the dimming follows the
-- one you're centred on only, so panning about doesn't darken the whole map.
-- Over one, the zoom goes on past MAX_ZOOM until it fills the view
-- (OM.CaveZoomAt, View.lua).
--------------------------------------------------------------------------------

local OM = OpenMapVanilla
local S = OM.state
local Smooth = OM.Smooth

OM.UNDER_RANGE = { 1.8, 6 }     -- view / cave (the way it fills more) where a cave is all up / starts to surface
OM.UNDER_ZOOM = { OM.MAX_ZOOM / (OM.WHEEL_STEP * OM.WHEEL_STEP), OM.MAX_ZOOM }   -- ... and the zoom it waits for
local FOCUS_RANGE = { 0.35, 0.8 }   -- a cave's centre off the view's (of its half size): dims fully / not at all
local DIM = 0.45                -- the surface's dimming over the cave you're on
local MARGIN = 0.5              -- round a cave (of its size, each side): the deeper zoom reaches that far
local REACH = 0.2               -- ... or this much of the view at MAX_ZOOM (each side), the more of the two

local dimFrame = OM.Layer(48)
local dim = dimFrame:CreateTexture(nil, "ARTWORK")
dim:SetTexture(0.05, 0.035, 0.02)
dim:Hide()

local frame = OM.Layer(49)

-- a cave's box on the world map (world units), worked out once
local function Rect(p)
	if not p.x1 then
		local d = OM.data[p.c]
		p.x1, p.y1 = OM.ToWorld(d, p.x, p.y)
		p.x2, p.y2 = p.x1 + p.w * d.ws, p.y1 + p.h * d.ws
	end
	return p.x1, p.y1, p.x2, p.y2
end

function OM.UpdateCaves()
	local caves = OpenMapVanillaCaves
	if not caves then return end
	local Z = S.zoom
	local hw, hh = S.w / 2 / Z, S.h / 2 / Z
	local wait = S.fade * Smooth(OM.UNDER_ZOOM, Z / S.fit)
	local focus = 0
	for n, p in ipairs(caves) do
		local a = 0
		if wait > 0 or p.shown then
			local x1, y1, x2, y2 = Rect(p)
			if wait > 0 and x2 > S.cx - hw and x1 < S.cx + hw and y2 > S.cy - hh and y1 < S.cy + hh then
				local fill = math.min(2 * hw / (x2 - x1), 2 * hh / (y2 - y1))
				a = wait * (1 - Smooth(OM.UNDER_RANGE, fill))
				if a > 0.01 then
					local off = math.max(math.abs((x1 + x2) / 2 - S.cx) / hw, math.abs((y1 + y2) / 2 - S.cy) / hh)
					focus = math.max(focus, a * (1 - Smooth(FOCUS_RANGE, off)))
				else
					a = 0
				end
			end
			OM.ShowPlace(frame, p, a, "Caves\\Cave" .. n .. "_")
		end
	end
	if focus > 0.01 then
		dim:ClearAllPoints()
		dim:SetPoint("TOPLEFT", OM.canvas, "TOPLEFT", (S.cx - 1.5 * hw) * Z, -(S.cy - 1.5 * hh) * Z)
		dim:SetWidth(3 * hw * Z)
		dim:SetHeight(3 * hh * Z)
		dim:SetAlpha(DIM * focus)
		dim:Show()
	else
		dim:Hide()
	end
	S.focus = focus
end

-- the zoom a cave near world point (wx, wy) is all up at, or nil: the nearest one within MARGIN of its size
-- or REACH of the view at MAX_ZOOM (a small one needn't be hit exactly), the smaller of two as near
function OM.CaveZoomAt(wx, wy)
	local caves = OpenMapVanillaCaves
	if not caves then return end
	local reachX = REACH * S.w / (S.fit * OM.MAX_ZOOM)
	local reachY = REACH * S.h / (S.fit * OM.MAX_ZOOM)
	local best, near, area
	for _, p in ipairs(caves) do
		local x1, y1, x2, y2 = Rect(p)
		local dx, dy = math.max(x1 - wx, wx - x2, 0), math.max(y1 - wy, wy - y2, 0)
		if dx <= math.max((x2 - x1) * MARGIN, reachX) and dy <= math.max((y2 - y1) * MARGIN, reachY) then
			local d, a = dx + dy, (x2 - x1) * (y2 - y1)
			if not near or d < near or (d == near and a < area) then best, near, area = p, d, a end
		end
	end
	if not best then return end
	return math.min(S.w / (best.x2 - best.x1), S.h / (best.y2 - best.y1)) / OM.UNDER_RANGE[1]
end
