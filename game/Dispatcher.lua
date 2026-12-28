-- ServerScriptService/StealthRides/Dispatcher (ModuleScript): guesses where a hidden rider is, with a small trained network.
-- Plain Lua 5.1 with no game objects. The inputs must stay the same as in training/dispatcher/sim.cjs.
local Brain = require(script.Parent:WaitForChild("DispatcherBrain"))

local Dispatcher = { ROAD = 0, ALLEY = 1, GARAGE = 2, PLAZA = 3, NAMES = { [0] = "road", "alley", "garage", "plaza" } }
local INPUTS = 15

-- 0 ahead, 1 right, 2 left, 3 behind
local function sector(hx, hz, dx, dz)
	local along, side = hx * dx + hz * dz, hx * dz - hz * dx
	if math.abs(along) >= math.abs(side) then
		return along > 0 and 0 or 3
	end
	return side > 0 and 1 or 2
end

function Dispatcher.newHabits()
	return { n = 0, types = { [0] = 0, 0, 0, 0 }, dirs = { [0] = 0, 0, 0, 0 }, places = {} }
end

-- Learns from one escape. seen: where and how cops last saw them. x, z, kind: where they really were at the end.
function Dispatcher.remember(habits, seen, x, z, kind)
	habits.n = habits.n * 0.9 + 1
	for i = 0, 3 do
		habits.types[i], habits.dirs[i] = habits.types[i] * 0.9, habits.dirs[i] * 0.9
	end
	habits.types[kind] = habits.types[kind] + 1
	local way = sector(seen.hx, seen.hz, x - seen.x, z - seen.z)
	habits.dirs[way] = habits.dirs[way] + 1
	table.insert(habits.places, { x, z })
	if #habits.places > 8 then
		table.remove(habits.places, 1)
	end
end

-- To and from one line of text, so habits can be saved. Exact places are only kept for this visit.
function Dispatcher.pack(habits)
	local t, d = habits.types, habits.dirs
	return string.format("%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f", habits.n, t[0], t[1], t[2], t[3], d[0], d[1], d[2], d[3])
end

function Dispatcher.unpack(text)
	local values = {}
	for value in string.gmatch(text, "[^,]+") do
		table.insert(values, tonumber(value))
	end
	local habits = Dispatcher.newHabits()
	if #values == 9 then
		habits.n = values[1]
		for i = 0, 3 do
			habits.types[i], habits.dirs[i] = values[2 + i], values[6 + i]
		end
	end
	return habits
end

-- The kind of place this rider likes most, once there is enough to go on.
function Dispatcher.favourite(habits)
	if habits.n < 2.5 then
		return nil
	end
	for kind = 1, 3 do
		if habits.types[kind] / habits.n > 0.5 then
			return kind
		end
	end
	return nil
end

-- spot: { x, z, kind }. seen: { x, z, hx, hz, speed, cx, cz }. t: seconds since then.
function Dispatcher.score(spot, seen, t, habits)
	local dx, dz = spot.x - seen.x, spot.z - seen.z
	local dist = math.sqrt(dx * dx + dz * dz)
	local l = dist + 1e-6
	local reach, off = dist / (90 * t + 20), dist - seen.speed * t
	local ax, az = seen.x - seen.cx, seen.z - seen.cz
	local al = math.sqrt(ax * ax + az * az) + 1e-6
	local trust, n = habits.n / (habits.n + 2), math.max(habits.n, 1e-6)
	local near = 0
	for _, place in ipairs(habits.places) do
		local px, pz = place[1] - spot.x, place[2] - spot.z
		if px * px + pz * pz < 2500 then
			near = near + 1
		end
	end
	local x = {
		math.min(reach, 3), reach > 1.1 and 1 or 0, math.min(dist / 300, 2), math.exp(-off * off / 12800),
		dist < 1 and 0 or (dx * seen.hx + dz * seen.hz) / l, dist < 1 and 0 or (dx * ax + dz * az) / (l * al), dist < 40 and 1 or 0,
		spot.kind == 1 and 1 or 0, spot.kind == 2 and 1 or 0, spot.kind == 3 and 1 or 0, math.min(t / 30, 1),
		trust * (habits.types[spot.kind] / n - 0.25), trust * (habits.dirs[sector(seen.hx, seen.hz, dx, dz)] / n - 0.25),
		#habits.places > 0 and trust * near / #habits.places or 0, trust,
	}
	local total = 0
	for k, row in ipairs(Brain.hidden) do
		local sum = row[INPUTS + 1]
		for f = 1, INPUTS do
			sum = sum + row[f] * x[f]
		end
		total = total + math.tanh(sum) * Brain.out[k]
	end
	return total
end

-- The best spot to send a cop at (x, z) to, or nil. usable(i) can rule spots out; less(i) returns 0 to 1 for spots just checked.
-- With seesFrom[i] = { spots in view from spot i }, a spot is worth everything a cop would see from there, not just itself.
function Dispatcher.choose(spots, seen, t, habits, x, z, usable, less, seesFrom)
	local chance, top = {}, -math.huge
	for i, spot in ipairs(spots) do
		chance[i] = Dispatcher.score(spot, seen, t, habits)
		top = math.max(top, chance[i])
	end
	for i = 1, #spots do
		chance[i] = math.exp(chance[i] - top) * (less and less(i) or 1)
	end
	local best, bestValue = nil, -1
	for i, spot in ipairs(spots) do
		if not usable or usable(i) then
			local value = chance[i]
			for _, k in ipairs(seesFrom and seesFrom[i] or {}) do
				value = value + chance[k]
			end
			local dx, dz = spot.x - x, spot.z - z
			value = value / (1 + math.sqrt(dx * dx + dz * dz) / 200)
			if value > bestValue then
				best, bestValue = i, value
			end
		end
	end
	return best
end

return Dispatcher
