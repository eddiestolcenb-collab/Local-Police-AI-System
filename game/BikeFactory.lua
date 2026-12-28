-- ServerScriptService/BikeFactory (ModuleScript): builds the rider's e-bike and the cop bikes
local PhysicsService = game:GetService("PhysicsService")

PhysicsService:RegisterCollisionGroup("Cops")
PhysicsService:CollisionGroupSetCollidable("Cops", "Cops", false) -- cops do not jam into each other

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

-- Forward is -Z. The invisible Chassis is the only solid part.
return function(position, yaw, color, isCop)
	local model = Instance.new("Model")
	model.Name = isCop and "CopBike" or "EBike"

	local chassis = Instance.new("Part")
	chassis.Name = "Chassis"
	chassis.Size = Vector3.new(1.6, 2.2, 6)
	chassis.Transparency = 1
	chassis.RootPriority = 10
	chassis.CustomPhysicalProperties = PhysicalProperties.new(1, 0, 0, 100, 1)
	chassis.CFrame = CFrame.new(position.X, 1.2, position.Z) * CFrame.Angles(0, yaw, 0)
	chassis.Parent = model
	model.PrimaryPart = chassis

	local dark = Color3.fromRGB(30, 32, 38)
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
		chassis.CollisionGroup = "Cops"
		local uniform = Color3.fromRGB(28, 52, 110)
		piece(model, chassis, "Saddle", Vector3.new(0.9, 0.3, 1.4), Vector3.new(0, 1.7, 0.9), dark)
		piece(model, chassis, "Body", Vector3.new(1.7, 1.9, 0.9), Vector3.new(0, 2.8, 0.7), uniform)
		piece(model, chassis, "Head", Vector3.new(1.2, 1.2, 1.2), Vector3.new(0, 4.3, 0.6),
			Color3.fromRGB(234, 192, 150), nil, Enum.PartType.Ball)
		piece(model, chassis, "Helmet", Vector3.new(1.4, 0.6, 1.5), Vector3.new(0, 4.8, 0.6), Color3.new(1, 1, 1))
		piece(model, chassis, "ArmL", Vector3.new(0.45, 0.45, 2), Vector3.new(-1, 2.9, -0.7), uniform)
		piece(model, chassis, "ArmR", Vector3.new(0.45, 0.45, 2), Vector3.new(1, 2.9, -0.7), uniform)
		piece(model, chassis, "LegL", Vector3.new(0.5, 1.7, 0.6), Vector3.new(-0.6, 1.1, 0.3), dark)
		piece(model, chassis, "LegR", Vector3.new(0.5, 1.7, 0.6), Vector3.new(0.6, 1.1, 0.3), dark)
		piece(model, chassis, "FlashRed", Vector3.new(0.5, 0.4, 0.4), Vector3.new(-0.4, 2, 2.4), Color3.fromRGB(255, 40, 40), Enum.Material.Neon)
		piece(model, chassis, "FlashBlue", Vector3.new(0.5, 0.4, 0.4), Vector3.new(0.4, 2, 2.4), Color3.fromRGB(40, 90, 255), Enum.Material.Neon)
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

	return model
end
