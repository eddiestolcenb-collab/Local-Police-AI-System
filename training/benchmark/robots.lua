local RS, SSS, Run, Phys = game:GetService("ReplicatedStorage"), game:GetService("ServerScriptService"), game:GetService("RunService"), game:GetService("PhysicsService")
local ARM, MINUTES, RIDERS, DEBUG = "--ARM--", 4.5, 14, false
local F, shared, ride = require(RS.FakePlayers), RS.StealthRides, SSS.StealthRides
local Sight, Markers, Factory = require(ride.Sight), require(ride.Markers), require(ride.BikeFactory)
local Config = require(shared.PowerModeConfig)
local STUDS = 0.44704 * 3.5
for i = 1, RIDERS do for _, k in { "B", "K" } do Phys:RegisterCollisionGroup(k .. i) end end
for i = 1, RIDERS do for j = 1, RIDERS do Phys:CollisionGroupSetCollidable("K" .. i, "K" .. j, false) Phys:CollisionGroupSetCollidable("B" .. i, "B" .. j, false)
	Phys:CollisionGroupSetCollidable("B" .. i, "K" .. j, i == j) end Phys:CollisionGroupSetCollidable("Bikes", "B" .. i, false) Phys:CollisionGroupSetCollidable("Cops", "K" .. i, false) end
local bots = {}
local Police = require(shared.PoliceConfig) local SLOW = Police.BOX_SLOW or 0
-- R: random search, D: dispatcher, X: dispatcher and the rider changes clothes once hidden
local KINDS = --KINDS--
local function kind(p) local b = bots[p] return KINDS[b and b.idx % #KINDS + 1 or 1] end
_G.smart = function(p) return kind(p) == "R" and { 0, 0, 0, 0 } or nil end
function Sight.rider(p) local b = bots[p] if b and b.bike then return b.root, { SeatPart = b.bike.Seat, Health = 100 } end end
function Sight.riding(p) local b = bots[p] if not b or not b.bike then return nil end
	local v = b.chassis.AssemblyLinearVelocity local flat = Vector3.new(v.X, 0, v.Z)
	return { root = b.root, chassis = b.chassis, velocity = flat, mph = flat.Magnitude / STUDS, pitch = 0 } end
local Driver = require(ride.CopDriver)
local look = Driver.look
Driver.look = function(position, range, only) local b = bots[only] if b and b.blind then return nil end return look(position, range, only) end
local Wanted = require(ride.Wanted) local crime = _G.NCBLCrime
local Smart = shared:FindFirstChild("SmartConfig") and require(shared.SmartConfig)
local cops = Sight.folders.Cops
local rng = Random.new(20261228)
local function flat(v) return Vector3.new(v.X, 0, v.Z) end

-- the road map: junctions and their neighbours
local nodes = {}
for _, n in Markers.list("RoadNodes") do table.insert(nodes, { p = flat(n.Position), near = {} }) end
for _, a in nodes do for _, way in { Vector3.xAxis, -Vector3.xAxis, Vector3.zAxis, -Vector3.zAxis } do local best, bd = nil, 140
	for _, b in nodes do local d = b.p - a.p if b ~= a and d.Magnitude < bd and d.Unit:Dot(way) > 0.99 then best, bd = b, d.Magnitude end end
	if best then table.insert(a.near, best) end end end
local hides = {} -- { center, entrances }
for _, z in Markers.list("Zones") do if z:GetAttribute("Zone") == "alley" then local along = z.Size.X < z.Size.Z and Vector3.zAxis or Vector3.xAxis
	table.insert(hides, { c = flat(z.Position), e = { flat(z.Position) + along * 60, flat(z.Position) - along * 60 } }) end end
local function closest(p) local b, d = nil, 1e9 for _, n in nodes do local x = (n.p - p).Magnitude if x < d then b, d = n, x end end return b end

local function threat(b, at) -- away from the closest cop the rider can see
	local best, bd = nil, 170
	for _, m in cops:GetChildren() do if m:GetAttribute("For") == b.p.UserId and m.PrimaryPart then local q = m.PrimaryPart.Position local d = (q - b.root.Position).Magnitude
		if d < bd and Sight.sees(q + Vector3.new(0, 3, 0), b.root.Position) then best, bd = q, d end end end
	return best and flat(at - best).Unit or nil, bd
end
local function choose(b, node, from) -- next junction
	local away = threat(b, node.p) local options, sum = {}, 0
	for _, n in node.near do local way = (n.p - node.p).Unit local w = n == from and 0.03 or 1
		if from then local ahead = (node.p - from.p).Unit local side = ahead:Cross(way).Y w *= math.abs(side) < 0.5 and b.straight or side > 0 and b.left or 1 end
		if away then w *= math.exp(1.8 * way:Dot(away)) end
		sum += w table.insert(options, { n, w }) end
	local v = rng:NextNumber() * sum for _, o in options do v -= o[2] if v <= 0 then return o[1] end end return options[#options][1]
end
local function begin(b)
	local p = b.p b.count += 1
	b.idx = b.count + p.UserId * 5 b.stars = (b.idx // #KINDS) % 4 + 1
	b.top = ({ 38, 48, 60 })[(b.idx // (4 * #KINDS)) % 3 + 1] b.mode = b.top == 38 and 1 or b.top == 48 and 2 or 3
	if b.bike then b.bike:Destroy() end
	local a = nodes[rng:NextInteger(1, #nodes)] local n = a.near[rng:NextInteger(1, #a.near)]
	local at, way = a.p:Lerp(n.p, 0.4), (n.p - a.p).Unit
	b.yaw = math.atan2(-way.X, -way.Z) b.bike = Factory.bike(at, b.yaw, Color3.new(1, 0, 0), false) b.chassis = b.bike.PrimaryPart b.chassis.CollisionGroup = "B" .. p.UserId
	b.bike:SetAttribute("Owner", p.UserId)
	local root = Instance.new("Part") root.Size, root.Transparency, root.CanCollide, root.CanQuery, root.CanTouch, root.Massless = Vector3.one, 1, false, false, false, true
	root.CFrame = b.chassis.CFrame * CFrame.new(0, 3.2, 0) local w = Instance.new("WeldConstraint") w.Part0, w.Part1, w.Parent = b.chassis, root, root root.Parent = b.bike b.root = root
	b.bike.Parent = Sight.folders.Bikes b.chassis:SetNetworkOwner(nil)
	b.dodge, b.traps, b.flats, b.wasFlat = {}, b.traps or 0, b.flats or 0, nil b.speed, b.queue, b.from, b.to, b.after = 0, { n.p }, a, n, choose(b, n, a) b.hiding, b.parked, b.stuck, b.wasLost, b.lost, b.found, b.changed = nil, false, 0, false, 0, 0, false
	for _, k in { "JailSeconds", "SearchZone", "EscapeIn", "HotLeft", "KnownColor", "KnownOutfit", "KnownWay", "SpawnSafe", "CopGrace" } do p:SetAttribute(k, nil) end
	if shared:FindFirstChild("SmartConfig") then require(ride.Clues).forget(p) p:SetAttribute("BikeColor", "Green") p:SetAttribute("Outfit", "Plain") end
	p:SetAttribute("BikeStamp", "real") p:SetAttribute("BikeECU", false) p:SetAttribute("BikeMode", b.mode) p:SetAttribute("Zone", "street") crime.testPoints(p, --POINTS--)
	b.busts, b.started, b.unseen = p:GetAttribute("Busts"), os.clock(), 0
	b.blind, b.lead, b.lostAt, b.trail, b.slip = false, nil, nil, {}, --SLIP--
	b.on = Wanted.start(p, b.stars)
end
local tally, frames, worst, errors = {}, 0, 0, 0
local function done(b, result)
	b.on = false
	print(string.format("CHASE %s %s %d %s %.1f %d %d %d %d", ARM, kind(b.p), b.stars, result, os.clock() - (b.lostAt or b.lead or b.started), b.lost, b.found, b.top, b.changed and 1 or 0))
	b.next = os.clock() + 1.2
end
local function think(b, dt)
	local p, pos = b.p, flat(b.chassis.Position) local lost = p:GetAttribute("EscapeIn") ~= nil
	if lost and not b.wasLost then b.lost += 1 b.hideAt = os.clock() + rng:NextNumber(0.5, 3) b.willHide = rng:NextNumber() < b.hides
	elseif not lost and b.wasLost then b.found += 1 b.willHide = false if b.parked then b.parked = false end end
	b.wasLost = lost
	b.unseen = lost and b.unseen + dt or 0
	if kind(p) == "X" and lost and b.unseen > 2 and not b.changed then b.changed = true -- repaints and changes clothes, as if a workshop were right there
		p:SetAttribute("BikeColor", "Blue") p:SetAttribute("Outfit", "Black") end
	if b.parked then return Vector3.zero, 0 end
	while b.queue[1] and (b.queue[1] - pos).Magnitude < (#b.queue == 1 and b.hiding and 5 or 9) do table.remove(b.queue, 1)
		if #b.queue == 0 then
			if b.hiding then b.parked = lost b.from, b.to = nil, closest(b.hiding.e[rng:NextInteger(1, 2)]) table.insert(b.queue, b.hiding.e[1]) b.hiding = nil b.to = closest(b.queue[1]) table.insert(b.queue, b.to.p) if b.parked then return Vector3.zero, 0 end
			else local old = b.to
				if lost and b.willHide and os.clock() > b.hideAt then local best, bd = nil, 70
					for _, h in hides do for _, e in h.e do local d = (e - old.p).Magnitude if d < bd then best, bd = { h, e }, d end end end
					if best then b.hiding = best[1] b.queue = { best[2], best[1].c } b.willHide = false end end
				if #b.queue == 0 then local n = b.after or choose(b, old, b.from) if not table.find(old.near, n) then n = choose(b, old, b.from) end b.from, b.to = old, n b.after = choose(b, n, old) b.queue = { n.p } end end
		end end
	local goal = b.queue[1]
	for _, trap in Sight.folders.Traps:GetChildren() do -- steers for the gap 7 times in 10
		if trap:GetAttribute("Gap") then
			if b.dodge[trap] == nil then b.dodge[trap] = rng:NextNumber() < 0.7 if trap:GetAttribute("For") == p.UserId then b.traps += 1 end end
			local gap = flat(trap:GetAttribute("Gap")) local ahead = gap - pos
			if b.dodge[trap] and ahead.Magnitude < 90 and ahead.Magnitude > 6 and ahead.Unit:Dot((goal - pos).Unit) > 0.6 then goal = gap end
		end
	end
	if p:GetAttribute("FlatTire") and not b.wasFlat then b.flats += 1 end b.wasFlat = p:GetAttribute("FlatTire")
	local away = goal - pos local top = b.top * STUDS * (p:GetAttribute("FlatTire") and 0.7 or 1) * (1 - SLOW * (p:GetAttribute("BoxedIn") or 0) / 100)
	local after = b.queue[2] or (not b.hiding and b.after and b.after.p) local corner = not after or (after - goal).Unit:Dot(away.Unit) < 0.8
	if corner then top = math.min(top, math.sqrt(38 * 38 + 2 * 80 * math.max(0, away.Magnitude - 14))) end
	return away, top
end
Run.Heartbeat:Connect(function(dt)
	frames += 1 worst = math.max(worst, dt)
	for p, b in bots do
		if b.on then
			if p:GetAttribute("Busts") > b.busts or p:GetAttribute("JailSeconds") then done(b, "caught")
			elseif (p:GetAttribute("WantedStars") or 0) == 0 then done(b, "escaped")
			elseif b.slip and b.lostAt and Driver.tracking(p) then done(b, "found") p:SetAttribute("WantedStars", 0)
			elseif b.slip and b.lead and not b.lostAt and os.clock() - b.lead > 20 then done(b, "keptup") p:SetAttribute("WantedStars", 0)
			elseif os.clock() - b.started > 90 then done(b, "timeout") p:SetAttribute("WantedStars", 0)
			else
				p:SetAttribute("Zone", Markers.zone(b.root.Position))
				local trail, here = b.trail, flat(b.root.Position)
				if #trail == 0 or (here - trail[#trail]).Magnitude > 5 then table.insert(trail, here) end
				if b.slip and not b.lead and #trail > 30 and Driver.tracking(p) and Driver.near(p) < 70 then -- a 90 stud lead, once per chase
					b.lead, b.blind = os.clock(), true local back = 0
					for _, m in cops:GetChildren() do if m:GetAttribute("For") == p.UserId and (flat(m.PrimaryPart.Position) - here).Magnitude < 90 then
						local spot = trail[math.max(1, #trail - 18 - back)] back += 2 m:PivotTo(CFrame.new(spot.X, m.PrimaryPart.Position.Y, spot.Z) * m.PrimaryPart.CFrame.Rotation) end end
				end
				if b.blind and os.clock() - b.lead > 2 and (look(b.root.Position, 120, p) == nil or os.clock() - b.lead > 8) then
					b.blind = false if os.clock() - b.lead > 8 then done(b, "neverhid") p:SetAttribute("WantedStars", 0) continue end b.lostAt = os.clock() end
				local away, want = think(b, dt)
				b.speed += math.clamp(want - b.speed, -90 * dt, 42 * dt)
				if away.Magnitude > 0.5 then local turn = (math.atan2(-away.X, -away.Z) - b.yaw + math.pi) % (2 * math.pi) - math.pi
					local rate = 2.8 - 1.5 * math.clamp(b.speed / 94, 0, 1) b.yaw += math.clamp(turn, -rate * dt, rate * dt) if math.abs(turn) > 1 then b.speed = math.min(b.speed, 38) end end
				local f = Vector3.new(-math.sin(b.yaw), 0, -math.cos(b.yaw)) b.chassis.Drive.PlaneVelocity = Vector2.new(f.X, f.Z) * b.speed b.chassis.Balance.CFrame = CFrame.Angles(0, b.yaw, 0)
				b.stuck = not b.parked and flat(b.chassis.AssemblyLinearVelocity).Magnitude < 5 and b.speed > 15 and b.stuck + dt or 0
				if b.stuck > 0.8 then b.stuck, b.speed, b.hiding = 0, 0, nil b.to = closest(flat(b.chassis.Position)) b.from = nil b.queue = { b.to.p } b.unstick = (b.unstick or 0) + 1 end
			end
		elseif os.clock() > b.next then if os.clock() < _G.benchEnd then begin(b) end end
	end
end)
game:GetService("ScriptContext").Error:Connect(function(m) errors += 1 if errors < 6 then print("BENCHERROR", m) end end)
task.wait(2)
_G.benchEnd = os.clock() + MINUTES * 60
for i = 1, RIDERS do local p = F.new(i) bots[p] = { p = p, count = 0, after = nil, next = os.clock() + 1 + i * 0.3, straight = rng:NextNumber(0.6, 2), left = rng:NextNumber(0.4, 2.2), hides = ({ 0.9, 0.6, 0.3 })[i % 3 + 1] } end
local t0 = os.clock()
if DEBUG then task.spawn(function() while true do task.wait(2) for i = 1, 4 do local p = F.list[i] local b = bots[p] if b.on then
	local near, close = require(ride.CopDriver).near(p) local v = flat(b.chassis.AssemblyLinearVelocity).Magnitude
	print("DBG", i, "stars", b.stars, "at", math.floor(b.root.Position.X), math.floor(b.root.Position.Y * 10) / 10, math.floor(b.root.Position.Z), "v", math.floor(v), "want", math.floor(b.speed), "gap", math.floor(near), "track", require(ride.CopDriver).tracking(p), "escape", p:GetAttribute("EscapeIn"), "parked", b.parked, "chased", p:GetAttribute("Chased"), "lost", b.lost, b.found) end end end end) end
while true do task.wait(30) local stuck = 0 for _, b in bots do stuck += b.unstick or 0 end
	print("BENCH", ARM, "minutes", math.floor((os.clock() - t0) / 6) / 10, "fps", math.floor(frames / 30), "worst ms", math.floor(worst * 1000), "cops", #cops:GetChildren(), "unstuck", stuck, "errors", errors, "traps and flats", (function() local t, f = 0, 0 for _, b in bots do t += b.traps or 0 f += b.flats or 0 end return t .. "/" .. f end)()) frames, worst = 0, 0
	local busy = false for _, b in bots do busy = busy or b.on end
	if os.clock() > _G.benchEnd and not busy then print("BENCHDONE", ARM) break end end
