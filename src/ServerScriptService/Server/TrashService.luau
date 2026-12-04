--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local TrashTypes = require(Shared:WaitForChild("TrashTypes"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local ScrapService = require(script.Parent:WaitForChild("ScrapService"))

local TrashService = {}

local trashFolder: Folder
local lastPunchTime: { [Player]: number } = {}

local TRASH_TYPE_KEYS = { "CardboardBox", "RustyBarrel", "ScrapHeap" }

local function buildTrashModel(def: TrashTypes.TrashDef, spawnCFrame: CFrame): Model
	local model = Instance.new("Model")
	model.Name = def.Id

	local main = Instance.new("Part")
	main.Name = "Core"
	main.Size = def.Size
	main.Material = def.Material
	main.Color = def.Color
	main.Anchored = true
	main.CanCollide = true
	main.CFrame = spawnCFrame * CFrame.new(0, def.Size.Y * 0.5, 0)
	main.Parent = model

	if def.Id == "CardboardBox" then
		local tape = Instance.new("Part")
		tape.Name = "Tape"
		tape.Size = Vector3.new(def.Size.X + 0.08, 0.35, 0.52)
		tape.Material = Enum.Material.Fabric
		tape.Color = def.AccentColor
		tape.Anchored = true
		tape.CanCollide = false
		tape.CanQuery = false
		tape.CFrame = main.CFrame * CFrame.new(0, def.Size.Y * 0.45, 0) * CFrame.Angles(0, 0.06, 0)
		tape.Parent = model

		local stain = Instance.new("Part")
		stain.Name = "GrimePatch"
		stain.Size = Vector3.new(def.Size.X * 0.65, def.Size.Y * 0.45, def.Size.Z + 0.06)
		stain.Material = Enum.Material.Slate
		stain.Color = def.GrimeColor
		stain.Transparency = 0.25
		stain.Anchored = true
		stain.CanCollide = false
		stain.CanQuery = false
		stain.CFrame = main.CFrame * CFrame.new(-0.35, -def.Size.Y * 0.24, 0)
		stain.Parent = model

		local flap = Instance.new("Part")
		flap.Name = "BentFlap"
		flap.Size = Vector3.new(def.Size.X * 0.55, 0.16, def.Size.Z * 0.85)
		flap.Material = Enum.Material.Cardboard
		flap.Color = def.Color
		flap.Anchored = true
		flap.CanCollide = false
		flap.CanQuery = false
		flap.CFrame = main.CFrame * CFrame.new(def.Size.X * 0.28, def.Size.Y * 0.52, 0.1) * CFrame.Angles(0.08, 0.12, -0.35)
		flap.Parent = model
	elseif def.Id == "RustyBarrel" then
		main.Shape = Enum.PartType.Cylinder
		main.Size = Vector3.new(def.Size.Y, def.Size.X, def.Size.Z)
		main.CFrame = spawnCFrame * CFrame.new(0, def.Size.Y * 0.5, 0) * CFrame.Angles(0.05, 0, math.rad(90) + 0.04)

		for _, yOff in { -1.2, 0.0, 1.2 } do
			local rim = Instance.new("Part")
			rim.Name = "Rim"
			rim.Shape = Enum.PartType.Cylinder
			rim.Size = Vector3.new(0.24, def.Size.X + 0.2, def.Size.Z + 0.2)
			rim.Material = Enum.Material.CorrodedMetal
			rim.Color = def.AccentColor
			rim.Anchored = true
			rim.CanCollide = false
			rim.CanQuery = false
			rim.CFrame = main.CFrame * CFrame.new(yOff, 0, 0)
			rim.Parent = model
		end

		local rustBand = Instance.new("Part")
		rustBand.Name = "RustSpot"
		rustBand.Shape = Enum.PartType.Cylinder
		rustBand.Size = Vector3.new(1.1, def.Size.X + 0.06, def.Size.Z + 0.06)
		rustBand.Material = Enum.Material.Slate
		rustBand.Color = def.GrimeColor
		rustBand.Transparency = 0.2
		rustBand.Anchored = true
		rustBand.CanCollide = false
		rustBand.CanQuery = false
		rustBand.CFrame = main.CFrame * CFrame.new(-0.4, 0, 0)
		rustBand.Parent = model
	else
		local topJunk = Instance.new("Part")
		topJunk.Name = "TopJunk"
		topJunk.Size = Vector3.new(def.Size.X * 0.58, def.Size.Y * 0.52, def.Size.Z * 0.58)
		topJunk.Material = Enum.Material.CorrodedMetal
		topJunk.Color = def.AccentColor
		topJunk.Anchored = true
		topJunk.CanCollide = false
		topJunk.CanQuery = false
		topJunk.CFrame = main.CFrame * CFrame.new(0.3, def.Size.Y * 0.52, -0.25) * CFrame.Angles(0.24, 0.65, 0.32)
		topJunk.Parent = model

		local pipe = Instance.new("Part")
		pipe.Name = "OldPipe"
		pipe.Shape = Enum.PartType.Cylinder
		pipe.Size = Vector3.new(4.2, 0.65, 0.65)
		pipe.Material = Enum.Material.CorrodedMetal
		pipe.Color = def.GrimeColor
		pipe.Anchored = true
		pipe.CanCollide = false
		pipe.CanQuery = false
		pipe.CFrame = main.CFrame * CFrame.new(-0.6, def.Size.Y * 0.35, 0.4) * CFrame.Angles(0.35, 0.5, 0.7)
		pipe.Parent = model
	end

	model.PrimaryPart = main
	model:SetAttribute("TrashType", def.Id)
	model:SetAttribute("DisplayName", def.DisplayName)
	model:SetAttribute("HP", def.MaxHP)
	model:SetAttribute("MaxHP", def.MaxHP)
	CollectionService:AddTag(model, "PunchableTrash")

	model.Parent = trashFolder
	return model
end

local function spawnAtPad(pad: BasePart)
	local forcedType = pad:GetAttribute("TrashType")
	local key: string
	if typeof(forcedType) == "string" and TrashTypes[forcedType] then
		key = forcedType
	else
		key = TRASH_TYPE_KEYS[math.random(1, #TRASH_TYPE_KEYS)]
	end

	local def = TrashTypes[key]
	local yaw = math.rad(math.random(0, 359))
	local topCenter = pad.CFrame * CFrame.new(0, pad.Size.Y * 0.5, 0) * CFrame.Angles(0, yaw, 0)
	local model = buildTrashModel(def, topCenter)

	model.Destroying:Connect(function()
		task.delay(Config.TRASH_RESPAWN_DELAY, function()
			if pad.Parent then
				spawnAtPad(pad)
			end
		end)
	end)
end

function TrashService.Init()
	local existing = workspace:FindFirstChild("TrashZone")
	if existing and existing:IsA("Folder") then
		trashFolder = existing
	else
		trashFolder = Instance.new("Folder")
		trashFolder.Name = "TrashZone"
		trashFolder.Parent = workspace
	end

	local spawnsFolder = workspace:FindFirstChild("TrashSpawns")
	if spawnsFolder then
		for _, child in spawnsFolder:GetChildren() do
			if child:IsA("BasePart") then
				spawnAtPad(child)
			end
		end
	end

	local punchRemote = Remotes.Get("PunchHit")
	local damagedRemote = Remotes.Get("TrashDamaged")

	punchRemote.OnServerEvent:Connect(function(player: Player, targetInstance: unknown, hitPos: unknown)
		if typeof(targetInstance) ~= "Instance" then
			return
		end

		local now = os.clock()
		if lastPunchTime[player] and now - lastPunchTime[player] < Config.PUNCH_COOLDOWN * 0.75 then
			return
		end
		lastPunchTime[player] = now

		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not root then
			return
		end

		if CollectionService:HasTag(targetInstance, "TrashCube") and targetInstance:IsA("BasePart") then
			if (root.Position - targetInstance.Position).Magnitude > Config.PUNCH_RANGE + 5 then
				return
			end
			local pushDir = (targetInstance.Position - root.Position)
			pushDir = Vector3.new(pushDir.X, 0, pushDir.Z)
			if pushDir.Magnitude < 0.01 then
				pushDir = root.CFrame.LookVector
			else
				pushDir = pushDir.Unit
			end
			pcall(function()
				targetInstance:SetNetworkOwner(nil)
			end)
			targetInstance.AssemblyLinearVelocity = pushDir * Config.CUBE_PUNCH_IMPULSE + Vector3.new(0, 14, 0)
			damagedRemote:FireAllClients(targetInstance, 1, 1, targetInstance.Position)
			return
		end

		local trashModel: Model? = if targetInstance:IsA("Model")
			then targetInstance
			else targetInstance:FindFirstAncestorWhichIsA("Model")

		if not trashModel or not trashModel.Parent or not CollectionService:HasTag(trashModel, "PunchableTrash") then
			return
		end

		local pivotPos = trashModel:GetPivot().Position
		if (root.Position - pivotPos).Magnitude > Config.PUNCH_RANGE + 6 then
			return
		end

		local hp = (trashModel:GetAttribute("HP") :: number?) or 0
		local maxHP = (trashModel:GetAttribute("MaxHP") :: number?) or 1
		if hp <= 0 then
			return
		end

		local newHP = math.max(0, hp - Config.PUNCH_DAMAGE)
		trashModel:SetAttribute("HP", newHP)

		local fxPos = if typeof(hitPos) == "Vector3" then hitPos else pivotPos
		local typeId = trashModel:GetAttribute("TrashType")
		local punchVec = pivotPos - root.Position
		local flatDir = Vector3.new(punchVec.X, 0, punchVec.Z)
		local punchDir = if flatDir.Magnitude > 0.01 then flatDir.Unit else root.CFrame.LookVector
		damagedRemote:FireAllClients(trashModel, newHP, maxHP, fxPos, typeId, punchDir)

		if newHP <= 0 then
			local def = if typeof(typeId) == "string" then TrashTypes[typeId] else nil
			local dropCount = if def
				then math.random(def.ScrapDropMin, def.ScrapDropMax)
				else 1

			trashModel:Destroy()
			ScrapService.SpawnBurst(pivotPos, dropCount)
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		lastPunchTime[player] = nil
	end)
end

return TrashService
