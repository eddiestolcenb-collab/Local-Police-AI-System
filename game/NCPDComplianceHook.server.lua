-- ServerScriptService/StealthRides/NCPDComplianceHook (Script): every cop who can see a rider checks the bike
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local shared = ReplicatedStorage:WaitForChild("StealthRides")
local Config = require(shared:WaitForChild("PowerModeConfig"))
local Police = require(shared:WaitForChild("PoliceConfig"))
local Rules = require(shared:WaitForChild("ProfileRules"))
local CopDriver = require(script.Parent:WaitForChild("CopDriver"))
local Sight = require(script.Parent:WaitForChild("Sight"))
local Wanted = require(script.Parent:WaitForChild("Wanted"))
local crimeNote = ReplicatedStorage:WaitForChild("CrimeNote")
local crime = _G.NCBLCrime -- Wanted waited for it

CopDriver.placePatrols()
local looking, plateNote = {}, {}
Players.PlayerRemoving:Connect(function(player)
	looking[player], plateNote[player] = nil, nil
end)

while true do
	local dt = task.wait(0.15)
	for _, player in Players:GetPlayers() do
		local root = Sight.rider(player)
		if not root or not player:GetAttribute("ProfileLoaded") or player:GetAttribute("JailSeconds") then
			looking[player] = 0
			continue
		end
		local _, tier = crime.get(player)
		local distance = CopDriver.look(root.Position, Police.SIGHT * Config.TIERS[tier].notice)
		Wanted.update(player, distance ~= nil, root.Position, dt)

		local ride = distance and not player:GetAttribute("SpawnSafe") and Sight.riding(player)
		local id, stars, plate
		if ride then
			id, stars, plate = Rules.decide(Sight.bike(player), { distance = distance, mph = ride.mph,
				stunt = ride.pitch > Config.WHEELIE_DEGREES, zone = player:GetAttribute("Zone") }, tier)
		end
		if id then
			looking[player] = (looking[player] or 0) + dt
			if looking[player] >= Config.TIERS[tier].look then
				looking[player] = 0
				Wanted.start(player, stars)
				crime.report(player, id)
			end
		else
			looking[player] = 0
			if plate and os.clock() - (plateNote[player] or -math.huge) > Police.PLATE_NOTE_EVERY then
				plateNote[player] = os.clock()
				crimeNote:FireClient(player, "Plate check: all legal")
			end
		end
	end
end
