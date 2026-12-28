-- ServerScriptService/StealthRides/BikeFactory (ModuleScript): builds the e-bikes, police cars and helicopters
local BikeFactory = {}

local function piece(model, chassis, name, size, offset, color, material, shape)
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	part.Shape = shape or Enum.PartType.Block
	part.CanCollide, part.CanTouch, part.CanQuery, part.Massless = false, false, false, true
	part.CFrame = chassis.CFrame * CFrame.new(offset)
	local weld = Instance.new("WeldConstraint")
	weld.Part0, weld.Part1, weld.Parent = chassis, part, part
	part.Parent = model
	return part
end

local dark = Color3.fromRGB(30, 32, 38)
local red, blue = Color3.fromRGB(255, 40, 40), Color3.fromRGB(40, 90, 255)
local skin, uniform = Color3.fromRGB(234, 192, 150), Color3.fromRGB(28, 52, 110)

-- position is on the ground. Forward is -Z. The invisible Chassis is the only solid part.
local function start(name, position, yaw, size, group)
	local model = Instance.new("Model")
	model.Name = name
	local chassis = Instance.new("Part")
	chassis.Name = "Chassis"
	chassis.Size = size
	chassis.Transparency = 1
	chassis.RootPriority = 10
	chassis.CollisionGroup = group
	chassis.CustomPhysicalProperties = PhysicalProperties.new(1, 0, 0, 100, 1)
	chassis.CFrame = CFrame.new(position + Vector3.new(0, size.Y / 2 + 0.1, 0)) * CFrame.Angles(0, yaw, 0)
	chassis.Parent = model
	model.PrimaryPart = chassis
	return model, chassis
end

local function addControls(chassis, yaw)
	local attachment = Instance.new("Attachment")
	attachment.Parent = chassis

	local drive = Instance.new("LinearVelocity") -- moves the bike along the ground, gravity still works
	drive.Name = "Drive"
	drive.Attachment0 = attachment
	drive.RelativeTo = Enum.ActuatorRelativeTo.World
	drive.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	drive.PrimaryTangentAxis = Vector3.xAxis
	drive.SecondaryTangentAxis = Vector3.zAxis
	drive.PlaneVelocity = Vector2.zero
	drive.MaxForce = 20000
	drive.Parent = chassis

	local balance = Instance.new("AlignOrientation") -- steers it and keeps it upright
	balance.Name = "Balance"
	balance.Mode = Enum.OrientationAlignmentMode.OneAttachment
	balance.Attachment0 = attachment
	balance.MaxTorque = 1e6
	balance.Responsiveness = 40
	balance.CFrame = CFrame.Angles(0, yaw, 0)
	balance.Parent = chassis
end

function BikeFactory.bike(position, yaw, color, isCop)
	local model, chassis = start(isCop and "CopBike" or "EBike", position, yaw, Vector3.new(1.6, 2.2, 6), isCop and "Cops" or "Bikes")
	local cylinder = Enum.PartType.Cylinder
	piece(model, chassis, "FrontWheel", Vector3.new(0.5, 2.6, 2.6), Vector3.new(0, 0.2, -2.2), dark, nil, cylinder)
	piece(model, chassis, "BackWheel", Vector3.new(0.5, 2.6, 2.6), Vector3.new(0, 0.2, 2.1), dark, nil, cylinder)
	piece(model, chassis, "Frame", Vector3.new(0.5, 0.5, 3.6), Vector3.new(0, 1.1, 0), color, Enum.Material.Metal)
	piece(model, chassis, "Battery", Vector3.new(0.7, 1.1, 1.7), Vector3.new(0, 0.4, 0), dark)
	piece(model, chassis, "Fork", Vector3.new(0.25, 2.4, 0.25), Vector3.new(0, 1.4, -2), color, Enum.Material.Metal)
	piece(model, chassis, "Bars", Vector3.new(2.6, 0.2, 0.2), Vector3.new(0, 2.5, -1.8), dark)
	local lamp = piece(model, chassis, "Lamp", Vector3.new(0.5, 0.4, 0.2), Vector3.new(0, 2.1, -2.2),
		Color3.fromRGB(255, 250, 220), Enum.Material.Neon)
	local light = Instance.new("SpotLight")
	light.Face, light.Range, light.Brightness, light.Angle = Enum.NormalId.Front, 50, 3, 60
	light.Parent = lamp

	if isCop then
		piece(model, chassis, "Saddle", Vector3.new(0.9, 0.3, 1.4), Vector3.new(0, 1.7, 0.9), dark)
		piece(model, chassis, "Body", Vector3.new(1.7, 1.9, 0.9), Vector3.new(0, 2.8, 0.7), uniform)
		piece(model, chassis, "Head", Vector3.new(1.2, 1.2, 1.2), Vector3.new(0, 4.3, 0.6),
			skin, nil, Enum.PartType.Ball)
		piece(model, chassis, "Helmet", Vector3.new(1.4, 0.6, 1.5), Vector3.new(0, 4.8, 0.6), Color3.new(1, 1, 1))
		piece(model, chassis, "ArmL", Vector3.new(0.45, 0.45, 2), Vector3.new(-1, 2.9, -0.7), uniform)
		piece(model, chassis, "ArmR", Vector3.new(0.45, 0.45, 2), Vector3.new(1, 2.9, -0.7), uniform)
		piece(model, chassis, "LegL", Vector3.new(0.5, 1.7, 0.6), Vector3.new(-0.6, 1.1, 0.3), dark)
		piece(model, chassis, "LegR", Vector3.new(0.5, 1.7, 0.6), Vector3.new(0.6, 1.1, 0.3), dark)
		piece(model, chassis, "FlashRed", Vector3.new(0.5, 0.4, 0.4), Vector3.new(-0.4, 2, 2.4), red, Enum.Material.Neon)
		piece(model, chassis, "FlashBlue", Vector3.new(0.5, 0.4, 0.4), Vector3.new(0.4, 2, 2.4), blue, Enum.Material.Neon)
	else
		local seat = Instance.new("VehicleSeat")
		seat.Name = "Seat"
		seat.Size = Vector3.new(1, 0.4, 1.6)
		seat.Color = dark
		seat.HeadsUpDisplay = false
		seat.CanCollide, seat.Massless = false, true
		seat.CFrame = chassis.CFrame * CFrame.new(0, 1.7, 0.9)
		local weld = Instance.new("WeldConstraint")
		weld.Part0, weld.Part1, weld.Parent = chassis, seat, seat
		seat.Parent = model
	end

	addControls(chassis, yaw)
	return model
end

-- Turns a cop bike into a plain-looking rider. Its lights stay hidden until CopDriver shows them.
function BikeFactory.undercover(model)
	local shirt, bike = Color3.fromRGB(150, 70, 60), Color3.fromRGB(70, 120, 90)
	for name, color in { Body = shirt, ArmL = shirt, ArmR = shirt, Helmet = dark, Frame = bike, Fork = bike } do
		model[name].Color = color
	end
	model.FlashRed.Transparency, model.FlashBlue.Transparency = 1, 1
	model.Name = "Rider"
end

-- A new colour for a finished bike.
function BikeFactory.paint(model, color)
	model.Frame.Color, model.Fork.Color = color, color
end

-- A jacket and helmet over the rider's own clothes. No color takes them off.
function BikeFactory.dress(character, color)
	local old = character:FindFirstChild("Disguise")
	if old then
		old:Destroy()
	end
	local torso = character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")
	local head = character:FindFirstChild("Head")
	if not color or not torso or not head then
		return
	end
	local disguise = Instance.new("Model")
	disguise.Name = "Disguise"
	piece(disguise, torso, "Jacket", torso.Size + Vector3.new(0.25, 0.1, 0.25), Vector3.zero, color)
	piece(disguise, head, "Helmet", Vector3.one * (head.Size.Y + 0.6), Vector3.new(0, 0.15, 0), color, nil, Enum.PartType.Ball)
	piece(disguise, head, "Visor", Vector3.new(head.Size.Y * 0.95, 0.4, 0.3), Vector3.new(0, 0.1, -(head.Size.Y + 0.6) / 2 + 0.05), dark)
	disguise.Parent = character
end

-- officers: how many are sitting in it (1 to 4)
function BikeFactory.car(position, yaw, officers)
	local model, chassis = start("PoliceCar", position, yaw, Vector3.new(5.5, 3, 11), "Cops")
	local white = Color3.fromRGB(235, 238, 245)
	piece(model, chassis, "Body", Vector3.new(5.4, 1.8, 11), Vector3.new(0, 0, 0), white)
	piece(model, chassis, "Hood", Vector3.new(5.5, 0.5, 3.2), Vector3.new(0, 0.9, -3.8), uniform)
	piece(model, chassis, "Cabin", Vector3.new(5, 1.8, 5.2), Vector3.new(0, 1.8, 0.8), Color3.fromRGB(150, 190, 220),
		Enum.Material.Glass).Transparency = 0.5
	for i, seat in { Vector3.new(-1.2, 1.7, -0.6), Vector3.new(1.2, 1.7, -0.6), Vector3.new(-1.2, 1.7, 2), Vector3.new(1.2, 1.7, 2) } do
		if i <= officers then
			piece(model, chassis, "Officer", Vector3.new(1.1, 1.1, 1.1), seat, skin, nil, Enum.PartType.Ball)
		end
	end
	for _, x in { -2.5, 2.5 } do
		for _, z in { -3.6, 3.6 } do
			piece(model, chassis, "Wheel", Vector3.new(0.7, 2, 2), Vector3.new(x, -0.5, z), dark, nil, Enum.PartType.Cylinder)
		end
	end
	piece(model, chassis, "FlashRed", Vector3.new(1.6, 0.4, 0.6), Vector3.new(-1, 2.9, 0.6), red, Enum.Material.Neon)
	piece(model, chassis, "FlashBlue", Vector3.new(1.6, 0.4, 0.6), Vector3.new(1, 2.9, 0.6), blue, Enum.Material.Neon)
	addControls(chassis, yaw)
	return model
end

-- Anchored: CopDriver moves it through the air.
function BikeFactory.helicopter(position, yaw)
	local model, chassis = start("PoliceHelicopter", position, yaw, Vector3.new(5, 5, 9), "Cops")
	chassis.Anchored, chassis.CanCollide, chassis.CanTouch = true, false, false
	piece(model, chassis, "Cabin", Vector3.new(5, 5, 8), Vector3.new(0, 0, -1), uniform)
	piece(model, chassis, "Tail", Vector3.new(1, 1, 9), Vector3.new(0, 1, 7), uniform)
	piece(model, chassis, "Rotor", Vector3.new(20, 0.2, 1), Vector3.new(0, 3, 0), dark)
	piece(model, chassis, "FlashRed", Vector3.new(0.8, 0.5, 0.8), Vector3.new(-1.5, -2.7, 0), red, Enum.Material.Neon)
	piece(model, chassis, "FlashBlue", Vector3.new(0.8, 0.5, 0.8), Vector3.new(1.5, -2.7, 0), blue, Enum.Material.Neon)
	local lamp = piece(model, chassis, "Lamp", Vector3.new(1, 0.3, 1), Vector3.new(0, -2.7, -2), Color3.new(1, 1, 1), Enum.Material.Neon)
	local light = Instance.new("SpotLight")
	light.Face, light.Range, light.Brightness, light.Angle = Enum.NormalId.Bottom, 60, 5, 50
	light.Parent = lamp
	return model
end

return BikeFactory
