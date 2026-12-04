--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local PunchController = require(script.Parent:WaitForChild("PunchController"))
local GrabController = require(script.Parent:WaitForChild("GrabController"))

local localPlayer = Players.LocalPlayer
local HUDController = {}

local compactorStored = 0
local compactorCapacity = Config.COMPACTOR_CAPACITY
local compactorState = "Idle"

local gridPlaced = 0
local gridLayer = 1

local function addCorner(parent: GuiObject, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

function HUDController.Init()
	local playerGui = localPlayer:WaitForChild("PlayerGui")
	local isTouch = UserInputService.TouchEnabled and not UserInputService.MouseEnabled

	local gui = Instance.new("ScreenGui")
	gui.Name = "ScrapItHUD"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.Parent = playerGui

	-- Center Crosshair
	local crosshair = Instance.new("Frame")
	crosshair.Name = "Crosshair"
	crosshair.AnchorPoint = Vector2.new(0.5, 0.5)
	crosshair.Position = UDim2.fromScale(0.5, 0.5)
	crosshair.Size = UDim2.fromOffset(10, 10)
	crosshair.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	crosshair.BorderSizePixel = 0
	crosshair.Parent = gui
	addCorner(crosshair, 99)

	local crosshairStroke = Instance.new("UIStroke")
	crosshairStroke.Thickness = 2
	crosshairStroke.Color = Color3.fromRGB(20, 20, 25)
	crosshairStroke.Parent = crosshair

	-- Crisp 4-tick hitmarker on punch hit confirm
	local hitMarker = Instance.new("Frame")
	hitMarker.Name = "HitMarker"
	hitMarker.AnchorPoint = Vector2.new(0.5, 0.5)
	hitMarker.Position = UDim2.fromScale(0.5, 0.5)
	hitMarker.Size = UDim2.fromOffset(22, 22)
	hitMarker.BackgroundTransparency = 1
	hitMarker.Visible = false
	hitMarker.Parent = gui

	local hitTicks: { Frame } = {}
	for _, spec in {
		{ x = -7, y = -7, rot = 45 },
		{ x = 7, y = -7, rot = -45 },
		{ x = -7, y = 7, rot = -45 },
		{ x = 7, y = 7, rot = 45 },
	} do
		local tickFrame = Instance.new("Frame")
		tickFrame.AnchorPoint = Vector2.new(0.5, 0.5)
		tickFrame.Position = UDim2.new(0.5, spec.x, 0.5, spec.y)
		tickFrame.Size = UDim2.fromOffset(3, 9)
		tickFrame.Rotation = spec.rot
		tickFrame.BackgroundColor3 = Color3.fromRGB(255, 220, 100)
		tickFrame.BorderSizePixel = 0
		tickFrame.Parent = hitMarker
		addCorner(tickFrame, 2)
		table.insert(hitTicks, tickFrame)
	end

	local hitMarkerTimer = 0
	Remotes.Get("TrashDamaged").OnClientEvent:Connect(function(_t: unknown, _hp: unknown, _m: unknown, hitPos: unknown)
		local cam = workspace.CurrentCamera
		if cam and typeof(hitPos) == "Vector3" and (cam.CFrame.Position - hitPos).Magnitude <= Config.PUNCH_RANGE + 5 then
			hitMarkerTimer = 0.13
		end
	end)

	-- Target / Prompt Label below crosshair
	local targetFrame = Instance.new("Frame")
	targetFrame.Name = "TargetPrompt"
	targetFrame.AnchorPoint = Vector2.new(0.5, 0)
	targetFrame.Position = UDim2.new(0.5, 0, 0.5, 24)
	targetFrame.Size = UDim2.fromOffset(270, 44)
	targetFrame.BackgroundColor3 = Color3.fromRGB(20, 24, 30)
	targetFrame.BackgroundTransparency = 0.25
	targetFrame.Visible = false
	targetFrame.Parent = gui
	addCorner(targetFrame, 8)

	local targetLabel = Instance.new("TextLabel")
	targetLabel.Size = UDim2.new(1, -16, 0, 22)
	targetLabel.Position = UDim2.fromOffset(8, 4)
	targetLabel.BackgroundTransparency = 1
	targetLabel.Font = Enum.Font.GothamBold
	targetLabel.TextSize = 14
	targetLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	targetLabel.Text = ""
	targetLabel.Parent = targetFrame

	local hpTrack = Instance.new("Frame")
	hpTrack.Size = UDim2.new(1, -24, 0, 8)
	hpTrack.Position = UDim2.fromOffset(12, 30)
	hpTrack.BackgroundColor3 = Color3.fromRGB(45, 50, 60)
	hpTrack.BorderSizePixel = 0
	hpTrack.Parent = targetFrame
	addCorner(hpTrack, 4)

	local hpFill = Instance.new("Frame")
	hpFill.Size = UDim2.fromScale(1, 1)
	hpFill.BackgroundColor3 = Color3.fromRGB(255, 165, 55)
	hpFill.BorderSizePixel = 0
	hpFill.Parent = hpTrack
	addCorner(hpFill, 4)

	-- Bottom-Left Inventory + Compactor + Grid Card
	local statsCard = Instance.new("Frame")
	statsCard.Name = "StatsCard"
	statsCard.AnchorPoint = Vector2.new(0, 1)
	statsCard.Position = UDim2.new(0, 22, 1, -22)
	statsCard.Size = UDim2.fromOffset(300, 146)
	statsCard.BackgroundColor3 = Color3.fromRGB(18, 22, 28)
	statsCard.BackgroundTransparency = 0.18
	statsCard.Parent = gui
	addCorner(statsCard, 12)

	local cardStroke = Instance.new("UIStroke")
	cardStroke.Color = Color3.fromRGB(70, 82, 98)
	cardStroke.Thickness = 1.5
	cardStroke.Parent = statsCard

	local scrapTitle = Instance.new("TextLabel")
	scrapTitle.Size = UDim2.new(1, -24, 0, 24)
	scrapTitle.Position = UDim2.fromOffset(12, 10)
	scrapTitle.BackgroundTransparency = 1
	scrapTitle.Font = Enum.Font.GothamBlack
	scrapTitle.TextSize = 18
	scrapTitle.TextXAlignment = Enum.TextXAlignment.Left
	scrapTitle.TextColor3 = Color3.fromRGB(255, 205, 80)
	scrapTitle.Text = "SCRAP: 0 / " .. tostring(Config.MAX_SCRAP)
	scrapTitle.Parent = statsCard

	local scrapBarBg = Instance.new("Frame")
	scrapBarBg.Size = UDim2.new(1, -24, 0, 8)
	scrapBarBg.Position = UDim2.fromOffset(12, 36)
	scrapBarBg.BackgroundColor3 = Color3.fromRGB(40, 46, 56)
	scrapBarBg.BorderSizePixel = 0
	scrapBarBg.Parent = statsCard
	addCorner(scrapBarBg, 4)

	local scrapBarFill = Instance.new("Frame")
	scrapBarFill.Size = UDim2.fromScale(0, 1)
	scrapBarFill.BackgroundColor3 = Color3.fromRGB(255, 185, 55)
	scrapBarFill.BorderSizePixel = 0
	scrapBarFill.Parent = scrapBarBg
	addCorner(scrapBarFill, 4)

	local cubeTitle = Instance.new("TextLabel")
	cubeTitle.Size = UDim2.new(1, -24, 0, 24)
	cubeTitle.Position = UDim2.fromOffset(12, 50)
	cubeTitle.BackgroundTransparency = 1
	cubeTitle.Font = Enum.Font.GothamBlack
	cubeTitle.TextSize = 17
	cubeTitle.TextXAlignment = Enum.TextXAlignment.Left
	cubeTitle.TextColor3 = Color3.fromRGB(100, 225, 255)
	cubeTitle.Text = "CUBES IN BAG: 0 / " .. tostring(Config.MAX_CUBES)
	cubeTitle.Parent = statsCard

	local compLabel = Instance.new("TextLabel")
	compLabel.Size = UDim2.new(1, -24, 0, 20)
	compLabel.Position = UDim2.fromOffset(12, 78)
	compLabel.BackgroundTransparency = 1
	compLabel.Font = Enum.Font.GothamBold
	compLabel.TextSize = 13
	compLabel.TextXAlignment = Enum.TextXAlignment.Left
	compLabel.TextColor3 = Color3.fromRGB(190, 225, 235)
	compLabel.Text = string.format("COMPACTOR: 0/%d  |  STACKED: 0 (L1)", Config.COMPACTOR_CAPACITY)
	compLabel.Parent = statsCard

	local subStats = Instance.new("TextLabel")
	subStats.Size = UDim2.new(1, -24, 0, 24)
	subStats.Position = UDim2.fromOffset(12, 110)
	subStats.BackgroundTransparency = 1
	subStats.Font = Enum.Font.GothamBlack
	subStats.TextSize = 16
	subStats.TextXAlignment = Enum.TextXAlignment.Left
	subStats.TextColor3 = Color3.fromRGB(130, 245, 165)
	subStats.Text = "CASH: $0"
	subStats.Parent = statsCard

	-- Top-Left Controls Card
	local controlsCard = Instance.new("Frame")
	controlsCard.Position = UDim2.fromOffset(22, 22)
	controlsCard.Size = UDim2.fromOffset(330, 114)
	controlsCard.BackgroundColor3 = Color3.fromRGB(18, 22, 28)
	controlsCard.BackgroundTransparency = 0.28
	controlsCard.Parent = gui
	addCorner(controlsCard, 10)

	local controlsText = Instance.new("TextLabel")
	controlsText.Size = UDim2.new(1, -20, 1, -16)
	controlsText.Position = UDim2.fromOffset(10, 8)
	controlsText.BackgroundTransparency = 1
	controlsText.Font = Enum.Font.GothamMedium
	controlsText.TextSize = 13
	controlsText.TextXAlignment = Enum.TextXAlignment.Left
	controlsText.TextYAlignment = Enum.TextYAlignment.Top
	controlsText.TextColor3 = Color3.fromRGB(230, 236, 245)
	controlsText.Text = if isTouch
		then "[แตะขยะ] ต่อยขยะ -> ดรอป 1 Scrap\n[เล็ง + แตะ] เก็บ Scrap เข้าตัว\n[เล็งเครื่องบีบ + แตะ] ใส่ Scrap (ครบ 5 -> ก้อนขยะ)\n[เล็งก้อนขยะ + แตะ] เก็บ -> ใส่เครื่องขาย (ต่อขึ้น Grid 4x4!)"
		else "[Click ซ้าย / F] ต่อยขยะ -> ดรอป 1 Scrap\n[เล็ง + กด E] เก็บ Scrap เข้าตัว\n[เล็งเครื่องบีบ + กด E] ใส่ Scrap (ครบ 5 -> ก้อนขยะ)\n[เล็งก้อนขยะ + กด E] เก็บ -> ใส่เครื่องขาย (ต่อขึ้น Grid 4x4!)"
	controlsText.Parent = controlsCard

	-- Mobile Context Action Button (bottom-right)
	local mobileActionBtn = Instance.new("TextButton")
	mobileActionBtn.Name = "MobileActionButton"
	mobileActionBtn.AnchorPoint = Vector2.new(1, 1)
	mobileActionBtn.Position = UDim2.new(1, -24, 1, -110)
	mobileActionBtn.Size = UDim2.fromOffset(158, 56)
	mobileActionBtn.BackgroundColor3 = Color3.fromRGB(55, 165, 230)
	mobileActionBtn.Font = Enum.Font.GothamBlack
	mobileActionBtn.TextSize = 16
	mobileActionBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	mobileActionBtn.Text = "เก็บ"
	mobileActionBtn.Visible = false
	mobileActionBtn.Parent = gui
	addCorner(mobileActionBtn, 14)

	mobileActionBtn.Activated:Connect(function()
		GrabController.PerformContextInteract()
	end)

	local function refreshStats()
		local scrap = (localPlayer:GetAttribute("Scrap") :: number?) or 0
		local cubesInBag = (localPlayer:GetAttribute("Cubes") :: number?) or 0
		local cash = (localPlayer:GetAttribute("Cash") :: number?) or 0

		scrapTitle.Text = string.format("SCRAP: %d / %d", scrap, Config.MAX_SCRAP)
		local ratio = math.clamp(scrap / Config.MAX_SCRAP, 0, 1)
		TweenService:Create(
			scrapBarFill,
			TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Size = UDim2.fromScale(ratio, 1) }
		):Play()

		cubeTitle.Text = string.format("CUBES IN BAG: %d / %d", cubesInBag, Config.MAX_CUBES)

		local compStr = if compactorState == "Compacting"
			then "COMPACTING"
			else string.format("%d/%d", compactorStored, compactorCapacity)
		compLabel.Text = string.format("COMPACTOR: %s  |  STACKED: %d (L%d)", compStr, gridPlaced, gridLayer)

		subStats.Text = string.format("CASH: $%d", cash)
	end

	localPlayer:GetAttributeChangedSignal("Scrap"):Connect(refreshStats)
	localPlayer:GetAttributeChangedSignal("Cubes"):Connect(refreshStats)
	localPlayer:GetAttributeChangedSignal("Cash"):Connect(refreshStats)
	refreshStats()

	local toastLabel = Instance.new("TextLabel")
	toastLabel.AnchorPoint = Vector2.new(0.5, 0)
	toastLabel.Position = UDim2.new(0.5, 0, 0.14, 0)
	toastLabel.Size = UDim2.fromOffset(330, 38)
	toastLabel.BackgroundColor3 = Color3.fromRGB(30, 145, 75)
	toastLabel.BackgroundTransparency = 1
	toastLabel.TextTransparency = 1
	toastLabel.Font = Enum.Font.GothamBlack
	toastLabel.TextSize = 18
	toastLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	toastLabel.Text = ""
	toastLabel.Parent = gui
	addCorner(toastLabel, 8)

	local function showToast(msg: string, bg: Color3)
		toastLabel.Text = msg
		toastLabel.BackgroundColor3 = bg
		toastLabel.BackgroundTransparency = 0.15
		toastLabel.TextTransparency = 0
		task.delay(1.4, function()
			TweenService:Create(toastLabel, TweenInfo.new(0.35), {
				BackgroundTransparency = 1,
				TextTransparency = 1,
			}):Play()
		end)
	end

	Remotes.Get("CubeSold").OnClientEvent:Connect(function(_pos: unknown, amount: unknown, customText: unknown)
		local label = if typeof(customText) == "string" then customText else "Placed!"
		showToast(string.format("%s +$%s", label, tostring(amount)), Color3.fromRGB(35, 160, 80))
	end)

	Remotes.Get("CompactorUpdated").OnClientEvent:Connect(function(stored: unknown, cap: unknown, state: unknown)
		if typeof(stored) == "number" then
			compactorStored = stored
		end
		if typeof(cap) == "number" then
			compactorCapacity = cap
		end
		if typeof(state) == "string" then
			compactorState = state
		end
		refreshStats()

		if state == "Compacting" then
			showToast("Compacting Trash Cube...", Color3.fromRGB(215, 140, 30))
		elseif stored == 0 and state == "Idle" then
			local made = (localPlayer:GetAttribute("CubesMade") :: number?) or 0
			if made > 0 then
				showToast("Trash Cube Ready! Press E to Collect!", Color3.fromRGB(55, 130, 210))
			end
		end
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

	RunService.RenderStepped:Connect(function(dt: number)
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
			crosshair.Size = UDim2.fromOffset(14, 14)
			crosshair.BackgroundColor3 = Color3.fromRGB(255, 225, 95)

			targetFrame.Visible = true
			hpTrack.Visible = false
			targetFrame.Size = UDim2.fromOffset(225, 32)
			targetLabel.Text = if isTouch then "[แตะ] เก็บ Scrap เข้าตัว" else "[กด E] เก็บ Scrap เข้าตัว"

			mobileActionBtn.Visible = isTouch
			mobileActionBtn.Text = "เก็บ Scrap"
			mobileActionBtn.BackgroundColor3 = Color3.fromRGB(225, 165, 50)
			return
		end

		if ctx.Kind == "TrashCube" then
			crosshair.Size = UDim2.fromOffset(14, 14)
			crosshair.BackgroundColor3 = Color3.fromRGB(95, 235, 255)

			targetFrame.Visible = true
			hpTrack.Visible = false
			targetFrame.Size = UDim2.fromOffset(265, 32)
			targetLabel.Text = if isTouch then "[แตะ] เก็บก้อนขยะเข้ากระเป๋า" else "[กด E] เก็บก้อนขยะเข้ากระเป๋า"

			mobileActionBtn.Visible = isTouch
			mobileActionBtn.Text = "เก็บก้อนขยะ"
			mobileActionBtn.BackgroundColor3 = Color3.fromRGB(55, 165, 230)
			return
		end

		if ctx.Kind == "GridStation" then
			crosshair.Size = UDim2.fromOffset(14, 14)
			crosshair.BackgroundColor3 = Color3.fromRGB(100, 245, 175)

			targetFrame.Visible = true
			hpTrack.Visible = false
			targetFrame.Size = UDim2.fromOffset(320, 32)
			targetLabel.Text = if isTouch
				then string.format("[แตะ] ขาย & ต่อก้อนขยะ (ชั้น %d | รวม %d)", gridLayer, gridPlaced)
				else string.format("[กด E] ขาย & ต่อก้อนขยะ (ชั้น %d | รวม %d)", gridLayer, gridPlaced)

			mobileActionBtn.Visible = isTouch
			mobileActionBtn.Text = "ขาย & ต่อก้อน"
			mobileActionBtn.BackgroundColor3 = Color3.fromRGB(50, 185, 125)
			return
		end

		if ctx.Kind == "Compactor" then
			crosshair.Size = UDim2.fromOffset(13, 13)
			crosshair.BackgroundColor3 = Color3.fromRGB(100, 235, 130)

			targetFrame.Visible = true
			hpTrack.Visible = false
			targetFrame.Size = UDim2.fromOffset(280, 32)
			targetLabel.Text = if isTouch
				then "[แตะ] ใส่ Scrap เข้าเครื่องบีบ!"
				else "[กด E] ใส่ Scrap เข้าเครื่องบีบ!"

			mobileActionBtn.Visible = isTouch
			mobileActionBtn.Text = "ใส่เครื่องบีบ"
			mobileActionBtn.BackgroundColor3 = Color3.fromRGB(55, 185, 95)
			return
		end

		mobileActionBtn.Visible = false

		local hoveredTrash = PunchController.GetHoveredTrash()
		if hoveredTrash then
			local hp = (hoveredTrash:GetAttribute("HP") :: number?) or 0
			local maxHp = (hoveredTrash:GetAttribute("MaxHP") :: number?) or 1
			local displayName = (hoveredTrash:GetAttribute("DisplayName") :: string?) or hoveredTrash.Name

			crosshair.Size = UDim2.fromOffset(14, 14)
			crosshair.BackgroundColor3 = Color3.fromRGB(255, 180, 60)

			targetFrame.Visible = true
			hpTrack.Visible = true
			targetFrame.Size = UDim2.fromOffset(250, 44)
			targetLabel.Text = string.format("%s  (%d / %d)", displayName, hp, maxHp)
			hpFill.Size = UDim2.fromScale(math.clamp(hp / math.max(maxHp, 1), 0, 1), 1)
			return
		end

		crosshair.Size = UDim2.fromOffset(10, 10)
		crosshair.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		targetFrame.Visible = false
	end)
end

return HUDController
