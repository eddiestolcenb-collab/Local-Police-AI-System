-- ServerScriptService/StealthRides/Riders (Script): gives everyone an e-bike, runs the battery, zones, cash and workshop
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("StealthRides"):WaitForChild("PowerModeConfig"))
local shared = ReplicatedStorage.StealthRides
local Smart = require(shared:WaitForChild("SmartConfig"))
local ClueRules = require(shared:WaitForChild("ClueRules"))
local BikeFactory = require(script.Parent:WaitForChild("BikeFactory"))
local Markers = require(script.Parent:WaitForChild("Markers"))
local Sight = require(script.Parent:WaitForChild("Sight"))
local Wanted = require(script.Parent:WaitForChild("Wanted"))
local crimeNote = ReplicatedStorage:WaitForChild("CrimeNote")
local crime = _G.NCBLCrime -- Wanted waited for it

local DRAIN_PER_STUD = 0.012 -- a full battery lasts about 8,000 studs
local CHARGE_PER_SECOND = 12
local NEXT_STAMP = { real = "forged", forged = "none", none = "real" }

local bikes, lastReset, lastAction, unpaid = {}, {}, {}, {}

local function colorOf(entry)
	return entry and entry[2] and Color3.fromRGB(entry[2], entry[3], entry[4]) or nil
end

local function removeBike(player)
	if bikes[player] then
		bikes[player]:Destroy()
		bikes[player] = nil
	end
end

-- position is on the ground
local function giveBike(player, position)
	local _, humanoid = Sight.rider(player)
	if not humanoid or player:GetAttribute("JailSeconds") then
		return
	end
	local character = player.Character
	humanoid.Sit = false
	removeBike(player)
	local bike = BikeFactory.bike(position, 0, colorOf(ClueRules.find(Smart.BIKE_COLORS, player:GetAttribute("BikeColor"))), false)
	bikes[player] = bike
	bike:SetAttribute("Owner", player.UserId)
	bike:SetAttribute("Infamy", player:GetAttribute("BikeInfamy"))
	bike.Parent = Sight.folders.Bikes
	local seat = bike.Seat
	seat:GetPropertyChangedSignal("Occupant"):Connect(function()
		local occupant = seat.Occupant
		if occupant and occupant.Parent ~= player.Character then
			task.defer(function()
				occupant.Sit = false -- not your bike
			end)
		elseif not occupant and bike.Parent then -- parked: stay upright where it is
			local _, yaw = bike.PrimaryPart.CFrame:ToOrientation()
			bike.PrimaryPart.Balance.CFrame = CFrame.Angles(0, yaw, 0)
		end
	end)
	task.wait(0.3)
	if bike.Parent and character.Parent and humanoid.Health > 0 and not player:GetAttribute("JailSeconds") then
		character:PivotTo(CFrame.new(position + Vector3.new(0, 6, 0)))
		seat:Sit(humanoid)
	end
end

local function onCharacter(player, character)
	local root = character:WaitForChild("HumanoidRootPart", 10)
	character:WaitForChild("Humanoid", 10)
	while player.Parent and not player:GetAttribute("ProfileLoaded") do
		task.wait(0.1)
	end
	task.wait(0.5)
	if root and root.Parent and player.Parent then
		if not ClueRules.find(Smart.BIKE_COLORS, player:GetAttribute("BikeColor")) then -- new here
			player:SetAttribute("BikeColor", Smart.BIKE_COLORS[player.UserId % #Smart.BIKE_COLORS + 1][1])
		end
		BikeFactory.dress(character, colorOf(ClueRules.find(Smart.OUTFITS, player:GetAttribute("Outfit"))))
		player:SetAttribute("Battery", 100)
		player:SetAttribute("SpawnSafe", true) -- no new trouble until they ride off
		giveBike(player, root.Position - Vector3.new(0, 3, 0))
	end
end

-- Copies an attribute to the player list.
local function stat(player, folder, class, name, attribute)
	local value = Instance.new(class)
	value.Name = name
	value.Parent = folder
	local function update()
		value.Value = player:GetAttribute(attribute) or 0
	end
	update()
	player:GetAttributeChangedSignal(attribute):Connect(update)
end

local function onPlayer(player)
	player:SetAttribute("Battery", 100)
	local stats = Instance.new("Folder")
	stats.Name = "leaderstats"
	stat(player, stats, "IntValue", "Tier", "ProfileTier")
	stat(player, stats, "IntValue", "Escapes", "PursuitsEscaped")
	stats.Parent = player
	player:GetAttributeChangedSignal("JailSeconds"):Connect(function()
		if player:GetAttribute("JailSeconds") then
			removeBike(player)
		end
	end)
	player:GetAttributeChangedSignal("BikeInfamy"):Connect(function()
		if bikes[player] then
			bikes[player]:SetAttribute("Infamy", player:GetAttribute("BikeInfamy"))
		end
	end)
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
	removeBike(player)
	lastReset[player], lastAction[player], unpaid[player] = nil, nil, nil
end)

ReplicatedStorage:WaitForChild("ResetBike").OnServerEvent:Connect(function(player)
	local root = Sight.rider(player)
	if root and player:GetAttribute("ProfileLoaded") and not player:GetAttribute("PulledOver") and os.clock() - (lastReset[player] or 0) > 5 then
		lastReset[player] = os.clock()
		giveBike(player, Markers.nearestNode(root.Position) or root.Position - Vector3.new(0, 3, 0))
	end
end)

-- Every button in the bike panel. The client only names the button; all checks are here.
local actions = {}

local function atWorkshop(player)
	if player:GetAttribute("InWorkshop") or RunService:IsStudio() then
		return true
	end
	crimeNote:FireClient(player, "Ride to the workshop first")
	return false
end

local function canRefit(player)
	if Wanted.stars(player) > 0 then
		crimeNote:FireClient(player, "Not while you are wanted")
		return false
	end
	return atWorkshop(player)
end

-- Disguises work while wanted, as long as no cop is looking.
local function canDisguise(player, place, word, price)
	local problem = not player:GetAttribute(place) and not RunService:IsStudio() and "Go to the " .. word .. " first"
		or Wanted.watched(player) and "Not while cops can see you"
		or player:GetAttribute("Cash") < price and "You need $" .. price
	if problem then
		crimeNote:FireClient(player, problem)
		return false
	end
	player:SetAttribute("Cash", player:GetAttribute("Cash") - price)
	return true
end

function actions.paint(player)
	if canDisguise(player, "InWorkshop", "workshop", Smart.PAINT_PRICE) then
		local entry = ClueRules.after(Smart.BIKE_COLORS, player:GetAttribute("BikeColor"))
		player:SetAttribute("BikeColor", entry[1])
		if bikes[player] then
			BikeFactory.paint(bikes[player], colorOf(entry))
		end
	end
end

function actions.outfit(player)
	if player.Character and canDisguise(player, "InGarage", "garage", Smart.OUTFIT_PRICE) then
		local entry = ClueRules.after(Smart.OUTFITS, player:GetAttribute("Outfit"))
		player:SetAttribute("Outfit", entry[1])
		BikeFactory.dress(player.Character, colorOf(entry))
	end
end

function actions.stamp(player)
	if canRefit(player) then
		player:SetAttribute("BikeStamp", NEXT_STAMP[player:GetAttribute("BikeStamp")] or "real")
	end
end

function actions.ecu(player)
	if canRefit(player) then
		local fitted = not player:GetAttribute("BikeECU")
		player:SetAttribute("BikeECU", fitted)
		if fitted then -- the limiter only allows the legal mode
			player:SetAttribute("BikeMode", 0)
		end
	end
end

function actions.mode(player)
	if player:GetAttribute("BikeECU") then
		crimeNote:FireClient(player, "The limiter locks you to Legal")
	else
		player:SetAttribute("BikeMode", (player:GetAttribute("BikeMode") + 1) % (Config.MAX_MODE + 1))
	end
end

function actions.scrub(player)
	if atWorkshop(player) then
		local ok, reason = crime.scrub(player)
		crimeNote:FireClient(player, ok and "Record paid down" or reason)
	end
end

if RunService:IsStudio() then -- test buttons
	function actions.testChase(player)
		local _, tier = crime.get(player)
		Wanted.start(player, Config.TIERS[tier].stars)
	end
	function actions.testCash(player)
		player:SetAttribute("Cash", player:GetAttribute("Cash") + 50000)
	end
	function actions.testTier(player)
		local _, tier = crime.get(player)
		crime.testPoints(player, Config.TIERS[(tier + 1) % (Config.MAX_TIER + 1)].points)
	end
end

ReplicatedStorage:WaitForChild("BikeAction").OnServerEvent:Connect(function(player, name)
	local action = type(name) == "string" and actions[name]
	if action and player:GetAttribute("ProfileLoaded") and not player:GetAttribute("JailSeconds")
		and not player:GetAttribute("PulledOver") and os.clock() - (lastAction[player] or 0) > 0.2 then
		lastAction[player] = os.clock()
		action(player)
	end
end)

local function sign(name, text)
	for _, pad in Markers.list(name) do
		local board = Instance.new("BillboardGui")
		board.Size = UDim2.fromScale(12, 3)
		board.StudsOffsetWorldSpace = Vector3.new(0, 10, 0)
		board.MaxDistance = 250
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundColor3, label.TextColor3 = Color3.fromRGB(15, 23, 42), Color3.new(1, 1, 1)
		label.Font, label.TextScaled, label.Text = Enum.Font.GothamBold, true, text
		label.Parent = board
		board.Parent = pad
	end
end
sign("Garages", "GARAGE")
sign("Workshops", "WORKSHOP")

while true do
	local dt = task.wait(0.5)
	for _, player in Players:GetPlayers() do
		local root = Sight.rider(player)
		if not root or not player:GetAttribute("ProfileLoaded") then
			continue
		end
		player:SetAttribute("Zone", Markers.zone(root.Position))
		player:SetAttribute("InGarage", Markers.at("Garages", root.Position))
		player:SetAttribute("InWorkshop", Markers.at("Workshops", root.Position))
		local ride = Sight.riding(player)
		if ride and ride.mph > Config.FADE.movingMph and player:GetAttribute("SpawnSafe") then
			task.delay(Config.SPAWN_SAFE, player.SetAttribute, player, "SpawnSafe", nil)
		end
		if ride then
			local travelled = math.min(ride.velocity.Magnitude, 120) * dt
			local battery = player:GetAttribute("Battery") or 100
			local charging = Markers.at("Chargers", root.Position)
			battery += charging and CHARGE_PER_SECOND * dt or -travelled * DRAIN_PER_STUD
			player:SetAttribute("Battery", math.clamp(battery, 0, 100))
			player:SetAttribute("Charging", charging)
			unpaid[player] = (unpaid[player] or 0) + travelled / Config.CASH.studsPerDollar
			local dollars = math.floor(unpaid[player])
			if dollars > 0 then
				unpaid[player] -= dollars
				player:SetAttribute("Cash", player:GetAttribute("Cash") + dollars)
			end
		end
	end
end
