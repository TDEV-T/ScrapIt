--!strict

local CollectionService = game:GetService("CollectionService")
local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local ScrapLoopMath = require(Shared:WaitForChild("ScrapLoopMath"))
local TrashTypes = require(Shared:WaitForChild("TrashTypes"))
local UpgradeConfig = require(Shared:WaitForChild("UpgradeConfig"))

local FirstPersonView = require(script.Parent:WaitForChild("FirstPersonView"))
local SfxPlayer = require(script.Parent:WaitForChild("SfxPlayer"))

local SPARK_TEXTURE = "rbxassetid://130393627592207"
local STAR_TEXTURE = "rbxassetid://108734899748242"
local DUST_TEXTURE = "rbxassetid://118454347940956"

local HIT_BEAT_DELAY = 0.065
local HITFX_POOL_SIZE = 8
local MAX_ACTIVE_DEBRIS = 18
local MAX_ACTIVE_POPUPS = 10

local CUTE_HIT_WORDS = { "BONK!", "BOOP!", "TAP!", "POW!" }
local CUTE_BREAK_WORDS = { "POP!", "CRUNCH!", "YAY!", "NICE!" }
local ORA_BARRAGE_WORDS = { "ORA!", "ORA!", "ORAA!", "POW!" }
local CANDY_COLORS = {
	Color3.fromRGB(255, 214, 92),  -- Sunny gold
	Color3.fromRGB(255, 146, 178), -- Candy pink
	Color3.fromRGB(132, 240, 206), -- Fresh mint
	Color3.fromRGB(164, 218, 255), -- Sky pastel
	Color3.fromRGB(255, 192, 118), -- Apricot peach
}

type HitFXSlot = {
	Anchor: Part,
	Star: ParticleEmitter,
	Sparks: ParticleEmitter,
	ArcSparks: ParticleEmitter,
	Dust: ParticleEmitter,
	Chips: ParticleEmitter,
	Light: PointLight,
}

type CachedPart = {
	Part: BasePart,
	BaseSize: Vector3,
	LocalCF: CFrame,
}

local localPlayer = Players.LocalPlayer
local PunchController = {}

local lastPunchTime = 0
local lastServerPunchTime = 0
local lastSwingTime = 0
local lastSwingHeavy = false
local breakCombo = 0
local lastBreakAt = 0
local barrageHoldCount = 0
local isBarrageActive = false

local vfxPool: { HitFXSlot } = {}
local vfxPoolIdx = 1
local activeDebrisCount = 0
local activePopupCount = 0
local lastPopupAt = 0
local lastRingAt = 0

local function buildRaycastParams(): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local excludes: { Instance } = {}

	if localPlayer.Character then
		table.insert(excludes, localPlayer.Character)
	end
	local cam = workspace.CurrentCamera
	if cam then
		local vm = cam:FindFirstChild("FPSViewModel")
		if vm then
			table.insert(excludes, vm)
		end
	end
	local scrapDrops = workspace:FindFirstChild("ScrapDrops")
	if scrapDrops then
		table.insert(excludes, scrapDrops)
	end
	local trashSpawns = workspace:FindFirstChild("TrashSpawns")
	if trashSpawns then
		table.insert(excludes, trashSpawns)
	end
	local vfxFolder = workspace:FindFirstChild("ClientVFXPool")
	if vfxFolder then
		table.insert(excludes, vfxFolder)
	end
	params.FilterDescendantsInstances = excludes
	return params
end

local function resolvePunchTarget(hitInst: Instance?): (Instance?, string?)
	if not hitInst then
		return nil, nil
	end
	if CollectionService:HasTag(hitInst, "TrashCube") then
		return hitInst, "Cube"
	end
	if CollectionService:HasTag(hitInst, "PunchableTrash") then
		return hitInst, "Trash"
	end
	local model = if hitInst:IsA("Model") then hitInst else hitInst:FindFirstAncestorWhichIsA("Model")
	if model and CollectionService:HasTag(model, "PunchableTrash") then
		return model, "Trash"
	end
	return nil, nil
end

function PunchController.GetHoveredTrash(): Instance?
	local cam = workspace.CurrentCamera
	if not cam then
		return nil
	end
	local params = buildRaycastParams()
	local origin = cam.CFrame.Position
	local look = cam.CFrame.LookVector
	local result = workspace:Raycast(origin, look * (Config.PUNCH_RANGE + 2), params)
	if not result or not resolvePunchTarget(result.Instance) then
		local backOrigin = origin - look * 0.4
		result = workspace:Spherecast(backOrigin, 0.45, look * (Config.PUNCH_RANGE + 2.4), params)
	end
	if not result then
		return nil
	end
	local target, kind = resolvePunchTarget(result.Instance)
	if kind == "Trash" and target then
		return target
	end
	return nil
end

local function createHitFXSlot(parent: Instance, idx: number): HitFXSlot
	local anchor = Instance.new("Part")
	anchor.Name = "HitFX_" .. tostring(idx)
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.CastShadow = false
	anchor.Parent = parent

	local attach = Instance.new("Attachment")
	attach.Parent = anchor

	local star = Instance.new("ParticleEmitter")
	star.Name = "ImpactStar"
	star.Texture = STAR_TEXTURE
	star.LockedToPart = true
	star.LightInfluence = 0.25
	star.ZOffset = 0.45
	star.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.15),
		NumberSequenceKeypoint.new(0.45, 0.5),
		NumberSequenceKeypoint.new(1, 1),
	})
	star.Lifetime = NumberRange.new(0.08, 0.12)
	star.Speed = NumberRange.new(0, 0)
	star.Rotation = NumberRange.new(0, 360)
	star.RotSpeed = NumberRange.new(-140, 140)
	star.Enabled = false
	star.Parent = attach

	local sparks = Instance.new("ParticleEmitter")
	sparks.Name = "Sparks"
	sparks.Texture = SPARK_TEXTURE
	sparks.Orientation = Enum.ParticleOrientation.VelocityParallel
	sparks.LightInfluence = 0.15
	sparks.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 244, 170)),
		ColorSequenceKeypoint.new(0.45, Color3.fromRGB(255, 158, 194)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(132, 242, 208)),
	})
	sparks.Squash = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(1, 0.05),
	})
	sparks.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.05),
		NumberSequenceKeypoint.new(0.7, 0.3),
		NumberSequenceKeypoint.new(1, 1),
	})
	sparks.Lifetime = NumberRange.new(0.18, 0.32)
	sparks.SpreadAngle = Vector2.new(95, 95)
	sparks.Drag = 5.5
	sparks.Acceleration = Vector3.new(0, -20, 0)
	sparks.Enabled = false
	sparks.Parent = attach

	local arcSparks = Instance.new("ParticleEmitter")
	arcSparks.Name = "ArcSparks"
	arcSparks.Texture = STAR_TEXTURE
	arcSparks.LightEmission = 0.45
	arcSparks.LightInfluence = 0.15
	arcSparks.Color = ColorSequence.new(Color3.fromRGB(255, 224, 108), Color3.fromRGB(255, 154, 198))
	arcSparks.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.34),
		NumberSequenceKeypoint.new(0.5, 0.24),
		NumberSequenceKeypoint.new(1, 0),
	})
	arcSparks.Rotation = NumberRange.new(0, 360)
	arcSparks.RotSpeed = NumberRange.new(-180, 180)
	arcSparks.Lifetime = NumberRange.new(0.18, 0.30)
	arcSparks.Speed = NumberRange.new(10, 22)
	arcSparks.SpreadAngle = Vector2.new(105, 105)
	arcSparks.Drag = 5.5
	arcSparks.Acceleration = Vector3.new(0, -8, 0)
	arcSparks.Enabled = false
	arcSparks.Parent = attach

	local dust = Instance.new("ParticleEmitter")
	dust.Name = "DustPuff"
	dust.Texture = DUST_TEXTURE
	dust.LightEmission = 0.04
	dust.LightInfluence = 0.9
	dust.Lifetime = NumberRange.new(0.24, 0.45)
	dust.SpreadAngle = Vector2.new(115, 115)
	dust.Drag = 4.5
	dust.Acceleration = Vector3.new(0, 3.5, 0)
	dust.Rotation = NumberRange.new(0, 360)
	dust.RotSpeed = NumberRange.new(-90, 90)
	dust.Enabled = false
	dust.Parent = attach

	local chips = Instance.new("ParticleEmitter")
	chips.Name = "DebrisChips"
	chips.Texture = SPARK_TEXTURE
	chips.LightEmission = 0
	chips.LightInfluence = 1
	chips.Squash = NumberSequence.new(-0.35)
	chips.Lifetime = NumberRange.new(0.26, 0.48)
	chips.SpreadAngle = Vector2.new(95, 95)
	chips.Drag = 2.0
	chips.Acceleration = Vector3.new(0, -52, 0)
	chips.Rotation = NumberRange.new(0, 360)
	chips.RotSpeed = NumberRange.new(-320, 320)
	chips.Enabled = false
	chips.Parent = attach

	local flashLight = Instance.new("PointLight")
	flashLight.Brightness = 0
	flashLight.Range = 5
	flashLight.Parent = anchor

	return {
		Anchor = anchor,
		Star = star,
		Sparks = sparks,
		ArcSparks = arcSparks,
		Dust = dust,
		Chips = chips,
		Light = flashLight,
	}
end

local function ensureVFXPool()
	if #vfxPool > 0 then
		return
	end
	local folder = workspace:FindFirstChild("ClientVFXPool")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "ClientVFXPool"
		folder.Parent = workspace
	end
	for i = 1, HITFX_POOL_SIZE do
		table.insert(vfxPool, createHitFXSlot(folder, i))
	end
end

local function spawnHitParticles(position: Vector3, trashType: string?, isBreak: boolean, hitDir: Vector3?, isHeavy: boolean?)
	ensureVFXPool()
	local slot = vfxPool[vfxPoolIdx]
	vfxPoolIdx = (vfxPoolIdx % #vfxPool) + 1

	local def = if trashType then TrashTypes[trashType] else nil
	local safeDef = if typeof(def) == "table" then def else nil
	local isCardboard = (trashType == "CardboardBox")
	local mult = (if isBreak then 1.85 else 1.0) * (if isHeavy then 1.25 else 1.0)

	local forward = if hitDir and hitDir.Magnitude > 0.01 then hitDir.Unit else Vector3.new(0, 0, -1)
	slot.Anchor.CFrame = CFrame.lookAt(position, position - forward)

	-- 1. Playful Pastel/Amber Starburst + Light pulse
	slot.Star.LightEmission = 0.38
	slot.Star.Color = ColorSequence.new(
		Color3.fromRGB(255, 236, 148),
		if isBreak then Color3.fromRGB(255, 152, 198) else Color3.fromRGB(255, 188, 92)
	)
	slot.Star.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.28 * mult),
		NumberSequenceKeypoint.new(0.35, 1.25 * mult),
		NumberSequenceKeypoint.new(1, 0),
	})
	slot.Star:Emit(1)

	slot.Light.Color = if isBreak then Color3.fromRGB(255, 185, 210) else Color3.fromRGB(255, 212, 128)
	slot.Light.Brightness = (if isCardboard then 0.85 else 1.25) * mult
	slot.Light.Range = 5.5 * mult
	TweenService:Create(
		slot.Light,
		TweenInfo.new(0.11, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Brightness = 0, Range = 1 }
	):Play()

	-- 2. Candy confetti sparkles
	slot.Sparks.LightEmission = 0.35
	slot.Sparks.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.22 * (if isHeavy then 1.15 else 1)),
		NumberSequenceKeypoint.new(0.5, 0.20),
		NumberSequenceKeypoint.new(1, 0),
	})
	slot.Sparks.Speed = NumberRange.new(10 * (if isBreak then 1.2 else 1), 24 * (if isBreak then 1.25 else 1))
	slot.Sparks:Emit(if isBreak then 10 else 6)

	-- 3. Floating pastel star pops on hits/breaks
	slot.ArcSparks:Emit(if isBreak then 6 else if isHeavy then 4 else 2)

	-- 4. Soft creamy puff cloud (no murky soot)
	slot.Dust.Color = ColorSequence.new(
		Color3.fromRGB(255, 246, 224),
		Color3.fromRGB(255, 222, 178)
	)
	slot.Dust.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.45 * mult),
		NumberSequenceKeypoint.new(0.45, 1.35 * mult),
		NumberSequenceKeypoint.new(1, 2.05 * mult),
	})
	slot.Dust.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, if isBreak then 0.28 else 0.42),
		NumberSequenceKeypoint.new(0.55, 0.62),
		NumberSequenceKeypoint.new(1, 1),
	})
	slot.Dust.Speed = NumberRange.new(4, 11 * mult)
	slot.Dust:Emit(if isBreak then 16 else 6)

	-- 5. Playful Candy/Palette Debris Chips
	local chipColor = CANDY_COLORS[math.random(1, #CANDY_COLORS)]
	local accentColor = if safeDef then safeDef.AccentColor else Color3.fromRGB(255, 224, 130)
	slot.Chips.Color = ColorSequence.new(chipColor, accentColor)
	slot.Chips.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, if isBreak then 0.24 else 0.16),
		NumberSequenceKeypoint.new(0.8, 0.10),
		NumberSequenceKeypoint.new(1, 0),
	})
	slot.Chips.Speed = NumberRange.new(10, 22 * (if isBreak then 1.2 else 1))
	slot.Chips:Emit(if isBreak then 14 else 6)
end

local function spawnCuteShockRing(position: Vector3, color: Color3, maxRadius: number)
	local now = os.clock()
	if now - lastRingAt < 0.08 then
		return
	end
	lastRingAt = now

	local folder = workspace:FindFirstChild("ClientVFXPool")
	if not folder then
		return
	end

	local ring = Instance.new("Part")
	ring.Name = "CuteShockRing"
	ring.Shape = Enum.PartType.Cylinder
	ring.Material = Enum.Material.SmoothPlastic
	ring.Color = color
	ring.Transparency = 0.25
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CanTouch = false
	ring.CastShadow = false
	ring.Size = Vector3.new(0.14, 1.4, 1.4)
	ring.CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90))
	ring.Parent = folder

	local tw = TweenService:Create(
		ring,
		TweenInfo.new(0.24, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = Vector3.new(0.06, maxRadius * 2, maxRadius * 2), Transparency = 1 }
	)
	tw:Play()
	tw.Completed:Connect(function()
		if ring.Parent then
			ring:Destroy()
		end
	end)
end

local function spawnCuteHitPopup(position: Vector3, isBreak: boolean, comboCount: number, isBarrage: boolean?)
	local now = os.clock()
	local minGap = if isBarrage then 0.065 elseif isBreak then 0.08 else 0.12
	if activePopupCount >= MAX_ACTIVE_POPUPS or (now - lastPopupAt < minGap) then
		return
	end
	lastPopupAt = now

	local folder = workspace:FindFirstChild("ClientVFXPool")
	if not folder then
		return
	end
	activePopupCount += 1

	local anchor = Instance.new("Part")
	anchor.Name = "CutePopupAnchor"
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.Transparency = 1
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Position = position + Vector3.new((math.random() - 0.5) * 1.4, 1.4, (math.random() - 0.5) * 1.4)
	anchor.Parent = folder

	local bbg = Instance.new("BillboardGui")
	bbg.Size = UDim2.fromOffset(110, 42)
	bbg.AlwaysOnTop = true
	bbg.MaxDistance = 48
	bbg.Parent = anchor

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.Arcade
	lbl.TextScaled = true
	lbl.TextTransparency = 0
	lbl.TextStrokeTransparency = 0.15
	lbl.TextStrokeColor3 = Color3.fromRGB(28, 16, 10)
	if isBarrage then
		lbl.Text = ORA_BARRAGE_WORDS[math.random(1, #ORA_BARRAGE_WORDS)]
		lbl.TextColor3 = if math.random() > 0.4 then Color3.fromRGB(255, 168, 72) else Color3.fromRGB(255, 236, 118)
	elseif isBreak and comboCount >= 3 then
		lbl.Text = "COMBO x" .. tostring(comboCount) .. "!"
		lbl.TextColor3 = Color3.fromRGB(255, 168, 214)
	elseif isBreak then
		lbl.Text = CUTE_BREAK_WORDS[math.random(1, #CUTE_BREAK_WORDS)]
		lbl.TextColor3 = Color3.fromRGB(152, 255, 204)
	else
		lbl.Text = CUTE_HIT_WORDS[math.random(1, #CUTE_HIT_WORDS)]
		lbl.TextColor3 = Color3.fromRGB(255, 224, 106)
	end
	lbl.Parent = bbg

	local twMove = TweenService:Create(
		anchor,
		TweenInfo.new(0.46, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ Position = anchor.Position + Vector3.new(0, 2.3, 0) }
	)
	local twFade = TweenService:Create(
		lbl,
		TweenInfo.new(0.46, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
		{ TextTransparency = 1, TextStrokeTransparency = 1 }
	)
	twMove:Play()
	twFade:Play()
	twFade.Completed:Connect(function()
		if anchor.Parent then
			anchor:Destroy()
		end
		activePopupCount = math.max(0, activePopupCount - 1)
	end)
end

local function spawnBreakDebris(position: Vector3, trashType: string?, hitDir: Vector3?, hitTarget: Instance?)
	local folder = workspace:FindFirstChild("ClientVFXPool")
	if not folder then
		return
	end
	local def = if trashType then TrashTypes[trashType] else nil
	local safeDef = if typeof(def) == "table" then def else nil
	local baseColor = if safeDef then safeDef.Color else Color3.fromRGB(110, 96, 82)
	local accentColor = if safeDef then safeDef.AccentColor else Color3.fromRGB(78, 76, 72)
	local mat = if safeDef then safeDef.Material else Enum.Material.CorrodedMetal
	if hitTarget and hitTarget:IsA("BasePart") and not hitTarget:IsA("MeshPart") then
		baseColor = hitTarget.Color
		mat = hitTarget.Material
	elseif hitTarget and hitTarget:IsA("BasePart") then
		local nm = hitTarget.Name
		if string.find(nm, "Blue") then
			baseColor = Color3.fromRGB(58, 92, 125)
		elseif string.find(nm, "Red") then
			baseColor = Color3.fromRGB(132, 54, 46)
		elseif string.find(nm, "Green") then
			baseColor = Color3.fromRGB(62, 98, 66)
		elseif string.find(nm, "Orange") then
			baseColor = Color3.fromRGB(148, 86, 44)
		elseif string.find(nm, "Crate") then
			baseColor = Color3.fromRGB(132, 102, 68)
			mat = Enum.Material.WoodPlanks
		elseif string.find(nm, "Tire") then
			baseColor = Color3.fromRGB(48, 48, 52)
			mat = Enum.Material.Rubber
		end
	end
	local forward = if hitDir and hitDir.Magnitude > 0.01 then hitDir.Unit else Vector3.new(0, 0, -1)

	local count = 4
	for i = 1, count do
		if activeDebrisCount >= MAX_ACTIVE_DEBRIS then
			break
		end
		activeDebrisCount += 1

		local shard = Instance.new("Part")
		shard.Name = "BreakShard"
		shard.Size = Vector3.new(
			0.45 + math.random() * 0.45,
			0.14 + math.random() * 0.12,
			0.45 + math.random() * 0.55
		)
		shard.Material = mat
		shard.Color = if i % 2 == 0 then baseColor else accentColor
		shard.CanCollide = true
		shard.CanQuery = false
		shard.CanTouch = false
		shard.CastShadow = false
		shard.CFrame = CFrame.new(position + Vector3.new((math.random() - 0.5) * 1.4, math.random() * 0.9, (math.random() - 0.5) * 1.4))
			* CFrame.Angles(math.random() * 3, math.random() * 3, math.random() * 3)
		shard.Parent = folder

		local spread = Vector3.new(math.random() - 0.5, 0, math.random() - 0.5) * 16
		shard.AssemblyLinearVelocity = forward * (10 + math.random() * 10) + Vector3.new(0, 12 + math.random() * 8, 0) + spread
		shard.AssemblyAngularVelocity = Vector3.new(
			(math.random() - 0.5) * 20,
			(math.random() - 0.5) * 20,
			(math.random() - 0.5) * 20
		)

		task.delay(0.75, function()
			if not shard.Parent then
				activeDebrisCount = math.max(0, activeDebrisCount - 1)
				return
			end
			local tw = TweenService:Create(
				shard,
				TweenInfo.new(0.32, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
				{ Size = Vector3.new(0.05, 0.05, 0.05), Transparency = 1 }
			)
			tw:Play()
			tw.Completed:Connect(function()
				if shard.Parent then
					shard:Destroy()
				end
				activeDebrisCount = math.max(0, activeDebrisCount - 1)
			end)
		end)
	end
end

local originalPivots: { [Instance]: CFrame } = {}
local cachedModelParts: { [Instance]: { CachedPart } } = {}
local cachedFallEpoch: { [Instance]: number } = {}
local shakeTokens: { [Instance]: number } = {}

local function stopTrashReaction(target: Instance)
	shakeTokens[target] = (shakeTokens[target] or 0) + 1
	local basePivot = originalPivots[target]
	local partsList = cachedModelParts[target]
	if basePivot and partsList then
		for _, cp in partsList do
			if cp.Part.Parent then
				cp.Part.Size = cp.BaseSize
				cp.Part.CFrame = basePivot * cp.LocalCF
			end
		end
	end
end

local function reactTrashTarget(target: Instance, punchDir: Vector3?, isHeavy: boolean?)
	if (not target:IsA("Model") and not target:IsA("BasePart")) or not target.Parent then
		return
	end

	local fallEpoch = (target:GetAttribute("FallEpoch") :: number?) or 0
	if not originalPivots[target] or cachedFallEpoch[target] ~= fallEpoch then
		local base: CFrame
		local partsList: { CachedPart } = {}
		if target:IsA("BasePart") then
			base = target.CFrame
			table.insert(partsList, {
				Part = target,
				BaseSize = target.Size,
				LocalCF = CFrame.identity,
			})
		elseif target:IsA("Model") then
			base = target:GetPivot()
			for _, desc in target:GetDescendants() do
				if desc:IsA("BasePart") then
					table.insert(partsList, {
						Part = desc,
						BaseSize = desc.Size,
						LocalCF = base:ToObjectSpace(desc.CFrame),
					})
				end
			end
		else
			return
		end

		local firstCache = (originalPivots[target] == nil)
		originalPivots[target] = base
		cachedModelParts[target] = partsList
		cachedFallEpoch[target] = fallEpoch

		if firstCache then
			target.Destroying:Connect(function()
				originalPivots[target] = nil
				cachedModelParts[target] = nil
				cachedFallEpoch[target] = nil
				shakeTokens[target] = nil
			end)
		end
	end

	local token = (shakeTokens[target] or 0) + 1
	shakeTokens[target] = token
	local basePivot = originalPivots[target]
	local partsList = cachedModelParts[target] or {}
	local knockWorld = if punchDir and punchDir.Magnitude > 0.01 then punchDir.Unit else Vector3.new(0, 0, -1)
	local power = if isHeavy then 1.35 else 1.0
	local localKnock = basePivot:VectorToObjectSpace(knockWorld) * (0.48 * power)
	local peakSquash = if isHeavy then 0.30 else 0.22

	task.spawn(function()
		local duration = 0.28
		local elapsed = 0
		while elapsed < duration and target.Parent and shakeTokens[target] == token do
			if ((target:GetAttribute("FallEpoch") :: number?) or 0) ~= fallEpoch then
				-- Piece started collapsing on server; restore size and let server collapse tween drive CFrame
				for _, cp in partsList do
					if cp.Part.Parent then
						cp.Part.Size = cp.BaseSize
					end
				end
				return
			end
			elapsed += RunService.RenderStepped:Wait()
			if not target.Parent or shakeTokens[target] ~= token then
				return
			end
			if ((target:GetAttribute("FallEpoch") :: number?) or 0) ~= fallEpoch then
				for _, cp in partsList do
					if cp.Part.Parent then
						cp.Part.Size = cp.BaseSize
					end
				end
				return
			end
			local progress = math.clamp(elapsed / duration, 0, 1)
			local decay = (1 - progress) * (1 - progress)
			local jolt = math.sin(math.min(1, progress * 2.0) * math.pi) * (1 - progress * 0.55)
			local wave = math.sin(elapsed * 38)
			local ox = wave * 0.24 * decay + localKnock.X * jolt
			local oy = math.abs(math.cos(elapsed * 32)) * 0.22 * decay
			local oz = math.cos(elapsed * 34) * 0.14 * decay + localKnock.Z * jolt
			local tiltZ = wave * math.rad(12) * decay - localKnock.X * math.rad(16) * jolt
			local tiltX = math.cos(elapsed * 36) * math.rad(9) * decay + localKnock.Z * math.rad(16) * jolt

			-- Joyful bouncy jelly squash & stretch
			local squash = peakSquash * math.exp(-9 * elapsed) * math.cos(elapsed * 26)
			local sy = math.clamp(1 - squash, 0.68, 1.24)
			local sxz = 1 / math.sqrt(sy)

			local dynamicPivot = basePivot * CFrame.new(ox, oy, oz) * CFrame.Angles(tiltX, 0, tiltZ)
			for _, cp in partsList do
				if cp.Part.Parent then
					local bs = cp.BaseSize
					if cp.Part:IsA("Part") and cp.Part.Shape == Enum.PartType.Cylinder then
						cp.Part.Size = Vector3.new(bs.X * sy, bs.Y * sxz, bs.Z * sxz)
					else
						cp.Part.Size = Vector3.new(bs.X * sxz, bs.Y * sy, bs.Z * sxz)
					end
					local p = cp.LocalCF.Position
					local scaledLocal = CFrame.new(p.X * sxz, p.Y * sy, p.Z * sxz) * (cp.LocalCF - cp.LocalCF.Position)
					cp.Part.CFrame = dynamicPivot * scaledLocal
				end
			end
		end

		if target.Parent and shakeTokens[target] == token then
			for _, cp in partsList do
				if cp.Part.Parent then
					cp.Part.Size = cp.BaseSize
					cp.Part.CFrame = basePivot * cp.LocalCF
				end
			end
		end
	end)
end

local function flashTrashModel(target: Instance)
	local existing = target:FindFirstChild("HitFlash")
	if existing then
		existing:Destroy()
	end

	local highlight = Instance.new("Highlight")
	highlight.Name = "HitFlash"
	highlight.FillColor = Color3.fromRGB(255, 255, 255)
	highlight.FillTransparency = 0.25
	highlight.OutlineColor = Color3.fromRGB(255, 210, 90)
	highlight.OutlineTransparency = 0
	highlight.Parent = target

	TweenService:Create(
		highlight,
		TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ FillTransparency = 1, OutlineTransparency = 1 }
	):Play()

	task.delay(0.18, function()
		if highlight.Parent then
			highlight:Destroy()
		end
	end)
end

-- Cartoon outline on the trash piece the crosshair can punch: an inverted-hull mesh (faces reversed,
-- pushed out along its normals) so only the shell around the silhouette shows. Meshes come from
-- ReplicatedStorage.OutlineMeshes ("<PieceName>_Outline"); one clone is reused per piece type.
local OUTLINE_REFRESH = 0.05
local outlineClones: { [string]: MeshPart } = {}
local outlineActive: MeshPart? = nil
local outlineTarget: BasePart? = nil
local lastAimCheck = 0

local function getOutlineClone(pieceName: string): MeshPart?
	local cached = outlineClones[pieceName]
	if cached then
		return cached
	end
	local folder = ReplicatedStorage:FindFirstChild("OutlineMeshes")
	local source = folder and folder:FindFirstChild(pieceName .. "_Outline")
	if not source or not source:IsA("MeshPart") then
		return nil
	end
	local clone = source:Clone()
	clone.Name = "AimOutline"
	outlineClones[pieceName] = clone
	return clone
end

local function placeOutline()
	local clone, target = outlineActive, outlineTarget
	if not clone or not target or not target.Parent then
		return
	end
	local base = clone:GetAttribute("BaseSize")
	local scale = if typeof(base) == "Vector3" then target.Size / (base :: Vector3) else Vector3.one
	clone.Size = (clone:GetAttribute("OutlineSize") :: Vector3) * scale
	clone.CFrame = target.CFrame
end

local function setOutlineTarget(target: BasePart?)
	if target == outlineTarget and (outlineActive ~= nil or target == nil) then
		return
	end
	if outlineActive then
		outlineActive.Parent = nil
		outlineActive = nil
	end
	outlineTarget = target
	if not target then
		return
	end
	local clone = getOutlineClone(target.Name)
	if not clone then
		return
	end
	if not clone:GetAttribute("OutlineSize") then
		clone:SetAttribute("OutlineSize", clone.Size)
	end
	outlineActive = clone
	clone.Parent = workspace.CurrentCamera
end

local function updateAimOutline()
	local now = os.clock()
	if now - lastAimCheck >= OUTLINE_REFRESH then
		lastAimCheck = now
		local target: Instance? = nil
		if not localPlayer:GetAttribute("ShopOpen") and not localPlayer:GetAttribute("CursorFree") then
			target = PunchController.GetHoveredTrash()
			if target and (target:GetAttribute("Broken") or not target:IsA("BasePart")) then
				target = nil
			end
		end
		setOutlineTarget(target :: BasePart?)
	end
	placeOutline() -- every frame: pieces tween while the pile collapses
end

function PunchController.ResetPunchHold()
	barrageHoldCount = 0
	if isBarrageActive then
		isBarrageActive = false
		FirstPersonView.SetBarrageActive(false)
		localPlayer:SetAttribute("BarrageActive", false)
	end
end

function PunchController.PerformPunch(customOrigin: Vector3?, customDir: Vector3?, isHolding: boolean?)
	if localPlayer:GetAttribute("ShopOpen") then
		PunchController.ResetPunchHold()
		return
	end
	if not isHolding then
		PunchController.ResetPunchHold()
	end

	local stats = UpgradeConfig.GetPlayerStats(localPlayer)
	local nextHoldCount = if isHolding then barrageHoldCount + 1 else 0
	local willBarrage = ScrapLoopMath.IsBarrageActiveFromHold(
		stats.BarrageUnlocked,
		isHolding == true,
		nextHoldCount,
		stats.BarrageRampHits
	)
	local cadence = if willBarrage then stats.BarrageVisualInterval else stats.PunchCooldown
	local now = os.clock()
	if now - lastPunchTime < cadence then
		return
	end
	lastPunchTime = now
	barrageHoldCount = nextHoldCount

	local character = localPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		PunchController.ResetPunchHold()
		return
	end

	if isBarrageActive ~= willBarrage then
		isBarrageActive = willBarrage
		FirstPersonView.SetBarrageActive(willBarrage)
		localPlayer:SetAttribute("BarrageActive", willBarrage)
	end

	local punchSide, isHeavy = FirstPersonView.PlayPunch(willBarrage, stats.BarrageAnimSpeedMult)
	lastSwingTime = now
	lastSwingHeavy = isHeavy
	if willBarrage then
		SfxPlayer.Play("PunchWhoosh", 1.16 + math.random() * 0.24, 0.72)
	else
		SfxPlayer.Play(if isHeavy then "PunchWhooshHeavy" else "PunchWhoosh")
	end

	local cam = workspace.CurrentCamera
	if not cam then
		return
	end

	local params = buildRaycastParams()
	local origin = customOrigin or cam.CFrame.Position
	local look = customDir or cam.CFrame.LookVector

	local result = workspace:Raycast(origin, look * Config.PUNCH_RANGE, params)
	if not result or not resolvePunchTarget(result.Instance) then
		local backOrigin = origin - look * 0.6
		result = workspace:Spherecast(backOrigin, Config.PUNCH_RADIUS, look * (Config.PUNCH_RANGE + 0.6), params)
	end

	if result then
		local target, kind = resolvePunchTarget(result.Instance)
		if target and kind then
			if willBarrage then
				FirstPersonView.AddImpactThud(punchSide, false)
				spawnCuteHitPopup(result.Position, false, 0, true)
			else
				task.delay(HIT_BEAT_DELAY, function()
					FirstPersonView.AddImpactThud(punchSide, isHeavy)
				end)
			end
			if not willBarrage or (now - lastServerPunchTime >= stats.BarrageCooldown) then
				lastServerPunchTime = now
				Remotes.Get("PunchHit"):FireServer(target, result.Position, willBarrage)
			end
		end
	end
end

function PunchController.Init()
	local holdingKeyPunch = false
	localPlayer:SetAttribute("BarrageActive", false)

	localPlayer:GetAttributeChangedSignal("ShopOpen"):Connect(function()
		if localPlayer:GetAttribute("ShopOpen") then
			holdingKeyPunch = false
			PunchController.ResetPunchHold()
		end
	end)

	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed then
			return
		end
		if input.KeyCode == Enum.KeyCode.F then
			holdingKeyPunch = true
			PunchController.PerformPunch(nil, nil, true)
		end
	end)

	UserInputService.InputEnded:Connect(function(input: InputObject)
		if input.KeyCode == Enum.KeyCode.F then
			holdingKeyPunch = false
			PunchController.ResetPunchHold()
		end
	end)

	UserInputService.WindowFocusReleased:Connect(function()
		holdingKeyPunch = false
		PunchController.ResetPunchHold()
	end)

	RunService.Heartbeat:Connect(function()
		if holdingKeyPunch and not localPlayer:GetAttribute("ShopOpen") then
			PunchController.PerformPunch(nil, nil, true)
		end
	end)

	task.spawn(function()
		local folder = ReplicatedStorage:WaitForChild("OutlineMeshes", 30)
		if not folder then
			return
		end
		for _, mesh in folder:GetChildren() do
			if mesh:IsA("MeshPart") then
				getOutlineClone((mesh.Name:gsub("_Outline$", "")))
			end
		end
		pcall(function()
			ContentProvider:PreloadAsync(folder:GetChildren())
		end)
	end)
	RunService.RenderStepped:Connect(updateAimOutline)

	ensureVFXPool()
	task.spawn(function()
		pcall(function()
			ContentProvider:PreloadAsync({ SPARK_TEXTURE, STAR_TEXTURE, DUST_TEXTURE })
		end)
	end)

	local damagedRemote = Remotes.Get("TrashDamaged")
	damagedRemote.OnClientEvent:Connect(function(target: unknown, hp: unknown, _maxHp: unknown, hitPos: unknown, trashType: unknown, punchDir: unknown)
		local resolvedType: string? = if typeof(trashType) == "string" then trashType else nil
		if not resolvedType and typeof(target) == "Instance" then
			local attrType = target:GetAttribute("TrashType")
			if typeof(attrType) == "string" then
				resolvedType = attrType
			elseif CollectionService:HasTag(target, "TrashCube") then
				resolvedType = "TrashCube"
			end
		end

		local isBreak = typeof(hp) == "number" and hp <= 0
		local dirVec: Vector3? = if typeof(punchDir) == "Vector3" then punchDir else nil
		local elapsed = os.clock() - lastSwingTime
		local isLocalSwing = elapsed < 0.22
		local isHeavy = if isLocalSwing then lastSwingHeavy else false
		local syncDelay = if isLocalSwing then math.max(0, HIT_BEAT_DELAY - elapsed) else 0

		local function triggerEffects()
			local hitRole = if resolvedType == "CardboardBox"
				then "HitCardboard"
				elseif resolvedType == "TrashCube" then "HitCube"
				else "HitMetal"
			local hitPitch = if isHeavy then 0.98 else 1.06
			-- Duck regular punch hit slightly on final break blow so Break sound stays clear
			local breakDuck = if isBreak then 0.55 else 1.0
			local hitVol = (if isHeavy then 1.08 else 0.96) * breakDuck
			local subVol = (if isHeavy then 1.05 else 0.90) * (if isBreak then 0.45 else 1.0)
			SfxPlayer.Play(hitRole, hitPitch, hitVol)
			SfxPlayer.Play("HitPunchSub", if isHeavy then 0.94 else 1.02, subVol)
			if isBreak then
				local bNow = os.clock()
				if bNow - lastBreakAt <= 1.25 then
					breakCombo = math.min(6, breakCombo + 1)
				else
					breakCombo = 0
				end
				lastBreakAt = bNow
				local breakPitch = 0.94 + (breakCombo / 6) * 0.08
				SfxPlayer.Play(if resolvedType == "CardboardBox" then "BreakCardboard" else "BreakMetal", breakPitch, 0.95)
			end

			if typeof(hitPos) == "Vector3" then
				spawnHitParticles(hitPos, resolvedType, isBreak, dirVec, isHeavy)
				spawnCuteHitPopup(hitPos, isBreak, breakCombo, isBarrageActive)
				if isBreak then
					local hitInst: Instance? = if typeof(target) == "Instance" then target else nil
					spawnBreakDebris(hitPos, resolvedType, dirVec, hitInst)
					local stats = UpgradeConfig.GetPlayerStats(localPlayer)
					local hasAoe = (stats.PunchCleaveCount or 0) > 0
					local odUntil = (localPlayer:GetAttribute("OverdriveUntil") :: number?) or 0
					local inOverdrive = odUntil > workspace:GetServerTimeNow()
					local ringCol = if inOverdrive
						then Color3.fromRGB(255, 146, 66)
						elseif hasAoe then Color3.fromRGB(132, 244, 212)
						else Color3.fromRGB(255, 216, 112)
					spawnCuteShockRing(hitPos, ringCol, if hasAoe then math.min(stats.PunchCleaveRadius, 9.5) else 2.8)
				end
			end
			if typeof(target) == "Instance" and target.Parent then
				if isBreak then
					stopTrashReaction(target)
				else
					flashTrashModel(target)
					if typeof(hp) == "number" and hp > 0 then
						reactTrashTarget(target, dirVec, isHeavy)
					end
				end
			end
		end

		if syncDelay > 0.004 then
			task.delay(syncDelay, triggerEffects)
		else
			triggerEffects()
		end
	end)

	local batchRemote = Remotes.Get("TrashBatchDamaged")
	batchRemote.OnClientEvent:Connect(function(
		center: unknown,
		brokenParts: unknown,
		damagedParts: unknown,
		samplePositions: unknown,
		brokenCount: unknown,
		_hitCount: unknown
	)
		local bCount = if typeof(brokenCount) == "number" then brokenCount else 0
		if bCount > 0 then
			SfxPlayer.Play("BreakMetal", 0.96, 1.0)
			SfxPlayer.Play("HitPunchSub", 0.92, 0.95)
		else
			SfxPlayer.Play("HitMetal", 1.02, 0.88)
		end

		if typeof(center) == "Vector3" then
			local ringRad = if bCount >= 12 then 14 elseif bCount >= 4 then 9 else 6
			spawnCuteShockRing(center, Color3.fromRGB(132, 244, 212), ringRad)
			spawnCuteHitPopup(center, bCount > 0, math.min(6, math.max(1, bCount)))
		end

		if typeof(samplePositions) == "table" then
			for idx, pos in samplePositions do
				if idx > 8 then
					break
				end
				if typeof(pos) == "Vector3" then
					spawnHitParticles(pos, "ScrapHeap", bCount > 0, nil, true)
					if bCount > 0 and idx <= 4 then
						spawnBreakDebris(pos, "ScrapHeap", nil, nil)
					end
				end
			end
		end

		if typeof(brokenParts) == "table" then
			for _, part in brokenParts do
				if typeof(part) == "Instance" then
					stopTrashReaction(part)
				end
			end
		end
		if typeof(damagedParts) == "table" then
			for idx, part in damagedParts do
				if idx > 12 then
					break
				end
				if typeof(part) == "Instance" and part.Parent then
					flashTrashModel(part)
				end
			end
		end
	end)
end

return PunchController
