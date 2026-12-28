-- StarterPlayer/StarterPlayerScripts/CopRadio (LocalScript): shows the callout
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local gui = Instance.new("ScreenGui")
gui.Name = "CopRadio"
gui.ResetOnSpawn = false
gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

local label = Instance.new("TextLabel")
label.AnchorPoint = Vector2.new(0.5, 0)
label.Position = UDim2.fromScale(0.5, 0.12)
label.Size = UDim2.fromScale(0.6, 0.06)
label.BackgroundTransparency = 0.3
label.BackgroundColor3 = Color3.fromRGB(15, 23, 42)
label.TextColor3 = Color3.new(1, 1, 1)
label.TextScaled = true
label.Visible = false
label.Parent = gui

local shown = 0
ReplicatedStorage:WaitForChild("CopRadio").OnClientEvent:Connect(function(text)
	shown += 1
	local mine = shown
	label.Text = "📻 " .. text
	label.Visible = true
	task.delay(3, function()
		if shown == mine then
			label.Visible = false
		end
	end)
end)
