--!strict

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Remotes"))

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

local function createScrapPart(position: Vector3, velocity: Vector3, throwCooldown: number?): BasePart
	local id = HttpService:GenerateGUID(false)

	local part = Instance.new("Part")
	part.Name = "ScrapChunk"
	part.Size = Vector3.new(1.15, 0.75, 1.2)
	part.CFrame = CFrame.new(position) * CFrame.Angles(math.random() * math.pi, math.random() * math.pi, 0)
	part.Material = Enum.Material.CorrodedMetal
	part.Color = if math.random() < 0.5
		then Color3.fromRGB(138, 86, 52)
		else Color3.fromRGB(96, 102, 108)
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.CollisionGroup = SCRAP_GROUP
	part.AssemblyLinearVelocity = velocity
	part.AssemblyAngularVelocity = Vector3.new(
		math.random(-5, 5),
		math.random(-5, 5),
		math.random(-5, 5)
	)

	local plate = Instance.new("Part")
	plate.Name = "RustPlate"
	plate.Size = Vector3.new(0.95, 0.22, 1.35)
	plate.Material = Enum.Material.Slate
	plate.Color = Color3.fromRGB(115, 92, 62)
	plate.CanCollide = false
	plate.CanQuery = false
	plate.Massless = true
	plate.CFrame = part.CFrame * CFrame.new(0.12, 0.25, 0) * CFrame.Angles(0.25, 0.4, 0.15)
	plate.Parent = part

	local weld = Instance.new("WeldConstraint")
	weld.Part0 = part
	weld.Part1 = plate
	weld.Parent = part

	local highlight = Instance.new("Highlight")
	highlight.Name = "IdleHighlight"
	highlight.FillColor = Color3.fromRGB(205, 145, 65)
	highlight.FillTransparency = 0.85
	highlight.OutlineColor = Color3.fromRGB(220, 175, 90)
	highlight.OutlineTransparency = 0.35
	highlight.Parent = part

	part:SetAttribute("ScrapId", id)
	part:SetAttribute("Claimed", false)
	if throwCooldown and throwCooldown > 0 then
		part:SetAttribute("PickupBlockedUntil", os.clock() + throwCooldown)
	end

	CollectionService:AddTag(part, "ScrapItem")
	part.Parent = scrapFolder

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
		player:SetAttribute("Scrap", 0)
		player:SetAttribute("Cubes", 0)
		player:SetAttribute("CubesMade", 0)
		player:SetAttribute("Cash", 0)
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
		if typeof(blockedUntil) == "number" and os.clock() < blockedUntil then
			return
		end

		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not root then
			return
		end

		if (root.Position - part.Position).Magnitude > Config.SERVER_PICKUP_VALIDATE_RADIUS then
			return
		end

		local currentScrap = (player:GetAttribute("Scrap") :: number?) or 0
		if currentScrap >= Config.MAX_SCRAP then
			return
		end

		if ScrapService.ConsumeScrapPart(part) then
			player:SetAttribute("Scrap", currentScrap + 1)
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

		if (root.Position - cubeInst.Position).Magnitude > Config.SERVER_PICKUP_VALIDATE_RADIUS then
			return
		end

		local currentCubes = (player:GetAttribute("Cubes") :: number?) or 0
		if currentCubes >= Config.MAX_CUBES then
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
		if lastThrowTime[player] and now - lastThrowTime[player] < Config.THROW_COOLDOWN * 0.75 then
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
		if assistHopper == true and hopper and (root.Position - hopper.Position).Magnitude <= Config.AUTO_AIM_COMPACTOR_DISTANCE then
			if onFeedCompactor and onFeedCompactor(player) then
				player:SetAttribute("Scrap", currentScrap - 1)
				local startPos = head.Position + head.CFrame.LookVector * 1.5
				local visual = Instance.new("Part")
				visual.Name = "ThrownVisual"
				visual.Size = Vector3.new(1.0, 0.7, 1.0)
				visual.Material = Enum.Material.CorrodedMetal
				visual.Color = Color3.fromRGB(138, 86, 52)
				visual.Anchored = true
				visual.CanCollide = false
				visual.CanQuery = false
				visual.CanTouch = false
				visual.CFrame = CFrame.new(startPos)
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
