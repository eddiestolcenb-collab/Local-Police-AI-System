-- StarterPlayerScripts/BikeControls (LocalScript): turns your keys, stick or touch into bike movement
-- Q: wheelie. F: pedal hard. Both have buttons on phones.
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local shared = ReplicatedStorage:WaitForChild("StealthRides")
local Config = require(shared:WaitForChild("PowerModeConfig"))
local Police = require(shared:WaitForChild("PoliceConfig"))
local Smart = require(shared:WaitForChild("SmartConfig"))
local Rules = require(shared:WaitForChild("ProfileRules"))
local FASTEST = Rules.studs(Config.MODES[Config.MAX_MODE].mph)
local ACCELERATION = 42
local BRAKING = 90
local COASTING = 14
local REVERSE = -12
local WHEELIE = math.rad(35)

local player = Players.LocalPlayer
local current, yaw, speed, lean, pitch = nil, 0, 0, 0, 0
local held = {}

local function hold(name, state)
	held[name] = state == Enum.UserInputState.Begin
	return Enum.ContextActionResult.Sink
end
ContextActionService:BindAction("Wheelie", hold, true, Enum.KeyCode.Q, Enum.KeyCode.ButtonY)
ContextActionService:BindAction("Pedal", hold, true, Enum.KeyCode.F, Enum.KeyCode.ButtonX)
ContextActionService:SetTitle("Wheelie", "Wheelie")
ContextActionService:SetTitle("Pedal", "Pedal")

local function towards(value, goal, step)
	return value + math.clamp(goal - value, -step, step)
end

RunService.Heartbeat:Connect(function(dt)
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	local seat = humanoid and humanoid.SeatPart
	local chassis = seat and seat:IsA("VehicleSeat") and seat.Parent:FindFirstChild("Chassis")

	if chassis ~= current then
		if current and current.Parent then -- just got off: let the bike stop
			current.Drive.PlaneVelocity = Vector2.zero
		end
		current = chassis
		if chassis then
			local _, y = chassis.CFrame:ToOrientation()
			yaw, speed, lean, pitch = y, 0, 0, 0
		end
	end
	if not chassis then
		return
	end
	local drive, balance = chassis:FindFirstChild("Drive"), chassis:FindFirstChild("Balance")
	if not drive or not balance then
		return
	end

	if player:GetAttribute("PulledOver") then
		speed = 0
		return
	end
	local throttle, steer = seat.ThrottleFloat, seat.SteerFloat
	local mode = Config.MODES[player:GetAttribute("BikeMode") or 0] or Config.MODES[0]
	local mph = (player:GetAttribute("Battery") or 100) > 0 and mode.mph or Config.EMPTY_MPH
	local top = Rules.studs(mph + (held.Pedal and Config.PEDAL_MPH or 0))
		* (player:GetAttribute("FlatTire") and 1 - Smart.TRAPS.flatSlow or 1)
		* (1 - Police.BOX_SLOW * (player:GetAttribute("BoxedIn") or 0) / 100) -- cops beside you push you down
	if throttle > 0.05 then
		speed = towards(speed, top * throttle, (speed > top and COASTING or ACCELERATION) * dt)
	elseif throttle < -0.05 then
		speed = towards(speed, REVERSE, BRAKING * dt)
	else
		speed = towards(speed, 0, COASTING * dt)
	end

	local forward = Vector3.new(-math.sin(yaw), 0, -math.cos(yaw))
	local actual = chassis.AssemblyLinearVelocity:Dot(forward)
	if speed - actual > 25 then -- hit something
		speed = math.max(actual, 0) + 5
	end

	-- quick turning at low speed, wider at high speed
	local grip = math.clamp(math.abs(speed) / 12, 0, 1) * (speed < 0 and -1 or 1)
	local turnRate = 2.8 - 1.5 * math.clamp(speed / FASTEST, 0, 1)
	yaw -= steer * turnRate * grip * dt
	lean = towards(lean, -steer * 0.3 * math.clamp(speed / 50, 0, 1), 1.5 * dt)
	pitch = towards(pitch, (held.Wheelie and speed > 12) and WHEELIE or 0, 2 * dt)

	forward = Vector3.new(-math.sin(yaw), 0, -math.cos(yaw))
	drive.PlaneVelocity = Vector2.new(forward.X, forward.Z) * speed
	balance.CFrame = CFrame.Angles(0, yaw, 0) * CFrame.Angles(pitch, 0, 0) * CFrame.Angles(0, 0, lean)
end)
