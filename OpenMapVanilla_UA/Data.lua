-- Generated data: not to be edited by hand.
-- What this client's maps have that 1.12's don't, or have otherwise. maps: maps off the continents, w x h
-- yards, with their minimap as in OpenMapVanilla's Data/Minimap.lua. The rest goes over 1.12's: zones by map
-- file, areas by id, minimap by cell (false: none there), tiles (true: this client's own, in Tiles/).
OpenMapVanillaClients = OpenMapVanillaClients or {}
OpenMapVanillaClients.UA = {
	maps = {
		{
			file = "WinterVeilVale",
			name = "Winter Veil Vale",
			w = 1432,
			h = 977,
			id = 813,
			area = 5130,
			minimap = {
				x0 = -10601.2346,
				y0 = -13263.3668,
				cw = 373.1844,
				ch = 364.6537,
				tiles = {
					[1827] = "4bbd458762caaf8dd6d5346390089c01", [1828] = "9080c200dbbad027295cdd2b4c5caaf3", [1829] = "4219b90bd73c3613293369a480d86afd", [1830] = "d8128b166a8a9483c8f7446b4b92875e", [1891] = "55332d65da0264133488df2bb83b80b1", [1892] = "253f2b06a85c5629f6014733a36c6c93",
					[1893] = "f4bbf1ff9d4368c1c2cedbda3fbd9c65", [1894] = "067594ae3fe1ff5dbd3930de6246744c", [1955] = "bf1e6cd1441f37f151b3edefedb1226b", [1956] = "44c2fa7557eaf6f338e1d38fb8ce4c5b", [1957] = "f5fcace9c8ab9a466576465312c175ed", [1958] = "d05bc21c2a51891976ff9d38eaa89ec3",
					[2019] = "3e649a2179fdb3b3940b154331543715", [2020] = "081100253c7d267bb912145ed502e1c9", [2021] = "13f3b574e4f4438d93daeb3fbc932584", [2022] = "85770c279bca9113fbb477b9fbef9c76",
				},
			},
		},
	},
	areas = { [5130] = "WinterVeilVale" },
}
