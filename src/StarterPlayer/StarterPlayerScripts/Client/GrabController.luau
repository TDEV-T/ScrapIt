--!strict

local CollectionService = game:GetService("CollectionService")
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
local SfxPlayer = require(script.Parent:WaitForChild("SfxPlayer"))

local localPlayer = Players.LocalPlayer
local GrabController = {}

export type LookContext = {
	Kind: "Scrap" | "TrashCube" | "GridStation" | "Compactor" | "CompactorFar" | "PowerDock" | "UpgradeComputer" | "ContractBoard" | "None",
	Target: Instance?,
}

-- Look-to-highlight state
local hoveredTarget: Instance? = nil
local hoverHighlight: Highlight? = nil

-- Mobile touch tap detection
local touchActiveInput: InputObject? = nil
local touchStartPos = Vector2.zero
local touchStartTime = 0

-- Rapid hold state
local holdingFeed = false
local holdingCollect = false
local holdingGridPlace = false
local holdingPunch = false
local mobilePunchHeld = false

-- Core loop juice state
local pickupStreak = 0
local lastPickupAt = 0
local lastPickupSfxAt = 0
local lastBagWarnAt = 0

local function warnBagFull(msg: string)
	local now = os.clock()
	if now - lastBagWarnAt < 1.1 then
		return
	end
	lastBagWarnAt = now
	SfxPlayer.Play("BagFull", 0.90 + math.random() * 0.06, 0.68)
	localPlayer:SetAttribute("BagFullWarn", msg)
	localPlayer:SetAttribute("BagFullWarnAt", now)
end

local function spawnCashPopup(pos: Vector3, amount: number, customLabel: string?, customColor: Color3?)
	local anchor = Instance.new("Part")
	anchor.Name = "CashPopAnchor"
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.Transparency = 1
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Position = pos + Vector3.new(0, 2.2, 0)
	anchor.Parent = workspace

	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(190, 52)
	bb.AlwaysOnTop = true
	bb.MaxDistance = 90
	bb.Adornee = anchor
	bb.Parent = anchor

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundTransparency = 1
	lbl.Font = RetroTheme.Fonts.Pixel
	lbl.Text = customLabel or string.format("+$%d", math.floor(amount))
	lbl.TextScaled = true
	lbl.TextColor3 = customColor or RetroTheme.Colors.Cash
	lbl.TextStrokeColor3 = RetroTheme.Colors.Ink
	lbl.TextStrokeTransparency = 0.05
	lbl.Parent = bb

	local rise = TweenService:Create(
		anchor,
		TweenInfo.new(0.85, Enum.EasingStyle.Cubic, Enum.EasingDirection.Out),
		{ Position = pos + Vector3.new(0, 5.4, 0) }
	)
	rise:Play()

	task.delay(0.4, function()
		if lbl.Parent then
			TweenService:Create(
				lbl,
				TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
				{ TextTransparency = 1, TextStrokeTransparency = 1 }
			):Play()
		end
	end)

	task.delay(0.9, function()
		if anchor.Parent then
			anchor:Destroy()
		end
	end)
end
local lastFeedTime = 0

local function buildInteractRayParams(): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local excludes: { Instance } = {}

	if localPlayer.Character then
		table.insert(excludes, localPlayer.Character)
	end
	local cam = workspace.CurrentCamera
	if cam then
		local vm = cam:FindFirstChild("FPSViewModel")
		if vm then
			table.insert(excludes, vm)
		end
	end
	params.FilterDescendantsInstances = excludes
	return params
end

local function classifyInteractable(inst: Instance?): ("Scrap" | "TrashCube" | "GridStation" | "Compactor" | "PowerDock" | "UpgradeComputer" | "ContractBoard" | nil, Instance?)
	if not inst then
		return nil, nil
	end

	local scrapCandidate: BasePart? = if inst:IsA("BasePart") and CollectionService:HasTag(inst, "ScrapItem")
		then inst
		elseif inst.Parent and inst.Parent:IsA("BasePart") and CollectionService:HasTag(inst.Parent, "ScrapItem") then inst.Parent
		else nil
	if scrapCandidate and not scrapCandidate:GetAttribute("Claimed") then
		return "Scrap", scrapCandidate
	end

	local cubeCandidate: BasePart? = if inst:IsA("BasePart") and CollectionService:HasTag(inst, "TrashCube")
		then inst
		elseif inst.Parent and inst.Parent:IsA("BasePart") and CollectionService:HasTag(inst.Parent, "TrashCube") then inst.Parent
		else nil
	if cubeCandidate and not cubeCandidate:GetAttribute("Claimed") then
		return "TrashCube", cubeCandidate
	end

	local gridStation = workspace:FindFirstChild("CubeDeliveryStation")
	if gridStation and inst:IsDescendantOf(gridStation) then
		return "GridStation", gridStation
	end

	local compactor = workspace:FindFirstChild("Compactor")
	if compactor and inst:IsDescendantOf(compactor) then
		local hopper = compactor:FindFirstChild("HopperZone") :: BasePart?
		return "Compactor", hopper or compactor
	end

	local upgPc = workspace:FindFirstChild("UpgradeComputer")
	if upgPc and inst:IsDescendantOf(upgPc) then
		local scr = upgPc:FindFirstChild("UC_ScreenPlate", true)
		return "UpgradeComputer", scr or upgPc
	end

	local cBoard = workspace:FindFirstChild("ContractBoard")
	if cBoard and inst:IsDescendantOf(cBoard) then
		local scr = cBoard:FindFirstChild("CB_BoardScreen", true)
		return "ContractBoard", scr or cBoard
	end

	local powerDock = workspace:FindFirstChild("PowerDock")
	local dockLed = if powerDock then powerDock:FindFirstChild("LED") else nil
	if dockLed and (inst == dockLed or inst:IsDescendantOf(dockLed)) then
		return "PowerDock", dockLed
	end

	return nil, nil
end

function GrabController.FindInteractableAlongRay(origin: Vector3, direction: Vector3): ("Scrap" | "TrashCube" | "GridStation" | "Compactor" | "PowerDock" | "UpgradeComputer" | "ContractBoard" | nil, Instance?)
	local params = buildInteractRayParams()
	local unitDir = direction.Unit
	local interactRange = UpgradeConfig.GetPlayerStats(localPlayer).InteractRange

	local direct = workspace:Raycast(origin, unitDir * interactRange, params)
	if direct then
		local kind, target = classifyInteractable(direct.Instance)
		if kind and target then
			return kind, target
		end
	end

	local backOrigin = origin - unitDir * 0.5
	local sphere = workspace:Spherecast(backOrigin, Config.INTERACT_RADIUS, unitDir * (interactRange + 0.5), params)
	if sphere then
		local kind, target = classifyInteractable(sphere.Instance)
		if kind and target then
			return kind, target
		end
	end

	return nil, nil
end

function GrabController.IsNearCompactor(): boolean
	local character = localPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local compactor = workspace:FindFirstChild("Compactor")
	local hopper = compactor and compactor:FindFirstChild("HopperZone") :: BasePart?
	if not root or not hopper then
		return false
	end
	return Config.IsAtCompactorFront(root.Position, hopper)
end

function GrabController.IsNearGridStation(): boolean
	local character = localPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local grid = workspace:FindFirstChild("CubeDeliveryStation") :: Model?
	if not root or not grid then
		return false
	end
	return (root.Position - grid:GetPivot().Position).Magnitude <= Config.GRID_INTERACT_DISTANCE
end

function GrabController.GetLookContext(): LookContext
	local cam = workspace.CurrentCamera
	if not cam then
		return { Kind = "None", Target = nil }
	end

	local kind, target = GrabController.FindInteractableAlongRay(cam.CFrame.Position, cam.CFrame.LookVector)
	if kind == "Scrap" and target then
		return { Kind = "Scrap", Target = target }
	elseif kind == "TrashCube" and target then
		return { Kind = "TrashCube", Target = target }
	elseif kind == "UpgradeComputer" and target then
		return { Kind = "UpgradeComputer", Target = target }
	elseif kind == "ContractBoard" and target then
		return { Kind = "ContractBoard", Target = target }
	elseif kind == "PowerDock" and target then
		return { Kind = "PowerDock", Target = target }
	end

	local cubesInBag = (localPlayer:GetAttribute("Cubes") :: number?) or 0
	if cubesInBag > 0 and (kind == "GridStation" or GrabController.IsNearGridStation()) then
		local grid = workspace:FindFirstChild("CubeDeliveryStation")
		if grid then
			return { Kind = "GridStation", Target = grid }
		end
	end

	local scrapCount = (localPlayer:GetAttribute("Scrap") :: number?) or 0
	if scrapCount > 0 then
		local compactor = workspace:FindFirstChild("Compactor")
		local hopper = compactor and compactor:FindFirstChild("HopperZone") :: BasePart?
		if GrabController.IsNearCompactor() then
			return { Kind = "Compactor", Target = hopper or compactor }
		elseif kind == "Compactor" then
			return { Kind = "CompactorFar", Target = hopper or compactor }
		end
	end

	return { Kind = "None", Target = nil }
end

local function clearHoverHighlight()
	if hoverHighlight then
		hoverHighlight:Destroy()
		hoverHighlight = nil
	end
	hoveredTarget = nil
end

local function setHoverHighlight(target: Instance?, kind: "Scrap" | "TrashCube" | "GridStation" | "Compactor" | "None")
	if hoveredTarget == target then
		return
	end
	clearHoverHighlight()
	if not target or not target.Parent then
		return
	end

	hoveredTarget = target
	local hl = Instance.new("Highlight")
	hl.Name = "LookHoverHighlight"
	if kind == "Scrap" then
		hl.FillColor = Color3.fromRGB(255, 220, 90)
		hl.FillTransparency = 0.45
		hl.OutlineColor = Color3.fromRGB(255, 245, 160)
		hl.OutlineTransparency = 0.6
		hl.DepthMode = Enum.HighlightDepthMode.Occluded
	elseif kind == "TrashCube" then
		hl.FillColor = Color3.fromRGB(85, 220, 255)
		hl.FillTransparency = 0.45
		hl.OutlineColor = Color3.fromRGB(165, 245, 255)
		hl.OutlineTransparency = 0.6
		hl.DepthMode = Enum.HighlightDepthMode.Occluded
	elseif kind == "GridStation" then
		hl.FillColor = Color3.fromRGB(95, 235, 255)
		hl.FillTransparency = 0.72
		hl.OutlineColor = Color3.fromRGB(160, 250, 255)
		hl.OutlineTransparency = 0.1
	else
		hl.FillColor = Color3.fromRGB(100, 245, 140)
		hl.FillTransparency = 0.6
		hl.OutlineColor = Color3.fromRGB(185, 255, 200)
		hl.OutlineTransparency = 0
	end
	hl.Parent = target
	hoverHighlight = hl
end

local function animateMagnetPickup(sourcePart: BasePart)
	local character = localPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end

	local visual = sourcePart:Clone()
	visual.Name = "MagnetVisual"
	for _, child in visual:GetChildren() do
		if child:IsA("Highlight") or child:IsA("WeldConstraint") then
			child:Destroy()
		elseif child:IsA("BasePart") then
			child.Anchored = true
			child.CanCollide = false
			child.CanQuery = false
			child.CanTouch = false
		end
	end
	local origSize = visual.Size
	visual.Anchored = true
	visual.CanCollide = false
	visual.CanQuery = false
	visual.CanTouch = false
	visual.CFrame = sourcePart.CFrame
	visual.Parent = workspace

	task.spawn(function()
		local elapsed = 0
		local duration = 0.15
		local startPos = visual.Position
		while elapsed < duration and visual.Parent do
			elapsed += RunService.RenderStepped:Wait()
			local char = localPlayer.Character
			local targetRoot = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
			if not targetRoot then
				break
			end
			local alpha = math.clamp(elapsed / duration, 0, 1)
			local dest = targetRoot.Position + Vector3.new(0, 1.2, 0)
			visual.Position = startPos:Lerp(dest, alpha * alpha)
			visual.Size = origSize:Lerp(origSize * 0.22, alpha)
		end
		if visual.Parent then
			visual:Destroy()
		end
	end)
end

function GrabController.TryFeedCompactor()
	local now = os.clock()
	local assistHopper = GrabController.IsNearCompactor()
	local feedInterval = if assistHopper then 0.11 else math.max(Config.THROW_COOLDOWN, 0.20)
	if now - lastFeedTime < feedInterval then
		return
	end

	local scrapCount = (localPlayer:GetAttribute("Scrap") :: number?) or 0
	if scrapCount <= 0 then
		return
	end

	if not assistHopper then
		local cam0 = workspace.CurrentCamera
		if cam0 then
			local k0 = GrabController.FindInteractableAlongRay(cam0.CFrame.Position, cam0.CFrame.LookVector)
			if k0 == "Compactor" then
				holdingFeed = false
				warnBagFull("WALK TO FRONT OF COMPACTOR!")
				return
			end
		end
	else
		local compactor = workspace:FindFirstChild("Compactor")
		local compState = if compactor then compactor:GetAttribute("CompactorState") else nil
		local compStored = if compactor then (compactor:GetAttribute("CompactorStored") :: number?) or 0 else 0
		if compState == "Compacting" or compStored >= Config.COMPACTOR_CAPACITY then
			holdingFeed = false
			warnBagFull(
				if compState == "Compacting"
					then "COMPACTOR BUSY! Wait for crush..."
					else "COMPACTOR FULL! Crushing..."
			)
			return
		end
	end

	local cam = workspace.CurrentCamera
	if not cam then
		return
	end

	lastFeedTime = now

	local params = buildInteractRayParams()
	local origin = cam.CFrame.Position
	local dir = cam.CFrame.LookVector * 100
	local result = workspace:Raycast(origin, dir, params)
	local targetPoint = if result then result.Position else (origin + dir)

	Network.ThrowScrap.send({ position = targetPoint, assistHopper = assistHopper })
	if not assistHopper then
		SfxPlayer.Play("ThrowScrap", 0.92 + math.random() * 0.08, 0.72)
	end
end

local function collectScrapPart(part: BasePart, silentFull: boolean?)
	if part:GetAttribute("Claimed") or part:GetAttribute("ClientClaimed") then
		return
	end
	local scrapCount = (localPlayer:GetAttribute("Scrap") :: number?) or 0
	local maxScrap = UpgradeConfig.GetPlayerStats(localPlayer).MaxScrap
	if scrapCount >= maxScrap then
		if not silentFull then
			warnBagFull("SCRAP BAG FULL! Toss Scrap in Compactor!")
		end
		return
	end
	local scrapId = part:GetAttribute("ScrapId")
	if typeof(scrapId) ~= "string" then
		return
	end

	part:SetAttribute("ClientClaimed", true)
	clearHoverHighlight()
	animateMagnetPickup(part)

	local now = os.clock()
	if now - lastPickupAt <= 1.4 then
		pickupStreak = math.min(6, pickupStreak + 1)
	else
		pickupStreak = 0
	end
	lastPickupAt = now
	if now - lastPickupSfxAt >= 0.06 then
		lastPickupSfxAt = now
		local pitch = 0.94 + (pickupStreak / 6) * 0.28
		SfxPlayer.Play("PickupScrap", pitch, 1.0)
		SfxPlayer.Play("PickupSparkle", pitch, 0.92)
	end

	Network.PickupScrap.send(scrapId)
end

local function collectCubePart(cube: BasePart)
	if cube:GetAttribute("Claimed") or cube:GetAttribute("ClientClaimed") then
		return
	end
	local cubesInBag = (localPlayer:GetAttribute("Cubes") :: number?) or 0
	local maxCubes = UpgradeConfig.GetPlayerStats(localPlayer).MaxCubes
	if cubesInBag >= maxCubes then
		warnBagFull("CUBE BAG FULL! Stack at Grid!")
		return
	end

	cube:SetAttribute("ClientClaimed", true)
	clearHoverHighlight()
	animateMagnetPickup(cube)
	SfxPlayer.Play("PickupCube", 0.94 + math.random() * 0.06, 1.0)
	SfxPlayer.Play("PickupSparkle", 0.92, 1.15)
	Network.PickupCube.send(cube)
end

local function placeCubeOnGrid()
	local cubesInBag = (localPlayer:GetAttribute("Cubes") :: number?) or 0
	if cubesInBag <= 0 then
		return
	end
	SfxPlayer.Play("GridPlace", 0.96 + math.random() * 0.10, 0.88)
	Network.PlaceCubeOnGrid.send(nil)
end

function GrabController.PerformContextInteract(customOrigin: Vector3?, customDir: Vector3?)
	if customOrigin and customDir then
		local kind, target = GrabController.FindInteractableAlongRay(customOrigin, customDir)
		if kind == "Scrap" and target and target:IsA("BasePart") then
			collectScrapPart(target)
			return
		elseif kind == "TrashCube" and target and target:IsA("BasePart") then
			collectCubePart(target)
			return
		elseif kind == "GridStation" and ((localPlayer:GetAttribute("Cubes") :: number?) or 0) > 0 then
			placeCubeOnGrid()
			return
		elseif kind == "Compactor" and ((localPlayer:GetAttribute("Scrap") :: number?) or 0) > 0 then
			if GrabController.IsNearCompactor() then
				GrabController.TryFeedCompactor()
			else
				warnBagFull("WALK TO FRONT OF COMPACTOR!")
			end
			return
		elseif kind == "UpgradeComputer" then
			localPlayer:SetAttribute("OpenShopAt", os.clock())
			return
		elseif kind == "ContractBoard" then
			localPlayer:SetAttribute("OpenContractsAt", os.clock())
			return
		elseif kind == "PowerDock" then
			localPlayer:SetAttribute("OpenShopAt", os.clock())
			return
		end
	end

	local ctx = GrabController.GetLookContext()
	if ctx.Kind == "Scrap" and ctx.Target and ctx.Target:IsA("BasePart") then
		collectScrapPart(ctx.Target)
	elseif ctx.Kind == "TrashCube" and ctx.Target and ctx.Target:IsA("BasePart") then
		collectCubePart(ctx.Target)
	elseif ctx.Kind == "GridStation" then
		placeCubeOnGrid()
	elseif ctx.Kind == "Compactor" then
		GrabController.TryFeedCompactor()
	elseif ctx.Kind == "CompactorFar" then
		warnBagFull("WALK TO FRONT OF COMPACTOR!")
	elseif ctx.Kind == "UpgradeComputer" then
		localPlayer:SetAttribute("OpenShopAt", os.clock())
	elseif ctx.Kind == "ContractBoard" then
		localPlayer:SetAttribute("OpenContractsAt", os.clock())
	elseif ctx.Kind == "PowerDock" then
		localPlayer:SetAttribute("OpenShopAt", os.clock())
	end
end

local function collectNearbyScrap(radius: number, maxCount: number, now: number, silentFull: boolean)
	local stats = UpgradeConfig.GetPlayerStats(localPlayer)
	local scrapCount = (localPlayer:GetAttribute("Scrap") :: number?) or 0
	if scrapCount >= stats.MaxScrap then
		if not silentFull then
			warnBagFull("SCRAP BAG FULL! Toss Scrap in Compactor!")
		end
		return
	end

	local char = localPlayer.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local scrapFolder = workspace:FindFirstChild("ScrapDrops")
	if not root or not scrapFolder then
		return
	end

	local maxDistSq = radius * radius
	local serverNow = workspace:GetServerTimeNow()
	local candidates: { { part: BasePart, d2: number } } = {}
	for _, child in scrapFolder:GetChildren() do
		if child:IsA("BasePart") and not child:GetAttribute("Claimed") and not child:GetAttribute("ClientClaimed") then
			local blockedUntil = child:GetAttribute("PickupBlockedUntil")
			if typeof(blockedUntil) ~= "number" or serverNow >= blockedUntil then
				local delta = child.Position - root.Position
				local d2 = delta.X * delta.X + delta.Y * delta.Y + delta.Z * delta.Z
				if d2 <= maxDistSq then
					table.insert(candidates, { part = child, d2 = d2 })
				end
			end
		end
	end

	if #candidates == 0 then
		return
	end
	table.sort(candidates, function(a, b)
		return a.d2 < b.d2
	end)

	local limit = math.min(maxCount, stats.MaxScrap - scrapCount, #candidates)
	for i = 1, limit do
		collectScrapPart(candidates[i].part, silentFull)
	end
end

function GrabController.HasNearbyScrap(): boolean
	local char = localPlayer.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local scrapFolder = workspace:FindFirstChild("ScrapDrops")
	if not root or not scrapFolder then
		return false
	end

	local stats = UpgradeConfig.GetPlayerStats(localPlayer)
	local radius = math.max(stats.InteractRange, 14)
	local maxDistSq = radius * radius
	local serverNow = workspace:GetServerTimeNow()

	for _, child in scrapFolder:GetChildren() do
		if child:IsA("BasePart") and not child:GetAttribute("Claimed") and not child:GetAttribute("ClientClaimed") then
			local blockedUntil = child:GetAttribute("PickupBlockedUntil")
			if typeof(blockedUntil) ~= "number" or serverNow >= blockedUntil then
				local delta = child.Position - root.Position
				if (delta.X * delta.X + delta.Y * delta.Y + delta.Z * delta.Z) <= maxDistSq then
					return true
				end
			end
		end
	end
	return false
end

function GrabController.HasNearbyScrap(radius: number?): boolean
	local char = localPlayer.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local scrapFolder = workspace:FindFirstChild("ScrapDrops")
	if not root or not scrapFolder then
		return false
	end

	local range = radius or math.max(UpgradeConfig.GetPlayerStats(localPlayer).InteractRange, 14)
	local maxDistSq = range * range
	local serverNow = workspace:GetServerTimeNow()
	for _, child in scrapFolder:GetChildren() do
		if child:IsA("BasePart") and not child:GetAttribute("Claimed") and not child:GetAttribute("ClientClaimed") then
			local blockedUntil = child:GetAttribute("PickupBlockedUntil")
			if typeof(blockedUntil) ~= "number" or serverNow >= blockedUntil then
				local delta = child.Position - root.Position
				if delta.X * delta.X + delta.Y * delta.Y + delta.Z * delta.Z <= maxDistSq then
					return true
				end
			end
		end
	end
	return false
end

function GrabController.SetMobilePunchHolding(holding: boolean)
	if not holding then
		mobilePunchHeld = false
		PunchController.ResetPunchHold()
		return
	end
	if localPlayer:GetAttribute("ShopOpen") or localPlayer:GetAttribute("CursorFree") then
		mobilePunchHeld = false
		PunchController.ResetPunchHold()
		return
	end
	mobilePunchHeld = true
	PunchController.PerformPunch()
end

function GrabController.SetMobileActionHolding(holding: boolean)
	if not holding then
		holdingFeed = false
		holdingCollect = false
		holdingGridPlace = false
		return
	end
	if localPlayer:GetAttribute("ShopOpen") or localPlayer:GetAttribute("CursorFree") then
		holdingFeed = false
		holdingCollect = false
		holdingGridPlace = false
		return
	end

	local ctx = GrabController.GetLookContext()
	if ctx.Kind == "Compactor" then
		holdingFeed = true
		holdingCollect = false
		holdingGridPlace = false
	elseif ctx.Kind == "GridStation" then
		holdingGridPlace = true
		holdingFeed = false
		holdingCollect = false
	elseif ctx.Kind ~= "PowerDock" and ctx.Kind ~= "UpgradeComputer" and ctx.Kind ~= "ContractBoard" then
		holdingCollect = true
		holdingFeed = false
		holdingGridPlace = false
	end

	GrabController.PerformContextInteract()
	if holdingCollect then
		local stats = UpgradeConfig.GetPlayerStats(localPlayer)
		collectNearbyScrap(math.max(stats.InteractRange, 14), 2, os.clock(), false)
	end
end

function GrabController.Init()
	localPlayer:GetAttributeChangedSignal("CursorFree"):Connect(function()
		if localPlayer:GetAttribute("CursorFree") then
			holdingPunch = false
			holdingFeed = false
			holdingCollect = false
			holdingGridPlace = false
			mobilePunchHeld = false
			PunchController.ResetPunchHold()
		end
	end)
	localPlayer:GetAttributeChangedSignal("ShopOpen"):Connect(function()
		if localPlayer:GetAttribute("ShopOpen") then
			holdingPunch = false
			holdingFeed = false
			holdingCollect = false
			holdingGridPlace = false
			mobilePunchHeld = false
			PunchController.ResetPunchHold()
		end
	end)

	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed or localPlayer:GetAttribute("ShopOpen") then
			return
		end

		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			if localPlayer:GetAttribute("CursorFree") then
				return
			end
			holdingPunch = true
			PunchController.PerformPunch()
		elseif input.KeyCode == Enum.KeyCode.E then
			local ctx = GrabController.GetLookContext()
			if ctx.Kind == "Compactor" then
				holdingFeed = true
			elseif ctx.Kind == "GridStation" then
				holdingGridPlace = true
			elseif ctx.Kind ~= "PowerDock" and ctx.Kind ~= "UpgradeComputer" and ctx.Kind ~= "ContractBoard" then
				holdingCollect = true
			end
			GrabController.PerformContextInteract()
			if holdingCollect then
				local stats = UpgradeConfig.GetPlayerStats(localPlayer)
				collectNearbyScrap(math.max(stats.InteractRange, 14), 2, os.clock(), false)
			end
		elseif input.UserInputType == Enum.UserInputType.MouseButton2 or input.KeyCode == Enum.KeyCode.G then
			if input.UserInputType == Enum.UserInputType.MouseButton2 and localPlayer:GetAttribute("CursorFree") then
				return
			end
			holdingFeed = true
			GrabController.TryFeedCompactor()
		elseif input.UserInputType == Enum.UserInputType.Touch then
			if not touchActiveInput then
				touchActiveInput = input
				touchStartPos = Vector2.new(input.Position.X, input.Position.Y)
				touchStartTime = os.clock()
			end
		end
	end)

	UserInputService.InputEnded:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			holdingPunch = false
			PunchController.ResetPunchHold()
		elseif input.KeyCode == Enum.KeyCode.E then
			holdingFeed = false
			holdingCollect = false
			holdingGridPlace = false
		elseif input.UserInputType == Enum.UserInputType.MouseButton2 or input.KeyCode == Enum.KeyCode.G then
			holdingFeed = false
		elseif input.UserInputType == Enum.UserInputType.Touch and input == touchActiveInput then
			touchActiveInput = nil
			local endPos = Vector2.new(input.Position.X, input.Position.Y)
			local movedDist = (endPos - touchStartPos).Magnitude
			local duration = os.clock() - touchStartTime

			if movedDist <= 28 and duration <= 0.4 then
				local cam = workspace.CurrentCamera
				if not cam then
					return
				end

				local screenRay = cam:ViewportPointToRay(endPos.X, endPos.Y)
				local kind, target = GrabController.FindInteractableAlongRay(screenRay.Origin, screenRay.Direction)
				if kind == "Scrap" and target and target:IsA("BasePart") then
					collectScrapPart(target)
				elseif kind == "TrashCube" and target and target:IsA("BasePart") then
					collectCubePart(target)
				elseif kind == "GridStation" and ((localPlayer:GetAttribute("Cubes") :: number?) or 0) > 0 then
					placeCubeOnGrid()
				elseif kind == "Compactor" and ((localPlayer:GetAttribute("Scrap") :: number?) or 0) > 0 then
					if GrabController.IsNearCompactor() then
						GrabController.TryFeedCompactor()
					else
						warnBagFull("WALK TO FRONT OF COMPACTOR!")
					end
				elseif kind == "UpgradeComputer" then
					localPlayer:SetAttribute("OpenShopAt", os.clock())
				elseif kind == "ContractBoard" then
					localPlayer:SetAttribute("OpenContractsAt", os.clock())
				elseif kind == "PowerDock" then
					localPlayer:SetAttribute("OpenShopAt", os.clock())
				end
			end
		end
	end)

	UserInputService.WindowFocusReleased:Connect(function()
		holdingPunch = false
		holdingFeed = false
		holdingCollect = false
		holdingGridPlace = false
		mobilePunchHeld = false
		PunchController.ResetPunchHold()
	end)

	local lastVacuumAt = 0
	local lastHoldCollectAt = 0
	local lastGridPlaceAt = 0
	RunService.Heartbeat:Connect(function()
		if localPlayer:GetAttribute("ShopOpen") then
			return
		end
		if (holdingPunch or mobilePunchHeld) and not localPlayer:GetAttribute("CursorFree") then
			PunchController.PerformPunch()
		end
		if holdingFeed then
			local ctx = GrabController.GetLookContext()
			if ctx.Kind == "Compactor" then
				GrabController.TryFeedCompactor()
			end
		elseif ((localPlayer:GetAttribute("Scrap") :: number?) or 0) > 0 and GrabController.IsNearCompactor() then
			local stats = UpgradeConfig.GetPlayerStats(localPlayer)
			if stats.AutoFeedUnlocked then
				local compactor = workspace:FindFirstChild("Compactor")
				local compState = if compactor then compactor:GetAttribute("CompactorState") else nil
				local compStored = if compactor then (compactor:GetAttribute("CompactorStored") :: number?) or 0 else 0
				if compState ~= "Compacting" and compStored < Config.COMPACTOR_CAPACITY then
					GrabController.TryFeedCompactor()
				end
			end
		end

		local now = os.clock()
		if holdingGridPlace and now - lastGridPlaceAt >= 0.13 then
			local ctx = GrabController.GetLookContext()
			if ctx.Kind == "GridStation" then
				lastGridPlaceAt = now
				placeCubeOnGrid()
			end
		end

		if holdingCollect and now - lastHoldCollectAt >= 0.075 then
			lastHoldCollectAt = now
			local ctx = GrabController.GetLookContext()
			if ctx.Kind ~= "Compactor" and ctx.Kind ~= "PowerDock" and ctx.Kind ~= "UpgradeComputer" and ctx.Kind ~= "ContractBoard" and ctx.Kind ~= "GridStation" then
				local stats = UpgradeConfig.GetPlayerStats(localPlayer)
				collectNearbyScrap(math.max(stats.InteractRange, 14), 3, now, true)
			end
		end

		if now - lastVacuumAt >= 0.10 then
			lastVacuumAt = now
			local stats = UpgradeConfig.GetPlayerStats(localPlayer)
			local autoRad = math.max(stats.MagnetRadius, stats.PullOnBreakRadius)
			if autoRad > 0 then
				collectNearbyScrap(autoRad, stats.MaxScrap, now, true)
			end
		end
	end)

	Network.SpecialScrapPicked.listen(function(data)
		local kindRaw = data.kind
		local pos = data.position
		local cashGain = data.cash
		local batGain = data.battery
		if typeof(kindRaw) ~= "string" then
			return
		end
		local def = ScrapLoopMath.SPECIAL_DEFS[kindRaw :: ScrapLoopMath.SpecialScrapKind]
		if not def then
			return
		end
		SfxPlayer.Play("PickupSparkle", 1.24, 1.0)
		if kindRaw == "GoldenRelic" then
			SfxPlayer.Play("CashEarned", 1.08, 0.9)
		end
		if typeof(pos) == "Vector3" then
			local parts = { def.DisplayName }
			if typeof(cashGain) == "number" and cashGain > 0 then
				table.insert(parts, string.format("+$%d", cashGain))
			end
			if typeof(batGain) == "number" and batGain > 0 then
				table.insert(parts, string.format("+%d%% PWR", batGain))
			end
			local col = Color3.fromRGB(def.MainColorRGB[1], def.MainColorRGB[2], def.MainColorRGB[3])
			spawnCashPopup(pos, 0, table.concat(parts, " "), col)
		end
	end)

	RunService.RenderStepped:Connect(function()
		local ctx = GrabController.GetLookContext()
		if ctx.Kind ~= "None" and ctx.Target then
			setHoverHighlight(ctx.Target, ctx.Kind)
		else
			clearHoverHighlight()
		end
	end)

	Network.CubeSold.listen(function(data)
		local pos = data.position
		local amount = data.amount
		SfxPlayer.Play("CashEarned", 0.96 + math.random() * 0.06, 0.90)
		if typeof(pos) == "Vector3" then
			if typeof(amount) == "number" and amount > 0 then
				spawnCashPopup(pos, amount)
			end
			local ring = Instance.new("Part")
			ring.Name = "SoldRing"
			ring.Shape = Enum.PartType.Cylinder
			ring.Size = Vector3.new(0.2, 2, 2)
			ring.Material = Enum.Material.Neon
			ring.Color = RetroTheme.Colors.Bright
			ring.Anchored = true
			ring.CanCollide = false
			ring.CanQuery = false
			ring.CFrame = CFrame.new(pos) * CFrame.Angles(0, 0, math.rad(90))
			ring.Parent = workspace

			local tw = TweenService:Create(
				ring,
				TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ Size = Vector3.new(0.2, 9, 9), Transparency = 1 }
			)
			tw:Play()
			tw.Completed:Connect(function()
				ring:Destroy()
			end)
		end
	end)
end

return GrabController
