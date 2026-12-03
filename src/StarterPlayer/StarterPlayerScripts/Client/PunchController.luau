--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local FirstPersonView = require(script.Parent:WaitForChild("FirstPersonView"))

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

local function spawnHitParticles(position: Vector3, color: Color3)
	local anchor = Instance.new("Part")
	anchor.Name = "HitFX"
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.Position = position
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Parent = workspace

	local emitter = Instance.new("ParticleEmitter")
	emitter.Color = ColorSequence.new(color, Color3.fromRGB(255, 235, 160))
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.45),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Lifetime = NumberRange.new(0.22, 0.42)
	emitter.Speed = NumberRange.new(10, 22)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Acceleration = Vector3.new(0, -35, 0)
	emitter.Enabled = false
	emitter.Parent = anchor

	emitter:Emit(14)
	task.delay(0.6, function()
		anchor:Destroy()
	end)
end

local originalPivots: { [Model]: CFrame } = {}
local shakeTokens: { [Model]: number } = {}

local function shakeTrashModel(target: Instance)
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

	task.spawn(function()
		local duration = 0.22
		local elapsed = 0
		while elapsed < duration and target.Parent and shakeTokens[target] == token do
			elapsed += RunService.RenderStepped:Wait()
			if not target.Parent or shakeTokens[target] ~= token then
				return
			end
			local progress = math.clamp(elapsed / duration, 0, 1)
			local decay = (1 - progress) * (1 - progress)
			local wave = math.sin(elapsed * 78)
			local ox = wave * 0.34 * decay
			local oy = math.abs(math.cos(elapsed * 55)) * 0.14 * decay
			local oz = (math.random() - 0.5) * 0.22 * decay
			local tiltZ = wave * math.rad(9) * decay
			local tiltX = math.cos(elapsed * 64) * math.rad(6) * decay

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

	FirstPersonView.PlayPunch()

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
			FirstPersonView.AddShake(0.68)
			Remotes.Get("PunchHit"):FireServer(target, result.Position)
		end
	end
end

function PunchController.Init()
	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed then
			return
		end
		if input.KeyCode == Enum.KeyCode.F then
			PunchController.PerformPunch()
		end
	end)

	local damagedRemote = Remotes.Get("TrashDamaged")
	damagedRemote.OnClientEvent:Connect(function(target: unknown, hp: unknown, _maxHp: unknown, hitPos: unknown)
		if typeof(hitPos) == "Vector3" then
			spawnHitParticles(hitPos, Color3.fromRGB(195, 145, 75))
		end
		if typeof(target) == "Instance" and target.Parent then
			flashTrashModel(target)
			if typeof(hp) == "number" and hp > 0 then
				shakeTrashModel(target)
			end
		end
	end)
end

return PunchController
