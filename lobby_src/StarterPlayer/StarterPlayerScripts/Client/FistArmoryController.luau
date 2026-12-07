--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local UserInputService = game:GetService("UserInputService")

local Janitor = require(ReplicatedStorage:WaitForChild("Packages"):WaitForChild("janitor"))
local Shared = ReplicatedStorage:WaitForChild("Shared")
local FistSkinConfig = require(Shared:WaitForChild("FistSkinConfig"))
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
	ToyTheme.StylePanel(modal, C.Mint, C.Bg, 0.08)
	ToyTheme.AddScanlines(modal, 24)
	ToyTheme.AddCornerTicks(modal, C.Mint, 5)
	ToyTheme.AddHeaderSlab(modal, "> ARMORY // FIST_SKINS & SCRAP_SHOP", 28)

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
	tabGachaBtn.Size = UDim2.fromOffset(210, 34)
	tabGachaBtn.Font = ToyTheme.Fonts.Pixel
	tabGachaBtn.TextSize = 13
	tabGachaBtn.Text = "FIST GACHA & LOCKER"
	tabGachaBtn.ZIndex = 16
	tabGachaBtn.Parent = tabBar
	ToyTheme.StylePanel(tabGachaBtn, C.Mint, C.Mint, 0)

	local tabShopBtn = Instance.new("TextButton")
	tabShopBtn.Position = UDim2.fromOffset(220, 0)
	tabShopBtn.Size = UDim2.fromOffset(210, 34)
	tabShopBtn.Font = ToyTheme.Fonts.Pixel
	tabShopBtn.TextSize = 13
	tabShopBtn.Text = "SCRAP SHOP (BUY/SELL)"
	tabShopBtn.ZIndex = 16
	tabShopBtn.Parent = tabBar
	ToyTheme.StylePanel(tabShopBtn, C.Border, C.Bezel, 0)

	local modalScrapLbl = Instance.new("TextLabel")
	modalScrapLbl.AnchorPoint = Vector2.new(1, 0)
	modalScrapLbl.Position = UDim2.new(1, 0, 0, 0)
	modalScrapLbl.Size = UDim2.fromOffset(280, 34)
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

	local lockerGrid = Instance.new("UIGridLayout")
	lockerGrid.CellSize = UDim2.fromOffset(228, 108)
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

	local shopLayout = Instance.new("UIListLayout")
	shopLayout.Padding = UDim.new(0, 8)
	shopLayout.SortOrder = Enum.SortOrder.LayoutOrder
	shopLayout.Parent = shopScroll

	local activeTab: "Gacha" | "Shop" = "Gacha"
	local selectedSkinId: FistSkinConfig.FistSkinId = FistSkinConfig.DEFAULT_SKIN
	local isRolling = false
	local previewModel: Model? = nil
	local previewAngle = 0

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
		local folder = ReplicatedStorage:FindFirstChild("FistSkinModels")
		local tmpl = if folder then folder:FindFirstChild(skinId) else nil
		if tmpl and tmpl:IsA("Model") then
			local clone = tmpl:Clone()
			for _, d in clone:GetDescendants() do
				if d:IsA("BasePart") then
					d.Anchored = true
					d.CanCollide = false
				end
			end
			clone.Parent = vpWorld
			previewModel = clone
		end
		local def = FistSkinConfig.SKINS[skinId]
		if def then
			vpStroke.Color = getRarityColor(def.Rarity)
		end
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

		local swatch = Instance.new("Frame")
		swatch.Position = UDim2.fromOffset(8, 8)
		swatch.Size = UDim2.fromOffset(22, 22)
		swatch.BackgroundColor3 = Color3.fromRGB(def.AccentRGB[1], def.AccentRGB[2], def.AccentRGB[3])
		swatch.BorderSizePixel = 0
		swatch.ZIndex = 18
		swatch.Parent = card

		local nameLbl = Instance.new("TextLabel")
		nameLbl.Position = UDim2.fromOffset(36, 6)
		nameLbl.Size = UDim2.new(1, -44, 0, 22)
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
		statusLbl.Position = UDim2.fromOffset(8, 32)
		statusLbl.Size = UDim2.new(1, -16, 0, 22)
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

	-- Shop Sections (Supply Items + Direct Skins + Sell Owned)
	local function addShopHeader(order: number, title: string, color: Color3)
		local hdr = Instance.new("TextLabel")
		hdr.LayoutOrder = order
		hdr.Size = UDim2.new(1, -8, 0, 24)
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

	addShopHeader(0, "> FIST SKIN GACHA CAPSULE (ROLL IN SHOP!)", C.Mint)

	local shopGachaCard = Instance.new("Frame")
	shopGachaCard.LayoutOrder = 2
	shopGachaCard.Size = UDim2.new(1, -8, 0, 82)
	shopGachaCard.ZIndex = 17
	shopGachaCard.Parent = shopScroll
	ToyTheme.StylePanel(shopGachaCard, C.Mint, Color3.fromRGB(22, 42, 34), 0.06)

	local shopGachaTitle = Instance.new("TextLabel")
	shopGachaTitle.Position = UDim2.fromOffset(10, 8)
	shopGachaTitle.Size = UDim2.new(1, -172, 0, 22)
	shopGachaTitle.BackgroundTransparency = 1
	shopGachaTitle.Font = ToyTheme.Fonts.Pixel
	shopGachaTitle.TextSize = 15
	shopGachaTitle.TextXAlignment = Enum.TextXAlignment.Left
	shopGachaTitle.TextColor3 = C.Mint
	shopGachaTitle.Text = "SUMMON FIST SKIN CRATE"
	shopGachaTitle.ZIndex = 18
	shopGachaTitle.Parent = shopGachaCard

	local shopRollStatusLbl = Instance.new("TextLabel")
	shopRollStatusLbl.Position = UDim2.fromOffset(10, 32)
	shopRollStatusLbl.Size = UDim2.new(1, -172, 0, 42)
	shopRollStatusLbl.BackgroundTransparency = 1
	shopRollStatusLbl.Font = ToyTheme.Fonts.Mono
	shopRollStatusLbl.TextSize = 12
	shopRollStatusLbl.TextWrapped = true
	shopRollStatusLbl.TextXAlignment = Enum.TextXAlignment.Left
	shopRollStatusLbl.TextYAlignment = Enum.TextYAlignment.Top
	shopRollStatusLbl.TextColor3 = C.Cream
	shopRollStatusLbl.Text = "ROLL RANDOM SKIN (COMMON -> MYTHIC) | PITY 0/20"
	shopRollStatusLbl.ZIndex = 18
	shopRollStatusLbl.Parent = shopGachaCard

	local shopRollBtn = Instance.new("TextButton")
	shopRollBtn.AnchorPoint = Vector2.new(1, 0.5)
	shopRollBtn.Position = UDim2.new(1, -10, 0.5, 0)
	shopRollBtn.Size = UDim2.fromOffset(146, 54)
	shopRollBtn.Font = ToyTheme.Fonts.Pixel
	shopRollBtn.TextSize = 13
	shopRollBtn.TextColor3 = C.Ink
	shopRollBtn.Text = string.format("ROLL (%d)", FistSkinConfig.ROLL_COST)
	shopRollBtn.ZIndex = 18
	shopRollBtn.Parent = shopGachaCard
	ToyTheme.StylePanel(shopRollBtn, C.Ink, C.Mint, 0)

	addShopHeader(5, "> NEXT-SHIFT SUPPLIES (USE LOBBY SCRAP)", C.Gold)

	local shopItemButtons: { [FistSkinConfig.ShopItemId]: { Btn: TextButton, StockLbl: TextLabel } } = {}
	for idx, itemId in FistSkinConfig.SHOP_ITEM_ORDER do
		local def = FistSkinConfig.SHOP_ITEMS[itemId]
		local col = Color3.fromRGB(def.ColorRGB[1], def.ColorRGB[2], def.ColorRGB[3])

		local row = Instance.new("Frame")
		row.LayoutOrder = 10 + idx
		row.Size = UDim2.new(1, -8, 0, 68)
		row.ZIndex = 17
		row.Parent = shopScroll
		ToyTheme.StylePanel(row, col, C.Bezel, 0.06)

		local tLbl = Instance.new("TextLabel")
		tLbl.Position = UDim2.fromOffset(10, 6)
		tLbl.Size = UDim2.new(1, -150, 0, 22)
		tLbl.BackgroundTransparency = 1
		tLbl.Font = ToyTheme.Fonts.Pixel
		tLbl.TextSize = 14
		tLbl.TextXAlignment = Enum.TextXAlignment.Left
		tLbl.TextColor3 = col
		tLbl.Text = string.format("%s [%s]", def.Name, def.Tag)
		tLbl.ZIndex = 18
		tLbl.Parent = row

		local dLbl = Instance.new("TextLabel")
		dLbl.Position = UDim2.fromOffset(10, 28)
		dLbl.Size = UDim2.new(1, -150, 0, 34)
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

		local stockLbl = Instance.new("TextLabel")
		stockLbl.AnchorPoint = Vector2.new(1, 0)
		stockLbl.Position = UDim2.new(1, -10, 0, 6)
		stockLbl.Size = UDim2.fromOffset(124, 18)
		stockLbl.BackgroundTransparency = 1
		stockLbl.Font = ToyTheme.Fonts.Mono
		stockLbl.TextSize = 11
		stockLbl.TextXAlignment = Enum.TextXAlignment.Right
		stockLbl.TextColor3 = C.Gold
		stockLbl.Text = "STOCK: 0/" .. tostring(def.MaxStock)
		stockLbl.ZIndex = 18
		stockLbl.Parent = row

		local buyBtn = Instance.new("TextButton")
		buyBtn.AnchorPoint = Vector2.new(1, 0)
		buyBtn.Position = UDim2.new(1, -10, 0, 28)
		buyBtn.Size = UDim2.fromOffset(124, 32)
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

	addShopHeader(30, "> DIRECT ARMORY STORE (BUY FIST SKINS)", C.Cyan)

	local directSkinButtons: { [FistSkinConfig.FistSkinId]: TextButton } = {}
	for idx, sid in FistSkinConfig.SKIN_ORDER do
		local def = FistSkinConfig.SKINS[sid]
		if def.ShopCost then
			local rCol = getRarityColor(def.Rarity)
			local row = Instance.new("Frame")
			row.LayoutOrder = 40 + idx
			row.Size = UDim2.new(1, -8, 0, 60)
			row.ZIndex = 17
			row.Parent = shopScroll
			ToyTheme.StylePanel(row, rCol, C.Bezel, 0.06)

			local tLbl = Instance.new("TextLabel")
			tLbl.Position = UDim2.fromOffset(10, 6)
			tLbl.Size = UDim2.new(1, -210, 0, 22)
			tLbl.BackgroundTransparency = 1
			tLbl.Font = ToyTheme.Fonts.Pixel
			tLbl.TextSize = 14
			tLbl.TextXAlignment = Enum.TextXAlignment.Left
			tLbl.TextColor3 = rCol
			tLbl.Text = if def.ShopExclusive then def.Name .. " [EXCLUSIVE]" else def.Name
			tLbl.ZIndex = 18
			tLbl.Parent = row

			local dLbl = Instance.new("TextLabel")
			dLbl.Position = UDim2.fromOffset(10, 28)
			dLbl.Size = UDim2.new(1, -210, 0, 26)
			dLbl.BackgroundTransparency = 1
			dLbl.Font = ToyTheme.Fonts.Mono
			dLbl.TextSize = 11
			dLbl.TextWrapped = true
			dLbl.TextXAlignment = Enum.TextXAlignment.Left
			dLbl.TextColor3 = C.Cream
			dLbl.Text = def.Description
			dLbl.ZIndex = 18
			dLbl.Parent = row

			local viewBtn = Instance.new("TextButton")
			viewBtn.AnchorPoint = Vector2.new(1, 0.5)
			viewBtn.Position = UDim2.new(1, -134, 0.5, 0)
			viewBtn.Size = UDim2.fromOffset(60, 34)
			viewBtn.Font = ToyTheme.Fonts.Mono
			viewBtn.TextSize = 11
			viewBtn.TextColor3 = C.Cream
			viewBtn.Text = "3D"
			viewBtn.ZIndex = 18
			viewBtn.Parent = row
			ToyTheme.StylePanel(viewBtn, C.Border, C.Track, 0)
			viewBtn.Activated:Connect(function()
				selectedSkinId = sid
				setPreviewModel(sid)
			end)

			local buyBtn = Instance.new("TextButton")
			buyBtn.AnchorPoint = Vector2.new(1, 0.5)
			buyBtn.Position = UDim2.new(1, -10, 0.5, 0)
			buyBtn.Size = UDim2.fromOffset(118, 34)
			buyBtn.Font = ToyTheme.Fonts.Pixel
			buyBtn.TextSize = 12
			buyBtn.TextColor3 = C.Ink
			buyBtn.Text = string.format("BUY (%d)", def.ShopCost)
			buyBtn.ZIndex = 18
			buyBtn.Parent = row
			ToyTheme.StylePanel(buyBtn, C.Ink, C.Gold, 0)
			buyBtn.Activated:Connect(function()
				selectedSkinId = sid
				setPreviewModel(sid)
				ctx.PlaySound("rbxassetid://9114057128", 0.18, 1.0)
				Network.BuyFistSkin.send(sid)
			end)

			directSkinButtons[sid] = buyBtn
		end
	end

	addShopHeader(70, "> SALVAGE COUNTER (SELL OWNED SKINS FOR SCRAP)", C.Alert)

	local sellRows: { [FistSkinConfig.FistSkinId]: { Row: Frame, Btn: TextButton } } = {}
	for idx, sid in FistSkinConfig.SKIN_ORDER do
		local def = FistSkinConfig.SKINS[sid]
		if def.SalvageScrap > 0 then
			local rCol = getRarityColor(def.Rarity)
			local row = Instance.new("Frame")
			row.LayoutOrder = 80 + idx
			row.Size = UDim2.new(1, -8, 0, 50)
			row.ZIndex = 17
			row.Parent = shopScroll
			ToyTheme.StylePanel(row, rCol, C.Bezel, 0.06)

			local tLbl = Instance.new("TextLabel")
			tLbl.Position = UDim2.fromOffset(10, 14)
			tLbl.Size = UDim2.new(1, -150, 0, 22)
			tLbl.BackgroundTransparency = 1
			tLbl.Font = ToyTheme.Fonts.Pixel
			tLbl.TextSize = 13
			tLbl.TextXAlignment = Enum.TextXAlignment.Left
			tLbl.TextColor3 = rCol
			tLbl.Text = string.format("%s (%s)", def.Name, string.upper(def.Rarity))
			tLbl.ZIndex = 18
			tLbl.Parent = row

			local sellBtn = Instance.new("TextButton")
			sellBtn.AnchorPoint = Vector2.new(1, 0.5)
			sellBtn.Position = UDim2.new(1, -10, 0.5, 0)
			sellBtn.Size = UDim2.fromOffset(124, 32)
			sellBtn.Font = ToyTheme.Fonts.Pixel
			sellBtn.TextSize = 12
			sellBtn.TextColor3 = C.Cream
			sellBtn.Text = string.format("SELL +%d", def.SalvageScrap)
			sellBtn.ZIndex = 18
			sellBtn.Parent = row
			ToyTheme.StylePanel(sellBtn, C.Alert, C.Track, 0)
			sellBtn.Activated:Connect(function()
				ctx.PlaySound("rbxassetid://9114057128", 0.18, 0.85)
				Network.SellFistSkin.send(sid)
			end)

			sellRows[sid] = { Row = row, Btn = sellBtn }
		end
	end

	local function setTab(tab: "Gacha" | "Shop")
		activeTab = tab
		lockerScroll.Visible = (tab == "Gacha")
		shopScroll.Visible = (tab == "Shop")
		tabGachaBtn.BackgroundColor3 = if tab == "Gacha" then C.Mint else C.Bezel
		tabGachaBtn.TextColor3 = if tab == "Gacha" then C.Ink else C.Cream
		tabShopBtn.BackgroundColor3 = if tab == "Shop" then C.Cyan else C.Bezel
		tabShopBtn.TextColor3 = if tab == "Shop" then C.Ink else C.Cream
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
			shopRollBtn.Text = string.format("ROLL (%d)", FistSkinConfig.ROLL_COST)
			shopRollBtn.BackgroundColor3 = if scrap >= FistSkinConfig.ROLL_COST then C.Mint else C.Track
			shopRollBtn.TextColor3 = if scrap >= FistSkinConfig.ROLL_COST then C.Ink else C.Cream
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

		-- Update Direct Skin Buttons & Sell Rows
		for sid, btn in directSkinButtons do
			local def = FistSkinConfig.SKINS[sid]
			local owned = isSkinOwned(sid)
			if equipped == sid then
				btn.Text = "EQUIPPED"
				btn.BackgroundColor3 = C.Track
				btn.TextColor3 = C.Mint
			elseif owned then
				btn.Text = "> EQUIP"
				btn.BackgroundColor3 = C.Mint
				btn.TextColor3 = C.Ink
			elseif def.ShopCost then
				btn.Text = string.format("BUY (%d)", def.ShopCost)
				btn.BackgroundColor3 = if scrap >= def.ShopCost then C.Gold else C.Track
				btn.TextColor3 = if scrap >= def.ShopCost then C.Ink else C.Cream
			end
		end

		for sid, refs in sellRows do
			refs.Row.Visible = isSkinOwned(sid)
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
		shopRollBtn.Text = "ROLLING..."
		shopRollBtn.BackgroundColor3 = C.Amber
		rollStatusLbl.Text = "> SPINNING ARMORY CAPSULE..."
		rollStatusLbl.TextColor3 = C.Amber
		shopRollStatusLbl.Text = "> SPINNING ARMORY CAPSULE..."
		shopRollStatusLbl.TextColor3 = C.Amber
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
	shopRollBtn.Activated:Connect(triggerRollSkin)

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
		shopRollBtn.Text = "OPENING..."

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
			shopRollStatusLbl.Text = scanMsg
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
		shopRollStatusLbl.TextColor3 = rCol
		if data.IsNew then
			local winMsg = string.format("UNLOCKED [%s] %s!", string.upper(winDef.Rarity), winDef.Name)
			rollStatusLbl.Text = winMsg
			shopRollStatusLbl.Text = winMsg .. " (EQUIPPED)"
			ctx.ShowToast("NEW FIST SKIN: " .. winDef.Name .. "!", false)
			ctx.PlaySound("rbxassetid://6586979979", 0.28, 1.05)
		else
			local dupeMsg = string.format("DUPE %s -> +%d SCRAP!", winDef.Name, data.RefundScrap)
			rollStatusLbl.Text = dupeMsg
			shopRollStatusLbl.Text = dupeMsg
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

	local showcaseBasePivots: { [Model]: CFrame } = {}
	cleanup:Add(RunService.RenderStepped:Connect(function(dt: number)
		previewAngle += dt * 1.15
		if modal.Visible and previewModel then
			previewModel:PivotTo(CFrame.new(0, math.sin(previewAngle * 1.6) * 0.04, 0) * CFrame.Angles(0, previewAngle, 0))
		end

		local lw = workspace:FindFirstChild("LobbyWorld")
		local fs = lw and lw:FindFirstChild("FistStation")
		if fs then
			for _, child in fs:GetChildren() do
				if child:IsA("Model") and child:GetAttribute("SpinShowcase") == true then
					local baseCF = showcaseBasePivots[child]
					if not baseCF then
						baseCF = child:GetPivot()
						showcaseBasePivots[child] = baseCF
					end
					child:PivotTo(baseCF * CFrame.new(0, math.sin(previewAngle * 1.5) * 0.12, 0) * CFrame.Angles(0, previewAngle * 0.9, 0))
				end
			end
		end
	end))

	setPreviewModel(selectedSkinId)
	refreshUI()
end

return FistArmoryController
