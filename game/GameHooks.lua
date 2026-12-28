-- ServerScriptService/CopAI/GameHooks (ModuleScript): connects the cop AI to this game
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Settings = require(ReplicatedStorage:WaitForChild("StealthRides"):WaitForChild("PowerModeConfig"))
local ride = ServerScriptService:WaitForChild("StealthRides")
local CopDriver = require(ride:WaitForChild("CopDriver"))
local Sight = require(ride:WaitForChild("Sight"))
local Wanted = require(ride:WaitForChild("Wanted"))
local AIClient = require(script.Parent:WaitForChild("AIClient"))
local Barks = require(script.Parent:WaitForChild("Barks"))
local Filter = require(script.Parent:WaitForChild("Filter"))
local message = ReplicatedStorage:WaitForChild("GameMessage")
local radio = ReplicatedStorage:WaitForChild("CopRadio")

-- A street line from the AI. Speakers and situations are listed in router/lines.json.
local function shout(player, who, situation)
	AIClient.request("bark", player, { text = who .. ":" .. situation }, function(reply)
		local safe = Filter(reply or Barks(situation), player)
		if safe and player.Parent then
			radio:FireClient(player, safe)
		end
	end)
end

local Hooks = {}

function Hooks.position(player)
	local root = Sight.rider(player)
	return root and root.Position
end

function Hooks.canChase(player)
	return Sight.rider(player) ~= nil and not player:GetAttribute("JailSeconds")
end

function Hooks.chaseNow(player)
	return Wanted.stars(player) > 0
end

function Hooks.isOver(player)
	return Wanted.stars(player) == 0
end

-- What the first cop shouts, by the crime that started it. Lines are in router/lines.json.
local OPENING = { Wheelie = "wheelie", Speeding = "sped_past", OverCap = "sped_past", MissingStamp = "no_stamp", ForgedStamp = "forged_stamp",
	Recognised = "most_wanted" }

function Hooks.startChase(player)
	player:SetAttribute("Chased", true)
	CopDriver.start(player)
	if player:GetAttribute("SearchZone") then
		return -- nobody has seen the rider yet
	end
	local known = player:GetAttribute("ProfileTier") == Settings.MAX_TIER and math.random() < 0.5
	shout(player, "cop", known and "most_wanted" or OPENING[player:GetAttribute("LastCrime")] or "chase_start")
end

function Hooks.applyTactic(player, tactic)
	CopDriver.setTactic(player, tactic)
end

-- Also runs if the rider respawns while wanted: there is no reason then, and the chase starts again.
function Hooks.endChase(player)
	CopDriver.stop(player)
	player:SetAttribute("Chased", nil)
	local reason = Wanted.takeReason(player)
	if not player.Parent or not reason then
		return
	end
	if reason == "busted" then
		message:FireClient(player, "BUSTED!")
		shout(player, "cop", "caught")
	elseif reason == "escaped" then
		message:FireClient(player, "YOU GOT AWAY!")
		shout(player, "cop", "escaped")
	elseif reason == "warned" then
		message:FireClient(player, "JUST A WARNING")
	elseif reason == "fined" then
		message:FireClient(player, "FINE PAID")
	else
		message:FireClient(player, "SEARCH OVER")
	end
end

-- The dispatcher sent a cop to look in a place. Fixed words, so no filter is needed.
local lastSearch = setmetatable({}, { __mode = "k" })
CopDriver.onSearch = function(player, kind, habit)
	if os.clock() - (lastSearch[player] or -math.huge) > 5 and player.Parent then
		lastSearch[player] = os.clock()
		radio:FireClient(player, Barks(habit and "habit_" .. kind or "search_" .. kind))
	end
end

function Hooks.cops(player)
	return CopDriver.near(player)
end

-- No state means no callout, for example while the cops are only searching.
function Hooks.state(player)
	local root = Sight.rider(player)
	if not root or not CopDriver.tracking(player) or player:GetAttribute("PulledOver") then
		return nil
	end
	local distance, nearby = CopDriver.near(player)
	return {
		heat = Wanted.stars(player),
		suspectSpeed = math.floor(root.AssemblyLinearVelocity.Magnitude),
		zone = player:GetAttribute("Zone") or "street",
		distance = math.floor(distance),
		copsNearby = nearby,
		battery = math.floor(player:GetAttribute("Battery") or 100),
	}
end

return Hooks
