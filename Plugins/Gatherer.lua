--------------------------------------------------------------------------------
-- Plugin: Gatherer (1.12). Its nodes (GatherItems[continent][zone index][name]:
-- x, y 0..100 on the zone's map), every zone's at once (Gatherer draws only the
-- zone the game's map is on), each where it is: its icons, its filters (herbs,
-- ore, treasure, the ones you're interested in, skill levels), its size and
-- opacity settings, its tooltip (Alt: more), and Alt + right-click for its node
-- editor. Rebuilt whenever Gatherer redraws its own (GatherMain_Draw). Shown from
-- about a zone's zoom (a continent holds thousands), the ones in view only (MAX).
-- A zone index is the client's own (GetMapZones order), as Gatherer stores it.
-- Through OpenMapVanilla.API (API.md).
--------------------------------------------------------------------------------

if not OpenMapVanilla.HasAddOn("Gatherer") then return end

local OM = OpenMapVanilla
local API = OM.API
local S = OM.state
local ME = "Gatherer"

local MIN_ZOOM = 4              -- times the zoom where the world fits: none further out
local MAX = 600                 -- on the map at once

local nodes, dirty = {}, true
local pool, shown = {}, 0
local lastView

-- a gathered thing's kind as GatherMain_Draw decides it: shown?, type (0 treasure, 1 herb, 2 ore),
-- specific type (the icon's name)
local function Kind(gatherName, SETTINGS)
	local gatherType, allowed
	local specificType = Gatherer_FindOreType(gatherName)
	if specificType then
		gatherType, allowed = 2, Gatherer_GetFilter("mining")
	else
		specificType = Gatherer_FindTreasureType(gatherName)
		if specificType then
			gatherType, allowed = 0, Gatherer_GetFilter("treasure")
		else
			specificType = Gatherer_FindFishType and Gatherer_FindFishType(gatherName)
			if specificType then
				gatherType, allowed = 0, Gatherer_GetFilter("treasure")
			else
				specificType, gatherType, allowed = gatherName, 1, Gatherer_GetFilter("herbs")
			end
		end
	end
	specificType = specificType or "default"
	local interested = SETTINGS.interested and SETTINGS.interested[gatherType]
	local count = 0
	if interested then for _ in pairs(interested) do count = count + 1 end end
	local minSkill = 0
	if gatherType == 2 then minSkill = SETTINGS.minSetOreSkill or -1
	elseif gatherType == 1 then minSkill = SETTINGS.minSetHerbSkill or -1 end
	local skill, rare = Gather_SkillLevel and Gather_SkillLevel[specificType], Gather_RareMatch and Gather_RareMatch[specificType]
	local rareSkill = rare and Gather_SkillLevel[rare]
	if allowed and skill and minSkill > 0 and (minSkill > skill
		or (SETTINGS.rareOre == 1 and rareSkill and skill < rareSkill and minSkill > rareSkill)) then
		allowed = false
	end
	if allowed and count > 0 and not (interested[specificType] == true
		or (SETTINGS.rareOre == 1 and rare and interested[rare])) then
		allowed = false
	end
	return allowed, gatherType, specificType
end

-- every node Gatherer has that its filters let through, on the world
local function Rebuild()
	dirty = nil
	nodes = {}
	local SETTINGS = Gatherer_Settings
	if not (GatherItems and SETTINGS and SETTINGS.useMainmap) then return end
	local iconic = Gather_IconSet and Gather_IconSet["iconic"]
	if not iconic then return end
	for c = 1, 2 do
		local zones = { GetMapZones(c) }
		for z, things in pairs(GatherItems[c] or {}) do
			local zone = type(z) == "number" and zones[z]
			if zone and type(things) == "table" then
				for gatherName, list in pairs(things) do
					local allowed, gatherType, specificType = Kind(gatherName, SETTINGS)
					if allowed and type(list) == "table" then
						local typeName = Gatherer_EGatherType[gatherType]
						local set = iconic[typeName] or iconic["Default"]
						local icon = specificType
						if type(icon) == "number" then icon = Gatherer_GetDB_IconIndex(icon, typeName) end
						local tip = Gatherer_GetMenuName(SETTINGS.ToggleWorldNotes == 1 and gatherName or specificType)
						for i, info in pairs(list) do
							if type(info) == "table" and info.x and info.y and info.x > 0 and info.y > 0 then
								local wx, wy = API:WorldPoint(zone, info.x / 100, info.y / 100)
								if wx then
									local texture = set[icon] or set["default"]
									if info.gtype == "Default" or info.gtype == 3 then
										texture = iconic["Default"]["default"]
									end
									OM.tinsert(nodes, { wx, wy, texture, tip, gatherName, c, z, i, gatherType,
										type(info.icon) == "string" and Gather_DB_IconIndex[gatherType] or info.icon })
								end
							end
						end
					end
				end
			end
		end
	end
	lastView = nil
end

--------------------------------------------------------------------------------
-- The buttons
--------------------------------------------------------------------------------

local function OnEnter()
	GameTooltip:SetOwner(this, "ANCHOR_LEFT")
	if not IsAltKeyDown() then
		GameTooltip:SetText(this.tip or "")
	else
		local text, bonus = Gatherer_GetMenuName(this.gatherName)
		if bonus then text = text .. "\n" .. bonus end
		GameTooltip:SetText(string.format("%s\nc:%d z:%d l:%d", text or "", this.continent, this.zoneIndex, this.localIndex))
	end
	GameTooltip:Show()
end

local function OnLeave()
	GameTooltip:Hide()
end

-- Alt + right-click: Gatherer's node editor, brought over this map (it lives on the game's map)
local function OnClick()
	if arg1 ~= "RightButton" or not IsAltKeyDown() or not Gatherer_NodesEditFrame then return end
	GatherMainMapItem = GatherMainMapItem or {}
	GatherMainMapItem.continent = this.continent
	GatherMainMapItem.zoneIndex = this.zoneIndex
	GatherMainMapItem.gatherName = this.gatherName
	GatherMainMapItem.localIndex = this.localIndex
	GatherMainMapItem.gatherType = this.gatherType
	GatherMainMapItem.gatherIcon = this.gatherIcon
	local f = Gatherer_NodesEditFrame
	f:SetParent(UIParent)
	f:SetFrameStrata("FULLSCREEN_DIALOG")
	f:ClearAllPoints()
	f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
	f:Show()
end

local function Button(n)
	local b = CreateFrame("Button", "OpenMapVanillaGatherer" .. n, UIParent)
	b.tex = b:CreateTexture(nil, "ARTWORK")
	b.tex:SetAllPoints(b)
	b:RegisterForClicks("RightButtonUp")
	b:SetScript("OnEnter", OnEnter)
	b:SetScript("OnLeave", OnLeave)
	b:SetScript("OnClick", OnClick)
	b:Hide()
	pool[n] = b
	return b
end

local function Update()
	if not (GatherItems and Gatherer_Settings) then return end
	if dirty then Rebuild() end
	local view = S.cx .. ":" .. S.cy .. ":" .. S.zoom .. ":" .. S.w
	if view == lastView then return end
	lastView = view
	local used = 0
	if S.zoom / S.fit >= MIN_ZOOM then
		local SETTINGS = Gatherer_Settings
		local size = SETTINGS.IconSize or 12
		local alpha = SETTINGS.IconAlpha and SETTINGS.IconAlpha / 100 or 0.8
		for _, n in ipairs(nodes) do
			if used >= MAX then break end
			if OM.InView(n[1], n[2], 1.05) then
				used = used + 1
				local b = pool[used] or Button(used)
				if b.texture ~= n[3] then
					b.tex:SetTexture(n[3])
					b.texture = n[3]
				end
				b:SetWidth(size)
				b:SetHeight(size)
				b:SetAlpha(alpha)
				b.tip, b.gatherName, b.continent, b.zoneIndex = n[4], n[5], n[6], n[7]
				b.localIndex, b.gatherType, b.gatherIcon = n[8], n[9], n[10]
				API:AddPinWorld(ME, b, n[1], n[2], { level = 10 })
			end
		end
	end
	for j = used + 1, shown do API:RemovePin(ME, pool[j]) end
	shown = used
end

-- (Gatherer loads before this addon or after: hooked once it's there)
local function Hook()
	if OM.gathererHooked or type(GatherMain_Draw) ~= "function" then return end
	OM.gathererHooked = true
	local draw = GatherMain_Draw
	GatherMain_Draw = function()
		draw()
		dirty = true
		API:Refresh()
	end
	API:RegisterCallback(ME, "Update", Update)
	API:RegisterCallback(ME, "Show", function() dirty = true end)
end

local watch = CreateFrame("Frame")
watch:RegisterEvent("ADDON_LOADED")
watch:RegisterEvent("PLAYER_LOGIN")
watch:SetScript("OnEvent", Hook)
