--!strict

local ContentProvider = game:GetService("ContentProvider")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local FistSkinConfig = require(Shared:WaitForChild("FistSkinConfig"))
local GamePassConfig = require(Shared:WaitForChild("GamePassConfig"))
local Network = require(Shared:WaitForChild("Network"))
local RetroTheme = require(Shared:WaitForChild("RetroTheme"))
local ScrapLoopMath = require(Shared:WaitForChild("ScrapLoopMath"))
local UpgradeConfig = require(Shared:WaitForChild("UpgradeConfig"))

local PunchController = require(script.Parent:WaitForChild("PunchController"))
local GrabController = require(script.Parent:WaitForChild("GrabController"))
local SfxPlayer = require(script.Parent:WaitForChild("SfxPlayer"))
local ClassVfxController = require(script.Parent:WaitForChild("ClassVfxController"))

local COMPACTOR_STEAM_TEXTURE = "rbxassetid://118454347940956"

local UPGRADE_ICON_MAP: { [UpgradeConfig.UpgradeId]: string } = {
	Power = RetroTheme.Icons.Power,
	ScrapBag = RetroTheme.Icons.Scrap,
	CubeRack = RetroTheme.Icons.Cube,
	Magnet = RetroTheme.Icons.Magnet,
	Turbo = RetroTheme.Icons.Turbo,
	Crusher = RetroTheme.Icons.Compactor,
	HopperFeed = RetroTheme.Icons.Scrap,
	DoubleCrush = RetroTheme.Icons.Cube,
	MutateBoost = RetroTheme.Icons.Cash,
	Battery = RetroTheme.Icons.Power,
	PowerSaver = RetroTheme.Icons.Turbo,
	BotUnit = RetroTheme.Icons.Compactor,
	BotPower = RetroTheme.Icons.Power,
	BotSpeed = RetroTheme.Icons.Turbo,
}

local localPlayer = Players.LocalPlayer
local HUDController = {}

local compactorStored = 0
local compactorCapacity = Config.COMPACTOR_CAPACITY
local compactorState = "Idle"
local prevCompactorStored = 0
local prevCompactorState = "Idle"

local function spawnCompactorSteamBurst()
	local compactor = workspace:FindFirstChild("Compactor")
	local hopper = if compactor then compactor:FindFirstChild("HopperZone") else nil
	if not hopper or not hopper:IsA("BasePart") then
		return
	end

	local anchor = Instance.new("Part")
	anchor.Name = "CompactorSteamAnchor"
	anchor.Size = Vector3.new(2.6, 0.3, 2.6)
	anchor.Transparency = 1
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.CFrame = hopper.CFrame * CFrame.new(0, 1.1, 0)
	anchor.Parent = workspace

	local steam = Instance.new("ParticleEmitter")
	steam.Texture = COMPACTOR_STEAM_TEXTURE
	steam.Color = ColorSequence.new(Color3.fromRGB(175, 168, 158), Color3.fromRGB(130, 125, 118))
	steam.LightEmission = 0.05
	steam.LightInfluence = 0.9
	steam.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.9),
		NumberSequenceKeypoint.new(0.45, 2.1),
		NumberSequenceKeypoint.new(1, 2.8),
	})
	steam.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(0.6, 0.65),
		NumberSequenceKeypoint.new(1, 1),
	})
	steam.Lifetime = NumberRange.new(0.45, 0.78)
	steam.Speed = NumberRange.new(5, 11)
	steam.SpreadAngle = Vector2.new(55, 55)
	steam.Drag = 4
	steam.Acceleration = Vector3.new(0, 3.5, 0)
	steam.Rotation = NumberRange.new(0, 360)
	steam.RotSpeed = NumberRange.new(-90, 90)
	steam.Enabled = false
	steam.Parent = anchor
	steam:Emit(14)

	task.delay(1.0, function()
		if anchor.Parent then
			anchor:Destroy()
		end
	end)
end

local function makePixelIcon(parent: Instance, imageId: string, sizePx: number, pos: UDim2, zIndex: number): ImageLabel
	local img = Instance.new("ImageLabel")
	img.BackgroundTransparency = 1
	img.Size = UDim2.fromOffset(sizePx, sizePx)
	img.Position = pos
	img.Image = imageId
	img.ResampleMode = Enum.ResamplerMode.Pixelated
	img.ScaleType = Enum.ScaleType.Fit
	img.ZIndex = zIndex
	img.Parent = parent
	return img
end

local gridPlaced = 0
local gridLayer = 1

local function computeIsTouch(): boolean
	if not UserInputService.TouchEnabled then
		return false
	end
	local cam = workspace.CurrentCamera
	local vp = if cam then cam.ViewportSize else Vector2.new(1280, 720)
	local shortSide = math.min(vp.X, vp.Y)
	return UserInputService.PreferredInput == Enum.PreferredInput.Touch
		or not UserInputService.MouseEnabled
		or shortSide < 520
end

local function centerAndFrameViewportModel(tmpl: Model, wm: WorldModel, cam: Camera)
	local clone = tmpl:Clone()
	for _, d in clone:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
		end
	end
	clone:PivotTo(CFrame.identity)
	clone.Parent = wm
	local bboxCF, bboxSize = clone:GetBoundingBox()
	local centerOffset = clone:GetPivot():ToObjectSpace(bboxCF)
	local radius = math.max(0.42, bboxSize.Magnitude * 0.5)
	local dist = (radius / math.tan(math.rad(cam.FieldOfView * 0.5))) * 1.18
	cam.CFrame = CFrame.lookAt(Vector3.new(dist * 0.52, dist * 0.24, -dist * 0.86), Vector3.zero)
	clone:PivotTo(CFrame.Angles(0, math.rad(25), 0) * centerOffset:Inverse())
end

local PASS_ICON_MAP: { [string]: string } = {
	Magnet = RetroTheme.Icons.Magnet,
	Cash = RetroTheme.Icons.Cash,
	Power = RetroTheme.Icons.Power,
	Compactor = RetroTheme.Icons.Compactor,
}

local CLASS_ICON_MAP: { [string]: string } = {
	Fighter = RetroTheme.Icons.ClassFighter,
	Blackhole = RetroTheme.Icons.ClassBlackhole,
	Gojo = RetroTheme.Icons.ClassGojo,
	Void = RetroTheme.Icons.Turbo,
	Barrier = RetroTheme.Icons.Magnet,
}

local function addStrokeSafePad(parent: Instance, rightExtra: number?)
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 4)
	pad.PaddingRight = UDim.new(0, 4 + (rightExtra or 0))
	pad.PaddingTop = UDim.new(0, 4)
	pad.PaddingBottom = UDim.new(0, 4)
	pad.Parent = parent
end

local function makeCircleFrame(parent: Instance, size: UDim2, pos: UDim2, bgCol: Color3, bgTransp: number, zIdx: number): Frame
	local f = Instance.new("Frame")
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Position = pos
	f.Size = size
	f.BackgroundColor3 = bgCol
	f.BackgroundTransparency = bgTransp
	f.BorderSizePixel = 0
	f.ZIndex = zIdx
	f.Parent = parent
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0.5, 0)
	c.Parent = f
	return f
end

local function buildHollowPurpleEmblem(parent: Instance, sizePx: number, zBase: number): Frame
	local root = Instance.new("Frame")
	root.Name = "HollowPurpleEmblem"
	root.Size = UDim2.fromOffset(sizePx, sizePx)
	root.AnchorPoint = Vector2.new(0.5, 0.5)
	root.Position = UDim2.fromScale(0.5, 0.5)
	root.BackgroundTransparency = 1
	root.ZIndex = zBase
	root.Parent = parent

	-- Outer Limitless aura ring
	local halo = makeCircleFrame(root, UDim2.fromScale(1, 1), UDim2.fromScale(0.5, 0.5), Color3.fromRGB(150, 44, 245), 0.42, zBase)
	local haloStroke = Instance.new("UIStroke")
	haloStroke.Thickness = math.max(1.5, math.round(sizePx * 0.055))
	haloStroke.Color = Color3.fromRGB(232, 184, 255)
	haloStroke.Transparency = 0.2
	haloStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	haloStroke.Parent = halo

	-- Converging Limitless Blue (Ao) and Red (Aka) spheres
	local blueOrb = makeCircleFrame(root, UDim2.fromScale(0.38, 0.38), UDim2.fromScale(0.22, 0.5), Color3.fromRGB(82, 214, 255), 0.05, zBase + 1)
	local blueStroke = Instance.new("UIStroke")
	blueStroke.Thickness = 1.5
	blueStroke.Color = Color3.fromRGB(205, 246, 255)
	blueStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	blueStroke.Parent = blueOrb

	local redOrb = makeCircleFrame(root, UDim2.fromScale(0.38, 0.38), UDim2.fromScale(0.78, 0.5), Color3.fromRGB(255, 88, 134), 0.05, zBase + 1)
	local redStroke = Instance.new("UIStroke")
	redStroke.Thickness = 1.5
	redStroke.Color = Color3.fromRGB(255, 215, 226)
	redStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	redStroke.Parent = redOrb

	-- Center Hollow Purple core + bright singularity spark
	local core = makeCircleFrame(root, UDim2.fromScale(0.62, 0.62), UDim2.fromScale(0.5, 0.5), Color3.fromRGB(168, 52, 255), 0.02, zBase + 2)
	local coreStroke = Instance.new("UIStroke")
	coreStroke.Thickness = math.max(1.5, math.round(sizePx * 0.06))
	coreStroke.Color = Color3.fromRGB(244, 214, 255)
	coreStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	coreStroke.Parent = core

	makeCircleFrame(core, UDim2.fromScale(0.42, 0.42), UDim2.fromScale(0.5, 0.5), Color3.fromRGB(246, 226, 255), 0.08, zBase + 3)
	return root
end

type MobileSkillBtnUI = {
	Btn: TextButton,
	Stroke: UIStroke,
	InnerDisc: Frame,
	InnerStroke: UIStroke,
	GojoEmblem: Frame,
	IconImg: ImageLabel,
	TitleLbl: TextLabel,
	CdVeil: Frame,
	CdGrad: UIGradient,
	CdTimerLbl: TextLabel,
	Tag: string,
}

local function buildMobileSkillWidget(btn: TextButton, stroke: UIStroke): MobileSkillBtnUI
	local C = RetroTheme.Colors
	local innerDisc = makeCircleFrame(btn, UDim2.new(1, -10, 1, -10), UDim2.fromScale(0.5, 0.5), Color3.fromRGB(22, 16, 40), 0.14, 7)
	local innerStroke = Instance.new("UIStroke")
	innerStroke.Thickness = 1.5
	innerStroke.Color = C.Cash
	innerStroke.Transparency = 0.45
	innerStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	innerStroke.Parent = innerDisc

	local emblemSlot = Instance.new("Frame")
	emblemSlot.Size = UDim2.fromOffset(38, 38)
	emblemSlot.AnchorPoint = Vector2.new(0.5, 0.5)
	emblemSlot.Position = UDim2.new(0.5, 0, 0.39, 0)
	emblemSlot.BackgroundTransparency = 1
	emblemSlot.ZIndex = 8
	emblemSlot.Parent = btn

	local gojoEmblem = buildHollowPurpleEmblem(emblemSlot, 36, 8)
	gojoEmblem.Visible = false

	local iconImg = makePixelIcon(emblemSlot, RetroTheme.Icons.Power, 34, UDim2.fromScale(0.5, 0.5), 9)
	iconImg.AnchorPoint = Vector2.new(0.5, 0.5)

	local cdVeil = makeCircleFrame(btn, UDim2.new(1, -4, 1, -4), UDim2.fromScale(0.5, 0.5), Color3.new(1, 1, 1), 0, 10)
	cdVeil.Name = "SkillCdVeil"
	cdVeil.Visible = false

	local cdGrad = Instance.new("UIGradient")
	cdGrad.Rotation = 90
	cdGrad.Parent = cdVeil

	local titleLbl = Instance.new("TextLabel")
	titleLbl.AnchorPoint = Vector2.new(0.5, 1)
	titleLbl.Position = UDim2.new(0.5, 0, 1, -8)
	titleLbl.Size = UDim2.fromOffset(66, 15)
	titleLbl.BackgroundTransparency = 1
	titleLbl.Font = RetroTheme.Fonts.Pixel
	titleLbl.TextSize = 11
	titleLbl.TextColor3 = C.Bright
	titleLbl.Text = "SKILL"
	titleLbl.ZIndex = 12
	titleLbl.Parent = btn

	local titleStroke = Instance.new("UIStroke")
	titleStroke.Thickness = 2
	titleStroke.Color = C.Ink
	titleStroke.Parent = titleLbl

	local cdTimerLbl = Instance.new("TextLabel")
	cdTimerLbl.AnchorPoint = Vector2.new(0.5, 0.5)
	cdTimerLbl.Position = UDim2.new(0.5, 0, 0.42, 0)
	cdTimerLbl.Size = UDim2.fromOffset(64, 24)
	cdTimerLbl.BackgroundTransparency = 1
	cdTimerLbl.Font = RetroTheme.Fonts.Pixel
	cdTimerLbl.TextSize = 15
	cdTimerLbl.TextColor3 = C.Bright
	cdTimerLbl.Text = ""
	cdTimerLbl.Visible = false
	cdTimerLbl.ZIndex = 12
	cdTimerLbl.Parent = btn

	local timerStroke = Instance.new("UIStroke")
	timerStroke.Thickness = 2
	timerStroke.Color = C.Ink
	timerStroke.Parent = cdTimerLbl

	-- Press tactile squash on inner core without touching responsive touchBtnScales
	local innerScale = Instance.new("UIScale")
	innerScale.Parent = innerDisc
	local slotScale = Instance.new("UIScale")
	slotScale.Parent = emblemSlot

	btn.InputBegan:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			TweenService:Create(innerScale, TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 0.90 }):Play()
			TweenService:Create(slotScale, TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 0.88 }):Play()
		end
	end)
	local function resetPress()
		TweenService:Create(innerScale, TweenInfo.new(0.12, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
		TweenService:Create(slotScale, TweenInfo.new(0.12, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	end
	btn.InputEnded:Connect(resetPress)
	btn.MouseLeave:Connect(resetPress)

	return {
		Btn = btn,
		Stroke = stroke,
		InnerDisc = innerDisc,
		InnerStroke = innerStroke,
		GojoEmblem = gojoEmblem,
		IconImg = iconImg,
		TitleLbl = titleLbl,
		CdVeil = cdVeil,
		CdGrad = cdGrad,
		CdTimerLbl = cdTimerLbl,
		Tag = "SKILL",
	}
end

local function refreshMobileSkillWidget(
	ui: MobileSkillBtnUI,
	classId: ScrapLoopMath.ClassId,
	accentCol: Color3,
	cdLeft: number,
	totalCd: number,
	nowSec: number
)
	local C = RetroTheme.Colors
	local isGojo = (classId == "Gojo")
	ui.GojoEmblem.Visible = isGojo
	ui.IconImg.Visible = not isGojo
	if not isGojo then
		ui.IconImg.Image = CLASS_ICON_MAP[classId] or RetroTheme.Icons.Power
	end
	ui.TitleLbl.Text = ui.Tag

	local ready = cdLeft <= 0.05
	if ready then
		ui.CdVeil.Visible = false
		ui.CdTimerLbl.Visible = false
		ui.IconImg.ImageTransparency = 0
		ui.TitleLbl.TextColor3 = C.Bright
		ui.Stroke.Color = accentCol
		ui.Stroke.Thickness = 3
		ui.Stroke.Transparency = 0.06
		ui.InnerDisc.BackgroundColor3 = if isGojo then Color3.fromRGB(34, 16, 58) else Color3.fromRGB(20, 26, 44)
		ui.InnerStroke.Color = accentCol
		ui.InnerStroke.Transparency = if GuiService.ReducedMotionEnabled
			then 0.42
			else (0.28 + 0.18 * math.sin(nowSec * 3.8))
	else
		local remRatio = math.clamp(cdLeft / math.max(0.1, totalCd), 0, 1)
		local cutoff = math.clamp(1 - remRatio, 0.04, 0.93)
		ui.CdVeil.Visible = true
		ui.CdGrad.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, accentCol),
			ColorSequenceKeypoint.new(cutoff + 0.025, accentCol),
			ColorSequenceKeypoint.new(cutoff + 0.04, C.Ink),
			ColorSequenceKeypoint.new(1, C.Ink),
		})
		ui.CdGrad.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(cutoff - 0.015, 1),
			NumberSequenceKeypoint.new(cutoff, 0.12),
			NumberSequenceKeypoint.new(cutoff + 0.035, 0.28),
			NumberSequenceKeypoint.new(1, 0.28),
		})
		ui.CdTimerLbl.Visible = true
		ui.CdTimerLbl.Text = string.format("%.1fs", cdLeft)
		ui.IconImg.ImageTransparency = 0.55
		ui.TitleLbl.TextColor3 = C.Amber
		ui.Stroke.Color = C.Dim
		ui.Stroke.Thickness = 2.5
		ui.Stroke.Transparency = 0.35
		ui.InnerDisc.BackgroundColor3 = Color3.fromRGB(16, 16, 28)
		ui.InnerStroke.Color = C.Dim
		ui.InnerStroke.Transparency = 0.72
	end
end

type PcScreenRefs = {
	CashLbl: TextLabel,
	StatusLbl: TextLabel,
}
local pcScreenRefs: PcScreenRefs? = nil

local function ensureUpgradeComputerScreen(): PcScreenRefs?
	if pcScreenRefs and pcScreenRefs.CashLbl.Parent then
		return pcScreenRefs
	end
	local upgPc = workspace:FindFirstChild("UpgradeComputer")
	local scr = if upgPc then upgPc:FindFirstChild("UC_ScreenPlate", true) else nil
	if not scr or not scr:IsA("BasePart") then
		return nil
	end
	local existing = scr:FindFirstChild("UpgradePcSurface")
	if existing then
		existing:Destroy()
	end

	local C = RetroTheme.Colors
	local sgui = Instance.new("SurfaceGui")
	sgui.Name = "UpgradePcSurface"
	sgui.Face = Enum.NormalId.Front
	sgui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sgui.PixelsPerStud = 55
	sgui.LightInfluence = 0.2
	sgui.AlwaysOnTop = false
	sgui.Parent = scr

	local root = Instance.new("Frame")
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundColor3 = C.Bg
	root.BorderSizePixel = 0
	root.Parent = sgui

	local hdr = Instance.new("TextLabel")
	hdr.Size = UDim2.fromScale(1, 0.26)
	hdr.BackgroundColor3 = C.Amber
	hdr.BorderSizePixel = 0
	hdr.Font = RetroTheme.Fonts.Pixel
	hdr.TextScaled = true
	hdr.TextColor3 = C.Ink
	hdr.Text = "> UPGRADE_PC"
	hdr.Parent = root

	local cashLbl = Instance.new("TextLabel")
	cashLbl.Position = UDim2.fromScale(0.06, 0.30)
	cashLbl.Size = UDim2.fromScale(0.88, 0.24)
	cashLbl.BackgroundTransparency = 1
	cashLbl.Font = RetroTheme.Fonts.Pixel
	cashLbl.TextScaled = true
	cashLbl.TextColor3 = C.Cash
	cashLbl.Text = "$0"
	cashLbl.Parent = root

	local statusLbl = Instance.new("TextLabel")
	statusLbl.Position = UDim2.fromScale(0.06, 0.56)
	statusLbl.Size = UDim2.fromScale(0.88, 0.20)
	statusLbl.BackgroundTransparency = 1
	statusLbl.Font = RetroTheme.Fonts.Mono
	statusLbl.TextScaled = true
	statusLbl.TextColor3 = C.Amber
	statusLbl.Text = "> READY! $25+"
	statusLbl.Parent = root

	local hintLbl = Instance.new("TextLabel")
	hintLbl.Position = UDim2.fromScale(0.06, 0.78)
	hintLbl.Size = UDim2.fromScale(0.88, 0.16)
	hintLbl.BackgroundTransparency = 1
	hintLbl.Font = RetroTheme.Fonts.Mono
	hintLbl.TextScaled = true
	hintLbl.TextColor3 = C.Bright
	hintLbl.Text = "[TAP / E] OPEN SHOP & AUDIO"
	hintLbl.Parent = root

	pcScreenRefs = { CashLbl = cashLbl, StatusLbl = statusLbl }
	return pcScreenRefs
end

local function refreshUpgradeComputerScreen(cash: number, cheapest: number?, canBuyAny: boolean)
	local refs = ensureUpgradeComputerScreen()
	if not refs then
		return
	end
	local C = RetroTheme.Colors
	refs.CashLbl.Text = string.format("$%d", cash)
	if canBuyAny then
		refs.StatusLbl.Text = string.format("> READY! $%d+", cheapest or 0)
		refs.StatusLbl.TextColor3 = C.Cash
	elseif cheapest then
		refs.StatusLbl.Text = string.format("> NEXT: $%d", cheapest)
		refs.StatusLbl.TextColor3 = C.Amber
	else
		refs.StatusLbl.Text = "> MAXED!"
		refs.StatusLbl.TextColor3 = C.Bright
	end
end

local function buildShopHeaderAudioButtons(shopModal: Frame, isTouch: boolean): (TextButton, TextButton)
	local C = RetroTheme.Colors
	local rightOff = if isTouch then -174 else -160

	local musicBtn = Instance.new("TextButton")
	musicBtn.Name = "ShopMusicButton"
	musicBtn.AnchorPoint = Vector2.new(1, 0.5)
	musicBtn.Position = UDim2.new(1, rightOff, 0, 13)
	musicBtn.Size = UDim2.fromOffset(68, 20)
	musicBtn.BackgroundColor3 = C.Ink
	musicBtn.BorderSizePixel = 0
	musicBtn.Font = RetroTheme.Fonts.Mono
	musicBtn.TextSize = 12
	musicBtn.TextColor3 = C.Amber
	musicBtn.Text = "BGM:ON"
	musicBtn.ZIndex = 15
	musicBtn.Parent = shopModal

	local audioBtn = Instance.new("TextButton")
	audioBtn.Name = "ShopAudioButton"
	audioBtn.AnchorPoint = Vector2.new(1, 0.5)
	audioBtn.Position = UDim2.new(1, rightOff - 74, 0, 13)
	audioBtn.Size = UDim2.fromOffset(52, 20)
	audioBtn.BackgroundColor3 = C.Ink
	audioBtn.BorderSizePixel = 0
	audioBtn.Font = RetroTheme.Fonts.Mono
	audioBtn.TextSize = 12
	audioBtn.TextColor3 = C.Bright
	audioBtn.Text = "VOL"
	audioBtn.ZIndex = 15
	audioBtn.Parent = shopModal

	return audioBtn, musicBtn
end

local function buildEquippedClassSkillCard(parentHolder: ScrollingFrame): (ScrapLoopMath.ClassId, number) -> ()
	local C = RetroTheme.Colors
	local card = Instance.new("Frame")
	card.Name = "Card_EquippedClassSkill"
	card.LayoutOrder = 1
	card.ZIndex = 14
	card.Parent = parentHolder
	RetroTheme.StylePanel(card, C.Amber, C.Bezel, 0.08)

	local iconBox = Instance.new("Frame")
	iconBox.Position = UDim2.fromOffset(10, 10)
	iconBox.Size = UDim2.fromOffset(38, 38)
	iconBox.ZIndex = 15
	iconBox.Parent = card
	RetroTheme.StylePanel(iconBox, C.Dim, C.Track, 0.08)

	local gojoEmblem = buildHollowPurpleEmblem(iconBox, 28, 16)
	gojoEmblem.Visible = false
	local iconImg = makePixelIcon(iconBox, RetroTheme.Icons.Power, 28, UDim2.fromScale(0.5, 0.5), 16)
	iconImg.AnchorPoint = Vector2.new(0.5, 0.5)

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, -134, 0, 22)
	title.Position = UDim2.fromOffset(56, 6)
	title.BackgroundTransparency = 1
	title.Font = RetroTheme.Fonts.Pixel
	title.TextSize = 14
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextTruncate = Enum.TextTruncate.AtEnd
	title.TextColor3 = C.Amber
	title.Text = "CLASS SKILL"
	title.ZIndex = 15
	title.Parent = card

	local lvlLabel = Instance.new("TextLabel")
	lvlLabel.AnchorPoint = Vector2.new(1, 0)
	lvlLabel.Position = UDim2.new(1, -10, 0, 6)
	lvlLabel.Size = UDim2.fromOffset(72, 22)
	lvlLabel.BackgroundTransparency = 1
	lvlLabel.Font = RetroTheme.Fonts.Mono
	lvlLabel.TextSize = 13
	lvlLabel.TextXAlignment = Enum.TextXAlignment.Right
	lvlLabel.TextColor3 = C.Bright
	lvlLabel.Text = "LV 1/5"
	lvlLabel.ZIndex = 15
	lvlLabel.Parent = card

	local barFrame, cells = RetroTheme.BuildSegmentedBar(
		card,
		ScrapLoopMath.MAX_CLASS_SKILL_LEVEL,
		UDim2.fromOffset(56, 29),
		UDim2.new(1, -66, 0, 10)
	)
	barFrame.ZIndex = 15
	for _, cell in cells do
		cell.ZIndex = 16
	end

	local statLbl = Instance.new("TextLabel")
	statLbl.Size = UDim2.new(1, -66, 0, 20)
	statLbl.Position = UDim2.fromOffset(56, 44)
	statLbl.BackgroundTransparency = 1
	statLbl.Font = RetroTheme.Fonts.Mono
	statLbl.TextSize = 12
	statLbl.TextXAlignment = Enum.TextXAlignment.Left
	statLbl.TextTruncate = Enum.TextTruncate.AtEnd
	statLbl.TextColor3 = C.Cash
	statLbl.Text = ""
	statLbl.ZIndex = 15
	statLbl.Parent = card

	local buyBtn = Instance.new("TextButton")
	buyBtn.Size = UDim2.new(1, -20, 0, 34)
	buyBtn.Position = UDim2.fromOffset(10, 72)
	buyBtn.BorderSizePixel = 0
	buyBtn.BackgroundColor3 = C.Track
	buyBtn.Font = RetroTheme.Fonts.Mono
	buyBtn.TextSize = 14
	buyBtn.TextColor3 = C.Amber
	buyBtn.Text = "> UPGRADE SKILL"
	buyBtn.ZIndex = 15
	buyBtn.Parent = card

	local buyStroke = Instance.new("UIStroke")
	buyStroke.Color = C.Dim
	buyStroke.Thickness = 2
	buyStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	buyStroke.LineJoinMode = Enum.LineJoinMode.Miter
	buyStroke.Parent = buyBtn

	local currentCid: ScrapLoopMath.ClassId = "Fighter"
	buyBtn.Activated:Connect(function()
		Network.UpgradeClassSkill.send({ id = currentCid })
	end)

	return function(equippedClass: ScrapLoopMath.ClassId, cash: number)
		currentCid = equippedClass
		local def = ScrapLoopMath.CLASS_DEFS[equippedClass] or ScrapLoopMath.CLASS_DEFS.Fighter
		local skillLvl = UpgradeConfig.GetClassSkillLevel(localPlayer, equippedClass)
		local skillCost = ScrapLoopMath.GetClassSkillUpgradeCost(equippedClass, skillLvl)
		local statText = def.SkillValuesText[skillLvl] or ""

		gojoEmblem.Visible = (equippedClass == "Gojo")
		iconImg.Visible = (equippedClass ~= "Gojo")
		if equippedClass ~= "Gojo" then
			iconImg.Image = CLASS_ICON_MAP[equippedClass] or RetroTheme.Icons.Power
		end

		title.Text = string.format("%s: %s", def.Name, def.SkillName)
		lvlLabel.Text = if equippedClass == "Void"
			then "MAX"
			else string.format("LV %d/%d", skillLvl, ScrapLoopMath.MAX_CLASS_SKILL_LEVEL)
		RetroTheme.UpdateSegmentedBar(cells, skillLvl, if skillCost then C.Amber else C.Cash)
		statLbl.Text = statText

		if skillCost then
			local affordable = cash >= skillCost
			buyBtn.Text = string.format("> UPGRADE SKILL  $%d", skillCost)
			buyBtn.BackgroundColor3 = if affordable then C.Amber else C.Track
			buyBtn.TextColor3 = if affordable then C.Ink else C.Dim
			buyStroke.Color = if affordable then C.Bright else C.Dim
		else
			buyBtn.Text = "> SKILL MAXED"
			buyBtn.BackgroundColor3 = C.Track
			buyBtn.TextColor3 = C.Cash
			buyStroke.Color = C.Cash
		end
	end
end

local function buildPassesPanel(shopModal: Frame): (Frame, () -> ())
	local C = RetroTheme.Colors
	local panel = Instance.new("Frame")
	panel.Name = "PassesPanel"
	panel.Size = UDim2.new(1, -24, 1, -72)
	panel.Position = UDim2.fromOffset(12, 66)
	panel.BackgroundTransparency = 1
	panel.Visible = false
	panel.ZIndex = 13
	panel.Parent = shopModal

	local banner = Instance.new("Frame")
	banner.Size = UDim2.new(1, 0, 0, 44)
	banner.ZIndex = 14
	banner.Parent = panel
	RetroTheme.StylePanel(banner, C.Dim, C.Track, 0.06)

	local bannerIcon = makePixelIcon(banner, RetroTheme.Icons.Cash, 26, UDim2.fromOffset(10, 9), 15)
	bannerIcon.ImageColor3 = C.Amber

	local bannerTitle = Instance.new("TextLabel")
	bannerTitle.Position = UDim2.fromOffset(44, 4)
	bannerTitle.Size = UDim2.new(1, -54, 0, 18)
	bannerTitle.BackgroundTransparency = 1
	bannerTitle.Font = RetroTheme.Fonts.Pixel
	bannerTitle.TextSize = 14
	bannerTitle.TextXAlignment = Enum.TextXAlignment.Left
	bannerTitle.TextColor3 = C.Amber
	bannerTitle.Text = "PERMANENT PASSES // ACTIVE EVERY SHIFT"
	bannerTitle.ZIndex = 15
	bannerTitle.Parent = banner

	local bannerDesc = Instance.new("TextLabel")
	bannerDesc.Position = UDim2.fromOffset(44, 22)
	bannerDesc.Size = UDim2.new(1, -54, 0, 18)
	bannerDesc.BackgroundTransparency = 1
	bannerDesc.Font = RetroTheme.Fonts.Mono
	bannerDesc.TextSize = 12
	bannerDesc.TextXAlignment = Enum.TextXAlignment.Left
	bannerDesc.TextColor3 = C.Bright
	bannerDesc.Text = "One-time unlock synced across Lobby & Yard."
	bannerDesc.ZIndex = 15
	bannerDesc.Parent = banner

	local grid = Instance.new("Frame")
	grid.Position = UDim2.fromOffset(0, 50)
	grid.Size = UDim2.new(1, 0, 1, -50)
	grid.BackgroundTransparency = 1
	grid.ClipsDescendants = false
	grid.ZIndex = 13
	grid.Parent = panel
	addStrokeSafePad(grid)

	local layout = Instance.new("UIGridLayout")
	layout.CellSize = UDim2.fromOffset(330, 124)
	layout.CellPadding = UDim2.fromOffset(12, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = grid

	local passCards: { [GamePassConfig.PassKey]: { Btn: TextButton, Stroke: UIStroke, Col: Color3, Def: GamePassConfig.GamePassDef } } = {}
	for idx, passKey in GamePassConfig.PASS_ORDER do
		local def = GamePassConfig.PASSES[passKey]
		local col = Color3.fromRGB(def.ColorRGB[1], def.ColorRGB[2], def.ColorRGB[3])

		local card = Instance.new("Frame")
		card.Name = "IngamePassCard_" .. passKey
		card.LayoutOrder = idx
		card.ZIndex = 14
		card.Parent = grid
		RetroTheme.StylePanel(card, C.Dim, C.Bezel, 0.08)

		local iconBox = Instance.new("Frame")
		iconBox.Position = UDim2.fromOffset(10, 8)
		iconBox.Size = UDim2.fromOffset(38, 38)
		iconBox.ZIndex = 15
		iconBox.Parent = card
		RetroTheme.StylePanel(iconBox, C.Dim, C.Track, 0.08)

		local ico = makePixelIcon(iconBox, PASS_ICON_MAP[def.IconKey] or RetroTheme.Icons.Power, 26, UDim2.fromScale(0.5, 0.5), 16)
		ico.AnchorPoint = Vector2.new(0.5, 0.5)
		ico.ImageColor3 = col

		local title = Instance.new("TextLabel")
		title.Position = UDim2.fromOffset(56, 8)
		title.Size = UDim2.new(1, -138, 0, 20)
		title.BackgroundTransparency = 1
		title.Font = RetroTheme.Fonts.Pixel
		title.TextSize = 14
		title.TextXAlignment = Enum.TextXAlignment.Left
		title.TextColor3 = C.Bright
		title.Text = def.Name
		title.ZIndex = 15
		title.Parent = card

		local tag = Instance.new("TextLabel")
		tag.AnchorPoint = Vector2.new(1, 0)
		tag.Position = UDim2.new(1, -10, 0, 10)
		tag.Size = UDim2.fromOffset(76, 16)
		tag.BackgroundTransparency = 1
		tag.Font = RetroTheme.Fonts.Mono
		tag.TextSize = 11
		tag.TextXAlignment = Enum.TextXAlignment.Right
		tag.TextColor3 = C.Amber
		tag.Text = "PERMANENT"
		tag.ZIndex = 15
		tag.Parent = card

		local desc = Instance.new("TextLabel")
		desc.Position = UDim2.fromOffset(56, 30)
		desc.Size = UDim2.new(1, -66, 0, 48)
		desc.BackgroundTransparency = 1
		desc.Font = RetroTheme.Fonts.Mono
		desc.TextSize = 12
		desc.TextWrapped = true
		desc.TextXAlignment = Enum.TextXAlignment.Left
		desc.TextYAlignment = Enum.TextYAlignment.Top
		desc.TextColor3 = C.Bright
		desc.Text = def.Summary
		desc.ZIndex = 15
		desc.Parent = card

		local buyBtn = Instance.new("TextButton")
		buyBtn.Position = UDim2.fromOffset(10, 86)
		buyBtn.Size = UDim2.new(1, -20, 0, 34)
		buyBtn.BackgroundColor3 = C.Amber
		buyBtn.BorderSizePixel = 0
		buyBtn.AutoButtonColor = false
		buyBtn.Font = RetroTheme.Fonts.Pixel
		buyBtn.TextSize = 13
		buyBtn.TextColor3 = C.Ink
		buyBtn.Text = string.format("> BUY R$ %d", def.PriceRobux)
		buyBtn.ZIndex = 15
		buyBtn.Parent = card

		local buyStroke = Instance.new("UIStroke")
		buyStroke.Thickness = 2
		buyStroke.Color = C.Bright
		buyStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		buyStroke.LineJoinMode = Enum.LineJoinMode.Miter
		buyStroke.Parent = buyBtn

		buyBtn.Activated:Connect(function()
			SfxPlayer.Play("UiClick")
			Network.PromptGamePass.send({ id = passKey })
		end)

		passCards[passKey] = { Btn = buyBtn, Stroke = buyStroke, Col = col, Def = def }
	end

	local function refreshPasses()
		for _, passKey in GamePassConfig.PASS_ORDER do
			local refs = passCards[passKey]
			if refs then
				local owned = GamePassConfig.IsOwned(localPlayer, passKey)
				if owned then
					refs.Btn.Text = "> OWNED (ACTIVE)"
					refs.Btn.BackgroundColor3 = C.Track
					refs.Btn.TextColor3 = C.Cash
					refs.Stroke.Color = C.Cash
				elseif refs.Def.PassId <= 0 then
					refs.Btn.Text = string.format("> R$ %d (SOON)", refs.Def.PriceRobux)
					refs.Btn.BackgroundColor3 = C.Track
					refs.Btn.TextColor3 = C.Amber
					refs.Stroke.Color = C.Amber
				else
					refs.Btn.Text = string.format("> BUY R$ %d", refs.Def.PriceRobux)
					refs.Btn.BackgroundColor3 = refs.Col
					refs.Btn.TextColor3 = C.Ink
					refs.Stroke.Color = C.Bright
				end
			end
		end
	end

	return panel, refreshPasses
end

function HUDController.Init()
	local playerGui = localPlayer:WaitForChild("PlayerGui")
	local isTouch = computeIsTouch()
	local C = RetroTheme.Colors

	-- Hide Roblox default PlayerList (top-right tab/leaderboard) so HUD corners stay clean
	task.spawn(function()
		for _ = 1, 5 do
			local ok = pcall(function()
				StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false)
			end)
			if ok then
				break
			end
			task.wait(0.25)
		end
	end)

	task.spawn(function()
		pcall(function()
			ContentProvider:PreloadAsync({
				RetroTheme.Icons.Scrap,
				RetroTheme.Icons.Cube,
				RetroTheme.Icons.Compactor,
				RetroTheme.Icons.Cash,
				RetroTheme.Icons.Power,
				RetroTheme.Icons.Magnet,
				RetroTheme.Icons.Turbo,
			})
		end)
	end)

	local gui = Instance.new("ScreenGui")
	gui.Name = "ScrapItHUD"
	gui.DisplayOrder = 10
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.Parent = playerGui

	local hudScaleObjects: { UIScale } = {}
	local touchBtnScales: { UIScale } = {}
	local function attachScale(parent: GuiObject, list: { UIScale }): UIScale
		local sc = Instance.new("UIScale")
		sc.Parent = parent
		table.insert(list, sc)
		return sc
	end

	local invPos = UDim2.new(1, -20, 1, -18)
	local upgDockPos = UDim2.new(0, 20, 1, -18)
	local summaryPos = UDim2.fromScale(0.5, 0.5)
	local toastPos = UDim2.new(0.5, 0, 0.145, 0)
	local targetBasePos = UDim2.new(0.5, 0, 0.5, 24)
	local thumbnailCache: { [number]: string } = {}
	local summaryOpen = false
	local returnToLobbyAt = 0

	-- Crisp 8-Bit Pixel Crosshair
	local crosshair = Instance.new("Frame")
	crosshair.Name = "Crosshair"
	crosshair.AnchorPoint = Vector2.new(0.5, 0.5)
	crosshair.Position = UDim2.fromScale(0.5, 0.5)
	crosshair.Size = UDim2.fromOffset(6, 6)
	crosshair.BackgroundColor3 = C.Amber
	crosshair.BorderSizePixel = 0
	crosshair.Parent = gui

	local crosshairStroke = Instance.new("UIStroke")
	crosshairStroke.Thickness = 2
	crosshairStroke.Color = C.Ink
	crosshairStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	crosshairStroke.Parent = crosshair

	-- Pure Pixel HitMarker (4 diagonal 2-step pixel arms, zero rotation)
	local hitMarker = Instance.new("Frame")
	hitMarker.Name = "HitMarker"
	hitMarker.AnchorPoint = Vector2.new(0.5, 0.5)
	hitMarker.Position = UDim2.fromScale(0.5, 0.5)
	hitMarker.Size = UDim2.fromOffset(24, 24)
	hitMarker.BackgroundTransparency = 1
	hitMarker.Visible = false
	hitMarker.Parent = gui

	local hitTicks: { Frame } = {}
	for _, spec in {
		{ x = -5, y = -5 }, { x = -9, y = -9 },
		{ x = 5, y = -5 }, { x = 9, y = -9 },
		{ x = -5, y = 5 }, { x = -9, y = 9 },
		{ x = 5, y = 5 }, { x = 9, y = 9 },
	} do
		local px = Instance.new("Frame")
		px.AnchorPoint = Vector2.new(0.5, 0.5)
		px.Position = UDim2.new(0.5, spec.x, 0.5, spec.y)
		px.Size = UDim2.fromOffset(4, 4)
		px.BackgroundColor3 = C.Bright
		px.BorderSizePixel = 0
		px.Parent = hitMarker

		local s = Instance.new("UIStroke")
		s.Thickness = 1
		s.Color = C.Ink
		s.Parent = px

		table.insert(hitTicks, px)
	end

	local hitMarkerTimer = 0
	Network.TrashDamaged.listen(function(data)
		local hitPos = data.position
		local cam = workspace.CurrentCamera
		local stats = UpgradeConfig.GetPlayerStats(localPlayer)
		local maxDist = if stats.PrimaryMode == "Projectile" then stats.ProjectileRange + 6 else Config.PUNCH_RANGE + 5
		if cam and typeof(hitPos) == "Vector3" and (cam.CFrame.Position - hitPos).Magnitude <= maxDist then
			task.delay(0.035, function()
				hitMarkerTimer = 0.13
			end)
		end
	end)

	-- CRT Target / Prompt Readout below crosshair
	local targetFrame = Instance.new("Frame")
	targetFrame.Name = "TargetPrompt"
	targetFrame.AnchorPoint = Vector2.new(0.5, 0)
	targetFrame.Position = targetBasePos
	targetFrame.Size = UDim2.fromOffset(296, 48)
	targetFrame.Visible = false
	targetFrame.Parent = gui
	attachScale(targetFrame, hudScaleObjects)
	RetroTheme.StylePanel(targetFrame, C.Amber, C.Bg, 0.14)
	RetroTheme.AddCornerTicks(targetFrame, C.Bright, 3)
	RetroTheme.AddScanlines(targetFrame, 6, 0.86)

	local targetLabel = Instance.new("TextLabel")
	targetLabel.Size = UDim2.new(1, -16, 0, 22)
	targetLabel.Position = UDim2.fromOffset(8, 4)
	targetLabel.BackgroundTransparency = 1
	targetLabel.Font = RetroTheme.Fonts.Mono
	targetLabel.TextSize = 15
	targetLabel.TextColor3 = C.Bright
	targetLabel.Text = ""
	targetLabel.ZIndex = 4
	targetLabel.Parent = targetFrame

	local hpTrack = Instance.new("Frame")
	hpTrack.Size = UDim2.new(1, -20, 0, 10)
	hpTrack.Position = UDim2.fromOffset(10, 31)
	hpTrack.BackgroundColor3 = C.Track
	hpTrack.BorderSizePixel = 0
	hpTrack.ZIndex = 3
	hpTrack.Parent = targetFrame

	local hpTrackStroke = Instance.new("UIStroke")
	hpTrackStroke.Color = C.Dim
	hpTrackStroke.Thickness = 1
	hpTrackStroke.Parent = hpTrack

	local hpFill = Instance.new("Frame")
	hpFill.Size = UDim2.fromScale(1, 1)
	hpFill.BackgroundColor3 = C.Amber
	hpFill.BorderSizePixel = 0
	hpFill.ZIndex = 4
	hpFill.Parent = hpTrack

	-- Bottom-Right Reference-Style Icon Inventory Dock ("/ INVENTORY:")
	local invContainer = Instance.new("Frame")
	invContainer.Name = "StatsCard"
	invContainer.AnchorPoint = Vector2.new(1, 1)
	invContainer.Position = invPos
	invContainer.Size = UDim2.fromOffset(386, 106)
	invContainer.BackgroundTransparency = 1
	invContainer.Parent = gui
	attachScale(invContainer, hudScaleObjects)

	local invTab = Instance.new("Frame")
	invTab.Name = "InventoryTab"
	invTab.Position = UDim2.fromOffset(0, 0)
	invTab.Size = UDim2.fromOffset(386, 22)
	invTab.BackgroundColor3 = C.Amber
	invTab.BorderSizePixel = 0
	invTab.ZIndex = 4
	invTab.Parent = invContainer

	local invTabIcon = makePixelIcon(invTab, RetroTheme.Icons.Scrap, 16, UDim2.fromOffset(6, 3), 5)
	invTabIcon.ImageColor3 = C.Ink

	local invTabLabel = Instance.new("TextLabel")
	invTabLabel.Size = UDim2.new(1, -166, 1, 0)
	invTabLabel.Position = UDim2.fromOffset(26, 0)
	invTabLabel.BackgroundTransparency = 1
	invTabLabel.Font = RetroTheme.Fonts.Mono
	invTabLabel.TextSize = 14
	invTabLabel.TextXAlignment = Enum.TextXAlignment.Left
	invTabLabel.TextColor3 = C.Ink
	invTabLabel.Text = "/ INVENTORY: _"
	invTabLabel.ZIndex = 5
	invTabLabel.Parent = invTab

	local audioToggleBtn = Instance.new("TextButton")
	audioToggleBtn.Name = "AudioConfigButton"
	audioToggleBtn.AnchorPoint = Vector2.new(1, 0.5)
	audioToggleBtn.Position = UDim2.new(1, -78, 0.5, 0)
	audioToggleBtn.Size = UDim2.fromOffset(58, 16)
	audioToggleBtn.BackgroundColor3 = C.Ink
	audioToggleBtn.BorderSizePixel = 0
	audioToggleBtn.Font = RetroTheme.Fonts.Mono
	audioToggleBtn.TextSize = 12
	audioToggleBtn.TextColor3 = C.Bright
	audioToggleBtn.Text = if isTouch then "VOL" else "[O] VOL"
	audioToggleBtn.ZIndex = 6
	audioToggleBtn.Parent = invTab

	local musicToggleBtn = Instance.new("TextButton")
	musicToggleBtn.Name = "MusicToggleButton"
	musicToggleBtn.AnchorPoint = Vector2.new(1, 0.5)
	musicToggleBtn.Position = UDim2.new(1, -3, 0.5, 0)
	musicToggleBtn.Size = UDim2.fromOffset(72, 16)
	musicToggleBtn.BackgroundColor3 = C.Ink
	musicToggleBtn.BorderSizePixel = 0
	musicToggleBtn.Font = RetroTheme.Fonts.Mono
	musicToggleBtn.TextSize = 12
	musicToggleBtn.TextColor3 = C.Amber
	musicToggleBtn.Text = if isTouch then "BGM:ON" else "[M] BGM:ON"
	musicToggleBtn.ZIndex = 6
	musicToggleBtn.Parent = invTab

	local invPanel = Instance.new("Frame")
	invPanel.Name = "InventoryPanel"
	invPanel.Position = UDim2.fromOffset(0, 22)
	invPanel.Size = UDim2.fromOffset(386, 84)
	invPanel.ZIndex = 2
	invPanel.Parent = invContainer
	RetroTheme.StylePanel(invPanel, C.Dim, C.Bg, 0.14)
	RetroTheme.AddCornerTicks(invPanel, C.Bright, 3)
	RetroTheme.AddScanlines(invPanel, 10, 0.85)

	local slotList = Instance.new("Frame")
	slotList.Size = UDim2.new(1, -16, 1, -10)
	slotList.Position = UDim2.fromOffset(8, 5)
	slotList.BackgroundTransparency = 1
	slotList.ZIndex = 4
	slotList.Parent = invPanel

	local slotLayout = Instance.new("UIListLayout")
	slotLayout.FillDirection = Enum.FillDirection.Horizontal
	slotLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	slotLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	slotLayout.Padding = UDim.new(0, 8)
	slotLayout.SortOrder = Enum.SortOrder.LayoutOrder
	slotLayout.Parent = slotList

	local invSlots: { Frame } = {}
	local invIcons: { ImageLabel } = {}
	local invValLabels: { TextLabel } = {}

	local function buildInvSlot(order: number, name: string, iconId: string, initValue: string, textColor: Color3): (Frame, TextLabel, Frame)
		local slot = Instance.new("Frame")
		slot.Name = name
		slot.LayoutOrder = order
		slot.Size = UDim2.fromOffset(86, 72)
		slot.BackgroundColor3 = C.Track
		slot.BackgroundTransparency = 0.48
		slot.BorderSizePixel = 0
		slot.ZIndex = 4
		slot.Parent = slotList

		local slotStroke = Instance.new("UIStroke")
		slotStroke.Color = C.Dim
		slotStroke.Thickness = 1
		slotStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		slotStroke.Parent = slot

		local icon = makePixelIcon(slot, iconId, 34, UDim2.new(0.5, 0, 0, 3), 5)
		icon.AnchorPoint = Vector2.new(0.5, 0)

		local valLbl = Instance.new("TextLabel")
		valLbl.Size = UDim2.new(1, -4, 0, 20)
		valLbl.Position = UDim2.new(0, 2, 0, 38)
		valLbl.BackgroundTransparency = 1
		valLbl.Font = RetroTheme.Fonts.Pixel
		valLbl.TextSize = 15
		valLbl.TextColor3 = textColor
		valLbl.Text = initValue
		valLbl.ZIndex = 5
		valLbl.Parent = slot

		local barTrack = Instance.new("Frame")
		barTrack.Size = UDim2.new(1, -8, 0, 7)
		barTrack.Position = UDim2.new(0, 4, 1, -10)
		barTrack.BackgroundColor3 = C.TrackSlotEmpty
		barTrack.BorderSizePixel = 0
		barTrack.ZIndex = 5
		barTrack.Parent = slot

		local barStroke = Instance.new("UIStroke")
		barStroke.Color = C.Dim
		barStroke.Thickness = 1
		barStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		barStroke.Parent = barTrack

		local barFill = Instance.new("Frame")
		barFill.Size = UDim2.fromScale(0, 1)
		barFill.BackgroundColor3 = textColor
		barFill.BorderSizePixel = 0
		barFill.ZIndex = 6
		barFill.Parent = barTrack

		table.insert(invSlots, slot)
		table.insert(invIcons, icon)
		table.insert(invValLabels, valLbl)

		return slot, valLbl, barFill
	end

	local _, scrapValueLbl, scrapMiniFill = buildInvSlot(1, "SlotScrap", RetroTheme.Icons.Scrap, "0/15", C.Bright)
	local _, cubeValueLbl, cubeMiniFill = buildInvSlot(2, "SlotCube", RetroTheme.Icons.Cube, "0/6", C.Cube)
	local _, compValueLbl, compMiniFill = buildInvSlot(3, "SlotCompactor", RetroTheme.Icons.Compactor, "0/" .. tostring(Config.COMPACTOR_CAPACITY), C.Amber)
	local _, cashValueLbl, cashMiniFill = buildInvSlot(4, "SlotCash", RetroTheme.Icons.Cash, "$0", C.Cash)
	cashMiniFill.Size = UDim2.fromScale(1, 1)

	-- Bottom-Left Compact Upgrade Card ("/ UPGRADES:") modeled after ref abilities slot
	local upgradeDockBtn = Instance.new("TextButton")
	upgradeDockBtn.Name = "UpgradeDockButton"
	upgradeDockBtn.AnchorPoint = Vector2.new(0, 1)
	upgradeDockBtn.Position = upgDockPos
	upgradeDockBtn.Size = UDim2.fromOffset(204, 96)
	upgradeDockBtn.BackgroundTransparency = 1
	upgradeDockBtn.Text = ""
	upgradeDockBtn.ZIndex = 3
	upgradeDockBtn.Parent = gui
	attachScale(upgradeDockBtn, hudScaleObjects)

	local upgTab = Instance.new("Frame")
	upgTab.Size = UDim2.new(1, 0, 0, 22)
	upgTab.BackgroundColor3 = C.Amber
	upgTab.BorderSizePixel = 0
	upgTab.ZIndex = 4
	upgTab.Parent = upgradeDockBtn

	local upgTabLbl = Instance.new("TextLabel")
	upgTabLbl.Size = UDim2.new(1, -10, 1, 0)
	upgTabLbl.Position = UDim2.fromOffset(6, 0)
	upgTabLbl.BackgroundTransparency = 1
	upgTabLbl.Font = RetroTheme.Fonts.Mono
	upgTabLbl.TextSize = 14
	upgTabLbl.TextXAlignment = Enum.TextXAlignment.Left
	upgTabLbl.TextColor3 = C.Ink
	upgTabLbl.Text = "/ UPGRADES:"
	upgTabLbl.ZIndex = 5
	upgTabLbl.Parent = upgTab

	local upgBody = Instance.new("Frame")
	upgBody.Name = "UpgradeDockBody"
	upgBody.Position = UDim2.fromOffset(0, 22)
	upgBody.Size = UDim2.new(1, 0, 1, -22)
	upgBody.ZIndex = 2
	upgBody.Parent = upgradeDockBtn
	RetroTheme.StylePanel(upgBody, C.Amber, C.Bg, 0.14)
	RetroTheme.AddCornerTicks(upgBody, C.Bright, 3)
	RetroTheme.AddScanlines(upgBody, 8, 0.85)

	local upgBodyIcon = makePixelIcon(upgBody, RetroTheme.Icons.Power, 44, UDim2.fromOffset(12, 14), 5)

	local upgBtnTitle = Instance.new("TextLabel")
	upgBtnTitle.Size = UDim2.new(1, -68, 0, 32)
	upgBtnTitle.Position = UDim2.fromOffset(64, 8)
	upgBtnTitle.BackgroundTransparency = 1
	upgBtnTitle.Font = RetroTheme.Fonts.Pixel
	upgBtnTitle.TextSize = 16
	upgBtnTitle.TextXAlignment = Enum.TextXAlignment.Left
	upgBtnTitle.TextColor3 = C.Bright
	upgBtnTitle.RichText = true
	-- the shortcut key is the loudest thing on the card: big, gold, thick ink outline (no keyboard on touch)
	upgBtnTitle.Text = if isTouch then "UPGRADE" else '<font size="30" color="rgb(255,206,56)">[U]</font> UPGRADE'
	upgBtnTitle.ZIndex = 5
	upgBtnTitle.Parent = upgBody
	local upgBtnTitleStroke = Instance.new("UIStroke")
	upgBtnTitleStroke.Thickness = 2
	upgBtnTitleStroke.Color = C.Ink
	upgBtnTitleStroke.Parent = upgBtnTitle

	local upgBtnSub = Instance.new("TextLabel")
	upgBtnSub.Size = UDim2.new(1, -68, 0, 20)
	upgBtnSub.Position = UDim2.fromOffset(64, 42)
	upgBtnSub.BackgroundTransparency = 1
	upgBtnSub.Font = RetroTheme.Fonts.Mono
	upgBtnSub.TextSize = 14
	upgBtnSub.TextXAlignment = Enum.TextXAlignment.Left
	upgBtnSub.TextColor3 = C.Amber
	upgBtnSub.Text = "> NEXT: $20"
	upgBtnSub.ZIndex = 5
	upgBtnSub.Parent = upgBody

	-- Invisible Modal button to unlock First-Person mouse when Shift or Shop is open
	local cursorModalBtn = Instance.new("TextButton")
	cursorModalBtn.Name = "CursorUnlockModal"
	cursorModalBtn.Size = UDim2.fromOffset(0, 0)
	cursorModalBtn.BackgroundTransparency = 1
	cursorModalBtn.Text = ""
	cursorModalBtn.Modal = true
	cursorModalBtn.Visible = false
	cursorModalBtn.ZIndex = 1
	cursorModalBtn.Parent = gui

	local cursorBadge = Instance.new("TextLabel")
	cursorBadge.Name = "CursorFreeBadge"
	cursorBadge.AnchorPoint = Vector2.new(0.5, 0)
	cursorBadge.Position = UDim2.new(0.5, 0, 0, 82)
	cursorBadge.Size = UDim2.fromOffset(296, 26)
	cursorBadge.Font = RetroTheme.Fonts.Mono
	cursorBadge.TextSize = 14
	cursorBadge.TextColor3 = C.Ink
	cursorBadge.Text = "> CURSOR: FREE  [SHIFT TO LOCK]"
	cursorBadge.Visible = false
	cursorBadge.ZIndex = 8
	cursorBadge.Parent = gui
	RetroTheme.StylePanel(cursorBadge, C.Bright, C.Amber, 0.04)

	-- Top-Center Retro CRT Yard Match Terminal
	local matchPanel = Instance.new("Frame")
	matchPanel.Name = "MatchTerminal"
	matchPanel.AnchorPoint = Vector2.new(0.5, 0)
	matchPanel.Position = UDim2.new(0.5, 0, 0, 10)
	matchPanel.Size = UDim2.fromOffset(374, 62)
	matchPanel.ZIndex = 4
	matchPanel.Parent = gui
	attachScale(matchPanel, hudScaleObjects)
	RetroTheme.StylePanel(matchPanel, C.Amber, C.Bg, 0.14)
	RetroTheme.AddCornerTicks(matchPanel, C.Bright, 3)
	RetroTheme.AddScanlines(matchPanel, 8, 0.86)

	local matchHeader = RetroTheme.AddHeaderSlab(matchPanel, "> SCRAP_RUN // CLEAR THE YARD", 22)
	matchHeader.TextSize = 13

	local matchTimerLbl = Instance.new("TextLabel")
	matchTimerLbl.Name = "MatchTimer"
	matchTimerLbl.AnchorPoint = Vector2.new(1, 0)
	matchTimerLbl.Position = UDim2.new(1, -8, 0, 0)
	matchTimerLbl.Size = UDim2.fromOffset(72, 22)
	matchTimerLbl.BackgroundTransparency = 1
	matchTimerLbl.Font = RetroTheme.Fonts.Pixel
	matchTimerLbl.TextSize = 14
	matchTimerLbl.TextXAlignment = Enum.TextXAlignment.Right
	matchTimerLbl.TextColor3 = C.Ink
	matchTimerLbl.Text = "04:00"
	matchTimerLbl.ZIndex = 5
	matchTimerLbl.Parent = matchPanel

	local matchStatusLbl = Instance.new("TextLabel")
	matchStatusLbl.Name = "MatchStatusText"
	matchStatusLbl.Position = UDim2.fromOffset(10, 25)
	matchStatusLbl.Size = UDim2.new(1, -20, 0, 18)
	matchStatusLbl.BackgroundTransparency = 1
	matchStatusLbl.Font = RetroTheme.Fonts.Mono
	matchStatusLbl.TextSize = 13
	matchStatusLbl.TextXAlignment = Enum.TextXAlignment.Left
	matchStatusLbl.TextColor3 = C.Bright
	matchStatusLbl.Text = "YARD: --/--  |  TOWER: L1 (0)"
	matchStatusLbl.ZIndex = 5
	matchStatusLbl.Parent = matchPanel

	local matchBarTrack = Instance.new("Frame")
	matchBarTrack.Name = "MatchBarTrack"
	matchBarTrack.Position = UDim2.fromOffset(10, 46)
	matchBarTrack.Size = UDim2.new(1, -20, 0, 9)
	matchBarTrack.BackgroundColor3 = C.Track
	matchBarTrack.BorderSizePixel = 0
	matchBarTrack.ZIndex = 4
	matchBarTrack.Parent = matchPanel

	local matchBarStroke = Instance.new("UIStroke")
	matchBarStroke.Color = C.Dim
	matchBarStroke.Thickness = 1
	matchBarStroke.Parent = matchBarTrack

	local matchBarFill = Instance.new("Frame")
	matchBarFill.Name = "MatchBarFill"
	matchBarFill.Size = UDim2.fromScale(1, 1)
	matchBarFill.BackgroundColor3 = C.Amber
	matchBarFill.BorderSizePixel = 0
	matchBarFill.ZIndex = 5
	matchBarFill.Parent = matchBarTrack

	-- Bottom-Center Class Skill [F] Slot & Cooldown Indicator
	local skillHudPill = Instance.new("Frame")
	skillHudPill.Name = "ClassSkillHudPill"
	skillHudPill.AnchorPoint = Vector2.new(0.5, 1)
	skillHudPill.Position = UDim2.new(0.5, 0, 1, -16)
	skillHudPill.Size = UDim2.fromOffset(412, 38)
	skillHudPill.ZIndex = 6
	skillHudPill.Parent = gui
	attachScale(skillHudPill, hudScaleObjects)
	local skillPillStroke = RetroTheme.StylePanel(skillHudPill, C.Amber, C.Bg, 0.14)
	RetroTheme.AddCornerTicks(skillHudPill, C.Bright, 3)

	local skillPillBadge = Instance.new("Frame")
	skillPillBadge.Position = UDim2.fromOffset(8, 7)
	skillPillBadge.Size = UDim2.fromOffset(22, 22)
	skillPillBadge.BackgroundTransparency = 1
	skillPillBadge.ZIndex = 7
	skillPillBadge.Parent = skillHudPill
	local skillPillGojo = buildHollowPurpleEmblem(skillPillBadge, 22, 7)
	skillPillGojo.Visible = false
	local skillPillIcon = makePixelIcon(skillPillBadge, RetroTheme.Icons.Power, 20, UDim2.fromScale(0.5, 0.5), 8)
	skillPillIcon.AnchorPoint = Vector2.new(0.5, 0.5)

	local skillHudLbl = Instance.new("TextLabel")
	skillHudLbl.Name = "ClassSkillHudLabel"
	skillHudLbl.Position = UDim2.fromOffset(36, 3)
	skillHudLbl.Size = UDim2.new(1, -46, 0, 20)
	skillHudLbl.BackgroundTransparency = 1
	skillHudLbl.Font = RetroTheme.Fonts.Pixel
	skillHudLbl.TextSize = 13
	skillHudLbl.TextXAlignment = Enum.TextXAlignment.Left
	skillHudLbl.TextColor3 = C.Bright
	skillHudLbl.Text = "> [F] FIGHTER // ORA STAND RUSH [READY]"
	skillHudLbl.ZIndex = 7
	skillHudLbl.Parent = skillHudPill

	local skillCdTrack = Instance.new("Frame")
	skillCdTrack.Position = UDim2.fromOffset(36, 26)
	skillCdTrack.Size = UDim2.new(1, -46, 0, 6)
	skillCdTrack.BackgroundColor3 = C.Track
	skillCdTrack.BorderSizePixel = 0
	skillCdTrack.ZIndex = 7
	skillCdTrack.Parent = skillHudPill

	local skillCdFill = Instance.new("Frame")
	skillCdFill.Size = UDim2.fromScale(1, 1)
	skillCdFill.BackgroundColor3 = C.Cash
	skillCdFill.BorderSizePixel = 0
	skillCdFill.ZIndex = 8
	skillCdFill.Parent = skillCdTrack

	-- Centered End-of-Run Summary Card (Squad Leaderboard + Profile Avatars + #1 MVP + Return to Lobby)
	local summaryCard = Instance.new("Frame")
	summaryCard.Name = "MatchSummaryCard"
	summaryCard.AnchorPoint = Vector2.new(0.5, 0.5)
	summaryCard.Position = summaryPos
	summaryCard.Size = UDim2.fromOffset(560, 420)
	summaryCard.Visible = false
	summaryCard.ZIndex = 16
	summaryCard.Parent = gui
	local summaryScale = Instance.new("UIScale")
	summaryScale.Parent = summaryCard
	RetroTheme.StylePanel(summaryCard, C.Cash, C.Bg, 0.04)
	RetroTheme.AddCornerTicks(summaryCard, C.Bright, 5)
	RetroTheme.AddScanlines(summaryCard, 28, 0.88)

	local summaryHeader = RetroTheme.AddHeaderSlab(summaryCard, "> RUN_COMPLETE // MVP REPORT", 28)
	summaryHeader.TextSize = 15

	local summaryStatsLbl = Instance.new("TextLabel")
	summaryStatsLbl.Name = "SummaryStats"
	summaryStatsLbl.Position = UDim2.fromOffset(14, 34)
	summaryStatsLbl.Size = UDim2.new(1, -28, 0, 24)
	summaryStatsLbl.BackgroundColor3 = C.Track
	summaryStatsLbl.BackgroundTransparency = 0.25
	summaryStatsLbl.BorderSizePixel = 0
	summaryStatsLbl.Font = RetroTheme.Fonts.Mono
	summaryStatsLbl.TextSize = 13
	summaryStatsLbl.TextColor3 = C.Bright
	summaryStatsLbl.Text = ""
	summaryStatsLbl.ZIndex = 17
	summaryStatsLbl.Parent = summaryCard

	local summaryCashPillLbl: TextLabel
	local summaryScrapPillLbl: TextLabel
	local summaryCubePillLbl: TextLabel
	do
		local summaryRewardsRow = Instance.new("Frame")
		summaryRewardsRow.Name = "SummaryRewardsRow"
		summaryRewardsRow.Position = UDim2.fromOffset(14, 62)
		summaryRewardsRow.Size = UDim2.new(1, -28, 0, 46)
		summaryRewardsRow.BackgroundTransparency = 1
		summaryRewardsRow.ZIndex = 17
		summaryRewardsRow.Parent = summaryCard

		local summaryRewardsLayout = Instance.new("UIListLayout")
		summaryRewardsLayout.FillDirection = Enum.FillDirection.Horizontal
		summaryRewardsLayout.Padding = UDim.new(0, 8)
		summaryRewardsLayout.SortOrder = Enum.SortOrder.LayoutOrder
		summaryRewardsLayout.Parent = summaryRewardsRow

		local function makeSummaryRewardPill(order: number, iconId: string, labelName: string, borderCol: Color3): TextLabel
			local pill = Instance.new("Frame")
			pill.Name = labelName .. "Pill"
			pill.LayoutOrder = order
			pill.Size = UDim2.new(1 / 3, -6, 1, 0)
			pill.ZIndex = 17
			pill.Parent = summaryRewardsRow
			RetroTheme.StylePanel(pill, borderCol, C.Track, 0.08)

			local icon = makePixelIcon(pill, iconId, 28, UDim2.new(0, 8, 0.5, 0), 18)
			icon.AnchorPoint = Vector2.new(0, 0.5)

			local valLbl = Instance.new("TextLabel")
			valLbl.Name = labelName
			valLbl.Position = UDim2.fromOffset(42, 3)
			valLbl.Size = UDim2.new(1, -48, 1, -6)
			valLbl.BackgroundTransparency = 1
			valLbl.Font = RetroTheme.Fonts.Pixel
			valLbl.TextSize = 13
			valLbl.TextWrapped = true
			valLbl.TextXAlignment = Enum.TextXAlignment.Left
			valLbl.TextColor3 = borderCol
			valLbl.Text = ""
			valLbl.ZIndex = 18
			valLbl.Parent = pill
			return valLbl
		end

		summaryCashPillLbl = makeSummaryRewardPill(1, RetroTheme.Icons.Cash, "CashReward", C.Cash)
		summaryScrapPillLbl = makeSummaryRewardPill(2, RetroTheme.Icons.Scrap, "LobbyScrapReward", C.Amber)
		summaryCubePillLbl = makeSummaryRewardPill(3, RetroTheme.Icons.Cube, "CubesSummary", C.Cube)
	end

	local summaryBoardHolder = Instance.new("ScrollingFrame")
	summaryBoardHolder.Name = "SummaryLeaderboard"
	summaryBoardHolder.Position = UDim2.fromOffset(14, 116)
	summaryBoardHolder.Size = UDim2.new(1, -28, 1, -182)
	summaryBoardHolder.BackgroundTransparency = 1
	summaryBoardHolder.BorderSizePixel = 0
	summaryBoardHolder.CanvasSize = UDim2.new()
	summaryBoardHolder.AutomaticCanvasSize = Enum.AutomaticSize.Y
	summaryBoardHolder.ScrollBarThickness = 5
	summaryBoardHolder.ScrollBarImageColor3 = C.Amber
	summaryBoardHolder.ZIndex = 17
	summaryBoardHolder.Parent = summaryCard
	addStrokeSafePad(summaryBoardHolder, 6)

	local summaryBoardLayout = Instance.new("UIListLayout")
	summaryBoardLayout.Padding = UDim.new(0, 8)
	summaryBoardLayout.SortOrder = Enum.SortOrder.LayoutOrder
	summaryBoardLayout.Parent = summaryBoardHolder

	local returnLobbyBtn = Instance.new("TextButton")
	returnLobbyBtn.Name = "ReturnLobbyButton"
	returnLobbyBtn.Position = UDim2.new(0, 14, 1, -54)
	returnLobbyBtn.Size = UDim2.new(1, -156, 0, 40)
	returnLobbyBtn.BackgroundColor3 = C.Cash
	returnLobbyBtn.BorderSizePixel = 0
	returnLobbyBtn.Font = RetroTheme.Fonts.Pixel
	returnLobbyBtn.TextSize = 15
	returnLobbyBtn.TextColor3 = C.Ink
	returnLobbyBtn.Text = "> RETURN TO LOBBY"
	returnLobbyBtn.ZIndex = 18
	returnLobbyBtn.Parent = summaryCard
	local returnLobbyStroke = Instance.new("UIStroke")
	returnLobbyStroke.Color = C.Bright
	returnLobbyStroke.Thickness = 2
	returnLobbyStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	returnLobbyStroke.Parent = returnLobbyBtn

	local hideSummaryBtn = Instance.new("TextButton")
	hideSummaryBtn.Name = "HideSummaryButton"
	hideSummaryBtn.AnchorPoint = Vector2.new(1, 0)
	hideSummaryBtn.Position = UDim2.new(1, -14, 1, -54)
	hideSummaryBtn.Size = UDim2.fromOffset(122, 40)
	hideSummaryBtn.BackgroundColor3 = C.Track
	hideSummaryBtn.BorderSizePixel = 0
	hideSummaryBtn.Font = RetroTheme.Fonts.Mono
	hideSummaryBtn.TextSize = 13
	hideSummaryBtn.TextColor3 = C.Bright
	hideSummaryBtn.Text = "[X] VIEW YARD"
	hideSummaryBtn.ZIndex = 18
	hideSummaryBtn.Parent = summaryCard
	local hideSummaryStroke = Instance.new("UIStroke")
	hideSummaryStroke.Color = C.Dim
	hideSummaryStroke.Thickness = 2
	hideSummaryStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	hideSummaryStroke.Parent = hideSummaryBtn

	local function buildLeaderboardRows(entries: { { [string]: any } })
		for _, ch in summaryBoardHolder:GetChildren() do
			if ch:IsA("Frame") then
				ch:Destroy()
			end
		end

		for rank, entry in ipairs(entries) do
			local uid = tonumber(entry.UserId) or 0
			local dispName = tostring(entry.DisplayName or "SCRAPPER")
			local breaks = math.floor(tonumber(entry.Breaks) or 0)
			local cubes = math.floor(tonumber(entry.Cubes) or 0)
			local bonusCash = math.floor(tonumber(entry.BonusCash) or 0)
			local isMvp = entry.IsMvp == true
			local isSelf = (uid == localPlayer.UserId)

			local row = Instance.new("Frame")
			row.Name = "PlayerRow_" .. tostring(rank)
			row.LayoutOrder = rank
			row.Size = UDim2.new(1, -6, 0, 66)
			row.ZIndex = 17
			row.Parent = summaryBoardHolder
			RetroTheme.StylePanel(
				row,
				if isMvp then C.Cash elseif isSelf then C.Bright else C.Dim,
				if isMvp then Color3.fromRGB(34, 28, 12) else C.Track,
				0.08
			)

			local rankLbl = Instance.new("TextLabel")
			rankLbl.Position = UDim2.fromOffset(8, 8)
			rankLbl.Size = UDim2.fromOffset(70, 50)
			rankLbl.BackgroundColor3 = if isMvp then C.Cash else C.Ink
			rankLbl.BorderSizePixel = 0
			rankLbl.Font = RetroTheme.Fonts.Pixel
			rankLbl.TextSize = if isMvp then 13 else 15
			rankLbl.TextWrapped = true
			rankLbl.TextColor3 = if isMvp then C.Ink else C.Amber
			rankLbl.Text = if isMvp then "#1\nMVP" else "#" .. tostring(rank)
			rankLbl.ZIndex = 18
			rankLbl.Parent = row

			local avatarFrame = Instance.new("Frame")
			avatarFrame.Position = UDim2.fromOffset(86, 9)
			avatarFrame.Size = UDim2.fromOffset(48, 48)
			avatarFrame.BackgroundColor3 = C.Ink
			avatarFrame.BorderSizePixel = 0
			avatarFrame.ZIndex = 18
			avatarFrame.Parent = row
			local avatarStroke = Instance.new("UIStroke")
			avatarStroke.Color = if isMvp then C.Cash else C.Amber
			avatarStroke.Thickness = 2
			avatarStroke.Parent = avatarFrame

			local avatarImg = Instance.new("ImageLabel")
			avatarImg.Size = UDim2.fromScale(1, 1)
			avatarImg.BackgroundTransparency = 1
			avatarImg.ScaleType = Enum.ScaleType.Fit
			avatarImg.ZIndex = 19
			avatarImg.Parent = avatarFrame

			if uid > 0 then
				local cached = thumbnailCache[uid]
				if cached then
					avatarImg.Image = cached
				else
					task.spawn(function()
						local ok, url, isReady = pcall(function()
							return Players:GetUserThumbnailAsync(uid, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100)
						end)
						if ok and typeof(url) == "string" and #url > 0 then
							if isReady ~= false then
								thumbnailCache[uid] = url
							end
							if avatarImg.Parent then
								avatarImg.Image = url
							end
						end
					end)
				end
			end

			local nameLbl = Instance.new("TextLabel")
			nameLbl.Position = UDim2.fromOffset(144, 10)
			nameLbl.Size = UDim2.new(1, -248, 0, 22)
			nameLbl.BackgroundTransparency = 1
			nameLbl.Font = RetroTheme.Fonts.Pixel
			nameLbl.TextSize = 15
			nameLbl.TextXAlignment = Enum.TextXAlignment.Left
			nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
			nameLbl.TextColor3 = if isMvp then C.Cash elseif isSelf then C.Bright else C.Amber
			nameLbl.Text = if isSelf then (dispName .. " (YOU)") else dispName
			nameLbl.ZIndex = 18
			nameLbl.Parent = row

			local cubeRowIcon = makePixelIcon(row, RetroTheme.Icons.Cube, 16, UDim2.fromOffset(144, 37), 18)
			local metricsLbl = Instance.new("TextLabel")
			metricsLbl.Position = UDim2.fromOffset(164, 34)
			metricsLbl.Size = UDim2.new(1, -276, 0, 22)
			metricsLbl.BackgroundTransparency = 1
			metricsLbl.Font = RetroTheme.Fonts.Mono
			metricsLbl.TextSize = 13
			metricsLbl.TextXAlignment = Enum.TextXAlignment.Left
			metricsLbl.TextColor3 = C.Bright
			metricsLbl.Text = string.format("CUBES: %d  |  BREAKS: %d", cubes, breaks)
			metricsLbl.ZIndex = 18
			metricsLbl.Parent = row

			local bonusIcon = makePixelIcon(row, RetroTheme.Icons.Cash, 18, UDim2.new(1, -104, 0.5, 0), 18)
			bonusIcon.AnchorPoint = Vector2.new(1, 0.5)

			local bonusLbl = Instance.new("TextLabel")
			bonusLbl.AnchorPoint = Vector2.new(1, 0.5)
			bonusLbl.Position = UDim2.new(1, -12, 0.5, 0)
			bonusLbl.Size = UDim2.fromOffset(88, 32)
			bonusLbl.BackgroundTransparency = 1
			bonusLbl.Font = RetroTheme.Fonts.Pixel
			bonusLbl.TextSize = 15
			bonusLbl.TextXAlignment = Enum.TextXAlignment.Right
			bonusLbl.TextColor3 = C.Cash
			bonusLbl.Text = string.format("+$%d", bonusCash)
			bonusLbl.ZIndex = 18
			bonusLbl.Parent = row
		end
	end

	-- Retro CRT Upgrade Bay Modal Window (shortened to stay strictly below topbar)
	local SHOP_POS = UDim2.fromScale(0.5, 0.5)
	local shopModal = Instance.new("Frame")
	shopModal.Name = "UpgradeBayModal"
	shopModal.AnchorPoint = Vector2.new(0.5, 0.5)
	shopModal.Position = SHOP_POS
	shopModal.Size = UDim2.fromOffset(704, 396)
	shopModal.Visible = false
	shopModal.ZIndex = 12
	shopModal.Parent = gui
	RetroTheme.StylePanel(shopModal, C.Amber, C.Bg, 0.04)
	RetroTheme.AddCornerTicks(shopModal, C.Bright, 5)
	RetroTheme.AddScanlines(shopModal, 32, 0.88)

	local shopScale = Instance.new("UIScale")
	shopScale.Parent = shopModal

	local shopHeader = RetroTheme.AddHeaderSlab(shopModal, "> SYS // POWER_DOCK_UPGRADES", 26)
	shopHeader.TextSize = 15

	local shopCashLabel = Instance.new("TextLabel")
	shopCashLabel.AnchorPoint = Vector2.new(1, 0)
	shopCashLabel.Position = UDim2.new(1, if isTouch then -54 else -40, 0, 0)
	shopCashLabel.Size = UDim2.fromOffset(112, 26)
	shopCashLabel.BackgroundTransparency = 1
	shopCashLabel.Font = RetroTheme.Fonts.Pixel
	shopCashLabel.TextSize = 16
	shopCashLabel.TextXAlignment = Enum.TextXAlignment.Right
	shopCashLabel.TextColor3 = C.Ink
	shopCashLabel.Text = "$0"
	shopCashLabel.ZIndex = 14
	shopCashLabel.Parent = shopModal

	local shopAudioBtn, shopMusicBtn = buildShopHeaderAudioButtons(shopModal, isTouch)

	local closeShopBtn = Instance.new("TextButton")
	closeShopBtn.Name = "CloseShopButton"
	closeShopBtn.AnchorPoint = Vector2.new(1, 0)
	closeShopBtn.Position = UDim2.fromScale(1, 0)
	closeShopBtn.Size = UDim2.fromOffset(if isTouch then 48 else 34, 26)
	closeShopBtn.BackgroundColor3 = C.Ink
	closeShopBtn.BorderSizePixel = 0
	closeShopBtn.Font = RetroTheme.Fonts.Mono
	closeShopBtn.TextSize = 15
	closeShopBtn.TextColor3 = C.Bright
	closeShopBtn.Text = "[X]"
	closeShopBtn.ZIndex = 15
	closeShopBtn.Parent = shopModal

	local tabBar = Instance.new("Frame")
	tabBar.Name = "UpgradeTabBar"
	tabBar.Position = UDim2.fromOffset(12, 32)
	tabBar.Size = UDim2.new(1, -24, 0, 32)
	tabBar.BackgroundTransparency = 1
	tabBar.ZIndex = 13
	tabBar.Parent = shopModal

	local tabBarLayout = Instance.new("UIListLayout")
	tabBarLayout.FillDirection = Enum.FillDirection.Horizontal
	tabBarLayout.SortOrder = Enum.SortOrder.LayoutOrder
	tabBarLayout.Padding = UDim.new(0, 5)
	tabBarLayout.Parent = tabBar

	type TabButtonRefs = {
		Btn: TextButton,
		Icon: ImageLabel,
		Label: TextLabel,
		Stroke: UIStroke,
	}
	local function makeShopTab(order: number, name: string, label: string, iconId: string, widthPx: number): TabButtonRefs
		local btn = Instance.new("TextButton")
		btn.Name = name
		btn.LayoutOrder = order
		btn.Size = UDim2.fromOffset(widthPx, 30)
		btn.BorderSizePixel = 0
		btn.Text = ""
		btn.AutoButtonColor = false
		btn.ZIndex = 14
		btn.Parent = tabBar

		local stroke = Instance.new("UIStroke")
		stroke.Thickness = 2
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.LineJoinMode = Enum.LineJoinMode.Miter
		stroke.Parent = btn

		local icon = makePixelIcon(btn, iconId, 18, UDim2.fromOffset(7, 6), 15)
		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.new(1, -31, 1, 0)
		lbl.Position = UDim2.fromOffset(28, 0)
		lbl.BackgroundTransparency = 1
		lbl.Font = RetroTheme.Fonts.Pixel
		lbl.TextSize = 12
		lbl.TextXAlignment = Enum.TextXAlignment.Left
		lbl.Text = label
		lbl.ZIndex = 15
		lbl.Parent = btn

		return { Btn = btn, Icon = icon, Label = lbl, Stroke = stroke }
	end

	addStrokeSafePad(tabBar)
	tabBar.ClipsDescendants = false

	local statusTab = makeShopTab(1, "TabStatus", "PLAYER", RetroTheme.Icons.Power, 106)
	local compactorTab = makeShopTab(2, "TabCompactor", "CRUSHER", RetroTheme.Icons.Compactor, 112)
	local abilityTab = makeShopTab(3, "TabAbility", "BOTS", RetroTheme.Icons.Scrap, 94)
	local fistTab = makeShopTab(4, "TabFists", "FISTS", RetroTheme.Icons.Turbo, 98)
	local dexTab = makeShopTab(5, "TabScrapdex", "SCRAPDEX", RetroTheme.Icons.Cube, 116)
	local passesTab = makeShopTab(6, "TabPasses", "PASSES", RetroTheme.Icons.Cash, 106)

	local statusGridHolder = Instance.new("ScrollingFrame")
	statusGridHolder.Name = "StatusGridHolder"
	statusGridHolder.Size = UDim2.new(1, -24, 1, -72)
	statusGridHolder.Position = UDim2.fromOffset(12, 66)
	statusGridHolder.BackgroundTransparency = 1
	statusGridHolder.BorderSizePixel = 0
	statusGridHolder.CanvasSize = UDim2.new()
	statusGridHolder.AutomaticCanvasSize = Enum.AutomaticSize.Y
	statusGridHolder.ScrollBarThickness = 5
	statusGridHolder.ScrollBarImageColor3 = C.Amber
	statusGridHolder.TopImage = "rbxasset://textures/ui/Scroll/scroll-middle.png"
	statusGridHolder.BottomImage = "rbxasset://textures/ui/Scroll/scroll-middle.png"
	statusGridHolder.ZIndex = 13
	statusGridHolder.Parent = shopModal
	addStrokeSafePad(statusGridHolder, 6)

	local gridLayout = Instance.new("UIGridLayout")
	gridLayout.CellSize = UDim2.fromOffset(322, 114)
	gridLayout.CellPadding = UDim2.fromOffset(12, 10)
	gridLayout.SortOrder = Enum.SortOrder.LayoutOrder
	gridLayout.Parent = statusGridHolder

	local compactorPanel = Instance.new("Frame")
	compactorPanel.Name = "CompactorPanel"
	compactorPanel.Size = UDim2.new(1, -24, 1, -72)
	compactorPanel.Position = UDim2.fromOffset(12, 66)
	compactorPanel.BackgroundTransparency = 1
	compactorPanel.Visible = false
	compactorPanel.ZIndex = 13
	compactorPanel.Parent = shopModal

	local compactorGridHolder = Instance.new("Frame")
	compactorGridHolder.Name = "CompactorGridHolder"
	compactorGridHolder.Size = UDim2.new(1, 0, 1, -68)
	compactorGridHolder.Position = UDim2.fromOffset(0, 0)
	compactorGridHolder.BackgroundTransparency = 1
	compactorGridHolder.ClipsDescendants = false
	compactorGridHolder.ZIndex = 13
	compactorGridHolder.Parent = compactorPanel
	addStrokeSafePad(compactorGridHolder)

	do
		local compactorGridLayout = Instance.new("UIGridLayout")
		compactorGridLayout.CellSize = UDim2.fromOffset(330, 114)
		compactorGridLayout.CellPadding = UDim2.fromOffset(12, 10)
		compactorGridLayout.SortOrder = Enum.SortOrder.LayoutOrder
		compactorGridLayout.Parent = compactorGridHolder

		local compactorBanner = Instance.new("Frame")
		compactorBanner.Name = "CompactorInfoBanner"
		compactorBanner.AnchorPoint = Vector2.new(0, 1)
		compactorBanner.Position = UDim2.fromScale(0, 1)
		compactorBanner.Size = UDim2.new(1, 0, 0, 62)
		compactorBanner.ZIndex = 14
		compactorBanner.Parent = compactorPanel
		RetroTheme.StylePanel(compactorBanner, C.Dim, C.Bezel, 0.08)

		local compactorBannerTitle = Instance.new("TextLabel")
		compactorBannerTitle.Position = UDim2.fromOffset(12, 6)
		compactorBannerTitle.Size = UDim2.new(1, -24, 0, 18)
		compactorBannerTitle.BackgroundTransparency = 1
		compactorBannerTitle.Font = RetroTheme.Fonts.Pixel
		compactorBannerTitle.TextSize = 14
		compactorBannerTitle.TextXAlignment = Enum.TextXAlignment.Left
		compactorBannerTitle.TextColor3 = C.Amber
		compactorBannerTitle.Text = "> COMPACTOR // FAST BULK + AUTO-FEED + TWIN CUBES"
		compactorBannerTitle.ZIndex = 15
		compactorBannerTitle.Parent = compactorBanner

		local compactorBannerDesc = Instance.new("TextLabel")
		compactorBannerDesc.Position = UDim2.fromOffset(12, 26)
		compactorBannerDesc.Size = UDim2.new(1, -24, 0, 32)
		compactorBannerDesc.BackgroundTransparency = 1
		compactorBannerDesc.Font = RetroTheme.Fonts.Mono
		compactorBannerDesc.TextSize = 12
		compactorBannerDesc.TextWrapped = true
		compactorBannerDesc.TextXAlignment = Enum.TextXAlignment.Left
		compactorBannerDesc.TextYAlignment = Enum.TextYAlignment.Top
		compactorBannerDesc.TextColor3 = C.Bright
		compactorBannerDesc.Text = "Base feed starts at 5x scrap! Upgrade BULK LOADER Lv.2+ for Auto-Feed when standing at the Compactor."
		compactorBannerDesc.ZIndex = 15
		compactorBannerDesc.Parent = compactorBanner
	end

	local abilityPanel = Instance.new("Frame")
	abilityPanel.Name = "AbilityPanel"
	abilityPanel.Size = UDim2.new(1, -24, 1, -72)
	abilityPanel.Position = UDim2.fromOffset(12, 66)
	abilityPanel.BackgroundTransparency = 1
	abilityPanel.Visible = false
	abilityPanel.ZIndex = 13
	abilityPanel.Parent = shopModal

	local abilityGridHolder = Instance.new("Frame")
	abilityGridHolder.Name = "AbilityGridHolder"
	abilityGridHolder.Size = UDim2.new(1, 0, 1, -70)
	abilityGridHolder.Position = UDim2.fromOffset(0, 0)
	abilityGridHolder.BackgroundTransparency = 1
	abilityGridHolder.ClipsDescendants = false
	abilityGridHolder.ZIndex = 13
	abilityGridHolder.Parent = abilityPanel
	addStrokeSafePad(abilityGridHolder)

	local botBannerTitle: TextLabel
	do
		local abilityGridLayout = Instance.new("UIGridLayout")
		abilityGridLayout.CellSize = UDim2.fromOffset(330, 114)
		abilityGridLayout.CellPadding = UDim2.fromOffset(12, 10)
		abilityGridLayout.SortOrder = Enum.SortOrder.LayoutOrder
		abilityGridLayout.Parent = abilityGridHolder

		local botInfoBanner = Instance.new("Frame")
		botInfoBanner.Name = "BotInfoBanner"
		botInfoBanner.AnchorPoint = Vector2.new(0, 1)
		botInfoBanner.Position = UDim2.fromScale(0, 1)
		botInfoBanner.Size = UDim2.new(1, 0, 0, 64)
		botInfoBanner.ZIndex = 14
		botInfoBanner.Parent = abilityPanel
		RetroTheme.StylePanel(botInfoBanner, C.Dim, C.Bezel, 0.08)

		botBannerTitle = Instance.new("TextLabel")
		botBannerTitle.Position = UDim2.fromOffset(12, 6)
		botBannerTitle.Size = UDim2.new(1, -24, 0, 20)
		botBannerTitle.BackgroundTransparency = 1
		botBannerTitle.Font = RetroTheme.Fonts.Pixel
		botBannerTitle.TextSize = 14
		botBannerTitle.TextXAlignment = Enum.TextXAlignment.Left
		botBannerTitle.TextColor3 = C.Amber
		botBannerTitle.Text = "> SCRAPBOT SQUAD // UP TO 3 BOTS PER PLAYER"
		botBannerTitle.ZIndex = 15
		botBannerTitle.Parent = botInfoBanner

		local botBannerDesc = Instance.new("TextLabel")
		botBannerDesc.Position = UDim2.fromOffset(12, 27)
		botBannerDesc.Size = UDim2.new(1, -24, 0, 34)
		botBannerDesc.BackgroundTransparency = 1
		botBannerDesc.Font = RetroTheme.Fonts.Mono
		botBannerDesc.TextSize = 12
		botBannerDesc.TextWrapped = true
		botBannerDesc.TextXAlignment = Enum.TextXAlignment.Left
		botBannerDesc.TextYAlignment = Enum.TextYAlignment.Top
		botBannerDesc.TextColor3 = C.Bright
		botBannerDesc.Text = "Sweeps scrap (8-80 cargo), mines junk piles, and feeds 5x per drop into the Compactor!"
		botBannerDesc.ZIndex = 15
		botBannerDesc.Parent = botInfoBanner
	end

	-- Tab 3: Fist Gear Holder
	local fistGridHolder = Instance.new("ScrollingFrame")
	fistGridHolder.Name = "FistGridHolder"
	fistGridHolder.Size = UDim2.new(1, -24, 1, -72)
	fistGridHolder.Position = UDim2.fromOffset(12, 66)
	fistGridHolder.BackgroundTransparency = 1
	fistGridHolder.BorderSizePixel = 0
	fistGridHolder.CanvasSize = UDim2.new()
	fistGridHolder.AutomaticCanvasSize = Enum.AutomaticSize.Y
	fistGridHolder.ScrollBarThickness = 5
	fistGridHolder.ScrollBarImageColor3 = C.Amber
	fistGridHolder.Visible = false
	fistGridHolder.ZIndex = 13
	fistGridHolder.Parent = shopModal
	addStrokeSafePad(fistGridHolder, 6)

	local fistLayout = Instance.new("UIGridLayout")
	fistLayout.CellSize = UDim2.fromOffset(322, 174)
	fistLayout.CellPadding = UDim2.fromOffset(12, 12)
	fistLayout.SortOrder = Enum.SortOrder.LayoutOrder
	fistLayout.Parent = fistGridHolder

	-- Tab 4: Scrapdex Holder
	local dexPanel = Instance.new("Frame")
	dexPanel.Name = "ScrapdexPanel"
	dexPanel.Size = UDim2.new(1, -24, 1, -72)
	dexPanel.Position = UDim2.fromOffset(12, 66)
	dexPanel.BackgroundTransparency = 1
	dexPanel.Visible = false
	dexPanel.ZIndex = 13
	dexPanel.Parent = shopModal

	local dexBonusLabel = Instance.new("TextLabel")
	dexBonusLabel.Size = UDim2.new(1, 0, 0, 26)
	dexBonusLabel.BackgroundColor3 = C.Track
	dexBonusLabel.BorderSizePixel = 0
	dexBonusLabel.Font = RetroTheme.Fonts.Pixel
	dexBonusLabel.TextSize = 14
	dexBonusLabel.TextColor3 = C.Cash
	dexBonusLabel.Text = "> SCRAPDEX BONUS: +5% CUBE CASH PER DISCOVERY"
	dexBonusLabel.ZIndex = 14
	dexBonusLabel.Parent = dexPanel

	local dexGridHolder = Instance.new("ScrollingFrame")
	dexGridHolder.Position = UDim2.fromOffset(0, 34)
	dexGridHolder.Size = UDim2.new(1, 0, 1, -34)
	dexGridHolder.BackgroundTransparency = 1
	dexGridHolder.BorderSizePixel = 0
	dexGridHolder.CanvasSize = UDim2.new()
	dexGridHolder.AutomaticCanvasSize = Enum.AutomaticSize.Y
	dexGridHolder.ScrollBarThickness = 5
	dexGridHolder.ScrollBarImageColor3 = C.Amber
	dexGridHolder.ZIndex = 13
	dexGridHolder.Parent = dexPanel
	addStrokeSafePad(dexGridHolder, 6)

	local dexLayout = Instance.new("UIGridLayout")
	dexLayout.CellSize = UDim2.fromOffset(322, 108)
	dexLayout.CellPadding = UDim2.fromOffset(12, 10)
	dexLayout.SortOrder = Enum.SortOrder.LayoutOrder
	dexLayout.Parent = dexGridHolder

	local passesPanel, refreshPasses = buildPassesPanel(shopModal)

	local activeTab: "Status" | "Compactor" | "Ability" | "Fists" | "Scrapdex" | "Passes" = "Status"
	local function setShopTab(tab: "Status" | "Compactor" | "Ability" | "Fists" | "Scrapdex" | "Passes")
		activeTab = tab
		statusGridHolder.Visible = (tab == "Status")
		compactorPanel.Visible = (tab == "Compactor")
		abilityPanel.Visible = (tab == "Ability")
		fistGridHolder.Visible = (tab == "Fists")
		dexPanel.Visible = (tab == "Scrapdex")
		passesPanel.Visible = (tab == "Passes")

		local function styleTab(refs: TabButtonRefs, active: boolean)
			refs.Btn.BackgroundColor3 = if active then C.Amber else C.Track
			refs.Label.TextColor3 = if active then C.Ink else C.Bright
			refs.Icon.ImageColor3 = if active then C.Ink else C.Amber
			refs.Stroke.Color = if active then C.Bright else C.Dim
		end
		styleTab(statusTab, tab == "Status")
		styleTab(compactorTab, tab == "Compactor")
		styleTab(abilityTab, tab == "Ability")
		styleTab(fistTab, tab == "Fists")
		styleTab(dexTab, tab == "Scrapdex")
		styleTab(passesTab, tab == "Passes")
	end
	statusTab.Btn.Activated:Connect(function()
		SfxPlayer.Play("UiClick")
		setShopTab("Status")
	end)
	compactorTab.Btn.Activated:Connect(function()
		SfxPlayer.Play("UiClick")
		setShopTab("Compactor")
	end)
	abilityTab.Btn.Activated:Connect(function()
		SfxPlayer.Play("UiClick")
		setShopTab("Ability")
	end)
	fistTab.Btn.Activated:Connect(function()
		SfxPlayer.Play("UiClick")
		setShopTab("Fists")
	end)
	dexTab.Btn.Activated:Connect(function()
		SfxPlayer.Play("UiClick")
		setShopTab("Scrapdex")
	end)
	passesTab.Btn.Activated:Connect(function()
		SfxPlayer.Play("UiClick")
		setShopTab("Passes")
	end)
	setShopTab("Status")

	type UpgradeCardRefs = {
		Def: UpgradeConfig.UpgradeDef,
		LvlLabel: TextLabel,
		CompareLabel: TextLabel,
		Cells: { Frame },
		BuyBtn: TextButton,
		BuyStroke: UIStroke,
	}
	local upgradeCards: { [UpgradeConfig.UpgradeId]: UpgradeCardRefs } = {}

	local function createUpgradeCard(parentHolder: GuiObject, idx: number, id: UpgradeConfig.UpgradeId)
		local def = UpgradeConfig.DEFS[id]
		local card = Instance.new("Frame")
		card.Name = "Card_" .. id
		card.LayoutOrder = idx
		card.ZIndex = 14
		card.Parent = parentHolder
		RetroTheme.StylePanel(card, C.Dim, C.Bezel, 0.14)

		-- 40x40 pixel icon in card top-left for instant visual recognition
		makePixelIcon(card, UPGRADE_ICON_MAP[id], 40, UDim2.fromOffset(10, 12), 15)

		local title = Instance.new("TextLabel")
		title.Size = UDim2.new(1, -134, 0, 22)
		title.Position = UDim2.fromOffset(58, 6)
		title.BackgroundTransparency = 1
		title.Font = RetroTheme.Fonts.Pixel
		title.TextSize = 15
		title.TextXAlignment = Enum.TextXAlignment.Left
		title.TextColor3 = C.Bright
		title.Text = def.Name
		title.ZIndex = 15
		title.Parent = card

		local lvlLabel = Instance.new("TextLabel")
		lvlLabel.AnchorPoint = Vector2.new(1, 0)
		lvlLabel.Position = UDim2.new(1, -10, 0, 6)
		lvlLabel.Size = UDim2.fromOffset(70, 22)
		lvlLabel.BackgroundTransparency = 1
		lvlLabel.Font = RetroTheme.Fonts.Mono
		lvlLabel.TextSize = 14
		lvlLabel.TextXAlignment = Enum.TextXAlignment.Right
		lvlLabel.TextColor3 = C.Amber
		lvlLabel.Text = string.format("LV 1/%d", def.MaxLevel)
		lvlLabel.ZIndex = 15
		lvlLabel.Parent = card

		local barFrame, cells = RetroTheme.BuildSegmentedBar(
			card,
			def.MaxLevel,
			UDim2.fromOffset(58, 30),
			UDim2.new(1, -68, 0, 10)
		)
		barFrame.ZIndex = 15
		for _, cell in cells do
			cell.ZIndex = 16
		end

		local cmpLabel = Instance.new("TextLabel")
		cmpLabel.Size = UDim2.new(1, -68, 0, 22)
		cmpLabel.Position = UDim2.fromOffset(58, 46)
		cmpLabel.BackgroundTransparency = 1
		cmpLabel.Font = RetroTheme.Fonts.Mono
		cmpLabel.TextSize = 14
		cmpLabel.TextXAlignment = Enum.TextXAlignment.Left
		cmpLabel.TextColor3 = C.Cash
		cmpLabel.Text = ""
		cmpLabel.ZIndex = 15
		cmpLabel.Parent = card

		local buyBtn = Instance.new("TextButton")
		buyBtn.Size = UDim2.new(1, -20, 0, 34)
		buyBtn.Position = UDim2.fromOffset(10, 72)
		buyBtn.BorderSizePixel = 0
		buyBtn.BackgroundColor3 = C.Track
		buyBtn.Font = RetroTheme.Fonts.Mono
		buyBtn.TextSize = 14
		buyBtn.TextColor3 = C.Amber
		buyBtn.Text = "> BUY"
		buyBtn.ZIndex = 15
		buyBtn.Parent = card

		local buyStroke = Instance.new("UIStroke")
		buyStroke.Color = C.Dim
		buyStroke.Thickness = 2
		buyStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		buyStroke.LineJoinMode = Enum.LineJoinMode.Miter
		buyStroke.Parent = buyBtn

		buyBtn.Activated:Connect(function()
			if not UpgradeConfig.IsUnlocked(localPlayer, id) then
				SfxPlayer.Play("BagFull", 0.86, 0.45)
				RetroTheme.PlayGlitchPulse(buyBtn, C.Alert)
				return
			end
			local lvlNow = UpgradeConfig.GetLevel(localPlayer, id)
			local costNow = UpgradeConfig.GetCost(id, lvlNow)
			local cashNow = (localPlayer:GetAttribute("Cash") :: number?) or 0
			if not costNow or cashNow < costNow then
				SfxPlayer.Play("BagFull", 0.86, 0.45)
				RetroTheme.PlayGlitchPulse(buyBtn, C.Alert)
				return
			end
			Network.BuyUpgrade.send({ id = id })
		end)

		upgradeCards[id] = {
			Def = def,
			LvlLabel = lvlLabel,
			CompareLabel = cmpLabel,
			Cells = cells,
			BuyBtn = buyBtn,
			BuyStroke = buyStroke,
		}
	end

	local refreshEquippedClassSkillCard = buildEquippedClassSkillCard(statusGridHolder)
	for idx, id in UpgradeConfig.ORDER do
		createUpgradeCard(statusGridHolder, idx + 1, id)
	end
	for idx, id in UpgradeConfig.COMPACTOR_ORDER do
		createUpgradeCard(compactorGridHolder, idx, id)
	end
	for idx, id in UpgradeConfig.ABILITY_ORDER do
		createUpgradeCard(abilityGridHolder, idx, id)
	end

	type FistCardRefs = {
		Def: ScrapLoopMath.FistDef,
		StatusLbl: TextLabel,
		ActionBtn: TextButton,
		ActionStroke: UIStroke,
	}
	local fistCards: { [ScrapLoopMath.FistId]: FistCardRefs } = {}
	for idx, fid in ScrapLoopMath.FIST_ORDER do
		local def = ScrapLoopMath.FIST_DEFS[fid]
		local card = Instance.new("Frame")
		card.Name = "FistCard_" .. fid
		card.LayoutOrder = idx
		card.ZIndex = 14
		card.Parent = fistGridHolder
		RetroTheme.StylePanel(card, C.Dim, C.Bezel, 0.14)

		local fistBadge = Instance.new("Frame")
		fistBadge.Position = UDim2.fromOffset(10, 10)
		fistBadge.Size = UDim2.fromOffset(36, 36)
		fistBadge.ZIndex = 15
		fistBadge.Parent = card
		RetroTheme.StylePanel(fistBadge, Color3.fromRGB(def.GloveColorRGB[1], def.GloveColorRGB[2], def.GloveColorRGB[3]), C.Track, 0.08)
		local fistIcon = makePixelIcon(fistBadge, RetroTheme.Icons.Power, 26, UDim2.fromScale(0.5, 0.5), 16)
		fistIcon.AnchorPoint = Vector2.new(0.5, 0.5)
		fistIcon.ImageColor3 = Color3.fromRGB(def.GloveColorRGB[1], def.GloveColorRGB[2], def.GloveColorRGB[3])

		local title = Instance.new("TextLabel")
		title.Position = UDim2.fromOffset(54, 8)
		title.Size = UDim2.new(1, -124, 0, 22)
		title.BackgroundTransparency = 1
		title.Font = RetroTheme.Fonts.Pixel
		title.TextSize = 15
		title.TextXAlignment = Enum.TextXAlignment.Left
		title.TextColor3 = C.Bright
		title.Text = def.Name
		title.ZIndex = 15
		title.Parent = card

		local statusLbl = Instance.new("TextLabel")
		statusLbl.AnchorPoint = Vector2.new(1, 0)
		statusLbl.Position = UDim2.new(1, -10, 0, 8)
		statusLbl.Size = UDim2.fromOffset(80, 22)
		statusLbl.BackgroundTransparency = 1
		statusLbl.Font = RetroTheme.Fonts.Mono
		statusLbl.TextSize = 13
		statusLbl.TextXAlignment = Enum.TextXAlignment.Right
		statusLbl.TextColor3 = C.Amber
		statusLbl.Text = def.Tag
		statusLbl.ZIndex = 15
		statusLbl.Parent = card

		local descLbl = Instance.new("TextLabel")
		descLbl.Position = UDim2.fromOffset(50, 34)
		descLbl.Size = UDim2.new(1, -60, 0, 48)
		descLbl.BackgroundTransparency = 1
		descLbl.Font = RetroTheme.Fonts.Mono
		descLbl.TextSize = 13
		descLbl.TextWrapped = true
		descLbl.TextXAlignment = Enum.TextXAlignment.Left
		descLbl.TextYAlignment = Enum.TextYAlignment.Top
		descLbl.TextColor3 = C.Amber
		descLbl.Text = def.Description
		descLbl.ZIndex = 15
		descLbl.Parent = card

		local reqLbl = Instance.new("TextLabel")
		reqLbl.Position = UDim2.fromOffset(10, 90)
		reqLbl.Size = UDim2.new(1, -20, 0, 22)
		reqLbl.BackgroundTransparency = 1
		reqLbl.Font = RetroTheme.Fonts.Mono
		reqLbl.TextSize = 13
		reqLbl.TextXAlignment = Enum.TextXAlignment.Left
		reqLbl.TextColor3 = C.Cash
		reqLbl.Text = if def.Cost > 0 then string.format("REQ: %d CUBES | $%d", def.RequiredCubes, def.Cost) else "STARTER RIG"
		reqLbl.ZIndex = 15
		reqLbl.Parent = card

		local actionBtn = Instance.new("TextButton")
		actionBtn.Position = UDim2.fromOffset(10, 120)
		actionBtn.Size = UDim2.new(1, -20, 0, 40)
		actionBtn.BorderSizePixel = 0
		actionBtn.BackgroundColor3 = C.Track
		actionBtn.Font = RetroTheme.Fonts.Mono
		actionBtn.TextSize = 14
		actionBtn.TextColor3 = C.Amber
		actionBtn.Text = "> EQUIP"
		actionBtn.ZIndex = 15
		actionBtn.Parent = card

		local actionStroke = Instance.new("UIStroke")
		actionStroke.Color = C.Dim
		actionStroke.Thickness = 2
		actionStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		actionStroke.Parent = actionBtn

		actionBtn.Activated:Connect(function()
			Network.BuyFist.send({ id = fid })
		end)

		fistCards[fid] = {
			Def = def,
			StatusLbl = statusLbl,
			ActionBtn = actionBtn,
			ActionStroke = actionStroke,
		}
	end

	-- Cosmetic Fist Skins (unlocked in Lobby Gacha/Shop, visible Ingame)
	type SkinCardRefs = {
		Def: FistSkinConfig.FistSkinDef,
		StatusLbl: TextLabel,
		ActionBtn: TextButton,
		ActionStroke: UIStroke,
	}
	local skinCards: { [FistSkinConfig.FistSkinId]: SkinCardRefs } = {}
	for idx, sid in FistSkinConfig.SKIN_ORDER do
		local def = FistSkinConfig.SKINS[sid]
		local rgb = FistSkinConfig.RARITY_COLORS[def.Rarity] or { 200, 200, 200 }
		local rCol = Color3.fromRGB(rgb[1], rgb[2], rgb[3])

		local card = Instance.new("Frame")
		card.Name = "FistSkinCard_" .. sid
		card.LayoutOrder = 100 + idx
		card.ZIndex = 14
		card.Parent = fistGridHolder
		RetroTheme.StylePanel(card, rCol, C.Bezel, 0.14)

		local skinBadge = Instance.new("Frame")
		skinBadge.Position = UDim2.fromOffset(10, 10)
		skinBadge.Size = UDim2.fromOffset(36, 36)
		skinBadge.ZIndex = 15
		skinBadge.Parent = card
		RetroTheme.StylePanel(skinBadge, rCol, C.Track, 0.08)

		local skinTmpl = FistSkinConfig.FindHead(sid)
		if skinTmpl and skinTmpl:IsA("Model") then
			local vp = Instance.new("ViewportFrame")
			vp.Size = UDim2.fromScale(1, 1)
			vp.BackgroundTransparency = 1
			vp.Ambient = Color3.fromRGB(190, 200, 225)
			vp.LightColor = Color3.fromRGB(255, 244, 220)
			vp.LightDirection = Vector3.new(-1, -1.4, -1)
			vp.ZIndex = 16
			vp.Parent = skinBadge

			local wm = Instance.new("WorldModel")
			wm.Parent = vp

			local cam = Instance.new("Camera")
			cam.FieldOfView = 42
			cam.Parent = vp
			vp.CurrentCamera = cam

			centerAndFrameViewportModel(skinTmpl, wm, cam)
		else
			local sIcon = makePixelIcon(skinBadge, RetroTheme.Icons.Power, 26, UDim2.fromScale(0.5, 0.5), 16)
			sIcon.AnchorPoint = Vector2.new(0.5, 0.5)
			sIcon.ImageColor3 = Color3.fromRGB(def.AccentRGB[1], def.AccentRGB[2], def.AccentRGB[3])
		end

		local title = Instance.new("TextLabel")
		title.Position = UDim2.fromOffset(54, 8)
		title.Size = UDim2.new(1, -144, 0, 22)
		title.BackgroundTransparency = 1
		title.Font = RetroTheme.Fonts.Pixel
		title.TextSize = 15
		title.TextXAlignment = Enum.TextXAlignment.Left
		title.TextColor3 = rCol
		title.Text = def.Name
		title.ZIndex = 15
		title.Parent = card

		local statusLbl = Instance.new("TextLabel")
		statusLbl.AnchorPoint = Vector2.new(1, 0)
		statusLbl.Position = UDim2.new(1, -10, 0, 8)
		statusLbl.Size = UDim2.fromOffset(96, 22)
		statusLbl.BackgroundTransparency = 1
		statusLbl.Font = RetroTheme.Fonts.Mono
		statusLbl.TextSize = 12
		statusLbl.TextXAlignment = Enum.TextXAlignment.Right
		statusLbl.TextColor3 = rCol
		statusLbl.Text = string.upper(def.Rarity) .. " SKIN"
		statusLbl.ZIndex = 15
		statusLbl.Parent = card

		local descLbl = Instance.new("TextLabel")
		descLbl.Position = UDim2.fromOffset(50, 34)
		descLbl.Size = UDim2.new(1, -60, 0, 48)
		descLbl.BackgroundTransparency = 1
		descLbl.Font = RetroTheme.Fonts.Mono
		descLbl.TextSize = 13
		descLbl.TextWrapped = true
		descLbl.TextXAlignment = Enum.TextXAlignment.Left
		descLbl.TextYAlignment = Enum.TextYAlignment.Top
		descLbl.TextColor3 = C.Amber
		descLbl.Text = def.Description
		descLbl.ZIndex = 15
		descLbl.Parent = card

		local reqLbl = Instance.new("TextLabel")
		reqLbl.Position = UDim2.fromOffset(10, 90)
		reqLbl.Size = UDim2.new(1, -20, 0, 22)
		reqLbl.BackgroundTransparency = 1
		reqLbl.Font = RetroTheme.Fonts.Mono
		reqLbl.TextSize = 12
		reqLbl.TextXAlignment = Enum.TextXAlignment.Left
		reqLbl.TextColor3 = C.Cash
		reqLbl.Text = string.format("COSMETIC SKIN [%s]", string.upper(def.Rarity))
		reqLbl.ZIndex = 15
		reqLbl.Parent = card

		local actionBtn = Instance.new("TextButton")
		actionBtn.Position = UDim2.fromOffset(10, 120)
		actionBtn.Size = UDim2.new(1, -20, 0, 40)
		actionBtn.BorderSizePixel = 0
		actionBtn.BackgroundColor3 = C.Track
		actionBtn.Font = RetroTheme.Fonts.Mono
		actionBtn.TextSize = 14
		actionBtn.TextColor3 = C.Amber
		actionBtn.Text = "> EQUIP SKIN"
		actionBtn.ZIndex = 15
		actionBtn.Parent = card

		local actionStroke = Instance.new("UIStroke")
		actionStroke.Color = C.Dim
		actionStroke.Thickness = 2
		actionStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		actionStroke.Parent = actionBtn

		actionBtn.Activated:Connect(function()
			if UpgradeConfig.IsFistSkinOwned(localPlayer, sid) then
				Network.SelectFistSkin.send({ id = sid })
			else
				showToast("Roll or buy this skin in the Lobby Armory!", C.Amber)
			end
		end)

		skinCards[sid] = {
			Def = def,
			StatusLbl = statusLbl,
			ActionBtn = actionBtn,
			ActionStroke = actionStroke,
		}
	end

	type DexCardRefs = {
		EntryKind: "Special" | "Mutation" | "Fusion",
		Id: string,
		TitleName: string,
		FoundInfo: string,
		HintInfo: string,
		Card: Frame,
		TitleLbl: TextLabel,
		InfoLbl: TextLabel,
		BadgeLbl: TextLabel,
	}
	local dexCards: { DexCardRefs } = {}
	local function addDexCard(
		order: number,
		entryKind: "Special" | "Mutation" | "Fusion",
		id: string,
		titleName: string,
		rgb: { number },
		foundInfo: string,
		hintInfo: string
	)
		local card = Instance.new("Frame")
		card.Name = "DexCard_" .. id
		card.LayoutOrder = order
		card.ZIndex = 14
		card.Parent = dexGridHolder
		RetroTheme.StylePanel(card, C.Dim, C.Bezel, 0.14)

		local swatch = Instance.new("Frame")
		swatch.Position = UDim2.fromOffset(10, 12)
		swatch.Size = UDim2.fromOffset(26, 26)
		swatch.BackgroundColor3 = Color3.fromRGB(rgb[1], rgb[2], rgb[3])
		swatch.BorderSizePixel = 0
		swatch.ZIndex = 15
		swatch.Parent = card

		local titleLbl = Instance.new("TextLabel")
		titleLbl.Position = UDim2.fromOffset(44, 10)
		titleLbl.Size = UDim2.new(1, -130, 0, 22)
		titleLbl.BackgroundTransparency = 1
		titleLbl.Font = RetroTheme.Fonts.Pixel
		titleLbl.TextSize = 14
		titleLbl.TextXAlignment = Enum.TextXAlignment.Left
		titleLbl.TextColor3 = C.Bright
		titleLbl.Text = titleName
		titleLbl.ZIndex = 15
		titleLbl.Parent = card

		local badgeLbl = Instance.new("TextLabel")
		badgeLbl.AnchorPoint = Vector2.new(1, 0)
		badgeLbl.Position = UDim2.new(1, -10, 0, 10)
		badgeLbl.Size = UDim2.fromOffset(82, 22)
		badgeLbl.BackgroundTransparency = 1
		badgeLbl.Font = RetroTheme.Fonts.Mono
		badgeLbl.TextSize = 12
		badgeLbl.TextXAlignment = Enum.TextXAlignment.Right
		badgeLbl.TextColor3 = C.Cash
		badgeLbl.Text = "FOUND"
		badgeLbl.ZIndex = 15
		badgeLbl.Parent = card

		local infoLbl = Instance.new("TextLabel")
		infoLbl.Position = UDim2.fromOffset(44, 38)
		infoLbl.Size = UDim2.new(1, -54, 0, 56)
		infoLbl.BackgroundTransparency = 1
		infoLbl.Font = RetroTheme.Fonts.Mono
		infoLbl.TextSize = 12
		infoLbl.TextWrapped = true
		infoLbl.TextXAlignment = Enum.TextXAlignment.Left
		infoLbl.TextYAlignment = Enum.TextYAlignment.Top
		infoLbl.TextColor3 = C.Amber
		infoLbl.Text = ""
		infoLbl.ZIndex = 15
		infoLbl.Parent = card

		table.insert(dexCards, {
			EntryKind = entryKind,
			Id = id,
			TitleName = titleName,
			FoundInfo = foundInfo,
			HintInfo = hintInfo,
			Card = card,
			TitleLbl = titleLbl,
			InfoLbl = infoLbl,
			BadgeLbl = badgeLbl,
		})
	end

	local dexOrder = 0
	for _, kind in ScrapLoopMath.SPECIAL_ORDER do
		dexOrder += 1
		local def = ScrapLoopMath.SPECIAL_DEFS[kind]
		addDexCard(
			dexOrder,
			"Special",
			kind,
			def.DisplayName,
			def.MainColorRGB,
			string.format("CUBE VAL: %dx | +$%d | +%d%% BATT", def.CubeValueUnits, def.InstantCash, def.BatteryRestore),
			"Break deep/heavy piles or boost Rare Luck to discover!"
		)
	end
	for _, mid in ScrapLoopMath.MUTATION_ORDER do
		dexOrder += 1
		local mDef = ScrapLoopMath.MUTATION_DEFS[mid]
		addDexCard(
			dexOrder,
			"Mutation",
			mid,
			mDef.DisplayName .. " MUTATION",
			mDef.ColorRGB,
			string.format("CUBE MULTI: %.2fx | PURE >= 7/10 IN BATCH", mDef.Multiplier),
			"Hunt glowing aura piles in the yard!"
		)
	end
	for _, rec in ScrapLoopMath.FUSION_RECIPES do
		dexOrder += 1
		addDexCard(
			dexOrder,
			"Fusion",
			rec.Id,
			rec.DisplayName .. " FUSION",
			rec.ColorRGB,
			string.format("HYBRID CUBE: %.1fx | %s+%s (%d+%d)", rec.Multiplier, string.upper(rec.MutA), string.upper(rec.MutB), rec.MinEach, rec.MinEach),
			string.format("Mix %d %s + %d %s scrap in Compactor!", rec.MinEach, string.upper(rec.MutA), rec.MinEach, string.upper(rec.MutB))
		)
	end

	local cursorFree = false
	local shopOpen = false
	local audioOpen = false

	-- Retro CRT Audio Config Modal Window (live volume mixer + category balance)
	local AUDIO_POS = UDim2.fromScale(0.5, 0.5)
	local audioModal = Instance.new("Frame")
	audioModal.Name = "AudioConfigModal"
	audioModal.AnchorPoint = Vector2.new(0.5, 0.5)
	audioModal.Position = AUDIO_POS
	audioModal.Size = UDim2.fromOffset(444, 382)
	audioModal.Visible = false
	audioModal.ZIndex = 13
	audioModal.Parent = gui
	RetroTheme.StylePanel(audioModal, C.Amber, C.Bg, 0.04)
	RetroTheme.AddCornerTicks(audioModal, C.Bright, 5)
	RetroTheme.AddScanlines(audioModal, 22, 0.88)

	local audioScale = Instance.new("UIScale")
	audioScale.Parent = audioModal

	local audioHeader = RetroTheme.AddHeaderSlab(audioModal, "> SYS // AUDIO_CONFIG", 26)
	audioHeader.TextSize = 15

	local closeAudioBtn = Instance.new("TextButton")
	closeAudioBtn.Name = "CloseAudioButton"
	closeAudioBtn.AnchorPoint = Vector2.new(1, 0)
	closeAudioBtn.Position = UDim2.fromScale(1, 0)
	closeAudioBtn.Size = UDim2.fromOffset(if isTouch then 48 else 34, 26)
	closeAudioBtn.BackgroundColor3 = C.Ink
	closeAudioBtn.BorderSizePixel = 0
	closeAudioBtn.Font = RetroTheme.Fonts.Mono
	closeAudioBtn.TextSize = 15
	closeAudioBtn.TextColor3 = C.Bright
	closeAudioBtn.Text = "[X]"
	closeAudioBtn.ZIndex = 14
	closeAudioBtn.Parent = audioModal

	local audioRowsSpec = {
		{ Key = "Master", Label = "MASTER", Max = 1.0, Preview = "UiClick" },
		{ Key = "BGM", Label = "BGM (LOFI)", Max = 1.0, Preview = "" },
		{ Key = "Ambience", Label = "DUST / WIND", Max = 1.0, Preview = "" },
		{ Key = "SFX", Label = "SFX (ALL)", Max = 1.0, Preview = "UiClick" },
		{ Key = "PunchHit", Label = "PUNCH HIT", Max = 1.5, Preview = "HitMetal" },
		{ Key = "Break", Label = "BREAK", Max = 1.5, Preview = "BreakMetal" },
		{ Key = "Pickup", Label = "PICKUP", Max = 1.5, Preview = "PickupScrap" },
		{ Key = "Compactor", Label = "COMPACTOR", Max = 1.5, Preview = "CompactorFeed" },
	}

	local audioRowRefreshers: { () -> () } = {}
	for idx, spec in ipairs(audioRowsSpec) do
		local yPos = 38 + (idx - 1) * 37
		local row = Instance.new("Frame")
		row.Name = "AudioRow_" .. spec.Key
		row.Position = UDim2.fromOffset(14, yPos)
		row.Size = UDim2.new(1, -28, 0, 30)
		row.BackgroundColor3 = C.Track
		row.BackgroundTransparency = 0.35
		row.BorderSizePixel = 0
		row.ZIndex = 14
		row.Parent = audioModal

		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.fromOffset(108, 30)
		lbl.Position = UDim2.fromOffset(8, 0)
		lbl.BackgroundTransparency = 1
		lbl.Font = RetroTheme.Fonts.Mono
		lbl.TextSize = 13
		lbl.TextXAlignment = Enum.TextXAlignment.Left
		lbl.TextColor3 = C.Bright
		lbl.Text = spec.Label
		lbl.ZIndex = 15
		lbl.Parent = row

		local minusBtn = Instance.new("TextButton")
		minusBtn.Size = UDim2.fromOffset(26, 22)
		minusBtn.Position = UDim2.fromOffset(120, 4)
		minusBtn.BackgroundColor3 = C.Ink
		minusBtn.BorderSizePixel = 0
		minusBtn.Font = RetroTheme.Fonts.Mono
		minusBtn.TextSize = 14
		minusBtn.TextColor3 = C.Amber
		minusBtn.Text = "-"
		minusBtn.ZIndex = 15
		minusBtn.Parent = row

		local barBtn = Instance.new("TextButton")
		barBtn.Size = UDim2.fromOffset(162, 16)
		barBtn.Position = UDim2.fromOffset(152, 7)
		barBtn.BackgroundColor3 = C.TrackSlotEmpty
		barBtn.BorderSizePixel = 0
		barBtn.Text = ""
		barBtn.AutoButtonColor = false
		barBtn.ZIndex = 15
		barBtn.Parent = row

		local barStroke = Instance.new("UIStroke")
		barStroke.Color = C.Dim
		barStroke.Thickness = 1
		barStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		barStroke.Parent = barBtn

		local barFill = Instance.new("Frame")
		barFill.Size = UDim2.fromScale(0.5, 1)
		barFill.BackgroundColor3 = C.Amber
		barFill.BorderSizePixel = 0
		barFill.ZIndex = 16
		barFill.Parent = barBtn

		local plusBtn = Instance.new("TextButton")
		plusBtn.Size = UDim2.fromOffset(26, 22)
		plusBtn.Position = UDim2.fromOffset(320, 4)
		plusBtn.BackgroundColor3 = C.Ink
		plusBtn.BorderSizePixel = 0
		plusBtn.Font = RetroTheme.Fonts.Mono
		plusBtn.TextSize = 14
		plusBtn.TextColor3 = C.Amber
		plusBtn.Text = "+"
		plusBtn.ZIndex = 15
		plusBtn.Parent = row

		local pctLbl = Instance.new("TextLabel")
		pctLbl.Size = UDim2.fromOffset(58, 30)
		pctLbl.Position = UDim2.fromOffset(352, 0)
		pctLbl.BackgroundTransparency = 1
		pctLbl.Font = RetroTheme.Fonts.Pixel
		pctLbl.TextSize = 14
		pctLbl.TextXAlignment = Enum.TextXAlignment.Right
		pctLbl.TextColor3 = C.Cash
		pctLbl.Text = "100%"
		pctLbl.ZIndex = 15
		pctLbl.Parent = row

		local function refreshRow()
			local v = SfxPlayer.GetAudioGain(spec.Key)
			local ratio = math.clamp(v / spec.Max, 0, 1)
			barFill.Size = UDim2.fromScale(ratio, 1)
			barFill.BackgroundColor3 = if v <= 0.001 then C.Alert else C.Amber
			pctLbl.Text = string.format("%d%%", math.round(v * 100))
			pctLbl.TextColor3 = if v <= 0.001 then C.Alert else C.Cash
		end

		local function applyStep(newVal: number)
			local snapped = math.round(math.clamp(newVal, 0, spec.Max) * 20) / 20
			SfxPlayer.SetAudioGain(spec.Key, snapped)
			if spec.Preview ~= "" then
				SfxPlayer.Play(spec.Preview)
			end
		end

		minusBtn.Activated:Connect(function()
			applyStep(SfxPlayer.GetAudioGain(spec.Key) - 0.1)
		end)
		plusBtn.Activated:Connect(function()
			applyStep(SfxPlayer.GetAudioGain(spec.Key) + 0.1)
		end)
		barBtn.InputBegan:Connect(function(inp: InputObject)
			if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
				local absPos = barBtn.AbsolutePosition.X
				local absSize = math.max(1, barBtn.AbsoluteSize.X)
				local rel = math.clamp((inp.Position.X - absPos) / absSize, 0, 1)
				applyStep(rel * spec.Max)
			end
		end)

		refreshRow()
		table.insert(audioRowRefreshers, refreshRow)
	end

	local resetAudioBtn = Instance.new("TextButton")
	resetAudioBtn.Name = "ResetAudioButton"
	resetAudioBtn.Position = UDim2.fromOffset(14, 340)
	resetAudioBtn.Size = UDim2.fromOffset(144, 28)
	resetAudioBtn.BackgroundColor3 = C.Ink
	resetAudioBtn.BorderSizePixel = 0
	resetAudioBtn.Font = RetroTheme.Fonts.Mono
	resetAudioBtn.TextSize = 13
	resetAudioBtn.TextColor3 = C.Bright
	resetAudioBtn.Text = "[RESET DEFAULT]"
	resetAudioBtn.ZIndex = 14
	resetAudioBtn.Parent = audioModal
	RetroTheme.StylePanel(resetAudioBtn, C.Dim, C.Ink, 0.05)

	local audioHintLbl = Instance.new("TextLabel")
	audioHintLbl.Position = UDim2.fromOffset(168, 340)
	audioHintLbl.Size = UDim2.new(1, -182, 0, 28)
	audioHintLbl.BackgroundTransparency = 1
	audioHintLbl.Font = RetroTheme.Fonts.Mono
	audioHintLbl.TextSize = 12
	audioHintLbl.TextXAlignment = Enum.TextXAlignment.Right
	audioHintLbl.TextColor3 = C.Dim
	audioHintLbl.Text = if isTouch then "TAP BAR TO ADJUST" else "[O] CLOSE | EDIT Config.AUDIO"
	audioHintLbl.ZIndex = 14
	audioHintLbl.Parent = audioModal

	resetAudioBtn.Activated:Connect(function()
		SfxPlayer.ResetAudioConfig()
		SfxPlayer.Play("UiClick")
	end)

	local function refreshMusicToggleBtn()
		local muted = SfxPlayer.IsMusicMuted()
		musicToggleBtn.Text = if muted
			then (if isTouch then "BGM:OFF" else "[M] BGM:OFF")
			else (if isTouch then "BGM:ON" else "[M] BGM:ON")
		musicToggleBtn.TextColor3 = if muted then C.Dim else C.Amber
		shopMusicBtn.Text = if muted then "BGM:OFF" else "BGM:ON"
		shopMusicBtn.TextColor3 = if muted then C.Dim else C.Amber
	end

	local function syncMouseState()
		local modalOpen = shopOpen or audioOpen or summaryOpen
		local free = cursorFree or modalOpen
		localPlayer:SetAttribute("CursorFree", cursorFree)
		localPlayer:SetAttribute("ShopOpen", modalOpen)
		cursorModalBtn.Visible = free
		if free then
			UserInputService.MouseIconEnabled = true
			UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		else
			UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
		end
	end

	returnLobbyBtn.Activated:Connect(function()
		SfxPlayer.Play("UiClick")
		if RunService:IsStudio() then
			returnLobbyBtn.Text = "> STUDIO: PUBLISH TO TELEPORT"
		else
			returnLobbyBtn.Text = "> RETURNING TO LOBBY..."
			Network.RequestReturnToLobby.send(nil)
		end
	end)
	hideSummaryBtn.Activated:Connect(function()
		SfxPlayer.Play("UiClick")
		summaryOpen = false
		summaryCard.Visible = false
		syncMouseState()
	end)

	local function setCursorFree(free: boolean)
		if cursorFree == free then
			return
		end
		cursorFree = free
		syncMouseState()
		SfxPlayer.Play("UiClick", if free then 1.0 else 0.90, 0.65)
		if free then
			RetroTheme.PlayGlitchIn(cursorBadge, UDim2.new(0.5, 0, 0, 82), 0.04, C.Bright)
		else
			cursorBadge.Visible = false
		end
	end

	local function setAudioOpen(open: boolean)
		if audioOpen == open then
			return
		end
		if open and shopOpen then
			shopOpen = false
			shopModal.Visible = false
		end
		audioOpen = open
		if open then
			GrabController.SetMobilePunchHolding(false)
			GrabController.SetMobileActionHolding(false)
		end
		syncMouseState()
		SfxPlayer.Play("UiOpen", if open then 1.0 else 0.88, 0.85)
		if open then
			for _, fn in ipairs(audioRowRefreshers) do
				fn()
			end
			RetroTheme.PlayGlitchIn(audioModal, AUDIO_POS, 0.04, C.Amber)
		else
			audioModal.Visible = false
		end
	end

	local function setShopOpen(open: boolean)
		if shopOpen == open then
			return
		end
		if open and audioOpen then
			audioOpen = false
			audioModal.Visible = false
		end
		shopOpen = open
		if open then
			GrabController.SetMobilePunchHolding(false)
			GrabController.SetMobileActionHolding(false)
		end
		syncMouseState()
		SfxPlayer.Play("UiOpen", if open then 1.0 else 0.88, 0.85)
		if open then
			RetroTheme.PlayGlitchIn(shopModal, SHOP_POS, 0.04, C.Amber)
		else
			shopModal.Visible = false
		end
	end

	localPlayer:SetAttribute("CursorFree", false)
	localPlayer:SetAttribute("ShopOpen", false)

	upgradeDockBtn.Activated:Connect(function()
		setShopOpen(not shopOpen)
	end)
	closeShopBtn.Activated:Connect(function()
		setShopOpen(false)
	end)
	audioToggleBtn.Activated:Connect(function()
		setAudioOpen(not audioOpen)
	end)
	shopAudioBtn.Activated:Connect(function()
		SfxPlayer.Play("UiClick")
		setAudioOpen(not audioOpen)
	end)
	shopMusicBtn.Activated:Connect(function()
		SfxPlayer.ToggleMusic()
		SfxPlayer.Play("UiClick")
		refreshMusicToggleBtn()
	end)
	closeAudioBtn.Activated:Connect(function()
		setAudioOpen(false)
	end)
	localPlayer:GetAttributeChangedSignal("ToggleShopAt"):Connect(function()
		setShopOpen(not shopOpen)
	end)
	localPlayer:GetAttributeChangedSignal("OpenShopAt"):Connect(function()
		setShopOpen(true)
	end)

	task.spawn(function()
		local upgPc = workspace:WaitForChild("UpgradeComputer", 15)
		if upgPc then
			ensureUpgradeComputerScreen()
			local cash = (localPlayer:GetAttribute("Cash") :: number?) or 0
			local cheapest, canBuyAny = UpgradeConfig.GetCheapestAffordableCost(localPlayer)
			refreshUpgradeComputerScreen(cash, cheapest, canBuyAny)
			local prompt = upgPc:FindFirstChild("UpgradeComputerPrompt", true)
			if prompt and prompt:IsA("ProximityPrompt") then
				prompt.Triggered:Connect(function(triggerPlr: Player)
					if triggerPlr == localPlayer then
						setShopOpen(true)
					end
				end)
			end
		end
	end)

	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if input.KeyCode == Enum.KeyCode.LeftShift or input.KeyCode == Enum.KeyCode.RightShift then
			setCursorFree(not cursorFree)
			return
		end
		if input.KeyCode == Enum.KeyCode.Escape then
			if audioOpen then
				setAudioOpen(false)
				return
			end
			if shopOpen then
				setShopOpen(false)
				return
			end
		end
		if gameProcessed then
			return
		end
		if input.KeyCode == Enum.KeyCode.U then
			setShopOpen(not shopOpen)
		elseif input.KeyCode == Enum.KeyCode.O then
			setAudioOpen(not audioOpen)
		elseif input.KeyCode == Enum.KeyCode.M then
			SfxPlayer.ToggleMusic()
			SfxPlayer.Play("UiClick")
			refreshMusicToggleBtn()
		end
	end)

	musicToggleBtn.Activated:Connect(function()
		SfxPlayer.ToggleMusic()
		SfxPlayer.Play("UiClick")
		refreshMusicToggleBtn()
	end)

	-- Mobile Combat Cluster: 1 dark holdable Attack button + 2 Skill/Action buttons around Roblox Jump
	local DARK_BTN_BG = Color3.fromRGB(12, 14, 18)
	local DARK_BTN_RING = Color3.fromRGB(238, 242, 248)

	local function makeRoundTouchButton(name: string, sizePx: number, pos: UDim2, ringColor: Color3): (TextButton, UIStroke, UIScale)
		local btn = Instance.new("TextButton")
		btn.Name = name
		btn.AnchorPoint = Vector2.new(1, 1)
		btn.Position = pos
		btn.Size = UDim2.fromOffset(sizePx, sizePx)
		btn.BackgroundColor3 = DARK_BTN_BG
		btn.BackgroundTransparency = 0.22
		btn.BorderSizePixel = 0
		btn.Text = ""
		btn.AutoButtonColor = false
		btn.ClipsDescendants = true
		btn.Visible = isTouch
		btn.ZIndex = 7
		btn.Parent = gui

		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = btn

		local stroke = Instance.new("UIStroke")
		stroke.Name = "TouchRing"
		stroke.Color = ringColor
		stroke.Transparency = 0.35
		stroke.Thickness = 2.5
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.Parent = btn

		local sc = attachScale(btn, touchBtnScales)
		return btn, stroke, sc
	end

	local mobilePunchBtn, punchBtnStroke, _ = makeRoundTouchButton(
		"MobilePunchButton",
		92,
		UDim2.new(1, -126, 1, -22),
		DARK_BTN_RING
	)

	local punchBtnIcon = makePixelIcon(mobilePunchBtn, RetroTheme.Icons.Power, 40, UDim2.new(0.5, 0, 0.42, 0), 8)
	punchBtnIcon.AnchorPoint = Vector2.new(0.5, 0.5)

	local punchBtnLbl = Instance.new("TextLabel")
	punchBtnLbl.Size = UDim2.new(1, -10, 0, 18)
	punchBtnLbl.AnchorPoint = Vector2.new(0.5, 1)
	punchBtnLbl.Position = UDim2.new(0.5, 0, 1, -12)
	punchBtnLbl.BackgroundTransparency = 1
	punchBtnLbl.Font = RetroTheme.Fonts.Pixel
	punchBtnLbl.TextSize = 13
	punchBtnLbl.TextColor3 = C.Bright
	punchBtnLbl.Text = "ATK"
	punchBtnLbl.ZIndex = 9
	punchBtnLbl.Parent = mobilePunchBtn

	local mobileActionBtn, mobileActionStroke, _ = makeRoundTouchButton(
		"MobileActionButton",
		70,
		UDim2.new(1, -230, 1, -30),
		C.Bright
	)
	mobileActionBtn.Visible = false

	local actionBtnIcon = makePixelIcon(mobileActionBtn, RetroTheme.Icons.Scrap, 28, UDim2.new(0.5, 0, 0.40, 0), 8)
	actionBtnIcon.AnchorPoint = Vector2.new(0.5, 0.5)

	local actionBtnLbl = Instance.new("TextLabel")
	actionBtnLbl.Size = UDim2.new(1, -8, 0, 16)
	actionBtnLbl.AnchorPoint = Vector2.new(0.5, 1)
	actionBtnLbl.Position = UDim2.new(0.5, 0, 1, -9)
	actionBtnLbl.BackgroundTransparency = 1
	actionBtnLbl.Font = RetroTheme.Fonts.Pixel
	actionBtnLbl.TextSize = 12
	actionBtnLbl.TextColor3 = C.Bright
	actionBtnLbl.Text = "GRAB"
	actionBtnLbl.ZIndex = 9
	actionBtnLbl.Parent = mobileActionBtn

	local actionAccentColor = C.Bright
	local function setMobileActionStyle(mainText: string, iconId: string, accent: Color3)
		actionAccentColor = accent
		actionBtnLbl.Text = mainText
		actionBtnLbl.TextColor3 = accent
		actionBtnIcon.Image = iconId
		mobileActionStroke.Color = accent
		mobileActionStroke.Transparency = 0.15
	end

	local function bindHoldButton(btn: GuiButton, onHoldChanged: (boolean) -> ())
		local activeTouchInput: InputObject? = nil
		btn.InputBegan:Connect(function(input: InputObject)
			if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
				if activeTouchInput == nil then
					activeTouchInput = input
					onHoldChanged(true)
				end
			end
		end)
		UserInputService.InputEnded:Connect(function(input: InputObject)
			if activeTouchInput and input == activeTouchInput then
				activeTouchInput = nil
				onHoldChanged(false)
			end
		end)
		UserInputService.WindowFocusReleased:Connect(function()
			if activeTouchInput then
				activeTouchInput = nil
				onHoldChanged(false)
			end
		end)
	end

	bindHoldButton(mobilePunchBtn, function(holding: boolean)
		GrabController.SetMobilePunchHolding(holding)
		mobilePunchBtn.BackgroundColor3 = if holding then Color3.fromRGB(36, 28, 16) else DARK_BTN_BG
		mobilePunchBtn.BackgroundTransparency = if holding then 0.08 else 0.22
		punchBtnLbl.TextColor3 = if holding then C.Amber else C.Bright
		punchBtnStroke.Color = if holding then C.Amber else DARK_BTN_RING
		punchBtnStroke.Transparency = if holding then 0.05 else 0.35
	end)

	bindHoldButton(mobileActionBtn, function(holding: boolean)
		GrabController.SetMobileActionHolding(holding)
		mobileActionBtn.BackgroundColor3 = if holding then actionAccentColor else DARK_BTN_BG
		mobileActionBtn.BackgroundTransparency = if holding then 0.15 else 0.22
		actionBtnLbl.TextColor3 = if holding then C.Ink else actionAccentColor
		mobileActionStroke.Color = if holding then C.Flash else actionAccentColor
	end)

	local mobileSkillBtn, mobileSkillStroke, _ = makeRoundTouchButton(
		"MobileSkillButton",
		78,
		UDim2.new(1, -133, 1, -124),
		C.Cash
	)
	local mobileSkillUI = buildMobileSkillWidget(mobileSkillBtn, mobileSkillStroke)

	mobileSkillBtn.Activated:Connect(function()
		if UpgradeConfig.GetEquippedClass(localPlayer) == "Void" then
			PunchController.TriggerAbility()
		else
			ClassVfxController.TryUseSkill()
		end
	end)

	local function updateResponsiveLayout()
		isTouch = computeIsTouch()
		local cam = workspace.CurrentCamera
		local vp = if cam then cam.ViewportSize else Vector2.new(1280, 720)
		local compact = isTouch or vp.X < 920
		local tlInset = GuiService:GetGuiInset()
		local topSafeY = math.max(52, tlInset.Y + 4)

		local hudScaleVal = if compact
			then math.clamp(math.min(vp.X / 900, vp.Y / 430), 0.72, 0.94)
			else math.clamp(math.min(vp.X / 1180, vp.Y / 640), 0.72, 1.0)
		local touchScaleVal = math.clamp(math.min(vp.X / 880, vp.Y / 430), 0.80, 1.04)
		local availH = math.max(240, vp.Y - topSafeY - 8)
		local shopScaleVal = math.clamp(math.min((vp.X - 24) / 704, availH / 396), 0.52, 1.0)
		SHOP_POS = if compact
			then UDim2.new(0.5, 0, 0, topSafeY + math.floor(availH * 0.5))
			else UDim2.fromScale(0.5, 0.5)
		shopModal.Position = SHOP_POS

		for _, sc in hudScaleObjects do
			sc.Scale = hudScaleVal
		end
		for _, sc in touchBtnScales do
			sc.Scale = touchScaleVal
		end
		shopScale.Scale = shopScaleVal
		summaryScale.Scale = math.clamp(math.min((vp.X - 24) / 560, availH / 428), 0.50, 1.0)

		audioToggleBtn.Visible = not isTouch
		musicToggleBtn.Visible = not isTouch
		upgradeDockBtn.Visible = not isTouch
		audioToggleBtn.Text = "[O] VOL"
		refreshMusicToggleBtn()
		upgBtnTitle.Text = '<font size="30" color="rgb(255,206,56)">[U]</font> UPGRADE'

		if compact then
			-- MatchTerminal compact top-center (kept narrow clear of Roblox topbar icons)
			matchPanel.Position = UDim2.new(0.5, 0, 0, 6)
			matchPanel.Size = UDim2.fromOffset(264, 48)
			matchHeader.Text = "> SCRAP_RUN"
			matchStatusLbl.Position = UDim2.fromOffset(8, 22)
			matchStatusLbl.Size = UDim2.new(1, -16, 0, 14)
			matchStatusLbl.TextSize = 12
			matchBarTrack.Position = UDim2.fromOffset(8, 37)
			matchBarTrack.Size = UDim2.new(1, -16, 0, 7)

			-- Inventory compact top-right (aligned directly above PowerHud's compact 224px PowerTerminal)
			invContainer.AnchorPoint = Vector2.new(1, 0)
			invContainer.Size = UDim2.fromOffset(224, 68)
			invTab.Size = UDim2.fromOffset(224, 18)
			invTabLabel.Size = UDim2.new(1, if isTouch then -30 else -166, 1, 0)
			invPanel.Position = UDim2.fromOffset(0, 18)
			invPanel.Size = UDim2.fromOffset(224, 50)
			slotLayout.Padding = UDim.new(0, 4)
			for _, sl in invSlots do
				sl.Size = UDim2.fromOffset(50, 42)
			end
			for _, ic in invIcons do
				ic.Size = UDim2.fromOffset(20, 20)
				ic.Position = UDim2.new(0.5, 0, 0, 2)
			end
			for _, vl in invValLabels do
				vl.Position = UDim2.new(0, 2, 0, 22)
				vl.Size = UDim2.new(1, -4, 0, 14)
				vl.TextSize = 12
			end
			invPos = UDim2.new(1, -10, 0, topSafeY)

			-- UpgradeDock hidden on mobile (moved to world UpgradeComputer); positioned top-left only on compact desktop
			upgradeDockBtn.AnchorPoint = Vector2.new(0, 0)
			upgradeDockBtn.Size = UDim2.fromOffset(132, 54)
			upgTab.Size = UDim2.new(1, 0, 0, 16)
			upgTabLbl.TextSize = 12
			upgBody.Position = UDim2.fromOffset(0, 16)
			upgBody.Size = UDim2.new(1, 0, 1, -16)
			upgBodyIcon.Size = UDim2.fromOffset(26, 26)
			upgBodyIcon.Position = UDim2.fromOffset(6, 6)
			upgBtnTitle.Position = UDim2.fromOffset(36, 4)
			upgBtnTitle.Size = UDim2.new(1, -40, 0, 16)
			upgBtnTitle.TextSize = 13
			upgBtnSub.Position = UDim2.fromOffset(36, 20)
			upgBtnSub.Size = UDim2.new(1, -40, 0, 14)
			upgBtnSub.TextSize = 12
			upgDockPos = UDim2.fromOffset(10, topSafeY)

			local matchBottomY = math.ceil(6 + 48 * hudScaleVal + 6)
			summaryPos = UDim2.fromScale(0.5, 0.5)
			toastPos = UDim2.new(0.5, 0, 0, matchBottomY)
			targetBasePos = UDim2.new(0.5, 0, 0.5, 18)
		else
			matchPanel.Position = UDim2.new(0.5, 0, 0, 10)
			matchPanel.Size = UDim2.fromOffset(374, 62)
			matchStatusLbl.Position = UDim2.fromOffset(10, 25)
			matchStatusLbl.Size = UDim2.new(1, -20, 0, 18)
			matchStatusLbl.TextSize = 13
			matchBarTrack.Position = UDim2.fromOffset(10, 46)
			matchBarTrack.Size = UDim2.new(1, -20, 0, 9)

			invContainer.AnchorPoint = Vector2.new(1, 1)
			invContainer.Size = UDim2.fromOffset(386, 106)
			invTab.Size = UDim2.fromOffset(386, 22)
			invTabLabel.Size = UDim2.new(1, -166, 1, 0)
			invPanel.Position = UDim2.fromOffset(0, 22)
			invPanel.Size = UDim2.fromOffset(386, 84)
			slotLayout.Padding = UDim.new(0, 8)
			for _, sl in invSlots do
				sl.Size = UDim2.fromOffset(86, 72)
			end
			for _, ic in invIcons do
				ic.Size = UDim2.fromOffset(34, 34)
				ic.Position = UDim2.new(0.5, 0, 0, 3)
			end
			for _, vl in invValLabels do
				vl.Position = UDim2.new(0, 2, 0, 38)
				vl.Size = UDim2.new(1, -4, 0, 20)
				vl.TextSize = 15
			end
			invPos = UDim2.new(1, -20, 1, -18)

			upgradeDockBtn.AnchorPoint = Vector2.new(0, 1)
			upgradeDockBtn.Size = UDim2.fromOffset(204, 96)
			upgTab.Size = UDim2.new(1, 0, 0, 22)
			upgTabLbl.TextSize = 14
			upgBody.Position = UDim2.fromOffset(0, 22)
			upgBody.Size = UDim2.new(1, 0, 1, -22)
			upgBodyIcon.Size = UDim2.fromOffset(44, 44)
			upgBodyIcon.Position = UDim2.fromOffset(12, 14)
			upgBtnTitle.Position = UDim2.fromOffset(64, 8)
			upgBtnTitle.Size = UDim2.new(1, -68, 0, 32)
			upgBtnTitle.TextSize = 16
			upgBtnSub.Position = UDim2.fromOffset(64, 42)
			upgBtnSub.Size = UDim2.new(1, -68, 0, 20)
			upgBtnSub.TextSize = 14
			upgDockPos = UDim2.new(0, 20, 1, -18)

			summaryPos = UDim2.fromScale(0.5, 0.5)
			toastPos = UDim2.new(0.5, 0, 0.145, 0)
			targetBasePos = UDim2.new(0.5, 0, 0.5, 24)
		end

		local function cancelGlitch(obj: GuiObject, alpha: number, strokeCol: Color3?)
			obj:SetAttribute("_GlitchToken", ((obj:GetAttribute("_GlitchToken") :: number?) or 0) + 1)
			obj.BackgroundTransparency = alpha
			if strokeCol then
				local st = obj:FindFirstChild("RetroBorder") :: UIStroke?
				if st then
					st.Color = strokeCol
				end
			end
		end
		cancelGlitch(invContainer, 1, nil)
		cancelGlitch(upgradeDockBtn, 1, nil)

		invContainer.Position = invPos
		upgradeDockBtn.Position = upgDockPos
		summaryCard.Position = summaryPos
		targetFrame.Position = targetBasePos
	end

	local vpConn: RBXScriptConnection? = nil
	local function hookCameraViewport()
		if vpConn then
			vpConn:Disconnect()
			vpConn = nil
		end
		local cam = workspace.CurrentCamera
		if cam then
			vpConn = cam:GetPropertyChangedSignal("ViewportSize"):Connect(updateResponsiveLayout)
		end
		updateResponsiveLayout()
	end
	hookCameraViewport()
	workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(hookCameraViewport)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(updateResponsiveLayout)

	task.spawn(function()
		local t0 = os.clock()
		while os.clock() - t0 < 0.5 do
			local cam = workspace.CurrentCamera
			if cam and cam.ViewportSize.X > 10 then
				break
			end
			task.wait()
		end
		updateResponsiveLayout()
		RetroTheme.PlayGlitchIn(invContainer, invPos, 1, C.Dim)
		RetroTheme.PlayGlitchIn(upgradeDockBtn, upgDockPos, 1, C.Amber)
		task.delay(0.35, updateResponsiveLayout)
	end)

	local prevScrap = 0
	local prevCash = 0
	local function flashLabel(lbl: TextLabel, baseColor: Color3)
		lbl.TextColor3 = C.Flash
		TweenService:Create(
			lbl,
			TweenInfo.new(0.20, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ TextColor3 = baseColor }
		):Play()
	end

	local function refreshUpgradeUI()
		refreshPasses()
		local cash = (localPlayer:GetAttribute("Cash") :: number?) or 0
		shopCashLabel.Text = string.format("$%d", cash)

		local cheapest, canBuyAny = UpgradeConfig.GetCheapestAffordableCost(localPlayer)
		refreshUpgradeComputerScreen(cash, cheapest, canBuyAny)
		local dockStroke = upgBody:FindFirstChild("RetroBorder") :: UIStroke?
		if canBuyAny then
			upgBtnSub.Text = string.format("> READY! $%d+", cheapest or 0)
			upgBtnSub.TextColor3 = C.Cash
			if dockStroke then
				dockStroke.Color = C.Cash
			end
		elseif cheapest then
			upgBtnSub.Text = string.format("> NEXT: $%d", cheapest)
			upgBtnSub.TextColor3 = C.Amber
			if dockStroke then
				dockStroke.Color = C.Amber
			end
		else
			upgBtnSub.Text = "> MAXED!"
			upgBtnSub.TextColor3 = C.Bright
			if dockStroke then
				dockStroke.Color = C.Bright
			end
		end

		for _, id in UpgradeConfig.ALL_ORDER do
			local refs = upgradeCards[id]
			if refs then
				local def = refs.Def
				local unlocked = UpgradeConfig.IsUnlocked(localPlayer, id)
				local lvl = UpgradeConfig.GetLevel(localPlayer, id)
				local cost = UpgradeConfig.GetCost(id, lvl)
				local nowStr = def.ValuesText[lvl] or ""
				local nextStr = def.ValuesText[lvl + 1]

				refs.LvlLabel.Text = if id == "BotUnit"
					then string.format("%d / 3", math.max(0, lvl - 1))
					else string.format("LV %d/%d", lvl, def.MaxLevel)
				RetroTheme.UpdateSegmentedBar(refs.Cells, lvl, if not unlocked then C.Dim elseif cost then C.Amber else C.Cash)

				if not unlocked then
					refs.CompareLabel.Text = "UNLOCK SCRAPBOT UNIT FIRST"
					refs.BuyBtn.Text = "> NEED SCRAPBOT"
					refs.BuyBtn.BackgroundColor3 = C.Track
					refs.BuyBtn.TextColor3 = C.Dim
					refs.BuyStroke.Color = C.Dim
				elseif nextStr and cost then
					refs.CompareLabel.Text = string.format("%s -> %s", nowStr, nextStr)
					local affordable = cash >= cost
					refs.BuyBtn.Text = if id == "BotUnit"
						then string.format("> ADD BOT  $%d", cost)
						else string.format("> BUY  $%d", cost)
					if affordable then
						refs.BuyBtn.BackgroundColor3 = C.Amber
						refs.BuyBtn.TextColor3 = C.Ink
						refs.BuyStroke.Color = C.Bright
					else
						refs.BuyBtn.BackgroundColor3 = C.Track
						refs.BuyBtn.TextColor3 = C.Dim
						refs.BuyStroke.Color = C.Dim
					end
				else
					refs.CompareLabel.Text = if id == "BotUnit" then nowStr .. "  (FULL SQUAD)" else nowStr .. "  (MAX LEVEL)"
					refs.BuyBtn.Text = if id == "BotUnit" then "> MAX SQUAD (3/3)" else "> MAXED OUT"
					refs.BuyBtn.BackgroundColor3 = C.Track
					refs.BuyBtn.TextColor3 = C.Cash
					refs.BuyStroke.Color = C.Cash
				end
			end
		end

		local botStats = UpgradeConfig.GetBotStats(localPlayer)
		local botCargo = (localPlayer:GetAttribute("Bot_Cargo") :: number?) or 0
		if botStats.Owned then
			botBannerTitle.Text = string.format("> SCRAPBOT SQUAD: %d/3 ACTIVE  |  CARGO: %d", botStats.BotCount, botCargo)
			botBannerTitle.TextColor3 = C.Cash
		else
			botBannerTitle.Text = "> SCRAPBOT SQUAD: 0/3 (UP TO 3 BOTS PER PLAYER)"
			botBannerTitle.TextColor3 = C.Amber
		end

		local equippedFist = UpgradeConfig.GetEquippedFist(localPlayer)
		local cubesMade = (localPlayer:GetAttribute("CubesMade") :: number?) or 0
		for _, fid in ScrapLoopMath.FIST_ORDER do
			local fRefs = fistCards[fid]
			if fRefs then
				local def = fRefs.Def
				local owned = UpgradeConfig.IsFistOwned(localPlayer, fid)
				local isEq = (equippedFist == fid)
				if isEq then
					fRefs.StatusLbl.Text = "EQUIPPED"
					fRefs.StatusLbl.TextColor3 = C.Cash
					fRefs.ActionBtn.Text = "> EQUIPPED"
					fRefs.ActionBtn.BackgroundColor3 = C.Track
					fRefs.ActionBtn.TextColor3 = C.Cash
					fRefs.ActionStroke.Color = C.Cash
				elseif owned then
					fRefs.StatusLbl.Text = "OWNED"
					fRefs.StatusLbl.TextColor3 = C.Bright
					fRefs.ActionBtn.Text = "> EQUIP"
					fRefs.ActionBtn.BackgroundColor3 = C.Amber
					fRefs.ActionBtn.TextColor3 = C.Ink
					fRefs.ActionStroke.Color = C.Bright
				else
					local canCubes = cubesMade >= def.RequiredCubes
					local canCash = cash >= def.Cost
					fRefs.StatusLbl.Text = if canCubes then "UNLOCKED" else string.format("%d/%d CUBE", cubesMade, def.RequiredCubes)
					fRefs.StatusLbl.TextColor3 = if canCubes then C.Bright else C.Alert
					fRefs.ActionBtn.Text = if canCubes then string.format("> BUY  $%d", def.Cost) else string.format("> NEED %d CUBES", def.RequiredCubes)
					local ready = canCubes and canCash
					fRefs.ActionBtn.BackgroundColor3 = if ready then C.Amber else C.Track
					fRefs.ActionBtn.TextColor3 = if ready then C.Ink else C.Dim
					fRefs.ActionStroke.Color = if ready then C.Bright else C.Dim
				end
			end
		end

		local equippedFistSkin = UpgradeConfig.GetEquippedFistSkin(localPlayer)
		for _, sid in FistSkinConfig.SKIN_ORDER do
			local sRefs = skinCards[sid]
			if sRefs then
				local owned = UpgradeConfig.IsFistSkinOwned(localPlayer, sid)
				local isEq = (equippedFistSkin == sid)
				if isEq then
					sRefs.StatusLbl.Text = "EQUIPPED"
					sRefs.StatusLbl.TextColor3 = C.Cash
					sRefs.ActionBtn.Text = "> SKIN EQUIPPED"
					sRefs.ActionBtn.BackgroundColor3 = C.Track
					sRefs.ActionBtn.TextColor3 = C.Cash
					sRefs.ActionStroke.Color = C.Cash
				elseif owned then
					sRefs.StatusLbl.Text = "OWNED SKIN"
					sRefs.StatusLbl.TextColor3 = C.Bright
					sRefs.ActionBtn.Text = "> EQUIP SKIN"
					sRefs.ActionBtn.BackgroundColor3 = C.Amber
					sRefs.ActionBtn.TextColor3 = C.Ink
					sRefs.ActionStroke.Color = C.Bright
				else
					sRefs.StatusLbl.Text = "LOCKED"
					sRefs.StatusLbl.TextColor3 = C.Dim
					sRefs.ActionBtn.Text = "> UNLOCK IN LOBBY"
					sRefs.ActionBtn.BackgroundColor3 = C.Track
					sRefs.ActionBtn.TextColor3 = C.Dim
					sRefs.ActionStroke.Color = C.Dim
				end
			end
		end

		local equippedClass = UpgradeConfig.GetEquippedClass(localPlayer)
		refreshEquippedClassSkillCard(equippedClass, cash)

		local eqDef = ScrapLoopMath.CLASS_DEFS[equippedClass] or ScrapLoopMath.CLASS_DEFS.Fighter
		punchBtnLbl.Text = if eqDef.PrimaryMode == "Projectile" then "BOLT" else "ATK"
		mobileSkillUI.Tag = if equippedClass == "Fighter"
			then "RUSH"
			elseif equippedClass == "Blackhole" then "HOLE"
			elseif equippedClass == "Gojo" then "PURPLE"
			elseif equippedClass == "Void" then "VOID"
			else "SKILL"

		local discCount = UpgradeConfig.GetDiscoveredCount(localPlayer)
		local dexMult = ScrapLoopMath.GetScrapdexBonusMultiplier(discCount)
		local mutFoundCount = 0
		for _, dRefs in dexCards do
			local found = if dRefs.EntryKind == "Special"
				then (dRefs.Id == "Standard" or localPlayer:GetAttribute("Dex_" .. dRefs.Id) == true)
				else (localPlayer:GetAttribute("DexMut_" .. dRefs.Id) == true)
			if found and dRefs.EntryKind ~= "Special" then
				mutFoundCount += 1
			end
			if found then
				dRefs.TitleLbl.Text = dRefs.TitleName
				dRefs.TitleLbl.TextColor3 = C.Bright
				dRefs.BadgeLbl.Text = if dRefs.EntryKind == "Fusion" then "FORGED" else "FOUND"
				dRefs.BadgeLbl.TextColor3 = C.Cash
				dRefs.InfoLbl.Text = dRefs.FoundInfo
			else
				dRefs.TitleLbl.Text = if dRefs.EntryKind == "Fusion" then "??? RECIPE" else "??? UNKNOWN"
				dRefs.TitleLbl.TextColor3 = C.Dim
				dRefs.BadgeLbl.Text = "LOCKED"
				dRefs.BadgeLbl.TextColor3 = C.Alert
				dRefs.InfoLbl.Text = dRefs.HintInfo
			end
		end
		dexBonusLabel.Text = string.format(
			"> DROPS: %d/%d (+%d%%) | MUTATIONS & FUSIONS: %d/%d",
			discCount,
			#ScrapLoopMath.SPECIAL_ORDER,
			math.round((dexMult - 1) * 100),
			mutFoundCount,
			#ScrapLoopMath.MUTATION_ORDER + #ScrapLoopMath.FUSION_RECIPES
		)
	end

	local function refreshStats()
		local scrap = (localPlayer:GetAttribute("Scrap") :: number?) or 0
		local cubesInBag = (localPlayer:GetAttribute("Cubes") :: number?) or 0
		local cash = (localPlayer:GetAttribute("Cash") :: number?) or 0
		local stats = UpgradeConfig.GetPlayerStats(localPlayer)

		scrapValueLbl.Text = string.format("%d/%d", scrap, stats.MaxScrap)
		local scrapCol = if scrap >= stats.MaxScrap then C.Alert else C.Bright
		if scrap > prevScrap then
			flashLabel(scrapValueLbl, scrapCol)
		else
			scrapValueLbl.TextColor3 = scrapCol
		end
		prevScrap = scrap
		scrapMiniFill.Size = UDim2.fromScale(math.clamp(scrap / math.max(1, stats.MaxScrap), 0, 1), 1)
		scrapMiniFill.BackgroundColor3 = scrapCol

		cubeValueLbl.Text = string.format("%d/%d", cubesInBag, stats.MaxCubes)
		cubeMiniFill.Size = UDim2.fromScale(math.clamp(cubesInBag / math.max(1, stats.MaxCubes), 0, 1), 1)

		local compStr = if compactorState == "Compacting"
			then "CRUSH"
			else string.format("%d/%d", compactorStored, compactorCapacity)
		compValueLbl.Text = compStr
		local compRatio = if compactorState == "Compacting"
			then 1
			else math.clamp(compactorStored / math.max(1, compactorCapacity), 0, 1)
		compMiniFill.Size = UDim2.fromScale(compRatio, 1)
		compMiniFill.BackgroundColor3 = if compactorState == "Compacting" then C.Bright else C.Amber

		cashValueLbl.Text = string.format("$%d", cash)
		if cash > prevCash then
			flashLabel(cashValueLbl, C.Cash)
			RetroTheme.PlayGlitchPulse(invPanel, C.Dim)
		end
		prevCash = cash
		refreshUpgradeUI()
	end

	localPlayer:GetAttributeChangedSignal("Scrap"):Connect(refreshStats)
	localPlayer:GetAttributeChangedSignal("Cubes"):Connect(refreshStats)
	localPlayer:GetAttributeChangedSignal("Cash"):Connect(refreshStats)
	for _, id in UpgradeConfig.ALL_ORDER do
		localPlayer:GetAttributeChangedSignal(UpgradeConfig.AttrName(id)):Connect(refreshStats)
	end
	localPlayer:GetAttributeChangedSignal("EquippedFist"):Connect(refreshUpgradeUI)
	localPlayer:GetAttributeChangedSignal("EquippedFistSkin"):Connect(refreshUpgradeUI)
	for _, sid in FistSkinConfig.SKIN_ORDER do
		localPlayer:GetAttributeChangedSignal("Skin_" .. sid):Connect(refreshUpgradeUI)
	end
	localPlayer:GetAttributeChangedSignal("EquippedClass"):Connect(refreshUpgradeUI)
	for _, cid in ScrapLoopMath.CLASS_ORDER do
		localPlayer:GetAttributeChangedSignal("ClassSkill_" .. cid):Connect(refreshStats)
	end
	localPlayer:GetAttributeChangedSignal("CubesMade"):Connect(refreshUpgradeUI)
	for _, kind in ScrapLoopMath.SPECIAL_ORDER do
		localPlayer:GetAttributeChangedSignal("Dex_" .. kind):Connect(refreshUpgradeUI)
	end
	for _, mid in ScrapLoopMath.MUTATION_ORDER do
		localPlayer:GetAttributeChangedSignal("DexMut_" .. mid):Connect(refreshUpgradeUI)
	end
	for _, rec in ScrapLoopMath.FUSION_RECIPES do
		localPlayer:GetAttributeChangedSignal("DexMut_" .. rec.Id):Connect(refreshUpgradeUI)
	end
	localPlayer:GetAttributeChangedSignal("Bot_Cargo"):Connect(refreshUpgradeUI)
	for _, passKey in GamePassConfig.PASS_ORDER do
		localPlayer:GetAttributeChangedSignal(GamePassConfig.AttrName(passKey)):Connect(refreshUpgradeUI)
	end
	refreshStats()

	local toastLabel = Instance.new("TextLabel")
	toastLabel.Name = "TerminalToast"
	toastLabel.AnchorPoint = Vector2.new(0.5, 0)
	toastLabel.Position = UDim2.new(0.5, 0, 0.12, 0)
	toastLabel.Size = UDim2.fromOffset(390, 40)
	toastLabel.BackgroundColor3 = C.Bg
	toastLabel.BorderSizePixel = 0
	toastLabel.BackgroundTransparency = 1
	toastLabel.TextTransparency = 1
	toastLabel.Font = RetroTheme.Fonts.Mono
	toastLabel.TextSize = 16
	toastLabel.TextColor3 = C.Ink
	toastLabel.Text = ""
	toastLabel.ZIndex = 8
	toastLabel.Parent = gui
	attachScale(toastLabel, hudScaleObjects)

	local toastStroke = Instance.new("UIStroke")
	toastStroke.Color = C.Bright
	toastStroke.Thickness = 2
	toastStroke.Transparency = 1
	toastStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	toastStroke.Parent = toastLabel

	local toastToken = 0
	local function showToast(msg: string, accentBg: Color3)
		toastToken += 1
		local myToken = toastToken
		toastLabel.Text = "> " .. string.upper(msg)
		toastLabel.BackgroundColor3 = accentBg
		toastLabel.TextTransparency = 0
		toastStroke.Transparency = 0
		RetroTheme.PlayGlitchIn(toastLabel, toastPos, 0.06, C.Bright)

		task.delay(1.45, function()
			if toastToken ~= myToken then
				return
			end
			TweenService:Create(toastLabel, TweenInfo.new(0.3), {
				BackgroundTransparency = 1,
				TextTransparency = 1,
			}):Play()
			TweenService:Create(toastStroke, TweenInfo.new(0.3), {
				Transparency = 1,
			}):Play()
		end)
	end

	local prevNotifiedScrap = (localPlayer:GetAttribute("Scrap") :: number?) or 0
	localPlayer:GetAttributeChangedSignal("Scrap"):Connect(function()
		local scrapNow = (localPlayer:GetAttribute("Scrap") :: number?) or 0
		local maxScrapNow = UpgradeConfig.GetPlayerStats(localPlayer).MaxScrap
		if scrapNow >= maxScrapNow and prevNotifiedScrap < maxScrapNow then
			showToast("SCRAP BAG FULL! FEED COMPACTOR!", C.Bright)
		end
		prevNotifiedScrap = scrapNow
	end)

	Network.UpgradePurchased.listen(function(data)
		local id = data.id
		local newLevel = data.level
		SfxPlayer.Play("UpgradeBuy")
		if shopModal.Visible then
			RetroTheme.PlayGlitchPulse(shopModal, C.Amber)
		end
		local def = if typeof(id) == "string" then UpgradeConfig.DEFS[id :: UpgradeConfig.UpgradeId] else nil
		if def and typeof(newLevel) == "number" then
			showToast(string.format("%s UPGRADED -> LV.%d!", def.Name, newLevel), C.Cash)
		end
		refreshStats()
	end)

	Network.ClassUpdated.listen(function(data)
		local classId = data.id
		local action = data.action
		SfxPlayer.Play("UpgradeBuy", 1.08, 0.95)
		if shopModal.Visible then
			RetroTheme.PlayGlitchPulse(shopModal, C.Cash)
		end
		local def = if typeof(classId) == "string" then ScrapLoopMath.CLASS_DEFS[classId :: ScrapLoopMath.ClassId] else nil
		if def then
			local verb = if action == "Purchased" then "UNLOCKED & EQUIPPED" else "EQUIPPED"
			showToast(string.format("CLASS %s %s!", def.Name, verb), C.Cash)
		end
		refreshStats()
	end)

	Network.ClassSkillUpdated.listen(function(data)
		local classId = data.id
		local newLevel = data.level
		SfxPlayer.Play("UpgradeBuy", 1.12, 0.95)
		if shopModal.Visible then
			RetroTheme.PlayGlitchPulse(shopModal, C.Cash)
		end
		local def = if typeof(classId) == "string" then ScrapLoopMath.CLASS_DEFS[classId :: ScrapLoopMath.ClassId] else nil
		if def and typeof(newLevel) == "number" then
			showToast(string.format("%s SKILL -> LV.%d!", def.SkillName, newLevel), C.Cash)
		end
		refreshStats()
	end)

	Network.FistUpdated.listen(function(data)
		local fistId = data.id
		local action = data.action
		SfxPlayer.Play("UpgradeBuy", 1.05, 0.95)
		if shopModal.Visible then
			RetroTheme.PlayGlitchPulse(shopModal, C.Cash)
		end
		local def = if typeof(fistId) == "string" then ScrapLoopMath.FIST_DEFS[fistId :: ScrapLoopMath.FistId] else nil
		if def then
			local verb = if action == "Purchased" then "UNLOCKED & EQUIPPED" else "EQUIPPED"
			showToast(string.format("%s %s!", def.Name, verb), C.Cash)
		end
		refreshStats()
	end)

	Network.FistSkinUpdated.listen(function(data)
		local skinId = data.id
		SfxPlayer.Play("UpgradeBuy", 1.15, 0.9)
		if shopModal.Visible then
			RetroTheme.PlayGlitchPulse(shopModal, C.Cash)
		end
		local def = if typeof(skinId) == "string" then FistSkinConfig.SKINS[skinId :: FistSkinConfig.FistSkinId] else nil
		if def then
			showToast(string.format("SKIN EQUIPPED: %s!", def.Name), C.Cash)
		end
		refreshUpgradeUI()
	end)

	localPlayer:GetAttributeChangedSignal("BagFullWarnAt"):Connect(function()
		local warnMsg = localPlayer:GetAttribute("BagFullWarn")
		if typeof(warnMsg) == "string" and #warnMsg > 0 then
			showToast(warnMsg, C.Alert)
			flashLabel(scrapValueLbl, C.Alert)
		end
	end)

	Network.CubeSold.listen(function(data)
		local amount = data.amount
		local customText = data.label
		local label = if typeof(customText) == "string" then customText else "PLACED!"
		showToast(string.format("%s +$%s", label, tostring(amount)), C.Cash)
	end)

	local compactorAudioEpoch = 0
	local progressHumSound: Sound? = nil
	local crushLoopSound: Sound? = nil

	local function getCompactorAnchor(): Instance?
		local compactor = workspace:FindFirstChild("Compactor")
		if not compactor then
			return nil
		end
		return compactor:FindFirstChild("HopperZone") or compactor:FindFirstChild("StatusScreen") or compactor
	end

	local function ensureCompactorLoops()
		local anchor = getCompactorAnchor()
		if not anchor then
			return
		end
		if not progressHumSound or not progressHumSound.Parent then
			progressHumSound = SfxPlayer.CreateSpatialLoop("CompactorProgressHum", anchor, 14, 75)
		end
		if not crushLoopSound or not crushLoopSound.Parent then
			crushLoopSound = SfxPlayer.CreateSpatialLoop("CompactorCrushLoop", anchor, 14, 75)
		end
	end

	local function updateCompactorProgressAudio(nextStored: number, capacity: number, nextState: string)
		ensureCompactorLoops()
		local ratio = math.clamp(nextStored / math.max(1, capacity), 0, 1)
		local compGain = SfxPlayer.GetCategoryGain("Compactor")

		if progressHumSound then
			local def = SfxPlayer.GetDef("CompactorProgressHum")
			local baseVol = (if def then def.Volume else 0.28) * compGain
			local minP = if def then def.PitchMin else 0.78
			local maxP = if def then def.PitchMax else 1.24

			if nextState == "Idle" and nextStored > 0 then
				if not progressHumSound.IsPlaying then
					progressHumSound.Volume = 0.02
					progressHumSound.PlaybackSpeed = minP
					progressHumSound:Play()
				end
				local targetVol = baseVol * (0.55 + ratio * 0.55)
				local targetPitch = minP + (maxP - minP) * ratio
				TweenService:Create(
					progressHumSound,
					TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
					{ Volume = targetVol, PlaybackSpeed = targetPitch }
				):Play()
			else
				if progressHumSound.IsPlaying then
					local hum = progressHumSound
					local fadeOut = TweenService:Create(
						hum,
						TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
						{ Volume = 0 }
					)
					fadeOut:Play()
					fadeOut.Completed:Once(function()
						if compactorState ~= "Idle" or compactorStored <= 0 then
							hum:Stop()
						end
					end)
				end
			end
		end

		if crushLoopSound then
			local def = SfxPlayer.GetDef("CompactorCrushLoop")
			local baseVol = (if def then def.Volume else 0.36) * compGain
			local minP = if def then def.PitchMin else 0.88
			local maxP = if def then def.PitchMax else 1.32

			if nextState == "Compacting" then
				if not crushLoopSound.IsPlaying then
					crushLoopSound.Volume = baseVol * 0.75
					crushLoopSound.PlaybackSpeed = minP
					crushLoopSound:Play()
					local dur = math.clamp(UpgradeConfig.GetPlayerStats(localPlayer).CompactDuration, 0.45, 2.2)
					TweenService:Create(
						crushLoopSound,
						TweenInfo.new(dur, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut),
						{ PlaybackSpeed = maxP, Volume = baseVol }
					):Play()
				else
					crushLoopSound.Volume = baseVol
				end
			else
				if crushLoopSound.IsPlaying then
					crushLoopSound:Stop()
					crushLoopSound.Volume = 0
				end
			end
		end
	end

	SfxPlayer.OnAudioConfigChanged(function()
		for _, fn in ipairs(audioRowRefreshers) do
			fn()
		end
		refreshMusicToggleBtn()
		updateCompactorProgressAudio(compactorStored, compactorCapacity, compactorState)
	end)

	Network.CompactorUpdated.listen(function(data)
		local stored = data.stored
		local cap = data.capacity
		local state = data.state
		local nextStored = if typeof(stored) == "number" then stored else compactorStored
		local nextState = if typeof(state) == "string" then state else compactorState

		compactorStored = nextStored
		if typeof(cap) == "number" then
			compactorCapacity = cap
		end
		compactorState = nextState
		refreshStats()

		if nextStored > prevCompactorStored and nextState ~= "Compacting" then
			local ratio = math.clamp(nextStored / math.max(1, compactorCapacity), 0, 1)
			SfxPlayer.Play("CompactorFeed", 0.85 + ratio * 0.45, 1.0)
		end

		if nextState == "Compacting" then
			if prevCompactorState ~= "Compacting" then
				compactorAudioEpoch += 1
				local myEpoch = compactorAudioEpoch
				if prevCompactorStored > 0 then
					SfxPlayer.Play("CompactorFeed", 1.30, 1.05)
				end
				SfxPlayer.Play("CompactorFull", 1.0, 1.0)
				task.delay(0.32, function()
					if compactorAudioEpoch ~= myEpoch then
						return
					end
					SfxPlayer.Play("CompactorSlam", 0.92, 0.95)
					spawnCompactorSteamBurst()
				end)
			end
			showToast("COMPACTING TRASH CUBE...", C.Amber)
		elseif nextState == "Idle" then
			if prevCompactorState == "Compacting" then
				compactorAudioEpoch += 1
				SfxPlayer.Play("CubeEject", 0.98, 1.0)
			end
			if nextStored == 0 then
				local comp = workspace:FindFirstChild("Compactor")
				local forgedLabel = if comp then comp:GetAttribute("LastForgedCubeLabel") else nil
				local forgedAt = if comp then comp:GetAttribute("LastForgedCubeAt") else nil
				local made = (localPlayer:GetAttribute("CubesMade") :: number?) or 0
				if typeof(forgedLabel) == "string" and typeof(forgedAt) == "number" and (os.clock() - forgedAt) < 2.5 then
					showToast(string.format("FORGED %s! [E] TO COLLECT", forgedLabel), C.Cash)
				elseif made > 0 then
					showToast(
						if isTouch then "CUBE READY! TAP TO COLLECT" else "CUBE READY! [E] TO COLLECT",
						C.Bright
					)
				end
			end
		end

		updateCompactorProgressAudio(nextStored, compactorCapacity, nextState)

		prevCompactorStored = nextStored
		prevCompactorState = nextState
	end)

	Network.GridUpdated.listen(function(data)
		local placed = data.placed
		local layer = data.layer
		if typeof(placed) == "number" then
			gridPlaced = placed
		end
		if typeof(layer) == "number" then
			gridLayer = layer
		end
		refreshStats()
	end)

	local function formatClock(sec: number): string
		local s = math.max(0, math.floor(sec))
		local m = math.floor(s / 60)
		local r = s % 60
		return string.format("%02d:%02d", m, r)
	end

	local function refreshMatchHUD()
		local phase = (ReplicatedStorage:GetAttribute("MatchState") :: string?) or "Waiting"
		local timeLeft = (ReplicatedStorage:GetAttribute("MatchTimeLeft") :: number?) or 0
		local rem = (ReplicatedStorage:GetAttribute("TrashRemaining") :: number?) or 0
		local tot = (ReplicatedStorage:GetAttribute("TrashTotal") :: number?) or 0
		local roundNum = (ReplicatedStorage:GetAttribute("CurrentRound") :: number?) or 1
		local quotaCubes = (ReplicatedStorage:GetAttribute("RoundQuotaCubes") :: number?) or 3
		local roundStacked = (ReplicatedStorage:GetAttribute("RoundCubesStacked") :: number?) or 0
		local quotaMet = ReplicatedStorage:GetAttribute("QuotaMet") == true

		matchTimerLbl.Text = formatClock(timeLeft)

		local borderStroke = matchPanel:FindFirstChild("RetroBorder") :: UIStroke?
		if phase == "Active" then
			summaryOpen = false
			summaryCard.Visible = false
			syncMouseState()
			local cleared = math.max(0, tot - rem)
			local pct = if tot > 0 then math.floor((cleared / tot) * 100) else 0
			local urgent = timeLeft <= 20
			matchHeader.Text = if quotaMet then "> SCRAP_RUN // QUOTA MET!" else "> SCRAP_RUN // CLEAR THE YARD"
			matchTimerLbl.TextColor3 = if urgent then C.Alert else C.Ink
			matchStatusLbl.Text = if isTouch
				then string.format("JUNK: %d/%d | CUBE: %d | %d%%", rem, tot, roundStacked, pct)
				else string.format("JUNK: %d/%d LEFT | CUBES: %d | CLEAR: %d%%", rem, tot, roundStacked, pct)
			matchStatusLbl.TextColor3 = if quotaMet then C.Cash elseif rem <= Config.MATCH_AUTO_HIGHLIGHT_REMAINING then C.Cash else C.Bright
			local fillRatio = if tot > 0 then math.clamp(rem / tot, 0, 1) else 0
			matchBarFill.Size = UDim2.fromScale(fillRatio, 1)
			matchBarFill.BackgroundColor3 = if urgent then C.Alert elseif quotaMet then C.Cash else C.Amber
			if borderStroke then
				borderStroke.Color = if urgent then C.Alert elseif quotaMet then C.Cash else C.Amber
			end
		elseif phase == "Spawning" then
			summaryOpen = false
			summaryCard.Visible = false
			syncMouseState()
			matchHeader.Text = "> SCRAP_RUN // DROPPING JUNK"
			matchTimerLbl.TextColor3 = C.Ink
			matchStatusLbl.Text = "> DROPPING TALL TRASH MOUNTAINS..."
			matchStatusLbl.TextColor3 = C.Bright
			matchBarFill.Size = UDim2.fromScale(1, 1)
			matchBarFill.BackgroundColor3 = C.Bright
			if borderStroke then
				borderStroke.Color = C.Bright
			end
		elseif phase == "Cleared" then
			matchHeader.Text = "> SCRAP_RUN // YARD CLEARED!"
			matchTimerLbl.TextColor3 = C.Ink
			matchStatusLbl.Text = string.format("CLEARED 100%%! | CUBES: %d | TOWER: L%d", roundStacked, gridLayer)
			matchStatusLbl.TextColor3 = C.Cash
			matchBarFill.Size = UDim2.fromScale(1, 1)
			matchBarFill.BackgroundColor3 = C.Cash
			if borderStroke then
				borderStroke.Color = C.Cash
			end
		elseif phase == "TimeUp" then
			local cleared = math.max(0, tot - rem)
			local pct = if tot > 0 then math.floor((cleared / tot) * 100) else 0
			matchHeader.Text = if quotaMet then "> SCRAP_RUN // COMPLETE" else "> SCRAP_RUN // TIME UP"
			matchTimerLbl.TextColor3 = if quotaMet then C.Cash else C.Alert
			matchStatusLbl.Text = string.format("CLEAR: %d%% | CUBES: %d | TOWER: L%d", pct, roundStacked, gridLayer)
			matchStatusLbl.TextColor3 = if quotaMet then C.Cash else C.Alert
			matchBarFill.Size = UDim2.fromScale(if quotaMet then 1 else 0, 1)
			matchBarFill.BackgroundColor3 = if quotaMet then C.Cash else C.Alert
			if borderStroke then
				borderStroke.Color = if quotaMet then C.Cash else C.Alert
			end
		else
			summaryOpen = false
			summaryCard.Visible = false
			syncMouseState()
			matchHeader.Text = "> SCRAP_RUN // STANDBY"
			matchTimerLbl.TextColor3 = C.Ink
			matchStatusLbl.Text = "> WAITING FOR SCRAPPERS..."
			matchStatusLbl.TextColor3 = C.Amber
			matchBarFill.Size = UDim2.fromScale(0, 1)
			matchBarFill.BackgroundColor3 = C.Dim
		end
	end

	for _, attrName in {
		"MatchState",
		"MatchTimeLeft",
		"MatchTimeTotal",
		"TrashRemaining",
		"TrashTotal",
		"CurrentRound",
		"RoundQuotaCubes",
		"RoundCubesStacked",
		"QuotaMet",
	} do
		ReplicatedStorage:GetAttributeChangedSignal(attrName):Connect(refreshMatchHUD)
	end
	refreshMatchHUD()

	Network.GridUpdated.listen(function()
		refreshMatchHUD()
	end)

	Network.MatchUpdated.listen(function(data)
		local kind = data.kind
		local payload = data.data
		local data = if typeof(payload) == "table" then (payload :: { [string]: any }) else {}
		if kind == "Spawning" then
			summaryOpen = false
			summaryCard.Visible = false
			syncMouseState()
			RetroTheme.PlayGlitchPulse(matchPanel, C.Bright)
			SfxPlayer.Play("CompactorSlam", 0.88, 0.72)
			showToast(string.format("DROPPING %d TALL JUNK PIECES!", tonumber(data.TotalPieces) or 0), C.Bright)
		elseif kind == "MatchStart" then
			summaryOpen = false
			summaryCard.Visible = false
			syncMouseState()
			RetroTheme.PlayGlitchPulse(matchPanel, C.Amber)
			showToast("SMASH ALL PILES & STACK CUBES HIGH!", C.Amber)
		elseif kind == "Cleared" or kind == "TimeUp" then
			local isClear = (kind == "Cleared")
			local quotaMet = data.QuotaMet == true
			local roundCubes = tonumber(data.RoundCubes) or 0
			local mvpName = tostring(data.MvpName or "NONE")
			local mvpBreaks = tonumber(data.MvpBreaks) or 0
			local lobbyGain = math.floor(tonumber(data.LobbyScrapGain) or 0)
			local isWin = isClear or quotaMet

			RetroTheme.PlayGlitchPulse(matchPanel, if isWin then C.Cash else C.Alert)
			SfxPlayer.Play(if isWin then "UpgradeBuy" else "BagFull", if isWin then 1.05 else 0.85, 0.92)

			local bonuses = if typeof(data.Bonuses) == "table" then (data.Bonuses :: { [string]: number }) else {}
			local myBonus = bonuses[tostring(localPlayer.UserId)] or 0
			local pct = math.floor((tonumber(data.ClearedRatio) or (if isClear then 1 else 0)) * 100)
			local layers = tonumber(data.StackedLayers) or gridLayer
			returnToLobbyAt = tonumber(data.ReturnAt) or (workspace:GetServerTimeNow() + (Config.RETURN_TO_LOBBY_DELAY or 15))

			summaryHeader.Text = if isClear
				then "> RUN COMPLETE // YARD CLEARED!"
				elseif quotaMet then "> RUN COMPLETE // QUOTA MET!"
				else "> RUN ENDED // TIME UP"
			summaryStatsLbl.Text = string.format(
				"YARD: %d%% CLEARED  |  MVP: %s (%d BREAKS)",
				pct,
				mvpName,
				mvpBreaks
			)
			local myScrapMult = (if GamePassConfig.IsOwned(localPlayer, "DoubleCash") then 1.5 else 1.0)
				* (if GamePassConfig.IsOwned(localPlayer, "VipScrapper") then 1.25 else 1.0)
			local myScrapGain = math.max(0, math.round(lobbyGain * myScrapMult))

			summaryCashPillLbl.Text = string.format("+$%d\nCASH", myBonus)
			summaryScrapPillLbl.Text = string.format("+%d\nLOBBY SCRAP", myScrapGain)
			summaryCubePillLbl.Text = string.format("%d CUBES\nTOWER L%d", roundCubes, layers)

			local rawPlayers = if typeof(data.Players) == "table" then (data.Players :: { { [string]: any } }) else {}
			if #rawPlayers == 0 then
				rawPlayers = {
					{
						UserId = localPlayer.UserId,
						DisplayName = localPlayer.DisplayName,
						Breaks = mvpBreaks,
						Cubes = roundCubes,
						BonusCash = myBonus,
						IsMvp = true,
					},
				}
			end
			buildLeaderboardRows(rawPlayers)

			if shopOpen then
				shopOpen = false
				shopModal.Visible = false
			end
			if audioOpen then
				audioOpen = false
				audioModal.Visible = false
			end
			summaryOpen = true
			syncMouseState()
			RetroTheme.PlayGlitchIn(summaryCard, summaryPos, 0.06, if isWin then C.Cash else C.Alert)
			showToast(
				if isWin
					then string.format("RUN COMPLETE! +$%d & +%d LOBBY SCRAP!", myBonus, myScrapGain)
					else string.format("TIME UP! +$%d & +%d LOBBY SCRAP!", myBonus, myScrapGain),
				if isWin then C.Cash else C.Alert
			)
		end
		refreshMatchHUD()
	end)

	local hudState = {
		cursorAccum = 0,
		cursorVisible = true,
		lastPromptKey = "",
		lastPromptTarget = nil :: Instance?,
	}

	local function showTargetPrompt(key: string, targetInst: Instance?, strokeCol: Color3)
		if hudState.lastPromptKey ~= key or hudState.lastPromptTarget ~= targetInst then
			hudState.lastPromptKey = key
			hudState.lastPromptTarget = targetInst
			RetroTheme.PlayGlitchIn(targetFrame, targetBasePos, 0.14, strokeCol)
		else
			targetFrame.Visible = true
		end
	end

	RunService.RenderStepped:Connect(function(dt: number)
		hudState.cursorAccum += dt
		if hudState.cursorAccum >= 0.48 then
			hudState.cursorAccum = 0
			hudState.cursorVisible = not hudState.cursorVisible
			local prefix = if isTouch then "/ INV: " else "/ INVENTORY: "
			invTabLabel.Text = prefix .. (if hudState.cursorVisible then "_" else " ")
		end

		if hitMarkerTimer > 0 then
			hitMarkerTimer = math.max(0, hitMarkerTimer - dt)
			local alpha = math.clamp(hitMarkerTimer / 0.13, 0, 1)
			local spread = 20 + (1 - alpha) * 12
			hitMarker.Size = UDim2.fromOffset(spread, spread)
			hitMarker.Visible = true
			for _, tk in hitTicks do
				tk.BackgroundTransparency = 1 - alpha
			end
		elseif hitMarker.Visible then
			hitMarker.Visible = false
		end

		local anyModalOpen = shopOpen or audioOpen or summaryOpen
		if summaryCard.Visible and returnToLobbyAt > 0 then
			local remSec = math.max(0, math.ceil(returnToLobbyAt - workspace:GetServerTimeNow()))
			if RunService:IsStudio() then
				returnLobbyBtn.Text = if remSec > 0
					then string.format("> RETURN TO LOBBY (%ds STUDIO)", remSec)
					else "> STUDIO: PUBLISH TO TELEPORT"
			else
				returnLobbyBtn.Text = if remSec > 0
					then string.format("> RETURN TO LOBBY (%ds)", remSec)
					else "> RETURNING TO LOBBY..."
			end
		end
		mobilePunchBtn.Visible = isTouch and not anyModalOpen
		mobileSkillBtn.Visible = isTouch and not anyModalOpen
		skillHudPill.Visible = not isTouch
		local showTouchAction = isTouch and not anyModalOpen

		local pStats = UpgradeConfig.GetPlayerStats(localPlayer)
		local cDef = ScrapLoopMath.CLASS_DEFS[pStats.EquippedClass] or ScrapLoopMath.CLASS_DEFS.Fighter
		local isVoid = pStats.EquippedClass == "Void"
		local readyAt = if isVoid
			then ((localPlayer:GetAttribute("AbilityReadyAt") :: number?) or 0)
			else ((localPlayer:GetAttribute("ClassSkillReadyAt") :: number?) or 0)
		local cdLeft = math.max(0, readyAt - workspace:GetServerTimeNow())
		local totalCd = if isVoid
			then ((localPlayer:GetAttribute("AbilityCooldown") :: number?) or Config.VOID_COOLDOWN)
			else ScrapLoopMath.GetClassSkillSpec(pStats.EquippedClass, pStats.ClassSkillLevel, pStats.PunchDamage).Cooldown
		local accentCol = Color3.fromRGB(cDef.AccentColorRGB[1], cDef.AccentColorRGB[2], cDef.AccentColorRGB[3])
		local nowSec = workspace:GetServerTimeNow()
		skillPillGojo.Visible = (pStats.EquippedClass == "Gojo")
		skillPillIcon.Visible = (pStats.EquippedClass ~= "Gojo")
		if pStats.EquippedClass ~= "Gojo" then
			skillPillIcon.Image = CLASS_ICON_MAP[pStats.EquippedClass] or RetroTheme.Icons.Power
		end
		if pStats.EquippedClass == "Barrier" then
			-- Barrier: [F] REPULSE cooldown + [R] field state
			local repLeft = math.max(0, ((localPlayer:GetAttribute("BarrierRepulseReadyAt") :: number?) or 0) - nowSec)
			local fieldTxt = if localPlayer:GetAttribute("BarrierField") == true then "ON" else "OFF"
			local chargeAt = (localPlayer:GetAttribute("BarrierChargeStartAt") :: number?) or 0
			local repTxt = if chargeAt > 0
				then string.format("CHARGE %d%%", math.floor(100 * ScrapLoopMath.BarrierRepulseCharge(nowSec - chargeAt, Config.BARRIER_REPULSE_CHARGE_TIME)))
				elseif repLeft <= 0.05 then "READY (HOLD)"
				else string.format("%.1fs", repLeft)
			skillHudLbl.Text = string.format("> [F] REPULSE %s  |  [R] NULL FIELD %s", repTxt, fieldTxt)
			skillHudLbl.TextColor3 = if repLeft <= 0.05 then C.Bright else C.Amber
			skillPillStroke.Color = accentCol
			skillCdFill.Size = UDim2.fromScale(math.clamp(1 - repLeft / Config.BARRIER_REPULSE_COOLDOWN, 0, 1), 1)
			skillCdFill.BackgroundColor3 = if repLeft <= 0.05 then C.Cash else accentCol
			refreshMobileSkillWidget(mobileSkillUI, pStats.EquippedClass, accentCol, repLeft, Config.BARRIER_REPULSE_COOLDOWN, nowSec)
		elseif cdLeft <= 0.05 then
			skillHudLbl.Text = string.format("> [F] %s // %s [LV %d READY]", cDef.Name, cDef.SkillName, pStats.ClassSkillLevel)
			skillHudLbl.TextColor3 = C.Bright
			skillHudPill.BackgroundColor3 = C.Bg
			skillPillStroke.Color = accentCol
			skillCdFill.Size = UDim2.fromScale(1, 1)
			skillCdFill.BackgroundColor3 = C.Cash
			refreshMobileSkillWidget(mobileSkillUI, pStats.EquippedClass, accentCol, 0, totalCd, nowSec)
		else
			local ratio = math.clamp(1 - cdLeft / math.max(0.1, totalCd), 0, 1)
			skillHudLbl.Text = string.format("> [F] %s // %s [%.1fs]", cDef.Name, cDef.SkillName, cdLeft)
			skillHudLbl.TextColor3 = C.Amber
			skillHudPill.BackgroundColor3 = C.Bg
			skillPillStroke.Color = C.Dim
			skillCdFill.Size = UDim2.fromScale(ratio, 1)
			skillCdFill.BackgroundColor3 = accentCol
			refreshMobileSkillWidget(mobileSkillUI, pStats.EquippedClass, accentCol, cdLeft, totalCd, nowSec)
		end

		local ctx = GrabController.GetLookContext()

		if ctx.Kind == "Scrap" then
			local mut = if ctx.Target then (ctx.Target:GetAttribute("Mutation") :: string?) else nil
			local mDef = if mut and mut ~= "None" then ScrapLoopMath.MUTATION_DEFS[mut :: ScrapLoopMath.MutationId] else nil
			local promptCol = if mDef then Color3.fromRGB(mDef.ColorRGB[1], mDef.ColorRGB[2], mDef.ColorRGB[3]) else C.Bright
			crosshair.Size = UDim2.fromOffset(10, 10)
			crosshair.BackgroundColor3 = promptCol

			hpTrack.Visible = false
			targetFrame.Size = UDim2.fromOffset(if mDef then 320 else 276, 32)
			targetLabel.TextColor3 = promptCol
			targetLabel.Text = if mDef
				then string.format("> [%s] %s", mDef.DisplayName, if isTouch then "กดค้างเพื่อเก็บ" else "[E ค้าง] ดูดเก็บ")
				elseif isTouch then "> กดปุ่มค้างเพื่อเก็บ Scrap"
				else "> [E ค้าง] ดูดเก็บ Scrap รอบตัว"
			showTargetPrompt("Scrap", ctx.Target, promptCol)

			mobileActionBtn.Visible = showTouchAction
			setMobileActionStyle("SCRAP", RetroTheme.Icons.Scrap, promptCol)
			return
		end

		if ctx.Kind == "TrashCube" then
			local cMut = if ctx.Target then (ctx.Target:GetAttribute("CubeMutDisplay") :: string?) else nil
			local cMult = if ctx.Target then (ctx.Target:GetAttribute("CubeMutMult") :: number?) else nil
			local hasMut = typeof(cMut) == "string" and cMut ~= "NORMAL" and cMut ~= "None"
			crosshair.Size = UDim2.fromOffset(10, 10)
			crosshair.BackgroundColor3 = if hasMut then C.Cash else C.Cube

			hpTrack.Visible = false
			targetFrame.Size = UDim2.fromOffset(if hasMut then 346 else 290, 32)
			targetLabel.TextColor3 = if hasMut then C.Cash else C.Cube
			targetLabel.Text = if hasMut
				then string.format("> %s [%s x%.1f]", if isTouch then "เก็บ" else "[E] เก็บ", cMut, cMult or 1.0)
				elseif isTouch then "> เก็บก้อนขยะเข้ากระเป๋า"
				else "> [E] เก็บก้อนขยะเข้ากระเป๋า"
			showTargetPrompt("TrashCube", ctx.Target, if hasMut then C.Cash else C.Cube)

			mobileActionBtn.Visible = showTouchAction
			setMobileActionStyle("CUBE", RetroTheme.Icons.Cube, if hasMut then C.Cash else C.Cube)
			return
		end

		if ctx.Kind == "GridStation" then
			crosshair.Size = UDim2.fromOffset(10, 10)
			crosshair.BackgroundColor3 = C.Cash

			hpTrack.Visible = false
			targetFrame.Size = UDim2.fromOffset(336, 32)
			targetLabel.TextColor3 = C.Cash
			targetLabel.Text = if isTouch
				then string.format("> ขาย & ต่อก้อน (L%d | %d)", gridLayer, gridPlaced)
				else string.format("> [E] ขาย & ต่อก้อน (L%d | %d)", gridLayer, gridPlaced)
			showTargetPrompt("GridStation", ctx.Target, C.Cash)

			mobileActionBtn.Visible = showTouchAction
			setMobileActionStyle("SELL", RetroTheme.Icons.Cash, C.Cash)
			return
		end

		if ctx.Kind == "CompactorFar" then
			crosshair.Size = UDim2.fromOffset(8, 8)
			crosshair.BackgroundColor3 = C.Amber

			hpTrack.Visible = false
			targetFrame.Size = UDim2.fromOffset(336, 32)
			targetLabel.TextColor3 = C.Amber
			targetLabel.Text = "> เดินไปด้านหน้าเครื่องบีบเพื่อใส่ขยะ!"
			showTargetPrompt("CompactorFar", ctx.Target, C.Amber)
			mobileActionBtn.Visible = false
			return
		end

		if ctx.Kind == "Compactor" then
			local compBusy = compactorState == "Compacting" or compactorStored >= compactorCapacity
			crosshair.Size = UDim2.fromOffset(10, 10)
			crosshair.BackgroundColor3 = if compBusy then C.Alert else C.Bright

			hpTrack.Visible = false
			targetFrame.Size = UDim2.fromOffset(if compBusy then 320 else 296, 32)
			targetLabel.TextColor3 = if compBusy then C.Alert else C.Bright
			targetLabel.Text = if compBusy
				then "> [BUSY] กำลังบีบขยะ... รอสักครู่!"
				elseif isTouch then string.format("> กดค้างเพื่อใส่ขยะ (%d/%d)", compactorStored, compactorCapacity)
				else string.format("> [E] ใส่ขยะ (%d/%d)", compactorStored, compactorCapacity)
			showTargetPrompt("Compactor", ctx.Target, if compBusy then C.Alert else C.Amber)

			mobileActionBtn.Visible = showTouchAction
			if compBusy then
				setMobileActionStyle("WAIT", RetroTheme.Icons.Compactor, C.Alert)
			else
				setMobileActionStyle("FEED", RetroTheme.Icons.Compactor, C.Amber)
			end
			return
		end

		if ctx.Kind == "UpgradeComputer" then
			crosshair.Size = UDim2.fromOffset(10, 10)
			crosshair.BackgroundColor3 = C.Cash

			hpTrack.Visible = false
			targetFrame.Size = UDim2.fromOffset(304, 32)
			targetLabel.TextColor3 = C.Cash
			targetLabel.Text = if isTouch
				then "> เปิดคอม Upgrade & Audio"
				else "> [E] เปิดคอม Upgrade & Audio"
			showTargetPrompt("UpgradeComputer", ctx.Target, C.Cash)

			mobileActionBtn.Visible = showTouchAction
			setMobileActionStyle("PC", RetroTheme.Icons.Compactor, C.Cash)
			return
		end

		if ctx.Kind == "ContractBoard" then
			crosshair.Size = UDim2.fromOffset(10, 10)
			crosshair.BackgroundColor3 = C.Amber

			hpTrack.Visible = false
			targetFrame.Size = UDim2.fromOffset(296, 32)
			targetLabel.TextColor3 = C.Amber
			targetLabel.Text = if isTouch
				then "> ดูบอร์ด Contracts ภารกิจ"
				else "> [E] ดูบอร์ด Contracts"
			showTargetPrompt("ContractBoard", ctx.Target, C.Amber)

			mobileActionBtn.Visible = showTouchAction
			setMobileActionStyle("QUEST", RetroTheme.Icons.Cube, C.Amber)
			return
		end

		if ctx.Kind == "PowerDock" then
			crosshair.Size = UDim2.fromOffset(10, 10)
			crosshair.BackgroundColor3 = C.Cash

			hpTrack.Visible = false
			targetFrame.Size = UDim2.fromOffset(296, 32)
			targetLabel.TextColor3 = C.Cash
			targetLabel.Text = if isTouch
				then "> เปิดร้านอัปเกรด (SHOP)"
				else "> [E] เปิดร้านอัปเกรด (POWER DOCK)"
			showTargetPrompt("PowerDock", ctx.Target, C.Cash)

			mobileActionBtn.Visible = showTouchAction
			setMobileActionStyle("SHOP", RetroTheme.Icons.Power, C.Cash)
			return
		end

		local nearbyScrapReady = false
		if showTouchAction then
			local scrapCount = (localPlayer:GetAttribute("Scrap") :: number?) or 0
			local maxScrap = UpgradeConfig.GetPlayerStats(localPlayer).MaxScrap
			if scrapCount < maxScrap and GrabController.HasNearbyScrap() then
				nearbyScrapReady = true
			end
		end

		if nearbyScrapReady then
			mobileActionBtn.Visible = true
			setMobileActionStyle("GRAB", RetroTheme.Icons.Scrap, C.Bright)
		else
			mobileActionBtn.Visible = false
		end

		local hoveredTrash = PunchController.GetHoveredTrash()
		if hoveredTrash then
			local hp = (hoveredTrash:GetAttribute("HP") :: number?) or 0
			local maxHp = (hoveredTrash:GetAttribute("MaxHP") :: number?) or 1
			local displayName = (hoveredTrash:GetAttribute("DisplayName") :: string?) or hoveredTrash.Name
			local mut = hoveredTrash:GetAttribute("Mutation")
			local mDef = if typeof(mut) == "string" and mut ~= "None"
				then ScrapLoopMath.MUTATION_DEFS[mut :: ScrapLoopMath.MutationId]
				else nil
			local promptCol = if mDef then Color3.fromRGB(mDef.ColorRGB[1], mDef.ColorRGB[2], mDef.ColorRGB[3]) else C.Amber

			crosshair.Size = UDim2.fromOffset(10, 10)
			crosshair.BackgroundColor3 = if mDef then promptCol else C.Bright

			hpTrack.Visible = true
			targetFrame.Size = UDim2.fromOffset(if mDef then 320 else 276, 48)
			targetLabel.TextColor3 = if mDef then promptCol else C.Bright
			targetLabel.Text = if mDef
				then string.format("[%s x%.2f] %s [%d/%d]", mDef.DisplayName, mDef.Multiplier, string.upper(displayName), hp, maxHp)
				else string.format("%s [%d/%d]", string.upper(displayName), hp, maxHp)
			hpFill.Size = UDim2.fromScale(math.clamp(hp / math.max(maxHp, 1), 0, 1), 1)
			showTargetPrompt("Trash", hoveredTrash, promptCol)
			return
		end

		hudState.lastPromptKey = ""
		hudState.lastPromptTarget = nil
		crosshair.Size = UDim2.fromOffset(6, 6)
		crosshair.BackgroundColor3 = C.Amber
		targetFrame.Visible = false
	end)
end

return HUDController
