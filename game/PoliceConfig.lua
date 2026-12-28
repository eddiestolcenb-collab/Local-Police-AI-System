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
	ESCAPE_SECONDS = { 10, 11, 12, 11 }, -- out of sight this long to get away, by stars
	HEAD_START = 4,                  -- extra seconds before the escape clock starts
	SEARCH_RADIUS = 120,             -- 911 search zone
	SEARCH_SECONDS = 25,             -- it ends after this long unseen
	SEARCH_LEAVE_SECONDS = 4,        -- or this long outside it
	BUST_SECONDS = 2,
	-- A chase by stars. speed: share of the units' top speed. match: the same, but against your bike's own top speed;
	-- MATCH says how much that one counts, so slower bikes have a chance and fast ones are still chased.
	-- tire: how likely the cops are to slow down in a long chase. Otherwise they push harder. Either way it ends.
	-- box: seconds one cop beside you needs to stop you. Each extra cop adds a third as much again. Tuned with robot riders, see training/benchmark.
	CHASE = { { speed = 0.74, match = 0.88, tire = 0.7, box = 11 }, { speed = 0.8, match = 0.89, tire = 0.65, box = 11 },
		{ speed = 0.86, match = 0.9, tire = 0.55, box = 11 }, { speed = 0.96, match = 0.91, tire = 0.45, box = 12 } },
	MATCH = 0.8,
	LONG_CHASE = 20,                 -- seconds before they start to tire or push
	LONG_CHANGE = 0.35,              -- how much match changes in the next minute
	BOX_REACH = 13,                  -- studs that count as beside you
	BOX_COPS = 3,                    -- more than this many do not make it quicker
	BOX_FADE = 6,                    -- seconds to shake it off completely once nobody is beside you
	BOX_SLOW = 0.2,                  -- how much slower a fully boxed in bike gets
	REACTION = 0.3,                  -- seconds cops are behind your moves
	HELICOPTER_FUEL = 30,            -- seconds until a helicopter has to leave; it sees over buildings
	RIDE_OFF = 2.5,                  -- seconds cops need to get going when you ride off from a stop
	BUST_SPEED = 14,                 -- studs a second
	PLATE_NOTE_EVERY = 30,
	SPEEDS = { -- studs a second; the fastest e-bike does about 94
		bike = { top = 86, acceleration = 42, turn = 3.2, reach = 11, width = 1.6 },
		motorcycle = { top = 91, acceleration = 46, turn = 3, reach = 11, width = 1.6 },
		car = { top = 90, acceleration = 38, turn = 2.4, reach = 14, width = 3 },
		helicopter = { top = 70, height = 70 },
	},
}
