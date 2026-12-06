--!strict
-- Client-pooled, distance-culled mutation aura VFX (LihFolk Vault V2 compliant:
-- zero server-side emitters, zero per-piece Highlights, LightInfluence = 0, dark contrast layer, Shadows = false).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ScrapLoopMath = require(Shared:WaitForChild("ScrapLoopMath"))

local STAR_TEXTURE = "rbxassetid://108734899748242"
local DUST_TEXTURE = "rbxassetid://118454347940956"

local TRASH_POOL_SIZE = 12
local ITEM_POOL_SIZE = 8
local TRASH_MAX_DIST = 65
local ITEM_MAX_DIST = 90
local REFRESH_INTERVAL = 0.18

type AuraRig = {
	Host: Part,
	Bright: ParticleEmitter,
	DarkRim: ParticleEmitter,
	Light: PointLight,
	Target: BasePart?,
	ActiveMutation: string,
}

local MutationVfxController = {}

local function resolveMutationStyle(mutName: string): (Color3, Color3)
	local mutDef = ScrapLoopMath.MUTATION_DEFS[mutName :: ScrapLoopMath.MutationId]
	if mutDef then
		return Color3.fromRGB(mutDef.ColorRGB[1], mutDef.ColorRGB[2], mutDef.ColorRGB[3]),
			Color3.fromRGB(mutDef.DarkRimRGB[1], mutDef.DarkRimRGB[2], mutDef.DarkRimRGB[3])
	end
	for _, rec in ScrapLoopMath.FUSION_RECIPES do
		if rec.Id == mutName then
			return Color3.fromRGB(rec.ColorRGB[1], rec.ColorRGB[2], rec.ColorRGB[3]),
				Color3.fromRGB(rec.DarkRimRGB[1], rec.DarkRimRGB[2], rec.DarkRimRGB[3])
		end
	end
	return Color3.fromRGB(255, 220, 112), Color3.fromRGB(36, 24, 14)
end

local function createAuraRig(parent: Instance, name: string, baseScale: number): AuraRig
	local host = Instance.new("Part")
	host.Name = name
	host.Size = Vector3.new(baseScale, baseScale, baseScale)
	host.Transparency = 1
	host.Anchored = true
	host.CanCollide = false
	host.CanQuery = false
	host.CanTouch = false
	host.Massless = true
	host.CastShadow = false
	host.Parent = parent

	-- Bright aura sparkles/wisps (mounted directly on Part so Sphere emission works cleanly)
	local bright = Instance.new("ParticleEmitter")
	bright.Name = "AuraBright"
	bright.Texture = STAR_TEXTURE
	bright.LightInfluence = 0
	bright.LightEmission = 0.45
	bright.Shape = Enum.ParticleEmitterShape.Sphere
	bright.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
	bright.Rate = 7
	bright.Lifetime = NumberRange.new(0.65, 1.05)
	bright.Speed = NumberRange.new(0.6, 1.8)
	bright.Rotation = NumberRange.new(0, 360)
	bright.RotSpeed = NumberRange.new(-110, 110)
	bright.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.14),
		NumberSequenceKeypoint.new(0.45, 0.42),
		NumberSequenceKeypoint.new(1, 0),
	})
	bright.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.25),
		NumberSequenceKeypoint.new(0.7, 0.45),
		NumberSequenceKeypoint.new(1, 1),
	})
	bright.Enabled = false
	bright.Parent = host

	-- Dark contrast rim layer (prevents bright additive colors turning into white blobs under Bloom)
	local darkRim = Instance.new("ParticleEmitter")
	darkRim.Name = "AuraDarkRim"
	darkRim.Texture = DUST_TEXTURE
	darkRim.LightInfluence = 0
	darkRim.LightEmission = 0
	darkRim.ZOffset = -0.15
	darkRim.Shape = Enum.ParticleEmitterShape.Sphere
	darkRim.Rate = 5
	darkRim.Lifetime = NumberRange.new(0.75, 1.15)
	darkRim.Speed = NumberRange.new(0.3, 1.1)
	darkRim.Rotation = NumberRange.new(0, 360)
	darkRim.RotSpeed = NumberRange.new(-55, 55)
	darkRim.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.4),
		NumberSequenceKeypoint.new(0.5, 0.95),
		NumberSequenceKeypoint.new(1, 1.25),
	})
	darkRim.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.55),
		NumberSequenceKeypoint.new(0.6, 0.72),
		NumberSequenceKeypoint.new(1, 1),
	})
	darkRim.Enabled = false
	darkRim.Parent = host

	local light = Instance.new("PointLight")
	light.Name = "AuraLight"
	light.Shadows = false
	light.Range = 7
	light.Brightness = 0.8
	light.Enabled = false
	light.Parent = host

	return {
		Host = host,
		Bright = bright,
		DarkRim = darkRim,
		Light = light,
		Target = nil,
		ActiveMutation = "",
	}
end

local function assignRig(rig: AuraRig, target: BasePart?, mutName: string)
	if not target or not target.Parent or mutName == "" or mutName == "None" then
		if rig.Target ~= nil then
			rig.Target = nil
			rig.ActiveMutation = ""
			rig.Bright.Enabled = false
			rig.DarkRim.Enabled = false
			rig.Light.Enabled = false
		end
		return
	end

	rig.Target = target
	local sizeVec = target.Size
	local span = math.clamp(math.max(sizeVec.X, sizeVec.Y, sizeVec.Z) * 0.75, 1.2, 7.5)
	rig.Host.Size = Vector3.new(span, span, span)
	rig.Host.CFrame = target.CFrame

	if rig.ActiveMutation ~= mutName then
		rig.ActiveMutation = mutName
		local brightCol, darkCol = resolveMutationStyle(mutName)
		rig.Bright.Color = ColorSequence.new(brightCol)
		rig.DarkRim.Color = ColorSequence.new(darkCol)
		rig.Light.Color = brightCol
	end

	rig.Bright.Enabled = true
	rig.DarkRim.Enabled = true
	rig.Light.Enabled = true
end

function MutationVfxController.Init()
	local localPlayer = Players.LocalPlayer
	local folder = workspace:FindFirstChild("ClientMutationVFX")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "ClientMutationVFX"
		folder.Parent = workspace
	end

	local trashPool: { AuraRig } = {}
	for i = 1, TRASH_POOL_SIZE do
		table.insert(trashPool, createAuraRig(folder, "TrashAura_" .. tostring(i), 3.0))
	end

	local itemPool: { AuraRig } = {}
	for i = 1, ITEM_POOL_SIZE do
		table.insert(itemPool, createAuraRig(folder, "ItemAura_" .. tostring(i), 1.6))
	end

	local function fillPool(pool: { AuraRig }, tags: { string }, origin: Vector3, maxDist: number)
		local maxDistSq = maxDist * maxDist
		local candidates: { { part: BasePart, mut: string, d2: number } } = {}

		for _, tagName in tags do
			for _, inst in CollectionService:GetTagged(tagName) do
				if
					inst:IsA("BasePart")
					and inst.Parent
					and not inst:GetAttribute("Broken")
					and not inst:GetAttribute("Claimed")
				then
					local mut = inst:GetAttribute("Mutation")
					if typeof(mut) == "string" and mut ~= "" and mut ~= "None" then
						local delta = inst.Position - origin
						local d2 = delta.X * delta.X + delta.Y * delta.Y + delta.Z * delta.Z
						if d2 <= maxDistSq then
							table.insert(candidates, { part = inst, mut = mut, d2 = d2 })
						end
					end
				end
			end
		end

		table.sort(candidates, function(a, b)
			return a.d2 < b.d2
		end)

		for idx, rig in pool do
			local c = candidates[idx]
			if c then
				assignRig(rig, c.part, c.mut)
			else
				assignRig(rig, nil, "")
			end
		end
	end

	local accum = 0
	RunService.Heartbeat:Connect(function(dt: number)
		-- Keep moving item auras glued to rolling scrap/cubes
		for _, rig in itemPool do
			if rig.Target and rig.Target.Parent then
				rig.Host.CFrame = rig.Target.CFrame
			elseif rig.Target then
				assignRig(rig, nil, "")
			end
		end

		accum += dt
		if accum < REFRESH_INTERVAL then
			return
		end
		accum = 0

		local cam = workspace.CurrentCamera
		local char = localPlayer.Character
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		local origin = if root then root.Position elseif cam then cam.CFrame.Position else nil
		if not origin then
			return
		end

		fillPool(trashPool, { "PunchableTrash" }, origin, TRASH_MAX_DIST)
		fillPool(itemPool, { "ScrapItem", "TrashCube", "MutatedTowerCube" }, origin, ITEM_MAX_DIST)
	end)
end

return MutationVfxController
