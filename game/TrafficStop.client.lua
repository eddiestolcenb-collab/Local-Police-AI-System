-- StarterPlayerScripts/TrafficStop (LocalScript): the talk with a cop after being pulled over
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local shared = ReplicatedStorage:WaitForChild("StealthRides")
local Smart = require(shared:WaitForChild("SmartConfig"))
local Rules = require(shared:WaitForChild("StopRules"))
local remote = ReplicatedStorage:WaitForChild("TrafficStop")
local NAVY, SLATE, WHITE = Color3.fromRGB(15, 23, 42), Color3.fromRGB(51, 65, 85), Color3.new(1, 1, 1)

local gui = Instance.new("ScreenGui")
gui.Name, gui.ResetOnSpawn, gui.DisplayOrder, gui.Enabled = "TrafficStop", false, 5, false
gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

local function add(class, parent, y, height, size)
	local item = Instance.new(class)
	item.AnchorPoint, item.Position, item.Size = Vector2.new(0.5, 0), UDim2.new(0.5, 0, 0, y), UDim2.new(1, -24, 0, height)
	item.BackgroundColor3 = SLATE
	if class ~= "Frame" then
		item.Font, item.TextSize, item.TextColor3, item.TextWrapped, item.Text = Enum.Font.GothamBold, size, WHITE, true, ""
	end
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = item
	item.Parent = parent
	return item
end

local frame = add("Frame", gui, 0, 316)
frame.AnchorPoint, frame.Position, frame.Size = Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.52), UDim2.new(0.94, 0, 0, 316)
frame.BackgroundColor3, frame.BackgroundTransparency = NAVY, 0.05
local limit = Instance.new("UISizeConstraint")
limit.MaxSize = Vector2.new(460, 316)
limit.Parent = frame

local speech = add("TextLabel", frame, 8, 62, 18)
speech.BackgroundTransparency = 1
local buttons = {}
local function button(y, text, choice)
	local item = add("TextButton", frame, y, 40, 15)
	item.Text = text
	item.Activated:Connect(function()
		remote:FireServer(choice)
	end)
	table.insert(buttons, item)
	return item
end
for i, option in Rules.OPTIONS do
	button(74 + (i - 1) * 44, option.text, option.id)
end
button(206, "Ride off! (+1 star)", "go").BackgroundColor3 = Color3.fromRGB(150, 30, 40)

local input = add("TextBox", frame, 250, 38, 15)
input.PlaceholderText, input.ClearTextOnFocus = "Or say something yourself...", true
input.BackgroundColor3 = Color3.fromRGB(30, 41, 59)
input:GetPropertyChangedSignal("Text"):Connect(function()
	if #input.Text > Smart.TEXT_LENGTH then
		input.Text = string.sub(input.Text, 1, Smart.TEXT_LENGTH)
	end
end)
input.FocusLost:Connect(function(enter)
	if enter and string.find(input.Text, "%w") then
		remote:FireServer("say", input.Text)
		input.Text = ""
	end
end)
local small = add("TextLabel", frame, 290, 20, 12)
small.BackgroundTransparency = 1

local function allow(shown, ai)
	frame.Size = UDim2.new(0.94, 0, 0, shown and 316 or 106)
	small.Position = UDim2.new(0.5, 0, 0, shown and 290 or 78)
	for _, item in buttons do
		item.Visible = shown
	end
	input.Visible = shown and ai
end

local ends, ai, fine = 0, false, 0
remote.OnClientEvent:Connect(function(stop)
	if stop.over then
		gui.Enabled, ends = false, 0
		return
	end
	gui.Enabled = true
	if stop.thinking then
		speech.Text = "..."
		allow(false)
	elseif stop.closing then
		speech.Text, ends = stop.line, 0
		allow(false)
	else
		speech.Text, ends, ai, fine = stop.line, os.clock() + stop.seconds, stop.ai, stop.fine
		allow(true, ai)
	end
end)

while true do
	task.wait(0.2)
	if gui.Enabled then
		small.Text = ends > os.clock() and string.format("%d s to answer. A fine would be $%d.%s", math.ceil(ends - os.clock()), fine,
			ai and " AI writes the cop's replies and can make mistakes." or "") or ai and "AI writes the cop's replies and can make mistakes." or ""
	end
end
