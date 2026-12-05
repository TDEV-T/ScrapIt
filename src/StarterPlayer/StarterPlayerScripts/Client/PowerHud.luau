--!strict
-- Battery bar at the top of the screen; turns red and warns when low.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))

local PowerHud = {}

function PowerHud.Init()
	local player = Players.LocalPlayer

	local gui = Instance.new("ScreenGui")
	gui.Name = "PowerHud"
	gui.ResetOnSpawn = false
	gui.Parent = player:WaitForChild("PlayerGui")

	local back = Instance.new("Frame")
	back.AnchorPoint = Vector2.new(0.5, 0)
	back.Position = UDim2.new(0.5, 0, 0, 96)
	back.Size = UDim2.new(0.3, 0, 0, 24)
	back.BackgroundColor3 = Color3.fromRGB(14, 18, 14)
	back.Parent = gui

	local fill = Instance.new("Frame")
	fill.BorderSizePixel = 0
	fill.Parent = back

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.Code
	label.TextSize = 18
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0
	label.Parent = back

	local function refresh()
		local ratio = math.clamp(((player:GetAttribute("Power") :: number?) or Config.POWER_MAX) / Config.POWER_MAX, 0, 1)
		local low = ratio <= 0.3
		fill.Size = UDim2.fromScale(ratio, 1)
		fill.BackgroundColor3 = if low then Color3.fromRGB(220, 60, 40) else Color3.fromRGB(60, 190, 90)
		label.Text = string.format("POWER %d%%%s", math.ceil(ratio * 100), if low then " - RETURN TO DOCK!" else "")
	end

	player:GetAttributeChangedSignal("Power"):Connect(refresh)
	refresh()
end

return PowerHud
