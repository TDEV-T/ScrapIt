--!strict
-- Void SCRAP SINGULARITY visuals + local pull. Every client renders each workspace.VoidHoles marker from its
-- attributes (StartAt / LandAt / EndsAt / Count / Collapsed), so everyone sees it and feels it.
-- Dark "Gargantua" look: pitch-black core, white-hot photon ring facing the camera, a tilted ember
-- accretion disk with orbiting sparks, black smoke vortex, red lightning, glass lensing shell.
-- Beats: A throw -> B pull (grows, players dragged in, world darkens) -> C collapse (pinch, white burst,
-- shock rings, players thrown out, "+N SCRAP!").

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local FirstPersonView = require(script.Parent:WaitForChild("FirstPersonView"))
local PunchController = require(script.Parent:WaitForChild("PunchController"))
local SfxPlayer = require(script.Parent:WaitForChild("SfxPlayer"))

local VoidController = {}

local localPlayer = Players.LocalPlayer
local IS_TOUCH = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
local HOT = Color3.fromRGB(255, 236, 210) -- photon ring, white-hot
local EMBER = Color3.fromRGB(255, 110, 40)
local CRIMSON = Color3.fromRGB(120, 18, 10)
local SOOT = Color3.fromRGB(18, 14, 14)
local SMOKE_TEX = "rbxassetid://118454347940956" -- the atmosphere dust puff, tinted black here
local RING_SEGMENTS = if IS_TOUCH then 20 else 36
local ORBITERS = if IS_TOUCH then 18 else 44

local function fxPart(name: string, shape: Enum.PartType, color: Color3, material: Enum.Material, parent: Instance): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = shape
	p.Color = color
	p.Material = material
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Parent = parent
	return p
end

local function localRoot(): BasePart?
	local c = localPlayer.Character
	return c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local voidCC: ColorCorrectionEffect? = nil
local function getVoidCC(): ColorCorrectionEffect
	if not voidCC then
		local cc = Instance.new("ColorCorrectionEffect")
		cc.Name = "VoidNearCC"
		cc.Parent = Lighting
		voidCC = cc
	end
	return voidCC :: ColorCorrectionEffect
end

local function bigLabel(at: Vector3, parent: Instance, text: string, color: Color3, height: number, life: number): TextLabel
	local anchor = fxPart("VoidLabel", Enum.PartType.Block, color, Enum.Material.SmoothPlastic, parent)
	anchor.Transparency = 1
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.Position = at
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(height * 6, height)
	bb.AlwaysOnTop = true
	bb.MaxDistance = 160
	bb.Parent = anchor
	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.Arcade
	lbl.TextScaled = true
	lbl.Text = text
	lbl.TextColor3 = color
	lbl.TextStrokeColor3 = Color3.new(0, 0, 0)
	lbl.TextStrokeTransparency = 0
	lbl.Parent = bb
	local sc = Instance.new("UIScale")
	sc.Scale = 1.8
	sc.Parent = lbl
	TweenService:Create(sc, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	if life < 1e6 then
		task.delay(life, function()
			TweenService:Create(lbl, TweenInfo.new(0.35), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		end)
	end
	return lbl
end

-- red lightning: a jagged chain of thin neon beams from the core out to a random point, flashes 0.08s
local function lightning(folder: Instance, from: Vector3, radius: number)
	local dir = Vector3.new(math.random() - 0.5, (math.random() - 0.5) * 0.5, math.random() - 0.5).Unit
	local to = from + dir * radius
	local prev = from
	local steps = 5
	for i = 1, steps do
		local p = from:Lerp(to, i / steps)
		if i < steps then
			p += Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * radius * 0.25
		end
		local seg = fxPart("VoidBolt", Enum.PartType.Block, if math.random() < 0.5 then EMBER else HOT, Enum.Material.Neon, folder)
		local len = (p - prev).Magnitude
		seg.Size = Vector3.new(0.18, 0.18, len)
		seg.CFrame = CFrame.lookAt((p + prev) / 2, p)
		TweenService:Create(seg, TweenInfo.new(0.1), { Transparency = 1 }):Play()
		task.delay(0.11, function()
			seg:Destroy()
		end)
		prev = p
	end
end

local function renderHole(hole: BasePart)
	local center = hole.Position
	local startAt = (hole:GetAttribute("StartAt") :: number?) or workspace:GetServerTimeNow()
	local landAt = (hole:GetAttribute("LandAt") :: number?) or startAt
	local endsAt = (hole:GetAttribute("EndsAt") :: number?) or (startAt + Config.VOID_DURATION)
	local owner = Players:GetPlayerByUserId((hole:GetAttribute("OwnerId") :: number?) or 0)
	local isMine = owner == localPlayer
	local cam = workspace.CurrentCamera
	local folder = Instance.new("Folder")
	folder.Name = "VoidFX"
	folder.Parent = cam

	-- ===== A. throw: black orb wrapped in an ember streak, arcing to the aim point =====
	local from = center + Vector3.new(0, 6, 0)
	local ownerRoot = owner and owner.Character and owner.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if ownerRoot then
		from = ownerRoot.Position + Vector3.new(0, 1.5, 0)
	end
	local orb = fxPart("VoidOrb", Enum.PartType.Ball, Color3.new(0, 0, 0), Enum.Material.SmoothPlastic, folder)
	orb.Size = Vector3.new(1.3, 1.3, 1.3)
	local orbGlow = fxPart("VoidOrbGlow", Enum.PartType.Ball, EMBER, Enum.Material.Neon, folder)
	orbGlow.Size = Vector3.new(1.9, 1.9, 1.9)
	orbGlow.Transparency = 0.6
	local orbTrail = fxPart("VoidOrbTrail", Enum.PartType.Block, EMBER, Enum.Material.Neon, folder)
	orbTrail.Size = Vector3.new(0.35, 0.35, 4)
	orbTrail.Transparency = 0.25
	if isMine then
		SfxPlayer.Play("CompactorProgressHum", 0.6, 1.0) -- deep wind-up
	end
	local throwTime = math.max(0.05, landAt - workspace:GetServerTimeNow())
	local t0 = os.clock()
	while os.clock() - t0 < throwTime do
		local a = (os.clock() - t0) / throwTime
		local pos = from:Lerp(center, a) + Vector3.new(0, math.sin(a * math.pi) * 7, 0)
		local prev = orb.Position
		orb.Position = pos
		orbGlow.Position = pos
		if (pos - prev).Magnitude > 0.01 then
			orbTrail.CFrame = CFrame.lookAt(pos, prev) * CFrame.new(0, 0, -2)
		end
		RunService.RenderStepped:Wait()
	end
	orb:Destroy()
	orbGlow:Destroy()
	orbTrail:Destroy()

	-- landing: dark crater ring + ember ring tear outward, ground thump
	local groundHit = workspace:Raycast(center, Vector3.new(0, -40, 0), (function()
		local rp = RaycastParams.new()
		rp.FilterType = Enum.RaycastFilterType.Exclude
		rp.FilterDescendantsInstances = { folder, localPlayer.Character :: Instance }
		return rp
	end)())
	local groundY = if groundHit then groundHit.Position.Y + 0.2 else center.Y - 9
	local ground = CFrame.new(center.X, groundY, center.Z) * CFrame.Angles(0, 0, math.rad(90))
	for i, col in { SOOT, EMBER } do
		local ring = fxPart("VoidLand", Enum.PartType.Cylinder, col, if i == 1 then Enum.Material.SmoothPlastic else Enum.Material.Neon, folder)
		ring.Size = Vector3.new(0.3, 2, 2)
		ring.CFrame = ground + Vector3.new(0, i * 0.05, 0)
		ring.Transparency = if i == 1 then 0.2 else 0.1
		TweenService:Create(ring, TweenInfo.new(0.45 + i * 0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Size = Vector3.new(0.3, Config.VOID_PULL_RADIUS * 2, Config.VOID_PULL_RADIUS * 2),
			Transparency = 1,
		}):Play()
	end
	SfxPlayer.Play("CompactorSlam", 0.55, 0.8)
	if isMine then
		FirstPersonView.Hitstop(0.06)
		FirstPersonView.CameraShake(0.015, 0.2)
	end

	-- ===== B. the hole =====
	-- black Neon renders flat pure black (no lighting) = a true hole in the world
	local core = fxPart("VoidCore", Enum.PartType.Ball, Color3.new(0, 0, 0), Enum.Material.Neon, folder)
	-- dark corona just outside the core (Glass would hide the halo inside it, so plain translucent)
	local lens = fxPart("VoidLens", Enum.PartType.Ball, Color3.fromRGB(30, 8, 4), Enum.Material.SmoothPlastic, folder)
	lens.Transparency = 0.7
	-- photon ring: segments laid in a circle, turned to face the camera every frame (the bright halo)
	local ringSegs: { BasePart } = {}
	for i = 1, RING_SEGMENTS do
		local seg = fxPart("VoidHalo", Enum.PartType.Block, if i % 3 == 0 then EMBER else HOT, Enum.Material.Neon, folder)
		seg.Transparency = 0.05
		table.insert(ringSegs, seg)
	end
	-- accretion disk: layered discs, darker outside, hotter inside
	local discs: { { Part: Part, Scale: number } } = {}
	for i, spec in { { CRIMSON, 4.2, 0.6 }, { Color3.fromRGB(190, 60, 15), 3.0, 0.5 }, { EMBER, 2.0, 0.35 } } do
		if not (IS_TOUCH and i == 2) then
			local d = fxPart("VoidDisc", Enum.PartType.Cylinder, spec[1], Enum.Material.Neon, folder)
			d.Transparency = spec[3]
			table.insert(discs, { Part = d, Scale = spec[2] })
		end
	end
	-- orbiting sparks: faster close in, slower far out
	local orbiters: { { Part: BasePart, R: number, A: number, Y: number } } = {}
	for _ = 1, ORBITERS do
		local o = fxPart("VoidSpark", Enum.PartType.Block, if math.random() < 0.6 then EMBER else HOT, Enum.Material.Neon, folder)
		o.Size = Vector3.new(0.15, 0.15, 0.6 + math.random() * 1.2)
		table.insert(orbiters, { Part = o, R = 1.2 + math.random() * 2.6, A = math.random() * math.pi * 2, Y = (math.random() - 0.5) * 0.25 })
	end
	local glow = Instance.new("PointLight")
	glow.Color = EMBER
	glow.Range = 30
	glow.Brightness = 4
	glow.Parent = core
	-- black smoke vortex sucked in from the whole pull radius
	local field = fxPart("VoidField", Enum.PartType.Ball, SOOT, Enum.Material.SmoothPlastic, folder)
	field.Transparency = 1
	field.Size = Vector3.new(1, 1, 1) * Config.VOID_PULL_RADIUS * 1.6
	field.Position = center
	local smoke = Instance.new("ParticleEmitter")
	smoke.Texture = SMOKE_TEX
	smoke.Shape = Enum.ParticleEmitterShape.Sphere
	smoke.ShapeInOut = Enum.ParticleEmitterShapeInOut.Inward
	smoke.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
	smoke.Speed = NumberRange.new(20, 30)
	smoke.Lifetime = NumberRange.new(0.8, 1.2)
	smoke.Rotation = NumberRange.new(0, 360)
	smoke.RotSpeed = NumberRange.new(-260, 260)
	smoke.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.5), NumberSequenceKeypoint.new(0.5, 3), NumberSequenceKeypoint.new(1, 0.3) })
	smoke.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.35, 0.5), NumberSequenceKeypoint.new(1, 1) })
	smoke.Color = ColorSequence.new(Color3.fromRGB(30, 24, 22), Color3.fromRGB(70, 22, 12))
	smoke.LightEmission = 0
	smoke.Enabled = false
	smoke.Parent = field
	local embers = smoke:Clone()
	embers.Name = "Embers"
	embers.Size = NumberSequence.new(0.35, 0.05)
	embers.Color = ColorSequence.new(EMBER, HOT)
	embers.LightEmission = 1
	embers.Transparency = NumberSequence.new(0)
	embers.Speed = NumberRange.new(30, 42)
	embers.Parent = field

	local counterLbl = bigLabel(center + Vector3.new(0, 7, 0), folder, "", Color3.new(1, 1, 1), 46, 1e9)
	local rumble = SfxPlayer.CreateSpatialLoop("CompactorCrushLoop", core, 12, 140)
	if rumble then
		rumble.PlaybackSpeed = 0.3
		rumble:Play()
	end
	local roar = SfxPlayer.CreateSpatialLoop("AmbienceRumble", core, 12, 140)
	if roar then
		roar.Volume *= 3
		roar:Play()
	end

	local lastCount = 0
	local nextEmit = 0
	local nextBolt = 0
	local spin = 0
	local collapseStart = endsAt - 0.3
	local nearOn = false
	local partsBuf: { BasePart } = {}
	local cfBuf: { CFrame } = {}
	while hole.Parent and workspace:GetServerTimeNow() < collapseStart do
		local dt = RunService.RenderStepped:Wait()
		local now = workspace:GetServerTimeNow()
		local count = (hole:GetAttribute("Count") :: number?) or 0
		local life = math.clamp((now - landAt) / math.max(0.1, collapseStart - landAt), 0, 1)
		local grow = math.min(1, (now - landAt) / 0.35) -- pops open fast, then keeps feeding
		local r = (2.4 + count * 0.09 + life * 1.4) * (0.3 + 0.7 * grow) -- core radius
		spin += dt
		table.clear(partsBuf)
		table.clear(cfBuf)
		core.Size = Vector3.new(r, r, r) * 2
		core.Position = center
		lens.Size = Vector3.new(r, r, r) * 2.25
		lens.Position = center
		-- halo faces the camera: ring of segments in the camera's view plane, breathing slightly
		local camCF = CFrame.lookAt(center, cam.CFrame.Position)
		local haloR = r * 1.18 * (1 + math.sin(spin * 7) * 0.03)
		local segLen = 2 * math.pi * haloR / RING_SEGMENTS * 1.15
		for i, seg in ringSegs do
			local a = (i / RING_SEGMENTS) * math.pi * 2 + spin * 0.6
			seg.Size = Vector3.new(segLen, 0.22 + r * 0.05, 0.1)
			table.insert(partsBuf, seg)
			table.insert(cfBuf, camCF * CFrame.new(math.cos(a) * haloR, math.sin(a) * haloR, 0) * CFrame.Angles(0, 0, a + math.pi / 2))
		end
		-- tilted disk + Kepler-ish orbiters
		local tilt = CFrame.new(center) * CFrame.Angles(math.rad(14), 0, math.rad(6))
		for i, d in discs do
			d.Part.Size = Vector3.new(0.08 + i * 0.02, r * d.Scale * 2, r * d.Scale * 2)
			table.insert(partsBuf, d.Part)
			table.insert(cfBuf, tilt * CFrame.Angles(0, spin * (2.4 - i * 0.5), 0) * CFrame.Angles(0, 0, math.rad(90)))
		end
		for _, o in orbiters do
			local orR = o.R * r
			o.A += dt * 9 / o.R
			local pos = tilt * Vector3.new(math.cos(o.A) * orR, o.Y * r, math.sin(o.A) * orR)
			local ahead = tilt * Vector3.new(math.cos(o.A + 0.1) * orR, o.Y * r, math.sin(o.A + 0.1) * orR)
			table.insert(partsBuf, o.Part)
			table.insert(cfBuf, CFrame.lookAt(pos, ahead))
		end
		workspace:BulkMoveTo(partsBuf, cfBuf, Enum.BulkMoveMode.FireCFrameChanged)
		glow.Range = 24 + r * 4

		if os.clock() >= nextEmit then
			nextEmit = os.clock() + 0.08
			smoke:Emit(if IS_TOUCH then 3 else 7)
			embers:Emit(if IS_TOUCH then 2 else 5)
		end
		if os.clock() >= nextBolt then
			nextBolt = os.clock() + 0.12 + math.random() * 0.25
			lightning(folder, center, r * (2.5 + math.random() * 2.5))
		end
		if count > lastCount then
			SfxPlayer.Play("BreakMetal", 0.45 + math.random() * 0.15, 0.4) -- metal crushed into the core
			lastCount = count
		end
		counterLbl.Text = if count > 0 then "x" .. count else ""
		if rumble then
			rumble.PlaybackSpeed = 0.3 + life * 0.45 -- rumble climbs toward the collapse
		end

		-- feel the pull: everyone but the thrower is dragged toward the core (we own our own physics)
		local root = localRoot()
		local dist = if root then (root.Position - center).Magnitude else math.huge
		if root and not isMine and dist < Config.VOID_PLAYER_PULL_RADIUS and dist > r + 2 then
			local flat = Vector3.new(center.X - root.Position.X, 0, center.Z - root.Position.Z)
			local strength = (1 - dist / Config.VOID_PLAYER_PULL_RADIUS) ^ 0.6 * grow
			root.CFrame += flat.Unit * Config.VOID_PLAYER_PULL_SPEED * strength * dt
			FirstPersonView.CameraShake(0.004 + strength * 0.01, 0.05)
		end
		-- world goes dark and red-tinted around the hole
		local near = dist < Config.VOID_FX_NEAR_RADIUS
		if near ~= nearOn then
			nearOn = near
			FirstPersonView.SetFovOffset(if near then 5 else 0)
			TweenService:Create(getVoidCC(), TweenInfo.new(0.35), {
				Brightness = if near then -0.28 else 0,
				Contrast = if near then 0.35 else 0,
				Saturation = if near then -0.45 else 0,
				TintColor = if near then Color3.fromRGB(255, 225, 215) else Color3.new(1, 1, 1),
			}):Play()
		end
	end

	-- ===== C. collapse: everything pinches to a point, holds, then detonates =====
	local pinch = TweenInfo.new(0.15, Enum.EasingStyle.Back, Enum.EasingDirection.In)
	for _, p in folder:GetChildren() do
		if p:IsA("BasePart") and p.Name ~= "VoidField" and p.Name ~= "VoidLabel" then
			TweenService:Create(p, pinch, { Size = Vector3.new(0.1, 0.1, 0.1), Position = center }):Play()
		end
	end
	if rumble then
		rumble:Stop()
	end
	if roar then
		roar:Stop()
	end
	local root = localRoot()
	local dist = if root then (root.Position - center).Magnitude else math.huge
	if dist < Config.VOID_FX_NEAR_RADIUS + 20 then
		SfxPlayer.Play("PunchWhooshHeavy", 0.35, 1.2) -- vacuum inhale
	end
	task.wait(0.15)
	local count = (hole:GetAttribute("Count") :: number?) or 0
	for _, p in folder:GetChildren() do
		if p:IsA("BasePart") and p.Name ~= "VoidField" and p.Name ~= "VoidLabel" then
			p:Destroy()
		end
	end
	counterLbl.Text = ""
	if dist < Config.VOID_FX_NEAR_RADIUS then
		FirstPersonView.Hitstop(0.12)
		FirstPersonView.CameraShake(0.05, 0.35)
	end
	SfxPlayer.Play("CompactorSlam", 0.7, if dist < Config.VOID_FX_NEAR_RADIUS then 1.2 else 0.7)
	SfxPlayer.Play("BreakMetal", 0.6, if dist < Config.VOID_FX_NEAR_RADIUS then 1.1 else 0.6)
	SfxPlayer.Play("PunchWhooshHeavy", 0.6, 1.0)
	-- white-hot flash, then black + ember shock rings, smoke burst outward
	local flash = fxPart("VoidFlash", Enum.PartType.Ball, HOT, Enum.Material.Neon, folder)
	flash.Size = Vector3.new(2, 2, 2)
	flash.Position = center
	TweenService:Create(flash, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(22, 22, 22),
		Transparency = 1,
	}):Play()
	for i, spec in { { SOOT, Enum.Material.SmoothPlastic, 0.1, 0.6 }, { EMBER, Enum.Material.Neon, 0, 0.45 }, { HOT, Enum.Material.Neon, 0, 0.3 } } do
		local ring = fxPart("VoidShock", Enum.PartType.Cylinder, spec[1], spec[2], folder)
		ring.Size = Vector3.new(0.4, 3, 3)
		ring.CFrame = ground + Vector3.new(0, 0.1 * i, 0)
		ring.Transparency = spec[3]
		local d = Config.VOID_PULL_RADIUS * 2 * (1.1 - i * 0.15)
		TweenService:Create(ring, TweenInfo.new(spec[4], Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Size = Vector3.new(0.4, d, d),
			Transparency = 1,
		}):Play()
	end
	local burst = smoke:Clone()
	burst.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
	burst.Speed = NumberRange.new(40, 60)
	burst.Parent = flash
	burst:Emit(if IS_TOUCH then 25 else 60)
	if count > 0 then
		bigLabel(center + Vector3.new(0, 5, 0), folder, "+" .. count .. " SCRAP!", Color3.fromRGB(255, 220, 120), 80, 1.3)
	end
	-- blast throws nearby players outward (no damage)
	if root and dist < Config.VOID_PLAYER_PULL_RADIUS then
		local flat = Vector3.new(root.Position.X - center.X, 0, root.Position.Z - center.Z)
		local out = if flat.Magnitude > 0.1 then flat.Unit else Vector3.new(1, 0, 0)
		local k = 1 - dist / Config.VOID_PLAYER_PULL_RADIUS * 0.6
		PunchController.ApplyKnockback(out * Config.VOID_BLAST_KNOCKBACK * k + Vector3.new(0, 30 * k, 0))
	end
	if nearOn then
		FirstPersonView.SetFovOffset(0)
		TweenService:Create(getVoidCC(), TweenInfo.new(0.6), { Brightness = 0, Contrast = 0, Saturation = 0, TintColor = Color3.new(1, 1, 1) }):Play()
	end
	task.delay(2, function()
		folder:Destroy()
	end)
end

function VoidController.Init()
	task.spawn(function()
		local holes = workspace:WaitForChild("VoidHoles")
		holes.ChildAdded:Connect(function(child: Instance)
			if child:IsA("BasePart") then
				task.spawn(renderHole, child)
			end
		end)
	end)
end

return VoidController
