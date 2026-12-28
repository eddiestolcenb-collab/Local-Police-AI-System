-- ServerScriptService/StealthRides/CopDriver (ModuleScript): spawns police units and drives them
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Police = require(ReplicatedStorage:WaitForChild("StealthRides"):WaitForChild("PoliceConfig"))
local BikeFactory = require(script.Parent:WaitForChild("BikeFactory"))
local Markers = require(script.Parent:WaitForChild("Markers"))
local Sight = require(script.Parent:WaitForChild("Sight"))

local WHITE, DARK = Color3.fromRGB(235, 238, 245), Color3.fromRGB(40, 44, 54)
local EYES = Vector3.new(0, 3, 0)
local folder = Sight.folders.Cops
local squads = {}  -- [player] = squad
local patrols = {} -- eye positions of parked cops

-- onBust(player) is set by Wanted.
local CopDriver = { onBust = nil }

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

local function nodes()
	return Markers.list("RoadNodes")
end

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
	for _, marker in Markers.list("PatrolPoints") do
		local look = marker.CFrame.LookVector
		local model = BikeFactory.bike(marker.Position, math.atan2(-look.X, -look.Z), WHITE, true)
		model.PrimaryPart.Anchored = true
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
			if unit.chassis.Parent then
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
		seenAt = zone and -math.huge or os.clock(), firstSeen = nil }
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
		for _, unit in squad.units do
			unit.model:Destroy()
		end
	end
end

-- A unit can see the rider right now.
function CopDriver.sighted(player, position)
	local squad = squads[player]
	if squad then
		squad.target, squad.seenAt = position, os.clock()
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

-- A junction ahead of the rider for a roadblock.
local function junctionAhead(position, velocity)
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

-- Somewhere to look around the last place the rider was seen.
local function wander(squad, unit)
	if os.clock() > unit.wander then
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
local function plan(squad, unit, position, target, velocity, tracking)
	local top = unit.spec.top
	if not tracking then
		local goal = wander(squad, unit)
		return goal, (goal - position).Magnitude < 12 and 0 or top * 0.7
	end
	local gap = (target - position).Magnitude
	local tactic = squad.tactic
	if tactic == "ROADBLOCK" and unit.index % 2 == 1 then
		if not squad.block or os.clock() > squad.blockUntil then
			squad.block, squad.blockUntil = junctionAhead(target, velocity), os.clock() + 6
		end
		if squad.block and gap > 30 then
			local spot = squad.block + Vector3.new(unit.index * 2 - 4, 0, 0)
			local left = (spot - position).Magnitude
			return spot, left < 12 and 0 or math.min(top, 20 + left)
		end
	elseif tactic == "FALL_BACK" then
		return target, gap < 90 and math.min(velocity.Magnitude * 0.8, 50) or 70
	elseif tactic == "FLANK" and gap > 25 then
		local ahead = velocity.Magnitude > 5 and velocity.Unit or Vector3.new(0, 0, -1)
		local aim = target + velocity * 1.2 + Vector3.new(-ahead.Z, 0, ahead.X) * 24 * unit.side
		if Sight.path(target, aim, unit.spec.width) then
			return aim, top
		end
	end
	-- PURSUE, and the last stretch of every other tactic
	return target + velocity * 0.25, gap < unit.spec.reach + 3 and math.max(velocity.Magnitude, 12) or top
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
local function drive(squad, unit, root, ground, tracking, dt)
	local chassis, spec = unit.chassis, unit.spec
	local position = chassis.Position - Vector3.new(0, chassis.Size.Y / 2, 0)
	unit.think -= dt
	if unit.think <= 0 then
		unit.think = 0.2
		local goal, speed = plan(squad, unit, position, tracking and ground or squad.target, flat(root.AssemblyLinearVelocity), tracking)
		unit.waypoint, unit.want = route(position, goal, spec.width), speed
	end

	local toward = flat(unit.waypoint - position)
	local want = unit.want or 0
	if toward.Magnitude > 2 then
		local turn = math.atan2(-toward.X, -toward.Z) - unit.yaw
		turn = (turn + math.pi) % (2 * math.pi) - math.pi
		unit.yaw += math.clamp(turn, -spec.turn * dt, spec.turn * dt)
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
	for player, squad in squads do
		local root, humanoid = Sight.rider(player)
		if not root then
			continue
		end
		reinforce(player, squad)
		local tracking = CopDriver.tracking(player)
		local ground = root.Position - Vector3.new(0, 3, 0)
		local nearest, close, reached = math.huge, 0, false
		for _, unit in squad.units do
			if not unit.chassis.Parent then
				continue
			end
			if unit.kind == "helicopter" then
				fly(squad, unit, tracking and root.Position or squad.target, dt)
			else
				local gap = drive(squad, unit, root, ground, tracking, dt)
				nearest = math.min(nearest, gap)
				reached = reached or gap < unit.spec.reach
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
		squad.bust = (slow and reached and tracking) and squad.bust + dt or math.max(0, squad.bust - dt)
		if squad.bust >= Police.BUST_SECONDS and CopDriver.onBust then
			squad.bust = 0
			CopDriver.onBust(player)
		end
	end
end)

return CopDriver
