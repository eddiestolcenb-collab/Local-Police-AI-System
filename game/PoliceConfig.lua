-- ReplicatedStorage/StealthRides/PoliceConfig (ModuleScript): extra backup per tier, and the other police numbers
return {
	-- 7. Extra backup by tier
	PROFILE = {
		[0] = { cars = 0, motorcycles = 0, helicopters = 0, officers = 1 }, -- officers: 1 is "normal"
		[1] = { cars = 1, motorcycles = 0, helicopters = 0, officers = 2 },
		[2] = { cars = 1, motorcycles = 1, helicopters = 1, officers = 3 },
		[3] = { cars = 2, motorcycles = 2, helicopters = 2, officers = 3 },
		[4] = { cars = 3, motorcycles = 3, helicopters = 3, officers = 4 },
	},
	FIRST_BACKUP = 1.5,
	NEXT_BACKUP = 2.5,

	-- Everything below was chosen for this game; the document does not give it.
	UNITS_PER_STAR = { 1, 2, 3, 4 }, -- cop e-bikes a chase brings before any backup
	MAX_UNITS = 60,                  -- in the whole server
	SIGHT = 120,                     -- studs, before the tier's extra
	SPAWN_DISTANCE = 150,
	KEEP_TRACKING = 1.5,             -- seconds units still know where you are after losing sight
	ESCAPE_SECONDS = { 10, 14, 18, 22 }, -- out of sight this long to get away, by stars
	HEAD_START = 4,                  -- extra seconds before the escape clock starts
	SEARCH_RADIUS = 120,             -- 911 search zone
	SEARCH_SECONDS = 25,             -- it ends after this long unseen
	SEARCH_LEAVE_SECONDS = 4,        -- or this long outside it
	BUST_SECONDS = 2,
	BUST_SPEED = 14,                 -- studs a second
	PLATE_NOTE_EVERY = 30,
	SPEEDS = { -- studs a second; the fastest e-bike does about 94
		bike = { top = 86, acceleration = 55, turn = 3.2, reach = 11, width = 1.6 },
		motorcycle = { top = 91, acceleration = 65, turn = 3, reach = 11, width = 1.6 },
		car = { top = 90, acceleration = 45, turn = 2.4, reach = 14, width = 3 },
		helicopter = { top = 70, height = 70 },
	},
}
