# OpenMapVanilla API

OpenMap Vanilla replaces the game's world map with one stitched map of both continents, zoomed
from the whole world down to the minimap. Addons put their pins and lines on it through
`OpenMapVanilla.API`. They are shown in every zone at once, each where it is on the world: there is
no "current zone" to draw for.

This addon's own plugins (`Plugins/`: pfQuest, unrealQuest, Questie, TomTom, Zygor, Gatherer) use this API and nothing else, so they
are working examples.

## Getting it

```lua
-- in your .toc:  ## OptionalDeps: OpenMapVanilla
local OMV = OpenMapVanilla and OpenMapVanilla.API
if OMV then
  -- OMV.version is 1
end
```

The API exists once OpenMapVanilla's files have run. With the `OptionalDeps` line it exists before
yours. Without that line, look it up at `PLAYER_LOGIN` or later.

## Places

A place is a zone or a continent, given in one of three ways:

- its map file: `"Durotar"`, `"Kalimdor"`, `"Azeroth"` (the Eastern Kingdoms);
- its name: `"Thunder Bluff"`. A name in the client's language works too while
  LibHereBeDragons-1.0 is loaded;
- a LibHereBeDragons-1.0 mapID (a number).

If your data names zones by area id (pfQuest's and VMaNGOS's databases do), turn it into a map file with
`OMV:AreaFile(id)`. It works in every client language and needs no library.

A point is `x, y` from 0 to 1 on that place's map, as `GetPlayerMapPosition` gives it.

| Call | Returns |
| --- | --- |
| `OMV:WorldPoint(where, x, y)` | the world point `wx, wy`, or nil where the place isn't on this map |
| `OMV:WorldPointFromYards(instance, x, y)` | LibHereBeDragons-1.0 world coordinates on these clients: yards from the continent map's top-left, y down; instance 1 is Kalimdor, 0 the Eastern Kingdoms |
| `OMV:AreaFile(id)` | the map file of the zone or city with that area id, or nil where it has no map of its own here |
| `OMV:GetAreas()` | `{ [area id] = map file }`, all of them, read only |
| `OMV:ZoneAt(wx, wy)` | `mapFile, name, x, y, continent` of the zone there, by the zones' own borders (a city over its zone), else of the continent. On a map off the continents `continent` is the game's own map id (813 for Winter Veil Vale) |
| `OMV:GetDoubles(coords)` | zone maps overlap, and quest databases list a spot there once for each map. Give it one creature's or object's places as such a database has them (`{ x, y, areaId }`, 0 to 100): it returns `{ ["areaId\|x\|y"] = true }` for those another zone's entry already shows. Skip them. Read only, kept per table |
| `OMV:GetCursorPoint()` | `wx, wy, over` (over: whether the cursor is over the open map) |
| `OMV:IsShown()` | whether the map is open |
| `OMV:GetView()` | `cx, cy, zoom, fade`: centre, screen units a world unit, and 0..1 from the world map to the continents' maps |

A map off the continents that only this client has (`"WinterVeilVale"` on Unreal Azeroth) is a place like any
other: pins and lines on it show while the view is on that map. Such places are known from `PLAYER_LOGIN` on.

World points are this map's own units. Use them for pins and lines you compute yourself.

## Pins

A pin is your frame: a Button with your icon, tooltip and click scripts. The map parents it to its
pin layer and places it with the view. It is shown only while it is in view, and fades in with the
continents (on the whole-world view it is hidden). Pins grow with the zoom, as the player's arrow does:
the layer is scaled from 0.6 to 2 times your frame's own size, 1 at a zone's zoom. Size your frame
for that zoom.

```lua
OMV:AddPin(owner, frame, where, x, y [, opts])   -- true, or false where the place isn't on this map
OMV:AddPinWorld(owner, frame, wx, wy [, opts])
OMV:RemovePin(owner, frame)
OMV:RemoveAllPins(owner)
OMV:GetPins(owner)                               -- { [frame] = true }, read only
```

- `owner` is any value of yours, usually your addon's name.
- Adding a frame again moves it.
- `opts.level` is the frame level over the pin layer (default 1). The player's arrow is at 130 and
  stays over every pin.
- `opts.keepLevel = true`: the frame keeps the level it sets itself.
- `opts.giveBack = frame`: while the map is closed, your frame is parented back to that frame. Use
  this when you lend a frame that belongs on another map too.

## Lines

A line is drawn as a row of round dots. The dots, and the gaps between them, grow with the zoom.

```lua
OMV:SetLine(owner, id, { { where, x, y }, { where, x, y }, ... } [, style])
OMV:SetLineWorld(owner, id, { { wx, wy }, ... } [, style])   -- false in place of a point breaks the line
OMV:RemoveLine(owner, id)
OMV:RemoveAllLines(owner)
```

Every field of `style` is optional:

| Field | Meaning |
| --- | --- |
| `r, g, b, a` | colour, 0..1 (default white) |
| `size` | dot size in screen units at a zone's zoom (default 4) |
| `spacing` | distance between dots, measured like `size` (default 8) |
| `clear` | screen units left free at each point, so the dots don't run under the pins there (default 0) |
| `max` | the most dots the line may have; past it they are spaced further apart (default 800) |
| `texture` | the dot's texture (default a soft round dot of this addon's) |
| `solid` | true: one continuous line instead of dots, `size` wide; `spacing`, `clear` and `texture` don't apply |

A solid line also takes:

| | |
|---|---|
| `grow` | wider by this (a highlight) |
| `group`, `max`, `maxSize` | your solid lines of one `group` share `max` stamps (default 2500) for what's in view; past it they all get wider, to `maxSize` at most (default 6), to stay continuous |
| `onEnter(owner, id, spot, wx, wy)` | the cursor is on the line, again as it slides along it; `spot` is a frame there, for a tooltip's owner |
| `onLeave(owner, id, spot)` | ... and off it |
| `hit` | how wide the line is for the cursor (default 8) |

A pin over the line gets the mouse first, and the map still drags, clicks and zooms over the line.
`OMV:SetLineStyle(owner, id, style)` changes a line's style and keeps its points: do a highlight with it.

Setting a line with an id it already has replaces it. To follow something that moves, set the line
again from your `Update` callback.

## Areas

```lua
OMV:SetArea(owner, id, rects, style)      -- adds it or changes it
OMV:SetAreaStyle(owner, id, style)        -- another style, the same shape: a highlight, showing and hiding
OMV:RemoveArea(owner, id)
OMV:RemoveAllAreas(owner)
```

A shape painted on the map, under the lines and pins: `rects` is a list of rectangles,
`{ x1, y1, x2, y2, u1, u2, v1, v2 }` each, in world units and with the part of the texture it shows. They
grow with the map, unlike lines and pins.

| style | |
|---|---|
| `texture`, `r`, `g`, `b`, `a` | what it's painted with |
| `hidden` | true: kept, not shown |
| `onEnter(owner, id, spot, wx, wy)`, `onLeave(owner, id, spot)` | the mouse on it, where there's no pin or line; `spot` goes with the cursor |
| `onClick(owner, id, button)` | a click on it; return true to keep the map from zooming |
| `cells` | `{ { x1, y1, x2, y2 }, ... }`: where the mouse is on it (default: its rectangles) |

## Frames over the map

A menu or panel that belongs to the game's map can be lent to this one while it's open (`Show`, `Hide` below).

```lua
OMV:MoveFrame(frame, OpenMapVanillaFrame, OpenMapVanillaFrame:GetFrameStrata(), OMV:TopLevel())
frame:ClearAllPoints()
frame:SetPoint("TOPRIGHT", OpenMapVanilla.view, "TOPRIGHT", 0, -10)
```

`MoveFrame(frame, parent, strata, level)` keeps the frames inside in their places over it; call it with the old
parent, strata and level to take it back. `TopLevel()` is the level over everything on the map.

## Events

```lua
OMV:RegisterCallback(owner, event, fn)
OMV:UnregisterCallback(owner, event)
OMV:Refresh()            -- redraw now, after you changed pins or lines outside an Update
```

| Event | When | `fn` gets |
| --- | --- | --- |
| `Update` | on every layout (zooming, panning) and four times a second while the map is open; set your moving lines and pins here | `owner` |
| `Show`, `Hide` | when the map opens or closes | `owner` |
| `Click` | when the map is clicked rather than dragged, before it zooms (left click zooms in, right click out); return true and the map won't zoom | `owner, button, info` |

The `info` passed to `Click` holds `zone` (map file), `name`, `x, y` (0..1 on it), `continent`, and
`wx, wy`.

An error in one of your functions is reported once in chat. The function is then skipped; the map
keeps working.

## Skins

The map's border is the game's own. A skin puts its own there, in two steps: tell it how thick yours is,
and draw it when the frames have been sized.

```lua
OpenMapVanilla.SetBorder({ left = 2, top = 22, right = 2, bottom = 18,
  OnSize = function(full, width, height)  -- now, and whenever the size changes (window <-> full screen)
    -- draw on OpenMapVanillaFrame, place the parts below
  end })
OpenMapVanilla.SetBorder(nil)             -- the game's border again
```

| Part | What |
| --- | --- |
| `OpenMapVanillaFrame` | the window (full screen: as large as the screen); no backdrop of its own |
| `OpenMapVanillaCloseButton`, `OpenMapVanillaSizeButton` | the two buttons (`OpenMapVanilla.closeButton`, `.sizeButton`) |
| `OpenMapVanilla.title`, `.hint` | the continent, zoom, zone and coordinates; the help line |
| `OpenMapVanilla.view` | the map itself, placed inside your border |

## Example

```lua
local OMV = OpenMapVanilla and OpenMapVanilla.API
if OMV then
  local pin = CreateFrame("Button", nil, UIParent)
  pin:SetWidth(16) pin:SetHeight(16)
  local t = pin:CreateTexture(nil, "OVERLAY") t:SetAllPoints(pin)
  t:SetTexture("Interface\\Icons\\INV_Misc_Herb_01")
  pin:SetScript("OnEnter", function()
    GameTooltip:SetOwner(this, "ANCHOR_LEFT") GameTooltip:SetText("Peacebloom") GameTooltip:Show()
  end)
  pin:SetScript("OnLeave", function() GameTooltip:Hide() end)
  OMV:AddPin("MyAddon", pin, "Durotar", 0.52, 0.44)

  -- a line from you to it, kept up to date as you move
  OMV:RegisterCallback("MyAddon", "Update", function()
    SetMapToCurrentZone()                     -- (the game's map is closed: it may follow you)
    local x, y = GetPlayerMapPosition("player")
    local file = GetMapInfo()
    OMV:SetLine("MyAddon", "toHerb", { { file, x, y }, { "Durotar", 0.52, 0.44 } }, { r = 0.3, g = 1, b = 0.3 })
  end)
end
```
