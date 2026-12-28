-- ServerScriptService/StealthRides/TrafficStop (Script): being caught with few stars starts a talk with the cop.
-- Tapped answers need no AI. Typed ones go to Roblox's own text AI, which sorts the answer and writes a reply.
-- StopRules decides the outcome. Nothing said here is saved between visits.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local TextService = game:GetService("TextService")

local shared = ReplicatedStorage:WaitForChild("StealthRides")
local Config = require(shared:WaitForChild("PowerModeConfig"))
local Smart = require(shared:WaitForChild("SmartConfig"))
local Rules = require(shared:WaitForChild("StopRules"))
local CopDriver = require(script.Parent:WaitForChild("CopDriver"))
local Sight = require(script.Parent:WaitForChild("Sight"))
local Wanted = require(script.Parent:WaitForChild("Wanted"))
local Filter = require(ServerScriptService:WaitForChild("CopAI"):WaitForChild("Filter"))
local remote = ReplicatedStorage:WaitForChild("TrafficStop")

local SAY = {
	hello = { "Bike off. Do you know why I stopped you?", "Hold it there, rider. What's the hurry?" },
	more = { "I'm not convinced. Try again.", "That's it? Tell me more." },
	warned = { "Alright. Just a warning this time.", "I'll let you go. Ride safe." },
	fined = { "I have to write you a ticket for that.", "That will cost you. Slow down next time." },
	busted = { "That's enough. You're coming with me.", "Wrong answer. Hands off the bars." },
}
local function line(key)
	return SAY[key][math.random(#SAY[key])]
end

local stops, memories, fled = {}, {}, {} -- [player] = the stop going on, what they said this visit, rode off this chase

local generator
if Smart.TALK_AI then
	local ok, made = pcall(Instance.new, "TextGenerator")
	if ok then
		generator = made
		generator.SystemPrompt = Rules.SYSTEM
		generator.Temperature = 0.7
		generator.Parent = script
	end
end
local calls, minute, pausedUntil = 0, 0, 0

local function aiReady()
	return generator ~= nil and os.clock() > pausedUntil
end

-- Returns the AI's label and the cop's reply, or nil if it did not answer in time.
local function ask(player, stop, words)
	local now = os.clock()
	if now - minute > 60 then
		calls, minute = 0, now
	end
	if not aiReady() or calls >= Smart.TALK_PER_MINUTE then
		return nil
	end
	calls += 1
	local answer, done = nil, false
	local prompt = Rules.prompt(stop.reason, player:GetAttribute("BikeStamp") or "none", words)
	task.spawn(function()
		local ok, response = pcall(generator.GenerateTextAsync, generator, { UserPrompt = prompt, MaxTokens = 50 })
		if ok and response then
			local label, reply = Rules.parse(response.GeneratedText)
			answer = label and { label = label, reply = reply }
		elseif not ok then
			warn("Traffic stop AI: " .. tostring(response))
			pausedUntil = os.clock() + 20 -- usually too many requests
		end
		done = true
	end)
	while not done and os.clock() - now < Smart.TALK_WAIT do
		task.wait(0.1)
	end
	if not answer then
		return nil
	end
	return answer.label, answer.reply and Filter(answer.reply, player) or nil
end

local function freeze(stop, frozen)
	for _, part in stop.parts do
		if part.Parent then
			part.Anchored = frozen
		end
	end
end

local function finish(player, stop, outcome, words)
	if stops[player] ~= stop then
		return
	end
	stops[player] = nil
	remote:FireClient(player, { over = true, line = words })
	freeze(stop, false)
	player:SetAttribute("PulledOver", nil)
	CopDriver.hold(player, false)
	if outcome == "fled" then
		fled[player] = true
		Wanted.rideOff(player)
	elseif outcome then
		if outcome == "fined" then
			player:SetAttribute("Cash", math.max(0, player:GetAttribute("Cash") - stop.fine))
		end
		if outcome ~= "busted" then
			player:SetAttribute("CopGrace", true)
			task.delay(Smart.GRACE, player.SetAttribute, player, "CopGrace", nil)
		end
		Wanted.settle(player, outcome)
	end
end

local function show(player, stop, words)
	stop.turn += 1
	stop.waiting, stop.ends = true, os.clock() + Smart.STOP_SECONDS
	remote:FireClient(player, { line = words, fine = stop.fine, ai = aiReady(), seconds = Smart.STOP_SECONDS })
end

local function answered(player, stop, tone, truth, reply, choice)
	if stops[player] ~= stop then
		return
	end
	local memory = memories[player]
	stop.patience = Rules.listen(stop.patience, tone, truth, memory, choice ~= nil and choice == stop.last)
	stop.last = choice
	if truth == "excuse" then
		memory.excuses += 1
	end
	local outcome = Rules.verdict(stop.patience, stop.turn, player:GetAttribute("Cash"), stop.fine)
	if outcome then
		remote:FireClient(player, { line = (reply and reply .. " " or "") .. line(outcome), closing = true })
		task.wait(2.5) -- time to read it
		finish(player, stop, outcome)
	else
		show(player, stop, reply or line("more"))
	end
end

Wanted.stopper = function(player)
	local stars, tier = Wanted.stars(player), player:GetAttribute("ProfileTier") or 0
	local root = Sight.rider(player)
	if stops[player] then
		return true
	elseif not root or not Rules.allowed(stars, tier, Config.MAX_TIER, fled[player]) then
		return false
	end
	local memory = memories[player] or { stops = 0, excuses = 0 }
	memories[player] = memory
	local rule = Config.CRIMES[player:GetAttribute("LastCrime")]
	local stop = { turn = 0, stars = stars, reason = rule and rule.label or "Riding away from the police", fine = Rules.fine(stars, tier),
		patience = Rules.patience(stars, tier, memory), root = root, parts = { root } }
	memory.stops += 1
	local ride = Sight.riding(player)
	if ride then
		table.insert(stop.parts, ride.chassis)
	end
	stops[player] = stop
	player:SetAttribute("PulledOver", true)
	CopDriver.hold(player, true)
	freeze(stop, true)
	show(player, stop, line("hello"))
	return true
end

remote.OnServerEvent:Connect(function(player, choice, words)
	local stop = stops[player]
	if not stop or not stop.waiting or type(choice) ~= "string" then
		return
	end
	if choice == "go" then
		stop.waiting = false
		finish(player, stop, "fled")
		return
	elseif choice == "say" then
		if type(words) ~= "string" or not utf8.len(words) or #words > Smart.TEXT_LENGTH * 4 or not string.find(words, "%w") or not aiReady() then
			return
		end
		stop.waiting = false
		remote:FireClient(player, { thinking = true })
		local ok, clean = pcall(function() -- Roblox's chat filter first; the AI only ever sees filtered text
			return TextService:FilterStringAsync(string.sub(words, 1, Smart.TEXT_LENGTH), player.UserId):GetNonChatStringForBroadcastAsync()
		end)
		clean = ok and clean or ""
		local label, reply = ask(player, stop, clean)
		local tone, truth = Rules.judge(clean, label)
		answered(player, stop, tone, truth, reply)
		return
	end
	for _, option in Rules.OPTIONS do
		if option.id == choice then
			stop.waiting = false
			answered(player, stop, option.tone, option.truth, nil, choice)
			return
		end
	end
end)

Players.PlayerRemoving:Connect(function(player)
	stops[player], memories[player], fled[player] = nil, nil, nil
end)

while true do
	task.wait(0.25)
	for player, stop in stops do
		if Sight.rider(player) ~= stop.root then -- reset or died
			finish(player, stop, nil)
		elseif stop.waiting and os.clock() > stop.ends then
			stop.waiting = false
			stop.turn = Smart.STOP_TURNS -- silence ends it
			task.spawn(answered, player, stop, "neutral", "nonsense")
		end
	end
	for player in fled do
		if Wanted.stars(player) == 0 then
			fled[player] = nil
		end
	end
end
