--------------------------------------------------------------------------------
-- This map instead of the game's own: M (the TOGGLEWORLDMAP binding), the micro
-- button and anything else calling ToggleWorldMap open it, and when something
-- shows WorldMapFrame (ShowUIPanel: a quest's "show map", another addon) it is
-- closed again at once and this one opens. /openmap blizzard turns that off
-- (OpenMapVanillaDB.blizzard).
--
-- Full screen as the game's map is, or in a window that you drag by its edge
-- and that keeps its place (OpenMapVanillaDB.pos). Which: what the size button
-- was last set to (OpenMapVanillaDB.size), else ElvUI's "Smaller World Map" (it
-- puts the game's map in a window; that map isn't shown here, so its setting
-- goes to this one). ElvUI's setting changed after the button: ElvUI's again, so
-- the last one changed counts, and neither writes the other's.
--------------------------------------------------------------------------------

local OM = OpenMapVanilla
local S = OM.state
local win = OM.win

-- (the saved variables come in after the files have run: looked up when used)
function OM.DB()
	if type(OpenMapVanillaDB) ~= "table" then OpenMapVanillaDB = {} end
	return OpenMapVanillaDB
end

local function Replacing()
	return not OM.DB().blizzard
end

-- ElvUI's "Smaller World Map" setting (account wide: E.global.general.smallerWorldMap)
local function ElvWindowed()
	local ok, on = pcall(function()
		local E = ElvUI and ElvUI[1]
		return E and E.global and E.global.general and E.global.general.smallerWorldMap
	end)
	return ok and on and true or false
end

-- in a window or full screen; size: { "window" or "full", ElvUI's setting as the button was pressed }
local function Windowed()
	local db, elv = OM.DB(), ElvWindowed()
	local said = elv and "on" or "off"
	if type(db.size) == "table" and db.size[2] ~= said then db.size = nil end
	if type(db.size) == "table" then return db.size[1] == "window" end
	return elv
end

-- (the size button)
function OM.SetWindowed(on)
	OM.DB().size = { on and "window" or "full", ElvWindowed() and "on" or "off" }
	OM.SetFullScreen(not on)
end

-- the window where it was left (or the screen's middle); full screen, the border's shadow past the edges
function OM.PlaceWindow()
	local pos = OM.DB().pos
	win:ClearAllPoints()
	if S.full then
		local left, top = OM.BorderShadow()
		win:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -left, top)
	elseif not pos then
		win:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
	else
		win:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", pos[1], pos[2])
	end
end

win:SetMovable(true)
win:SetScript("OnMouseDown", function()
	if not S.full and arg1 == "LeftButton" then
		win:StartMoving()
		win.moving = true
	end
end)
win:SetScript("OnMouseUp", function()
	if not win.moving then return end
	win:StopMovingOrSizing()
	win.moving = nil
	local left, top = win:GetLeft(), win:GetTop()
	if left and top then
		OM.DB().pos = { left, top }
		OM.PlaceWindow()
	end
end)

-- open: full screen, or the window
function OM.Open()
	if win:IsShown() then return end
	OM.LoadClient()
	OM.SetFullScreen(not Windowed())
	win:Show()
end

function OM.Toggle()
	if win:IsShown() then win:Hide() else OM.Open() end
end

local blizzardToggle = ToggleWorldMap
function ToggleWorldMap()
	if Replacing() then
		OM.Toggle()
	elseif blizzardToggle then
		blizzardToggle()
	end
end

-- the game's map shown by something else: hidden as soon as it's up (the frame after: ShowUIPanel
-- finishes first), unseen meanwhile, and this one opened. (Its full-screen presentation may have
-- hidden the UI: shown again.)
local swap = CreateFrame("Frame")
swap:Hide()
swap:SetScript("OnUpdate", function()
	swap:Hide()
	if WorldMapFrame:IsVisible() then HideUIPanel(WorldMapFrame) end
	if WorldMapFrame:IsVisible() then WorldMapFrame:Hide() end
	WorldMapFrame:SetAlpha(1)
	if not UIParent:IsShown() then UIParent:Show() end
	OM.Open()
end)

-- (called again after an addon that has set the script anew: Plugins/Questie.lua)
local hook
function OM.HookGameMap()
	local before = WorldMapFrame:GetScript("OnShow")
	if hook and before == hook then return end
	hook = function(a1, a2, a3)
		if before then before(a1, a2, a3) end
		if Replacing() then
			WorldMapFrame:SetAlpha(0)
			swap:Show()
		end
	end
	WorldMapFrame:SetScript("OnShow", hook)
end
OM.HookGameMap()
