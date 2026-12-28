-- ServerScriptService/StealthRides/Markers (ModuleScript): finds places through parts in Workspace.Markers,
-- so a new map only needs its own markers. README lists them. Anything missing just turns that feature off.
local root = workspace:WaitForChild("Markers", 10)

local Markers = {}
local cache, warned = {}, {}

local function missing(name, feature)
	if not warned[name] then
		warned[name] = true
		warn("No Workspace.Markers." .. name .. ", so this is off: " .. feature)
	end
end

local function folder(name)
	return root and root:FindFirstChild(name)
end

local FEATURES = {
	RoadNodes = "police chases",
	PatrolPoints = "parked patrol cops",
	Roads = "wrong-side riding and highway limits",
	Zones = "sidewalk, alley, plaza and bike lane zones",
	WalkPaths = "townspeople and 911 calls",
	Garages = "losing points in the garage",
	Workshops = "the workshop and paying off your record",
	Chargers = "battery charging",
	Jail = "jail time",
	Breakers = "scaffolds to drop on cops",
	Cameras = "speed cameras",
}

-- Every part in Markers.<name>. Read once, so place markers before the game starts.
function Markers.list(name)
	if not cache[name] then
		local parts = {}
		local holder = folder(name)
		for _, item in holder and holder:GetDescendants() or {} do
			if item:IsA("BasePart") then
				table.insert(parts, item)
			end
		end
		cache[name] = parts
		if #parts == 0 then
			missing(name, FEATURES[name])
		end
	end
	return cache[name]
end

-- Walking loops: { { path = folder, points = { Vector3 } } }, points in name order (1, 2, 3...).
function Markers.walkPaths()
	local paths = {}
	local holder = folder("WalkPaths")
	for _, path in holder and holder:GetChildren() or {} do
		local parts = {}
		for _, part in path:GetChildren() do
			if part:IsA("BasePart") then
				table.insert(parts, part)
			end
		end
		table.sort(parts, function(a, b)
			return (tonumber(a.Name) or 0) < (tonumber(b.Name) or 0)
		end)
		if #parts >= 2 then
			local points = {}
			for _, part in parts do
				table.insert(points, part.Position)
			end
			table.insert(paths, { path = path, points = points })
		end
	end
	if #paths == 0 then
		missing("WalkPaths", FEATURES.WalkPaths)
	end
	return paths
end

-- { yard = Part, chores = { Part } } or nil
function Markers.jail()
	local holder = folder("Jail")
	local yard = holder and holder:FindFirstChild("Yard")
	if not yard then
		missing("Jail", FEATURES.Jail)
		return nil
	end
	local chores = holder:FindFirstChild("Chores")
	return { yard = yard, chores = chores and chores:GetChildren() or {} }
end

-- Is this position on or above the part?
function Markers.inside(part, position)
	local offset = part.CFrame:PointToObjectSpace(position)
	return math.abs(offset.X) <= part.Size.X / 2 and math.abs(offset.Z) <= part.Size.Z / 2
		and offset.Y > -10 and offset.Y < 40
end

function Markers.at(name, position)
	for _, part in Markers.list(name) do
		if Markers.inside(part, position) then
			return true
		end
	end
	return false
end

-- The smallest zone or road here wins. Zone names the AI knows: highway, alley, bike_lane, sidewalk, plaza, street.
function Markers.zone(position)
	local zone, smallest = "street", math.huge
	for _, name in { "Zones", "Roads" } do
		for _, part in Markers.list(name) do
			local area = part.Size.X * part.Size.Z
			if area < smallest and Markers.inside(part, position) then
				zone, smallest = part:GetAttribute("Zone") or "street", area
			end
		end
	end
	return zone
end

-- Riding on the left half of a road. Where roads overlap (junctions) it never counts.
function Markers.wrongSide(position, velocity)
	local road
	for _, part in Markers.list("Roads") do
		if Markers.inside(part, position) then
			if road then
				return false
			end
			road = part
		end
	end
	local heading = Vector3.new(velocity.X, 0, velocity.Z)
	if not road or heading.Magnitude < 8 then
		return false
	end
	local axis = road.Size.X > road.Size.Z and road.CFrame.RightVector or road.CFrame.LookVector
	local along = heading.Unit:Dot(axis)
	if math.abs(along) < 0.9 then
		return false
	end
	local direction = axis * math.sign(along)
	return (position - road.Position):Dot(Vector3.new(-direction.Z, 0, direction.X)) < -2
end

function Markers.nearestNode(position, avoid, avoidRadius)
	local best, bestDistance = nil, math.huge
	for _, node in Markers.list("RoadNodes") do
		local d = (node.Position - position).Magnitude
		if d < bestDistance and not (avoid and (node.Position - avoid).Magnitude < avoidRadius) then
			best, bestDistance = node.Position, d
		end
	end
	return best
end

return Markers
