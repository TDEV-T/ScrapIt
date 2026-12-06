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
local Remotes = require(Shared:WaitForChild("Remotes"))
local UpgradeConfig = require(Shared:WaitForChild("UpgradeConfig"))

local ScrapService = {}

local SCRAP_GROUP = "Scrap"
local PLAYER_GROUP = "PlayerCharacters"

local scrapFolder: Folder
local activeScraps: { [string]: BasePart } = {}
local lastThrowTime: { [Player]: number } = {}

local onFeedCompactor: ((player: Player) -> boolean)? = nil

function ScrapService.SetCompactorFeedHandler(handler: (player: Player) -> boolean)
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

local function createScrapPart(position: Vector3, velocity: Vector3, throwCooldown: number?): BasePart
	local id = HttpService:GenerateGUID(false)
	local swatch = CANDY_SCRAP_PALETTE[math.random(1, #CANDY_SCRAP_PALETTE)]
	local protos = getScrapPrototypes()

	local part: BasePart
	if #protos > 0 then
		local proto = protos[math.random(1, #protos)]
		local mesh = proto:Clone()
		mesh:SetAttribute("ScrapKind", proto.Name)
		part = mesh
	else
		local fallback = Instance.new("Part")
		fallback.Size = Vector3.new(1.15, 0.75, 1.2)
		fallback.Material = Enum.Material.SmoothPlastic
		fallback.Color = swatch.Main
		fallback.TopSurface = Enum.SurfaceType.Smooth
		fallback.BottomSurface = Enum.SurfaceType.Smooth

		local plate = Instance.new("Part")
		plate.Name = "CandyCap"
		plate.Size = Vector3.new(0.88, 0.24, 0.88)
		plate.Material = Enum.Material.SmoothPlastic
		plate.Color = swatch.Accent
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
	part.AssemblyLinearVelocity = velocity
	part.AssemblyAngularVelocity = Vector3.new(
		math.random(-5, 5),
		math.random(-5, 5),
		math.random(-5, 5)
	)

	local highlight = Instance.new("Highlight")
	highlight.Name = "IdleHighlight"
	highlight.FillColor = swatch.Accent
	highlight.FillTransparency = 0.82
	highlight.OutlineColor = Color3.fromRGB(255, 238, 172)
	highlight.OutlineTransparency = 0.28
	highlight.Parent = part

	part:SetAttribute("ScrapId", id)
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

function ScrapService.SpawnBurst(origin: Vector3, count: number)
	if count <= 1 then
		local velocity = Vector3.new(math.random(-4, 4), 16, math.random(-4, 4))
		createScrapPart(origin + Vector3.new(0, 1.1, 0), velocity, 0.25)
		return
	end

	for i = 1, count do
		local angle = (i / count) * math.pi * 2 + (math.random() - 0.5) * 0.6
		local speed = math.random(10, 16)
		local upSpeed = math.random(14, 22)
		local velocity = Vector3.new(math.cos(angle) * speed, upSpeed, math.sin(angle) * speed)
		local spawnPos = origin + Vector3.new(math.cos(angle) * 0.7, 1.0, math.sin(angle) * 0.7)
		createScrapPart(spawnPos, velocity, 0.25)
	end
end

function ScrapService.SpawnBatchBurst(dropPoints: { Vector3 }, totalScrap: number)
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
		local part = createScrapPart(spawnPos, velocity, 0.25)
		local val = baseVal + (if i <= extraCount then 1 else 0)
		if val > 1 then
			part:SetAttribute("ScrapValue", val)
			part.Size = part.Size * math.min(1.45, 1.0 + math.log10(val) * 0.28)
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

	local function initPlayerAttrs(player: Player)
		if player:GetAttribute("Scrap") == nil then
			player:SetAttribute("Scrap", 0)
		end
		if player:GetAttribute("Cubes") == nil then
			player:SetAttribute("Cubes", 0)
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
	local pickupRemote = Remotes.Get("PickupScrap")
	pickupRemote.OnServerEvent:Connect(function(player: Player, scrapId: unknown)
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
		if not root then
			return
		end

		local stats = UpgradeConfig.GetPlayerStats(player)
		local validRadius = math.max(Config.SERVER_PICKUP_VALIDATE_RADIUS, stats.InteractRange + 8, stats.MagnetRadius + 10)
		if (root.Position - part.Position).Magnitude > validRadius then
			return
		end

		local currentScrap = (player:GetAttribute("Scrap") :: number?) or 0
		local spaceLeft = stats.MaxScrap - currentScrap
		if spaceLeft <= 0 then
			return
		end

		local chunkVal = math.max(1, math.floor((part:GetAttribute("ScrapValue") :: number?) or 1))
		if chunkVal <= spaceLeft then
			if ScrapService.ConsumeScrapPart(part) then
				player:SetAttribute("Scrap", currentScrap + chunkVal)
			end
		else
			part:SetAttribute("ScrapValue", chunkVal - spaceLeft)
			player:SetAttribute("Scrap", currentScrap + spaceLeft)
		end
	end)

	-- Collect compressed TrashCube into player inventory
	local pickupCubeRemote = Remotes.Get("PickupCube")
	pickupCubeRemote.OnServerEvent:Connect(function(player: Player, cubeInst: unknown)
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

		cubeInst:SetAttribute("Claimed", true)
		cubeInst:Destroy()
		player:SetAttribute("Cubes", currentCubes + 1)
	end)

	-- Feed Scrap into Compactor
	local throwRemote = Remotes.Get("ThrowScrap")
	throwRemote.OnServerEvent:Connect(function(player: Player, targetPoint: unknown, assistHopper: unknown)
		if typeof(targetPoint) ~= "Vector3" then
			return
		end

		local now = os.clock()
		local minCooldown = if assistHopper == true then math.max(Config.THROW_COOLDOWN, 0.18) else Config.THROW_COOLDOWN * 0.75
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
				if not onFeedCompactor(player) then
					-- Compactor full or currently crushing; keep scrap safely in bag
					return
				end
				player:SetAttribute("Scrap", currentScrap - 1)
				local startPos = head.Position + head.CFrame.LookVector * 1.5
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
				return
			end
		end

		player:SetAttribute("Scrap", currentScrap - 1)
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
