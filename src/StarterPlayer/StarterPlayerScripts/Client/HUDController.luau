--!strict

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local RetroTheme = require(Shared:WaitForChild("RetroTheme"))
local UpgradeConfig = require(Shared:WaitForChild("UpgradeConfig"))

local PunchController = require(script.Parent:WaitForChild("PunchController"))
local GrabController = require(script.Parent:WaitForChild("GrabController"))
local SfxPlayer = require(script.Parent:WaitForChild("SfxPlayer"))

local COMPACTOR_STEAM_TEXTURE = "rbxassetid://118454347940956"

local UPGRADE_ICON_MAP: { [UpgradeConfig.UpgradeId]: string } = {
	Power = RetroTheme.Icons.Power,
	ScrapBag = RetroTheme.Icons.Scrap,
	CubeRack = RetroTheme.Icons.Cube,
	Magnet = RetroTheme.Icons.Magnet,
	Turbo = RetroTheme.Icons.Turbo,
	Crusher = RetroTheme.Icons.Compactor,
	BotUnit = RetroTheme.Icons.Compactor,
	BotPower = RetroTheme.Icons.Power,
	BotSpeed = RetroTheme.Icons.Turbo,
}

local localPlayer = Players.LocalPlayer
local HUDController = {}

local compactorStored = 0
local compactorCapacity = Config.COMPACTOR_CAPACITY
local compactorState = "Idle"
local prevCompactorStored = 0
local prevCompactorState = "Idle"

local function spawnCompactorSteamBurst()
	local compactor = workspace:FindFirstChild("Compactor")
	local hopper = if compactor then compactor:FindFirstChild("HopperZone") else nil
	if not hopper or not hopper:IsA("BasePart") then
		return
	end

	local anchor = Instance.new("Part")
	anchor.Name = "CompactorSteamAnchor"
	anchor.Size = Vector3.new(2.6, 0.3, 2.6)
	anchor.Transparency = 1
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.CFrame = hopper.CFrame * CFrame.new(0, 1.1, 0)
	anchor.Parent = workspace

	local steam = Instance.new("ParticleEmitter")
	steam.Texture = COMPACTOR_STEAM_TEXTURE
	steam.Color = ColorSequence.new(Color3.fromRGB(175, 168, 158), Color3.fromRGB(130, 125, 118))
	steam.LightEmission = 0.05
	steam.LightInfluence = 0.9
	steam.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.9),
		NumberSequenceKeypoint.new(0.45, 2.1),
		NumberSequenceKeypoint.new(1, 2.8),
	})
	steam.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(0.6, 0.65),
		NumberSequenceKeypoint.new(1, 1),
	})
	steam.Lifetime = NumberRange.new(0.45, 0.78)
	steam.Speed = NumberRange.new(5, 11)
	steam.SpreadAngle = Vector2.new(55, 55)
	steam.Drag = 4
	steam.Acceleration = Vector3.new(0, 3.5, 0)
	steam.Rotation = NumberRange.new(0, 360)
	steam.RotSpeed = NumberRange.new(-90, 90)
	steam.Enabled = false
	steam.Parent = anchor
	steam:Emit(14)

	task.delay(1.0, function()
		if anchor.Parent then
			anchor:Destroy()
		end
	end)
end

local function makePixelIcon(parent: Instance, imageId: string, sizePx: number, pos: UDim2, zIndex: number): ImageLabel
	local img = Instance.new("ImageLabel")
	img.BackgroundTransparency = 1
	img.Size = UDim2.fromOffset(sizePx, sizePx)
	img.Position = pos
	img.Image = imageId
	img.ResampleMode = Enum.ResamplerMode.Pixelated
	img.ScaleType = Enum.ScaleType.Fit
	img.ZIndex = zIndex
	img.Parent = parent
	return img
end

local gridPlaced = 0
local gridLayer = 1

function HUDController.Init()
	local playerGui = localPlayer:WaitForChild("PlayerGui")
	local isTouch = UserInputService.TouchEnabled and not UserInputService.MouseEnabled
	local C = RetroTheme.Colors

	task.spawn(function()
		pcall(function()
			ContentProvider:PreloadAsync({
				RetroTheme.Icons.Scrap,
				RetroTheme.Icons.Cube,
				RetroTheme.Icons.Compactor,
				RetroTheme.Icons.Cash,
				RetroTheme.Icons.Power,
				RetroTheme.Icons.Magnet,
				RetroTheme.Icons.Turbo,
			})
		end)
	end)

	local gui = Instance.new("ScreenGui")
	gui.Name = "ScrapItHUD"
	gui.DisplayOrder = 10
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.Parent = playerGui

	-- Crisp 8-Bit Pixel Crosshair
	local crosshair = Instance.new("Frame")
	crosshair.Name = "Crosshair"
	crosshair.AnchorPoint = Vector2.new(0.5, 0.5)
	crosshair.Position = UDim2.fromScale(0.5, 0.5)
	crosshair.Size = UDim2.fromOffset(6, 6)
	crosshair.BackgroundColor3 = C.Amber
	crosshair.BorderSizePixel = 0
	crosshair.Parent = gui

	local crosshairStroke = Instance.new("UIStroke")
	crosshairStroke.Thickness = 2
	crosshairStroke.Color = C.Ink
	crosshairStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	crosshairStroke.Parent = crosshair

	-- Pure Pixel HitMarker (4 diagonal 2-step pixel arms, zero rotation)
	local hitMarker = Instance.new("Frame")
	hitMarker.Name = "HitMarker"
	hitMarker.AnchorPoint = Vector2.new(0.5, 0.5)
	hitMarker.Position = UDim2.fromScale(0.5, 0.5)
	hitMarker.Size = UDim2.fromOffset(24, 24)
	hitMarker.BackgroundTransparency = 1
	hitMarker.Visible = false
	hitMarker.Parent = gui

	local hitTicks: { Frame } = {}
	for _, spec in {
		{ x = -5, y = -5 }, { x = -9, y = -9 },
		{ x = 5, y = -5 }, { x = 9, y = -9 },
		{ x = -5, y = 5 }, { x = -9, y = 9 },
		{ x = 5, y = 5 }, { x = 9, y = 9 },
	} do
		local px = Instance.new("Frame")
		px.AnchorPoint = Vector2.new(0.5, 0.5)
		px.Position = UDim2.new(0.5, spec.x, 0.5, spec.y)
		px.Size = UDim2.fromOffset(4, 4)
		px.BackgroundColor3 = C.Bright
		px.BorderSizePixel = 0
		px.Parent = hitMarker

		local s = Instance.new("UIStroke")
		s.Thickness = 1
		s.Color = C.Ink
		s.Parent = px

		table.insert(hitTicks, px)
	end

	local hitMarkerTimer = 0
	Remotes.Get("TrashDamaged").OnClientEvent:Connect(function(_t: unknown, _hp: unknown, _m: unknown, hitPos: unknown)
		local cam = workspace.CurrentCamera
		if cam and typeof(hitPos) == "Vector3" and (cam.CFrame.Position - hitPos).Magnitude <= Config.PUNCH_RANGE + 5 then
			task.delay(0.035, function()
				hitMarkerTimer = 0.13
			end)
		end
	end)

	-- CRT Target / Prompt Readout below crosshair
	local targetFrame = Instance.new("Frame")
	targetFrame.Name = "TargetPrompt"
	targetFrame.AnchorPoint = Vector2.new(0.5, 0)
	targetFrame.Position = UDim2.new(0.5, 0, 0.5, 24)
	targetFrame.Size = UDim2.fromOffset(296, 48)
	targetFrame.Visible = false
	targetFrame.Parent = gui
	RetroTheme.StylePanel(targetFrame, C.Amber, C.Bg, 0.14)
	RetroTheme.AddCornerTicks(targetFrame, C.Bright, 3)
	RetroTheme.AddScanlines(targetFrame, 6, 0.86)

	local targetLabel = Instance.new("TextLabel")
	targetLabel.Size = UDim2.new(1, -16, 0, 22)
	targetLabel.Position = UDim2.fromOffset(8, 4)
	targetLabel.BackgroundTransparency = 1
	targetLabel.Font = RetroTheme.Fonts.Mono
	targetLabel.TextSize = 15
	targetLabel.TextColor3 = C.Bright
	targetLabel.Text = ""
	targetLabel.ZIndex = 4
	targetLabel.Parent = targetFrame

	local hpTrack = Instance.new("Frame")
	hpTrack.Size = UDim2.new(1, -20, 0, 10)
	hpTrack.Position = UDim2.fromOffset(10, 31)
	hpTrack.BackgroundColor3 = C.Track
	hpTrack.BorderSizePixel = 0
	hpTrack.ZIndex = 3
	hpTrack.Parent = targetFrame

	local hpTrackStroke = Instance.new("UIStroke")
	hpTrackStroke.Color = C.Dim
	hpTrackStroke.Thickness = 1
	hpTrackStroke.Parent = hpTrack

	local hpFill = Instance.new("Frame")
	hpFill.Size = UDim2.fromScale(1, 1)
	hpFill.BackgroundColor3 = C.Amber
	hpFill.BorderSizePixel = 0
	hpFill.ZIndex = 4
	hpFill.Parent = hpTrack

	-- Bottom-Right Reference-Style Icon Inventory Dock ("/ INVENTORY:")
	local INV_POS = UDim2.new(1, -20, 1, -18)
	local invContainer = Instance.new("Frame")
	invContainer.Name = "StatsCard"
	invContainer.AnchorPoint = Vector2.new(1, 1)
	invContainer.Position = INV_POS
	invContainer.Size = UDim2.fromOffset(386, 106)
	invContainer.BackgroundTransparency = 1
	invContainer.Parent = gui

	local invTab = Instance.new("Frame")
	invTab.Name = "InventoryTab"
	invTab.Position = UDim2.fromOffset(0, 0)
	invTab.Size = UDim2.fromOffset(386, 22)
	invTab.BackgroundColor3 = C.Amber
	invTab.BorderSizePixel = 0
	invTab.ZIndex = 4
	invTab.Parent = invContainer

	local invTabIcon = makePixelIcon(invTab, RetroTheme.Icons.Scrap, 16, UDim2.fromOffset(6, 3), 5)
	invTabIcon.ImageColor3 = C.Ink

	local invTabLabel = Instance.new("TextLabel")
	invTabLabel.Size = UDim2.new(1, -104, 1, 0)
	invTabLabel.Position = UDim2.fromOffset(26, 0)
	invTabLabel.BackgroundTransparency = 1
	invTabLabel.Font = RetroTheme.Fonts.Mono
	invTabLabel.TextSize = 14
	invTabLabel.TextXAlignment = Enum.TextXAlignment.Left
	invTabLabel.TextColor3 = C.Ink
	invTabLabel.Text = "/ INVENTORY: _"
	invTabLabel.ZIndex = 5
	invTabLabel.Parent = invTab

	local musicToggleBtn = Instance.new("TextButton")
	musicToggleBtn.Name = "MusicToggleButton"
	musicToggleBtn.AnchorPoint = Vector2.new(1, 0.5)
	musicToggleBtn.Position = UDim2.new(1, -3, 0.5, 0)
	musicToggleBtn.Size = UDim2.fromOffset(72, 16)
	musicToggleBtn.BackgroundColor3 = C.Ink
	musicToggleBtn.BorderSizePixel = 0
	musicToggleBtn.Font = RetroTheme.Fonts.Mono
	musicToggleBtn.TextSize = 12
	musicToggleBtn.TextColor3 = C.Amber
	musicToggleBtn.Text = "[M] BGM:ON"
	musicToggleBtn.ZIndex = 6
	musicToggleBtn.Parent = invTab

	local invPanel = Instance.new("Frame")
	invPanel.Name = "InventoryPanel"
	invPanel.Position = UDim2.fromOffset(0, 22)
	invPanel.Size = UDim2.fromOffset(386, 84)
	invPanel.ZIndex = 2
	invPanel.Parent = invContainer
	RetroTheme.StylePanel(invPanel, C.Dim, C.Bg, 0.14)
	RetroTheme.AddCornerTicks(invPanel, C.Bright, 3)
	RetroTheme.AddScanlines(invPanel, 10, 0.85)

	local slotList = Instance.new("Frame")
	slotList.Size = UDim2.new(1, -16, 1, -10)
	slotList.Position = UDim2.fromOffset(8, 5)
	slotList.BackgroundTransparency = 1
	slotList.ZIndex = 4
	slotList.Parent = invPanel

	local slotLayout = Instance.new("UIListLayout")
	slotLayout.FillDirection = Enum.FillDirection.Horizontal
	slotLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	slotLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	slotLayout.Padding = UDim.new(0, 8)
	slotLayout.SortOrder = Enum.SortOrder.LayoutOrder
	slotLayout.Parent = slotList

	local function buildInvSlot(order: number, name: string, iconId: string, initValue: string, textColor: Color3): (Frame, TextLabel, Frame)
		local slot = Instance.new("Frame")
		slot.Name = name
		slot.LayoutOrder = order
		slot.Size = UDim2.fromOffset(86, 72)
		slot.BackgroundColor3 = C.Track
		slot.BackgroundTransparency = 0.48
		slot.BorderSizePixel = 0
		slot.ZIndex = 4
		slot.Parent = slotList

		local slotStroke = Instance.new("UIStroke")
		slotStroke.Color = C.Dim
		slotStroke.Thickness = 1
		slotStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		slotStroke.Parent = slot

		local icon = makePixelIcon(slot, iconId, 34, UDim2.new(0.5, 0, 0, 3), 5)
		icon.AnchorPoint = Vector2.new(0.5, 0)

		local valLbl = Instance.new("TextLabel")
		valLbl.Size = UDim2.new(1, -4, 0, 20)
		valLbl.Position = UDim2.new(0, 2, 0, 38)
		valLbl.BackgroundTransparency = 1
		valLbl.Font = RetroTheme.Fonts.Pixel
		valLbl.TextSize = 15
		valLbl.TextColor3 = textColor
		valLbl.Text = initValue
		valLbl.ZIndex = 5
		valLbl.Parent = slot

		local barTrack = Instance.new("Frame")
		barTrack.Size = UDim2.new(1, -8, 0, 7)
		barTrack.Position = UDim2.new(0, 4, 1, -10)
		barTrack.BackgroundColor3 = C.TrackSlotEmpty
		barTrack.BorderSizePixel = 0
		barTrack.ZIndex = 5
		barTrack.Parent = slot

		local barStroke = Instance.new("UIStroke")
		barStroke.Color = C.Dim
		barStroke.Thickness = 1
		barStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		barStroke.Parent = barTrack

		local barFill = Instance.new("Frame")
		barFill.Size = UDim2.fromScale(0, 1)
		barFill.BackgroundColor3 = textColor
		barFill.BorderSizePixel = 0
		barFill.ZIndex = 6
		barFill.Parent = barTrack

		return slot, valLbl, barFill
	end

	local _, scrapValueLbl, scrapMiniFill = buildInvSlot(1, "SlotScrap", RetroTheme.Icons.Scrap, "0/15", C.Bright)
	local _, cubeValueLbl, cubeMiniFill = buildInvSlot(2, "SlotCube", RetroTheme.Icons.Cube, "0/6", C.Cube)
	local _, compValueLbl, compMiniFill = buildInvSlot(3, "SlotCompactor", RetroTheme.Icons.Compactor, "0/" .. tostring(Config.COMPACTOR_CAPACITY), C.Amber)
	local _, cashValueLbl, cashMiniFill = buildInvSlot(4, "SlotCash", RetroTheme.Icons.Cash, "$0", C.Cash)
	cashMiniFill.Size = UDim2.fromScale(1, 1)

	-- Bottom-Left Compact Upgrade Card ("/ UPGRADES:") modeled after ref abilities slot
	local UPG_DOCK_POS = UDim2.new(0, 20, 1, -18)
	local upgradeDockBtn = Instance.new("TextButton")
	upgradeDockBtn.Name = "UpgradeDockButton"
	upgradeDockBtn.AnchorPoint = Vector2.new(0, 1)
	upgradeDockBtn.Position = UPG_DOCK_POS
	upgradeDockBtn.Size = UDim2.fromOffset(204, 96)
	upgradeDockBtn.BackgroundTransparency = 1
	upgradeDockBtn.Text = ""
	upgradeDockBtn.ZIndex = 3
	upgradeDockBtn.Parent = gui

	local upgTab = Instance.new("Frame")
	upgTab.Size = UDim2.fromOffset(204, 22)
	upgTab.BackgroundColor3 = C.Amber
	upgTab.BorderSizePixel = 0
	upgTab.ZIndex = 4
	upgTab.Parent = upgradeDockBtn

	local upgTabLbl = Instance.new("TextLabel")
	upgTabLbl.Size = UDim2.new(1, -10, 1, 0)
	upgTabLbl.Position = UDim2.fromOffset(6, 0)
	upgTabLbl.BackgroundTransparency = 1
	upgTabLbl.Font = RetroTheme.Fonts.Mono
	upgTabLbl.TextSize = 14
	upgTabLbl.TextXAlignment = Enum.TextXAlignment.Left
	upgTabLbl.TextColor3 = C.Ink
	upgTabLbl.Text = if isTouch then "/ UPGRADES:" else "/ [U] UPGRADES:"
	upgTabLbl.ZIndex = 5
	upgTabLbl.Parent = upgTab

	local upgBody = Instance.new("Frame")
	upgBody.Name = "UpgradeDockBody"
	upgBody.Position = UDim2.fromOffset(0, 22)
	upgBody.Size = UDim2.fromOffset(204, 74)
	upgBody.ZIndex = 2
	upgBody.Parent = upgradeDockBtn
	RetroTheme.StylePanel(upgBody, C.Amber, C.Bg, 0.14)
	RetroTheme.AddCornerTicks(upgBody, C.Bright, 3)
	RetroTheme.AddScanlines(upgBody, 8, 0.85)

	makePixelIcon(upgBody, RetroTheme.Icons.Power, 44, UDim2.fromOffset(12, 14), 5)

	local upgBtnTitle = Instance.new("TextLabel")
	upgBtnTitle.Size = UDim2.new(1, -68, 0, 22)
	upgBtnTitle.Position = UDim2.fromOffset(64, 14)
	upgBtnTitle.BackgroundTransparency = 1
	upgBtnTitle.Font = RetroTheme.Fonts.Pixel
	upgBtnTitle.TextSize = 16
	upgBtnTitle.TextXAlignment = Enum.TextXAlignment.Left
	upgBtnTitle.TextColor3 = C.Bright
	upgBtnTitle.Text = "UPGRADE"
	upgBtnTitle.ZIndex = 5
	upgBtnTitle.Parent = upgBody

	local upgBtnSub = Instance.new("TextLabel")
	upgBtnSub.Size = UDim2.new(1, -68, 0, 20)
	upgBtnSub.Position = UDim2.fromOffset(64, 38)
	upgBtnSub.BackgroundTransparency = 1
	upgBtnSub.Font = RetroTheme.Fonts.Mono
	upgBtnSub.TextSize = 14
	upgBtnSub.TextXAlignment = Enum.TextXAlignment.Left
	upgBtnSub.TextColor3 = C.Amber
	upgBtnSub.Text = "> NEXT: $20"
	upgBtnSub.ZIndex = 5
	upgBtnSub.Parent = upgBody

	-- Invisible Modal button to unlock First-Person mouse when Alt or Shop is open
	local cursorModalBtn = Instance.new("TextButton")
	cursorModalBtn.Name = "CursorUnlockModal"
	cursorModalBtn.Size = UDim2.fromOffset(0, 0)
	cursorModalBtn.BackgroundTransparency = 1
	cursorModalBtn.Text = ""
	cursorModalBtn.Modal = true
	cursorModalBtn.Visible = false
	cursorModalBtn.ZIndex = 1
	cursorModalBtn.Parent = gui

	local CURSOR_BADGE_POS = UDim2.new(0.5, 0, 0, 82)
	local cursorBadge = Instance.new("TextLabel")
	cursorBadge.Name = "CursorFreeBadge"
	cursorBadge.AnchorPoint = Vector2.new(0.5, 0)
	cursorBadge.Position = CURSOR_BADGE_POS
	cursorBadge.Size = UDim2.fromOffset(296, 26)
	cursorBadge.Font = RetroTheme.Fonts.Mono
	cursorBadge.TextSize = 14
	cursorBadge.TextColor3 = C.Ink
	cursorBadge.Text = "> CURSOR: FREE  [ALT TO LOCK]"
	cursorBadge.Visible = false
	cursorBadge.ZIndex = 8
	cursorBadge.Parent = gui
	RetroTheme.StylePanel(cursorBadge, C.Bright, C.Amber, 0.04)

	-- Top-Center Retro CRT Yard Match Terminal
	local matchPanel = Instance.new("Frame")
	matchPanel.Name = "MatchTerminal"
	matchPanel.AnchorPoint = Vector2.new(0.5, 0)
	matchPanel.Position = UDim2.new(0.5, 0, 0, 10)
	matchPanel.Size = UDim2.fromOffset(374, 62)
	matchPanel.ZIndex = 4
	matchPanel.Parent = gui
	RetroTheme.StylePanel(matchPanel, C.Amber, C.Bg, 0.14)
	RetroTheme.AddCornerTicks(matchPanel, C.Bright, 3)
	RetroTheme.AddScanlines(matchPanel, 8, 0.86)

	local matchHeader = RetroTheme.AddHeaderSlab(matchPanel, "> SCRAP_RUN // CLEAR THE YARD", 22)
	matchHeader.TextSize = 13

	local matchTimerLbl = Instance.new("TextLabel")
	matchTimerLbl.Name = "MatchTimer"
	matchTimerLbl.AnchorPoint = Vector2.new(1, 0)
	matchTimerLbl.Position = UDim2.new(1, -8, 0, 0)
	matchTimerLbl.Size = UDim2.fromOffset(72, 22)
	matchTimerLbl.BackgroundTransparency = 1
	matchTimerLbl.Font = RetroTheme.Fonts.Pixel
	matchTimerLbl.TextSize = 14
	matchTimerLbl.TextXAlignment = Enum.TextXAlignment.Right
	matchTimerLbl.TextColor3 = C.Ink
	matchTimerLbl.Text = "04:00"
	matchTimerLbl.ZIndex = 5
	matchTimerLbl.Parent = matchPanel

	local matchStatusLbl = Instance.new("TextLabel")
	matchStatusLbl.Name = "MatchStatusText"
	matchStatusLbl.Position = UDim2.fromOffset(10, 25)
	matchStatusLbl.Size = UDim2.new(1, -20, 0, 18)
	matchStatusLbl.BackgroundTransparency = 1
	matchStatusLbl.Font = RetroTheme.Fonts.Mono
	matchStatusLbl.TextSize = 13
	matchStatusLbl.TextXAlignment = Enum.TextXAlignment.Left
	matchStatusLbl.TextColor3 = C.Bright
	matchStatusLbl.Text = "YARD: --/--  |  TOWER: L1 (0)"
	matchStatusLbl.ZIndex = 5
	matchStatusLbl.Parent = matchPanel

	local matchBarTrack = Instance.new("Frame")
	matchBarTrack.Name = "MatchBarTrack"
	matchBarTrack.Position = UDim2.fromOffset(10, 46)
	matchBarTrack.Size = UDim2.new(1, -20, 0, 9)
	matchBarTrack.BackgroundColor3 = C.Track
	matchBarTrack.BorderSizePixel = 0
	matchBarTrack.ZIndex = 4
	matchBarTrack.Parent = matchPanel

	local matchBarStroke = Instance.new("UIStroke")
	matchBarStroke.Color = C.Dim
	matchBarStroke.Thickness = 1
	matchBarStroke.Parent = matchBarTrack

	local matchBarFill = Instance.new("Frame")
	matchBarFill.Name = "MatchBarFill"
	matchBarFill.Size = UDim2.fromScale(1, 1)
	matchBarFill.BackgroundColor3 = C.Amber
	matchBarFill.BorderSizePixel = 0
	matchBarFill.ZIndex = 5
	matchBarFill.Parent = matchBarTrack

	-- End-of-Run Summary Card (shown when yard cleared or timer ends)
	local SUMMARY_POS = UDim2.new(0.5, 0, 0, 86)
	local summaryCard = Instance.new("Frame")
	summaryCard.Name = "MatchSummaryCard"
	summaryCard.AnchorPoint = Vector2.new(0.5, 0)
	summaryCard.Position = SUMMARY_POS
	summaryCard.Size = UDim2.fromOffset(410, 178)
	summaryCard.Visible = false
	summaryCard.ZIndex = 10
	summaryCard.Parent = gui
	RetroTheme.StylePanel(summaryCard, C.Cash, C.Bg, 0.06)
	RetroTheme.AddCornerTicks(summaryCard, C.Bright, 4)
	RetroTheme.AddScanlines(summaryCard, 12, 0.86)

	local summaryHeader = RetroTheme.AddHeaderSlab(summaryCard, "> SHIFT_COMPLETE // READY TO EXIT", 24)
	summaryHeader.TextSize = 14

	local summaryStatsLbl = Instance.new("TextLabel")
	summaryStatsLbl.Name = "SummaryStats"
	summaryStatsLbl.Position = UDim2.fromOffset(14, 32)
	summaryStatsLbl.Size = UDim2.new(1, -28, 0, 86)
	summaryStatsLbl.BackgroundTransparency = 1
	summaryStatsLbl.Font = RetroTheme.Fonts.Mono
	summaryStatsLbl.TextSize = 14
	summaryStatsLbl.TextWrapped = true
	summaryStatsLbl.TextXAlignment = Enum.TextXAlignment.Left
	summaryStatsLbl.TextYAlignment = Enum.TextYAlignment.Top
	summaryStatsLbl.TextColor3 = C.Bright
	summaryStatsLbl.Text = ""
	summaryStatsLbl.ZIndex = 11
	summaryStatsLbl.Parent = summaryCard

	local replayBtn = Instance.new("TextButton")
	replayBtn.Name = "ReplayRunButton"
	replayBtn.Position = UDim2.fromOffset(14, 126)
	replayBtn.Size = UDim2.fromOffset(220, 38)
	replayBtn.BackgroundColor3 = C.Amber
	replayBtn.BorderSizePixel = 0
	replayBtn.Font = RetroTheme.Fonts.Pixel
	replayBtn.TextSize = 15
	replayBtn.TextColor3 = C.Ink
	replayBtn.Text = "> NEW RUN (TEST)"
	replayBtn.ZIndex = 12
	replayBtn.Parent = summaryCard
	local replayStroke = Instance.new("UIStroke")
	replayStroke.Color = C.Bright
	replayStroke.Thickness = 2
	replayStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	replayStroke.Parent = replayBtn

	local hideSummaryBtn = Instance.new("TextButton")
	hideSummaryBtn.Name = "HideSummaryButton"
	hideSummaryBtn.Position = UDim2.fromOffset(244, 126)
	hideSummaryBtn.Size = UDim2.fromOffset(152, 38)
	hideSummaryBtn.BackgroundColor3 = C.Track
	hideSummaryBtn.BorderSizePixel = 0
	hideSummaryBtn.Font = RetroTheme.Fonts.Mono
	hideSummaryBtn.TextSize = 14
	hideSummaryBtn.TextColor3 = C.Bright
	hideSummaryBtn.Text = "[X] ADMIRE TOWER"
	hideSummaryBtn.ZIndex = 12
	hideSummaryBtn.Parent = summaryCard
	local hideSummaryStroke = Instance.new("UIStroke")
	hideSummaryStroke.Color = C.Dim
	hideSummaryStroke.Thickness = 2
	hideSummaryStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	hideSummaryStroke.Parent = hideSummaryBtn

	replayBtn.Activated:Connect(function()
		SfxPlayer.Play("UiClick")
		summaryCard.Visible = false
		Remotes.Get("RequestRestartMatch"):FireServer()
	end)
	hideSummaryBtn.Activated:Connect(function()
		SfxPlayer.Play("UiClick")
		summaryCard.Visible = false
	end)

	-- Top-Left CRT Controls Card (kept clear below Roblox topbar >= 64px)
	local CONTROLS_POS = UDim2.fromOffset(20, 66)
	local controlsCard = Instance.new("Frame")
	controlsCard.Name = "ControlsTerminal"
	controlsCard.Position = CONTROLS_POS
	controlsCard.Size = UDim2.fromOffset(396, 142)
	controlsCard.Parent = gui
	RetroTheme.StylePanel(controlsCard, C.Dim, C.Bg, 0.2)
	RetroTheme.AddCornerTicks(controlsCard, C.Amber, 3)
	RetroTheme.AddScanlines(controlsCard, 16, 0.87)

	RetroTheme.AddHeaderSlab(controlsCard, "> CMD // FIELD_OPS", 20)

	local closeControlsBtn = Instance.new("TextButton")
	closeControlsBtn.Name = "CloseControlsButton"
	closeControlsBtn.AnchorPoint = Vector2.new(1, 0)
	closeControlsBtn.Position = UDim2.fromScale(1, 0)
	closeControlsBtn.Size = UDim2.fromOffset(30, 20)
	closeControlsBtn.BackgroundColor3 = C.Ink
	closeControlsBtn.BorderSizePixel = 0
	closeControlsBtn.Font = RetroTheme.Fonts.Mono
	closeControlsBtn.TextSize = 14
	closeControlsBtn.TextColor3 = C.Bright
	closeControlsBtn.Text = "[X]"
	closeControlsBtn.ZIndex = 5
	closeControlsBtn.Parent = controlsCard

	local controlsText = Instance.new("TextLabel")
	controlsText.Size = UDim2.new(1, -18, 1, -26)
	controlsText.Position = UDim2.fromOffset(10, 24)
	controlsText.BackgroundTransparency = 1
	controlsText.Font = RetroTheme.Fonts.Mono
	controlsText.TextSize = 15
	controlsText.TextXAlignment = Enum.TextXAlignment.Left
	controlsText.TextYAlignment = Enum.TextYAlignment.Top
	controlsText.TextColor3 = C.Amber
	controlsText.Text = if isTouch
		then "> [แตะขยะ] ต่อยกองขยะ -> ดรอป Scrap\n> [เล็ง + แตะ] เก็บเข้ากระเป๋า\n> [เครื่องบีบ] ใส่ครบ 10 -> ก้อนขยะ\n> [จุดขาย] วางก้อนบน Grid 4x4!\n> แตะ UPGRADES มุมซ้ายล่างเพื่ออัปเกรด"
		else "> [LMB / F]  ต่อยกองขยะ -> ดรอป Scrap\n> [E / ค้าง]  ดูดเก็บ Scrap รอบตัว / ใส่เครื่องบีบ / ขาย\n> [U]        เปิดร้านอัปเกรดพลัง & กระเป๋า\n> [H]        ปิด/เปิดคู่มือนี้\n> [ALT]      ปลดล็อกเมาส์คลิกปุ่ม"
	controlsText.ZIndex = 4
	controlsText.Parent = controlsCard

	local helpToggleBtn = Instance.new("TextButton")
	helpToggleBtn.Name = "HelpToggleBadge"
	helpToggleBtn.Position = CONTROLS_POS
	helpToggleBtn.Size = UDim2.fromOffset(if isTouch then 104 else 118, 26)
	helpToggleBtn.Font = RetroTheme.Fonts.Mono
	helpToggleBtn.TextSize = 14
	helpToggleBtn.TextColor3 = C.Bright
	helpToggleBtn.Text = if isTouch then "> [?] CMD" else "> [H] CMD"
	helpToggleBtn.Visible = false
	helpToggleBtn.ZIndex = 5
	helpToggleBtn.Parent = gui
	RetroTheme.StylePanel(helpToggleBtn, C.Amber, C.Bg, 0.14)
	RetroTheme.AddCornerTicks(helpToggleBtn, C.Bright, 3)

	local controlsOpen = true
	local function setControlsOpen(open: boolean)
		if controlsOpen == open then
			return
		end
		controlsOpen = open
		SfxPlayer.Play("UiClick", if open then 1.0 else 0.92, 0.8)
		if open then
			helpToggleBtn.Visible = false
			RetroTheme.PlayGlitchIn(controlsCard, CONTROLS_POS, 0.2, C.Dim)
		else
			controlsCard.Visible = false
			RetroTheme.PlayGlitchIn(helpToggleBtn, CONTROLS_POS, 0.14, C.Amber)
		end
	end

	closeControlsBtn.Activated:Connect(function()
		setControlsOpen(false)
	end)
	helpToggleBtn.Activated:Connect(function()
		setControlsOpen(true)
	end)

	-- Retro CRT Upgrade Bay Modal Window (with pixel icons on every card)
	local SHOP_POS = UDim2.fromScale(0.5, 0.5)
	local shopModal = Instance.new("Frame")
	shopModal.Name = "UpgradeBayModal"
	shopModal.AnchorPoint = Vector2.new(0.5, 0.5)
	shopModal.Position = SHOP_POS
	shopModal.Size = UDim2.fromOffset(704, 488)
	shopModal.Visible = false
	shopModal.ZIndex = 12
	shopModal.Parent = gui
	RetroTheme.StylePanel(shopModal, C.Amber, C.Bg, 0.04)
	RetroTheme.AddCornerTicks(shopModal, C.Bright, 5)
	RetroTheme.AddScanlines(shopModal, 32, 0.88)

	local shopScale = Instance.new("UIScale")
	shopScale.Parent = shopModal

	local function updateShopScale()
		local cam = workspace.CurrentCamera
		if cam then
			local vp = cam.ViewportSize
			local s = math.min(vp.X / 780, vp.Y / 520)
			shopScale.Scale = math.clamp(s, 0.68, 1.0)
		end
	end
	updateShopScale()
	if workspace.CurrentCamera then
		workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(updateShopScale)
	end

	local shopHeader = RetroTheme.AddHeaderSlab(shopModal, "> SYS // POWER_DOCK_UPGRADES", 26)
	shopHeader.TextSize = 15

	local shopCashLabel = Instance.new("TextLabel")
	shopCashLabel.AnchorPoint = Vector2.new(1, 0)
	shopCashLabel.Position = UDim2.new(1, -40, 0, 0)
	shopCashLabel.Size = UDim2.fromOffset(180, 26)
	shopCashLabel.BackgroundTransparency = 1
	shopCashLabel.Font = RetroTheme.Fonts.Pixel
	shopCashLabel.TextSize = 16
	shopCashLabel.TextXAlignment = Enum.TextXAlignment.Right
	shopCashLabel.TextColor3 = C.Ink
	shopCashLabel.Text = "$0"
	shopCashLabel.ZIndex = 14
	shopCashLabel.Parent = shopModal

	local closeShopBtn = Instance.new("TextButton")
	closeShopBtn.Name = "CloseShopButton"
	closeShopBtn.AnchorPoint = Vector2.new(1, 0)
	closeShopBtn.Position = UDim2.fromScale(1, 0)
	closeShopBtn.Size = UDim2.fromOffset(34, 26)
	closeShopBtn.BackgroundColor3 = C.Ink
	closeShopBtn.BorderSizePixel = 0
	closeShopBtn.Font = RetroTheme.Fonts.Mono
	closeShopBtn.TextSize = 15
	closeShopBtn.TextColor3 = C.Bright
	closeShopBtn.Text = "[X]"
	closeShopBtn.ZIndex = 15
	closeShopBtn.Parent = shopModal

	local tabBar = Instance.new("Frame")
	tabBar.Name = "UpgradeTabBar"
	tabBar.Position = UDim2.fromOffset(12, 32)
	tabBar.Size = UDim2.new(1, -24, 0, 30)
	tabBar.BackgroundTransparency = 1
	tabBar.ZIndex = 13
	tabBar.Parent = shopModal

	local statusTabBtn = Instance.new("TextButton")
	statusTabBtn.Name = "TabStatus"
	statusTabBtn.Size = UDim2.fromOffset(190, 28)
	statusTabBtn.Position = UDim2.fromOffset(0, 0)
	statusTabBtn.BorderSizePixel = 0
	statusTabBtn.Font = RetroTheme.Fonts.Pixel
	statusTabBtn.TextSize = 14
	statusTabBtn.Text = "[1] STATUS (6)"
	statusTabBtn.ZIndex = 14
	statusTabBtn.Parent = tabBar
	local statusTabStroke = Instance.new("UIStroke")
	statusTabStroke.Thickness = 2
	statusTabStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	statusTabStroke.Parent = statusTabBtn

	local abilityTabBtn = Instance.new("TextButton")
	abilityTabBtn.Name = "TabAbility"
	abilityTabBtn.Size = UDim2.fromOffset(224, 28)
	abilityTabBtn.Position = UDim2.fromOffset(198, 0)
	abilityTabBtn.BorderSizePixel = 0
	abilityTabBtn.Font = RetroTheme.Fonts.Pixel
	abilityTabBtn.TextSize = 14
	abilityTabBtn.Text = "[2] ABILITY // BOT (3)"
	abilityTabBtn.ZIndex = 14
	abilityTabBtn.Parent = tabBar
	local abilityTabStroke = Instance.new("UIStroke")
	abilityTabStroke.Thickness = 2
	abilityTabStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	abilityTabStroke.Parent = abilityTabBtn

	local statusGridHolder = Instance.new("Frame")
	statusGridHolder.Name = "StatusGridHolder"
	statusGridHolder.Size = UDim2.new(1, -24, 1, -74)
	statusGridHolder.Position = UDim2.fromOffset(12, 68)
	statusGridHolder.BackgroundTransparency = 1
	statusGridHolder.ZIndex = 13
	statusGridHolder.Parent = shopModal

	local gridLayout = Instance.new("UIGridLayout")
	gridLayout.CellSize = UDim2.fromOffset(332, 126)
	gridLayout.CellPadding = UDim2.fromOffset(14, 12)
	gridLayout.SortOrder = Enum.SortOrder.LayoutOrder
	gridLayout.Parent = statusGridHolder

	local abilityPanel = Instance.new("Frame")
	abilityPanel.Name = "AbilityPanel"
	abilityPanel.Size = UDim2.new(1, -24, 1, -74)
	abilityPanel.Position = UDim2.fromOffset(12, 68)
	abilityPanel.BackgroundTransparency = 1
	abilityPanel.Visible = false
	abilityPanel.ZIndex = 13
	abilityPanel.Parent = shopModal

	local abilityGridHolder = Instance.new("Frame")
	abilityGridHolder.Name = "AbilityGridHolder"
	abilityGridHolder.Size = UDim2.new(1, 0, 1, -96)
	abilityGridHolder.Position = UDim2.fromOffset(0, 0)
	abilityGridHolder.BackgroundTransparency = 1
	abilityGridHolder.ZIndex = 13
	abilityGridHolder.Parent = abilityPanel

	local abilityGridLayout = Instance.new("UIGridLayout")
	abilityGridLayout.CellSize = UDim2.fromOffset(332, 126)
	abilityGridLayout.CellPadding = UDim2.fromOffset(14, 12)
	abilityGridLayout.SortOrder = Enum.SortOrder.LayoutOrder
	abilityGridLayout.Parent = abilityGridHolder

	local botInfoBanner = Instance.new("Frame")
	botInfoBanner.Name = "BotInfoBanner"
	botInfoBanner.AnchorPoint = Vector2.new(0, 1)
	botInfoBanner.Position = UDim2.fromScale(0, 1)
	botInfoBanner.Size = UDim2.new(1, 0, 0, 82)
	botInfoBanner.ZIndex = 14
	botInfoBanner.Parent = abilityPanel
	RetroTheme.StylePanel(botInfoBanner, C.Dim, C.Bezel, 0.14)

	local botBannerTitle = Instance.new("TextLabel")
	botBannerTitle.Position = UDim2.fromOffset(12, 8)
	botBannerTitle.Size = UDim2.new(1, -24, 0, 22)
	botBannerTitle.BackgroundTransparency = 1
	botBannerTitle.Font = RetroTheme.Fonts.Pixel
	botBannerTitle.TextSize = 15
	botBannerTitle.TextXAlignment = Enum.TextXAlignment.Left
	botBannerTitle.TextColor3 = C.Amber
	botBannerTitle.Text = "> SCRAPBOT AUTOMATION // MAX 1 UNIT PER PLAYER"
	botBannerTitle.ZIndex = 15
	botBannerTitle.Parent = botInfoBanner

	local botBannerDesc = Instance.new("TextLabel")
	botBannerDesc.Position = UDim2.fromOffset(12, 32)
	botBannerDesc.Size = UDim2.new(1, -24, 0, 42)
	botBannerDesc.BackgroundTransparency = 1
	botBannerDesc.Font = RetroTheme.Fonts.Mono
	botBannerDesc.TextSize = 13
	botBannerDesc.TextWrapped = true
	botBannerDesc.TextXAlignment = Enum.TextXAlignment.Left
	botBannerDesc.TextYAlignment = Enum.TextYAlignment.Top
	botBannerDesc.TextColor3 = C.Bright
	botBannerDesc.Text = "Auto-collects dropped scrap (or chips junk piles) and feeds the front of the Compactor. Upgrade Cargo/Power & Thrusters after unlocking!"
	botBannerDesc.ZIndex = 15
	botBannerDesc.Parent = botInfoBanner

	local activeTab: "Status" | "Ability" = "Status"
	local function setShopTab(tab: "Status" | "Ability")
		activeTab = tab
		statusGridHolder.Visible = (tab == "Status")
		abilityPanel.Visible = (tab == "Ability")

		local stActive = (tab == "Status")
		statusTabBtn.BackgroundColor3 = if stActive then C.Amber else C.Track
		statusTabBtn.TextColor3 = if stActive then C.Ink else C.Dim
		statusTabStroke.Color = if stActive then C.Bright else C.Dim

		abilityTabBtn.BackgroundColor3 = if not stActive then C.Amber else C.Track
		abilityTabBtn.TextColor3 = if not stActive then C.Ink else C.Dim
		abilityTabStroke.Color = if not stActive then C.Bright else C.Dim
	end
	statusTabBtn.Activated:Connect(function()
		SfxPlayer.Play("UiClick")
		setShopTab("Status")
	end)
	abilityTabBtn.Activated:Connect(function()
		SfxPlayer.Play("UiClick")
		setShopTab("Ability")
	end)
	setShopTab("Status")

	type UpgradeCardRefs = {
		Def: UpgradeConfig.UpgradeDef,
		LvlLabel: TextLabel,
		CompareLabel: TextLabel,
		Cells: { Frame },
		BuyBtn: TextButton,
		BuyStroke: UIStroke,
	}
	local upgradeCards: { [UpgradeConfig.UpgradeId]: UpgradeCardRefs } = {}

	local function createUpgradeCard(parentHolder: Frame, idx: number, id: UpgradeConfig.UpgradeId)
		local def = UpgradeConfig.DEFS[id]
		local card = Instance.new("Frame")
		card.Name = "Card_" .. id
		card.LayoutOrder = idx
		card.ZIndex = 14
		card.Parent = parentHolder
		RetroTheme.StylePanel(card, C.Dim, C.Bezel, 0.14)

		-- 40x40 pixel icon in card top-left for instant visual recognition
		makePixelIcon(card, UPGRADE_ICON_MAP[id], 40, UDim2.fromOffset(10, 12), 15)

		local title = Instance.new("TextLabel")
		title.Size = UDim2.new(1, -134, 0, 22)
		title.Position = UDim2.fromOffset(58, 6)
		title.BackgroundTransparency = 1
		title.Font = RetroTheme.Fonts.Pixel
		title.TextSize = 15
		title.TextXAlignment = Enum.TextXAlignment.Left
		title.TextColor3 = C.Bright
		title.Text = def.Name
		title.ZIndex = 15
		title.Parent = card

		local lvlLabel = Instance.new("TextLabel")
		lvlLabel.AnchorPoint = Vector2.new(1, 0)
		lvlLabel.Position = UDim2.new(1, -10, 0, 6)
		lvlLabel.Size = UDim2.fromOffset(70, 22)
		lvlLabel.BackgroundTransparency = 1
		lvlLabel.Font = RetroTheme.Fonts.Mono
		lvlLabel.TextSize = 14
		lvlLabel.TextXAlignment = Enum.TextXAlignment.Right
		lvlLabel.TextColor3 = C.Amber
		lvlLabel.Text = string.format("LV 1/%d", def.MaxLevel)
		lvlLabel.ZIndex = 15
		lvlLabel.Parent = card

		local barFrame, cells = RetroTheme.BuildSegmentedBar(
			card,
			def.MaxLevel,
			UDim2.fromOffset(58, 30),
			UDim2.new(1, -68, 0, 10)
		)
		barFrame.ZIndex = 15
		for _, cell in cells do
			cell.ZIndex = 16
		end

		local cmpLabel = Instance.new("TextLabel")
		cmpLabel.Size = UDim2.new(1, -68, 0, 22)
		cmpLabel.Position = UDim2.fromOffset(58, 46)
		cmpLabel.BackgroundTransparency = 1
		cmpLabel.Font = RetroTheme.Fonts.Mono
		cmpLabel.TextSize = 14
		cmpLabel.TextXAlignment = Enum.TextXAlignment.Left
		cmpLabel.TextColor3 = C.Cash
		cmpLabel.Text = ""
		cmpLabel.ZIndex = 15
		cmpLabel.Parent = card

		local buyBtn = Instance.new("TextButton")
		buyBtn.Size = UDim2.new(1, -20, 0, 38)
		buyBtn.Position = UDim2.fromOffset(10, 78)
		buyBtn.BorderSizePixel = 0
		buyBtn.BackgroundColor3 = C.Track
		buyBtn.Font = RetroTheme.Fonts.Mono
		buyBtn.TextSize = 15
		buyBtn.TextColor3 = C.Amber
		buyBtn.Text = "> BUY"
		buyBtn.ZIndex = 15
		buyBtn.Parent = card

		local buyStroke = Instance.new("UIStroke")
		buyStroke.Color = C.Dim
		buyStroke.Thickness = 2
		buyStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		buyStroke.Parent = buyBtn

		buyBtn.Activated:Connect(function()
			if not UpgradeConfig.IsUnlocked(localPlayer, id) then
				SfxPlayer.Play("BagFull", 0.86, 0.45)
				RetroTheme.PlayGlitchPulse(buyBtn, C.Alert)
				return
			end
			local lvlNow = UpgradeConfig.GetLevel(localPlayer, id)
			local costNow = UpgradeConfig.GetCost(id, lvlNow)
			local cashNow = (localPlayer:GetAttribute("Cash") :: number?) or 0
			if not costNow or cashNow < costNow then
				SfxPlayer.Play("BagFull", 0.86, 0.45)
				RetroTheme.PlayGlitchPulse(buyBtn, C.Alert)
				return
			end
			Remotes.Get("BuyUpgrade"):FireServer(id)
		end)

		upgradeCards[id] = {
			Def = def,
			LvlLabel = lvlLabel,
			CompareLabel = cmpLabel,
			Cells = cells,
			BuyBtn = buyBtn,
			BuyStroke = buyStroke,
		}
	end

	for idx, id in UpgradeConfig.ORDER do
		createUpgradeCard(statusGridHolder, idx, id)
	end
	for idx, id in UpgradeConfig.ABILITY_ORDER do
		createUpgradeCard(abilityGridHolder, idx, id)
	end

	local cursorFree = false
	local shopOpen = false

	local function syncMouseState()
		local free = cursorFree or shopOpen
		localPlayer:SetAttribute("CursorFree", cursorFree)
		localPlayer:SetAttribute("ShopOpen", shopOpen)
		cursorModalBtn.Visible = free
		if free then
			UserInputService.MouseIconEnabled = true
			UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		else
			UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
		end
	end

	local function setCursorFree(free: boolean)
		if cursorFree == free then
			return
		end
		cursorFree = free
		syncMouseState()
		SfxPlayer.Play("UiClick", if free then 1.0 else 0.90, 0.65)
		if free then
			RetroTheme.PlayGlitchIn(cursorBadge, CURSOR_BADGE_POS, 0.04, C.Bright)
		else
			cursorBadge.Visible = false
		end
	end

	local function setShopOpen(open: boolean)
		if shopOpen == open then
			return
		end
		shopOpen = open
		syncMouseState()
		SfxPlayer.Play("UiOpen", if open then 1.0 else 0.88, 0.85)
		if open then
			RetroTheme.PlayGlitchIn(shopModal, SHOP_POS, 0.04, C.Amber)
		else
			shopModal.Visible = false
		end
	end

	localPlayer:SetAttribute("CursorFree", false)
	localPlayer:SetAttribute("ShopOpen", false)

	upgradeDockBtn.Activated:Connect(function()
		setShopOpen(not shopOpen)
	end)
	closeShopBtn.Activated:Connect(function()
		setShopOpen(false)
	end)
	localPlayer:GetAttributeChangedSignal("ToggleShopAt"):Connect(function()
		setShopOpen(not shopOpen)
	end)

	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if input.KeyCode == Enum.KeyCode.LeftAlt or input.KeyCode == Enum.KeyCode.RightAlt then
			setCursorFree(not cursorFree)
			return
		end
		if input.KeyCode == Enum.KeyCode.Escape and shopOpen then
			setShopOpen(false)
			return
		end
		if gameProcessed then
			return
		end
		if input.KeyCode == Enum.KeyCode.H then
			setControlsOpen(not controlsOpen)
		elseif input.KeyCode == Enum.KeyCode.U then
			setShopOpen(not shopOpen)
		elseif input.KeyCode == Enum.KeyCode.M then
			local muted = SfxPlayer.ToggleMusic()
			SfxPlayer.Play("UiClick")
			musicToggleBtn.Text = if muted then "[M] BGM:OFF" else "[M] BGM:ON"
			musicToggleBtn.TextColor3 = if muted then C.Dim else C.Amber
		end
	end)

	musicToggleBtn.Activated:Connect(function()
		local muted = SfxPlayer.ToggleMusic()
		SfxPlayer.Play("UiClick")
		musicToggleBtn.Text = if muted then "[M] BGM:OFF" else "[M] BGM:ON"
		musicToggleBtn.TextColor3 = if muted then C.Dim else C.Amber
	end)

	RetroTheme.PlayGlitchIn(invContainer, INV_POS, 0, C.Dim)
	RetroTheme.PlayGlitchIn(controlsCard, CONTROLS_POS, 0.2, C.Dim)
	RetroTheme.PlayGlitchIn(upgradeDockBtn, UPG_DOCK_POS, 0, C.Amber)

	-- Mobile Context Action Button (sits cleanly above bottom-right Inventory dock)
	local mobileActionBtn = Instance.new("TextButton")
	mobileActionBtn.Name = "MobileActionButton"
	mobileActionBtn.AnchorPoint = Vector2.new(1, 1)
	mobileActionBtn.Position = UDim2.new(1, -20, 1, -138)
	mobileActionBtn.Size = UDim2.fromOffset(172, 58)
	mobileActionBtn.BackgroundColor3 = C.Amber
	mobileActionBtn.BorderSizePixel = 0
	mobileActionBtn.Font = RetroTheme.Fonts.Mono
	mobileActionBtn.TextSize = 17
	mobileActionBtn.TextColor3 = C.Ink
	mobileActionBtn.Text = "> INTERACT"
	mobileActionBtn.Visible = false
	mobileActionBtn.Parent = gui
	RetroTheme.AddCornerTicks(mobileActionBtn, C.Bright, 4)

	local mobileStroke = Instance.new("UIStroke")
	mobileStroke.Color = C.Bright
	mobileStroke.Thickness = 2
	mobileStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	mobileStroke.Parent = mobileActionBtn

	mobileActionBtn.Activated:Connect(function()
		GrabController.PerformContextInteract()
	end)

	local prevScrap = 0
	local prevCash = 0
	local function flashLabel(lbl: TextLabel, baseColor: Color3)
		lbl.TextColor3 = C.Flash
		TweenService:Create(
			lbl,
			TweenInfo.new(0.20, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ TextColor3 = baseColor }
		):Play()
	end

	local function refreshUpgradeUI()
		local cash = (localPlayer:GetAttribute("Cash") :: number?) or 0
		shopCashLabel.Text = string.format("$%d", cash)

		local cheapest, canBuyAny = UpgradeConfig.GetCheapestAffordableCost(localPlayer)
		local dockStroke = upgBody:FindFirstChild("RetroBorder") :: UIStroke?
		if canBuyAny then
			upgBtnSub.Text = string.format("> READY! $%d+", cheapest or 0)
			upgBtnSub.TextColor3 = C.Cash
			if dockStroke then
				dockStroke.Color = C.Cash
			end
		elseif cheapest then
			upgBtnSub.Text = string.format("> NEXT: $%d", cheapest)
			upgBtnSub.TextColor3 = C.Amber
			if dockStroke then
				dockStroke.Color = C.Amber
			end
		else
			upgBtnSub.Text = "> MAXED!"
			upgBtnSub.TextColor3 = C.Bright
			if dockStroke then
				dockStroke.Color = C.Bright
			end
		end

		for _, id in UpgradeConfig.ALL_ORDER do
			local refs = upgradeCards[id]
			if refs then
				local def = refs.Def
				local unlocked = UpgradeConfig.IsUnlocked(localPlayer, id)
				local lvl = UpgradeConfig.GetLevel(localPlayer, id)
				local cost = UpgradeConfig.GetCost(id, lvl)
				local nowStr = def.ValuesText[lvl] or ""
				local nextStr = def.ValuesText[lvl + 1]

				refs.LvlLabel.Text = if id == "BotUnit"
					then (if lvl >= 2 then "ACTIVE" else "0 / 1")
					else string.format("LV %d/%d", lvl, def.MaxLevel)
				RetroTheme.UpdateSegmentedBar(refs.Cells, lvl, if not unlocked then C.Dim elseif cost then C.Amber else C.Cash)

				if not unlocked then
					refs.CompareLabel.Text = "UNLOCK SCRAPBOT UNIT FIRST"
					refs.BuyBtn.Text = "> NEED SCRAPBOT"
					refs.BuyBtn.BackgroundColor3 = C.Track
					refs.BuyBtn.TextColor3 = C.Dim
					refs.BuyStroke.Color = C.Dim
				elseif nextStr and cost then
					refs.CompareLabel.Text = string.format("%s -> %s", nowStr, nextStr)
					local affordable = cash >= cost
					refs.BuyBtn.Text = if id == "BotUnit"
						then string.format("> BUY BOT  $%d", cost)
						else string.format("> BUY  $%d", cost)
					if affordable then
						refs.BuyBtn.BackgroundColor3 = C.Amber
						refs.BuyBtn.TextColor3 = C.Ink
						refs.BuyStroke.Color = C.Bright
					else
						refs.BuyBtn.BackgroundColor3 = C.Track
						refs.BuyBtn.TextColor3 = C.Dim
						refs.BuyStroke.Color = C.Dim
					end
				else
					refs.CompareLabel.Text = if id == "BotUnit" then nowStr .. "  (MAX 1)" else nowStr .. "  (MAX LEVEL)"
					refs.BuyBtn.Text = if id == "BotUnit" then "> OWNED (1/1)" else "> MAXED OUT"
					refs.BuyBtn.BackgroundColor3 = C.Track
					refs.BuyBtn.TextColor3 = C.Cash
					refs.BuyStroke.Color = C.Cash
				end
			end
		end

		local botStats = UpgradeConfig.GetBotStats(localPlayer)
		local botCargo = (localPlayer:GetAttribute("Bot_Cargo") :: number?) or 0
		if botStats.Owned then
			botBannerTitle.Text = string.format("> SCRAPBOT ACTIVE  |  CARGO: %d / %d", botCargo, botStats.CargoCapacity)
			botBannerTitle.TextColor3 = C.Cash
		else
			botBannerTitle.Text = "> SCRAPBOT UNIT: NOT OWNED (MAX 1 PER PLAYER)"
			botBannerTitle.TextColor3 = C.Amber
		end
	end

	local function refreshStats()
		local scrap = (localPlayer:GetAttribute("Scrap") :: number?) or 0
		local cubesInBag = (localPlayer:GetAttribute("Cubes") :: number?) or 0
		local cash = (localPlayer:GetAttribute("Cash") :: number?) or 0
		local stats = UpgradeConfig.GetPlayerStats(localPlayer)

		scrapValueLbl.Text = string.format("%d/%d", scrap, stats.MaxScrap)
		local scrapCol = if scrap >= stats.MaxScrap then C.Alert else C.Bright
		if scrap > prevScrap then
			flashLabel(scrapValueLbl, scrapCol)
		else
			scrapValueLbl.TextColor3 = scrapCol
		end
		prevScrap = scrap
		scrapMiniFill.Size = UDim2.fromScale(math.clamp(scrap / math.max(1, stats.MaxScrap), 0, 1), 1)
		scrapMiniFill.BackgroundColor3 = scrapCol

		cubeValueLbl.Text = string.format("%d/%d", cubesInBag, stats.MaxCubes)
		cubeMiniFill.Size = UDim2.fromScale(math.clamp(cubesInBag / math.max(1, stats.MaxCubes), 0, 1), 1)

		local compStr = if compactorState == "Compacting"
			then "CRUSH"
			else string.format("%d/%d", compactorStored, compactorCapacity)
		compValueLbl.Text = compStr
		local compRatio = if compactorState == "Compacting"
			then 1
			else math.clamp(compactorStored / math.max(1, compactorCapacity), 0, 1)
		compMiniFill.Size = UDim2.fromScale(compRatio, 1)
		compMiniFill.BackgroundColor3 = if compactorState == "Compacting" then C.Bright else C.Amber

		cashValueLbl.Text = string.format("$%d", cash)
		if cash > prevCash then
			flashLabel(cashValueLbl, C.Cash)
			RetroTheme.PlayGlitchPulse(invPanel, C.Dim)
		end
		prevCash = cash
		refreshUpgradeUI()
	end

	localPlayer:GetAttributeChangedSignal("Scrap"):Connect(refreshStats)
	localPlayer:GetAttributeChangedSignal("Cubes"):Connect(refreshStats)
	localPlayer:GetAttributeChangedSignal("Cash"):Connect(refreshStats)
	for _, id in UpgradeConfig.ALL_ORDER do
		localPlayer:GetAttributeChangedSignal(UpgradeConfig.AttrName(id)):Connect(refreshStats)
	end
	localPlayer:GetAttributeChangedSignal("Bot_Cargo"):Connect(refreshUpgradeUI)
	refreshStats()

	local toastLabel = Instance.new("TextLabel")
	toastLabel.Name = "TerminalToast"
	toastLabel.AnchorPoint = Vector2.new(0.5, 0)
	toastLabel.Position = UDim2.new(0.5, 0, 0.12, 0)
	toastLabel.Size = UDim2.fromOffset(390, 40)
	toastLabel.BackgroundColor3 = C.Bg
	toastLabel.BorderSizePixel = 0
	toastLabel.BackgroundTransparency = 1
	toastLabel.TextTransparency = 1
	toastLabel.Font = RetroTheme.Fonts.Mono
	toastLabel.TextSize = 16
	toastLabel.TextColor3 = C.Ink
	toastLabel.Text = ""
	toastLabel.ZIndex = 8
	toastLabel.Parent = gui

	local toastStroke = Instance.new("UIStroke")
	toastStroke.Color = C.Bright
	toastStroke.Thickness = 2
	toastStroke.Transparency = 1
	toastStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	toastStroke.Parent = toastLabel

	local toastToken = 0
	local TOAST_POS = UDim2.new(0.5, 0, 0.145, 0)
	local function showToast(msg: string, accentBg: Color3)
		toastToken += 1
		local myToken = toastToken
		toastLabel.Text = "> " .. string.upper(msg)
		toastLabel.BackgroundColor3 = accentBg
		toastLabel.TextTransparency = 0
		toastStroke.Transparency = 0
		RetroTheme.PlayGlitchIn(toastLabel, TOAST_POS, 0.06, C.Bright)

		task.delay(1.45, function()
			if toastToken ~= myToken then
				return
			end
			TweenService:Create(toastLabel, TweenInfo.new(0.3), {
				BackgroundTransparency = 1,
				TextTransparency = 1,
			}):Play()
			TweenService:Create(toastStroke, TweenInfo.new(0.3), {
				Transparency = 1,
			}):Play()
		end)
	end

	local prevNotifiedScrap = (localPlayer:GetAttribute("Scrap") :: number?) or 0
	localPlayer:GetAttributeChangedSignal("Scrap"):Connect(function()
		local scrapNow = (localPlayer:GetAttribute("Scrap") :: number?) or 0
		local maxScrapNow = UpgradeConfig.GetPlayerStats(localPlayer).MaxScrap
		if scrapNow >= maxScrapNow and prevNotifiedScrap < maxScrapNow then
			showToast("SCRAP BAG FULL! FEED COMPACTOR!", C.Bright)
		end
		prevNotifiedScrap = scrapNow
	end)

	Remotes.Get("UpgradePurchased").OnClientEvent:Connect(function(id: unknown, newLevel: unknown)
		SfxPlayer.Play("UpgradeBuy")
		if shopModal.Visible then
			RetroTheme.PlayGlitchPulse(shopModal, C.Amber)
		end
		local def = if typeof(id) == "string" then UpgradeConfig.DEFS[id :: UpgradeConfig.UpgradeId] else nil
		if def and typeof(newLevel) == "number" then
			showToast(string.format("%s UPGRADED -> LV.%d!", def.Name, newLevel), C.Cash)
		end
		refreshStats()
	end)

	localPlayer:GetAttributeChangedSignal("BagFullWarnAt"):Connect(function()
		local warnMsg = localPlayer:GetAttribute("BagFullWarn")
		if typeof(warnMsg) == "string" and #warnMsg > 0 then
			showToast(warnMsg, C.Alert)
			flashLabel(scrapValueLbl, C.Alert)
		end
	end)

	Remotes.Get("CubeSold").OnClientEvent:Connect(function(_pos: unknown, amount: unknown, customText: unknown)
		local label = if typeof(customText) == "string" then customText else "PLACED!"
		showToast(string.format("%s +$%s", label, tostring(amount)), C.Cash)
	end)

	Remotes.Get("CompactorUpdated").OnClientEvent:Connect(function(stored: unknown, cap: unknown, state: unknown)
		local nextStored = if typeof(stored) == "number" then stored else compactorStored
		local nextState = if typeof(state) == "string" then state else compactorState

		compactorStored = nextStored
		if typeof(cap) == "number" then
			compactorCapacity = cap
		end
		compactorState = nextState
		refreshStats()

		if nextStored > prevCompactorStored and nextState ~= "Compacting" then
			local ratio = math.clamp(nextStored / math.max(1, compactorCapacity), 0, 1)
			SfxPlayer.Play("CompactorFeed", 0.88 + ratio * 0.24, 0.90)
		end

		if nextState == "Compacting" then
			if prevCompactorState ~= "Compacting" then
				task.delay(0.32, function()
					SfxPlayer.Play("CompactorSlam", 0.92, 0.92)
					spawnCompactorSteamBurst()
				end)
			end
			showToast("COMPACTING TRASH CUBE...", C.Amber)
		elseif nextState == "Idle" then
			if prevCompactorState == "Compacting" then
				SfxPlayer.Play("CubeEject", 0.98, 0.92)
			end
			if nextStored == 0 then
				local made = (localPlayer:GetAttribute("CubesMade") :: number?) or 0
				if made > 0 then
					showToast("CUBE READY! [E] TO COLLECT", C.Bright)
				end
			end
		end

		prevCompactorStored = nextStored
		prevCompactorState = nextState
	end)

	Remotes.Get("GridUpdated").OnClientEvent:Connect(function(placed: unknown, layer: unknown)
		if typeof(placed) == "number" then
			gridPlaced = placed
		end
		if typeof(layer) == "number" then
			gridLayer = layer
		end
		refreshStats()
	end)

	local function formatClock(sec: number): string
		local s = math.max(0, math.floor(sec))
		local m = math.floor(s / 60)
		local r = s % 60
		return string.format("%02d:%02d", m, r)
	end

	local function refreshMatchHUD()
		local phase = (ReplicatedStorage:GetAttribute("MatchState") :: string?) or "Waiting"
		local timeLeft = (ReplicatedStorage:GetAttribute("MatchTimeLeft") :: number?) or 0
		local rem = (ReplicatedStorage:GetAttribute("TrashRemaining") :: number?) or 0
		local tot = (ReplicatedStorage:GetAttribute("TrashTotal") :: number?) or 0

		matchTimerLbl.Text = formatClock(timeLeft)

		local borderStroke = matchPanel:FindFirstChild("RetroBorder") :: UIStroke?
		if phase == "Active" then
			summaryCard.Visible = false
			local cleared = math.max(0, tot - rem)
			local pct = if tot > 0 then math.floor((cleared / tot) * 100) else 0
			local urgent = timeLeft <= 20
			matchHeader.Text = "> SCRAP_RUN // CLEAR THE YARD"
			matchTimerLbl.TextColor3 = if urgent then C.Alert else C.Ink
			matchStatusLbl.Text = string.format("LEFT: %d/%d (%d%%) | TOWER: L%d (%d)", rem, tot, pct, gridLayer, gridPlaced)
			matchStatusLbl.TextColor3 = if rem <= Config.MATCH_AUTO_HIGHLIGHT_REMAINING then C.Cash else C.Bright
			local fillRatio = if tot > 0 then math.clamp(rem / tot, 0, 1) else 0
			matchBarFill.Size = UDim2.fromScale(fillRatio, 1)
			matchBarFill.BackgroundColor3 = if urgent then C.Alert else C.Amber
			if borderStroke then
				borderStroke.Color = if urgent then C.Alert else C.Amber
			end
		elseif phase == "Spawning" then
			summaryCard.Visible = false
			matchHeader.Text = "> SCRAP_RUN // INCOMING LANDFILL"
			matchTimerLbl.TextColor3 = C.Ink
			matchStatusLbl.Text = "> DROPPING TALL TRASH MOUNTAINS..."
			matchStatusLbl.TextColor3 = C.Bright
			matchBarFill.Size = UDim2.fromScale(1, 1)
			matchBarFill.BackgroundColor3 = C.Bright
			if borderStroke then
				borderStroke.Color = C.Bright
			end
		elseif phase == "Cleared" then
			matchHeader.Text = "> SHIFT_COMPLETE // YARD CLEARED!"
			matchTimerLbl.TextColor3 = C.Ink
			matchStatusLbl.Text = string.format("CLEARED 100%%! | TOWER: L%d (%d CUBES)", gridLayer, gridPlaced)
			matchStatusLbl.TextColor3 = C.Cash
			matchBarFill.Size = UDim2.fromScale(1, 1)
			matchBarFill.BackgroundColor3 = C.Cash
			if borderStroke then
				borderStroke.Color = C.Cash
			end
		elseif phase == "TimeUp" then
			local cleared = math.max(0, tot - rem)
			local pct = if tot > 0 then math.floor((cleared / tot) * 100) else 0
			matchHeader.Text = "> TIME_UP // SHIFT ENDED"
			matchTimerLbl.TextColor3 = C.Alert
			matchStatusLbl.Text = string.format("CLEARED %d%% | TOWER: L%d (%d CUBES)", pct, gridLayer, gridPlaced)
			matchStatusLbl.TextColor3 = C.Alert
			matchBarFill.Size = UDim2.fromScale(0, 1)
			matchBarFill.BackgroundColor3 = C.Alert
			if borderStroke then
				borderStroke.Color = C.Alert
			end
		else
			summaryCard.Visible = false
			matchHeader.Text = "> SCRAP_RUN // STANDBY"
			matchTimerLbl.TextColor3 = C.Ink
			matchStatusLbl.Text = "> WAITING FOR SCRAPPERS..."
			matchStatusLbl.TextColor3 = C.Amber
			matchBarFill.Size = UDim2.fromScale(0, 1)
			matchBarFill.BackgroundColor3 = C.Dim
		end
	end

	for _, attrName in {
		"MatchState",
		"MatchTimeLeft",
		"MatchTimeTotal",
		"TrashRemaining",
		"TrashTotal",
	} do
		ReplicatedStorage:GetAttributeChangedSignal(attrName):Connect(refreshMatchHUD)
	end
	refreshMatchHUD()

	Remotes.Get("GridUpdated").OnClientEvent:Connect(function()
		refreshMatchHUD()
	end)

	Remotes.Get("MatchUpdated").OnClientEvent:Connect(function(kind: unknown, payload: unknown)
		local data = if typeof(payload) == "table" then (payload :: { [string]: any }) else {}
		if kind == "Spawning" then
			summaryCard.Visible = false
			RetroTheme.PlayGlitchPulse(matchPanel, C.Bright)
			SfxPlayer.Play("CompactorSlam", 0.88, 0.72)
			showToast(string.format("DROPPING %d TALL JUNK PIECES!", tonumber(data.TotalPieces) or 0), C.Bright)
		elseif kind == "MatchStart" then
			summaryCard.Visible = false
			RetroTheme.PlayGlitchPulse(matchPanel, C.Amber)
			showToast("SMASH ALL PILES & STACK CUBES HIGH!", C.Amber)
		elseif kind == "Cleared" or kind == "TimeUp" then
			local isClear = (kind == "Cleared")
			RetroTheme.PlayGlitchPulse(matchPanel, if isClear then C.Cash else C.Alert)
			SfxPlayer.Play(if isClear then "UpgradeBuy" else "BagFull", if isClear then 1.05 else 0.85, 0.92)

			local bonuses = if typeof(data.Bonuses) == "table" then (data.Bonuses :: { [string]: number }) else {}
			local myBonus = bonuses[tostring(localPlayer.UserId)] or 0
			local pct = math.floor((tonumber(data.ClearedRatio) or (if isClear then 1 else 0)) * 100)
			local cubes = tonumber(data.StackedCubes) or gridPlaced
			local layers = tonumber(data.StackedLayers) or gridLayer

			summaryHeader.Text = if isClear
				then "> YARD CLEARED! // READY TO EXIT"
				else "> TIME UP! // SHIFT COMPLETE"
			summaryStatsLbl.Text = string.format(
				"> CLEARED: %d%% (%d/%d PIECES)\n> CUBE TOWER: %d CUBES (LAYER %d)\n> SHIFT BONUS: +$%d\n> EXIT TO LOBBY: COMING NEXT!",
				pct,
				math.max(0, (tonumber(data.Total) or 0) - (tonumber(data.Remaining) or 0)),
				tonumber(data.Total) or 0,
				cubes,
				layers,
				myBonus
			)
			RetroTheme.PlayGlitchIn(summaryCard, SUMMARY_POS, 0.06, if isClear then C.Cash else C.Alert)
			showToast(
				if isClear then string.format("YARD CLEARED! +$%d BONUS!", myBonus) else "TIME UP! SHIFT COMPLETE!",
				if isClear then C.Cash else C.Alert
			)
		end
		refreshMatchHUD()
	end)

	local cursorAccum = 0
	local cursorVisible = true
	local TARGET_POS = UDim2.new(0.5, 0, 0.5, 24)
	local lastPromptKey = ""
	local lastPromptTarget: Instance? = nil

	local function showTargetPrompt(key: string, targetInst: Instance?, strokeCol: Color3)
		if lastPromptKey ~= key or lastPromptTarget ~= targetInst then
			lastPromptKey = key
			lastPromptTarget = targetInst
			RetroTheme.PlayGlitchIn(targetFrame, TARGET_POS, 0.14, strokeCol)
		else
			targetFrame.Visible = true
		end
	end

	RunService.RenderStepped:Connect(function(dt: number)
		cursorAccum += dt
		if cursorAccum >= 0.48 then
			cursorAccum = 0
			cursorVisible = not cursorVisible
			invTabLabel.Text = if cursorVisible then "/ INVENTORY: _" else "/ INVENTORY:  "
		end

		if hitMarkerTimer > 0 then
			hitMarkerTimer = math.max(0, hitMarkerTimer - dt)
			local alpha = math.clamp(hitMarkerTimer / 0.13, 0, 1)
			local spread = 20 + (1 - alpha) * 12
			hitMarker.Size = UDim2.fromOffset(spread, spread)
			hitMarker.Visible = true
			for _, tk in hitTicks do
				tk.BackgroundTransparency = 1 - alpha
			end
		elseif hitMarker.Visible then
			hitMarker.Visible = false
		end

		local ctx = GrabController.GetLookContext()

		if ctx.Kind == "Scrap" then
			crosshair.Size = UDim2.fromOffset(10, 10)
			crosshair.BackgroundColor3 = C.Bright

			hpTrack.Visible = false
			targetFrame.Size = UDim2.fromOffset(276, 32)
			targetLabel.TextColor3 = C.Bright
			targetLabel.Text = if isTouch then "> [TAP] เก็บ Scrap เข้าตัว" else "> [E ค้าง] ดูดเก็บ Scrap รอบตัว"
			showTargetPrompt("Scrap", ctx.Target, C.Amber)

			mobileActionBtn.Visible = isTouch
			mobileActionBtn.Text = "> COLLECT SCRAP"
			mobileActionBtn.BackgroundColor3 = C.Bright
			return
		end

		if ctx.Kind == "TrashCube" then
			crosshair.Size = UDim2.fromOffset(10, 10)
			crosshair.BackgroundColor3 = C.Cube

			hpTrack.Visible = false
			targetFrame.Size = UDim2.fromOffset(290, 32)
			targetLabel.TextColor3 = C.Cube
			targetLabel.Text = if isTouch then "> [TAP] เก็บก้อนขยะเข้ากระเป๋า" else "> [E] เก็บก้อนขยะเข้ากระเป๋า"
			showTargetPrompt("TrashCube", ctx.Target, C.Cube)

			mobileActionBtn.Visible = isTouch
			mobileActionBtn.Text = "> GRAB CUBE"
			mobileActionBtn.BackgroundColor3 = C.Cube
			return
		end

		if ctx.Kind == "GridStation" then
			crosshair.Size = UDim2.fromOffset(10, 10)
			crosshair.BackgroundColor3 = C.Cash

			hpTrack.Visible = false
			targetFrame.Size = UDim2.fromOffset(336, 32)
			targetLabel.TextColor3 = C.Cash
			targetLabel.Text = if isTouch
				then string.format("> [TAP] ขาย & ต่อก้อน (L%d | %d)", gridLayer, gridPlaced)
				else string.format("> [E] ขาย & ต่อก้อน (L%d | %d)", gridLayer, gridPlaced)
			showTargetPrompt("GridStation", ctx.Target, C.Cash)

			mobileActionBtn.Visible = isTouch
			mobileActionBtn.Text = "> SELL & STACK"
			mobileActionBtn.BackgroundColor3 = C.Cash
			return
		end

		if ctx.Kind == "CompactorFar" then
			crosshair.Size = UDim2.fromOffset(8, 8)
			crosshair.BackgroundColor3 = C.Amber

			hpTrack.Visible = false
			targetFrame.Size = UDim2.fromOffset(336, 32)
			targetLabel.TextColor3 = C.Amber
			targetLabel.Text = "> เดินไปด้านหน้าเครื่องบีบเพื่อใส่ขยะ!"
			showTargetPrompt("CompactorFar", ctx.Target, C.Amber)
			mobileActionBtn.Visible = false
			return
		end

		if ctx.Kind == "Compactor" then
			local compBusy = compactorState == "Compacting" or compactorStored >= compactorCapacity
			crosshair.Size = UDim2.fromOffset(10, 10)
			crosshair.BackgroundColor3 = if compBusy then C.Alert else C.Bright

			hpTrack.Visible = false
			targetFrame.Size = UDim2.fromOffset(if compBusy then 320 else 296, 32)
			targetLabel.TextColor3 = if compBusy then C.Alert else C.Bright
			targetLabel.Text = if compBusy
				then "> [BUSY] กำลังบีบขยะ... รอสักครู่!"
				elseif isTouch then string.format("> [TAP] ใส่ขยะ (%d/%d)", compactorStored, compactorCapacity)
				else string.format("> [E] ใส่ขยะ (%d/%d)", compactorStored, compactorCapacity)
			showTargetPrompt("Compactor", ctx.Target, if compBusy then C.Alert else C.Amber)

			mobileActionBtn.Visible = isTouch
			mobileActionBtn.Text = if compBusy then "> CRUSHING..." else "> FEED HOPPER"
			mobileActionBtn.BackgroundColor3 = if compBusy then C.Alert else C.Bright
			return
		end

		if ctx.Kind == "PowerDock" then
			crosshair.Size = UDim2.fromOffset(10, 10)
			crosshair.BackgroundColor3 = C.Cash

			hpTrack.Visible = false
			targetFrame.Size = UDim2.fromOffset(296, 32)
			targetLabel.TextColor3 = C.Cash
			targetLabel.Text = if isTouch
				then "> [TAP] เปิดร้านอัปเกรด (UPGRADES)"
				else "> [E] เปิดร้านอัปเกรด (POWER DOCK)"
			showTargetPrompt("PowerDock", ctx.Target, C.Cash)

			mobileActionBtn.Visible = isTouch
			mobileActionBtn.Text = "> UPGRADES"
			mobileActionBtn.BackgroundColor3 = C.Cash
			return
		end

		mobileActionBtn.Visible = false

		local hoveredTrash = PunchController.GetHoveredTrash()
		if hoveredTrash then
			local hp = (hoveredTrash:GetAttribute("HP") :: number?) or 0
			local maxHp = (hoveredTrash:GetAttribute("MaxHP") :: number?) or 1
			local displayName = (hoveredTrash:GetAttribute("DisplayName") :: string?) or hoveredTrash.Name

			crosshair.Size = UDim2.fromOffset(10, 10)
			crosshair.BackgroundColor3 = C.Bright

			hpTrack.Visible = true
			targetFrame.Size = UDim2.fromOffset(276, 48)
			targetLabel.TextColor3 = C.Bright
			targetLabel.Text = string.format("%s [%d/%d]", string.upper(displayName), hp, maxHp)
			hpFill.Size = UDim2.fromScale(math.clamp(hp / math.max(maxHp, 1), 0, 1), 1)
			showTargetPrompt("Trash", hoveredTrash, C.Amber)
			return
		end

		lastPromptKey = ""
		lastPromptTarget = nil
		crosshair.Size = UDim2.fromOffset(6, 6)
		crosshair.BackgroundColor3 = C.Amber
		targetFrame.Visible = false
	end)
end

return HUDController
