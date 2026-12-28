-- ServerScriptService/StealthRides/CriminalProfileServer (Script): every player's police record.
-- Everything is kept in player attributes, which clients can read but not change.
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local shared = ReplicatedStorage:WaitForChild("StealthRides")
local Config = require(shared:WaitForChild("PowerModeConfig"))
local Rules = require(shared:WaitForChild("ProfileRules"))
local Sight = require(script.Parent:WaitForChild("Sight"))
local crimeNote = ReplicatedStorage:WaitForChild("CrimeNote")

local starter = Config.STARTER_BIKE
-- Saved values and what a new player starts with. JailSeconds is saved too, but is nil when free.
local SAVED = {
	CriminalPoints = 0, StreetCred = 0, Busts = 0, Cash = Config.CASH.start,
	WheeliesInSight = 0, RecklessSpeedEvents = 0, StampViolations = 0, ForgeryCaught = 0, PursuitsEscaped = 0,
	BikeStamp = starter.stamp, BikeECU = starter.ecu, BikeMode = starter.mode, BikeInfamy = 0,
	BikeColor = "", Outfit = "Plain", Habits = "", -- Habits: what the dispatcher learned, just numbers
}

-- Saving only works once the game is published. Until then a record lasts for one visit.
local hasStore, store = false, nil
if game.PlaceId ~= 0 then
	hasStore, store = pcall(DataStoreService.GetDataStore, DataStoreService, "CriminalProfiles_v1")
end

local states = {} -- [player] = { counted = { [crime] = time }, lastCrime, faded, canSave }
local saving = 0

local function setPoints(player, points)
	points = math.clamp(points, 0, Config.MAX_POINTS)
	local tier = Rules.tier(points)
	player:SetAttribute("CriminalPoints", points)
	player:SetAttribute("ProfileLabel", Config.TIERS[tier].name)
	player:SetAttribute("ProfileTier", tier) -- always last: other scripts listen to this one
end

local function save(player)
	local state = states[player]
	if not state or not state.canSave then
		return
	end
	local record = { JailSeconds = player:GetAttribute("JailSeconds") or 0 }
	for name in SAVED do
		record[name] = player:GetAttribute(name)
	end
	saving += 1
	local ok, problem = pcall(store.SetAsync, store, tostring(player.UserId), record)
	saving -= 1
	if not ok then
		warn("Could not save the record of " .. player.Name .. ": " .. tostring(problem))
	end
end

local function load(player)
	local state = { counted = {}, faded = 0, canSave = false }
	local record = {}
	if hasStore then
		for try = 1, 3 do
			local ok, saved = pcall(store.GetAsync, store, tostring(player.UserId))
			if ok then
				record = type(saved) == "table" and saved or {}
				state.canSave = true -- a record that failed to load is never written over
				break
			end
			warn("Could not load the record of " .. player.Name .. ": " .. tostring(saved))
			task.wait(try)
		end
	end
	if not player.Parent then
		return
	end
	for name, default in SAVED do
		local value = record[name]
		player:SetAttribute(name, type(value) == type(default) and value or default)
	end
	if record.BikeECU == false then -- "false or default" above would lose a saved false
		player:SetAttribute("BikeECU", false)
	end
	if type(record.JailSeconds) == "number" and record.JailSeconds > 0 then
		player:SetAttribute("JailSeconds", record.JailSeconds)
	end
	player:SetAttribute("WantedStars", 0)
	state.lastCrime = os.clock() -- rejoining does not skip the quiet minute
	states[player] = state
	setPoints(player, player:GetAttribute("CriminalPoints"))
	player:SetAttribute("ProfileLoaded", true)
end

local crime = {}

-- Adds a crime and returns the points added. times is 1 to 10, note is optional text for the player.
function crime.report(player, id, times, note)
	local rule, state = Config.CRIMES[id], states[player]
	if not rule then
		warn("Unknown crime: " .. tostring(id))
		return 0
	elseif not state then
		return 0
	end
	local now = os.clock()
	times = math.clamp(math.floor(tonumber(times) or 1), 1, 10)
	state.lastCrime, state.faded = now, 0
	player:SetAttribute("LastCrime", id)
	local points = player:GetAttribute("CriminalPoints")
	local added, jail = Rules.count(id, times, points, state.counted[id], now)
	if not added then
		return 0
	end
	state.counted[id] = now
	if rule.counter then
		player:SetAttribute(rule.counter, player:GetAttribute(rule.counter) + 1)
	end
	if (player:GetAttribute("WantedStars") or 0) > 0 then
		player:SetAttribute("JailOwed", (player:GetAttribute("JailOwed") or 0) + jail)
	end
	player:SetAttribute("BikeInfamy", player:GetAttribute("BikeInfamy") + rule.points * times)
	player:SetAttribute("StreetCred", player:GetAttribute("StreetCred") + rule.points * times)
	setPoints(player, points + added)
	crimeNote:FireClient(player, string.format("%s  +%d", note or rule.label, added))
	return added
end

function crime.get(player)
	return player:GetAttribute("CriminalPoints") or 0, player:GetAttribute("ProfileTier") or 0
end

function crime.quiet(player)
	local state = states[player]
	return state and os.clock() - state.lastCrime or 0
end

function crime.scrubQuote(player)
	return Rules.scrub((crime.get(player)))
end

-- Pays to drop one tier. Returns true, or false and the reason.
function crime.scrub(player)
	local after, price = crime.scrubQuote(player)
	if not states[player] or not after then
		return false, "Your record is already clean"
	elseif (player:GetAttribute("WantedStars") or 0) > 0 then
		return false, "Not while you are wanted"
	elseif player:GetAttribute("JailSeconds") then
		return false, "Not from jail"
	elseif player:GetAttribute("Cash") < price then
		return false, "You need $" .. price
	end
	player:SetAttribute("Cash", player:GetAttribute("Cash") - price)
	setPoints(player, after)
	return true
end

crime.save = save

-- Studio only: jump to a number of points to try each tier.
function crime.testPoints(player, points)
	if RunService:IsStudio() and states[player] then
		setPoints(player, points)
	end
end

_G.NCBLCrime = crime

Players.PlayerAdded:Connect(load)
for _, player in Players:GetPlayers() do
	task.spawn(load, player)
end
Players.PlayerRemoving:Connect(function(player)
	save(player)
	states[player] = nil
end)
game:BindToClose(function()
	for player in states do
		task.spawn(save, player)
	end
	local started = os.clock()
	while saving > 0 and os.clock() - started < 20 do
		task.wait(0.1)
	end
end)

local nextSave = os.clock() + 120
while true do
	local dt = task.wait(0.5)
	for player, state in states do
		local points = player:GetAttribute("CriminalPoints")
		if points <= 0 then
			state.faded = 0
			continue
		end
		local ride = Sight.riding(player)
		local seconds = Rules.fade(crime.quiet(player), player:GetAttribute("WantedStars") or 0,
			ride and Sight.bike(player), ride and ride.mph or 0, player:GetAttribute("InGarage") == true)
		if seconds then
			state.faded += dt / seconds
			if state.faded >= 1 then
				state.faded -= 1
				setPoints(player, points - 1)
			end
		end
	end
	if os.clock() >= nextSave then
		nextSave = os.clock() + 120
		for player in states do
			task.spawn(save, player)
		end
	end
end
