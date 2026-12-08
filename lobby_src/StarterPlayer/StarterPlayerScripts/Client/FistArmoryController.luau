--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local UserInputService = game:GetService("UserInputService")

local Janitor = require(ReplicatedStorage:WaitForChild("Packages"):WaitForChild("janitor"))
local Shared = ReplicatedStorage:WaitForChild("Shared")
local FistSkinConfig = require(Shared:WaitForChild("FistSkinConfig"))
local GamePassConfig = require(Shared:WaitForChild("GamePassConfig"))
local Network = require(Shared:WaitForChild("Network"))
local ToyTheme = require(Shared:WaitForChild("ToyTheme"))

local FistArmoryController = {}

type InitContext = {
	Gui: ScreenGui,
	SideDock: Frame,
	MakeSideTile: (name: string, order: number, bgCol: Color3, borderCol: Color3, iconId: string, labelText: string, keyTag: string) -> TextButton,
	Cleanup: any,
	ShowToast: (msg: string, isError: boolean) -> (),
	PlaySound: (soundId: string, volume: number, speed: number?) -> (),
	CloseOtherModals: () -> (),
	OnVisibilityChanged: () -> (),
}

local player = Players.LocalPlayer
local C = ToyTheme.Colors

local armoryModal: Frame? = nil

function FistArmoryController.IsOpen(): boolean
	return armoryModal ~= nil and armoryModal.Visible
end

function FistArmoryController.Close()
	if armoryModal then
		armoryModal.Visible = false
	end
end

function FistArmoryController.Init(ctx: InitContext)
	local gui = ctx.Gui
	local cleanup = ctx.Cleanup

	-- 1. Left-Edge Vertical Dock Tiles (SKINS & SHOP) matching SideMenuDock
	local gachaBtn = ctx.MakeSideTile(
		"OpenFistGachaButton",
		2,
		Color3.fromRGB(24, 58, 44),
		C.Mint,
		"rbxassetid://110063946454732",
		"SKINS",
		"[F]"
	)

	local shopBtn = ctx.MakeSideTile(
		"OpenShopButton",
		3,
		Color3.fromRGB(132, 28, 86),
		Color3.fromRGB(255, 118, 198),
		"rbxassetid://70510990025718",
		"SHOP",
		"[B]"
	)

	-- 2. Armory & Shop Modal (760 x 540)
	local modal = Instance.new("Frame")
	modal.Name = "FistArmoryModal"
	modal.AnchorPoint = Vector2.new(0.5, 0.5)
	modal.Position = UDim2.fromScale(0.5, 0.5)
	modal.Size = UDim2.fromOffset(760, 540)
	modal.Visible = false
	modal.ZIndex = 15
	modal.Parent = gui
	armoryModal = modal
	local modalScale = Instance.new("UIScale")
	modalScale.Parent = modal
	ToyTheme.StylePanel(modal, C.Mint, C.Bg, 0.08)
	ToyTheme.AddScanlines(modal, 24)
	ToyTheme.AddCornerTicks(modal, C.Mint, 5)
	ToyTheme.AddHeaderSlab(modal, "> ARMORY // FIST_SKINS & SHOP", 28)

	local closeBtn = Instance.new("TextButton")
	closeBtn.AnchorPoint = Vector2.new(1, 0)
	closeBtn.Position = UDim2.new(1, -4, 0, 2)
	closeBtn.Size = UDim2.fromOffset(30, 24)
	closeBtn.BackgroundColor3 = C.Ink
	closeBtn.Font = ToyTheme.Fonts.Mono
	closeBtn.TextSize = 14
	closeBtn.TextColor3 = C.Cream
	closeBtn.Text = "[X]"
	closeBtn.ZIndex = 17
	closeBtn.Parent = modal

	-- Top Tab Bar + Scrap Readout
	local tabBar = Instance.new("Frame")
	tabBar.Position = UDim2.fromOffset(14, 34)
	tabBar.Size = UDim2.new(1, -28, 0, 34)
	tabBar.BackgroundTransparency = 1
	tabBar.ZIndex = 16
	tabBar.Parent = modal

	local tabGachaBtn = Instance.new("TextButton")
	tabGachaBtn.Position = UDim2.fromOffset(0, 0)
	tabGachaBtn.Size = UDim2.fromOffset(214, 34)
	tabGachaBtn.Text = ""
	tabGachaBtn.ZIndex = 16
	tabGachaBtn.Parent = tabBar
	ToyTheme.StylePanel(tabGachaBtn, C.Mint, C.Mint, 0)

	local tabGachaIcon = ToyTheme.MakeIcon(tabGachaBtn, ToyTheme.Icons.Power, 20, UDim2.new(0, 8, 0.5, 0), 17, C.Ink)
	tabGachaIcon.AnchorPoint = Vector2.new(0, 0.5)

	local tabGachaLbl = Instance.new("TextLabel")
	tabGachaLbl.Position = UDim2.fromOffset(32, 0)
	tabGachaLbl.Size = UDim2.new(1, -38, 1, 0)
	tabGachaLbl.BackgroundTransparency = 1
	tabGachaLbl.Font = ToyTheme.Fonts.Pixel
	tabGachaLbl.TextSize = 13
	tabGachaLbl.TextXAlignment = Enum.TextXAlignment.Left
	tabGachaLbl.TextColor3 = C.Ink
	tabGachaLbl.Text = "FIST SKINS"
	tabGachaLbl.ZIndex = 17
	tabGachaLbl.Parent = tabGachaBtn

	local tabShopBtn = Instance.new("TextButton")
	tabShopBtn.Position = UDim2.fromOffset(224, 0)
	tabShopBtn.Size = UDim2.fromOffset(214, 34)
	tabShopBtn.Text = ""
	tabShopBtn.ZIndex = 16
	tabShopBtn.Parent = tabBar
	ToyTheme.StylePanel(tabShopBtn, C.Border, C.Bezel, 0)

	local tabShopIcon = ToyTheme.MakeIcon(tabShopBtn, ToyTheme.Icons.Cash, 20, UDim2.new(0, 8, 0.5, 0), 17, C.Cream)
	tabShopIcon.AnchorPoint = Vector2.new(0, 0.5)

	local tabShopLbl = Instance.new("TextLabel")
	tabShopLbl.Position = UDim2.fromOffset(32, 0)
	tabShopLbl.Size = UDim2.new(1, -38, 1, 0)
	tabShopLbl.BackgroundTransparency = 1
	tabShopLbl.Font = ToyTheme.Fonts.Pixel
	tabShopLbl.TextSize = 13
	tabShopLbl.TextXAlignment = Enum.TextXAlignment.Left
	tabShopLbl.TextColor3 = C.Cream
	tabShopLbl.Text = "SHOP & PASSES"
	tabShopLbl.ZIndex = 17
	tabShopLbl.Parent = tabShopBtn

	local modalScrapIcon = ToyTheme.MakeIcon(tabBar, ToyTheme.Icons.Scrap, 20, UDim2.new(1, -240, 0.5, 0), 17)
	modalScrapIcon.AnchorPoint = Vector2.new(1, 0.5)

	local modalScrapLbl = Instance.new("TextLabel")
	modalScrapLbl.AnchorPoint = Vector2.new(1, 0)
	modalScrapLbl.Position = UDim2.new(1, 0, 0, 0)
	modalScrapLbl.Size = UDim2.fromOffset(236, 34)
	modalScrapLbl.BackgroundTransparency = 1
	modalScrapLbl.Font = ToyTheme.Fonts.Pixel
	modalScrapLbl.TextSize = 15
	modalScrapLbl.TextXAlignment = Enum.TextXAlignment.Right
	modalScrapLbl.TextColor3 = C.Gold
	modalScrapLbl.Text = "SCRAP: 50 | INGAME ONLY"
	modalScrapLbl.ZIndex = 16
	modalScrapLbl.Parent = tabBar

	-- Left Column: 3D Fist Model Preview + Equip/Sell + Gacha Roll
	local leftPane = Instance.new("Frame")
	leftPane.Position = UDim2.fromOffset(14, 76)
	leftPane.Size = UDim2.fromOffset(252, 450)
	leftPane.ZIndex = 16
	leftPane.Parent = modal
	ToyTheme.StylePanel(leftPane, C.Border, C.Bezel, 0.06)

	local vpFrame = Instance.new("ViewportFrame")
	vpFrame.Name = "FistPreview3D"
	vpFrame.Position = UDim2.fromOffset(10, 10)
	vpFrame.Size = UDim2.fromOffset(232, 186)
	vpFrame.BackgroundColor3 = C.Track
	vpFrame.BorderSizePixel = 0
	vpFrame.Ambient = Color3.fromRGB(185, 195, 220)
	vpFrame.LightColor = Color3.fromRGB(255, 240, 215)
	vpFrame.LightDirection = Vector3.new(-1, -1.5, -1)
	vpFrame.ZIndex = 17
	vpFrame.Parent = leftPane

	local vpStroke = Instance.new("UIStroke")
	vpStroke.Name = "PreviewBorder"
	vpStroke.Color = C.Gold
	vpStroke.Thickness = 2
	vpStroke.Parent = vpFrame

	local vpWorld = Instance.new("WorldModel")
	vpWorld.Parent = vpFrame

	local vpCam = Instance.new("Camera")
	vpCam.FieldOfView = 40
	vpCam.CFrame = CFrame.lookAt(Vector3.new(0.65, 0.28, -1.15), Vector3.new(0, 0.04, 0))
	vpCam.Parent = vpFrame
	vpFrame.CurrentCamera = vpCam

	local vpTag = Instance.new("TextLabel")
	vpTag.Position = UDim2.fromOffset(6, 4)
	vpTag.Size = UDim2.new(1, -12, 0, 18)
	vpTag.BackgroundTransparency = 1
	vpTag.Font = ToyTheme.Fonts.Mono
	vpTag.TextSize = 11
	vpTag.TextXAlignment = Enum.TextXAlignment.Left
	vpTag.TextColor3 = C.Gold
	vpTag.Text = "3D MODEL // VISIBLE INGAME"
	vpTag.ZIndex = 18
	vpTag.Parent = vpFrame

	local selNameLbl = Instance.new("TextLabel")
	selNameLbl.Position = UDim2.fromOffset(10, 202)
	selNameLbl.Size = UDim2.new(1, -20, 0, 24)
	selNameLbl.BackgroundTransparency = 1
	selNameLbl.Font = ToyTheme.Fonts.Pixel
	selNameLbl.TextSize = 15
	selNameLbl.TextXAlignment = Enum.TextXAlignment.Left
	selNameLbl.TextColor3 = C.Cream
	selNameLbl.Text = "CRIMSON JABBER"
	selNameLbl.ZIndex = 17
	selNameLbl.Parent = leftPane

	local selRarityLbl = Instance.new("TextLabel")
	selRarityLbl.Position = UDim2.fromOffset(10, 224)
	selRarityLbl.Size = UDim2.new(1, -20, 0, 18)
	selRarityLbl.BackgroundTransparency = 1
	selRarityLbl.Font = ToyTheme.Fonts.Mono
	selRarityLbl.TextSize = 12
	selRarityLbl.TextXAlignment = Enum.TextXAlignment.Left
	selRarityLbl.TextColor3 = C.Cyan
	selRarityLbl.Text = "COMMON | STARTER"
	selRarityLbl.ZIndex = 17
	selRarityLbl.Parent = leftPane

	local selDescLbl = Instance.new("TextLabel")
	selDescLbl.Position = UDim2.fromOffset(10, 244)
	selDescLbl.Size = UDim2.new(1, -20, 0, 44)
	selDescLbl.BackgroundTransparency = 1
	selDescLbl.Font = ToyTheme.Fonts.Mono
	selDescLbl.TextSize = 12
	selDescLbl.TextWrapped = true
	selDescLbl.TextXAlignment = Enum.TextXAlignment.Left
	selDescLbl.TextYAlignment = Enum.TextYAlignment.Top
	selDescLbl.TextColor3 = C.Cream
	selDescLbl.Text = ""
	selDescLbl.ZIndex = 17
	selDescLbl.Parent = leftPane

	local selActionBtn = Instance.new("TextButton")
	selActionBtn.Position = UDim2.fromOffset(10, 294)
	selActionBtn.Size = UDim2.fromOffset(138, 34)
	selActionBtn.Font = ToyTheme.Fonts.Pixel
	selActionBtn.TextSize = 12
	selActionBtn.TextColor3 = C.Ink
	selActionBtn.Text = "> EQUIP"
	selActionBtn.ZIndex = 17
	selActionBtn.Parent = leftPane
	ToyTheme.StylePanel(selActionBtn, C.Ink, C.Mint, 0)

	local selSellBtn = Instance.new("TextButton")
	selSellBtn.Position = UDim2.fromOffset(154, 294)
	selSellBtn.Size = UDim2.fromOffset(88, 34)
	selSellBtn.Font = ToyTheme.Fonts.Mono
	selSellBtn.TextSize = 12
	selSellBtn.TextColor3 = C.Cream
	selSellBtn.Text = "SELL"
	selSellBtn.ZIndex = 17
	selSellBtn.Parent = leftPane
	ToyTheme.StylePanel(selSellBtn, C.Alert, C.Track, 0)

	local rollBox = Instance.new("Frame")
	rollBox.Position = UDim2.fromOffset(10, 338)
	rollBox.Size = UDim2.new(1, -20, 0, 102)
	rollBox.ZIndex = 17
	rollBox.Parent = leftPane
	ToyTheme.StylePanel(rollBox, C.Gold, C.Track, 0.05)

	local pityLbl = Instance.new("TextLabel")
	pityLbl.Position = UDim2.fromOffset(8, 6)
	pityLbl.Size = UDim2.new(1, -16, 0, 18)
	pityLbl.BackgroundTransparency = 1
	pityLbl.Font = ToyTheme.Fonts.Mono
	pityLbl.TextSize = 11
	pityLbl.TextXAlignment = Enum.TextXAlignment.Left
	pityLbl.TextColor3 = C.Gold
	pityLbl.Text = "PITY: 0/20 (RARE@5 EPIC@10)"
	pityLbl.ZIndex = 18
	pityLbl.Parent = rollBox

	local rollBtn = Instance.new("TextButton")
	rollBtn.Position = UDim2.fromOffset(8, 28)
	rollBtn.Size = UDim2.new(1, -16, 0, 40)
	rollBtn.Font = ToyTheme.Fonts.Pixel
	rollBtn.TextSize = 14
	rollBtn.TextColor3 = C.Ink
	rollBtn.Text = string.format("ROLL SKIN (%d SCRAP)", FistSkinConfig.ROLL_COST)
	rollBtn.ZIndex = 18
	rollBtn.Parent = rollBox
	ToyTheme.StylePanel(rollBtn, C.Ink, C.Mint, 0)

	local rollStatusLbl = Instance.new("TextLabel")
	rollStatusLbl.Position = UDim2.fromOffset(8, 72)
	rollStatusLbl.Size = UDim2.new(1, -16, 0, 24)
	rollStatusLbl.BackgroundTransparency = 1
	rollStatusLbl.Font = ToyTheme.Fonts.Mono
	rollStatusLbl.TextSize = 11
	rollStatusLbl.TextWrapped = true
	rollStatusLbl.TextXAlignment = Enum.TextXAlignment.Left
	rollStatusLbl.TextColor3 = C.Cream
	rollStatusLbl.Text = "DUPES REFUND SCRAP!"
	rollStatusLbl.ZIndex = 18
	rollStatusLbl.Parent = rollBox

	-- Right Column: Tab 1 (Gacha Locker Grid) & Tab 2 (Scrap Shop)
	local rightContainer = Instance.new("Frame")
	rightContainer.Position = UDim2.fromOffset(274, 76)
	rightContainer.Size = UDim2.new(1, -288, 0, 450)
	rightContainer.BackgroundTransparency = 1
	rightContainer.ZIndex = 16
	rightContainer.Parent = modal

	local lockerScroll = Instance.new("ScrollingFrame")
	lockerScroll.Name = "GachaLockerScroll"
	lockerScroll.Size = UDim2.fromScale(1, 1)
	lockerScroll.BackgroundTransparency = 1
	lockerScroll.BorderSizePixel = 0
	lockerScroll.CanvasSize = UDim2.new()
	lockerScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	lockerScroll.ScrollBarThickness = 5
	lockerScroll.ScrollBarImageColor3 = C.Mint
	lockerScroll.ZIndex = 16
	lockerScroll.Parent = rightContainer

	local lockerPad = Instance.new("UIPadding")
	lockerPad.PaddingLeft = UDim.new(0, 4)
	lockerPad.PaddingRight = UDim.new(0, 10)
	lockerPad.PaddingTop = UDim.new(0, 4)
	lockerPad.PaddingBottom = UDim.new(0, 4)
	lockerPad.Parent = lockerScroll

	local lockerGrid = Instance.new("UIGridLayout")
	lockerGrid.CellSize = UDim2.fromOffset(220, 108)
	lockerGrid.CellPadding = UDim2.fromOffset(10, 10)
	lockerGrid.SortOrder = Enum.SortOrder.LayoutOrder
	lockerGrid.Parent = lockerScroll

	local shopScroll = Instance.new("ScrollingFrame")
	shopScroll.Name = "ScrapShopScroll"
	shopScroll.Size = UDim2.fromScale(1, 1)
	shopScroll.BackgroundTransparency = 1
	shopScroll.BorderSizePixel = 0
	shopScroll.CanvasSize = UDim2.new()
	shopScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	shopScroll.ScrollBarThickness = 5
	shopScroll.ScrollBarImageColor3 = C.Cyan
	shopScroll.Visible = false
	shopScroll.ZIndex = 16
	shopScroll.Parent = rightContainer

	local shopPad = Instance.new("UIPadding")
	shopPad.PaddingLeft = UDim.new(0, 4)
	shopPad.PaddingRight = UDim.new(0, 10)
	shopPad.PaddingTop = UDim.new(0, 4)
	shopPad.PaddingBottom = UDim.new(0, 4)
	shopPad.Parent = shopScroll

	local shopLayout = Instance.new("UIListLayout")
	shopLayout.Padding = UDim.new(0, 8)
	shopLayout.SortOrder = Enum.SortOrder.LayoutOrder
	shopLayout.Parent = shopScroll

	local activeTab: "Gacha" | "Shop" = "Gacha"
	local selectedSkinId: FistSkinConfig.FistSkinId = FistSkinConfig.DEFAULT_SKIN
	local isRolling = false
	local previewModel: Model? = nil
	local previewCenterOffset: CFrame = CFrame.identity
	local previewAngle = 0

	local function computeCenterOffset(model: Model): (CFrame, Vector3)
		local bboxCF, bboxSize = model:GetBoundingBox()
		return model:GetPivot():ToObjectSpace(bboxCF), bboxSize
	end

	local function getRarityColor(rarity: FistSkinConfig.SkinRarity): Color3
		local rgb = FistSkinConfig.RARITY_COLORS[rarity] or { 200, 200, 200 }
		return Color3.fromRGB(rgb[1], rgb[2], rgb[3])
	end

	local function isSkinOwned(skinId: FistSkinConfig.FistSkinId): boolean
		return skinId == FistSkinConfig.DEFAULT_SKIN or player:GetAttribute("Skin_" .. skinId) == true
	end

	local function setPreviewModel(skinId: FistSkinConfig.FistSkinId)
		if previewModel then
			previewModel:Destroy()
			previewModel = nil
		end
		previewCenterOffset = CFrame.identity
		local tmpl = FistSkinConfig.FindHead(skinId)
		if tmpl and tmpl:IsA("Model") then
			local clone = tmpl:Clone()
			for _, d in clone:GetDescendants() do
				if d:IsA("BasePart") then
					d.Anchored = true
					d.CanCollide = false
				end
			end
			clone:PivotTo(CFrame.identity)
			clone.Parent = vpWorld
			local centerOffset, bboxSize = computeCenterOffset(clone)
			previewCenterOffset = centerOffset
			previewModel = clone
			local radius = math.max(0.45, bboxSize.Magnitude * 0.5)
			local dist = (radius / math.tan(math.rad(vpCam.FieldOfView * 0.5))) * 1.25
			vpCam.CFrame = CFrame.lookAt(Vector3.new(dist * 0.52, dist * 0.24, -dist * 0.86), Vector3.zero)
			clone:PivotTo(CFrame.Angles(0, previewAngle, 0) * centerOffset:Inverse())
		end
		local def = FistSkinConfig.SKINS[skinId]
		if def then
			vpStroke.Color = getRarityColor(def.Rarity)
		end
	end

	local function createSkinBadgeIcon(parent: Instance, skinId: FistSkinConfig.FistSkinId, sizePx: number, pos: UDim2, zIdx: number)
		local def = FistSkinConfig.SKINS[skinId]
		local accentCol = if def then Color3.fromRGB(def.AccentRGB[1], def.AccentRGB[2], def.AccentRGB[3]) else C.Gold
		local box = Instance.new("Frame")
		box.Position = pos
		box.Size = UDim2.fromOffset(sizePx, sizePx)
		box.ZIndex = zIdx
		box.Parent = parent
		ToyTheme.StylePanel(box, accentCol, C.Track, 0)

		local tmpl = FistSkinConfig.FindHead(skinId)
		if tmpl and tmpl:IsA("Model") then
			local vp = Instance.new("ViewportFrame")
			vp.Size = UDim2.fromScale(1, 1)
			vp.BackgroundTransparency = 1
			vp.Ambient = Color3.fromRGB(190, 200, 225)
			vp.LightColor = Color3.fromRGB(255, 244, 220)
			vp.LightDirection = Vector3.new(-1, -1.4, -1)
			vp.ZIndex = zIdx + 1
			vp.Parent = box

			local wm = Instance.new("WorldModel")
			wm.Parent = vp

			local cam = Instance.new("Camera")
			cam.FieldOfView = 42
			cam.Parent = vp
			vp.CurrentCamera = cam

			local clone = tmpl:Clone()
			for _, d in clone:GetDescendants() do
				if d:IsA("BasePart") then
					d.Anchored = true
					d.CanCollide = false
				end
			end
			clone:PivotTo(CFrame.identity)
			clone.Parent = wm
			local centerOffset, bboxSize = computeCenterOffset(clone)
			local radius = math.max(0.42, bboxSize.Magnitude * 0.5)
			local dist = (radius / math.tan(math.rad(cam.FieldOfView * 0.5))) * 1.18
			cam.CFrame = CFrame.lookAt(Vector3.new(dist * 0.52, dist * 0.24, -dist * 0.86), Vector3.zero)
			clone:PivotTo(CFrame.Angles(0, math.rad(25), 0) * centerOffset:Inverse())
		else
			local ico = ToyTheme.MakeIcon(box, ToyTheme.Icons.Power, math.max(18, sizePx - 10), UDim2.fromScale(0.5, 0.5), zIdx + 1, accentCol)
			ico.AnchorPoint = Vector2.new(0.5, 0.5)
		end
		return box
	end

	-- Locker Cards
	local lockerCards: { [FistSkinConfig.FistSkinId]: { Card: Frame, StatusLbl: TextLabel, Btn: TextButton } } = {}
	for idx, sid in FistSkinConfig.SKIN_ORDER do
		local def = FistSkinConfig.SKINS[sid]
		local rCol = getRarityColor(def.Rarity)

		local card = Instance.new("Frame")
		card.Name = "SkinCard_" .. sid
		card.LayoutOrder = idx
		card.ZIndex = 17
		card.Parent = lockerScroll
		ToyTheme.StylePanel(card, rCol, C.Bezel, 0.06)

		createSkinBadgeIcon(card, sid, 42, UDim2.fromOffset(8, 8), 18)

		local nameLbl = Instance.new("TextLabel")
		nameLbl.Position = UDim2.fromOffset(58, 6)
		nameLbl.Size = UDim2.new(1, -66, 0, 22)
		nameLbl.BackgroundTransparency = 1
		nameLbl.Font = ToyTheme.Fonts.Pixel
		nameLbl.TextSize = 13
		nameLbl.TextXAlignment = Enum.TextXAlignment.Left
		nameLbl.TextColor3 = C.Cream
		nameLbl.Text = def.Name
		nameLbl.ZIndex = 18
		nameLbl.Parent = card

		local oddsText = if def.ShopExclusive
			then "SHOP EXCLUSIVE"
			elseif def.Weight > 0 then string.format("%s | %.1f%%", string.upper(def.Rarity), FistSkinConfig.GetOddsPercent(sid))
			else "STARTER"

		local statusLbl = Instance.new("TextLabel")
		statusLbl.Position = UDim2.fromOffset(58, 30)
		statusLbl.Size = UDim2.new(1, -66, 0, 20)
		statusLbl.BackgroundTransparency = 1
		statusLbl.Font = ToyTheme.Fonts.Mono
		statusLbl.TextSize = 12
		statusLbl.TextXAlignment = Enum.TextXAlignment.Left
		statusLbl.TextColor3 = rCol
		statusLbl.Text = oddsText
		statusLbl.ZIndex = 18
		statusLbl.Parent = card

		local btn = Instance.new("TextButton")
		btn.Position = UDim2.fromOffset(8, 62)
		btn.Size = UDim2.new(1, -16, 0, 34)
		btn.Font = ToyTheme.Fonts.Pixel
		btn.TextSize = 12
		btn.TextColor3 = C.Ink
		btn.Text = "PREVIEW"
		btn.ZIndex = 18
		btn.Parent = card
		ToyTheme.StylePanel(btn, C.Ink, C.Cyan, 0)

		btn.Activated:Connect(function()
			selectedSkinId = sid
			setPreviewModel(sid)
			ctx.PlaySound("rbxassetid://9114057128", 0.16, 1.05)
			if isSkinOwned(sid) then
				Network.EquipFistSkin.send(sid)
			elseif def.ShopCost then
				Network.BuyFistSkin.send(sid)
			end
		end)

		lockerCards[sid] = { Card = card, StatusLbl = statusLbl, Btn = btn }
	end

	-- Clean Full-Width Shop (Gamepasses 2x2 + Next-Shift Supplies 3-Col)
	local function addShopHeader(order: number, title: string, color: Color3)
		local hdr = Instance.new("TextLabel")
		hdr.LayoutOrder = order
		hdr.Size = UDim2.new(1, -4, 0, 24)
		hdr.BackgroundColor3 = C.Track
		hdr.BorderSizePixel = 0
		hdr.Font = ToyTheme.Fonts.Pixel
		hdr.TextSize = 13
		hdr.TextXAlignment = Enum.TextXAlignment.Left
		hdr.TextColor3 = color
		hdr.Text = "  " .. title
		hdr.ZIndex = 17
		hdr.Parent = shopScroll
	end

	addShopHeader(1, "> PERMANENT GAMEPASSES (ACTIVE EVERY SHIFT)", C.Gold)

	local passGridFrame = Instance.new("Frame")
	passGridFrame.LayoutOrder = 2
	passGridFrame.Size = UDim2.new(1, -4, 0, 232)
	passGridFrame.BackgroundTransparency = 1
	passGridFrame.ZIndex = 17
	passGridFrame.Parent = shopScroll

	local passGridLayout = Instance.new("UIGridLayout")
	passGridLayout.CellSize = UDim2.fromOffset(358, 110)
	passGridLayout.CellPadding = UDim2.fromOffset(10, 10)
	passGridLayout.SortOrder = Enum.SortOrder.LayoutOrder
	passGridLayout.Parent = passGridFrame

	local passButtons: { [GamePassConfig.PassKey]: { Btn: TextButton, Col: Color3, Def: GamePassConfig.GamePassDef } } = {}
	for idx, passKey in GamePassConfig.PASS_ORDER do
		local def = GamePassConfig.PASSES[passKey]
		local col = Color3.fromRGB(def.ColorRGB[1], def.ColorRGB[2], def.ColorRGB[3])
		local iconId = (ToyTheme.Icons :: { [string]: string })[def.IconKey] or ToyTheme.Icons.Power

		local card = Instance.new("Frame")
		card.Name = "GamePassCard_" .. passKey
		card.LayoutOrder = idx
		card.ZIndex = 17
		card.Parent = passGridFrame
		ToyTheme.StylePanel(card, col, C.Bezel, 0.06)

		local iconBox = Instance.new("Frame")
		iconBox.Position = UDim2.fromOffset(10, 10)
		iconBox.Size = UDim2.fromOffset(48, 48)
		iconBox.ZIndex = 18
		iconBox.Parent = card
		ToyTheme.StylePanel(iconBox, col, C.Track, 0)
		local pIcon = ToyTheme.MakeIcon(iconBox, iconId, 34, UDim2.fromScale(0.5, 0.5), 19, col)
		pIcon.AnchorPoint = Vector2.new(0.5, 0.5)

		local tLbl = Instance.new("TextLabel")
		tLbl.Position = UDim2.fromOffset(66, 8)
		tLbl.Size = UDim2.new(1, -152, 0, 20)
		tLbl.BackgroundTransparency = 1
		tLbl.Font = ToyTheme.Fonts.Pixel
		tLbl.TextSize = 14
		tLbl.TextXAlignment = Enum.TextXAlignment.Left
		tLbl.TextColor3 = col
		tLbl.Text = def.Name
		tLbl.ZIndex = 18
		tLbl.Parent = card

		local tagLbl = Instance.new("TextLabel")
		tagLbl.AnchorPoint = Vector2.new(1, 0)
		tagLbl.Position = UDim2.new(1, -10, 0, 10)
		tagLbl.Size = UDim2.fromOffset(78, 16)
		tagLbl.BackgroundTransparency = 1
		tagLbl.Font = ToyTheme.Fonts.Mono
		tagLbl.TextSize = 11
		tagLbl.TextXAlignment = Enum.TextXAlignment.Right
		tagLbl.TextColor3 = C.Gold
		tagLbl.Text = "PERMANENT"
		tagLbl.ZIndex = 18
		tagLbl.Parent = card

		local dLbl = Instance.new("TextLabel")
		dLbl.Position = UDim2.fromOffset(66, 30)
		dLbl.Size = UDim2.new(1, -76, 0, 34)
		dLbl.BackgroundTransparency = 1
		dLbl.Font = ToyTheme.Fonts.Mono
		dLbl.TextSize = 12
		dLbl.TextWrapped = true
		dLbl.TextXAlignment = Enum.TextXAlignment.Left
		dLbl.TextYAlignment = Enum.TextYAlignment.Top
		dLbl.TextColor3 = C.Cream
		dLbl.Text = def.Summary
		dLbl.ZIndex = 18
		dLbl.Parent = card

		local buyBtn = Instance.new("TextButton")
		buyBtn.AnchorPoint = Vector2.new(1, 1)
		buyBtn.Position = UDim2.new(1, -10, 1, -8)
		buyBtn.Size = UDim2.fromOffset(162, 30)
		buyBtn.Font = ToyTheme.Fonts.Pixel
		buyBtn.TextSize = 12
		buyBtn.TextColor3 = C.Ink
		buyBtn.Text = string.format("BUY R$ %d", def.PriceRobux)
		buyBtn.ZIndex = 18
		buyBtn.Parent = card
		ToyTheme.StylePanel(buyBtn, C.Ink, col, 0)

		buyBtn.Activated:Connect(function()
			ctx.PlaySound("rbxassetid://9114057128", 0.18, 1.05)
			Network.PromptGamePass.send(passKey)
		end)

		passButtons[passKey] = { Btn = buyBtn, Col = col, Def = def }
	end

	addShopHeader(10, "> NEXT-SHIFT SUPPLIES (BUY WITH LOBBY SCRAP)", C.Cyan)

	local boostGridFrame = Instance.new("Frame")
	boostGridFrame.LayoutOrder = 12
	boostGridFrame.Size = UDim2.new(1, -4, 0, 146)
	boostGridFrame.BackgroundTransparency = 1
	boostGridFrame.ZIndex = 17
	boostGridFrame.Parent = shopScroll

	local boostGridLayout = Instance.new("UIGridLayout")
	boostGridLayout.CellSize = UDim2.fromOffset(235, 140)
	boostGridLayout.CellPadding = UDim2.fromOffset(10, 8)
	boostGridLayout.SortOrder = Enum.SortOrder.LayoutOrder
	boostGridLayout.Parent = boostGridFrame

	local shopItemButtons: { [FistSkinConfig.ShopItemId]: { Btn: TextButton, StockLbl: TextLabel } } = {}
	for idx, itemId in FistSkinConfig.SHOP_ITEM_ORDER do
		local def = FistSkinConfig.SHOP_ITEMS[itemId]
		local col = Color3.fromRGB(def.ColorRGB[1], def.ColorRGB[2], def.ColorRGB[3])

		local row = Instance.new("Frame")
		row.LayoutOrder = idx
		row.ZIndex = 17
		row.Parent = boostGridFrame
		ToyTheme.StylePanel(row, col, C.Bezel, 0.06)

		local iconBox = Instance.new("Frame")
		iconBox.Position = UDim2.fromOffset(8, 8)
		iconBox.Size = UDim2.fromOffset(38, 38)
		iconBox.ZIndex = 18
		iconBox.Parent = row
		ToyTheme.StylePanel(iconBox, col, C.Track, 0)
		local itemIconId = if itemId == "ShiftFloat"
			then ToyTheme.Icons.Cash
			elseif itemId == "LuckyCharm" then ToyTheme.Icons.Magnet
			else ToyTheme.Icons.Power
		local itemIcon = ToyTheme.MakeIcon(iconBox, itemIconId, 28, UDim2.fromScale(0.5, 0.5), 19)
		itemIcon.AnchorPoint = Vector2.new(0.5, 0.5)

		local tLbl = Instance.new("TextLabel")
		tLbl.Position = UDim2.fromOffset(52, 8)
		tLbl.Size = UDim2.new(1, -60, 0, 18)
		tLbl.BackgroundTransparency = 1
		tLbl.Font = ToyTheme.Fonts.Pixel
		tLbl.TextSize = 13
		tLbl.TextXAlignment = Enum.TextXAlignment.Left
		tLbl.TextColor3 = col
		tLbl.Text = def.Name
		tLbl.ZIndex = 18
		tLbl.Parent = row

		local stockLbl = Instance.new("TextLabel")
		stockLbl.Position = UDim2.fromOffset(52, 27)
		stockLbl.Size = UDim2.new(1, -60, 0, 16)
		stockLbl.BackgroundTransparency = 1
		stockLbl.Font = ToyTheme.Fonts.Mono
		stockLbl.TextSize = 11
		stockLbl.TextXAlignment = Enum.TextXAlignment.Left
		stockLbl.TextColor3 = C.Gold
		stockLbl.Text = "STOCK: 0/" .. tostring(def.MaxStock)
		stockLbl.ZIndex = 18
		stockLbl.Parent = row

		local dLbl = Instance.new("TextLabel")
		dLbl.Position = UDim2.fromOffset(8, 52)
		dLbl.Size = UDim2.new(1, -16, 0, 44)
		dLbl.BackgroundTransparency = 1
		dLbl.Font = ToyTheme.Fonts.Mono
		dLbl.TextSize = 12
		dLbl.TextWrapped = true
		dLbl.TextXAlignment = Enum.TextXAlignment.Left
		dLbl.TextYAlignment = Enum.TextYAlignment.Top
		dLbl.TextColor3 = C.Cream
		dLbl.Text = def.Description
		dLbl.ZIndex = 18
		dLbl.Parent = row

		local buyBtn = Instance.new("TextButton")
		buyBtn.Position = UDim2.fromOffset(8, 100)
		buyBtn.Size = UDim2.new(1, -16, 0, 32)
		buyBtn.Font = ToyTheme.Fonts.Pixel
		buyBtn.TextSize = 12
		buyBtn.TextColor3 = C.Ink
		buyBtn.Text = string.format("BUY (%d)", def.Cost)
		buyBtn.ZIndex = 18
		buyBtn.Parent = row
		ToyTheme.StylePanel(buyBtn, C.Ink, C.Mint, 0)

		buyBtn.Activated:Connect(function()
			ctx.PlaySound("rbxassetid://9114057128", 0.18, 1.0)
			Network.BuyShopItem.send(itemId)
		end)

		shopItemButtons[itemId] = { Btn = buyBtn, StockLbl = stockLbl }
	end

	local function setTab(tab: "Gacha" | "Shop")
		activeTab = tab
		leftPane.Visible = (tab == "Gacha")
		rightContainer.Position = if tab == "Gacha" then UDim2.fromOffset(274, 76) else UDim2.fromOffset(14, 76)
		rightContainer.Size = if tab == "Gacha" then UDim2.new(1, -288, 0, 450) else UDim2.new(1, -28, 0, 450)
		lockerScroll.Visible = (tab == "Gacha")
		shopScroll.Visible = (tab == "Shop")
		tabGachaBtn.BackgroundColor3 = if tab == "Gacha" then C.Mint else C.Bezel
		tabGachaLbl.TextColor3 = if tab == "Gacha" then C.Ink else C.Cream
		tabGachaIcon.ImageColor3 = if tab == "Gacha" then C.Ink else C.Mint
		tabShopBtn.BackgroundColor3 = if tab == "Shop" then C.Cyan else C.Bezel
		tabShopLbl.TextColor3 = if tab == "Shop" then C.Ink else C.Cream
		tabShopIcon.ImageColor3 = if tab == "Shop" then C.Ink else C.Cyan
	end

	local function refreshUI()
		local scrap = math.floor((player:GetAttribute("LobbyScrap") :: number?) or 0)
		local pity = math.floor((player:GetAttribute("FistSkinPity") :: number?) or 0)
		local equipped = (player:GetAttribute("EquippedFistSkin") :: string?) or FistSkinConfig.DEFAULT_SKIN

		modalScrapLbl.Text = string.format("SCRAP: %d | INGAME ONLY", scrap)
		pityLbl.Text = string.format("PITY: %d/%d (RARE@%d EPIC@%d)", pity, FistSkinConfig.PITY_MYTHIC, FistSkinConfig.PITY_RARE, FistSkinConfig.PITY_EPIC)
		if not isRolling then
			rollBtn.Text = string.format("ROLL SKIN (%d SCRAP)", FistSkinConfig.ROLL_COST)
			rollBtn.BackgroundColor3 = if scrap >= FistSkinConfig.ROLL_COST then C.Mint else C.Track
			rollBtn.TextColor3 = if scrap >= FistSkinConfig.ROLL_COST then C.Ink else C.Cream
		end

		-- Selected Preview Panel
		local selDef = FistSkinConfig.SKINS[selectedSkinId] or FistSkinConfig.SKINS[FistSkinConfig.DEFAULT_SKIN]
		local selOwned = isSkinOwned(selectedSkinId)
		local selEquipped = (equipped == selectedSkinId)
		local rCol = getRarityColor(selDef.Rarity)
		selNameLbl.Text = selDef.Name
		selNameLbl.TextColor3 = rCol
		selRarityLbl.Text = string.format("%s | %s", string.upper(selDef.Rarity), if selOwned then "OWNED" elseif selDef.ShopExclusive then "SHOP EXCLUSIVE" else "GACHA")
		selRarityLbl.TextColor3 = rCol
		selDescLbl.Text = selDef.Description

		if selEquipped then
			selActionBtn.Text = "EQUIPPED"
			selActionBtn.BackgroundColor3 = C.Track
			selActionBtn.TextColor3 = C.Mint
		elseif selOwned then
			selActionBtn.Text = "> EQUIP"
			selActionBtn.BackgroundColor3 = C.Mint
			selActionBtn.TextColor3 = C.Ink
		elseif selDef.ShopCost then
			selActionBtn.Text = string.format("BUY (%d)", selDef.ShopCost)
			selActionBtn.BackgroundColor3 = if scrap >= selDef.ShopCost then C.Gold else C.Track
			selActionBtn.TextColor3 = if scrap >= selDef.ShopCost then C.Ink else C.Cream
		else
			selActionBtn.Text = "GACHA ONLY"
			selActionBtn.BackgroundColor3 = C.Track
			selActionBtn.TextColor3 = C.Border
		end

		local canSell, refund = FistSkinConfig.GetCanSellSkin(selectedSkinId, selOwned)
		selSellBtn.Visible = canSell
		if canSell then
			selSellBtn.Text = string.format("SELL +%d", refund)
		end

		-- Update Locker Cards
		for _, sid in FistSkinConfig.SKIN_ORDER do
			local refs = lockerCards[sid]
			local def = FistSkinConfig.SKINS[sid]
			if refs then
				local owned = isSkinOwned(sid)
				local isEq = (equipped == sid)
				if isEq then
					refs.Btn.Text = "EQUIPPED"
					refs.Btn.BackgroundColor3 = C.Track
					refs.Btn.TextColor3 = C.Mint
				elseif owned then
					refs.Btn.Text = "> EQUIP"
					refs.Btn.BackgroundColor3 = C.Mint
					refs.Btn.TextColor3 = C.Ink
				elseif def.ShopCost then
					refs.Btn.Text = string.format("BUY (%d)", def.ShopCost)
					refs.Btn.BackgroundColor3 = if scrap >= def.ShopCost then C.Gold else C.Track
					refs.Btn.TextColor3 = if scrap >= def.ShopCost then C.Ink else C.Cream
				else
					refs.Btn.Text = "PREVIEW"
					refs.Btn.BackgroundColor3 = C.Track
					refs.Btn.TextColor3 = C.Cyan
				end
			end
		end

		-- Update Shop Consumables
		local cashStock = math.floor((player:GetAttribute("QueuedShiftCash") :: number?) or 0)
		local luckStock = math.floor((player:GetAttribute("QueuedShiftLuck") :: number?) or 0)
		local batStock = math.floor((player:GetAttribute("QueuedShiftBattery") :: number?) or 0)
		local stockMap: { [FistSkinConfig.ShopItemId]: { Cur: number, Max: number } } = {
			ShiftFloat = { Cur = math.floor(cashStock / 150), Max = 3 },
			LuckyCharm = { Cur = luckStock, Max = 1 },
			OverchargeCell = { Cur = batStock, Max = 1 },
		}
		for _, itemId in FistSkinConfig.SHOP_ITEM_ORDER do
			local refs = shopItemButtons[itemId]
			local def = FistSkinConfig.SHOP_ITEMS[itemId]
			local st = stockMap[itemId]
			if refs and st then
				refs.StockLbl.Text = string.format("STOCK: %d/%d", st.Cur, st.Max)
				local maxed = st.Cur >= st.Max
				refs.Btn.Text = if maxed then "STOCKED" else string.format("BUY (%d)", def.Cost)
				refs.Btn.BackgroundColor3 = if maxed then C.Track elseif scrap >= def.Cost then C.Mint else C.Track
				refs.Btn.TextColor3 = if maxed then C.Mint elseif scrap >= def.Cost then C.Ink else C.Cream
			end
		end

		-- Update Gamepasses
		for _, passKey in GamePassConfig.PASS_ORDER do
			local refs = passButtons[passKey]
			if refs then
				local owned = GamePassConfig.IsOwned(player, passKey)
				if owned then
					refs.Btn.Text = "OWNED"
					refs.Btn.BackgroundColor3 = C.Track
					refs.Btn.TextColor3 = C.Mint
				elseif refs.Def.PassId <= 0 then
					refs.Btn.Text = string.format("R$ %d (SOON)", refs.Def.PriceRobux)
					refs.Btn.BackgroundColor3 = C.Track
					refs.Btn.TextColor3 = C.Gold
				else
					refs.Btn.Text = string.format("BUY R$ %d", refs.Def.PriceRobux)
					refs.Btn.BackgroundColor3 = refs.Col
					refs.Btn.TextColor3 = C.Ink
				end
			end
		end
	end

	local function setOpen(open: boolean, tab: ("Gacha" | "Shop")?)
		if open then
			ctx.CloseOtherModals()
			if tab then
				setTab(tab)
			end
			local eq = (player:GetAttribute("EquippedFistSkin") :: string?) or FistSkinConfig.DEFAULT_SKIN
			if FistSkinConfig.IsValidSkinId(eq) then
				selectedSkinId = eq :: FistSkinConfig.FistSkinId
			end
			setPreviewModel(selectedSkinId)
			refreshUI()
			ToyTheme.PlayGlitchIn(modal, UDim2.fromScale(0.5, 0.5), 0.08)
		else
			modal.Visible = false
		end
		ctx.OnVisibilityChanged()
	end

	tabGachaBtn.Activated:Connect(function()
		setTab("Gacha")
	end)
	tabShopBtn.Activated:Connect(function()
		setTab("Shop")
	end)
	closeBtn.Activated:Connect(function()
		setOpen(false)
	end)
	gachaBtn.Activated:Connect(function()
		if modal.Visible and activeTab == "Gacha" then
			setOpen(false)
		else
			setOpen(true, "Gacha")
		end
	end)
	shopBtn.Activated:Connect(function()
		if modal.Visible and activeTab == "Shop" then
			setOpen(false)
		else
			setOpen(true, "Shop")
		end
	end)

	selActionBtn.Activated:Connect(function()
		local def = FistSkinConfig.SKINS[selectedSkinId]
		if isSkinOwned(selectedSkinId) then
			Network.EquipFistSkin.send(selectedSkinId)
		elseif def and def.ShopCost then
			Network.BuyFistSkin.send(selectedSkinId)
		end
	end)

	selSellBtn.Activated:Connect(function()
		Network.SellFistSkin.send(selectedSkinId)
	end)

	local function triggerRollSkin()
		if isRolling then
			return
		end
		local scrap = (player:GetAttribute("LobbyScrap") :: number?) or 0
		if scrap < FistSkinConfig.ROLL_COST then
			ctx.PlaySound("rbxassetid://9114057128", 0.2, 0.75)
			ctx.ShowToast(string.format("Need %d Scrap to roll Fist Skin!", FistSkinConfig.ROLL_COST), true)
			return
		end
		isRolling = true
		rollBtn.Text = "ROLLING..."
		rollBtn.BackgroundColor3 = C.Amber
		rollStatusLbl.Text = "> SPINNING ARMORY CAPSULE..."
		rollStatusLbl.TextColor3 = C.Amber
		ctx.PlaySound("rbxassetid://9114057128", 0.22, 1.0)
		Network.RollFistSkin.send(nil)
		cleanup:Add(task.delay(3.5, function()
			cleanup:RemoveNoClean("FistRollTimeout")
			if isRolling then
				isRolling = false
				refreshUI()
			end
		end), true, "FistRollTimeout")
	end

	rollBtn.Activated:Connect(triggerRollSkin)

	cleanup:Add(Network.FistSkinRolled.listen(function(data)
		if not gui.Parent then
			return
		end
		cleanup:Remove("FistRollTimeout")
		local targetId = data.SkinId :: FistSkinConfig.FistSkinId
		local winDef = FistSkinConfig.SKINS[targetId]
		if not winDef then
			isRolling = false
			refreshUI()
			return
		end

		isRolling = true
		rollBtn.Text = "OPENING..."

		local pool = {}
		for _, sid in FistSkinConfig.SKIN_ORDER do
			if FistSkinConfig.SKINS[sid].Weight > 0 then
				table.insert(pool, sid)
			end
		end
		for step = 1, 10 do
			local pick = pool[((step - 1) % #pool) + 1]
			setPreviewModel(pick)
			local scanMsg = "> SCANNING: " .. FistSkinConfig.SKINS[pick].Name
			rollStatusLbl.Text = scanMsg
			ctx.PlaySound("rbxassetid://9114057128", 0.14, 0.9 + step * 0.03)
			task.wait(0.05 + step * 0.018)
			if not gui.Parent then
				return
			end
		end

		selectedSkinId = targetId
		setPreviewModel(targetId)
		local rCol = getRarityColor(winDef.Rarity)
		rollStatusLbl.TextColor3 = rCol
		if data.IsNew then
			local winMsg = string.format("UNLOCKED [%s] %s!", string.upper(winDef.Rarity), winDef.Name)
			rollStatusLbl.Text = winMsg
			ctx.ShowToast("NEW FIST SKIN: " .. winDef.Name .. "!", false)
			ctx.PlaySound("rbxassetid://6586979979", 0.28, 1.05)
		else
			local dupeMsg = string.format("DUPE %s -> +%d SCRAP!", winDef.Name, data.RefundScrap)
			rollStatusLbl.Text = dupeMsg
			ctx.ShowToast(string.format("DUPLICATE %s -> +%d SCRAP!", winDef.Name, data.RefundScrap), false)
			ctx.PlaySound("rbxassetid://134602992766192", 0.25, 1.0)
		end

		isRolling = false
		refreshUI()
	end), true)

	-- Bind attributes
	local watched = {
		"LobbyScrap",
		"FistSkinPity",
		"EquippedFistSkin",
		"QueuedShiftCash",
		"QueuedShiftLuck",
		"QueuedShiftBattery",
	}
	for _, passKey in GamePassConfig.PASS_ORDER do
		table.insert(watched, GamePassConfig.AttrName(passKey))
	end
	for _, sid in FistSkinConfig.SKIN_ORDER do
		table.insert(watched, "Skin_" .. sid)
	end
	for _, attr in watched do
		cleanup:Add(player:GetAttributeChangedSignal(attr):Connect(refreshUI))
	end

	-- Keybinds F (Gacha) / B (Shop) + E near FistStation
	cleanup:Add(UserInputService.InputBegan:Connect(function(input: InputObject, gp: boolean)
		if gp then
			return
		end
		if input.KeyCode == Enum.KeyCode.F then
			setOpen(not (modal.Visible and activeTab == "Gacha"), "Gacha")
		elseif input.KeyCode == Enum.KeyCode.B then
			setOpen(not (modal.Visible and activeTab == "Shop"), "Shop")
		elseif input.KeyCode == Enum.KeyCode.E then
			local lw = workspace:FindFirstChild("LobbyWorld")
			local fs = lw and lw:FindFirstChild("FistStation")
			local booth = fs and fs:FindFirstChild("BoothBody") :: BasePart?
			local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if booth and hrp and (hrp.Position - booth.Position).Magnitude <= 14 then
				setOpen(true, "Gacha")
			end
		end
	end))

	-- Connect FistStation ProximityPrompt + Spin 3D World Showcase & UI Viewport Preview
	cleanup:Add(task.defer(function()
		local lw = workspace:WaitForChild("LobbyWorld", 10)
		local fs = lw and lw:WaitForChild("FistStation", 10)
		if not gui.Parent then
			return
		end
		cleanup:RemoveNoClean("FistPromptWait")
		local prompt = fs and fs:FindFirstChildWhichIsA("ProximityPrompt", true)
		if prompt then
			cleanup:Add(prompt.Triggered:Connect(function()
				setOpen(true, "Gacha")
			end))
		end
	end), true, "FistPromptWait")

	local showcaseBaseCenters: { [Model]: CFrame } = {}
	local showcaseCenterOffsets: { [Model]: CFrame } = {}
	cleanup:Add(RunService.RenderStepped:Connect(function(dt: number)
		previewAngle += dt * 1.15
		if modal.Visible and previewModel then
			previewModel:PivotTo(
				CFrame.new(0, math.sin(previewAngle * 1.6) * 0.04, 0)
					* CFrame.Angles(0, previewAngle, 0)
					* previewCenterOffset:Inverse()
			)
		end

		local lw = workspace:FindFirstChild("LobbyWorld")
		local fs = lw and lw:FindFirstChild("FistStation")
		if fs then
			for _, child in fs:GetChildren() do
				if child:IsA("Model") and child:GetAttribute("SpinShowcase") == true then
					local baseCenterCF = showcaseBaseCenters[child]
					local centerOffset = showcaseCenterOffsets[child]
					if not baseCenterCF or not centerOffset then
						local offset, _ = computeCenterOffset(child)
						baseCenterCF = child:GetPivot() * offset
						centerOffset = offset
						showcaseBaseCenters[child] = baseCenterCF
						showcaseCenterOffsets[child] = centerOffset
					end
					local baseRot = baseCenterCF - baseCenterCF.Position
					local bobY = math.sin(previewAngle * 1.5) * 0.12
					local targetCenterCF = CFrame.new(baseCenterCF.Position + Vector3.new(0, bobY, 0))
						* CFrame.Angles(0, previewAngle * 0.9, 0)
						* baseRot
					child:PivotTo(targetCenterCF * centerOffset:Inverse())
				end
			end
		end
	end))

	setPreviewModel(selectedSkinId)
	refreshUI()
end

return FistArmoryController
