--!strict

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Network = require(Shared:WaitForChild("Network"))
local RetroTheme = require(Shared:WaitForChild("RetroTheme"))
local ScrapLoopMath = require(Shared:WaitForChild("ScrapLoopMath"))
local UpgradeConfig = require(Shared:WaitForChild("UpgradeConfig"))

local PunchController = require(script.Parent:WaitForChild("PunchController"))
local GrabController = require(script.Parent:WaitForChild("GrabController"))
local SfxPlayer = require(script.Parent:WaitForChild("SfxPlayer"))
local ClassVfxController = require(script.Parent:WaitForChild("ClassVfxController"))

local COMPACTOR_STEAM_TEXTURE = "rbxassetid://118454347940956"

local UPGRADE_ICON_MAP: { [UpgradeConfig.UpgradeId]: string } = {
	Power = RetroTheme.Icons.Power,
	ScrapBag = RetroTheme.Icons.Scrap,
	CubeRack = RetroTheme.Icons.Cube,
	Magnet = RetroTheme.Icons.Magnet,
	Turbo = RetroTheme.Icons.Turbo,
	Crusher = RetroTheme.Icons.Compactor,
	Battery = RetroTheme.Icons.Power,
	PowerSaver = RetroTheme.Icons.Turbo,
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

local function createAbilityHud(gui: ScreenGui, scalePanel: (GuiObject) -> ()): () -> ()
	local C = RetroTheme.Colors
	-- Bottom-Center Class Awakening / SCRAP BARRAGE indicator (big [F] key + cooldown)
	local barrageHudPill = Instance.new("Frame")
	barrageHudPill.Name = "BarrageHudPill"
	barrageHudPill.AnchorPoint = Vector2.new(0.5, 1)
	barrageHudPill.Position = UDim2.new(0.5, 0, 1, -16)
	barrageHudPill.Size = UDim2.fromOffset(396, 36)
	barrageHudPill.Visible = false
	barrageHudPill.ZIndex = 6
	barrageHudPill.Parent = gui
	scalePanel(barrageHudPill)
	local barragePillStroke = RetroTheme.StylePanel(barrageHudPill, C.Amber, C.Bg, 0.14)
	RetroTheme.AddCornerTicks(barrageHudPill, C.Bright, 3)

	local barrageHudLbl = Instance.new("TextLabel")
	barrageHudLbl.Name = "BarrageHudLabel"
	barrageHudLbl.Size = UDim2.fromScale(1, 1)
	barrageHudLbl.BackgroundTransparency = 1
	barrageHudLbl.Font = RetroTheme.Fonts.Pixel
	barrageHudLbl.TextSize = 14
	barrageHudLbl.RichText = true
	barrageHudLbl.TextColor3 = C.Bright
	barrageHudLbl.Text = 'PRESS <font size="22" color="rgb(255,206,56)">[F]</font>  SCRAP BARRAGE READY'
	barrageHudLbl.ZIndex = 7
	barrageHudLbl.Parent = barrageHudPill
	-- loading bar behind the text: drains while active, refills while recharging
	local barrageFill = Instance.new("Frame")
	barrageFill.Name = "BarrageFill"
	barrageFill.BorderSizePixel = 0
	barrageFill.BackgroundColor3 = C.Amber
	barrageFill.BackgroundTransparency = 0.35
	barrageFill.Size = UDim2.fromScale(0, 1)
	barrageFill.ZIndex = 6
	barrageFill.Parent = barrageHudPill

	return function()
		local playerStats = UpgradeConfig.GetPlayerStats(localPlayer)
		local barrageActive = localPlayer:GetAttribute("AbilityActive") == true
		-- Show the ability and its cooldown for Fighter and Void.
		local abilityClass = UpgradeConfig.GetEquippedClass(localPlayer)
		local abilityDef = ScrapLoopMath.CLASS_DEFS[abilityClass]
		local abilityTitle = abilityDef.BarrageTitle or abilityDef.SkillName
		local abilityUnlocked = if abilityClass == "Fighter"
			then playerStats.BarrageUnlocked
			else UpgradeConfig.IsClassOwned(localPlayer, abilityClass)
		local abilityDur = (localPlayer:GetAttribute("AbilityDuration") :: number?) or Config.BARRAGE_MAX_DURATION
		local abilityCd = (localPlayer:GetAttribute("AbilityCooldown") :: number?) or Config.BARRAGE_COOLDOWN
		local abilityKey = if abilityClass == "Fighter" then "[G]" else "[F]"
		barrageHudPill.Visible = abilityClass == "Fighter" or abilityClass == "Void"
		barrageHudPill.Position = UDim2.new(0.5, 0, 1, if abilityClass == "Fighter" then -56 else -16)
		if not abilityUnlocked and abilityClass ~= "Fighter" then
			barrageHudLbl.Text = string.format(abilityKey .. " %s  LOCKED  BUY IN SHOP", abilityTitle)
			barrageHudLbl.TextColor3 = C.Dim
			barrageHudPill.BackgroundColor3 = C.Bg
			barragePillStroke.Color = C.Dim
			barrageFill.Size = UDim2.fromScale(0, 1)
		elseif not abilityUnlocked then
			local pwrLv = UpgradeConfig.GetLevel(localPlayer, "Power")
			barrageHudLbl.Text = string.format(abilityKey .. " %s  LOCKED  FIST LV %d/%d", abilityTitle, pwrLv, UpgradeConfig.DEFS.Power.MaxLevel)
			barrageHudLbl.TextColor3 = C.Dim
			barrageHudPill.BackgroundColor3 = C.Bg
			barragePillStroke.Color = C.Dim
			barrageFill.Size = UDim2.fromScale(math.clamp(pwrLv / UpgradeConfig.DEFS.Power.MaxLevel, 0, 1), 1)
			barrageFill.BackgroundColor3 = C.Dim
		else
			local nowT = workspace:GetServerTimeNow()
			local readyIn = ((localPlayer:GetAttribute("AbilityReadyAt") :: number?) or 0) - nowT
			local leftIn = ((localPlayer:GetAttribute("AbilityEndsAt") :: number?) or 0) - nowT
			barrageFill.Size = UDim2.fromScale(
				if barrageActive then math.clamp(leftIn / abilityDur, 0, 1)
					elseif readyIn > 0 then math.clamp(1 - readyIn / abilityCd, 0, 1)
					else 0,
				1
			)
			barrageFill.BackgroundColor3 = if barrageActive then C.Cash else C.Amber
			if barrageActive then
				barrageHudLbl.Text = "> " .. abilityTitle .. " ACTIVE!"
				barrageHudLbl.TextColor3 = C.Ink
				barrageHudPill.BackgroundColor3 = C.Bright
				barragePillStroke.Color = C.Cash
			elseif readyIn > 0 then
				barrageHudLbl.Text = string.format(abilityKey .. "  RECHARGING %.1fs", readyIn)
				barrageHudLbl.TextColor3 = C.Bright -- Dim text vanished on the amber fill
				barrageHudPill.BackgroundColor3 = C.Bg
				barragePillStroke.Color = C.Dim
			else
				barrageHudLbl.Text = 'PRESS <font size="22" color="rgb(255,206,56)">' .. abilityKey .. '</font>  ' .. abilityTitle .. " READY"
				barrageHudLbl.TextColor3 = C.Bright
				barrageHudPill.BackgroundColor3 = C.Bg
				barragePillStroke.Color = C.Amber
			end
		end
	end
end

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

	local hudScaleObjects: { UIScale } = {}
	local touchBtnScales: { UIScale } = {}
	local function attachScale(parent: GuiObject, list: { UIScale }): UIScale
		local sc = Instance.new("UIScale")
		sc.Parent = parent
		table.insert(list, sc)
		return sc
	end

	local invPos = UDim2.new(1, -20, 1, -18)
	local upgDockPos = UDim2.new(0, 20, 1, -18)
	local controlsPos = UDim2.fromOffset(20, 66)
	local summaryPos = UDim2.new(0.5, 0, 0, 86)
	local toastPos = UDim2.new(0.5, 0, 0.145, 0)
	local targetBasePos = UDim2.new(0.5, 0, 0.5, 24)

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
	Network.TrashDamaged.listen(function(data)
		local hitPos = data.position
		local cam = workspace.CurrentCamera
		local stats = UpgradeConfig.GetPlayerStats(localPlayer)
		local maxDist = if stats.PrimaryMode == "Projectile" then stats.ProjectileRange + 6 else Config.PUNCH_RANGE + 5
		if cam and typeof(hitPos) == "Vector3" and (cam.CFrame.Position - hitPos).Magnitude <= maxDist then
			task.delay(0.035, function()
				hitMarkerTimer = 0.13
			end)
		end
	end)

	-- CRT Target / Prompt Readout below crosshair
	local targetFrame = Instance.new("Frame")
	targetFrame.Name = "TargetPrompt"
	targetFrame.AnchorPoint = Vector2.new(0.5, 0)
	targetFrame.Position = targetBasePos
	targetFrame.Size = UDim2.fromOffset(296, 48)
	targetFrame.Visible = false
	targetFrame.Parent = gui
	attachScale(targetFrame, hudScaleObjects)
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
	local invContainer = Instance.new("Frame")
	invContainer.Name = "StatsCard"
	invContainer.AnchorPoint = Vector2.new(1, 1)
	invContainer.Position = invPos
	invContainer.Size = UDim2.fromOffset(386, 106)
	invContainer.BackgroundTransparency = 1
	invContainer.Parent = gui
	attachScale(invContainer, hudScaleObjects)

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
	invTabLabel.Size = UDim2.new(1, -166, 1, 0)
	invTabLabel.Position = UDim2.fromOffset(26, 0)
	invTabLabel.BackgroundTransparency = 1
	invTabLabel.Font = RetroTheme.Fonts.Mono
	invTabLabel.TextSize = 14
	invTabLabel.TextXAlignment = Enum.TextXAlignment.Left
	invTabLabel.TextColor3 = C.Ink
	invTabLabel.Text = "/ INVENTORY: _"
	invTabLabel.ZIndex = 5
	invTabLabel.Parent = invTab

	local audioToggleBtn = Instance.new("TextButton")
	audioToggleBtn.Name = "AudioConfigButton"
	audioToggleBtn.AnchorPoint = Vector2.new(1, 0.5)
	audioToggleBtn.Position = UDim2.new(1, -78, 0.5, 0)
	audioToggleBtn.Size = UDim2.fromOffset(58, 16)
	audioToggleBtn.BackgroundColor3 = C.Ink
	audioToggleBtn.BorderSizePixel = 0
	audioToggleBtn.Font = RetroTheme.Fonts.Mono
	audioToggleBtn.TextSize = 12
	audioToggleBtn.TextColor3 = C.Bright
	audioToggleBtn.Text = if isTouch then "VOL" else "[O] VOL"
	audioToggleBtn.ZIndex = 6
	audioToggleBtn.Parent = invTab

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
	musicToggleBtn.Text = if isTouch then "BGM:ON" else "[M] BGM:ON"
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

	local invSlots: { Frame } = {}
	local invIcons: { ImageLabel } = {}
	local invValLabels: { TextLabel } = {}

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

		table.insert(invSlots, slot)
		table.insert(invIcons, icon)
		table.insert(invValLabels, valLbl)

		return slot, valLbl, barFill
	end

	local _, scrapValueLbl, scrapMiniFill = buildInvSlot(1, "SlotScrap", RetroTheme.Icons.Scrap, "0/15", C.Bright)
	local _, cubeValueLbl, cubeMiniFill = buildInvSlot(2, "SlotCube", RetroTheme.Icons.Cube, "0/6", C.Cube)
	local _, compValueLbl, compMiniFill = buildInvSlot(3, "SlotCompactor", RetroTheme.Icons.Compactor, "0/" .. tostring(Config.COMPACTOR_CAPACITY), C.Amber)
	local _, cashValueLbl, cashMiniFill = buildInvSlot(4, "SlotCash", RetroTheme.Icons.Cash, "$0", C.Cash)
	cashMiniFill.Size = UDim2.fromScale(1, 1)

	-- Bottom-Left Compact Upgrade Card ("/ UPGRADES:") modeled after ref abilities slot
	local upgradeDockBtn = Instance.new("TextButton")
	upgradeDockBtn.Name = "UpgradeDockButton"
	upgradeDockBtn.AnchorPoint = Vector2.new(0, 1)
	upgradeDockBtn.Position = upgDockPos
	upgradeDockBtn.Size = UDim2.fromOffset(204, 96)
	upgradeDockBtn.BackgroundTransparency = 1
	upgradeDockBtn.Text = ""
	upgradeDockBtn.ZIndex = 3
	upgradeDockBtn.Parent = gui
	attachScale(upgradeDockBtn, hudScaleObjects)

	local upgTab = Instance.new("Frame")
	upgTab.Size = UDim2.new(1, 0, 0, 22)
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
	upgTabLbl.Text = "/ UPGRADES:"
	upgTabLbl.ZIndex = 5
	upgTabLbl.Parent = upgTab

	local upgBody = Instance.new("Frame")
	upgBody.Name = "UpgradeDockBody"
	upgBody.Position = UDim2.fromOffset(0, 22)
	upgBody.Size = UDim2.new(1, 0, 1, -22)
	upgBody.ZIndex = 2
	upgBody.Parent = upgradeDockBtn
	RetroTheme.StylePanel(upgBody, C.Amber, C.Bg, 0.14)
	RetroTheme.AddCornerTicks(upgBody, C.Bright, 3)
	RetroTheme.AddScanlines(upgBody, 8, 0.85)

	local upgBodyIcon = makePixelIcon(upgBody, RetroTheme.Icons.Power, 44, UDim2.fromOffset(12, 14), 5)

	local upgBtnTitle = Instance.new("TextLabel")
	upgBtnTitle.Size = UDim2.new(1, -68, 0, 32)
	upgBtnTitle.Position = UDim2.fromOffset(64, 8)
	upgBtnTitle.BackgroundTransparency = 1
	upgBtnTitle.Font = RetroTheme.Fonts.Pixel
	upgBtnTitle.TextSize = 16
	upgBtnTitle.TextXAlignment = Enum.TextXAlignment.Left
	upgBtnTitle.TextColor3 = C.Bright
	upgBtnTitle.RichText = true
	-- the shortcut key is the loudest thing on the card: big, gold, thick ink outline (no keyboard on touch)
	upgBtnTitle.Text = if isTouch then "UPGRADE" else '<font size="30" color="rgb(255,206,56)">[U]</font> UPGRADE'
	upgBtnTitle.ZIndex = 5
	upgBtnTitle.Parent = upgBody
	local upgBtnTitleStroke = Instance.new("UIStroke")
	upgBtnTitleStroke.Thickness = 2
	upgBtnTitleStroke.Color = C.Ink
	upgBtnTitleStroke.Parent = upgBtnTitle

	local upgBtnSub = Instance.new("TextLabel")
	upgBtnSub.Size = UDim2.new(1, -68, 0, 20)
	upgBtnSub.Position = UDim2.fromOffset(64, 42)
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
	attachScale(matchPanel, hudScaleObjects)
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

	-- Bottom-Center Class Skill [F] Slot & Cooldown Indicator
	local skillHudPill = Instance.new("Frame")
	skillHudPill.Name = "ClassSkillHudPill"
	skillHudPill.AnchorPoint = Vector2.new(0.5, 1)
	skillHudPill.Position = UDim2.new(0.5, 0, 1, -16)
	skillHudPill.Size = UDim2.fromOffset(396, 36)
	skillHudPill.ZIndex = 6
	skillHudPill.Parent = gui
	attachScale(skillHudPill, hudScaleObjects)
	local skillPillStroke = RetroTheme.StylePanel(skillHudPill, C.Amber, C.Bg, 0.14)
	RetroTheme.AddCornerTicks(skillHudPill, C.Bright, 3)

	local skillHudLbl = Instance.new("TextLabel")
	skillHudLbl.Name = "ClassSkillHudLabel"
	skillHudLbl.Position = UDim2.fromOffset(10, 2)
	skillHudLbl.Size = UDim2.new(1, -20, 0, 20)
	skillHudLbl.BackgroundTransparency = 1
	skillHudLbl.Font = RetroTheme.Fonts.Pixel
	skillHudLbl.TextSize = 13
	skillHudLbl.TextColor3 = C.Bright
	skillHudLbl.Text = "> [F] FIGHTER // ORA STAND RUSH [READY]"
	skillHudLbl.ZIndex = 7
	skillHudLbl.Parent = skillHudPill

	local skillCdTrack = Instance.new("Frame")
	skillCdTrack.Position = UDim2.fromOffset(10, 24)
	skillCdTrack.Size = UDim2.new(1, -20, 0, 6)
	skillCdTrack.BackgroundColor3 = C.Track
	skillCdTrack.BorderSizePixel = 0
	skillCdTrack.ZIndex = 7
	skillCdTrack.Parent = skillHudPill

	local skillCdFill = Instance.new("Frame")
	skillCdFill.Size = UDim2.fromScale(1, 1)
	skillCdFill.BackgroundColor3 = C.Cash
	skillCdFill.BorderSizePixel = 0
	skillCdFill.ZIndex = 8
	skillCdFill.Parent = skillCdTrack
	local refreshAbilityHud = createAbilityHud(gui, function(panel)
		attachScale(panel, hudScaleObjects)
	end)

	-- End-of-Run Summary Card (shown when yard cleared or timer ends)
	local summaryCard = Instance.new("Frame")
	summaryCard.Name = "MatchSummaryCard"
	summaryCard.AnchorPoint = Vector2.new(0.5, 0)
	summaryCard.Position = summaryPos
	summaryCard.Size = UDim2.fromOffset(440, 206)
	summaryCard.Visible = false
	summaryCard.ZIndex = 10
	summaryCard.Parent = gui
	attachScale(summaryCard, hudScaleObjects)
	RetroTheme.StylePanel(summaryCard, C.Cash, C.Bg, 0.06)
	RetroTheme.AddCornerTicks(summaryCard, C.Bright, 4)
	RetroTheme.AddScanlines(summaryCard, 12, 0.86)

	local summaryHeader = RetroTheme.AddHeaderSlab(summaryCard, "> SHIFT_COMPLETE // REPORT", 24)
	summaryHeader.TextSize = 14

	local summaryStatsLbl = Instance.new("TextLabel")
	summaryStatsLbl.Name = "SummaryStats"
	summaryStatsLbl.Position = UDim2.fromOffset(14, 30)
	summaryStatsLbl.Size = UDim2.new(1, -28, 0, 118)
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

	local nextShiftBtn = Instance.new("TextButton")
	nextShiftBtn.Name = "NextShiftButton"
	nextShiftBtn.Position = UDim2.fromOffset(14, 154)
	nextShiftBtn.Size = UDim2.fromOffset(152, 38)
	nextShiftBtn.BackgroundColor3 = C.Cash
	nextShiftBtn.BorderSizePixel = 0
	nextShiftBtn.Font = RetroTheme.Fonts.Pixel
	nextShiftBtn.TextSize = 14
	nextShiftBtn.TextColor3 = C.Ink
	nextShiftBtn.Text = "> NEXT SHIFT"
	nextShiftBtn.ZIndex = 12
	nextShiftBtn.Parent = summaryCard
	local nextShiftStroke = Instance.new("UIStroke")
	nextShiftStroke.Color = C.Bright
	nextShiftStroke.Thickness = 2
	nextShiftStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	nextShiftStroke.Parent = nextShiftBtn

	local replayBtn = Instance.new("TextButton")
	replayBtn.Name = "ReplayRunButton"
	replayBtn.Position = UDim2.fromOffset(174, 154)
	replayBtn.Size = UDim2.fromOffset(132, 38)
	replayBtn.BackgroundColor3 = C.Amber
	replayBtn.BorderSizePixel = 0
	replayBtn.Font = RetroTheme.Fonts.Pixel
	replayBtn.TextSize = 13
	replayBtn.TextColor3 = C.Ink
	replayBtn.Text = "> RETRY"
	replayBtn.ZIndex = 12
	replayBtn.Parent = summaryCard
	local replayStroke = Instance.new("UIStroke")
	replayStroke.Color = C.Bright
	replayStroke.Thickness = 2
	replayStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	replayStroke.Parent = replayBtn

	local hideSummaryBtn = Instance.new("TextButton")
	hideSummaryBtn.Name = "HideSummaryButton"
	hideSummaryBtn.Position = UDim2.fromOffset(314, 154)
	hideSummaryBtn.Size = UDim2.fromOffset(112, 38)
	hideSummaryBtn.BackgroundColor3 = C.Track
	hideSummaryBtn.BorderSizePixel = 0
	hideSummaryBtn.Font = RetroTheme.Fonts.Mono
	hideSummaryBtn.TextSize = 13
	hideSummaryBtn.TextColor3 = C.Bright
	hideSummaryBtn.Text = "[X] TOWER"
	hideSummaryBtn.ZIndex = 12
	hideSummaryBtn.Parent = summaryCard
	local hideSummaryStroke = Instance.new("UIStroke")
	hideSummaryStroke.Color = C.Dim
	hideSummaryStroke.Thickness = 2
	hideSummaryStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	hideSummaryStroke.Parent = hideSummaryBtn

	nextShiftBtn.Activated:Connect(function()
		SfxPlayer.Play("UiClick")
		summaryCard.Visible = false
		Network.RequestNextShift.send(nil)
	end)
	replayBtn.Activated:Connect(function()
		SfxPlayer.Play("UiClick")
		summaryCard.Visible = false
		Network.RequestRestartMatch.send(nil)
	end)
	hideSummaryBtn.Activated:Connect(function()
		SfxPlayer.Play("UiClick")
		summaryCard.Visible = false
	end)

	-- Top-Left CRT Controls Card (kept clear below Roblox topbar >= 64px)
	local controlsCard = Instance.new("Frame")
	controlsCard.Name = "ControlsTerminal"
	controlsCard.Position = controlsPos
	controlsCard.Size = UDim2.fromOffset(396, 142)
	controlsCard.ZIndex = 9
	controlsCard.Parent = gui
	attachScale(controlsCard, hudScaleObjects)
	RetroTheme.StylePanel(controlsCard, C.Dim, C.Bg, 0.08)
	RetroTheme.AddCornerTicks(controlsCard, C.Amber, 3)
	RetroTheme.AddScanlines(controlsCard, 16, 0.87)

	RetroTheme.AddHeaderSlab(controlsCard, "> CMD // FIELD_OPS", 20)

	local closeControlsBtn = Instance.new("TextButton")
	closeControlsBtn.Name = "CloseControlsButton"
	closeControlsBtn.AnchorPoint = Vector2.new(1, 0)
	closeControlsBtn.Position = UDim2.fromScale(1, 0)
	closeControlsBtn.Size = UDim2.fromOffset(if isTouch then 44 else 30, 20)
	closeControlsBtn.BackgroundColor3 = C.Ink
	closeControlsBtn.BorderSizePixel = 0
	closeControlsBtn.Font = RetroTheme.Fonts.Mono
	closeControlsBtn.TextSize = 14
	closeControlsBtn.TextColor3 = C.Bright
	closeControlsBtn.Text = "[X]"
	closeControlsBtn.ZIndex = 10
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
		then "> [PUNCH/BOLT] โจมตีกองขยะ | [SKILL] ใช้สกิลคลาส\n> [ปุ่ม ACTION ค้าง] ดูด Scrap / ใส่เครื่องบีบ\n> [จุดขาย] วางก้อนบน Grid สูงขึ้นเรื่อยๆ!\n> แตะ UPGRADES มุมซ้ายบนเพื่ออัปเกรด"
		else "> [LMB]  โจมตี / ยิงพลัง (Gojo) -> ดรอป Scrap\n> [F]    ใช้สกิล Class (Stand Rush / Blackhole / Purple / Void)\n> [G]    Scrap Barrage (Fighter พลังหมัดเต็ม)\n> [E]    ดูดเก็บ Scrap / ใส่เครื่องบีบ / ขาย\n> [U]    เปิดร้านอัปเกรด & เลือก Class\n> [H]    ปิด/เปิดคู่มือ  |  [ALT] ปลดล็อกเมาส์"
	controlsText.ZIndex = 10
	controlsText.Parent = controlsCard

	local helpToggleBtn = Instance.new("TextButton")
	helpToggleBtn.Name = "HelpToggleBadge"
	helpToggleBtn.Position = controlsPos
	helpToggleBtn.Size = UDim2.fromOffset(if isTouch then 104 else 118, 26)
	helpToggleBtn.Font = RetroTheme.Fonts.Mono
	helpToggleBtn.TextSize = 14
	helpToggleBtn.TextColor3 = C.Bright
	helpToggleBtn.Text = if isTouch then "> [?] CMD" else "> [H] CMD"
	helpToggleBtn.Visible = false
	helpToggleBtn.ZIndex = 5
	helpToggleBtn.Parent = gui
	attachScale(helpToggleBtn, hudScaleObjects)
	RetroTheme.StylePanel(helpToggleBtn, C.Amber, C.Bg, 0.14)
	RetroTheme.AddCornerTicks(helpToggleBtn, C.Bright, 3)

	local controlsOpen = not isTouch
	local function setControlsOpen(open: boolean)
		if controlsOpen == open then
			return
		end
		controlsOpen = open
		SfxPlayer.Play("UiClick", if open then 1.0 else 0.92, 0.8)
		if open then
			helpToggleBtn.Visible = false
			RetroTheme.PlayGlitchIn(controlsCard, controlsPos, 0.08, C.Dim)
		else
			controlsCard.Visible = false
			RetroTheme.PlayGlitchIn(helpToggleBtn, controlsPos, 0.14, C.Amber)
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

	local shopHeader = RetroTheme.AddHeaderSlab(shopModal, "> SYS // POWER_DOCK_UPGRADES", 26)
	shopHeader.TextSize = 15

	local shopCashLabel = Instance.new("TextLabel")
	shopCashLabel.AnchorPoint = Vector2.new(1, 0)
	shopCashLabel.Position = UDim2.new(1, if isTouch then -54 else -40, 0, 0)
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
	closeShopBtn.Size = UDim2.fromOffset(if isTouch then 48 else 34, 26)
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
	statusTabBtn.Size = UDim2.fromOffset(128, 28)
	statusTabBtn.Position = UDim2.fromOffset(0, 0)
	statusTabBtn.BorderSizePixel = 0
	statusTabBtn.Font = RetroTheme.Fonts.Pixel
	statusTabBtn.TextSize = 12
	statusTabBtn.Text = string.format("[1] STATS (%d)", #UpgradeConfig.ORDER)
	statusTabBtn.ZIndex = 14
	statusTabBtn.Parent = tabBar
	local statusTabStroke = Instance.new("UIStroke")
	statusTabStroke.Thickness = 2
	statusTabStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	statusTabStroke.Parent = statusTabBtn

	local abilityTabBtn = Instance.new("TextButton")
	abilityTabBtn.Name = "TabAbility"
	abilityTabBtn.Size = UDim2.fromOffset(122, 28)
	abilityTabBtn.Position = UDim2.fromOffset(136, 0)
	abilityTabBtn.BorderSizePixel = 0
	abilityTabBtn.Font = RetroTheme.Fonts.Pixel
	abilityTabBtn.TextSize = 12
	abilityTabBtn.Text = string.format("[2] BOTS (%d)", #UpgradeConfig.ABILITY_ORDER)
	abilityTabBtn.ZIndex = 14
	abilityTabBtn.Parent = tabBar
	local abilityTabStroke = Instance.new("UIStroke")
	abilityTabStroke.Thickness = 2
	abilityTabStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	abilityTabStroke.Parent = abilityTabBtn

	local fistTabBtn = Instance.new("TextButton")
	fistTabBtn.Name = "TabFists"
	fistTabBtn.Size = UDim2.fromOffset(122, 28)
	fistTabBtn.Position = UDim2.fromOffset(266, 0)
	fistTabBtn.BorderSizePixel = 0
	fistTabBtn.Font = RetroTheme.Fonts.Pixel
	fistTabBtn.TextSize = 12
	fistTabBtn.Text = string.format("[3] FISTS (%d)", #ScrapLoopMath.FIST_ORDER)
	fistTabBtn.ZIndex = 14
	fistTabBtn.Parent = tabBar
	local fistTabStroke = Instance.new("UIStroke")
	fistTabStroke.Thickness = 2
	fistTabStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	fistTabStroke.Parent = fistTabBtn

	local dexTabBtn = Instance.new("TextButton")
	dexTabBtn.Name = "TabScrapdex"
	dexTabBtn.Size = UDim2.fromOffset(134, 28)
	dexTabBtn.Position = UDim2.fromOffset(396, 0)
	dexTabBtn.BorderSizePixel = 0
	dexTabBtn.Font = RetroTheme.Fonts.Pixel
	dexTabBtn.TextSize = 12
	dexTabBtn.Text = "[4] SCRAPDEX"
	dexTabBtn.ZIndex = 14
	dexTabBtn.Parent = tabBar
	local dexTabStroke = Instance.new("UIStroke")
	dexTabStroke.Thickness = 2
	dexTabStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	dexTabStroke.Parent = dexTabBtn

	local classTabBtn = Instance.new("TextButton")
	classTabBtn.Name = "TabClasses"
	classTabBtn.Size = UDim2.fromOffset(142, 28)
	classTabBtn.Position = UDim2.fromOffset(538, 0)
	classTabBtn.BorderSizePixel = 0
	classTabBtn.Font = RetroTheme.Fonts.Pixel
	classTabBtn.TextSize = 12
	classTabBtn.Text = string.format("[5] CLASS (%d)", #ScrapLoopMath.CLASS_ORDER)
	classTabBtn.ZIndex = 14
	classTabBtn.Parent = tabBar
	local classTabStroke = Instance.new("UIStroke")
	classTabStroke.Thickness = 2
	classTabStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	classTabStroke.Parent = classTabBtn

	local statusGridHolder = Instance.new("ScrollingFrame")
	statusGridHolder.Name = "StatusGridHolder"
	statusGridHolder.Size = UDim2.new(1, -24, 1, -74)
	statusGridHolder.Position = UDim2.fromOffset(12, 68)
	statusGridHolder.BackgroundTransparency = 1
	statusGridHolder.BorderSizePixel = 0
	statusGridHolder.CanvasSize = UDim2.new()
	statusGridHolder.AutomaticCanvasSize = Enum.AutomaticSize.Y
	statusGridHolder.ScrollBarThickness = 5
	statusGridHolder.ScrollBarImageColor3 = C.Amber
	statusGridHolder.TopImage = "rbxasset://textures/ui/Scroll/scroll-middle.png"
	statusGridHolder.BottomImage = "rbxasset://textures/ui/Scroll/scroll-middle.png"
	statusGridHolder.ZIndex = 13
	statusGridHolder.Parent = shopModal

	local gridLayout = Instance.new("UIGridLayout")
	gridLayout.CellSize = UDim2.fromOffset(326, 124)
	gridLayout.CellPadding = UDim2.fromOffset(12, 12)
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
	botBannerTitle.Text = "> SCRAPBOT SQUAD // UP TO 3 BOTS PER PLAYER"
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
	botBannerDesc.Text = "Auto-collects dropped scrap (or chips junk piles) and feeds the front of the Compactor. Upgrade Squad size up to 3 Bots!"
	botBannerDesc.ZIndex = 15
	botBannerDesc.Parent = botInfoBanner

	-- Tab 3: Fist Gear Holder
	local fistGridHolder = Instance.new("ScrollingFrame")
	fistGridHolder.Name = "FistGridHolder"
	fistGridHolder.Size = UDim2.new(1, -24, 1, -74)
	fistGridHolder.Position = UDim2.fromOffset(12, 68)
	fistGridHolder.BackgroundTransparency = 1
	fistGridHolder.BorderSizePixel = 0
	fistGridHolder.CanvasSize = UDim2.new()
	fistGridHolder.AutomaticCanvasSize = Enum.AutomaticSize.Y
	fistGridHolder.ScrollBarThickness = 5
	fistGridHolder.ScrollBarImageColor3 = C.Amber
	fistGridHolder.Visible = false
	fistGridHolder.ZIndex = 13
	fistGridHolder.Parent = shopModal

	local fistLayout = Instance.new("UIGridLayout")
	fistLayout.CellSize = UDim2.fromOffset(326, 174)
	fistLayout.CellPadding = UDim2.fromOffset(12, 12)
	fistLayout.SortOrder = Enum.SortOrder.LayoutOrder
	fistLayout.Parent = fistGridHolder

	-- Tab 4: Scrapdex Holder
	local dexPanel = Instance.new("Frame")
	dexPanel.Name = "ScrapdexPanel"
	dexPanel.Size = UDim2.new(1, -24, 1, -74)
	dexPanel.Position = UDim2.fromOffset(12, 68)
	dexPanel.BackgroundTransparency = 1
	dexPanel.Visible = false
	dexPanel.ZIndex = 13
	dexPanel.Parent = shopModal

	local dexBonusLabel = Instance.new("TextLabel")
	dexBonusLabel.Size = UDim2.new(1, 0, 0, 26)
	dexBonusLabel.BackgroundColor3 = C.Track
	dexBonusLabel.BorderSizePixel = 0
	dexBonusLabel.Font = RetroTheme.Fonts.Pixel
	dexBonusLabel.TextSize = 14
	dexBonusLabel.TextColor3 = C.Cash
	dexBonusLabel.Text = "> SCRAPDEX BONUS: +5% CUBE CASH PER DISCOVERY"
	dexBonusLabel.ZIndex = 14
	dexBonusLabel.Parent = dexPanel

	local dexGridHolder = Instance.new("ScrollingFrame")
	dexGridHolder.Position = UDim2.fromOffset(0, 34)
	dexGridHolder.Size = UDim2.new(1, 0, 1, -34)
	dexGridHolder.BackgroundTransparency = 1
	dexGridHolder.BorderSizePixel = 0
	dexGridHolder.CanvasSize = UDim2.new()
	dexGridHolder.AutomaticCanvasSize = Enum.AutomaticSize.Y
	dexGridHolder.ScrollBarThickness = 5
	dexGridHolder.ScrollBarImageColor3 = C.Amber
	dexGridHolder.ZIndex = 13
	dexGridHolder.Parent = dexPanel

	local dexLayout = Instance.new("UIGridLayout")
	dexLayout.CellSize = UDim2.fromOffset(320, 108)
	dexLayout.CellPadding = UDim2.fromOffset(12, 10)
	dexLayout.SortOrder = Enum.SortOrder.LayoutOrder
	dexLayout.Parent = dexGridHolder

	-- Tab 5: Classes Holder
	local classPanel = Instance.new("Frame")
	classPanel.Name = "ClassPanel"
	classPanel.Size = UDim2.new(1, -24, 1, -74)
	classPanel.Position = UDim2.fromOffset(12, 68)
	classPanel.BackgroundTransparency = 1
	classPanel.Visible = false
	classPanel.ZIndex = 13
	classPanel.Parent = shopModal

	local classGridHolder = Instance.new("ScrollingFrame")
	classGridHolder.Name = "ClassGridHolder"
	classGridHolder.Size = UDim2.new(1, 0, 1, -78)
	classGridHolder.Position = UDim2.fromOffset(0, 0)
	classGridHolder.BackgroundTransparency = 1
	classGridHolder.BorderSizePixel = 0
	classGridHolder.CanvasSize = UDim2.new()
	classGridHolder.AutomaticCanvasSize = Enum.AutomaticSize.Y
	classGridHolder.ScrollBarThickness = 5
	classGridHolder.ScrollBarImageColor3 = C.Amber
	classGridHolder.ZIndex = 13
	classGridHolder.Parent = classPanel

	local classLayout = Instance.new("UIGridLayout")
	classLayout.CellSize = UDim2.fromOffset(332, 232)
	classLayout.CellPadding = UDim2.fromOffset(12, 12)
	classLayout.SortOrder = Enum.SortOrder.LayoutOrder
	classLayout.Parent = classGridHolder

	local classBanner = Instance.new("Frame")
	classBanner.Name = "ClassInfoBanner"
	classBanner.AnchorPoint = Vector2.new(0, 1)
	classBanner.Position = UDim2.fromScale(0, 1)
	classBanner.Size = UDim2.new(1, 0, 0, 68)
	classBanner.ZIndex = 14
	classBanner.Parent = classPanel
	RetroTheme.StylePanel(classBanner, C.Dim, C.Bezel, 0.14)

	local classBannerTitle = Instance.new("TextLabel")
	classBannerTitle.Position = UDim2.fromOffset(12, 8)
	classBannerTitle.Size = UDim2.new(1, -24, 0, 20)
	classBannerTitle.BackgroundTransparency = 1
	classBannerTitle.Font = RetroTheme.Fonts.Pixel
	classBannerTitle.TextSize = 14
	classBannerTitle.TextXAlignment = Enum.TextXAlignment.Left
	classBannerTitle.TextColor3 = C.Amber
	classBannerTitle.Text = "> CLASS SYSTEM // [F] ACTIVE SKILL + UPGRADES"
	classBannerTitle.ZIndex = 15
	classBannerTitle.Parent = classBanner

	local classBannerDesc = Instance.new("TextLabel")
	classBannerDesc.Position = UDim2.fromOffset(12, 30)
	classBannerDesc.Size = UDim2.new(1, -24, 0, 32)
	classBannerDesc.BackgroundTransparency = 1
	classBannerDesc.Font = RetroTheme.Fonts.Mono
	classBannerDesc.TextSize = 13
	classBannerDesc.TextWrapped = true
	classBannerDesc.TextXAlignment = Enum.TextXAlignment.Left
	classBannerDesc.TextYAlignment = Enum.TextYAlignment.Top
	classBannerDesc.TextColor3 = C.Bright
	classBannerDesc.Text = "Press [F] for your class skill. Max Fighter Power to unlock Scrap Barrage [G]. Void throws a black hole."
	classBannerDesc.ZIndex = 15
	classBannerDesc.Parent = classBanner

	local activeTab: "Status" | "Ability" | "Fists" | "Scrapdex" | "Class" = "Status"
	local function setShopTab(tab: "Status" | "Ability" | "Fists" | "Scrapdex" | "Class")
		activeTab = tab
		statusGridHolder.Visible = (tab == "Status")
		abilityPanel.Visible = (tab == "Ability")
		fistGridHolder.Visible = (tab == "Fists")
		dexPanel.Visible = (tab == "Scrapdex")
		classPanel.Visible = (tab == "Class")

		local function styleTab(btn: TextButton, st: UIStroke, active: boolean)
			btn.BackgroundColor3 = if active then C.Amber else C.Track
			btn.TextColor3 = if active then C.Ink else C.Dim
			st.Color = if active then C.Bright else C.Dim
		end
		styleTab(statusTabBtn, statusTabStroke, tab == "Status")
		styleTab(abilityTabBtn, abilityTabStroke, tab == "Ability")
		styleTab(fistTabBtn, fistTabStroke, tab == "Fists")
		styleTab(dexTabBtn, dexTabStroke, tab == "Scrapdex")
		styleTab(classTabBtn, classTabStroke, tab == "Class")
	end
	statusTabBtn.Activated:Connect(function()
		SfxPlayer.Play("UiClick")
		setShopTab("Status")
	end)
	abilityTabBtn.Activated:Connect(function()
		SfxPlayer.Play("UiClick")
		setShopTab("Ability")
	end)
	fistTabBtn.Activated:Connect(function()
		SfxPlayer.Play("UiClick")
		setShopTab("Fists")
	end)
	dexTabBtn.Activated:Connect(function()
		SfxPlayer.Play("UiClick")
		setShopTab("Scrapdex")
	end)
	classTabBtn.Activated:Connect(function()
		SfxPlayer.Play("UiClick")
		setShopTab("Class")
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

	local function createUpgradeCard(parentHolder: GuiObject, idx: number, id: UpgradeConfig.UpgradeId)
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
			Network.BuyUpgrade.send({ id = id })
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

	type FistCardRefs = {
		Def: ScrapLoopMath.FistDef,
		StatusLbl: TextLabel,
		ActionBtn: TextButton,
		ActionStroke: UIStroke,
	}
	local fistCards: { [ScrapLoopMath.FistId]: FistCardRefs } = {}
	for idx, fid in ScrapLoopMath.FIST_ORDER do
		local def = ScrapLoopMath.FIST_DEFS[fid]
		local card = Instance.new("Frame")
		card.Name = "FistCard_" .. fid
		card.LayoutOrder = idx
		card.ZIndex = 14
		card.Parent = fistGridHolder
		RetroTheme.StylePanel(card, C.Dim, C.Bezel, 0.14)

		local swatch = Instance.new("Frame")
		swatch.Position = UDim2.fromOffset(10, 12)
		swatch.Size = UDim2.fromOffset(32, 32)
		swatch.BackgroundColor3 = Color3.fromRGB(def.GloveColorRGB[1], def.GloveColorRGB[2], def.GloveColorRGB[3])
		swatch.BorderSizePixel = 0
		swatch.ZIndex = 15
		swatch.Parent = card

		local title = Instance.new("TextLabel")
		title.Position = UDim2.fromOffset(50, 8)
		title.Size = UDim2.new(1, -120, 0, 22)
		title.BackgroundTransparency = 1
		title.Font = RetroTheme.Fonts.Pixel
		title.TextSize = 15
		title.TextXAlignment = Enum.TextXAlignment.Left
		title.TextColor3 = C.Bright
		title.Text = def.Name
		title.ZIndex = 15
		title.Parent = card

		local statusLbl = Instance.new("TextLabel")
		statusLbl.AnchorPoint = Vector2.new(1, 0)
		statusLbl.Position = UDim2.new(1, -10, 0, 8)
		statusLbl.Size = UDim2.fromOffset(80, 22)
		statusLbl.BackgroundTransparency = 1
		statusLbl.Font = RetroTheme.Fonts.Mono
		statusLbl.TextSize = 13
		statusLbl.TextXAlignment = Enum.TextXAlignment.Right
		statusLbl.TextColor3 = C.Amber
		statusLbl.Text = def.Tag
		statusLbl.ZIndex = 15
		statusLbl.Parent = card

		local descLbl = Instance.new("TextLabel")
		descLbl.Position = UDim2.fromOffset(50, 34)
		descLbl.Size = UDim2.new(1, -60, 0, 48)
		descLbl.BackgroundTransparency = 1
		descLbl.Font = RetroTheme.Fonts.Mono
		descLbl.TextSize = 13
		descLbl.TextWrapped = true
		descLbl.TextXAlignment = Enum.TextXAlignment.Left
		descLbl.TextYAlignment = Enum.TextYAlignment.Top
		descLbl.TextColor3 = C.Amber
		descLbl.Text = def.Description
		descLbl.ZIndex = 15
		descLbl.Parent = card

		local reqLbl = Instance.new("TextLabel")
		reqLbl.Position = UDim2.fromOffset(10, 90)
		reqLbl.Size = UDim2.new(1, -20, 0, 22)
		reqLbl.BackgroundTransparency = 1
		reqLbl.Font = RetroTheme.Fonts.Mono
		reqLbl.TextSize = 13
		reqLbl.TextXAlignment = Enum.TextXAlignment.Left
		reqLbl.TextColor3 = C.Cash
		reqLbl.Text = if def.Cost > 0 then string.format("REQ: %d CUBES | $%d", def.RequiredCubes, def.Cost) else "STARTER RIG"
		reqLbl.ZIndex = 15
		reqLbl.Parent = card

		local actionBtn = Instance.new("TextButton")
		actionBtn.Position = UDim2.fromOffset(10, 120)
		actionBtn.Size = UDim2.new(1, -20, 0, 40)
		actionBtn.BorderSizePixel = 0
		actionBtn.BackgroundColor3 = C.Track
		actionBtn.Font = RetroTheme.Fonts.Mono
		actionBtn.TextSize = 14
		actionBtn.TextColor3 = C.Amber
		actionBtn.Text = "> EQUIP"
		actionBtn.ZIndex = 15
		actionBtn.Parent = card

		local actionStroke = Instance.new("UIStroke")
		actionStroke.Color = C.Dim
		actionStroke.Thickness = 2
		actionStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		actionStroke.Parent = actionBtn

		actionBtn.Activated:Connect(function()
			Network.BuyFist.send({ id = fid })
		end)

		fistCards[fid] = {
			Def = def,
			StatusLbl = statusLbl,
			ActionBtn = actionBtn,
			ActionStroke = actionStroke,
		}
	end

	type ClassCardRefs = {
		Def: ScrapLoopMath.ClassDef,
		StatusLbl: TextLabel,
		SkillInfoLbl: TextLabel,
		ReqLbl: TextLabel,
		Cells: { Frame },
		ActionBtn: TextButton,
		ActionStroke: UIStroke,
		UpgradeBtn: TextButton,
		UpgradeStroke: UIStroke,
	}
	local classCards: { [ScrapLoopMath.ClassId]: ClassCardRefs } = {}
	for idx, cid in ScrapLoopMath.CLASS_ORDER do
		local def = ScrapLoopMath.CLASS_DEFS[cid]
		local card = Instance.new("Frame")
		card.Name = "ClassCard_" .. cid
		card.LayoutOrder = idx
		card.ZIndex = 14
		card.Parent = classGridHolder
		RetroTheme.StylePanel(card, C.Dim, C.Bezel, 0.14)

		local swatch = Instance.new("Frame")
		swatch.Position = UDim2.fromOffset(10, 12)
		swatch.Size = UDim2.fromOffset(32, 32)
		swatch.BackgroundColor3 = Color3.fromRGB(def.AccentColorRGB[1], def.AccentColorRGB[2], def.AccentColorRGB[3])
		swatch.BorderSizePixel = 0
		swatch.ZIndex = 15
		swatch.Parent = card

		local title = Instance.new("TextLabel")
		title.Position = UDim2.fromOffset(50, 8)
		title.Size = UDim2.new(1, -138, 0, 22)
		title.BackgroundTransparency = 1
		title.Font = RetroTheme.Fonts.Pixel
		title.TextSize = 15
		title.TextXAlignment = Enum.TextXAlignment.Left
		title.TextColor3 = C.Bright
		title.Text = def.Name
		title.ZIndex = 15
		title.Parent = card

		local statusLbl = Instance.new("TextLabel")
		statusLbl.AnchorPoint = Vector2.new(1, 0)
		statusLbl.Position = UDim2.new(1, -10, 0, 8)
		statusLbl.Size = UDim2.fromOffset(92, 22)
		statusLbl.BackgroundTransparency = 1
		statusLbl.Font = RetroTheme.Fonts.Mono
		statusLbl.TextSize = 13
		statusLbl.TextXAlignment = Enum.TextXAlignment.Right
		statusLbl.TextColor3 = C.Cash
		statusLbl.Text = def.Tag
		statusLbl.ZIndex = 15
		statusLbl.Parent = card

		local descLbl = Instance.new("TextLabel")
		descLbl.Position = UDim2.fromOffset(50, 30)
		descLbl.Size = UDim2.new(1, -60, 0, 34)
		descLbl.BackgroundTransparency = 1
		descLbl.Font = RetroTheme.Fonts.Mono
		descLbl.TextSize = 12
		descLbl.TextWrapped = true
		descLbl.TextXAlignment = Enum.TextXAlignment.Left
		descLbl.TextYAlignment = Enum.TextYAlignment.Top
		descLbl.TextColor3 = C.Amber
		descLbl.Text = def.Description
		descLbl.ZIndex = 15
		descLbl.Parent = card

		local perkLbl = Instance.new("TextLabel")
		perkLbl.Position = UDim2.fromOffset(10, 68)
		perkLbl.Size = UDim2.new(1, -20, 0, 30)
		perkLbl.BackgroundTransparency = 1
		perkLbl.Font = RetroTheme.Fonts.Mono
		perkLbl.TextSize = 11
		perkLbl.TextWrapped = true
		perkLbl.TextXAlignment = Enum.TextXAlignment.Left
		perkLbl.TextYAlignment = Enum.TextYAlignment.Top
		perkLbl.TextColor3 = C.Bright
		perkLbl.Text = def.PerkSummary
		perkLbl.ZIndex = 15
		perkLbl.Parent = card

		local skillInfoLbl = Instance.new("TextLabel")
		skillInfoLbl.Position = UDim2.fromOffset(10, 102)
		skillInfoLbl.Size = UDim2.new(1, -20, 0, 20)
		skillInfoLbl.BackgroundTransparency = 1
		skillInfoLbl.Font = RetroTheme.Fonts.Mono
		skillInfoLbl.TextSize = 12
		skillInfoLbl.TextXAlignment = Enum.TextXAlignment.Left
		skillInfoLbl.TextColor3 = C.Cash
		skillInfoLbl.Text = ""
		skillInfoLbl.ZIndex = 15
		skillInfoLbl.Parent = card

		local barFrame, cells = RetroTheme.BuildSegmentedBar(
			card,
			ScrapLoopMath.MAX_CLASS_SKILL_LEVEL,
			UDim2.fromOffset(10, 126),
			UDim2.new(1, -20, 0, 11)
		)
		barFrame.ZIndex = 15
		for _, cell in cells do
			cell.ZIndex = 16
		end

		local reqLbl = Instance.new("TextLabel")
		reqLbl.Position = UDim2.fromOffset(10, 142)
		reqLbl.Size = UDim2.new(1, -20, 0, 20)
		reqLbl.BackgroundTransparency = 1
		reqLbl.Font = RetroTheme.Fonts.Mono
		reqLbl.TextSize = 12
		reqLbl.TextXAlignment = Enum.TextXAlignment.Left
		reqLbl.TextColor3 = C.Amber
		reqLbl.Text = ""
		reqLbl.ZIndex = 15
		reqLbl.Parent = card

		local actionBtn = Instance.new("TextButton")
		actionBtn.Position = UDim2.fromOffset(10, 168)
		actionBtn.Size = UDim2.new(0.48, -12, 0, 48)
		actionBtn.BorderSizePixel = 0
		actionBtn.BackgroundColor3 = C.Track
		actionBtn.Font = RetroTheme.Fonts.Mono
		actionBtn.TextSize = 13
		actionBtn.TextWrapped = true
		actionBtn.TextColor3 = C.Amber
		actionBtn.Text = "> EQUIP"
		actionBtn.ZIndex = 15
		actionBtn.Parent = card

		local actionStroke = Instance.new("UIStroke")
		actionStroke.Color = C.Dim
		actionStroke.Thickness = 2
		actionStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		actionStroke.Parent = actionBtn

		local upgradeBtn = Instance.new("TextButton")
		upgradeBtn.AnchorPoint = Vector2.new(1, 0)
		upgradeBtn.Position = UDim2.new(1, -10, 0, 168)
		upgradeBtn.Size = UDim2.new(0.52, -12, 0, 48)
		upgradeBtn.BorderSizePixel = 0
		upgradeBtn.BackgroundColor3 = C.Track
		upgradeBtn.Font = RetroTheme.Fonts.Mono
		upgradeBtn.TextSize = 13
		upgradeBtn.TextWrapped = true
		upgradeBtn.TextColor3 = C.Amber
		upgradeBtn.Text = "> UPGRADE [F]"
		upgradeBtn.ZIndex = 15
		upgradeBtn.Parent = card

		local upgradeStroke = Instance.new("UIStroke")
		upgradeStroke.Color = C.Dim
		upgradeStroke.Thickness = 2
		upgradeStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		upgradeStroke.Parent = upgradeBtn

		actionBtn.Activated:Connect(function()
			Network.SelectClass.send({ id = cid })
		end)
		upgradeBtn.Activated:Connect(function()
			Network.UpgradeClassSkill.send({ id = cid })
		end)

		classCards[cid] = {
			Def = def,
			StatusLbl = statusLbl,
			SkillInfoLbl = skillInfoLbl,
			ReqLbl = reqLbl,
			Cells = cells,
			ActionBtn = actionBtn,
			ActionStroke = actionStroke,
			UpgradeBtn = upgradeBtn,
			UpgradeStroke = upgradeStroke,
		}
	end

	type DexCardRefs = {
		EntryKind: "Special" | "Mutation" | "Fusion",
		Id: string,
		TitleName: string,
		FoundInfo: string,
		HintInfo: string,
		Card: Frame,
		TitleLbl: TextLabel,
		InfoLbl: TextLabel,
		BadgeLbl: TextLabel,
	}
	local dexCards: { DexCardRefs } = {}
	local function addDexCard(
		order: number,
		entryKind: "Special" | "Mutation" | "Fusion",
		id: string,
		titleName: string,
		rgb: { number },
		foundInfo: string,
		hintInfo: string
	)
		local card = Instance.new("Frame")
		card.Name = "DexCard_" .. id
		card.LayoutOrder = order
		card.ZIndex = 14
		card.Parent = dexGridHolder
		RetroTheme.StylePanel(card, C.Dim, C.Bezel, 0.14)

		local swatch = Instance.new("Frame")
		swatch.Position = UDim2.fromOffset(10, 12)
		swatch.Size = UDim2.fromOffset(26, 26)
		swatch.BackgroundColor3 = Color3.fromRGB(rgb[1], rgb[2], rgb[3])
		swatch.BorderSizePixel = 0
		swatch.ZIndex = 15
		swatch.Parent = card

		local titleLbl = Instance.new("TextLabel")
		titleLbl.Position = UDim2.fromOffset(44, 10)
		titleLbl.Size = UDim2.new(1, -130, 0, 22)
		titleLbl.BackgroundTransparency = 1
		titleLbl.Font = RetroTheme.Fonts.Pixel
		titleLbl.TextSize = 14
		titleLbl.TextXAlignment = Enum.TextXAlignment.Left
		titleLbl.TextColor3 = C.Bright
		titleLbl.Text = titleName
		titleLbl.ZIndex = 15
		titleLbl.Parent = card

		local badgeLbl = Instance.new("TextLabel")
		badgeLbl.AnchorPoint = Vector2.new(1, 0)
		badgeLbl.Position = UDim2.new(1, -10, 0, 10)
		badgeLbl.Size = UDim2.fromOffset(82, 22)
		badgeLbl.BackgroundTransparency = 1
		badgeLbl.Font = RetroTheme.Fonts.Mono
		badgeLbl.TextSize = 12
		badgeLbl.TextXAlignment = Enum.TextXAlignment.Right
		badgeLbl.TextColor3 = C.Cash
		badgeLbl.Text = "FOUND"
		badgeLbl.ZIndex = 15
		badgeLbl.Parent = card

		local infoLbl = Instance.new("TextLabel")
		infoLbl.Position = UDim2.fromOffset(44, 38)
		infoLbl.Size = UDim2.new(1, -54, 0, 56)
		infoLbl.BackgroundTransparency = 1
		infoLbl.Font = RetroTheme.Fonts.Mono
		infoLbl.TextSize = 12
		infoLbl.TextWrapped = true
		infoLbl.TextXAlignment = Enum.TextXAlignment.Left
		infoLbl.TextYAlignment = Enum.TextYAlignment.Top
		infoLbl.TextColor3 = C.Amber
		infoLbl.Text = ""
		infoLbl.ZIndex = 15
		infoLbl.Parent = card

		table.insert(dexCards, {
			EntryKind = entryKind,
			Id = id,
			TitleName = titleName,
			FoundInfo = foundInfo,
			HintInfo = hintInfo,
			Card = card,
			TitleLbl = titleLbl,
			InfoLbl = infoLbl,
			BadgeLbl = badgeLbl,
		})
	end

	local dexOrder = 0
	for _, kind in ScrapLoopMath.SPECIAL_ORDER do
		dexOrder += 1
		local def = ScrapLoopMath.SPECIAL_DEFS[kind]
		addDexCard(
			dexOrder,
			"Special",
			kind,
			def.DisplayName,
			def.MainColorRGB,
			string.format("CUBE VAL: %dx | +$%d | +%d%% BATT", def.CubeValueUnits, def.InstantCash, def.BatteryRestore),
			"Break deep/heavy piles or boost Rare Luck to discover!"
		)
	end
	for _, mid in ScrapLoopMath.MUTATION_ORDER do
		dexOrder += 1
		local mDef = ScrapLoopMath.MUTATION_DEFS[mid]
		addDexCard(
			dexOrder,
			"Mutation",
			mid,
			mDef.DisplayName .. " MUTATION",
			mDef.ColorRGB,
			string.format("CUBE MULTI: %.2fx | PURE >= 7/10 IN BATCH", mDef.Multiplier),
			"Hunt glowing aura piles in the yard!"
		)
	end
	for _, rec in ScrapLoopMath.FUSION_RECIPES do
		dexOrder += 1
		addDexCard(
			dexOrder,
			"Fusion",
			rec.Id,
			rec.DisplayName .. " FUSION",
			rec.ColorRGB,
			string.format("HYBRID CUBE: %.1fx | %s+%s (%d+%d)", rec.Multiplier, string.upper(rec.MutA), string.upper(rec.MutB), rec.MinEach, rec.MinEach),
			string.format("Mix %d %s + %d %s scrap in Compactor!", rec.MinEach, string.upper(rec.MutA), rec.MinEach, string.upper(rec.MutB))
		)
	end

	local cursorFree = false
	local shopOpen = false
	local audioOpen = false

	-- Retro CRT Audio Config Modal Window (live volume mixer + category balance)
	local AUDIO_POS = UDim2.fromScale(0.5, 0.5)
	local audioModal = Instance.new("Frame")
	audioModal.Name = "AudioConfigModal"
	audioModal.AnchorPoint = Vector2.new(0.5, 0.5)
	audioModal.Position = AUDIO_POS
	audioModal.Size = UDim2.fromOffset(444, 382)
	audioModal.Visible = false
	audioModal.ZIndex = 13
	audioModal.Parent = gui
	RetroTheme.StylePanel(audioModal, C.Amber, C.Bg, 0.04)
	RetroTheme.AddCornerTicks(audioModal, C.Bright, 5)
	RetroTheme.AddScanlines(audioModal, 22, 0.88)

	local audioScale = Instance.new("UIScale")
	audioScale.Parent = audioModal

	local audioHeader = RetroTheme.AddHeaderSlab(audioModal, "> SYS // AUDIO_CONFIG", 26)
	audioHeader.TextSize = 15

	local closeAudioBtn = Instance.new("TextButton")
	closeAudioBtn.Name = "CloseAudioButton"
	closeAudioBtn.AnchorPoint = Vector2.new(1, 0)
	closeAudioBtn.Position = UDim2.fromScale(1, 0)
	closeAudioBtn.Size = UDim2.fromOffset(if isTouch then 48 else 34, 26)
	closeAudioBtn.BackgroundColor3 = C.Ink
	closeAudioBtn.BorderSizePixel = 0
	closeAudioBtn.Font = RetroTheme.Fonts.Mono
	closeAudioBtn.TextSize = 15
	closeAudioBtn.TextColor3 = C.Bright
	closeAudioBtn.Text = "[X]"
	closeAudioBtn.ZIndex = 14
	closeAudioBtn.Parent = audioModal

	local audioRowsSpec = {
		{ Key = "Master", Label = "MASTER", Max = 1.0, Preview = "UiClick" },
		{ Key = "BGM", Label = "BGM (LOFI)", Max = 1.0, Preview = "" },
		{ Key = "Ambience", Label = "DUST / WIND", Max = 1.0, Preview = "" },
		{ Key = "SFX", Label = "SFX (ALL)", Max = 1.0, Preview = "UiClick" },
		{ Key = "PunchHit", Label = "PUNCH HIT", Max = 1.5, Preview = "HitMetal" },
		{ Key = "Break", Label = "BREAK", Max = 1.5, Preview = "BreakMetal" },
		{ Key = "Pickup", Label = "PICKUP", Max = 1.5, Preview = "PickupScrap" },
		{ Key = "Compactor", Label = "COMPACTOR", Max = 1.5, Preview = "CompactorFeed" },
	}

	local audioRowRefreshers: { () -> () } = {}
	for idx, spec in ipairs(audioRowsSpec) do
		local yPos = 38 + (idx - 1) * 37
		local row = Instance.new("Frame")
		row.Name = "AudioRow_" .. spec.Key
		row.Position = UDim2.fromOffset(14, yPos)
		row.Size = UDim2.new(1, -28, 0, 30)
		row.BackgroundColor3 = C.Track
		row.BackgroundTransparency = 0.35
		row.BorderSizePixel = 0
		row.ZIndex = 14
		row.Parent = audioModal

		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.fromOffset(108, 30)
		lbl.Position = UDim2.fromOffset(8, 0)
		lbl.BackgroundTransparency = 1
		lbl.Font = RetroTheme.Fonts.Mono
		lbl.TextSize = 13
		lbl.TextXAlignment = Enum.TextXAlignment.Left
		lbl.TextColor3 = C.Bright
		lbl.Text = spec.Label
		lbl.ZIndex = 15
		lbl.Parent = row

		local minusBtn = Instance.new("TextButton")
		minusBtn.Size = UDim2.fromOffset(26, 22)
		minusBtn.Position = UDim2.fromOffset(120, 4)
		minusBtn.BackgroundColor3 = C.Ink
		minusBtn.BorderSizePixel = 0
		minusBtn.Font = RetroTheme.Fonts.Mono
		minusBtn.TextSize = 14
		minusBtn.TextColor3 = C.Amber
		minusBtn.Text = "-"
		minusBtn.ZIndex = 15
		minusBtn.Parent = row

		local barBtn = Instance.new("TextButton")
		barBtn.Size = UDim2.fromOffset(162, 16)
		barBtn.Position = UDim2.fromOffset(152, 7)
		barBtn.BackgroundColor3 = C.TrackSlotEmpty
		barBtn.BorderSizePixel = 0
		barBtn.Text = ""
		barBtn.AutoButtonColor = false
		barBtn.ZIndex = 15
		barBtn.Parent = row

		local barStroke = Instance.new("UIStroke")
		barStroke.Color = C.Dim
		barStroke.Thickness = 1
		barStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		barStroke.Parent = barBtn

		local barFill = Instance.new("Frame")
		barFill.Size = UDim2.fromScale(0.5, 1)
		barFill.BackgroundColor3 = C.Amber
		barFill.BorderSizePixel = 0
		barFill.ZIndex = 16
		barFill.Parent = barBtn

		local plusBtn = Instance.new("TextButton")
		plusBtn.Size = UDim2.fromOffset(26, 22)
		plusBtn.Position = UDim2.fromOffset(320, 4)
		plusBtn.BackgroundColor3 = C.Ink
		plusBtn.BorderSizePixel = 0
		plusBtn.Font = RetroTheme.Fonts.Mono
		plusBtn.TextSize = 14
		plusBtn.TextColor3 = C.Amber
		plusBtn.Text = "+"
		plusBtn.ZIndex = 15
		plusBtn.Parent = row

		local pctLbl = Instance.new("TextLabel")
		pctLbl.Size = UDim2.fromOffset(58, 30)
		pctLbl.Position = UDim2.fromOffset(352, 0)
		pctLbl.BackgroundTransparency = 1
		pctLbl.Font = RetroTheme.Fonts.Pixel
		pctLbl.TextSize = 14
		pctLbl.TextXAlignment = Enum.TextXAlignment.Right
		pctLbl.TextColor3 = C.Cash
		pctLbl.Text = "100%"
		pctLbl.ZIndex = 15
		pctLbl.Parent = row

		local function refreshRow()
			local v = SfxPlayer.GetAudioGain(spec.Key)
			local ratio = math.clamp(v / spec.Max, 0, 1)
			barFill.Size = UDim2.fromScale(ratio, 1)
			barFill.BackgroundColor3 = if v <= 0.001 then C.Alert else C.Amber
			pctLbl.Text = string.format("%d%%", math.round(v * 100))
			pctLbl.TextColor3 = if v <= 0.001 then C.Alert else C.Cash
		end

		local function applyStep(newVal: number)
			local snapped = math.round(math.clamp(newVal, 0, spec.Max) * 20) / 20
			SfxPlayer.SetAudioGain(spec.Key, snapped)
			if spec.Preview ~= "" then
				SfxPlayer.Play(spec.Preview)
			end
		end

		minusBtn.Activated:Connect(function()
			applyStep(SfxPlayer.GetAudioGain(spec.Key) - 0.1)
		end)
		plusBtn.Activated:Connect(function()
			applyStep(SfxPlayer.GetAudioGain(spec.Key) + 0.1)
		end)
		barBtn.InputBegan:Connect(function(inp: InputObject)
			if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
				local absPos = barBtn.AbsolutePosition.X
				local absSize = math.max(1, barBtn.AbsoluteSize.X)
				local rel = math.clamp((inp.Position.X - absPos) / absSize, 0, 1)
				applyStep(rel * spec.Max)
			end
		end)

		refreshRow()
		table.insert(audioRowRefreshers, refreshRow)
	end

	local resetAudioBtn = Instance.new("TextButton")
	resetAudioBtn.Name = "ResetAudioButton"
	resetAudioBtn.Position = UDim2.fromOffset(14, 340)
	resetAudioBtn.Size = UDim2.fromOffset(144, 28)
	resetAudioBtn.BackgroundColor3 = C.Ink
	resetAudioBtn.BorderSizePixel = 0
	resetAudioBtn.Font = RetroTheme.Fonts.Mono
	resetAudioBtn.TextSize = 13
	resetAudioBtn.TextColor3 = C.Bright
	resetAudioBtn.Text = "[RESET DEFAULT]"
	resetAudioBtn.ZIndex = 14
	resetAudioBtn.Parent = audioModal
	RetroTheme.StylePanel(resetAudioBtn, C.Dim, C.Ink, 0.05)

	local audioHintLbl = Instance.new("TextLabel")
	audioHintLbl.Position = UDim2.fromOffset(168, 340)
	audioHintLbl.Size = UDim2.new(1, -182, 0, 28)
	audioHintLbl.BackgroundTransparency = 1
	audioHintLbl.Font = RetroTheme.Fonts.Mono
	audioHintLbl.TextSize = 12
	audioHintLbl.TextXAlignment = Enum.TextXAlignment.Right
	audioHintLbl.TextColor3 = C.Dim
	audioHintLbl.Text = if isTouch then "TAP BAR TO ADJUST" else "[O] CLOSE | EDIT Config.AUDIO"
	audioHintLbl.ZIndex = 14
	audioHintLbl.Parent = audioModal

	resetAudioBtn.Activated:Connect(function()
		SfxPlayer.ResetAudioConfig()
		SfxPlayer.Play("UiClick")
	end)

	local function refreshMusicToggleBtn()
		local muted = SfxPlayer.IsMusicMuted()
		musicToggleBtn.Text = if muted
			then (if isTouch then "BGM:OFF" else "[M] BGM:OFF")
			else (if isTouch then "BGM:ON" else "[M] BGM:ON")
		musicToggleBtn.TextColor3 = if muted then C.Dim else C.Amber
	end

	local function syncMouseState()
		local modalOpen = shopOpen or audioOpen
		local free = cursorFree or modalOpen
		localPlayer:SetAttribute("CursorFree", cursorFree)
		localPlayer:SetAttribute("ShopOpen", modalOpen)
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

	local function setAudioOpen(open: boolean)
		if audioOpen == open then
			return
		end
		if open and shopOpen then
			shopOpen = false
			shopModal.Visible = false
		end
		audioOpen = open
		if open then
			GrabController.SetMobilePunchHolding(false)
			GrabController.SetMobileActionHolding(false)
		end
		syncMouseState()
		SfxPlayer.Play("UiOpen", if open then 1.0 else 0.88, 0.85)
		if open then
			for _, fn in ipairs(audioRowRefreshers) do
				fn()
			end
			RetroTheme.PlayGlitchIn(audioModal, AUDIO_POS, 0.04, C.Amber)
		else
			audioModal.Visible = false
		end
	end

	local function setShopOpen(open: boolean)
		if shopOpen == open then
			return
		end
		if open and audioOpen then
			audioOpen = false
			audioModal.Visible = false
		end
		shopOpen = open
		if open then
			GrabController.SetMobilePunchHolding(false)
			GrabController.SetMobileActionHolding(false)
		end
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
	audioToggleBtn.Activated:Connect(function()
		setAudioOpen(not audioOpen)
	end)
	closeAudioBtn.Activated:Connect(function()
		setAudioOpen(false)
	end)
	localPlayer:GetAttributeChangedSignal("ToggleShopAt"):Connect(function()
		setShopOpen(not shopOpen)
	end)

	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if input.KeyCode == Enum.KeyCode.LeftAlt or input.KeyCode == Enum.KeyCode.RightAlt then
			setCursorFree(not cursorFree)
			return
		end
		if input.KeyCode == Enum.KeyCode.Escape then
			if audioOpen then
				setAudioOpen(false)
				return
			end
			if shopOpen then
				setShopOpen(false)
				return
			end
		end
		if gameProcessed then
			return
		end
		if input.KeyCode == Enum.KeyCode.H then
			setControlsOpen(not controlsOpen)
		elseif input.KeyCode == Enum.KeyCode.U then
			setShopOpen(not shopOpen)
		elseif input.KeyCode == Enum.KeyCode.O then
			setAudioOpen(not audioOpen)
		elseif input.KeyCode == Enum.KeyCode.M then
			SfxPlayer.ToggleMusic()
			SfxPlayer.Play("UiClick")
			refreshMusicToggleBtn()
		end
	end)

	musicToggleBtn.Activated:Connect(function()
		SfxPlayer.ToggleMusic()
		SfxPlayer.Play("UiClick")
		refreshMusicToggleBtn()
	end)

	-- Mobile Retro CRT Tactical Punch & Action Buttons (clear of Roblox Jump button at bottom-right)
	local mobilePunchBtn = Instance.new("TextButton")
	mobilePunchBtn.Name = "MobilePunchButton"
	mobilePunchBtn.AnchorPoint = Vector2.new(1, 1)
	mobilePunchBtn.Position = UDim2.new(1, -118, 1, -20)
	mobilePunchBtn.Size = UDim2.fromOffset(96, 76)
	mobilePunchBtn.BorderSizePixel = 0
	mobilePunchBtn.Text = ""
	mobilePunchBtn.AutoButtonColor = false
	mobilePunchBtn.Visible = isTouch
	mobilePunchBtn.ZIndex = 7
	mobilePunchBtn.Parent = gui
	attachScale(mobilePunchBtn, touchBtnScales)
	RetroTheme.StylePanel(mobilePunchBtn, C.Amber, C.Bg, 0.12)
	RetroTheme.AddCornerTicks(mobilePunchBtn, C.Bright, 3)
	RetroTheme.AddScanlines(mobilePunchBtn, 8, 0.85)

	local punchTopStrip = Instance.new("Frame")
	punchTopStrip.Size = UDim2.new(1, 0, 0, 14)
	punchTopStrip.BackgroundColor3 = C.Amber
	punchTopStrip.BorderSizePixel = 0
	punchTopStrip.ZIndex = 8
	punchTopStrip.Parent = mobilePunchBtn

	local punchStripLbl = Instance.new("TextLabel")
	punchStripLbl.Size = UDim2.new(1, -8, 1, 0)
	punchStripLbl.Position = UDim2.fromOffset(4, 0)
	punchStripLbl.BackgroundTransparency = 1
	punchStripLbl.Font = RetroTheme.Fonts.Mono
	punchStripLbl.TextSize = 10
	punchStripLbl.TextColor3 = C.Ink
	punchStripLbl.Text = "> HOLD"
	punchStripLbl.ZIndex = 9
	punchStripLbl.Parent = punchTopStrip

	local punchBtnIcon = makePixelIcon(mobilePunchBtn, RetroTheme.Icons.Power, 30, UDim2.new(0.5, 0, 0, 19), 8)
	punchBtnIcon.AnchorPoint = Vector2.new(0.5, 0)

	local punchBtnLbl = Instance.new("TextLabel")
	punchBtnLbl.Size = UDim2.new(1, -6, 0, 20)
	punchBtnLbl.Position = UDim2.new(0, 3, 1, -23)
	punchBtnLbl.BackgroundTransparency = 1
	punchBtnLbl.Font = RetroTheme.Fonts.Pixel
	punchBtnLbl.TextSize = 15
	punchBtnLbl.TextColor3 = C.Bright
	punchBtnLbl.Text = "PUNCH"
	punchBtnLbl.ZIndex = 9
	punchBtnLbl.Parent = mobilePunchBtn

	local punchBtnStroke = mobilePunchBtn:FindFirstChild("RetroBorder") :: UIStroke

	local mobileActionBtn = Instance.new("TextButton")
	mobileActionBtn.Name = "MobileActionButton"
	mobileActionBtn.AnchorPoint = Vector2.new(1, 1)
	mobileActionBtn.Position = UDim2.new(1, -16, 1, -106)
	mobileActionBtn.Size = UDim2.fromOffset(198, 54)
	mobileActionBtn.BorderSizePixel = 0
	mobileActionBtn.Text = ""
	mobileActionBtn.AutoButtonColor = false
	mobileActionBtn.Visible = false
	mobileActionBtn.ZIndex = 7
	mobileActionBtn.Parent = gui
	attachScale(mobileActionBtn, touchBtnScales)
	RetroTheme.StylePanel(mobileActionBtn, C.Bright, C.Bg, 0.12)
	RetroTheme.AddCornerTicks(mobileActionBtn, C.Bright, 3)
	RetroTheme.AddScanlines(mobileActionBtn, 6, 0.85)

	local actionStrip = Instance.new("Frame")
	actionStrip.Size = UDim2.new(1, 0, 0, 15)
	actionStrip.BackgroundColor3 = C.Amber
	actionStrip.BorderSizePixel = 0
	actionStrip.ZIndex = 8
	actionStrip.Parent = mobileActionBtn

	local actionStripLbl = Instance.new("TextLabel")
	actionStripLbl.Size = UDim2.new(1, -10, 1, 0)
	actionStripLbl.Position = UDim2.fromOffset(6, 0)
	actionStripLbl.BackgroundTransparency = 1
	actionStripLbl.Font = RetroTheme.Fonts.Mono
	actionStripLbl.TextSize = 11
	actionStripLbl.TextXAlignment = Enum.TextXAlignment.Left
	actionStripLbl.TextColor3 = C.Ink
	actionStripLbl.Text = "> ACT // [HOLD]"
	actionStripLbl.ZIndex = 9
	actionStripLbl.Parent = actionStrip

	local actionBtnIcon = makePixelIcon(mobileActionBtn, RetroTheme.Icons.Scrap, 28, UDim2.fromOffset(10, 20), 8)

	local actionBtnLbl = Instance.new("TextLabel")
	actionBtnLbl.Size = UDim2.new(1, -50, 0, 24)
	actionBtnLbl.Position = UDim2.fromOffset(44, 22)
	actionBtnLbl.BackgroundTransparency = 1
	actionBtnLbl.Font = RetroTheme.Fonts.Pixel
	actionBtnLbl.TextSize = 15
	actionBtnLbl.TextXAlignment = Enum.TextXAlignment.Left
	actionBtnLbl.TextColor3 = C.Bright
	actionBtnLbl.Text = "COLLECT"
	actionBtnLbl.ZIndex = 9
	actionBtnLbl.Parent = mobileActionBtn

	local mobileActionStroke = mobileActionBtn:FindFirstChild("RetroBorder") :: UIStroke
	local actionAccentColor = C.Bright

	local function setMobileActionStyle(tagText: string, mainText: string, iconId: string, accent: Color3)
		actionAccentColor = accent
		actionStripLbl.Text = tagText
		actionStrip.BackgroundColor3 = accent
		actionBtnLbl.Text = mainText
		actionBtnLbl.TextColor3 = accent
		actionBtnIcon.Image = iconId
		mobileActionStroke.Color = accent
	end

	local function bindHoldButton(btn: GuiButton, onHoldChanged: (boolean) -> ())
		local activeTouchInput: InputObject? = nil
		btn.InputBegan:Connect(function(input: InputObject)
			if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
				if activeTouchInput == nil then
					activeTouchInput = input
					onHoldChanged(true)
				end
			end
		end)
		UserInputService.InputEnded:Connect(function(input: InputObject)
			if activeTouchInput and input == activeTouchInput then
				activeTouchInput = nil
				onHoldChanged(false)
			end
		end)
		UserInputService.WindowFocusReleased:Connect(function()
			if activeTouchInput then
				activeTouchInput = nil
				onHoldChanged(false)
			end
		end)
	end

	bindHoldButton(mobilePunchBtn, function(holding: boolean)
		GrabController.SetMobilePunchHolding(holding)
		mobilePunchBtn.BackgroundColor3 = if holding then C.Amber else C.Bg
		punchBtnLbl.TextColor3 = if holding then C.Ink else C.Bright
		punchBtnStroke.Color = if holding then C.Flash else C.Amber
	end)

	bindHoldButton(mobileActionBtn, function(holding: boolean)
		GrabController.SetMobileActionHolding(holding)
		mobileActionBtn.BackgroundColor3 = if holding then actionAccentColor else C.Bg
		actionBtnLbl.TextColor3 = if holding then C.Ink else actionAccentColor
		mobileActionStroke.Color = if holding then C.Flash else actionAccentColor
	end)

	local mobileSkillBtn = Instance.new("TextButton")
	mobileSkillBtn.Name = "MobileSkillButton"
	mobileSkillBtn.AnchorPoint = Vector2.new(1, 1)
	mobileSkillBtn.Position = UDim2.new(1, -224, 1, -20)
	mobileSkillBtn.Size = UDim2.fromOffset(88, 76)
	mobileSkillBtn.BorderSizePixel = 0
	mobileSkillBtn.Text = ""
	mobileSkillBtn.AutoButtonColor = false
	mobileSkillBtn.Visible = isTouch
	mobileSkillBtn.ZIndex = 7
	mobileSkillBtn.Parent = gui
	attachScale(mobileSkillBtn, touchBtnScales)
	RetroTheme.StylePanel(mobileSkillBtn, C.Cash, C.Bg, 0.12)
	RetroTheme.AddCornerTicks(mobileSkillBtn, C.Bright, 3)
	RetroTheme.AddScanlines(mobileSkillBtn, 8, 0.85)

	local skillBtnStrip = Instance.new("Frame")
	skillBtnStrip.Size = UDim2.new(1, 0, 0, 14)
	skillBtnStrip.BackgroundColor3 = C.Cash
	skillBtnStrip.BorderSizePixel = 0
	skillBtnStrip.ZIndex = 8
	skillBtnStrip.Parent = mobileSkillBtn

	local skillBtnStripLbl = Instance.new("TextLabel")
	skillBtnStripLbl.Size = UDim2.new(1, -8, 1, 0)
	skillBtnStripLbl.Position = UDim2.fromOffset(4, 0)
	skillBtnStripLbl.BackgroundTransparency = 1
	skillBtnStripLbl.Font = RetroTheme.Fonts.Mono
	skillBtnStripLbl.TextSize = 10
	skillBtnStripLbl.TextColor3 = C.Ink
	skillBtnStripLbl.Text = "> [F] SKILL"
	skillBtnStripLbl.ZIndex = 9
	skillBtnStripLbl.Parent = skillBtnStrip

	local mobileSkillLbl = Instance.new("TextLabel")
	mobileSkillLbl.Size = UDim2.new(1, -8, 1, -18)
	mobileSkillLbl.Position = UDim2.fromOffset(4, 16)
	mobileSkillLbl.BackgroundTransparency = 1
	mobileSkillLbl.Font = RetroTheme.Fonts.Pixel
	mobileSkillLbl.TextSize = 13
	mobileSkillLbl.TextWrapped = true
	mobileSkillLbl.TextColor3 = C.Cash
	mobileSkillLbl.Text = "SKILL"
	mobileSkillLbl.ZIndex = 9
	mobileSkillLbl.Parent = mobileSkillBtn

	mobileSkillBtn.Activated:Connect(function()
		ClassVfxController.TryUseSkill()
	end)
	do
		-- Touch ABILITY button (no [F] key on phones): hold = SCRAP BARRAGE, left of the punch button
		local mobileAbilityBtn = Instance.new("TextButton")
		mobileAbilityBtn.Name = "MobileAbilityButton"
		mobileAbilityBtn.AnchorPoint = Vector2.new(1, 1)
		mobileAbilityBtn.Position = UDim2.new(1, -224, 1, -20)
		mobileAbilityBtn.Size = UDim2.fromOffset(84, 76)
		mobileAbilityBtn.BorderSizePixel = 0
		mobileAbilityBtn.Font = RetroTheme.Fonts.Pixel
		mobileAbilityBtn.TextSize = 16
		mobileAbilityBtn.TextColor3 = C.Bright
		mobileAbilityBtn.Text = "ABILITY"
		mobileAbilityBtn.AutoButtonColor = false
		mobileAbilityBtn.Visible = false -- shown once the barrage is unlocked
		mobileAbilityBtn.ZIndex = 7
		mobileAbilityBtn.Parent = gui
		attachScale(mobileAbilityBtn, touchBtnScales)
		RetroTheme.StylePanel(mobileAbilityBtn, C.Amber, C.Bg, 0.12)
		RetroTheme.AddCornerTicks(mobileAbilityBtn, C.Bright, 3)
		local abilityBtnStroke = mobileAbilityBtn:FindFirstChild("RetroBorder") :: UIStroke
		local abilityFill = Instance.new("Frame") -- recharge loading: fills bottom-up
		abilityFill.Name = "AbilityFill"
		abilityFill.AnchorPoint = Vector2.new(0, 1)
		abilityFill.Position = UDim2.fromScale(0, 1)
		abilityFill.Size = UDim2.fromScale(1, 0)
		abilityFill.BorderSizePixel = 0
		abilityFill.BackgroundColor3 = C.Amber
		abilityFill.BackgroundTransparency = 0.45
		abilityFill.ZIndex = 6
		abilityFill.Parent = mobileAbilityBtn
		bindHoldButton(mobileAbilityBtn, function(holding: boolean)
			if holding then
				PunchController.TriggerAbility() -- tap starts it; lifting the finger does not cancel
			end
			mobileAbilityBtn.BackgroundColor3 = if holding then C.Amber else C.Bg
			mobileAbilityBtn.TextColor3 = if holding then C.Ink else C.Bright
			abilityBtnStroke.Color = if holding then C.Flash else C.Amber
		end)
		local function refreshAbilityBtn()
			local cls = UpgradeConfig.GetEquippedClass(localPlayer)
			mobileAbilityBtn.Visible = isTouch and not shopOpen and not audioOpen and (cls == "Void" or cls == "Fighter")
			mobileAbilityBtn.Position = UDim2.new(1, -224, 1, if cls == "Fighter" then -104 else -20)
			if not (if cls == "Fighter" then UpgradeConfig.GetPlayerStats(localPlayer).BarrageUnlocked else UpgradeConfig.IsClassOwned(localPlayer, cls)) then
				mobileAbilityBtn.Text = "LOCKED"
				mobileAbilityBtn.TextColor3 = C.Dim
				return
			end
			if mobileAbilityBtn.TextColor3 == C.Dim then
				mobileAbilityBtn.TextColor3 = C.Bright
			end
			local readyIn = ((localPlayer:GetAttribute("AbilityReadyAt") :: number?) or 0) - workspace:GetServerTimeNow()
			mobileAbilityBtn.Text = if readyIn > 0 then string.format("%.0fs", math.ceil(readyIn)) else if cls == "Fighter" then "BARRAGE" else "ABILITY"
			abilityFill.Size = UDim2.fromScale(1, if readyIn > 0 then math.clamp(1 - readyIn / ((localPlayer:GetAttribute("AbilityCooldown") :: number?) or Config.BARRAGE_COOLDOWN), 0, 1) else 0)
		end
		if isTouch then
			task.spawn(function()
				while true do
					refreshAbilityBtn()
					task.wait(0.1)
				end
			end)
		end
	end

	local function updateResponsiveLayout()
		local cam = workspace.CurrentCamera
		local vp = if cam then cam.ViewportSize else Vector2.new(1280, 720)
		local compact = isTouch or vp.X < 920

		local hudScaleVal = if compact
			then math.clamp(math.min(vp.X / 980, vp.Y / 460), 0.62, 0.92)
			else math.clamp(math.min(vp.X / 1180, vp.Y / 640), 0.72, 1.0)
		local touchScaleVal = math.clamp(math.min(vp.X / 880, vp.Y / 430), 0.78, 1.02)
		local shopScaleVal = math.clamp(math.min((vp.X - 24) / 704, (vp.Y - 24) / 488), 0.50, 1.0)

		for _, sc in hudScaleObjects do
			sc.Scale = hudScaleVal
		end
		for _, sc in touchBtnScales do
			sc.Scale = touchScaleVal
		end
		shopScale.Scale = shopScaleVal

		if compact then
			-- MatchTerminal compact top-center
			matchPanel.Position = UDim2.new(0.5, 0, 0, 8)
			matchPanel.Size = UDim2.fromOffset(296, 52)
			matchHeader.Text = "> SCRAP_RUN // CLEAR"
			matchStatusLbl.Position = UDim2.fromOffset(8, 23)
			matchStatusLbl.Size = UDim2.new(1, -16, 0, 16)
			matchStatusLbl.TextSize = 11
			matchBarTrack.Position = UDim2.fromOffset(8, 40)
			matchBarTrack.Size = UDim2.new(1, -16, 0, 8)

			-- Inventory compact top-right (aligned directly above PowerHud's compact 296px PowerTerminal)
			invContainer.AnchorPoint = Vector2.new(1, 0)
			invContainer.Size = UDim2.fromOffset(296, 90)
			invTab.Size = UDim2.fromOffset(296, 20)
			invPanel.Position = UDim2.fromOffset(0, 20)
			invPanel.Size = UDim2.fromOffset(296, 70)
			slotLayout.Padding = UDim.new(0, 6)
			for _, sl in invSlots do
				sl.Size = UDim2.fromOffset(66, 58)
			end
			for _, ic in invIcons do
				ic.Size = UDim2.fromOffset(26, 26)
				ic.Position = UDim2.new(0.5, 0, 0, 2)
			end
			for _, vl in invValLabels do
				vl.Position = UDim2.new(0, 2, 0, 29)
				vl.Size = UDim2.new(1, -4, 0, 16)
				vl.TextSize = 13
			end
			invPos = UDim2.new(1, -12, 0, 58)

			-- UpgradeDock compact top-left (completely clear of bottom-left thumbstick and native TopBar)
			upgradeDockBtn.AnchorPoint = Vector2.new(0, 0)
			upgradeDockBtn.Size = UDim2.fromOffset(156, 62)
			upgTab.Size = UDim2.new(1, 0, 0, 18)
			upgTabLbl.TextSize = 12
			upgBody.Position = UDim2.fromOffset(0, 18)
			upgBody.Size = UDim2.new(1, 0, 1, -18)
			upgBodyIcon.Size = UDim2.fromOffset(30, 30)
			upgBodyIcon.Position = UDim2.fromOffset(8, 7)
			upgBtnTitle.Position = UDim2.fromOffset(44, 5)
			upgBtnTitle.Size = UDim2.new(1, -48, 0, 18)
			upgBtnTitle.TextSize = 13
			upgBtnSub.Position = UDim2.fromOffset(44, 22)
			upgBtnSub.Size = UDim2.new(1, -48, 0, 16)
			upgBtnSub.TextSize = 11
			upgDockPos = UDim2.fromOffset(12, 58)

			local upgBottomY = math.ceil(58 + 62 * hudScaleVal + 6)
			controlsPos = UDim2.fromOffset(12, upgBottomY)
			local matchBottomY = math.ceil(8 + 52 * hudScaleVal + 6)
			summaryPos = UDim2.new(0.5, 0, 0, matchBottomY + 2)
			toastPos = UDim2.new(0.5, 0, 0, matchBottomY)
			targetBasePos = UDim2.new(0.5, 0, 0.5, 18)
		else
			matchPanel.Position = UDim2.new(0.5, 0, 0, 10)
			matchPanel.Size = UDim2.fromOffset(374, 62)
			matchStatusLbl.Position = UDim2.fromOffset(10, 25)
			matchStatusLbl.Size = UDim2.new(1, -20, 0, 18)
			matchStatusLbl.TextSize = 13
			matchBarTrack.Position = UDim2.fromOffset(10, 46)
			matchBarTrack.Size = UDim2.new(1, -20, 0, 9)

			invContainer.AnchorPoint = Vector2.new(1, 1)
			invContainer.Size = UDim2.fromOffset(386, 106)
			invTab.Size = UDim2.fromOffset(386, 22)
			invPanel.Position = UDim2.fromOffset(0, 22)
			invPanel.Size = UDim2.fromOffset(386, 84)
			slotLayout.Padding = UDim.new(0, 8)
			for _, sl in invSlots do
				sl.Size = UDim2.fromOffset(86, 72)
			end
			for _, ic in invIcons do
				ic.Size = UDim2.fromOffset(34, 34)
				ic.Position = UDim2.new(0.5, 0, 0, 3)
			end
			for _, vl in invValLabels do
				vl.Position = UDim2.new(0, 2, 0, 38)
				vl.Size = UDim2.new(1, -4, 0, 20)
				vl.TextSize = 15
			end
			invPos = UDim2.new(1, -20, 1, -18)

			upgradeDockBtn.AnchorPoint = Vector2.new(0, 1)
			upgradeDockBtn.Size = UDim2.fromOffset(204, 96)
			upgTab.Size = UDim2.new(1, 0, 0, 22)
			upgTabLbl.TextSize = 14
			upgBody.Position = UDim2.fromOffset(0, 22)
			upgBody.Size = UDim2.new(1, 0, 1, -22)
			upgBodyIcon.Size = UDim2.fromOffset(44, 44)
			upgBodyIcon.Position = UDim2.fromOffset(12, 14)
			upgBtnTitle.Position = UDim2.fromOffset(64, 8)
			upgBtnTitle.Size = UDim2.new(1, -68, 0, 32)
			upgBtnTitle.TextSize = 16
			upgBtnSub.Position = UDim2.fromOffset(64, 42)
			upgBtnSub.Size = UDim2.new(1, -68, 0, 20)
			upgBtnSub.TextSize = 14
			upgDockPos = UDim2.new(0, 20, 1, -18)

			controlsPos = UDim2.fromOffset(20, 66)
			summaryPos = UDim2.new(0.5, 0, 0, 86)
			toastPos = UDim2.new(0.5, 0, 0.145, 0)
			targetBasePos = UDim2.new(0.5, 0, 0.5, 24)
		end

		local function cancelGlitch(obj: GuiObject, alpha: number, strokeCol: Color3?)
			obj:SetAttribute("_GlitchToken", ((obj:GetAttribute("_GlitchToken") :: number?) or 0) + 1)
			obj.BackgroundTransparency = alpha
			if strokeCol then
				local st = obj:FindFirstChild("RetroBorder") :: UIStroke?
				if st then
					st.Color = strokeCol
				end
			end
		end
		cancelGlitch(invContainer, 1, nil)
		cancelGlitch(upgradeDockBtn, 1, nil)
		cancelGlitch(helpToggleBtn, 0.14, C.Amber)
		cancelGlitch(controlsCard, 0.08, C.Dim)

		invContainer.Position = invPos
		upgradeDockBtn.Position = upgDockPos
		controlsCard.Position = controlsPos
		helpToggleBtn.Position = controlsPos
		summaryCard.Position = summaryPos
		targetFrame.Position = targetBasePos
	end

	local vpConn: RBXScriptConnection? = nil
	local function hookCameraViewport()
		if vpConn then
			vpConn:Disconnect()
			vpConn = nil
		end
		local cam = workspace.CurrentCamera
		if cam then
			vpConn = cam:GetPropertyChangedSignal("ViewportSize"):Connect(updateResponsiveLayout)
		end
		updateResponsiveLayout()
	end
	hookCameraViewport()
	workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(hookCameraViewport)

	task.spawn(function()
		local t0 = os.clock()
		while os.clock() - t0 < 0.5 do
			local cam = workspace.CurrentCamera
			if cam and cam.ViewportSize.X > 10 then
				break
			end
			task.wait()
		end
		updateResponsiveLayout()
		RetroTheme.PlayGlitchIn(invContainer, invPos, 1, C.Dim)
		RetroTheme.PlayGlitchIn(upgradeDockBtn, upgDockPos, 1, C.Amber)
		if isTouch then
			controlsCard.Visible = false
			RetroTheme.PlayGlitchIn(helpToggleBtn, controlsPos, 0.14, C.Amber)
		else
			RetroTheme.PlayGlitchIn(controlsCard, controlsPos, 0.08, C.Dim)
		end
		task.delay(0.35, updateResponsiveLayout)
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
					then string.format("%d / 3", math.max(0, lvl - 1))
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
						then string.format("> ADD BOT  $%d", cost)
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
					refs.CompareLabel.Text = if id == "BotUnit" then nowStr .. "  (FULL SQUAD)" else nowStr .. "  (MAX LEVEL)"
					refs.BuyBtn.Text = if id == "BotUnit" then "> MAX SQUAD (3/3)" else "> MAXED OUT"
					refs.BuyBtn.BackgroundColor3 = C.Track
					refs.BuyBtn.TextColor3 = C.Cash
					refs.BuyStroke.Color = C.Cash
				end
			end
		end

		local botStats = UpgradeConfig.GetBotStats(localPlayer)
		local botCargo = (localPlayer:GetAttribute("Bot_Cargo") :: number?) or 0
		if botStats.Owned then
			botBannerTitle.Text = string.format("> SCRAPBOT SQUAD: %d/3 ACTIVE  |  CARGO: %d", botStats.BotCount, botCargo)
			botBannerTitle.TextColor3 = C.Cash
		else
			botBannerTitle.Text = "> SCRAPBOT SQUAD: 0/3 (UP TO 3 BOTS PER PLAYER)"
			botBannerTitle.TextColor3 = C.Amber
		end

		local equippedFist = UpgradeConfig.GetEquippedFist(localPlayer)
		local cubesMade = (localPlayer:GetAttribute("CubesMade") :: number?) or 0
		for _, fid in ScrapLoopMath.FIST_ORDER do
			local fRefs = fistCards[fid]
			if fRefs then
				local def = fRefs.Def
				local owned = UpgradeConfig.IsFistOwned(localPlayer, fid)
				local isEq = (equippedFist == fid)
				if isEq then
					fRefs.StatusLbl.Text = "EQUIPPED"
					fRefs.StatusLbl.TextColor3 = C.Cash
					fRefs.ActionBtn.Text = "> EQUIPPED"
					fRefs.ActionBtn.BackgroundColor3 = C.Track
					fRefs.ActionBtn.TextColor3 = C.Cash
					fRefs.ActionStroke.Color = C.Cash
				elseif owned then
					fRefs.StatusLbl.Text = "OWNED"
					fRefs.StatusLbl.TextColor3 = C.Bright
					fRefs.ActionBtn.Text = "> EQUIP"
					fRefs.ActionBtn.BackgroundColor3 = C.Amber
					fRefs.ActionBtn.TextColor3 = C.Ink
					fRefs.ActionStroke.Color = C.Bright
				else
					local canCubes = cubesMade >= def.RequiredCubes
					local canCash = cash >= def.Cost
					fRefs.StatusLbl.Text = if canCubes then "UNLOCKED" else string.format("%d/%d CUBE", cubesMade, def.RequiredCubes)
					fRefs.StatusLbl.TextColor3 = if canCubes then C.Bright else C.Alert
					fRefs.ActionBtn.Text = if canCubes then string.format("> BUY  $%d", def.Cost) else string.format("> NEED %d CUBES", def.RequiredCubes)
					local ready = canCubes and canCash
					fRefs.ActionBtn.BackgroundColor3 = if ready then C.Amber else C.Track
					fRefs.ActionBtn.TextColor3 = if ready then C.Ink else C.Dim
					fRefs.ActionStroke.Color = if ready then C.Bright else C.Dim
				end
			end
		end

		local equippedClass = UpgradeConfig.GetEquippedClass(localPlayer)
		for _, cid in ScrapLoopMath.CLASS_ORDER do
			local cRefs = classCards[cid]
			if cRefs then
				local def = cRefs.Def
				local owned = UpgradeConfig.IsClassOwned(localPlayer, cid)
				local isEq = (equippedClass == cid)
				local skillLvl = UpgradeConfig.GetClassSkillLevel(localPlayer, cid)
				local skillCost = ScrapLoopMath.GetClassSkillUpgradeCost(cid, skillLvl)
				local skillText = def.SkillValuesText[skillLvl] or ""
				if cid == "Fighter" then
					skillText ..= " | [G] BARRAGE AT MAX FIST POWER"
				end

				RetroTheme.UpdateSegmentedBar(cRefs.Cells, skillLvl, if not owned then C.Dim elseif skillCost then C.Amber else C.Cash)
				cRefs.SkillInfoLbl.Text = if cid == "Void" then def.SkillName else string.format("%s [LV %d/%d]", def.SkillName, skillLvl, ScrapLoopMath.MAX_CLASS_SKILL_LEVEL)
				cRefs.ReqLbl.Text = skillText

				if isEq then
					cRefs.StatusLbl.Text = "EQUIPPED"
					cRefs.StatusLbl.TextColor3 = C.Cash
					cRefs.ActionBtn.Text = "> EQUIPPED"
					cRefs.ActionBtn.BackgroundColor3 = C.Track
					cRefs.ActionBtn.TextColor3 = C.Cash
					cRefs.ActionStroke.Color = C.Cash
				elseif owned then
					cRefs.StatusLbl.Text = "OWNED"
					cRefs.StatusLbl.TextColor3 = C.Bright
					cRefs.ActionBtn.Text = "> EQUIP"
					cRefs.ActionBtn.BackgroundColor3 = C.Amber
					cRefs.ActionBtn.TextColor3 = C.Ink
					cRefs.ActionStroke.Color = C.Bright
				else
					local canCubes = cubesMade >= def.RequiredCubes
					local canCash = cash >= def.Cost
					cRefs.StatusLbl.Text = if canCubes then "UNLOCKED" else string.format("%d/%d CUBE", cubesMade, def.RequiredCubes)
					cRefs.StatusLbl.TextColor3 = if canCubes then C.Bright else C.Alert
					cRefs.ActionBtn.Text = if canCubes then string.format("> BUY $%d", def.Cost) else string.format("> %d CUBES", def.RequiredCubes)
					local ready = canCubes and canCash
					cRefs.ActionBtn.BackgroundColor3 = if ready then C.Amber else C.Track
					cRefs.ActionBtn.TextColor3 = if ready then C.Ink else C.Dim
					cRefs.ActionStroke.Color = if ready then C.Bright else C.Dim
				end

				if not owned then
					cRefs.UpgradeBtn.Text = "> UNLOCK FIRST"
					cRefs.UpgradeBtn.BackgroundColor3 = C.Track
					cRefs.UpgradeBtn.TextColor3 = C.Dim
					cRefs.UpgradeStroke.Color = C.Dim
				elseif skillCost then
					local canAffordSkill = cash >= skillCost
					cRefs.UpgradeBtn.Text = string.format("> SKILL+ $%d", skillCost)
					cRefs.UpgradeBtn.BackgroundColor3 = if canAffordSkill then C.Amber else C.Track
					cRefs.UpgradeBtn.TextColor3 = if canAffordSkill then C.Ink else C.Dim
					cRefs.UpgradeStroke.Color = if canAffordSkill then C.Bright else C.Dim
				else
					cRefs.UpgradeBtn.Text = "> SKILL MAX"
					cRefs.UpgradeBtn.BackgroundColor3 = C.Track
					cRefs.UpgradeBtn.TextColor3 = C.Cash
					cRefs.UpgradeStroke.Color = C.Cash
				end
			end
		end

		local eqDef = ScrapLoopMath.CLASS_DEFS[equippedClass] or ScrapLoopMath.CLASS_DEFS.Fighter
		punchBtnLbl.Text = if eqDef.PrimaryMode == "Projectile" then "BOLT" else "PUNCH"
		refreshAbilityHud()

		local discCount = UpgradeConfig.GetDiscoveredCount(localPlayer)
		local dexMult = ScrapLoopMath.GetScrapdexBonusMultiplier(discCount)
		local mutFoundCount = 0
		for _, dRefs in dexCards do
			local found = if dRefs.EntryKind == "Special"
				then (dRefs.Id == "Standard" or localPlayer:GetAttribute("Dex_" .. dRefs.Id) == true)
				else (localPlayer:GetAttribute("DexMut_" .. dRefs.Id) == true)
			if found and dRefs.EntryKind ~= "Special" then
				mutFoundCount += 1
			end
			if found then
				dRefs.TitleLbl.Text = dRefs.TitleName
				dRefs.TitleLbl.TextColor3 = C.Bright
				dRefs.BadgeLbl.Text = if dRefs.EntryKind == "Fusion" then "FORGED" else "FOUND"
				dRefs.BadgeLbl.TextColor3 = C.Cash
				dRefs.InfoLbl.Text = dRefs.FoundInfo
			else
				dRefs.TitleLbl.Text = if dRefs.EntryKind == "Fusion" then "??? RECIPE" else "??? UNKNOWN"
				dRefs.TitleLbl.TextColor3 = C.Dim
				dRefs.BadgeLbl.Text = "LOCKED"
				dRefs.BadgeLbl.TextColor3 = C.Alert
				dRefs.InfoLbl.Text = dRefs.HintInfo
			end
		end
		dexBonusLabel.Text = string.format(
			"> DROPS: %d/%d (+%d%%) | MUTATIONS & FUSIONS: %d/%d",
			discCount,
			#ScrapLoopMath.SPECIAL_ORDER,
			math.round((dexMult - 1) * 100),
			mutFoundCount,
			#ScrapLoopMath.MUTATION_ORDER + #ScrapLoopMath.FUSION_RECIPES
		)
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
	localPlayer:GetAttributeChangedSignal("EquippedFist"):Connect(refreshUpgradeUI)
	localPlayer:GetAttributeChangedSignal("EquippedClass"):Connect(refreshUpgradeUI)
	for _, cid in ScrapLoopMath.CLASS_ORDER do
		localPlayer:GetAttributeChangedSignal("ClassSkill_" .. cid):Connect(refreshStats)
	end
	localPlayer:GetAttributeChangedSignal("AbilityActive"):Connect(refreshUpgradeUI)
	task.spawn(function() -- tick the [F] recharge countdown
		while true do
			task.wait(0.1)
			local readyAt = (localPlayer:GetAttribute("AbilityReadyAt") :: number?) or 0
			if localPlayer:GetAttribute("AbilityActive") == true or readyAt > workspace:GetServerTimeNow() - 0.3 then
				refreshUpgradeUI()
			end
		end
	end)
	localPlayer:GetAttributeChangedSignal("CubesMade"):Connect(refreshUpgradeUI)
	for _, kind in ScrapLoopMath.SPECIAL_ORDER do
		localPlayer:GetAttributeChangedSignal("Dex_" .. kind):Connect(refreshUpgradeUI)
	end
	for _, mid in ScrapLoopMath.MUTATION_ORDER do
		localPlayer:GetAttributeChangedSignal("DexMut_" .. mid):Connect(refreshUpgradeUI)
	end
	for _, rec in ScrapLoopMath.FUSION_RECIPES do
		localPlayer:GetAttributeChangedSignal("DexMut_" .. rec.Id):Connect(refreshUpgradeUI)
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
	attachScale(toastLabel, hudScaleObjects)

	local toastStroke = Instance.new("UIStroke")
	toastStroke.Color = C.Bright
	toastStroke.Thickness = 2
	toastStroke.Transparency = 1
	toastStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	toastStroke.Parent = toastLabel

	local toastToken = 0
	local function showToast(msg: string, accentBg: Color3)
		toastToken += 1
		local myToken = toastToken
		toastLabel.Text = "> " .. string.upper(msg)
		toastLabel.BackgroundColor3 = accentBg
		toastLabel.TextTransparency = 0
		toastStroke.Transparency = 0
		RetroTheme.PlayGlitchIn(toastLabel, toastPos, 0.06, C.Bright)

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

	Network.UpgradePurchased.listen(function(data)
		local id = data.id
		local newLevel = data.level
		SfxPlayer.Play("UpgradeBuy")
		if shopModal.Visible then
			RetroTheme.PlayGlitchPulse(shopModal, C.Amber)
		end
		local def = if typeof(id) == "string" then UpgradeConfig.DEFS[id :: UpgradeConfig.UpgradeId] else nil
		if def and typeof(newLevel) == "number" then
			if id == "Power" and newLevel >= UpgradeConfig.DEFS.Power.MaxLevel and UpgradeConfig.GetEquippedClass(localPlayer) == "Fighter" then
				showToast("FIGHTER AWAKENED: SCRAP BARRAGE! PRESS [G]", C.Bright)
			else
				showToast(string.format("%s UPGRADED -> LV.%d!", def.Name, newLevel), C.Cash)
			end
		end
		refreshStats()
	end)

	Network.ClassUpdated.listen(function(data)
		local classId = data.id
		local action = data.action
		SfxPlayer.Play("UpgradeBuy", 1.08, 0.95)
		if shopModal.Visible then
			RetroTheme.PlayGlitchPulse(shopModal, C.Cash)
		end
		local def = if typeof(classId) == "string" then ScrapLoopMath.CLASS_DEFS[classId :: ScrapLoopMath.ClassId] else nil
		if def then
			local verb = if action == "Purchased" then "UNLOCKED & EQUIPPED" else "EQUIPPED"
			showToast(string.format("CLASS %s %s!", def.Name, verb), C.Cash)
		end
		refreshStats()
	end)

	Network.ClassSkillUpdated.listen(function(data)
		local classId = data.id
		local newLevel = data.level
		SfxPlayer.Play("UpgradeBuy", 1.12, 0.95)
		if shopModal.Visible then
			RetroTheme.PlayGlitchPulse(shopModal, C.Cash)
		end
		local def = if typeof(classId) == "string" then ScrapLoopMath.CLASS_DEFS[classId :: ScrapLoopMath.ClassId] else nil
		if def and typeof(newLevel) == "number" then
			showToast(string.format("%s SKILL -> LV.%d!", def.SkillName, newLevel), C.Cash)
		end
		refreshStats()
	end)

	Network.FistUpdated.listen(function(data)
		local fistId = data.id
		local action = data.action
		SfxPlayer.Play("UpgradeBuy", 1.05, 0.95)
		if shopModal.Visible then
			RetroTheme.PlayGlitchPulse(shopModal, C.Cash)
		end
		local def = if typeof(fistId) == "string" then ScrapLoopMath.FIST_DEFS[fistId :: ScrapLoopMath.FistId] else nil
		if def then
			local verb = if action == "Purchased" then "UNLOCKED & EQUIPPED" else "EQUIPPED"
			showToast(string.format("%s %s!", def.Name, verb), C.Cash)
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

	Network.CubeSold.listen(function(data)
		local amount = data.amount
		local customText = data.label
		local label = if typeof(customText) == "string" then customText else "PLACED!"
		showToast(string.format("%s +$%s", label, tostring(amount)), C.Cash)
	end)

	local compactorAudioEpoch = 0
	local progressHumSound: Sound? = nil
	local crushLoopSound: Sound? = nil

	local function getCompactorAnchor(): Instance?
		local compactor = workspace:FindFirstChild("Compactor")
		if not compactor then
			return nil
		end
		return compactor:FindFirstChild("HopperZone") or compactor:FindFirstChild("StatusScreen") or compactor
	end

	local function ensureCompactorLoops()
		local anchor = getCompactorAnchor()
		if not anchor then
			return
		end
		if not progressHumSound or not progressHumSound.Parent then
			progressHumSound = SfxPlayer.CreateSpatialLoop("CompactorProgressHum", anchor, 14, 75)
		end
		if not crushLoopSound or not crushLoopSound.Parent then
			crushLoopSound = SfxPlayer.CreateSpatialLoop("CompactorCrushLoop", anchor, 14, 75)
		end
	end

	local function updateCompactorProgressAudio(nextStored: number, capacity: number, nextState: string)
		ensureCompactorLoops()
		local ratio = math.clamp(nextStored / math.max(1, capacity), 0, 1)
		local compGain = SfxPlayer.GetCategoryGain("Compactor")

		if progressHumSound then
			local def = SfxPlayer.GetDef("CompactorProgressHum")
			local baseVol = (if def then def.Volume else 0.28) * compGain
			local minP = if def then def.PitchMin else 0.78
			local maxP = if def then def.PitchMax else 1.24

			if nextState == "Idle" and nextStored > 0 then
				if not progressHumSound.IsPlaying then
					progressHumSound.Volume = 0.02
					progressHumSound.PlaybackSpeed = minP
					progressHumSound:Play()
				end
				local targetVol = baseVol * (0.55 + ratio * 0.55)
				local targetPitch = minP + (maxP - minP) * ratio
				TweenService:Create(
					progressHumSound,
					TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
					{ Volume = targetVol, PlaybackSpeed = targetPitch }
				):Play()
			else
				if progressHumSound.IsPlaying then
					local hum = progressHumSound
					local fadeOut = TweenService:Create(
						hum,
						TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
						{ Volume = 0 }
					)
					fadeOut:Play()
					fadeOut.Completed:Once(function()
						if compactorState ~= "Idle" or compactorStored <= 0 then
							hum:Stop()
						end
					end)
				end
			end
		end

		if crushLoopSound then
			local def = SfxPlayer.GetDef("CompactorCrushLoop")
			local baseVol = (if def then def.Volume else 0.36) * compGain
			local minP = if def then def.PitchMin else 0.88
			local maxP = if def then def.PitchMax else 1.32

			if nextState == "Compacting" then
				if not crushLoopSound.IsPlaying then
					crushLoopSound.Volume = baseVol * 0.75
					crushLoopSound.PlaybackSpeed = minP
					crushLoopSound:Play()
					local dur = math.clamp(UpgradeConfig.GetPlayerStats(localPlayer).CompactDuration, 0.45, 2.2)
					TweenService:Create(
						crushLoopSound,
						TweenInfo.new(dur, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut),
						{ PlaybackSpeed = maxP, Volume = baseVol }
					):Play()
				else
					crushLoopSound.Volume = baseVol
				end
			else
				if crushLoopSound.IsPlaying then
					crushLoopSound:Stop()
					crushLoopSound.Volume = 0
				end
			end
		end
	end

	SfxPlayer.OnAudioConfigChanged(function()
		for _, fn in ipairs(audioRowRefreshers) do
			fn()
		end
		refreshMusicToggleBtn()
		updateCompactorProgressAudio(compactorStored, compactorCapacity, compactorState)
	end)

	Network.CompactorUpdated.listen(function(data)
		local stored = data.stored
		local cap = data.capacity
		local state = data.state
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
			SfxPlayer.Play("CompactorFeed", 0.85 + ratio * 0.45, 1.0)
		end

		if nextState == "Compacting" then
			if prevCompactorState ~= "Compacting" then
				compactorAudioEpoch += 1
				local myEpoch = compactorAudioEpoch
				if prevCompactorStored > 0 then
					SfxPlayer.Play("CompactorFeed", 1.30, 1.05)
				end
				SfxPlayer.Play("CompactorFull", 1.0, 1.0)
				task.delay(0.32, function()
					if compactorAudioEpoch ~= myEpoch then
						return
					end
					SfxPlayer.Play("CompactorSlam", 0.92, 0.95)
					spawnCompactorSteamBurst()
				end)
			end
			showToast("COMPACTING TRASH CUBE...", C.Amber)
		elseif nextState == "Idle" then
			if prevCompactorState == "Compacting" then
				compactorAudioEpoch += 1
				SfxPlayer.Play("CubeEject", 0.98, 1.0)
			end
			if nextStored == 0 then
				local comp = workspace:FindFirstChild("Compactor")
				local forgedLabel = if comp then comp:GetAttribute("LastForgedCubeLabel") else nil
				local forgedAt = if comp then comp:GetAttribute("LastForgedCubeAt") else nil
				local made = (localPlayer:GetAttribute("CubesMade") :: number?) or 0
				if typeof(forgedLabel) == "string" and typeof(forgedAt) == "number" and (os.clock() - forgedAt) < 2.5 then
					showToast(string.format("FORGED %s! [E] TO COLLECT", forgedLabel), C.Cash)
				elseif made > 0 then
					showToast(
						if isTouch then "CUBE READY! TAP TO COLLECT" else "CUBE READY! [E] TO COLLECT",
						C.Bright
					)
				end
			end
		end

		updateCompactorProgressAudio(nextStored, compactorCapacity, nextState)

		prevCompactorStored = nextStored
		prevCompactorState = nextState
	end)

	Network.GridUpdated.listen(function(data)
		local placed = data.placed
		local layer = data.layer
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
		local roundNum = (ReplicatedStorage:GetAttribute("CurrentRound") :: number?) or 1
		local quotaCubes = (ReplicatedStorage:GetAttribute("RoundQuotaCubes") :: number?) or 3
		local roundStacked = (ReplicatedStorage:GetAttribute("RoundCubesStacked") :: number?) or 0
		local quotaMet = ReplicatedStorage:GetAttribute("QuotaMet") == true

		matchTimerLbl.Text = formatClock(timeLeft)

		local borderStroke = matchPanel:FindFirstChild("RetroBorder") :: UIStroke?
		if phase == "Active" then
			summaryCard.Visible = false
			local cleared = math.max(0, tot - rem)
			local pct = if tot > 0 then math.floor((cleared / tot) * 100) else 0
			local urgent = timeLeft <= 20
			matchHeader.Text = string.format("> SHIFT #%d // %s", roundNum, if quotaMet then "QUOTA MET!" else "ACTIVE")
			matchTimerLbl.TextColor3 = if urgent then C.Alert else C.Ink
			matchStatusLbl.Text = string.format("QUOTA: %d/%d CUBES | CLEAR: %d%% | TOWER: L%d", roundStacked, quotaCubes, pct, gridLayer)
			matchStatusLbl.TextColor3 = if quotaMet then C.Cash elseif rem <= Config.MATCH_AUTO_HIGHLIGHT_REMAINING then C.Cash else C.Bright
			local fillRatio = if tot > 0 then math.clamp(rem / tot, 0, 1) else 0
			matchBarFill.Size = UDim2.fromScale(fillRatio, 1)
			matchBarFill.BackgroundColor3 = if urgent then C.Alert elseif quotaMet then C.Cash else C.Amber
			if borderStroke then
				borderStroke.Color = if urgent then C.Alert elseif quotaMet then C.Cash else C.Amber
			end
		elseif phase == "Spawning" then
			summaryCard.Visible = false
			matchHeader.Text = string.format("> SHIFT #%d // DROP", roundNum)
			matchTimerLbl.TextColor3 = C.Ink
			matchStatusLbl.Text = "> DROPPING TALL TRASH MOUNTAINS..."
			matchStatusLbl.TextColor3 = C.Bright
			matchBarFill.Size = UDim2.fromScale(1, 1)
			matchBarFill.BackgroundColor3 = C.Bright
			if borderStroke then
				borderStroke.Color = C.Bright
			end
		elseif phase == "Cleared" then
			matchHeader.Text = string.format("> SHIFT #%d // CLEARED!", roundNum)
			matchTimerLbl.TextColor3 = C.Ink
			matchStatusLbl.Text = string.format("CLEARED 100%%! | QUOTA: %d/%d | TOWER: L%d", roundStacked, quotaCubes, gridLayer)
			matchStatusLbl.TextColor3 = C.Cash
			matchBarFill.Size = UDim2.fromScale(1, 1)
			matchBarFill.BackgroundColor3 = C.Cash
			if borderStroke then
				borderStroke.Color = C.Cash
			end
		elseif phase == "TimeUp" then
			local cleared = math.max(0, tot - rem)
			local pct = if tot > 0 then math.floor((cleared / tot) * 100) else 0
			matchHeader.Text = string.format("> SHIFT #%d // %s", roundNum, if quotaMet then "QUOTA MET" else "TIME UP")
			matchTimerLbl.TextColor3 = if quotaMet then C.Cash else C.Alert
			matchStatusLbl.Text = string.format("QUOTA: %d/%d | CLEAR: %d%% | TOWER: L%d", roundStacked, quotaCubes, pct, gridLayer)
			matchStatusLbl.TextColor3 = if quotaMet then C.Cash else C.Alert
			matchBarFill.Size = UDim2.fromScale(if quotaMet then 1 else 0, 1)
			matchBarFill.BackgroundColor3 = if quotaMet then C.Cash else C.Alert
			if borderStroke then
				borderStroke.Color = if quotaMet then C.Cash else C.Alert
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
		"CurrentRound",
		"RoundQuotaCubes",
		"RoundCubesStacked",
		"QuotaMet",
	} do
		ReplicatedStorage:GetAttributeChangedSignal(attrName):Connect(refreshMatchHUD)
	end
	refreshMatchHUD()

	Network.GridUpdated.listen(function()
		refreshMatchHUD()
	end)

	Network.MatchUpdated.listen(function(data)
		local kind = data.kind
		local payload = data.data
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
			local quotaMet = data.QuotaMet == true
			local roundNum = tonumber(data.Round) or 1
			local quotaCubes = tonumber(data.QuotaCubes) or 3
			local roundCubes = tonumber(data.RoundCubes) or 0
			local mvpName = tostring(data.MvpName or "NONE")
			local mvpBreaks = tonumber(data.MvpBreaks) or 0
			local canAdvance = isClear or quotaMet

			RetroTheme.PlayGlitchPulse(matchPanel, if canAdvance then C.Cash else C.Alert)
			SfxPlayer.Play(if canAdvance then "UpgradeBuy" else "BagFull", if canAdvance then 1.05 else 0.85, 0.92)

			local bonuses = if typeof(data.Bonuses) == "table" then (data.Bonuses :: { [string]: number }) else {}
			local myBonus = bonuses[tostring(localPlayer.UserId)] or 0
			local pct = math.floor((tonumber(data.ClearedRatio) or (if isClear then 1 else 0)) * 100)
			local cubes = tonumber(data.StackedCubes) or gridPlaced
			local layers = tonumber(data.StackedLayers) or gridLayer

			nextShiftBtn.Visible = canAdvance
			if canAdvance then
				replayBtn.Position = UDim2.fromOffset(174, 154)
				replayBtn.Size = UDim2.fromOffset(132, 38)
				replayBtn.Text = "> REPLAY"
			else
				replayBtn.Position = UDim2.fromOffset(14, 154)
				replayBtn.Size = UDim2.fromOffset(292, 38)
				replayBtn.Text = "> RETRY SHIFT #" .. tostring(roundNum)
			end

			summaryHeader.Text = if isClear
				then string.format("> SHIFT #%d CLEARED! // PROMOTED", roundNum)
				elseif quotaMet then string.format("> SHIFT #%d QUOTA MET! // READY", roundNum)
				else string.format("> SHIFT #%d FAILED // RETRY", roundNum)
			summaryStatsLbl.Text = string.format(
				"> QUOTA: %d/%d CUBES (%s) | YARD: %d%%\n> TOWER: %d CUBES (LAYER %d)\n> SHIFT BONUS: +$%d\n> SHIFT MVP: %s (%d BREAKS)",
				roundCubes,
				quotaCubes,
				if quotaMet then "PASSED" else "MISSED",
				pct,
				cubes,
				layers,
				myBonus,
				mvpName,
				mvpBreaks
			)
			RetroTheme.PlayGlitchIn(summaryCard, summaryPos, 0.06, if canAdvance then C.Cash else C.Alert)
			showToast(
				if canAdvance then string.format("SHIFT #%d COMPLETE! +$%d BONUS!", roundNum, myBonus) else "QUOTA MISSED! RETRY SHIFT!",
				if canAdvance then C.Cash else C.Alert
			)
		end
		refreshMatchHUD()
	end)

	local cursorAccum = 0
	local cursorVisible = true
	local lastPromptKey = ""
	local lastPromptTarget: Instance? = nil

	local function showTargetPrompt(key: string, targetInst: Instance?, strokeCol: Color3)
		if lastPromptKey ~= key or lastPromptTarget ~= targetInst then
			lastPromptKey = key
			lastPromptTarget = targetInst
			RetroTheme.PlayGlitchIn(targetFrame, targetBasePos, 0.14, strokeCol)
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

		local anyModalOpen = shopOpen or audioOpen
		mobilePunchBtn.Visible = isTouch and not anyModalOpen
		local usesClassSkill = UpgradeConfig.GetEquippedClass(localPlayer) ~= "Void"
		mobileSkillBtn.Visible = isTouch and not anyModalOpen and usesClassSkill
		skillHudPill.Visible = usesClassSkill
		local showTouchAction = isTouch and not anyModalOpen

		local pStats = UpgradeConfig.GetPlayerStats(localPlayer)
		local cDef = ScrapLoopMath.CLASS_DEFS[pStats.EquippedClass] or ScrapLoopMath.CLASS_DEFS.Fighter
		local readyAt = (localPlayer:GetAttribute("ClassSkillReadyAt") :: number?) or 0
		local cdLeft = math.max(0, readyAt - workspace:GetServerTimeNow())
		local accentCol = Color3.fromRGB(cDef.AccentColorRGB[1], cDef.AccentColorRGB[2], cDef.AccentColorRGB[3])
		if pStats.EquippedClass == "Barrier" then
			-- Barrier: [F] REPULSE cooldown + [R] field state
			local repLeft = math.max(0, ((localPlayer:GetAttribute("BarrierRepulseReadyAt") :: number?) or 0) - workspace:GetServerTimeNow())
			local fieldTxt = if localPlayer:GetAttribute("BarrierField") == true then "ON" else "OFF"
			local chargeAt = (localPlayer:GetAttribute("BarrierChargeStartAt") :: number?) or 0
			local repTxt = if chargeAt > 0
				then string.format("CHARGE %d%%", math.floor(100 * ScrapLoopMath.BarrierRepulseCharge(workspace:GetServerTimeNow() - chargeAt, Config.BARRIER_REPULSE_CHARGE_TIME)))
				elseif repLeft <= 0.05 then "READY (HOLD)"
				else string.format("%.1fs", repLeft)
			skillHudLbl.Text = string.format("> [F] REPULSE %s  |  [R] NULL FIELD %s", repTxt, fieldTxt)
			skillHudLbl.TextColor3 = if repLeft <= 0.05 then C.Bright else C.Amber
			skillPillStroke.Color = accentCol
			skillCdFill.Size = UDim2.fromScale(math.clamp(1 - repLeft / Config.BARRIER_REPULSE_COOLDOWN, 0, 1), 1)
			skillCdFill.BackgroundColor3 = if repLeft <= 0.05 then C.Cash else accentCol
		elseif cdLeft <= 0.05 then
			skillHudLbl.Text = string.format("> [F] %s // %s [LV %d READY]", cDef.Name, cDef.SkillName, pStats.ClassSkillLevel)
			skillHudLbl.TextColor3 = C.Bright
			skillPillStroke.Color = accentCol
			skillCdFill.Size = UDim2.fromScale(1, 1)
			skillCdFill.BackgroundColor3 = C.Cash
			mobileSkillLbl.Text = "READY"
			mobileSkillLbl.TextColor3 = C.Cash
		else
			local ratio = math.clamp(1 - cdLeft / math.max(0.1, ScrapLoopMath.GetClassSkillSpec(pStats.EquippedClass, pStats.ClassSkillLevel, pStats.PunchDamage).Cooldown), 0, 1)
			skillHudLbl.Text = string.format("> [F] %s // %s [%.1fs]", cDef.Name, cDef.SkillName, cdLeft)
			skillHudLbl.TextColor3 = C.Amber
			skillPillStroke.Color = C.Dim
			skillCdFill.Size = UDim2.fromScale(ratio, 1)
			skillCdFill.BackgroundColor3 = accentCol
			mobileSkillLbl.Text = string.format("%.1fs", cdLeft)
			mobileSkillLbl.TextColor3 = C.Amber
		end

		local ctx = GrabController.GetLookContext()

		if ctx.Kind == "Scrap" then
			local mut = if ctx.Target then (ctx.Target:GetAttribute("Mutation") :: string?) else nil
			local mDef = if mut and mut ~= "None" then ScrapLoopMath.MUTATION_DEFS[mut :: ScrapLoopMath.MutationId] else nil
			local promptCol = if mDef then Color3.fromRGB(mDef.ColorRGB[1], mDef.ColorRGB[2], mDef.ColorRGB[3]) else C.Bright
			crosshair.Size = UDim2.fromOffset(10, 10)
			crosshair.BackgroundColor3 = promptCol

			hpTrack.Visible = false
			targetFrame.Size = UDim2.fromOffset(if mDef then 320 else 276, 32)
			targetLabel.TextColor3 = promptCol
			targetLabel.Text = if mDef
				then string.format("> [%s] %s", mDef.DisplayName, if isTouch then "[กดค้าง] เก็บ" else "[E ค้าง] ดูดเก็บ")
				elseif isTouch then "> [กดค้าง] ดูดเก็บ Scrap รอบตัว"
				else "> [E ค้าง] ดูดเก็บ Scrap รอบตัว"
			showTargetPrompt("Scrap", ctx.Target, promptCol)

			mobileActionBtn.Visible = showTouchAction
			setMobileActionStyle("> ACT // [HOLD]", "COLLECT SCRAP", RetroTheme.Icons.Scrap, promptCol)
			return
		end

		if ctx.Kind == "TrashCube" then
			local cMut = if ctx.Target then (ctx.Target:GetAttribute("CubeMutDisplay") :: string?) else nil
			local cMult = if ctx.Target then (ctx.Target:GetAttribute("CubeMutMult") :: number?) else nil
			local hasMut = typeof(cMut) == "string" and cMut ~= "NORMAL" and cMut ~= "None"
			crosshair.Size = UDim2.fromOffset(10, 10)
			crosshair.BackgroundColor3 = if hasMut then C.Cash else C.Cube

			hpTrack.Visible = false
			targetFrame.Size = UDim2.fromOffset(if hasMut then 346 else 290, 32)
			targetLabel.TextColor3 = if hasMut then C.Cash else C.Cube
			targetLabel.Text = if hasMut
				then string.format("> %s [%s x%.1f]", if isTouch then "[TAP] เก็บ" else "[E] เก็บ", cMut, cMult or 1.0)
				elseif isTouch then "> [TAP] เก็บก้อนขยะเข้ากระเป๋า"
				else "> [E] เก็บก้อนขยะเข้ากระเป๋า"
			showTargetPrompt("TrashCube", ctx.Target, if hasMut then C.Cash else C.Cube)

			mobileActionBtn.Visible = showTouchAction
			setMobileActionStyle("> ACT // [TAP]", "GRAB CUBE", RetroTheme.Icons.Cube, if hasMut then C.Cash else C.Cube)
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

			mobileActionBtn.Visible = showTouchAction
			setMobileActionStyle("> GRID // [TAP]", "SELL & STACK", RetroTheme.Icons.Cash, C.Cash)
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
				elseif isTouch then string.format("> [กดค้าง] ใส่ขยะ (%d/%d)", compactorStored, compactorCapacity)
				else string.format("> [E] ใส่ขยะ (%d/%d)", compactorStored, compactorCapacity)
			showTargetPrompt("Compactor", ctx.Target, if compBusy then C.Alert else C.Amber)

			mobileActionBtn.Visible = showTouchAction
			if compBusy then
				setMobileActionStyle("> COMPACTOR // WAIT", "CRUSHING...", RetroTheme.Icons.Compactor, C.Alert)
			else
				setMobileActionStyle("> COMPACTOR // [HOLD]", "FEED HOPPER", RetroTheme.Icons.Compactor, C.Amber)
			end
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

			mobileActionBtn.Visible = showTouchAction
			setMobileActionStyle("> DOCK // [TAP]", "UPGRADES", RetroTheme.Icons.Power, C.Cash)
			return
		end

		local nearbyScrapReady = false
		if showTouchAction then
			local scrapCount = (localPlayer:GetAttribute("Scrap") :: number?) or 0
			local maxScrap = UpgradeConfig.GetPlayerStats(localPlayer).MaxScrap
			if scrapCount < maxScrap and GrabController.HasNearbyScrap() then
				nearbyScrapReady = true
			end
		end

		if nearbyScrapReady then
			mobileActionBtn.Visible = true
			setMobileActionStyle("> VACUUM // [HOLD]", "COLLECT SCRAP", RetroTheme.Icons.Scrap, C.Bright)
		else
			mobileActionBtn.Visible = false
		end

		local hoveredTrash = PunchController.GetHoveredTrash()
		if hoveredTrash then
			local hp = (hoveredTrash:GetAttribute("HP") :: number?) or 0
			local maxHp = (hoveredTrash:GetAttribute("MaxHP") :: number?) or 1
			local displayName = (hoveredTrash:GetAttribute("DisplayName") :: string?) or hoveredTrash.Name
			local mut = hoveredTrash:GetAttribute("Mutation")
			local mDef = if typeof(mut) == "string" and mut ~= "None"
				then ScrapLoopMath.MUTATION_DEFS[mut :: ScrapLoopMath.MutationId]
				else nil
			local promptCol = if mDef then Color3.fromRGB(mDef.ColorRGB[1], mDef.ColorRGB[2], mDef.ColorRGB[3]) else C.Amber

			crosshair.Size = UDim2.fromOffset(10, 10)
			crosshair.BackgroundColor3 = if mDef then promptCol else C.Bright

			hpTrack.Visible = true
			targetFrame.Size = UDim2.fromOffset(if mDef then 320 else 276, 48)
			targetLabel.TextColor3 = if mDef then promptCol else C.Bright
			targetLabel.Text = if mDef
				then string.format("[%s x%.2f] %s [%d/%d]", mDef.DisplayName, mDef.Multiplier, string.upper(displayName), hp, maxHp)
				else string.format("%s [%d/%d]", string.upper(displayName), hp, maxHp)
			hpFill.Size = UDim2.fromScale(math.clamp(hp / math.max(maxHp, 1), 0, 1), 1)
			showTargetPrompt("Trash", hoveredTrash, promptCol)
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
