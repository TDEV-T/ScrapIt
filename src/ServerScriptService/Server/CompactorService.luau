--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local RetroTheme = require(Shared:WaitForChild("RetroTheme"))

local ScrapService = require(script.Parent:WaitForChild("ScrapService"))

local CompactorService = {}

local storedScrap = 0
local state: "Idle" | "Compacting" = "Idle"
local lastFeeder: Player? = nil

local compactorModel: Model?
local hopperZone: BasePart?
local crusherPlate: BasePart?
local ejectPoint: BasePart?
local statusLabel: TextLabel?
local progressFill: Frame?
local crusherRestCFrame: CFrame?

-- Deposit Machine + Endless 4x4 Stacking Grid State
local gridStation: Model?
local gridBasePart: BasePart?
local gridStatusLabel: TextLabel?
local totalStackedCubes = 0

-- ServerStorage.Assets.TrashCube is the baled-scrap MeshPart (built in Studio, not synced by Rojo)
local function newCube(size: number): MeshPart
	local template = ServerStorage:WaitForChild("Assets"):WaitForChild("TrashCube") :: MeshPart
	local cube = template:Clone()
	cube.Size = Vector3.new(size, size, size)
	return cube
end

local function applyWorldTerminalTheme(gui: SurfaceGui, titleText: string)
	local C = RetroTheme.Colors
	for _, desc in gui:GetDescendants() do
		if desc:IsA("UICorner") then
			desc:Destroy()
		end
	end
	local rootFrame = gui:FindFirstChildWhichIsA("Frame")
	if rootFrame then
		RetroTheme.StylePanel(rootFrame, C.Amber, C.Bg, 0.04)
		RetroTheme.AddScanlines(rootFrame, 12, 0.86)
		local header = RetroTheme.AddHeaderSlab(rootFrame, titleText, 28)
		header.TextSize = 18
		for _, ch in rootFrame:GetDescendants() do
			if ch:IsA("Frame") and ch.Name ~= "HeaderSlab" and ch.Name ~= "ScanlinesOverlay" and ch.Parent ~= rootFrame:FindFirstChild("ScanlinesOverlay") then
				ch.BorderSizePixel = 0
				if ch.Name == "ProgressFill" then
					ch.BackgroundColor3 = C.Amber
				elseif ch ~= rootFrame then
					ch.BackgroundColor3 = C.Track
				end
			elseif ch:IsA("TextLabel") and ch.Name ~= "HeaderText" then
				ch.Font = RetroTheme.Fonts.Pixel
				ch.TextColor3 = C.Bright
			end
		end
	end
end

local function updateDisplay()
	if statusLabel then
		if state == "Compacting" then
			statusLabel.Text = "CRUSHING..."
			statusLabel.TextColor3 = RetroTheme.Colors.Bright
		else
			statusLabel.Text = string.format("SCRAP: %d/%d", storedScrap, Config.COMPACTOR_CAPACITY)
			statusLabel.TextColor3 = RetroTheme.Colors.Amber
		end
	end

	if progressFill then
		local ratio = math.clamp(storedScrap / Config.COMPACTOR_CAPACITY, 0, 1)
		progressFill.BackgroundColor3 = if state == "Compacting"
			then RetroTheme.Colors.Bright
			else RetroTheme.Colors.Amber
		TweenService:Create(
			progressFill,
			TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Size = UDim2.fromScale(ratio, 1) }
		):Play()
	end

	Remotes.Get("CompactorUpdated"):FireAllClients(storedScrap, Config.COMPACTOR_CAPACITY, state)
end

local function getCurrentLayer(): number
	if totalStackedCubes <= 0 then
		return 1
	end
	local perLayer = Config.GRID_COLS * Config.GRID_ROWS
	return math.floor((totalStackedCubes - 1) / perLayer) + 1
end

local function updateGridDisplay()
	local layer = getCurrentLayer()
	if gridStatusLabel then
		gridStatusLabel.Text = string.format("STACKED: %d\nLAYER: %d", totalStackedCubes, layer)
	end

	Remotes.Get("GridUpdated"):FireAllClients(totalStackedCubes, layer)
end

local function computeGridSlotCFrame(indexOneBased: number): CFrame?
	if not gridBasePart then
		return nil
	end

	local perLayer = Config.GRID_COLS * Config.GRID_ROWS
	local zeroBased = indexOneBased - 1
	local layer = math.floor(zeroBased / perLayer)
	local inLayer = zeroBased % perLayer
	local col = inLayer % Config.GRID_COLS
	local row = math.floor(inLayer / Config.GRID_COLS)

	local spacing = Config.GRID_CELL_SPACING
	local cubeSize = Config.PLACED_CUBE_SIZE

	local localX = (col - (Config.GRID_COLS - 1) * 0.5) * spacing
	local localZ = (row - (Config.GRID_ROWS - 1) * 0.5) * spacing
	local localY = gridBasePart.Size.Y * 0.5 + cubeSize * 0.5 + layer * cubeSize

	local slightYaw = math.rad(math.random(-4, 4))
	return gridBasePart.CFrame * CFrame.new(localX, localY, localZ) * CFrame.Angles(0, slightYaw, 0)
end

local function spawnTrashCube()
	if not ejectPoint then
		return
	end

	local cube = newCube(3.2)
	cube.CFrame = ejectPoint.CFrame * CFrame.Angles(0, math.rad(math.random(-15, 15)), 0)
	cube.CustomPhysicalProperties = PhysicalProperties.new(1.5, 0.55, 0.25, 1, 1)

	CollectionService:AddTag(cube, "TrashCube")
	cube.Parent = workspace

	local forward = ejectPoint.CFrame.LookVector
	cube.AssemblyLinearVelocity = forward * Config.CUBE_EJECT_SPEED + Vector3.new(0, 10, 0)
	cube.AssemblyAngularVelocity = Vector3.new(math.random(-2, 2), math.random(-3, 3), math.random(-2, 2))

	if lastFeeder and lastFeeder.Parent then
		local made = (lastFeeder:GetAttribute("CubesMade") :: number?) or 0
		lastFeeder:SetAttribute("CubesMade", made + 1)
	end
end

local function runCompactCycle()
	if state ~= "Idle" then
		return
	end
	if storedScrap < Config.COMPACTOR_CAPACITY then
		return
	end

	state = "Compacting"
	storedScrap -= Config.COMPACTOR_CAPACITY
	updateDisplay()

	if crusherPlate and crusherRestCFrame then
		local downCFrame = crusherRestCFrame * CFrame.new(0, -3.4, 0)
		local slamTween = TweenService:Create(
			crusherPlate,
			TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.In),
			{ CFrame = downCFrame }
		)
		slamTween:Play()
		slamTween.Completed:Wait()

		task.wait(Config.COMPACT_DURATION - 0.95)

		local liftTween = TweenService:Create(
			crusherPlate,
			TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ CFrame = crusherRestCFrame }
		)
		liftTween:Play()
		liftTween.Completed:Wait()
	else
		task.wait(Config.COMPACT_DURATION)
	end

	spawnTrashCube()
	state = "Idle"
	updateDisplay()

	if storedScrap >= Config.COMPACTOR_CAPACITY then
		task.defer(runCompactCycle)
	end
end

local function feedOneScrap(player: Player?): boolean
	if player then
		lastFeeder = player
	end
	storedScrap += 1
	updateDisplay()

	if state == "Idle" and storedScrap >= Config.COMPACTOR_CAPACITY then
		task.spawn(runCompactCycle)
	end
	return true
end

local function setupGridStation()
	gridStation = workspace:FindFirstChild("CubeDeliveryStation") :: Model?
	if not gridStation then
		return
	end

	gridBasePart = gridStation:FindFirstChild("PlatformBase") :: BasePart?

	local sign = gridStation:FindFirstChild("GridScreen") :: BasePart?
	if sign then
		local gui = sign:FindFirstChildOfClass("SurfaceGui")
		if gui then
			applyWorldTerminalTheme(gui, "> GRID_SYS // STACK")
			gridStatusLabel = gui:FindFirstChild("StatusLabel", true) :: TextLabel?
			if gridStatusLabel then
				gridStatusLabel.TextColor3 = RetroTheme.Colors.Cash
			end
		end
	end

	local placeCubeRemote = Remotes.Get("PlaceCubeOnGrid")
	placeCubeRemote.OnServerEvent:Connect(function(player: Player)
		if not gridStation or not gridBasePart then
			return
		end

		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not root then
			return
		end

		local stationPos = gridStation:GetPivot().Position
		if (root.Position - stationPos).Magnitude > Config.GRID_INTERACT_DISTANCE + 6 then
			return
		end

		local cubesInBag = (player:GetAttribute("Cubes") :: number?) or 0
		if cubesInBag <= 0 then
			return
		end

		player:SetAttribute("Cubes", cubesInBag - 1)
		totalStackedCubes += 1

		local endCF = computeGridSlotCFrame(totalStackedCubes)
		if endCF then
			local cubeSize = Config.PLACED_CUBE_SIZE
			local placedCube = newCube(cubeSize)
			placedCube.Name = "StackedCube_" .. tostring(totalStackedCubes)
			placedCube.Anchored = true
			placedCube.CanCollide = true
			local startCF = endCF * CFrame.new(0, 4.5, 0)
			placedCube.CFrame = startCF
			placedCube.Parent = gridStation

			TweenService:Create(
				placedCube,
				TweenInfo.new(0.24, Enum.EasingStyle.Bounce, Enum.EasingDirection.Out),
				{ CFrame = endCF }
			):Play()

			Remotes.Get("CubeSold"):FireAllClients(endCF.Position, Config.CUBE_REWARD, "Sold & Stacked!")
		end

		local cash = (player:GetAttribute("Cash") :: number?) or 0
		player:SetAttribute("Cash", cash + Config.CUBE_REWARD)

		updateGridDisplay()
	end)

	updateGridDisplay()
end

function CompactorService.Init()
	ScrapService.SetCompactorFeedHandler(function(player: Player)
		return feedOneScrap(player)
	end)

	compactorModel = workspace:FindFirstChild("Compactor") :: Model?
	if compactorModel then
		hopperZone = compactorModel:FindFirstChild("HopperZone") :: BasePart?
		crusherPlate = compactorModel:FindFirstChild("CrusherPlate") :: BasePart?
		ejectPoint = compactorModel:FindFirstChild("EjectPoint") :: BasePart?

		if crusherPlate then
			crusherRestCFrame = crusherPlate.CFrame
		end

		local screen = compactorModel:FindFirstChild("StatusScreen") :: BasePart?
		if screen then
			local gui = screen:FindFirstChildOfClass("SurfaceGui")
			if gui then
				applyWorldTerminalTheme(gui, "> COMPACTOR_OS")
				statusLabel = gui:FindFirstChild("StatusLabel", true) :: TextLabel?
				progressFill = gui:FindFirstChild("ProgressFill", true) :: Frame?
			end
		end

		if hopperZone then
			hopperZone.Touched:Connect(function(hit)
				if not CollectionService:HasTag(hit, "ScrapItem") or not hit:IsA("BasePart") then
					return
				end
				if ScrapService.ConsumeScrapPart(hit) then
					local uid = hit:GetAttribute("ThrownByUserId")
					local feeder = if typeof(uid) == "number" then Players:GetPlayerByUserId(uid) else nil
					feedOneScrap(feeder)
				end
			end)
		end
	end

	setupGridStation()
	updateDisplay()
end

return CompactorService
