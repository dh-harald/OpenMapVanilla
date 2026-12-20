--------------------------------------------------------------------------------
-- Plugin: pfQuest and its forks (FORKS): EH_Quest, under pfQuest's own globals,
-- and KoQuest, the same code with its globals renamed (KoMap, KoDB ...).
-- Its nodes, every zone's at once (pfQuest draws only the zone the game's map
-- is on), each where it is on the world: its own buttons (pfMap:BuildNode /
-- UpdateNode: icon, colour, tooltip, clicks, highlighting and its fades),
-- rebuilt whenever pfQuest updates its own (pfMap.UpdateNodes). And its dotted
-- route (route.lua draws it on the game's map): from you to the first objective
-- and on through the rest, as pfQuest orders them (pfQuest.route.coords, in the
-- zone the game's map is on: yours). And its menu, which quests to show, from the game's map.
-- Through OpenMapVanilla.API (API.md), as any addon could.
--------------------------------------------------------------------------------

if not OpenMapVanilla.HasAddOn("pfQuest", "EH_Quest", "KoQuest") then return end

local OM = OpenMapVanilla
local API = OM.API
local _G = getfenv(0)

-- me: the pins' owner; p: what the fork's globals begin with; nodes: its quests' key in pfMap.nodes
local FORKS = {
	{ me = "pfQuest", p = "pf", nodes = "PFQUEST" },
	{ me = "KoQuest", p = "Ko", nodes = "KOQUEST" },
}

-- the buttons' parent until they're pinned: hidden, as one the settings leave out never is pinned, and
-- Unreal Azeroth draws a button without a place in the screen's bottom left corner
local holder = CreateFrame("Frame")
holder:Hide()

-- a zone's nodes as the addon would draw them: EH_Quest takes out what's done, what you can't take
-- and the doubles only as it draws (EHQ_FILTER_DONE_NODES, which changes the tables it's given: it
-- gets copies)
local function Filtered(nodes)
	if type(EHQ_FILTER_DONE_NODES) ~= "function" then return nodes end
	local copy = {}
	for coords, node in pairs(nodes) do
		copy[coords] = {}
		for title, meta in pairs(node) do copy[coords][title] = meta end
	end
	local ok, left = pcall(EHQ_FILTER_DONE_NODES, copy)
	return ok and type(left) == "table" and left or nodes
end

-- its tooltip; the help line under it as on the game's map (it takes any button that isn't on that one
-- for the minimap's)
local function Enter(f, map)
	map.NodeEnter()
	local loc = _G[f.p .. "Quest_Loc"]
	local line = _G["GameTooltipTextLeft" .. (GameTooltip:NumLines() or 0)]
	if not loc or not line or line:GetText() ~= loc["Hold <Ctrl> To Hide Minimap Nodes"] then return end
	if not this.texture then
		line:SetText(loc["Click Node To Change Color"])
	elseif this.questid and this.layer < 5 then
		line:SetText(loc["Use <Shift>-Click To Mark Quest As Done"])
	else
		line:SetText(loc["Use <Shift>-Click To Remove Nodes"])
	end
	GameTooltip:Show()
	-- (on Unreal Azeroth a tooltip doesn't widen for a line changed: measured anew)
	if GameTooltip.SetMinimumWidth then
		GameTooltip:SetMinimumWidth(1)
		GameTooltip:SetMinimumWidth(0)
	end
end

-- whether a zone's node is another's, which has it too (the zones' maps overlap: pfQuest shows one at a
-- time): all of it on spots GetDoubles names, or a cluster's icon where the zone it is in has the quest's own
local function Double(f, maps, id, zone, node, coords, x, y)
	local db, loc = _G[f.p .. "DB"], _G[f.p .. "Quest_Loc"] or {}
	for title, meta in pairs(node) do
		if meta.cluster then
			local wx, wy = API:WorldPoint(zone, x / 100, y / 100)
			local file = API:ZoneAt(wx, wy)
			local there
			if file ~= zone then
				for other, nodes in pairs(maps) do
					if other ~= id and API:AreaFile(other) == file then
						for _, n in pairs(nodes) do
							if n[title] and n[title].cluster then there = true break end
						end
					end
				end
			end
			if not there then return false end
		else
			local kind = meta.spawntype == loc["Unit"] and "units" or meta.spawntype == loc["Object"] and "objects"
			local data = kind and db and db[kind] and db[kind]["data"]
			local entity = data and meta.spawnid and data[meta.spawnid]
			if not entity or type(entity["coords"]) ~= "table"
				or not API:GetDoubles(entity["coords"])[id .. "|" .. coords] then
				return false
			end
		end
	end
	return true
end

-- every node the addon has, on its buttons, pinned
local function Rebuild(f, map)
	f.dirty = nil
	local cfg = _G[f.p .. "Quest_config"] or {}
	local db = _G[f.p .. "DB"]
	local color = cfg["spawncolors"] == "1" and "spawn" or "title"
	local loc = db and db["zones"] and db["zones"]["loc"] or {}
	local n = 0
	for addon, maps in pairs(map.nodes) do
		for id, nodes in pairs(maps) do
			local zone = API:AreaFile(id) or loc[id]
			if zone and API:WorldPoint(zone, 0, 0) then
				if f.p == "pf" then nodes = Filtered(nodes) end
				for coords, node in pairs(nodes) do
					local _, _, x, y = string.find(coords, "(.*)|(.*)")
					x, y = tonumber(x), tonumber(y)
					if x and y and not Double(f, maps, id, zone, node, coords, x, y) then
						n = n + 1
						local pin = f.pool[n]
						if not pin then
							pin = map:BuildNode("OpenMapVanilla" .. f.me .. n, holder)
							pin:SetScript("OnEnter", function() Enter(f, map) end)
							f.pool[n] = pin
						end
						map:UpdateNode(pin, node, color)
						local off = (cfg["showcluster"] == "0" and pin.cluster)
							or (cfg["showspawn"] == "0" and addon == f.nodes and not pin.texture)
						if off then
							API:RemovePin(f.me, pin)
						else
							-- (pfQuest sets its buttons' levels itself: 112 and up)
							API:AddPin(f.me, pin, zone, x / 100, y / 100, { keepLevel = true })
						end
					end
				end
			end
		end
	end
	for j = n + 1, f.count do API:RemovePin(f.me, f.pool[j]) end
	f.count = n
end

--------------------------------------------------------------------------------
-- The route
--------------------------------------------------------------------------------

-- the nearest point to (x, y) not yet taken (route.lua's GetNearest)
local function Nearest(x, y, db, taken)
	local best, near
	for id, data in pairs(db) do
		if data[1] and data[2] and not taken[id] then
			local dx, dy = x - data[1], y - data[2]
			local d = math.sqrt(dx * dx + dy * dy)
			if not near or d < near then near, best = d, id end
		end
	end
	if best then
		taken[best] = true
		return db[best]
	end
end

-- the route's first point: pfQuest keeps the nearest to you, or your target, first in coords (4: how
-- far). KoQuest does only while the game's map is up or its minimap route is on: found here then, the
-- way route.lua does.
local function First(c, route, px, py, taken)
	if c[1] and c[1][4] then
		taken[1] = true
		return c[1]
	end
	local best, near
	for id, data in pairs(c) do
		if data[1] and data[2] then
			if route.IsTarget and route.IsTarget(data[3]) then
				best = id
				break
			end
			local dx, dy = (px * 100 - data[1]) * 1.5, py * 100 - data[2]
			local d = dx * dx + dy * dy
			if not near or d < near then near, best = d, id end
		end
	end
	if best then
		taken[best] = true
		return c[best]
	end
end

local function UpdateRoute(f, map, route)
	local c = route.coords
	local cfg = _G[f.p .. "Quest_config"] or {}
	local px, py = GetPlayerMapPosition("player")
	local here = px and (px > 0 or py > 0)
	local id = c and c[1] and cfg["routes"] ~= "0" and map.GetMapID
		and map:GetMapID(GetCurrentMapContinent(), GetCurrentMapZone())
	local zone = id and (API:AreaFile(id) or _G[f.p .. "DB"]["zones"]["loc"][id])
	if not zone or not (here or c[1][4]) then
		API:RemoveAllLines(f.me)
		return
	end
	f.here.texture = _G[f.p .. "QuestConfig"].path .. "\\img\\route"
	f.on.texture = f.here.texture
	-- (the objectives in pfQuest's order: the nearest next, one of each item's gameobjects)
	local taken = {}
	local path = { First(c, route, px, py, taken) }
	for i = 2, table.getn(c) do
		if not path[i - 1] then break end
		path[i] = Nearest(path[i - 1][1], path[i - 1][2], c, taken)
		local req = path[i] and path[i][3] and path[i][3].itemreq
		if req then
			for j, data in pairs(c) do
				if not taken[j] and data[3] and data[3].itemreq == req then taken[j] = true end
			end
		end
	end
	local points = {}
	for i = 1, table.getn(path) do points[i] = { zone, path[i][1] / 100, path[i][2] / 100 } end
	API:SetLine(f.me, "objectives", points, f.on)
	if here and points[1] then
		API:SetLine(f.me, "you", { { zone, px, py }, points[1] }, f.here)
	else
		API:RemoveLine(f.me, "you")
	end
end

local function Update(f)
	local map, quest = _G[f.p .. "Map"], _G[f.p .. "Quest"]
	if not map or not map.nodes then return end
	-- (KoQuest hides its nodes until it knows which quests you've done)
	if f.p == "Ko" and KoQuestEV and KoQuestEV.questStateReady == false then
		API:RemoveAllPins(f.me)
		API:RemoveAllLines(f.me)
		f.dirty = true
		return
	end
	if f.dirty then Rebuild(f, map) end
	if quest and quest.route and _G[f.p .. "QuestConfig"] and _G[f.p .. "DB"] then UpdateRoute(f, map, quest.route) end
end

--------------------------------------------------------------------------------
-- Its menu (All Quests, Tracked Quests, Manual Selection, Hide Quests): the addon's own, from the game's
-- map to the same corner of this one while it's open
--------------------------------------------------------------------------------

local function Menu(f)
	local quest = _G[f.p .. "Quest"]
	return type(quest) == "table" and quest.mapButton
end

local function BorrowMenu(f)
	local menu = Menu(f)
	if not menu or f.home then return end
	f.home = { menu:GetParent(), menu:GetFrameStrata(), menu:GetFrameLevel() }
	API:MoveFrame(menu, OM.win, OM.win:GetFrameStrata(), API:TopLevel())
	menu:ClearAllPoints()
	menu:SetPoint("TOPRIGHT", OM.view, "TOPRIGHT", 0, -10)
	-- (it fills itself as it's shown: not left to the client's OnShow for a frame moved to a shown one)
	local onShow = menu:GetScript("OnShow")
	if onShow then onShow() end
end

local function ReturnMenu(f)
	local home, menu = f.home, Menu(f)
	if not home or not menu then return end
	f.home = nil
	CloseDropDownMenus()
	API:MoveFrame(menu, home[1], home[2], home[3])
	menu:ClearAllPoints()
	menu:SetPoint("TOPRIGHT", home[1], "TOPRIGHT", 0, -10)
end

-- (an addon loads before this one or after: hooked once it's there)
local function Hook()
	for _, fork in ipairs(FORKS) do
		local f = fork
		local map = _G[f.p .. "Map"]
		if not f.hooked and type(map) == "table" and type(map.UpdateNodes) == "function" and map.BuildNode then
			f.hooked, f.dirty, f.pool, f.count = true, true, {}, 0
			f.here = { r = 1, g = 0.8, b = 0.4, size = 5, spacing = 11, clear = 9, max = 300 }
			f.on = { r = 0.6, g = 0.4, b = 0.2, size = 5, spacing = 11, clear = 9, max = 600 }
			local update = map.UpdateNodes
			map.UpdateNodes = function(a1, a2)
				local r = update(a1, a2)
				f.dirty = true
				API:Refresh()
				return r
			end
			API:RegisterCallback(f.me, "Update", function() Update(f) end)
			API:RegisterCallback(f.me, "Show", function() BorrowMenu(f) end)
			API:RegisterCallback(f.me, "Hide", function() ReturnMenu(f) end)
		end
	end
end

local watch = CreateFrame("Frame")
watch:RegisterEvent("ADDON_LOADED")
watch:RegisterEvent("PLAYER_LOGIN")
watch:SetScript("OnEvent", Hook)
