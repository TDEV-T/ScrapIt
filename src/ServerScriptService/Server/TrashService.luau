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

local MAX_YARD_PIECES = 460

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

type SlopeCell = {
	X: number,
	Z: number,
	MaxLayers: number,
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
	-- PowerDock + Spawn (22x22 centered at (0, -52))
	if x >= -13 and x <= 13 and z >= -65 and z <= -39 then
		return true
	end
	-- ExtractionZone (11x11 centered at (-18, -51))
	if x >= -25 and x <= -11 and z >= -58 and z <= -44 then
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
		return rng:NextNumber(0.55, 0.72)
	elseif name:sub(1, 6) == "LP_Car" then
		return rng:NextNumber(0.64, 0.82)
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
		if r < 0.24 then
			return "Container"
		elseif r < 0.54 then
			return "Car"
		elseif r < 0.85 then
			return "Tier3"
		end
		return "Tier2"
	elseif layer >= 3 then
		if r < 0.14 then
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
	if genToken ~= expectedGen then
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

	for i = 1, #unbroken do
		local rec = unbroken[i]
		local pos = rec.CurrentCF.Position
		local supportY = rec.GroundY

		for j = 1, i - 1 do
			local below = unbroken[j]
			local bPos = below.CurrentCF.Position
			if bPos.Y < pos.Y - 0.25 and math.abs(pos.X - bPos.X) <= 12 and math.abs(pos.Z - bPos.Z) <= 12 then
				local dx = pos.X - bPos.X
				local dz = pos.Z - bPos.Z
				local maxDist = (rec.HalfXZ + below.HalfXZ) * 0.48
				if (dx * dx + dz * dz) <= (maxDist * maxDist) then
					local belowTop = bPos.Y + math.max(below.HalfY * 0.80, 0.85)
					if belowTop > supportY then
						supportY = belowTop
					end
				end
			end
		end

		local targetY = supportY + math.max(rec.HalfY * 0.72, 0.65)
		local dropDist = pos.Y - targetY
		if dropDist > 0.25 then
			local nx = math.clamp(pos.X + (math.random() - 0.5) * 0.65, Config.YARD_MIN_X, Config.YARD_MAX_X)
			local nz = math.clamp(pos.Z + (math.random() - 0.5) * 0.65, Config.YARD_MIN_Z, Config.YARD_MAX_Z)
			if isClearingOrStationXZ(nx, nz) then
				nx = pos.X
				nz = pos.Z
			end

			local tumble = CFrame.Angles(
				math.rad((math.random() - 0.5) * 16),
				math.rad((math.random() - 0.5) * 12),
				math.rad((math.random() - 0.5) * 16)
			)
			local rotOnly = rec.CurrentCF - rec.CurrentCF.Position
			local nextCF = CFrame.new(nx, targetY, nz) * rotOnly * tumble
			rec.CurrentCF = nextCF
			rec.FallEpoch += 1
			rec.Part:SetAttribute("FallEpoch", rec.FallEpoch)

			if rec.ActiveTween then
				rec.ActiveTween:Cancel()
			end
			local dur = math.clamp(
				math.sqrt(2 * dropDist / 48),
				Config.COLLAPSE_GRAVITY_DURATION_MIN,
				Config.COLLAPSE_GRAVITY_DURATION_MAX
			)
			local tw = TweenService:Create(
				rec.Part,
				TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
				{ CFrame = nextCF }
			)
			rec.ActiveTween = tw
			tw:Play()
		end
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

local function computeSlopeLayersAt(x: number, z: number): number
	if isClearingOrStationXZ(x, z) then
		return 0
	end

	local distWest = math.max(0, -13 - x)
	local distSouth = math.max(0, z - 18)
	local distEast = if z < -13 then math.max(0, x - 32) else math.max(0, x - 34)
	local distNW = if z < -40 and x < -25 then math.max(-25 - x, -40 - z) else 0
	local edgeDist = math.max(distWest, distSouth, distEast, distNW)

	if edgeDist <= 0.5 then
		return 0
	end

	local ridgeNoise = (math.noise(x * 0.08, z * 0.08, 42) + 1) * 0.5
	local rawLayers = 1.6 + (edgeDist / 3.0) + ridgeNoise * 2.5
	return math.clamp(math.floor(rawLayers + 0.5), 1, 7)
end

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

	local model = Instance.new("Model")
	model.Name = "JunkYardMountains"
	yardModel = model

	local rng = Random.new(os.clock() * 1000)
	local placed: { PieceRecord } = {}

	local function spawnOnePiece(px: number, pz: number, layer: number, maxLayers: number): PieceRecord?
		if #placed >= MAX_YARD_PIECES then
			return nil
		end
		if isClearingOrStationXZ(px, pz) then
			return nil
		end

		local gy = sampleGroundY(px, pz)
		if gy > 8.0 then
			return nil
		end

		local tierKey = pickTierKeyForHeight(rng, layer, maxLayers)
		local proto = pickPrototype(rng, tierKey, protos)
		if not proto then
			return nil
		end

		local piece = proto:Clone()
		local sc = computePieceScale(rng, proto.Name, proto.Size)
		piece.Size = proto.Size * sc

		local yaw = rng:NextNumber(0, math.pi * 2)
		local tiltDeg = if tierKey == "Car" or tierKey == "Container" then 14 else 26
		local pitch = math.rad(rng:NextNumber(-tiltDeg, tiltDeg))
		local roll = math.rad(rng:NextNumber(-tiltDeg, tiltDeg))

		local halfXZ = math.max(piece.Size.X, piece.Size.Z) * 0.45
		local halfY = piece.Size.Y * 0.5
		local supportY = gy

		if layer > 1 then
			for _, other in placed do
				local oPos = other.CurrentCF.Position
				if math.abs(px - oPos.X) <= 12 and math.abs(pz - oPos.Z) <= 12 then
					local dx = px - oPos.X
					local dz = pz - oPos.Z
					local maxDist = (halfXZ + other.HalfXZ) * 0.52
					if (dx * dx + dz * dz) <= (maxDist * maxDist) then
						local oTop = oPos.Y + math.max(other.HalfY * 0.80, 0.85)
						if oTop > supportY then
							supportY = oTop
						end
					end
				end
			end
			if supportY <= gy + 0.1 then
				piece:Destroy()
				return nil
			end
		end

		local targetY = supportY + math.max(halfY * 0.72, 0.65)
		local targetCF = CFrame.new(px, targetY, pz) * CFrame.Angles(pitch, yaw, roll)
		local startCF = CFrame.new(px, targetY + 26 + layer * 3.5, pz) * CFrame.Angles(pitch, yaw, roll)

		local pSpec = TrashTypes.GetPieceSpec(proto.Name)

		piece.Anchored = true
		piece.CanCollide = true
		piece.CanQuery = true
		piece.CFrame = startCF
		piece:SetAttribute("TrashType", pSpec.TrashTypeId)
		piece:SetAttribute("DisplayName", pSpec.DisplayName)
		piece:SetAttribute("HP", pSpec.MaxHP)
		piece:SetAttribute("MaxHP", pSpec.MaxHP)
		piece:SetAttribute("ScrapDropMin", pSpec.ScrapDropMin)
		piece:SetAttribute("ScrapDropMax", pSpec.ScrapDropMax)
		piece:SetAttribute("Broken", false)
		piece:SetAttribute("FallEpoch", 0)
		piece:SetAttribute("Layer", layer)
		piece.Parent = model

		CollectionService:AddTag(piece, "PunchableTrash")

		local rec: PieceRecord = {
			Part = piece,
			Layer = layer,
			GroundY = gy,
			HalfXZ = halfXZ,
			HalfY = halfY,
			CurrentCF = targetCF,
			Broken = false,
			FallEpoch = 0,
			ActiveTween = nil,
		}
		table.insert(placed, rec)
		pieceMap[piece] = rec

		local dropDur = 0.30 + (layer - 1) * 0.07 + rng:NextNumber(0, 0.08)
		local tw = TweenService:Create(
			piece,
			TweenInfo.new(dropDur, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			{ CFrame = targetCF }
		)
		rec.ActiveTween = tw
		tw:Play()

		return rec
	end

	local cells: { SlopeCell } = {}
	local stepXZ = 6.2
	local x = Config.YARD_MIN_X
	while x <= Config.YARD_MAX_X do
		local z = Config.YARD_MIN_Z
		while z <= Config.YARD_MAX_Z do
			local jx = x + rng:NextNumber(-1.1, 1.1)
			local jz = z + rng:NextNumber(-1.1, 1.1)
			local maxL = computeSlopeLayersAt(jx, jz)
			if maxL > 0 then
				table.insert(cells, { X = jx, Z = jz, MaxLayers = maxL })
			end
			z += stepXZ
		end
		x += stepXZ
	end

	for layer = 1, 7 do
		if #placed >= MAX_YARD_PIECES then
			break
		end
		for idx = #cells, 2, -1 do
			local j = rng:NextInteger(1, idx)
			cells[idx], cells[j] = cells[j], cells[idx]
		end
		for _, cell in cells do
			if #placed >= MAX_YARD_PIECES then
				break
			end
			if cell.MaxLayers >= layer then
				local ox = cell.X + rng:NextNumber(-1.0, 1.0)
				local oz = cell.Z + rng:NextNumber(-1.0, 1.0)
				spawnOnePiece(ox, oz, layer, cell.MaxLayers)
			end
		end
	end

	model.Parent = trashFolder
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
