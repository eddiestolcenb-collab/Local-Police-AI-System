-- ServerScriptService/StealthRides/Sight (ModuleScript): who is riding, how fast, and what blocks the view
local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Rules = require(ReplicatedStorage:WaitForChild("StealthRides"):WaitForChild("ProfileRules"))

local Sight = {}

for _, group in { "People", "Bikes", "Cops" } do
	if not PhysicsService:IsCollisionGroupRegistered(group) then
		PhysicsService:RegisterCollisionGroup(group)
	end
end
PhysicsService:CollisionGroupSetCollidable("Cops", "Cops", false) -- cops do not jam into each other
for _, group in { "People", "Bikes", "Cops" } do
	PhysicsService:CollisionGroupSetCollidable("People", group, false)
end

-- Bikes, cops and people never block a view or a path; everything else on the map does.
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude
params.IgnoreWater = true
Sight.folders = {}
for _, name in { "Bikes", "Cops", "Patrols", "Townspeople", "Traps", "Street" } do
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = workspace
	Sight.folders[name] = folder
	params:AddToFilter(folder)
end
local markers = workspace:FindFirstChild("Markers")
if markers then
	params:AddToFilter(markers)
end
local function watch(player)
	player.CharacterAdded:Connect(function(character)
		params:AddToFilter(character)
	end)
	if player.Character then
		params:AddToFilter(player.Character)
	end
end
Players.PlayerAdded:Connect(watch)
for _, player in Players:GetPlayers() do
	watch(player)
end

function Sight.sees(from, to)
	return workspace:Raycast(from, to - from, params) == nil
end

-- Room for something this wide to drive straight there. Heights are taken a little above the ground.
function Sight.path(from, to, radius)
	local up = Vector3.new(0, radius + 1.5, 0)
	local direction = to - from
	return direction.Magnitude < 1 or workspace:Spherecast(from + up, radius, direction, params) == nil
end

function Sight.rider(player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if root and humanoid and humanoid.Health > 0 then
		return root, humanoid
	end
	return nil
end

-- { root, chassis, velocity, mph, pitch } while on their own bike, else nil. Measured by the server.
function Sight.riding(player)
	local root, humanoid = Sight.rider(player)
	local seat = humanoid and humanoid.SeatPart
	local bike = seat and seat.Parent
	local chassis = bike and bike:GetAttribute("Owner") == player.UserId and bike.PrimaryPart
	if not chassis then
		return nil
	end
	local v = chassis.AssemblyLinearVelocity
	local velocity = Vector3.new(v.X, 0, v.Z)
	return { root = root, chassis = chassis, velocity = velocity, mph = Rules.mph(velocity.Magnitude),
		pitch = math.deg(math.asin(math.clamp(chassis.CFrame.LookVector.Y, -1, 1))) }
end

-- The bike facts the rules need.
function Sight.bike(player)
	return { class = player:GetAttribute("BikeClass") or "ebike", stamp = player:GetAttribute("BikeStamp") or "none",
		ecu = player:GetAttribute("BikeECU") == true, mode = player:GetAttribute("BikeMode") or 0 }
end

return Sight
