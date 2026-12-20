--------------------------------------------------------------------------------
-- Plugin: unrealQuest. What it draws on a zone's map, every zone's at once: your
-- quests' numbers and objective dots (its colours), the "!" you can take, the "?"
-- you hand in at, the vendors of quest items, and the NPC finder's pins (services,
-- tracked creatures, dungeon entrances). What goes where is its own answer, asked
-- zone by zone (WorldMapPins:Collect..., NpcPins and QuestVendorPins:BuildTargets),
-- so its settings, hidden and done quests hold here too. Its pins are tied to the
-- game's map, so the buttons are this plugin's, with its textures and sizes; its
-- tooltips' lines go to the GameTooltip (its own tooltip is the game's map's).
--   click on a number, a dot or a "?"   follow that quest
--   Shift or Ctrl + click on a "!"      mark its quest done (several: its menu)
-- And the patrol routes (WorldMapPins.lua's, Patrols below): a grey line for every moving NPC with a "!"
-- or "?" and every roaming creature a quest wants one of, lit with its mark, its dot or the line itself
-- under the mouse; a service's, rare's or vendor's only while the mouse is on its pin.
-- And the quest areas (AreaContours.lua's, Areas below): the followed quest's, or every one by its setting;
-- another's while the mouse is on the quest, whose own marks grow then and the others' fade.
-- The followed quest's number, the ring on its "?" and its dots' gold rims blink (Dress, Blink); its tooltips
-- go with the cursor (Follow); a click on a rare's pin opens its loot, and the tracker it has on the game's map
-- is on this one in full screen (Borrow: frames of the game's map, given back when this one closes).
-- As on its continent maps, with a whole continent in view (MIN_ZOOM) only the numbers and the
-- "?" ready to hand in are shown.
--
-- All zones are a lot of work at once: done a few a frame while the map is up (STEP),
-- the ones nearest the view first, again whenever something it depends on changes
-- (Signature). Buttons are held by the pins in view only (MAX).
-- Through OpenMapVanilla.API (API.md).
--------------------------------------------------------------------------------

if not OpenMapVanilla.HasAddOn("unrealQuest") then return end

local OM = OpenMapVanilla
local API = OM.API
local S = OM.state
local ME = "unrealQuest"

local MIN_ZOOM = 2              -- times the zoom where the world fits: further out only the "far" pins
local MAX = 2000                -- pins on the map at once
local STEP = 5                  -- ms of zone work a frame
local CHECK = 0.5               -- seconds between looks at what changed

local PINS = "Interface\\AddOns\\unrealQuest\\media\\Textures\\Map\\Pins\\"
-- (frame levels over the pins' layer, by what a pin is)
local LEVEL = { dot = { level = 5 }, number = { level = 20 }, turnin = { level = 25 }, giver = { level = 26 }, npc = { level = 30 } }

-- area id -> { marks = { pin ... }, dots = { pin ... }, units = { the marks' creatures }, roam = { the
-- quests' roaming ones }, areas = { quest area ... } }; stamp: changed
local scene, stamp = {}, 0
local queue, at                 -- area ids still to do, and the next
local pass                      -- what the zones are being done with
local lastSignature, lastCheck, lastView
local questStamp = 0

local function Module(name)
	return UnrealQuest:GetModule(name)
end

local function Ready()
	if not (UnrealQuest and UnrealQuest.GetModule) then return end
	local db = Module("Database")
	return db and db.available and db:IsIndexReady() and Module("QuestState") and Module("WorldMapPins")
		and Module("Config")
end

-- the followed quest's key, while unrealQuest has one
local function MainQuest()
	return UnrealQuest:IsFeatureEnabled("mainQuestWaypoint") and Module("MainQuest")
end

--------------------------------------------------------------------------------
-- What every zone has
--------------------------------------------------------------------------------

local SETTINGS = { "mapObjectiveDots", "mapObjectiveAreas", "mapShowAllAreas", "mapObjectiveDotScale",
	"showLowLevelQuests", "showInProgressTurnIns", "questVendorPins" }

-- everything the pins depend on, in a string: another one, and they are made again
local function Signature()
	local config, wmp, db = Module("Config"), Module("WorldMapPins"), Module("Database")
	local main, history = MainQuest(), Module("QuestHistory")
	local elig, bags, npc = Module("QuestEligibility"), Module("BagItems"), Module("NpcPins")
	local s = questStamp .. "|" .. UnitLevel("player") .. "|" .. tostring(db:IsGiverIndexReady())
		.. "|" .. tostring(wmp:QuestMarkersShown()) .. "|" .. tostring(main and main:Get())
		.. "|" .. (history and history:GetDoneCount() or 0) .. "|" .. (elig and elig:ProfessionSignature() or "")
	for _, key in ipairs(SETTINGS) do s = s .. "|" .. tostring(config:Get(key)) end
	for id, hidden in pairs(config:GetSection("hiddenMapQuests") or {}) do s = s .. "|" .. tostring(id) .. tostring(hidden) end
	if bags and pass then s = s .. "|" .. tostring(bags:GetTokenFor(pass.items)) end
	if npc then
		local _, _, selection = npc:Selection()
		s = s .. "|" .. tostring(selection)
	end
	return s
end

-- a zone's places without those that are another's, which has them too (the zones' maps overlap: unrealQuest
-- shows one at a time); source: the key its creature or object is under, where that isn't the place itself
local function Own(area, list, source)
	local out, db = {}, pass.db
	for _, p in ipairs(list) do
		local s = source and p[source] or p
		local id = type(s.sourceId) == "number" and s.sourceId or s.unitId
		local entity
		if type(id) ~= "number" then
			entity = nil
		elseif s.sourceType == "object" then
			entity = db:GetObject(id)
		elseif s.sourceType == "areaTrigger" then
			entity = db:GetAreaTrigger(id)
		elseif s.sourceType == "unit" or s.sourceType == nil then
			entity = db:GetUnit(id)
		end
		if not entity or type(entity.coords) ~= "table"
			or not API:GetDoubles(entity.coords)[area .. "|" .. s.x .. "|" .. s.y] then
			OM.tinsert(out, p)
		end
	end
	return out
end

-- a pin of a zone's: a point in its percentages, or nil where that isn't on this map
local function Pin(file, p, what, w, h)
	local wx, wy = API:WorldPoint(file, p.x / 100, p.y / 100)
	if wx then return { x = wx, y = wy, what = what, w = w, h = h } end
end

local function Quests(area, file, marks, dots, units, roam, areas)
	local C, wmp, target = UnrealQuest.Client, Module("WorldMapPins"), Module("QuestTarget")
	local config, main = pass.config, MainQuest()
	local contours = config:Get("mapObjectiveAreas") and Module("AreaContours")
	local size = 9 * math.max(50, math.min(150, tonumber(config:Get("mapObjectiveDotScale")) or 100)) / 100
	local placed = {}           -- (a dot a place: the followed quest's, else the first's; it names them all)
	for i, quest in ipairs(pass.quests) do
		-- (a quest that's done: its "?" below)
		if quest.isComplete ~= 1 then
			local isMain = main and main:IsMain(quest.titleKey)
			local places = Own(area, (wmp:CollectQuestLocations(quest, area, false, config)))
			-- (CollectRoamingObjectiveUnits: a creature with one place here has a route worth drawing)
			local count = {}
			for _, place in ipairs(places) do
				local id = place.sourceType == "unit" and place.sourceId
				if id then count[id] = (count[id] or 0) + 1 end
			end
			for id, n in pairs(count) do
				if n == 1 then roam[id] = true end
			end
			local components = target and target:BuildComponents(places)
			if contours and target and places[1] then
				-- (its shape and the cells the mouse is on it in; a shape is made in Areas)
				local _, key, ordered = contours:LayoutPatches(quest, area, places)
				local cells = {}
				local w = target.CELL_PERCENT / 2
				for _, c in ipairs(components) do
					for _, cell in ipairs(c.cells) do
						local x1, y1 = API:WorldPoint(file, (cell.x - w) / 100, (cell.y - w) / 100)
						local x2, y2 = API:WorldPoint(file, (cell.x + w) / 100, (cell.y + w) / 100)
						if x1 then OM.tinsert(cells, { x1, y1, x2, y2 }) end
					end
				end
				OM.tinsert(areas, { id = area .. ":" .. tostring(quest.titleKey), file = file, quest = quest, main = isMain,
					pinned = isMain or config:Get("mapShowAllAreas"), key = key, ordered = ordered, cells = cells })
			end
			if config:Get("mapObjectiveDots") then
				for _, place in ipairs(places) do
					local key = place.x .. ":" .. place.y
					local dot = placed[key]
					if not dot then
						dot = Pin(file, place, "dot", size, size)
						if dot then
							dot.tex, dot.quests = C.MINIMAP_OBJECTIVE_TEXTURE, {}
							dot.unit = place.sourceType == "unit" and place.sourceId or nil
							placed[key] = dot
							OM.tinsert(dots, dot)
						end
					end
					if dot and dot.quests[1] ~= quest and dot.quests[table.getn(dot.quests)] ~= quest then
						if isMain or not dot.r then
							dot.r, dot.g, dot.b = UnrealQuest.GetQuestColor(quest)
							dot.main = isMain
							table.insert(dot.quests, 1, quest)
						else
							OM.tinsert(dot.quests, quest)
						end
					end
				end
			end
			local best = target and target:SelectPrimary(components)
			local n = best and Pin(file, best, "number", 27, 27)
			if n then
				n.n, n.main, n.quests, n.far = i, isMain, { quest }, true
				OM.tinsert(marks, n)
			end
		end
	end
	for _, point in ipairs(Own(area, (wmp:CollectTurnIns(pass.db, pass.quests, area, config)))) do
		local p = Pin(file, point, "turnin", 14 * 19 / 32, 14)
		if p then
			p.tex = point.complete and C.COMPLETE_QUEST_TEXTURE or C.ACTIVE_QUEST_TEXTURE
			p.point, p.far, p.quests = point, point.complete, point.quests
			for _, quest in ipairs(point.quests) do
				if main and main:IsMain(quest.titleKey) then p.main = true end
			end
			p.unit = point.sourceType == "unit" and point.sourceId or nil
			if p.unit then units[p.unit] = true end
			OM.tinsert(marks, p)
		end
	end
	for _, g in ipairs(Own(area, (wmp:CollectAvailableGivers(pass.db, pass.quests, area, config)), "giver")) do
		local p = Pin(file, g.giver, "giver", g.lowLevel and 14 * 27 / 64 or 14 * 19 / 32, 14)
		if p then
			p.tex = g.lowLevel and C.LOW_LEVEL_QUEST_TEXTURE or C.AVAILABLE_QUEST_TEXTURE
			p.giver, p.ids = g.giver, g.questIds
			p.unit = g.giver.sourceType == "unit" and g.giver.sourceId or nil
			if p.unit then units[p.unit] = true end
			OM.tinsert(marks, p)
		end
	end
end

-- the NPC finder's or the vendor layer's targets
local function Targets(file, module, targets, marks)
	local C = UnrealQuest.Client
	for _, t in ipairs(targets) do
		local size = t.small and 7.5 or 15
		local p = Pin(file, t, "npc", size, size)
		if p then
			p.module, p.target = module, t
			-- (a service's is its source, a vendor's its unitId)
			p.unit = t.sourceType == "unit" and type(t.sourceId) == "number" and t.sourceId
				or type(t.unitId) == "number" and t.unitId or nil
			if type(t.icon) == "string" then
				p.tex = C.NPC_SERVICE_ICON_ROOT .. t.icon
			else
				p.tex, p.r, p.g, p.b = C.MINIMAP_OBJECTIVE_TEXTURE, t.red, t.green, t.blue
			end
			OM.tinsert(marks, p)
		end
	end
end

local function Zone(area, file)
	local marks, dots, units, roam, areas = {}, {}, {}, {}, {}
	if Module("WorldMapPins"):QuestMarkersShown() then
		Quests(area, file, marks, dots, units, roam, areas)
		local vendors = Module("QuestVendorPins")
		if vendors and pass.config:Get("questVendorPins") ~= false then
			Targets(file, vendors, Own(area, (vendors:BuildTargets(area))), marks)
		end
	end
	local npc = Module("NpcPins")
	if npc then
		local selected, count, _, tracked = npc:Selection()
		if count > 0 then Targets(file, npc, Own(area, (npc:BuildTargets(area, selected, count, tracked))), marks) end
	end
	return { marks = marks, dots = dots, units = units, roam = roam, areas = areas }
end

-- the items whose being in your bags moves a quest's places: a use item's, a vendor's
local function BagItems(quests)
	local items, seen = {}, {}
	local function Add(id)
		if type(id) == "number" and not seen[id] then
			seen[id] = true
			OM.tinsert(items, id)
		end
	end
	local wmp, db = Module("WorldMapPins"), Module("Database")
	for _, id in ipairs(wmp:GetRelevantBagItemIds(quests)) do Add(id) end
	for _, quest in ipairs(quests) do
		for _, id in ipairs(wmp:GetQuestMapIds(quest)) do
			for _, row in ipairs(db:GetQuestVendorTargets(id)) do Add(row.itemId) end
		end
	end
	return items
end

-- every zone again, the nearest to the view first
local function Begin()
	local quests = Module("QuestState"):GetOrderedQuests()
	pass = { config = Module("Config"), db = Module("Database"), quests = quests, items = BagItems(quests) }
	local far = {}
	queue, at = {}, 1
	for area, file in pairs(API:GetAreas()) do
		local wx, wy = API:WorldPoint(file, 0.5, 0.5)
		if wx then
			far[area] = (wx - S.cx) * (wx - S.cx) + (wy - S.cy) * (wy - S.cy)
			OM.tinsert(queue, area)
		end
	end
	table.sort(queue, function(a, b) return far[a] < far[b] end)
end

--------------------------------------------------------------------------------
-- Patrol routes (WorldMapPins.lua: CollectPatrolSegments, DrawPatrolStrokes, DrawHoverPatrol)
--------------------------------------------------------------------------------

-- its line: grey, 3 px on the zone's map, up to 6 where there's much of it; under the mouse brighter
-- and 2 px wider
local function Line(lit, hit, group, max)
	local c = lit and 0.98 or 0.78
	return { solid = true, size = 3, maxSize = 6, grow = lit and 2 or 0, r = c, g = c, b = c, a = lit and 1 or 0.9,
		hit = hit and 8 or nil, group = group, max = max }
end
local LINES = {
	mark = { [false] = Line(false, true), [true] = Line(true, true) },      -- a "!" or "?" creature's
	roam = { [false] = Line(false), [true] = Line(true) },  -- a quest's: no mouse, its dots are under it
	pin = Line(true, false, "pin", 900),                    -- of the service pin under the mouse
}

local routes = {}               -- creature -> its route's points on the world, false between pieces
local drawn = {}                -- creature -> "mark" or "roam": the lines that are up
local hover = {}                -- button, pin: under the mouse; route: the creature whose line is
local lit, pinRoute             -- the creature whose line is lit; the one drawn for a service pin
local patrolStamp, patrolNear   -- what the lines were last looked over for; near: close enough in for them

-- A route comes zone by zone, its points numbered; unrealQuest shows the zone it is on. Every zone is on
-- this map, so it's whole here: each number once (the last one's zone first where two have it), joined
-- to the next number only, and closed as unrealQuest does: where one zone has all of it (one through
-- several is often one way: no line where the creature doesn't walk).
local function Route(unit)
	if routes[unit] then return routes[unit] end
	local db, ids, found, pts = Module("Database"), {}, {}, {}
	for area, file in pairs(API:GetAreas()) do
		for _, r in ipairs(db:GetUnitPatrolRoutes(unit, area)) do
			local f = found[r.routeId]
			if not f then
				f = { n = 0 }
				found[r.routeId] = f
				OM.tinsert(ids, r.routeId)
			end
			if r.closed and table.getn(r.points) > 2 then f.closed = true end
			for _, p in ipairs(r.points) do
				f[p[3]] = f[p[3]] or {}
				f[p[3]][file] = p
				f.n = math.max(f.n, p[3])
			end
		end
	end
	table.sort(ids)
	for _, id in ipairs(ids) do
		local f = found[id]
		local file, first
		OM.tinsert(pts, false)
		for i = 1, f.n do
			local at = f[i]
			if at then
				if not at[file] then file = next(at) end
				local wx, wy = API:WorldPoint(file, at[file][1] / 100, at[file][2] / 100)
				local p = wx and { wx, wy } or false
				first = first or p
				OM.tinsert(pts, p)
			else
				OM.tinsert(pts, false)
			end
		end
		if f.closed and first then OM.tinsert(pts, first) end
	end
	routes[unit] = pts
	return pts
end

-- the line of the creature the mouse is on, by its mark, its line, its dot or its service pin
local function Light()
	local unit = hover.pin and hover.pin.unit or hover.route
	if unit ~= lit then
		if lit and drawn[lit] then API:SetLineStyle(ME, lit, LINES[drawn[lit]][false]) end
		lit = unit
		if lit and drawn[lit] then API:SetLineStyle(ME, lit, LINES[drawn[lit]][true]) end
	end
	-- (a service pin's, where the map doesn't have it already)
	local own = hover.pin and hover.pin.what == "npc" and hover.pin.unit or nil
	if own and drawn[own] then own = nil end
	if own ~= pinRoute then
		pinRoute = own
		if own and Route(own)[1] ~= nil then
			API:SetLineWorld(ME, "pin", Route(own), LINES.pin)
		else
			API:RemoveLine(ME, "pin")
		end
		API:Refresh()
	end
end

local OnRoute, OffRoute, OnArea, OffArea, ClickArea

-- every line the scene calls for: while one mark of the creature's is on the map
local function Patrols(near)
	local want = {}
	if near then
		for _, zone in pairs(scene) do
			for unit in pairs(zone.roam) do want[unit] = want[unit] or "roam" end
			for unit in pairs(zone.units) do want[unit] = "mark" end
		end
	end
	for unit, kind in pairs(drawn) do
		if want[unit] ~= kind then
			API:RemoveLine(ME, unit)
			drawn[unit] = nil
		end
	end
	for unit, kind in pairs(want) do
		if not drawn[unit] and Route(unit)[1] ~= nil then
			for _, style in pairs(LINES.mark) do style.onEnter, style.onLeave = OnRoute, OffRoute end
			API:SetLineWorld(ME, unit, Route(unit), LINES[kind][unit == lit])
			drawn[unit] = kind
		end
	end
	Light()
end

--------------------------------------------------------------------------------
-- The quest under the mouse (WorldMapPins.lua's focus: ApplyFocus, RefreshFocusDim)
--------------------------------------------------------------------------------

local FADE = 0.25               -- what isn't that quest's
-- seconds it stays after the mouse left it: between a quest's dots there's bare ground
local RELEASE = { dot = 1, area = 0.1, number = 0.05 }

local focus                     -- { quests ... , ids = a "!"'s quests (not in the log: no more than ids) }
local release                   -- when it goes

local function SameQuest(a, b)
	return a == b or (a.questId ~= nil and a.questId == b.questId)
		or (a.titleKey ~= nil and a.titleKey ~= "" and a.titleKey == b.titleKey)
end

local function HasId(quest, id)
	for _, q in ipairs(Module("WorldMapPins"):GetQuestMapIds(quest)) do
		if q == id then return true end
	end
	return false
end

local function Focused(quest)
	if not focus or not quest then return false end
	for _, q in ipairs(focus) do
		if SameQuest(q, quest) then return true end
	end
	for _, id in ipairs(focus.ids or {}) do
		if HasId(quest, id) then return true end
	end
	return false
end

-- whether a pin is of the quest under the mouse
local function Related(p)
	if p.ids then
		for _, id in ipairs(p.ids) do
			for _, q in ipairs(focus) do
				if HasId(q, id) then return true end
			end
			for _, other in ipairs(focus.ids or {}) do
				if other == id then return true end
			end
		end
		return false
	elseif p.what == "npc" then
		-- (a vendor's: the quests it sells for)
		for _, entry in ipairs(type(p.target.entries) == "table" and p.target.entries or {}) do
			if Focused(entry.quest) then return true end
		end
		return false
	elseif p.what == "dot" then
		return Focused(p.quests[1])
	end
	for _, q in ipairs(p.quests) do
		if Focused(q) then return true end
	end
	return false
end

local wave = 1                  -- the followed quest's marks' strength now (Blink)

-- (a number keeps its strength, as there)
local function Fade(b)
	local a = 1
	if b.pin.what == "number" then
		if b.pin.main then a = wave end
	elseif focus and not Related(b.pin) then
		a = FADE
	end
	if b.a ~= a then
		b.a = a
		b:SetAlpha(a)
	end
end

--------------------------------------------------------------------------------
-- The quest areas (AreaContours.lua: DrawQuest, BuildPatchRecords, SelectStyle)
--------------------------------------------------------------------------------

local CONTOUR = "Interface\\AddOns\\unrealQuest\\media\\Textures\\Map\\Contours\\AreaContourProfile"
local painted = {}              -- id -> { what = the scene's, key, rects }
local making                    -- the areas still without a shape, and the one being made
local areaStamp                 -- the stamp they were last looked over for

-- as it's up now: its own blue; under the mouse a lighter one, but for the followed quest's
local function AreaStyle(a)
	local lit = Focused(a.quest)
	local tint = lit and not a.main
	return { texture = tint and CONTOUR .. "Neutral" or CONTOUR, r = tint and 0.45 or 1, g = tint and 0.82 or 1, b = 1,
		a = 0.8, hidden = not (patrolNear and (a.pinned or lit)), cells = a.cells,
		onEnter = OnArea, onLeave = OffArea, onClick = ClickArea }
end

-- (only those whose look changed)
local function RestyleAreas()
	for id, p in pairs(painted) do
		if p.rects then
			local st = AreaStyle(p.what)
			local look = tostring(st.hidden) .. st.texture
			if p.look ~= look or p.styled ~= p.what then
				p.look, p.styled = look, p.what
				API:SetAreaStyle(ME, id, st)
			end
		end
	end
end

-- the shape's rectangles: from its grid over the zone's map to the world
local function Place(p, patches)
	local a, rects = p.what, {}
	local contours = Module("AreaContours")
	local grid = contours.GRID
	local ox, oy = API:WorldPoint(a.file, 0, 0)
	local ex, ey = API:WorldPoint(a.file, 1, 1)
	local kx, ky = (ex - ox) / grid, (ey - oy) / grid
	for _, q in ipairs(patches) do
		local x1, y1 = math.max(0, q[1]), math.max(0, q[2])
		local x2, y2 = math.min(grid, q[3]), math.min(grid, q[4])
		if x2 > x1 and y2 > y1 then
			OM.tinsert(rects, { ox + x1 * kx, oy + y1 * ky, ox + x2 * kx, oy + y2 * ky,
				contours.ProfileU(q[5]), contours.ProfileU(q[6]), 0.25, 0.75 })
		end
	end
	p.rects = rects
	p.look = nil
	API:SetArea(ME, a.id, rects, AreaStyle(a))
end

-- the scene's areas: new shapes are made in the worker, the ones that are up first
local function Areas()
	if areaStamp == stamp then return end
	areaStamp = stamp
	local want = {}
	making = {}
	for _, zone in pairs(scene) do
		for _, a in ipairs(zone.areas) do
			want[a.id] = true
			local p = painted[a.id]
			if not p then
				p = {}
				painted[a.id] = p
			end
			p.what = a
			if p.key ~= a.key then
				p.key, p.build = a.key, nil
				table.insert(making, a.pinned and 1 or table.getn(making) + 1, p)
			elseif not p.rects or p.build then
				OM.tinsert(making, p)
			end
		end
	end
	for id in pairs(painted) do
		if not want[id] then
			API:RemoveArea(ME, id)
			painted[id] = nil
		end
	end
	if not making[1] then making = nil end
	RestyleAreas()
end

-- one piece of work at them (unrealQuest's own builder, a few rows at a time, and its cache)
local function MakeArea()
	local p = making[1]
	local contours, a = Module("AreaContours"), p.what
	local patches
	if not p.build then
		p.build, patches = contours:BeginLayoutBuild(a.key, a.ordered)
	end
	if not patches then
		local done
		done, patches = contours:StepLayoutBuild(p.build, contours.BUILD_ROWS_PER_TICK)
		if not done then return end
	end
	p.build = nil
	table.remove(making, 1)
	if not making[1] then making = nil end
	if patches then Place(p, patches) end
end

--------------------------------------------------------------------------------
-- The mouse on a mark
--------------------------------------------------------------------------------

local GROW, GROW_TIME = 1.5, 0.16       -- a "!" or "?" under the mouse, or whose route or quest is

local function Grown(p)
	-- (a rare's only under the mouse itself)
	if p.what == "npc" then return p == hover.pin and p.target.rankLabelKey ~= nil end
	if p.what ~= "giver" and p.what ~= "turnin" then return false end
	return p == hover.pin or (hover.route ~= nil and p.unit == hover.route) or (focus ~= nil and Related(p))
end

local function Resize(b, scale)
	b.scale = scale
	b:SetWidth(b.pin.w * scale)
	b:SetHeight(b.pin.h * scale)
end

-- (eased out as it grows, in and out as it shrinks)
local grower = CreateFrame("Frame")
grower:Hide()
grower:SetScript("OnUpdate", function(a1, a2)
	local elapsed = type(a2) == "number" and a2 or type(a1) == "number" and a1 or arg1 or 0
	local busy
	for b in pairs(API:GetPins(ME)) do
		if b.pin and b.scale ~= b.to and not b.pulsing then
			b.t = math.min(1, b.t + elapsed / GROW_TIME)
			local t, k = b.t
			if b.to > b.from then
				k = 1 - (1 - t) * (1 - t) * (1 - t)
			elseif t < 0.5 then
				k = 4 * t * t * t
			else
				k = 1 - 4 * (1 - t) * (1 - t) * (1 - t)
			end
			Resize(b, t < 1 and b.from + (b.to - b.from) * k or b.to)
			if t < 1 then busy = true end
		end
	end
	if not busy then grower:Hide() end
end)

local function Grow()
	for b in pairs(API:GetPins(ME)) do
		local to = b.pin and Grown(b.pin) and GROW or 1
		if b.pin and b.to ~= to then
			b.from, b.to, b.t = b.scale, to, 0
			grower:Show()
		end
	end
end

--------------------------------------------------------------------------------
-- The followed quest's marks, and the one under the mouse's (WorldMapPins.lua: RunFollowBlink,
-- RefreshDotBordersAndFollowedTurnIns, PulseFollowedTurnInRings, ShowHoverTurnInRings)
--------------------------------------------------------------------------------

local RING, RIM = 38, 4         -- the ring on a "?"; what a rim adds to its dot
local BLINK = { hz = 0.9, floor = 0.2 }
local PULSE = { hz = 1.15, min = 0.9, max = 1.55 }      -- the ring's breaths: 3 as a quest is followed, 1 under the mouse
local VENDOR = { hz = 1, min = 0.85, max = 1.4 }        -- the vendors' of the quest under the mouse in the tracker

local rings, blinking = {}, {}  -- buttons with a ring up; with a mark of the followed quest
local pulse                     -- { start, cycles, hover, main, lent }: whose rings breathe
local ringKey                   -- the followed quest whose "?" is on the map
local blinkStart, blinkKey

local function Ease(t)
	if t < 0.5 then return 4 * t * t * t end
	return 1 - 4 * (1 - t) * (1 - t) * (1 - t)
end

-- 0 up to 1 and back, each cycle
local function Breath(cycle)
	cycle = cycle - math.floor(cycle)
	return Ease(cycle < 0.5 and cycle * 2 or (1 - cycle) * 2)
end

-- a picture on a frame of its own right under its button, with no mouse
local function Under(b, texture)
	local f = CreateFrame("Frame", nil, b)
	f:SetFrameLevel(math.max(0, b:GetFrameLevel() - 1))
	f:SetPoint("CENTER", b, "CENTER", 0, 0)
	f.tex = f:CreateTexture(nil, "ARTWORK")
	f.tex:SetAllPoints(f)
	f.tex:SetTexture(texture)
	return f
end

local function Size(f, size)
	f:SetWidth(size)
	f:SetHeight(size)
end

-- (a faded one stays as it is: its button's strength is on it too)
local function UnderAlpha(b)
	return b.ringHow == "lent" and 1 or focus and not Related(b.pin) and 1 or wave
end

-- what a button wears by the quest followed and the one under the mouse
local function Dress(b)
	local p = b.pin
	if p.what == "number" then
		local hovered = not p.main and focus and focus.objective and Focused(p.quests[1])
		if p.main or hovered then b.glow:Show() else b.glow:Hide() end
		if hovered then b.hover:Show() b.circle:Hide() else b.hover:Hide() b.circle:Show() end
	elseif p.what == "turnin" then
		-- (the followed quest's always; another's is lent one while the mouse is on its dots, area or number)
		local how = p.main and "main" or focus and focus.objective and Related(p) and "lent" or nil
		b.ringHow = how
		if how then
			b.ring = b.ring or Under(b, PINS .. "quest-circle")
			if not rings[b] then Size(b.ring, RING) end
			rings[b] = true
			b.ring:SetAlpha(UnderAlpha(b))
			b.ring:Show()
		elseif b.ring then
			b.ring:Hide()
			rings[b] = nil
		end
	elseif p.what == "dot" then
		if p.main and Module("WorldMapPins").dotBordersEnabled ~= false then
			if not b.rim then
				b.rim = Under(b, PINS .. "FollowedQuestDotBorder")
				b.rim.tex:SetVertexColor(1, 0.86, 0.05)
			end
			Size(b.rim, p.w + RIM)
			b.rim:SetAlpha(UnderAlpha(b))
			b.rim:Show()
		elseif b.rim then
			b.rim:Hide()
		end
	end
	blinking[b] = p.main and true or nil
end

local function Undress(b)
	rings[b], blinking[b], b.ringHow = nil, nil, nil
	if b.ring then b.ring:Hide() end
	if b.rim then b.rim:Hide() end
end

local function EndPulse()
	pulse = nil
	for b in pairs(rings) do Size(b.ring, RING) end
end

-- one breath of the rings of the quest the mouse has come to: where it ends
local function PulseFocus()
	if pulse and pulse.hover then EndPulse() end
	if pulse or not (focus and focus.objective) then return end
	local main, lent
	for b in pairs(rings) do
		if b.ringHow == "lent" then lent = true elseif Related(b.pin) then main = true end
	end
	if main or lent then pulse = { start = GetTime(), cycles = 1, hover = true, main = main, lent = lent } end
end

-- the followed quest's "?" has come on the map: three breaths
local function Arrival()
	local key
	for _, zone in pairs(scene) do
		for _, p in ipairs(zone.marks) do
			if p.what == "turnin" and p.main then key = MainQuest() and MainQuest():Get() end
		end
	end
	if key == ringKey then return end
	ringKey = key
	if key then
		pulse = { start = GetTime(), cycles = 3, main = true }
	elseif pulse then
		EndPulse()
	end
end

local function Breathe(now)
	if not pulse then return end
	local elapsed = now - pulse.start
	if elapsed < 0 or elapsed >= pulse.cycles / PULSE.hz then return EndPulse() end
	local size = RING * (PULSE.min + (PULSE.max - PULSE.min) * Breath(elapsed * PULSE.hz))
	for b in pairs(rings) do
		if pulse[b.ringHow] then Size(b.ring, size) end
	end
end

-- the followed quest's marks out and back, from the map's opening or its being followed on
local function Blink(now)
	local key = MainQuest() and MainQuest():Get()
	if not blinkStart or key ~= blinkKey then blinkStart, blinkKey = now, key end
	wave = BLINK.floor + (1 - BLINK.floor) * (0.5 + 0.5 * math.cos((now - blinkStart) * BLINK.hz * 2 * math.pi))
	local SetAlpha      -- (Unreal Azeroth makes a new function of every method looked up: once, for all)
	for b in pairs(blinking) do
		SetAlpha = SetAlpha or b.SetAlpha
		local under = b.ring and b.ringHow and b.ring or b.rim
		if b.pin.what == "number" then
			b.a = wave
			SetAlpha(b, wave)
		elseif under then
			SetAlpha(under, UnderAlpha(b))
		end
	end
end

-- the tracker's row of the quest under the mouse
local function LightRow(quest)
	local tracker = Module("TrackerFrame")
	if not tracker or not tracker.SetMapHoveredQuest then return end
	if quest then tracker:SetMapHoveredQuest(quest, ME) else tracker:ClearMapHoveredQuest() end
end

local function SetFocus(new)
	release = nil
	focus = new
	for b in pairs(API:GetPins(ME)) do
		if b.pin then
			Fade(b)
			Dress(b)
		end
	end
	Grow()
	RestyleAreas()
	PulseFocus()
	if not (new and new.external) then LightRow(new and new.objective and new[1]) end
end

-- by its number, a dot or its area; external: by its row in the tracker
local function FocusQuest(quest, external)
	-- (a quest's dot to the next: no more than its row again)
	if focus and focus.objective and SameQuest(focus[1], quest) then
		release = nil
		if not external then LightRow(quest) end
		return
	end
	SetFocus({ quest, objective = true, external = external })
end

local waiter = CreateFrame("Frame")
waiter:Hide()
waiter:SetScript("OnUpdate", function()
	if release and GetTime() < release then return end
	if release then SetFocus(nil) end
	waiter:Hide()
end)

local function Unfocus(what)
	if not focus then return end
	local wait = RELEASE[what]
	if not wait then return SetFocus(nil) end
	release = GetTime() + wait
	waiter:Show()
end

-- the marks' tooltip: the one under the mouse, then those within half a mark of it, which the mouse can't
-- tell apart (BuildClusterTooltipLines: 7 px, four at most)
local function MarkLines(p)
	local wmp = Module("WorldMapPins")
	local function Lines(q, other)
		if q.giver then return wmp:BuildGiverTooltipLines(q.giver, q.ids, other) end
		return wmp:BuildTurnInTooltipLines(q.point)
	end
	local lines, n, more = Lines(p) or {}, 1, 0
	if Module("Config"):Get("mapClusterTooltips") then
		local near, r = S.zoom / S.fit >= MIN_ZOOM, 7 * OM.IconScale() / S.zoom
		for _, what in ipairs({ "giver", "turnin" }) do
			for _, zone in pairs(scene) do
				for _, q in ipairs(zone.marks) do
					local dx, dy = q.x - p.x, q.y - p.y
					if q ~= p and q.what == what and (near or q.far) and dx * dx + dy * dy <= r * r then
						if n < 4 then
							n = n + 1
							OM.tinsert(lines, { separator = true })
							for _, l in ipairs(Lines(q, true) or {}) do OM.tinsert(lines, l) end
						else
							more = more + 1
						end
					end
				end
			end
		end
	end
	if more > 0 then
		OM.tinsert(lines, { separator = true })
		OM.tinsert(lines, { text = UnrealQuest.LN("MAP_MORE_MARKERS", more), r = 0.5, g = 0.5, b = 0.5 })
	end
	return lines
end

-- the tooltip's side: the one with less of the creature's route in view, near parts and its marks counting
-- more (ChoosePatrolTooltipAnchor)
local function RouteSide(unit, x, fallback, self)
	local left, right, any = 0, 0, nil
	local w = S.w / S.zoom
	local function Add(wx, wy, weight)
		if not OM.InView(wx, wy, 1) then return end
		local score = weight / (0.04 + math.abs(wx - x) / w)
		if wx < x then
			left = left + score
		elseif wx > x then
			right = right + score
		else
			left, right = left + score / 2, right + score / 2
		end
	end
	if unit and drawn[unit] == "mark" then
		local step = w / 100
		local pts = Route(unit)
		for i = 2, table.getn(pts) do
			local a, b = pts[i - 1], pts[i]
			if a and b then
				any = true
				local dx, dy = b[1] - a[1], b[2] - a[2]
				local len = math.sqrt(dx * dx + dy * dy)
				local n = math.min(50, math.ceil(len / step))
				for j = 1, n do Add(a[1] + dx * j / n, a[2] + dy * j / n, len / step / n) end
			end
		end
	end
	if not any then return fallback or "ANCHOR_RIGHT" end
	for _, zone in pairs(scene) do
		for _, p in ipairs(zone.marks) do
			if p ~= self and p.unit == unit and p.what ~= "npc" then Add(p.x, p.y, 10000) end
		end
	end
	if left < right then return "ANCHOR_LEFT" elseif right < left then return "ANCHOR_RIGHT" end
	return x > S.cx and "ANCHOR_LEFT" or "ANCHOR_RIGHT"
end

-- a "?"'s: off its quests' dots (ChooseTurnInTooltipAnchor)
local function TurnInSide(p)
	local left, right
	for _, zone in pairs(scene) do
		for _, dot in ipairs(zone.dots) do
			if dot.button then
				for _, quest in ipairs(p.quests) do
					if dot.quests[1] == quest then
						if dot.x >= p.x then right = true else left = true end
					end
				end
			end
		end
	end
	if right and not left then return "ANCHOR_LEFT" elseif left and not right then return "ANCHOR_RIGHT" end
	return p.x > S.cx and "ANCHOR_LEFT" or "ANCHOR_RIGHT"
end

--------------------------------------------------------------------------------
-- The buttons
--------------------------------------------------------------------------------

local tipOf                     -- the button the tooltip is up for
local follow                    -- the tooltip that goes with the cursor: { key, from, till, area = id, cell }

-- unrealQuest's tooltip lines (Client.ShowMapTooltip's) on the GameTooltip
local function AddLines(lines, first)
	-- (the grey rules between quests are its textures on the GameTooltip: from a longer tooltip of its own, a
	-- tracker row's or the minimap's, they stay, and hang under this one where their row was)
	if first then
		for _, rule in ipairs(GameTooltip.unrealQuestSeparators or {}) do rule:Hide() end
	end
	for _, l in ipairs(lines or {}) do
		if l.separator then
			GameTooltip:AddLine(" ")
		elseif l.left then
			GameTooltip:AddDoubleLine(l.left, l.right or "", l.r or 0.8, l.g or 0.8, l.b or 0.8,
				l.rightR or 1, l.rightG or 1, l.rightB or 1)
		elseif l.text and first then
			GameTooltip:SetText(l.text, l.r or 1, l.g or 1, l.b or 1)
		elseif l.text then
			GameTooltip:AddLine(l.text, l.r or 1, l.g or 1, l.b or 1, l.wrap and 1 or nil)
		end
		first = nil
	end
end

-- (the next pin's OnEnter can come before this one's OnLeave: each takes back only its own)
local function Hover(b)
	hover.button, hover.pin = b, b and b.pin or nil
	Light()
	Grow()
end

local function Tip(owner, side, lines)
	if not lines or table.getn(lines) == 0 then return end
	follow = nil
	GameTooltip:SetOwner(owner, side)
	AddLines(lines, true)
	GameTooltip:Show()
	tipOf = owner
end

local function Untip(owner)
	if tipOf ~= owner then return end
	GameTooltip:Hide()
	tipOf = nil
end

-- A quest's tooltip by its number, dots and area is one: it goes with the cursor, stays as the mouse goes from
-- one to the next, and is made again only for another set of quests (ShowHoverTooltip, FollowMapTooltipCursor).
local function Place()
	local x, y = GetCursorPosition()
	local scale, u = GameTooltip:GetEffectiveScale(), UIParent:GetEffectiveScale()
	local right, top = x > UIParent:GetWidth() * u / 2, y > UIParent:GetHeight() * u / 2
	GameTooltip:ClearAllPoints()
	GameTooltip:SetPoint((top and "TOP" or "BOTTOM") .. (right and "RIGHT" or "LEFT"), UIParent, "BOTTOMLEFT",
		x / scale + (right and -18 or 18), y / scale + (top and -18 or 18))
end

-- (another addon's, or one of the pins', has taken it)
local function Following()
	return follow and GameTooltip:IsOwned(OM.win) and GameTooltip:IsShown()
end

local function Follow(from, quests, more)
	local key = more or 0
	for _, quest in ipairs(quests) do key = key .. "|" .. tostring(quest.titleKey or quest.questId) end
	if Following() and follow.key == key then
		follow.from, follow.till, follow.area = from, nil, nil
		return
	end
	local lines = {}
	for i, quest in ipairs(quests) do
		if i > 1 then OM.tinsert(lines, { separator = true }) end
		for _, l in ipairs(Module("WorldMapPins"):BuildQuestTooltipLines(quest)) do OM.tinsert(lines, l) end
	end
	if more and more > 0 then
		OM.tinsert(lines, { separator = true })
		OM.tinsert(lines, { text = UnrealQuest.LN("MAP_MORE_QUESTS", more), r = 0.5, g = 0.5, b = 0.5 })
	end
	tipOf = nil
	GameTooltip:SetOwner(OM.win, "ANCHOR_NONE")
	AddLines(lines, true)
	Place()
	GameTooltip:Show()
	follow = { key = key, from = from }
end

-- (it stays a little for the next one; from a dot longer, over the bare ground between)
local function Unfollow(from, wait)
	if follow and follow.from == from then follow.from, follow.area, follow.till = nil, nil, GetTime() + wait end
end

local function EndFollow()
	if Following() then GameTooltip:Hide() end
	follow = nil
end

-- the quests at a place: the one under the mouse, those sharing the spot, and others' dots and areas within
-- 7 px, which it can't tell apart; four at most, and how many more (CollectClusterQuests)
local function Cluster(quests, x, y)
	local out, seen, more = {}, {}, 0
	local function Add(quest)
		if seen[quest.titleKey] then return end
		seen[quest.titleKey] = true
		if table.getn(out) < 4 then OM.tinsert(out, quest) else more = more + 1 end
	end
	Add(quests[1])
	if not Module("Config"):Get("mapClusterTooltips") then return out, 0 end
	for _, quest in ipairs(quests) do Add(quest) end
	local r = 7 * OM.IconScale() / S.zoom
	local function Near(wx, wy)
		return (wx - x) * (wx - x) + (wy - y) * (wy - y) <= r * r
	end
	for _, zone in pairs(scene) do
		for _, dot in ipairs(zone.dots) do
			if dot.button and Near(dot.x, dot.y) then Add(dot.quests[1]) end
		end
		for _, a in ipairs(zone.areas) do
			if a.pinned or Focused(a.quest) then
				for _, c in ipairs(a.cells) do
					if Near((c[1] + c[3]) / 2, (c[2] + c[4]) / 2) then Add(a.quest) end
				end
			end
		end
	end
	return out, more
end

-- an area's, by the cell of it the cursor is in
local function FollowArea(id)
	local a = painted[id] and painted[id].what
	if not a then return end
	local x, y = API:GetCursorPoint()
	for _, c in ipairs(a.cells) do
		if x >= c[1] and x < c[3] and y >= c[2] and y < c[4] then
			if follow and follow.area == id and follow.cell == c then return end
			local quests, more = Cluster({ a.quest }, (c[1] + c[3]) / 2, (c[2] + c[4]) / 2)
			Follow(id, quests, more)
			follow.area, follow.cell = id, c
			return
		end
	end
end

-- the quest whose row the mouse is on in one of unrealQuest's trackers: as if on its number here, its vendors
-- breathing (SetExternalQuestHover, PulseExternalVendors)
local external, vendors

local function External(now)
	local quest = Module("WorldMapPins").externalHoverQuest
	if quest == external then return end
	external = quest
	vendors = quest and { quest = quest, start = now }
	if hover.pin or hover.area then return end
	if quest then FocusQuest(quest, true) else SetFocus(nil) end
end

local function PulseVendors(now)
	if not vendors then return end
	local scale = VENDOR.min + (VENDOR.max - VENDOR.min) * Breath((now - vendors.start) * VENDOR.hz)
	for b in pairs(API:GetPins(ME)) do
		local p = b.pin
		if p and p.what == "npc" then
			local on
			if vendors.quest and type(p.target.entries) == "table" then
				for _, entry in ipairs(p.target.entries) do
					if entry.quest and entry.quest.questId and entry.quest.questId == vendors.quest.questId then on = true end
				end
			end
			if on then
				b.pulsing = true
				Resize(b, scale)
			elseif b.pulsing then
				b.pulsing = nil
				Resize(b, b.to)
			end
		end
	end
	if not vendors.quest then vendors = nil end
end

-- (a child of the map: only while it's open)
local mover = CreateFrame("Frame", nil, OM.win)
local nextBlink = 0
mover:SetScript("OnUpdate", function()
	if not scene or not Ready() then return end
	local now = GetTime()
	if follow then
		if not Following() then
			follow = nil
		elseif follow.till and now >= follow.till then
			EndFollow()
		else
			Place()
		end
	end
	Breathe(now)
	PulseVendors(now)
	if now < nextBlink then return end
	nextBlink = now + 0.05
	Blink(now)
	if follow and follow.area then FollowArea(follow.area) end
	local had = external
	External(now)
	-- (the row left: its vendors back to their size)
	if had and not external then
		vendors = { start = now }
		PulseVendors(now)
	end
end)

local function OnEnter()
	local p = this.pin
	if not p then return end
	Hover(this)
	if p.giver then
		SetFocus({ ids = p.ids })
	elseif p.point then
		local quests = {}
		for _, q in ipairs(p.quests) do OM.tinsert(quests, q) end
		SetFocus(quests)
	elseif p.quests then
		FocusQuest(p.quests[1])
	end
	local C = UnrealQuest.Client
	if p.giver then
		-- (a menu left open at another "!")
		if not C.IsGiverQuestMenuOpenFor(this) then C.HideGiverQuestMenu() end
		Tip(this, RouteSide(p.unit, p.x, nil, p), MarkLines(p))
	elseif p.point then
		Tip(this, RouteSide(p.unit, p.x, TurnInSide(p), p), MarkLines(p))
	elseif p.target then
		-- (true: with "click for its loot" where there is some)
		Tip(this, p.module == Module("QuestVendorPins") and "ANCHOR_LEFT" or "ANCHOR_RIGHT",
			p.module:TooltipLines(p.target, true))
	elseif p.what == "dot" then
		Follow(this, Cluster(p.quests, p.x, p.y))
	else
		Follow(this, { p.quests[1] })
	end
end

local function OnLeave()
	if hover.button == this then
		Unfocus(this.what)
		-- (its row goes dark at once; the area around it takes it back)
		if this.what == "number" then LightRow(nil) end
		Hover(nil)
	end
	Untip(this)
	Unfollow(this, this.what == "dot" and 1 or 0.1)
end

-- the line itself: lit, its creature's marks grown, the first one's tooltip
OnRoute = function(_, unit, spot, wx)
	hover.route = unit
	Light()
	Grow()
	for _, what in ipairs({ "giver", "turnin" }) do
		for _, zone in pairs(scene) do
			for _, p in ipairs(zone.marks) do
				if p.unit == unit and p.what == what then
					return Tip(spot, RouteSide(unit, wx), MarkLines(p))
				end
			end
		end
	end
end

OffRoute = function(_, _, spot)
	hover.route = nil
	Light()
	Grow()
	Untip(spot)
end

-- a quest's area: as its dots. A click follows the quest; over the followed one's the map zooms.
OnArea = function(_, id)
	local quest = painted[id] and painted[id].what.quest
	if not quest then return end
	hover.area = id
	FocusQuest(quest)
	FollowArea(id)
end

OffArea = function(_, id)
	hover.area = nil
	Unfocus("area")
	Unfollow(id, 0.1)
end

ClickArea = function(_, id, button)
	local quest, main = painted[id] and painted[id].what.quest, MainQuest()
	if not quest or button ~= "LeftButton" or not main or main:IsMain(quest.titleKey) then return end
	Module("WorldMapPins"):FollowQuest(quest, "worldMapObjective")
	lastCheck = nil
	return true
end

--------------------------------------------------------------------------------
-- Frames of the game's map on this one: they are its children, and it's closed
--------------------------------------------------------------------------------

local away = {}                 -- frame -> { parent, strata, level }: where it belongs

local function Borrow(f, parent, strata, level)
	if not f or away[f] then return end
	away[f] = { f:GetParent(), f:GetFrameStrata(), f:GetFrameLevel() }
	API:MoveFrame(f, parent, strata, level or f:GetFrameLevel())
end

-- a menu or panel and the layer under it that catches the clicks beside it, over the map here
local function BorrowPanel(f, catcher)
	Borrow(f, UIParent, "FULLSCREEN_DIALOG")
	if catcher and not away[catcher] then
		Borrow(catcher, UIParent, "FULLSCREEN_DIALOG")
		catcher:ClearAllPoints()
		catcher:SetAllPoints(OM.view)
	end
end

local tracker                   -- unrealQuest's tracker window for the game's map, while it's here
local wrapped

-- (its place is asked for by these two, as the game's map's: this map's instead while it's here)
local function WrapTracker(T, C)
	if wrapped then return end
	wrapped = true
	local apply, detach = T.ApplyMapPosition, C.DetachTrackerHandle
	T.ApplyMapPosition = function(self, x, y)
		local ok = apply(self, x, y)
		if not tracker then return ok end
		local config = Module("Config")
		if type(x) ~= "number" or type(y) ~= "number" then x, y = config:Get("mapTrackerX"), config:Get("mapTrackerY") end
		if type(x) ~= "number" or type(y) ~= "number" then x, y = -25, -82 end
		tracker:ClearAllPoints()
		tracker:SetPoint("TOPRIGHT", OM.view, "TOPRIGHT", x, y)
		return true
	end
	C.DetachTrackerHandle = function(handle, name, x, y)
		local ok = detach(handle, name, x, y)
		if ok and tracker and handle == T.mapHandle then
			handle:ClearAllPoints()
			handle:SetPoint("TOPRIGHT", OM.view, "TOPRIGHT", x + (handle.unrealQuestRightInset or 0), y)
		end
		return ok
	end
end

local function BorrowTracker()
	local T = Module("TrackerFrame")
	local w = T and T.mapWindow
	if not w or tracker then return end
	WrapTracker(T, UnrealQuest.Client)
	tracker = w
	Borrow(w, OM.win, OM.win:GetFrameStrata(), API:TopLevel())
	-- (what it keeps within, and how tall it can be)
	w.unrealQuestParent = OM.view
	T:ApplyMapPosition()
	T.mapDirty = true
end

local function ReturnTracker()
	if not tracker then return end
	local T, w = Module("TrackerFrame"), tracker
	local home = away[w]
	T:StopMapDrag()
	w.unrealQuestParent = home[1]
	API:MoveFrame(w, home[1], home[2], home[3])
	away[w], tracker = nil, nil
	T:ApplyMapPosition()
	T.mapDirty = true
end

local function ReturnAll()
	ReturnTracker()
	local compares = away[WorldMapTooltip or false]
	for f, home in pairs(away) do
		API:MoveFrame(f, home[1], home[2], home[3])
		if f == UnrealQuestGiverMenuCatcher or f == UnrealQuestLootPanelCatcher then
			f:ClearAllPoints()
			f:SetAllPoints(home[1])
		end
	end
	away = {}
	-- (the items' comparisons go where its tooltip is: made here, they would stay)
	if compares then
		for _, f in ipairs({ UnrealQuestLootCompare1 or false, UnrealQuestLootCompare2 or false }) do
			if f then API:MoveFrame(f, compares[1], compares[2], f:GetFrameLevel()) end
		end
	end
end

-- (it opens away from the game's map's nearer edge: this one's. Looked at while it's up, as it's drawn again
-- with every item that comes in)
local function TurnLoot()
	local b = UnrealQuestLootPanel and UnrealQuestLootPanel.unrealQuestOpenFor
	if not b or not b.pin or not away[UnrealQuestLootPanel] then return end
	local up = b.pin.y > S.cy
	local point = UnrealQuestLootPanel:GetPoint(1)
	if (point == "BOTTOMLEFT") == up then return end
	UnrealQuestLootPanel:ClearAllPoints()
	UnrealQuestLootPanel:SetPoint(up and "BOTTOMLEFT" or "TOPLEFT", b, up and "TOPRIGHT" or "BOTTOMRIGHT", 4, 0)
end

-- a rare's, elite's or boss's loot (NpcPins:ToggleLootPanel), the items' tooltip with it
local function Loot(b)
	local npc = Module("NpcPins")
	if not npc:ToggleLootPanel(b) then return end
	BorrowPanel(UnrealQuestLootPanel, UnrealQuestLootPanelCatcher)
	Borrow(WorldMapTooltip, UIParent, "TOOLTIP")
	Borrow(UnrealQuestLootCompare1, UIParent, "TOOLTIP")
	Borrow(UnrealQuestLootCompare2, UIParent, "TOOLTIP")
	TurnLoot()
	if UnrealQuest.Client.IsLootPanelOpenFor(b) then Untip(b) end
end

local function OnClick()
	local p = this.pin
	if not p then return end
	local wmp = Module("WorldMapPins")
	if p.giver then
		if not (IsShiftKeyDown() or IsControlKeyDown()) then return end
		wmp:OnGiverClick(this)
		BorrowPanel(UnrealQuestGiverMenu, UnrealQuestGiverMenuCatcher)
		lastCheck = nil
	elseif p.target then
		if p.module == Module("NpcPins") then Loot(this) end
	elseif p.quests then
		-- (its own choice at a "?": the first quest that's ready)
		local quest = p.quests[1]
		for _, q in ipairs(p.quests) do
			if p.point and q.isComplete == 1 then
				quest = q
				break
			end
		end
		local main = MainQuest()
		if main and not main:IsMain(quest.titleKey) then
			wmp:FollowQuest(quest, "worldMapObjective")
			lastCheck = nil
		end
	end
end

-- (by what they are for: a button keeps its frame level)
local free = { number = {}, turnin = {}, giver = {}, npc = {}, dot = {} }
local made = 0

local function Button(what)
	made = made + 1
	local b = CreateFrame("Button", "OpenMapVanillaUnrealQuest" .. made, UIParent)
	b:Hide()
	b.what = what
	b.tex = b:CreateTexture(nil, "ARTWORK")
	b.tex:SetAllPoints(b)
	if what == "number" then
		b.glow = b:CreateTexture(nil, "BACKGROUND")
		b.glow:SetPoint("CENTER", b, "CENTER", 0, 0)
		b.glow:SetWidth(27 * 1.6)
		b.glow:SetHeight(27 * 1.6)
		b.glow:SetTexture(PINS .. "questpoi-v2")
		b.glow:SetTexCoord(3 / 8, 4 / 8, 0, 1)
		b.glow:SetVertexColor(1, 1, 1, 0.75)
		b.glow:Hide()
		b.circle = b:CreateTexture(nil, "BORDER")
		b.circle:SetAllPoints(b)
		b.hover = b:CreateTexture(nil, "BORDER")
		b.hover:SetAllPoints(b)
		b.hover:SetTexture(PINS .. "questpoi-v2")
		b.hover:SetTexCoord(1 / 8, 2 / 8, 0, 1)
		b.hover:Hide()
		b.text = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		b.text:SetPoint("CENTER", b, "CENTER", 0, 0)
	end
	b:RegisterForClicks("LeftButtonUp")
	b:SetScript("OnEnter", OnEnter)
	b:SetScript("OnLeave", OnLeave)
	b:SetScript("OnHide", OnLeave)
	b:SetScript("OnClick", OnClick)
	return b
end

-- (ClientAPI.lua's QuestPOI: the circles' strip of 64-px cells, main 0 and active 2; the numbers 1-25
-- in 32-px cells, 8 a row, the gold ones four rows down, cut to 24 px)
local function DrawNumber(b, p)
	local cell = p.main and 2 or 0
	b.circle:SetTexture(PINS .. "questpoi-v2")
	b.circle:SetTexCoord(cell / 8, (cell + 1) / 8, 0, 1)
	if p.n > 25 then
		b.tex:Hide()
		b.text:SetText(p.n)
		if p.main then b.text:SetTextColor(0.05, 0.05, 0.05) else b.text:SetTextColor(1, 0.82, 0) end
		return
	end
	b.text:SetText("")
	local row = math.floor((p.n - 1) / 8)
	local col = p.n - 1 - row * 8
	if not p.main then row = row + 4 end
	b.tex:SetTexture(PINS .. "QuestPOINumbers")
	b.tex:SetTexCoord((col * 32 + 4) / 256, (col * 32 + 28) / 256, (row * 32 + 4) / 256, (row * 32 + 28) / 256)
	b.tex:Show()
end

local function Take(p)
	local b = table.remove(free[p.what]) or Button(p.what)
	p.button, b.pin = b, p
	b.unrealQuestAvailableQuestIds = p.ids      -- (what WorldMapPins:OnGiverClick reads)
	b.unrealQuestNpcTarget = p.target           -- (and NpcPins:ToggleLootPanel)
	b.to, b.t = Grown(p) and GROW or 1, 1
	b.from = b.to
	Resize(b, b.to)
	Fade(b)
	if p.what == "number" then
		DrawNumber(b, p)
	else
		b.tex:SetTexture(p.tex)
		b.tex:SetVertexColor(p.r or 1, p.g or 1, p.b or 1)
	end
	API:AddPinWorld(ME, b, p.x, p.y, LEVEL[p.what])
	Dress(b)
end

local function Release(p)
	local b = p.button
	local C = UnrealQuest.Client
	if C.IsGiverQuestMenuOpenFor(b) then C.HideGiverQuestMenu() end
	if C.IsLootPanelOpenFor(b) then Module("NpcPins"):CloseLootPanel() end
	Undress(b)
	b.pulsing = nil
	p.button, b.pin = nil, nil
	API:RemovePin(ME, b)
	OM.tinsert(free[b.what], b)
end

local function ReleaseZone(zone)
	if not zone then return end
	for _, p in ipairs(zone.marks) do if p.button then Release(p) end end
	for _, p in ipairs(zone.dots) do if p.button then Release(p) end end
end

-- buttons for the pins in view, the marks before the dots
local function Show()
	local view = S.cx .. ":" .. S.cy .. ":" .. S.zoom .. ":" .. S.w .. ":" .. S.h .. ":" .. stamp
	if view == lastView then return end
	lastView = view
	local near, n = S.zoom / S.fit >= MIN_ZOOM, 0
	if patrolStamp ~= stamp or patrolNear ~= near then
		patrolStamp, patrolNear = stamp, near
		Patrols(near)
		RestyleAreas()
	end
	for _, list in ipairs({ "marks", "dots" }) do
		for _, zone in pairs(scene) do
			for _, p in ipairs(zone[list]) do
				if n < MAX and (near or p.far) and OM.InView(p.x, p.y, 1.05) then
					n = n + 1
					if not p.button then Take(p) end
				elseif p.button then
					Release(p)
				end
			end
		end
	end
end

--------------------------------------------------------------------------------
-- The work
--------------------------------------------------------------------------------

local worker = CreateFrame("Frame")
worker:Hide()
worker:SetScript("OnUpdate", function()
	local t = OM.clock()
	while queue do
		local area = queue[at]
		at = at + 1
		if not area then
			queue = nil
			break
		end
		local ok, zone = pcall(Zone, area, API:AreaFile(area))
		if ok then
			ReleaseZone(scene[area])
			scene[area] = zone
			stamp = stamp + 1
		elseif not worker.failed then
			worker.failed = true
			OM.Print("unrealQuest's pins failed: " .. tostring(zone))
		end
		if OM.clock() - t > STEP then break end
	end
	if not queue then
		Areas()
		Arrival()
		while making and OM.clock() - t <= STEP do MakeArea() end
		if not making then worker:Hide() end
	end
	Show()
end)

local listening
local function Update()
	if not Ready() then return end
	if not listening then
		listening = true
		-- (a kill or an item counted changes no place: the tooltips read the quest as it is)
		Module("QuestState"):AddListener(function(event, quest, moved)
			if event ~= "QUEST_OBJECTIVES_CHANGED" or moved then questStamp = questStamp + 1 end
		end)
	end
	local now = GetTime()
	if not lastCheck or now - lastCheck >= CHECK then
		lastCheck = now
		local signature = Signature()
		if signature ~= lastSignature then
			Begin()
			lastSignature = Signature()     -- (with this pass's items)
		end
	end
	if queue or making then worker:Show() end
	-- (full screen only: in a window it covers too much of the map, and unrealQuest's own is on the screen)
	if S.full then BorrowTracker() else ReturnTracker() end
	TurnLoot()
	Show()
end

API:RegisterCallback(ME, "Update", Update)
API:RegisterCallback(ME, "Hide", function()
	worker:Hide()
	EndFollow()
	blinkStart = nil
	if not Ready() then return end
	hover.area = nil
	if focus then SetFocus(nil) end
	if pulse then EndPulse() end
	UnrealQuest.Client.HideGiverQuestMenu()
	if UnrealQuest.Client.IsLootPanelOpen() then Module("NpcPins"):CloseLootPanel() end
	ReturnAll()
end)

--------------------------------------------------------------------------------
-- Not the map's: the grey rules unrealQuest draws between the quests of a tooltip (a tracker row's, the
-- minimap's) are its textures on the game's own GameTooltip, hidden only before its next one: an item's or a
-- creature's tooltip kept them. Hidden here as soon as the tooltip isn't its own.
-- And the window it lays over a creature's tooltip stands down with the cursor on this map, as on the game's
-- own open map (EntityTooltip:Refresh): it would cover the pins' tooltips, and show what's behind the map.
--------------------------------------------------------------------------------

local rules = CreateFrame("Frame")
rules:Hide()
rules:SetScript("OnUpdate", function()
	if UnrealQuest.Client.IsGameTooltipAddonOwned() then return end
	rules:Hide()
	for _, rule in ipairs(GameTooltip.unrealQuestSeparators or {}) do rule:Hide() end
end)

-- (unrealQuest loads before this addon or after)
local ruled
local function WatchTooltip()
	local C = type(UnrealQuest) == "table" and UnrealQuest.Client
	if ruled or not C or not C.ShowGameTooltip or not C.IsGameTooltipAddonOwned then return end
	ruled = true
	local show = C.ShowGameTooltip
	C.ShowGameTooltip = function(a1, a2, a3)
		local shown = show(a1, a2, a3)
		if GameTooltip.unrealQuestSeparators then rules:Show() end
		return shown
	end
	local over = C.IsCursorOverOpenWorldMap
	if over then
		C.IsCursorOverOpenWorldMap = function()
			local _, _, here = API:GetCursorPoint()
			return here or over()
		end
	end
end

local watch = CreateFrame("Frame")
watch:RegisterEvent("ADDON_LOADED")
watch:RegisterEvent("PLAYER_LOGIN")
watch:SetScript("OnEvent", WatchTooltip)
