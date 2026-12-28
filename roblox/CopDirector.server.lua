-- ServerScriptService/CopAI/CopDirector (Script): chase scheduler and tactic state machine
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local folder = script.Parent
local Config = require(folder.Config)
local AIClient = require(folder.AIClient)
local Barks = require(folder.Barks)
local Filter = require(folder.Filter)
local Hooks = require(folder.GameHooks)

local radio = ReplicatedStorage:FindFirstChild("CopRadio") or Instance.new("RemoteEvent")
radio.Name = "CopRadio"
radio.Parent = ReplicatedStorage

local chases = {}    -- [player] = chase table; absent means idle
local nextChase = {} -- [player] = time the next chase is due

local function ruleTactic(s)
	if s.distance > 250 then
		return "FALL_BACK"
	elseif s.copsNearby >= 3 and s.suspectSpeed > 80 then
		return "ROADBLOCK"
	elseif s.copsNearby >= 2 and (s.zone == "alley" or s.zone == "plaza") then
		return "FLANK"
	end
	return "PURSUE"
end

local function setTactic(player, chase, tactic)
	if chase.tactic ~= tactic then
		chase.tactic = tactic
		Hooks.applyTactic(player, tactic)
	end
end

local function say(player, chase, text)
	task.spawn(function()
		local safe = Filter(text, player)
		if safe and chases[player] == chase and player.Parent then
			radio:FireClient(player, safe)
		end
	end)
end

local function startChase(player)
	local chase = { ends = os.clock() + Config.ChaseLength, nextCheck = 0, tactic = nil }
	chases[player] = chase
	Hooks.startChase(player)
	setTactic(player, chase, "PURSUE") -- cops move at once, the AI adjusts later
end

local function endChase(player)
	if chases[player] then
		chases[player] = nil
		Hooks.endChase(player)
	end
end

-- Riders close together form a squad and share one call.
local function squads(riders)
	local groups = {}
	for _, player in riders do
		local position = Hooks.position(player)
		local joined = false
		for _, group in groups do
			local other = Hooks.position(group[1])
			if position and other and (position - other).Magnitude <= Config.SquadRadius then
				table.insert(group, player)
				joined = true
				break
			end
		end
		if not joined then
			table.insert(groups, { player })
		end
	end
	return groups
end

local function askTactic(group)
	local leader = group[1]
	local state = Hooks.state(leader)
	if not state then
		return
	end
	local members = {}
	for _, player in group do
		members[player] = chases[player]
	end
	if #group > 1 then
		state.riders = #group
	end
	AIClient.request(#group > 1 and "squad" or "tactic", leader, { state = state }, function(reply)
		for player, chase in members do
			if chases[player] ~= chase then
				continue -- that chase ended while we were waiting
			end
			local own = Hooks.state(player) or state
			local tactic = reply and reply.tactic or ruleTactic(own)
			setTactic(player, chase, tactic)
			say(player, chase, reply and reply.radio or Barks(tactic))
		end
	end)
end

local function addPlayer(player)
	-- random offset spreads first chases across the whole window
	nextChase[player] = os.clock() + math.random() * Config.ChaseEvery
end

Players.PlayerAdded:Connect(addPlayer)
for _, player in Players:GetPlayers() do
	addPlayer(player)
end
Players.PlayerRemoving:Connect(function(player)
	endChase(player)
	nextChase[player] = nil
end)

while true do
	task.wait(0.25)
	local now = os.clock()
	local active = {}
	for player, when in nextChase do
		local chase = chases[player]
		if not chase then
			if (now >= when or Hooks.chaseNow(player)) and Hooks.canChase(player) then
				nextChase[player] = now + Config.ChaseEvery
				startChase(player)
			end
		elseif now >= chase.ends or Hooks.isOver(player) or not Hooks.canChase(player)
			or Hooks.cops(player) > Config.LoseDistance then
			endChase(player)
		else
			table.insert(active, player)
		end
	end
	for _, group in squads(active) do
		local due = false
		for _, player in group do
			due = due or now >= chases[player].nextCheck
		end
		if due then
			for _, player in group do
				chases[player].nextCheck = now + Config.TacticEvery
			end
			askTactic(group)
		end
	end
end
