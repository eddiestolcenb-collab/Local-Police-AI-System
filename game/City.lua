-- ReplicatedStorage/City (ModuleScript): where the roads are. Must match the map in Workspace.City.
local City = {}

City.Lines = { -365, -240, -120, 0, 120, 240, 365 } -- road centre lines, same for X and Z
City.Nodes = {}
for _, x in City.Lines do
	for _, z in City.Lines do
		table.insert(City.Nodes, Vector3.new(x, 0, z))
	end
end

function City.nearestNode(position, avoid, avoidRadius)
	local best, bestDistance = nil, math.huge
	for _, node in City.Nodes do
		local d = (node - Vector3.new(position.X, 0, position.Z)).Magnitude
		local tooClose = avoid and (node - Vector3.new(avoid.X, 0, avoid.Z)).Magnitude < avoidRadius
		if d < bestDistance and not tooClose then
			best, bestDistance = node, d
		end
	end
	return best
end

-- Zone names the AI understands.
function City.zoneAt(position)
	local x, z = position.X, position.Z
	if math.max(math.abs(x), math.abs(z)) >= 345 then
		return "highway"
	end
	if math.abs(x + 60) <= 45 and math.abs(z - 60) <= 45 then
		return "plaza"
	end
	if math.abs(math.abs(x) - 12) <= 2 then
		return "bike_lane"
	end
	for _, line in City.Lines do
		if math.abs(x - line) <= 15 or math.abs(z - line) <= 15 then
			return "street"
		end
	end
	local dx = (x % 120) - 60 -- distance from the middle of the block
	local dz = (z % 120) - 60
	if (math.abs(dx) <= 7 and math.abs(dz) <= 37) or (math.abs(dz) <= 7 and math.abs(dx) <= 37) then
		return "alley"
	end
	return "sidewalk"
end

return City
