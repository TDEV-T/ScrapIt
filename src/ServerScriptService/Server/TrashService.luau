--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Network = require(Shared:WaitForChild("Network"))
local NetworkAudience = require(script.Parent:WaitForChild("NetworkAudience"))
local ScrapLoopMath = require(Shared:WaitForChild("ScrapLoopMath"))
local Signal = require(ReplicatedStorage:WaitForChild("Packages"):WaitForChild("signal"))
local TrashTypes = require(Shared:WaitForChild("TrashTypes"))
local UpgradeConfig = require(Shared:WaitForChild("UpgradeConfig"))

local QuestService = require(script.Parent:WaitForChild("QuestService"))
local ScrapService = require(script.Parent:WaitForChild("ScrapService"))

local TrashService = {}
TrashService.ProgressChanged = Signal.new()

type PieceRecord = {
	Part: BasePart,
	Layer: number,
	GroundY: number,
	HalfXZ: number,
	HalfY: number,
	CellKey: number,
	CellX: number,
	CellZ: number,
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
	-- bulky base pieces; LP_ScrapCube* are compressed output of the compactor, never part of a pile
	MoundCore = {
		"LP_SheetCrumpled",
		"LP_EngineBlock",
		"LP_Engine",
		"LP_DrumRust",
		"LP_DrumBlue",
		"LP_Crate",
	},
	SlopeStrata = {
		"LP_Corrugated",
		"LP_SheetCrumpled",
		"LP_Sheet",
		"LP_SheetOrange",
		"LP_Foil1",
		"LP_Foil2",
		"LP_BeamBent",
		"LP_BeamTwisted",
		"LP_Rebar",
	},
}

local EXCLUDED_ASSETS: { [string]: boolean } = {
	LP_Crane = true,
	LP_Watchtower = true,
	LP_PowerDock = true,
	LP_TrashCube = true,
	LP_ScrapCube = true,
	LP_ScrapCubeRust = true,
}

local GRID_CELL_SIZE = Config.YARD_GRID_CELL_SIZE or 20
local YARD_WALL_MARGIN = 2.0

local trashFolder: Folder
local yardModel: Model? = nil
local studioTemplateModel: Model? = nil

local piecesList: { PieceRecord } = {}
local pieceMap: { [BasePart]: PieceRecord } = {}
local spatialGrid: { [number]: { PieceRecord } } = {}
local dirtyCollapseCells: { [number]: number } = {}
local lastPunchTime: { [Player]: number } = {}

local totalYardPieces = 0
local brokenYardPieces = 0
local collapseScheduled = false
local activeFalls = 0
local genToken = 0

type PlayerBreakState = {
	Combo: number,
	LastBreakAt: number,
	HitCounter: number,
}
local playerBreakState: { [Player]: PlayerBreakState } = {}

local prototypesByName: { [string]: BasePart }? = nil
-- Barrier NULL FIELD hook: (part, x, z, halfXZ, startBottomY, targetBottomY) -> bottom Y to stop at, or nil
type FallGuard = (BasePart, number, number, number, number, number) -> number?
local fallGuard: FallGuard? = nil
local HELD_TAG = "BarrierHeld"

function TrashService.SetFallGuard(guard: FallGuard?)
	fallGuard = guard
end

function TrashService.GetCounts(): (number, number)
	local remaining = math.max(0, totalYardPieces - brokenYardPieces)
	return remaining, totalYardPieces
end

local function cellCoords(x: number, z: number): (number, number)
	return math.floor(x / GRID_CELL_SIZE), math.floor(z / GRID_CELL_SIZE)
end

local function packCellKey(cx: number, cz: number): number
	return (cx + 512) * 1024 + (cz + 512)
end

local function registerRecordInGrid(rec: PieceRecord)
	local bucket = spatialGrid[rec.CellKey]
	if not bucket then
		bucket = {}
		spatialGrid[rec.CellKey] = bucket
	end
	table.insert(bucket, rec)
end

local function pieceBottom(cf: CFrame, size: Vector3): number
	local halfHeight = (math.abs(cf.RightVector.Y) * size.X
		+ math.abs(cf.UpVector.Y) * size.Y + math.abs(cf.LookVector.Y) * size.Z) * 0.5
	return cf.Position.Y - halfHeight
end

local function markDirtyNeighborhood(rec: PieceRecord)
	local minY = pieceBottom(rec.Part.CFrame, rec.Part.Size) - 1.5
	local span = math.max(1, math.ceil((rec.HalfXZ + 2) / GRID_CELL_SIZE))
	for dx = -span, span do
		for dz = -span, span do
			local key = packCellKey(rec.CellX + dx, rec.CellZ + dz)
			local existing = dirtyCollapseCells[key]
			if existing == nil or minY < existing then
				dirtyCollapseCells[key] = minY
			end
		end
	end
end

-- Keep the hub pads and the approaches to both stations clear of the piles.
local function rectSignedDistance(x: number, z: number, minX: number, maxX: number, minZ: number, maxZ: number): number
	local dx = math.max(minX - x, 0, x - maxX)
	local dz = math.max(minZ - z, 0, z - maxZ)
	return math.sqrt(dx * dx + dz * dz)
end

local function clearingDistance(x: number, z: number): number
	local dock = rectSignedDistance(x, z, -19, 25, -17, 26)
	local compactor = rectSignedDistance(x, z, 17, 43, -10, 21)
	local delivery = rectSignedDistance(x, z, -9, 17, 18, 44)
	return math.min(dock, compactor, delivery)
end

local function openGroundDistance(x: number, z: number): number
	local hubDistance = clearingDistance(x, z)
	if z >= -16 then
		return hubDistance
	end
	local valleyX = 17 + 27 * math.sin((-z - 16) * 0.023)
	return math.min(hubDistance, math.abs(x - valleyX) * 0.8 - 3.25)
end

local function getYardBounds(): (number, number, number, number)
	local minX = Config.YARD_MIN_X
	local maxX = Config.YARD_MAX_X
	local minZ = Config.YARD_MIN_Z
	local maxZ = Config.YARD_MAX_Z

	local boundary = workspace:FindFirstChild("Boundary")
	if boundary then
		local west = boundary:FindFirstChild("WallWest")
		local east = boundary:FindFirstChild("WallEast")
		local north = boundary:FindFirstChild("WallNorth")
		local south = boundary:FindFirstChild("WallSouth")
		if west and west:IsA("BasePart") and east and east:IsA("BasePart") then
			local wEdge = west.Position.X + math.min(west.Size.X, west.Size.Z) * 0.5
			local eEdge = east.Position.X - math.min(east.Size.X, east.Size.Z) * 0.5
			if eEdge - wEdge > 40 then
				minX = wEdge + YARD_WALL_MARGIN
				maxX = eEdge - YARD_WALL_MARGIN
			end
		end
		if north and north:IsA("BasePart") and south and south:IsA("BasePart") then
			local nEdge = north.Position.Z + math.min(north.Size.X, north.Size.Z) * 0.5
			local sEdge = south.Position.Z - math.min(south.Size.X, south.Size.Z) * 0.5
			if sEdge - nEdge > 40 then
				minZ = nEdge + YARD_WALL_MARGIN
				maxZ = sEdge - YARD_WALL_MARGIN
			end
		end
	end

	return minX, maxX, minZ, maxZ
end

local function smoothstep(edge0: number, edge1: number, val: number): number
	local t = math.clamp((val - edge0) / math.max(0.001, edge1 - edge0), 0, 1)
	return t * t * (3 - 2 * t)
end

local MOUNTAIN_PEAKS = {
	{ x = -26, z = -49, height = 96, radius = 74 },
	{ x = 65, z = -51, height = 92, radius = 69 },
	{ x = -57, z = 38, height = 84, radius = 68 },
	{ x = 72, z = 37, height = 89, radius = 70 },
	{ x = -104, z = -108, height = 112, radius = 112 },
	{ x = 109, z = -112, height = 108, radius = 100 },
	{ x = -91, z = 113, height = 110, radius = 104 },
	{ x = 77, z = 113, height = 114, radius = 99 },
}

local function sampleTargetHeight(x: number, z: number, seed: number, minX: number, maxX: number, minZ: number, maxZ: number): number
	local dOpen = openGroundDistance(x, z)
	if dOpen <= 0 then
		return 0
	end

	local ramp = smoothstep(0, 20, dOpen)

	-- Blend the foothills into the larger peaks without flattening their silhouettes.
	local peakSum = 0
	for _, pk in MOUNTAIN_PEAKS do
		local dx = x - pk.x
		local dz = z - pk.z
		local dist = math.sqrt(dx * dx + dz * dz)
		if dist < pk.radius then
			local f = 1.0 - dist / pk.radius
			peakSum = math.max(peakSum, pk.height * (f * f * (3 - 2 * f)))
		end
	end

	-- Multi-octave organic ridges + valleys
	local ridge = 1.0 - math.abs(math.noise(x * 0.010 + seed, z * 0.010 - seed * 0.7))
	local hills = math.noise(x * 0.016 - seed * 0.4, z * 0.016 + seed * 0.8) * 0.5 + 0.5
	local detail = math.noise(x * 0.038 + seed * 1.2, z * 0.038 + seed * 0.5) * 0.5 + 0.5

	-- Embankment buildup against the 4 walls so edges pile high
	local distWall = math.min(x - minX, maxX - x, z - minZ, maxZ - z)
	local edgeBoost = 1.0 - smoothstep(0, 44, distWall)

	local baseTerrain = 3.0 + hills * 14.0 + ridge * ridge * 15.0 + detail * 5.0 + edgeBoost * 16.0
	local mountainH = math.max(baseTerrain, peakSum + hills * 10.0 + detail * 5.0)
	return math.clamp(1.6 + mountainH * ramp, 1.6, 128.0)
end

local function sampleSlopeNormal(x: number, z: number, seed: number, minX: number, maxX: number, minZ: number, maxZ: number): Vector3
	local eps = 6.0
	local hL = sampleTargetHeight(x - eps, z, seed, minX, maxX, minZ, maxZ)
	local hR = sampleTargetHeight(x + eps, z, seed, minX, maxX, minZ, maxZ)
	local hB = sampleTargetHeight(x, z - eps, seed, minX, maxX, minZ, maxZ)
	local hF = sampleTargetHeight(x, z + eps, seed, minX, maxX, minZ, maxZ)
	return Vector3.new(hL - hR, eps * 2.0, hB - hF).Unit
end

local function buildSlopeAlignedCFrame(
	pos: Vector3,
	normal: Vector3,
	slopeBlend: number,
	yaw: number,
	wobbleX: number,
	wobbleZ: number
): CFrame
	local up = Vector3.yAxis:Lerp(normal, slopeBlend).Unit
	local refForward = Vector3.new(math.sin(yaw), 0, math.cos(yaw))
	local right = refForward:Cross(up)
	if right.Magnitude < 0.001 then
		right = Vector3.xAxis
	else
		right = right.Unit
	end
	local forward = up:Cross(right).Unit
	return CFrame.fromMatrix(pos, right, up, -forward) * CFrame.Angles(wobbleX, 0, wobbleZ)
end

local function sampleBiome(x: number, z: number, seed: number): string
	local b = math.noise(x * 0.009 + seed * 2.1, z * 0.009 - seed * 1.4)
	if b < -0.18 then
		return "CarGraveyard"
	elseif b > 0.18 then
		return "Industrial"
	end
	return "MetalStrata"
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
	local hit = workspace:Raycast(Vector3.new(x, 80, z), Vector3.new(0, -160, 0), rp)
	return if hit then hit.Position.Y else 0
end

local function pileQueryParams(model: Model): (RaycastParams, OverlapParams)
	local targets: { Instance } = { model, workspace.Terrain }
	local baseplate = workspace:FindFirstChild("Baseplate")
	if baseplate then
		table.insert(targets, baseplate)
	end

	local cast = RaycastParams.new()
	cast.IncludeInstances = targets
	cast.RespectCanCollide = true

	local overlap = OverlapParams.new()
	overlap.FilterType = Enum.RaycastFilterType.Include
	overlap.FilterDescendantsInstances = { model }
	overlap.RespectCanCollide = true
	return cast, overlap
end

local SUPPORT_TOLERANCE = 0.20

local function findSupportDrop(
	part: BasePart,
	bottom: number,
	groundY: number,
	cast: RaycastParams,
	overlap: OverlapParams,
	checkOverhang: boolean?
): number
	local groundGap = bottom - groundY
	if groundGap <= SUPPORT_TOLERANCE then
		return 0
	end

	cast.ExcludeInstances = { part }
	local pos = part.Position
	local footContact = workspace:Raycast(Vector3.new(pos.X, bottom + 1.2, pos.Z), Vector3.new(0, -1.35, 0), cast)
	if footContact then
		return 0
	end

	local size = part.Size
	local width = math.max(0.4, math.min(size.X, size.Z) * Config.COLLAPSE_SUPPORT_WIDTH)
	local down = Vector3.new(0, -(groundGap + 1), 0)
	local hit = workspace:Blockcast(CFrame.new(pos.X, bottom - 0.06, pos.Z), Vector3.new(width, 0.08, width), down, cast)
	local gap = if hit then math.min(groundGap, hit.Distance + 0.10) else groundGap
	if gap <= SUPPORT_TOLERANCE then
		return 0
	end

	local canUnseat = checkOverhang and gap > 2
	local supportRadius = math.max(size.X, size.Z) * 0.30
	-- Casts skip shapes they start inside. Packed junk can already overlap its support.
	for _, lower in workspace:GetPartsInPart(part, overlap) do
		if lower ~= part and lower.Position.Y < bottom + 0.4 then
			local foot = lower.CFrame:PointToObjectSpace(Vector3.new(pos.X, bottom, pos.Z))
			local halfSize = lower.Size * 0.5
			if not canUnseat or (math.abs(foot.X) <= halfSize.X and math.abs(foot.Z) <= halfSize.Z) then
				return 0
			end
		end
	end
	local contact = workspace:Shapecast(part, -Vector3.yAxis * gap, cast)
	-- A side contact can snag a corner even after the center of the piece has lost its support.
	if contact then
		local dx, dz = contact.Position.X - pos.X, contact.Position.Z - pos.Z
		if not canUnseat or (contact.Normal.Y >= 0.45 and dx * dx + dz * dz <= supportRadius * supportRadius) then
			return math.min(gap, contact.Distance + 0.08)
		end
	end
	return gap
end

local function settleSpawnedPiece(part: BasePart, groundY: number, cast: RaycastParams, overlap: OverlapParams): boolean
	local cf = part.CFrame
	local gap = findSupportDrop(part, pieceBottom(cf, part.Size), groundY, cast, overlap)
	if gap <= SUPPORT_TOLERANCE then
		return false
	end
	part.CFrame = cf - Vector3.yAxis * gap
	return true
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

local function computeMoundPieceSize(rng: Random, name: string, baseSize: Vector3, isCoreLayer: boolean): Vector3
	if name:sub(1, 12) == "LP_Container" then
		return baseSize * rng:NextNumber(0.76, 1.04)
	elseif name:sub(1, 6) == "LP_Car" then
		return baseSize * rng:NextNumber(0.84, 1.14)
	elseif name:sub(1, 12) == "LP_ScrapCube" then
		if isCoreLayer then
			-- Broad irregular compacted-junk boulders to form massive natural mountain cores
			local sXZ = rng:NextNumber(4.0, 5.8)
			local sY = rng:NextNumber(2.8, 3.9)
			return Vector3.new(baseSize.X * sXZ, baseSize.Y * sY, baseSize.Z * sXZ)
		end
		return baseSize * rng:NextNumber(1.9, 2.8)
	elseif name == "LP_SheetCrumpled" or name == "LP_Corrugated" or name:sub(1, 8) == "LP_Sheet" or name:sub(1, 7) == "LP_Foil" then
		if isCoreLayer then
			local sXZ = rng:NextNumber(2.8, 4.2)
			local sY = rng:NextNumber(2.2, 3.5)
			return Vector3.new(baseSize.X * sXZ, baseSize.Y * sY, baseSize.Z * sXZ)
		end
		return baseSize * rng:NextNumber(1.6, 2.4)
	elseif name:sub(1, 7) == "LP_Beam" or name == "LP_Rebar" then
		return baseSize * rng:NextNumber(1.35, 1.95)
	elseif name:sub(1, 9) == "LP_Engine" then
		return baseSize * rng:NextNumber(1.8, 2.6)
	end
	local maxDim = math.max(baseSize.X, baseSize.Y, baseSize.Z)
	if isCoreLayer then
		return baseSize * (math.clamp(8.5 / math.max(0.5, maxDim), 1.3, 2.7) * rng:NextNumber(0.9, 1.15))
	end
	if maxDim < 2.2 then
		local baseScale = math.clamp(3.8 / math.max(0.5, maxDim), 1.4, 2.6)
		return baseSize * (baseScale * rng:NextNumber(0.95, 1.2))
	elseif maxDim > 6.5 then
		return baseSize * rng:NextNumber(0.85, 1.12)
	end
	return baseSize * rng:NextNumber(1.25, 1.72)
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

local scheduleCollapse: () -> ()

local lastCollapseHitAt: { [Player]: number } = {}
local FEET_BELOW_ROOT, HEAD_ABOVE_ROOT = 3, 2 -- R15 HumanoidRootPart to feet / head top, studs

-- Hurt players in the column a falling piece passes through, once it lands.
-- Server-side check: an open NULL FIELD (server-owned "BarrierField" attribute) blocks the hit.
local function damagePlayersUnder(rec: PieceRecord, startBottomY: number, landBottomY: number, landDelay: number)
	local damage = ScrapLoopMath.CollapseDamage(
		startBottomY - landBottomY,
		Config.COLLAPSE_DAMAGE_MIN_FALL,
		Config.COLLAPSE_DAMAGE_BASE,
		Config.COLLAPSE_DAMAGE_PER_STUD,
		Config.COLLAPSE_DAMAGE_MAX
	)
	if damage <= 0 then
		return
	end
	local x, z = rec.Part.Position.X, rec.Part.Position.Z
	local reach = rec.HalfXZ + Config.COLLAPSE_HIT_PADDING
	task.delay(landDelay, function()
		if rec.Broken or not rec.Part.Parent then
			return
		end
		local now = os.clock()
		for _, player in Players:GetPlayers() do
			local character = player.Character
			local hum = character and character:FindFirstChildOfClass("Humanoid")
			local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if not hum or not root or hum.Health <= 0 or player:GetAttribute("BarrierField") == true then
				continue
			end
			if now - (lastCollapseHitAt[player] or 0) < Config.COLLAPSE_DAMAGE_COOLDOWN then
				continue
			end
			local p = root.Position
			local flat = math.sqrt((p.X - x) ^ 2 + (p.Z - z) ^ 2)
			if ScrapLoopMath.CollapseHitsPlayer(flat, reach, p.Y - FEET_BELOW_ROOT, p.Y + HEAD_ABOVE_ROOT, startBottomY, landBottomY) then
				lastCollapseHitAt[player] = now
				hum:TakeDamage(damage)
			end
		end
	end)
end

local function runCollapsePass(expectedGen: number)
	local model = yardModel
	if genToken ~= expectedGen or not model then
		return
	end

	debug.profilebegin("TrashCollapseCollect")
	local candidates: { PieceRecord } = {}
	for key, minBrokenY in dirtyCollapseCells do
		local bucket = spatialGrid[key]
		if not bucket then
			continue
		end
		for _, rec in bucket do
			local part = rec.Part
			if not rec.Broken and part.Parent and not rec.ActiveTween and part.Position.Y > minBrokenY
				and pieceBottom(part.CFrame, part.Size) > rec.GroundY + SUPPORT_TOLERANCE
			then
				table.insert(candidates, rec)
			end
		end
	end
	table.clear(dirtyCollapseCells)
	table.sort(candidates, function(a, b)
		return a.Part.Position.Y < b.Part.Position.Y
	end)
	debug.profileend()

	local cast, overlap = pileQueryParams(model)
	local frameStart = os.clock()
	local checks = 0
	for _, rec in candidates do
		while activeFalls >= Config.YARD_COLLAPSE_MAX_ACTIVE_FALLS
			or checks >= Config.YARD_COLLAPSE_MAX_CHECKS_PER_STEP
			or (checks > 0 and os.clock() - frameStart >= Config.YARD_COLLAPSE_TIME_BUDGET)
		do
			task.wait()
			if genToken ~= expectedGen then
				return
			end
			frameStart = os.clock()
			checks = 0
		end
		local part = rec.Part
		if rec.Broken or not part.Parent or rec.ActiveTween then
			continue
		end

		local startCF = part.CFrame
		local pos = startCF.Position
		local startBottom = pieceBottom(startCF, part.Size)
		checks += 1
		debug.profilebegin("TrashCollapseSupport")
		local gap = findSupportDrop(part, startBottom, rec.GroundY, cast, overlap, true)
		debug.profileend()
		if gap <= SUPPORT_TOLERANCE then
			continue
		end
		local stopY = if fallGuard then fallGuard(part, pos.X, pos.Z, rec.HalfXZ, startBottom, startBottom - gap) else nil
		if stopY then
			gap = startBottom - stopY
			CollectionService:AddTag(part, HELD_TAG)
		else
			CollectionService:RemoveTag(part, HELD_TAG)
		end
		if gap <= SUPPORT_TOLERANCE then
			continue
		end

		local nextCF = startCF - Vector3.yAxis * gap
		rec.FallEpoch += 1
		part:SetAttribute("FallEpoch", rec.FallEpoch)

		local dur = math.clamp(
			math.sqrt(2 * gap / 48),
			Config.COLLAPSE_GRAVITY_DURATION_MIN,
			Config.COLLAPSE_GRAVITY_DURATION_MAX
		)
		local tween = TweenService:Create(part, TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { CFrame = nextCF })
		rec.ActiveTween = tween
		activeFalls += 1
		tween.Completed:Once(function(state)
			if genToken ~= expectedGen then
				return
			end
			activeFalls -= 1
			if rec.ActiveTween ~= tween then
				return
			end
			rec.ActiveTween = nil
			if state == Enum.PlaybackState.Completed and not rec.Broken and part.Parent then
				markDirtyNeighborhood(rec)
				scheduleCollapse()
			end
		end)
		tween:Play()
		damagePlayersUnder(rec, startBottom, startBottom - gap, dur)
	end

	collapseScheduled = false
	if next(dirtyCollapseCells) then
		scheduleCollapse()
	end
end


scheduleCollapse = function()
	if collapseScheduled then
		return
	end
	collapseScheduled = true
	local gen = genToken
	task.delay(0.06, function()
		runCollapsePass(gen)
	end)
end

-- Re-run collapse for every piece in a sphere's cells (e.g. a NULL FIELD switched off or moved away)
function TrashService.RecheckArea(center: Vector3, radius: number)
	local span = math.ceil(radius / GRID_CELL_SIZE) + 1
	local cx, cz = cellCoords(center.X, center.Z)
	local minY = center.Y - radius - 2
	for dx = -span, span do
		for dz = -span, span do
			local key = packCellKey(cx + dx, cz + dz)
			local existing = dirtyCollapseCells[key]
			if existing == nil or minY < existing then
				dirtyCollapseCells[key] = minY
			end
		end
	end
	scheduleCollapse()
end

local function markPieceBroken(rec: PieceRecord)
	rec.Broken = true
	if rec.ActiveTween then
		rec.ActiveTween:Cancel()
		rec.ActiveTween = nil
	end

	local piece = rec.Part
	CollectionService:RemoveTag(piece, "PunchableTrash")
	CollectionService:RemoveTag(piece, HELD_TAG)
	piece:SetAttribute("Broken", true)
	piece.Transparency = 1
	piece.CanCollide = false
	piece.CanQuery = false
	local beacon = piece:FindFirstChild("RemainingBeacon")
	if beacon then
		beacon:Destroy()
	end

	if not piece:GetAttribute("JunkRain") then -- rained junk is a bonus, not part of the clear count
		brokenYardPieces += 1
	end
	markDirtyNeighborhood(rec)
end

local function isHitNearPart(part: BasePart, hitPos: Vector3): boolean
	local localHit = part.CFrame:PointToObjectSpace(hitPos)
	local half = part.Size * 0.5 + Vector3.new(4.2, 4.2, 4.2)
	return math.abs(localHit.X) <= half.X
		and math.abs(localHit.Y) <= half.Y
		and math.abs(localHit.Z) <= half.Z
end

local function applyDamageBatch(
	targets: { PieceRecord },
	damage: number,
	sourcePos: Vector3,
	breaker: Player?,
	fxCenter: Vector3?
): (number, number)
	if #targets == 0 or damage <= 0 then
		return 0, 0
	end

	local hitCount = 0
	local brokenCount = 0
	local useBatchRemote = #targets > 4

	local brokenParts: { BasePart } = {}
	local damagedParts: { BasePart } = {}
	local dropPoints: { Vector3 } = {}
	local totalBatchScrap = 0


	for _, rec in targets do
		local piece = rec.Part
		if rec.Broken or not piece.Parent then
			continue
		end
		local hp = (piece:GetAttribute("HP") :: number?) or 0
		local maxHP = (piece:GetAttribute("MaxHP") :: number?) or 1
		if hp <= 0 then
			continue
		end

		hitCount += 1
		local newHP = math.max(0, hp - damage)
		piece:SetAttribute("HP", newHP)

		local fxPos = piece.Position
		local typeId = piece:GetAttribute("TrashType")
		local flat = Vector3.new(fxPos.X - sourcePos.X, 0, fxPos.Z - sourcePos.Z)
		local punchDir = if flat.Magnitude > 0.01 then flat.Unit else Vector3.new(0, 0, -1)

		if not useBatchRemote then
			Network.TrashDamaged.sendToList({
				target = piece,
				hp = newHP,
				maxHp = maxHP,
				position = fxPos,
				trashType = if typeof(typeId) == "string" then typeId else nil,
				direction = punchDir,
			}, NetworkAudience.GetPlayers())
		end

		if newHP <= 0 then
			brokenCount += 1
			local minDrop = (piece:GetAttribute("ScrapDropMin") :: number?) or 1
			local maxDrop = (piece:GetAttribute("ScrapDropMax") :: number?) or minDrop
			local dropCount = math.random(minDrop, math.max(minDrop, maxDrop))

			local isOverdrive = false
			local rareBonus = 0
			local lowPowerRisk = false
			local roundNum = (ReplicatedStorage:GetAttribute("CurrentRound") :: number?) or 1
			local biome = (piece:GetAttribute("Biome") :: string?) or "MetalStrata"
			local tierWeight = if piece:GetAttribute("IsHeavy") == true then 2 else 1
			local deepYard = (Vector3.new(fxPos.X, 0, fxPos.Z)).Magnitude >= Config.DEEP_YARD_DISTANCE

			if breaker and breaker.Parent then
				local bState = playerBreakState[breaker]
				if not bState then
					bState = { Combo = 0, LastBreakAt = 0, HitCounter = 0 }
					playerBreakState[breaker] = bState
				end
				local now = workspace:GetServerTimeNow()
				bState.Combo = ScrapLoopMath.ComputeComboState(bState.Combo, now - bState.LastBreakAt)
				bState.LastBreakAt = now

				local odUntil = (breaker:GetAttribute("OverdriveUntil") :: number?) or 0
				isOverdrive = odUntil > now
				if ScrapLoopMath.ShouldTriggerOverdrive(bState.Combo) then
					local newUntil = now + ScrapLoopMath.OVERDRIVE_DURATION_SEC
					breaker:SetAttribute("OverdriveUntil", newUntil)
					isOverdrive = true
				end
				breaker:SetAttribute("BreakCombo", bState.Combo)
				Network.OverdriveUpdated.sendTo({
					combo = bState.Combo,
					untilTime = (breaker:GetAttribute("OverdriveUntil") :: number?) or 0,
				}, breaker)

				local totalBreaks = (breaker:GetAttribute("TotalBreaks") :: number?) or 0
				breaker:SetAttribute("TotalBreaks", totalBreaks + 1)
				QuestService.RecordProgress(breaker, "BreakPieces", 1)
				QuestService.RecordProgress(breaker, "MaxCombo", bState.Combo, true)
				if piece:GetAttribute("IsHeavy") == true then
					QuestService.RecordProgress(breaker, "BreakHeavy", 1)
				end

				local pStats = UpgradeConfig.GetPlayerStats(breaker)
				rareBonus = pStats.RareChanceBonus + (if isOverdrive then 0.06 else 0)
				lowPowerRisk = breaker:GetAttribute("LowPowerRisk") == true
			end

			if isOverdrive then
				dropCount = math.max(dropCount + 1, math.round(dropCount * 1.5))
			end

			local specialKind = ScrapLoopMath.RollSpecialScrapKind(
				math.random(),
				tierWeight,
				biome,
				roundNum,
				lowPowerRisk,
				deepYard,
				rareBonus
			)
			local pieceMut = (piece:GetAttribute("Mutation") :: string?) or "None"
			if pieceMut == "None" and isOverdrive and math.random() < 0.14 then
				pieceMut = ScrapLoopMath.RollPieceMutation(math.random() * 0.35, biome, roundNum, tierWeight > 1, deepYard, lowPowerRisk, 0.1)
			end

			local outDir = -punchDir
			local dropOrigin = fxPos + outDir * 1.4 + Vector3.new(0, 0.75, 0)
			markPieceBroken(rec)

			if useBatchRemote then
				table.insert(brokenParts, piece)
				table.insert(dropPoints, dropOrigin)
				totalBatchScrap += dropCount
			else
				ScrapService.SpawnBurst(dropOrigin, math.min(dropCount, 10), specialKind, pieceMut :: ScrapLoopMath.MutationId)
			end
		elseif useBatchRemote and #damagedParts < 24 then
			table.insert(damagedParts, piece)
		end
	end

	if hitCount == 0 then
		return 0, 0
	end

	if useBatchRemote then
		local maxSamples = Config.YARD_MAX_BATCH_VFX_SAMPLES or 10
		local samplePositions: { Vector3 } = {}
		local srcList = if #dropPoints > 0 then dropPoints else {}
		if #srcList > 0 then
			local step = math.max(1, math.floor(#srcList / maxSamples))
			for idx = 1, #srcList, step do
				table.insert(samplePositions, srcList[idx])
				if #samplePositions >= maxSamples then
					break
				end
			end
		elseif fxCenter then
			table.insert(samplePositions, fxCenter)
		end

		local center = fxCenter or sourcePos
		Network.TrashBatchDamaged.sendToList({
			center = center,
			brokenParts = brokenParts,
			damagedParts = damagedParts,
			samplePositions = samplePositions,
			brokenCount = brokenCount,
			hitCount = hitCount,
		}, NetworkAudience.GetPlayers())

		if totalBatchScrap > 0 and #dropPoints > 0 then
			local roundNum = (ReplicatedStorage:GetAttribute("CurrentRound") :: number?) or 1
			local batchSpecial = ScrapLoopMath.RollSpecialScrapKind(math.random(), 2, "Industrial", roundNum, false, false, 0.05)
			local batchMut = ScrapLoopMath.RollPieceMutation(math.random(), "Industrial", roundNum, true, false, false, 0.06)
			ScrapService.SpawnBatchBurst(dropPoints, totalBatchScrap, batchSpecial, batchMut)
		end
	end

	if brokenCount > 0 then
		highlightRemainingPieces()
		scheduleCollapse()
		local remaining = math.max(0, totalYardPieces - brokenYardPieces)
		TrashService.ProgressChanged:Fire(remaining, totalYardPieces, breaker)
	end

	return hitCount, brokenCount
end

local function damagePiece(piece: BasePart, damage: number, sourcePos: Vector3, breaker: Player?): boolean
	local rec = pieceMap[piece]
	if not rec or rec.Broken or not piece.Parent then
		return false
	end
	local hits, _ = applyDamageBatch({ rec }, damage, sourcePos, breaker, piece.Position)
	return hits > 0
end

function TrashService.ClearYard()
	genToken += 1
	collapseScheduled = false
	activeFalls = 0
	for _, rec in piecesList do
		if rec.ActiveTween then
			rec.ActiveTween:Cancel()
			rec.ActiveTween = nil
		end
	end
	table.clear(piecesList)
	table.clear(pieceMap)
	table.clear(spatialGrid)
	table.clear(dirtyCollapseCells)
	totalYardPieces = 0
	brokenYardPieces = 0

	if yardModel then
		yardModel:Destroy()
		yardModel = nil
	end
end

local function initPieceInstance(
	piece: BasePart,
	layer: number,
	groundY: number,
	biome: string?,
	hpScale: number?
): PieceRecord
	local pSpec = TrashTypes.GetPieceSpec(piece.Name)
	local halfXZ = math.max(piece.Size.X, piece.Size.Z) * 0.45
	local halfY = piece.Size.Y * 0.5
	local maxDim = math.max(piece.Size.X, piece.Size.Y, piece.Size.Z)

	piece.Anchored = true
	piece.CanCollide = true
	piece.CanQuery = true
	piece.CanTouch = false
	piece.CastShadow = maxDim >= 15.0 and layer <= 3

	local isMegaBoulder = maxDim >= 13.5 and piece.Name:sub(1, 12) == "LP_ScrapCube"
	local isHeavy = pSpec.MaxHP >= TrashTypes.HEAVY_MIN_HP
	local baseHp = if isMegaBoulder then pSpec.MaxHP + 8 else pSpec.MaxHP
	local hpVal = math.max(1, math.round(baseHp * (hpScale or 1)))
	local dropMin = if isMegaBoulder then pSpec.ScrapDropMin + 2 else pSpec.ScrapDropMin
	local dropMax = if isMegaBoulder then pSpec.ScrapDropMax + 3 else pSpec.ScrapDropMax

	local roundNum = (ReplicatedStorage:GetAttribute("CurrentRound") :: number?) or 1
	local posXZ = Vector3.new(piece.Position.X, 0, piece.Position.Z)
	local mutation = ScrapLoopMath.RollPieceMutation(
		math.random(),
		biome or "MetalStrata",
		roundNum,
		isHeavy,
		posXZ.Magnitude >= Config.DEEP_YARD_DISTANCE,
		false,
		0
	)
	if mutation ~= "None" then
		local mDef = ScrapLoopMath.MUTATION_DEFS[mutation]
		local mCol = Color3.fromRGB(mDef.ColorRGB[1], mDef.ColorRGB[2], mDef.ColorRGB[3])
		piece.Color = piece.Color:Lerp(mCol, 0.38)
	end

	piece:SetAttribute("TrashType", pSpec.TrashTypeId)
	piece:SetAttribute("DisplayName", pSpec.DisplayName)
	piece:SetAttribute("Biome", biome or "MetalStrata")
	piece:SetAttribute("Mutation", mutation)
	piece:SetAttribute("IsHeavy", isHeavy)
	piece:SetAttribute("HP", hpVal)
	piece:SetAttribute("MaxHP", hpVal)
	piece:SetAttribute("ScrapDropMin", dropMin)
	piece:SetAttribute("ScrapDropMax", dropMax)
	piece:SetAttribute("Broken", false)
	piece:SetAttribute("FallEpoch", 0)
	piece:SetAttribute("Layer", layer)
	CollectionService:AddTag(piece, "PunchableTrash")

	local pos = piece.Position
	local cx, cz = cellCoords(pos.X, pos.Z)
	local rec: PieceRecord = {
		Part = piece,
		Layer = layer,
		GroundY = groundY,
		HalfXZ = halfXZ,
		HalfY = halfY,
		CellKey = packCellKey(cx, cz),
		CellX = cx,
		CellZ = cz,
		Broken = false,
		FallEpoch = 0,
		ActiveTween = nil,
	}
	table.insert(piecesList, rec)
	pieceMap[piece] = rec
	registerRecordInGrid(rec)
	return rec
end

local function settleYard(expectedGen: number, cast: RaycastParams, overlap: OverlapParams)
	local pending: { PieceRecord } = {}
	local bottomByPiece: { [PieceRecord]: number } = {}
	for _, rec in piecesList do
		local bottom = pieceBottom(rec.Part.CFrame, rec.Part.Size)
		if bottom > rec.GroundY + SUPPORT_TOLERANCE then
			bottomByPiece[rec] = bottom
			table.insert(pending, rec)
		end
	end
	-- A moved support can expose another overhang on the next pass.
	for _ = 1, 4 do
		table.sort(pending, function(a, b)
			return bottomByPiece[a] < bottomByPiece[b]
		end)
		local moved = false
		for index, rec in pending do
			if RunService:IsRunning() and index % Config.YARD_COLLAPSE_MAX_CHECKS_PER_STEP == 0 then
				task.wait()
				if genToken ~= expectedGen then
					return
				end
			end
			if not rec.Broken and rec.Part.Parent and not rec.ActiveTween
				and settleSpawnedPiece(rec.Part, rec.GroundY, cast, overlap)
			then
				bottomByPiece[rec] = pieceBottom(rec.Part.CFrame, rec.Part.Size)
				moved = true
			end
		end
		if not moved then
			break
		end
	end
end

local function registerStudioModel(model: Model, hpScale: number?)
	for _, desc in model:GetDescendants() do
		if desc:IsA("BasePart") and desc.Transparency < 0.99 then
			desc.Size *= Config.YARD_TRASH_SIZE_MULTIPLIER
			local gy = sampleGroundY(desc.Position.X, desc.Position.Z)
			local layerAttr = desc:GetAttribute("Layer")
			local layer = if typeof(layerAttr) == "number" then layerAttr else 1
			initPieceInstance(desc, layer, gy, "MetalStrata", hpScale)
		end
	end
end

local function ensureTrashFolder(): Folder
	if trashFolder and trashFolder.Parent then
		return trashFolder
	end
	local existing = workspace:FindFirstChild("TrashZone")
	if existing and existing:IsA("Folder") then
		trashFolder = existing
	else
		trashFolder = Instance.new("Folder")
		trashFolder.Name = "TrashZone"
		trashFolder.Parent = workspace
	end
	return trashFolder
end

function TrashService.SpawnFullYardMountains(roundNum: number?): number
	TrashService.ClearYard()
	local token = genToken
	local roundSpec = ScrapLoopMath.GetRoundSpec(roundNum or 1)
	local folder = ensureTrashFolder()

	-- Prefer the Studio-built JunkYardMountains template when present
	if studioTemplateModel then
		local clone = studioTemplateModel:Clone()
		clone.Parent = folder
		yardModel = clone
		registerStudioModel(clone, roundSpec.HpScale)
		local cast, overlap = pileQueryParams(clone)
		settleYard(token, cast, overlap)
		if genToken ~= token then
			return 0
		end
		totalYardPieces = #piecesList
		return totalYardPieces
	end

	local protos = loadPrototypes()
	if next(protos) == nil then
		warn("[TrashService] No LP_* prototypes found!")
		return 0
	end

	local model = Instance.new("Model")
	model.Name = "JunkYardMountains"
	model.Parent = folder
	yardModel = model

	local minX, maxX, minZ, maxZ = getYardBounds()
	local spawn = workspace:FindFirstChildOfClass("SpawnLocation")
	local spawnPosition = if spawn then spawn.Position else Vector3.new(3.4, 0, 5)
	local function isStarterArea(x: number, z: number): boolean
		local dx, dz = x - spawnPosition.X, z - spawnPosition.Z
		return dx * dx + dz * dz <= 65 * 65
	end

	local rng = Random.new(math.floor(os.clock() * 1000))
	local noiseSeed = rng:NextNumber(10, 500)
	local spawnedCount = 0

	local function maybeYield()
		spawnedCount += 1
		if RunService:IsRunning() and spawnedCount % 140 == 0 then
			task.wait()
		end
	end

	local surfaceRP, surfaceOverlap = pileQueryParams(model)

	local function sampleSurfaceY(x: number, z: number): (number, number)
		local floorY = sampleGroundY(x, z)
		surfaceRP.ExcludeInstances = nil
		local hit = workspace:Raycast(Vector3.new(x, 155, z), Vector3.new(0, -190, 0), surfaceRP)
		return (if hit then math.max(floorY, hit.Position.Y) else floorY), floorY
	end

	local function pickBiomeTier(biome: string, targetH: number, layerIdx: number, r: number): string
		if targetH < 8 then
			if biome == "CarGraveyard" then
				return if r < 0.25 then "Car" elseif r < 0.72 then "Tier2" else "SlopeStrata"
			end
			return if r < 0.50 then "Tier2" elseif r < 0.80 then "SlopeStrata" else "MoundCore"
		end

		if layerIdx <= 3 then
			if biome == "CarGraveyard" then
				if r < 0.42 then
					return "MoundCore"
				elseif r < 0.74 then
					return "Car"
				elseif r < 0.84 and targetH >= 16 then
					return "Container"
				end
				return "SlopeStrata"
			elseif biome == "Industrial" then
				if r < 0.48 then
					return "MoundCore"
				elseif r < 0.64 then
					return "Tier3"
				elseif r < 0.74 and targetH >= 18 then
					return "Container"
				elseif r < 0.86 then
					return "Car"
				end
				return "SlopeStrata"
			else -- MetalStrata
				if r < 0.56 then
					return "MoundCore"
				elseif r < 0.80 then
					return "SlopeStrata"
				elseif r < 0.90 then
					return "Car"
				elseif targetH >= 20 then
					return "Container"
				end
				return "Tier3"
			end
		end

		-- Upper ridge & peak layers: jagged crumpled strata & tilted cars/beams so peaks never look boxy
		if layerIdx >= 5 then
			if r < 0.44 then
				return "SlopeStrata"
			elseif r < 0.72 then
				return "MoundCore"
			elseif r < 0.88 then
				return "Car"
			end
			return "Tier3"
		end

		if r < 0.52 then
			return "MoundCore"
		elseif r < 0.82 then
			return "SlopeStrata"
		elseif r < 0.94 then
			return "Car"
		end
		return "Tier3"
	end

	local function tryPlaceLayer(
		step: number,
		offset: number,
		minRequiredH: number,
		layerIdx: number,
		slopeBlend: number,
		maxTilt: number,
		sinkFactor: number,
		isCoreLayer: boolean,
		starterOnly: boolean?
	)
		for gx = minX + 5 + offset, maxX - 5, step do
			for gz = minZ + 5 + offset, maxZ - 5, step do
				if genToken ~= token then
					return
				end

				local px = math.clamp(gx + rng:NextNumber(-step * 0.36, step * 0.36), minX + 3, maxX - 3)
				local pz = math.clamp(gz + rng:NextNumber(-step * 0.36, step * 0.36), minZ + 3, maxZ - 3)
				local nearSpawn = isStarterArea(px, pz)
				local dOpen = openGroundDistance(px, pz)
				if dOpen <= 2.5 or (starterOnly and (not nearSpawn or dOpen > 18)) then
					continue
				end
				local targetH = sampleTargetHeight(px, pz, noiseSeed, minX, maxX, minZ, maxZ)
				if targetH < minRequiredH then
					continue
				end

				local biome = sampleBiome(px, pz, noiseSeed)
				local roll = rng:NextNumber()
				local tierKey = if nearSpawn
					then (if roll < (if starterOnly then 0.7 else 0.4) then "Tier1" else "Tier2")
					else pickBiomeTier(biome, targetH, layerIdx, roll)
				local proto = pickPrototype(rng, tierKey, protos)
				if not proto then
					continue
				end

				local size = computeMoundPieceSize(rng, proto.Name, proto.Size, isCoreLayer)
				if starterOnly then
					size *= math.min(1, 6 / size.Magnitude)
				end
				size *= Config.YARD_TRASH_SIZE_MULTIPLIER
				local halfXZ = math.max(size.X, size.Z) * 0.45
				local halfY = size.Y * 0.5
				local boundsRadius = size.Magnitude * 0.5

				local clampedX = math.clamp(px, minX + boundsRadius, maxX - boundsRadius)
				local clampedZ = math.clamp(pz, minZ + boundsRadius, maxZ - boundsRadius)
				if openGroundDistance(clampedX, clampedZ) <= boundsRadius + 1.2 then
					continue
				end

				local surfY, floorY = sampleSurfaceY(clampedX, clampedZ)
				if layerIdx > 1 and surfY >= floorY + targetH then
					continue
				end

				if halfXZ >= 5 then
					local s1 = sampleSurfaceY(clampedX + halfXZ * 0.45, clampedZ)
					local s2 = sampleSurfaceY(clampedX - halfXZ * 0.45, clampedZ)
					local s3 = sampleSurfaceY(clampedX, clampedZ + halfXZ * 0.45)
					local s4 = sampleSurfaceY(clampedX, clampedZ - halfXZ * 0.45)
					surfY = math.min(surfY, (surfY + s1 + s2 + s3 + s4) * 0.2 + 1.4)
				end

				local placeY = math.max(floorY + halfY * 0.58, surfY + halfY * sinkFactor)
				local normal = sampleSlopeNormal(clampedX, clampedZ, noiseSeed, minX, maxX, minZ, maxZ)

				local piece = proto:Clone()
				piece.Size = size
				piece.CFrame = buildSlopeAlignedCFrame(
					Vector3.new(clampedX, placeY, clampedZ),
					normal,
					slopeBlend,
					rng:NextNumber(0, math.pi * 2),
					rng:NextNumber(-maxTilt, maxTilt),
					rng:NextNumber(-maxTilt, maxTilt)
				)
				piece.Parent = model

				settleSpawnedPiece(piece, floorY, surfaceRP, surfaceOverlap)
				initPieceInstance(piece, layerIdx, floorY, biome, roundSpec.HpScale)
				maybeYield()
			end
		end
	end

	-- Small ground pieces line the hub exits before the larger slopes start.
	tryPlaceLayer(7, 2, 1.6, 1, 0.15, 0.20, 0.75, false, true)

	-- Round 1 has fewer deep layers, but still gets the full mountain skyline.
	local trimmed = roundSpec.Round == 1 and not Config.YARD_FULL_HEIGHT_ROUND1
	tryPlaceLayer(if trimmed then 18 else 16, 0, 2.0, 1, 0.45, 0.25, 0.68, true)
	tryPlaceLayer(if trimmed then 18 else 16, 8, 9.0, 2, 0.60, 0.30, 0.62, true)
	tryPlaceLayer(if trimmed then 19 else 16, 4, 17.5, 3, 0.68, 0.36, 0.60, true)
	tryPlaceLayer(if trimmed then 20 else 17, 11, 26.5, 4, 0.72, 0.46, 0.58, true)
	if not trimmed then
		tryPlaceLayer(17, 3, 36.0, 5, 0.75, 0.58, 0.54, true)
		tryPlaceLayer(18, 10, 46.0, 6, 0.78, 0.65, 0.50, true)
	end
	-- extra stacking passes (every round): a piece only lands where the surface is still under the target
	-- height, so this builds the peaks up without thickening the low ground
	for extra = 1, Config.YARD_EXTRA_PEAK_LAYERS do
		tryPlaceLayer(11, (extra * 5) % 11, Config.YARD_PEAK_LAYER_MIN_TARGET, 6, 0.78, 0.65, Config.YARD_PEAK_LAYER_SINK, true)
	end

	-- Layer 7: Slope-aligned crumpled sheet/strata skin + recognizable small/medium junk scatter
	local SURFACE_SCATTER = if trimmed then 240 else 560
	for _ = 1, SURFACE_SCATTER do
		if genToken ~= token then
			return 0
		end
		local px = rng:NextNumber(minX + 3, maxX - 3)
		local pz = rng:NextNumber(minZ + 3, maxZ - 3)
		local targetH = sampleTargetHeight(px, pz, noiseSeed, minX, maxX, minZ, maxZ)
		if targetH <= 0 or openGroundDistance(px, pz) <= 2.4 then
			continue
		end

		local biome = sampleBiome(px, pz, noiseSeed)
		local r = rng:NextNumber()
		local tierKey = if isStarterArea(px, pz)
			then (if r < 0.6 then "Tier1" else "Tier2")
			else if r < 0.30 then "SlopeStrata" elseif r < 0.68 then "Tier2" else "Tier1"

		local proto = pickPrototype(rng, tierKey, protos)
		if not proto then
			continue
		end
	local size = computeMoundPieceSize(rng, proto.Name, proto.Size, false) * Config.YARD_TRASH_SIZE_MULTIPLIER
		if openGroundDistance(px, pz) <= size.Magnitude * 0.5 + 0.8 then
			continue
		end

		local surfY, floorY = sampleSurfaceY(px, pz)
		local normal = sampleSlopeNormal(px, pz, noiseSeed, minX, maxX, minZ, maxZ)
		local piece = proto:Clone()
		piece.Size = size
		piece.CFrame = buildSlopeAlignedCFrame(
			Vector3.new(px, surfY + size.Y * 0.32, pz),
			normal,
			0.82,
			rng:NextNumber(0, math.pi * 2),
			rng:NextNumber(-0.32, 0.32),
			rng:NextNumber(-0.32, 0.32)
		)
		piece.Parent = model

		settleSpawnedPiece(piece, floorY, surfaceRP, surfaceOverlap)
		initPieceInstance(piece, 7, floorY, biome, roundSpec.HpScale)
		maybeYield()
	end

	-- Recheck the assembled pile from the ground up once all neighboring pieces are present.
	settleYard(token, surfaceRP, surfaceOverlap)
	if genToken ~= token then
		return 0
	end
	totalYardPieces = #piecesList
	brokenYardPieces = 0

	return totalYardPieces
end

-- Spatial-grid radius query (returns unbroken PunchableTrash BaseParts)
-- ===== Void black hole: capture pieces (pulled visually by AbilityService), then break them all at once =====
local lastPunchedAt: { [BasePart]: number } = setmetatable({}, { __mode = "k" }) :: any

-- Takes up to (maxTotal - alreadyTaken) nearest pieces out of play: punches, queries and collapse ignore them.
function TrashService.VoidCapture(center: Vector3, radius: number, alreadyTaken: number, maxTotal: number): { any }
	local recs: { PieceRecord } = {}
	local cands: { ScrapLoopMath.VoidCandidate } = {}
	local now = os.clock()
	local rCell = math.ceil((radius + 16) / GRID_CELL_SIZE)
	local cx0, cz0 = cellCoords(center.X, center.Z)
	for dx = -rCell, rCell do
		for dz = -rCell, rCell do
			local bucket = spatialGrid[packCellKey(cx0 + dx, cz0 + dz)]
			if bucket then
				for _, rec in bucket do
					if not rec.Broken and rec.Part.Parent then
						table.insert(recs, rec)
						table.insert(cands, {
							Dist = (rec.Part.Position - center).Magnitude,
							IsCube = CollectionService:HasTag(rec.Part, "TrashCube"),
							RecentlyHit = now - (lastPunchedAt[rec.Part] or -1e9) < 0.5, -- someone is punching it
						})
					end
				end
			end
		end
	end
	local taken: { any } = {}
	for _, i in ScrapLoopMath.VoidPickTargets(cands, radius, alreadyTaken, maxTotal) do
		local rec = recs[i]
		rec.Broken = true -- out of play while it is being pulled
		if rec.ActiveTween then
			rec.ActiveTween:Cancel()
			rec.ActiveTween = nil
		end
		rec.Part.Anchored = true
		rec.Part.CanCollide = false
		rec.Part.CanQuery = false
		table.insert(taken, rec)
	end
	return taken
end

-- Breaks every captured piece at the hole centre: scrap drops land in one pile, owner gets the credit.
function TrashService.VoidRelease(taken: { any }, center: Vector3, breaker: Player?): (number, number)
	for _, rec in taken do
		rec.Broken = false
	end
	return applyDamageBatch(taken :: { PieceRecord }, 1e6, center, breaker, center)
end

-- Junk rain: drop one piece from fromHeight above the pile at (x, z). It falls through the normal collapse
-- path, so a Barrier field can catch it and collapse damage applies. Does not count toward the yard clear.
function TrashService.DropJunk(x: number, z: number, fromHeight: number): BasePart?
	if not yardModel then
		return nil
	end
	local protos = loadPrototypes()
	local rng = Random.new()
	local proto = pickPrototype(rng, if rng:NextNumber() < 0.5 then "Tier2" else "MoundCore", protos)
	if not proto then
		return nil
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	local targets: { Instance } = { yardModel :: Instance, workspace.Terrain }
	local bp = workspace:FindFirstChild("Baseplate")
	if bp then
		table.insert(targets, bp)
	end
	params.FilterDescendantsInstances = targets
	local groundY = sampleGroundY(x, z)
	local top = workspace:Raycast(Vector3.new(x, groundY + 200, z), Vector3.new(0, -260, 0), params)
	local surfY = if top then math.max(groundY, top.Position.Y) else groundY

	local piece = proto:Clone()
	piece.Size = computeMoundPieceSize(rng, proto.Name, proto.Size, false) * Config.YARD_TRASH_SIZE_MULTIPLIER
	piece.CFrame = CFrame.new(x, surfY + fromHeight, z)
		* CFrame.Angles(rng:NextNumber(-0.4, 0.4), rng:NextNumber(0, math.pi * 2), rng:NextNumber(-0.4, 0.4))
	piece:SetAttribute("JunkRain", true)
	piece.Parent = yardModel
	local rec = initPieceInstance(piece, 7, groundY, nil, 1)
	markDirtyNeighborhood(rec)
	scheduleCollapse()
	return piece
end

-- Break these exact pieces (e.g. trash a Barrier field was holding); unknown or broken parts are skipped
function TrashService.BreakPieces(parts: { BasePart }, damage: number, center: Vector3, breaker: Player?): (number, number)
	local recs: { PieceRecord } = {}
	for _, part in parts do
		local rec = pieceMap[part]
		if rec and not rec.Broken and part.Parent then
			table.insert(recs, rec)
		end
	end
	if #recs == 0 then
		return 0, 0
	end
	return applyDamageBatch(recs, damage, center, breaker, center)
end

function TrashService.QueryRadius(center: Vector3, radius: number): { BasePart }
	local results: { BasePart } = {}
	if radius <= 0 then
		return results
	end

	local rCell = math.ceil((radius + 16) / GRID_CELL_SIZE)
	local cx0, cz0 = cellCoords(center.X, center.Z)
	for dx = -rCell, rCell do
		for dz = -rCell, rCell do
			local bucket = spatialGrid[packCellKey(cx0 + dx, cz0 + dz)]
			if bucket then
				for _, rec in bucket do
					if not rec.Broken and rec.Part.Parent then
						local d = (rec.Part.Position - center).Magnitude
						if d <= radius + rec.HalfXZ then
							table.insert(results, rec.Part)
						end
					end
				end
			end
		end
	end
	return results
end

-- Mass AOE sphere/radius damage API for future skills & abilities (batched VFX/drops + budgeted collapse)
function TrashService.DamageArea(
	center: Vector3,
	radius: number,
	damage: number,
	sourcePos: Vector3?,
	breaker: Player?,
	maxTargets: number?
): (number, number)
	if radius <= 0 or damage <= 0 then
		return 0, 0
	end

	local candidates: { { rec: PieceRecord, distSq: number } } = {}
	local rCell = math.ceil((radius + 16) / GRID_CELL_SIZE)
	local cx0, cz0 = cellCoords(center.X, center.Z)

	for dx = -rCell, rCell do
		for dz = -rCell, rCell do
			local bucket = spatialGrid[packCellKey(cx0 + dx, cz0 + dz)]
			if bucket then
				for _, rec in bucket do
					if not rec.Broken and rec.Part.Parent then
						local hp = (rec.Part:GetAttribute("HP") :: number?) or 0
						if hp > 0 then
							local delta = rec.Part.Position - center
							local d2 = delta.X * delta.X + delta.Y * delta.Y + delta.Z * delta.Z
							local effR = radius + rec.HalfXZ
							if d2 <= effR * effR then
								table.insert(candidates, { rec = rec, distSq = d2 })
							end
						end
					end
				end
			end
		end
	end

	if #candidates == 0 then
		return 0, 0
	end

	if maxTargets and #candidates > maxTargets then
		table.sort(candidates, function(a, b)
			return a.distSq < b.distSq
		end)
	end

	local limit = if maxTargets then math.min(maxTargets, #candidates) else #candidates
	local chosen: { PieceRecord } = table.create(limit)
	for i = 1, limit do
		chosen[i] = candidates[i].rec
	end

	return applyDamageBatch(chosen, damage, sourcePos or center, breaker, center)
end

-- Mass OBB (oriented box) sweep API for future dash/beam/bulldozer abilities
function TrashService.DamageBox(
	boxCF: CFrame,
	boxSize: Vector3,
	damage: number,
	sourcePos: Vector3?,
	breaker: Player?,
	maxTargets: number?
): (number, number)
	if damage <= 0 then
		return 0, 0
	end

	local half = boxSize * 0.5
	local boundR = half.Magnitude
	local center = boxCF.Position
	local rCell = math.ceil((boundR + 16) / GRID_CELL_SIZE)
	local cx0, cz0 = cellCoords(center.X, center.Z)

	local candidates: { { rec: PieceRecord, distSq: number } } = {}
	for dx = -rCell, rCell do
		for dz = -rCell, rCell do
			local bucket = spatialGrid[packCellKey(cx0 + dx, cz0 + dz)]
			if bucket then
				for _, rec in bucket do
					if not rec.Broken and rec.Part.Parent then
						local hp = (rec.Part:GetAttribute("HP") :: number?) or 0
						if hp > 0 then
							local localPt = boxCF:PointToObjectSpace(rec.Part.Position)
							local pad = rec.HalfXZ * 0.65
							if math.abs(localPt.X) <= half.X + pad
								and math.abs(localPt.Y) <= half.Y + rec.HalfY
								and math.abs(localPt.Z) <= half.Z + pad
							then
								local d = rec.Part.Position - center
								table.insert(candidates, { rec = rec, distSq = d.X * d.X + d.Y * d.Y + d.Z * d.Z })
							end
						end
					end
				end
			end
		end
	end

	if #candidates == 0 then
		return 0, 0
	end

	if maxTargets and #candidates > maxTargets then
		table.sort(candidates, function(a, b)
			return a.distSq < b.distSq
		end)
	end

	local limit = if maxTargets then math.min(maxTargets, #candidates) else #candidates
	local chosen: { PieceRecord } = table.create(limit)
	for i = 1, limit do
		chosen[i] = candidates[i].rec
	end

	return applyDamageBatch(chosen, damage, sourcePos or center, breaker, center)
end

function TrashService.FindNearestPiece(pos: Vector3, maxRadius: number): BasePart?
	local best: BasePart? = nil
	local bestDist = maxRadius
	local cx0, cz0 = cellCoords(pos.X, pos.Z)
	local maxRing = math.ceil(maxRadius / GRID_CELL_SIZE)

	for ring = 0, maxRing do
		if ring > 0 and (ring - 1) * GRID_CELL_SIZE > bestDist then
			break
		end
		for dx = -ring, ring do
			for dz = -ring, ring do
				if ring == 0 or math.abs(dx) == ring or math.abs(dz) == ring then
					local bucket = spatialGrid[packCellKey(cx0 + dx, cz0 + dz)]
					if bucket then
						for _, rec in bucket do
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
					end
				end
			end
		end
	end

	return best
end

function TrashService.HitTrashPiece(
	player: Player?,
	targetInstance: BasePart,
	fxPos: Vector3,
	sourcePos: Vector3,
	damage: number,
	cleaveCount: number,
	cleaveRadius: number,
	chainEveryNHits: number
): boolean
	local rec = pieceMap[targetInstance]
	if not rec or rec.Broken or not targetInstance.Parent then
		return false
	end

	damagePiece(targetInstance, damage, sourcePos, player)

	local triggeredChain = false
	if player then
		local bState = playerBreakState[player]
		if not bState then
			bState = { Combo = 0, LastBreakAt = 0, HitCounter = 0 }
			playerBreakState[player] = bState
		end
		bState.HitCounter += 1
		if chainEveryNHits > 0 and bState.HitCounter % chainEveryNHits == 0 then
			triggeredChain = true
			TrashService.DamageArea(fxPos, 13.0, math.max(2, math.round(damage * 0.9)), sourcePos, player, 6)
		end
	end

	if not triggeredChain and cleaveCount > 0 then
		-- Spatial-grid splash lookup instead of scanning the entire yard
		local rCell = math.ceil((cleaveRadius + 16) / GRID_CELL_SIZE)
		local cx0, cz0 = cellCoords(fxPos.X, fxPos.Z)
		local maxDistSq = cleaveRadius * cleaveRadius
		local neighbors: { { rec: PieceRecord, distSq: number } } = {}

		for dx = -rCell, rCell do
			for dz = -rCell, rCell do
				local bucket = spatialGrid[packCellKey(cx0 + dx, cz0 + dz)]
				if bucket then
					for _, cand in bucket do
						if not cand.Broken and cand.Part ~= targetInstance and cand.Part.Parent then
							local delta = cand.Part.Position - fxPos
							local d2 = delta.X * delta.X + delta.Y * delta.Y + delta.Z * delta.Z
							if d2 <= maxDistSq then
								table.insert(neighbors, { rec = cand, distSq = d2 })
							end
						end
					end
				end
			end
		end

		if #neighbors > 0 then
			table.sort(neighbors, function(a, b)
				return a.distSq < b.distSq
			end)

			local splashDmg = math.max(1, math.floor(damage * 0.75))
			local cleaveLimit = math.min(cleaveCount, #neighbors)
			local splashTargets: { PieceRecord } = table.create(cleaveLimit)
			for idx = 1, cleaveLimit do
				splashTargets[idx] = neighbors[idx].rec
			end
			applyDamageBatch(splashTargets, splashDmg, sourcePos, player, fxPos)
		end
	end

	return true
end

function TrashService.Init()
	Players.PlayerRemoving:Connect(function(player: Player)
		lastCollapseHitAt[player] = nil
	end)
	ensureTrashFolder()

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

	Network.PunchHit.listen(function(data, player: Player)
		if player:GetAttribute("DataLoaded") ~= true then
			return
		end
		local targetInstance = data.target
		local hitPos = data.position
		local rawIsBarrage = data.barrage
		if typeof(targetInstance) ~= "Instance" then
			return
		end

		local stats = UpgradeConfig.GetPlayerStats(player)
		if stats.PrimaryMode == "Projectile" then
			return
		end
		local isBarrage = (rawIsBarrage == true)
			and player:GetAttribute("AbilityActive") == true -- AbilityService owns the window
			and UpgradeConfig.GetEquippedClass(player) == "Fighter"
		local effectiveCooldown = if isBarrage then stats.BarrageCooldown else stats.PunchCooldown
		local now = os.clock()
		if lastPunchTime[player] and now - lastPunchTime[player] < effectiveCooldown * 0.72 then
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
			Network.TrashDamaged.sendToList({
				target = targetInstance,
				hp = 1,
				maxHp = 1,
				position = targetInstance.Position,
				trashType = "TrashCube",
				direction = pushDir,
			}, NetworkAudience.GetPlayers())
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

			lastPunchedAt[targetInstance] = os.clock()
			local damage = if isBarrage
				then ScrapLoopMath.BarrageHitDamage(stats.PunchDamage, Config.BARRAGE_DAMAGE_MULT)
				else stats.PunchDamage
			TrashService.HitTrashPiece(
				player,
				targetInstance,
				fxPos,
				root.Position,
				damage,
				stats.PunchCleaveCount + (if isBarrage then stats.BarrageCleaveBonus else 0),
				stats.PunchCleaveRadius,
				stats.ChainEveryNHits
			)
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		lastPunchTime[player] = nil
		playerBreakState[player] = nil
	end)
end

return TrashService
