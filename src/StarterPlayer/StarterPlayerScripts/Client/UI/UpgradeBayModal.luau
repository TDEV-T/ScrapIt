--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Packages = ReplicatedStorage:WaitForChild("Packages")
local Vide = require(Packages:WaitForChild("vide"))

local Shared = ReplicatedStorage:WaitForChild("Shared")
local FistSkinConfig = require(Shared:WaitForChild("FistSkinConfig"))
local GamePassConfig = require(Shared:WaitForChild("GamePassConfig"))
local Network = require(Shared:WaitForChild("Network"))
local ScrapLoopMath = require(Shared:WaitForChild("ScrapLoopMath"))
local UpgradeConfig = require(Shared:WaitForChild("UpgradeConfig"))
local VideTheme = require(Shared:WaitForChild("VideTheme"))

local SfxPlayer = require(script.Parent.Parent:WaitForChild("SfxPlayer"))

local create = Vide.create
local source = Vide.source
local effect = Vide.effect
local action = Vide.action

export type ShopTab = "Status" | "Compactor" | "Ability" | "Fists" | "Scrapdex" | "Passes"

export type UpgradeBayProps = {
	Open: () -> boolean,
	MusicMuted: () -> boolean,
	Viewport: VideTheme.ViewportState,
	OnClose: () -> (),
	OnToggleAudio: () -> (),
	OnToggleMusic: () -> (),
	OnToast: (msg: string, col: Color3) -> (),
}

local localPlayer = Players.LocalPlayer

local UPGRADE_ICON_MAP: { [UpgradeConfig.UpgradeId]: string } = {
	Power = VideTheme.Icons.Power,
	Cleave = VideTheme.Icons.Power,
	PunchSpeed = VideTheme.Icons.Turbo,
	ScrapBag = VideTheme.Icons.Scrap,
	CubeRack = VideTheme.Icons.Cube,
	Magnet = VideTheme.Icons.Magnet,
	Turbo = VideTheme.Icons.Turbo,
	Crusher = VideTheme.Icons.Compactor,
	HopperFeed = VideTheme.Icons.Scrap,
	DoubleCrush = VideTheme.Icons.Cube,
	MutateBoost = VideTheme.Icons.Cash,
	Battery = VideTheme.Icons.Power,
	PowerSaver = VideTheme.Icons.Turbo,
	BotUnit = VideTheme.Icons.Compactor,
	BotPower = VideTheme.Icons.Power,
	BotAOE = VideTheme.Icons.Power,
	CollectorUnit = VideTheme.Icons.Scrap,
	CollectorCargo = VideTheme.Icons.Scrap,
	DeliveryUnit = VideTheme.Icons.Compactor,
	DeliveryCargo = VideTheme.Icons.Compactor,
	BotSpeed = VideTheme.Icons.Turbo,
}

local PASS_ICON_MAP: { [string]: string } = {
	Magnet = VideTheme.Icons.Magnet,
	Cash = VideTheme.Icons.Cash,
	Power = VideTheme.Icons.Power,
	Compactor = VideTheme.Icons.Compactor,
}

local CLASS_ICON_MAP: { [string]: string } = {
	Fighter = VideTheme.Icons.ClassFighter,
	Blackhole = VideTheme.Icons.ClassBlackhole,
	Gojo = VideTheme.Icons.ClassGojo,
	Void = VideTheme.Icons.Turbo,
	Barrier = VideTheme.Icons.Magnet,
}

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

local function computeShopPosition(vpState: VideTheme.ViewportState): UDim2
	if vpState.Compact() then
		return UDim2.new(0.5, 0, 0.5, math.floor(vpState.TopSafeY() * 0.5) - 4)
	end
	return UDim2.fromScale(0.5, 0.5)
end

local function computeShopScale(vpState: VideTheme.ViewportState): number
	local vp = vpState.ViewportSize()
	local availH = math.max(240, vp.Y - vpState.TopSafeY() - 8)
	return math.clamp(math.min((vp.X - 24) / 704, availH / 396), 0.52, 1.0)
end

local function PreviewSkipButton(visible: () -> boolean, target: () -> (string, number)): TextButton
	local C = VideTheme.Colors
	return VideTheme.TerminalButton({
		Name = "PreviewUpgradeSkip",
		Visible = visible,
		Size = UDim2.new(0.5, -14, 0, 34),
		Position = UDim2.new(0.5, 4, 0, 72),
		Font = VideTheme.Fonts.Mono,
		TextSize = 12,
		ZIndex = 15,
		BackgroundColor3 = C.Cash,
		TextColor3 = C.Ink,
		StrokeColor = C.Cash,
		Text = function()
			local _, level = target()
			return string.format("SKIP LV.%d  R$%d", level + 1, UpgradeConfig.SKIP_PREVIEW_PRICE)
		end,
		Activated = function()
			if visible() then
				local id, level = target()
				Network.PreviewUpgradeSkip.send({ id = id, level = level + 1 })
			end
		end,
	})
end

local function EquippedClassSkillCard(cashFn: () -> number): Frame
	local C = VideTheme.Colors
	local eqClassAttr = VideTheme.useAttribute(localPlayer, "EquippedClass", "Fighter")

	-- Read any ClassSkill_<cid> attribute by tracking per-class attribute sources
	local skillLevelAttrs: { [ScrapLoopMath.ClassId]: () -> any } = {}
	for _, cid in ScrapLoopMath.CLASS_ORDER do
		skillLevelAttrs[cid] = VideTheme.useAttribute(localPlayer, "ClassSkill_" .. cid, nil :: any)
	end

	local function getState()
		local rawEq = eqClassAttr()
		local cid: ScrapLoopMath.ClassId = if typeof(rawEq) == "string" and ScrapLoopMath.CLASS_DEFS[rawEq :: ScrapLoopMath.ClassId]
			then (rawEq :: ScrapLoopMath.ClassId)
			else "Fighter"
		local getter = skillLevelAttrs[cid]
		if getter then
			getter()
		end
		local def = ScrapLoopMath.CLASS_DEFS[cid] or ScrapLoopMath.CLASS_DEFS.Fighter
		local skillLvl = UpgradeConfig.GetClassSkillLevel(localPlayer, cid)
		local skillCost = ScrapLoopMath.GetClassSkillUpgradeCost(cid, skillLvl)
		return cid, def, skillLvl, skillCost
	end

	local function showSkip(): boolean
		local _, _, _, cost = getState()
		return RunService:IsStudio() and cost ~= nil and cashFn() < cost
	end

	return VideTheme.TerminalPanel({
		Name = "Card_EquippedClassSkill",
		LayoutOrder = 1,
		Size = UDim2.fromOffset(322, 114),
		ZIndex = 14,
		StrokeColor = C.Amber,
		BgColor = C.Bezel,
		BgTransparency = 0.08,
		Children = {
			VideTheme.TerminalPanel({
				Position = UDim2.fromOffset(10, 10),
				Size = UDim2.fromOffset(38, 38),
				ZIndex = 15,
				StrokeColor = C.Dim,
				BgColor = C.Track,
				BgTransparency = 0.08,
				Children = {
					VideTheme.HollowPurpleEmblem(28, 16, function()
						local cid = getState()
						return cid == "Gojo"
					end),
					VideTheme.PixelIcon({
						Image = function()
							local cid = getState()
							return CLASS_ICON_MAP[cid] or VideTheme.Icons.Power
						end,
						Size = 28,
						AnchorPoint = Vector2.new(0.5, 0.5),
						Position = UDim2.fromScale(0.5, 0.5),
						Visible = function()
							local cid = getState()
							return cid ~= "Gojo"
						end,
						ZIndex = 16,
					}),
				},
			}),

			create("TextLabel")({
				Size = UDim2.new(1, -134, 0, 22),
				Position = UDim2.fromOffset(56, 6),
				BackgroundTransparency = 1,
				Font = VideTheme.Fonts.Pixel,
				TextSize = 14,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextTruncate = Enum.TextTruncate.AtEnd,
				TextColor3 = C.Amber,
				Text = function()
					local _, def = getState()
					return string.format("%s: %s", def.Name, def.SkillName)
				end,
				ZIndex = 15,
			}),

			create("TextLabel")({
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, -10, 0, 6),
				Size = UDim2.fromOffset(72, 22),
				BackgroundTransparency = 1,
				Font = VideTheme.Fonts.Mono,
				TextSize = 13,
				TextXAlignment = Enum.TextXAlignment.Right,
				TextColor3 = C.Bright,
				Text = function()
					local cid, _, skillLvl = getState()
					return if cid == "Void"
						then "MAX"
						else string.format("LV %d/%d", skillLvl, ScrapLoopMath.MAX_CLASS_SKILL_LEVEL)
				end,
				ZIndex = 15,
			}),

			VideTheme.SegmentedBar({
				Segments = ScrapLoopMath.MAX_CLASS_SKILL_LEVEL,
				Filled = function()
					local _, _, skillLvl = getState()
					return skillLvl
				end,
				FillColor = function()
					local _, _, _, skillCost = getState()
					return if skillCost then C.Amber else C.Cash
				end,
				Position = UDim2.fromOffset(56, 29),
				Size = UDim2.new(1, -66, 0, 10),
				ZIndex = 15,
			}),

			create("TextLabel")({
				Size = UDim2.new(1, -66, 0, 20),
				Position = UDim2.fromOffset(56, 44),
				BackgroundTransparency = 1,
				Font = VideTheme.Fonts.Mono,
				TextSize = 12,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextTruncate = Enum.TextTruncate.AtEnd,
				TextColor3 = C.Cash,
				Text = function()
					local _, def, skillLvl = getState()
					return def.SkillValuesText[skillLvl] or ""
				end,
				ZIndex = 15,
			}),

			VideTheme.TerminalButton({
				Size = function()
					return if showSkip() then UDim2.new(0.5, -14, 0, 34) else UDim2.new(1, -20, 0, 34)
				end,
				Position = UDim2.fromOffset(10, 72),
				Font = VideTheme.Fonts.Mono,
				TextSize = 14,
				ZIndex = 15,
				Text = function()
					local _, _, _, skillCost = getState()
					return if skillCost then string.format("> BUY  $%d", skillCost) else "> SKILL MAXED"
				end,
				BackgroundColor3 = function()
					local _, _, _, skillCost = getState()
					if skillCost and cashFn() >= skillCost then
						return C.Amber
					end
					return C.Track
				end,
				TextColor3 = function()
					local _, _, _, skillCost = getState()
					if not skillCost then
						return C.Cash
					end
					return if cashFn() >= skillCost then C.Ink else C.Dim
				end,
				StrokeColor = function()
					local _, _, _, skillCost = getState()
					if not skillCost then
						return C.Cash
					end
					return if cashFn() >= skillCost then C.Bright else C.Dim
				end,
				Activated = function()
					local cid = getState()
					Network.UpgradeClassSkill.send({ id = cid })
				end,
			}),
			PreviewSkipButton(showSkip, function()
				local cid, _, level = getState()
				return cid, level
			end),
		},
	})
end

local BOT_CARD_ROLE: { [string]: UpgradeConfig.BotRole } = {
	BotUnit = "Scrap", BotPower = "Scrap", BotAOE = "Scrap",
	CollectorUnit = "Collector", CollectorCargo = "Collector",
	DeliveryUnit = "Delivery", DeliveryCargo = "Delivery",
}

local function UpgradeCard(id: UpgradeConfig.UpgradeId, order: number, cashFn: () -> number, visible: (() -> boolean)?): Frame
	local C = VideTheme.Colors
	local def = UpgradeConfig.DEFS[id]
	local lvlAttr = VideTheme.useAttribute(localPlayer, UpgradeConfig.AttrName(id), nil :: any)
	local required = def.Requires
	local requirementAttr = if required then VideTheme.useAttribute(localPlayer, UpgradeConfig.AttrName(required), 1) else nil
	local role = BOT_CARD_ROLE[id]
	local isUnit = role ~= nil and UpgradeConfig.BOT_UNITS[role] == id
	local tint = if role then UpgradeConfig.BOT_COLORS[role] else C.Dim
	local btnRef: TextButton? = nil

	local function getState()
		lvlAttr()
		if requirementAttr then
			requirementAttr()
		end
		local unlocked = UpgradeConfig.IsUnlocked(localPlayer, id)
		local lvl = UpgradeConfig.GetLevel(localPlayer, id)
		local cost = UpgradeConfig.GetCost(id, lvl)
		return unlocked, lvl, cost
	end

	local function showSkip(): boolean
		local unlocked, _, cost = getState()
		return RunService:IsStudio() and unlocked and cost ~= nil and cashFn() < cost
	end

	return VideTheme.TerminalPanel({
		Name = "Card_" .. id,
		LayoutOrder = order,
		Size = UDim2.fromOffset(322, 114),
		Visible = visible,
		ZIndex = 14,
		StrokeColor = tint,
		BgColor = C.Bezel,
		BgTransparency = 0.14,
		Children = {
			VideTheme.PixelIcon({
				Image = UPGRADE_ICON_MAP[id],
				Size = 40,
				Position = UDim2.fromOffset(10, 12),
				ZIndex = 15,
			}),

			create("TextLabel")({
				Size = UDim2.new(1, -134, 0, 22),
				Position = UDim2.fromOffset(58, 6),
				BackgroundTransparency = 1,
				Font = VideTheme.Fonts.Pixel,
				TextSize = 15,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextColor3 = if role then tint else C.Bright,
				Text = def.Name,
				ZIndex = 15,
			}),

			create("TextLabel")({
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, -10, 0, 6),
				Size = UDim2.fromOffset(70, 22),
				BackgroundTransparency = 1,
				Font = VideTheme.Fonts.Mono,
				TextSize = 14,
				TextXAlignment = Enum.TextXAlignment.Right,
				TextColor3 = C.Amber,
				Text = function()
					local _, lvl = getState()
					return if isUnit
						then string.format("%d / %d", lvl - 1, def.MaxLevel - 1)
						else string.format("LV %d/%d", lvl, def.MaxLevel)
				end,
				ZIndex = 15,
			}),

			VideTheme.SegmentedBar({
				Segments = if isUnit then def.MaxLevel - 1 else def.MaxLevel,
				Filled = function()
					local _, lvl = getState()
					return if isUnit then lvl - 1 else lvl
				end,
				FillColor = function()
					local unlocked, _, cost = getState()
					return if not unlocked then C.Dim elseif cost then C.Amber else C.Cash
				end,
				Position = UDim2.fromOffset(58, 30),
				Size = UDim2.new(1, -68, 0, 10),
				ZIndex = 15,
			}),

			create("TextLabel")({
				Size = UDim2.new(1, -68, 0, 22),
				Position = UDim2.fromOffset(58, 46),
				BackgroundTransparency = 1,
				Font = VideTheme.Fonts.Mono,
				TextSize = 14,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextColor3 = C.Cash,
				Text = function()
					local unlocked, lvl, cost = getState()
					if not unlocked then
						return "UNLOCK " .. UpgradeConfig.DEFS[required :: UpgradeConfig.UpgradeId].Name .. " FIRST"
					end
					local nowStr = def.ValuesText[lvl] or ""
					local nextStr = def.ValuesText[lvl + 1]
					if nextStr and cost then
						return string.format("%s -> %s", nowStr, nextStr)
					end
					return if isUnit then nowStr .. "  (FULL SQUAD)" else nowStr .. "  (MAX LEVEL)"
				end,
				ZIndex = 15,
			}),

			VideTheme.TerminalButton({
				Size = function()
					return if showSkip() then UDim2.new(0.5, -14, 0, 34) else UDim2.new(1, -20, 0, 34)
				end,
				Position = UDim2.fromOffset(10, 72),
				Font = VideTheme.Fonts.Mono,
				TextSize = 14,
				ZIndex = 15,
				Text = function()
					local unlocked, _, cost = getState()
					if not unlocked then
						return "> BUY BOT FIRST"
					elseif cost then
						return if isUnit
							then string.format("> ADD BOT  $%d", cost)
							else string.format("> BUY  $%d", cost)
					else
						return if isUnit then "> MAX SQUAD (3/3)" else "> MAXED OUT"
					end
				end,
				BackgroundColor3 = function()
					local unlocked, _, cost = getState()
					if unlocked and cost and cashFn() >= cost then
						return C.Amber
					end
					return C.Track
				end,
				TextColor3 = function()
					local unlocked, _, cost = getState()
					if not unlocked then
						return C.Dim
					elseif not cost then
						return C.Cash
					end
					return if cashFn() >= cost then C.Ink else C.Dim
				end,
				StrokeColor = function()
					local unlocked, _, cost = getState()
					if not unlocked then
						return C.Dim
					elseif not cost then
						return C.Cash
					end
					return if cashFn() >= cost then C.Bright else C.Dim
				end,
				Activated = function()
					if not UpgradeConfig.IsUnlocked(localPlayer, id) then
						SfxPlayer.Play("BagFull", 0.86, 0.45)
						if btnRef then
							VideTheme.PlayGlitchPulse(btnRef, C.Dim)
						end
						return
					end
					local lvlNow = UpgradeConfig.GetLevel(localPlayer, id)
					local costNow = UpgradeConfig.GetCost(id, lvlNow)
					local cashNow = (localPlayer:GetAttribute("Cash") :: number?) or 0
					if not costNow then
						return
					end
					if cashNow < costNow then
						SfxPlayer.Play("BagFull", 0.86, 0.45)
						if btnRef then
							VideTheme.PlayGlitchPulse(btnRef, C.Dim)
						end
						return
					end
					Network.BuyUpgrade.send({ id = id })
				end,
				Children = {
					action(function(inst: Instance)
						btnRef = inst :: TextButton
					end),
				},
			}),
			PreviewSkipButton(showSkip, function()
				local _, level = getState()
				return id, level
			end),
		},
	})
end

type BotTab = UpgradeConfig.BotRole | "Fleet"
local BOT_TABS: { BotTab } = { "Scrap", "Collector", "Delivery", "Fleet" }
local BOT_TAB_LABELS: { [BotTab]: string } = {
	Scrap = "SCRAPBOT",
	Collector = "COLLECTOR",
	Delivery = "DELIVERY",
	Fleet = "FLEET",
}
local BOT_TAB_INFO: { [BotTab]: string } = {
	Scrap = "Finds junk and punches it.",
	Collector = "Gathers loose scrap and feeds the Compactor.",
	Delivery = "Takes your cubes to the delivery station.",
	Fleet = "Move Speed applies to all three bot types.",
}

local function BotsPanel(open: () -> boolean, cashFn: () -> number): Frame
	local C = VideTheme.Colors
	local selected = source("Scrap" :: BotTab)
	local levelAttrs: { [UpgradeConfig.BotRole]: () -> any } = {}
	for _, role in UpgradeConfig.BOT_ROLES do
		levelAttrs[role] = VideTheme.useAttribute(localPlayer, UpgradeConfig.AttrName(UpgradeConfig.BOT_UNITS[role]), 1)
	end

	local function count(role: UpgradeConfig.BotRole): number
		return (tonumber(levelAttrs[role]()) or 1) - 1
	end

	local function upgradesVisible(tab: BotTab): boolean
		if tab == "Fleet" then
			return count("Scrap") + count("Collector") + count("Delivery") > 0
		end
		return count(tab) > 0
	end

	local cards: { Instance } = {}
	for index, id in UpgradeConfig.ABILITY_ORDER do
		local role = BOT_CARD_ROLE[id]
		local tab: BotTab = role or "Fleet"
		local isUnit = role ~= nil and UpgradeConfig.BOT_UNITS[role] == id
		table.insert(cards, UpgradeCard(id, index, cashFn, function()
			return selected() == tab and (isUnit or upgradesVisible(tab))
		end))
	end

	local grid = VideTheme.StrokeSafeGrid({
		Name = "AbilityGridHolder",
		Position = UDim2.fromOffset(0, 67),
		Size = UDim2.new(1, 0, 1, -67),
		ZIndex = 13,
		Scroll = true,
		CellSize = function()
			local tab = selected()
			return if tab == "Fleet" or not upgradesVisible(tab)
				then UDim2.new(1, -22, 0, 114)
				else UDim2.fromOffset(322, 114)
		end,
		Children = cards,
	}) :: ScrollingFrame

	local tabs: { TextButton } = {}
	for index, tab in BOT_TABS do
		local color = if tab == "Fleet" then C.Amber else UpgradeConfig.BOT_COLORS[tab]
		table.insert(tabs, create("TextButton")({
			Name = "BotTab_" .. tab,
			Position = UDim2.new((index - 1) / #BOT_TABS, 0, 0, 0),
			Size = UDim2.new(1 / #BOT_TABS, -6, 0, 29),
			BorderSizePixel = 0,
			AutoButtonColor = false,
			Font = VideTheme.Fonts.Pixel,
			TextSize = 12,
			ZIndex = 15,
			BackgroundColor3 = function()
				return if selected() == tab then color else C.Track
			end,
			TextColor3 = function()
				return if selected() == tab then C.Ink else color
			end,
			Text = function()
				return if tab == "Fleet" then BOT_TAB_LABELS[tab]
					else string.format("%s  %d/%d", BOT_TAB_LABELS[tab], count(tab), UpgradeConfig.DEFS[UpgradeConfig.BOT_UNITS[tab]].MaxLevel - 1)
			end,
			Activated = function()
				if selected() ~= tab then
					SfxPlayer.Play("UiClick")
					selected(tab)
					grid.CanvasPosition = Vector2.zero
				end
			end,
			VideTheme.BorderStroke(color, 1),
		}) :: TextButton)
	end

	return create("Frame")({
		Name = "AbilityPanel",
		Size = UDim2.new(1, -24, 1, -78),
		Position = UDim2.fromOffset(12, 72),
		BackgroundTransparency = 1,
		Visible = open,
		ZIndex = 13,
		tabs,
		create("TextLabel")({
			Name = "BotRoleInfo",
			Position = UDim2.fromOffset(4, 34),
			Size = UDim2.new(1, -12, 0, 28),
			BackgroundTransparency = 1,
			Font = VideTheme.Fonts.Mono,
			TextSize = 13,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextColor3 = C.Bright,
			Text = function()
				local tab = selected()
				local info = BOT_TAB_INFO[tab]
				return if upgradesVisible(tab) then info else info .. " Buy your first bot to unlock upgrades."
			end,
			ZIndex = 14,
		}),
		grid,
	}) :: Frame
end

local function FistCard(
	fid: ScrapLoopMath.FistId,
	order: number,
	cashFn: () -> number,
	cubesMadeFn: () -> number,
	equippedFistFn: () -> any
): Frame
	local C = VideTheme.Colors
	local def = ScrapLoopMath.FIST_DEFS[fid]
	local gCol = Color3.fromRGB(def.GloveColorRGB[1], def.GloveColorRGB[2], def.GloveColorRGB[3])
	local ownedAttr = VideTheme.useAttribute(localPlayer, "Fist_" .. fid, nil :: any)

	local function getState()
		ownedAttr()
		local cash = cashFn()
		local cubesMade = cubesMadeFn()
		local isEq = (equippedFistFn() == fid)
		local owned = UpgradeConfig.IsFistOwned(localPlayer, fid)
		local canCubes = cubesMade >= def.RequiredCubes
		local canCash = cash >= def.Cost
		return isEq, owned, canCubes, canCash, cubesMade
	end

	return VideTheme.TerminalPanel({
		Name = "FistCard_" .. fid,
		LayoutOrder = order,
		Size = UDim2.fromOffset(322, 174),
		ZIndex = 14,
		StrokeColor = C.Dim,
		BgColor = C.Bezel,
		BgTransparency = 0.14,
		Children = {
			VideTheme.TerminalPanel({
				Position = UDim2.fromOffset(10, 10),
				Size = UDim2.fromOffset(36, 36),
				ZIndex = 15,
				StrokeColor = gCol,
				BgColor = C.Track,
				BgTransparency = 0.08,
				Children = {
					VideTheme.PixelIcon({
						Image = VideTheme.Icons.Power,
						Size = 26,
						AnchorPoint = Vector2.new(0.5, 0.5),
						Position = UDim2.fromScale(0.5, 0.5),
						ImageColor3 = gCol,
						ZIndex = 16,
					}),
				},
			}),

			create("TextLabel")({
				Position = UDim2.fromOffset(54, 8),
				Size = UDim2.new(1, -124, 0, 22),
				BackgroundTransparency = 1,
				Font = VideTheme.Fonts.Pixel,
				TextSize = 15,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextColor3 = C.Bright,
				Text = def.Name,
				ZIndex = 15,
			}),

			create("TextLabel")({
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, -10, 0, 8),
				Size = UDim2.fromOffset(80, 22),
				BackgroundTransparency = 1,
				Font = VideTheme.Fonts.Mono,
				TextSize = 13,
				TextXAlignment = Enum.TextXAlignment.Right,
				TextColor3 = function()
					local isEq, owned, canCubes = getState()
					return if isEq then C.Cash elseif owned or canCubes then C.Bright else C.Alert
				end,
				Text = function()
					local isEq, owned, canCubes, _, cubesMade = getState()
					if isEq then
						return "EQUIPPED"
					elseif owned then
						return "OWNED"
					elseif canCubes then
						return "UNLOCKED"
					else
						return string.format("%d/%d CUBE", cubesMade, def.RequiredCubes)
					end
				end,
				ZIndex = 15,
			}),

			create("TextLabel")({
				Position = UDim2.fromOffset(50, 34),
				Size = UDim2.new(1, -60, 0, 48),
				BackgroundTransparency = 1,
				Font = VideTheme.Fonts.Mono,
				TextSize = 13,
				TextWrapped = true,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextYAlignment = Enum.TextYAlignment.Top,
				TextColor3 = C.Amber,
				Text = def.Description,
				ZIndex = 15,
			}),

			create("TextLabel")({
				Position = UDim2.fromOffset(10, 90),
				Size = UDim2.new(1, -20, 0, 22),
				BackgroundTransparency = 1,
				Font = VideTheme.Fonts.Mono,
				TextSize = 13,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextColor3 = C.Cash,
				Text = if def.Cost > 0 then string.format("REQ: %d CUBES | $%d", def.RequiredCubes, def.Cost) else "STARTER RIG",
				ZIndex = 15,
			}),

			VideTheme.TerminalButton({
				Position = UDim2.fromOffset(10, 120),
				Size = UDim2.new(1, -20, 0, 40),
				Font = VideTheme.Fonts.Mono,
				TextSize = 14,
				ZIndex = 15,
				Text = function()
					local isEq, owned, canCubes = getState()
					if isEq then
						return "> EQUIPPED"
					elseif owned then
						return "> EQUIP"
					elseif canCubes then
						return string.format("> BUY  $%d", def.Cost)
					else
						return string.format("> NEED %d CUBES", def.RequiredCubes)
					end
				end,
				BackgroundColor3 = function()
					local isEq, owned, canCubes, canCash = getState()
					if not isEq and (owned or (canCubes and canCash)) then
						return C.Amber
					end
					return C.Track
				end,
				TextColor3 = function()
					local isEq, owned, canCubes, canCash = getState()
					if isEq then
						return C.Cash
					elseif owned or (canCubes and canCash) then
						return C.Ink
					end
					return C.Dim
				end,
				StrokeColor = function()
					local isEq, owned, canCubes, canCash = getState()
					if isEq then
						return C.Cash
					elseif owned or (canCubes and canCash) then
						return C.Bright
					end
					return C.Dim
				end,
				Activated = function()
					Network.BuyFist.send({ id = fid })
				end,
			}),
		},
	})
end

local function SkinCard(
	sid: FistSkinConfig.FistSkinId,
	order: number,
	equippedSkinFn: () -> any,
	onToast: (msg: string, col: Color3) -> ()
): Frame
	local C = VideTheme.Colors
	local def = FistSkinConfig.SKINS[sid]
	local rgb = FistSkinConfig.RARITY_COLORS[def.Rarity] or { 200, 200, 200 }
	local rCol = Color3.fromRGB(rgb[1], rgb[2], rgb[3])
	local skinOwnedAttr = VideTheme.useAttribute(localPlayer, "Skin_" .. sid, nil :: any)
	local skinTmpl = FistSkinConfig.FindHead(sid)

	local function getState()
		skinOwnedAttr()
		local isEq = (equippedSkinFn() == sid)
		local owned = UpgradeConfig.IsFistSkinOwned(localPlayer, sid)
		return isEq, owned
	end

	local previewContent: Instance
	if skinTmpl and skinTmpl:IsA("Model") then
		previewContent = create("ViewportFrame")({
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Ambient = Color3.fromRGB(190, 200, 225),
			LightColor = Color3.fromRGB(255, 244, 220),
			LightDirection = Vector3.new(-1, -1.4, -1),
			ZIndex = 16,
			action(function(vpInst: Instance)
				local vp = vpInst :: ViewportFrame
				local wm = Instance.new("WorldModel")
				wm.Parent = vp
				local cam = Instance.new("Camera")
				cam.FieldOfView = 42
				cam.Parent = vp
				vp.CurrentCamera = cam
				centerAndFrameViewportModel(skinTmpl, wm, cam)
			end),
		})
	else
		previewContent = VideTheme.PixelIcon({
			Image = VideTheme.Icons.Power,
			Size = 26,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			ImageColor3 = Color3.fromRGB(def.AccentRGB[1], def.AccentRGB[2], def.AccentRGB[3]),
			ZIndex = 16,
		})
	end

	return VideTheme.TerminalPanel({
		Name = "FistSkinCard_" .. sid,
		LayoutOrder = order,
		Size = UDim2.fromOffset(322, 174),
		ZIndex = 14,
		StrokeColor = rCol,
		BgColor = C.Bezel,
		BgTransparency = 0.14,
		Children = {
			VideTheme.TerminalPanel({
				Position = UDim2.fromOffset(10, 10),
				Size = UDim2.fromOffset(36, 36),
				ZIndex = 15,
				StrokeColor = rCol,
				BgColor = C.Track,
				BgTransparency = 0.08,
				Children = { previewContent },
			}),

			create("TextLabel")({
				Position = UDim2.fromOffset(54, 8),
				Size = UDim2.new(1, -144, 0, 22),
				BackgroundTransparency = 1,
				Font = VideTheme.Fonts.Pixel,
				TextSize = 15,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextColor3 = rCol,
				Text = def.Name,
				ZIndex = 15,
			}),

			create("TextLabel")({
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, -10, 0, 8),
				Size = UDim2.fromOffset(96, 22),
				BackgroundTransparency = 1,
				Font = VideTheme.Fonts.Mono,
				TextSize = 12,
				TextXAlignment = Enum.TextXAlignment.Right,
				TextColor3 = function()
					local isEq, owned = getState()
					return if isEq then C.Cash elseif owned then C.Bright else C.Dim
				end,
				Text = function()
					local isEq, owned = getState()
					return if isEq then "EQUIPPED" elseif owned then "OWNED SKIN" else "LOCKED"
				end,
				ZIndex = 15,
			}),

			create("TextLabel")({
				Position = UDim2.fromOffset(50, 34),
				Size = UDim2.new(1, -60, 0, 48),
				BackgroundTransparency = 1,
				Font = VideTheme.Fonts.Mono,
				TextSize = 13,
				TextWrapped = true,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextYAlignment = Enum.TextYAlignment.Top,
				TextColor3 = C.Amber,
				Text = def.Description,
				ZIndex = 15,
			}),

			create("TextLabel")({
				Position = UDim2.fromOffset(10, 90),
				Size = UDim2.new(1, -20, 0, 22),
				BackgroundTransparency = 1,
				Font = VideTheme.Fonts.Mono,
				TextSize = 12,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextColor3 = C.Cash,
				Text = string.format("COSMETIC SKIN [%s]", string.upper(def.Rarity)),
				ZIndex = 15,
			}),

			VideTheme.TerminalButton({
				Position = UDim2.fromOffset(10, 120),
				Size = UDim2.new(1, -20, 0, 40),
				Font = VideTheme.Fonts.Mono,
				TextSize = 14,
				ZIndex = 15,
				Text = function()
					local isEq, owned = getState()
					return if isEq then "> SKIN EQUIPPED" elseif owned then "> EQUIP SKIN" else "> UNLOCK IN LOBBY"
				end,
				BackgroundColor3 = function()
					local isEq, owned = getState()
					return if not isEq and owned then C.Amber else C.Track
				end,
				TextColor3 = function()
					local isEq, owned = getState()
					return if isEq then C.Cash elseif owned then C.Ink else C.Dim
				end,
				StrokeColor = function()
					local isEq, owned = getState()
					return if isEq then C.Cash elseif owned then C.Bright else C.Dim
				end,
				Activated = function()
					if UpgradeConfig.IsFistSkinOwned(localPlayer, sid) then
						Network.SelectFistSkin.send({ id = sid })
					else
						onToast("Roll or buy this skin in the Lobby Armory!", C.Amber)
					end
				end,
			}),
		},
	})
end

type DexSpec = {
	Order: number,
	EntryKind: "Special" | "Mutation" | "Fusion",
	Id: string,
	TitleName: string,
	ColorRGB: { number },
	FoundInfo: string,
	HintInfo: string,
	IconId: string,
}

local function DexCard(spec: DexSpec, foundAttr: () -> any): Frame
	local C = VideTheme.Colors
	local col = Color3.fromRGB(spec.ColorRGB[1], spec.ColorRGB[2], spec.ColorRGB[3])

	local function isFound(): boolean
		foundAttr()
		if spec.EntryKind == "Special" then
			return spec.Id == "Standard" or localPlayer:GetAttribute("Dex_" .. spec.Id) == true
		end
		return localPlayer:GetAttribute("DexMut_" .. spec.Id) == true
	end

	return VideTheme.TerminalPanel({
		Name = "DexCard_" .. spec.EntryKind .. "_" .. spec.Id,
		LayoutOrder = spec.Order,
		Size = UDim2.fromOffset(322, 108),
		ZIndex = 14,
		StrokeColor = C.Dim,
		BgColor = C.Bezel,
		BgTransparency = 0.14,
		Children = {
			VideTheme.PixelIcon({
				Image = spec.IconId,
				Size = 28,
				Position = UDim2.fromOffset(10, 10),
				ImageColor3 = col,
				ZIndex = 15,
			}),

			create("TextLabel")({
				Position = UDim2.fromOffset(44, 8),
				Size = UDim2.new(1, -112, 0, 22),
				BackgroundTransparency = 1,
				Font = VideTheme.Fonts.Pixel,
				TextSize = 13,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextTruncate = Enum.TextTruncate.AtEnd,
				TextColor3 = function()
					return if isFound() then C.Bright else C.Dim
				end,
				Text = function()
					if isFound() then
						return spec.TitleName
					end
					return if spec.EntryKind == "Fusion" then "??? RECIPE" else "??? UNKNOWN"
				end,
				ZIndex = 15,
			}),

			create("TextLabel")({
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, -10, 0, 8),
				Size = UDim2.fromOffset(62, 22),
				BackgroundTransparency = 1,
				Font = VideTheme.Fonts.Mono,
				TextSize = 12,
				TextXAlignment = Enum.TextXAlignment.Right,
				TextColor3 = function()
					return if isFound() then C.Cash else C.Alert
				end,
				Text = function()
					if not isFound() then
						return "LOCKED"
					end
					return if spec.EntryKind == "Fusion" then "FORGED" else "FOUND"
				end,
				ZIndex = 15,
			}),

			create("TextLabel")({
				Position = UDim2.fromOffset(44, 38),
				Size = UDim2.new(1, -54, 0, 56),
				BackgroundTransparency = 1,
				Font = VideTheme.Fonts.Mono,
				TextSize = 12,
				TextWrapped = true,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextYAlignment = Enum.TextYAlignment.Top,
				TextColor3 = C.Amber,
				Text = function()
					return if isFound() then spec.FoundInfo else spec.HintInfo
				end,
				ZIndex = 15,
			}),
		},
	})
end

local function PassCard(passKey: GamePassConfig.GamePassKey, order: number): Frame
	local C = VideTheme.Colors
	local def = GamePassConfig.PASSES[passKey]
	local col = Color3.fromRGB(def.ColorRGB[1], def.ColorRGB[2], def.ColorRGB[3])
	local passAttr = VideTheme.useAttribute(localPlayer, GamePassConfig.AttrName(passKey), nil :: any)

	local function isOwned(): boolean
		passAttr()
		return GamePassConfig.IsOwned(localPlayer, passKey)
	end

	return VideTheme.TerminalPanel({
		Name = "IngamePassCard_" .. passKey,
		LayoutOrder = order,
		Size = UDim2.fromOffset(330, 124),
		ZIndex = 14,
		StrokeColor = C.Dim,
		BgColor = C.Bezel,
		BgTransparency = 0.08,
		Children = {
			VideTheme.TerminalPanel({
				Position = UDim2.fromOffset(10, 8),
				Size = UDim2.fromOffset(38, 38),
				ZIndex = 15,
				StrokeColor = C.Dim,
				BgColor = C.Track,
				BgTransparency = 0.08,
				Children = {
					VideTheme.PixelIcon({
						Image = PASS_ICON_MAP[def.IconKey] or VideTheme.Icons.Power,
						Size = 26,
						AnchorPoint = Vector2.new(0.5, 0.5),
						Position = UDim2.fromScale(0.5, 0.5),
						ImageColor3 = col,
						ZIndex = 16,
					}),
				},
			}),

			create("TextLabel")({
				Position = UDim2.fromOffset(56, 8),
				Size = UDim2.new(1, -138, 0, 20),
				BackgroundTransparency = 1,
				Font = VideTheme.Fonts.Pixel,
				TextSize = 14,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextColor3 = C.Bright,
				Text = def.Name,
				ZIndex = 15,
			}),

			create("TextLabel")({
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, -10, 0, 10),
				Size = UDim2.fromOffset(76, 16),
				BackgroundTransparency = 1,
				Font = VideTheme.Fonts.Mono,
				TextSize = 11,
				TextXAlignment = Enum.TextXAlignment.Right,
				TextColor3 = C.Amber,
				Text = "PERMANENT",
				ZIndex = 15,
			}),

			create("TextLabel")({
				Position = UDim2.fromOffset(56, 30),
				Size = UDim2.new(1, -66, 0, 48),
				BackgroundTransparency = 1,
				Font = VideTheme.Fonts.Mono,
				TextSize = 12,
				TextWrapped = true,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextYAlignment = Enum.TextYAlignment.Top,
				TextColor3 = C.Bright,
				Text = def.Summary,
				ZIndex = 15,
			}),

			VideTheme.TerminalButton({
				Position = UDim2.fromOffset(10, 86),
				Size = UDim2.new(1, -20, 0, 34),
				Font = VideTheme.Fonts.Pixel,
				TextSize = 13,
				ZIndex = 15,
				Text = function()
					if isOwned() then
						return "> OWNED (ACTIVE)"
					elseif def.PassId <= 0 then
						return string.format("> R$ %d (SOON)", def.PriceRobux)
					end
					return string.format("> BUY R$ %d", def.PriceRobux)
				end,
				BackgroundColor3 = function()
					if isOwned() or def.PassId <= 0 then
						return C.Track
					end
					return col
				end,
				TextColor3 = function()
					if isOwned() then
						return C.Cash
					elseif def.PassId <= 0 then
						return C.Amber
					end
					return C.Ink
				end,
				StrokeColor = function()
					if isOwned() then
						return C.Cash
					elseif def.PassId <= 0 then
						return C.Amber
					end
					return C.Bright
				end,
				Activated = function()
					SfxPlayer.Play("UiClick")
					Network.PromptGamePass.send({ id = passKey })
				end,
			}),
		},
	})
end

return function(props: UpgradeBayProps): Frame
	local C = VideTheme.Colors
	local activeTab = source("Status" :: ShopTab)
	local modalRef: Frame? = nil
	local wasOpen = false

	local cashAttr = VideTheme.useAttribute(localPlayer, "Cash", 0)
	local cubesMadeAttr = VideTheme.useAttribute(localPlayer, "CubesMade", 0)
	local equippedFistAttr = VideTheme.useAttribute(localPlayer, "EquippedFist", "Scrap")
	local equippedSkinAttr = VideTheme.useAttribute(localPlayer, "EquippedFistSkin", "Default")

	local function cashFn(): number
		local v = cashAttr()
		return if typeof(v) == "number" then v else 0
	end
	local function cubesMadeFn(): number
		local v = cubesMadeAttr()
		return if typeof(v) == "number" then v else 0
	end

	effect(function()
		local open = props.Open()
		if open and not wasOpen and modalRef then
			VideTheme.PlayGlitchIn(modalRef, computeShopPosition(props.Viewport), 0.04, C.Amber)
		end
		wasOpen = open
	end)

	local function makeTabButton(order: number, name: string, tabKey: ShopTab, label: string, iconId: string, widthPx: number): TextButton
		local function isActive(): boolean
			return activeTab() == tabKey
		end
		return create("TextButton")({
			Name = name,
			LayoutOrder = order,
			Size = UDim2.fromOffset(widthPx, 30),
			BorderSizePixel = 0,
			Text = "",
			AutoButtonColor = false,
			BackgroundColor3 = function()
				return if isActive() then C.Amber else C.Track
			end,
			ZIndex = 14,
			Activated = function()
				SfxPlayer.Play("UiClick")
				activeTab(tabKey)
			end,
			VideTheme.BorderStroke(function()
				return if isActive() then C.Bright else C.Dim
			end, 2),
			VideTheme.PixelIcon({
				Image = iconId,
				Size = 18,
				Position = UDim2.fromOffset(7, 6),
				ImageColor3 = function()
					return if isActive() then C.Ink else C.Amber
				end,
				ZIndex = 15,
			}),
			create("TextLabel")({
				Size = UDim2.new(1, -31, 1, 0),
				Position = UDim2.fromOffset(28, 0),
				BackgroundTransparency = 1,
				Font = VideTheme.Fonts.Pixel,
				TextSize = 12,
				TextXAlignment = Enum.TextXAlignment.Left,
				Text = label,
				TextColor3 = function()
					return if isActive() then C.Ink else C.Bright
				end,
				ZIndex = 15,
			}),
		}) :: TextButton
	end

	-- Tab 1: PLAYER (Status)
	local statusChildren: { Instance } = { EquippedClassSkillCard(cashFn) }
	for idx, id in UpgradeConfig.ORDER do
		table.insert(statusChildren, UpgradeCard(id, idx + 1, cashFn))
	end

	-- Tab 2: CRUSHER (Compactor)
	local compactorCards: { Instance } = {}
	for idx, id in UpgradeConfig.COMPACTOR_ORDER do
		table.insert(compactorCards, UpgradeCard(id, idx, cashFn))
	end

	-- Tab 4: FISTS
	local fistChildren: { Instance } = {}
	for idx, fid in ScrapLoopMath.FIST_ORDER do
		table.insert(fistChildren, FistCard(fid, idx, cashFn, cubesMadeFn, equippedFistAttr))
	end
	for idx, sid in FistSkinConfig.SKIN_ORDER do
		table.insert(fistChildren, SkinCard(sid, 100 + idx, equippedSkinAttr, props.OnToast))
	end

	-- Tab 5: SCRAPDEX
	local dexAttrs: { () -> any } = {}
	local dexCards: { Instance } = {}
	local dexOrder = 0
	for _, kind in ScrapLoopMath.SPECIAL_ORDER do
		dexOrder += 1
		local def = ScrapLoopMath.SPECIAL_DEFS[kind]
		local a = VideTheme.useAttribute(localPlayer, "Dex_" .. kind, nil :: any)
		table.insert(dexAttrs, a)
		table.insert(dexCards, DexCard({
			Order = dexOrder,
			EntryKind = "Special",
			Id = kind,
			TitleName = def.DisplayName,
			ColorRGB = def.MainColorRGB,
			FoundInfo = string.format("CUBE VAL: %dx | +$%d | +%d%% BATT", def.CubeValueUnits, def.InstantCash, def.BatteryRestore),
			HintInfo = "Break deep/heavy piles or boost Rare Luck to discover!",
			IconId = VideTheme.Icons.Cube,
		}, a))
	end
	for _, mid in ScrapLoopMath.MUTATION_ORDER do
		dexOrder += 1
		local mDef = ScrapLoopMath.MUTATION_DEFS[mid]
		local a = VideTheme.useAttribute(localPlayer, "DexMut_" .. mid, nil :: any)
		table.insert(dexAttrs, a)
		table.insert(dexCards, DexCard({
			Order = dexOrder,
			EntryKind = "Mutation",
			Id = mid,
			TitleName = mDef.DisplayName .. " MUTATION",
			ColorRGB = mDef.ColorRGB,
			FoundInfo = string.format("CUBE MULTI: %.2fx | PURE >= 7/10 IN BATCH", mDef.Multiplier),
			HintInfo = "Hunt glowing aura piles in the yard!",
			IconId = VideTheme.Icons.Cash,
		}, a))
	end
	for _, rec in ScrapLoopMath.FUSION_RECIPES do
		dexOrder += 1
		local a = VideTheme.useAttribute(localPlayer, "DexMut_" .. rec.Id, nil :: any)
		table.insert(dexAttrs, a)
		table.insert(dexCards, DexCard({
			Order = dexOrder,
			EntryKind = "Fusion",
			Id = rec.Id,
			TitleName = rec.DisplayName .. " FUSION",
			ColorRGB = rec.ColorRGB,
			FoundInfo = string.format("HYBRID CUBE: %.1fx | %s+%s (%d+%d)", rec.Multiplier, string.upper(rec.MutA), string.upper(rec.MutB), rec.MinEach, rec.MinEach),
			HintInfo = string.format("Mix %d %s + %d %s scrap in Compactor!", rec.MinEach, string.upper(rec.MutA), rec.MinEach, string.upper(rec.MutB)),
			IconId = VideTheme.Icons.Compactor,
		}, a))
	end

	-- Tab 6: PASSES
	local passCards: { Instance } = {}
	for idx, passKey in GamePassConfig.PASS_ORDER do
		table.insert(passCards, PassCard(passKey, idx))
	end

	local function getDexHeaderSummary(): string
		for _, a in dexAttrs do
			a()
		end
		local discCount = UpgradeConfig.GetDiscoveredCount(localPlayer)
		local dexMult = ScrapLoopMath.GetScrapdexBonusMultiplier(discCount)
		local mutFound = 0
		for _, mid in ScrapLoopMath.MUTATION_ORDER do
			if localPlayer:GetAttribute("DexMut_" .. mid) == true then
				mutFound += 1
			end
		end
		for _, rec in ScrapLoopMath.FUSION_RECIPES do
			if localPlayer:GetAttribute("DexMut_" .. rec.Id) == true then
				mutFound += 1
			end
		end
		return string.format(
			"> DROPS: %d/%d (+%d%%) | MUTATIONS & FUSIONS: %d/%d",
			discCount,
			#ScrapLoopMath.SPECIAL_ORDER,
			math.round((dexMult - 1) * 100),
			mutFound,
			#ScrapLoopMath.MUTATION_ORDER + #ScrapLoopMath.FUSION_RECIPES
		)
	end

	return VideTheme.TerminalPanel({
		Name = "UpgradeBayModal",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = function()
			return computeShopPosition(props.Viewport)
		end,
		Size = UDim2.fromOffset(704, 396),
		Visible = props.Open,
		ZIndex = 12,
		StrokeColor = C.Amber,
		BgColor = C.Bg,
		BgTransparency = 0.04,
		Scale = function()
			return computeShopScale(props.Viewport)
		end,
		HeaderTitle = "> SYS // POWER_DOCK_UPGRADES",
		HeaderHeight = 26,
		HeaderTextSize = 15,
		HeaderChildren = {
			create("TextLabel")({
				AnchorPoint = Vector2.new(1, 0),
				Position = function()
					return UDim2.new(1, if props.Viewport.IsTouch() then -54 else -40, 0, 0)
				end,
				Size = UDim2.fromOffset(112, 26),
				BackgroundTransparency = 1,
				Font = VideTheme.Fonts.Pixel,
				TextSize = 16,
				TextXAlignment = Enum.TextXAlignment.Right,
				TextColor3 = C.Ink,
				Text = function()
					return string.format("$%d", cashFn())
				end,
				ZIndex = 14,
			}),
			create("TextButton")({
				Name = "ShopAudioButton",
				AnchorPoint = Vector2.new(1, 0.5),
				Position = function()
					local rightOff = if props.Viewport.IsTouch() then -174 else -160
					return UDim2.new(1, rightOff - 74, 0, 13)
				end,
				Size = UDim2.fromOffset(52, 20),
				BackgroundColor3 = C.Ink,
				BorderSizePixel = 0,
				Font = VideTheme.Fonts.Mono,
				TextSize = 12,
				TextColor3 = C.Bright,
				Text = "VOL",
				ZIndex = 15,
				Activated = function()
					SfxPlayer.Play("UiClick")
					props.OnToggleAudio()
				end,
			}),
			create("TextButton")({
				Name = "ShopMusicButton",
				AnchorPoint = Vector2.new(1, 0.5),
				Position = function()
					local rightOff = if props.Viewport.IsTouch() then -174 else -160
					return UDim2.new(1, rightOff, 0, 13)
				end,
				Size = UDim2.fromOffset(68, 20),
				BackgroundColor3 = C.Ink,
				BorderSizePixel = 0,
				Font = VideTheme.Fonts.Mono,
				TextSize = 12,
				TextColor3 = function()
					return if props.MusicMuted() then C.Dim else C.Amber
				end,
				Text = function()
					return if props.MusicMuted() then "BGM:OFF" else "BGM:ON"
				end,
				ZIndex = 15,
				Activated = function()
					SfxPlayer.Play("UiClick")
					props.OnToggleMusic()
				end,
			}),
			create("TextButton")({
				Name = "CloseShopButton",
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.fromScale(1, 0),
				Size = function()
					return UDim2.fromOffset(if props.Viewport.IsTouch() then 48 else 34, 26)
				end,
				BackgroundColor3 = C.Ink,
				BorderSizePixel = 0,
				Font = VideTheme.Fonts.Mono,
				TextSize = 15,
				TextColor3 = C.Bright,
				Text = "[X]",
				ZIndex = 15,
				Activated = function()
					props.OnClose()
				end,
			}),
		},
		Scanlines = 32,
		CornerTicks = 5,
		Children = {
			action(function(inst: Instance)
				modalRef = inst :: Frame
			end),

			create("Frame")({
				Name = "UpgradeTabBar",
				Position = UDim2.fromOffset(12, 32),
				Size = UDim2.new(1, -24, 0, 32),
				BackgroundTransparency = 1,
				ClipsDescendants = false,
				ZIndex = 13,
				VideTheme.StrokeSafePad(),
				create("UIListLayout")({
					FillDirection = Enum.FillDirection.Horizontal,
					SortOrder = Enum.SortOrder.LayoutOrder,
					Padding = UDim.new(0, 5),
				}),
				makeTabButton(1, "TabStatus", "Status", "PLAYER", VideTheme.Icons.Power, 106),
				makeTabButton(2, "TabCompactor", "Compactor", "CRUSHER", VideTheme.Icons.Compactor, 112),
				makeTabButton(3, "TabAbility", "Ability", "BOTS", VideTheme.Icons.Scrap, 94),
				makeTabButton(4, "TabFists", "Fists", "FISTS", VideTheme.Icons.Turbo, 98),
				makeTabButton(5, "TabScrapdex", "Scrapdex", "SCRAPDEX", VideTheme.Icons.Cube, 116),
				makeTabButton(6, "TabPasses", "Passes", "PASSES", VideTheme.Icons.Cash, 106),
			}),

			-- Tab 1: StatusGridHolder
			VideTheme.StrokeSafeGrid({
				Name = "StatusGridHolder",
				Position = UDim2.fromOffset(12, 72),
				Size = UDim2.new(1, -24, 1, -78),
				Visible = function()
					return activeTab() == "Status"
				end,
				ZIndex = 13,
				Scroll = true,
				CellSize = UDim2.fromOffset(322, 114),
				CellPadding = UDim2.fromOffset(12, 10),
				Children = statusChildren,
			}),

			-- Tab 2: CompactorPanel
			create("Frame")({
				Name = "CompactorPanel",
				Size = UDim2.new(1, -24, 1, -72),
				Position = UDim2.fromOffset(12, 66),
				BackgroundTransparency = 1,
				Visible = function()
					return activeTab() == "Compactor"
				end,
				ZIndex = 13,
				VideTheme.StrokeSafeGrid({
					Name = "CompactorGridHolder",
					Position = UDim2.fromOffset(0, 0),
					Size = UDim2.new(1, 0, 1, -68),
					ZIndex = 13,
					Scroll = false,
					CellSize = UDim2.fromOffset(330, 114),
					CellPadding = UDim2.fromOffset(12, 10),
					Children = compactorCards,
				}),
				VideTheme.TerminalPanel({
					Name = "CompactorInfoBanner",
					AnchorPoint = Vector2.new(0, 1),
					Position = UDim2.fromScale(0, 1),
					Size = UDim2.new(1, 0, 0, 62),
					ZIndex = 14,
					StrokeColor = C.Dim,
					BgColor = C.Bezel,
					BgTransparency = 0.08,
					Children = {
						create("TextLabel")({
							Position = UDim2.fromOffset(12, 6),
							Size = UDim2.new(1, -24, 0, 18),
							BackgroundTransparency = 1,
							Font = VideTheme.Fonts.Pixel,
							TextSize = 14,
							TextXAlignment = Enum.TextXAlignment.Left,
							TextColor3 = C.Amber,
							Text = "> COMPACTOR // FAST BULK + AUTO-FEED + TWIN CUBES",
							ZIndex = 15,
						}),
						create("TextLabel")({
							Position = UDim2.fromOffset(12, 26),
							Size = UDim2.new(1, -24, 0, 32),
							BackgroundTransparency = 1,
							Font = VideTheme.Fonts.Mono,
							TextSize = 12,
							TextWrapped = true,
							TextXAlignment = Enum.TextXAlignment.Left,
							TextYAlignment = Enum.TextYAlignment.Top,
							TextColor3 = C.Bright,
							Text = "Base feed starts at 4x scrap! Upgrade BULK LOADER Lv.2+ for Auto-Feed when standing at the Compactor.",
							ZIndex = 15,
						}),
					},
				}),
			}),

			BotsPanel(function()
				return activeTab() == "Ability"
			end, cashFn),

			-- Tab 4: FISTS
			VideTheme.StrokeSafeGrid({
				Name = "FistGridHolder",
				Position = UDim2.fromOffset(12, 66),
				Size = UDim2.new(1, -24, 1, -72),
				Visible = function()
					return activeTab() == "Fists"
				end,
				ZIndex = 13,
				Scroll = true,
				CellSize = UDim2.fromOffset(322, 174),
				CellPadding = UDim2.fromOffset(12, 12),
				Children = fistChildren,
			}),

			-- Tab 5: SCRAPDEX
			create("Frame")({
				Name = "ScrapdexPanel",
				Size = UDim2.new(1, -24, 1, -72),
				Position = UDim2.fromOffset(12, 66),
				BackgroundTransparency = 1,
				Visible = function()
					return activeTab() == "Scrapdex"
				end,
				ZIndex = 13,
				create("TextLabel")({
					Size = UDim2.new(1, 0, 0, 26),
					BackgroundColor3 = C.Track,
					BorderSizePixel = 0,
					Font = VideTheme.Fonts.Pixel,
					TextSize = 14,
					TextColor3 = C.Cash,
					Text = getDexHeaderSummary,
					ZIndex = 14,
				}),
				VideTheme.StrokeSafeGrid({
					Name = "ScrapdexGridHolder",
					Position = UDim2.fromOffset(0, 34),
					Size = UDim2.new(1, 0, 1, -34),
					ZIndex = 13,
					Scroll = true,
					CellSize = UDim2.fromOffset(322, 108),
					CellPadding = UDim2.fromOffset(12, 10),
					Children = dexCards,
				}),
			}),

			-- Tab 6: PASSES
			create("Frame")({
				Name = "PassesPanel",
				Size = UDim2.new(1, -24, 1, -72),
				Position = UDim2.fromOffset(12, 66),
				BackgroundTransparency = 1,
				Visible = function()
					return activeTab() == "Passes"
				end,
				ZIndex = 13,
				VideTheme.TerminalPanel({
					Size = UDim2.new(1, 0, 0, 44),
					ZIndex = 14,
					StrokeColor = C.Dim,
					BgColor = C.Track,
					BgTransparency = 0.06,
					Children = {
						VideTheme.PixelIcon({
							Image = VideTheme.Icons.Cash,
							Size = 26,
							Position = UDim2.fromOffset(10, 9),
							ImageColor3 = C.Amber,
							ZIndex = 15,
						}),
						create("TextLabel")({
							Position = UDim2.fromOffset(44, 4),
							Size = UDim2.new(1, -54, 0, 18),
							BackgroundTransparency = 1,
							Font = VideTheme.Fonts.Pixel,
							TextSize = 14,
							TextXAlignment = Enum.TextXAlignment.Left,
							TextColor3 = C.Amber,
							Text = "PERMANENT PASSES // ACTIVE EVERY SHIFT",
							ZIndex = 15,
						}),
						create("TextLabel")({
							Position = UDim2.fromOffset(44, 22),
							Size = UDim2.new(1, -54, 0, 18),
							BackgroundTransparency = 1,
							Font = VideTheme.Fonts.Mono,
							TextSize = 12,
							TextXAlignment = Enum.TextXAlignment.Left,
							TextColor3 = C.Bright,
							Text = "One-time unlock synced across Lobby & Yard.",
							ZIndex = 15,
						}),
					},
				}),
				VideTheme.StrokeSafeGrid({
					Position = UDim2.fromOffset(0, 50),
					Size = UDim2.new(1, 0, 1, -50),
					ZIndex = 13,
					Scroll = false,
					CellSize = UDim2.fromOffset(330, 124),
					CellPadding = UDim2.fromOffset(12, 8),
					Children = passCards,
				}),
			}),
		},
	})
end
