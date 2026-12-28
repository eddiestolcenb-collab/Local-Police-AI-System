-- ServerScriptService/StealthRides/Jail (Script): keeps busted players in the yard until their time is up.
-- A player is in jail while their JailSeconds attribute is set.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("StealthRides"):WaitForChild("PowerModeConfig"))
local Markers = require(script.Parent:WaitForChild("Markers"))
local JAIL = Config.JAIL
local place = Markers.jail()
local yard = place and place.yard

local function spot()
	local x, z = yard.Size.X * 0.3, yard.Size.Z * 0.3
	return yard.CFrame * CFrame.new((math.random() * 2 - 1) * x, yard.Size.Y / 2 + 4, (math.random() * 2 - 1) * z)
end

local lastChore = {}
Players.PlayerRemoving:Connect(function(player)
	lastChore[player] = nil
end)
for _, crate in place and place.chores or {} do
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Do chores (-" .. JAIL.chore .. "s)"
	prompt.ObjectText = "Laundry"
	prompt.HoldDuration = 1.5
	prompt.MaxActivationDistance = 9
	prompt.Parent = crate
	prompt.Triggered:Connect(function(player)
		local left = player:GetAttribute("JailSeconds")
		if left and os.clock() - (lastChore[player] or -math.huge) >= JAIL.choreWait then
			lastChore[player] = os.clock()
			player:SetAttribute("JailSeconds", math.max(1, left - JAIL.chore))
		end
	end)
end

while true do
	local dt = task.wait(0.5)
	for _, player in Players:GetPlayers() do
		local left = player:GetAttribute("JailSeconds")
		if not left then
			continue
		end
		if not yard or left - dt <= 0 then
			player:SetAttribute("JailSeconds", nil)
			task.spawn(_G.NCBLCrime.save, player)
			task.spawn(player.LoadCharacter, player) -- free: back at the spawn with a bike
			continue
		end
		player:SetAttribute("JailSeconds", left - dt)
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if root and humanoid and not Markers.inside(yard, root.Position) then
			humanoid.Sit = false
			task.wait() -- let the seat let go
			if character.Parent and root.Parent then
				character:PivotTo(spot())
				root.AssemblyLinearVelocity = Vector3.zero
			end
		end
	end
end
