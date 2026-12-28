-- ReplicatedStorage/StealthRides/PowerModeConfig (ModuleScript)
-- Tiers, crimes, fade, prices and cop rules. "Chosen here" marks numbers the design document does not give.
return {
	STUDS_PER_METER = 3.5,
	LEGAL_MPH = 28,

	-- 1 and 3. Tiers
	-- speeding: mph above which it counts. look: seconds before a cop acts. notice: sight multiplier.
	-- readStamp / plateCheck: studs. stars: what a chase starts at.
	TIERS = {
		[0] = { name = "Clean", points = 0, speeding = 35, look = 1.6, notice = 1.00, readStamp = 24, stars = 1 },
		[1] = { name = "Person of Interest", points = 100, speeding = 33, look = 1.3, notice = 1.05, readStamp = 30, stars = 1 },
		[2] = { name = "Known Stunter", points = 250, speeding = 32, look = 1.0, notice = 1.20, readStamp = 38, stars = 2 },
		[3] = { name = "Repeat Offender", points = 500, speeding = 30, look = 0.5, notice = 1.30, readStamp = 48, plateCheck = 45, stars = 2 },
		[4] = { name = "Most Wanted", points = 800, speeding = 29, look = 0.25, notice = 1.45, readStamp = 62, plateCheck = 70, stars = 3 },
	},
	MAX_TIER = 4,
	MAX_POINTS = 1200,
	MAX_STARS = 4,
	FORGED_EXTRA_STARS = 1,
	NO_STAMP_NO_ECU_STARS = 3, -- at tier 3 or 4

	-- 2. Crimes. wait: seconds before it can count again.
	-- jail: seconds added to that chase's sentence (chosen here). Escaped is per star.
	CRIMES = {
		Wheelie = { points = 6, wait = 5, jail = 3, counter = "WheeliesInSight", label = "Stunting in front of a cop" },
		Speeding = { points = 8, wait = 10, jail = 4, counter = "RecklessSpeedEvents", label = "Reckless speed" },
		OverCap = { points = 10, wait = 15, jail = 5, counter = "StampViolations", label = "Too fast for a stamped bike" },
		MissingStamp = { points = 25, wait = 60, jail = 10, counter = "StampViolations", label = "No compliance stamp" },
		ForgedStamp = { points = 45, wait = 60, jail = 20, counter = "ForgeryCaught", label = "Forged stamp" },
		Escaped = { points = 20, wait = 10, jail = 0, counter = "PursuitsEscaped", label = "Got away from the police" },
		Call911 = { points = 15, wait = 20, jail = 5, label = "Bystander called 911" },
		YardBreakIn = { points = 40, wait = 60, jail = 15, label = "Broke into an impound yard" },
	},

	-- 4. Sport bikes use road limits. over: mph allowed by tier.
	SPORT = { street = 35, freeway = 65, over = { [0] = 15, [1] = 12, [2] = 9, [3] = 6, [4] = 3 } },

	-- 5. Bystanders
	BYSTANDER = {
		wheelieDegrees = 20,
		mph = 45,
		remember = 20,       -- seconds a warning lasts
		dial = 3.5,
		annoyedPeople = 2,   -- this many annoyed people on a block...
		annoyedSeconds = 60, -- ...within this time, and the next one dials right away
		callStars = 1,
		sight = 45,          -- studs (chosen here)
		strikeGap = 2,       -- seconds between the warning and dialing (chosen here)
		wrongSideSeconds = 1, -- chosen here
		perPath = 1,         -- people on each walking path (chosen here)
	},

	-- 6. Fading and paying
	FADE = { quiet = 60, ride = 12, garage = 20, movingMph = 5 }, -- movingMph chosen here
	SCRUB = {
		[4] = { price = 50000, points = 500 },
		[3] = { price = 20000, points = 250 },
		[2] = { price = 7500, points = 100 },
		[1] = { price = 2500, points = 0 },
		[0] = { price = 500, points = 0 },
	},

	-- Everything below was chosen here.
	-- mode 0 is legal. The limiter (ECU) locks the bike to mode 0.
	MODES = {
		[0] = { name = "Legal", mph = 28 },
		[1] = { name = "Street", mph = 38 },
		[2] = { name = "Sport", mph = 48 },
		[3] = { name = "Unlocked", mph = 60 },
	},
	MAX_MODE = 3,
	PEDAL_MPH = 5,  -- extra from pedalling hard, in any mode
	EMPTY_MPH = 20, -- pedalling with a flat battery
	WHEELIE_DEGREES = 20, -- a cop counts this as a stunt
	STARTER_BIKE = { stamp = "real", ecu = false, mode = 0 },
	CASH = { start = 2500, studsPerDollar = 25, escapePerStar = 250 },
	SPAWN_SAFE = 4, -- seconds after first riding off from the spawn before cops and bystanders react
	JAIL = { base = 15, max = 120, chore = 5, choreWait = 4 },
}
