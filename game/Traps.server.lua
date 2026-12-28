-- ServerScriptService/StealthRides/Traps (Script): spike strips and roadblocks ahead of a wanted rider. There is always a gap.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local shared = ReplicatedStorage:WaitForChild("StealthRides")
local RULES = require(shared:WaitForChild("SmartConfig")).TRAPS
local BikeFactory = require(script.Parent:WaitForChild("BikeFactory"))
local CopDriver = require(script.Parent:WaitForChild("CopDriver"))
local Markers = require(script.Parent:WaitForChild("Markers"))
local Sight = require(script.Parent:WaitForChild("Sight"))
local Barks = require(ServerScriptService:WaitForChild("CopAI"):WaitForChild("Barks"))
local radio = ReplicatedStorage:WaitForChild("CopRadio")
local crimeNote = ReplicatedStorage:WaitForChild("CrimeNote")

local nextTrap, last, flat = {}, {}, {} -- [player]
local strips = {} -- { model, frame, half, owner }

local function block(model, size, frame, color, material)
	local part = Instance.new("Part")
	part.Anchored, part.CanCollide, part.CanTouch, part.CanQuery = true, false, false, false
	part.Size, part.CFrame, part.Color, part.Material = size, frame, color, material
	part.Parent = model
	return part
end

-- Where the road runs just before that junction: the middle of the road, its direction and its width.
local function approach(from, junction)
	local best, bestTurn, away = nil, 0, Vector3.new(junction.X - from.X, 0, junction.Z - from.Z)
	for _, road in Markers.list("Roads") do
		if Markers.inside(road, junction) then
			local axis = road.Size.X > road.Size.Z and road.CFrame.RightVector or road.CFrame.LookVector
			local along = away:Dot(axis)
			if math.abs(along) > bestTurn then
				best, bestTurn = { road = road, way = axis * math.sign(along) }, math.abs(along)
			end
		end
	end
	if not best then
		return nil
	end
	local offset = junction - best.road.Position
	local middle = best.road.Position + best.way * (offset:Dot(best.way) - RULES.before)
	return Vector3.new(middle.X, junction.Y, middle.Z), best.way, math.min(best.road.Size.X, best.road.Size.Z)
end

local function lay(player, root, stars)
	local junction = CopDriver.ahead(player)
	if not junction then
		return false
	end
	local spot, way, width = approach(root.Position, junction)
	if not spot or (spot - root.Position).Magnitude < RULES.minAhead then
		return false
	end
	local model = Instance.new("Model")
	model.Name = "Trap"
	local side = math.random() < 0.5 and 1 or -1 -- the gap is on this side
	local across = Vector3.new(-way.Z, 0, way.X) * side
	local start, stop = -width / 2, width / 2 - RULES.gap -- the blocked part, measured across the road
	model:SetAttribute("Gap", spot + across * (stop + RULES.gap / 2))
	model:SetAttribute("For", player.UserId)
	local blocked = stars >= RULES.roadblockStars and math.random() < RULES.roadblockChance
	if blocked then
		while stop - start >= 15 do
			local car = BikeFactory.car(spot + across * (start + 6), math.atan2(-across.X, -across.Z), 0)
			car.PrimaryPart.Anchored = true
			car.Parent = model
			start += 12
		end
	end
	local length = stop - start
	local frame = CFrame.lookAt(spot + across * ((start + stop) / 2) + Vector3.new(0, 0.25, 0), spot + across * ((start + stop) / 2) + Vector3.new(0, 0.25, 0) + way)
	block(model, Vector3.new(length, 0.2, 2.4), frame, Color3.fromRGB(25, 26, 30), Enum.Material.Metal)
	for x = -length / 2 + 0.6, length / 2 - 0.6, 1.2 do
		block(model, Vector3.new(0.25, 0.7, 0.25), frame * CFrame.new(x, 0.35, 0), Color3.fromRGB(230, 60, 60), Enum.Material.Neon)
	end
	model.Parent = Sight.folders.Traps
	table.insert(strips, { model = model, frame = frame, half = length / 2, ends = os.clock() + RULES.seconds, owner = player })
	radio:FireClient(player, Barks(blocked and "trap_block" or "trap_spikes"))
	return true
end

local function puncture(player)
	local mine = {}
	flat[player] = mine
	player:SetAttribute("FlatTire", true)
	crimeNote:FireClient(player, "Flat tire!")
	task.delay(RULES.flatSeconds, function()
		if flat[player] == mine then
			flat[player] = nil
			player:SetAttribute("FlatTire", nil)
		end
	end)
end

Players.PlayerRemoving:Connect(function(player)
	nextTrap[player], last[player], flat[player] = nil, nil, nil
end)

-- Checked every frame, against the path since the last one, so fast bikes cannot skip over a strip.
RunService.Heartbeat:Connect(function()
	for _, player in Players:GetPlayers() do
		local ride = Sight.riding(player)
		local now = ride and ride.chassis.Position
		local before = last[player]
		last[player] = now
		if now and before and (now - before).Magnitude < 20 and (player:GetAttribute("WantedStars") or 0) > 0 then -- others ride over safely
			for _, strip in strips do
				local a, b = strip.frame:PointToObjectSpace(before), strip.frame:PointToObjectSpace(now)
				if (a.Z > 0) ~= (b.Z > 0) and math.abs(b.X) < strip.half and math.abs(b.Y) < 6 and not player:GetAttribute("FlatTire") then
					puncture(player)
				end
			end
		end
	end
end)

while true do
	task.wait(0.25)
	local now = os.clock()
	for i = #strips, 1, -1 do
		local strip = strips[i]
		if now > strip.ends or not strip.owner.Parent or (strip.owner:GetAttribute("WantedStars") or 0) == 0 then
			strip.model:Destroy()
			table.remove(strips, i)
		end
	end
	for _, player in Players:GetPlayers() do
		local stars, root = player:GetAttribute("WantedStars") or 0, Sight.rider(player)
		if flat[player] and (player:GetAttribute("InWorkshop") or player:GetAttribute("InGarage")) then
			flat[player] = nil
			player:SetAttribute("FlatTire", nil)
		end
		local every = RULES.every[stars]
		if not every or not root or player:GetAttribute("PulledOver") then
			nextTrap[player] = nil
		elseif not nextTrap[player] then
			nextTrap[player] = now + RULES.first
		elseif now > nextTrap[player] and CopDriver.tracking(player) and Sight.riding(player) then
			nextTrap[player] = now + (lay(player, root, stars) and every or 1)
		end
	end
end
