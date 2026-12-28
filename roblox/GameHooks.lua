-- ServerScriptService/CopAI/GameHooks (ModuleScript)
-- Connect these to YOUR game. Your own Luau does steering, pathfinding and obstacles.
local Hooks = {}

local function root(player)
	return player.Character and player.Character:FindFirstChild("HumanoidRootPart")
end

function Hooks.position(player)
	local part = root(player)
	return part and part.Position
end

function Hooks.canChase(player)
	return root(player) ~= nil -- add safe zones, tutorial, menus here
end

-- Return true to start a chase right now instead of waiting for the timer.
function Hooks.chaseNow(player)
	return false
end

-- Return true to end the chase early, for example when the rider is caught.
function Hooks.isOver(player)
	return false
end

-- Spawn this rider's cops.
function Hooks.startChase(player) end

-- Change how your cop drivers behave: "PURSUE", "FLANK", "ROADBLOCK" or "FALL_BACK".
function Hooks.applyTactic(player, tactic) end

-- Despawn the cops.
function Hooks.endChase(player) end

-- Distance in studs to the closest cop, and how many are nearby.
function Hooks.cops(player)
	return player:GetAttribute("CopDistance") or 100, player:GetAttribute("CopsNearby") or 2
end

function Hooks.state(player)
	local part = root(player)
	if not part then
		return nil
	end
	local distance, nearby = Hooks.cops(player)
	return {
		heat = player:GetAttribute("Heat") or 1,
		suspectSpeed = math.floor(part.AssemblyLinearVelocity.Magnitude),
		zone = player:GetAttribute("Zone") or "street", -- highway, alley, bike_lane, sidewalk, plaza, street
		distance = math.floor(distance),
		copsNearby = nearby,
		battery = player:GetAttribute("Battery") or 100,
	}
end

return Hooks
