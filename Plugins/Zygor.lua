--------------------------------------------------------------------------------
-- Plugin: Zygor Guides Viewer NG's map lines: its travel route from you through
-- the legs still ahead, and a step's patrol path (closed when it loops), as
-- ZGV:GetMapLineSets gives them (points: LibHereBeDragons-1.0 mapID, x, y 0..1).
-- Its waypoints themselves are TomTom's (TomTom.lua). Its look: small soft grey
-- dots (Skins\mapline).
-- Through OpenMapVanilla.API (API.md), as any addon could.
--------------------------------------------------------------------------------

if not OpenMapVanilla.HasAddOn("ZygorGuidesViewerNG") then return end

local OM = OpenMapVanilla
local API = OM.API
local ME = "Zygor"

local STYLE = { r = 0.8, g = 0.8, b = 0.8, size = 4, spacing = 7, max = 800 }

local function Update()
	if not (ZGV and ZGV.GetMapLineSets and ZGV.db and ZGV.db.profile and ZGV.DIR) then return end
	local HBD = LibStub and LibStub("LibHereBeDragons-1.0", true)
	if not HBD or not ZGV.db.profile.maplines_enabled then
		API:RemoveAllLines(ME)
		return
	end
	STYLE.texture = ZGV.DIR .. "\\Skins\\mapline"
	local px, py, pm = HBD:GetPlayerZonePosition()
	local sets = ZGV:GetMapLineSets()
	local n = 0
	for i, set in ipairs(sets) do
		-- (you first on a route, back to the start on a loop)
		local points = {}
		if set.player and px then points[1] = { pm, px, py } end
		for j = set.first or 1, table.getn(set.points) do
			local p = set.points[j]
			OM.tinsert(points, { p.m, p.x, p.y })
		end
		if set.loop and table.getn(points) > 2 then OM.tinsert(points, points[1]) end
		API:SetLine(ME, i, points, STYLE)
		n = i
	end
	for i = n + 1, 2 do API:RemoveLine(ME, i) end
end

API:RegisterCallback(ME, "Update", Update)
