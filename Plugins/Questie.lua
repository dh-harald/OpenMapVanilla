--------------------------------------------------------------------------------
-- Plugin: Questie (3.x for 1.12, the folder "!Questie"). What it draws on the
-- game's map, every zone's at once: your quests' objectives and the "?" to hand
-- in at (QuestieMapNotes) and the "!" you can take, which it works out only for
-- the zone the game's map is on (SetAvailableQuests): asked here zone by zone,
-- by the same level settings. Its icons and sizes, its rule for which quests show
-- (all, or the tracked), its tooltip and clicks (its own functions):
--   click on a quest's icon     its arrow points there
--   Shift + click on a "!"      mark the quest done (several there: its menu)
-- Made again whenever Questie redraws its own (Questie:RedrawNotes). The "!" show
-- from about a zone's zoom, as on its continent maps there are none. The ones in
-- view only (MAX). And its "Toggle Questie" button, from the game's map.
-- Through OpenMapVanilla.API (API.md).
--------------------------------------------------------------------------------

if not OpenMapVanilla.HasAddOn("!Questie") then return end

local OM = OpenMapVanilla
local API = OM.API
local S = OM.state
local ME = "Questie"

local MIN_ZOOM = 2              -- the "!": times the zoom where the world fits
local MAX = 1000                -- on the map at once

local marks, dirty = {}, true   -- { x, y (world), quests (its notes there), far (shown from any zoom) }
local free, made = {}, 0
local lastView, lastLevel

--------------------------------------------------------------------------------
-- What's where
--------------------------------------------------------------------------------

-- its continent and zone numbers -> the map's file (its own table, in the English client's order)
local files
local function File(c, z)
	if not files then
		files = {}
		for file, v in pairs(QuestieZones) do
			if type(v[4]) == "number" and v[4] > 0 and v[5] then files[v[4] .. ":" .. v[5]] = file end
		end
	end
	return files[c .. ":" .. z]
end

-- whether a note of your quests' is drawn (DRAW_NOTES)
local function Drawn(note)
	if QuestieConfig.alwaysShowQuests == true then return true end
	if QuestieConfig.alwaysShowQuests ~= false then return false end
	if note.icontype == "complete" then return true end
	local tracked = QuestieTrackedQuests[note.questHash]
	return type(tracked) == "table" and tracked.tracked ~= false
end

-- where a quest is taken (SetAvailableQuests: the giver's first place)
local function Giver(hash)
	local quest = QuestieHashMap[hash]
	local by = quest and quest.startedBy
	local giver = by and (QuestieMonsters[by] or QuestieObjects[by])
	return giver and giver.locations and giver.locations[1]
end

local function Rebuild()
	dirty = nil
	lastView = nil
	lastLevel = UnitLevel("player")
	local old = marks
	marks = {}
	local at = {}
	-- (one icon for all the notes on a spot, the first one's: as Questie does)
	local function Add(file, note, far)
		local key = file .. ":" .. note.x .. ":" .. note.y
		local m = at[key]
		if not m then
			local wx, wy = API:WorldPoint(file, note.x, note.y)
			if not wx then return end
			m = { key = key, x = wx, y = wy, quests = {}, far = far }
			at[key] = m
			OM.tinsert(marks, m)
		end
		OM.tinsert(m.quests, note)
	end
	for c, zones in pairs(QuestieMapNotes) do
		for z, notes in pairs(zones) do
			local file = File(c, z)
			if file then
				for _, note in pairs(notes) do
					if Drawn(note) then Add(file, note, true) end
				end
			end
		end
	end
	if Active == true then
		local low = QuestieConfig.minLevelFilter and lastLevel - QuestieConfig.minShowLevel or 0
		local high = QuestieConfig.maxLevelFilter and lastLevel + QuestieConfig.maxShowLevel or lastLevel
		for file, v in pairs(QuestieZones) do
			if type(v[4]) == "number" and v[4] > 0 and v[5] and v[5] > 0 then
				for _, hash in pairs(Questie:GetAvailableQuestHashes(file, low, high)) do
					local place = Giver(hash)
					if place then
						Add(file, { x = place[2], y = place[3], continent = v[4], zoneid = v[5], icontype = "available",
							questHash = hash, objectiveid = -1 })
					end
				end
			end
		end
	end
	-- (a spot still there keeps its button: the one under the mouse isn't taken away)
	for _, m in ipairs(old) do
		local now = at[m.key]
		if m.button and now then
			now.button, m.button = m.button, nil
		end
	end
	return old
end

--------------------------------------------------------------------------------
-- The buttons
--------------------------------------------------------------------------------

local function OnLeave()
	if GameTooltip:IsOwned(this) then GameTooltip:Hide() end
end

local function Button()
	made = made + 1
	local b = CreateFrame("Button", "OpenMapVanillaQuestie" .. made, UIParent)
	b:Hide()
	b.texture = b:CreateTexture(nil, "ARTWORK")
	b.texture:SetAllPoints(b)
	-- (not "WorldMapNote": its tooltip is then the GameTooltip, not the game's map's)
	b.type = "OpenMapVanilla"
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	b:SetScript("OnEnter", Questie_Tooltip_OnEnter)
	b:SetScript("OnLeave", OnLeave)
	b:SetScript("OnHide", OnLeave)
	b:SetScript("OnClick", Questie_AvailableQuestClick)
	return b
end

-- (data, quests: what its tooltip and click read)
local function Dress(m)
	local b, note = m.button, m.quests[1]
	b.data, b.quests = note, m.quests
	local size = 16 * (QUESTIE_NOTES_MAP_ICON_SCALE or 1.2)
	b:SetWidth(size)
	b:SetHeight(size)
	b.texture:SetTexture(QuestieIcons[note.icontype] and QuestieIcons[note.icontype].path)
	API:AddPinWorld(ME, b, m.x, m.y, { level = note.icontype == "complete" and 12 or note.icontype == "available" and 10 or 11 })
end

local function Release(m)
	local b = m.button
	if not b then return end
	m.button = nil
	API:RemovePin(ME, b)
	OM.tinsert(free, b)
end

local function Update()
	if not (QuestieConfig and QuestieTrackedQuests and QuestieSeenQuests and QuestieZones) then return end
	local again = dirty or UnitLevel("player") ~= lastLevel
	if again then
		for _, m in ipairs(Rebuild()) do Release(m) end
	end
	local view = S.cx .. ":" .. S.cy .. ":" .. S.zoom .. ":" .. S.w .. ":" .. S.h
	if view == lastView then return end
	lastView = view
	local near, n = S.zoom / S.fit >= MIN_ZOOM, 0
	for _, m in ipairs(marks) do
		if n < MAX and (near or m.far) and OM.InView(m.x, m.y, 1.05) then
			n = n + 1
			if not m.button then
				m.button = table.remove(free) or Button()
				Dress(m)
			elseif again then
				Dress(m)
			end
		else
			Release(m)
		end
	end
end

--------------------------------------------------------------------------------
-- Its button on the game's map, in this one's corner while it's open
--------------------------------------------------------------------------------

local home

local function BorrowToggle()
	local b = Questie_Toggle
	if not b or home then return end
	home = { b:GetParent(), b:GetFrameStrata(), b:GetFrameLevel() }
	API:MoveFrame(b, OM.win, OM.win:GetFrameStrata(), API:TopLevel())
	b:ClearAllPoints()
	b:SetPoint("TOPLEFT", OM.view, "TOPLEFT", 10, -10)
end

local function ReturnToggle()
	local b = Questie_Toggle
	if not b or not home then return end
	API:MoveFrame(b, home[1], home[2], home[3])
	home = nil
	b:ClearAllPoints()
	-- (Questie.xml's place)
	b:SetPoint("RIGHT", WorldMapContinentDropDown, "LEFT", 10, 2)
end

-- (it loads before this addon or after: hooked once it's there)
local hooked
local function Hook()
	if type(Questie) ~= "table" or type(Questie.RedrawNotes) ~= "function" or not QuestieMapNotes then return end
	-- (its "resizemap" sets the game's map's OnShow anew, with every addon loaded: this map's hook with it)
	if QuestieConfig and QuestieConfig.resizeWorldmap then OM.HookGameMap() end
	if hooked then return end
	hooked = true
	local redraw = Questie.RedrawNotes
	Questie.RedrawNotes = function(self)
		redraw(self)
		dirty = true            -- (the next Update's: its toggle redraws twice)
	end
	API:RegisterCallback(ME, "Update", Update)
	API:RegisterCallback(ME, "Show", BorrowToggle)
	API:RegisterCallback(ME, "Hide", ReturnToggle)
end

local watch = CreateFrame("Frame")
watch:RegisterEvent("ADDON_LOADED")
watch:RegisterEvent("PLAYER_LOGIN")
watch:SetScript("OnEvent", Hook)
