--!strict
-- Responsive Retro Amber CRT battery readout (Desktop Top-Right, Mobile Top-Right stacked under Inventory).

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local RetroTheme = require(Shared:WaitForChild("RetroTheme"))
local UpgradeConfig = require(Shared:WaitForChild("UpgradeConfig"))

local PowerHud = {}

local function computeIsTouch(): boolean
	if not UserInputService.TouchEnabled then
		return false
	end
	local cam = workspace.CurrentCamera
	local vp = if cam then cam.ViewportSize else Vector2.new(1280, 720)
	local shortSide = math.min(vp.X, vp.Y)
	return UserInputService.PreferredInput == Enum.PreferredInput.Touch
		or not UserInputService.MouseEnabled
		or shortSide < 520
end

function PowerHud.Init()
	local player = Players.LocalPlayer
	local isTouch = computeIsTouch()
	local C = RetroTheme.Colors

	local gui = Instance.new("ScreenGui")
	gui.Name = "PowerHud"
	gui.DisplayOrder = 5
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.Parent = player:WaitForChild("PlayerGui")

	local panel = Instance.new("Frame")
	panel.Name = "PowerTerminal"
	panel.AnchorPoint = Vector2.new(1, 0)
	panel.Position = UDim2.new(1, -20, 0, 66)
	panel.Size = UDim2.fromOffset(252, 66)
	panel.ZIndex = 4
	panel.Parent = gui

	local panelScale = Instance.new("UIScale")
	panelScale.Parent = panel

	RetroTheme.StylePanel(panel, C.Amber, C.Bg, 0.14)
	RetroTheme.AddCornerTicks(panel, C.Bright, 3)
	RetroTheme.AddScanlines(panel, 8, 0.86)

	local headerLbl = RetroTheme.AddHeaderSlab(panel, "> BATT_SYS // POWER", 22)
	headerLbl.TextSize = 13

	local pctLbl = Instance.new("TextLabel")
	pctLbl.Name = "PowerPercent"
	pctLbl.AnchorPoint = Vector2.new(1, 0)
	pctLbl.Position = UDim2.new(1, -8, 0, 0)
	pctLbl.Size = UDim2.fromOffset(58, 22)
	pctLbl.BackgroundTransparency = 1
	pctLbl.Font = RetroTheme.Fonts.Pixel
	pctLbl.TextSize = 14
	pctLbl.TextXAlignment = Enum.TextXAlignment.Right
	pctLbl.TextColor3 = C.Ink
	pctLbl.Text = "100%"
	pctLbl.ZIndex = 5
	pctLbl.Parent = panel

	local statusLbl = Instance.new("TextLabel")
	statusLbl.Name = "PowerStatusText"
	statusLbl.Position = UDim2.fromOffset(10, 26)
	statusLbl.Size = UDim2.new(1, -20, 0, 18)
	statusLbl.BackgroundTransparency = 1
	statusLbl.Font = RetroTheme.Fonts.Mono
	statusLbl.TextSize = 13
	statusLbl.TextXAlignment = Enum.TextXAlignment.Left
	statusLbl.TextColor3 = C.Bright
	statusLbl.Text = "100/100  |  READY"
	statusLbl.ZIndex = 5
	statusLbl.Parent = panel

	local barTrack = Instance.new("Frame")
	barTrack.Name = "PowerBarTrack"
	barTrack.Position = UDim2.fromOffset(10, 48)
	barTrack.Size = UDim2.new(1, -20, 0, 10)
	barTrack.BackgroundColor3 = C.Track
	barTrack.BorderSizePixel = 0
	barTrack.ZIndex = 4
	barTrack.Parent = panel

	local barStroke = Instance.new("UIStroke")
	barStroke.Color = C.Dim
	barStroke.Thickness = 1
	barStroke.Parent = barTrack

	local barFill = Instance.new("Frame")
	barFill.Name = "PowerBarFill"
	barFill.Size = UDim2.fromScale(1, 1)
	barFill.BackgroundColor3 = C.Amber
	barFill.BorderSizePixel = 0
	barFill.ZIndex = 5
	barFill.Parent = barTrack

	local currentPanelPos = panel.Position
	local refreshFn: (() -> ())? = nil

	local function updateLayout()
		isTouch = computeIsTouch()
		local cam = workspace.CurrentCamera
		local vp = if cam then cam.ViewportSize else Vector2.new(1280, 720)
		local compact = isTouch or vp.X < 920
		local tlInset = GuiService:GetGuiInset()
		local topSafeY = math.max(52, tlInset.Y + 4)

		local hudScaleVal = if compact
			then math.clamp(math.min(vp.X / 900, vp.Y / 430), 0.72, 0.94)
			else math.clamp(math.min(vp.X / 1180, vp.Y / 640), 0.72, 1.0)
		panelScale.Scale = hudScaleVal

		if compact then
			-- Align flush below the compact Top-Right Inventory bar (80px tall at topSafeY)
			panel.Size = UDim2.fromOffset(256, 46)
			headerLbl.Text = "> BATT // PWR"
			statusLbl.Position = UDim2.fromOffset(8, 21)
			statusLbl.Size = UDim2.new(1, -16, 0, 14)
			statusLbl.TextSize = 12
			barTrack.Position = UDim2.fromOffset(8, 36)
			barTrack.Size = UDim2.new(1, -16, 0, 7)
			local invBottomY = math.ceil(topSafeY + 80 * hudScaleVal + 5)
			currentPanelPos = UDim2.new(1, -10, 0, invBottomY)
		else
			panel.Size = UDim2.fromOffset(252, 66)
			headerLbl.Text = "> BATT_SYS // POWER"
			statusLbl.Position = UDim2.fromOffset(10, 26)
			statusLbl.Size = UDim2.new(1, -20, 0, 18)
			statusLbl.TextSize = 13
			barTrack.Position = UDim2.fromOffset(10, 48)
			barTrack.Size = UDim2.new(1, -20, 0, 10)
			currentPanelPos = UDim2.new(1, -20, 0, 66)
		end

		panel:SetAttribute("_GlitchToken", ((panel:GetAttribute("_GlitchToken") :: number?) or 0) + 1)
		panel.BackgroundTransparency = 0.14
		panel.Position = currentPanelPos
		if refreshFn then
			refreshFn()
		end
	end

	local vpConn: RBXScriptConnection? = nil
	local function hookViewport()
		if vpConn then
			vpConn:Disconnect()
			vpConn = nil
		end
		local cam = workspace.CurrentCamera
		if cam then
			vpConn = cam:GetPropertyChangedSignal("ViewportSize"):Connect(updateLayout)
		end
		updateLayout()
	end
	hookViewport()
	workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(hookViewport)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(updateLayout)

	local wasLow = false

	local function refresh()
		local stats = UpgradeConfig.GetPlayerStats(player)
		local maxP = (player:GetAttribute("MaxPower") :: number?) or stats.MaxPower or Config.POWER_MAX
		local curP = (player:GetAttribute("Power") :: number?) or maxP
		local charging = player:GetAttribute("PowerCharging") == true

		local ratio = math.clamp(curP / math.max(1, maxP), 0, 1)
		local pct = math.ceil(ratio * 100)
		local low = (ratio <= 0.30) and not charging

		pctLbl.Text = string.format("%d%%", pct)
		barFill.Size = UDim2.fromScale(ratio, 1)

		local borderStroke = panel:FindFirstChild("RetroBorder") :: UIStroke?
		if charging then
			barFill.BackgroundColor3 = C.Cash
			statusLbl.Text = string.format("%d/%d  |  CHARGING +", math.floor(curP), math.floor(maxP))
			statusLbl.TextColor3 = C.Cash
			pctLbl.TextColor3 = C.Ink
			if borderStroke then
				borderStroke.Color = C.Cash
			end
		elseif low then
			barFill.BackgroundColor3 = C.Alert
			statusLbl.Text = string.format("%d/%d  |  RETURN TO DOCK!", math.floor(curP), math.floor(maxP))
			statusLbl.TextColor3 = C.Alert
			pctLbl.TextColor3 = C.Alert
			if borderStroke then
				borderStroke.Color = C.Alert
			end
			if not wasLow then
				RetroTheme.PlayGlitchPulse(panel, C.Alert)
			end
		else
			barFill.BackgroundColor3 = C.Amber
			statusLbl.Text = string.format("%d/%d  |  READY", math.floor(curP), math.floor(maxP))
			statusLbl.TextColor3 = C.Bright
			pctLbl.TextColor3 = C.Ink
			if borderStroke then
				borderStroke.Color = C.Amber
			end
		end
		wasLow = low
	end
	refreshFn = refresh

	player:GetAttributeChangedSignal("Power"):Connect(refresh)
	player:GetAttributeChangedSignal("MaxPower"):Connect(refresh)
	player:GetAttributeChangedSignal("PowerCharging"):Connect(refresh)
	player:GetAttributeChangedSignal(UpgradeConfig.AttrName("Battery")):Connect(refresh)
	refresh()
	task.spawn(function()
		local t0 = os.clock()
		while os.clock() - t0 < 0.5 do
			local cam = workspace.CurrentCamera
			if cam and cam.ViewportSize.X > 10 then
				break
			end
			task.wait()
		end
		updateLayout()
		RetroTheme.PlayGlitchIn(panel, currentPanelPos, 0.14, C.Amber)
		task.delay(0.35, updateLayout)
	end)
end

return PowerHud
