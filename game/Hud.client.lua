-- StarterPlayerScripts/Hud (LocalScript): speed, battery, heat, chase timer and buttons
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CHASE_LENGTH = 30 -- same as ChaseLength in CopAI/Config
local player = Players.LocalPlayer

local gui = Instance.new("ScreenGui")
gui.Name = "Hud"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")

local function box(class, anchor, position, size, textSize)
	local item = Instance.new(class)
	item.AnchorPoint = anchor
	item.Position = position
	item.Size = size
	item.BackgroundColor3 = Color3.fromRGB(15, 23, 42)
	item.BackgroundTransparency = 0.25
	item.TextColor3 = Color3.new(1, 1, 1)
	item.Font = Enum.Font.GothamBold
	item.TextSize = textSize
	item.Text = ""
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = item
	item.Parent = gui
	return item
end

local dash = box("TextLabel", Vector2.new(0.5, 1), UDim2.new(0.5, 0, 1, -16), UDim2.fromOffset(330, 48), 20)
local chase = box("TextLabel", Vector2.new(0.5, 0), UDim2.new(0.5, 0, 0, 12), UDim2.fromOffset(330, 40), 20)
chase.BackgroundColor3 = Color3.fromRGB(170, 25, 35)
local banner = box("TextLabel", Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.35), UDim2.fromOffset(420, 80), 40)
banner.Visible = false

local function button(text, order, remote)
	local item = box("TextButton", Vector2.new(0, 0.5), UDim2.new(0, 12, 0.5, order * 54), UDim2.fromOffset(130, 46), 16)
	item.Text = text
	item.Activated:Connect(function()
		remote:FireServer()
	end)
end
button("Reset bike", 0, ReplicatedStorage:WaitForChild("ResetBike"))
if RunService:IsStudio() then
	button("Test chase", 1, ReplicatedStorage:WaitForChild("TestChase"))
end

ReplicatedStorage:WaitForChild("GameMessage").OnClientEvent:Connect(function(text)
	banner.Text = text
	banner.Visible = true
	task.wait(2.5)
	banner.Visible = false
end)

local endsAt = 0
player:GetAttributeChangedSignal("Chased"):Connect(function()
	endsAt = os.clock() + CHASE_LENGTH
end)

RunService.Heartbeat:Connect(function()
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local velocity = root and root.AssemblyLinearVelocity.Magnitude or 0
	local battery = player:GetAttribute("Battery") or 100
	dash.Text = string.format("%d mph   Battery %d%%%s   Heat %d", velocity * 0.6, battery,
		player:GetAttribute("Charging") and " +" or "", player:GetAttribute("Heat") or 1)
	dash.TextColor3 = battery < 20 and Color3.fromRGB(255, 120, 120) or Color3.new(1, 1, 1)
	chase.Visible = player:GetAttribute("Chased") == true
	if chase.Visible then
		chase.Text = string.format("Cops on you! Get away: %d", math.max(0, math.ceil(endsAt - os.clock())))
	end
end)
