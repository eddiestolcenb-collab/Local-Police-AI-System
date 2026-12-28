-- ReplicatedStorage/StealthRides/SmartConfig (ModuleScript): numbers for clues, the dispatcher and traffic stops.
-- All chosen for this game. SMART-COPS.md explains the parts.
return {
	-- 1. Clues and disguises
	BIKE_COLORS = { { "Green", 0, 200, 140 }, { "Orange", 255, 140, 0 }, { "Red", 230, 60, 90 }, { "Blue", 90, 160, 255 },
		{ "Purple", 160, 90, 230 }, { "White", 235, 238, 245 } },
	OUTFITS = { { "Plain" }, { "Black", 25, 27, 32 }, { "Yellow", 245, 205, 60 }, { "Pink", 245, 130, 180 }, { "Grey", 130, 136, 146 } }, -- Plain: your own clothes
	PAINT_PRICE = 300,
	OUTFIT_PRICE = 150,
	OUTFIT_READ = 60,                 -- studs within which a cop notices the outfit
	RECOGNISE = { 1, 0.45, 0.15 },    -- how much of their sight still knows you with 0, 1 or 2 clues changed
	COOL_FASTER = 0.5,                -- each changed clue speeds the escape clock up by this much
	HOT_SECONDS = 60,                 -- how long a place stays hot, plus HOT_PER_STAR for each star
	HOT_PER_STAR = 15,
	HOT_RADIUS = 200,

	-- 2. Dispatcher
	SMART_UNITS = { 0, 1, 2, 3 },     -- cops who follow the dispatcher when they lose you, by stars
	SMART_EVERY = 5,                  -- seconds before a smart cop may be sent somewhere else
	CHECKED_SECONDS = 12,             -- a place just checked counts for less this long
	CHECKED = 0.15,

	-- 3. Traffic stops
	STOP_MAX_STARS = 2,
	STOP_SECONDS = 25,                -- to answer
	STOP_TURNS = 2,                   -- keep this small: long AI chats would make the game 18+ on Roblox
	TALK_AI = true,                   -- typed answers, judged by Roblox's own text AI
	TALK_PER_MINUTE = 25,             -- in Studio Roblox refused more after about 30
	TALK_WAIT = 6,                    -- seconds to wait for the AI
	TEXT_LENGTH = 120,
	FINE = 200, FINE_PER_TIER = 150,  -- times the stars
	GRACE = 15,                       -- seconds cops leave you alone after a warning or a fine

	-- 4. Spike strips and roadblocks
	TRAPS = {
		every = { nil, 35, 20, 18 },  -- seconds between traps, by stars. None at 1 star.
		first = 12,                   -- seconds into a chase
		seconds = 14,                 -- how long one stays
		gap = 11,                     -- studs of road always left open
		before = 28,                  -- studs before the junction
		minAhead = 80,                -- never closer to the rider than this
		roadblockStars = 3, roadblockChance = 0.6,
		flatSeconds = 6,              -- a garage or workshop fixes it at once
		flatSlow = 0.3,
	},

	-- 5. Scaffolds, badges and speed cameras
	STREET = {
		breakerMph = 15, breakerReset = 45, breakerLies = 4, stun = 5,
		badges = 3, badgeReach = 8, badgeReset = 40,
		cameraMph = 40, cameraReach = 24, cameraWait = 20, cameraFine = 75,
	},
	UNDERCOVER_EVERY = 4,             -- every so many parked cops is undercover
	RADAR = 220,                      -- studs shown on the radar
}
