-- ServerScriptService/Riders (Script): gives everyone an e-bike, runs the battery and zones
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local City = require(ReplicatedStorage:WaitForChild("City"))
local BikeFactory = require(script.Parent:WaitForChild("BikeFactory"))
local pads = workspace:WaitForChild("City"):WaitForChild("Chargers")

local DRAIN_PER_STUD = 0.012 -- a full battery lasts about 8,000 studs
local CHARGE_PER_SECOND = 12

local bikes, lastReset = {}, {}
local COLORS = { Color3.fromRGB(0, 200, 140), Color3.fromRGB(255, 140, 0), Color3.fromRGB(230, 60, 90), Color3.fromRGB(90, 160, 255) }

local function giveBike(player, position)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return
	end
	if bikes[player] then
		bikes[player]:Destroy()
	end
	humanoid.Sit = false
	local bike = BikeFactory(position, 0, COLORS[player.UserId % #COLORS + 1], false)
	bikes[player] = bike
	bike.Parent = workspace
	local seat = bike.Seat
	seat:GetPropertyChangedSignal("Occupant"):Connect(function()
		if not seat.Occupant and bike.Parent then -- parked: stay upright where it is
			local _, yaw = bike.PrimaryPart.CFrame:ToOrientation()
			bike.PrimaryPart.Balance.CFrame = CFrame.Angles(0, yaw, 0)
		end
	end)
	task.wait(0.3)
	if bike.Parent and character.Parent and humanoid.Health > 0 then
		character:PivotTo(CFrame.new(position.X, 6, position.Z))
		seat:Sit(humanoid)
	end
end

local function onCharacter(player, character)
	local root = character:WaitForChild("HumanoidRootPart", 10)
	character:WaitForChild("Humanoid", 10)
	task.wait(0.5)
	if root and root.Parent then
		player:SetAttribute("Battery", 100)
		giveBike(player, root.Position)
	end
end

local function onPlayer(player)
	player:SetAttribute("Battery", 100)
	player:SetAttribute("Heat", 1)
	local stats = Instance.new("Folder")
	stats.Name = "leaderstats"
	local escapes = Instance.new("IntValue")
	escapes.Name = "Escapes"
	escapes.Parent = stats
	stats.Parent = player
	player.CharacterAdded:Connect(function(character)
		onCharacter(player, character)
	end)
	if player.Character then
		onCharacter(player, player.Character)
	end
end

Players.PlayerAdded:Connect(onPlayer)
for _, player in Players:GetPlayers() do
	task.spawn(onPlayer, player)
end
Players.PlayerRemoving:Connect(function(player)
	if bikes[player] then
		bikes[player]:Destroy()
	end
	bikes[player], lastReset[player] = nil, nil
end)

ReplicatedStorage:WaitForChild("ResetBike").OnServerEvent:Connect(function(player)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if root and os.clock() - (lastReset[player] or 0) > 5 then
		lastReset[player] = os.clock()
		giveBike(player, City.nearestNode(root.Position))
	end
end)

ReplicatedStorage:WaitForChild("TestChase").OnServerEvent:Connect(function(player)
	if RunService:IsStudio() then
		player:SetAttribute("ForceChase", true)
	end
end)

while true do
	local dt = task.wait(0.5)
	for _, player in Players:GetPlayers() do
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		local bike = bikes[player]
		if root then
			player:SetAttribute("Zone", City.zoneAt(root.Position))
		end
		if root and bike and bike.Parent and bike.PrimaryPart then
			local battery = player:GetAttribute("Battery") or 100
			local position = bike.PrimaryPart.Position
			local charging = false
			for _, pad in pads:GetChildren() do
				if (Vector3.new(pad.Position.X, position.Y, pad.Position.Z) - position).Magnitude < 9 then
					charging = true
				end
			end
			if charging then
				battery += CHARGE_PER_SECOND * dt
			elseif bike.Seat.Occupant then
				battery -= math.min(bike.PrimaryPart.AssemblyLinearVelocity.Magnitude, 120) * dt * DRAIN_PER_STUD
			end
			player:SetAttribute("Battery", math.clamp(battery, 0, 100))
			player:SetAttribute("Charging", charging)
		end
	end
end
