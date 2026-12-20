--------------------------------------------------------------------------------
-- The frames: a window (or the whole screen) with a title and a hint line, and in
-- it the view: a ScrollFrame that never scrolls (Init.lua), its scroll child, and
-- the canvas, the continent at the current zoom, re-anchored inside it to pan.
-- Their sizes and places, the border and the buttons: Border.lua.
--------------------------------------------------------------------------------

local OM = OpenMapVanilla
local S = OM.state

local win = CreateFrame("Frame", "OpenMapVanillaFrame", UIParent)
win:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
win:SetFrameStrata("HIGH")
win:EnableMouse(true)
win:Hide()
OM.tinsert(UISpecialFrames, "OpenMapVanillaFrame")

local title = win:CreateFontString(nil, "OVERLAY", "GameFontNormal")
title:SetHeight(16)
title:SetJustifyH("CENTER")

local hint = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
hint:SetHeight(18)
hint:SetJustifyH("CENTER")
hint:SetText("Wheel: zoom   Drag: pan   Click: zoom in   Right-click: zoom out   /openmap help: commands")

local view = CreateFrame("ScrollFrame", nil, win)

local child = CreateFrame("Frame", nil, view)
view:SetScrollChild(child)

local canvas = CreateFrame("Frame", nil, child)
canvas:SetPoint("TOPLEFT", child, "TOPLEFT", 0, 0)

OM.win, OM.title, OM.hint, OM.view, OM.child, OM.canvas = win, title, hint, view, child, canvas
OM.base = canvas:GetFrameLevel()

-- The canvas's layers: OM.Layer(level) is a new frame on it at frame level base + level, under what's on a
-- higher one. 1.12 draws what's in a ScrollFrame in the order it was added to its parent, whatever the levels,
-- and many layers are made only when they first show: there each goes into one of these (made in order now),
-- the highest up to its level.
local _, _, _, interface = GetBuildInfo()
OM.UA = (GetUECvar or tonumber(interface) == 5875) and true or false        -- (1.12 says 11200)
local LEVELS = { 1, 2, 12, 40, 42, 45, 47, 48, 49, 56, 57, 58, 59, 70, 200 }
local slots = {}

local function NewLayer(parent, level)
	local f = CreateFrame("Frame", nil, parent)
	f:SetFrameLevel(level)
	f:SetPoint("TOPLEFT", canvas, "TOPLEFT", 0, 0)
	f:SetWidth(1)
	f:SetHeight(1)
	return f
end
OM.NewLayer = NewLayer

if not OM.UA then
	for i, level in ipairs(LEVELS) do slots[i] = NewLayer(canvas, OM.base + level) end
end

function OM.Layer(level)
	local parent = canvas
	for i, f in ipairs(slots) do
		if LEVELS[i] <= level then parent = f end
	end
	return NewLayer(parent, OM.base + level)
end
