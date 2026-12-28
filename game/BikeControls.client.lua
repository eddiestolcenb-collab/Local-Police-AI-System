-- StarterPlayerScripts/BikeControls (LocalScript): turns your keys, stick or touch into bike movement
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local TOP_SPEED = 95
local EMPTY_SPEED = 35 -- pedalling with a flat battery
local ACCELERATION = 42
local BRAKING = 90
local COASTING = 14
local REVERSE = -12

local player = Players.LocalPlayer
local current, yaw, speed, lean = nil, 0, 0, 0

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
			yaw, speed, lean = y, 0, 0
		end
	end
	if not chassis then
		return
	end
	local drive, balance = chassis:FindFirstChild("Drive"), chassis:FindFirstChild("Balance")
	if not drive or not balance then
		return
	end

	local throttle, steer = seat.ThrottleFloat, seat.SteerFloat
	local top = (player:GetAttribute("Battery") or 100) > 0 and TOP_SPEED or EMPTY_SPEED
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
	local turnRate = 2.8 - 1.5 * math.clamp(speed / TOP_SPEED, 0, 1)
	yaw -= steer * turnRate * grip * dt
	lean = towards(lean, -steer * 0.3 * math.clamp(speed / 50, 0, 1), 1.5 * dt)

	forward = Vector3.new(-math.sin(yaw), 0, -math.cos(yaw))
	drive.PlaneVelocity = Vector2.new(forward.X, forward.Z) * speed
	balance.CFrame = CFrame.Angles(0, yaw, 0) * CFrame.Angles(0, 0, lean)
end)
