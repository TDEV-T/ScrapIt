--!strict

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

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
	RestCF: { [Bone]: CFrame },
}

local viewModel: Model? = nil
local rootPart: BasePart? = nil
local rigBones: RigBones? = nil
local usingMechRig = false

local leftArmPivot: BasePart? = nil
local rightArmPivot: BasePart? = nil
local rightHandAttachment: Attachment? = nil

local punchLeftTimer = 0
local punchRightTimer = 0
local isGrabbing = false
local grabBlend = 0
local nextSide: "Left" | "Right" = "Left"

local shakeAmount = 0
local fovKick = 0
local walkBobTime = 0

-- Jump & landing spring bounce state
local jumpBouncePos = 0
local jumpBounceVel = 0
local wasInAir = false
local minAirVelY = 0

local BASE_FOV = 70
local PUNCH_ANIM_DURATION = 0.28

local FINGER_NAMES = { "Index", "Middle", "Ring", "Pinky" }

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
	glove.Size = Vector3.new(0.52, 0.52, 0.62)
	glove.Material = Enum.Material.Fabric
	glove.Color = Color3.fromRGB(215, 75, 55)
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

local function ensureViewModel(camera: Camera)
	if viewModel and viewModel.Parent == camera then
		return
	end
	if viewModel then
		viewModel:Destroy()
	end

	local mechTemplate = ReplicatedStorage:FindFirstChild("MechArms_Complete")
	if mechTemplate and mechTemplate:IsA("Model") then
		local model = mechTemplate:Clone()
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
			end
		end

		model:ScaleTo(3.2)

		local rp = model:FindFirstChild("RootPart") :: BasePart?
		if rp then
			rp.Transparency = 1
			model.PrimaryPart = rp
			rootPart = rp

			-- Remove AnimationController/Animator interference if needed, or ensure Animator exists without overriding Bone.Transform
			local animCtrl = model:FindFirstChildOfClass("AnimationController")
			if animCtrl then
				animCtrl:Destroy()
			end

			local restCF: { [Bone]: CFrame } = {}
			for _, desc in rp:GetDescendants() do
				if desc:IsA("Bone") then
					restCF[desc] = desc.CFrame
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
				RestCF = restCF,
			}

			local handR = model:FindFirstChild("MechHand_R")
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

		task.spawn(function()
			pcall(function()
				ContentProvider:PreloadAsync({ model })
			end)
		end)
		return
	end

	-- Fallback procedural arms
	usingMechRig = false
	local model = Instance.new("Model")
	model.Name = "FPSViewModel"
	leftArmPivot = createFallbackArmAssembly("Left", model)
	local rPivot, rAttach = createFallbackArmAssembly("Right", model)
	rightArmPivot = rPivot
	rightHandAttachment = rAttach
	model.Parent = camera
	viewModel = model
end

local function hideLocalCharacter(character: Model?)
	if not character then
		return
	end
	for _, desc in character:GetDescendants() do
		if desc:IsA("BasePart") then
			desc.LocalTransparencyModifier = 1
		elseif desc:IsA("Decal") then
			desc.Transparency = 1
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

	-- In Roblox imported Bone space, +X curls fingers DOWNWARD into palm/fist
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

local function computePunchProfile(timer: number): (number, number, number)
	if timer <= 0 then
		return 0, 0, 0
	end
	-- alpha goes 0 -> 1 over PUNCH_ANIM_DURATION
	local alpha = 1 - (timer / PUNCH_ANIM_DURATION)
	-- windup: 0..0.22, strike: 0.22..0.44, recover: 0.44..1.0
	local thrust = 0
	local clench = 0
	if alpha < 0.22 then
		local t = alpha / 0.22
		thrust = -0.25 * math.sin(t * math.pi * 0.5)
		clench = math.clamp(t * 1.15, 0, 1)
	elseif alpha < 0.44 then
		local t = (alpha - 0.22) / 0.22
		thrust = -0.25 + 1.25 * math.sin(t * math.pi * 0.5)
		clench = 1
	else
		local t = (alpha - 0.44) / 0.56
		thrust = math.cos(t * math.pi * 0.5)
		clench = math.clamp(1 - t * 1.1, 0, 1)
	end
	local recoil = math.max(0, thrust)
	return thrust, clench, recoil
end

function FirstPersonView.PlayPunch(): "Left" | "Right"
	local side = nextSide
	if side == "Left" then
		punchLeftTimer = PUNCH_ANIM_DURATION
		nextSide = "Right"
	else
		punchRightTimer = PUNCH_ANIM_DURATION
		nextSide = "Left"
	end
	return side
end

function FirstPersonView.SetGrabbing(grabbing: boolean)
	isGrabbing = grabbing
end

function FirstPersonView.GetHandAttachment(): Attachment?
	return rightHandAttachment
end

function FirstPersonView.AddShake(amount: number)
	shakeAmount = math.min(1.0, shakeAmount + amount)
	fovKick = math.min(3.5, fovKick + amount * 3.0)
end

function FirstPersonView.Init()
	localPlayer.CameraMode = Enum.CameraMode.LockFirstPerson
	localPlayer.CameraMinZoomDistance = 0.5
	localPlayer.CameraMaxZoomDistance = 0.5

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
				walkBobTime += dt * 9.5
			else
				walkBobTime += dt * 1.8
			end
		end

		local bobAmp = if inAir then 0.005 elseif moveMag > 0.05 then 0.055 else 0.012
		local bobX = math.cos(walkBobTime * 0.5) * bobAmp
		local bobY = math.abs(math.sin(walkBobTime)) * -bobAmp + jumpBouncePos
		local jumpPitch = math.rad(jumpBouncePos * 42)
		local breath = (math.sin(os.clock() * 2.4) + 1) * 0.5

		if shakeAmount > 0.001 then
			local rx = (math.random() - 0.5) * shakeAmount * 0.095
			local ry = (math.random() - 0.5) * shakeAmount * 0.095
			local rz = (math.random() - 0.5) * shakeAmount * 0.07
			camera.CFrame = camera.CFrame * CFrame.Angles(rx, ry, rz)
			shakeAmount = math.max(0, shakeAmount - dt * 3.6)
		end

		if fovKick > 0.01 then
			camera.FieldOfView = BASE_FOV + fovKick
			fovKick = math.max(0, fovKick - dt * 16)
		elseif math.abs(camera.FieldOfView - BASE_FOV) > 0.05 then
			camera.FieldOfView = BASE_FOV
		end

		local targetBlend = if isGrabbing then 1 else 0
		grabBlend += (targetBlend - grabBlend) * math.min(1, dt * 14)

		if punchLeftTimer > 0 then
			punchLeftTimer = math.max(0, punchLeftTimer - dt)
		end
		if punchRightTimer > 0 then
			punchRightTimer = math.max(0, punchRightTimer - dt)
		end

		local thrustL, clenchL, guardFromL = computePunchProfile(punchLeftTimer)
		local thrustR, clenchR, guardFromR = computePunchProfile(punchRightTimer)

		local camCF = camera.CFrame

		if usingMechRig and viewModel and rootPart and rigBones then
			-- Position the rigged MechArms_Complete cleanly in bottom-left/bottom-right FPS view
			local rootOffset = CFrame.new(bobX * 0.4, -0.78 + bobY * 0.65, -1.42)
				* CFrame.Angles(math.rad(4) + jumpPitch * 0.55, math.pi, 0)
			rootPart.CFrame = camCF * rootOffset

			-- Verified Roblox imported Bone space: +X=Left, +Y=Forward, +Z=Down
			-- -X rot pitches UP, +Z rot yaws RIGHT (Left arm inward), -Z rot yaws LEFT (Right arm inward)
			local lPos = Vector3.new(0.08, 0.04, 0.08 - 0.015 * breath)
			local lRot = Vector3.new(-16 - 1.5 * breath, -22, 26)
			local lwRot = Vector3.new(20, -8, 6)

			local rPos = Vector3.new(0.02, 0.04, 0.04 - 0.015 * breath)
			local rRot = Vector3.new(-14 - 1.5 * breath, -16, -24)
			local rwRot = Vector3.new(24, 10, -4)

			-- Apply Left Punch + Right Guard Counter-Recoil
			if thrustL ~= 0 then
				lPos += Vector3.new(-0.22 * thrustL, 0.72 * thrustL, -0.24 * thrustL)
				lRot += Vector3.new(-8 * thrustL, 42 * thrustL, 12 * thrustL)
				lwRot = lwRot:Lerp(Vector3.new(6, 0, 0), math.clamp(math.abs(thrustL), 0, 1))
			end
			if guardFromR > 0 then
				lPos += Vector3.new(0.18 * guardFromR, -0.22 * guardFromR, 0.14 * guardFromR)
				lRot += Vector3.new(8 * guardFromR, -8 * guardFromR, -6 * guardFromR)
			end

			-- Apply Right Punch + Left Guard Counter-Recoil
			if thrustR ~= 0 then
				rPos += Vector3.new(0.22 * thrustR, 0.72 * thrustR, -0.24 * thrustR)
				rRot += Vector3.new(-8 * thrustR, -42 * thrustR, -12 * thrustR)
				rwRot = rwRot:Lerp(Vector3.new(6, 0, 0), math.clamp(math.abs(thrustR), 0, 1))
			end
			if guardFromL > 0 then
				rPos += Vector3.new(-0.18 * guardFromL, -0.22 * guardFromL, 0.14 * guardFromL)
				rRot += Vector3.new(8 * guardFromL, 8 * guardFromL, 6 * guardFromL)
			end

			setBoneOffset(
				rigBones,
				rigBones.ForearmL,
				CFrame.new(lPos) * CFrame.Angles(math.rad(lRot.X), math.rad(lRot.Y), math.rad(lRot.Z))
			)
			setBoneOffset(
				rigBones,
				rigBones.WristL,
				CFrame.Angles(math.rad(lwRot.X), math.rad(lwRot.Y), math.rad(lwRot.Z))
			)
			setBoneOffset(rigBones, rigBones.PistonL, CFrame.new(0, -0.14 * math.max(0, thrustL), 0))

			setBoneOffset(
				rigBones,
				rigBones.ForearmR,
				CFrame.new(rPos) * CFrame.Angles(math.rad(rRot.X), math.rad(rRot.Y), math.rad(rRot.Z))
			)
			setBoneOffset(
				rigBones,
				rigBones.WristR,
				CFrame.Angles(math.rad(rwRot.X), math.rad(rwRot.Y), math.rad(rwRot.Z))
			)
			setBoneOffset(rigBones, rigBones.PistonR, CFrame.new(0, -0.14 * math.max(0, thrustR), 0))

			applyFingerPose(rigBones, "L", clenchL, breath)
			applyFingerPose(rigBones, "R", clenchR, breath)
			return
		end

		-- Fallback procedural positioning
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
