-- constants.lua: every tuning number. Plain Lua.
Const = {
	FPS = 30,
	BPM = 84,

	-- crank degrees per cell the lamp slides; system menu "crank" picks one (SKILL §0)
	PRESETS = { A = 40, B = 60, C = 90 },
	PRESET_DEFAULT = "A",
	SELECT_STEP = 36,      -- degrees per lot on the select screen

	-- d-pad auto-repeat
	REPEAT_DELAY = 0.28,
	REPEAT_EVERY = 0.085,

	-- board geometry by size: cell px; the board sits in the left 240 px
	CELL = { [6] = 38, [7] = 33, [8] = 29, [9] = 26, [10] = 23 },
	PANEL_X = 240,         -- the panel starts here

	SWEEP = 0.035,         -- seconds per cell for a new lamp's light to run down the street

	-- solved ceremony beats (seconds from solve)
	BEAT_LAMP = 0.16,      -- per lamp flaring, in proof order
	BEAT_WINDOWS = 0.7,    -- the houses' windows light
	BEAT_STAMP = 0.9,      -- then the name, time and lamps
	CEREMONY_MIN = 1.2,    -- A before this only skips ahead

	-- one tier table: shake and note count move together (SKILL §8)
	TIERS = {
		{ shake = 0, notes = 1 }, -- a slide
		{ shake = 1, notes = 2 }, -- a house gets its lamps
		{ shake = 3, notes = 5 }, -- the whole town
	},

	UNLOCK_AHEAD = 3,      -- towns open past the number solved in a district
}

-- feats; id, title, how. Mapped to Playdate Achievements ids of the same name.
Const.FEATS = {
	{ id = "first_light", name = "First Light", how = "Light any town" },
	{ id = "harbour", name = "Harbour Lights", how = "Every Harbour town" },
	{ id = "market", name = "Market Night", how = "Every Market town" },
	{ id = "oldtown", name = "Old Town Glow", how = "Every Old Town" },
	{ id = "hillside", name = "Hill Lanterns", how = "Every Hillside town" },
	{ id = "castle", name = "Castle Hill", how = "Every Castle Hill town" },
	{ id = "first_castle", name = "Up the Hill", how = "Light a Castle Hill" },
	{ id = "no_hint_castle", name = "Steady Hand", how = "Castle Hill, no hint" },
	{ id = "fast_oldtown", name = "Quick Wick", how = "An Old Town in 1:30" },
	{ id = "stars_10", name = "Bright Ten", how = "3 lamps on 10 towns" },
	{ id = "daily", name = "Night Round", how = "Light a daily town" },
	{ id = "streak_7", name = "Full Week", how = "Dailies 7 days running" },
	{ id = "slides", name = "Lamplighter", how = "Slide lamps 1000 times" },
	{ id = "towns_100", name = "Town Crier", how = "100 towns lit" },
}
