--!strict

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Janitor = require(ReplicatedStorage:WaitForChild("Packages"):WaitForChild("janitor"))
local Shared = ReplicatedStorage:WaitForChild("Shared")
local LobbyConfig = require(Shared:WaitForChild("LobbyConfig"))
local FistSkinConfig = require(Shared:WaitForChild("FistSkinConfig"))
local Network = require(Shared:WaitForChild("Network"))
local ToyTheme = require(Shared:WaitForChild("ToyTheme"))
local FistArmoryController = require(script.Parent:WaitForChild("FistArmoryController"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local C = ToyTheme.Colors

-- Warm Lo-Fi Lobby BGM matching Ingame vibe
task.spawn(function()
	local musicGroup = SoundService:FindFirstChild("ScrapItMusicGroup") :: SoundGroup?
	if not musicGroup then
		musicGroup = Instance.new("SoundGroup")
		musicGroup.Name = "ScrapItMusicGroup"
		musicGroup.Volume = 1
		musicGroup.Parent = SoundService

		local eq = Instance.new("EqualizerSoundEffect")
		eq.Name = "WarmMusicEQ"
		eq.HighGain = -8.0
		eq.MidGain = 1.5
		eq.LowGain = 2.8
		eq.Parent = musicGroup

		local chorus = Instance.new("ChorusSoundEffect")
		chorus.Name = "LofiTapeWow"
		chorus.Depth = 0.09
		chorus.Mix = 0.14
		chorus.Rate = 0.35
		chorus.Parent = musicGroup
	end

	local bgm = Instance.new("Sound")
	bgm.Name = "LobbyLofiBGM"
	bgm.SoundId = "rbxassetid://126807821538768"
	bgm.PlaybackSpeed = 0.98
	bgm.Volume = 0
	bgm.Looped = true
	bgm.SoundGroup = musicGroup
	bgm.Parent = SoundService

	pcall(function()
		ContentProvider:PreloadAsync({ bgm })
	end)
	if bgm.TimeLength > 10 then
		bgm.TimePosition = math.random() * (bgm.TimeLength * 0.6)
	end
	bgm:Play()
	TweenService:Create(bgm, TweenInfo.new(2.0, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), { Volume = 0.14 }):Play()

	-- Subtle dusty junkyard wind ambience matching Ingame AtmosphereController
	local wind = Instance.new("Sound")
	wind.Name = "LobbyDustWind"
	wind.SoundId = "rbxassetid://9120697823"
	wind.Volume = 0.06
	wind.Looped = true
	wind.Parent = SoundService
	wind:Play()
end)

local gui = Instance.new("ScreenGui")
gui.Name = "LobbyHUD"
gui.DisplayOrder = 10
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = playerGui
local hudCleanup = Janitor.new()
gui.Destroying:Once(function()
	hudCleanup:Destroy()
end)

local lobbyHudScales: { UIScale } = {}
local lobbyModalScales: { UIScale } = {}
local function attachLobbyScale(obj: GuiObject, list: { UIScale }): UIScale
	local sc = Instance.new("UIScale")
	sc.Parent = obj
	table.insert(list, sc)
	return sc
end

-- 1. Top-Center DISPATCH / SOLO DROP terminal card
local playCard = Instance.new("Frame")
playCard.Name = "PlayCard"
playCard.AnchorPoint = Vector2.new(0.5, 0)
playCard.Position = UDim2.new(0.5, 0, 0, 12)
playCard.Size = UDim2.fromOffset(374, 62)
playCard.Parent = gui
attachLobbyScale(playCard, lobbyHudScales)
ToyTheme.StylePanel(playCard, C.Gold, C.Bg, 0.12)
ToyTheme.AddScanlines(playCard, 6)
ToyTheme.AddCornerTicks(playCard, C.Gold, 4)

local playBtn = Instance.new("TextButton")
playBtn.Name = "PlaySoloButton"
playBtn.Position = UDim2.fromOffset(10, 10)
playBtn.Size = UDim2.fromOffset(158, 42)
playBtn.Text = ""
playBtn.ZIndex = 4
playBtn.Parent = playCard
ToyTheme.StylePanel(playBtn, C.Cream, C.Mint, 0)

local playBtnIcon = ToyTheme.MakeIcon(playBtn, ToyTheme.Icons.Turbo, 24, UDim2.new(0, 8, 0.5, 0), 5, C.Ink)
playBtnIcon.AnchorPoint = Vector2.new(0, 0.5)

local playBtnLbl = Instance.new("TextLabel")
playBtnLbl.Position = UDim2.fromOffset(36, 0)
playBtnLbl.Size = UDim2.new(1, -40, 1, 0)
playBtnLbl.BackgroundTransparency = 1
playBtnLbl.Font = ToyTheme.Fonts.Pixel
playBtnLbl.TextSize = 14
playBtnLbl.TextXAlignment = Enum.TextXAlignment.Left
playBtnLbl.TextColor3 = C.Ink
playBtnLbl.Text = "SOLO DROP"
playBtnLbl.ZIndex = 5
playBtnLbl.Parent = playBtn

local queueStatusLbl = Instance.new("TextLabel")
queueStatusLbl.Position = UDim2.fromOffset(176, 8)
queueStatusLbl.Size = UDim2.new(1, -184, 1, -16)
queueStatusLbl.BackgroundTransparency = 1
queueStatusLbl.Font = ToyTheme.Fonts.Mono
queueStatusLbl.TextSize = 12
queueStatusLbl.TextWrapped = true
queueStatusLbl.TextXAlignment = Enum.TextXAlignment.Left
queueStatusLbl.TextColor3 = C.Cream
queueStatusLbl.Text = "PRESS [E] AT BAY 01-04\nOR CLICK SOLO DROP"
queueStatusLbl.ZIndex = 4
queueStatusLbl.Parent = playCard

-- 2. Top-Right Stats Card (Operator Terminal with item/class/skin icons)
local statsCard = Instance.new("Frame")
statsCard.Name = "StatsCard"
statsCard.AnchorPoint = Vector2.new(1, 0)
statsCard.Position = UDim2.new(1, -18, 0, 64)
statsCard.Size = UDim2.fromOffset(274, 114)
statsCard.Parent = gui
attachLobbyScale(statsCard, lobbyHudScales)
ToyTheme.StylePanel(statsCard, C.Border, C.Bg, 0.12)
ToyTheme.AddScanlines(statsCard, 8)
ToyTheme.AddCornerTicks(statsCard, C.Gold, 4)
ToyTheme.AddHeaderSlab(statsCard, "> SYS // OPERATOR_LOG", 22)

ToyTheme.MakeIcon(statsCard, ToyTheme.Icons.Scrap, 22, UDim2.fromOffset(10, 28), 5)

local scrapLbl = Instance.new("TextLabel")
scrapLbl.Position = UDim2.fromOffset(38, 27)
scrapLbl.Size = UDim2.new(1, -48, 0, 24)
scrapLbl.BackgroundTransparency = 1
scrapLbl.Font = ToyTheme.Fonts.Pixel
scrapLbl.TextSize = 17
scrapLbl.TextXAlignment = Enum.TextXAlignment.Left
scrapLbl.TextColor3 = C.Gold
scrapLbl.Text = "SCRAP: 50"
scrapLbl.ZIndex = 4
scrapLbl.Parent = statsCard

local classStatsIcon = ToyTheme.MakeIcon(statsCard, LobbyConfig.CLASSES.Fighter.PortraitImage, 22, UDim2.fromOffset(10, 55), 5)

local classBadgeLbl = Instance.new("TextLabel")
classBadgeLbl.Position = UDim2.fromOffset(38, 55)
classBadgeLbl.Size = UDim2.new(1, -48, 0, 22)
classBadgeLbl.BackgroundTransparency = 1
classBadgeLbl.Font = ToyTheme.Fonts.Mono
classBadgeLbl.TextSize = 13
classBadgeLbl.TextXAlignment = Enum.TextXAlignment.Left
classBadgeLbl.TextColor3 = C.Cyan
classBadgeLbl.Text = "CLASS: FIGHTER [LV.1]"
classBadgeLbl.ZIndex = 4
classBadgeLbl.Parent = statsCard

local skinStatsIcon = ToyTheme.MakeIcon(statsCard, ToyTheme.Icons.Power, 20, UDim2.fromOffset(11, 82), 5, C.Mint)

local skinBadgeLbl = Instance.new("TextLabel")
skinBadgeLbl.Position = UDim2.fromOffset(38, 81)
skinBadgeLbl.Size = UDim2.new(1, -48, 0, 22)
skinBadgeLbl.BackgroundTransparency = 1
skinBadgeLbl.Font = ToyTheme.Fonts.Mono
skinBadgeLbl.TextSize = 12
skinBadgeLbl.TextXAlignment = Enum.TextXAlignment.Left
skinBadgeLbl.TextColor3 = C.Mint
skinBadgeLbl.Text = "SKIN: CRIMSON JABBER"
skinBadgeLbl.ZIndex = 4
skinBadgeLbl.Parent = statsCard

-- 3. Left-Edge Vertical Icon Dock (Class / Skins / Shop)
local sideDock = Instance.new("Frame")
sideDock.Name = "SideMenuDock"
sideDock.AnchorPoint = Vector2.new(0, 0.5)
sideDock.Position = UDim2.new(0, 14, 0.5, 24)
sideDock.Size = UDim2.fromOffset(76, 242)
sideDock.BackgroundTransparency = 1
sideDock.ZIndex = 10
sideDock.Parent = gui
attachLobbyScale(sideDock, lobbyHudScales)

local sideDockLayout = Instance.new("UIListLayout")
sideDockLayout.FillDirection = Enum.FillDirection.Vertical
sideDockLayout.Padding = UDim.new(0, 10)
sideDockLayout.SortOrder = Enum.SortOrder.LayoutOrder
sideDockLayout.Parent = sideDock

local function makeSideTile(name: string, order: number, bgCol: Color3, borderCol: Color3, iconId: string, labelText: string, keyTag: string): TextButton
	local btn = Instance.new("TextButton")
	btn.Name = name
	btn.LayoutOrder = order
	btn.Size = UDim2.fromOffset(74, 74)
	btn.Text = ""
	btn.ZIndex = 11
	btn.Parent = sideDock
	ToyTheme.StylePanel(btn, borderCol, bgCol, 0.04)
	ToyTheme.AddScanlines(btn, 6)
	ToyTheme.AddCornerTicks(btn, borderCol, 3)

	local icon = Instance.new("ImageLabel")
	icon.Name = "TileIcon"
	icon.AnchorPoint = Vector2.new(0.5, 0)
	icon.Position = UDim2.new(0.5, 0, 0, 7)
	icon.Size = UDim2.fromOffset(42, 42)
	icon.BackgroundTransparency = 1
	icon.Image = iconId
	icon.ResampleMode = Enum.ResamplerMode.Pixelated
	icon.ScaleType = Enum.ScaleType.Fit
	icon.ZIndex = 13
	icon.Parent = btn

	local keyLbl = Instance.new("TextLabel")
	keyLbl.Position = UDim2.fromOffset(4, 2)
	keyLbl.Size = UDim2.fromOffset(22, 14)
	keyLbl.BackgroundTransparency = 1
	keyLbl.Font = ToyTheme.Fonts.Mono
	keyLbl.TextSize = 10
	keyLbl.TextXAlignment = Enum.TextXAlignment.Left
	keyLbl.TextColor3 = C.Cream
	keyLbl.Text = keyTag
	keyLbl.ZIndex = 14
	keyLbl.Parent = btn

	local nameLbl = Instance.new("TextLabel")
	nameLbl.AnchorPoint = Vector2.new(0.5, 1)
	nameLbl.Position = UDim2.new(0.5, 0, 1, -3)
	nameLbl.Size = UDim2.new(1, -6, 0, 18)
	nameLbl.BackgroundTransparency = 1
	nameLbl.Font = ToyTheme.Fonts.Pixel
	nameLbl.TextSize = 12
	nameLbl.TextColor3 = C.Cream
	nameLbl.Text = labelText
	nameLbl.ZIndex = 14
	nameLbl.Parent = btn

	return btn
end

local gachaOpenBtn = makeSideTile(
	"OpenGachaButton",
	1,
	Color3.fromRGB(58, 42, 16),
	C.Gold,
	LobbyConfig.CLASSES.Fighter.PortraitImage,
	"CLASS",
	"[G]"
)

-- 4. Toast Banner
local toastLbl = Instance.new("TextLabel")
toastLbl.Name = "ToastBanner"
toastLbl.AnchorPoint = Vector2.new(0.5, 0)
toastLbl.Position = UDim2.new(0.5, 0, 0, 84)
toastLbl.Size = UDim2.fromOffset(420, 34)
toastLbl.Visible = false
toastLbl.Font = ToyTheme.Fonts.Mono
toastLbl.TextSize = 14
toastLbl.TextColor3 = C.Cream
toastLbl.ZIndex = 20
toastLbl.Parent = gui
ToyTheme.StylePanel(toastLbl, C.Mint, C.Bg, 0.04)

local function showToast(msg: string, isError: boolean)
	if not gui.Parent then
		return
	end
	toastLbl.Text = msg
	toastLbl.TextColor3 = if isError then C.Alert else C.Cream
	local stroke = toastLbl:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Color = if isError then C.Alert else C.Mint
	end
	toastLbl.Visible = true
	hudCleanup:Add(task.delay(3.5, function()
		hudCleanup:RemoveNoClean("ToastTimeout")
		toastLbl.Visible = false
	end), true, "ToastTimeout")
end

-- 5. Class Gacha & Shop Terminal Modal
local modal = Instance.new("Frame")
modal.Name = "ClassGachaModal"
modal.AnchorPoint = Vector2.new(0.5, 0.5)
modal.Position = UDim2.fromScale(0.5, 0.5)
modal.Size = UDim2.fromOffset(680, 510)
modal.Visible = false
modal.ZIndex = 15
modal.Parent = gui
attachLobbyScale(modal, lobbyModalScales)
ToyTheme.StylePanel(modal, C.Gold, C.Bg, 0.08)
ToyTheme.AddScanlines(modal, 24)
ToyTheme.AddCornerTicks(modal, C.Gold, 5)
ToyTheme.AddHeaderSlab(modal, "> CAPSULE // CLASS_SYNTH_TERM", 28)

local closeModalBtn = Instance.new("TextButton")
closeModalBtn.AnchorPoint = Vector2.new(1, 0)
closeModalBtn.Position = UDim2.new(1, -4, 0, 2)
closeModalBtn.Size = UDim2.fromOffset(30, 24)
closeModalBtn.BackgroundColor3 = C.Ink
closeModalBtn.Font = ToyTheme.Fonts.Mono
closeModalBtn.TextSize = 14
closeModalBtn.TextColor3 = C.Cream
closeModalBtn.Text = "[X]"
closeModalBtn.ZIndex = 17
closeModalBtn.Parent = modal

local oddsBanner = Instance.new("TextLabel")
oddsBanner.Position = UDim2.fromOffset(16, 36)
oddsBanner.Size = UDim2.new(1, -32, 0, 22)
oddsBanner.BackgroundTransparency = 1
oddsBanner.Font = ToyTheme.Fonts.Mono
oddsBanner.TextSize = 13
oddsBanner.TextXAlignment = Enum.TextXAlignment.Left
oddsBanner.TextColor3 = C.Cyan
oddsBanner.Text = string.format(
	"ODDS: FIGHTER %.0f%% (COMMON)  |  BLACKHOLE %.0f%% (EPIC)  |  GOJO %.0f%% (MYTHIC)",
	LobbyConfig.GetOddsPercent("Fighter"),
	LobbyConfig.GetOddsPercent("Blackhole"),
	LobbyConfig.GetOddsPercent("Gojo")
)
oddsBanner.ZIndex = 16
oddsBanner.Parent = modal

local pityLbl = Instance.new("TextLabel")
pityLbl.Position = UDim2.fromOffset(16, 60)
pityLbl.Size = UDim2.new(1, -32, 0, 20)
pityLbl.BackgroundTransparency = 1
pityLbl.Font = ToyTheme.Fonts.Mono
pityLbl.TextSize = 13
pityLbl.TextXAlignment = Enum.TextXAlignment.Left
pityLbl.TextColor3 = C.Gold
pityLbl.Text = "MYTHIC PITY: 0 / 20  (EPIC+ GUARANTEED AT 8)"
pityLbl.ZIndex = 16
pityLbl.Parent = modal

local rollBtn = Instance.new("TextButton")
rollBtn.Position = UDim2.fromOffset(16, 88)
rollBtn.Size = UDim2.fromOffset(238, 66)
rollBtn.Text = ""
rollBtn.ZIndex = 16
rollBtn.Parent = modal
ToyTheme.StylePanel(rollBtn, C.Ink, C.Mint, 0)

local rollBtnIcon = ToyTheme.MakeIcon(rollBtn, ToyTheme.Icons.Scrap, 28, UDim2.new(0, 12, 0.5, 0), 17)
rollBtnIcon.AnchorPoint = Vector2.new(0, 0.5)

local rollBtnLbl = Instance.new("TextLabel")
rollBtnLbl.Position = UDim2.fromOffset(46, 0)
rollBtnLbl.Size = UDim2.new(1, -54, 1, 0)
rollBtnLbl.BackgroundTransparency = 1
rollBtnLbl.Font = ToyTheme.Fonts.Pixel
rollBtnLbl.TextSize = 15
rollBtnLbl.TextWrapped = true
rollBtnLbl.TextColor3 = C.Ink
rollBtnLbl.Text = string.format("ROLL CLASS\n(%d SCRAP)", LobbyConfig.ROLL_COST)
rollBtnLbl.ZIndex = 17
rollBtnLbl.Parent = rollBtn

local rollPreviewBox = Instance.new("Frame")
rollPreviewBox.Name = "RollPreviewBox"
rollPreviewBox.Position = UDim2.fromOffset(266, 88)
rollPreviewBox.Size = UDim2.fromOffset(66, 66)
rollPreviewBox.ZIndex = 16
rollPreviewBox.Parent = modal
ToyTheme.StylePanel(rollPreviewBox, C.Gold, C.Ink, 0)

local rollPreviewImg = Instance.new("ImageLabel")
rollPreviewImg.Name = "RollPreviewImage"
rollPreviewImg.Position = UDim2.fromOffset(3, 3)
rollPreviewImg.Size = UDim2.new(1, -6, 1, -6)
rollPreviewImg.BackgroundTransparency = 1
rollPreviewImg.Image = LobbyConfig.CLASSES.Fighter.PortraitImage
rollPreviewImg.ResampleMode = Enum.ResamplerMode.Pixelated
rollPreviewImg.ScaleType = Enum.ScaleType.Fit
rollPreviewImg.ZIndex = 17
rollPreviewImg.Parent = rollPreviewBox

local resultBanner = Instance.new("TextLabel")
resultBanner.Position = UDim2.fromOffset(344, 88)
resultBanner.Size = UDim2.new(1, -360, 0, 66)
resultBanner.Font = ToyTheme.Fonts.Mono
resultBanner.TextSize = 14
resultBanner.TextWrapped = true
resultBanner.TextColor3 = C.Cream
resultBanner.Text = "DUPLICATES UPGRADE SKILL LV + REFUND 20 SCRAP!"
resultBanner.ZIndex = 16
resultBanner.Parent = modal
ToyTheme.StylePanel(resultBanner, C.Border, C.Track, 0.1)

local cardsFrame = Instance.new("Frame")
cardsFrame.Position = UDim2.fromOffset(16, 168)
cardsFrame.Size = UDim2.new(1, -32, 1, -184)
cardsFrame.BackgroundTransparency = 1
cardsFrame.ZIndex = 16
cardsFrame.Parent = modal

local cardsLayout = Instance.new("UIListLayout")
cardsLayout.FillDirection = Enum.FillDirection.Horizontal
cardsLayout.Padding = UDim.new(0, 12)
cardsLayout.SortOrder = Enum.SortOrder.LayoutOrder
cardsLayout.Parent = cardsFrame

local cardFrames: { [string]: Frame } = {}
local cardButtons: { [string]: TextButton } = {}
local cardSubLabels: { [string]: TextLabel } = {}
local isRolling = false

task.spawn(function()
	local imgs = {}
	for _, cid in LobbyConfig.CLASS_ORDER do
		local img = Instance.new("ImageLabel")
		img.Image = LobbyConfig.CLASSES[cid].PortraitImage
		table.insert(imgs, img)
	end
	pcall(function()
		ContentProvider:PreloadAsync(imgs)
	end)
	for _, img in imgs do
		img:Destroy()
	end
end)

local function playUiSound(soundId: string, volume: number, speed: number?)
	local s = Instance.new("Sound")
	s.SoundId = soundId
	s.Volume = volume
	s.PlaybackSpeed = speed or 1
	s.Parent = SoundService
	s:Play()
	task.delay(2.5, function()
		if s.Parent then
			s:Destroy()
		end
	end)
end

for idx, cid in LobbyConfig.CLASS_ORDER do
	local def = LobbyConfig.CLASSES[cid]
	local col = Color3.fromRGB(def.ColorRGB[1], def.ColorRGB[2], def.ColorRGB[3])

	local card = Instance.new("Frame")
	card.Name = "ClassCard_" .. cid
	card.LayoutOrder = idx
	card.Size = UDim2.new(1 / 3, -8, 1, 0)
	card.ZIndex = 16
	card.Parent = cardsFrame
	ToyTheme.StylePanel(card, col, C.Bezel, 0.06)
	cardFrames[cid] = card

	local portraitBox = Instance.new("Frame")
	portraitBox.Position = UDim2.fromOffset(10, 10)
	portraitBox.Size = UDim2.fromOffset(82, 82)
	portraitBox.ZIndex = 17
	portraitBox.Parent = card
	ToyTheme.StylePanel(portraitBox, col, C.Ink, 0)

	local portraitImg = Instance.new("ImageLabel")
	portraitImg.Position = UDim2.fromOffset(3, 3)
	portraitImg.Size = UDim2.new(1, -6, 1, -6)
	portraitImg.BackgroundTransparency = 1
	portraitImg.Image = def.PortraitImage
	portraitImg.ResampleMode = Enum.ResamplerMode.Pixelated
	portraitImg.ScaleType = Enum.ScaleType.Fit
	portraitImg.ZIndex = 18
	portraitImg.Parent = portraitBox

	local rLbl = Instance.new("TextLabel")
	rLbl.Position = UDim2.fromOffset(100, 12)
	rLbl.Size = UDim2.new(1, -108, 0, 18)
	rLbl.BackgroundTransparency = 1
	rLbl.Font = ToyTheme.Fonts.Mono
	rLbl.TextSize = 11
	rLbl.TextXAlignment = Enum.TextXAlignment.Left
	rLbl.TextColor3 = col
	rLbl.Text = string.upper(def.Rarity) .. string.format(" %.0f%%", LobbyConfig.GetOddsPercent(cid))
	rLbl.ZIndex = 17
	rLbl.Parent = card

	local nameLbl = Instance.new("TextLabel")
	nameLbl.Position = UDim2.fromOffset(100, 32)
	nameLbl.Size = UDim2.new(1, -108, 0, 26)
	nameLbl.BackgroundTransparency = 1
	nameLbl.Font = ToyTheme.Fonts.Pixel
	nameLbl.TextSize = 16
	nameLbl.TextXAlignment = Enum.TextXAlignment.Left
	nameLbl.TextColor3 = C.Cream
	nameLbl.Text = def.Name
	nameLbl.ZIndex = 17
	nameLbl.Parent = card

	local subLbl = Instance.new("TextLabel")
	subLbl.Position = UDim2.fromOffset(100, 60)
	subLbl.Size = UDim2.new(1, -108, 0, 30)
	subLbl.BackgroundTransparency = 1
	subLbl.Font = ToyTheme.Fonts.Mono
	subLbl.TextSize = 11
	subLbl.TextWrapped = true
	subLbl.TextXAlignment = Enum.TextXAlignment.Left
	subLbl.TextColor3 = C.Gold
	subLbl.Text = "SKILL LV.1"
	subLbl.ZIndex = 17
	subLbl.Parent = card
	cardSubLabels[cid] = subLbl

	local classIconId = if cid == "Fighter"
		then ToyTheme.Icons.Power
		elseif cid == "Blackhole" then ToyTheme.Icons.Magnet
		else ToyTheme.Icons.Turbo
	local skillIcon = ToyTheme.MakeIcon(card, classIconId, 20, UDim2.fromOffset(10, 102), 17, col)

	local descLbl = Instance.new("TextLabel")
	descLbl.Position = UDim2.fromOffset(36, 102)
	descLbl.Size = UDim2.new(1, -46, 1, -158)
	descLbl.BackgroundTransparency = 1
	descLbl.Font = ToyTheme.Fonts.Mono
	descLbl.TextSize = 12
	descLbl.TextWrapped = true
	descLbl.TextXAlignment = Enum.TextXAlignment.Left
	descLbl.TextYAlignment = Enum.TextYAlignment.Top
	descLbl.TextColor3 = C.Cream
	descLbl.Text = string.format("[%s]\n%s", def.SkillName, def.PerkSummary)
	descLbl.ZIndex = 17
	descLbl.Parent = card

	local btn = Instance.new("TextButton")
	btn.AnchorPoint = Vector2.new(0, 1)
	btn.Position = UDim2.new(0, 10, 1, -10)
	btn.Size = UDim2.new(1, -20, 0, 42)
	btn.Font = ToyTheme.Fonts.Pixel
	btn.TextSize = 14
	btn.TextColor3 = C.Ink
	btn.Text = "EQUIP"
	btn.ZIndex = 17
	btn.Parent = card
	ToyTheme.StylePanel(btn, C.Ink, C.Gold, 0)
	cardButtons[cid] = btn

	btn.Activated:Connect(function()
		local owned = (cid == "Fighter") or (player:GetAttribute("Class_" .. cid) == true)
		if not owned then
			playUiSound("rbxassetid://9114057128", 0.2, 0.8)
			showToast("Locked! Roll the Class Capsule to unlock " .. def.Name .. "!", true)
			return
		end
		Network.BuyOrEquipClass.send(cid)
	end)
end

local function refreshProfileUI()
	if isRolling then
		return
	end
	local scrap = (player:GetAttribute("LobbyScrap") :: number?) or 0
	local eq = (player:GetAttribute("EquippedClass") :: string?) or "Fighter"
	local pity = (player:GetAttribute("ClassPity") :: number?) or 0
	local eqSkill = (player:GetAttribute("ClassSkill_" .. eq) :: number?) or 1

	local eqSkin = (player:GetAttribute("EquippedFistSkin") :: string?) or FistSkinConfig.DEFAULT_SKIN
	local skinDef = FistSkinConfig.SKINS[eqSkin :: FistSkinConfig.FistSkinId] or FistSkinConfig.SKINS[FistSkinConfig.DEFAULT_SKIN]
	local eqClassDef = LobbyConfig.CLASSES[eq :: LobbyConfig.ClassId] or LobbyConfig.CLASSES.Fighter
	scrapLbl.Text = string.format("SCRAP: %d", scrap)
	classBadgeLbl.Text = string.format("CLASS: %s [LV.%d]", string.upper(eq), eqSkill)
	skinBadgeLbl.Text = string.format("SKIN: %s", skinDef.Name)
	classStatsIcon.Image = eqClassDef.PortraitImage
	skinStatsIcon.ImageColor3 = Color3.fromRGB(skinDef.AccentRGB[1], skinDef.AccentRGB[2], skinDef.AccentRGB[3])
	local tileIcon = gachaOpenBtn:FindFirstChild("TileIcon")
	if tileIcon and tileIcon:IsA("ImageLabel") then
		tileIcon.Image = eqClassDef.PortraitImage
	end
	pityLbl.Text = string.format("MYTHIC PITY: %d / %d  (EPIC+ AT %d)", pity, LobbyConfig.PITY_MYTHIC, LobbyConfig.PITY_EPIC)

	for _, cid in LobbyConfig.CLASS_ORDER do
		local def = LobbyConfig.CLASSES[cid]
		local col = Color3.fromRGB(def.ColorRGB[1], def.ColorRGB[2], def.ColorRGB[3])
		local owned = (cid == "Fighter") or (player:GetAttribute("Class_" .. cid) == true)
		local skillLv = (player:GetAttribute("ClassSkill_" .. cid) :: number?) or 1
		local btn = cardButtons[cid]
		local sub = cardSubLabels[cid]
		local cf = cardFrames[cid]
		if cf then
			local stroke = cf:FindFirstChild("RetroBorder") :: UIStroke?
			if stroke then
				stroke.Color = if eq == cid then C.Mint else col
				stroke.Thickness = if eq == cid then 3 else 2
			end
		end
		if sub then
			sub.Text = if owned then string.format("OWNED | SKILL LV.%d", skillLv) else "LOCKED"
			sub.TextColor3 = if owned then C.Mint else C.Alert
		end
		if btn then
			if eq == cid then
				btn.Text = "> EQUIPPED"
				btn.BackgroundColor3 = C.Mint
				btn.TextColor3 = C.Ink
			elseif owned then
				btn.Text = "> EQUIP"
				btn.BackgroundColor3 = C.Cyan
				btn.TextColor3 = C.Ink
			else
				btn.Text = "[GACHA ONLY]"
				btn.BackgroundColor3 = C.Track
				btn.TextColor3 = C.Border
			end
		end
	end
end

for _, attr in { "LobbyScrap", "EquippedClass", "EquippedFistSkin", "ClassPity", "Class_Fighter", "Class_Blackhole", "Class_Gojo", "ClassSkill_Fighter", "ClassSkill_Blackhole", "ClassSkill_Gojo" } do
	hudCleanup:Add(player:GetAttributeChangedSignal(attr):Connect(refreshProfileUI))
end
refreshProfileUI()

local function setModalOpen(open: boolean)
	if open then
		FistArmoryController.Close()
		refreshProfileUI()
		ToyTheme.PlayGlitchIn(modal, UDim2.fromScale(0.5, 0.5), 0.08)
	else
		modal.Visible = false
	end
end

gachaOpenBtn.Activated:Connect(function()
	setModalOpen(not modal.Visible)
end)
closeModalBtn.Activated:Connect(function()
	setModalOpen(false)
end)

hudCleanup:Add(UserInputService.InputBegan:Connect(function(input: InputObject, gp: boolean)
	if gp then
		return
	end
	if input.KeyCode == Enum.KeyCode.G then
		setModalOpen(not modal.Visible)
	elseif input.KeyCode == Enum.KeyCode.E then
		local lw = workspace:FindFirstChild("LobbyWorld")
		local cs = lw and lw:FindFirstChild("ClassStation")
		local booth = cs and cs:FindFirstChild("BoothBody") :: BasePart?
		local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if booth and hrp and (hrp.Position - booth.Position).Magnitude <= 14 then
			setModalOpen(true)
		end
	end
end))

rollBtn.Activated:Connect(function()
	if isRolling then
		return
	end
	local scrap = (player:GetAttribute("LobbyScrap") :: number?) or 0
	if scrap < LobbyConfig.ROLL_COST then
		playUiSound("rbxassetid://9114057128", 0.2, 0.75)
		showToast(string.format("Need %d Scrap to roll!", LobbyConfig.ROLL_COST), true)
		return
	end
	isRolling = true
	rollBtnLbl.Text = "ROLLING..."
	rollBtn.BackgroundColor3 = C.Amber
	resultBanner.TextColor3 = C.Amber
	resultBanner.Text = "> INITIALIZING CAPSULE ROULETTE..."
	playUiSound("rbxassetid://9114057128", 0.22, 1.0)
	Network.RollClass.send(nil)
	-- Safety fallback unlock if server rejects/timeouts
	hudCleanup:Add(task.delay(3.5, function()
		hudCleanup:RemoveNoClean("RollTimeout")
		if isRolling and resultBanner.Text == "> INITIALIZING CAPSULE ROULETTE..." then
			isRolling = false
			rollBtnLbl.Text = string.format("ROLL CLASS\n(%d SCRAP)", LobbyConfig.ROLL_COST)
			rollBtn.BackgroundColor3 = C.Mint
			refreshProfileUI()
		end
	end), true, "RollTimeout")
end)

playBtn.Activated:Connect(function()
	Network.QuickPlayTeleport.send(nil)
end)

-- Connect ClassStation ProximityPrompt
hudCleanup:Add(task.defer(function()
	local lw = workspace:WaitForChild("LobbyWorld", 10)
	local cs = lw and lw:WaitForChild("ClassStation", 10)
	if not gui.Parent then
		return
	end
	hudCleanup:RemoveNoClean("ClassPromptWait")
	local prompt = cs and cs:FindFirstChildWhichIsA("ProximityPrompt", true)
	if prompt then
		hudCleanup:Add(prompt.Triggered:Connect(function()
			setModalOpen(true)
		end))
	end
end), true, "ClassPromptWait")

hudCleanup:Add(Network.ClassRolled.listen(function(data)
	if not gui.Parent then
		return
	end
	hudCleanup:Remove("RollTimeout")
	local targetId = data.ClassId :: LobbyConfig.ClassId
	local winDef = LobbyConfig.CLASSES[targetId]
	local targetIdx = table.find(LobbyConfig.CLASS_ORDER, targetId)
	if not winDef or not targetIdx then
		isRolling = false
		rollBtnLbl.Text = string.format("ROLL CLASS\n(%d SCRAP)", LobbyConfig.ROLL_COST)
		rollBtn.BackgroundColor3 = C.Mint
		return
	end

	isRolling = true
	rollBtnLbl.Text = "SYNTHESIZING..."

	-- Roulette step reel across the 3 class cards, ending strictly on targetIdx
	local totalSteps = 12 + targetIdx
	local intervals = { 0.055, 0.06, 0.065, 0.07, 0.08, 0.09, 0.10, 0.12, 0.14, 0.17, 0.20, 0.24, 0.28, 0.32, 0.36 }
	for step = 1, totalSteps do
		local pickIdx = ((step - 1) % #LobbyConfig.CLASS_ORDER) + 1
		local curCid = LobbyConfig.CLASS_ORDER[pickIdx]
		local curDef = LobbyConfig.CLASSES[curCid]
		resultBanner.TextColor3 = C.Bright
		resultBanner.Text = string.format("> SCANNING CAPSULE: [ %s ] ...", curDef.Name)
		rollPreviewImg.Image = curDef.PortraitImage
		local pStroke = rollPreviewBox:FindFirstChild("RetroBorder") :: UIStroke?
		if pStroke then
			pStroke.Color = Color3.fromRGB(curDef.ColorRGB[1], curDef.ColorRGB[2], curDef.ColorRGB[3])
		end

		for _, cid in LobbyConfig.CLASS_ORDER do
			local cf = cardFrames[cid]
			local stroke = if cf then cf:FindFirstChild("RetroBorder") :: UIStroke? else nil
			if cf and stroke then
				if cid == curCid then
					stroke.Color = C.Flash
					stroke.Thickness = 4
					cf.BackgroundColor3 = C.Track
				else
					local def = LobbyConfig.CLASSES[cid]
					stroke.Color = Color3.fromRGB(def.ColorRGB[1], def.ColorRGB[2], def.ColorRGB[3])
					stroke.Thickness = 2
					cf.BackgroundColor3 = C.Bezel
				end
			end
		end

		playUiSound("rbxassetid://9114057128", 0.16, 0.9 + step * 0.025)
		task.wait(intervals[step] or 0.32)
		if not gui.Parent then
			return
		end
	end

	-- Reset card backgrounds and highlight winner
	for _, cid in LobbyConfig.CLASS_ORDER do
		local cf = cardFrames[cid]
		if cf then
			cf.BackgroundColor3 = C.Bezel
		end
	end

	local col = Color3.fromRGB(winDef.ColorRGB[1], winDef.ColorRGB[2], winDef.ColorRGB[3])
	rollPreviewImg.Image = winDef.PortraitImage
	local pStroke = rollPreviewBox:FindFirstChild("RetroBorder") :: UIStroke?
	if pStroke then
		pStroke.Color = col
	end
	resultBanner.TextColor3 = col
	if data.IsNew then
		resultBanner.Text = string.format("UNLOCKED [%s] %s! (AUTO-EQUIPPED)", string.upper(winDef.Rarity), winDef.Name)
		showToast("NEW CLASS UNLOCKED: " .. winDef.Name .. "!", false)
		playUiSound("rbxassetid://6586979979", 0.28, 1.05)
	else
		resultBanner.Text = string.format("%s DUPE -> SKILL LV.%d (+%d SCRAP REFUND)", winDef.Name, data.SkillLevel, data.RefundScrap)
		showToast(string.format("DUPLICATE %s -> +%d SCRAP!", winDef.Name, data.RefundScrap), false)
		playUiSound("rbxassetid://134602992766192", 0.25, 1.0)
	end

	local winCard = cardFrames[targetId]
	if winCard then
		local stroke = winCard:FindFirstChild("RetroBorder") :: UIStroke?
		if stroke then
			stroke.Color = C.Flash
			stroke.Thickness = 4
		end
		-- Pulse highlight border briefly before settling
		task.delay(0.45, function()
			if gui.Parent and winCard.Parent and stroke then
				stroke.Color = col
				stroke.Thickness = 3
			end
		end)
	end

	isRolling = false
	rollBtnLbl.Text = string.format("ROLL CLASS\n(%d SCRAP)", LobbyConfig.ROLL_COST)
	rollBtn.BackgroundColor3 = C.Mint
	refreshProfileUI()
end), true)

-- 6. Salvage Bay Dispatch Terminal (bottom-center)
local podPanel = Instance.new("Frame")
podPanel.Name = "PodControlPanel"
podPanel.AnchorPoint = Vector2.new(0.5, 1)
podPanel.Position = UDim2.new(0.5, 0, 1, -18)
podPanel.Size = UDim2.fromOffset(514, 118)
podPanel.Visible = false
podPanel.ZIndex = 12
podPanel.Parent = gui
attachLobbyScale(podPanel, lobbyHudScales)
ToyTheme.StylePanel(podPanel, C.Gold, C.Bg, 0.10)
ToyTheme.AddScanlines(podPanel, 10)
ToyTheme.AddCornerTicks(podPanel, C.Gold, 4)
local podHeaderLbl = ToyTheme.AddHeaderSlab(podPanel, "> BAY_01 // SQUAD_SHELL", 24)

local podMembersLbl = Instance.new("TextLabel")
podMembersLbl.Position = UDim2.fromOffset(12, 30)
podMembersLbl.Size = UDim2.new(1, -24, 0, 30)
podMembersLbl.BackgroundTransparency = 1
podMembersLbl.Font = ToyTheme.Fonts.Mono
podMembersLbl.TextSize = 13
podMembersLbl.TextWrapped = true
podMembersLbl.TextXAlignment = Enum.TextXAlignment.Left
podMembersLbl.TextColor3 = C.Cream
podMembersLbl.Text = "FRIENDS CAN WALK INSIDE FRAME TO JOIN!"
podMembersLbl.ZIndex = 13
podMembersLbl.Parent = podPanel

local podBtnsRow = Instance.new("Frame")
podBtnsRow.Position = UDim2.fromOffset(12, 66)
podBtnsRow.Size = UDim2.new(1, -24, 0, 40)
podBtnsRow.BackgroundTransparency = 1
podBtnsRow.ZIndex = 13
podBtnsRow.Parent = podPanel

local podBtnsLayout = Instance.new("UIListLayout")
podBtnsLayout.FillDirection = Enum.FillDirection.Horizontal
podBtnsLayout.Padding = UDim.new(0, 8)
podBtnsLayout.SortOrder = Enum.SortOrder.LayoutOrder
podBtnsLayout.Parent = podBtnsRow

local function makePodBtn(name: string, order: number, width: number, fillCol: Color3, txt: string): TextButton
	local b = Instance.new("TextButton")
	b.Name = name
	b.LayoutOrder = order
	b.Size = UDim2.fromOffset(width, 38)
	b.Font = ToyTheme.Fonts.Pixel
	b.TextSize = 13
	b.TextColor3 = C.Ink
	b.Text = txt
	b.ZIndex = 14
	b.Parent = podBtnsRow
	ToyTheme.StylePanel(b, C.Ink, fillCol, 0)
	return b
end

local podCreateBtn = makePodBtn("CreateBtn", 1, 210, C.Mint, "[E] CREATE ROOM")
local podLaunchBtn = makePodBtn("LaunchBtn", 2, 114, C.Mint, "LAUNCH!")
local podMaxBtn = makePodBtn("MaxBtn", 3, 86, C.Cyan, "MAX: 4P")
local podAccessBtn = makePodBtn("AccessBtn", 4, 108, C.Gold, "ALL WELCOME")
local podPauseBtn = makePodBtn("PauseBtn", 5, 76, C.Bezel, "PAUSE")
local podLeaveBtn = makePodBtn("LeaveBtn", 6, 70, C.Alert, "LEAVE")
podPauseBtn.TextColor3 = C.Cream
podLeaveBtn.TextColor3 = C.Cream

local latestPods: { Network.PodSnapshot } = {}
local nearEmptyPodId: number? = nil

local function getMyPod(): any?
	for _, pod in latestPods do
		if typeof(pod.MemberUserIds) == "table" then
			for _, uid in pod.MemberUserIds do
				if uid == player.UserId then
					return pod
				end
			end
		end
	end
	return nil
end

local function refreshPodUI()
	if modal.Visible or FistArmoryController.IsOpen() then
		podPanel.Visible = false
		return
	end

	local myPod = getMyPod()
	if myPod then
		local isHost = (myPod.HostUserId == player.UserId)
		local namesStr = if typeof(myPod.MemberNames) == "table" then table.concat(myPod.MemberNames, "  |  ") else ""
		local statusWord = if myPod.State == "Launching"
			then "LAUNCHING!"
			elseif myPod.Paused then "PAUSED"
			else string.format("%ds", tonumber(myPod.TimeLeft) or 0)

		podPanel.Visible = true
		podPanel.Size = UDim2.fromOffset(if isHost then 514 else 360, 118)
		podHeaderLbl.Text = string.format(
			"> BAY_0%d // @%s [%d/%d] [%s]",
			myPod.Id,
			string.upper(tostring(myPod.HostName or "HOST")),
			if typeof(myPod.MemberUserIds) == "table" then #myPod.MemberUserIds else 1,
			myPod.MaxPlayers or 4,
			statusWord
		)
		podMembersLbl.Text = string.format(
			"SQUAD: %s\n%s",
			namesStr,
			if myPod.FriendsOnly then "ACCESS: FRIENDS ONLY (WALK IN FRAME)" else "ACCESS: OPEN TO ALL (FRIENDS WALK IN FRAME!)"
		)

		podCreateBtn.Visible = false
		podLaunchBtn.Visible = isHost and myPod.State == "Open"
		podMaxBtn.Visible = isHost and myPod.State == "Open"
		podAccessBtn.Visible = isHost and myPod.State == "Open"
		podPauseBtn.Visible = isHost and myPod.State == "Open"
		podLeaveBtn.Visible = (myPod.State == "Open")

		podMaxBtn.Text = string.format("MAX: %dP", myPod.MaxPlayers or 4)
		podAccessBtn.Text = if myPod.FriendsOnly then "FRIENDS ONLY" else "ALL WELCOME"
		podAccessBtn.BackgroundColor3 = if myPod.FriendsOnly then C.Gold else C.Cyan
		podPauseBtn.Text = if myPod.Paused then "RESUME" else "PAUSE"
		podPauseBtn.BackgroundColor3 = if myPod.Paused then C.Gold else C.Bezel
		podPauseBtn.TextColor3 = if myPod.Paused then C.Ink else C.Cream

		if myPod.State == "Launching" then
			queueStatusLbl.Text = string.format("BAY_0%d LAUNCHING!\nENTERING SECTOR...", myPod.Id)
			queueStatusLbl.TextColor3 = C.Mint
		else
			queueStatusLbl.Text = string.format(
				"IN BAY_0%d [%d/%d]\n%s",
				myPod.Id,
				if typeof(myPod.MemberUserIds) == "table" then #myPod.MemberUserIds else 1,
				myPod.MaxPlayers or 4,
				if myPod.Paused then "TIMER PAUSED" else string.format("DISPATCH T-%ds", tonumber(myPod.TimeLeft) or 0)
			)
			queueStatusLbl.TextColor3 = C.Gold
		end
	elseif nearEmptyPodId ~= nil then
		podPanel.Visible = true
		podPanel.Size = UDim2.fromOffset(390, 110)
		podHeaderLbl.Text = string.format("> BAY_0%d // IDLE_SLOT", nearEmptyPodId)
		podMembersLbl.Text = "PRESS [E] OR CLICK BUTTON TO INITIALIZE SQUAD BAY"
		podCreateBtn.Visible = true
		podCreateBtn.Text = string.format("[E] INIT BAY_0%d", nearEmptyPodId)
		podLaunchBtn.Visible = false
		podMaxBtn.Visible = false
		podAccessBtn.Visible = false
		podPauseBtn.Visible = false
		podLeaveBtn.Visible = false
		queueStatusLbl.Text = "PRESS [E] AT BAY 01-04\nOR CLICK SOLO DROP"
		queueStatusLbl.TextColor3 = C.Cream
	else
		podPanel.Visible = false
		queueStatusLbl.Text = "PRESS [E] AT BAY 01-04\nOR CLICK SOLO DROP"
		queueStatusLbl.TextColor3 = C.Cream
	end
end

podCreateBtn.Activated:Connect(function()
	if nearEmptyPodId ~= nil then
		Network.PodAction.send({ action = "Create", podId = nearEmptyPodId })
	end
end)
podLaunchBtn.Activated:Connect(function()
		Network.PodAction.send({ action = "Launch" })
end)
podMaxBtn.Activated:Connect(function()
	Network.PodAction.send({ action = "CycleMaxPlayers" })
end)
podAccessBtn.Activated:Connect(function()
	Network.PodAction.send({ action = "ToggleFriendsOnly" })
end)
podPauseBtn.Activated:Connect(function()
	Network.PodAction.send({ action = "TogglePaused" })
end)
podLeaveBtn.Activated:Connect(function()
	Network.PodAction.send({ action = "Leave" })
end)

-- Detect if local player steps onto an Empty pod pad
hudCleanup:Add(task.defer(function()
	local lw = workspace:WaitForChild("LobbyWorld", 10)
	local podsFolder = lw and lw:WaitForChild("PartyPods", 10)
	if not podsFolder then
		if gui.Parent then
			hudCleanup:RemoveNoClean("PodScanner")
		end
		return
	end
	while gui.Parent do
		task.wait(0.25)
		if not gui.Parent then
			return
		end
		local foundId: number? = nil
		local char = player.Character
		local hrp = if char then char:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
		if hrp and not getMyPod() then
			for _, podModel in podsFolder:GetChildren() do
				local id = podModel:GetAttribute("PodId") :: number?
				local pad = podModel:FindFirstChild("Pad") :: BasePart?
				if id and pad then
					local isEmpty = false
					for _, snap in latestPods do
						if snap.Id == id and snap.State == "Empty" then
							isEmpty = true
							break
						end
					end
					if isEmpty then
						local rel = pad.CFrame:PointToObjectSpace(hrp.Position)
						if math.abs(rel.X) <= pad.Size.X * 0.55 and math.abs(rel.Z) <= pad.Size.Z * 0.55 then
							foundId = id
							break
						end
					end
				end
			end
		end
		if foundId ~= nearEmptyPodId then
			nearEmptyPodId = foundId
			refreshPodUI()
		end
	end
end), true, "PodScanner")

hudCleanup:Add(Network.PodsSnapshot.listen(function(snapshot)
	if not gui.Parent then
		return
	end
	latestPods = snapshot
	refreshPodUI()
end), true)

hudCleanup:Add(Network.LobbyNotify.listen(function(data)
	showToast(data.message, data.isError)
end), true)

modal:GetPropertyChangedSignal("Visible"):Connect(refreshPodUI)

FistArmoryController.Init({
	Gui = gui,
	SideDock = sideDock,
	MakeSideTile = makeSideTile,
	Cleanup = hudCleanup,
	ShowToast = showToast,
	PlaySound = playUiSound,
	CloseOtherModals = function()
		setModalOpen(false)
	end,
	OnVisibilityChanged = refreshPodUI,
})

local function updateLobbyResponsive()
	local cam = workspace.CurrentCamera
	local vp = if cam then cam.ViewportSize else Vector2.new(1280, 720)
	local hudSc = math.clamp(math.min(vp.X / 1120, vp.Y / 620), 0.68, 1.0)
	local modSc = math.clamp(math.min((vp.X - 24) / 760, (vp.Y - 24) / 540), 0.54, 1.0)
	for _, sc in lobbyHudScales do
		sc.Scale = hudSc
	end
	for _, sc in lobbyModalScales do
		sc.Scale = modSc
	end
	local armoryModal = gui:FindFirstChild("FistArmoryModal")
	if armoryModal then
		local existingScale = armoryModal:FindFirstChildOfClass("UIScale")
		if existingScale then
			existingScale.Scale = modSc
		end
	end
end

local lobbyVpConn: RBXScriptConnection? = nil
local function hookLobbyViewport()
	if lobbyVpConn then
		lobbyVpConn:Disconnect()
		lobbyVpConn = nil
	end
	local cam = workspace.CurrentCamera
	if cam then
		lobbyVpConn = cam:GetPropertyChangedSignal("ViewportSize"):Connect(updateLobbyResponsive)
	end
	updateLobbyResponsive()
end
hookLobbyViewport()
hudCleanup:Add(workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(hookLobbyViewport))

while ReplicatedStorage:GetAttribute("LobbyNetworkReady") ~= true do
	ReplicatedStorage:GetAttributeChangedSignal("LobbyNetworkReady"):Wait()
end
if gui.Parent then
	Network.ClientReady.send(nil)
end
