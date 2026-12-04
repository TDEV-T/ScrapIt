--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local RetroTheme = require(Shared:WaitForChild("RetroTheme"))

local PunchController = require(script.Parent:WaitForChild("PunchController"))
local GrabController = require(script.Parent:WaitForChild("GrabController"))
local SfxPlayer = require(script.Parent:WaitForChild("SfxPlayer"))

local COMPACTOR_STEAM_TEXTURE = "rbxassetid://118454347940956"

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

local gridPlaced = 0
local gridLayer = 1

function HUDController.Init()
	local playerGui = localPlayer:WaitForChild("PlayerGui")
	local isTouch = UserInputService.TouchEnabled and not UserInputService.MouseEnabled
	local C = RetroTheme.Colors

	local gui = Instance.new("ScreenGui")
	gui.Name = "ScrapItHUD"
	gui.DisplayOrder = 10
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.Parent = playerGui

	-- Crisp 8-Bit Pixel Crosshair + Corner Brackets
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

	-- Bottom-Left CRT System Telemetry Card
	local statsCard = Instance.new("Frame")
	statsCard.Name = "StatsCard"
	statsCard.AnchorPoint = Vector2.new(0, 1)
	statsCard.Position = UDim2.new(0, 20, 1, -20)
	statsCard.Size = UDim2.fromOffset(332, 192)
	statsCard.Parent = gui
	RetroTheme.StylePanel(statsCard, C.Dim, C.Bg, 0.12)
	RetroTheme.AddCornerTicks(statsCard, C.Bright, 4)
	RetroTheme.AddScanlines(statsCard, 22, 0.85)

	local statsHeader = RetroTheme.AddHeaderSlab(statsCard, "> SYS // SCRAP_OS v1.0", 20)

	local scrapTitle = Instance.new("TextLabel")
	scrapTitle.Size = UDim2.new(1, -20, 0, 24)
	scrapTitle.Position = UDim2.fromOffset(10, 26)
	scrapTitle.BackgroundTransparency = 1
	scrapTitle.Font = RetroTheme.Fonts.Pixel
	scrapTitle.TextSize = 18
	scrapTitle.TextXAlignment = Enum.TextXAlignment.Left
	scrapTitle.TextColor3 = C.Bright
	scrapTitle.Text = string.format("SCRAP: 00/%02d", Config.MAX_SCRAP)
	scrapTitle.ZIndex = 4
	scrapTitle.Parent = statsCard

	local _, scrapCells = RetroTheme.BuildSegmentedBar(
		statsCard,
		Config.MAX_SCRAP,
		UDim2.fromOffset(10, 52),
		UDim2.new(1, -20, 0, 12)
	)

	local cubeTitle = Instance.new("TextLabel")
	cubeTitle.Size = UDim2.new(1, -20, 0, 22)
	cubeTitle.Position = UDim2.fromOffset(10, 72)
	cubeTitle.BackgroundTransparency = 1
	cubeTitle.Font = RetroTheme.Fonts.Pixel
	cubeTitle.TextSize = 17
	cubeTitle.TextXAlignment = Enum.TextXAlignment.Left
	cubeTitle.TextColor3 = C.Cube
	cubeTitle.Text = string.format("CUBES: 0/%d", Config.MAX_CUBES)
	cubeTitle.ZIndex = 4
	cubeTitle.Parent = statsCard

	local compLabel = Instance.new("TextLabel")
	compLabel.Size = UDim2.new(1, -20, 0, 20)
	compLabel.Position = UDim2.fromOffset(10, 98)
	compLabel.BackgroundTransparency = 1
	compLabel.Font = RetroTheme.Fonts.Mono
	compLabel.TextSize = 15
	compLabel.TextXAlignment = Enum.TextXAlignment.Left
	compLabel.TextColor3 = C.Amber
	compLabel.Text = string.format("COMPACTOR: 0/%d | STK: 0 (L1)", Config.COMPACTOR_CAPACITY)
	compLabel.ZIndex = 4
	compLabel.Parent = statsCard

	local _, compCells = RetroTheme.BuildSegmentedBar(
		statsCard,
		Config.COMPACTOR_CAPACITY,
		UDim2.fromOffset(10, 121),
		UDim2.new(1, -20, 0, 10)
	)

	local divider = Instance.new("Frame")
	divider.Size = UDim2.new(1, -20, 0, 1)
	divider.Position = UDim2.fromOffset(10, 140)
	divider.BackgroundColor3 = C.Dim
	divider.BorderSizePixel = 0
	divider.ZIndex = 3
	divider.Parent = statsCard

	local subStats = Instance.new("TextLabel")
	subStats.Size = UDim2.new(1, -20, 0, 28)
	subStats.Position = UDim2.fromOffset(10, 150)
	subStats.BackgroundTransparency = 1
	subStats.Font = RetroTheme.Fonts.Pixel
	subStats.TextSize = 20
	subStats.TextXAlignment = Enum.TextXAlignment.Left
	subStats.TextColor3 = C.Cash
	subStats.Text = "CREDITS: $0"
	subStats.ZIndex = 4
	subStats.Parent = statsCard

	-- Top-Left CRT Controls Card (kept clear below Roblox topbar >= 64px)
	local controlsCard = Instance.new("Frame")
	controlsCard.Name = "ControlsTerminal"
	controlsCard.Position = UDim2.fromOffset(20, 66)
	controlsCard.Size = UDim2.fromOffset(376, 124)
	controlsCard.Parent = gui
	RetroTheme.StylePanel(controlsCard, C.Dim, C.Bg, 0.2)
	RetroTheme.AddCornerTicks(controlsCard, C.Amber, 3)
	RetroTheme.AddScanlines(controlsCard, 15, 0.87)

	RetroTheme.AddHeaderSlab(controlsCard, "> CMD // FIELD_OPS", 20)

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
		then "> [แตะขยะ] ต่อยกองขยะ -> ดรอป Scrap\n> [เล็ง + แตะ] เก็บเข้ากระเป๋า\n> [เครื่องบีบ] ใส่ครบ 5 -> ก้อนขยะ\n> [จุดขาย] วางก้อนบน Grid 4x4!"
		else "> [LMB / F]  ต่อยกองขยะ -> ดรอป Scrap\n> [E]        เก็บ Scrap / ใส่เครื่องบีบ\n> [E] ก้อน   เก็บก้อนขยะ (ครบ 5 ชิ้น)\n> [E] จุดขาย ขาย & ต่อก้อน Grid 4x4!"
	controlsText.ZIndex = 4
	controlsText.Parent = controlsCard

	-- Mobile Context Action Button (bottom-right, >= 52 units)
	local mobileActionBtn = Instance.new("TextButton")
	mobileActionBtn.Name = "MobileActionButton"
	mobileActionBtn.AnchorPoint = Vector2.new(1, 1)
	mobileActionBtn.Position = UDim2.new(1, -24, 1, -110)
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
	-- Follow LihFolk UI Spec: flash colour rather than mutating TextSize
	local function flashLabel(lbl: TextLabel, baseColor: Color3)
		lbl.TextColor3 = C.Flash
		TweenService:Create(
			lbl,
			TweenInfo.new(0.20, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ TextColor3 = baseColor }
		):Play()
	end

	local function refreshStats()
		local scrap = (localPlayer:GetAttribute("Scrap") :: number?) or 0
		local cubesInBag = (localPlayer:GetAttribute("Cubes") :: number?) or 0
		local cash = (localPlayer:GetAttribute("Cash") :: number?) or 0

		scrapTitle.Text = string.format("SCRAP: %02d/%02d", scrap, Config.MAX_SCRAP)
		local scrapCol = if scrap >= Config.MAX_SCRAP then C.Alert else C.Bright
		if scrap > prevScrap then
			flashLabel(scrapTitle, scrapCol)
		else
			scrapTitle.TextColor3 = scrapCol
		end
		prevScrap = scrap

		RetroTheme.UpdateSegmentedBar(
			scrapCells,
			math.clamp(scrap, 0, Config.MAX_SCRAP),
			if scrap >= Config.MAX_SCRAP then C.Alert else C.Amber
		)

		cubeTitle.Text = string.format("CUBES: %d/%d", cubesInBag, Config.MAX_CUBES)

		local compStr = if compactorState == "Compacting"
			then "CRUSHING"
			else string.format("%d/%d", compactorStored, compactorCapacity)
		compLabel.Text = string.format("COMPACTOR: %s | STK:%d (L%d)", compStr, gridPlaced, gridLayer)

		local filledComp = if compactorState == "Compacting"
			then Config.COMPACTOR_CAPACITY
			else math.clamp(compactorStored, 0, Config.COMPACTOR_CAPACITY)
		RetroTheme.UpdateSegmentedBar(
			compCells,
			filledComp,
			if compactorState == "Compacting" then C.Bright else C.Amber
		)

		subStats.Text = string.format("CREDITS: $%d", cash)
		if cash > prevCash then
			flashLabel(subStats, C.Cash)
		end
		prevCash = cash
	end

	localPlayer:GetAttributeChangedSignal("Scrap"):Connect(refreshStats)
	localPlayer:GetAttributeChangedSignal("Cubes"):Connect(refreshStats)
	localPlayer:GetAttributeChangedSignal("Cash"):Connect(refreshStats)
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
	local function showToast(msg: string, accentBg: Color3)
		toastToken += 1
		local myToken = toastToken
		toastLabel.Text = "> " .. string.upper(msg)
		toastLabel.BackgroundColor3 = accentBg
		toastLabel.BackgroundTransparency = 0.06
		toastLabel.TextTransparency = 0
		toastStroke.Transparency = 0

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
		if scrapNow >= Config.MAX_SCRAP and prevNotifiedScrap < Config.MAX_SCRAP then
			showToast("SCRAP BAG FULL! FEED COMPACTOR!", C.Bright)
		end
		prevNotifiedScrap = scrapNow
	end)

	localPlayer:GetAttributeChangedSignal("BagFullWarnAt"):Connect(function()
		local warnMsg = localPlayer:GetAttribute("BagFullWarn")
		if typeof(warnMsg) == "string" and #warnMsg > 0 then
			showToast(warnMsg, C.Alert)
			flashLabel(scrapTitle, C.Alert)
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
			SfxPlayer.Play("CompactorFeed", 0.96 + math.random() * 0.12, 0.82)
		end

		if nextState == "Compacting" then
			if prevCompactorState ~= "Compacting" then
				task.delay(0.35, function()
					SfxPlayer.Play("CompactorSlam", 0.96, 0.90)
					spawnCompactorSteamBurst()
				end)
			end
			showToast("COMPACTING TRASH CUBE...", C.Amber)
		elseif nextState == "Idle" then
			if prevCompactorState == "Compacting" then
				SfxPlayer.Play("CubeEject", 1.0, 0.88)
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

	local cursorAccum = 0
	local cursorVisible = true

	RunService.RenderStepped:Connect(function(dt: number)
		cursorAccum += dt
		if cursorAccum >= 0.48 then
			cursorAccum = 0
			cursorVisible = not cursorVisible
			statsHeader.Text = if cursorVisible then "> SYS // SCRAP_OS v1.0  _" else "> SYS // SCRAP_OS v1.0   "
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

			targetFrame.Visible = true
			hpTrack.Visible = false
			targetFrame.Size = UDim2.fromOffset(250, 32)
			targetLabel.TextColor3 = C.Bright
			targetLabel.Text = if isTouch then "> [TAP] เก็บ Scrap เข้าตัว" else "> [E] เก็บ Scrap เข้าตัว"

			mobileActionBtn.Visible = isTouch
			mobileActionBtn.Text = "> COLLECT SCRAP"
			mobileActionBtn.BackgroundColor3 = C.Bright
			return
		end

		if ctx.Kind == "TrashCube" then
			crosshair.Size = UDim2.fromOffset(10, 10)
			crosshair.BackgroundColor3 = C.Cube

			targetFrame.Visible = true
			hpTrack.Visible = false
			targetFrame.Size = UDim2.fromOffset(290, 32)
			targetLabel.TextColor3 = C.Cube
			targetLabel.Text = if isTouch then "> [TAP] เก็บก้อนขยะเข้ากระเป๋า" else "> [E] เก็บก้อนขยะเข้ากระเป๋า"

			mobileActionBtn.Visible = isTouch
			mobileActionBtn.Text = "> GRAB CUBE"
			mobileActionBtn.BackgroundColor3 = C.Cube
			return
		end

		if ctx.Kind == "GridStation" then
			crosshair.Size = UDim2.fromOffset(10, 10)
			crosshair.BackgroundColor3 = C.Cash

			targetFrame.Visible = true
			hpTrack.Visible = false
			targetFrame.Size = UDim2.fromOffset(336, 32)
			targetLabel.TextColor3 = C.Cash
			targetLabel.Text = if isTouch
				then string.format("> [TAP] ขาย & ต่อก้อน (L%d | %d)", gridLayer, gridPlaced)
				else string.format("> [E] ขาย & ต่อก้อน (L%d | %d)", gridLayer, gridPlaced)

			mobileActionBtn.Visible = isTouch
			mobileActionBtn.Text = "> SELL & STACK"
			mobileActionBtn.BackgroundColor3 = C.Cash
			return
		end

		if ctx.Kind == "Compactor" then
			crosshair.Size = UDim2.fromOffset(10, 10)
			crosshair.BackgroundColor3 = C.Bright

			targetFrame.Visible = true
			hpTrack.Visible = false
			targetFrame.Size = UDim2.fromOffset(296, 32)
			targetLabel.TextColor3 = C.Bright
			targetLabel.Text = if isTouch
				then "> [TAP] ใส่ Scrap เข้าเครื่องบีบ"
				else "> [E] ใส่ Scrap เข้าเครื่องบีบ"

			mobileActionBtn.Visible = isTouch
			mobileActionBtn.Text = "> FEED HOPPER"
			mobileActionBtn.BackgroundColor3 = C.Bright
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

			targetFrame.Visible = true
			hpTrack.Visible = true
			targetFrame.Size = UDim2.fromOffset(276, 48)
			targetLabel.TextColor3 = C.Bright
			targetLabel.Text = string.format("%s [%d/%d]", string.upper(displayName), hp, maxHp)
			hpFill.Size = UDim2.fromScale(math.clamp(hp / math.max(maxHp, 1), 0, 1), 1)
			return
		end

		crosshair.Size = UDim2.fromOffset(6, 6)
		crosshair.BackgroundColor3 = C.Amber
		targetFrame.Visible = false
	end)
end

return HUDController
