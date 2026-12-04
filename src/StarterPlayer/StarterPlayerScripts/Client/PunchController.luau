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
local TrashTypes = require(Shared:WaitForChild("TrashTypes"))

local FirstPersonView = require(script.Parent:WaitForChild("FirstPersonView"))
local SfxPlayer = require(script.Parent:WaitForChild("SfxPlayer"))

local SPARK_TEXTURE = "rbxassetid://130393627592207"
local STAR_TEXTURE = "rbxassetid://108734899748242"
local DUST_TEXTURE = "rbxassetid://118454347940956"

local HIT_BEAT_DELAY = 0.065
local HITFX_POOL_SIZE = 8
local MAX_ACTIVE_DEBRIS = 18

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
local lastSwingTime = 0
local lastSwingHeavy = false

local vfxPool: { HitFXSlot } = {}
local vfxPoolIdx = 1
local activeDebrisCount = 0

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
	sparks.LightInfluence = 0.2
	sparks.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 240, 180)),
		ColorSequenceKeypoint.new(0.45, Color3.fromRGB(255, 175, 50)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(245, 95, 20)),
	})
	sparks.Squash = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.55),
		NumberSequenceKeypoint.new(1, 0.15),
	})
	sparks.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.05),
		NumberSequenceKeypoint.new(0.7, 0.35),
		NumberSequenceKeypoint.new(1, 1),
	})
	sparks.Lifetime = NumberRange.new(0.13, 0.25)
	sparks.SpreadAngle = Vector2.new(82, 82)
	sparks.Drag = 6.2
	sparks.Acceleration = Vector3.new(0, -32, 0)
	sparks.Enabled = false
	sparks.Parent = attach

	local arcSparks = Instance.new("ParticleEmitter")
	arcSparks.Name = "ArcSparks"
	arcSparks.Texture = SPARK_TEXTURE
	arcSparks.Orientation = Enum.ParticleOrientation.VelocityParallel
	arcSparks.LightEmission = 0.78
	arcSparks.LightInfluence = 0.1
	arcSparks.Color = ColorSequence.new(Color3.fromRGB(205, 238, 255), Color3.fromRGB(95, 180, 255))
	arcSparks.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.22),
		NumberSequenceKeypoint.new(1, 0),
	})
	arcSparks.Squash = NumberSequence.new(0.6)
	arcSparks.Lifetime = NumberRange.new(0.10, 0.18)
	arcSparks.Speed = NumberRange.new(20, 42)
	arcSparks.SpreadAngle = Vector2.new(88, 88)
	arcSparks.Drag = 7.0
	arcSparks.Acceleration = Vector3.new(0, -18, 0)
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

	-- 1. Impact Starburst + PointLight pulse
	slot.Star.LightEmission = if isCardboard then 0.35 else 0.52
	slot.Star.Color = ColorSequence.new(
		Color3.fromRGB(255, 225, 130),
		if isCardboard then Color3.fromRGB(235, 165, 85) else Color3.fromRGB(255, 135, 35)
	)
	slot.Star.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.22 * mult),
		NumberSequenceKeypoint.new(0.35, 1.05 * mult),
		NumberSequenceKeypoint.new(1, 0),
	})
	slot.Star:Emit(1)

	slot.Light.Color = if isCardboard then Color3.fromRGB(255, 195, 120) else Color3.fromRGB(255, 180, 75)
	slot.Light.Brightness = (if isCardboard then 0.8 else 1.5) * mult
	slot.Light.Range = 5.5 * mult
	TweenService:Create(
		slot.Light,
		TweenInfo.new(0.09, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Brightness = 0, Range = 1 }
	):Play()

	-- 2. Glowing velocity-stretched Sparks
	slot.Sparks.LightEmission = if isCardboard then 0.35 else 0.72
	slot.Sparks.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, if isCardboard then 0.18 else 0.28 * (if isHeavy then 1.15 else 1)),
		NumberSequenceKeypoint.new(0.45, 0.22),
		NumberSequenceKeypoint.new(1, 0),
	})
	slot.Sparks.Speed = NumberRange.new(15 * (if isBreak then 1.25 else 1), 34 * (if isBreak then 1.3 else 1))
	slot.Sparks:Emit(if isCardboard then math.round(4 * mult) else math.round(12 * mult))

	-- 3. Blue-white Arc Micro-Sparks on metal
	if not isCardboard then
		slot.ArcSparks:Emit(if isBreak then 6 else if isHeavy then 5 else 3)
	end

	-- 4. Warm Dust Puff
	slot.Dust.Color = ColorSequence.new(
		if isCardboard then Color3.fromRGB(185, 155, 118) else Color3.fromRGB(158, 142, 124),
		Color3.fromRGB(115, 105, 95)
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

	-- 5. Material-matched Debris Chips
	local chipColor = if safeDef then safeDef.Color else Color3.fromRGB(140, 122, 96)
	local accentColor = if safeDef then safeDef.AccentColor else Color3.fromRGB(95, 92, 88)
	slot.Chips.Color = ColorSequence.new(chipColor, accentColor)
	slot.Chips.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, if isBreak then 0.22 else 0.15),
		NumberSequenceKeypoint.new(0.8, 0.10),
		NumberSequenceKeypoint.new(1, 0),
	})
	slot.Chips.Speed = NumberRange.new(11, 26 * (if isBreak then 1.25 else 1))
	slot.Chips:Emit(if isBreak then 20 else if isCardboard then 11 else 7)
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

	if not originalPivots[target] then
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

		originalPivots[target] = base
		cachedModelParts[target] = partsList

		target.Destroying:Connect(function()
			originalPivots[target] = nil
			cachedModelParts[target] = nil
			shakeTokens[target] = nil
		end)
	end

	local token = (shakeTokens[target] or 0) + 1
	shakeTokens[target] = token
	local basePivot = originalPivots[target]
	local partsList = cachedModelParts[target] or {}
	local knockWorld = if punchDir and punchDir.Magnitude > 0.01 then punchDir.Unit else Vector3.new(0, 0, -1)
	local power = if isHeavy then 1.35 else 1.0
	local localKnock = basePivot:VectorToObjectSpace(knockWorld) * (0.44 * power)
	local peakSquash = if isHeavy then 0.23 else 0.16

	task.spawn(function()
		local duration = 0.25
		local elapsed = 0
		while elapsed < duration and target.Parent and shakeTokens[target] == token do
			elapsed += RunService.RenderStepped:Wait()
			if not target.Parent or shakeTokens[target] ~= token then
				return
			end
			local progress = math.clamp(elapsed / duration, 0, 1)
			local decay = (1 - progress) * (1 - progress)
			local jolt = math.sin(math.min(1, progress * 2.2) * math.pi) * (1 - progress * 0.6)
			local wave = math.sin(elapsed * 82)
			local ox = wave * 0.30 * decay + localKnock.X * jolt
			local oy = math.abs(math.cos(elapsed * 55)) * 0.14 * decay
			local oz = (math.random() - 0.5) * 0.18 * decay + localKnock.Z * jolt
			local tiltZ = wave * math.rad(10) * decay - localKnock.X * math.rad(16) * jolt
			local tiltX = math.cos(elapsed * 64) * math.rad(7) * decay + localKnock.Z * math.rad(16) * jolt

			-- Volume-preserving squash & stretch with overshoot spring
			local squash = peakSquash * math.exp(-13 * elapsed) * math.cos(elapsed * 30)
			local sy = math.clamp(1 - squash, 0.72, 1.18)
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

function PunchController.PerformPunch(customOrigin: Vector3?, customDir: Vector3?)
	local now = os.clock()
	if now - lastPunchTime < Config.PUNCH_COOLDOWN then
		return
	end
	lastPunchTime = now

	local character = localPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return
	end

	local punchSide, isHeavy = FirstPersonView.PlayPunch()
	lastSwingTime = now
	lastSwingHeavy = isHeavy
	SfxPlayer.Play(if isHeavy then "PunchWhooshHeavy" else "PunchWhoosh")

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
			task.delay(HIT_BEAT_DELAY, function()
				FirstPersonView.AddImpactThud(punchSide, isHeavy)
			end)
			Remotes.Get("PunchHit"):FireServer(target, result.Position)
		end
	end
end

function PunchController.Init()
	local holdingKeyPunch = false

	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed then
			return
		end
		if input.KeyCode == Enum.KeyCode.F then
			holdingKeyPunch = true
			PunchController.PerformPunch()
		end
	end)

	UserInputService.InputEnded:Connect(function(input: InputObject)
		if input.KeyCode == Enum.KeyCode.F then
			holdingKeyPunch = false
		end
	end)

	UserInputService.WindowFocusReleased:Connect(function()
		holdingKeyPunch = false
	end)

	RunService.Heartbeat:Connect(function()
		if holdingKeyPunch then
			PunchController.PerformPunch()
		end
	end)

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
			local hitPitch = if isHeavy then 0.86 else 1.0
			local hitVol = if isHeavy then 1.2 else 1.0
			if isBreak then
				SfxPlayer.Play(if resolvedType == "CardboardBox" then "BreakCardboard" else "BreakMetal", hitPitch, 1.1)
			elseif resolvedType == "CardboardBox" then
				SfxPlayer.Play("HitCardboard", hitPitch, hitVol)
			elseif resolvedType == "TrashCube" then
				SfxPlayer.Play("HitCube", hitPitch, hitVol)
			else
				SfxPlayer.Play("HitMetal", hitPitch, hitVol)
			end

			if typeof(hitPos) == "Vector3" then
				spawnHitParticles(hitPos, resolvedType, isBreak, dirVec, isHeavy)
				if isBreak then
					local hitInst: Instance? = if typeof(target) == "Instance" then target else nil
					spawnBreakDebris(hitPos, resolvedType, dirVec, hitInst)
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
end

return PunchController
