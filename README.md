![GitHub Release](https://img.shields.io/github/v/release/dh-harald/OpenMapVanilla) ![GitHub Actions Workflow Status](https://img.shields.io/github/actions/workflow/status/dh-harald/OpenMapVanilla/package.yaml) ![GitHub Downloads (all assets, all releases)](https://img.shields.io/github/downloads/dh-harald/OpenMapVanilla/total)
# OpenMap Vanilla

One seamless world map for **WoW 1.12.1** and **Unreal Azeroth**. Every zone is stitched into its
continent, so you zoom from the whole world down to the ground under your feet without ever switching maps.

It is a port of the core of [OpenMap](https://github.com/openmap-world/openmap), written for the WoW Forever
client, to the 1.12 API. One build runs on both clients: Lua 5.0 on 1.12.1, Lua 5.1 on Unreal Azeroth.

## Features

- **One map.** All 40 zones and 6 capitals of Kalimdor and the Eastern Kingdoms, fully revealed, with no
  zone or continent menus.
- **Smooth zoom and pan.** The zoom follows the cursor, up to 50 times the whole-world view, and further over
  a cave.
- **Detail that follows the zoom.** The painted map gives way to city maps, then to the game's own minimap,
  then to the insides of cities and caves (see [What you see](#what-you-see)).
- **Your arrow**, turned the way you face.
- **Unreal Azeroth's own places too.** Winter Veil Vale, its holiday zone, has its map here: zoomable, with
  the minimap. (Your arrow isn't on it: the game doesn't tell addons where you are there.)
- **Takes the place of the game's map.** M, the micro button, and addons that open the world map all bring up
  this one. One command switches back.
- **Window or full screen**, with the game's own border art. The window can be moved and remembers its place.
- **Works with your addons.** Quest, waypoint and gathering addons show their pins in every zone at once
  (see [Supported addons](#supported-addons)).
- **An API** for pins, lines, painted areas, map clicks and skins: [API.md](API.md).

## Installation

Put both folders from the release's zip (or from this repository) into `Interface/AddOns/`:

```
Interface/AddOns/
  OpenMapVanilla/
    OpenMapVanilla.toc
    Data/  Map/  Media/  Plugins/
    Tiles/
  OpenMapVanilla_UA/
    OpenMapVanilla_UA.toc
    Data.lua
```

Everything it needs is included. `Tiles/` holds the map's art, about 525 MB in 4000 files, so the download
is large.

`OpenMapVanilla_UA` has the maps only Unreal Azeroth has. OpenMap Vanilla loads it there by itself; on 1.12.1 it
is never loaded, and you can leave it out.

Restart the client fully after installing or updating. A `/reload` does not pick up new files.

## Using it

Press **M** or type `/openmap`. The map opens on the zone you are in.

| Input | What it does |
| --- | --- |
| Mouse wheel | zoom in or out at the cursor |
| Drag | move the map |
| Left click | zoom in |
| Right click | zoom out |
| Drag the window's edge | move the window |
| Button next to the close button | switch between window and full screen |
| Esc or M | close |

In Winter Veil Vale (Unreal Azeroth) it opens on the vale's own map; zoom out of that to get to the world map.

The title line shows the continent and the zoom, and the zone and coordinates under the cursor.

### Commands

`/omv` is short for `/openmap`.

| Command | What it does |
| --- | --- |
| `/openmap` | open or close the map |
| `/openmap blizzard` | switch M between this map and the game's own |
| `/openmap plugins` | list the supported addons it found, and what each has on the map |
| `/openmap stats` | technical numbers: textures, tiles in view, drawing time |
| `/openmap help` | list the commands |

### Window or full screen

The size button's choice is remembered. Until you press it, ElvUI's "Smaller World Map" setting decides, and
without ElvUI the map opens full screen. If you change ElvUI's setting later, that counts again: the last
change wins.

## What you see

From far out to close in:

| Layer | When it shows |
| --- | --- |
| World map: Blizzard's painting of both continents | zoomed all the way out |
| Stitched continents | from the first few wheel steps in |
| City maps of the six capitals | as a city starts to fill the view |
| The game's minimap | over the last four wheel steps; over a city at half strength, so the city's own map stays readable |
| The minimap inside Undercity, Ironforge, Orgrimmar, Stormwind and Darnassus | together with the minimap, also at half strength |
| Caves, mines, crypts and the areas before instances (287 places) | when you zoom right in on one; the surface above it dims |
| Winter Veil Vale (Unreal Azeroth) | on a map of its own, the minimap at half strength up close |

## Supported addons

Each plugin does nothing unless its addon is installed and enabled. Pins keep the addon's own icons,
tooltips, clicks and filters wherever possible.

| Addon | On the map |
| --- | --- |
| pfQuest, EH_Quest, KoQuest | all quest nodes, the dotted route, the quest display menu |
| unrealQuest | quest numbers, objectives, givers and turn-ins, NPC finder pins, patrol routes, quest areas; its map tracker in full screen |
| Questie 3.x (folder `!Questie`) | objectives, turn-ins, available quests, the "Toggle Questie" button |
| TomTom (the Ace3v port) | its waypoints and other pins of its HereBeDragons library; add a waypoint with its own modifier (Ctrl by default) + right click |
| Zygor Guides Viewer (`ZygorGuidesViewerNG`) | travel route and patrol paths; its waypoints come through TomTom |
| Gatherer | herbs, ore and treasure, by its own filters; Alt + right click opens its node editor |

Some pins appear only from about a zone's zoom, because a whole continent holds thousands of them.

pfQuest and TomTom have been tried on both clients, and unrealQuest on Unreal Azeroth. The Questie, EH_Quest,
KoQuest and Gatherer plugins have not been tried in a running game yet, so reports are welcome.

## Not included

- Maps of instances and battlegrounds. The map still opens there, but your arrow is not shown.
- Party and raid members, and your corpse.
- The original OpenMap's other features, such as flight paths, the dungeon journal and exploration tracking.

## Troubleshooting

| Problem | Try |
| --- | --- |
| The continents, cities or caves are missing or blank | check that `Tiles/` is there and complete |
| A file is missing or nothing changed after an update | restart the client, not just `/reload` |
| The map doesn't open on Winter Veil Vale while you are there | `/openmap plugins` says whether `OpenMapVanilla_UA` was loaded |
| An addon's pins don't show | `/openmap plugins` says whether it was found; then zoom in to a zone |
| M opens the game's map | `/openmap blizzard` |
| The window is somewhere you can't reach | `/run OpenMapVanillaDB.pos = nil`, then reopen the map |

Settings are kept for the whole account in `OpenMapVanillaDB`. The output of `/openmap plugins` is saved there
too, as `OpenMapVanillaDB.plugins`: please include it when you report a plugin problem.

## For addon authors

Put your own pins and lines on the map through `OpenMapVanilla.API`:

```lua
-- in your .toc:  ## OptionalDeps: OpenMapVanilla
local OMV = OpenMapVanilla and OpenMapVanilla.API
if OMV then
  -- your own Button, with its own icon, tooltip and clicks
  OMV:AddPin("MyAddon", myButton, "Durotar", 0.52, 0.44)
  OMV:SetLine("MyAddon", "path", { { "Durotar", 0.52, 0.44 }, { "Barrens", 0.52, 0.30 } },
    { r = 0.3, g = 1, b = 0.3 })
end
```

The full reference is in [API.md](API.md). The plugins in `Plugins/` are working examples.

## Development

### Layout

In `OpenMapVanilla/`:

| Path | Contents |
| --- | --- |
| `Init.lua` | shared table, constants, addon detection |
| `Map/` | layers, view and input, player arrow, border, the replacement of the game's map, the API |
| `Plugins/` | one file per supported addon or family of addons |
| `Data/` | generated tables, not to be edited by hand: zones, borders, area ids, and lists of tiles, minimap, interiors and caves |
| `Media/` | border, size button and line dot textures |
| `Tiles/` | the map's art: continents, cities, interiors and caves |
| `Slash.lua` | the `/openmap` command |

The data is 1.12's. A client whose maps differ gets an addon of its own next to this one, `OpenMapVanilla_<client>`,
loaded on demand on that client only (`Map/Client.lua`): maps off the continents, new or changed zones, minimap
cells and tiles, whatever is not as in 1.12. `OpenMapVanilla_UA` is Unreal Azeroth's.

### Rules for the code

- It must run on Lua 5.0 and 5.1: no `#`, `...`, `%` operator or `string.match`.
- 1.12 gives addons no private namespace, so all files share the global `OpenMapVanilla` table.
- Every frame on the map's canvas comes from `OM.Layer(level)`, never a bare `CreateFrame`. Inside a
  ScrollFrame, 1.12 draws frames in the order they were added, not by frame level.
- Every texture needs a file name of its own. Unreal Azeroth tells textures apart by name alone, not by folder.
- Plugins use the public API wherever they can, and start with
  `if not OpenMapVanilla.HasAddOn("Folder") then return end`.

## Credits

- [OpenMap](https://github.com/openmap-world/openmap) by the OpenMap contributors (MIT): the original addon,
  its design, and the masks the map is stitched with.
- pfUI by Shagu (MIT): the table of exploration overlays.
- Questie, from Astrolabe: the continents' places on the world map.
- Claude (Anthropic), in Claude Code: wrote the addon's code and this README, with Criminal's ideas, decisions and
  testing in the game.
- ChatGPT (OpenAI): the paintings of Mount Hyjal and Ahn'Qiraj, made after the game's own minimap. Vanilla has no zone
  maps there.
- The rest of the map art, minimap and border are Blizzard Entertainment's.

## Licence

The code is under the [MIT licence](LICENSE). The map art is not: nearly all of it belongs to Blizzard Entertainment.
[NOTICE.md](NOTICE.md) has the details, and lists what comes from other projects.

This is an unofficial, free fan project, not affiliated with or endorsed by Blizzard Entertainment.
