--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local GamePassConfig = require(Shared:WaitForChild("GamePassConfig"))
local Network = require(Shared:WaitForChild("Network"))
local NetworkAudience = require(script.Parent:WaitForChild("NetworkAudience"))
local RetroTheme = require(Shared:WaitForChild("RetroTheme"))
local ScrapLoopMath = require(Shared:WaitForChild("ScrapLoopMath"))
local UpgradeConfig = require(Shared:WaitForChild("UpgradeConfig"))

local QuestService = require(script.Parent:WaitForChild("QuestService"))
local ScrapService = require(script.Parent:WaitForChild("ScrapService"))

local CompactorService = {}

local storedScrap = 0
local storedValueUnits = 0
local storedMutations: { [string]: number } = {}
local state: "Idle" | "Compacting" = "Idle"
local lastFeeder: Player? = nil
local compactorEpoch = 0
local roundCubesStacked = 0
local playerCubesStacked: { [Player]: number } = {}

local compactorModel: Model?
local hopperZone: BasePart?
local crusherPlate: BasePart?
local crusherBrackets: BasePart?
local pistonPart: BasePart?
local hopperBinPart: BasePart?
local ejectPoint: BasePart?
local statusLabel: TextLabel?
local progressFill: Frame?
local crusherRestCFrame: CFrame?
local bracketsRestCFrame: CFrame?
local pistonRestCFrame: CFrame?
local hopperRestCFrame: CFrame?
local machineShakeParts: { { Part: BasePart, RestCF: CFrame } } = {}

-- Deposit Machine + Endless 4x4 Stacking Grid State
local gridStation: Model?
local gridBasePart: BasePart?
local gridStatusLabel: TextLabel?
local totalStackedCubes = 0

-- ServerStorage.Assets.TrashCube / TrashCubeRust are the compressed-scrap bales (LP_ScrapCube*), built in Studio, not synced by Rojo
local function newCube(size: number): MeshPart
	local assets = ServerStorage:WaitForChild("Assets")
	local template = (if math.random() < 0.5 then assets:FindFirstChild("TrashCubeRust") else nil) or assets:WaitForChild("TrashCube")
	local cube = (template :: MeshPart):Clone()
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
			statusLabel.Text = "( >_< ) NOM!\nCRUSHING..."
			statusLabel.TextColor3 = RetroTheme.Colors.Bright
		elseif storedScrap >= Config.COMPACTOR_CAPACITY - 2 then
			statusLabel.Text = string.format("( o . o ) YUM!\n%d/%d", storedScrap, Config.COMPACTOR_CAPACITY)
			statusLabel.TextColor3 = RetroTheme.Colors.Bright
		elseif storedScrap > 0 then
			statusLabel.Text = string.format("( ^ w ^ ) FEED!\n%d/%d", storedScrap, Config.COMPACTOR_CAPACITY)
			statusLabel.TextColor3 = RetroTheme.Colors.Amber
		else
			statusLabel.Text = string.format("( ^ v ^ ) READY!\n0/%d", Config.COMPACTOR_CAPACITY)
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

	if compactorModel then
		compactorModel:SetAttribute("CompactorState", state)
		compactorModel:SetAttribute("CompactorStored", storedScrap)
		compactorModel:SetAttribute("CompactorCapacity", Config.COMPACTOR_CAPACITY)
	end

	Network.CompactorUpdated.sendToList({
		stored = storedScrap,
		capacity = Config.COMPACTOR_CAPACITY,
		state = state,
	}, NetworkAudience.GetPlayers())
end

local function getCurrentLayer(): number
	if totalStackedCubes <= 0 then
		return 1
	end
	local perLayer = Config.GRID_COLS * Config.GRID_ROWS
	return math.floor((totalStackedCubes - 1) / perLayer) + 1
end

function CompactorService.SendState(player: Player)
	Network.CompactorUpdated.sendTo({ stored = storedScrap, capacity = Config.COMPACTOR_CAPACITY, state = state }, player)
	Network.GridUpdated.sendTo({ placed = totalStackedCubes, layer = getCurrentLayer() }, player)
end

local function updateGridDisplay()
	local layer = getCurrentLayer()
	if gridStatusLabel then
		gridStatusLabel.Text = string.format("( $ v $ ) L%d\nSTACKED: %d", layer, totalStackedCubes)
	end

	Network.GridUpdated.sendToList({ placed = totalStackedCubes, layer = layer }, NetworkAudience.GetPlayers())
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

local function spawnTrashCube(
	batchValueUnits: number,
	mutRes: ScrapLoopMath.CubeMutationResult,
	sideOffset: number?,
	mutMultOverride: number?
)
	if not ejectPoint then
		return
	end

	local hasMut = mutRes.CubeKind ~= "None"
	local finalMutMult = mutMultOverride or mutRes.Multiplier
	local isGolden = hasMut or (batchValueUnits / math.max(1, Config.COMPACTOR_CAPACITY)) >= 1.45
	local cube = newCube(if mutRes.IsHybrid then 5.8 elseif isGolden then 5.5 else 5.0)
	local lateral = sideOffset or 0
	cube.CFrame = ejectPoint.CFrame * CFrame.new(lateral, 0, 0) * CFrame.Angles(0, math.rad(math.random(-15, 15)), 0)
	cube.CustomPhysicalProperties = PhysicalProperties.new(1.5, 0.55, 0.25, 1, 1)
	if hasMut then
		cube.Color = Color3.fromRGB(mutRes.ColorRGB[1], mutRes.ColorRGB[2], mutRes.ColorRGB[3])
	elseif isGolden then
		cube.Color = Color3.fromRGB(255, 214, 72)
	end

	cube:SetAttribute("ProducerUserId", if lastFeeder then lastFeeder.UserId else nil)
	cube:SetAttribute("CubeValueUnits", math.max(Config.COMPACTOR_CAPACITY, batchValueUnits))
	cube:SetAttribute("IsGoldenCube", isGolden)
	cube:SetAttribute("CubeMutation", mutRes.CubeKind)
	cube:SetAttribute("Mutation", mutRes.CubeKind)
	cube:SetAttribute("CubeMutDisplay", mutRes.DisplayName)
	cube:SetAttribute("CubeMutMult", finalMutMult)
	cube:SetAttribute("CubeIsHybrid", mutRes.IsHybrid)

	CollectionService:AddTag(cube, "TrashCube")
	if not hasMut then
		local cubeHL = Instance.new("Highlight")
		cubeHL.Name = "CubeGlow"
		cubeHL.FillColor = if isGolden then Color3.fromRGB(255, 224, 96) else Color3.fromRGB(164, 245, 206)
		cubeHL.FillTransparency = if isGolden then 0.52 else 0.86
		cubeHL.OutlineColor = if isGolden then Color3.fromRGB(255, 245, 175) else Color3.fromRGB(168, 255, 214)
		cubeHL.OutlineTransparency = if isGolden then 0.05 else 0.25
		cubeHL.Parent = cube
	end
	cube.Parent = workspace

	if compactorModel and hasMut then
		compactorModel:SetAttribute("LastForgedCubeLabel", string.format("%s CUBE (x%.1f)", mutRes.DisplayName, finalMutMult))
		compactorModel:SetAttribute("LastForgedCubeAt", os.clock())
	end

	local forward = ejectPoint.CFrame.LookVector
	local right = ejectPoint.CFrame.RightVector
	cube.AssemblyLinearVelocity = forward * Config.CUBE_EJECT_SPEED + right * (lateral * 4) + Vector3.new(0, 10, 0)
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

	local myEpoch = compactorEpoch
	state = "Compacting"
	local batchShare = if storedScrap > 0
		then math.max(Config.COMPACTOR_CAPACITY, math.round(storedValueUnits * (Config.COMPACTOR_CAPACITY / storedScrap)))
		else Config.COMPACTOR_CAPACITY

	local batchMuts: { [string]: number } = {}
	local budget = Config.COMPACTOR_CAPACITY
	for _, mid in ScrapLoopMath.MUTATION_ORDER do
		local cnt = storedMutations[mid] or 0
		if cnt > 0 and budget > 0 then
			local take = math.min(cnt, budget)
			batchMuts[mid] = take
			storedMutations[mid] = cnt - take
			budget -= take
		end
	end
	local mutRes = ScrapLoopMath.ResolveCompactorCubeMutation(batchMuts, Config.COMPACTOR_CAPACITY)

	storedScrap -= Config.COMPACTOR_CAPACITY
	storedValueUnits = math.max(storedScrap, storedValueUnits - batchShare)
	updateDisplay()

	local doubleChance = 0
	local mutBonusMult = 1.0
	local compactDuration = Config.COMPACT_DURATION
	if lastFeeder and lastFeeder.Parent then
		local feederStats = UpgradeConfig.GetPlayerStats(lastFeeder)
		compactDuration = math.clamp(feederStats.CompactDuration, 0.35, 2.2)
		doubleChance = feederStats.DoubleCubeChance
		mutBonusMult = feederStats.MutationBonusMult
	end

	if crusherPlate and crusherRestCFrame then
		local windupTime = math.min(0.11, compactDuration * 0.12)
		local slamTime = math.min(0.26, compactDuration * 0.25)
		local liftTime = math.min(0.45, compactDuration * 0.30)
		local holdTime = math.max(0.08, compactDuration - windupTime - slamTime - liftTime)

		local function tweenGroup(offsetPlateY: number, offsetPistonY: number, duration: number, style: Enum.EasingStyle, dir: Enum.EasingDirection)
			local tInfo = TweenInfo.new(duration, style, dir)
			local mainTween = TweenService:Create(crusherPlate :: BasePart, tInfo, {
				CFrame = (crusherRestCFrame :: CFrame) * CFrame.new(0, offsetPlateY, 0),
			})
			mainTween:Play()
			if crusherBrackets and bracketsRestCFrame then
				TweenService:Create(crusherBrackets, tInfo, {
					CFrame = bracketsRestCFrame * CFrame.new(0, offsetPlateY, 0),
				}):Play()
			end
			if pistonPart and pistonRestCFrame then
				TweenService:Create(pistonPart, tInfo, {
					CFrame = pistonRestCFrame * CFrame.new(0, offsetPistonY, 0),
				}):Play()
			end
			return mainTween
		end

		-- 1. Anticipation lift
		local windupTween = tweenGroup(0.35, 0.22, windupTime, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		windupTween.Completed:Wait()
		if compactorEpoch ~= myEpoch then
			return
		end

		-- 2. Heavy hydraulic slam down into hopper bin
		local slamTween = tweenGroup(-4.8, -1.85, slamTime, Enum.EasingStyle.Back, Enum.EasingDirection.In)
		slamTween.Completed:Wait()
		if compactorEpoch ~= myEpoch then
			return
		end

		-- 3. Impact shudder on machine casing + hopper squash
		task.spawn(function()
			local impulses = {
				Vector3.new(0.09, -0.22, -0.07),
				Vector3.new(-0.08, 0.11, 0.06),
				Vector3.new(0.04, -0.06, -0.03),
				Vector3.new(0, 0, 0),
			}
			for _, offset in ipairs(impulses) do
				if compactorEpoch ~= myEpoch then
					break
				end
				local info = TweenInfo.new(0.065, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
				for _, entry in ipairs(machineShakeParts) do
					local extraY = if entry.Part == hopperBinPart and offset.Y < 0 then -0.14 else 0
					TweenService:Create(entry.Part, info, {
						CFrame = entry.RestCF * CFrame.new(offset.X, offset.Y + extraY, offset.Z),
					}):Play()
				end
				task.wait(0.065)
			end
		end)

		-- Extra hydraulic pulse if compact duration is long enough
		if holdTime > 0.35 then
			local pulseWait = holdTime * 0.35
			task.wait(pulseWait)
			if compactorEpoch ~= myEpoch then
				return
			end
			local pulseDown = tweenGroup(-5.05, -1.95, 0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			pulseDown.Completed:Wait()
			if compactorEpoch ~= myEpoch then
				return
			end
			local pulseUp = tweenGroup(-4.65, -1.78, 0.10, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
			pulseUp.Completed:Wait()
			if compactorEpoch ~= myEpoch then
				return
			end
			task.wait(math.max(0.02, holdTime - pulseWait - 0.18))
		else
			task.wait(holdTime)
		end
		if compactorEpoch ~= myEpoch then
			return
		end

		-- 4. Hydraulic lift + hopper upward pop when ejecting cube
		if hopperBinPart and hopperRestCFrame then
			task.spawn(function()
				local popUp = TweenService:Create(
					hopperBinPart,
					TweenInfo.new(math.min(0.16, liftTime * 0.5), Enum.EasingStyle.Back, Enum.EasingDirection.Out),
					{ CFrame = hopperRestCFrame * CFrame.new(0, 0.22, 0) }
				)
				popUp:Play()
				popUp.Completed:Wait()
				if compactorEpoch == myEpoch then
					TweenService:Create(
						hopperBinPart,
						TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
						{ CFrame = hopperRestCFrame }
					):Play()
				end
			end)
		end

		local liftTween = tweenGroup(0, 0, liftTime, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		liftTween.Completed:Wait()
	else
		task.wait(compactDuration)
	end

	if compactorEpoch ~= myEpoch then
		return
	end

	local finalMutMult = if mutRes.CubeKind ~= "None" then mutRes.Multiplier * mutBonusMult else mutRes.Multiplier
	local spawnDouble = doubleChance > 0 and math.random() < doubleChance
	if spawnDouble then
		spawnTrashCube(batchShare, mutRes, -1.6, finalMutMult)
		spawnTrashCube(batchShare, mutRes, 1.6, finalMutMult)
	else
		spawnTrashCube(batchShare, mutRes, 0, finalMutMult)
	end
	state = "Idle"
	updateDisplay()

	if storedScrap >= Config.COMPACTOR_CAPACITY then
		task.defer(runCompactCycle)
	end
end

local function feedBatch(
	player: Player?,
	maxCount: number,
	valueUnits: number?,
	mutBatch: { [string]: number }?
): number
	-- Enforce strict quota (10 scrap per cube) and lock during active crush cycle
	if state == "Compacting" or storedScrap >= Config.COMPACTOR_CAPACITY then
		return 0
	end
	local space = Config.COMPACTOR_CAPACITY - storedScrap
	local accepted = math.clamp(math.floor(maxCount), 0, space)
	if accepted <= 0 then
		return 0
	end
	if player then
		lastFeeder = player
	end
	storedScrap += accepted
	local addUnits = math.max(accepted, math.floor(valueUnits or accepted))
	storedValueUnits += addUnits

	if mutBatch then
		local mutLeft = accepted
		for _, mid in ScrapLoopMath.MUTATION_ORDER do
			if mutLeft <= 0 then
				break
			end
			local c = mutBatch[mid] or 0
			if c > 0 then
				local take = math.min(c, mutLeft)
				storedMutations[mid] = (storedMutations[mid] or 0) + take
				mutLeft -= take
			end
		end
	end
	updateDisplay()

	if storedScrap < Config.COMPACTOR_CAPACITY and hopperBinPart and hopperRestCFrame then
		task.spawn(function()
			local dip = TweenService:Create(
				hopperBinPart,
				TweenInfo.new(0.07, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ CFrame = hopperRestCFrame * CFrame.new(0, -0.14, 0) }
			)
			dip:Play()
			dip.Completed:Wait()
			if state ~= "Compacting" then
				TweenService:Create(
					hopperBinPart,
					TweenInfo.new(0.11, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
					{ CFrame = hopperRestCFrame }
				):Play()
			end
		end)
	end

	if storedScrap >= Config.COMPACTOR_CAPACITY then
		task.spawn(runCompactCycle)
	end
	return accepted
end

local function feedOneScrap(player: Player?): boolean
	return feedBatch(player, 1, 1) > 0
end

function CompactorService.IsBusy(): boolean
	return state == "Compacting" or storedScrap >= Config.COMPACTOR_CAPACITY
end

function CompactorService.FeedFromBot(player: Player, count: number, units: number, mutation: string?): (number, number)
	local accepted = math.min(count, Config.COMPACTOR_CAPACITY - storedScrap)
	if accepted <= 0 or state == "Compacting" then
		return 0, 0
	end
	local acceptedUnits = math.max(accepted, math.round(units * accepted / count))
	local mutBatch = if mutation then { [mutation] = accepted } else nil
	local fed = feedBatch(player, accepted, acceptedUnits, mutBatch)
	return fed, if fed > 0 then acceptedUnits else 0
end

function CompactorService.GetStackedCount(): number
	return totalStackedCubes
end

function CompactorService.GetRoundCubesStacked(): number
	return roundCubesStacked
end

function CompactorService.ResetRoundCubes()
	roundCubesStacked = 0
	table.clear(playerCubesStacked)
	ReplicatedStorage:SetAttribute("RoundCubesStacked", 0)
end

function CompactorService.GetPlayerCubes(player: Player): number
	return playerCubesStacked[player] or 0
end

function CompactorService.GetStackedLayers(): number
	return getCurrentLayer()
end

function CompactorService.ResetForNewMatch(clearGrid: boolean)
	compactorEpoch += 1

	local cashOutRatio = storedScrap / math.max(1, Config.COMPACTOR_CAPACITY)
	if state == "Compacting" then
		cashOutRatio += 1
	end

	-- Credit leftover hopper scrap / in-flight batch so nothing gets lost at match end
	if cashOutRatio > 0 then
		if lastFeeder and lastFeeder.Parent then
			local reward = math.max(1, math.round(UpgradeConfig.GetPlayerStats(lastFeeder).CubeReward * cashOutRatio))
			local cash = (lastFeeder:GetAttribute("Cash") :: number?) or 0
			lastFeeder:SetAttribute("Cash", cash + reward)
		else
			local plrs = Players:GetPlayers()
			if #plrs > 0 then
				local totalReward = math.max(1, math.round(Config.CUBE_REWARD * cashOutRatio))
				local per = math.max(1, math.round(totalReward / #plrs))
				for _, plr in plrs do
					local cash = (plr:GetAttribute("Cash") :: number?) or 0
					plr:SetAttribute("Cash", cash + per)
				end
			end
		end
	end

	-- Credit any unclaimed loose TrashCubes on the floor before clearing
	local looseCubes = 0
	for _, cube in CollectionService:GetTagged("TrashCube") do
		if cube:IsA("BasePart") and cube.Parent then
			if not cube:GetAttribute("Claimed") or cube:GetAttribute("BotCarried") == true then
				looseCubes += 1
			end
			cube:SetAttribute("Claimed", true)
			cube:Destroy()
		end
	end
	if looseCubes > 0 then
		local plrs = Players:GetPlayers()
		if #plrs > 0 then
			local per = math.max(1, math.round((looseCubes * Config.CUBE_REWARD) / #plrs))
			for _, plr in plrs do
				local cash = (plr:GetAttribute("Cash") :: number?) or 0
				plr:SetAttribute("Cash", cash + per)
			end
		end
	end

	-- Reset compactor parts & state
	storedScrap = 0
	storedValueUnits = 0
	table.clear(storedMutations)
	state = "Idle"
	if crusherPlate and crusherRestCFrame then
		crusherPlate.CFrame = crusherRestCFrame
	end
	if crusherBrackets and bracketsRestCFrame then
		crusherBrackets.CFrame = bracketsRestCFrame
	end
	if pistonPart and pistonRestCFrame then
		pistonPart.CFrame = pistonRestCFrame
	end
	if hopperBinPart and hopperRestCFrame then
		hopperBinPart.CFrame = hopperRestCFrame
	end
	for _, entry in machineShakeParts do
		entry.Part.CFrame = entry.RestCF
	end
	updateDisplay()

	-- Only wipe stacked cubes when starting a fresh run (keep tower standing on match finish!)
	if clearGrid then
		if gridStation then
			for _, ch in gridStation:GetChildren() do
				if ch:IsA("BasePart") and ch.Name:sub(1, 12) == "StackedCube_" then
					ch:Destroy()
				end
			end
		end
		totalStackedCubes = 0
		updateGridDisplay()
	end
end

local function stackCube(player: Player, avgUnits: number, avgMutMult: number, lastMutKind: string)
	totalStackedCubes += 1
	roundCubesStacked += 1
	playerCubesStacked[player] = (playerCubesStacked[player] or 0) + 1
	ReplicatedStorage:SetAttribute("RoundCubesStacked", roundCubesStacked)

	local roundNum = (ReplicatedStorage:GetAttribute("CurrentRound") :: number?) or 1
	local roundSpec = ScrapLoopMath.GetRoundSpec(roundNum)
	local dexMult = ScrapLoopMath.GetScrapdexBonusMultiplier(UpgradeConfig.GetDiscoveredCount(player))
	local baseReward = UpgradeConfig.GetPlayerStats(player).CubeReward
	local passCashMult = (if GamePassConfig.IsOwned(player, "DoubleCash") then 2.0 else 1.0)
		* (if GamePassConfig.IsOwned(player, "VipScrapper") then 1.5 else 1.0)
	local reward, isGolden = ScrapLoopMath.ComputeCubeCashReward(
		math.round(baseReward * passCashMult),
		roundSpec.ValueMultiplier,
		dexMult,
		avgUnits,
		Config.COMPACTOR_CAPACITY,
		avgMutMult
	)

	local endCF = computeGridSlotCFrame(totalStackedCubes)
	if endCF then
		local cubeSize = Config.PLACED_CUBE_SIZE
		local placedCube = newCube(cubeSize)
		placedCube.Name = "StackedCube_" .. tostring(totalStackedCubes)
		placedCube.Anchored = true
		placedCube.CanCollide = true
		if lastMutKind ~= "None" and avgMutMult >= 1.15 then
			placedCube:SetAttribute("Mutation", lastMutKind)
			CollectionService:AddTag(placedCube, "MutatedTowerCube")
			local mDef = ScrapLoopMath.MUTATION_DEFS[lastMutKind :: ScrapLoopMath.MutationId]
			if mDef then
				placedCube.Color = Color3.fromRGB(mDef.ColorRGB[1], mDef.ColorRGB[2], mDef.ColorRGB[3])
			else
				for _, rec in ScrapLoopMath.FUSION_RECIPES do
					if rec.Id == lastMutKind then
						placedCube.Color = Color3.fromRGB(rec.ColorRGB[1], rec.ColorRGB[2], rec.ColorRGB[3])
						break
					end
				end
			end
		elseif isGolden then
			placedCube.Color = Color3.fromRGB(255, 214, 72)
		end
		local startCF = endCF * CFrame.new(0, 4.5, 0)
		placedCube.CFrame = startCF
		placedCube.Parent = gridStation

		TweenService:Create(
			placedCube,
			TweenInfo.new(0.24, Enum.EasingStyle.Bounce, Enum.EasingDirection.Out),
			{ CFrame = endCF }
		):Play()

		local label = if lastMutKind ~= "None" and avgMutMult >= 1.15
			then string.format("%s CUBE!", string.upper(lastMutKind))
			elseif isGolden then "GOLDEN CUBE!"
			else "Sold & Stacked!"
		Network.CubeSold.sendToList({ position = endCF.Position, amount = reward, label = label }, NetworkAudience.GetPlayers())
	end

	local cash = (player:GetAttribute("Cash") :: number?) or 0
	player:SetAttribute("Cash", cash + reward)
	QuestService.RecordProgress(player, "StackCubes", 1)

	updateGridDisplay()
end

function CompactorService.GetDeliveryPosition(): Vector3?
	return if gridBasePart then gridBasePart.Position else nil
end

function CompactorService.DeliverBotCube(player: Player, cube: BasePart, position: Vector3): boolean
	local stationPos = CompactorService.GetDeliveryPosition()
	if not stationPos or player:GetAttribute("DataLoaded") ~= true or not cube.Parent
		or not CollectionService:HasTag(cube, "TrashCube") or cube:GetAttribute("BotCarried") ~= true
		or cube:GetAttribute("ProducerUserId") ~= player.UserId then
		return false
	end
	local offset = position - stationPos
	if Vector3.new(offset.X, 0, offset.Z).Magnitude > Config.GRID_INTERACT_DISTANCE then
		return false
	end

	local units = (cube:GetAttribute("CubeValueUnits") :: number?) or Config.COMPACTOR_CAPACITY
	local multiplier = (cube:GetAttribute("CubeMutMult") :: number?) or 1
	local mutation = (cube:GetAttribute("CubeMutation") :: string?) or "None"
	cube:Destroy()
	if mutation ~= "None" then
		player:SetAttribute("DexMut_" .. mutation, true)
	end
	stackCube(player, units, multiplier, mutation)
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

	Network.PlaceCubeOnGrid.listen(function(_, player: Player)
		if player:GetAttribute("DataLoaded") ~= true then
			return
		end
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

		local defaultPool = cubesInBag * Config.COMPACTOR_CAPACITY
		local cubesPool = math.max(defaultPool, (player:GetAttribute("CubesValuePool") :: number?) or defaultPool)
		local avgUnits = math.max(Config.COMPACTOR_CAPACITY, math.round(cubesPool / cubesInBag))
		local multPool = math.max(cubesInBag, (player:GetAttribute("CubesMultPool") :: number?) or cubesInBag)
		local avgMutMult = math.max(1.0, multPool / cubesInBag)
		local lastMutKind = (player:GetAttribute("LastCubeMutKind") :: string?) or "None"

		local nextCubes = cubesInBag - 1
		player:SetAttribute("Cubes", nextCubes)
		player:SetAttribute("CubesValuePool", math.max(nextCubes * Config.COMPACTOR_CAPACITY, cubesPool - avgUnits))
		player:SetAttribute("CubesMultPool", math.max(nextCubes, multPool - avgMutMult))
		if nextCubes <= 0 then
			player:SetAttribute("LastCubeMutKind", "None")
		end

		stackCube(player, avgUnits, avgMutMult, lastMutKind)
	end)

	updateGridDisplay()
end

function CompactorService.Init()
	ScrapService.SetCompactorFeedHandler(function(player: Player, maxCount: number, valueUnits: number, mutBatch: { [string]: number }?)
		return feedBatch(player, maxCount, valueUnits, mutBatch)
	end)

	compactorModel = workspace:FindFirstChild("Compactor") :: Model?
	if compactorModel then
		hopperZone = compactorModel:FindFirstChild("HopperZone") :: BasePart?
		crusherPlate = compactorModel:FindFirstChild("CrusherPlate") :: BasePart?
		crusherBrackets = compactorModel:FindFirstChild("Compactor_CrusherBrackets") :: BasePart?
		pistonPart = compactorModel:FindFirstChild("Compactor_Piston") :: BasePart?
		hopperBinPart = compactorModel:FindFirstChild("Compactor_HopperBin") :: BasePart?
		ejectPoint = compactorModel:FindFirstChild("EjectPoint") :: BasePart?

		if crusherPlate then
			crusherRestCFrame = crusherPlate.CFrame
		end
		if crusherBrackets then
			bracketsRestCFrame = crusherBrackets.CFrame
		end
		if pistonPart then
			pistonRestCFrame = pistonPart.CFrame
		end
		if hopperBinPart then
			hopperRestCFrame = hopperBinPart.CFrame
		end

		table.clear(machineShakeParts)
		for _, ch in compactorModel:GetChildren() do
			if ch:IsA("BasePart")
				and ch ~= hopperZone
				and ch ~= ejectPoint
				and ch ~= crusherPlate
				and ch ~= crusherBrackets
				and ch ~= pistonPart
			then
				table.insert(machineShakeParts, { Part = ch, RestCF = ch.CFrame })
			end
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
				if state == "Compacting" or storedScrap >= Config.COMPACTOR_CAPACITY then
					return
				end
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
	Players.PlayerRemoving:Connect(function(player)
		playerCubesStacked[player] = nil
	end)
	updateDisplay()
end

return CompactorService
