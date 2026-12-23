--------------------------------------------------------------------------------
-- /openmap (/omv): the map; blizzard, plugins, stats, help
--------------------------------------------------------------------------------

local OM = OpenMapVanilla
local S = OM.state

-- the addons it works with: folder -> name, and the owner of its pins and lines (API.lua)
local ADDONS = {
	pfQuest = { "pfQuest", "pfQuest" },
	EH_Quest = { "EH_Quest", "pfQuest" },
	KoQuest = { "KoQuest", "KoQuest" },
	unrealQuest = { "UnrealQuest", "unrealQuest" },
	["!Questie"] = { "Questie", "Questie" },
	TomTom = { "TomTom", "HereBeDragonsPins" },
	ZygorGuidesViewerNG = { "Zygor Guides", "Zygor" },
	Gatherer = { "Gatherer", "Gatherer" },
}
local GREEN, YELLOW, RED, GREY = "|cff40d040", "|cffffd100", "|cffff5040", "|cff999999"

local function Count(n, what)
	return n .. " " .. what .. (n == 1 and "" or "s")
end

-- /openmap plugins: which of them it has found and what each has on the map. What the client said of them
-- as this addon loaded goes to the saved variables (OpenMapVanillaDB.plugins), for a bug report.
local function Plugins()
	local missing, raw = {}, {}
	OM.Print("addons it works with:")
	for _, q in ipairs(OM.asked) do
		local name, owner = ADDONS[q.name][1], ADDONS[q.name][2]
		local loaded = IsAddOnLoaded(q.name)
		local pins, lines = 0, OM.API:CountLines(owner)
		for _ in pairs(OM.API:GetPins(owner)) do pins = pins + 1 end
		OM.tinsert(raw, q.name .. ": " .. (q.yes and "on" or "off") .. " (" .. q.said .. "), now loaded " .. tostring(loaded)
			.. ", " .. pins .. " pins, " .. lines .. " lines")
		local color, text
		if loaded and not q.yes then
			color, text = RED, "running, but OpenMap didn't notice it. Try /reload; if it stays so, please report it."
		elseif loaded and pins + lines > 0 then
			text = pins > 0 and Count(pins, "pin") or ""
			if lines > 0 then text = text .. (pins > 0 and ", " or "") .. Count(lines, "line") end
			color, text = GREEN, "works, " .. text .. " on the map"
		elseif loaded and OM.win:IsShown() then
			color, text = GREEN, "works, nothing to show right now"
		elseif loaded then
			color, text = GREEN, "found (open the map to see what it shows)"
		elseif q.disabled then
			color, text = YELLOW, "installed, but turned off in the AddOns list"
		elseif q.yes then
			color, text = YELLOW, "installed, but it isn't running"
		else
			OM.tinsert(missing, name)
		end
		if text then DEFAULT_CHAT_FRAME:AddMessage("  " .. name .. ": " .. color .. text .. "|r") end
	end
	if OM.CLIENT and OM.clientState ~= "loaded" then
		DEFAULT_CHAT_FRAME:AddMessage("  " .. YELLOW .. OM.CLIENT_ADDON .. " (the maps only this client has) isn't loaded: "
			.. tostring(OM.clientState) .. "|r")
	end
	if OM.CLIENT then OM.tinsert(raw, OM.CLIENT_ADDON .. ": " .. tostring(OM.clientState)) end
	if missing[1] then
		DEFAULT_CHAT_FRAME:AddMessage("  " .. GREY .. "Not installed: " .. table.concat(missing, ", ") .. "|r")
	end
	OM.DB().plugins = raw
end

local HELP = {
	{ "", "open or close the map" },
	{ "blizzard", "switch M between this map and the game's own" },
	{ "plugins", "which addons it works with, and what they have on the map" },
	{ "stats", "technical numbers (textures, drawing time)" },
	{ "help", "this list" },
}

local function Help()
	OM.Print("commands (/omv is the same as /openmap):")
	for _, h in ipairs(HELP) do
		DEFAULT_CHAT_FRAME:AddMessage("  " .. YELLOW .. "/openmap" .. (h[1] ~= "" and " " .. h[1] or "") .. "|r: " .. h[2])
	end
	OM.Print("M now opens " .. (OM.DB().blizzard and "the game's own map." or "this map."))
end

SLASH_OPENMAPVANILLA1 = "/openmap"
SLASH_OPENMAPVANILLA2 = "/omv"
SlashCmdList["OPENMAPVANILLA"] = function(msg)
	msg = string.lower(msg or "")
	if msg == "" then
		OM.Toggle()
	elseif msg == "blizzard" then
		local db = OM.DB()
		db.blizzard = not db.blizzard or nil
		OM.Print(db.blizzard and "the game's own world map on M (/openmap blizzard: this one again)"
			or "this map on M, instead of the game's own")
	elseif msg == "plugins" then
		Plugins()
	elseif msg == "stats" then
		OM.Print(string.format("textures %d, tiles in view %d (level %d), minimap %d (%.0f%%), last layout %.1f ms, screen px/unit %.2f",
			S.textures, S.tiles, S.level, S.miniTiles or 0, (S.mini or 0) * 100, OM.ToMs(S.layoutMs), OM.view:GetEffectiveScale() * OM.ScreenPx()))
	else
		-- (help, and whatever it doesn't know)
		Help()
	end
end
