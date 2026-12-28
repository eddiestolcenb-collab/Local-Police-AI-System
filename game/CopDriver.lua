-- ServerScriptService/StealthRides/CopDriver (ModuleScript): spawns police units and drives them
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Police = require(ReplicatedStorage:WaitForChild("StealthRides"):WaitForChild("PoliceConfig"))
local BikeFactory = require(script.Parent:WaitForChild("BikeFactory"))
local Smart = require(ReplicatedStorage.StealthRides:WaitForChild("SmartConfig"))
local Ride = require(ReplicatedStorage.StealthRides:WaitForChild("PowerModeConfig"))
local Rules = require(ReplicatedStorage.StealthRides:WaitForChild("ProfileRules"))
local Dispatcher = require(script.Parent:WaitForChild("Dispatcher"))
local Markers = require(script.Parent:WaitForChild("Markers"))
local Sight = require(script.Parent:WaitForChild("Sight"))

local WHITE, DARK = Color3.fromRGB(235, 238, 245), Color3.fromRGB(40, 44, 54)
local EYES = Vector3.new(0, 3, 0)
local folder = Sight.folders.Cops
local squads = {}  -- [player] = squad
local patrols = {} -- eye positions of parked cops
local undercover = {} -- { model, position }

-- onBust(player) is set by Wanted. onSearch(player, kind, habit) is set by GameHooks: a smart cop was sent to that kind of place.
local CopDriver = { onBust = nil, onSearch = nil }

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

local function nodes()
	return Markers.list("RoadNodes")
end

-- Junctions and hiding places for the dispatcher: { x, z, kind, position }
local spots
local function places()
	if not spots then
		spots = {}
		local function add(list, kind, zone)
			for _, part in Markers.list(list) do
				if not zone or part:GetAttribute("Zone") == zone then
					table.insert(spots, { x = part.Position.X, z = part.Position.Z, kind = kind, position = part.Position })
				end
			end
		end
		add("RoadNodes", Dispatcher.ROAD)
		add("Zones", Dispatcher.ALLEY, "alley")
		add("Zones", Dispatcher.PLAZA, "plaza")
		add("Garages", Dispatcher.GARAGE)
		add("Workshops", Dispatcher.GARAGE)
	end
	return spots
end

-- Which places a cop can see from each place. Worked out once, a few at a time.
local views = {}
task.spawn(function()
	task.wait(1) -- the map has to be there
	local list = places()
	for i, from in list do
		views[i] = {}
		for k, to in list do
			if i ~= k and (from.position - to.position).Magnitude < Police.SIGHT
				and Sight.sees(from.position + Vector3.new(0, 5, 0), to.position + Vector3.new(0, 4, 0)) then
				table.insert(views[i], k)
			end
		end
		if i % 5 == 0 then
			task.wait()
		end
	end
end)

-- What the dispatcher has learned about each rider. Kept in the Habits attribute, which is saved with their record.
local habits = {}
local function habitsOf(player)
	if not habits[player] then
		habits[player] = Dispatcher.unpack(player:GetAttribute("Habits") or "")
	end
	return habits[player]
end
game:GetService("Players").PlayerRemoving:Connect(function(player)
	habits[player] = nil
end)

-- Straight there if nothing is in the way, otherwise via the best road junction.
local function route(position, goal, width)
	if Sight.path(position, goal, width) then
		return goal
	end
	local best, bestCost = nil, math.huge
	for _, node in nodes() do
		local spot = node.Position
		local away = (spot - position).Magnitude
		if away > 14 and away < 200 then
			local cost = away + math.abs(spot.X - goal.X) + math.abs(spot.Z - goal.Z)
			if cost < bestCost and Sight.path(position, spot, width) then
				best, bestCost = spot, cost
			end
		end
	end
	return best or Markers.nearestNode(position) or goal
end

local function addUnit(player, squad, kind)
	if #folder:GetChildren() >= Police.MAX_UNITS then
		return
	end
	-- one of the junctions closest to the spawn distance
	local spots = table.clone(nodes())
	table.sort(spots, function(a, b)
		return math.abs((a.Position - squad.target).Magnitude - Police.SPAWN_DISTANCE)
			< math.abs((b.Position - squad.target).Magnitude - Police.SPAWN_DISTANCE)
	end)
	local index = #squad.units + 1
	local spot = spots[(index - 1) % math.min(6, #spots) + 1].Position
	local away = squad.target - spot
	local yaw = math.atan2(-away.X, -away.Z)
	local model
	if kind == "car" then
		model = BikeFactory.car(spot, yaw, Police.PROFILE[player:GetAttribute("ProfileTier") or 0].officers)
	elseif kind == "helicopter" then
		model = BikeFactory.helicopter(spot + Vector3.new(0, Police.SPEEDS.helicopter.height, 0), yaw)
	else
		model = BikeFactory.bike(spot, yaw, kind == "motorcycle" and DARK or WHITE, true)
	end
	model.Parent = folder
	if kind ~= "helicopter" then
		model.PrimaryPart:SetNetworkOwner(nil)
	end
	table.insert(squad.units, { kind = kind, model = model, chassis = model.PrimaryPart, yaw = yaw, speed = 0,
		think = index * 0.05, stuck = 0, side = index % 2 == 0 and 1 or -1, index = index, waypoint = spot, wander = 0,
		spec = Police.SPEEDS[kind] })
end

function CopDriver.placePatrols()
	for i, marker in Markers.list("PatrolPoints") do
		local look = marker.CFrame.LookVector
		local model = BikeFactory.bike(marker.Position, math.atan2(-look.X, -look.Z), WHITE, true)
		model.PrimaryPart.Anchored = true
		if i % Smart.UNDERCOVER_EVERY == 0 then
			BikeFactory.undercover(model)
			table.insert(undercover, { model = model, position = marker.Position })
		end
		model.Parent = Sight.folders.Patrols
		table.insert(patrols, marker.Position + EYES)
	end
end

-- Distance to the closest unit or patrol that can see this position within range, or nil.
function CopDriver.look(position, range)
	local best = nil
	local function try(eyes)
		local distance = (eyes - position).Magnitude
		if distance <= range and distance < (best or math.huge) and Sight.sees(eyes, position) then
			best = distance
		end
	end
	for _, eyes in patrols do
		try(eyes)
	end
	for _, squad in squads do
		for _, unit in squad.units do
			if unit.chassis.Parent and os.clock() > (unit.stunned or 0) then
				try(unit.kind == "helicopter" and unit.chassis.Position or unit.chassis.Position + EYES)
			end
		end
	end
	return best
end

function CopDriver.start(player)
	CopDriver.stop(player)
	local root = Sight.rider(player)
	if not root or #nodes() == 0 then
		return
	end
	local zone = player:GetAttribute("SearchZone")
	squads[player] = { units = {}, bikes = 0, sent = { car = 0, motorcycle = 0, helicopter = 0 }, tactic = "PURSUE",
		bust = 0, nearest = Police.SPAWN_DISTANCE, close = 0, target = zone or root.Position,
		seenAt = zone and -math.huge or os.clock(), firstSeen = nil, checked = {}, box = 0, pace = 1, match = 60, began = os.clock(), luck = math.random() }
end

-- Everyone stops where they are, for a traffic stop.
function CopDriver.hold(player, held)
	local squad = squads[player]
	if squad then
		squad.held, squad.bust, squad.box = held, 0, 0
		squad.waitUntil = not held and os.clock() + Police.RIDE_OFF or nil
	end
end

-- The rider got away and is at this position now: remember how they did it.
function CopDriver.gotAway(player, position)
	local squad = squads[player]
	if not squad or not squad.seen then
		return
	end
	local kind, nearest = Dispatcher.ROAD, 60
	for _, spot in places() do
		local distance = flat(spot.position - position).Magnitude
		if distance < nearest then
			kind, nearest = spot.kind, distance
		end
	end
	local known = habitsOf(player)
	Dispatcher.remember(known, squad.seen, position.X, position.Z, kind)
	player:SetAttribute("Habits", Dispatcher.pack(known))
	return squad.target
end

-- Stops every ground unit this close for a while. Returns how many were not stopped already.
function CopDriver.stun(position, radius, seconds)
	local count, now = 0, os.clock()
	for _, squad in squads do
		for _, unit in squad.units do
			if unit.kind ~= "helicopter" and unit.chassis.Parent and flat(unit.chassis.Position - position).Magnitude < radius
				and now > (unit.stunned or 0) + 2 then
				unit.stunned, unit.speed = now + seconds, 0
				count += 1
			end
		end
	end
	return count
end

function CopDriver.setTactic(player, tactic)
	local squad = squads[player]
	if squad then
		squad.tactic, squad.block = tactic, nil
	end
end

function CopDriver.stop(player)
	local squad = squads[player]
	if squad then
		squads[player] = nil
		player:SetAttribute("BoxedIn", 0)
		for _, unit in squad.units do
			unit.model:Destroy()
		end
	end
end

-- A unit can see the rider right now.
function CopDriver.sighted(player, position, velocity)
	local squad = squads[player]
	if squad then
		squad.target, squad.seenAt = position, os.clock()
		local moving, old, cop, nearest = flat(velocity), squad.seen, nil, math.huge
		for _, unit in squad.units do
			local gap = (unit.chassis.Position - position).Magnitude
			if gap < nearest and unit.chassis.Parent then
				cop, nearest = unit.chassis.Position, gap
			end
		end
		cop = cop or position + Vector3.new(0, 0, 80)
		local way = moving.Magnitude > 5 and moving.Unit or old and Vector3.new(old.hx, 0, old.hz) or Vector3.new(0, 0, -1)
		squad.seen = { x = position.X, z = position.Z, hx = way.X, hz = way.Z, speed = math.max(moving.Magnitude, 35), cx = cop.X, cz = cop.Z }
		if not squad.firstSeen then
			squad.firstSeen = true
			squad.nextBackup = os.clock() + Police.FIRST_BACKUP
		end
	end
end

-- Do the units know where the rider is?
function CopDriver.tracking(player)
	local squad = squads[player]
	return squad ~= nil and os.clock() - squad.seenAt < Police.KEEP_TRACKING
end

-- Distance to the closest ground unit, and how many are within 120 studs.
function CopDriver.near(player)
	local squad = squads[player]
	if not squad then
		return Police.SPAWN_DISTANCE, 0
	end
	return squad.nearest, squad.close
end

-- The junction the rider will most likely use next, for a roadblock or to cut them off.
local function junctionAhead(player, squad, position, velocity)
	if squad.seen then
		local list = places()
		local i = Dispatcher.choose(list, squad.seen, 2.5, habitsOf(player), squad.seen.x, squad.seen.z, function(k)
			local gap = (list[k].position - position).Magnitude
			return list[k].kind == Dispatcher.ROAD and gap > 90 and gap < 280
		end)
		if i then
			return list[i].position
		end
	end
	local direction = velocity.Magnitude > 5 and velocity.Unit or Vector3.new(0, 0, -1)
	local best, bestScore = nil, -math.huge
	for _, node in nodes() do
		local offset = node.Position - position
		if offset.Magnitude > 90 and offset.Magnitude < 280 then
			local score = offset.Unit:Dot(direction) - offset.Magnitude / 1000
			if score > bestScore then
				best, bestScore = node.Position, score
			end
		end
	end
	return best
end

-- The junction this rider is probably heading for, 90 to 280 studs away. Used for traps.
function CopDriver.ahead(player)
	local squad, root = squads[player], Sight.rider(player)
	return squad and root and junctionAhead(player, squad, flat(root.Position), flat(root.AssemblyLinearVelocity))
end

-- Somewhere to look around the last place the rider was seen.
local function wander(player, squad, unit, position)
	local list, now = places(), os.clock()
	for i, spot in list do
		if math.abs(spot.x - position.X) < 25 and math.abs(spot.z - position.Z) < 25 then
			squad.checked[i] = now
			for _, k in views[i] or {} do
				squad.checked[k] = now
			end
		end
	end
	-- the first cop looks where you were last seen, the next ones follow the dispatcher, the rest look around
	if squad.seen and unit.index > 1 and unit.index - 1 <= (Smart.SMART_UNITS[player:GetAttribute("WantedStars") or 0] or 0) then
		local there = unit.spot and flat(list[unit.spot].position - position).Magnitude < 14
		if not unit.spot or there or now > unit.wander then
			unit.wander = now + Smart.SMART_EVERY
			local taken = {}
			for _, other in squad.units do
				if other ~= unit and other.spot then
					taken[other.spot] = true
				end
			end
			local known, old = habitsOf(player), unit.spot
			unit.spot = Dispatcher.choose(list, squad.seen, now - squad.seenAt + 3, known, position.X, position.Z, function(i)
				return not taken[i]
			end, function(i)
				return now - (squad.checked[i] or -math.huge) < Smart.CHECKED_SECONDS and Smart.CHECKED or 1
			end, views)
			if unit.spot and unit.spot ~= old and CopDriver.onSearch then
				local kind = list[unit.spot].kind
				task.spawn(CopDriver.onSearch, player, Dispatcher.NAMES[kind], Dispatcher.favourite(known) == kind)
			end
		end
		if unit.spot then
			return list[unit.spot].position
		end
	end
	if os.clock() > unit.wander or not unit.lookAt then
		unit.wander = os.clock() + 6
		local close = {}
		for _, node in nodes() do
			if (node.Position - squad.target).Magnitude < Police.SEARCH_RADIUS * 1.3 then
				table.insert(close, node.Position)
			end
		end
		unit.lookAt = unit.index == 1 and squad.target or close[math.random(math.max(1, #close))] or squad.target
	end
	return unit.lookAt
end

-- Where this unit wants to be, and how fast.
local function plan(player, squad, unit, position, target, velocity, tracking)
	local top = unit.spec.top * squad.pace * (1 - Police.MATCH) + squad.match * Police.MATCH
	if not tracking then
		local goal = wander(player, squad, unit, position)
		return goal, (goal - position).Magnitude < 12 and 0 or top * 0.7
	end
	unit.spot = nil
	local gap = (target - position).Magnitude
	local tactic = squad.tactic
	if tactic == "ROADBLOCK" and unit.index % 2 == 1 then
		if not squad.block or os.clock() > squad.blockUntil then
			squad.block, squad.blockUntil = junctionAhead(player, squad, target, velocity), os.clock() + 6
		end
		if squad.block and gap > 30 then
			local spot = squad.block + Vector3.new(unit.index * 2 - 4, 0, 0)
			local left = (spot - position).Magnitude
			return spot, left < 12 and 0 or math.min(top, 20 + left)
		end
	elseif tactic == "FALL_BACK" then
		return target, gap < 90 and math.min(velocity.Magnitude * 0.8, 50) or 70
	elseif tactic == "FLANK" and gap > 25 then
		if unit.index % 3 == 0 and gap > 60 then -- one in three waits at the next junction
			if not squad.block or os.clock() > squad.blockUntil then
				squad.block, squad.blockUntil = junctionAhead(player, squad, target, velocity), os.clock() + 6
			end
			if squad.block then
				return squad.block, (squad.block - position).Magnitude < 12 and 0 or top
			end
		end
		local ahead = velocity.Magnitude > 5 and velocity.Unit or Vector3.new(0, 0, -1)
		local aim = target + velocity * 1.2 + Vector3.new(-ahead.Z, 0, ahead.X) * 24 * unit.side
		if Sight.path(target, aim, unit.spec.width) then
			return aim, top
		end
	end
	-- PURSUE, and the last stretch of every other tactic
	if gap < 30 then -- close: pull up beside the bike and stay there
		local ahead = velocity.Magnitude > 5 and velocity.Unit or Vector3.new(0, 0, -1)
		local beside = target + Vector3.new(-ahead.Z, 0, ahead.X) * 5 * unit.side + velocity * 0.3
		return beside, gap < Police.BOX_REACH - 3 and math.min(math.max(velocity.Magnitude, 12), top) or top
	end
	return target - velocity * Police.REACTION, top
end

local function fly(squad, unit, target, dt)
	local place = unit.chassis.Position
	local goal = target + Vector3.new(unit.side * 14 * unit.index / 4, unit.spec.height, 12)
	local toward = goal - place
	local step = math.min(toward.Magnitude, unit.spec.top * dt)
	if toward.Magnitude > 0.5 then
		place += toward.Unit * step
		if flat(toward).Magnitude > 6 then
			unit.yaw = math.atan2(-toward.X, -toward.Z)
		end
	end
	unit.model:PivotTo(CFrame.new(place) * CFrame.Angles(0, unit.yaw, 0))
end

-- Drives a ground unit and returns its distance to the rider.
local function drive(player, squad, unit, root, ground, tracking, dt)
	local chassis, spec = unit.chassis, unit.spec
	local position = chassis.Position - Vector3.new(0, chassis.Size.Y / 2, 0)
	unit.think -= dt
	if unit.think <= 0 then
		unit.think = 0.2
		local goal, speed = plan(player, squad, unit, position, tracking and ground or squad.target, flat(root.AssemblyLinearVelocity), tracking)
		unit.waypoint, unit.want = route(position, goal, spec.width), speed
	end

	local toward = flat(unit.waypoint - position)
	local want = (squad.held or os.clock() < (unit.stunned or 0) or squad.waitUntil and os.clock() < squad.waitUntil) and 0 or unit.want or 0
	if toward.Magnitude > 2 then
		local turn = math.atan2(-toward.X, -toward.Z) - unit.yaw
		turn = (turn + math.pi) % (2 * math.pi) - math.pi
		local rate = spec.turn * (1 - 0.55 * math.clamp(unit.speed / 94, 0, 1)) -- fast means wide corners, like the player's bike
		unit.yaw += math.clamp(turn, -rate * dt, rate * dt)
		want *= math.clamp(math.cos(turn), 0.25, 1) -- slow down for corners
	end
	local change = spec.acceleration * dt * (want < unit.speed and 2 or 1)
	unit.speed += math.clamp(want - unit.speed, -change, change)

	local moving = flat(chassis.AssemblyLinearVelocity).Magnitude
	unit.stuck = (unit.speed > 15 and moving < 5) and unit.stuck + dt or 0
	if unit.stuck > 1.5 or position.Y < squad.target.Y - 60 then
		local node = Markers.nearestNode(position, squad.target, 60) or unit.waypoint
		unit.stuck, unit.speed, unit.think = 0, 0, 0
		unit.model:PivotTo(CFrame.new(node + Vector3.new(0, chassis.Size.Y / 2 + 0.1, 0)) * CFrame.Angles(0, unit.yaw, 0))
	end

	local forward = Vector3.new(-math.sin(unit.yaw), 0, -math.cos(unit.yaw))
	chassis.Drive.PlaneVelocity = Vector2.new(forward.X, forward.Z) * unit.speed
	chassis.Balance.CFrame = CFrame.Angles(0, unit.yaw, 0)
	return (root.Position - chassis.Position).Magnitude
end

-- Bikes for the stars straight away, then the tier's backup one at a time.
local function reinforce(player, squad)
	local wanted = Police.UNITS_PER_STAR[player:GetAttribute("WantedStars") or 0] or 0
	while squad.bikes < wanted do
		squad.bikes += 1
		addUnit(player, squad, "bike")
	end
	if squad.firstSeen and os.clock() >= squad.nextBackup then
		local extra = Police.PROFILE[player:GetAttribute("ProfileTier") or 0]
		local sent = squad.sent
		local pick = nil
		for _, option in { { "car", extra.cars }, { "motorcycle", extra.motorcycles }, { "helicopter", extra.helicopters } } do
			if sent[option[1]] < option[2] and (not pick or sent[option[1]] < sent[pick]) then
				pick = option[1]
			end
		end
		if pick then
			sent[pick] += 1
			squad.nextBackup = os.clock() + Police.NEXT_BACKUP
			addUnit(player, squad, pick)
		end
	end
end

RunService.Heartbeat:Connect(function(dt)
	local flash = os.clock() % 0.5 < 0.25
	for _, cop in undercover do -- lights on only while a chase is close by
		local near = false
		for player, squad in squads do
			near = near or CopDriver.tracking(player) and (squad.target - cop.position).Magnitude < 90
		end
		cop.model.FlashRed.Transparency = near and (flash and 0 or 0.8) or 1
		cop.model.FlashBlue.Transparency = near and (flash and 0.8 or 0) or 1
	end
	for player, squad in squads do
		local root, humanoid = Sight.rider(player)
		if not root then
			continue
		end
		reinforce(player, squad)
		local tracking = CopDriver.tracking(player)
		local ground = root.Position - Vector3.new(0, 3, 0)
		local nearest, close, reached, beside = math.huge, 0, false, 0
		local chase = Police.CHASE[player:GetAttribute("WantedStars") or 0] or Police.CHASE[1]
		local mode = Ride.MODES[player:GetAttribute("BikeMode") or 0] or Ride.MODES[0]
		squad.pace, squad.match = chase.speed, Rules.studs(mode.mph)
			* (chase.match + (squad.luck < chase.tire and -1 or 1) * Police.LONG_CHANGE
				* math.clamp((os.clock() - squad.began - Police.LONG_CHASE) / 60, 0, 1))
		for _, unit in squad.units do
			if not unit.chassis.Parent then
				continue
			end
			if unit.kind == "helicopter" then
				fly(squad, unit, tracking and root.Position or squad.target, dt)
				unit.fuel = (unit.fuel or Police.HELICOPTER_FUEL) - dt
				if unit.fuel <= 0 then
					unit.model:Destroy()
					if CopDriver.onSearch then
						task.spawn(CopDriver.onSearch, player, "fuel", false)
					end
					continue
				end
			else
				local gap = drive(player, squad, unit, root, ground, tracking, dt)
				nearest = math.min(nearest, gap)
				reached = reached or gap < unit.spec.reach
				if gap < Police.BOX_REACH and os.clock() > (unit.stunned or 0) then
					beside += 1
				end
				if gap < 120 then
					close += 1
				end
			end
			if unit.flash ~= flash then
				unit.flash = flash
				unit.model.FlashRed.Transparency = flash and 0 or 0.8
				unit.model.FlashBlue.Transparency = flash and 0.8 or 0
			end
		end
		squad.nearest, squad.close = math.min(nearest, 5000), close

		-- caught: a cop right beside a rider who is slow or on foot
		local slow = humanoid.SeatPart == nil or flat(root.AssemblyLinearVelocity).Magnitude < Police.BUST_SPEED
		squad.bust = (slow and reached and tracking and not squad.held) and squad.bust + dt or math.max(0, squad.bust - dt)
		-- boxed in: cops who stay right beside a moving bike slow it down and stop it
		if beside > 0 and tracking and not squad.held then
			squad.box += dt * (1 + 0.33 * (math.min(beside, Police.BOX_COPS) - 1)) / chase.box
		else
			squad.box = math.max(0, squad.box - dt / Police.BOX_FADE)
		end
		local percent = math.floor(math.min(squad.box, 1) * 20) * 5
		if player:GetAttribute("BoxedIn") ~= percent then
			player:SetAttribute("BoxedIn", percent)
		end
		if (squad.bust >= Police.BUST_SECONDS or squad.box >= 1) and CopDriver.onBust then
			squad.bust, squad.box = 0, 0
			CopDriver.onBust(player)
		end
	end
end)

return CopDriver
