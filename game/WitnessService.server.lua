-- ServerScriptService/StealthRides/WitnessService (Script): townspeople who walk around, jump clear and call 911
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage:WaitForChild("StealthRides"):WaitForChild("PowerModeConfig"))
local Markers = require(script.Parent:WaitForChild("Markers"))
local Sight = require(script.Parent:WaitForChild("Sight"))
local Wanted = require(script.Parent:WaitForChild("Wanted"))
local ai = ServerScriptService:WaitForChild("CopAI")
local AIClient = require(ai:WaitForChild("AIClient"))
local Barks = require(ai:WaitForChild("Barks"))
local Filter = require(ai:WaitForChild("Filter"))
local townTalk = ReplicatedStorage:WaitForChild("TownTalk")
local crime = _G.NCBLCrime -- Wanted waited for it
local RULES = Config.BYSTANDER

local WALK = 7
local SHIRTS = { Color3.fromRGB(214, 90, 80), Color3.fromRGB(80, 140, 210), Color3.fromRGB(240, 190, 70), Color3.fromRGB(110, 180, 110) }
local SKIN = { Color3.fromRGB(255, 219, 180), Color3.fromRGB(204, 142, 105), Color3.fromRGB(124, 82, 58) }

local function build(position)
	local model = Instance.new("Model")
	model.Name = "Townsperson"
	local body = Instance.new("Part")
	body.Name = "Body"
	body.Size = Vector3.new(1.6, 5, 1)
	body.Transparency = 1
	body.CollisionGroup = "People"
	body.CustomPhysicalProperties = PhysicalProperties.new(1, 0, 0, 100, 1)
	body.Position = position + Vector3.new(0, 2.7, 0)
	body.Parent = model
	model.PrimaryPart = body
	local function add(size, y, color, shape)
		local part = Instance.new("Part")
		part.Size, part.Color, part.Material = size, color, Enum.Material.SmoothPlastic
		part.Shape = shape or Enum.PartType.Block
		part.CanCollide, part.CanTouch, part.CanQuery, part.Massless = false, false, false, true
		part.CFrame = body.CFrame * CFrame.new(0, y, 0)
		local weld = Instance.new("WeldConstraint")
		weld.Part0, weld.Part1, weld.Parent = body, part, part
		part.Parent = model
	end
	add(Vector3.new(1.4, 2, 0.9), -1.5, Color3.fromRGB(50, 56, 70))
	add(Vector3.new(1.7, 1.9, 1), 0.4, SHIRTS[math.random(#SHIRTS)])
	add(Vector3.new(1.2, 1.2, 1.2), 1.9, SKIN[math.random(#SKIN)], Enum.PartType.Ball)
	local attachment = Instance.new("Attachment")
	attachment.Parent = body
	local walk = Instance.new("LinearVelocity")
	walk.Name = "Walk"
	walk.Attachment0 = attachment
	walk.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	walk.PrimaryTangentAxis, walk.SecondaryTangentAxis = Vector3.xAxis, Vector3.zAxis
	walk.MaxForce = 3000
	walk.Parent = body
	local upright = Instance.new("AlignOrientation")
	upright.Name = "Upright"
	upright.Mode = Enum.OrientationAlignmentMode.OneAttachment
	upright.Attachment0 = attachment
	upright.MaxTorque, upright.Responsiveness = 1e5, 20
	upright.Parent = body
	model.Parent = Sight.folders.Townspeople
	body:SetNetworkOwner(nil)
	return body
end

local people = {}
for _, path in Markers.walkPaths() do
	path.annoyed = {} -- [player] = { [person] = time }
	for i = 1, RULES.perPath do
		local at = math.random(#path.points)
		table.insert(people, { body = build(path.points[at]), path = path, at = at, step = i % 2 == 0 and 1 or -1,
			warned = {}, dodge = 0, quiet = 0 })
	end
end
if #people == 0 then
	return
end

-- Fixed words, no AI
local function tell(person, player, text)
	townTalk:FireClient(player, person.body, text)
end

-- A line from the AI, or a canned one. Always filtered.
local function shout(person, player, situation)
	AIClient.request("bark", player, { text = "townsperson:" .. situation }, function(reply)
		local safe = Filter(reply or Barks(situation), player)
		if safe and player.Parent and person.body.Parent then
			tell(person, player, safe)
		end
	end)
end

local function dial(person, player)
	person.dialing, person.dialed = player, os.clock() + RULES.dial
	tell(person, player, "I'm calling 911!")
end

-- One annoying thing seen by one person.
local function strike(person, player, situation)
	local now = os.clock()
	local annoyed = person.path.annoyed
	annoyed[player] = annoyed[player] or {}
	local others = 0
	for other, when in annoyed[player] do
		if now - when > RULES.annoyedSeconds then
			annoyed[player][other] = nil
		elseif other ~= person then
			others += 1
		end
	end
	local warned = person.warned[player]
	local remembers = warned and now - warned < RULES.remember
	if remembers and now - warned < RULES.strikeGap then
		return
	end
	annoyed[player][person] = now
	if remembers or others >= RULES.annoyedPeople then
		dial(person, player)
	else
		person.warned[player] = now
		shout(person, player, situation)
	end
end

local function finishCall(person)
	local player = person.dialing
	person.dialing = nil
	person.warned[player] = nil
	local root = player.Parent and Sight.rider(player)
	if root and not player:GetAttribute("JailSeconds") then
		Wanted.search(player, root.Position)
		crime.report(player, "Call911")
		tell(person, player, "Police? That e-bike rider again!")
	end
end

local wrongSide = {}
Players.PlayerRemoving:Connect(function(player)
	wrongSide[player] = nil
	for _, person in people do
		person.warned[player] = nil
		person.path.annoyed[player] = nil
	end
end)

-- What a bystander would complain about, as an AI situation, or nil.
local function offence(player, ride, dt)
	wrongSide[player] = Markers.wrongSide(ride.root.Position, ride.velocity) and (wrongSide[player] or 0) + dt or 0
	if ride.pitch > RULES.wheelieDegrees then
		return "wheelie"
	elseif wrongSide[player] >= RULES.wrongSideSeconds then
		return "wrong_side"
	elseif ride.mph >= RULES.mph then
		return "sped_past"
	elseif Sight.bike(player).stamp == "none" then
		return player:GetAttribute("ProfileTier") == Config.MAX_TIER and "most_wanted" or "illegal_bike"
	end
	return nil
end

while true do
	local dt = task.wait(0.1)
	local riders = {}
	for _, player in Players:GetPlayers() do
		local ride = Sight.riding(player)
		if ride and not player:GetAttribute("JailSeconds") and not player:GetAttribute("SpawnSafe")
			and not player:GetAttribute("PulledOver") then
			ride.player, ride.offence = player, offence(player, ride, dt)
			table.insert(riders, ride)
		end
	end
	for _, person in people do
		local body = person.body
		if not body.Parent then
			continue
		end
		person.dodge -= dt
		person.quiet -= dt
		if person.dialing and os.clock() >= person.dialed then
			finishCall(person)
		end
		for _, ride in riders do
			local offset = body.Position - ride.root.Position
			local flat = Vector3.new(offset.X, 0, offset.Z)
			if flat.Magnitude > RULES.sight then
				continue
			end
			if ride.velocity.Magnitude > 30 and person.dodge <= 0 then
				local along = ride.velocity.Unit
				local ahead = flat:Dot(along)
				local side = flat - along * ahead
				if ahead > -4 and ahead < 8 + ride.velocity.Magnitude * 0.25 and side.Magnitude < 5 then
					person.dodge = 0.7
					local away = side.Magnitude > 0.1 and side.Unit or Vector3.new(-along.Z, 0, along.X)
					body.Walk.PlaneVelocity = Vector2.new(away.X, away.Z) * 22
					body.AssemblyLinearVelocity += Vector3.new(0, 26, 0)
					if person.quiet <= 0 and not person.dialing then
						person.quiet = 8
						shout(person, ride.player, ride.player:GetAttribute("Zone") == "sidewalk" and "sidewalk" or "near_miss")
					end
				end
			end
			if ride.offence and not person.dialing and Sight.sees(body.Position + Vector3.new(0, 1.5, 0), ride.root.Position) then
				strike(person, ride.player, ride.offence)
			end
		end
		if person.dodge <= 0 then
			local goal = person.path.points[person.at]
			local toward = Vector3.new(goal.X - body.Position.X, 0, goal.Z - body.Position.Z)
			if person.dialing then
				body.Walk.PlaneVelocity = Vector2.zero
			elseif toward.Magnitude < 2 then
				person.at = (person.at - 1 + person.step) % #person.path.points + 1
			else
				local way = toward.Unit
				body.Walk.PlaneVelocity = Vector2.new(way.X, way.Z) * WALK
				body.Upright.CFrame = CFrame.lookAt(Vector3.zero, way)
			end
		end
	end
end
