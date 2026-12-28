-- ServerScriptService/CopAI/GameHooks (ModuleScript): connects the cop AI to this game
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local CopDriver = require(ServerScriptService:WaitForChild("CopDriver"))
local message = ReplicatedStorage:WaitForChild("GameMessage")

local Hooks = {}

function Hooks.position(player)
	local root = CopDriver.rider(player)
	return root and root.Position
end

function Hooks.canChase(player)
	return CopDriver.rider(player) ~= nil
end

function Hooks.chaseNow(player)
	return player:GetAttribute("ForceChase") == true
end

function Hooks.isOver(player)
	return player:GetAttribute("Busted") == true
end

function Hooks.startChase(player)
	player:SetAttribute("ForceChase", nil)
	player:SetAttribute("Busted", nil)
	player:SetAttribute("Chased", true)
	CopDriver.start(player)
end

function Hooks.applyTactic(player, tactic)
	player:SetAttribute("Tactic", tactic)
	CopDriver.setTactic(player, tactic)
end

function Hooks.endChase(player)
	CopDriver.stop(player)
	local busted = Hooks.isOver(player)
	player:SetAttribute("Busted", nil)
	player:SetAttribute("Chased", nil)
	player:SetAttribute("Tactic", nil)
	if not player.Parent or not CopDriver.rider(player) then
		return
	end
	if busted then
		player:SetAttribute("Heat", 1)
		message:FireClient(player, "BUSTED!")
		task.delay(2, function()
			if player.Parent then
				player:LoadCharacter()
			end
		end)
	else
		player:SetAttribute("Heat", math.min(5, (player:GetAttribute("Heat") or 1) + 1))
		player.leaderstats.Escapes.Value += 1
		message:FireClient(player, "YOU GOT AWAY!")
	end
end

function Hooks.cops(player)
	return CopDriver.near(player)
end

function Hooks.state(player)
	local root = CopDriver.rider(player)
	if not root then
		return nil
	end
	local distance, nearby = CopDriver.near(player)
	return {
		heat = player:GetAttribute("Heat") or 1,
		suspectSpeed = math.floor(root.AssemblyLinearVelocity.Magnitude),
		zone = player:GetAttribute("Zone") or "street",
		distance = math.floor(distance),
		copsNearby = nearby,
		battery = math.floor(player:GetAttribute("Battery") or 100),
	}
end

return Hooks
