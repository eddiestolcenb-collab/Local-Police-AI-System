-- ServerScriptService/CopDriver (ModuleScript): spawns cop bikes and drives them
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local City = require(ReplicatedStorage:WaitForChild("City"))
local BikeFactory = require(script.Parent:WaitForChild("BikeFactory"))

local MAX_SPEED = 88       -- the rider's top speed is 95
local ACCELERATION = 55
local TURN = 3.2           -- radians a second
local BUST_DISTANCE = 11
local BUST_SECONDS = 2
local MAX_COPS_TOTAL = 60

local folder = Instance.new("Folder")
folder.Name = "Cops"
folder.Parent = workspace

local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Include
params.FilterDescendantsInstances = { workspace:WaitForChild("City"):WaitForChild("Buildings") }

local squads = {} -- [player] = { cops, tactic, bust }
local CopDriver = {}

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

local function clear(from, to)
	local start = Vector3.new(from.X, 3, from.Z)
	local direction = flat(to) - flat(from)
	return direction.Magnitude < 1 or workspace:Spherecast(start, 1.6, direction, params) == nil
end

-- Straight there if nothing is in the way, otherwise via the best road junction.
local function route(position, goal)
	if clear(position, goal) then
		return goal
	end
	local best, bestCost = nil, math.huge
	for _, node in City.Nodes do
		local away = (node - position).Magnitude
		if away > 14 and away < 200 then
			local cost = away + math.abs(node.X - goal.X) + math.abs(node.Z - goal.Z)
			if cost < bestCost and clear(position, node) then
				best, bestCost = node, cost
			end
		end
	end
	return best or City.nearestNode(position)
end

local function rider(player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if root and humanoid and humanoid.Health > 0 then
		return root, humanoid
	end
	return nil
end
CopDriver.rider = rider

function CopDriver.start(player)
	CopDriver.stop(player)
	local root = rider(player)
	if not root then
		return
	end
	local count = math.min(5, 2 + (player:GetAttribute("Heat") or 1))
	if #folder:GetChildren() + count > MAX_COPS_TOTAL then
		count = 2
	end
	-- start from the junctions closest to 150 studs away
	local position = flat(root.Position)
	local nodes = table.clone(City.Nodes)
	table.sort(nodes, function(a, b)
		return math.abs((a - position).Magnitude - 150) < math.abs((b - position).Magnitude - 150)
	end)
	local squad = { cops = {}, tactic = "PURSUE", bust = 0, nearest = 150, close = 0 }
	for i = 1, count do
		local away = position - nodes[i]
		local yaw = math.atan2(-away.X, -away.Z)
		local model = BikeFactory(nodes[i], yaw, Color3.fromRGB(235, 238, 245), true)
		model.Parent = folder
		model.PrimaryPart:SetNetworkOwner(nil)
		table.insert(squad.cops, { model = model, chassis = model.PrimaryPart, yaw = yaw, speed = 0,
			think = i * 0.05, stuck = 0, side = i % 2 == 0 and 1 or -1, index = i, waypoint = nodes[i] })
	end
	squads[player] = squad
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
		for _, cop in squad.cops do
			cop.model:Destroy()
		end
	end
end

-- Distance to the closest cop, and how many are within 120 studs.
function CopDriver.near(player)
	local squad = squads[player]
	if not squad then
		return 150, 0
	end
	return squad.nearest, squad.close
end

-- A junction ahead of the rider for a roadblock.
local function junctionAhead(position, velocity)
	local direction = velocity.Magnitude > 5 and velocity.Unit or Vector3.new(0, 0, -1)
	local best, bestScore = nil, -math.huge
	for _, node in City.Nodes do
		local offset = node - position
		if offset.Magnitude > 90 and offset.Magnitude < 280 then
			local score = offset.Unit:Dot(direction) - offset.Magnitude / 1000
			if score > bestScore then
				best, bestScore = node, score
			end
		end
	end
	return best or City.nearestNode(position)
end

-- Where this cop wants to be, and how fast.
local function plan(squad, cop, position, target, velocity)
	local gap = (target - position).Magnitude
	local tactic = squad.tactic
	if tactic == "ROADBLOCK" and cop.index % 2 == 1 then
		if not squad.block or os.clock() > squad.blockUntil then
			squad.block, squad.blockUntil = junctionAhead(target, velocity), os.clock() + 6
		end
		local spot = squad.block + Vector3.new(cop.index * 2 - 4, 0, 0)
		if gap > 30 then
			local left = (spot - position).Magnitude
			return spot, left < 12 and 0 or math.min(MAX_SPEED, 20 + left)
		end
	elseif tactic == "FALL_BACK" then
		return target, gap < 90 and math.min(velocity.Magnitude * 0.8, 50) or 70
	elseif tactic == "FLANK" and gap > 25 then
		local ahead = velocity.Magnitude > 5 and velocity.Unit or Vector3.new(0, 0, -1)
		local aim = target + velocity * 1.2 + Vector3.new(-ahead.Z, 0, ahead.X) * 24 * cop.side
		if clear(target, aim) then
			return aim, MAX_SPEED
		end
	end
	-- PURSUE, and the last stretch of every other tactic
	return target + velocity * 0.25, gap < 14 and math.max(velocity.Magnitude, 12) or MAX_SPEED
end

local function drive(squad, cop, root, dt)
	local position = flat(cop.chassis.Position)
	local target = flat(root.Position)
	cop.think -= dt
	if cop.think <= 0 then
		cop.think = 0.2
		local goal, speed = plan(squad, cop, position, target, flat(root.AssemblyLinearVelocity))
		cop.waypoint, cop.want = route(position, goal), speed
	end

	local toward = cop.waypoint - position
	local want = cop.want or 0
	if toward.Magnitude > 2 then
		local turn = math.atan2(-toward.X, -toward.Z) - cop.yaw
		turn = (turn + math.pi) % (2 * math.pi) - math.pi
		cop.yaw += math.clamp(turn, -TURN * dt, TURN * dt)
		want *= math.clamp(math.cos(turn), 0.25, 1) -- slow down for corners
	end
	local change = ACCELERATION * dt * (want < cop.speed and 2 or 1)
	cop.speed += math.clamp(want - cop.speed, -change, change)

	local moving = flat(cop.chassis.AssemblyLinearVelocity).Magnitude
	cop.stuck = (cop.speed > 15 and moving < 5) and cop.stuck + dt or 0
	if cop.stuck > 1.5 or cop.chassis.Position.Y < -10 then
		local node = City.nearestNode(position, target, 60)
		cop.stuck, cop.speed, cop.think = 0, 0, 0
		cop.model:PivotTo(CFrame.new(node.X, 1.2, node.Z) * CFrame.Angles(0, cop.yaw, 0))
	end

	local forward = Vector3.new(-math.sin(cop.yaw), 0, -math.cos(cop.yaw))
	cop.chassis.Drive.PlaneVelocity = Vector2.new(forward.X, forward.Z) * cop.speed
	cop.chassis.Balance.CFrame = CFrame.Angles(0, cop.yaw, 0)
	return (target - position).Magnitude
end

RunService.Heartbeat:Connect(function(dt)
	local flash = os.clock() % 0.5 < 0.25
	for player, squad in squads do
		local root, humanoid = rider(player)
		if not root then
			continue
		end
		local nearest, close = math.huge, 0
		for _, cop in squad.cops do
			local gap = drive(squad, cop, root, dt)
			nearest = math.min(nearest, gap)
			if gap < 120 then
				close += 1
			end
			if cop.flash ~= flash then
				cop.flash = flash
				cop.model.FlashRed.Transparency = flash and 0 or 0.8
				cop.model.FlashBlue.Transparency = flash and 0.8 or 0
			end
		end
		squad.nearest, squad.close = nearest, close

		-- caught: a cop right beside a rider who is slow or on foot
		local slow = humanoid.SeatPart == nil or flat(root.AssemblyLinearVelocity).Magnitude < 14
		squad.bust = (slow and nearest < BUST_DISTANCE) and squad.bust + dt or math.max(0, squad.bust - dt)
		if squad.bust >= BUST_SECONDS then
			player:SetAttribute("Busted", true)
		end
	end
end)

return CopDriver
