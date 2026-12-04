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

local SPARK_TEXTURE = "rbxassetid://130393627592207"
local STAR_TEXTURE = "rbxassetid://108734899748242"
local DUST_TEXTURE = "rbxassetid://118454347940956"

local localPlayer = Players.LocalPlayer
local PunchController = {}

local lastPunchTime = 0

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
	local model = if hitInst:IsA("Model") then hitInst else hitInst:FindFirstAncestorWhichIsA("Model")
	if model and CollectionService:HasTag(model, "PunchableTrash") then
		return model, "Trash"
	end
	return nil, nil
end

function PunchController.GetHoveredTrash(): Model?
	local cam = workspace.CurrentCamera
	if not cam then
		return nil
	end
	local params = buildRaycastParams()
	local origin = cam.CFrame.Position
	local dir = cam.CFrame.LookVector * (Config.PUNCH_RANGE + 2)
	local result = workspace:Raycast(origin, dir, params)
	if not result then
		return nil
	end
	local target, kind = resolvePunchTarget(result.Instance)
	if kind == "Trash" and target and target:IsA("Model") then
		return target
	end
	return nil
end

local function spawnHitParticles(position: Vector3, trashType: string?, isBreak: boolean, hitDir: Vector3?)
	local def = if trashType then TrashTypes[trashType] else nil
	local isCardboard = (trashType == "CardboardBox")
	local mult = if isBreak then 1.85 else 1.0

	local anchor = Instance.new("Part")
	anchor.Name = "HitFX"
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	local forward = if hitDir and hitDir.Magnitude > 0.01 then hitDir.Unit else Vector3.new(0, 0, -1)
	anchor.CFrame = CFrame.lookAt(position, position - forward)
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Parent = workspace

	local attach = Instance.new("Attachment")
	attach.Parent = anchor

	-- 1. Crisp tight Starburst Impact Flash + subtle PointLight pulse (punch.mp4 style, never blinding)
	local star = Instance.new("ParticleEmitter")
	star.Name = "ImpactStar"
	star.Texture = STAR_TEXTURE
	star.LockedToPart = true
	star.LightEmission = if isCardboard then 0.35 else 0.52
	star.LightInfluence = 0.25
	star.ZOffset = 0.45
	star.Color = ColorSequence.new(
		Color3.fromRGB(255, 225, 130),
		if isCardboard then Color3.fromRGB(235, 165, 85) else Color3.fromRGB(255, 135, 35)
	)
	star.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.22 * mult),
		NumberSequenceKeypoint.new(0.35, 1.05 * mult),
		NumberSequenceKeypoint.new(1, 0),
	})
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
	star:Emit(1)

	local flashLight = Instance.new("PointLight")
	flashLight.Color = if isCardboard then Color3.fromRGB(255, 195, 120) else Color3.fromRGB(255, 180, 75)
	flashLight.Brightness = if isCardboard then 0.8 * mult else 1.5 * mult
	flashLight.Range = 5.5 * mult
	flashLight.Parent = anchor
	TweenService:Create(
		flashLight,
		TweenInfo.new(0.09, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Brightness = 0, Range = 1 }
	):Play()

	-- 2. Directional Velocity-Stretched Glowing Sparks (punch.mp4 metal starburst)
	local sparkCount = if isCardboard then math.round(4 * mult) else math.round(12 * mult)
	local sparks = Instance.new("ParticleEmitter")
	sparks.Name = "Sparks"
	sparks.Texture = SPARK_TEXTURE
	sparks.Orientation = Enum.ParticleOrientation.VelocityParallel
	sparks.LightEmission = if isCardboard then 0.35 else 0.72
	sparks.LightInfluence = 0.2
	sparks.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 240, 180)),
		ColorSequenceKeypoint.new(0.45, Color3.fromRGB(255, 175, 50)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(245, 95, 20)),
	})
	sparks.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, if isCardboard then 0.18 else 0.28),
		NumberSequenceKeypoint.new(0.45, 0.22),
		NumberSequenceKeypoint.new(1, 0),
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
	sparks.Speed = NumberRange.new(15 * (if isBreak then 1.25 else 1), 34 * (if isBreak then 1.3 else 1))
	sparks.SpreadAngle = Vector2.new(82, 82)
	sparks.Drag = 6.2
	sparks.Acceleration = Vector3.new(0, -32, 0)
	sparks.Enabled = false
	sparks.Parent = attach
	sparks:Emit(sparkCount)

	-- 3. Tiny Blue-White Electric Arc Micro-Sparks on Metal Targets (punch.mp4 accent)
	if not isCardboard then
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
		arcSparks:Emit(if isBreak then 6 else 3)
	end

	-- 4. Warm Dust Puff Cloud
	local dust = Instance.new("ParticleEmitter")
	dust.Name = "DustPuff"
	dust.Texture = DUST_TEXTURE
	dust.LightEmission = 0.04
	dust.LightInfluence = 0.9
	dust.Color = ColorSequence.new(
		if isCardboard then Color3.fromRGB(185, 155, 118) else Color3.fromRGB(158, 142, 124),
		Color3.fromRGB(115, 105, 95)
	)
	dust.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.45 * mult),
		NumberSequenceKeypoint.new(0.45, 1.35 * mult),
		NumberSequenceKeypoint.new(1, 2.05 * mult),
	})
	dust.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, if isBreak then 0.28 else 0.42),
		NumberSequenceKeypoint.new(0.55, 0.62),
		NumberSequenceKeypoint.new(1, 1),
	})
	dust.Lifetime = NumberRange.new(0.24, if isBreak then 0.56 else 0.40)
	dust.Speed = NumberRange.new(4, 11 * mult)
	dust.SpreadAngle = Vector2.new(115, 115)
	dust.Drag = 4.5
	dust.Acceleration = Vector3.new(0, 3.5, 0)
	dust.Rotation = NumberRange.new(0, 360)
	dust.RotSpeed = NumberRange.new(-90, 90)
	dust.Enabled = false
	dust.Parent = attach
	dust:Emit(if isBreak then 16 else 6)

	-- 5. Material-Matched Flying Debris Chips / Scrap Flecks
	local chipColor = if def then def.Color else Color3.fromRGB(140, 122, 96)
	local accentColor = if def then def.AccentColor else Color3.fromRGB(95, 92, 88)
	local chips = Instance.new("ParticleEmitter")
	chips.Name = "DebrisChips"
	chips.LightEmission = 0
	chips.LightInfluence = 1
	chips.Color = ColorSequence.new(chipColor, accentColor)
	chips.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, if isBreak then 0.34 else 0.24),
		NumberSequenceKeypoint.new(0.8, 0.16),
		NumberSequenceKeypoint.new(1, 0),
	})
	chips.Lifetime = NumberRange.new(0.28, 0.52)
	chips.Speed = NumberRange.new(11, 26 * (if isBreak then 1.25 else 1))
	chips.SpreadAngle = Vector2.new(95, 95)
	chips.Drag = 2.0
	chips.Acceleration = Vector3.new(0, -52, 0)
	chips.Rotation = NumberRange.new(0, 360)
	chips.RotSpeed = NumberRange.new(-320, 320)
	chips.Enabled = false
	chips.Parent = attach
	chips:Emit(if isBreak then 20 else if isCardboard then 11 else 7)

	task.delay(0.75, function()
		if anchor.Parent then
			anchor:Destroy()
		end
	end)
end

local originalPivots: { [Model]: CFrame } = {}
local shakeTokens: { [Model]: number } = {}

local function shakeTrashModel(target: Instance, punchDir: Vector3?)
	if not target:IsA("Model") or not target.Parent then
		return
	end

	if not originalPivots[target] then
		originalPivots[target] = target:GetPivot()
		target.Destroying:Connect(function()
			originalPivots[target] = nil
			shakeTokens[target] = nil
		end)
	end

	local token = (shakeTokens[target] or 0) + 1
	shakeTokens[target] = token
	local basePivot = originalPivots[target]
	local knockWorld = if punchDir and punchDir.Magnitude > 0.01 then punchDir.Unit else Vector3.new(0, 0, -1)
	local localKnock = basePivot:VectorToObjectSpace(knockWorld) * 0.44

	task.spawn(function()
		local duration = 0.24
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
			local ox = wave * 0.34 * decay + localKnock.X * jolt
			local oy = math.abs(math.cos(elapsed * 55)) * 0.16 * decay
			local oz = (math.random() - 0.5) * 0.22 * decay + localKnock.Z * jolt
			local tiltZ = wave * math.rad(11) * decay - localKnock.X * math.rad(16) * jolt
			local tiltX = math.cos(elapsed * 64) * math.rad(7) * decay + localKnock.Z * math.rad(16) * jolt

			target:PivotTo(basePivot * CFrame.new(ox, oy, oz) * CFrame.Angles(tiltX, 0, tiltZ))
		end

		if target.Parent and shakeTokens[target] == token then
			target:PivotTo(basePivot)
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

	local punchSide = FirstPersonView.PlayPunch()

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
			FirstPersonView.AddImpactThud(punchSide)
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

		if typeof(hitPos) == "Vector3" then
			spawnHitParticles(hitPos, resolvedType, isBreak, dirVec)
		end
		if typeof(target) == "Instance" and target.Parent then
			flashTrashModel(target)
			if typeof(hp) == "number" and hp > 0 then
				shakeTrashModel(target, dirVec)
			end
		end
	end)
end

return PunchController
