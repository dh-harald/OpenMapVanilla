--------------------------------------------------------------------------------
-- The map's border, the game's own: the small world map's of 3.3.5 (1.12 had no windowed
-- map), in a window and full screen, where its shadow falls off the screen. With its two
-- buttons: close, and window <-> full screen.
--
-- An edge is a picture cut into parts: the ones with the
-- ornaments and the corners keep their size, the plain ones between (FILL) are repeated,
-- every second one mirrored so that they meet, an odd number of them so that they meet
-- their neighbours too.
--
-- For a skin: OpenMapVanilla.SetBorder (below; API.md).
--------------------------------------------------------------------------------

local OM = OpenMapVanilla
local S = OM.state
local win, title, hint, view, child = OM.win, OM.title, OM.hint, OM.view, OM.child

local MEDIA = "Interface\\AddOns\\OpenMapVanilla\\Media\\"
local FILL = true

-- left, top, right, bottom: how thick it is; shadow: how much of that is the shadow round it. across: the
-- parts of the top and bottom edge, along the picture; down: of the sides, between those (from: where they
-- begin, mid: where the sides' second half does). rows: where the halves (0..512, 512..) of the top and
-- bottom edge are in the texture.
local BORDER = {
	left = 12, top = 25, right = 9, bottom = 34, shadow = { 4, 0, 2, 5 },
	rows = { 0, 26, 52, 87 }, from = 25, mid = 215,
	across = { { 0, 20 }, { 20, 184, FILL }, { 184, 512 }, { 512, 593 } },
	down = { { 25, 105 }, { 105, 215, FILL }, { 215, 406 } },
	black = { 6, 2, 4, 8 }, close = { 3, 5 }, size = { -19, 5 }, title = 11, hint = 20,
}

--------------------------------------------------------------------------------
-- The buttons
--------------------------------------------------------------------------------

local close = CreateFrame("Button", "OpenMapVanillaCloseButton", win, "UIPanelCloseButton")
close:SetScript("OnClick", function() win:Hide() end)

local size = CreateFrame("Button", "OpenMapVanillaSizeButton", win)
size:SetWidth(32)
size:SetHeight(32)
size:SetHighlightTexture("Interface\\Buttons\\UI-Panel-MinimizeButton-Highlight", "ADD")
size:SetScript("OnClick", function()
	GameTooltip:Hide()
	OM.SetWindowed(S.full)
end)
size:SetScript("OnEnter", function()
	GameTooltip:SetOwner(size, "ANCHOR_LEFT")
	GameTooltip:SetText(S.full and "Show in a window" or "Show full screen")
	GameTooltip:Show()
end)
size:SetScript("OnLeave", function() GameTooltip:Hide() end)

OM.closeButton, OM.sizeButton = close, size

--------------------------------------------------------------------------------
-- The edges
--------------------------------------------------------------------------------

local black = win:CreateTexture(nil, "BACKGROUND")
black:SetTexture(0, 0, 0, 1)

local pieces, used = {}, 0
OM.border = pieces              -- (its textures, on OM.win)

local function Piece(x, y, w, h, file, l, r, t, b)
	used = used + 1
	local p = pieces[used]
	if not p then
		p = win:CreateTexture(nil, "BORDER")
		pieces[used] = p
	end
	if p.file ~= file then
		p:SetTexture(file)
		p.file = file
	end
	p:SetTexCoord(l, r, t, b)
	p:ClearAllPoints()
	p:SetPoint("TOPLEFT", win, "TOPLEFT", x, -y)
	p:SetWidth(w)
	p:SetHeight(h)
	p:Show()
end

-- the parts laid out along length: put(at, size, from, to) for each, from > to a mirrored one
local function Lay(parts, length, put)
	local fixed, fill = 0, 0
	for _, s in ipairs(parts) do
		if s[3] then fill = fill + s[2] - s[1] else fixed = fixed + s[2] - s[1] end
	end
	-- (too short for it all: everything smaller)
	local k, stretch = 1, (length - fixed) / fill
	if stretch < 0.1 then
		k = length / (fixed + fill * 0.1)
		stretch = 0.1
	end
	local at = 0
	for _, s in ipairs(parts) do
		local w = (s[2] - s[1]) * k
		if s[3] then
			w = w * stretch
			-- (as many as bring each nearest its own size: 1, 3, 5 ...)
			local n = 1
			while stretch / n > (n + 2) / n / math.sqrt((n + 2) / n) do n = n + 2 end
			for i = 1, n do
				local a, b = OM.floor(at + w * (i - 1) / n + 0.5), OM.floor(at + w * i / n + 0.5)
				if i / 2 == OM.floor(i / 2) then put(a, b - a, s[2], s[1]) else put(a, b - a, s[1], s[2]) end
			end
		else
			local a = OM.floor(at + 0.5)
			put(a, OM.floor(at + w + 0.5) - a, s[1], s[2])
		end
		at = at + w
	end
end

local function Edges(b, w, h)
	local file, sides = MEDIA .. "Border", MEDIA .. "BorderSides"
	-- top, bottom
	for i = 0, 1 do
		local y, thick = i == 0 and 0 or h - b.bottom, i == 0 and b.top or b.bottom
		Lay(b.across, w, function(at, len, from, to)
			local half = math.min(from, to) >= 512 and 1 or 0
			local row = b.rows[i * 2 + half + 1]
			Piece(at, y, len, thick, file, (from - half * 512) / 512, (to - half * 512) / 512, row / 256, (row + thick) / 256)
		end)
	end
	-- left, right
	for i = 0, 1 do
		local x, thick = i == 0 and 0 or w - b.right, i == 0 and b.left or b.right
		Lay(b.down, h - b.top - b.bottom, function(at, len, from, to)
			local half = math.min(from, to) >= b.mid and 1 or 0
			local start = half == 1 and b.mid or b.from
			local col = half * 32 + i * 16
			Piece(x, b.top + at, thick, len, sides, col / 64, (col + thick) / 64, (from - start) / 512, (to - start) / 512)
		end)
	end
end

--------------------------------------------------------------------------------
-- The frames at their size
--------------------------------------------------------------------------------

local skin

-- how thick the border is: left, top, right, bottom
function OM.BorderSize()
	local b = skin or BORDER
	return b.left, b.top, b.right, b.bottom
end

-- ... and how much of it goes off the screen's edges when it fills the screen
function OM.BorderShadow()
	if skin then return 0, 0, 0, 0 end
	return unpack(BORDER.shadow)
end

-- the frames around a view of S.w x S.h (UI units)
function OM.SizeFrames()
	local w, h = S.w, S.h
	local left, top, right, bottom = OM.BorderSize()
	local W, H = w + left + right, h + top + bottom
	win:SetWidth(W)
	win:SetHeight(H)
	view:ClearAllPoints()
	view:SetPoint("TOPLEFT", win, "TOPLEFT", left, -top)
	view:SetWidth(w)
	view:SetHeight(h)
	child:SetWidth(w)
	child:SetHeight(h)
	used = 0
	if not skin then
		local b = BORDER
		Edges(b, W, H)
		black:ClearAllPoints()
		black:SetPoint("TOPLEFT", win, "TOPLEFT", b.black[1], -b.black[2])
		black:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -b.black[3], b.black[4])
		close:ClearAllPoints()
		close:SetPoint("TOPRIGHT", win, "TOPRIGHT", b.close[1], b.close[2])
		size:ClearAllPoints()
		size:SetPoint("TOPRIGHT", win, "TOPRIGHT", b.size[1], b.size[2])
		size:SetNormalTexture(MEDIA .. (S.full and "SizeDown" or "SizeUp"))
		size:SetPushedTexture(MEDIA .. (S.full and "SizeDownPushed" or "SizeUpPushed"))
		title:ClearAllPoints()
		title:SetPoint("CENTER", win, "TOP", 0, -b.title)
		title:SetWidth(W - 110)
		hint:ClearAllPoints()
		hint:SetPoint("CENTER", win, "BOTTOM", 0, b.hint)
		hint:SetWidth(W - 40)
	end
	for i = used + 1, table.getn(pieces) do pieces[i]:Hide() end
	if skin and skin.OnSize then skin.OnSize(S.full and true or false, W, H) end
end

-- a skin's own border instead: how thick it is (left, top, right, bottom) and OnSize(full, width, height),
-- called whenever the frames have been sized (and once now). This border's textures are gone; the buttons,
-- the title and the hint stay where they are last: the skin puts them in their place. nil: this one again.
function OM.SetBorder(b)
	skin = b
	if b then black:Hide() else black:Show() end
	if S.live then OM.SetFullScreen(S.full) else OM.SizeFrames() end
end

OM.SizeFrames()
