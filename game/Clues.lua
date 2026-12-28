-- ServerScriptService/StealthRides/Clues (ModuleScript): keeps what police know in player attributes, so the screen can show it
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local shared = ReplicatedStorage:WaitForChild("StealthRides")
local Config = require(shared:WaitForChild("SmartConfig"))
local Rules = require(shared:WaitForChild("ClueRules"))

local Clues = {}
local hot = {} -- [player] = { position, left }
game:GetService("Players").PlayerRemoving:Connect(function(player)
	hot[player] = nil
end)

local function known(player)
	return { color = player:GetAttribute("KnownColor"), outfit = player:GetAttribute("KnownOutfit") }
end
local function now(player)
	return { color = player:GetAttribute("BikeColor"), outfit = player:GetAttribute("Outfit") }
end

-- distance is nil for a witness, who only tells the bike's colour and the way they went.
function Clues.learn(player, velocity, distance)
	player:SetAttribute("KnownColor", player:GetAttribute("BikeColor"))
	if distance and distance <= Config.OUTFIT_READ then
		player:SetAttribute("KnownOutfit", player:GetAttribute("Outfit"))
	end
	local way = velocity and Rules.way(velocity.X, velocity.Z)
	if way then
		player:SetAttribute("KnownWay", way)
	end
end

function Clues.changed(player)
	return Rules.changed(known(player), now(player))
end

function Clues.recognise(player, distance, range)
	return Rules.recognise(known(player), now(player), distance, range)
end

function Clues.forget(player)
	hot[player] = nil
	for _, name in { "KnownColor", "KnownOutfit", "KnownWay", "HotLeft" } do
		player:SetAttribute(name, nil)
	end
end

-- They got away: the place where they were last seen stays hot.
function Clues.heat(player, position, stars)
	hot[player] = { position = position, left = Config.HOT_SECONDS + Config.HOT_PER_STAR * stars }
end

function Clues.cool(player, dt)
	local place = hot[player]
	if place then
		place.left -= dt
		if place.left <= 0 then
			Clues.forget(player)
		else
			player:SetAttribute("HotLeft", math.ceil(place.left))
		end
	end
end

-- Is this position in the rider's hot area?
function Clues.isHot(player, position)
	local place = hot[player]
	return place ~= nil and (position - place.position).Magnitude < Config.HOT_RADIUS
end

return Clues
