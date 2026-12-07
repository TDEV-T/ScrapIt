--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local GamePassConfig = require(Shared:WaitForChild("GamePassConfig"))
local UpgradeConfig = require(Shared:WaitForChild("UpgradeConfig"))

local CompactorService = require(script.Parent:WaitForChild("CompactorService"))
local ScrapService = require(script.Parent:WaitForChild("ScrapService"))
local TrashService = require(script.Parent:WaitForChild("TrashService"))

local ScrapBotService = {}

export type BotAnimState = "Idle" | "HoverMove" | "Pickup" | "HappyWave"
type BotTaskMode = "Idle" | "SeekScrap" | "GrabScrap" | "SeekCompactor" | "FeedCompactor" | "SeekPile" | "HarvestPile"

type ActiveBot = {
	Owner: Player?,
	Index: number,
	Model: Model,
	AnimState: BotAnimState,
	TaskMode: BotTaskMode,
	TaskTimer: number,
	TargetPart: BasePart?,
	TargetPos: Vector3,
	Pos: Vector3,
	Yaw: number,
	Cargo: number,
	CargoValueUnits: number,
	CargoMutation: string,
}

local botsFolder: Folder
local activeBots: { [Player]: { ActiveBot } } = {}
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.IgnoreWater = true

local function refreshRayFilter()
	local ignore: { Instance } = {}
	if botsFolder then
		table.insert(ignore, botsFolder)
	end
	local scrapDrops = workspace:FindFirstChild("ScrapDrops")
	if scrapDrops then
		table.insert(ignore, scrapDrops)
	end
	for _, plr in Players:GetPlayers() do
		if plr.Character then
			table.insert(ignore, plr.Character)
		end
	end
	rayParams.FilterDescendantsInstances = ignore
end

local function sampleGroundY(x: number, z: number, refY: number): number?
	local origin = Vector3.new(x, refY + 14, z)
	local hit = workspace:Raycast(origin, Vector3.new(0, -36, 0), rayParams)
	if hit then
		return hit.Position.Y
	end
	return nil
end

local function angleLerp(a: number, b: number, alpha: number): number
	local diff = math.atan2(math.sin(b - a), math.cos(b - a))
	return a + diff * alpha
end

local function setAnimState(bot: ActiveBot, anim: BotAnimState)
	if bot.AnimState ~= anim then
		bot.AnimState = anim
		bot.Model:SetAttribute("BotState", anim)
	end
end

local function setTaskMode(bot: ActiveBot, mode: BotTaskMode)
	if bot.TaskMode ~= mode then
		bot.TaskMode = mode
		bot.Model:SetAttribute("BotTask", mode)
	end
end

local function setCargo(bot: ActiveBot, amount: number, valueUnits: number?)
	bot.Cargo = math.max(0, amount)
	bot.CargoValueUnits = math.max(bot.Cargo, valueUnits or bot.Cargo)
	bot.Model:SetAttribute("BotCargo", bot.Cargo)
	if bot.Owner and bot.Owner.Parent then
		bot.Model:SetAttribute("BotCargoMax", UpgradeConfig.GetBotStats(bot.Owner).CargoCapacity)
		local squad = activeBots[bot.Owner]
		local total = 0
		if squad then
			for _, member in squad do
				total += member.Cargo
			end
		else
			total = bot.Cargo
		end
		bot.Owner:SetAttribute("Bot_Cargo", total)
	end
end

local function findNearestScrap(pos: Vector3, maxRadius: number): BasePart?
	local best: BasePart? = nil
	local bestDist = maxRadius
	for _, inst in CollectionService:GetTagged("ScrapItem") do
		if inst:IsA("BasePart") and inst.Parent and not inst:GetAttribute("Claimed") then
			local d = (inst.Position - pos).Magnitude
			if d < bestDist then
				bestDist = d
				best = inst
			end
		end
	end
	return best
end

local function getCompactorFrontPoint(): (BasePart?, Vector3?)
	local cp = workspace:FindFirstChild("Compactor")
	local hopper = if cp then cp:FindFirstChild("HopperZone") :: BasePart? else nil
	if not hopper then
		return nil, nil
	end
	local look = Vector3.new(hopper.CFrame.LookVector.X, 0, hopper.CFrame.LookVector.Z)
	if look.Magnitude < 0.01 then
		look = Vector3.new(-1, 0, 0)
	else
		look = look.Unit
	end
	local standPos = hopper.Position + look * 4.8
	local gy = sampleGroundY(standPos.X, standPos.Z, standPos.Y) or 0.4
	return hopper, Vector3.new(standPos.X, gy + Config.BOT_HOVER_HEIGHT, standPos.Z)
end

local function spawnBotFeedVisual(fromPos: Vector3, toPos: Vector3)
	local visual = ScrapService.CreateScrapVisual("BotFeedVisual")
	visual.CFrame = CFrame.new(fromPos) * CFrame.Angles(math.random() * math.pi, math.random() * math.pi, 0)
	visual.Parent = workspace

	local tween = TweenService:Create(
		visual,
		TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
		{ Position = toPos, Orientation = Vector3.new(120, 180, 60) }
	)
	tween:Play()
	tween.Completed:Connect(function()
		visual:Destroy()
	end)
end

local function moveToward(bot: ActiveBot, target: Vector3, speed: number, dt: number): number
	local flatDelta = Vector3.new(target.X - bot.Pos.X, 0, target.Z - bot.Pos.Z)
	local dist = flatDelta.Magnitude
	if dist < 0.05 then
		return 0
	end

	local dir = flatDelta.Unit
	local stepDist = math.min(dist, speed * dt)
	local nextX = bot.Pos.X + dir.X * stepDist
	local nextZ = bot.Pos.Z + dir.Z * stepDist
	local gy = sampleGroundY(nextX, nextZ, bot.Pos.Y)
	local nextY = if gy then (gy + Config.BOT_HOVER_HEIGHT) else bot.Pos.Y
	local smoothY = bot.Pos.Y + (nextY - bot.Pos.Y) * math.min(1, dt * 8)

	bot.Pos = Vector3.new(nextX, smoothY, nextZ)
	local targetYaw = math.atan2(-dir.X, -dir.Z)
	bot.Yaw = angleLerp(bot.Yaw, targetYaw, math.min(1, dt * Config.BOT_TURN_SPEED))
	return dist - stepDist
end

local function facePoint(bot: ActiveBot, lookPos: Vector3, dt: number)
	local flat = Vector3.new(lookPos.X - bot.Pos.X, 0, lookPos.Z - bot.Pos.Z)
	if flat.Magnitude > 0.1 then
		local targetYaw = math.atan2(-flat.X, -flat.Z)
		bot.Yaw = angleLerp(bot.Yaw, targetYaw, math.min(1, dt * Config.BOT_TURN_SPEED))
	end
end

function ScrapBotService.CanBuyBot(player: Player): boolean
	local maxBots = Config.BOT_MAX_COUNT + (if GamePassConfig.IsOwned(player, "ExtraBot") then 1 else 0)
	return UpgradeConfig.GetBotStats(player).BotCount < maxBots
end

function ScrapBotService.GetBotStats(player: Player): UpgradeConfig.BotUpgradeStats
	return UpgradeConfig.GetBotStats(player)
end

local function spawnSingleBot(player: Player, index: number): boolean
	local template = ReplicatedStorage:FindFirstChild("ScrapBot")
	if not template or not template:IsA("Model") then
		warn("[ScrapBotService] ReplicatedStorage.ScrapBot template missing")
		return false
	end

	local squad = activeBots[player]
	if not squad then
		squad = {}
		activeBots[player] = squad
	end
	local maxBots = Config.BOT_MAX_COUNT + (if GamePassConfig.IsOwned(player, "ExtraBot") then 1 else 0)
	if #squad >= maxBots then
		return false
	end

	local clone = template:Clone()
	clone.Name = string.format("ScrapBot_%s_%d", player.Name, index)
	clone:SetAttribute("OwnerUserId", player.UserId)
	clone:SetAttribute("BotIndex", index)
	clone:SetAttribute("BotState", "Idle")
	clone:SetAttribute("BotTask", "Idle")
	clone:SetAttribute("BotCargo", 0)
	clone:SetAttribute("BotCargoMax", UpgradeConfig.GetBotStats(player).CargoCapacity)

	for _, desc in clone:GetDescendants() do
		if desc:IsA("BasePart") then
			desc.Anchored = (desc == clone.PrimaryPart)
			desc.CanCollide = false
			desc.CanQuery = false
			desc.CanTouch = false
		end
	end

	refreshRayFilter()
	local angle = (index - 1) * ((math.pi * 2) / 3)
	local spawnX, spawnZ = 5 + math.cos(angle) * 4, -54 + math.sin(angle) * 4
	if player.Character and player.Character.PrimaryPart then
		local p = player.Character.PrimaryPart.Position
		spawnX = p.X + math.cos(angle) * 5
		spawnZ = p.Z + math.sin(angle) * 5
	end
	local gy = sampleGroundY(spawnX, spawnZ, 5) or 1.6
	local startPos = Vector3.new(spawnX, gy + Config.BOT_HOVER_HEIGHT, spawnZ)
	local startYaw = math.pi

	clone:PivotTo(CFrame.new(startPos) * CFrame.Angles(0, startYaw, 0))
	clone.Parent = botsFolder

	local bot: ActiveBot = {
		Owner = player,
		Index = index,
		Model = clone,
		AnimState = "Idle",
		TaskMode = "Idle",
		TaskTimer = 0.3 + index * 0.25,
		TargetPart = nil,
		TargetPos = startPos,
		Pos = startPos,
		Yaw = startYaw,
		Cargo = 0,
		CargoValueUnits = 0,
		CargoMutation = "None",
	}
	table.insert(squad, bot)
	setCargo(bot, 0, 0)
	return true
end

local function syncBotSquad(player: Player)
	local wantCount = UpgradeConfig.GetBotStats(player).BotCount
	local squad = activeBots[player]
	local currentCount = if squad then #squad else 0
	if wantCount > 0 then
		player:SetAttribute("Bot_Owned", true)
	end
	for idx = currentCount + 1, wantCount do
		spawnSingleBot(player, idx)
	end
end

function ScrapBotService.GrantBot(player: Player): boolean
	if UpgradeConfig.GetLevel(player, "BotUnit") < 2 then
		player:SetAttribute(UpgradeConfig.AttrName("BotUnit"), 2)
	end
	syncBotSquad(player)
	return true
end

local function chooseNextTask(bot: ActiveBot, stats: UpgradeConfig.BotUpgradeStats)
	local matchState = ReplicatedStorage:GetAttribute("MatchState")
	local canHarvest = (matchState == nil or matchState == "Active" or matchState == "Spawning")

	-- 1. If cargo full (or has cargo and no loose scrap nearby / round inactive), go feed front of Compactor
	local loose = if canHarvest then findNearestScrap(bot.Pos, 75) else nil
	if bot.Cargo >= stats.CargoCapacity or (bot.Cargo > 0 and not loose) then
		local _, frontPt = getCompactorFrontPoint()
		if frontPt then
			setTaskMode(bot, "SeekCompactor")
			bot.TargetPos = frontPt
			bot.TargetPart = nil
			setAnimState(bot, "HoverMove")
			return
		end
	end

	-- 2. Otherwise collect loose scrap
	if canHarvest and loose and bot.Cargo < stats.CargoCapacity then
		setTaskMode(bot, "SeekScrap")
		bot.TargetPart = loose
		bot.TargetPos = loose.Position
		setAnimState(bot, "HoverMove")
		return
	end

	-- 3. No loose scrap: harvest a nearby junk pile piece
	if canHarvest and bot.Cargo < stats.CargoCapacity then
		local piece = TrashService.FindNearestPiece(bot.Pos, 70)
		if piece then
			setTaskMode(bot, "SeekPile")
			bot.TargetPart = piece
			bot.TargetPos = piece.Position
			setAnimState(bot, "HoverMove")
			return
		end
	end

	setTaskMode(bot, "Idle")
	bot.TaskTimer = 0.6
	setAnimState(bot, "Idle")
end

local function stepBot(bot: ActiveBot, dt: number)
	if not bot.Model.Parent or not bot.Owner then
		return
	end

	local stats = UpgradeConfig.GetBotStats(bot.Owner)
	bot.TaskTimer -= dt

	if bot.TaskMode == "Idle" then
		setAnimState(bot, "Idle")
		if bot.TaskTimer <= 0 then
			chooseNextTask(bot, stats)
		end
	elseif bot.TaskMode == "SeekScrap" then
		local target = bot.TargetPart
		if not target or not target.Parent or target:GetAttribute("Claimed") then
			chooseNextTask(bot, stats)
		else
			setAnimState(bot, "HoverMove")
			local remain = moveToward(bot, target.Position, stats.MoveSpeed, dt)
			if remain <= 2.6 then
				setTaskMode(bot, "GrabScrap")
				bot.TaskTimer = stats.ActionCadence * 0.55
				setAnimState(bot, "Pickup")
			end
		end
	elseif bot.TaskMode == "GrabScrap" then
		local target = bot.TargetPart
		if target and target.Parent then
			facePoint(bot, target.Position, dt)
		end
		if bot.TaskTimer <= 0 then
			local picked = 0
			local function tryConsume(part: BasePart)
				if bot.Cargo >= stats.CargoCapacity or part:GetAttribute("Claimed") then
					return
				end
				local val = math.max(1, math.floor((part:GetAttribute("ScrapValue") :: number?) or 1))
				local units = math.max(val, math.floor((part:GetAttribute("CubeValueUnits") :: number?) or val))
				local mutAttr = part:GetAttribute("Mutation")
				if typeof(mutAttr) == "string" and mutAttr ~= "None" then
					bot.CargoMutation = mutAttr
				end
				if ScrapService.ConsumeScrapPart(part) then
					setCargo(bot, bot.Cargo + val, bot.CargoValueUnits + units)
					picked += 1
				end
			end

			if target and target.Parent and not target:GetAttribute("Claimed") then
				tryConsume(target)
			end
			-- Sweep up nearby dropped scrap within 6.5 studs in the same grab
			if bot.Cargo < stats.CargoCapacity then
				for _, inst in CollectionService:GetTagged("ScrapItem") do
					if picked >= 4 or bot.Cargo >= stats.CargoCapacity then
						break
					end
					if inst:IsA("BasePart") and inst.Parent and not inst:GetAttribute("Claimed") then
						if (inst.Position - bot.Pos).Magnitude <= 6.5 then
							tryConsume(inst)
						end
					end
				end
			end
			bot.TargetPart = nil
			chooseNextTask(bot, stats)
		end
	elseif bot.TaskMode == "SeekPile" then
		local piece = bot.TargetPart
		if not piece or not piece.Parent or piece:GetAttribute("Broken") then
			chooseNextTask(bot, stats)
		else
			setAnimState(bot, "HoverMove")
			local remain = moveToward(bot, piece.Position, stats.MoveSpeed, dt)
			if remain <= 4.2 then
				setTaskMode(bot, "HarvestPile")
				bot.TaskTimer = stats.ActionCadence
				setAnimState(bot, "Pickup")
			end
		end
	elseif bot.TaskMode == "HarvestPile" then
		local piece = bot.TargetPart
		if not piece or not piece.Parent or piece:GetAttribute("Broken") then
			bot.TargetPart = nil
			chooseNextTask(bot, stats)
		else
			facePoint(bot, piece.Position, dt)
			if bot.TaskTimer <= 0 then
				TrashService.DamagePieceFromBot(piece, stats.HarvestDamage, bot.Pos)
				-- Check if scrap dropped right away, else hit again
				local loose = findNearestScrap(bot.Pos, 18)
				if loose or piece:GetAttribute("Broken") then
					bot.TargetPart = nil
					chooseNextTask(bot, stats)
				else
					bot.TaskTimer = stats.ActionCadence
				end
			end
		end
	elseif bot.TaskMode == "SeekCompactor" then
		local hopper, frontPt = getCompactorFrontPoint()
		if not hopper or not frontPt then
			setTaskMode(bot, "Idle")
			bot.TaskTimer = 1.0
		else
			setAnimState(bot, "HoverMove")
			local remain = moveToward(bot, frontPt, stats.MoveSpeed, dt)
			if remain <= 1.2 then
				setTaskMode(bot, "FeedCompactor")
				bot.TaskTimer = stats.ActionCadence * 0.35
			end
		end
	elseif bot.TaskMode == "FeedCompactor" then
		local hopper, frontPt = getCompactorFrontPoint()
		if not hopper or not frontPt or bot.Cargo <= 0 then
			chooseNextTask(bot, stats)
		else
			-- Ensure bot stays right in front of the hopper mouth
			if (Vector3.new(bot.Pos.X - frontPt.X, 0, bot.Pos.Z - frontPt.Z)).Magnitude > 2.5 then
				setTaskMode(bot, "SeekCompactor")
				setAnimState(bot, "HoverMove")
			else
				facePoint(bot, hopper.Position, dt)
				if CompactorService.IsBusy() then
					setAnimState(bot, "Idle")
				else
					setAnimState(bot, "Pickup")
					if bot.TaskTimer <= 0 then
						local wantFeed = math.min(bot.Cargo, Config.COMPACTOR_CAPACITY)
						local unitPerScrap = bot.CargoValueUnits / math.max(1, bot.Cargo)
						local mutBatch: { [string]: number }? = nil
						if bot.CargoMutation ~= "None" then
							mutBatch = { [bot.CargoMutation] = wantFeed }
						end
						local fed = CompactorService.FeedFromBotBatch(
							bot.Owner,
							wantFeed,
							math.max(wantFeed, math.round(wantFeed * unitPerScrap)),
							mutBatch
						)
						if fed > 0 then
							local deductedUnits = math.min(bot.CargoValueUnits, math.max(fed, math.round(fed * unitPerScrap)))
							setCargo(bot, bot.Cargo - fed, bot.CargoValueUnits - deductedUnits)
							if bot.Cargo <= 0 then
								bot.CargoMutation = "None"
							end
							for vIdx = 1, math.min(2, fed) do
								spawnBotFeedVisual(
									bot.Pos + Vector3.new((vIdx - 1) * 0.4, 1.8, 0),
									hopper.Position
								)
							end
						end
						bot.TaskTimer = math.max(0.14, stats.ActionCadence * 0.45)
						if bot.Cargo <= 0 then
							chooseNextTask(bot, stats)
						end
					end
				end
			end
		end
	end

	bot.Model:PivotTo(CFrame.new(bot.Pos) * CFrame.Angles(0, bot.Yaw, 0))
end

local function onPlayerAdded(player: Player)
	if player:GetAttribute("Bot_Owned") == nil then
		player:SetAttribute("Bot_Owned", false)
	end
	if player:GetAttribute("Bot_PowerLevel") == nil then
		player:SetAttribute("Bot_PowerLevel", 1)
	end
	if player:GetAttribute("Bot_SpeedLevel") == nil then
		player:SetAttribute("Bot_SpeedLevel", 1)
	end
	if player:GetAttribute("Bot_Cargo") == nil then
		player:SetAttribute("Bot_Cargo", 0)
	end

	player.CharacterAdded:Connect(function()
		task.defer(refreshRayFilter)
	end)

	player:GetAttributeChangedSignal(UpgradeConfig.AttrName("BotUnit")):Connect(function()
		syncBotSquad(player)
	end)
	player:GetAttributeChangedSignal(UpgradeConfig.AttrName("BotPower")):Connect(function()
		local cap = UpgradeConfig.GetBotStats(player).CargoCapacity
		local squad = activeBots[player]
		if squad then
			for _, bot in squad do
				bot.Model:SetAttribute("BotCargoMax", cap)
			end
		end
	end)
	player:GetAttributeChangedSignal(GamePassConfig.AttrName("ExtraBot")):Connect(function()
		syncBotSquad(player)
		local cap = UpgradeConfig.GetBotStats(player).CargoCapacity
		local squad = activeBots[player]
		if squad then
			for _, bot in squad do
				bot.Model:SetAttribute("BotCargoMax", cap)
			end
		end
	end)

	if Config.BOT_PREVIEW_SPAWN_FREE or UpgradeConfig.GetBotStats(player).BotCount > 0 then
		task.defer(function()
			if player.Parent then
				syncBotSquad(player)
			end
		end)
	end
end

local function onPlayerRemoving(player: Player)
	local squad = activeBots[player]
	if squad then
		for _, bot in squad do
			if bot.Model then
				bot.Model:Destroy()
			end
		end
		activeBots[player] = nil
	end
end

function ScrapBotService.Init()
	local existing = workspace:FindFirstChild("ScrapBots")
	if existing and existing:IsA("Folder") then
		botsFolder = existing
	else
		botsFolder = Instance.new("Folder")
		botsFolder.Name = "ScrapBots"
		botsFolder.Parent = workspace
	end

	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, plr in Players:GetPlayers() do
		onPlayerAdded(plr)
	end

	RunService.Heartbeat:Connect(function(dt: number)
		refreshRayFilter()
		for _, squad in activeBots do
			for _, bot in squad do
				stepBot(bot, dt)
			end
		end
	end)
end

return ScrapBotService
