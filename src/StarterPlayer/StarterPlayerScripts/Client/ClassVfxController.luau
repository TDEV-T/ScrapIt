--!strict

local Players = game:GetService("Players")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Janitor = require(ReplicatedStorage:WaitForChild("Packages"):WaitForChild("janitor"))
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Network = require(Shared:WaitForChild("Network"))
local ScrapLoopMath = require(Shared:WaitForChild("ScrapLoopMath"))
local UpgradeConfig = require(Shared:WaitForChild("UpgradeConfig"))

local FirstPersonView = require(script.Parent:WaitForChild("FirstPersonView"))
local SfxPlayer = require(script.Parent:WaitForChild("SfxPlayer"))

local localPlayer = Players.LocalPlayer
local ClassVfxController = {}

local ORA_WORDS = { "ORA!", "ORA!", "ORAA!", "ORAORA!" }
local localGojoAlternator = false

local function getVfxFolder(): Folder
	local existing = workspace:FindFirstChild("ClientVFXPool")
	if existing and existing:IsA("Folder") then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = "ClientVFXPool"
	folder.Parent = workspace
	return folder
end

local function makeVfxPart(name: string, shape: Enum.PartType, size: Vector3, color: Color3, mat: Enum.Material, transparency: number): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = shape
	p.Size = size
	p.Color = color
	p.Material = mat
	p.Transparency = transparency
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	return p
end

local function spawnShockRing(pos: Vector3, color: Color3, startRadius: number, endRadius: number, duration: number, lookCF: CFrame?)
	local folder = getVfxFolder()
	local ring = makeVfxPart("ClassShockRing", Enum.PartType.Cylinder, Vector3.new(0.22, startRadius * 2, startRadius * 2), color, Enum.Material.Neon, 0.2)
	ring.CFrame = if lookCF
		then CFrame.new(pos) * lookCF.Rotation * CFrame.Angles(0, math.rad(90), 0)
		else CFrame.new(pos) * CFrame.Angles(0, 0, math.rad(90))
	ring.Parent = folder

	local tw = TweenService:Create(
		ring,
		TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = Vector3.new(0.08, endRadius * 2, endRadius * 2), Transparency = 1 }
	)
	tw:Play()
	tw.Completed:Connect(function()
		if ring.Parent then
			ring:Destroy()
		end
	end)
end

local function spawnStandPopup(pos: Vector3, text: string, color: Color3, scaleMult: number?)
	local folder = getVfxFolder()
	local anchor = makeVfxPart("StandOraPopup", Enum.PartType.Block, Vector3.new(0.2, 0.2, 0.2), color, Enum.Material.SmoothPlastic, 1)
	anchor.Position = pos + Vector3.new((math.random() - 0.5) * 3.5, (math.random() - 0.5) * 2.0, (math.random() - 0.5) * 3.5)
	anchor.Parent = folder

	local mult = scaleMult or 1
	local bbg = Instance.new("BillboardGui")
	bbg.Size = UDim2.fromOffset(math.round(128 * mult), math.round(48 * mult))
	bbg.AlwaysOnTop = true
	bbg.MaxDistance = 75
	bbg.Parent = anchor

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.Arcade
	lbl.TextScaled = true
	lbl.TextColor3 = color
	lbl.TextStrokeTransparency = 0.08
	lbl.TextStrokeColor3 = Color3.fromRGB(22, 10, 8)
	lbl.Text = text
	lbl.Parent = bbg

	local twMove = TweenService:Create(
		anchor,
		TweenInfo.new(0.42, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ Position = anchor.Position + Vector3.new(0, 2.4 * mult, 0) }
	)
	local twFade = TweenService:Create(
		lbl,
		TweenInfo.new(0.42, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
		{ TextTransparency = 1, TextStrokeTransparency = 1 }
	)
	twMove:Play()
	twFade:Play()
	twFade.Completed:Connect(function()
		if anchor.Parent then
			anchor:Destroy()
		end
	end)
end

local function spawnStandArmBurst(baseCF: CFrame, range: number, isFinisher: boolean, sideSign: number)
	local folder = getVfxFolder()
	local offsetX = if isFinisher then 0 else sideSign * (1.2 + math.random() * 2.2)
	local offsetY = if isFinisher then 0 else (math.random() - 0.4) * 2.4
	local startCF = baseCF * CFrame.new(offsetX, offsetY, -1.6)
	local travel = if isFinisher then range * 0.92 else range * (0.65 + math.random() * 0.3)
	local endCF = startCF * CFrame.new(offsetX * 0.15, offsetY * 0.1, -travel)

	local armColor = if isFinisher then Color3.fromRGB(255, 224, 96) else Color3.fromRGB(255, 148, 62)
	local fistColor = if isFinisher then Color3.fromRGB(255, 246, 178) else Color3.fromRGB(255, 198, 92)

	local armModel = Instance.new("Model")
	armModel.Name = if isFinisher then "StandFinisherArm" else "StandRushArm"

	local fistSize = if isFinisher then Vector3.new(2.3, 2.2, 2.8) else Vector3.new(0.95, 0.92, 1.25)
	local fist = makeVfxPart("StandFist", Enum.PartType.Ball, fistSize, fistColor, Enum.Material.Neon, if isFinisher then 0.1 else 0.25)
	fist.CFrame = startCF
	fist.Parent = armModel

	local sleeveSize = if isFinisher then Vector3.new(1.5, 1.5, 4.2) else Vector3.new(0.62, 0.62, 2.1)
	local sleeve = makeVfxPart("StandForearm", Enum.PartType.Block, sleeveSize, armColor, Enum.Material.Neon, if isFinisher then 0.25 else 0.42)
	sleeve.CFrame = startCF * CFrame.new(0, 0, sleeveSize.Z * 0.55)
	sleeve.Parent = armModel

	armModel.Parent = folder

	local dur = if isFinisher then 0.24 else 0.14
	local twFist = TweenService:Create(
		fist,
		TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ CFrame = endCF, Size = fistSize * (if isFinisher then 1.35 else 1.15), Transparency = 1 }
	)
	local twSleeve = TweenService:Create(
		sleeve,
		TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ CFrame = endCF * CFrame.new(0, 0, sleeveSize.Z * 0.5), Transparency = 1 }
	)
	twFist:Play()
	twSleeve:Play()
	twFist.Completed:Connect(function()
		if armModel.Parent then
			armModel:Destroy()
		end
	end)
end

local standSpeedGui: ScreenGui? = nil
local function spawnStandSpeedLines(count: number)
	if not standSpeedGui then
		local pg = localPlayer:FindFirstChild("PlayerGui")
		if not pg then
			return
		end
		local g = Instance.new("ScreenGui")
		g.Name = "StandRushLines"
		g.IgnoreGuiInset = true
		g.ResetOnSpawn = false
		g.DisplayOrder = -1
		g.Parent = pg
		standSpeedGui = g
	end
	local g = standSpeedGui :: ScreenGui
	for _ = 1, count do
		local ang = math.random() * math.pi * 2
		local r = 0.34 + math.random() * 0.12
		local line = Instance.new("Frame")
		line.BorderSizePixel = 0
		line.BackgroundColor3 = Color3.fromRGB(255, 224, 132)
		line.BackgroundTransparency = 0.2
		line.AnchorPoint = Vector2.new(0.5, 0.5)
		line.Size = UDim2.fromOffset(math.random(110, 240), math.random(2, 4))
		line.Position = UDim2.fromScale(0.5 + math.cos(ang) * r, 0.5 + math.sin(ang) * r * 1.35)
		line.Rotation = math.deg(ang)
		line.Parent = g
		TweenService:Create(line, TweenInfo.new(0.12), { BackgroundTransparency = 1 }):Play()
		Debris:AddItem(line, 0.13)
	end
end

local function playFighterStandRushVfx(caster: Player, origin: Vector3, dir: Vector3, endPos: Vector3, duration: number)
	local isLocal = (caster == localPlayer)
	local range = (endPos - origin).Magnitude
	if isLocal then
		FirstPersonView.SetBarrageActive(true)
		FirstPersonView.SetFovOffset(Config.BARRAGE_FX_FOV_KICK or 8)
		FirstPersonView.CameraShake(0.012, 0.15)
		SfxPlayer.Play("PunchWhooshHeavy", 0.62, 0.95)
	end

	task.spawn(function()
		local elapsed = 0
		local step = 0
		local beat = 0.048
		local nextArmSfxAt = 0
		local nextPopupAt = 0
		while elapsed < duration do
			local dt = task.wait(beat)
			elapsed += dt
			step += 1

			local liveCF: CFrame
			if isLocal and workspace.CurrentCamera then
				liveCF = workspace.CurrentCamera.CFrame
				FirstPersonView.PlayPunch(true, 3.6)
				if step % 2 == 0 then
					spawnStandSpeedLines(3)
				end
			else
				local char = caster.Character
				local root = if char then char:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
				if root then
					liveCF = CFrame.lookAt(root.Position + Vector3.new(0, 1.4, 0), root.Position + Vector3.new(0, 1.4, 0) + root.CFrame.LookVector)
				else
					liveCF = CFrame.lookAt(origin, origin + dir)
				end
			end

			local side = if step % 2 == 0 then 1 else -1
			spawnStandArmBurst(liveCF, range, false, side)
			if step % 2 == 0 then
				spawnStandArmBurst(liveCF, range, false, -side)
			end

			if elapsed >= nextArmSfxAt then
				nextArmSfxAt = elapsed + 0.085
				if isLocal then
					SfxPlayer.Play("PunchWhoosh", 1.16 + math.random() * 0.24, 0.72)
					SfxPlayer.Play("HitPunchSub", 1.05 + math.random() * 0.18, 0.45)
				end
			end

			if elapsed >= nextPopupAt then
				nextPopupAt = elapsed + 0.11
				local popPos = liveCF.Position + liveCF.LookVector * (range * 0.55)
				spawnStandPopup(popPos, ORA_WORDS[math.random(1, #ORA_WORDS)], Color3.fromRGB(255, 206, 86), 1.05)
				spawnShockRing(popPos, Color3.fromRGB(255, 178, 72), 1.0, 5.2, 0.18, liveCF)
			end
		end

		local finCF = if isLocal and workspace.CurrentCamera then workspace.CurrentCamera.CFrame else CFrame.lookAt(origin, origin + dir)
		spawnStandArmBurst(finCF, range, true, 1)
		local finPos = finCF.Position + finCF.LookVector * (range * 0.65)
		spawnStandPopup(finPos, "ORAAA!!", Color3.fromRGB(255, 240, 128), 1.6)
		spawnShockRing(finPos, Color3.fromRGB(255, 214, 92), 1.8, 12.5, 0.34)
		if isLocal then
			FirstPersonView.SetFovOffset(0)
			FirstPersonView.Hitstop(Config.BARRAGE_FX_FINISH_HITSTOP or 0.08)
			FirstPersonView.AddImpactThud("Right", true)
			FirstPersonView.CameraShake(Config.BARRAGE_FX_FINISH_SHAKE or 0.025, Config.BARRAGE_FX_FINISH_SHAKE_TIME or 0.28)
			FirstPersonView.SetBarrageActive(false)
			SfxPlayer.Play("PunchWhooshHeavy", 0.85, 1.05)
			SfxPlayer.Play("CompactorSlam", 1.15, 0.9)
		end
	end)
end

local BLACKHOLE_VIOLET = Color3.fromRGB(143, 65, 255)
local BLACKHOLE_CYAN = Color3.fromRGB(85, 205, 255)
local BLACKHOLE_HOT = Color3.fromRGB(240, 224, 255)
local BLACKHOLE_DARK = Color3.fromRGB(8, 4, 17)

local function makeBlackholeArc(parent: BasePart, color: Color3): Beam
	local start = Instance.new("Attachment")
	start.Parent = parent
	local finish = Instance.new("Attachment")
	finish.Parent = parent

	local beam = Instance.new("Beam")
	beam.Name = "AccretionArc"
	beam.Attachment0 = start
	beam.Attachment1 = finish
	beam.Segments = 16
	beam.FaceCamera = true
	beam.LightEmission = 0.9
	beam.LightInfluence = 0
	beam.Color = ColorSequence.new(color, BLACKHOLE_VIOLET)
	beam.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.95),
		NumberSequenceKeypoint.new(0.28, 0.12),
		NumberSequenceKeypoint.new(1, 0.88),
	})
	beam.Parent = parent
	return beam
end

local function poseBlackholeArc(beam: Beam, plane: CFrame, angle: number, sweep: number, radius: number, width: number)
	local start = beam.Attachment0 :: Attachment
	local finish = beam.Attachment1 :: Attachment
	for i, attachment in { start, finish } do
		local a = angle + (i - 1) * sweep
		local x, z = math.cos(a), math.sin(a)
		local point = Vector3.new(x * radius, 0, z * radius)
		attachment.CFrame = plane * CFrame.fromMatrix(point, Vector3.new(-z, 0, x), Vector3.yAxis)
	end
	local handle = (4 / 3) * math.tan(sweep / 4) * radius
	beam.CurveSize0 = handle
	beam.CurveSize1 = handle
	beam.Width0 = width
	beam.Width1 = width * 0.26
end

local function playBlackholeVfx(caster: Player, targetPos: Vector3, duration: number, skillLevel: number)
	local isLocal = caster == localPlayer
	if isLocal then
		FirstPersonView.PlayCastPulse(true)
		SfxPlayer.Play("PunchWhooshHeavy", 0.72, 0.95)
	end

	local effect = Instance.new("Folder")
	effect.Name = "BlackholeVFX"
	local coreRadius = 2.0 + skillLevel * 0.25
	local ringRadius = 9.0 + skillLevel * 1.4
	local core = makeVfxPart("BlackholeCore", Enum.PartType.Ball, Vector3.one * 0.1, BLACKHOLE_DARK, Enum.Material.SmoothPlastic, 0)
	core.Position = targetPos
	core.Parent = effect

	local rim = Instance.new("Highlight")
	rim.Name = "EventHorizon"
	rim.DepthMode = Enum.HighlightDepthMode.Occluded
	rim.FillColor = BLACKHOLE_DARK
	rim.FillTransparency = 0.25
	rim.OutlineColor = BLACKHOLE_HOT
	rim.OutlineTransparency = 0.2
	rim.Parent = core

	local light = Instance.new("PointLight")
	light.Color = BLACKHOLE_VIOLET
	light.Range = 16
	light.Brightness = 0
	light.Parent = core

	local arcColors = { BLACKHOLE_HOT, BLACKHOLE_VIOLET, BLACKHOLE_CYAN, BLACKHOLE_VIOLET }
	local arcs = {}
	for _, color in arcColors do
		table.insert(arcs, makeBlackholeArc(core, color))
	end

	local motes = {}
	for i = 1, 12 do
		local color = if i % 3 == 0 then BLACKHOLE_CYAN else BLACKHOLE_VIOLET
		local mote = makeVfxPart("InfallingSpark", Enum.PartType.Block, Vector3.one * 0.1, color, Enum.Material.Neon, 1)
		mote.Position = targetPos
		mote.Parent = effect
		table.insert(motes, mote)
	end

	effect.Parent = getVfxFolder()
	spawnStandPopup(targetPos + Vector3.new(0, 2.5, 0), "SINGULARITY!", Color3.fromRGB(184, 128, 255), 1.35)

	local chargeTime = 0.32
	local pinchTime = 0.26
	local releaseTime = 0.4
	local elapsed = 0
	local released = false
	local effectCleanup = Janitor.new()
	effectCleanup:Add(effect, "Destroy")
	effectCleanup:Add(RunService.RenderStepped:Connect(function(dt: number)
		elapsed += dt
		if not effect:IsDescendantOf(workspace) or elapsed >= duration + releaseTime then
			effectCleanup:Destroy()
			return
		end

		if elapsed >= duration then
			if not released then
				released = true
				rim.Enabled = false
				core.Material = Enum.Material.Neon
				core.Color = BLACKHOLE_HOT
				if isLocal then
					SfxPlayer.Play("HitPunchSub", 0.78, 1.0)
				end
			end
			local fade = (elapsed - duration) / releaseTime
			local expansion = 1 - (1 - fade) ^ 3
			core.Size = Vector3.one * coreRadius * (0.32 + expansion * 1.5)
			core.Transparency = math.min(1, fade * 3)
			light.Brightness = 4 * (1 - fade) ^ 3
			for i, arc in arcs do
				local radius = coreRadius + (ringRadius * 1.35 - coreRadius) * expansion
				local angle = (i - 1) * math.pi * 0.5 + fade * 0.8
				poseBlackholeArc(arc, CFrame.identity, angle, 1.45, radius, 0.95 * (1 - fade) ^ 2)
			end
			for _, mote in motes do
				mote.Transparency = 1
			end
			return
		end

		-- Open, sustain the spiral, then pull the whole silhouette into the core.
		local charge = 1 - (1 - math.min(elapsed / chargeTime, 1)) ^ 3
		local pinch = math.clamp((elapsed - duration + pinchTime) / pinchTime, 0, 1) ^ 2
		local scale = (0.13 + charge * 0.87) * (1 - pinch * 0.87)
		local pulse = 1 + math.sin(elapsed * 9) * 0.045
		core.Size = Vector3.one * (2 * coreRadius * scale * pulse)
		light.Brightness = 1.5 * charge * (1 - pinch)
		local spin = elapsed * 4.2 + pinch * 0.8
		for i, arc in arcs do
			local band = (i - 1) % 2
			local plane = CFrame.Angles(math.rad(13 + band * 18), 0, math.rad(-18 + band * 30))
			local radius = ringRadius * (0.54 + band * 0.23) * scale
			poseBlackholeArc(arc, plane, spin + (i - 1) * math.pi * 0.5, 2.22, radius, (0.92 - band * 0.44) * scale)
		end

		for i, mote in motes do
			local cycle = (elapsed / 0.96 + i / #motes) % 1
			local radius = ringRadius * (1.2 - cycle ^ 1.3) * scale
			local angle = spin + i * 2.4 + cycle ^ 1.5 * math.pi
			local height = (i % 5 - 2) * (1 - cycle) * scale
			local offset = Vector3.new(math.cos(angle) * radius, height, math.sin(angle) * radius)
			mote.CFrame = CFrame.lookAlong(targetPos + offset, Vector3.new(-math.sin(angle), -0.13, math.cos(angle)))
			mote.Size = Vector3.new(0.18, 0.18, 0.7 + cycle * 0.6) * scale
			mote.Transparency = 1 - math.sin(cycle * math.pi) * charge * (1 - pinch)
		end
	end))
end

local function addPurpleTrail(part: BasePart, color: Color3, width: number, lifetime: number)
	local top = Instance.new("Attachment")
	top.Position = Vector3.new(0, width * 0.5, 0)
	top.Parent = part
	local bottom = Instance.new("Attachment")
	bottom.Position = -top.Position
	bottom.Parent = part

	local trail = Instance.new("Trail")
	trail.Attachment0 = top
	trail.Attachment1 = bottom
	trail.Color = ColorSequence.new(color)
	trail.Transparency = NumberSequence.new(0.16, 1)
	trail.WidthScale = NumberSequence.new(1, 0)
	trail.Lifetime = lifetime
	trail.LightEmission = 0.7
	trail.LightInfluence = 0
	trail.FaceCamera = true
	trail.Parent = part
	return trail
end

local function emitPurpleLayer(rig: Model?, layerName: string, position: Vector3?)
	local anchor = rig and rig.PrimaryPart
	local attachment = anchor and anchor:FindFirstChild(layerName)
	if not attachment or not attachment:IsA("Attachment") then
		return
	end
	local emitter = attachment:FindFirstChildOfClass("ParticleEmitter")
	local count = emitter and emitter:GetAttribute("EmitCount")
	if emitter and typeof(count) == "number" then
		if position then
			attachment.WorldPosition = position
		end
		emitter:Emit(count)
	end
end

local function spawnPurpleShockwave(
	mesh: Instance?,
	pos: Vector3,
	color: Color3,
	startRadius: number,
	endRadius: number,
	duration: number,
	lookCF: CFrame
)
	if not mesh or not mesh:IsA("BasePart") then
		spawnShockRing(pos, color, startRadius, endRadius, duration, lookCF)
		return
	end

	local ring = mesh:Clone()
	ring.Name = "HollowPurpleShockwave"
	ring.Color = color
	ring.Size = Vector3.new(0.44, startRadius * 2, startRadius * 2)
	ring.CFrame = CFrame.new(pos) * lookCF.Rotation * CFrame.Angles(0, math.pi / 2, 0)
	ring.Parent = getVfxFolder()
	local tween = TweenService:Create(ring, TweenInfo.new(duration, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.12, endRadius * 2, endRadius * 2),
		Transparency = 1,
	})
	tween.Completed:Once(function()
		ring:Destroy()
	end)
	tween:Play()
end

local function playHollowPurpleVfx(caster: Player, origin: Vector3, dir: Vector3, endPos: Vector3, skillLevel: number, duration: number)
	local folder = getVfxFolder()
	local isLocal = (caster == localPlayer)
	if isLocal then
		SfxPlayer.Play("PunchWhoosh", 0.85, 0.95)
	end

	local startOffset = Config.HOLLOW_PURPLE_START_OFFSET
	local chargeTime = Config.HOLLOW_PURPLE_CHARGE
	local startPos = origin + dir * startOffset
	local lookCF = CFrame.lookAt(startPos, endPos)
	local vfx = ReplicatedStorage:FindFirstChild("VFX")
	local gojo = vfx and vfx:FindFirstChild("Gojo")
	local template = gojo and gojo:FindFirstChild("HollowPurple")
	local shockwaveMesh = gojo and gojo:FindFirstChild("ShockwaveMesh")
	local particleRig: Model? = nil
	if template and template:IsA("Model") then
		particleRig = template:Clone()
		particleRig:PivotTo(lookCF * CFrame.Angles(0, math.pi, 0))
		particleRig.Parent = folder
		Debris:AddItem(particleRig, duration + 1)
		emitPurpleLayer(particleRig, "01_BlueCharge", (lookCF * CFrame.new(-2.15, 0.45, -0.9)).Position)
		emitPurpleLayer(particleRig, "02_RedCharge", (lookCF * CFrame.new(2.15, -0.45, -0.9)).Position)
	end
	local right = lookCF.RightVector

	-- Dramatic Red + Blue convergence before Hollow Purple launch
	local blueOrb = makeVfxPart("LimitlessBlue", Enum.PartType.Ball, Vector3.new(1.8, 1.8, 1.8), Color3.fromRGB(78, 214, 255), Enum.Material.Neon, 0.15)
	local redOrb = makeVfxPart("LimitlessRed", Enum.PartType.Ball, Vector3.new(1.8, 1.8, 1.8), Color3.fromRGB(255, 76, 120), Enum.Material.Neon, 0.15)
	blueOrb.CFrame = lookCF * CFrame.new(-2.15, 0.45, -0.9)
	redOrb.CFrame = lookCF * CFrame.new(2.15, -0.45, -0.9)
	addPurpleTrail(blueOrb, blueOrb.Color, 0.9, 0.12)
	addPurpleTrail(redOrb, redOrb.Color, 0.9, 0.12)
	blueOrb.Parent = folder
	redOrb.Parent = folder

	local chargeTween = TweenInfo.new(chargeTime, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	local convergence = { Position = startPos, Size = Vector3.new(0.8, 0.8, 0.8) }
	TweenService:Create(blueOrb, chargeTween, convergence):Play()
	TweenService:Create(redOrb, chargeTween, convergence):Play()

	task.delay(chargeTime, function()
		if blueOrb.Parent then
			blueOrb:Destroy()
		end
		if redOrb.Parent then
			redOrb:Destroy()
		end

		local orbDiam = 7.0 + skillLevel * 1.1
		local visualDiameter = orbDiam * 0.45
		local purpleCore = makeVfxPart("HollowPurpleCore", Enum.PartType.Ball, Vector3.one * visualDiameter, Color3.fromRGB(155, 43, 255), Enum.Material.Neon, 0.46)
		purpleCore.CFrame = lookCF
		local blades = ReplicatedStorage:FindFirstChild("HollowPurpleBlades")
		if blades and blades:IsA("Model") then
			local vortex = blades:Clone()
			vortex.Name = "HollowPurpleVortex"
			vortex:ScaleTo(visualDiameter)
			vortex:PivotTo(lookCF)
			for _, blade in vortex:GetChildren() do
				if blade:IsA("BasePart") then
					local weld = Instance.new("WeldConstraint")
					weld.Part0 = purpleCore
					weld.Part1 = blade
					weld.Parent = blade
					blade.Anchored = false
				end
			end
			vortex.Parent = purpleCore
		else
			for strand = 0, 1 do
				local previous: Attachment? = nil
				for step = 0, 4 do
					local t = step / 4
					local angle = strand * math.pi + t * 5.6
					local radius = visualDiameter * (0.4 + 0.3 * math.sin(t * math.pi))
					local point = Instance.new("Attachment")
					point.Position = Vector3.new(math.cos(angle) * radius, math.sin(angle) * radius, visualDiameter * (2.1 * t - 0.28))
					point.Axis = Vector3.new(-math.sin(angle), math.cos(angle), 0.6).Unit
					point.Parent = purpleCore
					if previous then
						local ribbon = Instance.new("Beam")
						ribbon.Attachment0 = previous
						ribbon.Attachment1 = point
						ribbon.FaceCamera = true
						ribbon.CurveSize0 = visualDiameter * 0.27
						ribbon.CurveSize1 = visualDiameter * 0.27
						ribbon.Width0 = visualDiameter * (1.25 - t) * 0.48
						ribbon.Width1 = visualDiameter * (1 - t) * 0.48
						ribbon.Color = ColorSequence.new(if strand == 0 then Color3.fromRGB(54, 13, 94) else Color3.fromRGB(172, 60, 255))
						ribbon.Texture = "rbxasset://textures/particles/smoke_main.dds"
						ribbon.TextureSpeed = 1.8
						ribbon.TextureLength = visualDiameter * 0.8
						ribbon.Transparency = NumberSequence.new(0.08)
						ribbon.Parent = point
					end
					previous = point
				end
			end
		end
		local wake = addPurpleTrail(purpleCore, Color3.fromRGB(205, 110, 255), visualDiameter * 0.65, 0.15)
		purpleCore.Parent = folder

		local innerCore = makeVfxPart("HollowPurpleInner", Enum.PartType.Ball, Vector3.one * (visualDiameter * 0.54), Color3.fromRGB(255, 208, 255), Enum.Material.Neon, 0)
		innerCore.CFrame = lookCF
		innerCore.Parent = folder

		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(180, 63, 255)
		light.Range = 15
		light.Brightness = 1.5
		light.Parent = purpleCore

		emitPurpleLayer(particleRig, "03_PurpleRelease")
		spawnPurpleShockwave(shockwaveMesh, startPos, Color3.fromRGB(237, 192, 255), 0.45, visualDiameter * 0.65, 0.17, lookCF)
		spawnStandPopup(startPos + Vector3.new(0, 1.8, 0), "HOLLOW PURPLE!", Color3.fromRGB(224, 148, 255), 1.45)
		if isLocal then
			FirstPersonView.PlayCastPulse(true)
			FirstPersonView.CameraShake(0.014, 0.1)
			SfxPlayer.Play("PunchWhooshHeavy", 0.82, 1.0)
			SfxPlayer.Play("HitPunchSub", 0.78, 1.0)
		end

		local travelDur = duration - chargeTime
		local twCore = TweenService:Create(
			purpleCore,
			TweenInfo.new(travelDur, Enum.EasingStyle.Linear),
			{ CFrame = CFrame.new(endPos) * lookCF.Rotation * CFrame.Angles(0, 0, math.rad(165)) }
		)
		local twInner = TweenService:Create(
			innerCore,
			TweenInfo.new(travelDur, Enum.EasingStyle.Linear),
			{ Position = endPos }
		)
		twCore:Play()
		twInner:Play()

		if shockwaveMesh and shockwaveMesh:IsA("BasePart") then
			local orbit = shockwaveMesh:Clone()
			orbit.Name = "HollowPurpleOrbit"
			orbit.Size = Vector3.new(0.28, visualDiameter * 1.27, visualDiameter * 1.27)
			orbit.Color = Color3.fromRGB(206, 124, 255)
			orbit.CFrame = lookCF * CFrame.Angles(0.40, 0.66, -0.30)
			orbit.Parent = folder
			local orbitTravel = TweenService:Create(orbit, TweenInfo.new(travelDur, Enum.EasingStyle.Linear), {
				CFrame = CFrame.new(endPos) * lookCF.Rotation * CFrame.Angles(-0.72, 1.95, 0.45),
			})
			orbitTravel.Completed:Once(function()
				orbit:Destroy()
			end)
			orbitTravel:Play()
		end

		local ticks = ScrapLoopMath.GetClassSkillSpec("Gojo", skillLevel, 1).TickCount
		local range = (endPos - origin).Magnitude
		for step = 1, ticks - 1 do
			local distance = range * step / ticks
			local p = origin + dir * distance
			task.delay(travelDur * (distance - startOffset) / (range - startOffset), function()
				spawnPurpleShockwave(shockwaveMesh, p, Color3.fromRGB(206, 98, 255), orbDiam * 0.24, orbDiam * 0.75, 0.25, lookCF)
			end)
		end

		twCore.Completed:Once(function()
			innerCore:Destroy()
			purpleCore.Transparency = 1
			light.Enabled = false
			wake.Enabled = false
			local vortex = purpleCore:FindFirstChild("HollowPurpleVortex")
			if vortex then vortex:Destroy() end
			for _, child in purpleCore:GetDescendants() do
				if child:IsA("Beam") then
					child.Enabled = false
				end
			end
			task.delay(wake.Lifetime, function()
				purpleCore:Destroy()
			end)
			spawnPurpleShockwave(shockwaveMesh, endPos, Color3.fromRGB(243, 208, 255), 0.8, orbDiam * 0.58, 0.16, lookCF)
			spawnPurpleShockwave(shockwaveMesh, endPos, Color3.fromRGB(177, 57, 255), 2.5, orbDiam * 1.2, 0.36, lookCF * CFrame.Angles(0.2, 0, 0))
			emitPurpleLayer(particleRig, "04_DarkImpact", endPos)
			emitPurpleLayer(particleRig, "05_ImpactSparks", endPos)
		end)
	end)
end

local function playCursedBoltVfx(caster: Player, origin: Vector3, hitPos: Vector3, didHit: boolean)
	local folder = getVfxFolder()
	local isLocal = (caster == localPlayer)
	localGojoAlternator = not localGojoAlternator
	local col = if localGojoAlternator then Color3.fromRGB(82, 214, 255) else Color3.fromRGB(255, 88, 134)

	local bolt = makeVfxPart("GojoCursedBolt", Enum.PartType.Ball, Vector3.new(0.85, 0.85, 1.45), col, Enum.Material.Neon, 0.08)
	local dist = (hitPos - origin).Magnitude
	local lookCF = if dist > 0.05 then CFrame.lookAt(origin, hitPos) else CFrame.new(origin)
	bolt.CFrame = lookCF
	bolt.Parent = folder

	local dur = math.clamp(dist / 210, 0.05, 0.22)
	local tw = TweenService:Create(
		bolt,
		TweenInfo.new(dur, Enum.EasingStyle.Linear),
		{ Position = hitPos, Size = Vector3.new(0.55, 0.55, 1.8) }
	)
	tw:Play()
	tw.Completed:Connect(function()
		if bolt.Parent then
			bolt:Destroy()
		end
		if didHit then
			spawnShockRing(hitPos, col, 0.7, 4.2, 0.20)
			if isLocal then
				FirstPersonView.AddImpactThud("Right", false)
			end
		end
	end)
end

function ClassVfxController.TryUseSkill()
	if localPlayer:GetAttribute("ShopOpen") or localPlayer:GetAttribute("CursorFree") then
		return
	end
	local char = localPlayer.Character
	local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
	if not hum or hum.Health <= 0 then
		return
	end
	local readyAt = (localPlayer:GetAttribute("ClassSkillReadyAt") :: number?) or 0
	if workspace:GetServerTimeNow() < readyAt then
		SfxPlayer.Play("BagFull", 0.92, 0.35)
		return
	end
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	Network.UseClassSkill.send({ origin = cam.CFrame.Position, direction = cam.CFrame.LookVector })
end

function ClassVfxController.ShootProjectile(customOrigin: Vector3?, customDir: Vector3?)
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	local origin = customOrigin or cam.CFrame.Position
	local dir = customDir or cam.CFrame.LookVector
	FirstPersonView.PlayCastPulse(false)
	SfxPlayer.Play("PunchWhoosh", 1.24 + math.random() * 0.14, 0.78)
	Network.ShootClassProjectile.send({ origin = origin, direction = dir })
end

function ClassVfxController.Init()
	Network.ClassSkillCast.listen(function(data)
		local caster = data.caster
		local classId = data.classId
		local skillLevel = data.level
		local origin = data.origin
		local dir = data.direction
		local targetPos = data.targetPosition
		local duration = data.duration
		if typeof(caster) ~= "Instance" or not caster:IsA("Player") then
			return
		end
		if typeof(origin) ~= "Vector3" or typeof(dir) ~= "Vector3" or typeof(targetPos) ~= "Vector3" then
			return
		end
		local lvl = if typeof(skillLevel) == "number" then skillLevel else 1
		local dur = if typeof(duration) == "number" then duration else 1.8

		if classId == "Fighter" then
			playFighterStandRushVfx(caster, origin, dir, targetPos, dur)
		elseif classId == "Blackhole" then
			playBlackholeVfx(caster, targetPos, dur, lvl)
		elseif classId == "Gojo" then
			playHollowPurpleVfx(caster, origin, dir, targetPos, lvl, dur)
		end
	end)

	Network.ClassProjectileFired.listen(function(data)
		local caster = data.caster
		local origin = data.origin
		local hitPos = data.position
		local didHit = data.didHit
		if typeof(caster) ~= "Instance" or not caster:IsA("Player") then
			return
		end
		if typeof(origin) ~= "Vector3" or typeof(hitPos) ~= "Vector3" then
			return
		end
		playCursedBoltVfx(caster, origin, hitPos, didHit == true)
	end)
end

return ClassVfxController
