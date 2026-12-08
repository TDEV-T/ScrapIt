--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local RetroTheme = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RetroTheme"))

local ScrapBotController = {}

type BotRig = {
	Model: Model,
	Bones: { [string]: Bone },
	RestRot: { [string]: CFrame },
	FaceImage: ImageLabel?,
	FaceMesh: MeshPart?,
	StatusLbl: TextLabel?,
	CargoLbl: TextLabel?,
	FillBar: Frame?,
	PanelStroke: UIStroke?,
	LastCargo: number,
	LastCargoMax: number,
	LastTask: string,
	FanAngle: number,
	MoveBlend: number,
	WaveBlend: number,
	PickupBlend: number,
	Phase: number,
	HasAllBones: boolean,
}

local rigs: { [Model]: BotRig } = {}

local function rotateInParentSpace(restRot: CFrame?, parentSpaceRot: CFrame): CFrame
	if not restRot then
		return parentSpaceRot
	end
	return restRot:Inverse() * parentSpaceRot * restRot
end

local function ensureCargoBillboard(rig: BotRig)
	if rig.CargoLbl and rig.CargoLbl.Parent then
		return
	end
	local adornee = rig.Model.PrimaryPart or rig.Model:FindFirstChildWhichIsA("BasePart")
	if not adornee then
		return
	end

	local existing = rig.Model:FindFirstChild("BotCargoBillboard")
	if existing then
		existing:Destroy()
	end

	local C = RetroTheme.Colors
	local bb = Instance.new("BillboardGui")
	bb.Name = "BotCargoBillboard"
	bb.Adornee = adornee
	bb.Size = UDim2.fromOffset(132, 44)
	bb.StudsOffsetWorldSpace = Vector3.new(0, 3.15, 0)
	bb.MaxDistance = 85
	bb.LightInfluence = 0
	bb.AlwaysOnTop = false
	bb.Parent = rig.Model

	local panel = Instance.new("Frame")
	panel.Size = UDim2.fromScale(1, 1)
	panel.BackgroundColor3 = C.Bg
	panel.BackgroundTransparency = 0.14
	panel.BorderSizePixel = 0
	panel.ClipsDescendants = true
	panel.Parent = bb

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = panel

	local stroke = Instance.new("UIStroke")
	stroke.Color = C.Amber
	stroke.Thickness = 2
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = panel

	local statusLbl = Instance.new("TextLabel")
	statusLbl.Size = UDim2.new(1, -8, 0, 14)
	statusLbl.Position = UDim2.fromOffset(4, 3)
	statusLbl.BackgroundTransparency = 1
	statusLbl.Font = RetroTheme.Fonts.Mono
	statusLbl.TextSize = 11
	statusLbl.TextColor3 = C.Amber
	statusLbl.Text = "STANDBY"
	statusLbl.Parent = panel

	local cargoLbl = Instance.new("TextLabel")
	cargoLbl.Size = UDim2.new(1, -8, 0, 16)
	cargoLbl.Position = UDim2.fromOffset(4, 17)
	cargoLbl.BackgroundTransparency = 1
	cargoLbl.Font = RetroTheme.Fonts.Pixel
	cargoLbl.TextSize = 13
	cargoLbl.TextColor3 = C.Bright
	cargoLbl.Text = "0 / 8 SCRAP"
	cargoLbl.Parent = panel

	local track = Instance.new("Frame")
	track.Size = UDim2.new(1, -12, 0, 5)
	track.Position = UDim2.new(0, 6, 1, -7)
	track.BackgroundColor3 = C.Track
	track.BorderSizePixel = 0
	track.Parent = panel

	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(0, 1)
	fill.BackgroundColor3 = C.Amber
	fill.BorderSizePixel = 0
	fill.Parent = track

	rig.StatusLbl = statusLbl
	rig.CargoLbl = cargoLbl
	rig.FillBar = fill
	rig.PanelStroke = stroke
end

local function scanRig(rig: BotRig)
	for _, desc in rig.Model:GetDescendants() do
		if desc:IsA("Bone") then
			if not rig.Bones[desc.Name] then
				rig.Bones[desc.Name] = desc
				rig.RestRot[desc.Name] = desc.CFrame.Rotation
			end
		elseif desc:IsA("MeshPart") and desc.Name == "ScrapBot_FaceScreen" then
			rig.FaceMesh = desc
			local faceGui = desc:FindFirstChild("FaceGui")
			local faceImg = if faceGui then faceGui:FindFirstChild("FaceImage") else nil
			if faceImg and faceImg:IsA("ImageLabel") then
				rig.FaceImage = faceImg
			end
		end
	end
	local b = rig.Bones
	rig.HasAllBones = (b.Root ~= nil and b.Torso ~= nil and b.Head ~= nil and b.Fan_L ~= nil and b.Fan_R ~= nil and b.Arm_L ~= nil and b.Arm_R ~= nil)
	ensureCargoBillboard(rig)
end

local function registerBot(model: Instance)
	if not model:IsA("Model") or rigs[model] then
		return
	end

	local rig: BotRig = {
		Model = model,
		Bones = {},
		RestRot = {},
		FaceImage = nil,
		FaceMesh = nil,
		StatusLbl = nil,
		CargoLbl = nil,
		FillBar = nil,
		PanelStroke = nil,
		LastCargo = -1,
		LastCargoMax = -1,
		LastTask = "",
		FanAngle = math.random() * math.pi * 2,
		MoveBlend = 0,
		WaveBlend = 0,
		PickupBlend = 0,
		Phase = math.random() * math.pi * 2,
		HasAllBones = false,
	}
	rigs[model] = rig
	scanRig(rig)

	model.DescendantAdded:Connect(function()
		if not rig.HasAllBones then
			scanRig(rig)
		end
	end)
end

local function unregisterBot(model: Instance)
	if model:IsA("Model") then
		rigs[model] = nil
	end
end

function ScrapBotController.SetFace(model: Model, imageId: string)
	local rig = rigs[model]
	if not rig then
		return
	end
	if rig.FaceImage then
		rig.FaceImage.Image = imageId
	end
	if rig.FaceMesh then
		rig.FaceMesh.TextureID = imageId
	end
end

local function updateRig(rig: BotRig, dt: number, clockNow: number)
	if not rig.HasAllBones then
		scanRig(rig)
	end

	local cargo = (rig.Model:GetAttribute("BotCargo") :: number?) or 0
	local cargoMax = (rig.Model:GetAttribute("BotCargoMax") :: number?) or 0
	local taskMode = (rig.Model:GetAttribute("BotTask") :: string?) or "Idle"
	if cargo ~= rig.LastCargo or cargoMax ~= rig.LastCargoMax or taskMode ~= rig.LastTask then
		rig.LastCargo = cargo
		rig.LastCargoMax = cargoMax
		rig.LastTask = taskMode
		ensureCargoBillboard(rig)

		local C = RetroTheme.Colors
		local role = rig.Model:GetAttribute("BotRole")
		local statusText = if taskMode == "FeedCompactor"
			then "FEEDING CRUSHER!"
			elseif taskMode == "SeekCompactor" then "TO CRUSHER >>"
			elseif taskMode == "SeekScrap" or taskMode == "GrabScrap" then "COLLECTING"
			elseif taskMode == "SeekPile" or taskMode == "HarvestPile" then "BREAKING JUNK"
			elseif taskMode == "SeekCube" or taskMode == "GrabCube" then "PICKING UP CUBES"
			elseif taskMode == "SeekDelivery" or taskMode == "DeliverCube" then "DELIVERING CUBES"
			else "STANDBY"
		local accent = (rig.Model:GetAttribute("BotColor") :: Color3?) or C.Amber

		if rig.StatusLbl then
			rig.StatusLbl.Text = statusText
			rig.StatusLbl.TextColor3 = accent
		end
		if rig.CargoLbl then
			rig.CargoLbl.Text = if role == "Scrap" then "SCRAPBOT"
				else string.format("%d / %d %s", cargo, cargoMax, if role == "Delivery" then "CUBES" else "SCRAP")
			rig.CargoLbl.TextColor3 = if cargo > 0 then C.Bright else C.Dim
		end
		if rig.FillBar then
			rig.FillBar.Size = UDim2.fromScale(math.clamp(cargo / math.max(1, cargoMax), 0, 1), 1)
			rig.FillBar.BackgroundColor3 = accent
		end
		if rig.PanelStroke then
			rig.PanelStroke.Color = accent
		end
	end

	local state = (rig.Model:GetAttribute("BotState") :: string?) or "Idle"
	local targetMove = if state == "HoverMove" then 1 else 0
	local targetWave = if state == "HappyWave" then 1 else 0
	local targetPickup = if state == "Pickup" then 1 else 0

	local lerpAlpha = math.min(1, dt * 8.5)
	rig.MoveBlend += (targetMove - rig.MoveBlend) * lerpAlpha
	rig.WaveBlend += (targetWave - rig.WaveBlend) * lerpAlpha
	rig.PickupBlend += (targetPickup - rig.PickupBlend) * lerpAlpha

	local fanSpeed = 14 + rig.MoveBlend * 12 + rig.PickupBlend * 8
	rig.FanAngle = (rig.FanAngle + fanSpeed * dt) % (math.pi * 2)

	local t = clockNow + rig.Phase
	local b = rig.Bones

	local pickPulse = math.sin(t * 11.0)
	local bobAmp = 0.10 + rig.WaveBlend * 0.08
	local bobY = (math.sin(t * 3.4) * 0.5 + 0.5) * bobAmp - rig.PickupBlend * (0.12 + 0.10 * pickPulse)
	if b.Root then
		b.Root.Transform = CFrame.new(0, bobY, 0)
	end

	local torsoPitch = math.rad(
		-14 * rig.MoveBlend
			+ 3 * math.sin(t * 2.2) * (1 - rig.MoveBlend)
			+ 4 * rig.WaveBlend
			- 22 * rig.PickupBlend
	)
	local torsoRoll = math.rad(3.5 * math.sin(t * 6.0) * rig.MoveBlend - 5 * rig.WaveBlend)
	local torsoYaw = math.rad(4 * math.sin(t * 6.0) * rig.MoveBlend)
	if b.Torso then
		b.Torso.Transform = CFrame.Angles(torsoPitch, torsoYaw, torsoRoll)
	end

	local headPitch = math.rad(
		10 * rig.MoveBlend
			+ 3 * math.sin(t * 1.8)
			+ 6 * rig.WaveBlend
			- 8 * rig.PickupBlend
	)
	local headYaw = math.rad(10 * math.sin(t * 1.1) * (1 - rig.MoveBlend) * (1 - rig.WaveBlend) * (1 - rig.PickupBlend))
	local headRoll = math.rad(4 * math.sin(t * 1.6) * (1 - rig.MoveBlend) - 9 * rig.WaveBlend)
	if b.Head then
		b.Head.Transform = CFrame.Angles(headPitch, headYaw, headRoll)
	end

	local thrPitch = math.rad(-10 * rig.MoveBlend + 12 * rig.PickupBlend)
	if b.Thruster_L then
		b.Thruster_L.Transform = CFrame.Angles(thrPitch, 0, 0)
	end
	if b.Thruster_R then
		b.Thruster_R.Transform = CFrame.Angles(thrPitch, 0, 0)
	end
	if b.Fan_L then
		b.Fan_L.Transform = CFrame.Angles(0, rig.FanAngle, 0)
	end
	if b.Fan_R then
		b.Fan_R.Transform = CFrame.Angles(0, -rig.FanAngle, 0)
	end

	local idleArmPitch = math.rad(5 * math.sin(t * 2.4))
	local moveArmPitch = math.rad(-22 * rig.MoveBlend)
	local waveOsc = math.sin(t * 10.5)
	local pickArmPitch = math.rad(48 + 18 * pickPulse)

	if b.Arm_L then
		local baseRot = CFrame.Angles(idleArmPitch + moveArmPitch, 0, math.rad(4 * rig.MoveBlend))
		local waveRot = CFrame.Angles(math.rad(18), 0, math.rad(-52 + 16 * waveOsc))
		local pickRot = CFrame.Angles(pickArmPitch, math.rad(-14), math.rad(14))
		local blended = baseRot:Lerp(waveRot, rig.WaveBlend):Lerp(pickRot, rig.PickupBlend)
		b.Arm_L.Transform = rotateInParentSpace(rig.RestRot.Arm_L, blended)
	end
	if b.Arm_R then
		local baseR = CFrame.Angles(idleArmPitch + moveArmPitch - math.rad(8 * rig.WaveBlend), 0, math.rad(-4 * rig.MoveBlend - 8 * rig.WaveBlend))
		local pickR = CFrame.Angles(pickArmPitch, math.rad(14), math.rad(-14))
		local blendedR = baseR:Lerp(pickR, rig.PickupBlend)
		b.Arm_R.Transform = rotateInParentSpace(rig.RestRot.Arm_R, blendedR)
	end
end

function ScrapBotController.Init()
	local botsFolder = workspace:WaitForChild("ScrapBots", 10)
	if not botsFolder then
		return
	end

	for _, child in botsFolder:GetChildren() do
		registerBot(child)
	end
	botsFolder.ChildAdded:Connect(registerBot)
	botsFolder.ChildRemoved:Connect(unregisterBot)

	RunService.RenderStepped:Connect(function(dt: number)
		local now = os.clock()
		for _, rig in rigs do
			if rig.Model.Parent then
				updateRig(rig, dt, now)
			end
		end
	end)
end

return ScrapBotController
