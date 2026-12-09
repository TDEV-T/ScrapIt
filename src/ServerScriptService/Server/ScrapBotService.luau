--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local UpgradeConfig = require(Shared:WaitForChild("UpgradeConfig"))

local CompactorService = require(script.Parent:WaitForChild("CompactorService"))
local ScrapService = require(script.Parent:WaitForChild("ScrapService"))
local TrashService = require(script.Parent:WaitForChild("TrashService"))

local ScrapBotService = {}

type BotRole = UpgradeConfig.BotRole
type BotStats = UpgradeConfig.BotUpgradeStats
type BotAnimState = "Idle" | "HoverMove" | "Pickup"
type ScrapLot = { Count: number, Units: number, Mutation: string? }
type CarriedCube = { Part: BasePart, Size: Vector3 }
type ActiveBot = {
	Owner: Player,
	Role: BotRole,
	Model: Model,
	AnimState: BotAnimState,
	TaskMode: string,
	TaskTimer: number,
	Target: BasePart?,
	Pos: Vector3,
	Yaw: number,
	Returning: boolean,
	Cargo: number,
	Scrap: { ScrapLot },
	Cubes: { CarriedCube },
}

local STEP = 1 / 20
local YARD_SEARCH_RADIUS = 600
local botsFolder: Folder
local activeBots: { [Player]: { [BotRole]: { ActiveBot } } } = {}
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

local function setTaskMode(bot: ActiveBot, mode: string)
	if bot.TaskMode ~= mode then
		bot.TaskMode = mode
		bot.Model:SetAttribute("BotTask", mode)
	end
end

local function setCargo(bot: ActiveBot, amount: number)
	bot.Cargo = amount
	bot.Model:SetAttribute("BotCargo", amount)
end

local function findResource(bot: ActiveBot, tag: string, radius: number): BasePart?
	local nearest: BasePart? = nil
	local distance = radius
	for _, part in CollectionService:GetTagged(tag) do
		if not part:IsA("BasePart") or not part.Parent or part:GetAttribute("Claimed") then
			continue
		end
		if tag == "TrashCube" and part:GetAttribute("ProducerUserId") ~= bot.Owner.UserId then
			continue
		end
		local blockedUntil = (part:GetAttribute("PickupBlockedUntil") :: number?) or 0
		if workspace:GetServerTimeNow() < blockedUntil then
			continue
		end
		local offset = part.Position - bot.Pos
		-- Delivery bots can descend to cubes even after hovering over a tall pile.
		local candidate = if tag == "TrashCube" then Vector3.new(offset.X, 0, offset.Z).Magnitude else offset.Magnitude
		if candidate < distance then
			distance = candidate
			nearest = part
		end
	end
	return nearest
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

local function moveToward(bot: ActiveBot, target: Vector3, speed: number, dt: number, useTargetHeight: boolean?): number
	local offset = target - bot.Pos
	local delta = if useTargetHeight then offset else Vector3.new(offset.X, 0, offset.Z)
	local dist = delta.Magnitude
	if dist < 0.05 then
		return 0
	end

	local dir = delta.Unit
	local stepDist = math.min(dist, speed * dt)
	local nextPos = bot.Pos + dir * stepDist
	if not useTargetHeight then
		local gy = sampleGroundY(nextPos.X, nextPos.Z, bot.Pos.Y)
		if gy then
			local smoothY = bot.Pos.Y + (gy + Config.BOT_HOVER_HEIGHT - bot.Pos.Y) * math.min(1, dt * 8)
			nextPos = Vector3.new(nextPos.X, smoothY, nextPos.Z)
		end
	end
	bot.Pos = nextPos
	if offset.X ~= 0 or offset.Z ~= 0 then
		local targetYaw = math.atan2(-dir.X, -dir.Z)
		bot.Yaw = angleLerp(bot.Yaw, targetYaw, math.min(1, dt * Config.BOT_TURN_SPEED))
	end
	return dist - stepDist
end

local function facePoint(bot: ActiveBot, lookPos: Vector3, dt: number)
	local flat = Vector3.new(lookPos.X - bot.Pos.X, 0, lookPos.Z - bot.Pos.Z)
	if flat.Magnitude > 0.1 then
		local targetYaw = math.atan2(-flat.X, -flat.Z)
		bot.Yaw = angleLerp(bot.Yaw, targetYaw, math.min(1, dt * Config.BOT_TURN_SPEED))
	end
end

local function setTask(bot: ActiveBot, task: string, anim: BotAnimState)
	setTaskMode(bot, task)
	setAnimState(bot, anim)
end

local function idle(bot: ActiveBot)
	bot.Target = nil
	bot.TaskTimer = 0.5
	setTask(bot, "Idle", "Idle")
end

local function releaseCubes(bot: ActiveBot)
	for _, item in bot.Cubes do
		local cube = item.Part
		if cube.Parent then
			cube.Size = item.Size
			cube.Parent = workspace
			cube.Anchored = false
			cube.CanCollide = true
			cube.CanQuery = true
			cube:SetAttribute("BotCarried", nil)
			cube:SetAttribute("Claimed", nil)
		end
	end
	table.clear(bot.Cubes)
	setCargo(bot, 0)
end

local function spawnBot(player: Player, role: BotRole, index: number): ActiveBot?
	local template = ReplicatedStorage:FindFirstChild("ScrapBot")
	if not template or not template:IsA("Model") or not template.PrimaryPart then
		warn("[ScrapBotService] ReplicatedStorage.ScrapBot needs a primary part")
		return nil
	end

	local model = template:Clone()
	model.Name = string.format("%sBot_%s_%d", role, player.Name, index)
	model:SetAttribute("BotRole", role)
	model:SetAttribute("BotColor", UpgradeConfig.BOT_COLORS[role])
	model:SetAttribute("OwnerUserId", player.UserId)
	model:SetAttribute("BotIndex", index)
	model:SetAttribute("BotState", "Idle")
	model:SetAttribute("BotTask", "Idle")
	model:SetAttribute("BotCargo", 0)

	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = part == model.PrimaryPart
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			if part.Name == "ScrapBot_Torso" or part.Name == "ScrapBot_BackBin" then
				part.Color = UpgradeConfig.BOT_COLORS[role]
			end
		end
	end

	local root = player.Character and player.Character.PrimaryPart
	local anchor = if root then root.Position else Config.BOT_YARD_CENTER
	if role ~= "Scrap" then
		local _, front = getCompactorFrontPoint()
		anchor = front or anchor
	end
	local angle = (index - 1) * math.pi * 2 / Config.BOT_MAX_COUNT + (if role == "Delivery" then 1 else 0)
	local x, z = anchor.X + math.cos(angle) * 5, anchor.Z + math.sin(angle) * 5
	local y = sampleGroundY(x, z, anchor.Y) or anchor.Y
	local pos = Vector3.new(x, y + Config.BOT_HOVER_HEIGHT, z)
	model:PivotTo(CFrame.new(pos))
	model.Parent = botsFolder

	return {
		Owner = player, Role = role, Model = model, Pos = pos, Yaw = 0,
		AnimState = "Idle", TaskMode = "Idle", TaskTimer = 0.25 * index,
		Target = nil, Returning = false, Cargo = 0, Scrap = {}, Cubes = {},
	}
end

local function syncSquad(player: Player)
	if player:GetAttribute("DataLoaded") ~= true then
		return
	end
	local stats = UpgradeConfig.GetBotStats(player)
	local squad = activeBots[player]
	if not squad then
		squad = { Scrap = {}, Collector = {}, Delivery = {} }
		activeBots[player] = squad
	end
	for _, role in UpgradeConfig.BOT_ROLES do
		local bots = squad[role]
		while #bots > stats.Counts[role] do
			local bot = table.remove(bots)
			if bot then
				releaseCubes(bot)
				bot.Model:Destroy()
			end
		end
		for index = #bots + 1, stats.Counts[role] do
			local bot = spawnBot(player, role, index)
			if not bot then
				break
			end
			table.insert(bots, bot)
		end
	end
end

local function stepScrapBot(bot: ActiveBot, stats: BotStats, dt: number)
	local piece = bot.Target
	if not piece or not piece.Parent or piece:GetAttribute("Broken") then
		if bot.TaskTimer > 0 then
			return
		end
		piece = TrashService.FindNearestPiece(bot.Pos, YARD_SEARCH_RADIUS)
		bot.Target = piece
	end
	if not piece then
		idle(bot)
		return
	end
	if moveToward(bot, piece.Position, stats.MoveSpeed, dt) > 4.2 then
		setTask(bot, "SeekPile", "HoverMove")
		return
	end

	setTask(bot, "HarvestPile", "Pickup")
	facePoint(bot, piece.Position, dt)
	if bot.TaskTimer <= 0 then
		TrashService.HitTrashPiece(nil, piece, piece.Position, bot.Pos, stats.HarvestDamage, stats.HarvestCleave, 7.5, 0)
		bot.TaskTimer = 0.65
	end
end

local function stepCollector(bot: ActiveBot, stats: BotStats, dt: number)
	if not bot.Returning then
		local target = bot.Target
		if bot.Cargo < stats.ScrapCapacity then
			if not target or not target.Parent or target:GetAttribute("Claimed") then
				target = findResource(bot, "ScrapItem", YARD_SEARCH_RADIUS)
				bot.Target = target
			end
			if target then
				if moveToward(bot, target.Position, stats.MoveSpeed, dt) > 2.6 then
					setTask(bot, "SeekScrap", "HoverMove")
				elseif bot.TaskTimer <= 0 then
					local rawMutation = target:GetAttribute("Mutation")
					local count, units = ScrapService.TakeScrap(target, stats.ScrapCapacity - bot.Cargo)
					if count > 0 then
						local mutation = if typeof(rawMutation) == "string" and rawMutation ~= "None" then rawMutation else nil
						table.insert(bot.Scrap, { Count = count, Units = units, Mutation = mutation })
						setCargo(bot, bot.Cargo + count)
					end
					bot.Target = nil
					bot.TaskTimer = 0.25
					setTask(bot, "GrabScrap", "Pickup")
				end
				return
			end
		end
		bot.Returning = bot.Cargo > 0
	end

	local lot = bot.Scrap[1]
	local hopper, front = getCompactorFrontPoint()
	if not lot or not hopper or not front then
		idle(bot)
		return
	end
	if moveToward(bot, front, stats.MoveSpeed, dt) > 1.2 then
		setTask(bot, "SeekCompactor", "HoverMove")
		return
	end
	setTask(bot, "FeedCompactor", "Pickup")
	facePoint(bot, hopper.Position, dt)
	if bot.TaskTimer <= 0 then
		local fed, units = CompactorService.FeedFromBot(bot.Owner, lot.Count, lot.Units, lot.Mutation)
		if fed > 0 then
			lot.Count -= fed
			lot.Units -= units
			if lot.Count == 0 then
				table.remove(bot.Scrap, 1)
			end
			setCargo(bot, bot.Cargo - fed)
			spawnBotFeedVisual(bot.Pos, hopper.Position)
		end
		bot.Returning = bot.Cargo > 0
		bot.TaskTimer = 0.22
	end
end

local function takeCube(bot: ActiveBot, cube: BasePart)
	if not cube.Parent or cube:GetAttribute("Claimed") or cube:GetAttribute("ProducerUserId") ~= bot.Owner.UserId then
		return
	end
	if ScrapService.GetCubeCount(cube) > 1 then
		local carried = cube:Clone()
		local _, units = ScrapService.TakeCubeUnits(cube, 1)
		carried:SetAttribute("CubeCount", 1)
		carried:SetAttribute("CubeValueUnits", units)
		cube = carried
	end
	cube:SetAttribute("Claimed", true)
	cube:SetAttribute("BotCarried", true)
	table.insert(bot.Cubes, { Part = cube, Size = cube.Size })
	cube.Anchored = true
	cube.CanCollide = false
	cube.CanQuery = false
	cube.Size *= 0.38
	cube.CFrame = bot.Model:GetPivot() * CFrame.new(0, 2.8 + (#bot.Cubes - 1) * 2, 1.3)
	cube.Parent = bot.Model
	setCargo(bot, #bot.Cubes)
end

local function stepDeliveryBot(bot: ActiveBot, stats: BotStats, dt: number)
	local destination = CompactorService.GetDeliveryPosition()
	if not destination then
		idle(bot)
		return
	end
	if not bot.Returning then
		local target = bot.Target
		if #bot.Cubes < stats.CubeCapacity then
			if not target or not target.Parent or target:GetAttribute("Claimed") then
				target = findResource(bot, "TrashCube", 85)
				bot.Target = target
			end
			if target then
				local pickupPosition = target.Position + Vector3.new(0, Config.BOT_HOVER_HEIGHT, 0)
				if moveToward(bot, pickupPosition, stats.MoveSpeed, dt, true) > 2.8 then
					setTask(bot, "SeekCube", "HoverMove")
				elseif bot.TaskTimer <= 0 then
					takeCube(bot, target)
					bot.Target = nil
					bot.TaskTimer = 0.25
					setTask(bot, "GrabCube", "Pickup")
				end
				return
			end
		end
		bot.Returning = #bot.Cubes > 0
	end
	if not bot.Returning then
		idle(bot)
		return
	end
	if moveToward(bot, destination, stats.MoveSpeed, dt) > 5 then
		setTask(bot, "SeekDelivery", "HoverMove")
		return
	end
	setTask(bot, "DeliverCube", "Pickup")
	facePoint(bot, destination, dt)
	if bot.TaskTimer <= 0 then
		local item = bot.Cubes[#bot.Cubes]
		if item and (not item.Part.Parent or CompactorService.DeliverBotCube(bot.Owner, item.Part, bot.Pos)) then
			table.remove(bot.Cubes)
			setCargo(bot, #bot.Cubes)
		end
		bot.Returning = #bot.Cubes > 0
		bot.TaskTimer = 0.25
	end
end

local steps = { Scrap = stepScrapBot, Collector = stepCollector, Delivery = stepDeliveryBot }

function ScrapBotService.CashOutCollectors()
	for player, squad in activeBots do
		local cash = 0
		for _, bot in squad.Collector do
			cash += bot.Cargo * 2
			table.clear(bot.Scrap)
			setCargo(bot, 0)
		end
		if cash > 0 then
			player:SetAttribute("Cash", ((player:GetAttribute("Cash") :: number?) or 0) + cash)
		end
		for _, bot in squad.Delivery do
			-- The compactor already settled hauled cubes with the other unstacked cubes.
			table.clear(bot.Cubes)
			setCargo(bot, 0)
		end
	end
end

local function onPlayerAdded(player: Player)
	player.CharacterAdded:Connect(function()
		task.defer(refreshRayFilter)
	end)
	for _, id in UpgradeConfig.BOT_UNITS do
		player:GetAttributeChangedSignal(UpgradeConfig.AttrName(id)):Connect(function()
			syncSquad(player)
		end)
	end
	player:GetAttributeChangedSignal("DataLoaded"):Connect(function()
		syncSquad(player)
	end)
	syncSquad(player)
end

local function onPlayerRemoving(player: Player)
	local squad = activeBots[player]
	if squad then
		for _, bots in squad do
			for _, bot in bots do
				releaseCubes(bot)
				bot.Model:Destroy()
			end
		end
		activeBots[player] = nil
	end
	task.defer(refreshRayFilter)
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
	refreshRayFilter()

	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end

	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt: number)
		elapsed += dt
		if elapsed < STEP then
			return
		end
		local step = math.min(elapsed, 0.15)
		elapsed = 0
		local active = ReplicatedStorage:GetAttribute("MatchState") == "Active"
		for player, squad in activeBots do
			local stats = UpgradeConfig.GetBotStats(player)
			for role, bots in squad do
				local capacity = if role == "Collector" then stats.ScrapCapacity elseif role == "Delivery" then stats.CubeCapacity else 0
				for _, bot in bots do
					if bot.Model:GetAttribute("BotCargoMax") ~= capacity then
						bot.Model:SetAttribute("BotCargoMax", capacity)
					end
					if active then
						bot.TaskTimer -= step
						if bot.TaskMode ~= "Idle" or bot.TaskTimer <= 0 then
							steps[role](bot, stats, step)
							bot.Model:PivotTo(CFrame.new(bot.Pos) * CFrame.Angles(0, bot.Yaw, 0))
						end
					elseif bot.TaskMode ~= "Idle" then
						bot.Returning = false
						idle(bot)
					end
				end
			end
		end
	end)
end

return ScrapBotService
