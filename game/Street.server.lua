-- ServerScriptService/StealthRides/Street (Script): scaffolds to drop on cops, badge pickups and speed cameras
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local shared = ReplicatedStorage:WaitForChild("StealthRides")
local RULES = require(shared:WaitForChild("SmartConfig")).STREET
local Clues = require(script.Parent:WaitForChild("Clues"))
local CopDriver = require(script.Parent:WaitForChild("CopDriver"))
local Markers = require(script.Parent:WaitForChild("Markers"))
local Sight = require(script.Parent:WaitForChild("Sight"))
local Wanted = require(script.Parent:WaitForChild("Wanted"))
local crimeNote = ReplicatedStorage:WaitForChild("CrimeNote")

local function part(parent, name, size, frame, color, material, shape)
	local item = Instance.new("Part")
	item.Name, item.Size, item.CFrame, item.Color = name, size, frame, color
	item.Material, item.Shape = material or Enum.Material.SmoothPlastic, shape or Enum.PartType.Block
	item.Anchored, item.CanCollide, item.CanTouch, item.CanQuery = true, false, false, false
	item.Parent = parent
	return item
end
local function thing(name, position)
	local model = Instance.new("Model")
	model.Name = name
	model:SetAttribute("At", position)
	model:SetAttribute("Ready", true)
	model.Parent = Sight.folders.Street
	return model
end

-- Scaffolds: an arch over the road. The marker is as wide as the road and faces along it.
local breakers = {}
for _, marker in Markers.list("Breakers") do
	local model, frame, wide = thing("Breaker", marker.Position), marker.CFrame, marker.Size.X
	local steel, wood = Color3.fromRGB(240, 170, 40), Color3.fromRGB(150, 105, 65)
	for _, side in { -1, 1 } do
		for _, z in { -2.5, 2.5 } do
			part(model, "Post", Vector3.new(0.6, 16, 0.6), frame * CFrame.new(side * (wide / 2 + 1), 8, z), steel, Enum.Material.Metal)
		end
	end
	part(model, "Deck", Vector3.new(wide + 3, 0.6, 6), frame * CFrame.new(0, 16, 0), wood, Enum.Material.WoodPlanks)
	local load = {}
	for i = 1, math.floor(wide / 5) do
		local x = -wide / 2 + (i - 0.5) * 5
		table.insert(load, { part = part(model, "Load", Vector3.new(4, 3.5, 4), frame * CFrame.new(x, 18.2, 0), wood, Enum.Material.Wood), x = x })
	end
	table.insert(breakers, { model = model, frame = frame, wide = wide, load = load, ready = 0 })
end

local function drop(breaker, player)
	breaker.ready = os.clock() + RULES.breakerReset
	breaker.model:SetAttribute("Ready", nil)
	local down = TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	for _, load in breaker.load do
		TweenService:Create(load.part, down, { CFrame = breaker.frame * CFrame.new(load.x, 1.8, math.random(-3, 3)) * CFrame.Angles(0, math.random() * 3, 0) }):Play()
	end
	local hit = 0
	task.delay(0.4, function() -- cops who are under it, or ride into it while it lies there
		local ends = os.clock() + RULES.breakerLies
		while os.clock() < ends do
			local more = CopDriver.stun(breaker.frame.Position, breaker.wide / 2 + 4, RULES.stun)
			if hit == 0 and more > 0 and player.Parent then
				crimeNote:FireClient(player, "Scaffold down! Cops stopped")
			end
			hit += more
			task.wait(0.1)
		end
		for _, load in breaker.load do
			load.part.Transparency = 1
		end
	end)
	task.delay(RULES.breakerReset, function()
		for _, load in breaker.load do
			load.part.CFrame, load.part.Transparency = breaker.frame * CFrame.new(load.x, 18.2, 0), 0
		end
		breaker.model:SetAttribute("Ready", true)
	end)
end

-- Badges: hidden in alleys and plazas, never two in one place
local hides, badges = {}, {}
for _, zone in Markers.list("Zones") do
	local kind = zone:GetAttribute("Zone")
	if kind == "alley" or kind == "plaza" then
		table.insert(hides, zone.Position)
	end
end
local function place(badge)
	local taken = {}
	for _, other in badges do
		taken[other.position or 0] = true
	end
	local free = {}
	for _, position in hides do
		if not taken[position] then
			table.insert(free, position)
		end
	end
	badge.position = free[math.random(#free)]
	local at = CFrame.new(badge.position + Vector3.new(0, 3.5, 0))
	badge.model = thing("Badge", badge.position)
	part(badge.model, "Star", Vector3.new(0.5, 3, 3), at, Color3.fromRGB(255, 205, 60), Enum.Material.Neon, Enum.PartType.Cylinder)
	part(badge.model, "Shine", Vector3.new(0.3, 40, 0.3), at * CFrame.new(0, 20, 0), Color3.fromRGB(255, 225, 130), Enum.Material.Neon).Transparency = 0.6
end
for _ = 1, math.min(RULES.badges, #hides - 1) do
	local badge = { ready = 0 }
	table.insert(badges, badge)
	place(badge)
end

local cameras = {}
for _, marker in Markers.list("Cameras") do
	local model, at = thing("Camera", marker.Position), CFrame.new(marker.Position)
	part(model, "Pole", Vector3.new(0.5, 11, 0.5), at * CFrame.new(0, 5.5, 0), Color3.fromRGB(90, 95, 105), Enum.Material.Metal)
	part(model, "Box", Vector3.new(1.6, 1.4, 2), at * CFrame.new(0, 11.4, 0), Color3.fromRGB(245, 210, 60))
	local flash = part(model, "Flash", Vector3.new(1, 0.6, 2.2), at * CFrame.new(0, 11.4, 0), Color3.new(1, 1, 1), Enum.Material.Neon)
	flash.Transparency = 1
	table.insert(cameras, { position = marker.Position, flash = flash, caught = {} })
end
Players.PlayerRemoving:Connect(function(player)
	for _, camera in cameras do
		camera.caught[player] = nil
	end
end)

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

local function snap(camera, player, ride)
	camera.caught[player] = os.clock()
	camera.flash.Transparency = 0
	task.delay(0.15, function()
		camera.flash.Transparency = 1
	end)
	local price = math.min(RULES.cameraFine, player:GetAttribute("Cash") or 0)
	player:SetAttribute("Cash", (player:GetAttribute("Cash") or 0) - price)
	if Wanted.stars(player) > 0 and not Wanted.watched(player) and Clues.changed(player) == 0 then
		Wanted.update(player, true, ride.root.Position, 0, ride.velocity) -- the picture tells the cops where you are
		crimeNote:FireClient(player, "Speed camera! Cops know where you are")
	else
		crimeNote:FireClient(player, string.format("Speed camera: %d mph, -$%d", ride.mph, price))
	end
end

while true do
	task.wait(0.05)
	local now = os.clock()
	for _, badge in badges do
		if not badge.model and now > badge.ready then
			place(badge)
		end
	end
	for _, player in Players:GetPlayers() do
		local ride = Sight.riding(player)
		if not ride or player:GetAttribute("PulledOver") or player:GetAttribute("JailSeconds") then
			continue
		end
		local at, wanted = flat(ride.root.Position), Wanted.stars(player) > 0
		for _, breaker in breakers do
			local offset = breaker.frame:PointToObjectSpace(ride.root.Position)
			if wanted and now > breaker.ready and math.abs(offset.Z) < 5 and math.abs(offset.X) < breaker.wide / 2 + 1 and ride.mph > RULES.breakerMph then
				drop(breaker, player)
			end
		end
		for _, badge in badges do
			if wanted and badge.model and (flat(badge.position) - at).Magnitude < RULES.badgeReach then
				badge.model:Destroy()
				badge.model, badge.ready = nil, now + RULES.badgeReset
				Wanted.drop(player)
				crimeNote:FireClient(player, "Badge! One star gone")
				break
			end
		end
		for _, camera in cameras do
			if ride.mph > RULES.cameraMph and (flat(camera.position) - at).Magnitude < RULES.cameraReach and not player:GetAttribute("SpawnSafe")
				and now - (camera.caught[player] or -math.huge) > RULES.cameraWait then
				snap(camera, player, ride)
			end
		end
	end
end
