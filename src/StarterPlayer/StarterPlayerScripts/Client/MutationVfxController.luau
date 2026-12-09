--!strict
-- Nearby mutated objects reuse a fixed pool of client-only auras.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local TRASH_POOL_SIZE = 12
local ITEM_POOL_SIZE = 8
local TRASH_MAX_DIST = 65
local ITEM_MAX_DIST = 90
local REFRESH_INTERVAL = 0.18
local ANIMATION_INTERVAL = 1 / 30
local ACCENTS_PER_RIG = 5
local TRASH_TAGS = { "PunchableTrash" }
local ITEM_TAGS = { "ScrapItem", "TrashCube", "MutatedTowerCube" }

type Motion = "chips" | "sparks" | "bubbles" | "embers" | "orbit"
type Style = {
	colors: { Color3 },
	motion: Motion,
	cycle: number,
	id: string,
	particle: string,
}
type AuraRig = {
	Host: Part,
	Particles: ParticleEmitter,
	Accents: { Part },
	Trails: { Trail },
	Ribbons: { Beam },
	Target: BasePart?,
	Style: Style?,
	Phase: number,
}
type Candidate = { part: BasePart, style: Style, distance: number }

local function palette(a: string, b: string, c: string): { Color3 }
	return { Color3.fromHex(a), Color3.fromHex(b), Color3.fromHex(c) }
end

local function style(id: string, colors: { Color3 }, motion: Motion, cycle: number, particle: string): Style
	return { id = id, colors = colors, motion = motion, cycle = cycle, particle = particle }
end

local STYLES: { [string]: Style } = {
	Rusted = style("Rusted", palette("60362B", "A8552D", "D79553"), "chips", 3.1, "rbxassetid://118454347940956"),
	Volt = style("Volt", palette("2955FF", "23DCF8", "D6FCFF"), "sparks", 1.4, "rbxassetid://94658048400604"),
	Toxic = style("Toxic", palette("047B67", "47C875", "D9F894"), "bubbles", 2.8, "rbxassetid://78564997952226"),
	Molten = style(
		"Molten",
		palette("DC2E29", "FF6426", "FFD361"),
		"embers",
		2.3,
		"rbxasset://textures/particles/fire_main.dds"
	),
	Void = style(
		"Void",
		palette("31104F", "7D46D6", "BB91FF"),
		"orbit",
		2.6,
		"rbxasset://textures/particles/smoke_main.dds"
	),
	Starforged = style(
		"Starforged",
		palette("9A63EF", "F4BC5D", "FFF3BE"),
		"orbit",
		2.0,
		"rbxassetid://119645012596917"
	),
	BlightVoid = style(
		"BlightVoid",
		palette("8E3BFA", "5AE033", "D2FF86"),
		"bubbles",
		2.8,
		"rbxassetid://123408571801526"
	),
	BioPlasma = style("BioPlasma", palette("256AC8", "26C6AF", "B9F5D0"), "orbit", 1.9, "rbxassetid://113966890202961"),
	SlagCore = style("SlagCore", palette("A3342E", "FF842A", "FFC581"), "chips", 2.8, "rbxassetid://104796180390592"),
}

local MutationVfxController = {}

local function createFxPart(name: string): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	return part
end

local function createAuraRig(parent: Folder, name: string, index: number): AuraRig
	local host = createFxPart(name)
	host.Size = Vector3.one

	local particles = Instance.new("ParticleEmitter")
	particles.Name = "MutationMotes"
	particles.Enabled = false
	particles.LightInfluence = 0
	particles.Shape = Enum.ParticleEmitterShape.Sphere
	particles.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
	particles.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
	particles.Rotation = NumberRange.new(0, 360)
	particles.RotSpeed = NumberRange.new(-70, 70)
	particles.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.4),
		NumberSequenceKeypoint.new(0.35, 0.2),
		NumberSequenceKeypoint.new(1, 1),
	})
	particles.Parent = host

	local accents = {}
	local trails = {}
	for i = 1, ACCENTS_PER_RIG do
		local part = createFxPart("MutationAccent")
		part.Material = Enum.Material.Neon
		part.Parent = host
		table.insert(accents, part)
		if i <= 2 then
			local top = Instance.new("Attachment")
			top.Parent = part
			local bottom = Instance.new("Attachment")
			bottom.Parent = part
			local trail = Instance.new("Trail")
			trail.Name = "MutationAfterglow"
			trail.Attachment0 = top
			trail.Attachment1 = bottom
			trail.FaceCamera = true
			trail.LightEmission = 0.66
			trail.LightInfluence = 0
			trail.MinLength = 0.04
			trail.Enabled = false
			trail.WidthScale = NumberSequence.new(1, 0)
			trail.Transparency = NumberSequence.new(0.24, 1)
			trail.Parent = part
			trails[i] = trail
		end
	end

	local ribbons = {}
	for _ = 1, 2 do
		local from = Instance.new("Attachment")
		from.Parent = host
		local to = Instance.new("Attachment")
		to.Parent = host
		local beam = Instance.new("Beam")
		beam.Name = "MutationRibbon"
		beam.Attachment0 = from
		beam.Attachment1 = to
		beam.Enabled = false
		beam.FaceCamera = true
		beam.LightEmission = 0.75
		beam.LightInfluence = 0
		beam.Segments = 12
		beam.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.86),
			NumberSequenceKeypoint.new(0.26, 0.08),
			NumberSequenceKeypoint.new(1, 0.86),
		})
		beam.Parent = host
		table.insert(ribbons, beam)
	end

	host.Parent = parent
	return {
		Host = host,
		Particles = particles,
		Accents = accents,
		Trails = trails,
		Ribbons = ribbons,
		Target = nil,
		Style = nil,
		Phase = index * 0.37,
	}
end

local function assignRig(rig: AuraRig, target: BasePart?, style: Style?)
	if rig.Target == target and rig.Style == style then
		return
	end

	rig.Target = target
	rig.Style = style
	rig.Particles.Enabled = false
	rig.Particles:Clear()
	for _, beam in rig.Ribbons do
		beam.Enabled = false
	end
	for _, accent in rig.Accents do
		accent.Transparency = 1
	end
	for _, trail in rig.Trails do
		trail.Enabled = false
		trail:Clear()
	end
	if not target or not style then
		return
	end

	local motion = style.motion
	local dust = motion == "chips" or motion == "bubbles"
	for i, beam in rig.Ribbons do
		beam.Color = ColorSequence.new(style.colors[i], style.colors[i + 1])
	end
	local sparks = motion == "sparks"
	rig.Particles.Texture = style.particle
	local flipbook = style.id == "Volt" or style.id == "BioPlasma"
	rig.Particles.FlipbookLayout = if flipbook
		then Enum.ParticleFlipbookLayout.Grid4x4
		else Enum.ParticleFlipbookLayout.None
	rig.Particles.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
	rig.Particles.LightEmission = if dust then 0.12 else 0.65
	rig.Particles.Rate = if motion == "orbit" then 4 else 6
	rig.Particles.Lifetime = if sparks then NumberRange.new(0.18, 0.38) else NumberRange.new(0.4, 0.85)
	rig.Particles.Speed = if sparks then NumberRange.new(1.5, 3.5) else NumberRange.new(0.2, 0.85)
	rig.Particles.Acceleration =
		Vector3.new(0, if motion == "embers" then 5.5 elseif motion == "bubbles" then 2.5 else 0, 0)
	rig.Particles.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, style.colors[3]),
		ColorSequenceKeypoint.new(0.45, style.colors[2]),
		ColorSequenceKeypoint.new(1, style.colors[1]),
	})
	local shape = if motion == "bubbles" then Enum.PartType.Ball else Enum.PartType.Block
	for _, accent in rig.Accents do
		accent.Shape = shape
		accent.Material = if motion == "chips"
			then Enum.Material.Metal
			elseif motion == "bubbles" then Enum.Material.SmoothPlastic
			else Enum.Material.Neon
	end
	for i, trail in rig.Trails do
		trail.Color = ColorSequence.new(style.colors[3], style.colors[i])
		trail.Lifetime = if motion == "orbit" then 0.32 else 0.18
	end
end

local function animateRibbons(rig: AuraRig, style: Style, position: Vector3, size: Vector3, unit: number, t: number)
	local motion = style.motion
	if motion ~= "orbit" and motion ~= "sparks" then
		return
	end
	for i, beam in rig.Ribbons do
		local from = beam.Attachment0 :: Attachment
		local to = beam.Attachment1 :: Attachment
		if motion == "orbit" then
			local isStar = style.id == "Starforged"
			local isBio = style.id == "BioPlasma"
			local angle = t * (if isBio then 2.5 elseif isStar then 0.95 else -1.9) + i * math.pi
			local sweep = if isStar then 2.8 elseif isBio then 1.85 else 2.25
			local radius = math.max(size.X, size.Z) * (if isStar then 0.59 + i * 0.095 else 0.67) + unit
			local lift = if isBio then size.Y * (i - 1.5) * 0.65 else 0
			local roll = if isStar then 0.08 elseif i == 1 then -0.46 else 0.38
			local plane = CFrame.new(position + Vector3.yAxis * lift) * CFrame.Angles(0.16 * i, 0, roll)
			local x, z = math.cos(angle), math.sin(angle)
			local endX, endZ = math.cos(angle + sweep), math.sin(angle + sweep)
			from.WorldCFrame = plane
				* CFrame.fromMatrix(Vector3.new(x, 0, z) * radius, Vector3.new(-z, 0, x), Vector3.yAxis)
			to.WorldCFrame = plane
				* CFrame.fromMatrix(Vector3.new(endX, 0, endZ) * radius, Vector3.new(-endZ, 0, endX), Vector3.yAxis)
			local handle = 4 / 3 * math.tan(sweep / 4) * radius
			beam.CurveSize0 = handle
			beam.CurveSize1 = handle
			beam.Width0 = unit * (if isStar then 1.18 else 1.35)
			beam.Width1 = unit * 0.08
			beam.Enabled = true
		else
			local pulse = t * 3.5 + i * 0.46
			beam.Enabled = pulse % 1 < 0.32
			if beam.Enabled then
				local angle = math.floor(pulse) * 2.4 + i * 2.6
				local direction = Vector3.new(math.cos(angle), 0, math.sin(angle))
				local side = Vector3.yAxis:Cross(direction)
				local start = position + direction * (math.max(size.X, size.Z) * 0.4) + Vector3.yAxis * (size.Y * 0.27)
				local finish = start + direction * (unit * 3.8) + Vector3.yAxis * (unit * (i - 1.5) * 3)
				from.WorldCFrame = CFrame.fromMatrix(start, side, Vector3.yAxis)
				to.WorldCFrame = CFrame.fromMatrix(finish, side, Vector3.yAxis)
				beam.CurveSize0 = unit * 1.1
				beam.CurveSize1 = unit * 1.1
				beam.Width0 = unit * 0.78
				beam.Width1 = unit * 0.13
			end
		end
	end
end

local function animateRig(rig: AuraRig, now: number)
	local target, style = rig.Target, rig.Style
	if not target or not style then
		return
	end
	if not target:IsDescendantOf(workspace) or target:GetAttribute("Broken") or target:GetAttribute("Claimed") then
		assignRig(rig, nil, nil)
		return
	end

	local t = now + rig.Phase
	local step = (t / style.cycle % 1) * #style.colors
	local index = math.floor(step)
	local blend = 0.5 - 0.5 * math.cos((step % 1) * math.pi)
	local color = style.colors[index + 1]:Lerp(style.colors[(index + 1) % #style.colors + 1], blend)
	local size = target.Size
	local unit = math.clamp(math.max(size.X, size.Y, size.Z) * 0.12, 0.14, 0.55)
	local position = target.Position
	local emitterSize = size * 0.8
	if rig.Host.Size ~= emitterSize then
		rig.Host.Size = emitterSize
		rig.Particles.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, unit * 0.4),
			NumberSequenceKeypoint.new(0.4, unit * 1.5),
			NumberSequenceKeypoint.new(1, 0),
		})
	end
	rig.Host.CFrame = target.CFrame
	rig.Particles.Enabled = true

	local offsetX, offsetZ = size.X * 0.55 + unit, size.Z * 0.55 + unit
	local height = size.Y * 0.5
	local motion = style.motion
	animateRibbons(rig, style, position, size, unit, t)
	for i, accent in rig.Accents do
		local phase = i / ACCENTS_PER_RIG
		local angle = t * 1.5 + phase * math.pi * 2
		local progress = (t * (if motion == "embers" then 1.25 else 0.72) + phase) % 1
		local visibility = math.sin(progress * math.pi)
		local y = height * (progress * 2 - 1)
		local radius = 1
		local dimensions = Vector3.one * unit

		if motion == "sparks" then
			angle = (math.floor(t * 3 + phase) * 2.4 + i * 1.6)
			radius = 0.9 + progress * 0.28
			y = height * math.sin(angle * 1.7)
			visibility = math.max(0, 1 - ((t * 3 + phase) % 1) * 3) ^ 2
			dimensions = Vector3.new(0.3, 0.3, 3.1) * unit
		elseif motion == "orbit" then
			angle = t * (if style.id == "Void" then -2.1 else 2.4) + phase * math.pi * 2
			y = math.sin(angle) * (height * 0.8 + unit * 2)
			visibility = 0.52 + 0.37 * math.sin(angle * 2)
			dimensions = Vector3.new(0.36, 0.36, if style.id == "Starforged" then 1.25 else 1.8) * unit
		elseif motion == "bubbles" then
			y += unit * 3.8 * progress
			if style.id == "BlightVoid" then
				radius = 1.27 - progress * 0.68
				visibility *= 0.78
			else
				visibility *= 0.7
			end
			dimensions *= 0.65 + progress * 1.35
		elseif motion == "embers" then
			y += unit * 5 * progress
			radius = 0.65 + progress * 0.48
			dimensions = Vector3.new(0.38, 1.85, 0.38) * unit
		else
			local slag = style.id == "SlagCore"
			y = -height * 0.8 + visibility * unit * (if slag then 3.8 else 1.6)
			radius = 0.78 + progress * 0.48
			dimensions = Vector3.new(0.9, 0.45, 1.3) * unit
		end

		local x, z = math.cos(angle), math.sin(angle)
		local offset = Vector3.new(x * offsetX * radius, y, z * offsetZ * radius)
		local tangent = if motion == "sparks" then Vector3.new(x, 0.2, z) else Vector3.new(-z, 0, x)
		accent.CFrame = CFrame.lookAlong(position + offset, tangent)
			* CFrame.Angles(0, 0, if motion == "chips" or style.id == "Starforged" then t * 2 + i else 0)
		accent.Size = dimensions
		accent.Color = color:Lerp(style.colors[(i - 1) % #style.colors + 1], 0.45)
		accent.Transparency = 1 - visibility * 0.86

		local trail = rig.Trails[i]
		if trail then
			local useTrail = motion == "orbit" or (motion == "embers" and progress < 0.84)
			if useTrail then
				local top = trail.Attachment0 :: Attachment
				local bottom = trail.Attachment1 :: Attachment
				top.Position = Vector3.yAxis * unit * 0.5
				bottom.Position = -top.Position
				trail.Enabled = true
			elseif trail.Enabled then
				trail.Enabled = false
				trail:Clear()
			end
		end
	end
end

local function fillPool(pool: { AuraRig }, tags: { string }, origin: Vector3, maxDist: number)
	local maxDistSq = maxDist * maxDist
	local candidates: { Candidate } = {}
	local seen: { [BasePart]: boolean } = {}
	for _, tag in tags do
		for _, instance in CollectionService:GetTagged(tag) do
			if
				instance:IsA("BasePart")
				and instance:IsDescendantOf(workspace)
				and not seen[instance]
				and not instance:GetAttribute("Broken")
				and not instance:GetAttribute("Claimed")
			then
				local mutation = instance:GetAttribute("Mutation")
				local style = if typeof(mutation) == "string" then STYLES[mutation] else nil
				if style then
					local offset = instance.Position - origin
					local distance = offset:Dot(offset)
					if distance <= maxDistSq then
						seen[instance] = true
						table.insert(candidates, { part = instance, style = style, distance = distance })
					end
				end
			end
		end
	end

	table.sort(candidates, function(a, b)
		return a.distance < b.distance
	end)

	-- Keep a target's rig when nearby objects trade places in the distance sort.
	local wanted: { [BasePart]: Style } = {}
	local selectedCount = math.min(#pool, #candidates)
	for i = 1, selectedCount do
		local candidate = candidates[i]
		wanted[candidate.part] = candidate.style
	end
	local available: { AuraRig } = {}
	for _, rig in pool do
		local target = rig.Target
		local style = if target then wanted[target] else nil
		if target and style then
			assignRig(rig, target, style)
			wanted[target] = nil
		else
			table.insert(available, rig)
		end
	end
	local slot = 1
	for i = 1, selectedCount do
		local candidate = candidates[i]
		if wanted[candidate.part] then
			assignRig(available[slot], candidate.part, candidate.style)
			slot += 1
		end
	end
	for i = slot, #available do
		assignRig(available[i], nil, nil)
	end
end

function MutationVfxController.Init()
	local localPlayer = Players.LocalPlayer
	local folder = Instance.new("Folder")
	folder.Name = "ClientMutationVFX"
	folder.Parent = workspace

	local trashPool: { AuraRig } = {}
	local itemPool: { AuraRig } = {}
	for i = 1, TRASH_POOL_SIZE do
		trashPool[i] = createAuraRig(folder, "TrashAura_" .. i, i)
	end
	for i = 1, ITEM_POOL_SIZE do
		itemPool[i] = createAuraRig(folder, "ItemAura_" .. i, i + TRASH_POOL_SIZE)
	end

	local refresh = REFRESH_INTERVAL
	local animation = ANIMATION_INTERVAL
	RunService.Heartbeat:Connect(function(dt: number)
		refresh += dt
		animation += dt
		if refresh >= REFRESH_INTERVAL then
			refresh %= REFRESH_INTERVAL
			local root = localPlayer.Character and localPlayer.Character:FindFirstChild("HumanoidRootPart")
			local camera = workspace.CurrentCamera
			local origin = if root and root:IsA("BasePart")
				then root.Position
				elseif camera then camera.CFrame.Position
				else nil
			if origin then
				fillPool(trashPool, TRASH_TAGS, origin, TRASH_MAX_DIST)
				fillPool(itemPool, ITEM_TAGS, origin, ITEM_MAX_DIST)
			end
		end
		if animation >= ANIMATION_INTERVAL then
			animation %= ANIMATION_INTERVAL
			local now = os.clock()
			for _, rig in trashPool do
				animateRig(rig, now)
			end
			for _, rig in itemPool do
				animateRig(rig, now)
			end
		end
	end)
end

return MutationVfxController
