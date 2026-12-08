--!strict

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Janitor = require(ReplicatedStorage:WaitForChild("Packages"):WaitForChild("janitor"))
local Shared = ReplicatedStorage:WaitForChild("Shared")
local FistSkinConfig = require(Shared:WaitForChild("FistSkinConfig"))
local ScrapLoopMath = require(Shared:WaitForChild("ScrapLoopMath"))
local UpgradeConfig = require(Shared:WaitForChild("UpgradeConfig"))
local BoxingAnimData = require(script.Parent:WaitForChild("BoxingAnimData"))
local GojoAnimData = require(script.Parent:WaitForChild("GojoAnimData"))
local SfxPlayer = require(script.Parent:WaitForChild("SfxPlayer"))

local localPlayer = Players.LocalPlayer
local FirstPersonView = {}

type RigBones = {
	ForearmL: Bone?,
	ForearmR: Bone?,
	PistonL: Bone?,
	PistonR: Bone?,
	WristL: Bone?,
	WristR: Bone?,
	Thumb1L: Bone?,
	Thumb2L: Bone?,
	Thumb1R: Bone?,
	Thumb2R: Bone?,
	FingersL: { { Bone } },
	FingersR: { { Bone } },
	ByName: { [string]: Bone },
	RestCF: { [Bone]: CFrame },
}

type GloveVisual = {
	Root: Model,
	Parts: { { Part: BasePart, Offset: CFrame } },
}

local viewModel: Model? = nil
local viewModelCleanup = Janitor.new()
local rootPart: BasePart? = nil
local rigBones: RigBones? = nil
local usingMechRig = false
local boxingTracks: { [string]: AnimationTrack } = {}
local playingBoxingTrack: AnimationTrack? = nil

local fallbackGloveL: GloveVisual? = nil
local fallbackGloveR: GloveVisual? = nil
local activeSkinId: FistSkinConfig.FistSkinId? = nil

local leftArmPivot: BasePart? = nil
local rightArmPivot: BasePart? = nil
local rightHandAttachment: Attachment? = nil

local punchLeftTimer = 0
local punchRightTimer = 0
local isGrabbing = false
local grabBlend = 0
local nextSide: "Left" | "Right" = "Right"

-- Blender-sampled animation playback state
local MODEL_SCALE = 3.2
local activeTrack: "Idle" | "PunchR" | "PunchL" | "Combo" | "GojoCast" = "Idle"
local trackElapsed = 0
local animSpeedMult = 1.0
local barrageActive = false
local activeGhostFists = 0
local MAX_GHOST_FISTS = 10

local lastPlayPunchTime = 0
local comboStep = 0

local shakeAmount = 0
local fovKick = 0
local walkBobTime = 0
local camRollPos = 0
local camRollVel = 0
local camPitchKick = 0
local camPitchVel = 0
local camLungePos = 0
local camLungeVel = 0
local impactTremor = 0
local hitstopTimer = 0
local fovOffset = 0 -- ability FOV punch-in (negative = zoom in)
local camShakeTimer = 0 -- real camera shake, only for big ability beats
local camShakeAmp = 0
local lastCamEffectCF = CFrame.identity

local swingTrailL: Trail? = nil
local swingTrailR: Trail? = nil

-- Jump & landing spring bounce state
local jumpBouncePos = 0
local jumpBounceVel = 0
local wasInAir = false
local minAirVelY = 0

local BASE_FOV = 70
local PUNCH_ANIM_DURATION = 0.28

local FINGER_NAMES = { "Index", "Middle", "Ring", "Pinky" }
local GOJO_FINGER_BONES = {
	"Thumb_1_L",
	"Thumb_2_L",
	"Index_1_L",
	"Index_2_L",
	"Index_3_L",
	"Middle_1_L",
	"Middle_2_L",
	"Middle_3_L",
	"Ring_1_L",
	"Ring_2_L",
	"Ring_3_L",
	"Pinky_1_L",
	"Pinky_2_L",
	"Pinky_3_L",
	"Thumb_1_R",
	"Thumb_2_R",
	"Index_1_R",
	"Index_2_R",
	"Index_3_R",
	"Middle_1_R",
	"Middle_2_R",
	"Middle_3_R",
	"Ring_1_R",
	"Ring_2_R",
	"Ring_3_R",
	"Pinky_1_R",
	"Pinky_2_R",
	"Pinky_3_R",
}

local function createFallbackArmAssembly(name: string, parent: Instance): (BasePart, Attachment?)
	local pivot = Instance.new("Part")
	pivot.Name = name .. "Pivot"
	pivot.Size = Vector3.new(0.2, 0.2, 0.2)
	pivot.Transparency = 1
	pivot.Anchored = true
	pivot.CanCollide = false
	pivot.CanQuery = false
	pivot.CanTouch = false
	pivot.Parent = parent

	local forearm = Instance.new("Part")
	forearm.Name = name .. "Arm"
	forearm.Size = Vector3.new(0.42, 0.42, 1.35)
	forearm.Material = Enum.Material.SmoothPlastic
	forearm.Color = Color3.fromRGB(235, 190, 155)
	forearm.Anchored = true
	forearm.CanCollide = false
	forearm.CanQuery = false
	forearm.CanTouch = false
	forearm.Parent = parent

	local glove = Instance.new("Part")
	glove.Name = name .. "Glove"
	glove.Size = Vector3.new(0.62, 0.56, 0.72)
	glove.Material = Enum.Material.Leather
	glove.Color = Color3.fromRGB(185, 35, 32)
	glove.Anchored = true
	glove.CanCollide = false
	glove.CanQuery = false
	glove.CanTouch = false
	glove.Parent = parent

	local handAttach: Attachment? = nil
	if name == "Right" then
		local att = Instance.new("Attachment")
		att.Name = "TetherSource"
		att.Position = Vector3.new(0, 0, -0.35)
		att.Parent = glove
		handAttach = att
	end

	return pivot, handAttach
end

local function positionFallbackArm(model: Model, name: string, cf: CFrame)
	local forearm = model:FindFirstChild(name .. "Arm") :: BasePart?
	local glove = model:FindFirstChild(name .. "Glove") :: BasePart?
	if forearm then
		forearm.CFrame = cf * CFrame.new(0, 0, -0.45)
	end
	if glove then
		glove.CFrame = cf * CFrame.new(0, 0, -1.35)
	end
end

-- Stylized smooth boxing glove attachment mounted onto Wrist_L / Wrist_R bones
-- when MechArms_Boxing has not yet been permanently imported into ReplicatedStorage.
local function createSocketBoxingGlove(side: "L" | "R", parentModel: Model): GloveVisual
	local sx = if side == "R" then 1 else -1
	local gModel = Instance.new("Model")
	gModel.Name = "SocketBoxingGlove_" .. side
	local parts: { { Part: BasePart, Offset: CFrame } } = {}

	local function addPart(
		name: string,
		size: Vector3,
		color: Color3,
		mat: Enum.Material,
		meshType: Enum.MeshType?,
		offset: CFrame
	): BasePart
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.Color = color
		p.Material = mat
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Massless = true
		p.CastShadow = false
		if meshType then
			local m = Instance.new("SpecialMesh")
			m.MeshType = meshType
			m.Parent = p
		end
		p.Parent = gModel
		table.insert(parts, { Part = p, Offset = offset })
		return p
	end

	-- Note: In Wrist bone space, +Y is forward along the hand, +Z is down/palm, +X is left (inner for R, outer for L)
	local cuffColor = Color3.fromRGB(145, 138, 126)
	local strapColor = Color3.fromRGB(48, 52, 58)
	local redColor = Color3.fromRGB(178, 58, 52)
	local darkRedColor = Color3.fromRGB(152, 46, 42)

	addPart("Cuff", Vector3.new(0.27, 0.24, 0.24), cuffColor, Enum.Material.Fabric, Enum.MeshType.Sphere, CFrame.new(0, 0.09, 0))
	addPart("Strap", Vector3.new(0.285, 0.09, 0.255), strapColor, Enum.Material.Metal, Enum.MeshType.Sphere, CFrame.new(0, 0.05, 0))
	addPart("GloveMain", Vector3.new(0.42, 0.56, 0.34), redColor, Enum.Material.Leather, Enum.MeshType.Sphere, CFrame.new(0.01 * sx, 0.38, 0.015) * CFrame.Angles(math.rad(6), 0, 0))
	addPart("KnucklePad", Vector3.new(0.38, 0.34, 0.32), redColor, Enum.Material.Leather, Enum.MeshType.Sphere, CFrame.new(0.01 * sx, 0.56, 0.06) * CFrame.Angles(math.rad(18), 0, 0))
	-- Tucked thumb along inner ridge (+X for Right wrist, -X for Left wrist in Roblox bone space)
	addPart("ThumbPad", Vector3.new(0.14, 0.34, 0.16), darkRedColor, Enum.Material.Leather, Enum.MeshType.Sphere, CFrame.new(0.175 * sx, 0.31, -0.025) * CFrame.Angles(math.rad(6), math.rad(-10 * sx), math.rad(-8 * sx)))

	gModel.Parent = parentModel
	return { Root = gModel, Parts = parts }
end

local function createSocketSkinVisual(skinId: FistSkinConfig.FistSkinId, side: "L" | "R", parentModel: Model): GloveVisual
	local entryFolder = FistSkinConfig.FindHead(skinId)
	local sideModel = if entryFolder then entryFolder:FindFirstChild(if side == "R" then "Right" else "Left") else nil
	if sideModel and sideModel:IsA("Model") then
		local gModel = sideModel:Clone()
		gModel.Name = "SocketSkin_" .. skinId .. "_" .. side
		local parts: { { Part: BasePart, Offset: CFrame } } = {}
		for _, desc in gModel:GetDescendants() do
			if desc:IsA("BasePart") then
				desc.Anchored = true
				desc.CanCollide = false
				desc.CanQuery = false
				desc.CanTouch = false
				desc.Massless = true
				desc.CastShadow = false
				local off = desc:GetAttribute("WristOffset")
				local offsetCF = if typeof(off) == "CFrame" then off else CFrame.identity
				table.insert(parts, { Part = desc, Offset = offsetCF })
			end
		end
		gModel.Parent = parentModel
		return { Root = gModel, Parts = parts }
	end
	return createSocketBoxingGlove(side, parentModel)
end

local function updateSocketGlove(glove: GloveVisual?, wristBone: Bone?)
	if not glove or not wristBone then
		return
	end
	local wristCF = wristBone.TransformedWorldCFrame
	for _, entry in glove.Parts do
		entry.Part.CFrame = wristCF * entry.Offset
	end
end

local function collectSideFingers(rp: Instance, side: string): { { Bone } }
	local result: { { Bone } } = {}
	for _, fname in FINGER_NAMES do
		local chain: { Bone } = {}
		for seg = 1, 3 do
			local b = rp:FindFirstChild(string.format("%s_%d_%s", fname, seg, side), true)
			if b and b:IsA("Bone") then
				table.insert(chain, b)
			end
		end
		table.insert(result, chain)
	end
	return result
end

local function getPowerTrailColors(): (Color3, Color3)
	local odUntil = (localPlayer:GetAttribute("OverdriveUntil") :: number?) or 0
	if odUntil > workspace:GetServerTimeNow() then
		return Color3.fromRGB(255, 236, 128), Color3.fromRGB(255, 118, 48)
	end
	local classId = UpgradeConfig.GetEquippedClass(localPlayer)
	if classId == "Blackhole" then
		return Color3.fromRGB(168, 96, 255), Color3.fromRGB(78, 224, 255)
	elseif classId == "Gojo" then
		return Color3.fromRGB(210, 108, 255), Color3.fromRGB(82, 214, 255)
	end
	local skinId = UpgradeConfig.GetEquippedFistSkin(localPlayer)
	local skinDef = FistSkinConfig.SKINS[skinId]
	if skinDef and skinId ~= FistSkinConfig.DEFAULT_SKIN then
		return Color3.fromRGB(skinDef.TrailColor0RGB[1], skinDef.TrailColor0RGB[2], skinDef.TrailColor0RGB[3]),
			Color3.fromRGB(skinDef.TrailColor1RGB[1], skinDef.TrailColor1RGB[2], skinDef.TrailColor1RGB[3])
	end
	local fistId = UpgradeConfig.GetEquippedFist(localPlayer)
	local fistDef = ScrapLoopMath.FIST_DEFS[fistId]
	if fistDef and fistId ~= "Boxing" then
		return Color3.fromRGB(fistDef.TrailColor0RGB[1], fistDef.TrailColor0RGB[2], fistDef.TrailColor0RGB[3]),
			Color3.fromRGB(fistDef.TrailColor1RGB[1], fistDef.TrailColor1RGB[2], fistDef.TrailColor1RGB[3])
	end
	local pwr = UpgradeConfig.GetLevel(localPlayer, "Power")
	if pwr >= 7 then
		return Color3.fromRGB(255, 195, 236), Color3.fromRGB(165, 235, 255)
	elseif pwr >= 5 then
		return Color3.fromRGB(168, 255, 224), Color3.fromRGB(255, 224, 128)
	elseif pwr >= 3 then
		return Color3.fromRGB(255, 238, 152), Color3.fromRGB(255, 178, 92)
	end
	return Color3.fromRGB(255, 240, 225), Color3.fromRGB(255, 195, 160)
end

local function applyPowerTrailTheme()
	local c0, c1 = getPowerTrailColors()
	local seq = ColorSequence.new(c0, c1)
	if swingTrailL then
		swingTrailL.Color = seq
	end
	if swingTrailR then
		swingTrailR.Color = seq
	end
end

local function attachGloveTrail(parentModel: Model, name: string): Trail
	local carrier = Instance.new("Part")
	carrier.Name = name
	carrier.Size = Vector3.new(0.1, 0.1, 0.1)
	carrier.Transparency = 1
	carrier.Anchored = true
	carrier.CanCollide = false
	carrier.CanQuery = false
	carrier.CanTouch = false
	carrier.Massless = true
	carrier.CastShadow = false
	carrier.Parent = parentModel

	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, 0.16, 0)
	a0.Parent = carrier

	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, 0.56, 0)
	a1.Parent = carrier

	local trail = Instance.new("Trail")
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Lifetime = 0.09
	trail.MinLength = 0.08
	trail.LightEmission = 0.25
	trail.Color = ColorSequence.new(Color3.fromRGB(255, 240, 225), Color3.fromRGB(255, 195, 160))
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.68),
		NumberSequenceKeypoint.new(1, 1),
	})
	trail.WidthScale = NumberSequence.new(1, 0)
	trail.Enabled = false
	trail.Parent = carrier

	return trail
end

local function ensureViewModel(camera: Camera)
	local desiredSkinId = UpgradeConfig.GetEquippedFistSkin(localPlayer)
	if viewModel and viewModel.Parent == camera and activeSkinId == desiredSkinId then
		return
	end
	viewModelCleanup:Cleanup()
	table.clear(boxingTracks)
	playingBoxingTrack = nil
	if activeTrack == "Combo" then
		activeTrack = "Idle"
		trackElapsed = 0
	end
	activeSkinId = desiredSkinId
	rootPart = nil
	rigBones = nil
	leftArmPivot = nil
	rightArmPivot = nil
	rightHandAttachment = nil
	fallbackGloveL = nil
	fallbackGloveR = nil
	swingTrailL = nil
	swingTrailR = nil

	local skinDef = FistSkinConfig.SKINS[desiredSkinId] or FistSkinConfig.SKINS[FistSkinConfig.DEFAULT_SKIN]
	local rigMode = skinDef.RigMode
	local fists = FistSkinConfig.FindFistAssets()
	local arms = if fists then fists:FindFirstChild("Arms") else nil
	local head = FistSkinConfig.FindHead(desiredSkinId)
	local importedSkinTemplate = (if head then head:FindFirstChild("ViewModel") else nil)
		or ReplicatedStorage:FindFirstChild("MechArms_" .. desiredSkinId)
	local rigFolder = arms or ReplicatedStorage
	local boxingTemplate = rigFolder:FindFirstChild("MechArms_Boxing")
	local completeTemplate = rigFolder:FindFirstChild("MechArms_Complete")
	local useImportedSkin = importedSkinTemplate ~= nil and importedSkinTemplate:IsA("Model")
	local mechTemplate = if useImportedSkin
		then importedSkinTemplate
		elseif rigMode == "MechHand" then (completeTemplate or boxingTemplate)
		else (boxingTemplate or completeTemplate)

	if mechTemplate and mechTemplate:IsA("Model") then
		local useNativeBoxing = useImportedSkin or (rigMode == "Boxing" and mechTemplate == boxingTemplate)
		local useNativeMechHand = useImportedSkin or (rigMode == "MechHand" and mechTemplate == completeTemplate)
		local model = viewModelCleanup:Add(mechTemplate:Clone(), "Destroy")
		model.Name = "FPSViewModel"

		for _, desc in model:GetDescendants() do
			if desc:IsA("PackageLink") then
				desc:Destroy()
			elseif desc:IsA("BasePart") then
				desc.CanCollide = false
				desc.CanQuery = false
				desc.CanTouch = false
				desc.Massless = true
				desc.CastShadow = false
				desc.Anchored = (desc.Name == "RootPart")
				if (desc.Name == "MechHand_L" or desc.Name == "MechHand_R") and not useNativeMechHand then
					desc.Transparency = 1
				end
				if (desc.Name == "BoxingGlove_L" or desc.Name == "BoxingGlove_R") and not useNativeBoxing then
					desc.Transparency = 1
				end
			end
		end

		model:ScaleTo(MODEL_SCALE)

		local rp = model:FindFirstChild("RootPart") :: BasePart?
		if rp then
			rp.Transparency = 1
			model.PrimaryPart = rp
			rootPart = rp

			local restCF: { [Bone]: CFrame } = {}
			local byName: { [string]: Bone } = {}
			for _, desc in rp:GetDescendants() do
				if desc:IsA("Bone") then
					restCF[desc] = desc.CFrame
					byName[desc.Name] = desc
				end
			end

			rigBones = {
				ForearmL = rp:FindFirstChild("Forearm_L", true) :: Bone?,
				ForearmR = rp:FindFirstChild("Forearm_R", true) :: Bone?,
				PistonL = rp:FindFirstChild("Piston_L", true) :: Bone?,
				PistonR = rp:FindFirstChild("Piston_R", true) :: Bone?,
				WristL = rp:FindFirstChild("Wrist_L", true) :: Bone?,
				WristR = rp:FindFirstChild("Wrist_R", true) :: Bone?,
				Thumb1L = rp:FindFirstChild("Thumb_1_L", true) :: Bone?,
				Thumb2L = rp:FindFirstChild("Thumb_2_L", true) :: Bone?,
				Thumb1R = rp:FindFirstChild("Thumb_1_R", true) :: Bone?,
				Thumb2R = rp:FindFirstChild("Thumb_2_R", true) :: Bone?,
				FingersL = collectSideFingers(rp, "L"),
				FingersR = collectSideFingers(rp, "R"),
				ByName = byName,
				RestCF = restCF,
			}

			if not useImportedSkin and (rigMode == "Socket" or (rigMode == "Boxing" and not useNativeBoxing) or (rigMode == "MechHand" and not useNativeMechHand)) then
				fallbackGloveL = createSocketSkinVisual(desiredSkinId, "L", model)
				fallbackGloveR = createSocketSkinVisual(desiredSkinId, "R", model)
			end
			swingTrailL = attachGloveTrail(model, "SwingTrail_L")
			swingTrailR = attachGloveTrail(model, "SwingTrail_R")
			applyPowerTrailTheme()
			for _, attr in { UpgradeConfig.AttrName("Power"), "EquippedFist", "EquippedFistSkin", "EquippedClass", "OverdriveUntil" } do
				viewModelCleanup:Add(localPlayer:GetAttributeChangedSignal(attr):Connect(applyPowerTrailTheme))
			end

			local handR = model:FindFirstChild("Skin_" .. desiredSkinId .. "_R")
				or model:FindFirstChild("BoxingGlove_R")
				or model:FindFirstChild("MechHand_R")
			local attParent: Instance = handR or rp
			local att = Instance.new("Attachment")
			att.Name = "TetherSource"
			att.Position = Vector3.new(0, 0, -0.3)
			att.Parent = attParent
			rightHandAttachment = att
		end

		usingMechRig = true
		model.Parent = camera
		viewModel = model

		local controller = model:FindFirstChildOfClass("AnimationController") or Instance.new("AnimationController")
		controller.Parent = model
		local animator = controller:FindFirstChildOfClass("Animator") or Instance.new("Animator")
		animator.Parent = controller
		local animations: { [string]: Animation } = {}
		for name, id in BoxingAnimData.AssetIds do
			local animation = Instance.new("Animation")
			animation.Name = name
			animation.AnimationId = id
			animation.Parent = controller
			animations[name] = animation
		end

		viewModelCleanup:Add(task.defer(function()
			pcall(function()
				ContentProvider:PreloadAsync({ model })
			end)
			if viewModel == model then
				for name, animation in animations do
					local ok, track = pcall(animator.LoadAnimation, animator, animation)
					if ok and track then
						track.Looped = name == "Idle"
						boxingTracks[name] = viewModelCleanup:Add(track, "Destroy")
					end
				end
				viewModelCleanup:RemoveNoClean("Preload")
			end
		end), true, "Preload")
		return
	end

	-- Fallback procedural arms
	usingMechRig = false
	local model = viewModelCleanup:Add(Instance.new("Model"), "Destroy")
	model.Name = "FPSViewModel"
	leftArmPivot = createFallbackArmAssembly("Left", model)
	local rPivot, rAttach = createFallbackArmAssembly("Right", model)
	rightArmPivot = rPivot
	rightHandAttachment = rAttach
	model.Parent = camera
	viewModel = model
end

local characterVisibilityCleanup = Janitor.new()
local visibilityCharacter: Model? = nil
local characterParts: { [BasePart]: boolean } = {}
local characterDecals: { [Decal]: boolean } = {}

local function trackVisibilityDescendant(descendant: Instance, tracked: boolean?)
	if descendant:IsA("BasePart") then
		characterParts[descendant] = tracked
	elseif descendant:IsA("Decal") then
		characterDecals[descendant] = tracked
	end
end

local function hideLocalCharacter(character: Model?)
	if character ~= visibilityCharacter then
		characterVisibilityCleanup:Cleanup()
		table.clear(characterParts)
		table.clear(characterDecals)
		visibilityCharacter = character
		if character then
			characterVisibilityCleanup:Add(character.DescendantAdded:Connect(function(descendant)
				trackVisibilityDescendant(descendant, true)
			end))
			characterVisibilityCleanup:Add(character.DescendantRemoving:Connect(function(descendant)
				trackVisibilityDescendant(descendant, nil)
			end))
			for _, descendant in character:GetDescendants() do
				trackVisibilityDescendant(descendant, true)
			end
		end
	end

	-- Reapply hiding after the camera update if it changed a cached part.
	for part in characterParts do
		if part.LocalTransparencyModifier ~= 1 then
			part.LocalTransparencyModifier = 1
		end
	end
	for decal in characterDecals do
		if decal.Transparency ~= 1 then
			decal.Transparency = 1
		end
	end
end

local function setBoneOffset(bones: RigBones, bone: Bone?, offset: CFrame)
	if not bone then
		return
	end
	local base = bones.RestCF[bone] or bone.CFrame
	bone.CFrame = base * offset
end

local function applyFingerPose(bones: RigBones, side: "L" | "R", clench: number, breath: number)
	local sx = if side == "R" then 1 else -1
	local chains = if side == "R" then bones.FingersR else bones.FingersL
	local thumb1 = if side == "R" then bones.Thumb1R else bones.Thumb1L
	local thumb2 = if side == "R" then bones.Thumb2R else bones.Thumb2L

	for idx, chain in chains do
		local spread = (idx - 1.5) * 3.0 * sx * (1 - clench)
		local b1 = (20 + idx * 3 + 3 * breath) * (1 - clench) + 82 * clench
		local b2 = (34 + idx * 2 + 3 * breath) * (1 - clench) + 82 * clench
		local b3 = (26 + 2 * breath) * (1 - clench) + 56 * clench

		setBoneOffset(bones, chain[1], CFrame.Angles(math.rad(b1), 0, math.rad(-spread)))
		setBoneOffset(bones, chain[2], CFrame.Angles(math.rad(b2), 0, 0))
		setBoneOffset(bones, chain[3], CFrame.Angles(math.rad(b3), 0, 0))
	end

	local tx = 14 * (1 - clench) + 38 * clench
	local ty = (10 * sx) * (1 - clench) + (34 * sx) * clench
	local tz = (12 * sx) * (1 - clench) + (42 * sx) * clench
	setBoneOffset(bones, thumb1, CFrame.Angles(math.rad(tx), math.rad(ty), math.rad(tz)))

	local t2x = 24 * (1 - clench) + 56 * clench
	setBoneOffset(bones, thumb2, CFrame.Angles(math.rad(t2x), 0, 0))
end

local function scaleOffset(cf: CFrame, s: number): CFrame
	return CFrame.new(cf.Position * s) * (cf - cf.Position)
end

local function sampleTrackBone(frames: { { [string]: CFrame } }, elapsed: number, boneName: string, fps: number?): CFrame
	local count = #frames
	if count == 0 then
		return CFrame.identity
	end
	local exactIdx = elapsed * (fps or BoxingAnimData.FPS) + 1
	local i0 = math.clamp(math.floor(exactIdx), 1, count)
	local i1 = math.clamp(i0 + 1, 1, count)
	local frac = math.clamp(exactIdx - i0, 0, 1)
	local cf0 = frames[i0][boneName] or CFrame.identity
	local cf1 = frames[i1][boneName] or cf0
	return scaleOffset(cf0:Lerp(cf1, frac), MODEL_SCALE)
end

local function applyTrackFingers(bones: RigBones, frames: { { [string]: CFrame } }, elapsed: number, fps: number)
	for _, bname in GOJO_FINGER_BONES do
		local bone = bones.ByName[bname]
		if bone then
			setBoneOffset(bones, bone, sampleTrackBone(frames, elapsed, bname, fps))
		end
	end
end

function FirstPersonView.PlayPunch(isBarrage: boolean?, speedMult: number?): ("Left" | "Right", boolean)
	local now = os.clock()
	if isBarrage then
		animSpeedMult = math.clamp(speedMult or 3.0, 1.5, 5.0)
		hitstopTimer = 0
		comboStep = (comboStep % 3) + 1
		lastPlayPunchTime = now
		local side: "Left" | "Right" = nextSide
		nextSide = if side == "Right" then "Left" else "Right"
		if side == "Right" then
			activeTrack = "PunchR"
			trackElapsed = 0.02
			punchRightTimer = PUNCH_ANIM_DURATION / animSpeedMult
		else
			activeTrack = "PunchL"
			trackElapsed = 0.02
			punchLeftTimer = PUNCH_ANIM_DURATION / animSpeedMult
		end
		camLungeVel += 1.6
		impactTremor = math.max(impactTremor, 0.55)

		-- Spawn translucent JoJo-style afterimage fist shooting forward
		local camera = workspace.CurrentCamera
		if camera and activeGhostFists < MAX_GHOST_FISTS then
			local vfxFolder = workspace:FindFirstChild("ClientVFXPool")
			if not vfxFolder then
				vfxFolder = Instance.new("Folder")
				vfxFolder.Name = "ClientVFXPool"
				vfxFolder.Parent = workspace
			end
			activeGhostFists += 1
			local col0, col1 = getPowerTrailColors()
			local sx = if side == "Right" then 1 else -1
			local spreadX = sx * (0.55 + math.random() * 0.85)
			local spreadY = -0.35 + (math.random() - 0.5) * 0.75
			local startCF = camera.CFrame
				* CFrame.new(spreadX, spreadY, -1.6)
				* CFrame.Angles(math.rad((math.random() - 0.5) * 10), math.rad((math.random() - 0.5) * 10), 0)
			local endCF = startCF * CFrame.new(spreadX * 0.25, spreadY * 0.15, -4.1)

			local ghost = Instance.new("Part")
			ghost.Name = "BarrageGhostFist"
			ghost.Shape = Enum.PartType.Ball
			ghost.Size = Vector3.new(0.74, 0.72, 1.05)
			ghost.Material = Enum.Material.Neon
			ghost.Color = if math.random() > 0.45 then col0 else col1
			ghost.Transparency = 0.34
			ghost.Anchored = true
			ghost.CanCollide = false
			ghost.CanQuery = false
			ghost.CanTouch = false
			ghost.CastShadow = false
			ghost.CFrame = startCF
			ghost.Parent = vfxFolder

			local tw = TweenService:Create(
				ghost,
				TweenInfo.new(0.13, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{
					CFrame = endCF,
					Size = Vector3.new(0.36, 0.36, 1.65),
					Transparency = 1,
				}
			)
			tw:Play()
			tw.Completed:Connect(function()
				if ghost.Parent then
					ghost:Destroy()
				end
				activeGhostFists = math.max(0, activeGhostFists - 1)
			end)
		end

		return side, false
	end

	animSpeedMult = 1.0
	if now - lastPlayPunchTime <= 0.72 then
		comboStep = (comboStep % 3) + 1
	else
		comboStep = 1
	end
	lastPlayPunchTime = now
	local isHeavy = (comboStep == 3)

	local lungeBoost = if isHeavy then 6.2 else 4.2
	local side: "Left" | "Right"
	if not boxingTracks.PunchL and nextSide == "Left" and activeTrack == "PunchR" and trackElapsed >= 0.08 and trackElapsed <= 0.34 then
		-- Chain seamlessly from Right jab into the new Blender 1-2 Combo's Left Cross!
		activeTrack = "Combo"
		trackElapsed = 5 / BoxingAnimData.FPS
		punchLeftTimer = PUNCH_ANIM_DURATION
		camLungeVel += lungeBoost * 1.15
		impactTremor = math.max(impactTremor, 0.35)
		nextSide = "Right"
		side = "Left"
	elseif nextSide == "Right" then
		activeTrack = "PunchR"
		trackElapsed = 0
		punchRightTimer = PUNCH_ANIM_DURATION
		camLungeVel += lungeBoost
		nextSide = "Left"
		side = "Right"
	else
		activeTrack = "PunchL"
		trackElapsed = 0
		punchLeftTimer = PUNCH_ANIM_DURATION
		camLungeVel += lungeBoost
		nextSide = "Right"
		side = "Left"
	end
	return side, isHeavy
end

function FirstPersonView.PlayCastPulse(isHeavy: boolean?)
	if UpgradeConfig.GetEquippedClass(localPlayer) == "Gojo" then
		animSpeedMult = if isHeavy then 1.05 else 1.55
		hitstopTimer = 0
		activeTrack = "GojoCast"
		trackElapsed = 0.03
		punchRightTimer = PUNCH_ANIM_DURATION * 0.85
		camLungeVel += if isHeavy then 1.8 else 0.8
		impactTremor = math.max(impactTremor, if isHeavy then 0.45 else 0.14)
		nextSide = "Left"
		return
	end
	animSpeedMult = 1.35
	hitstopTimer = 0
	activeTrack = "PunchR"
	trackElapsed = 0.04
	punchRightTimer = PUNCH_ANIM_DURATION * 0.72
	camLungeVel += if isHeavy then 4.2 else 2.2
	impactTremor = math.max(impactTremor, if isHeavy then 0.65 else 0.25)
	nextSide = "Left"
end

function FirstPersonView.SetBarrageActive(active: boolean)
	barrageActive = active
	if not active then
		animSpeedMult = 1.0
	end
end

function FirstPersonView.AddImpactThud(_side: "Left" | "Right", isHeavy: boolean?)
	if barrageActive then
		impactTremor = math.max(impactTremor, 0.72)
		camLungeVel -= 1.2
		return
	end
	impactTremor = 1.0
	hitstopTimer = if isHeavy then 0.058 else 0.036
	camLungeVel -= if isHeavy then 4.6 else 3.2
end

-- Freeze the arm animation briefly so a hit "lands"
function FirstPersonView.Hitstop(duration: number)
	hitstopTimer = math.max(hitstopTimer, duration)
end

function FirstPersonView.SetFovOffset(offset: number)
	fovOffset = offset
end

-- Real camera shake (radians amplitude); keep for rare big beats only
function FirstPersonView.CameraShake(amplitude: number, duration: number)
	camShakeAmp = amplitude
	camShakeTimer = math.max(camShakeTimer, duration)
end

function FirstPersonView.SetGrabbing(grabbing: boolean)
	isGrabbing = grabbing
end

function FirstPersonView.GetHandAttachment(): Attachment?
	return rightHandAttachment
end

function FirstPersonView.AddShake(amount: number)
	-- Keep player camera completely steady; apply hit feedback tremor on the viewmodel arms only
	impactTremor = math.min(1.0, math.max(impactTremor, amount))
end

function FirstPersonView.Init()
	localPlayer.CameraMode = Enum.CameraMode.LockFirstPerson
	localPlayer.CameraMinZoomDistance = 0.5
	localPlayer.CameraMaxZoomDistance = 0.5

	local prevStepHalfPhase = 0
	local lastFootstepAt = 0
	local lastLandSfxAt = 0

	-- Restore temporary camera punch/shake rotation BEFORE CameraModule reads camera.CFrame
	RunService:BindToRenderStep("ScrapItCameraRestore", Enum.RenderPriority.Camera.Value - 1, function()
		local camera = workspace.CurrentCamera
		if camera and lastCamEffectCF ~= CFrame.identity then
			camera.CFrame = camera.CFrame * lastCamEffectCF:Inverse()
			lastCamEffectCF = CFrame.identity
		end
	end)

	RunService:BindToRenderStep("ScrapItFirstPerson", Enum.RenderPriority.Camera.Value + 2, function(dt: number)
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end

		local character = localPlayer.Character
		hideLocalCharacter(character)
		ensureViewModel(camera)

		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local rootChar = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local moveMag = if humanoid then humanoid.MoveDirection.Magnitude else 0
		local humState = if humanoid then humanoid:GetState() else Enum.HumanoidStateType.None
		local inAir = humanoid ~= nil and (
			humanoid.FloorMaterial == Enum.Material.Air
			or humState == Enum.HumanoidStateType.Jumping
			or humState == Enum.HumanoidStateType.Freefall
		)
		local velY = if rootChar then rootChar.AssemblyLinearVelocity.Y else 0

		if inAir and not wasInAir then
			minAirVelY = velY
			if velY > 5 then
				jumpBounceVel -= 2.4
			end
		elseif inAir then
			minAirVelY = math.min(minAirVelY, velY)
		elseif wasInAir and not inAir then
			local impact = math.clamp(-minAirVelY / 36, 0.5, 1.7)
			jumpBounceVel -= 4.4 * impact
			if impact >= 0.8 then
				FirstPersonView.AddShake(0.08 * impact)
			end
			local now = os.clock()
			if minAirVelY < -8 and now - lastLandSfxAt >= 0.18 then
				lastLandSfxAt = now
				SfxPlayer.Play("LandDirt", 0.92 + math.random() * 0.10, math.clamp(0.45 + impact * 0.35, 0.40, 0.85))
			end
			minAirVelY = 0
		end
		wasInAir = inAir

		local springTarget = if inAir then math.clamp(-velY * 0.0045, -0.14, 0.14) else 0
		local safeDt = math.min(dt, 0.05)
		local springForce = (springTarget - jumpBouncePos) * 185 - jumpBounceVel * 12
		jumpBounceVel += springForce * safeDt
		jumpBouncePos = math.clamp(jumpBouncePos + jumpBounceVel * safeDt, -0.38, 0.28)

		if not inAir then
			if moveMag > 0.05 then
				walkBobTime += dt * 10.5
				local halfPhase = math.floor(walkBobTime / math.pi)
				if halfPhase ~= prevStepHalfPhase then
					prevStepHalfPhase = halfPhase
					local now = os.clock()
					if moveMag > 0.15 and now - lastFootstepAt >= 0.22 then
						lastFootstepAt = now
						SfxPlayer.Play("FootstepDirt", 0.90 + math.random() * 0.14, math.clamp(0.45 + moveMag * 0.35, 0.40, 0.80))
					end
				end
			else
				walkBobTime += dt * 2.8
				prevStepHalfPhase = math.floor(walkBobTime / math.pi)
			end
		else
			prevStepHalfPhase = math.floor(walkBobTime / math.pi)
		end

		local bobAmp = if inAir then 0.005 elseif moveMag > 0.05 then 0.052 else 0.018
		local bobX = math.cos(walkBobTime * 0.5) * bobAmp
		local bobY = math.abs(math.sin(walkBobTime)) * -bobAmp + jumpBouncePos
		local jumpPitch = math.rad(jumpBouncePos * 42)
		local breath = (math.sin(os.clock() * 4.2) + 1) * 0.5

		-- Keep camera steady; spring drives viewmodel arm reach boost & arm-only impact tremor
		local lungeForce = -camLungePos * 310 - camLungeVel * 21
		camLungeVel += lungeForce * safeDt
		camLungePos = math.clamp(camLungePos + camLungeVel * safeDt, -0.12, 0.34)

		camRollPos = 0
		camRollVel = 0
		camPitchKick = 0
		camPitchVel = 0
		shakeAmount = 0
		fovKick = 0
		lastCamEffectCF = CFrame.identity

		if impactTremor > 0.001 then
			impactTremor = math.max(0, impactTremor - dt * 5.5)
		end

		if math.abs(camera.FieldOfView - (BASE_FOV + fovOffset)) > 0.05 then
			camera.FieldOfView = BASE_FOV + fovOffset
		end
		if camShakeTimer > 0 then
			camShakeTimer = math.max(0, camShakeTimer - dt)
			local a = camShakeAmp * (camShakeTimer > 0 and 1 or 0)
			local shake = CFrame.Angles((math.random() - 0.5) * a, (math.random() - 0.5) * a, (math.random() - 0.5) * a * 0.5)
			camera.CFrame *= shake
			lastCamEffectCF = shake -- restored by ScrapItCameraRestore next frame
		end

		local targetBlend = if isGrabbing then 1 else 0
		grabBlend += (targetBlend - grabBlend) * math.min(1, dt * 14)

		if punchLeftTimer > 0 then
			punchLeftTimer = math.max(0, punchLeftTimer - dt)
		end
		if punchRightTimer > 0 then
			punchRightTimer = math.max(0, punchRightTimer - dt)
		end

		local camCF = camera.CFrame

		if usingMechRig and viewModel and rootPart and rigBones then
			local isGojo = UpgradeConfig.GetEquippedClass(localPlayer) == "Gojo"
			if not isGojo and activeTrack == "GojoCast" then
				activeTrack = "Idle"
				trackElapsed = 0
			end

			-- Advance active Blender animation track
			local activeFrames: { { [string]: CFrame } }? = nil
			local activeFps = BoxingAnimData.FPS
			if activeTrack == "PunchR" then
				activeFrames = BoxingAnimData.PunchR
			elseif activeTrack == "PunchL" then
				activeFrames = BoxingAnimData.PunchL
			elseif activeTrack == "Combo" then
				activeFrames = BoxingAnimData.Combo
			elseif activeTrack == "GojoCast" then
				activeFrames = GojoAnimData.Cast
				activeFps = GojoAnimData.FPS
			end

			local assetTrack = boxingTracks[activeTrack]
			if hitstopTimer > 0 then
				hitstopTimer = math.max(0, hitstopTimer - safeDt)
			elseif activeFrames then
				trackElapsed += safeDt * animSpeedMult
				local maxDuration = if assetTrack and assetTrack.Length > 0 then assetTrack.Length else (#activeFrames - 1) / activeFps
				if trackElapsed >= maxDuration then
					activeTrack = "Idle"
					trackElapsed = 0
					activeFrames = nil
					assetTrack = boxingTracks.Idle
					if not barrageActive then
						animSpeedMult = 1.0
					end
				end
			end

			if playingBoxingTrack ~= assetTrack then
				local fadeTime = if playingBoxingTrack and assetTrack and assetTrack.Length > 0 then 0.06 else 0
				if playingBoxingTrack then
					playingBoxingTrack:Stop(fadeTime)
					if not assetTrack then
						for _, bone in rigBones.ByName do
							bone.Transform = CFrame.identity
						end
					end
				end
				playingBoxingTrack = assetTrack
				if assetTrack then
					assetTrack:Play(fadeTime, 1, if activeTrack == "Idle" then 1 else 0)
				end
			end
			local useAssetPose = assetTrack ~= nil and assetTrack.Length > 0
			if assetTrack and useAssetPose and activeTrack ~= "Idle" then
				assetTrack.TimePosition = trackElapsed
			end

			local isPunching = activeFrames ~= nil
			local tremorVec = if impactTremor > 0.01 and isPunching
				then Vector3.new((math.random() - 0.5) * 0.055, (math.random() - 0.5) * 0.055, (math.random() - 0.5) * 0.045) * impactTremor
				else Vector3.zero

			-- Exact rotated camera-to-rig transform matching Blender FPS_PreviewCam (0, -0.30, 0.23) @ 86 deg, scaled 3.2x
			local idleBreathY = if not isPunching then (breath - 0.5) * 0.03 else 0
			local reachBoostZ = math.max(0, camLungePos) * 0.62
			local rootOffset = CFrame.new(bobX * 0.38, -0.66723 + bobY * 0.65 + idleBreathY, -1.00899 - reachBoostZ)
				* CFrame.Angles(math.rad(4) + jumpPitch * 0.55, math.pi, 0)
			rootPart.CFrame = camCF * rootOffset

			local function getBoneCF(bname: string): CFrame
				if useAssetPose then
					return CFrame.identity
				end
				if activeFrames then
					return sampleTrackBone(activeFrames, trackElapsed, bname, activeFps)
				end
				return scaleOffset(BoxingAnimData.Idle[bname] or CFrame.identity, MODEL_SCALE)
			end

			local fL = getBoneCF("Forearm_L")
			local fR = getBoneCF("Forearm_R")
			if tremorVec ~= Vector3.zero then
				fL = CFrame.new(tremorVec) * fL
				fR = CFrame.new(tremorVec) * fR
			end

			setBoneOffset(rigBones, rigBones.ForearmL, fL)
			setBoneOffset(rigBones, rigBones.WristL, getBoneCF("Wrist_L"))
			setBoneOffset(rigBones, rigBones.PistonL, getBoneCF("Piston_L"))

			setBoneOffset(rigBones, rigBones.ForearmR, fR)
			setBoneOffset(rigBones, rigBones.WristR, getBoneCF("Wrist_R"))
			setBoneOffset(rigBones, rigBones.PistonR, getBoneCF("Piston_R"))

			if activeTrack == "GojoCast" and activeFrames then
				applyTrackFingers(rigBones, activeFrames, trackElapsed, activeFps)
			else
				applyFingerPose(rigBones, "L", 1.0, breath)
				applyFingerPose(rigBones, "R", 1.0, breath)
			end

			-- Update socket boxing gloves if using fallback attachment on MechArms_Complete
			updateSocketGlove(fallbackGloveL, rigBones.WristL)
			updateSocketGlove(fallbackGloveR, rigBones.WristR)

			if swingTrailL and rigBones.WristL and swingTrailL.Parent and swingTrailL.Parent:IsA("BasePart") then
				swingTrailL.Parent.CFrame = rigBones.WristL.TransformedWorldCFrame
				swingTrailL.Enabled = barrageActive
					or (activeTrack == "PunchL" and trackElapsed >= 0.05 and trackElapsed <= 0.20)
					or (activeTrack == "Combo" and trackElapsed >= 0.17 and trackElapsed <= 0.34)
			end
			if swingTrailR and rigBones.WristR and swingTrailR.Parent and swingTrailR.Parent:IsA("BasePart") then
				swingTrailR.Parent.CFrame = rigBones.WristR.TransformedWorldCFrame
				swingTrailR.Enabled = barrageActive
					or ((activeTrack == "PunchR" or activeTrack == "Combo") and trackElapsed >= 0.04 and trackElapsed <= 0.18)
					or (activeTrack == "GojoCast" and trackElapsed >= 0.08 and trackElapsed <= 0.26)
			end
			return
		end

		-- Fallback procedural positioning
		local fallbackDiv = if animSpeedMult > 1 then PUNCH_ANIM_DURATION / animSpeedMult else PUNCH_ANIM_DURATION
		local thrustL = if punchLeftTimer > 0 then math.sin((1 - punchLeftTimer / fallbackDiv) * math.pi) else 0
		local thrustR = if punchRightTimer > 0 then math.sin((1 - punchRightTimer / fallbackDiv) * math.pi) else 0
		local leftOffset = CFrame.new(-0.92 + bobX, -0.78 + bobY, -0.35)
			* CFrame.Angles(math.rad(14) + jumpPitch, math.rad(-10), math.rad(8 + jumpBouncePos * 12))
		local rightOffset = CFrame.new(
			0.92 + bobX - 0.08 * grabBlend,
			-0.78 + bobY + 0.06 * grabBlend,
			-0.35 - 0.25 * grabBlend
		) * CFrame.Angles(math.rad(14 + 5 * grabBlend) + jumpPitch, math.rad(10 + 8 * grabBlend), math.rad(-8 - jumpBouncePos * 12))

		if thrustL ~= 0 then
			leftOffset = leftOffset
				* CFrame.new(0.38 * thrustL, 0.14 * thrustL, -1.65 * thrustL)
				* CFrame.Angles(math.rad(-12 * thrustL), math.rad(-22 * thrustL), math.rad(-24 * thrustL))
		end
		if thrustR ~= 0 then
			rightOffset = rightOffset
				* CFrame.new(-0.38 * thrustR, 0.14 * thrustR, -1.65 * thrustR)
				* CFrame.Angles(math.rad(-12 * thrustR), math.rad(22 * thrustR), math.rad(24 * thrustR))
		end

		if viewModel then
			if leftArmPivot then
				positionFallbackArm(viewModel, "Left", camCF * leftOffset)
			end
			if rightArmPivot then
				positionFallbackArm(viewModel, "Right", camCF * rightOffset)
			end
		end
	end)
end

return FirstPersonView
