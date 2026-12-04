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

local TRASH_SPAWN_BATCH = 450

type PieceRecord = {
	Mound: Model,
	OrigCFrame: CFrame,
	OrigSize: Vector3,
	OrigTransparency: number,
	OrigCanCollide: boolean,
	OrigCanQuery: boolean,
	RespawnToken: number,
}

type MoundStat = {
	TotalPieces: number,
	BrokenPieces: number,
	IsYardMound: boolean,
}

local pieceRecords: { [BasePart]: PieceRecord } = {}
local moundStats: { [Model]: MoundStat } = {}

local function getActualBounds(model: Model): (number, number)
	local minY = math.huge
	local maxY = -math.huge
	for _, desc in model:GetDescendants() do
		if desc:IsA("BasePart") then
			local halfY = desc.Size.Y * 0.5
			minY = math.min(minY, desc.Position.Y - halfY)
			maxY = math.max(maxY, desc.Position.Y + halfY)
		end
	end
	if minY == math.huge then
		return 0, 0
	end
	return minY, maxY
end

local function sampleGroundY(x: number, z: number): number
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Include
	local targets: { Instance } = { workspace.Terrain }
	local baseplate = workspace:FindFirstChild("Baseplate")
	if baseplate then
		table.insert(targets, baseplate)
	end
	rp.FilterDescendantsInstances = targets
	local hit = workspace:Raycast(Vector3.new(x, 80, z), Vector3.new(0, -180, 0), rp)
	return if hit then hit.Position.Y else 0
end

local function isPlayerNearPiece(rec: PieceRecord): boolean
	local pos = rec.OrigCFrame.Position
	local horizRadius = math.max(rec.OrigSize.X, rec.OrigSize.Z) * 0.55 + 3.0
	local vertHalf = rec.OrigSize.Y * 0.55 + 4.0

	for _, player in Players:GetPlayers() do
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			local dx = root.Position.X - pos.X
			local dz = root.Position.Z - pos.Z
			local dy = math.abs(root.Position.Y - pos.Y)
			if (dx * dx + dz * dz) <= (horizRadius * horizRadius) and dy <= vertHalf then
				return true
			end
		end
	end
	return false
end

local function restorePiece(piece: BasePart)
	local rec = pieceRecords[piece]
	if not rec or not piece.Parent then
		return
	end
	piece.Size = rec.OrigSize
	piece.CFrame = rec.OrigCFrame
	piece.Transparency = rec.OrigTransparency
	piece.CanCollide = rec.OrigCanCollide
	piece.CanQuery = rec.OrigCanQuery
	piece:SetAttribute("Broken", false)

	local maxHP = (piece:GetAttribute("MaxHP") :: number?) or 2
	piece:SetAttribute("HP", maxHP)
	CollectionService:AddTag(piece, "PunchableTrash")

	local stat = moundStats[rec.Mound]
	if stat then
		stat.BrokenPieces = math.max(0, stat.BrokenPieces - 1)
	end
end

local function schedulePieceRespawn(piece: BasePart, delaySeconds: number)
	local rec = pieceRecords[piece]
	if not rec then
		return
	end
	rec.RespawnToken += 1
	local token = rec.RespawnToken

	local function attemptRestore()
		local current = pieceRecords[piece]
		if not current or current.RespawnToken ~= token or not piece.Parent then
			return
		end
		if not piece:GetAttribute("Broken") then
			return
		end
		if isPlayerNearPiece(current) then
			task.delay(3, attemptRestore)
			return
		end
		restorePiece(piece)
	end

	task.delay(delaySeconds, attemptRestore)
end

local function accelerateMoundRespawn(mound: Model)
	local idx = 0
	for piece, rec in pieceRecords do
		if rec.Mound == mound and piece.Parent and piece:GetAttribute("Broken") then
			idx += 1
			schedulePieceRespawn(piece, 1.5 + idx * 0.08)
		end
	end
end

local function breakPiece(piece: BasePart)
	local rec = pieceRecords[piece]
	if not rec then
		return
	end
	if piece:GetAttribute("Broken") then
		return
	end

	CollectionService:RemoveTag(piece, "PunchableTrash")
	piece:SetAttribute("Broken", true)
	piece.Transparency = 1
	piece.CanCollide = false
	piece.CanQuery = false

	local stat = moundStats[rec.Mound]
	if stat then
		stat.BrokenPieces += 1
		if stat.IsYardMound and stat.TotalPieces > 0 then
			local ratio = stat.BrokenPieces / stat.TotalPieces
			if ratio >= Config.YARD_PILE_RESPAWN_THRESHOLD then
				accelerateMoundRespawn(rec.Mound)
				return
			end
		end
	end

	schedulePieceRespawn(piece, Config.PILE_PIECE_RESPAWN_DELAY + math.random(0, 8))
end

local function registerMound(mound: Model, isYardMound: boolean): number
	local total = 0
	for _, desc in mound:GetDescendants() do
		if desc:IsA("BasePart") and desc.Transparency < 0.99 then
			local spec = TrashTypes.GetPieceSpec(desc.Name)
			desc.Anchored = true
			desc.CanCollide = true
			desc.CanQuery = true

			desc:SetAttribute("TrashType", spec.TrashTypeId)
			desc:SetAttribute("DisplayName", spec.DisplayName)
			desc:SetAttribute("HP", spec.MaxHP)
			desc:SetAttribute("MaxHP", spec.MaxHP)
			desc:SetAttribute("ScrapDropMin", spec.ScrapDropMin)
			desc:SetAttribute("ScrapDropMax", spec.ScrapDropMax)
			desc:SetAttribute("Broken", false)

			pieceRecords[desc] = {
				Mound = mound,
				OrigCFrame = desc.CFrame,
				OrigSize = desc.Size,
				OrigTransparency = desc.Transparency,
				OrigCanCollide = true,
				OrigCanQuery = true,
				RespawnToken = 0,
			}
			CollectionService:AddTag(desc, "PunchableTrash")
			total += 1
		end
	end

	moundStats[mound] = {
		TotalPieces = total,
		BrokenPieces = 0,
		IsYardMound = isYardMound,
	}
	return total
end

local function hideLegacySpawnPads()
	local spawnsFolder = workspace:FindFirstChild("TrashSpawns")
	if not spawnsFolder then
		return
	end
	for _, child in spawnsFolder:GetChildren() do
		if child:IsA("BasePart") then
			child.Transparency = 1
			child.CanCollide = false
			child.CanQuery = false
			child.CanTouch = false
		end
	end
end

local function spawnYardMounds(pilesFolder: Instance)
	local candidates: { Model } = {}
	local fallback: { Model } = {}
	for _, child in pilesFolder:GetChildren() do
		if child:IsA("Model") then
			local n = #child:GetChildren()
			table.insert(fallback, child)
			if n >= 40 and n <= 90 then
				table.insert(candidates, child)
			end
		end
	end

	local pool = if #candidates > 0 then candidates else fallback
	if #pool == 0 then
		return
	end

	local yardSpots = {
		Vector3.new(-15, 0, -24),
		Vector3.new(-24, 0, -4),
		Vector3.new(-20, 0, 18),
	}

	local count = math.min(Config.YARD_PILE_COUNT, #yardSpots)
	for i = 1, count do
		local template = pool[((i - 1) % #pool) + 1]
		local mound = template:Clone()
		mound.Name = string.format("YardScrapMound_%d", i)

		local spot = yardSpots[i]
		local yaw = math.rad((i * 117) % 360)
		local origPivot = mound:GetPivot()
		local origMinY, _ = getActualBounds(mound)
		local pivotAboveBottom = origPivot.Position.Y - origMinY
		local groundY = sampleGroundY(spot.X, spot.Z)

		mound:PivotTo(CFrame.new(spot.X, groundY - 0.3 + pivotAboveBottom, spot.Z) * CFrame.Angles(0, yaw, 0))
		mound.Parent = trashFolder
		registerMound(mound, true)
	end
end

local function isHitNearPart(part: BasePart, hitPos: Vector3): boolean
	local localHit = part.CFrame:PointToObjectSpace(hitPos)
	local half = part.Size * 0.5 + Vector3.new(4.0, 4.0, 4.0)
	return math.abs(localHit.X) <= half.X
		and math.abs(localHit.Y) <= half.Y
		and math.abs(localHit.Z) <= half.Z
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

	hideLegacySpawnPads()

	local wasteland = workspace:FindFirstChild("Wasteland")
	local lowPolyField = wasteland and wasteland:FindFirstChild("LowPolyField")
	local pilesFolder = lowPolyField and lowPolyField:FindFirstChild("Piles")

	if pilesFolder then
		-- Spawn yard mounds from clean templates BEFORE initializing wasteland piles
		spawnYardMounds(pilesFolder)

		local processed = 0
		for _, child in pilesFolder:GetChildren() do
			if child:IsA("Model") then
				processed += registerMound(child, false)
				if processed >= TRASH_SPAWN_BATCH then
					processed = 0
					task.wait()
				end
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
			targetInstance.AssemblyAngularVelocity = root.CFrame.RightVector * 9 + Vector3.new(0, math.random(-5, 5), 0)
			damagedRemote:FireAllClients(targetInstance, 1, 1, targetInstance.Position, "TrashCube", pushDir)
			return
		end

		if targetInstance:IsA("BasePart") and CollectionService:HasTag(targetInstance, "PunchableTrash") then
			if not targetInstance.Parent or targetInstance:GetAttribute("Broken") then
				return
			end

			local validHit = false
			local fxPos = targetInstance.Position
			if typeof(hitPos) == "Vector3" then
				if (root.Position - hitPos).Magnitude <= Config.PUNCH_RANGE + 5.5 and isHitNearPart(targetInstance, hitPos) then
					validHit = true
					fxPos = hitPos
				end
			elseif (root.Position - targetInstance.Position).Magnitude <= Config.PUNCH_RANGE + 8 then
				validHit = true
			end
			if not validHit then
				return
			end

			local hp = (targetInstance:GetAttribute("HP") :: number?) or 0
			local maxHP = (targetInstance:GetAttribute("MaxHP") :: number?) or 1
			if hp <= 0 then
				return
			end

			local newHP = math.max(0, hp - Config.PUNCH_DAMAGE)
			targetInstance:SetAttribute("HP", newHP)

			local typeId = targetInstance:GetAttribute("TrashType")
			local punchVec = fxPos - root.Position
			local flatDir = Vector3.new(punchVec.X, 0, punchVec.Z)
			local punchDir = if flatDir.Magnitude > 0.01 then flatDir.Unit else root.CFrame.LookVector
			damagedRemote:FireAllClients(targetInstance, newHP, maxHP, fxPos, typeId, punchDir)

			if newHP <= 0 then
				local minDrop = (targetInstance:GetAttribute("ScrapDropMin") :: number?) or 1
				local maxDrop = (targetInstance:GetAttribute("ScrapDropMax") :: number?) or minDrop
				local dropCount = math.random(minDrop, math.max(minDrop, maxDrop))

				local toPlayer = root.Position - fxPos
				local flatBack = Vector3.new(toPlayer.X, 0, toPlayer.Z)
				local outDir = if flatBack.Magnitude > 0.05 then flatBack.Unit else -root.CFrame.LookVector
				local dropOrigin = fxPos + outDir * 1.5 + Vector3.new(0, 0.75, 0)

				breakPiece(targetInstance)
				ScrapService.SpawnBurst(dropOrigin, dropCount)
			end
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
			local dropCount = if typeof(def) == "table"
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
