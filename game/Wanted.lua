-- ServerScriptService/StealthRides/Wanted (ModuleScript): stars, search zones, escapes and busts
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local shared = ReplicatedStorage:WaitForChild("StealthRides")
local Config = require(shared:WaitForChild("PowerModeConfig"))
local Police = require(shared:WaitForChild("PoliceConfig"))
local Rules = require(shared:WaitForChild("ProfileRules"))
local CopDriver = require(script.Parent:WaitForChild("CopDriver"))
local Clues = require(script.Parent:WaitForChild("Clues"))
local Markers = require(script.Parent:WaitForChild("Markers"))
local Sight = require(script.Parent:WaitForChild("Sight"))
while not _G.NCBLCrime do
	task.wait()
end
local crime = _G.NCBLCrime

local Smart = require(shared:WaitForChild("SmartConfig"))

-- stopper(player) is set by TrafficStop: true if being caught starts a traffic stop instead of an arrest.
local Wanted = { stopper = nil }
local states = {} -- [player] = { hidden, outside, reason }

function Wanted.stars(player)
	return player:GetAttribute("WantedStars") or 0
end

local function begin(player, stars, zone)
	if not player:GetAttribute("ProfileLoaded") or player:GetAttribute("JailSeconds")
		or not Sight.rider(player) or #Markers.list("RoadNodes") == 0 then
		return false
	end
	if Wanted.stars(player) == 0 then
		states[player] = { hidden = -Police.HEAD_START, outside = 0 }
		player:SetAttribute("JailOwed", 0)
		player:SetAttribute("SearchZone", zone)
	elseif not zone then
		player:SetAttribute("SearchZone", nil)
	end
	player:SetAttribute("WantedStars", math.clamp(math.max(stars, Wanted.stars(player)), 1, Config.MAX_STARS))
	return true
end

-- Starts a chase, or raises the stars of the one going on.
function Wanted.start(player, stars)
	return begin(player, stars, nil)
end

-- A 911 call: police look around that spot. Seeing the rider turns it into a chase.
function Wanted.search(player, position)
	if Wanted.stars(player) == 0 and begin(player, Config.BYSTANDER.callStars, position) then
		local ride = Sight.riding(player)
		Clues.learn(player, ride and ride.velocity)
		return true
	end
	return false
end

-- A cop saw them a moment ago, so changing clothes does not help yet.
function Wanted.watched(player)
	local state = states[player]
	return Wanted.stars(player) > 0 and not player:GetAttribute("SearchZone") and state ~= nil and state.hidden < 1.5
end

local function finish(player, reason)
	local stars = Wanted.stars(player)
	local root = Sight.rider(player)
	if reason == "escaped" or reason == "lost" then
		local last = root and CopDriver.gotAway(player, root.Position)
		if last then
			Clues.heat(player, last, stars)
		else
			Clues.forget(player)
		end
	else
		Clues.forget(player)
	end
	states[player] = { reason = reason, hidden = 0, outside = 0 }
	player:SetAttribute("SearchZone", nil)
	player:SetAttribute("EscapeIn", nil)
	player:SetAttribute("WantedStars", 0)
	if reason == "escaped" then
		crime.report(player, "Escaped", stars)
		player:SetAttribute("Cash", player:GetAttribute("Cash") + Config.CASH.escapePerStar * stars)
	elseif reason == "busted" then
		player:SetAttribute("Busts", player:GetAttribute("Busts") + 1)
		if Markers.jail() then
			player:SetAttribute("JailSeconds", Rules.sentence(player:GetAttribute("JailOwed") or 0))
			task.spawn(crime.save, player) -- straight away, so leaving does not skip jail
		else
			task.delay(2, function()
				if player.Parent then
					player:LoadCharacter()
				end
			end)
		end
	end
	player:SetAttribute("JailOwed", nil)
end

-- A traffic stop is over: "warned", "fined" or "busted".
function Wanted.settle(player, reason)
	if Wanted.stars(player) > 0 then
		finish(player, reason)
	end
end

-- One star less. The last one ends the chase.
function Wanted.drop(player)
	local stars = Wanted.stars(player)
	if stars > 1 then
		player:SetAttribute("WantedStars", stars - 1)
	elseif stars == 1 then
		finish(player, "lost")
	end
end

-- They rode off from a traffic stop.
function Wanted.rideOff(player)
	if Wanted.start(player, Wanted.stars(player) + 1) then
		states[player].hidden = -Police.HEAD_START
	end
end

-- How the last chase ended: "escaped", "busted", "warned", "fined", "lost" (a search that found nobody) or nil. Reads it once.
function Wanted.takeReason(player)
	local state = states[player]
	local reason = state and state.reason
	if state then
		state.reason = nil
	end
	return reason
end

-- NCPDComplianceHook calls this with whether any unit can see the rider right now.
function Wanted.update(player, seen, position, dt, velocity)
	local state, stars = states[player], Wanted.stars(player)
	if not state or stars == 0 or player:GetAttribute("PulledOver") then
		return
	end
	if seen then
		state.hidden = 0
		player:SetAttribute("SearchZone", nil)
		player:SetAttribute("EscapeIn", nil)
		CopDriver.sighted(player, position, velocity)
		return
	end
	state.hidden += dt * (1 + Smart.COOL_FASTER * Clues.changed(player)) -- a rider they cannot describe is soon lost
	local zone = player:GetAttribute("SearchZone")
	if zone then
		state.outside = (position - zone).Magnitude > Police.SEARCH_RADIUS and state.outside + dt or 0
		if state.hidden >= Police.SEARCH_SECONDS or state.outside >= Police.SEARCH_LEAVE_SECONDS then
			finish(player, "lost")
		end
		return
	end
	local left = Police.ESCAPE_SECONDS[stars] - state.hidden
	if left <= 0 then
		finish(player, "escaped")
	else
		player:SetAttribute("EscapeIn", state.hidden > 1 and math.ceil(left) or nil)
	end
end

CopDriver.onBust = function(player)
	if Wanted.stars(player) > 0 and not (Wanted.stopper and Wanted.stopper(player)) then
		finish(player, "busted")
	end
end

Players.PlayerRemoving:Connect(function(player)
	states[player] = nil
end)

return Wanted
