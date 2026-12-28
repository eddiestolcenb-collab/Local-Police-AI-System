-- ReplicatedStorage/StealthRides/ProfileRules (ModuleScript): the criminal profile rules, with no game objects,
-- so tests/test_profile.py can run them. Keep this file plain Lua 5.1 (no += or continue).
local Config = require(script.Parent:WaitForChild("PowerModeConfig"))

local Rules = {}
local STUDS_PER_MPH = 0.44704 * Config.STUDS_PER_METER

function Rules.mph(studs)
	return studs / STUDS_PER_MPH
end

function Rules.studs(mph)
	return mph * STUDS_PER_MPH
end

function Rules.tier(points)
	for tier = Config.MAX_TIER, 1, -1 do
		if points >= Config.TIERS[tier].points then
			return tier
		end
	end
	return 0
end

-- Points and jail seconds a crime adds, or nil while it is still waiting to count again.
function Rules.count(id, times, points, lastCounted, now)
	local crime = Config.CRIMES[id]
	if lastCounted and now - lastCounted < crime.wait then
		return nil
	end
	return math.min(crime.points * times, Config.MAX_POINTS - points), crime.jail * times
end

-- Seconds to lose one point right now, or nil for no fading. bike is nil when not riding.
function Rules.fade(quiet, stars, bike, mph, inGarage)
	if quiet < Config.FADE.quiet or stars > 0 then
		return nil
	elseif bike and bike.stamp == "real" and bike.mode == 0 and mph > Config.FADE.movingMph then
		return Config.FADE.ride
	elseif inGarage then
		return Config.FADE.garage
	end
	return nil
end

-- Points after paying, and the price. Nil when there is nothing to pay for.
function Rules.scrub(points)
	if points <= 0 then
		return nil
	end
	local offer = Config.SCRUB[Rules.tier(points)]
	return offer.points, offer.price
end

function Rules.speeding(bike, mph, zone, tier)
	if bike.class == "sport" then
		local limit = zone == "highway" and Config.SPORT.freeway or Config.SPORT.street
		return mph > limit + Config.SPORT.over[tier]
	end
	return mph > Config.TIERS[tier].speeding
end

-- What a cop who can see the rider does.
-- bike: { class, stamp = "none" | "forged" | "real", ecu, mode }; seen: { distance, mph, stunt, zone }
-- Returns the crime and the stars to chase at, or nil, nil and whether it is a plate check.
function Rules.decide(bike, seen, tier)
	local rule = Config.TIERS[tier]
	local speeding = Rules.speeding(bike, seen.mph, seen.zone, tier)
	local overPower = bike.mode > 0

	if bike.class == "sport" then
		if speeding then
			return "Speeding", rule.stars
		end
		return nil, nil, false
	end
	if bike.stamp == "forged" then
		if seen.distance <= rule.readStamp or speeding or seen.stunt or overPower then
			return "ForgedStamp", math.min(Config.MAX_STARS, rule.stars + Config.FORGED_EXTRA_STARS)
		end
		return nil, nil, false
	end
	if bike.stamp ~= "real" then
		if not bike.ecu and tier >= 3 then
			return "MissingStamp", Config.NO_STAMP_NO_ECU_STARS
		end
		return "MissingStamp", rule.stars
	end
	if not bike.ecu then
		if seen.stunt then
			return "Wheelie", rule.stars
		elseif speeding or overPower then
			return "OverCap", rule.stars
		end
		return nil, nil, false
	end
	if tier >= 3 then
		if seen.stunt then
			return "Wheelie", rule.stars
		elseif speeding then
			return "Speeding", rule.stars
		end
		return nil, nil, seen.distance <= rule.plateCheck
	end
	return nil, nil, false
end

-- Total sentence for a chase whose crimes added this much jail time.
function Rules.sentence(owed)
	return math.min(Config.JAIL.max, Config.JAIL.base + owed)
end

return Rules
