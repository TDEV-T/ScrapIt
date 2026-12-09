--!strict

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Network = require(Shared:WaitForChild("Network"))
local ScrapLoopMath = require(Shared:WaitForChild("ScrapLoopMath"))
local UpgradeConfig = require(Shared:WaitForChild("UpgradeConfig"))

local PowerService = require(script.Parent:WaitForChild("PowerService"))
local QuestService = require(script.Parent:WaitForChild("QuestService"))

local ScrapService = {}

local SCRAP_GROUP = "Scrap"
local PLAYER_GROUP = "PlayerCharacters"

local scrapFolder: Folder
local scrapOverlap = OverlapParams.new()
scrapOverlap.FilterType = Enum.RaycastFilterType.Include
local activeScraps: { [string]: BasePart } = {}
local lastThrowTime: { [Player]: number } = {}

local onFeedCompactor: ((player: Player, maxCount: number, valueUnits: number, mutBatch: { [string]: number }?) -> number)? = nil

function ScrapService.SetCompactorFeedHandler(
	handler: (player: Player, maxCount: number, valueUnits: number, mutBatch: { [string]: number }?) -> number
)
	onFeedCompactor = handler
end

local function setupCollisionGroups()
	pcall(function()
		PhysicsService:RegisterCollisionGroup(SCRAP_GROUP)
	end)
	pcall(function()
		PhysicsService:RegisterCollisionGroup(PLAYER_GROUP)
	end)
	pcall(function()
		PhysicsService:CollisionGroupSetCollidable(SCRAP_GROUP, PLAYER_GROUP, false)
	end)
end

local function applyCharacterCollisionGroup(character: Model)
	for _, desc in character:GetDescendants() do
		if desc:IsA("BasePart") then
			desc.CollisionGroup = PLAYER_GROUP
		end
	end
	character.DescendantAdded:Connect(function(desc)
		if desc:IsA("BasePart") then
			desc.CollisionGroup = PLAYER_GROUP
		end
	end)
end

local CANDY_SCRAP_PALETTE = {
	{ Main = Color3.fromRGB(255, 206, 98), Accent = Color3.fromRGB(255, 236, 168) },  -- Sunny Honey
	{ Main = Color3.fromRGB(132, 230, 194), Accent = Color3.fromRGB(205, 250, 232) }, -- Fresh Mint
	{ Main = Color3.fromRGB(255, 158, 186), Accent = Color3.fromRGB(255, 214, 228) }, -- Bubblegum
	{ Main = Color3.fromRGB(152, 212, 255), Accent = Color3.fromRGB(212, 238, 255) }, -- Pastel Sky
	{ Main = Color3.fromRGB(255, 178, 120), Accent = Color3.fromRGB(255, 222, 188) }, -- Warm Peach
}

local scrapPrototypes: { MeshPart }? = nil

local function getScrapPrototypes(): { MeshPart }
	if scrapPrototypes then
		return scrapPrototypes
	end
	local list: { MeshPart } = {}
	local assets = ServerStorage:FindFirstChild("Assets")
	local dropsFolder = if assets then assets:FindFirstChild("ScrapDrops") else nil
	if dropsFolder then
		for _, ch in dropsFolder:GetChildren() do
			if ch:IsA("MeshPart") then
				table.insert(list, ch)
			end
		end
	end
	scrapPrototypes = list
	return list
end

local function createScrapPart(
	position: Vector3,
	velocity: Vector3,
	throwCooldown: number?,
	specialKind: ScrapLoopMath.SpecialScrapKind?,
	mutationId: ScrapLoopMath.MutationId?
): BasePart
	local kind: ScrapLoopMath.SpecialScrapKind = specialKind or "Standard"
	local mutation: ScrapLoopMath.MutationId = if mutationId and ScrapLoopMath.MUTATION_DEFS[mutationId]
		then mutationId
		else "None"
	local mutDef = ScrapLoopMath.MUTATION_DEFS[mutation]
	local spec = ScrapLoopMath.SPECIAL_DEFS[kind] or ScrapLoopMath.SPECIAL_DEFS.Standard
	local id = HttpService:GenerateGUID(false)
	local swatch = CANDY_SCRAP_PALETTE[math.random(1, #CANDY_SCRAP_PALETTE)]
	local mainCol = if mutation ~= "None"
		then Color3.fromRGB(mutDef.ColorRGB[1], mutDef.ColorRGB[2], mutDef.ColorRGB[3])
		elseif kind == "Standard" then swatch.Main
		else Color3.fromRGB(spec.MainColorRGB[1], spec.MainColorRGB[2], spec.MainColorRGB[3])
	local accentCol = if mutation ~= "None"
		then mainCol
		elseif kind == "Standard" then swatch.Accent
		else Color3.fromRGB(spec.AccentColorRGB[1], spec.AccentColorRGB[2], spec.AccentColorRGB[3])

	local protos = getScrapPrototypes()

	local part: BasePart
	if #protos > 0 then
		local proto = protos[math.random(1, #protos)]
		local mesh = proto:Clone()
		mesh:SetAttribute("ScrapKind", proto.Name)
		mesh.Color = mainCol
		if kind ~= "Standard" or mutation ~= "None" then
			mesh.Size = mesh.Size * 1.18
		end
		part = mesh
	else
		local fallback = Instance.new("Part")
		fallback.Size = if kind == "Standard" and mutation == "None" then Vector3.new(1.15, 0.75, 1.2) else Vector3.new(1.35, 0.9, 1.35)
		fallback.Material = if kind == "Standard" and mutation == "None" then Enum.Material.Plastic else Enum.Material.Neon
		fallback.Color = mainCol
		fallback.TopSurface = Enum.SurfaceType.Studs
		fallback.BottomSurface = Enum.SurfaceType.Smooth

		local plate = Instance.new("Part")
		plate.Name = "CandyCap"
		plate.Size = Vector3.new(0.88, 0.24, 0.88)
		plate.Material = Enum.Material.SmoothPlastic
		plate.Color = accentCol
		plate.CanCollide = false
		plate.CanQuery = false
		plate.Massless = true
		plate.CFrame = fallback.CFrame * CFrame.new(0, 0.28, 0) * CFrame.Angles(0.15, 0.35, 0.1)
		plate.Parent = fallback

		local weld = Instance.new("WeldConstraint")
		weld.Part0 = fallback
		weld.Part1 = plate
		weld.Parent = fallback
		part = fallback
	end

	part.Name = "ScrapChunk"
	part.CFrame = CFrame.new(position) * CFrame.Angles(math.random() * math.pi, math.random() * math.pi, 0)
	part.CollisionGroup = SCRAP_GROUP
	part.CanQuery = true
	part.AssemblyLinearVelocity = velocity
	part.AssemblyAngularVelocity = Vector3.new(
		math.random(-5, 5),
		math.random(-5, 5),
		math.random(-5, 5)
	)

	-- Only use Highlight on non-mutated items; mutated items get client-pooled aura VFX (avoids Highlight pass bloat)
	if mutation == "None" then
		local highlight = Instance.new("Highlight")
		highlight.Name = "IdleHighlight"
		highlight.FillColor = accentCol
		highlight.FillTransparency = if kind == "Standard" then 0.82 else 0.35
		highlight.OutlineColor = if kind == "Standard" then Color3.fromRGB(255, 238, 172) else mainCol
		highlight.OutlineTransparency = if kind == "Standard" then 0.28 else 0.0
		highlight.Parent = part
	end

	if kind ~= "Standard" then
		local glow = Instance.new("PointLight")
		glow.Name = "SpecialGlow"
		glow.Color = mainCol
		glow.Range = 8
		glow.Brightness = 1.4
		glow.Shadows = false
		glow.Parent = part
	end

	part:SetAttribute("ScrapId", id)
	part:SetAttribute("SpecialKind", kind)
	part:SetAttribute("Mutation", mutation)
	part:SetAttribute("ScrapValue", spec.ScrapUnits)
	part:SetAttribute("CubeValueUnits", spec.CubeValueUnits)
	part:SetAttribute("Claimed", false)
	if throwCooldown and throwCooldown > 0 then
		part:SetAttribute("PickupBlockedUntil", workspace:GetServerTimeNow() + throwCooldown)
	end

	CollectionService:AddTag(part, "ScrapItem")
	part.Parent = scrapFolder or workspace:FindFirstChild("ScrapDrops")

	activeScraps[id] = part

	part.Destroying:Connect(function()
		activeScraps[id] = nil
	end)

	task.delay(Config.SCRAP_LIFETIME, function()
		if part.Parent and not part:GetAttribute("Claimed") then
			part:Destroy()
		end
	end)

	return part
end

function ScrapService.CreateScrapVisual(visualName: string): BasePart
	local protos = getScrapPrototypes()
	local visual: BasePart
	if #protos > 0 then
		visual = protos[math.random(1, #protos)]:Clone()
	else
		local swatch = CANDY_SCRAP_PALETTE[math.random(1, #CANDY_SCRAP_PALETTE)]
		local p = Instance.new("Part")
		p.Size = Vector3.new(1.0, 0.7, 1.0)
		p.Material = Enum.Material.SmoothPlastic
		p.Color = swatch.Main
		visual = p
	end
	visual.Name = visualName
	visual.Anchored = true
	visual.CanCollide = false
	visual.CanQuery = false
	visual.CanTouch = false
	return visual
end

function ScrapService.SpawnBurst(
	origin: Vector3,
	count: number,
	specialKind: ScrapLoopMath.SpecialScrapKind?,
	mutationId: ScrapLoopMath.MutationId?
)
	if count <= 1 then
		local velocity = Vector3.new(math.random(-4, 4), 16, math.random(-4, 4))
		createScrapPart(origin + Vector3.new(0, 1.1, 0), velocity, 0.25, specialKind, mutationId)
		return
	end

	for i = 1, count do
		local angle = (i / count) * math.pi * 2 + (math.random() - 0.5) * 0.6
		local speed = math.random(10, 16)
		local upSpeed = math.random(14, 22)
		local velocity = Vector3.new(math.cos(angle) * speed, upSpeed, math.sin(angle) * speed)
		local spawnPos = origin + Vector3.new(math.cos(angle) * 0.7, 1.0, math.sin(angle) * 0.7)
		local chunkKind: ScrapLoopMath.SpecialScrapKind = if i == 1 and specialKind then specialKind else "Standard"
		createScrapPart(spawnPos, velocity, 0.25, chunkKind, mutationId)
	end
end

function ScrapService.SpawnBatchBurst(
	dropPoints: { Vector3 },
	totalScrap: number,
	specialKind: ScrapLoopMath.SpecialScrapKind?,
	mutationId: ScrapLoopMath.MutationId?
)
	local total = math.floor(totalScrap)
	if total <= 0 or #dropPoints == 0 then
		return
	end

	local maxParts = Config.YARD_MAX_BATCH_SCRAP_PARTS or 24
	local chunkCount = math.min(total, maxParts)
	local baseVal = math.floor(total / chunkCount)
	local extraCount = total - baseVal * chunkCount

	for i = 1, chunkCount do
		local origin = dropPoints[((i - 1) % #dropPoints) + 1]
		local angle = math.random() * math.pi * 2
		local speed = math.random(8, 17)
		local upSpeed = math.random(14, 24)
		local velocity = Vector3.new(math.cos(angle) * speed, upSpeed, math.sin(angle) * speed)
		local spawnPos = origin + Vector3.new(math.cos(angle) * 0.8, 1.0, math.sin(angle) * 0.8)
		local chunkKind: ScrapLoopMath.SpecialScrapKind = if i == 1 and specialKind then specialKind else "Standard"
		local chunkMut: ScrapLoopMath.MutationId = if i <= 4 and mutationId then mutationId else "None"
		local part = createScrapPart(spawnPos, velocity, 0.25, chunkKind, chunkMut)
		local val = baseVal + (if i <= extraCount then 1 else 0)
		local spec = ScrapLoopMath.SPECIAL_DEFS[chunkKind] or ScrapLoopMath.SPECIAL_DEFS.Standard
		local finalVal = math.max(val, spec.ScrapUnits)
		if finalVal > 1 then
			part:SetAttribute("ScrapValue", finalVal)
			part:SetAttribute("CubeValueUnits", math.max(finalVal, spec.CubeValueUnits))
			part.Size = part.Size * math.min(1.45, 1.0 + math.log10(finalVal) * 0.28)
		end
	end
end

function ScrapService.SpawnThrownScrap(player: Player, startPos: Vector3, velocity: Vector3): BasePart
	local part = createScrapPart(startPos, velocity, 0.55)
	part:SetAttribute("ThrownByUserId", player.UserId)
	return part
end

function ScrapService.ConsumeScrapPart(part: BasePart): boolean
	if part:GetAttribute("Claimed") then
		return false
	end
	part:SetAttribute("Claimed", true)
	local id = part:GetAttribute("ScrapId")
	if typeof(id) == "string" then
		activeScraps[id] = nil
	end
	part:Destroy()
	return true
end

local function canTakeScrap(part: BasePart, now: number): boolean
	local blockedUntil = (part:GetAttribute("PickupBlockedUntil") :: number?) or 0
	return part.Parent ~= nil and not part:GetAttribute("Claimed") and now >= blockedUntil
end

function ScrapService.TakeScrap(part: BasePart, capacity: number): (number, number)
	if capacity <= 0 or not canTakeScrap(part, workspace:GetServerTimeNow()) then
		return 0, 0
	end
	local count = math.max(1, (part:GetAttribute("ScrapValue") :: number?) or 1)
	local units = math.max(count, (part:GetAttribute("CubeValueUnits") :: number?) or count)
	local taken = math.min(capacity, count)
	if taken == count then
		if ScrapService.ConsumeScrapPart(part) then
			return taken, units
		end
		return 0, 0
	end
	local takenUnits = math.max(taken, math.floor(units * taken / count))
	part:SetAttribute("ScrapValue", count - taken)
	part:SetAttribute("CubeValueUnits", units - takenUnits)
	return taken, takenUnits
end

function ScrapService.TakeScrapBatches(
	center: Vector3,
	radius: number,
	batchSize: number
): (number, number, { [string]: number })
	local candidates: { BasePart } = {}
	local mutations: { [string]: number } = {}
	local available = 0
	local now = workspace:GetServerTimeNow()
	for _, part in workspace:GetPartBoundsInRadius(center, radius, scrapOverlap) do
		if
			part.Parent == scrapFolder
			and not part.Anchored
			and (part.Position - center).Magnitude <= radius
			and canTakeScrap(part, now)
		then
			table.insert(candidates, part)
			available += math.max(1, (part:GetAttribute("ScrapValue") :: number?) or 1)
		end
	end
	local batches = math.floor(available / batchSize)
	if batches == 0 then
		return 0, 0, mutations
	end

	local remaining = batches * batchSize
	local valueUnits = 0
	for _, part in candidates do
		local mutation = part:GetAttribute("Mutation")
		local count, units = ScrapService.TakeScrap(part, remaining)
		if typeof(mutation) == "string" and mutation ~= "None" then
			mutations[mutation] = (mutations[mutation] or 0) + count
		end
		remaining -= count
		valueUnits += units
		if remaining == 0 then
			break
		end
	end
	return batches, valueUnits, mutations
end

function ScrapService.PullScrapToward(center: Vector3, radius: number, pullSpeed: number)
	if radius <= 0 then
		return
	end
	local maxDistSq = radius * radius
	for _, part in workspace:GetPartBoundsInRadius(center, radius, scrapOverlap) do
		if part.Parent == scrapFolder and not part:GetAttribute("Claimed") and not part.Anchored then
			local delta = center - part.Position
			local d2 = delta.X * delta.X + delta.Y * delta.Y + delta.Z * delta.Z
			if d2 <= maxDistSq and d2 > 0.25 then
				local dist = math.sqrt(d2)
				local dir = delta / dist
				local factor = 0.55 + 0.45 * (1 - dist / radius)
				part.AssemblyLinearVelocity = dir * (pullSpeed * factor) + Vector3.new(0, 6.5, 0)
			elseif d2 <= 2.25 then
				-- Keep scrap hovering gently near singularity core
				part.AssemblyLinearVelocity = Vector3.new(delta.X * 3, 4.0, delta.Z * 3)
			end
		end
	end
end

function ScrapService.GetCubeCount(cube: BasePart): number
	return (cube:GetAttribute("CubeCount") :: number?) or 1
end

function ScrapService.TakeCubeUnits(cube: BasePart, capacity: number): (number, number)
	local count = ScrapService.GetCubeCount(cube)
	local minUnits = count * Config.COMPACTOR_CAPACITY
	local units = math.max(minUnits, (cube:GetAttribute("CubeValueUnits") :: number?) or minUnits)
	local taken = math.min(capacity, count)
	local takenUnits = math.floor(units * taken / count)
	if taken == count then
		cube:SetAttribute("Claimed", true)
		cube:Destroy()
	else
		cube:SetAttribute("CubeCount", count - taken)
		cube:SetAttribute("CubeValueUnits", units - takenUnits)
	end
	return taken, takenUnits
end

function ScrapService.CashOutAndClearGround()
	local count = 0
	for id, part in activeScraps do
		if part and part.Parent and not part:GetAttribute("Claimed") then
			count += 1
			part:SetAttribute("Claimed", true)
			part:Destroy()
		end
		activeScraps[id] = nil
	end

	if scrapFolder then
		for _, ch in scrapFolder:GetChildren() do
			if ch:IsA("BasePart") then
				if not ch:GetAttribute("Claimed") then
					count += 1
				end
				ch:SetAttribute("Claimed", true)
				ch:Destroy()
			end
		end
	end

	if count > 0 then
		local plrs = Players:GetPlayers()
		if #plrs > 0 then
			local perPlayer = math.max(1, math.round((count * 2) / #plrs))
			for _, plr in plrs do
				local cash = (plr:GetAttribute("Cash") :: number?) or 0
				plr:SetAttribute("Cash", cash + perPlayer)
			end
		end
	end
end

function ScrapService.Init()
	setupCollisionGroups()

	local existingFolder = workspace:FindFirstChild("ScrapDrops")
	if existingFolder and existingFolder:IsA("Folder") then
		scrapFolder = existingFolder
	else
		scrapFolder = Instance.new("Folder")
		scrapFolder.Name = "ScrapDrops"
		scrapFolder.Parent = workspace
	end
	scrapOverlap.FilterDescendantsInstances = { scrapFolder }
	scrapOverlap.CollisionGroup = SCRAP_GROUP

	local function initPlayerAttrs(player: Player)
		if player:GetAttribute("Scrap") == nil then
			player:SetAttribute("Scrap", 0)
		end
		if player:GetAttribute("ScrapValuePool") == nil then
			player:SetAttribute("ScrapValuePool", 0)
		end
		for _, mid in ScrapLoopMath.MUTATION_ORDER do
			if player:GetAttribute("BagMut_" .. mid) == nil then
				player:SetAttribute("BagMut_" .. mid, 0)
			end
		end
		if player:GetAttribute("Cubes") == nil then
			player:SetAttribute("Cubes", 0)
		end
		if player:GetAttribute("CubesMultPool") == nil then
			player:SetAttribute("CubesMultPool", 0)
		end
		if player:GetAttribute("CubesMade") == nil then
			player:SetAttribute("CubesMade", 0)
		end
		if player:GetAttribute("Cash") == nil then
			player:SetAttribute("Cash", 0)
		end
	end

	Players.PlayerAdded:Connect(function(player)
		initPlayerAttrs(player)
		player.CharacterAdded:Connect(applyCharacterCollisionGroup)
		if player.Character then
			applyCharacterCollisionGroup(player.Character)
		end
	end)

	for _, player in Players:GetPlayers() do
		initPlayerAttrs(player)
		if player.Character then
			applyCharacterCollisionGroup(player.Character)
		end
	end

	-- Collect Scrap into player inventory
	Network.PickupScrap.listen(function(scrapId: unknown, player: Player)
		if player:GetAttribute("DataLoaded") ~= true then
			return
		end
		if typeof(scrapId) ~= "string" then
			return
		end

		local part = activeScraps[scrapId]
		if not part or not part.Parent or part:GetAttribute("Claimed") then
			return
		end

		local blockedUntil = part:GetAttribute("PickupBlockedUntil")
		if typeof(blockedUntil) == "number" and workspace:GetServerTimeNow() < blockedUntil then
			return
		end

		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not root or not humanoid or humanoid.Health <= 0 then
			return
		end

		local stats = UpgradeConfig.GetPlayerStats(player)
		local validRadius = math.max(stats.MagnetRadius, stats.PullOnBreakRadius) + Config.SCRAP_PICKUP_TOLERANCE
		if (root.Position - part.Position).Magnitude > validRadius then
			return
		end

		local currentScrap = (player:GetAttribute("Scrap") :: number?) or 0
		local spaceLeft = stats.MaxScrap - currentScrap
		if spaceLeft <= 0 then
			return
		end

		local rawKind = part:GetAttribute("SpecialKind")
		local kind: ScrapLoopMath.SpecialScrapKind = if typeof(rawKind) == "string"
				and ScrapLoopMath.SPECIAL_DEFS[rawKind :: ScrapLoopMath.SpecialScrapKind]
			then rawKind :: ScrapLoopMath.SpecialScrapKind
			else "Standard"
		local spec = ScrapLoopMath.SPECIAL_DEFS[kind]

		local partPos = part.Position
		local rawMut = part:GetAttribute("Mutation")
		local firstPickup = part:GetAttribute("PickupBonusClaimed") ~= true
		local gainedUnits, cubeUnits = ScrapService.TakeScrap(part, spaceLeft)
		if gainedUnits <= 0 then
			return
		end
		if part.Parent then
			part:SetAttribute("PickupBonusClaimed", true)
		end
		player:SetAttribute("Scrap", currentScrap + gainedUnits)
		local pool = (player:GetAttribute("ScrapValuePool") :: number?) or currentScrap
		player:SetAttribute("ScrapValuePool", pool + cubeUnits)

		local mut: ScrapLoopMath.MutationId = if typeof(rawMut) == "string"
				and ScrapLoopMath.MUTATION_DEFS[rawMut :: ScrapLoopMath.MutationId]
			then rawMut :: ScrapLoopMath.MutationId
			else "None"

		if mut ~= "None" then
			local attr = "BagMut_" .. mut
			local prevMut = (player:GetAttribute(attr) :: number?) or 0
			player:SetAttribute(attr, prevMut + gainedUnits)
			player:SetAttribute("DexMut_" .. mut, true)
		end

		if firstPickup and kind ~= "Standard" then
			player:SetAttribute("Dex_" .. kind, true)
			local roundNum = (ReplicatedStorage:GetAttribute("CurrentRound") :: number?) or 1
			local roundSpec = ScrapLoopMath.GetRoundSpec(roundNum)
			local dexMult = ScrapLoopMath.GetScrapdexBonusMultiplier(UpgradeConfig.GetDiscoveredCount(player))
			local cashGain = math.round(spec.InstantCash * roundSpec.ValueMultiplier * dexMult)
			if cashGain > 0 then
				local cash = (player:GetAttribute("Cash") :: number?) or 0
				player:SetAttribute("Cash", cash + cashGain)
			end
			local batGain = if spec.BatteryRestore > 0 then PowerService.RestorePower(player, spec.BatteryRestore) else 0
			QuestService.RecordProgress(player, "CollectRare", 1)
			Network.SpecialScrapPicked.sendTo({ kind = kind, position = partPos, cash = cashGain, battery = batGain }, player)
		elseif firstPickup and (mut == "Molten" or mut == "Void") then
			QuestService.RecordProgress(player, "CollectRare", 1)
		end
	end)

	-- Collect compressed TrashCube into player inventory
	Network.PickupCube.listen(function(cubeInst: unknown, player: Player)
		if player:GetAttribute("DataLoaded") ~= true then
			return
		end
		if typeof(cubeInst) ~= "Instance" or not cubeInst:IsA("BasePart") or not cubeInst.Parent then
			return
		end
		if not CollectionService:HasTag(cubeInst, "TrashCube") then
			return
		end
		if cubeInst:GetAttribute("Claimed") then
			return
		end

		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not root then
			return
		end

		local stats = UpgradeConfig.GetPlayerStats(player)
		local validRadius = math.max(Config.SERVER_PICKUP_VALIDATE_RADIUS, stats.InteractRange + 8)
		if (root.Position - cubeInst.Position).Magnitude > validRadius then
			return
		end

		local currentCubes = (player:GetAttribute("Cubes") :: number?) or 0
		if currentCubes >= stats.MaxCubes then
			return
		end

		local prevPool = (player:GetAttribute("CubesValuePool") :: number?) or (currentCubes * Config.COMPACTOR_CAPACITY)
		local cubeMutMult = math.max(1.0, (cubeInst:GetAttribute("CubeMutMult") :: number?) or 1.0)
		local prevMultPool = (player:GetAttribute("CubesMultPool") :: number?) or currentCubes
		local cubeMutKind = cubeInst:GetAttribute("CubeMutation")
		if typeof(cubeMutKind) == "string" and cubeMutKind ~= "None" then
			player:SetAttribute("DexMut_" .. cubeMutKind, true)
			player:SetAttribute("LastCubeMutKind", cubeMutKind)
		end
		local taken, cubeUnits = ScrapService.TakeCubeUnits(cubeInst, stats.MaxCubes - currentCubes)
		player:SetAttribute("Cubes", currentCubes + taken)
		player:SetAttribute("CubesValuePool", prevPool + cubeUnits)
		player:SetAttribute("CubesMultPool", prevMultPool + cubeMutMult * taken)
	end)

	-- Feed Scrap into Compactor
	Network.ThrowScrap.listen(function(data, player: Player)
		if player:GetAttribute("DataLoaded") ~= true then
			return
		end
		local targetPoint = data.position
		local assistHopper = data.assistHopper
		if typeof(targetPoint) ~= "Vector3" or not (targetPoint.Magnitude < math.huge) then
			return
		end

		local now = os.clock()
		local minCooldown = if assistHopper == true then 0.10 else Config.THROW_COOLDOWN * 0.75
		if lastThrowTime[player] and now - lastThrowTime[player] < minCooldown then
			return
		end
		lastThrowTime[player] = now

		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local head = character and character:FindFirstChild("Head") :: BasePart?
		if not root or not head then
			return
		end

		local currentScrap = (player:GetAttribute("Scrap") :: number?) or 0
		if currentScrap <= 0 then
			return
		end

		local compactor = workspace:FindFirstChild("Compactor")
		local hopper = compactor and compactor:FindFirstChild("HopperZone") :: BasePart?
		if assistHopper == true and hopper and Config.IsAtCompactorFront(root.Position, hopper) then
			if onFeedCompactor then
				local stats = UpgradeConfig.GetPlayerStats(player)
				local wantFeed = math.min(currentScrap, math.max(1, stats.BulkFeedCount))
				local pool = math.max(currentScrap, (player:GetAttribute("ScrapValuePool") :: number?) or currentScrap)
				local valuePerScrap = pool / math.max(1, currentScrap)

				-- Gather mutated scrap from bag (highest tier first) up to wantFeed
				local mutBatch: { [string]: number } = {}
				local mutRemaining = wantFeed
				for idx = #ScrapLoopMath.MUTATION_ORDER, 1, -1 do
					if mutRemaining <= 0 then
						break
					end
					local mid = ScrapLoopMath.MUTATION_ORDER[idx]
					local bagCnt = (player:GetAttribute("BagMut_" .. mid) :: number?) or 0
					if bagCnt > 0 then
						local take = math.min(bagCnt, mutRemaining)
						mutBatch[mid] = take
						mutRemaining -= take
					end
				end

				local fed = onFeedCompactor(player, wantFeed, math.round(wantFeed * valuePerScrap), mutBatch)
				if fed <= 0 then
					-- Compactor full or currently crushing; keep scrap safely in bag
					return
				end

				-- Deduct only up to `fed` mutations actually accepted by the hopper
				local mutDeductLeft = fed
				for idx = #ScrapLoopMath.MUTATION_ORDER, 1, -1 do
					if mutDeductLeft <= 0 then
						break
					end
					local mid = ScrapLoopMath.MUTATION_ORDER[idx]
					local avail = (player:GetAttribute("BagMut_" .. mid) :: number?) or 0
					if avail > 0 then
						local d = math.min(avail, mutDeductLeft)
						player:SetAttribute("BagMut_" .. mid, avail - d)
						mutDeductLeft -= d
					end
				end

				local nextScrap = math.max(0, currentScrap - fed)
				local consumedUnits = math.min(pool, math.max(fed, math.round(fed * valuePerScrap)))
				player:SetAttribute("Scrap", nextScrap)
				player:SetAttribute("ScrapValuePool", math.max(nextScrap, pool - consumedUnits))

				local visualCount = math.min(3, fed)
				for idx = 1, visualCount do
					local startPos = head.Position + head.CFrame.LookVector * 1.5 + Vector3.new((idx - 1) * 0.35, 0, 0)
					local visual = ScrapService.CreateScrapVisual("ThrownVisual")
					visual.CFrame = CFrame.new(startPos) * CFrame.Angles(math.random() * math.pi, math.random() * math.pi, 0)
					visual.Parent = workspace

					local tween = TweenService:Create(
						visual,
						TweenInfo.new(0.24, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
						{ Position = hopper.Position, Orientation = Vector3.new(180, 220, 90) }
					)
					tween:Play()
					tween.Completed:Connect(function()
						visual:Destroy()
					end)
				end
				return
			end
		end

		local pool = math.max(currentScrap, (player:GetAttribute("ScrapValuePool") :: number?) or currentScrap)
		player:SetAttribute("Scrap", currentScrap - 1)
		player:SetAttribute("ScrapValuePool", math.max(currentScrap - 1, pool - 1))
		local dir = targetPoint - head.Position
		if dir.Magnitude < 0.01 then
			dir = head.CFrame.LookVector
		else
			dir = dir.Unit
		end

		local spawnPos = head.Position + dir * 2.2
		local velocity = dir * Config.THROW_SPEED + Vector3.new(0, Config.THROW_UPWARD_BOOST, 0)
		ScrapService.SpawnThrownScrap(player, spawnPos, velocity)
	end)

	Players.PlayerRemoving:Connect(function(player)
		lastThrowTime[player] = nil
	end)
end

return ScrapService
