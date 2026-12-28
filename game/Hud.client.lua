-- StarterPlayerScripts/Hud (LocalScript): speed, stars, jail countdown, bike panel and criminal profile
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local shared = ReplicatedStorage:WaitForChild("StealthRides")
local Config = require(shared:WaitForChild("PowerModeConfig"))
local Rules = require(shared:WaitForChild("ProfileRules"))
local Smart = require(shared:WaitForChild("SmartConfig"))
local ClueRules = require(shared:WaitForChild("ClueRules"))
local bikeAction = ReplicatedStorage:WaitForChild("BikeAction")
local player = Players.LocalPlayer
local NAVY, RED, WHITE = Color3.fromRGB(15, 23, 42), Color3.fromRGB(170, 25, 35), Color3.new(1, 1, 1)

local gui = Instance.new("ScreenGui")
gui.Name = "Hud"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")

local function box(class, parent, anchor, position, size, textSize)
	local item = Instance.new(class)
	item.AnchorPoint = anchor
	item.Position = position
	item.Size = size
	item.BackgroundColor3 = NAVY
	item.BackgroundTransparency = 0.25
	if class ~= "Frame" then
		item.TextColor3 = WHITE
		item.Font = Enum.Font.GothamBold
		item.TextSize = textSize
		item.Text = ""
	end
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = item
	item.Parent = parent
	return item
end

local TOP, MIDDLE = Vector2.new(0.5, 0), Vector2.new(0.5, 0.5)
local dash = box("TextLabel", gui, Vector2.new(0.5, 1), UDim2.new(0.5, 0, 1, -16), UDim2.fromOffset(440, 44), 18)
local status = box("TextLabel", gui, TOP, UDim2.new(0.5, 0, 0, 12), UDim2.fromOffset(360, 40), 20)
local note = box("TextLabel", gui, TOP, UDim2.new(0.5, 0, 0.19, 0), UDim2.fromOffset(360, 30), 16)
local banner = box("TextLabel", gui, MIDDLE, UDim2.fromScale(0.5, 0.35), UDim2.fromOffset(420, 80), 40)
local clues = box("TextLabel", gui, Vector2.new(0.5, 1), UDim2.new(0.5, 0, 1, -64), UDim2.fromOffset(440, 26), 14)
status.Visible, note.Visible, banner.Visible, clues.Visible = false, false, false, false

local function flash(label, seconds)
	local shown = 0
	return function(text)
		shown += 1
		local mine = shown
		label.Text = text
		label.Visible = true
		task.delay(seconds, function()
			if shown == mine then
				label.Visible = false
			end
		end)
	end
end
ReplicatedStorage:WaitForChild("GameMessage").OnClientEvent:Connect(flash(banner, 2.5))
ReplicatedStorage:WaitForChild("CrimeNote").OnClientEvent:Connect(flash(note, 3))

-- Speech over a townsperson. The server has already filtered it.
ReplicatedStorage:WaitForChild("TownTalk").OnClientEvent:Connect(function(body, text)
	if not body then
		return
	end
	local old = body:FindFirstChild("Speech")
	if old then
		old:Destroy()
	end
	local bubble = Instance.new("BillboardGui")
	bubble.Name = "Speech"
	bubble.Size = UDim2.fromOffset(220, 40)
	bubble.StudsOffsetWorldSpace = Vector3.new(0, 5, 0)
	bubble.AlwaysOnTop = true
	local label = box("TextLabel", bubble, MIDDLE, UDim2.fromScale(0.5, 0.5), UDim2.fromScale(1, 1), 16)
	label.TextWrapped = true
	label.Text = text
	bubble.Parent = body
	task.delay(3.5, bubble.Destroy, bubble)
end)

-- Panels
local function panel(title, height)
	local frame = box("Frame", gui, MIDDLE, UDim2.fromScale(0.5, 0.5), UDim2.fromOffset(380, height))
	frame.BackgroundTransparency = 0.05
	frame.Visible = false
	local heading = box("TextLabel", frame, TOP, UDim2.new(0.5, 0, 0, 4), UDim2.new(1, -20, 0, 32), 18)
	heading.BackgroundTransparency = 1
	heading.Text = title
	return frame
end

local profile = panel("CRIMINAL PROFILE", 300)
local photo = Instance.new("ImageLabel")
photo.Position, photo.Size = UDim2.fromOffset(16, 44), UDim2.fromOffset(110, 110)
photo.BackgroundColor3 = Color3.fromRGB(200, 205, 214)
photo.Parent = profile
task.spawn(function()
	local ok, image = pcall(Players.GetUserThumbnailAsync, Players, player.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size150x150)
	if ok then
		photo.Image = image
	end
end)
local function lines(x, y, width, height, size)
	local label = box("TextLabel", profile, Vector2.zero, UDim2.fromOffset(x, y), UDim2.fromOffset(width, height), size)
	label.BackgroundTransparency = 1
	label.TextXAlignment, label.TextYAlignment = Enum.TextXAlignment.Left, Enum.TextYAlignment.Top
	return label
end
local summary = lines(140, 46, 230, 110, 18)
local counters = lines(16, 166, 350, 126, 16)

local bikePanel = panel("BIKE, WORKSHOP & GARAGE", 308)
local function row(order, action)
	local item = box("TextButton", bikePanel, TOP, UDim2.new(0.5, 0, 0, 40 + order * 44), UDim2.new(1, -24, 0, 40), 15)
	item.BackgroundColor3 = Color3.fromRGB(51, 65, 85)
	item.Activated:Connect(function()
		bikeAction:FireServer(action)
	end)
	return item
end
local stampRow, ecuRow, modeRow, scrubRow = row(0, "stamp"), row(1, "ecu"), row(2, "mode"), row(3, "scrub")
local paintRow, outfitRow = row(4, "paint"), row(5, "outfit")

local function toggle(frame, other)
	return function()
		frame.Visible = not frame.Visible
		other.Visible = false
	end
end
local toggleProfile, toggleBike = toggle(profile, bikePanel), toggle(bikePanel, profile)

local function button(text, order, activated)
	local item = box("TextButton", gui, Vector2.new(0, 0.5), UDim2.new(0, 12, 0.5, (order - 2) * 50), UDim2.fromOffset(130, 44), 16)
	item.Text = text
	item.Activated:Connect(activated)
end
button("Reset bike", 0, function()
	ReplicatedStorage.ResetBike:FireServer()
end)
button("Profile (P)", 1, toggleProfile)
button("Bike (B)", 2, toggleBike)
if RunService:IsStudio() then
	for i, test in { { "Test chase", "testChase" }, { "Test: next tier", "testTier" }, { "Test: +$50,000", "testCash" } } do
		button(test[1], i + 2, function()
			bikeAction:FireServer(test[2])
		end)
	end
end
UserInputService.InputBegan:Connect(function(input, used)
	if used then
		return
	elseif input.KeyCode == Enum.KeyCode.P then
		toggleProfile()
	elseif input.KeyCode == Enum.KeyCode.B then
		toggleBike()
	end
end)

-- Radar: what is around you, with the way you face at the top
local radar = box("Frame", gui, Vector2.new(1, 0.5), UDim2.new(1, -12, 0.42, 0), UDim2.fromOffset(120, 120))
radar.UICorner.CornerRadius = UDim.new(1, 0)
radar.ClipsDescendants = true
local dots, KINDS = {}, {
	Cops = { Color3.fromRGB(255, 70, 70), 9 }, Patrols = { Color3.fromRGB(90, 150, 255), 8 }, Traps = { Color3.fromRGB(255, 255, 255), 9 },
	Breaker = { Color3.fromRGB(255, 160, 40), 8 }, Badge = { Color3.fromRGB(255, 220, 70), 10 }, Camera = { Color3.fromRGB(190, 120, 255), 6 },
}
local function dot(index, x, y, kind)
	local item = dots[index]
	if not item then
		item = Instance.new("Frame")
		item.AnchorPoint, item.BorderSizePixel = MIDDLE, 0
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(1, 0)
		corner.Parent = item
		item.Parent = radar
		dots[index] = item
	end
	item.Position, item.Size = UDim2.fromScale(0.5 + x / 2, 0.5 + y / 2), UDim2.fromOffset(kind[2], kind[2])
	item.BackgroundColor3, item.Visible = kind[1], true
end
local function drawRadar(root)
	local count, look = 0, root.CFrame.LookVector
	local ahead = Vector3.new(look.X, 0, look.Z).Unit
	local right = Vector3.new(-ahead.Z, 0, ahead.X)
	for _, folder in { "Street", "Patrols", "Traps", "Cops" } do
		for _, model in workspace:FindFirstChild(folder) and workspace[folder]:GetChildren() or {} do
			local kind = KINDS[folder] or KINDS[model.Name]
			local position = model:GetAttribute("At") or model:GetAttribute("Gap") or model.PrimaryPart and model.PrimaryPart.Position
			if kind and position and model.Name ~= "Rider" and (folder ~= "Street" or model:GetAttribute("Ready")) then -- "Rider" is undercover
				local offset = position - root.Position
				local x, y = offset:Dot(right) / Smart.RADAR, -offset:Dot(ahead) / Smart.RADAR
				if x * x + y * y < 0.9 then
					count += 1
					dot(count, x, y, kind)
				end
			end
		end
	end
	count += 1
	dot(count, 0, 0, { WHITE, 6 })
	for i = count + 1, #dots do
		dots[i].Visible = false
	end
end

local function number(name)
	return player:GetAttribute(name) or 0
end

local STAMPS = { real = "Real", forged = "Forged", none = "None" }

local function drawPanels()
	local points = number("CriminalPoints")
	summary.Text = string.format("%s\n%s\nTier %d\n%d of %d points\nStreet cred %d", player.DisplayName,
		player:GetAttribute("ProfileLabel") or "", number("ProfileTier"), points, Config.MAX_POINTS, number("StreetCred"))
	counters.Text = string.format("Wheelies in sight: %d\nReckless speed: %d\nStamp violations: %d\nForgery caught: %d\nEscapes: %d\nBusts: %d",
		number("WheeliesInSight"), number("RecklessSpeedEvents"), number("StampViolations"), number("ForgeryCaught"),
		number("PursuitsEscaped"), number("Busts"))
	local mode = Config.MODES[number("BikeMode")] or Config.MODES[0]
	stampRow.Text = "Compliance stamp: " .. (STAMPS[player:GetAttribute("BikeStamp")] or "None")
	ecuRow.Text = "Limiter (ECU): " .. (player:GetAttribute("BikeECU") and "Fitted" or "Not fitted")
	modeRow.Text = string.format("Power mode: %s, %d mph", mode.name, mode.mph)
	paintRow.Text = string.format("Repaint bike: %s, $%d", player:GetAttribute("BikeColor") or "", Smart.PAINT_PRICE)
	outfitRow.Text = string.format("Change outfit: %s, $%d", player:GetAttribute("Outfit") or "Plain", Smart.OUTFIT_PRICE)
	local after, price = Rules.scrub(points)
	scrubRow.Text = after and string.format("Pay $%d: record drops to %d points", price, after) or "Police record: clean"
end

RunService.Heartbeat:Connect(function()
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local velocity = root and root.AssemblyLinearVelocity or Vector3.zero
	local battery = player:GetAttribute("Battery") or 100
	dash.Text = string.format("%d mph   Battery %d%%%s   $%d   %s", Rules.mph(Vector3.new(velocity.X, 0, velocity.Z).Magnitude),
		battery, (player:GetAttribute("Charging") and " +" or "") .. (player:GetAttribute("FlatTire") and "   FLAT TIRE" or ""), number("Cash"), player:GetAttribute("ProfileLabel") or "")
	dash.TextColor3 = battery < 20 and Color3.fromRGB(255, 120, 120) or WHITE

	radar.Visible = root ~= nil and player:GetAttribute("JailSeconds") == nil
	if radar.Visible then
		drawRadar(root)
	end
	local stars, jail = number("WantedStars"), player:GetAttribute("JailSeconds")
	status.Visible = stars > 0 or jail ~= nil
	if jail then
		status.BackgroundColor3 = NAVY
		status.Text = string.format("In jail: %d s  (chores cut time)", math.ceil(jail))
	elseif stars > 0 then
		local escape = player:GetAttribute("EscapeIn")
		status.BackgroundColor3 = RED
		status.Text = string.rep("★", stars) .. string.rep("☆", Config.MAX_STARS - stars) .. "  "
			.. (player:GetAttribute("PulledOver") and "Pulled over"
				or player:GetAttribute("SearchZone") and "Cops searching, get away!"
				or escape and "Stay hidden: " .. escape
				or number("BoxedIn") >= 10 and "Boxed in " .. number("BoxedIn") .. "%, shake them off!" or "Cops on you!")
	end
	local heat = player:GetAttribute("HotLeft")
	local known = ClueRules.describe({ color = player:GetAttribute("KnownColor"), outfit = player:GetAttribute("KnownOutfit"),
		way = player:GetAttribute("KnownWay") })
	clues.Visible = not jail and known ~= nil and (stars > 0 or heat ~= nil)
	if clues.Visible then
		clues.Text = known .. (stars == 0 and string.format(". Area hot: %d s", heat) or "")
	end
	if profile.Visible or bikePanel.Visible then
		drawPanels()
	end
end)
