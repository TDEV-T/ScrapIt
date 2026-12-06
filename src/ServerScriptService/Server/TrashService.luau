--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local TrashTypes = require(Shared:WaitForChild("TrashTypes"))
local UpgradeConfig = require(Shared:WaitForChild("UpgradeConfig"))

local ScrapService = require(script.Parent:WaitForChild("ScrapService"))

local TrashService = {}


type PieceRecord = {
	Part: BasePart,
	Layer: number,
	GroundY: number,
	HalfXZ: number,
	HalfY: number,
	CurrentCF: CFrame,
	Broken: boolean,
	FallEpoch: number,
	ActiveTween: Tween?,
}

local PIECE_TIERS = {
	Tier1 = {
		"LP_Can",
		"LP_GearSmall",
		"LP_Bracket",
		"LP_Foil1",
		"LP_Foil2",
		"LP_Spring",
		"LP_WireMesh",
		"LP_Fan",
	},
	Tier2 = {
		"LP_Crate",
		"LP_Drum",
		"LP_DrumBlue",
		"LP_DrumRust",
		"LP_Radio",
		"LP_TV",
		"LP_CRT",
		"LP_Gear",
		"LP_Tire",
		"LP_Wheel",
		"LP_WheelCrushed",
		"LP_Pipe",
		"LP_PipeElbow",
		"LP_PipeTee",
		"LP_Exhaust",
		"LP_DoorRed",
		"LP_DoorGreen",
		"LP_Corrugated",
		"LP_Sheet",
		"LP_SheetOrange",
		"LP_SheetCrumpled",
		"LP_OilPan",
		"LP_Axle",
		"LP_Rebar",
	},
	Tier3 = {
		"LP_ScrapCube",
		"LP_ScrapCubeRust",
		"LP_Engine",
		"LP_EngineBlock",
		"LP_BeamBent",
		"LP_BeamTwisted",
	},
	Car = {
		"LP_CarBlue",
		"LP_CarRust",
		"LP_CarYellow",
	},
	Container = {
		"LP_ContainerBlue",
		"LP_ContainerRed",
		"LP_ContainerRust",
	},
}

local EXCLUDED_ASSETS: { [string]: boolean } = {
	LP_Crane = true,
	LP_Watchtower = true,
	LP_PowerDock = true,
	LP_TrashCube = true,
}

local trashFolder: Folder
local yardModel: Model? = nil
local studioTemplateModel: Model? = nil

local piecesList: { PieceRecord } = {}
local pieceMap: { [BasePart]: PieceRecord } = {}
local lastPunchTime: { [Player]: number } = {}

local totalYardPieces = 0
local brokenYardPieces = 0
local collapseScheduled = false
local genToken = 0

local prototypesByName: { [string]: BasePart }? = nil
local onProgressCallback: ((remaining: number, total: number, breaker: Player?) -> ())? = nil

function TrashService.SetProgressHandler(handler: (remaining: number, total: number, breaker: Player?) -> ())
	onProgressCallback = handler
end

function TrashService.GetCounts(): (number, number)
	local remaining = math.max(0, totalYardPieces - brokenYardPieces)
	return remaining, totalYardPieces
end

local function isClearingOrStationXZ(x: number, z: number): boolean
	-- PowerDock + Spawn (34 wide, centered at (0, -52))
	if x >= -19 and x <= 19 and z >= -71 and z <= -33 then
		return true
	end
	-- ExtractionZone (11x11 centered at (-27, -51))
	if x >= -34 and x <= -20 and z >= -58 and z <= -44 then
		return true
	end
	-- Central work clearing + Compactor + CubeDeliveryStation
	if x >= -13 and x <= 32 and z >= -41 and z <= 18 then
		return true
	end
	-- East side around Compactor
	if x >= 18 and x <= 34 and z >= -14 and z <= 22 then
		return true
	end
	-- YardDecor signs
	if (x - 21.2) ^ 2 + (z + 21.8) ^ 2 <= 9 then
		return true
	end
	if (x + 25.0) ^ 2 + (z + 34.0) ^ 2 <= 9 then
		return true
	end
	if (x + 8.0) ^ 2 + (z - 9.3) ^ 2 <= 9 then
		return true
	end
	return false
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
	local hit = workspace:Raycast(Vector3.new(x, 60, z), Vector3.new(0, -140, 0), rp)
	return if hit then hit.Position.Y else 0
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

local function loadPrototypes(): { [string]: BasePart }
	if prototypesByName then
		return prototypesByName
	end

	local map: { [string]: BasePart } = {}

	local function ingest(container: Instance?)
		if not container then
			return
		end
		for _, desc in container:GetDescendants() do
			if desc:IsA("BasePart") and desc.Transparency < 0.99 then
				if desc.Name:sub(1, 3) == "LP_" and not EXCLUDED_ASSETS[desc.Name] and not map[desc.Name] then
					local copy = desc:Clone()
					copy:ClearAllChildren()
					map[desc.Name] = copy
				end
			end
		end
	end

	local assets = ServerStorage:FindFirstChild("Assets")
	if assets then
		ingest(assets:FindFirstChild("LowPoly"))
		ingest(assets:FindFirstChild("LowPoly_v1"))
	end

	local wasteland = workspace:FindFirstChild("Wasteland")
	local lowPolyField = wasteland and wasteland:FindFirstChild("LowPolyField")
	ingest(lowPolyField and lowPolyField:FindFirstChild("Piles"))

	prototypesByName = map
	return map
end

local function computePieceScale(rng: Random, name: string, baseSize: Vector3): number
	if name:sub(1, 12) == "LP_Container" then
		return rng:NextNumber(0.36, 0.46)
	elseif name:sub(1, 6) == "LP_Car" then
		return rng:NextNumber(0.45, 0.56)
	end

	local maxDim = math.max(baseSize.X, baseSize.Y, baseSize.Z)
	if maxDim < 2.2 then
		local baseScale = math.clamp(3.6 / math.max(0.5, maxDim), 1.5, 2.8)
		return baseScale * rng:NextNumber(0.95, 1.2)
	elseif maxDim > 6.5 then
		return rng:NextNumber(0.85, 1.1)
	end
	return rng:NextNumber(1.25, 1.68)
end

local function pickTierKeyForHeight(rng: Random, layer: number, maxLayers: number): string
	local r = rng:NextNumber()
	if layer >= maxLayers then
		if r < 0.1 then
			return "Container"
		elseif r < 0.17 then
			return "Car"
		elseif r < 0.75 then
			return "Tier3"
		end
		return "Tier2"
	elseif layer >= 3 then
		if r < 0.04 then
			return "Car"
		elseif r < 0.45 then
			return "Tier3"
		elseif r < 0.85 then
			return "Tier2"
		end
		return "Tier1"
	end
	return if r < 0.35 then "Tier1" else if r < 0.85 then "Tier2" else "Tier3"
end

local function pickPrototype(rng: Random, tierKey: string, protos: { [string]: BasePart }): BasePart?
	local group = (PIECE_TIERS :: { [string]: { string } })[tierKey] or PIECE_TIERS.Tier1
	local candidates: { BasePart } = {}
	for _, name in group do
		local p = protos[name]
		if p then
			table.insert(candidates, p)
		end
	end
	if #candidates > 0 then
		return candidates[rng:NextInteger(1, #candidates)]
	end
	for _, p in protos do
		table.insert(candidates, p)
	end
	return if #candidates > 0 then candidates[rng:NextInteger(1, #candidates)] else nil
end

local function highlightRemainingPieces()
	local remaining = math.max(0, totalYardPieces - brokenYardPieces)
	if remaining <= 0 or remaining > Config.MATCH_AUTO_HIGHLIGHT_REMAINING then
		return
	end
	for _, rec in piecesList do
		if not rec.Broken and rec.Part.Parent and not rec.Part:FindFirstChild("RemainingBeacon") then
			local hl = Instance.new("Highlight")
			hl.Name = "RemainingBeacon"
			hl.FillColor = Color3.fromRGB(255, 212, 82)
			hl.FillTransparency = 0.55
			hl.OutlineColor = Color3.fromRGB(255, 240, 140)
			hl.OutlineTransparency = 0
			hl.Parent = rec.Part
		end
	end
end

local function runCollapsePass(expectedGen: number)
	collapseScheduled = false
	if genToken ~= expectedGen or not yardModel then
		return
	end

	local unbroken: { PieceRecord } = {}
	for _, rec in piecesList do
		if not rec.Broken and rec.Part.Parent then
			table.insert(unbroken, rec)
		end
	end
	table.sort(unbroken, function(a, b)
		return a.CurrentCF.Position.Y < b.CurrentCF.Position.Y
	end)

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { yardModel :: Instance, workspace.Terrain }

	for _, rec in unbroken do
		local part = rec.Part
		local shown = part.CFrame
		part.CFrame = rec.CurrentCF
		-- shrunk box so side-by-side contact does not count as support
		local hit = workspace:Blockcast(rec.CurrentCF, part.Size * 0.6, Vector3.new(0, -60, 0), params)
		local gap = if hit then hit.Distance - math.min(part.Size.X, part.Size.Y, part.Size.Z) * 0.2 else 0
		if gap <= 0.6 then
			part.CFrame = shown
			continue
		end

		local nextCF = rec.CurrentCF - Vector3.new(0, gap, 0)
		rec.CurrentCF = nextCF
		rec.FallEpoch += 1
		part.CFrame = shown
		part:SetAttribute("FallEpoch", rec.FallEpoch)
		if rec.ActiveTween then
			rec.ActiveTween:Cancel()
		end
		local dur = math.clamp(
			math.sqrt(2 * gap / 48),
			Config.COLLAPSE_GRAVITY_DURATION_MIN,
			Config.COLLAPSE_GRAVITY_DURATION_MAX
		)
		local tw = TweenService:Create(part, TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { CFrame = nextCF })
		rec.ActiveTween = tw
		tw:Play()
	end
end

local function scheduleCollapse()
	if collapseScheduled then
		return
	end
	collapseScheduled = true
	local gen = genToken
	task.delay(0.05, function()
		runCollapsePass(gen)
	end)
end

local function breakPiece(piece: BasePart, breaker: Player?)
	local rec = pieceMap[piece]
	if not rec or rec.Broken then
		return
	end

	rec.Broken = true
	if rec.ActiveTween then
		rec.ActiveTween:Cancel()
		rec.ActiveTween = nil
	end

	CollectionService:RemoveTag(piece, "PunchableTrash")
	piece:SetAttribute("Broken", true)
	piece.Transparency = 1
	piece.CanCollide = false
	piece.CanQuery = false
	local beacon = piece:FindFirstChild("RemainingBeacon")
	if beacon then
		beacon:Destroy()
	end

	brokenYardPieces += 1
	highlightRemainingPieces()
	scheduleCollapse()

	if onProgressCallback then
		local remaining = math.max(0, totalYardPieces - brokenYardPieces)
		onProgressCallback(remaining, totalYardPieces, breaker)
	end
end

local function isHitNearPart(part: BasePart, hitPos: Vector3): boolean
	local localHit = part.CFrame:PointToObjectSpace(hitPos)
	local half = part.Size * 0.5 + Vector3.new(4.2, 4.2, 4.2)
	return math.abs(localHit.X) <= half.X
		and math.abs(localHit.Y) <= half.Y
		and math.abs(localHit.Z) <= half.Z
end

local function damagePiece(piece: BasePart, damage: number, sourcePos: Vector3, breaker: Player?): boolean
	local rec = pieceMap[piece]
	if not rec or rec.Broken or not piece.Parent then
		return false
	end
	local hp = (piece:GetAttribute("HP") :: number?) or 0
	local maxHP = (piece:GetAttribute("MaxHP") :: number?) or 1
	if hp <= 0 then
		return false
	end

	local newHP = math.max(0, hp - damage)
	piece:SetAttribute("HP", newHP)

	local fxPos = piece.Position
	local typeId = piece:GetAttribute("TrashType")
	local flat = Vector3.new(fxPos.X - sourcePos.X, 0, fxPos.Z - sourcePos.Z)
	local punchDir = if flat.Magnitude > 0.01 then flat.Unit else Vector3.new(0, 0, -1)
	Remotes.Get("TrashDamaged"):FireAllClients(piece, newHP, maxHP, fxPos, typeId, punchDir)

	if newHP <= 0 then
		local minDrop = (piece:GetAttribute("ScrapDropMin") :: number?) or 1
		local maxDrop = (piece:GetAttribute("ScrapDropMax") :: number?) or minDrop
		local dropCount = math.random(minDrop, math.max(minDrop, maxDrop))
		local outDir = -punchDir
		local dropOrigin = fxPos + outDir * 1.4 + Vector3.new(0, 0.75, 0)
		breakPiece(piece, breaker)
		ScrapService.SpawnBurst(dropOrigin, math.min(dropCount, 10))
	end
	return true
end

function TrashService.ClearYard()
	genToken += 1
	collapseScheduled = false
	for _, rec in piecesList do
		if rec.ActiveTween then
			rec.ActiveTween:Cancel()
			rec.ActiveTween = nil
		end
	end
	table.clear(piecesList)
	table.clear(pieceMap)
	totalYardPieces = 0
	brokenYardPieces = 0

	if yardModel then
		yardModel:Destroy()
		yardModel = nil
	end
end

local function registerStudioModel(model: Model): number
	local placed: { PieceRecord } = {}
	for _, desc in model:GetDescendants() do
		if desc:IsA("BasePart") and desc.Transparency < 0.99 then
			local pSpec = TrashTypes.GetPieceSpec(desc.Name)
			local halfXZ = math.max(desc.Size.X, desc.Size.Z) * 0.45
			local halfY = desc.Size.Y * 0.5
			local gy = sampleGroundY(desc.Position.X, desc.Position.Z)
			local layerAttr = desc:GetAttribute("Layer")
			local layer = if typeof(layerAttr) == "number" then layerAttr else 1

			desc.Anchored = true
			desc.CanCollide = true
			desc.CanQuery = true
			desc:SetAttribute("TrashType", pSpec.TrashTypeId)
			desc:SetAttribute("DisplayName", pSpec.DisplayName)
			desc:SetAttribute("HP", pSpec.MaxHP)
			desc:SetAttribute("MaxHP", pSpec.MaxHP)
			desc:SetAttribute("ScrapDropMin", pSpec.ScrapDropMin)
			desc:SetAttribute("ScrapDropMax", pSpec.ScrapDropMax)
			desc:SetAttribute("Broken", false)
			desc:SetAttribute("FallEpoch", 0)

			CollectionService:AddTag(desc, "PunchableTrash")

			local rec: PieceRecord = {
				Part = desc,
				Layer = layer,
				GroundY = gy,
				HalfXZ = halfXZ,
				HalfY = halfY,
				CurrentCF = desc.CFrame,
				Broken = false,
				FallEpoch = 0,
				ActiveTween = nil,
			}
			table.insert(placed, rec)
			pieceMap[desc] = rec
		end
	end

	piecesList = placed
	totalYardPieces = #placed
	brokenYardPieces = 0
	return totalYardPieces
end

-- heap centres around the working area (kept off the pad, machines and signs)
local HEAP_CENTRES = {
	Vector2.new(-32, -26),
	Vector2.new(-32, 10),
	Vector2.new(-13, 38),
	Vector2.new(22, 38),
	Vector2.new(48, 8),
	Vector2.new(44, -30),
	Vector2.new(-38, -66),
}
local PIECES_PER_HEAP = 52 -- shortcut: 364 simulated parts; lower this if phones stutter while heaps settle
local PIECES_PER_DROP = 4
local DROP_INTERVAL = 0.6

function TrashService.SpawnFullYardMountains(): number
	TrashService.ClearYard()

	-- Prefer the Studio-built JunkYardMountains template when present in Edit mode
	if studioTemplateModel then
		local clone = studioTemplateModel:Clone()
		clone.Parent = trashFolder
		yardModel = clone
		return registerStudioModel(clone)
	end

	local protos = loadPrototypes()
	if next(protos) == nil then
		warn("[TrashService] No LP_* prototypes found!")
		return 0
	end

	local token = genToken
	local model = Instance.new("Model")
	model.Name = "JunkYardMountains"
	model.Parent = trashFolder
	yardModel = model

	local rng = Random.new(os.clock() * 1000)
	local friction = PhysicalProperties.new(4, 1, 0, 1, 1) -- heavy, grippy, no bounce: heaps stay heaped
	local drops = math.ceil(PIECES_PER_HEAP / PIECES_PER_DROP)
	local previous: { BasePart } = {}

	local function freeze(parts: { BasePart })
		for _, piece in parts do
			if piece.Parent then
				piece.Anchored = true
			end
		end
	end

	for drop = 1, drops do
		local batch: { BasePart } = {}
		for _, centre in HEAP_CENTRES do
			local top = sampleGroundY(centre.X, centre.Y)
			local lookDown = RaycastParams.new()
			lookDown.FilterType = Enum.RaycastFilterType.Include
			lookDown.FilterDescendantsInstances = { model }
			local hit = workspace:Raycast(Vector3.new(centre.X, 80, centre.Y), Vector3.new(0, -90, 0), lookDown)
			if hit then
				top = math.max(top, hit.Position.Y)
			end

			for n = 1, PIECES_PER_DROP do
				-- heavy tiers first (bottom of the heap), small scrap last (on top)
				local layer = math.max(1, 4 - math.floor(drop * 4 / drops))
				local tierKey = pickTierKeyForHeight(rng, layer, 3)
				local proto = pickPrototype(rng, tierKey, protos)
				if not proto then
					continue
				end
				local piece = proto:Clone()
				piece.Size = proto.Size * computePieceScale(rng, proto.Name, proto.Size)
				local spread = 3.2 * (1 - drop / drops) + 0.6
				local height = top + 2 + n * math.max(piece.Size.Y, 2.5)
				piece.CFrame = CFrame.new(centre.X + rng:NextNumber(-spread, spread), height, centre.Y + rng:NextNumber(-spread, spread))
					* CFrame.Angles(rng:NextNumber(-0.5, 0.5), rng:NextNumber(0, math.pi * 2), rng:NextNumber(-0.5, 0.5))
				piece.CustomPhysicalProperties = friction
				piece.CanCollide = true
				piece.CanQuery = true
				piece.Anchored = false
				piece.Parent = model
				piece:SetNetworkOwner(nil)
				table.insert(batch, piece)
			end
		end

		task.wait(DROP_INTERVAL)
		if genToken ~= token then
			return 0
		end
		-- freezing the batch before last gives the next ones a stable base
		freeze(previous)
		previous = batch
	end

	task.wait(1.5)
	if genToken ~= token then
		return 0
	end
	freeze(previous)

	local placed: { PieceRecord } = {}
	for _, piece in model:GetChildren() do
		if not piece:IsA("BasePart") then
			continue
		end
		piece.Anchored = true
		local pSpec = TrashTypes.GetPieceSpec(piece.Name)
		piece:SetAttribute("TrashType", pSpec.TrashTypeId)
		piece:SetAttribute("DisplayName", pSpec.DisplayName)
		piece:SetAttribute("HP", pSpec.MaxHP)
		piece:SetAttribute("MaxHP", pSpec.MaxHP)
		piece:SetAttribute("ScrapDropMin", pSpec.ScrapDropMin)
		piece:SetAttribute("ScrapDropMax", pSpec.ScrapDropMax)
		piece:SetAttribute("Broken", false)
		piece:SetAttribute("FallEpoch", 0)
		piece:SetAttribute("Layer", 1)
		CollectionService:AddTag(piece, "PunchableTrash")

		local rec: PieceRecord = {
			Part = piece,
			Layer = 1,
			GroundY = sampleGroundY(piece.Position.X, piece.Position.Z),
			HalfXZ = math.max(piece.Size.X, piece.Size.Z) * 0.45,
			HalfY = piece.Size.Y * 0.5,
			CurrentCF = piece.CFrame,
			Broken = false,
			FallEpoch = 0,
			ActiveTween = nil,
		}
		table.insert(placed, rec)
		pieceMap[piece] = rec
	end

	piecesList = placed
	totalYardPieces = #placed
	brokenYardPieces = 0

	return totalYardPieces
end

function TrashService.FindNearestPiece(pos: Vector3, maxRadius: number): BasePart?
	local best: BasePart? = nil
	local bestDist = maxRadius
	for _, rec in piecesList do
		if not rec.Broken and rec.Part.Parent then
			local hp = (rec.Part:GetAttribute("HP") :: number?) or 0
			if hp > 0 then
				local d = (rec.Part.Position - pos).Magnitude
				if d < bestDist then
					bestDist = d
					best = rec.Part
				end
			end
		end
	end
	return best
end

function TrashService.DamagePieceFromBot(piece: BasePart, damage: number, sourcePos: Vector3): boolean
	return damagePiece(piece, damage, sourcePos, nil)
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

	local oldRim = trashFolder:FindFirstChild("JunkPitRim")
	if oldRim then
		oldRim:Destroy()
	end

	-- Snapshot Studio-built JunkYardMountains if present before MatchService clears/rebuilds
	local prebuilt = trashFolder:FindFirstChild("JunkYardMountains")
	if prebuilt and prebuilt:IsA("Model") and #prebuilt:GetDescendants() > 0 then
		studioTemplateModel = prebuilt:Clone()
		prebuilt:Destroy()
	end

	hideLegacySpawnPads()

	local punchRemote = Remotes.Get("PunchHit")
	local damagedRemote = Remotes.Get("TrashDamaged")

	punchRemote.OnServerEvent:Connect(function(player: Player, targetInstance: unknown, hitPos: unknown)
		if typeof(targetInstance) ~= "Instance" then
			return
		end

		local stats = UpgradeConfig.GetPlayerStats(player)
		local now = os.clock()
		if lastPunchTime[player] and now - lastPunchTime[player] < stats.PunchCooldown * 0.72 then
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
			local pushDir = targetInstance.Position - root.Position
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
			local rec = pieceMap[targetInstance]
			if not rec or rec.Broken or not targetInstance.Parent then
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

			local damage = stats.PunchDamage
			damagePiece(targetInstance, damage, root.Position, player)

			if stats.PunchCleaveCount > 0 then
				local neighbors: { { rec: PieceRecord, distSq: number } } = {}
				local maxDistSq = stats.PunchCleaveRadius * stats.PunchCleaveRadius
				for _, cand in piecesList do
					if not cand.Broken and cand.Part ~= targetInstance and cand.Part.Parent then
						local delta = cand.Part.Position - fxPos
						local d2 = delta.X * delta.X + delta.Y * delta.Y + delta.Z * delta.Z
						if d2 <= maxDistSq then
							table.insert(neighbors, { rec = cand, distSq = d2 })
						end
					end
				end
				table.sort(neighbors, function(a, b)
					return a.distSq < b.distSq
				end)

				local splashDmg = math.max(1, math.floor(damage * 0.75))
				local cleaveLimit = math.min(stats.PunchCleaveCount, #neighbors)
				for idx = 1, cleaveLimit do
					damagePiece(neighbors[idx].rec.Part, splashDmg, root.Position, player)
				end
			end
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		lastPunchTime[player] = nil
	end)
end

return TrashService
