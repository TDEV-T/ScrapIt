--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Packages = ReplicatedStorage:WaitForChild("Packages")
local Vide = require(Packages:WaitForChild("vide"))

local Shared = ReplicatedStorage:WaitForChild("Shared")
local FistSkinConfig = require(Shared:WaitForChild("FistSkinConfig"))
local GamePassConfig = require(Shared:WaitForChild("GamePassConfig"))
local LobbyVideTheme = require(Shared:WaitForChild("LobbyVideTheme"))
local Network = require(Shared:WaitForChild("Network"))

local create = Vide.create
local source = Vide.source
local effect = Vide.effect
local cleanup = Vide.cleanup
local action = Vide.action

export type ArmoryTab = "Gacha" | "Shop"

export type ArmoryProps = {
	Open: () -> boolean,
	ActiveTab: () -> ArmoryTab,
	SetTab: (ArmoryTab) -> (),
	OnClose: () -> (),
	Viewport: LobbyVideTheme.ViewportState,
	ShowToast: (msg: string, isError: boolean) -> (),
	PlaySound: (soundId: string, volume: number, speed: number?) -> (),
}

local localPlayer = Players.LocalPlayer
local C = LobbyVideTheme.Colors

local function computeCenterOffset(model: Model): (CFrame, Vector3)
	local bboxCF, bboxSize = model:GetBoundingBox()
	return model:GetPivot():ToObjectSpace(bboxCF), bboxSize
end

local function getRarityColor(rarity: FistSkinConfig.SkinRarity): Color3
	local rgb = FistSkinConfig.RARITY_COLORS[rarity] or { 200, 200, 200 }
	return Color3.fromRGB(rgb[1], rgb[2], rgb[3])
end

local function StaticSkinBadge(skinId: FistSkinConfig.FistSkinId, sizePx: number, pos: UDim2, zIdx: number): Frame
	local def = FistSkinConfig.SKINS[skinId]
	local accentCol = if def then Color3.fromRGB(def.AccentRGB[1], def.AccentRGB[2], def.AccentRGB[3]) else C.Gold
	local tmpl = FistSkinConfig.FindHead(skinId)

	local preview: Instance
	if tmpl and tmpl:IsA("Model") then
		preview = create("ViewportFrame")({
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Ambient = Color3.fromRGB(190, 200, 225),
			LightColor = Color3.fromRGB(255, 244, 220),
			LightDirection = Vector3.new(-1, -1.4, -1),
			ZIndex = zIdx + 1,
			action(function(vpInst: Instance)
				local vp = vpInst :: ViewportFrame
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
			end),
		})
	else
		preview = LobbyVideTheme.PixelIcon({
			Image = LobbyVideTheme.Icons.Power,
			Size = math.max(18, sizePx - 10),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			ImageColor3 = accentCol,
			ZIndex = zIdx + 1,
		})
	end

	return LobbyVideTheme.TerminalPanel({
		Position = pos,
		Size = UDim2.fromOffset(sizePx, sizePx),
		ZIndex = zIdx,
		StrokeColor = accentCol,
		BgColor = C.Track,
		BgTransparency = 0,
		Children = { preview },
	})
end

return function(props: ArmoryProps): Frame
	local eqSkinAttr = LobbyVideTheme.useAttribute(localPlayer, "EquippedFistSkin", FistSkinConfig.DEFAULT_SKIN)
	local scrapAttr = LobbyVideTheme.useAttribute(localPlayer, "LobbyScrap", 0)
	local pityAttr = LobbyVideTheme.useAttribute(localPlayer, "FistSkinPity", 0)
	local queuedCashAttr = LobbyVideTheme.useAttribute(localPlayer, "QueuedShiftCash", 0)
	local queuedLuckAttr = LobbyVideTheme.useAttribute(localPlayer, "QueuedShiftLuck", 0)
	local queuedBatAttr = LobbyVideTheme.useAttribute(localPlayer, "QueuedShiftBattery", 0)

	local initEq = tostring(eqSkinAttr())
	local selectedSkin = source(
		if FistSkinConfig.IsValidSkinId(initEq) then (initEq :: FistSkinConfig.FistSkinId) else FistSkinConfig.DEFAULT_SKIN
	)
	local previewSkin = source(selectedSkin())
	local isRolling = source(false)
	local rollStatusText = source("DUPES REFUND SCRAP!")
	local rollStatusCol = source(C.Cream)

	local function scrapCount(): number
		return tonumber(scrapAttr()) or 0
	end

	local function equippedSkinId(): FistSkinConfig.FistSkinId
		local s = tostring(eqSkinAttr())
		return if FistSkinConfig.IsValidSkinId(s) then (s :: FistSkinConfig.FistSkinId) else FistSkinConfig.DEFAULT_SKIN
	end

	local skinOwnedAttrs: { [FistSkinConfig.FistSkinId]: () -> any } = {}
	for _, sid in FistSkinConfig.SKIN_ORDER do
		skinOwnedAttrs[sid] = LobbyVideTheme.useAttribute(localPlayer, "Skin_" .. sid, nil :: any)
	end
	local function isSkinOwned(sid: FistSkinConfig.FistSkinId): boolean
		local fn = skinOwnedAttrs[sid]
		if fn then
			fn()
		end
		return sid == FistSkinConfig.DEFAULT_SKIN or localPlayer:GetAttribute("Skin_" .. sid) == true
	end

	-- 3D Viewport preview spin + world FistStation SpinShowcase
	local modalRef: Frame? = nil
	local vpWorldRef: WorldModel? = nil
	local vpCamRef: Camera? = nil
	local previewModel: Model? = nil
	local previewCenterOffset = CFrame.identity
	local previewAngle = 0
	local rollTimeoutThread: thread? = nil

	local function loadPreviewModel(skinId: FistSkinConfig.FistSkinId)
		if previewModel then
			previewModel:Destroy()
			previewModel = nil
		end
		previewCenterOffset = CFrame.identity
		local wm = vpWorldRef
		local cam = vpCamRef
		if not wm or not cam then
			return
		end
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
			clone.Parent = wm
			local centerOffset, bboxSize = computeCenterOffset(clone)
			previewCenterOffset = centerOffset
			previewModel = clone
			local radius = math.max(0.45, bboxSize.Magnitude * 0.5)
			local dist = (radius / math.tan(math.rad(cam.FieldOfView * 0.5))) * 1.25
			cam.CFrame = CFrame.lookAt(Vector3.new(dist * 0.52, dist * 0.24, -dist * 0.86), Vector3.zero)
			clone:PivotTo(CFrame.Angles(0, previewAngle, 0) * centerOffset:Inverse())
		end
	end

	effect(function()
		local sid = previewSkin()
		loadPreviewModel(sid)
	end)

	local wasOpen = false
	effect(function()
		local open = props.Open()
		if open and not wasOpen and modalRef then
			local eq = equippedSkinId()
			selectedSkin(eq)
			previewSkin(eq)
			LobbyVideTheme.PlayGlitchIn(modalRef, UDim2.fromScale(0.5, 0.5), 0.08)
		end
		wasOpen = open
	end)

	local showcaseBaseCenters: { [Model]: CFrame } = {}
	local showcaseCenterOffsets: { [Model]: CFrame } = {}
	local renderConn = RunService.RenderStepped:Connect(function(dt: number)
		previewAngle += dt * 1.15
		if props.Open() and previewModel then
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
						local offset = computeCenterOffset(child)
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
	end)

	local rolledConn = Network.FistSkinRolled.listen(function(data)
		if rollTimeoutThread then
			task.cancel(rollTimeoutThread)
			rollTimeoutThread = nil
		end
		local targetId = data.SkinId :: FistSkinConfig.FistSkinId
		local winDef = FistSkinConfig.SKINS[targetId]
		if not winDef then
			isRolling(false)
			return
		end

		isRolling(true)
		local pool = {}
		for _, sid in FistSkinConfig.SKIN_ORDER do
			if FistSkinConfig.SKINS[sid].Weight > 0 then
				table.insert(pool, sid)
			end
		end
		for step = 1, 10 do
			local pick = pool[((step - 1) % #pool) + 1]
			previewSkin(pick)
			rollStatusText("> SCANNING: " .. FistSkinConfig.SKINS[pick].Name)
			props.PlaySound("rbxassetid://9114057128", 0.14, 0.9 + step * 0.03)
			task.wait(0.05 + step * 0.018)
		end

		selectedSkin(targetId)
		previewSkin(targetId)
		rollStatusCol(getRarityColor(winDef.Rarity))
		if data.IsNew then
			rollStatusText(string.format("UNLOCKED [%s] %s!", string.upper(winDef.Rarity), winDef.Name))
			props.ShowToast("NEW FIST SKIN: " .. winDef.Name .. "!", false)
			props.PlaySound("rbxassetid://6586979979", 0.28, 1.05)
		else
			rollStatusText(string.format("DUPE %s -> +%d SCRAP!", winDef.Name, data.RefundScrap))
			props.ShowToast(string.format("DUPLICATE %s -> +%d SCRAP!", winDef.Name, data.RefundScrap), false)
			props.PlaySound("rbxassetid://134602992766192", 0.25, 1.0)
		end
		isRolling(false)
	end)

	cleanup(function()
		renderConn:Disconnect()
		rolledConn()
		if rollTimeoutThread then
			task.cancel(rollTimeoutThread)
			rollTimeoutThread = nil
		end
		if previewModel then
			previewModel:Destroy()
			previewModel = nil
		end
	end)

	-- Locker Skin Cards
	local lockerChildren: { any } = {}
	for idx, sid in FistSkinConfig.SKIN_ORDER do
		local def = FistSkinConfig.SKINS[sid]
		local rCol = getRarityColor(def.Rarity)
		local oddsText = if def.ShopExclusive
			then "SHOP EXCLUSIVE"
			elseif def.Weight > 0 then string.format("%s | %.1f%%", string.upper(def.Rarity), FistSkinConfig.GetOddsPercent(sid))
			else "STARTER"

		table.insert(lockerChildren, LobbyVideTheme.TerminalPanel({
			Name = "SkinCard_" .. sid,
			LayoutOrder = idx,
			Size = UDim2.fromOffset(220, 108),
			ZIndex = 17,
			StrokeColor = rCol,
			BgColor = C.Bezel,
			BgTransparency = 0.06,
			Children = {
				StaticSkinBadge(sid, 42, UDim2.fromOffset(8, 8), 18),
				create("TextLabel")({
					Position = UDim2.fromOffset(58, 6),
					Size = UDim2.new(1, -66, 0, 22),
					BackgroundTransparency = 1,
					Font = LobbyVideTheme.Fonts.Pixel,
					TextSize = 13,
					TextXAlignment = Enum.TextXAlignment.Left,
					TextColor3 = C.Cream,
					Text = def.Name,
					ZIndex = 18,
				}),
				create("TextLabel")({
					Position = UDim2.fromOffset(58, 30),
					Size = UDim2.new(1, -66, 0, 20),
					BackgroundTransparency = 1,
					Font = LobbyVideTheme.Fonts.Mono,
					TextSize = 12,
					TextXAlignment = Enum.TextXAlignment.Left,
					TextColor3 = rCol,
					Text = oddsText,
					ZIndex = 18,
				}),
				LobbyVideTheme.TerminalButton({
					Position = UDim2.fromOffset(8, 62),
					Size = UDim2.new(1, -16, 0, 34),
					Font = LobbyVideTheme.Fonts.Pixel,
					TextSize = 12,
					ZIndex = 18,
					Text = function()
						if equippedSkinId() == sid then
							return "EQUIPPED"
						elseif isSkinOwned(sid) then
							return "> EQUIP"
						elseif def.ShopCost then
							return string.format("BUY (%d)", def.ShopCost)
						end
						return "PREVIEW"
					end,
					BackgroundColor3 = function()
						if equippedSkinId() == sid then
							return C.Track
						elseif isSkinOwned(sid) then
							return C.Mint
						elseif def.ShopCost then
							return if scrapCount() >= def.ShopCost then C.Gold else C.Track
						end
						return C.Track
					end,
					TextColor3 = function()
						if equippedSkinId() == sid then
							return C.Mint
						elseif isSkinOwned(sid) then
							return C.Ink
						elseif def.ShopCost then
							return if scrapCount() >= def.ShopCost then C.Ink else C.Cream
						end
						return C.Cyan
					end,
					Activated = function()
						selectedSkin(sid)
						previewSkin(sid)
						props.PlaySound("rbxassetid://9114057128", 0.16, 1.05)
						if isSkinOwned(sid) then
							Network.EquipFistSkin.send(sid)
						elseif def.ShopCost then
							Network.BuyFistSkin.send(sid)
						end
					end,
				}),
			},
		}))
	end

	-- Pass Grid Children (2x2)
	local passCards: { any } = {}
	for idx, passKey in GamePassConfig.PASS_ORDER do
		local def = GamePassConfig.PASSES[passKey]
		local col = Color3.fromRGB(def.ColorRGB[1], def.ColorRGB[2], def.ColorRGB[3])
		local iconId = (LobbyVideTheme.Icons :: { [string]: string })[def.IconKey] or LobbyVideTheme.Icons.Power
		local passAttr = LobbyVideTheme.useAttribute(localPlayer, GamePassConfig.AttrName(passKey), nil :: any)

		local function isPassOwned(): boolean
			passAttr()
			return GamePassConfig.IsOwned(localPlayer, passKey)
		end

		table.insert(passCards, LobbyVideTheme.TerminalPanel({
			Name = "GamePassCard_" .. passKey,
			LayoutOrder = idx,
			Size = UDim2.fromOffset(358, 110),
			ZIndex = 17,
			StrokeColor = col,
			BgColor = C.Bezel,
			BgTransparency = 0.06,
			Children = {
				LobbyVideTheme.TerminalPanel({
					Position = UDim2.fromOffset(10, 10),
					Size = UDim2.fromOffset(48, 48),
					ZIndex = 18,
					StrokeColor = col,
					BgColor = C.Track,
					BgTransparency = 0,
					Children = {
						LobbyVideTheme.PixelIcon({
							Image = iconId,
							Size = 34,
							AnchorPoint = Vector2.new(0.5, 0.5),
							Position = UDim2.fromScale(0.5, 0.5),
							ImageColor3 = col,
							ZIndex = 19,
						}),
					},
				}),
				create("TextLabel")({
					Position = UDim2.fromOffset(66, 8),
					Size = UDim2.new(1, -152, 0, 20),
					BackgroundTransparency = 1,
					Font = LobbyVideTheme.Fonts.Pixel,
					TextSize = 14,
					TextXAlignment = Enum.TextXAlignment.Left,
					TextColor3 = col,
					Text = def.Name,
					ZIndex = 18,
				}),
				create("TextLabel")({
					AnchorPoint = Vector2.new(1, 0),
					Position = UDim2.new(1, -10, 0, 10),
					Size = UDim2.fromOffset(78, 16),
					BackgroundTransparency = 1,
					Font = LobbyVideTheme.Fonts.Mono,
					TextSize = 11,
					TextXAlignment = Enum.TextXAlignment.Right,
					TextColor3 = C.Gold,
					Text = "PERMANENT",
					ZIndex = 18,
				}),
				create("TextLabel")({
					Position = UDim2.fromOffset(66, 30),
					Size = UDim2.new(1, -76, 0, 34),
					BackgroundTransparency = 1,
					Font = LobbyVideTheme.Fonts.Mono,
					TextSize = 12,
					TextWrapped = true,
					TextXAlignment = Enum.TextXAlignment.Left,
					TextYAlignment = Enum.TextYAlignment.Top,
					TextColor3 = C.Cream,
					Text = def.Summary,
					ZIndex = 18,
				}),
				LobbyVideTheme.TerminalButton({
					AnchorPoint = Vector2.new(1, 1),
					Position = UDim2.new(1, -10, 1, -8),
					Size = UDim2.fromOffset(162, 30),
					Font = LobbyVideTheme.Fonts.Pixel,
					TextSize = 12,
					ZIndex = 18,
					Text = function()
						if isPassOwned() then
							return "OWNED"
						elseif def.PassId <= 0 then
							return string.format("R$ %d (SOON)", def.PriceRobux)
						end
						return string.format("BUY R$ %d", def.PriceRobux)
					end,
					BackgroundColor3 = function()
						return if isPassOwned() or def.PassId <= 0 then C.Track else col
					end,
					TextColor3 = function()
						if isPassOwned() then
							return C.Mint
						elseif def.PassId <= 0 then
							return C.Gold
						end
						return C.Ink
					end,
					Activated = function()
						props.PlaySound("rbxassetid://9114057128", 0.18, 1.05)
						Network.PromptGamePass.send(passKey)
					end,
				}),
			},
		}))
	end

	-- Supply Boost Cards (3-col)
	local supplyCards: { any } = {}
	for idx, itemId in FistSkinConfig.SHOP_ITEM_ORDER do
		local def = FistSkinConfig.SHOP_ITEMS[itemId]
		local col = Color3.fromRGB(def.ColorRGB[1], def.ColorRGB[2], def.ColorRGB[3])
		local itemIconId = if itemId == "ShiftFloat"
			then LobbyVideTheme.Icons.Cash
			elseif itemId == "LuckyCharm" then LobbyVideTheme.Icons.Magnet
			else LobbyVideTheme.Icons.Power

		local function getStock(): (number, number)
			if itemId == "ShiftFloat" then
				return math.floor((tonumber(queuedCashAttr()) or 0) / 150), 3
			elseif itemId == "LuckyCharm" then
				return math.floor(tonumber(queuedLuckAttr()) or 0), 1
			end
			return math.floor(tonumber(queuedBatAttr()) or 0), 1
		end

		table.insert(supplyCards, LobbyVideTheme.TerminalPanel({
			LayoutOrder = idx,
			Size = UDim2.fromOffset(235, 140),
			ZIndex = 17,
			StrokeColor = col,
			BgColor = C.Bezel,
			BgTransparency = 0.06,
			Children = {
				LobbyVideTheme.TerminalPanel({
					Position = UDim2.fromOffset(8, 8),
					Size = UDim2.fromOffset(38, 38),
					ZIndex = 18,
					StrokeColor = col,
					BgColor = C.Track,
					BgTransparency = 0,
					Children = {
						LobbyVideTheme.PixelIcon({
							Image = itemIconId,
							Size = 28,
							AnchorPoint = Vector2.new(0.5, 0.5),
							Position = UDim2.fromScale(0.5, 0.5),
							ZIndex = 19,
						}),
					},
				}),
				create("TextLabel")({
					Position = UDim2.fromOffset(52, 8),
					Size = UDim2.new(1, -60, 0, 18),
					BackgroundTransparency = 1,
					Font = LobbyVideTheme.Fonts.Pixel,
					TextSize = 12,
					TextXAlignment = Enum.TextXAlignment.Left,
					TextColor3 = col,
					Text = def.Name,
					ZIndex = 18,
				}),
				create("TextLabel")({
					Position = UDim2.fromOffset(52, 27),
					Size = UDim2.new(1, -60, 0, 16),
					BackgroundTransparency = 1,
					Font = LobbyVideTheme.Fonts.Mono,
					TextSize = 11,
					TextXAlignment = Enum.TextXAlignment.Left,
					TextColor3 = C.Gold,
					Text = function()
						local cur, maxV = getStock()
						return string.format("STOCK: %d/%d", cur, maxV)
					end,
					ZIndex = 18,
				}),
				create("TextLabel")({
					Position = UDim2.fromOffset(8, 52),
					Size = UDim2.new(1, -16, 0, 42),
					BackgroundTransparency = 1,
					Font = LobbyVideTheme.Fonts.Mono,
					TextSize = 11,
					TextWrapped = true,
					TextXAlignment = Enum.TextXAlignment.Left,
					TextYAlignment = Enum.TextYAlignment.Top,
					TextColor3 = C.Cream,
					Text = def.Description,
					ZIndex = 18,
				}),
				LobbyVideTheme.TerminalButton({
					AnchorPoint = Vector2.new(0, 1),
					Position = UDim2.new(0, 8, 1, -8),
					Size = UDim2.new(1, -16, 0, 32),
					Font = LobbyVideTheme.Fonts.Pixel,
					TextSize = 12,
					ZIndex = 18,
					Text = function()
						local cur, maxV = getStock()
						return if cur >= maxV then "STOCKED" else string.format("BUY (%d)", def.Cost)
					end,
					BackgroundColor3 = function()
						local cur, maxV = getStock()
						return if cur >= maxV then C.Track elseif scrapCount() >= def.Cost then C.Mint else C.Track
					end,
					TextColor3 = function()
						local cur, maxV = getStock()
						return if cur >= maxV then C.Mint elseif scrapCount() >= def.Cost then C.Ink else C.Cream
					end,
					Activated = function()
						props.PlaySound("rbxassetid://9114057128", 0.16, 1.1)
						Network.BuyShopItem.send(itemId)
					end,
				}),
			},
		}))
	end

	return LobbyVideTheme.TerminalPanel({
		Name = "FistArmoryModal",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(760, 540),
		Visible = props.Open,
		ZIndex = 15,
		StrokeColor = C.Mint,
		BgColor = C.Bg,
		BgTransparency = 0.08,
		Scale = props.Viewport.ModalScale,
		HeaderTitle = "> ARMORY // FIST_SKINS & SHOP",
		HeaderHeight = 28,
		HeaderChildren = {
			create("TextButton")({
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, -4, 0, 2),
				Size = UDim2.fromOffset(30, 24),
				BackgroundColor3 = C.Ink,
				BorderSizePixel = 0,
				Font = LobbyVideTheme.Fonts.Mono,
				TextSize = 14,
				TextColor3 = C.Cream,
				Text = "[X]",
				ZIndex = 17,
				Activated = props.OnClose,
			}),
		},
		Scanlines = 24,
		CornerTicks = 5,
		Children = {
			action(function(inst: Instance)
				modalRef = inst :: Frame
			end),

			-- Top Tab Bar + Scrap Readout
			create("Frame")({
				Position = UDim2.fromOffset(14, 34),
				Size = UDim2.new(1, -28, 0, 34),
				BackgroundTransparency = 1,
				ZIndex = 16,
				create("TextButton")({
					Position = UDim2.fromOffset(0, 0),
					Size = UDim2.fromOffset(214, 34),
					Text = "",
					AutoButtonColor = false,
					BorderSizePixel = 0,
					BackgroundColor3 = function()
						return if props.ActiveTab() == "Gacha" then C.Mint else C.Bezel
					end,
					ZIndex = 16,
					Activated = function()
						props.SetTab("Gacha")
					end,
					LobbyVideTheme.BorderStroke(function()
						return if props.ActiveTab() == "Gacha" then C.Mint else C.Border
					end, 2),
					LobbyVideTheme.PixelIcon({
						Image = LobbyVideTheme.Icons.Power,
						Size = 20,
						AnchorPoint = Vector2.new(0, 0.5),
						Position = UDim2.new(0, 8, 0.5, 0),
						ImageColor3 = function()
							return if props.ActiveTab() == "Gacha" then C.Ink else C.Cream
						end,
						ZIndex = 17,
					}),
					create("TextLabel")({
						Position = UDim2.fromOffset(32, 0),
						Size = UDim2.new(1, -38, 1, 0),
						BackgroundTransparency = 1,
						Font = LobbyVideTheme.Fonts.Pixel,
						TextSize = 13,
						TextXAlignment = Enum.TextXAlignment.Left,
						TextColor3 = function()
							return if props.ActiveTab() == "Gacha" then C.Ink else C.Cream
						end,
						Text = "FIST SKINS",
						ZIndex = 17,
					}),
				}),
				create("TextButton")({
					Position = UDim2.fromOffset(224, 0),
					Size = UDim2.fromOffset(214, 34),
					Text = "",
					AutoButtonColor = false,
					BorderSizePixel = 0,
					BackgroundColor3 = function()
						return if props.ActiveTab() == "Shop" then C.Cyan else C.Bezel
					end,
					ZIndex = 16,
					Activated = function()
						props.SetTab("Shop")
					end,
					LobbyVideTheme.BorderStroke(function()
						return if props.ActiveTab() == "Shop" then C.Cyan else C.Border
					end, 2),
					LobbyVideTheme.PixelIcon({
						Image = LobbyVideTheme.Icons.Cash,
						Size = 20,
						AnchorPoint = Vector2.new(0, 0.5),
						Position = UDim2.new(0, 8, 0.5, 0),
						ImageColor3 = function()
							return if props.ActiveTab() == "Shop" then C.Ink else C.Cream
						end,
						ZIndex = 17,
					}),
					create("TextLabel")({
						Position = UDim2.fromOffset(32, 0),
						Size = UDim2.new(1, -38, 1, 0),
						BackgroundTransparency = 1,
						Font = LobbyVideTheme.Fonts.Pixel,
						TextSize = 13,
						TextXAlignment = Enum.TextXAlignment.Left,
						TextColor3 = function()
							return if props.ActiveTab() == "Shop" then C.Ink else C.Cream
						end,
						Text = "SHOP & PASSES",
						ZIndex = 17,
					}),
				}),
				LobbyVideTheme.PixelIcon({
					Image = LobbyVideTheme.Icons.Scrap,
					Size = 20,
					AnchorPoint = Vector2.new(1, 0.5),
					Position = UDim2.new(1, -240, 0.5, 0),
					ZIndex = 17,
				}),
				create("TextLabel")({
					AnchorPoint = Vector2.new(1, 0),
					Position = UDim2.new(1, 0, 0, 0),
					Size = UDim2.fromOffset(236, 34),
					BackgroundTransparency = 1,
					Font = LobbyVideTheme.Fonts.Pixel,
					TextSize = 15,
					TextXAlignment = Enum.TextXAlignment.Right,
					TextColor3 = C.Gold,
					Text = function()
						return string.format("SCRAP: %d", scrapCount())
					end,
					ZIndex = 16,
				}),
			}),

			-- Gacha & Skins Page
			create("Frame")({
				Position = UDim2.fromOffset(14, 76),
				Size = UDim2.new(1, -28, 0, 450),
				BackgroundTransparency = 1,
				Visible = function()
					return props.ActiveTab() == "Gacha"
				end,
				ZIndex = 16,
				LobbyVideTheme.TerminalPanel({
					Size = UDim2.fromOffset(252, 450),
					ZIndex = 16,
					StrokeColor = C.Border,
					BgColor = C.Bezel,
					BgTransparency = 0.06,
					Children = {
						create("ViewportFrame")({
							Name = "FistPreview3D",
							Position = UDim2.fromOffset(10, 10),
							Size = UDim2.fromOffset(232, 186),
							BackgroundColor3 = C.Track,
							BorderSizePixel = 0,
							Ambient = Color3.fromRGB(185, 195, 220),
							LightColor = Color3.fromRGB(255, 240, 215),
							LightDirection = Vector3.new(-1, -1.5, -1),
							ZIndex = 17,
							LobbyVideTheme.BorderStroke(function()
								local def = FistSkinConfig.SKINS[previewSkin()]
								return if def then getRarityColor(def.Rarity) else C.Gold
							end, 2),
							action(function(vpInst: Instance)
								local vp = vpInst :: ViewportFrame
								local wm = Instance.new("WorldModel")
								wm.Parent = vp
								local cam = Instance.new("Camera")
								cam.FieldOfView = 40
								cam.CFrame = CFrame.lookAt(Vector3.new(0.65, 0.28, -1.15), Vector3.new(0, 0.04, 0))
								cam.Parent = vp
								vp.CurrentCamera = cam
								vpWorldRef = wm
								vpCamRef = cam
								loadPreviewModel(previewSkin())
							end),
							create("TextLabel")({
								Position = UDim2.fromOffset(6, 4),
								Size = UDim2.new(1, -12, 0, 18),
								BackgroundTransparency = 1,
								Font = LobbyVideTheme.Fonts.Mono,
								TextSize = 11,
								TextXAlignment = Enum.TextXAlignment.Left,
								TextColor3 = C.Gold,
								Text = "3D MODEL // VISIBLE INGAME",
								ZIndex = 18,
							}),
						}),

						create("TextLabel")({
							Position = UDim2.fromOffset(10, 202),
							Size = UDim2.new(1, -20, 0, 24),
							BackgroundTransparency = 1,
							Font = LobbyVideTheme.Fonts.Pixel,
							TextSize = 15,
							TextXAlignment = Enum.TextXAlignment.Left,
							TextColor3 = function()
								local def = FistSkinConfig.SKINS[selectedSkin()]
								return if def then getRarityColor(def.Rarity) else C.Cream
							end,
							Text = function()
								local def = FistSkinConfig.SKINS[selectedSkin()]
								return if def then def.Name else ""
							end,
							ZIndex = 17,
						}),
						create("TextLabel")({
							Position = UDim2.fromOffset(10, 224),
							Size = UDim2.new(1, -20, 0, 18),
							BackgroundTransparency = 1,
							Font = LobbyVideTheme.Fonts.Mono,
							TextSize = 12,
							TextXAlignment = Enum.TextXAlignment.Left,
							TextColor3 = C.Cyan,
							Text = function()
								local sid = selectedSkin()
								local def = FistSkinConfig.SKINS[sid]
								if not def then
									return ""
								end
								local tag = if equippedSkinId() == sid
									then "EQUIPPED"
									elseif isSkinOwned(sid) then "OWNED"
									elseif def.ShopExclusive then string.format("SHOP %d SCRAP", def.ShopCost or 0)
									else string.format("%.1f%% DROP", FistSkinConfig.GetOddsPercent(sid))
								return string.format("%s | %s", string.upper(def.Rarity), tag)
							end,
							ZIndex = 17,
						}),
						create("TextLabel")({
							Position = UDim2.fromOffset(10, 244),
							Size = UDim2.new(1, -20, 0, 44),
							BackgroundTransparency = 1,
							Font = LobbyVideTheme.Fonts.Mono,
							TextSize = 12,
							TextWrapped = true,
							TextXAlignment = Enum.TextXAlignment.Left,
							TextYAlignment = Enum.TextYAlignment.Top,
							TextColor3 = C.Cream,
							Text = function()
								local def = FistSkinConfig.SKINS[selectedSkin()]
								return if def then def.Description else ""
							end,
							ZIndex = 17,
						}),

						LobbyVideTheme.TerminalButton({
							Position = UDim2.fromOffset(10, 294),
							Size = UDim2.fromOffset(138, 34),
							Font = LobbyVideTheme.Fonts.Pixel,
							TextSize = 12,
							ZIndex = 17,
							Text = function()
								local sid = selectedSkin()
								local def = FistSkinConfig.SKINS[sid]
								if equippedSkinId() == sid then
									return "EQUIPPED"
								elseif isSkinOwned(sid) then
									return "> EQUIP"
								elseif def and def.ShopCost then
									return string.format("BUY (%d)", def.ShopCost)
								end
								return "GACHA ONLY"
							end,
							BackgroundColor3 = function()
								local sid = selectedSkin()
								local def = FistSkinConfig.SKINS[sid]
								if equippedSkinId() == sid then
									return C.Track
								elseif isSkinOwned(sid) then
									return C.Mint
								elseif def and def.ShopCost then
									return if scrapCount() >= def.ShopCost then C.Gold else C.Track
								end
								return C.Track
							end,
							TextColor3 = function()
								local sid = selectedSkin()
								local def = FistSkinConfig.SKINS[sid]
								if equippedSkinId() == sid then
									return C.Mint
								elseif isSkinOwned(sid) then
									return C.Ink
								elseif def and def.ShopCost then
									return if scrapCount() >= def.ShopCost then C.Ink else C.Cream
								end
								return C.Border
							end,
							Activated = function()
								local sid = selectedSkin()
								local def = FistSkinConfig.SKINS[sid]
								if isSkinOwned(sid) then
									Network.EquipFistSkin.send(sid)
								elseif def and def.ShopCost then
									Network.BuyFistSkin.send(sid)
								end
							end,
						}),
						LobbyVideTheme.TerminalButton({
							Position = UDim2.fromOffset(154, 294),
							Size = UDim2.fromOffset(88, 34),
							Font = LobbyVideTheme.Fonts.Mono,
							TextSize = 12,
							TextColor3 = C.Cream,
							BackgroundColor3 = C.Track,
							StrokeColor = C.Alert,
							ZIndex = 17,
							Visible = function()
								local sid = selectedSkin()
								local canSell = FistSkinConfig.GetCanSellSkin(sid, isSkinOwned(sid))
								return canSell
							end,
							Text = function()
								local sid = selectedSkin()
								local canSell, refund = FistSkinConfig.GetCanSellSkin(sid, isSkinOwned(sid))
								return if canSell then string.format("SELL +%d", refund) else "SELL"
							end,
							Activated = function()
								Network.SellFistSkin.send(selectedSkin())
							end,
						}),

						LobbyVideTheme.TerminalPanel({
							Position = UDim2.fromOffset(10, 338),
							Size = UDim2.new(1, -20, 0, 102),
							ZIndex = 17,
							StrokeColor = C.Gold,
							BgColor = C.Track,
							BgTransparency = 0.05,
							Children = {
								create("TextLabel")({
									Position = UDim2.fromOffset(8, 6),
									Size = UDim2.new(1, -16, 0, 18),
									BackgroundTransparency = 1,
									Font = LobbyVideTheme.Fonts.Mono,
									TextSize = 11,
									TextXAlignment = Enum.TextXAlignment.Left,
									TextColor3 = C.Gold,
									Text = function()
										return string.format("PITY: %d/%d (RARE@%d EPIC@%d)", tonumber(pityAttr()) or 0, FistSkinConfig.PITY_MYTHIC, FistSkinConfig.PITY_RARE, FistSkinConfig.PITY_EPIC)
									end,
									ZIndex = 18,
								}),
								LobbyVideTheme.TerminalButton({
									Position = UDim2.fromOffset(8, 28),
									Size = UDim2.new(1, -16, 0, 40),
									Font = LobbyVideTheme.Fonts.Pixel,
									TextSize = 14,
									ZIndex = 18,
									Text = function()
										return if isRolling() then "ROLLING..." else string.format("ROLL SKIN (%d SCRAP)", FistSkinConfig.ROLL_COST)
									end,
									BackgroundColor3 = function()
										return if isRolling() then C.Amber else C.Mint
									end,
									TextColor3 = C.Ink,
									Activated = function()
										if isRolling() then
											return
										end
										if scrapCount() < FistSkinConfig.ROLL_COST then
											props.PlaySound("rbxassetid://9114057128", 0.2, 0.75)
											props.ShowToast(string.format("Need %d Scrap to roll Fist Skin!", FistSkinConfig.ROLL_COST), true)
											return
										end
										isRolling(true)
										rollStatusText("> SPINNING ARMORY CAPSULE...")
										rollStatusCol(C.Amber)
										props.PlaySound("rbxassetid://9114057128", 0.22, 1.0)
										Network.RollFistSkin.send(nil)
										rollTimeoutThread = task.delay(3.5, function()
											if isRolling() then
												isRolling(false)
											end
										end)
									end,
								}),
								create("TextLabel")({
									Position = UDim2.fromOffset(8, 72),
									Size = UDim2.new(1, -16, 0, 24),
									BackgroundTransparency = 1,
									Font = LobbyVideTheme.Fonts.Mono,
									TextSize = 11,
									TextWrapped = true,
									TextXAlignment = Enum.TextXAlignment.Left,
									TextColor3 = rollStatusCol,
									Text = rollStatusText,
									ZIndex = 18,
								}),
							},
						}),
					},
				}),

				create("ScrollingFrame")({
					Name = "GachaLockerScroll",
					Position = UDim2.fromOffset(260, 0),
					Size = UDim2.new(1, -260, 1, 0),
					BackgroundTransparency = 1,
					BorderSizePixel = 0,
					CanvasSize = UDim2.new(),
					AutomaticCanvasSize = Enum.AutomaticSize.Y,
					ScrollBarThickness = 5,
					ScrollBarImageColor3 = C.Mint,
					ZIndex = 16,
					LobbyVideTheme.StrokeSafePad(6),
					create("UIGridLayout")({
						CellSize = UDim2.fromOffset(220, 108),
						CellPadding = UDim2.fromOffset(10, 10),
						SortOrder = Enum.SortOrder.LayoutOrder,
					}),
					table.unpack(lockerChildren),
				}),
			}),

			-- Shop & Gamepasses Page
			create("ScrollingFrame")({
				Name = "ScrapShopScroll",
				Position = UDim2.fromOffset(14, 76),
				Size = UDim2.new(1, -28, 0, 450),
				BackgroundTransparency = 1,
				BorderSizePixel = 0,
				CanvasSize = UDim2.new(),
				AutomaticCanvasSize = Enum.AutomaticSize.Y,
				ScrollBarThickness = 5,
				ScrollBarImageColor3 = C.Cyan,
				Visible = function()
					return props.ActiveTab() == "Shop"
				end,
				ZIndex = 16,
				LobbyVideTheme.StrokeSafePad(6),
				create("UIListLayout")({
					Padding = UDim.new(0, 8),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
				create("TextLabel")({
					LayoutOrder = 1,
					Size = UDim2.new(1, -4, 0, 24),
					BackgroundColor3 = C.Track,
					BorderSizePixel = 0,
					Font = LobbyVideTheme.Fonts.Pixel,
					TextSize = 13,
					TextXAlignment = Enum.TextXAlignment.Left,
					TextColor3 = C.Gold,
					Text = "  > PERMANENT GAMEPASSES (ACTIVE EVERY SHIFT)",
					ZIndex = 17,
				}),
				create("Frame")({
					Name = "PassCards",
					LayoutOrder = 2,
					Size = UDim2.new(1, -4, 0, math.ceil(#passCards / 2) * 120),
					BackgroundTransparency = 1,
					ZIndex = 17,
					create("UIGridLayout")({
						CellSize = UDim2.fromOffset(338, 110),
						CellPadding = UDim2.fromOffset(10, 10),
						SortOrder = Enum.SortOrder.LayoutOrder,
					}),
					table.unpack(passCards),
				}),
				create("TextLabel")({
					LayoutOrder = 10,
					Size = UDim2.new(1, -4, 0, 24),
					BackgroundColor3 = C.Track,
					BorderSizePixel = 0,
					Font = LobbyVideTheme.Fonts.Pixel,
					TextSize = 13,
					TextXAlignment = Enum.TextXAlignment.Left,
					TextColor3 = C.Cyan,
					Text = "  > NEXT-SHIFT SUPPLIES (BUY WITH LOBBY SCRAP)",
					ZIndex = 17,
				}),
				create("Frame")({
					Name = "SupplyCards",
					LayoutOrder = 12,
					Size = UDim2.new(1, -4, 0, math.ceil(#supplyCards / 3) * 148),
					BackgroundTransparency = 1,
					ZIndex = 17,
					create("UIGridLayout")({
						CellSize = UDim2.fromOffset(220, 140),
						CellPadding = UDim2.fromOffset(10, 8),
						SortOrder = Enum.SortOrder.LayoutOrder,
					}),
					table.unpack(supplyCards),
				}),
			}),
		},
	})
end
