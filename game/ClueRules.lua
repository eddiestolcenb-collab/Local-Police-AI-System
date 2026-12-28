-- ReplicatedStorage/StealthRides/ClueRules (ModuleScript): what police know about a rider. Plain Lua 5.1, tested by tests/test_smart.py.
local Config = require(script.Parent:WaitForChild("SmartConfig"))

local Clues = {}

-- North is -Z.
function Clues.way(x, z)
	if x * x + z * z < 25 then
		return nil
	elseif math.abs(x) > math.abs(z) then
		return x > 0 and "east" or "west"
	end
	return z > 0 and "south" or "north"
end

-- How many known clues are wrong now. Something police never saw cannot be wrong.
function Clues.changed(known, now)
	local count = 0
	if known.color and known.color ~= now.color then
		count = count + 1
	end
	if known.outfit and known.outfit ~= now.outfit then
		count = count + 1
	end
	return count
end

-- Would a cop at this distance know it is them? range is how far that cop can see.
function Clues.recognise(known, now, distance, range)
	return distance <= range * Config.RECOGNISE[Clues.changed(known, now) + 1]
end

function Clues.describe(known)
	local parts = {}
	if known.color then
		table.insert(parts, string.lower(known.color) .. " bike")
	end
	if known.outfit then
		table.insert(parts, known.outfit == "Plain" and "no jacket" or string.lower(known.outfit) .. " jacket")
	end
	if known.way then
		table.insert(parts, "went " .. known.way)
	end
	return #parts > 0 and "Cops know: " .. table.concat(parts, ", ") or nil
end

-- The next entry of a list like BIKE_COLORS after this name.
function Clues.after(list, name)
	for i, entry in ipairs(list) do
		if entry[1] == name then
			return list[i % #list + 1]
		end
	end
	return list[1]
end

function Clues.find(list, name)
	for _, entry in ipairs(list) do
		if entry[1] == name then
			return entry
		end
	end
	return nil
end

return Clues
