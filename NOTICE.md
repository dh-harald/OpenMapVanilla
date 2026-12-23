# What the licence covers, and what it doesn't

OpenMap Vanilla's own code and documentation are under the MIT licence (`LICENSE`). The map art is not: nearly
all of it belongs to Blizzard Entertainment. The MIT licence gives you no rights to it.

This is an unofficial, free, fan-made addon. It is not affiliated with, endorsed by or sponsored by Blizzard
Entertainment. World of Warcraft and Warcraft are trademarks of Blizzard Entertainment, Inc.

## Art: not under the MIT licence

| What | Whose |
| --- | --- |
| In `OpenMapVanilla/`: `Tiles/` (continents, cities, interiors, caves), except what is named below | Blizzard Entertainment: made from World of Warcraft's own map and minimap art |
| In `OpenMapVanilla/`: `Media/Border.tga`, `Media/BorderSides.tga`, `Media/Size*.tga` | Blizzard Entertainment: the game's own interface art |
| In `OpenMapVanilla/Tiles/Kalimdor`: Mount Hyjal and Ahn'Qiraj | AI-generated paintings (ChatGPT), corrected by hand, made after the game's minimap and map art |

Copyright holders who want something changed or removed: please open an issue in this repository.

## Code and data from other projects

| Project | What is used | Licence |
| --- | --- | --- |
| [OpenMap](https://github.com/openmap-world/openmap) | its design, and the masks and data tables the map and `Data/Borders.lua` are made with | MIT, (c) 2026 OpenMap contributors |
| [pfUI](https://github.com/shagu/pfUI) | the table of the zones' exploration overlays, in `Data/Zones.lua` | MIT, (c) 2016-2021 Eric Mauser (Shagu) |
| pfQuest | the order of its route, followed in `Plugins/PfQuest.lua` | MIT, (c) 2017-2021 Eric Mauser (Shagu) |
| unrealQuest | the rules of what it shows on the map, followed in `Plugins/UnrealQuest.lua` | MIT, (c) 2026 UnrealQuest contributors |
| Astrolabe | the size of the world map and the continents' places on it: a few numbers in `Init.lua`. No code | |

The other supported addons (Questie, TomTom, Zygor Guides Viewer, Gatherer, EH_Quest, KoQuest) are not included. The
plugins only talk to them when you have them installed.

### MIT licence text, for the MIT projects above

Copyright (c) 2026 OpenMap contributors
Copyright (c) 2016-2021 Eric Mauser (Shagu)
Copyright (c) 2026 UnrealQuest contributors

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
