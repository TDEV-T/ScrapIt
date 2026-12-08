--!strict

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Packages = ReplicatedStorage:WaitForChild("Packages")
local Vide = require(Packages:WaitForChild("vide"))

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local ScrapLoopMath = require(Shared:WaitForChild("ScrapLoopMath"))
local UpgradeConfig = require(Shared:WaitForChild("UpgradeConfig"))
local VideTheme = require(Shared:WaitForChild("VideTheme"))

local GrabController = require(script.Parent.Parent:WaitForChild("GrabController"))
local PunchController = require(script.Parent.Parent:WaitForChild("PunchController"))
local ClassVfxController = require(script.Parent.Parent:WaitForChild("ClassVfxController"))
local SfxPlayer = require(script.Parent.Parent:WaitForChild("SfxPlayer"))

local create = Vide.create
local source = Vide.source
local effect = Vide.effect
local cleanup = Vide.cleanup
local action = Vide.action

export type TargetPromptState = {
	Visible: boolean,
	Key: string,
	Text: string,
	TextColor: Color3,
	StrokeColor: Color3,
	Width: number,
	ShowHp: boolean,
	HpRatio: number,
	CrosshairSize: number,
	CrosshairColor: Color3,
}

export type MobileActionState = {
	Visible: boolean,
	Label: string,
	Icon: string,
	Accent: Color3,
}

export type CombatHudProps = {
	Viewport: VideTheme.ViewportState,
	AnyModalOpen: () -> boolean,
	CursorFree: () -> boolean,
	MusicMuted: () -> boolean,
	CompactorStored: () -> number,
	CompactorCapacity: () -> number,
	CompactorState: () -> string,
	GridPlaced: () -> number,
	GridLayer: () -> number,
	NowSec: () -> number,
	HitMarkerTimer: () -> number,
	TargetPrompt: () -> TargetPromptState,
	MobileAction: () -> MobileActionState,
	ToastSignal: () -> { Id: number, Text: string, BgColor: Color3 }?,
	OnToggleShop: () -> (),
	OnOpenShop: () -> (),
	OnToggleAudio: () -> (),
	OnToggleMusic: () -> (),
}

local localPlayer = Players.LocalPlayer

local CLASS_ICON_MAP: { [string]: string } = {
	Fighter = VideTheme.Icons.ClassFighter,
	Blackhole = VideTheme.Icons.ClassBlackhole,
	Gojo = VideTheme.Icons.ClassGojo,
	Void = VideTheme.Icons.Turbo,
	Barrier = VideTheme.Icons.Magnet,
}

local DARK_BTN_BG = Color3.fromRGB(12, 14, 18)
local DARK_BTN_RING = Color3.fromRGB(238, 242, 248)

local function formatClock(sec: number): string
	local s = math.max(0, math.floor(sec))
	return string.format("%02d:%02d", math.floor(s / 60), s % 60)
end

local function makeCircleCorner(): UICorner
	return create("UICorner")({
		CornerRadius = UDim.new(0.5, 0),
	}) :: UICorner
end

local function makeCircleFrame(size: UDim2, pos: UDim2, bgCol: Color3, bgTransp: number, zIdx: number, children: { any }?): Frame
	local tbl: { [any]: any } = {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = pos,
		Size = size,
		BackgroundColor3 = bgCol,
		BackgroundTransparency = bgTransp,
		BorderSizePixel = 0,
		ZIndex = zIdx,
		makeCircleCorner(),
	}
	if children then
		for _, ch in ipairs(children) do
			table.insert(tbl, ch)
		end
	end
	return create("Frame")(tbl) :: Frame
end

local function bindHoldButton(btn: GuiButton, onHoldChanged: (boolean) -> ())
	local activeTouchInput: InputObject? = nil
	local c1 = btn.InputBegan:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			if activeTouchInput == nil then
				activeTouchInput = input
				onHoldChanged(true)
			end
		end
	end)
	local c2 = UserInputService.InputEnded:Connect(function(input: InputObject)
		if activeTouchInput and input == activeTouchInput then
			activeTouchInput = nil
			onHoldChanged(false)
		end
	end)
	local c3 = UserInputService.WindowFocusReleased:Connect(function()
		if activeTouchInput then
			activeTouchInput = nil
			onHoldChanged(false)
		end
	end)
	return function()
		c1:Disconnect()
		c2:Disconnect()
		c3:Disconnect()
	end
end

return function(props: CombatHudProps): { Instance }
	local C = VideTheme.Colors

	-- ReplicatedStorage Match Attributes
	local matchStateAttr = VideTheme.useAttribute(ReplicatedStorage, "MatchState", "Waiting")
	local matchTimeLeftAttr = VideTheme.useAttribute(ReplicatedStorage, "MatchTimeLeft", 0)
	local trashRemAttr = VideTheme.useAttribute(ReplicatedStorage, "TrashRemaining", 0)
	local trashTotAttr = VideTheme.useAttribute(ReplicatedStorage, "TrashTotal", 0)
	local roundStackedAttr = VideTheme.useAttribute(ReplicatedStorage, "RoundCubesStacked", 0)
	local quotaMetAttr = VideTheme.useAttribute(ReplicatedStorage, "QuotaMet", false)

	-- LocalPlayer Attributes
	local cashAttr = VideTheme.useAttribute(localPlayer, "Cash", 0)
	local scrapAttr = VideTheme.useAttribute(localPlayer, "Scrap", 0)
	local cubesAttr = VideTheme.useAttribute(localPlayer, "Cubes", 0)
	local eqClassAttr = VideTheme.useAttribute(localPlayer, "EquippedClass", "Fighter")
	local abilityReadyAttr = VideTheme.useAttribute(localPlayer, "AbilityReadyAt", 0)
	local abilityCdAttr = VideTheme.useAttribute(localPlayer, "AbilityCooldown", Config.VOID_COOLDOWN)
	local classSkillReadyAttr = VideTheme.useAttribute(localPlayer, "ClassSkillReadyAt", 0)
	local barrierRepulseReadyAttr = VideTheme.useAttribute(localPlayer, "BarrierRepulseReadyAt", 0)
	local barrierFieldAttr = VideTheme.useAttribute(localPlayer, "BarrierField", false)
	local barrierChargeStartAttr = VideTheme.useAttribute(localPlayer, "BarrierChargeStartAt", 0)
	local botUnitAttr = VideTheme.useAttribute(localPlayer, UpgradeConfig.AttrName("BotUnit"), nil :: any)

	-- Track all upgrade attrs cleanly for UpgradeDock / UpgradeComputer / MaxScrap reactivity
	local allUpgradeAttrs: { () -> any } = {}
	for _, id in UpgradeConfig.ALL_ORDER do
		table.insert(allUpgradeAttrs, VideTheme.useAttribute(localPlayer, UpgradeConfig.AttrName(id), nil :: any))
	end
	local function touchUpgradeAttrs()
		for _, fn in ipairs(allUpgradeAttrs) do
			fn()
		end
	end

	-- Blinking terminal cursor
	local cursorBlink = source(true)
	local cursorRunning = true
	task.spawn(function()
		while cursorRunning do
			task.wait(0.48)
			if cursorRunning then
				cursorBlink(not cursorBlink())
			end
		end
	end)
	cleanup(function()
		cursorRunning = false
	end)

	-- Animated label flashes & toast/glitch effects
	local scrapLblRef: TextLabel? = nil
	local cashLblRef: TextLabel? = nil
	local invPanelRef: Frame? = nil
	local cursorBadgeRef: TextLabel? = nil
	local targetFrameRef: Frame? = nil
	local toastRef: TextLabel? = nil
	local toastStrokeRef: UIStroke? = nil

	local prevScrap = tonumber(scrapAttr()) or 0
	local prevCash = tonumber(cashAttr()) or 0
	local function flashLabel(lbl: TextLabel?, baseCol: Color3)
		if not lbl then
			return
		end
		lbl.TextColor3 = C.Flash
		TweenService:Create(lbl, TweenInfo.new(0.20, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			TextColor3 = baseCol,
		}):Play()
	end

	effect(function()
		local scrap = tonumber(scrapAttr()) or 0
		touchUpgradeAttrs()
		local maxScrap = UpgradeConfig.GetPlayerStats(localPlayer).MaxScrap
		local col = if scrap >= maxScrap then C.Alert else C.Bright
		if scrap > prevScrap then
			flashLabel(scrapLblRef, col)
		elseif scrapLblRef then
			scrapLblRef.TextColor3 = col
		end
		prevScrap = scrap
	end)

	effect(function()
		local cash = tonumber(cashAttr()) or 0
		if cash > prevCash then
			flashLabel(cashLblRef, C.Cash)
			if invPanelRef then
				VideTheme.PlayGlitchPulse(invPanelRef, C.Dim)
			end
		end
		prevCash = cash
	end)

	local wasCursorFree = false
	effect(function()
		local cf = props.CursorFree()
		if cf and not wasCursorFree and cursorBadgeRef then
			VideTheme.PlayGlitchIn(cursorBadgeRef, UDim2.new(0.5, 0, 0, 82), 0.04, C.Bright)
		end
		wasCursorFree = cf
	end)

	local lastPromptKey = ""
	effect(function()
		local tp = props.TargetPrompt()
		if tp.Visible and tp.Key ~= lastPromptKey and targetFrameRef then
			lastPromptKey = tp.Key
			local basePos = if props.Viewport.Compact() then UDim2.new(0.5, 0, 0.5, 18) else UDim2.new(0.5, 0, 0.5, 24)
			VideTheme.PlayGlitchIn(targetFrameRef, basePos, 0.14, tp.StrokeColor)
		elseif not tp.Visible then
			lastPromptKey = ""
		end
	end)

	local lastToastId = 0
	effect(function()
		local t = props.ToastSignal()
		if t and t.Id ~= lastToastId and toastRef and toastStrokeRef then
			lastToastId = t.Id
			local myId = t.Id
			local matchBottomY = math.ceil(6 + 48 * props.Viewport.HudScale() + 6)
			local tPos = if props.Viewport.Compact() then UDim2.new(0.5, 0, 0, matchBottomY) else UDim2.new(0.5, 0, 0.145, 0)
			toastRef.Text = "> " .. string.upper(t.Text)
			toastRef.BackgroundColor3 = t.BgColor
			toastRef.TextTransparency = 0
			toastStrokeRef.Transparency = 0
			VideTheme.PlayGlitchIn(toastRef, tPos, 0.06, C.Bright)
			task.delay(1.45, function()
				if lastToastId ~= myId or not toastRef or not toastStrokeRef then
					return
				end
				TweenService:Create(toastRef, TweenInfo.new(0.3), {
					BackgroundTransparency = 1,
					TextTransparency = 1,
				}):Play()
				TweenService:Create(toastStrokeRef, TweenInfo.new(0.3), {
					Transparency = 1,
				}):Play()
			end)
		end
	end)

	-- World UpgradeComputer 3D SurfaceGui + Prompt (streaming-safe retry loop)
	local pcCash = source("$0")
	local pcStatus = source("> READY! $25+")
	local pcStatusCol = source(C.Cash)

	effect(function()
		local cash = tonumber(cashAttr()) or 0
		touchUpgradeAttrs()
		local cheapest, canBuyAny = UpgradeConfig.GetCheapestAffordableCost(localPlayer)
		pcCash(string.format("$%d", cash))
		if canBuyAny then
			pcStatus(string.format("> READY! $%d+", cheapest or 0))
			pcStatusCol(C.Cash)
		elseif cheapest then
			pcStatus(string.format("> NEXT: $%d", cheapest))
			pcStatusCol(C.Amber)
		else
			pcStatus("> MAXED!")
			pcStatusCol(C.Bright)
		end
	end)

	local pcMounted = true
	local pcUnmount: (() -> ())? = nil
	local pcPromptConn: RBXScriptConnection? = nil
	task.spawn(function()
		local upgPc = workspace:WaitForChild("UpgradeComputer", 15)
		if not upgPc or not pcMounted then
			return
		end
		local scr: Instance? = nil
		local promptInst: Instance? = nil
		for _ = 1, 40 do
			if not pcMounted then
				return
			end
			scr = upgPc:FindFirstChild("UC_ScreenPlate", true)
			promptInst = upgPc:FindFirstChild("UpgradeComputerPrompt", true)
			if scr and scr:IsA("BasePart") and promptInst and promptInst:IsA("ProximityPrompt") then
				break
			end
			task.wait(0.25)
		end
		if not pcMounted then
			return
		end
		if scr and scr:IsA("BasePart") then
			local existing = scr:FindFirstChild("UpgradePcSurface")
			if existing then
				existing:Destroy()
			end
			pcUnmount = Vide.mount(function()
				return create("SurfaceGui")({
					Name = "UpgradePcSurface",
					Face = Enum.NormalId.Front,
					SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud,
					PixelsPerStud = 55,
					LightInfluence = 0.2,
					AlwaysOnTop = false,
					create("Frame")({
						Size = UDim2.fromScale(1, 1),
						BackgroundColor3 = C.Bg,
						BorderSizePixel = 0,
						create("TextLabel")({
							Size = UDim2.fromScale(1, 0.26),
							BackgroundColor3 = C.Amber,
							BorderSizePixel = 0,
							Font = VideTheme.Fonts.Pixel,
							TextScaled = true,
							TextColor3 = C.Ink,
							Text = "> UPGRADE_PC",
						}),
						create("TextLabel")({
							Position = UDim2.fromScale(0.06, 0.30),
							Size = UDim2.fromScale(0.88, 0.24),
							BackgroundTransparency = 1,
							Font = VideTheme.Fonts.Pixel,
							TextScaled = true,
							TextColor3 = C.Cash,
							Text = pcCash,
						}),
						create("TextLabel")({
							Position = UDim2.fromScale(0.06, 0.56),
							Size = UDim2.fromScale(0.88, 0.20),
							BackgroundTransparency = 1,
							Font = VideTheme.Fonts.Mono,
							TextScaled = true,
							TextColor3 = pcStatusCol,
							Text = pcStatus,
						}),
						create("TextLabel")({
							Position = UDim2.fromScale(0.06, 0.78),
							Size = UDim2.fromScale(0.88, 0.16),
							BackgroundTransparency = 1,
							Font = VideTheme.Fonts.Mono,
							TextScaled = true,
							TextColor3 = C.Bright,
							Text = "[TAP / E] OPEN SHOP & AUDIO",
						}),
					}),
				})
			end, scr)
		end
		if promptInst and promptInst:IsA("ProximityPrompt") then
			pcPromptConn = promptInst.Triggered:Connect(function(triggerPlr: Player)
				if triggerPlr == localPlayer then
					props.OnOpenShop()
				end
			end)
		end
	end)
	cleanup(function()
		pcMounted = false
		if pcPromptConn then
			pcPromptConn:Disconnect()
			pcPromptConn = nil
		end
		if pcUnmount then
			pcUnmount()
			pcUnmount = nil
		end
	end)

	-- Skill state computed helper
	local function getSkillInfo()
		eqClassAttr()
		local pStats = UpgradeConfig.GetPlayerStats(localPlayer)
		local cid = pStats.EquippedClass
		local cDef = ScrapLoopMath.CLASS_DEFS[cid] or ScrapLoopMath.CLASS_DEFS.Fighter
		local accentCol = Color3.fromRGB(cDef.AccentColorRGB[1], cDef.AccentColorRGB[2], cDef.AccentColorRGB[3])
		local nowSec = props.NowSec()

		if cid == "Barrier" then
			local repLeft = math.max(0, (tonumber(barrierRepulseReadyAttr()) or 0) - nowSec)
			local fieldOn = barrierFieldAttr() == true
			local chargeAt = tonumber(barrierChargeStartAttr()) or 0
			local totalCd = Config.BARRIER_REPULSE_COOLDOWN
			return cid, cDef, accentCol, repLeft, totalCd, fieldOn, chargeAt, pStats.ClassSkillLevel, nowSec
		end

		local readyAt = if cid == "Void"
			then (tonumber(abilityReadyAttr()) or 0)
			else (tonumber(classSkillReadyAttr()) or 0)
		local totalCd = if cid == "Void"
			then (tonumber(abilityCdAttr()) or Config.VOID_COOLDOWN)
			else ScrapLoopMath.GetClassSkillSpec(cid, pStats.ClassSkillLevel, pStats.PunchDamage).Cooldown
		local cdLeft = math.max(0, readyAt - nowSec)
		return cid, cDef, accentCol, cdLeft, totalCd, false, 0, pStats.ClassSkillLevel, nowSec
	end

	-- Match terminal derived values
	local function getMatchInfo()
		local phase = tostring(matchStateAttr() or "Waiting")
		local timeLeft = tonumber(matchTimeLeftAttr()) or 0
		local rem = tonumber(trashRemAttr()) or 0
		local tot = tonumber(trashTotAttr()) or 0
		local roundStacked = tonumber(roundStackedAttr()) or 0
		local quotaMet = quotaMetAttr() == true
		local compact = props.Viewport.Compact()
		local layer = props.GridLayer()

		if phase == "Active" then
			local cleared = math.max(0, tot - rem)
			local pct = if tot > 0 then math.floor((cleared / tot) * 100) else 0
			local urgent = timeLeft <= 20
			local hdr = if compact then "> SCRAP_RUN" elseif quotaMet then "> SCRAP_RUN // QUOTA MET!" else "> SCRAP_RUN // CLEAR THE YARD"
			local st = if props.Viewport.IsTouch()
				then string.format("JUNK: %d/%d | CUBE: %d | %d%%", rem, tot, roundStacked, pct)
				else string.format("JUNK: %d/%d LEFT | CUBES: %d | CLEAR: %d%%", rem, tot, roundStacked, pct)
			local col = if quotaMet then C.Cash elseif rem <= Config.MATCH_AUTO_HIGHLIGHT_REMAINING then C.Cash else C.Bright
			local fillCol = if urgent then C.Alert elseif quotaMet then C.Cash else C.Amber
			local ratio = if tot > 0 then math.clamp(rem / tot, 0, 1) else 0
			return hdr, timeLeft, if urgent then C.Alert else C.Ink, st, col, ratio, fillCol
		elseif phase == "Spawning" then
			return if compact then "> SCRAP_RUN" else "> SCRAP_RUN // DROPPING JUNK", timeLeft, C.Ink, "> DROPPING TALL TRASH MOUNTAINS...", C.Bright, 1, C.Bright
		elseif phase == "Cleared" then
			return if compact then "> SCRAP_RUN" else "> SCRAP_RUN // YARD CLEARED!", timeLeft, C.Ink, string.format("CLEARED 100%%! | CUBES: %d | TOWER: L%d", roundStacked, layer), C.Cash, 1, C.Cash
		elseif phase == "TimeUp" then
			local cleared = math.max(0, tot - rem)
			local pct = if tot > 0 then math.floor((cleared / tot) * 100) else 0
			local hdr = if compact then "> SCRAP_RUN" elseif quotaMet then "> SCRAP_RUN // COMPLETE" else "> SCRAP_RUN // TIME UP"
			local st = string.format("CLEAR: %d%% | CUBES: %d | TOWER: L%d", pct, roundStacked, layer)
			return hdr, timeLeft, if quotaMet then C.Cash else C.Alert, st, if quotaMet then C.Cash else C.Alert, if quotaMet then 1 else 0, if quotaMet then C.Cash else C.Alert
		end
		return if compact then "> SCRAP_RUN" else "> SCRAP_RUN // STANDBY", timeLeft, C.Ink, "> WAITING FOR SCRAPPERS...", C.Amber, 0, C.Dim
	end

	-- Inventory helper builder
	local function buildInvSlot(
		order: number,
		name: string,
		iconId: string,
		textFn: () -> string,
		fillRatioFn: () -> number,
		fillColFn: () -> Color3,
		textColFn: (() -> Color3) | Color3,
		lblAction: ((Instance) -> ())?
	): Frame
		local compact = function() return props.Viewport.Compact() end
		local barFillFn = fillRatioFn
		return create("Frame")({
			Name = name,
			LayoutOrder = order,
			Size = function()
				return if compact() then UDim2.fromOffset(50, 42) else UDim2.fromOffset(86, 72)
			end,
			BackgroundColor3 = C.Track,
			BackgroundTransparency = 0.48,
			BorderSizePixel = 0,
			ZIndex = 4,
			VideTheme.BorderStroke(C.Dim, 1),
			VideTheme.PixelIcon({
				Image = iconId,
				Size = function()
					return if compact() then UDim2.fromOffset(20, 20) else UDim2.fromOffset(26, 26)
				end,
				AnchorPoint = Vector2.new(0.5, 0),
				Position = function()
					return if compact() then UDim2.new(0.5, 0, 0, 2) else UDim2.new(0.5, 0, 0, 6)
				end,
				ZIndex = 5,
			}),
			create("TextLabel")({
				Position = function()
					return if compact() then UDim2.new(0, 2, 0, 22) else UDim2.new(0, 4, 0, 35)
				end,
				Size = function()
					return if compact() then UDim2.new(1, -4, 0, 14) else UDim2.new(1, -8, 0, 22)
				end,
				BackgroundTransparency = 1,
				Font = VideTheme.Fonts.Pixel,
				TextSize = function()
					return if compact() then 12 else 15
				end,
				TextColor3 = textColFn,
				Text = textFn,
				ZIndex = 6,
				action(function(inst: Instance)
					if lblAction then
						lblAction(inst)
					end
				end),
			}),
			create("Frame")({
				Position = UDim2.new(0, 4, 1, -8),
				Size = UDim2.new(1, -8, 0, 5),
				BackgroundColor3 = C.TrackSlotEmpty,
				BorderSizePixel = 0,
				ZIndex = 5,
				create("Frame")({
					Size = function()
						return UDim2.fromScale(math.clamp(barFillFn(), 0, 1), 1)
					end,
					BackgroundColor3 = fillColFn,
					BorderSizePixel = 0,
					ZIndex = 6,
				}),
			}),
		}) :: Frame
	end

	-- Mobile button hold states
	local punchHolding = source(false)
	local actionHolding = source(false)
	local touchScaleFn = function(): number
		local vp = props.Viewport.ViewportSize()
		return math.clamp(math.min(vp.X / 880, vp.Y / 430), 0.80, 1.04)
	end

	-- Mobile Skill inner squash refs
	local innerDiscScaleRef: UIScale? = nil
	local emblemSlotScaleRef: UIScale? = nil

	local function buildSkillCdGradientColor(): ColorSequence
		local _, _, accentCol, cdLeft, totalCd = getSkillInfo()
		if cdLeft <= 0.05 then
			return ColorSequence.new(accentCol, C.Ink)
		end
		local remRatio = math.clamp(cdLeft / math.max(0.1, totalCd), 0, 1)
		local cutoff = math.clamp(1 - remRatio, 0.04, 0.93)
		return ColorSequence.new({
			ColorSequenceKeypoint.new(0, accentCol),
			ColorSequenceKeypoint.new(cutoff + 0.025, accentCol),
			ColorSequenceKeypoint.new(cutoff + 0.04, C.Ink),
			ColorSequenceKeypoint.new(1, C.Ink),
		})
	end

	local function buildSkillCdGradientTransparency(): NumberSequence
		local _, _, _, cdLeft, totalCd = getSkillInfo()
		if cdLeft <= 0.05 then
			return NumberSequence.new(1)
		end
		local remRatio = math.clamp(cdLeft / math.max(0.1, totalCd), 0, 1)
		local cutoff = math.clamp(1 - remRatio, 0.04, 0.93)
		return NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(cutoff - 0.015, 1),
			NumberSequenceKeypoint.new(cutoff, 0.12),
			NumberSequenceKeypoint.new(cutoff + 0.035, 0.28),
			NumberSequenceKeypoint.new(1, 0.28),
		})
	end

	local hitTicks: { Instance } = {}
	for _, spec in {
		{ x = -5, y = -5 }, { x = -9, y = -9 },
		{ x = 5, y = -5 }, { x = 9, y = -9 },
		{ x = -5, y = 5 }, { x = -9, y = 9 },
		{ x = 5, y = 5 }, { x = 9, y = 9 },
	} do
		table.insert(hitTicks, create("Frame")({
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, spec.x, 0.5, spec.y),
			Size = UDim2.fromOffset(4, 4),
			BackgroundColor3 = C.Bright,
			BackgroundTransparency = function()
				local alpha = math.clamp(props.HitMarkerTimer() / 0.13, 0, 1)
				return 1 - alpha
			end,
			BorderSizePixel = 0,
			create("UIStroke")({ Thickness = 1, Color = C.Ink }),
		}))
	end

	return {
		-- Cursor unlock modal & free indicator
		create("TextButton")({
			Name = "CursorUnlockModal",
			Size = UDim2.fromOffset(0, 0),
			BackgroundTransparency = 1,
			Text = "",
			Modal = true,
			Visible = function()
				return props.CursorFree() or props.AnyModalOpen()
			end,
			ZIndex = 1,
		}),

		VideTheme.TerminalPanel({
			Name = "CursorFreeBadge",
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, 82),
			Size = UDim2.fromOffset(296, 26),
			Visible = props.CursorFree,
			ZIndex = 8,
			StrokeColor = C.Bright,
			BgColor = C.Amber,
			BgTransparency = 0.04,
			Children = {
				create("TextLabel")({
					Size = UDim2.fromScale(1, 1),
					BackgroundTransparency = 1,
					Font = VideTheme.Fonts.Mono,
					TextSize = 14,
					TextColor3 = C.Ink,
					Text = "> CURSOR: FREE  [SHIFT TO LOCK]",
					ZIndex = 9,
					action(function(inst: Instance)
						cursorBadgeRef = inst :: TextLabel
					end),
				}),
			},
		}),

		-- Crosshair & HitMarker
		create("Frame")({
			Name = "Crosshair",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = function()
				local px = props.TargetPrompt().CrosshairSize
				return UDim2.fromOffset(px, px)
			end,
			BackgroundColor3 = function()
				return props.TargetPrompt().CrosshairColor
			end,
			BorderSizePixel = 0,
			VideTheme.BorderStroke(C.Ink, 2),
		}),

		create("Frame")({
			Name = "HitMarker",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = function()
				local alpha = math.clamp(props.HitMarkerTimer() / 0.13, 0, 1)
				local spread = 20 + (1 - alpha) * 12
				return UDim2.fromOffset(spread, spread)
			end,
			BackgroundTransparency = 1,
			Visible = function()
				return props.HitMarkerTimer() > 0
			end,
			table.unpack(hitTicks),
		}),

		-- Target Prompt below crosshair
		VideTheme.TerminalPanel({
			Name = "TargetPrompt",
			AnchorPoint = Vector2.new(0.5, 0),
			Position = function()
				return if props.Viewport.Compact() then UDim2.new(0.5, 0, 0.5, 18) else UDim2.new(0.5, 0, 0.5, 24)
			end,
			Size = function()
				local tp = props.TargetPrompt()
				return UDim2.fromOffset(tp.Width, if tp.ShowHp then 48 else 32)
			end,
			Visible = function()
				return props.TargetPrompt().Visible
			end,
			Scale = props.Viewport.HudScale,
			StrokeColor = function()
				return props.TargetPrompt().StrokeColor
			end,
			BgColor = C.Bg,
			BgTransparency = 0.14,
			CornerTicks = 3,
			Scanlines = 6,
			Children = {
				action(function(inst: Instance)
					targetFrameRef = inst :: Frame
				end),
				create("TextLabel")({
					Size = UDim2.new(1, -16, 0, 22),
					Position = UDim2.fromOffset(8, 4),
					BackgroundTransparency = 1,
					Font = VideTheme.Fonts.Mono,
					TextSize = 14,
					TextColor3 = function()
						return props.TargetPrompt().TextColor
					end,
					Text = function()
						return props.TargetPrompt().Text
					end,
					ZIndex = 5,
				}),
				create("Frame")({
					Name = "HpTrack",
					Position = UDim2.fromOffset(10, 30),
					Size = UDim2.new(1, -20, 0, 10),
					BackgroundColor3 = C.Track,
					BorderSizePixel = 0,
					Visible = function()
						return props.TargetPrompt().ShowHp
					end,
					ZIndex = 4,
					VideTheme.BorderStroke(C.Dim, 1),
					create("Frame")({
						Name = "HpFill",
						Size = function()
							return UDim2.fromScale(math.clamp(props.TargetPrompt().HpRatio, 0, 1), 1)
						end,
						BackgroundColor3 = C.Amber,
						BorderSizePixel = 0,
						ZIndex = 5,
					}),
				}),
			},
		}),

		-- Top-Center Match Terminal
		VideTheme.TerminalPanel({
			Name = "MatchTerminal",
			AnchorPoint = Vector2.new(0.5, 0),
			Position = function()
				return if props.Viewport.Compact() then UDim2.new(0.5, 0, 0, 6) else UDim2.new(0.5, 0, 0, 10)
			end,
			Size = function()
				return if props.Viewport.Compact() then UDim2.fromOffset(264, 48) else UDim2.fromOffset(374, 62)
			end,
			ZIndex = 4,
			Scale = props.Viewport.HudScale,
			StrokeColor = function()
				local _, _, _, _, _, _, fillCol = getMatchInfo()
				return fillCol
			end,
			BgColor = C.Bg,
			BgTransparency = 0.14,
			HeaderTitle = function()
				local hdr = getMatchInfo()
				return hdr
			end,
			HeaderHeight = 22,
			HeaderTextSize = 13,
			HeaderChildren = {
				create("TextLabel")({
					Name = "MatchTimer",
					AnchorPoint = Vector2.new(1, 0),
					Position = UDim2.new(1, -8, 0, 0),
					Size = UDim2.fromOffset(72, 22),
					BackgroundTransparency = 1,
					Font = VideTheme.Fonts.Pixel,
					TextSize = 14,
					TextXAlignment = Enum.TextXAlignment.Right,
					TextColor3 = function()
						local _, _, timerCol = getMatchInfo()
						return timerCol
					end,
					Text = function()
						local _, tLeft = getMatchInfo()
						return formatClock(tLeft)
					end,
					ZIndex = 5,
				}),
			},
			CornerTicks = 3,
			Scanlines = 8,
			Children = {
				create("TextLabel")({
					Name = "MatchStatusText",
					Position = function()
						return if props.Viewport.Compact() then UDim2.fromOffset(8, 22) else UDim2.fromOffset(10, 25)
					end,
					Size = function()
						return if props.Viewport.Compact() then UDim2.new(1, -16, 0, 14) else UDim2.new(1, -20, 0, 18)
					end,
					BackgroundTransparency = 1,
					Font = VideTheme.Fonts.Mono,
					TextSize = function()
						return if props.Viewport.Compact() then 12 else 13
					end,
					TextXAlignment = Enum.TextXAlignment.Left,
					TextColor3 = function()
						local _, _, _, _, stCol = getMatchInfo()
						return stCol
					end,
					Text = function()
						local _, _, _, st = getMatchInfo()
						return st
					end,
					ZIndex = 5,
				}),
				create("Frame")({
					Name = "MatchBarTrack",
					Position = function()
						return if props.Viewport.Compact() then UDim2.fromOffset(8, 37) else UDim2.fromOffset(10, 46)
					end,
					Size = function()
						return if props.Viewport.Compact() then UDim2.new(1, -16, 0, 7) else UDim2.new(1, -20, 0, 9)
					end,
					BackgroundColor3 = C.Track,
					BorderSizePixel = 0,
					ZIndex = 4,
					VideTheme.BorderStroke(C.Dim, 1),
					create("Frame")({
						Name = "MatchBarFill",
						Size = function()
							local _, _, _, _, _, ratio = getMatchInfo()
							return UDim2.fromScale(ratio, 1)
						end,
						BackgroundColor3 = function()
							local _, _, _, _, _, _, fillCol = getMatchInfo()
							return fillCol
						end,
						BorderSizePixel = 0,
						ZIndex = 5,
					}),
				}),
			},
		}),

		-- Inventory Container (Compact: top-right above PowerHud | Desktop: bottom-right)
		create("Frame")({
			Name = "InventoryContainer",
			AnchorPoint = function()
				return if props.Viewport.Compact() then Vector2.new(1, 0) else Vector2.new(1, 1)
			end,
			Position = function()
				if props.Viewport.Compact() then
					return UDim2.new(1, -10, 0, props.Viewport.TopSafeY())
				end
				return UDim2.new(1, -20, 1, -18)
			end,
			Size = function()
				return if props.Viewport.Compact() then UDim2.fromOffset(224, 68) else UDim2.fromOffset(386, 106)
			end,
			BackgroundTransparency = 1,
			ZIndex = 3,
			create("UIScale")({
				Scale = props.Viewport.HudScale,
			}),
			create("Frame")({
				Name = "InventoryTab",
				Size = function()
					return if props.Viewport.Compact() then UDim2.fromOffset(224, 18) else UDim2.fromOffset(386, 22)
				end,
				BackgroundColor3 = C.Amber,
				BorderSizePixel = 0,
				ZIndex = 4,
				create("TextLabel")({
					Position = UDim2.fromOffset(8, 0),
					Size = function()
						local rightReserve = if props.Viewport.IsTouch() then -30 else -166
						return UDim2.new(1, rightReserve, 1, 0)
					end,
					BackgroundTransparency = 1,
					Font = VideTheme.Fonts.Mono,
					TextSize = 14,
					TextXAlignment = Enum.TextXAlignment.Left,
					TextColor3 = C.Ink,
					Text = function()
						local prefix = if props.Viewport.IsTouch() then "/ INV: " else "/ INVENTORY: "
						return prefix .. (if cursorBlink() then "_" else " ")
					end,
					ZIndex = 5,
				}),
				create("TextButton")({
					Name = "AudioConfigButton",
					AnchorPoint = Vector2.new(1, 0.5),
					Position = UDim2.new(1, -78, 0.5, 0),
					Size = UDim2.fromOffset(58, 16),
					BackgroundColor3 = C.Ink,
					BorderSizePixel = 0,
					Font = VideTheme.Fonts.Mono,
					TextSize = 12,
					TextColor3 = C.Bright,
					Text = "[O] VOL",
					Visible = function()
						return not props.Viewport.IsTouch()
					end,
					ZIndex = 6,
					Activated = function()
						props.OnToggleAudio()
					end,
				}),
				create("TextButton")({
					Name = "MusicToggleButton",
					AnchorPoint = Vector2.new(1, 0.5),
					Position = UDim2.new(1, -3, 0.5, 0),
					Size = UDim2.fromOffset(72, 16),
					BackgroundColor3 = C.Ink,
					BorderSizePixel = 0,
					Font = VideTheme.Fonts.Mono,
					TextSize = 12,
					TextColor3 = function()
						return if props.MusicMuted() then C.Dim else C.Amber
					end,
					Text = function()
						return if props.MusicMuted() then "[M] BGM:OFF" else "[M] BGM:ON"
					end,
					Visible = function()
						return not props.Viewport.IsTouch()
					end,
					ZIndex = 6,
					Activated = function()
						SfxPlayer.Play("UiClick")
						props.OnToggleMusic()
					end,
				}),
			}),
			VideTheme.TerminalPanel({
				Name = "InventoryPanel",
				Position = function()
					return if props.Viewport.Compact() then UDim2.fromOffset(0, 18) else UDim2.fromOffset(0, 22)
				end,
				Size = function()
					return if props.Viewport.Compact() then UDim2.fromOffset(224, 50) else UDim2.fromOffset(386, 84)
				end,
				ZIndex = 2,
				StrokeColor = C.Dim,
				BgColor = C.Bg,
				BgTransparency = 0.14,
				CornerTicks = 3,
				Scanlines = 10,
				Children = {
					action(function(inst: Instance)
						invPanelRef = inst :: Frame
					end),
					create("Frame")({
						Size = UDim2.new(1, -16, 1, -10),
						Position = UDim2.fromOffset(8, 5),
						BackgroundTransparency = 1,
						ZIndex = 4,
						create("UIListLayout")({
							FillDirection = Enum.FillDirection.Horizontal,
							HorizontalAlignment = Enum.HorizontalAlignment.Center,
							VerticalAlignment = Enum.VerticalAlignment.Center,
							Padding = function()
								return if props.Viewport.Compact() then UDim.new(0, 4) else UDim.new(0, 8)
							end,
							SortOrder = Enum.SortOrder.LayoutOrder,
						}),
						buildInvSlot(
							1,
							"ScrapSlot",
							VideTheme.Icons.Scrap,
							function()
								touchUpgradeAttrs()
								local scrap = tonumber(scrapAttr()) or 0
								local maxS = UpgradeConfig.GetPlayerStats(localPlayer).MaxScrap
								return string.format("%d/%d", scrap, maxS)
							end,
							function()
								touchUpgradeAttrs()
								local scrap = tonumber(scrapAttr()) or 0
								local maxS = UpgradeConfig.GetPlayerStats(localPlayer).MaxScrap
								return scrap / math.max(1, maxS)
							end,
							function()
								touchUpgradeAttrs()
								local scrap = tonumber(scrapAttr()) or 0
								local maxS = UpgradeConfig.GetPlayerStats(localPlayer).MaxScrap
								return if scrap >= maxS then C.Alert else C.Bright
							end,
							C.Bright,
							function(inst: Instance)
								scrapLblRef = inst :: TextLabel
							end
						),
						buildInvSlot(
							2,
							"CubeSlot",
							VideTheme.Icons.Cube,
							function()
								touchUpgradeAttrs()
								local cubes = tonumber(cubesAttr()) or 0
								local maxC = UpgradeConfig.GetPlayerStats(localPlayer).MaxCubes
								return string.format("%d/%d", cubes, maxC)
							end,
							function()
								touchUpgradeAttrs()
								local cubes = tonumber(cubesAttr()) or 0
								local maxC = UpgradeConfig.GetPlayerStats(localPlayer).MaxCubes
								return cubes / math.max(1, maxC)
							end,
							function()
								return C.Amber
							end,
							C.Amber
						),
						buildInvSlot(
							3,
							"CompactorSlot",
							VideTheme.Icons.Compactor,
							function()
								local st = props.CompactorState()
								if st == "Compacting" then
									return "CRUSH"
								end
								return string.format("%d/%d", props.CompactorStored(), props.CompactorCapacity())
							end,
							function()
								if props.CompactorState() == "Compacting" then
									return 1
								end
								return props.CompactorStored() / math.max(1, props.CompactorCapacity())
							end,
							function()
								return if props.CompactorState() == "Compacting" then C.Bright else C.Amber
							end,
							C.Amber
						),
						buildInvSlot(
							4,
							"CashSlot",
							VideTheme.Icons.Cash,
							function()
								return string.format("$%d", tonumber(cashAttr()) or 0)
							end,
							function()
								return 1
							end,
							function()
								return C.Cash
							end,
							C.Cash,
							function(inst: Instance)
								cashLblRef = inst :: TextLabel
							end
						),
					}),
				},
			}),
		}),

		-- Desktop-only Bottom-Left Upgrade Dock Button (mobile interacts with world UpgradeComputer)
		create("TextButton")({
			Name = "UpgradeDockButton",
			AnchorPoint = function()
				return if props.Viewport.Compact() then Vector2.new(0, 0) else Vector2.new(0, 1)
			end,
			Position = function()
				return if props.Viewport.Compact() then UDim2.fromOffset(10, props.Viewport.TopSafeY()) else UDim2.new(0, 20, 1, -18)
			end,
			Size = function()
				return if props.Viewport.Compact() then UDim2.fromOffset(132, 54) else UDim2.fromOffset(224, 98)
			end,
			BackgroundTransparency = 1,
			Text = "",
			Visible = function()
				return not props.Viewport.IsTouch()
			end,
			ZIndex = 3,
			create("UIScale")({
				Scale = props.Viewport.HudScale,
			}),
			Activated = function()
				props.OnToggleShop()
			end,
			create("Frame")({
				Size = function()
					return if props.Viewport.Compact() then UDim2.new(1, 0, 0, 16) else UDim2.new(1, 0, 0, 22)
				end,
				BackgroundColor3 = C.Amber,
				BorderSizePixel = 0,
				ZIndex = 4,
				create("TextLabel")({
					Size = UDim2.new(1, -10, 1, 0),
					Position = UDim2.fromOffset(6, 0),
					BackgroundTransparency = 1,
					Font = VideTheme.Fonts.Mono,
					TextSize = function()
						return if props.Viewport.Compact() then 12 else 14
					end,
					TextXAlignment = Enum.TextXAlignment.Left,
					TextColor3 = C.Ink,
					Text = "/ UPGRADES:",
					ZIndex = 5,
				}),
			}),
			VideTheme.TerminalPanel({
				Name = "UpgradeDockBody",
				Position = function()
					return if props.Viewport.Compact() then UDim2.fromOffset(0, 16) else UDim2.fromOffset(0, 22)
				end,
				Size = function()
					return if props.Viewport.Compact() then UDim2.new(1, 0, 1, -16) else UDim2.new(1, 0, 1, -22)
				end,
				ZIndex = 2,
				StrokeColor = function()
					cashAttr()
					touchUpgradeAttrs()
					botUnitAttr()
					local _, canBuyAny = UpgradeConfig.GetCheapestAffordableCost(localPlayer)
					if canBuyAny then
						return C.Cash
					end
					return C.Amber
				end,
				BgColor = C.Bg,
				BgTransparency = 0.14,
				CornerTicks = 3,
				Scanlines = 8,
				Children = {
					VideTheme.PixelIcon({
						Image = VideTheme.Icons.Power,
						Size = function()
							return if props.Viewport.Compact() then UDim2.fromOffset(26, 26) else UDim2.fromOffset(44, 44)
						end,
						Position = function()
							return if props.Viewport.Compact() then UDim2.fromOffset(6, 6) else UDim2.fromOffset(12, 14)
						end,
						ZIndex = 5,
					}),
					create("TextLabel")({
						Size = function()
							return if props.Viewport.Compact() then UDim2.new(1, -40, 0, 16) else UDim2.new(1, -68, 0, 32)
						end,
						Position = function()
							return if props.Viewport.Compact() then UDim2.fromOffset(36, 4) else UDim2.fromOffset(64, 8)
						end,
						BackgroundTransparency = 1,
						Font = VideTheme.Fonts.Pixel,
						TextSize = function()
							return if props.Viewport.Compact() then 13 else 16
						end,
						TextXAlignment = Enum.TextXAlignment.Left,
						TextColor3 = C.Bright,
						RichText = true,
						Text = '<font size="30" color="rgb(255,206,56)">[U]</font> UPGRADE',
						ZIndex = 5,
						VideTheme.TextOutline(2),
					}),
					create("TextLabel")({
						Size = function()
							return if props.Viewport.Compact() then UDim2.new(1, -40, 0, 14) else UDim2.new(1, -68, 0, 20)
						end,
						Position = function()
							return if props.Viewport.Compact() then UDim2.fromOffset(36, 20) else UDim2.fromOffset(64, 42)
						end,
						BackgroundTransparency = 1,
						Font = VideTheme.Fonts.Mono,
						TextSize = function()
							return if props.Viewport.Compact() then 12 else 14
						end,
						TextXAlignment = Enum.TextXAlignment.Left,
						TextColor3 = function()
							cashAttr()
							touchUpgradeAttrs()
							local cheapest, canBuyAny = UpgradeConfig.GetCheapestAffordableCost(localPlayer)
							return if canBuyAny then C.Cash elseif cheapest then C.Amber else C.Bright
						end,
						Text = function()
							cashAttr()
							touchUpgradeAttrs()
							local cheapest, canBuyAny = UpgradeConfig.GetCheapestAffordableCost(localPlayer)
							if canBuyAny then
								return string.format("> READY! $%d+", cheapest or 0)
							elseif cheapest then
								return string.format("> NEXT: $%d", cheapest)
							end
							return "> MAXED!"
						end,
						ZIndex = 5,
					}),
				},
			}),
		}),

		-- Desktop-only Bottom-Center Class Skill Pill [F]
		VideTheme.TerminalPanel({
			Name = "ClassSkillHudPill",
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -16),
			Size = UDim2.fromOffset(412, 38),
			Visible = function()
				return not props.Viewport.IsTouch()
			end,
			ZIndex = 6,
			Scale = props.Viewport.HudScale,
			StrokeColor = function()
				local cid, _, accentCol, cdLeft = getSkillInfo()
				if cid == "Barrier" or cdLeft <= 0.05 then
					return accentCol
				end
				return C.Dim
			end,
			BgColor = C.Bg,
			BgTransparency = 0.14,
			CornerTicks = 3,
			Children = {
				create("Frame")({
					Position = UDim2.fromOffset(8, 7),
					Size = UDim2.fromOffset(22, 22),
					BackgroundTransparency = 1,
					ZIndex = 7,
					VideTheme.HollowPurpleEmblem(22, 7, function()
						local cid = getSkillInfo()
						return cid == "Gojo"
					end),
					VideTheme.PixelIcon({
						Image = function()
							local cid = getSkillInfo()
							return CLASS_ICON_MAP[cid] or VideTheme.Icons.Power
						end,
						Size = 20,
						AnchorPoint = Vector2.new(0.5, 0.5),
						Position = UDim2.fromScale(0.5, 0.5),
						Visible = function()
							local cid = getSkillInfo()
							return cid ~= "Gojo"
						end,
						ZIndex = 8,
					}),
				}),
				create("TextLabel")({
					Name = "ClassSkillHudLabel",
					Position = UDim2.fromOffset(36, 3),
					Size = UDim2.new(1, -46, 0, 20),
					BackgroundTransparency = 1,
					Font = VideTheme.Fonts.Pixel,
					TextSize = 13,
					TextXAlignment = Enum.TextXAlignment.Left,
					TextColor3 = function()
						local _, _, _, cdLeft = getSkillInfo()
						return if cdLeft <= 0.05 then C.Bright else C.Amber
					end,
					Text = function()
						local cid, cDef, _, cdLeft, _, fieldOn, chargeAt, skillLvl, nowSec = getSkillInfo()
						if cid == "Barrier" then
							local repTxt = if chargeAt > 0
								then string.format("CHARGE %d%%", math.floor(100 * ScrapLoopMath.BarrierRepulseCharge(nowSec - chargeAt, Config.BARRIER_REPULSE_CHARGE_TIME)))
								elseif cdLeft <= 0.05 then "READY (HOLD)"
								else string.format("%.1fs", cdLeft)
							return string.format("> [F] REPULSE %s  |  [R] NULL FIELD %s", repTxt, if fieldOn then "ON" else "OFF")
						elseif cdLeft <= 0.05 then
							return string.format("> [F] %s // %s [LV %d READY]", cDef.Name, cDef.SkillName, skillLvl)
						end
						return string.format("> [F] %s // %s [%.1fs]", cDef.Name, cDef.SkillName, cdLeft)
					end,
					ZIndex = 7,
				}),
				create("Frame")({
					Position = UDim2.fromOffset(36, 26),
					Size = UDim2.new(1, -46, 0, 6),
					BackgroundColor3 = C.Track,
					BorderSizePixel = 0,
					ZIndex = 7,
					create("Frame")({
						Size = function()
							local _, _, _, cdLeft, totalCd = getSkillInfo()
							local ratio = if cdLeft <= 0.05 then 1 else math.clamp(1 - cdLeft / math.max(0.1, totalCd), 0, 1)
							return UDim2.fromScale(ratio, 1)
						end,
						BackgroundColor3 = function()
							local _, _, accentCol, cdLeft = getSkillInfo()
							return if cdLeft <= 0.05 then C.Cash else accentCol
						end,
						BorderSizePixel = 0,
						ZIndex = 8,
					}),
				}),
			},
		}),

		-- Toast Banner
		create("TextLabel")({
			Name = "TerminalToast",
			AnchorPoint = Vector2.new(0.5, 0),
			Position = function()
				local matchBottomY = math.ceil(6 + 48 * props.Viewport.HudScale() + 6)
				return if props.Viewport.Compact() then UDim2.new(0.5, 0, 0, matchBottomY) else UDim2.new(0.5, 0, 0.145, 0)
			end,
			Size = UDim2.fromOffset(390, 40),
			BackgroundColor3 = C.Bg,
			BorderSizePixel = 0,
			BackgroundTransparency = 1,
			TextTransparency = 1,
			Font = VideTheme.Fonts.Mono,
			TextSize = 16,
			TextColor3 = C.Ink,
			Text = "",
			ZIndex = 8,
			create("UIScale")({ Scale = props.Viewport.HudScale }),
			action(function(inst: Instance)
				toastRef = inst :: TextLabel
			end),
			create("UIStroke")({
				Color = C.Bright,
				Thickness = 2,
				Transparency = 1,
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
				action(function(inst: Instance)
					toastStrokeRef = inst :: UIStroke
				end),
			}),
		}),

		-- Mobile Thumb Cluster
		create("TextButton")({
			Name = "MobilePunchButton",
			AnchorPoint = Vector2.new(1, 1),
			Position = UDim2.new(1, -126, 1, -22),
			Size = UDim2.fromOffset(92, 92),
			BackgroundColor3 = function()
				return if punchHolding() then Color3.fromRGB(36, 28, 16) else DARK_BTN_BG
			end,
			BackgroundTransparency = function()
				return if punchHolding() then 0.08 else 0.22
			end,
			BorderSizePixel = 0,
			Text = "",
			AutoButtonColor = false,
			ClipsDescendants = true,
			Visible = function()
				return props.Viewport.IsTouch() and not props.AnyModalOpen()
			end,
			ZIndex = 7,
			makeCircleCorner(),
			create("UIScale")({ Scale = touchScaleFn }),
			create("UIStroke")({
				Name = "TouchRing",
				Color = function()
					return if punchHolding() then C.Amber else DARK_BTN_RING
				end,
				Transparency = function()
					return if punchHolding() then 0.05 else 0.35
				end,
				Thickness = 2.5,
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			}),
			VideTheme.PixelIcon({
				Image = VideTheme.Icons.Power,
				Size = 40,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.new(0.5, 0, 0.42, 0),
				ZIndex = 8,
			}),
			create("TextLabel")({
				Size = UDim2.new(1, -10, 0, 18),
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.new(0.5, 0, 1, -12),
				BackgroundTransparency = 1,
				Font = VideTheme.Fonts.Pixel,
				TextSize = 13,
				TextColor3 = function()
					return if punchHolding() then C.Amber else C.Bright
				end,
				Text = function()
					local _, cDef = getSkillInfo()
					return if cDef.PrimaryMode == "Projectile" then "BOLT" else "ATK"
				end,
				ZIndex = 9,
			}),
			action(function(inst: Instance)
				local unbind = bindHoldButton(inst :: TextButton, function(holding: boolean)
					punchHolding(holding)
					GrabController.SetMobilePunchHolding(holding)
				end)
				cleanup(unbind)
			end),
		}),

		create("TextButton")({
			Name = "MobileActionButton",
			AnchorPoint = Vector2.new(1, 1),
			Position = UDim2.new(1, -230, 1, -30),
			Size = UDim2.fromOffset(70, 70),
			BackgroundColor3 = function()
				return if actionHolding() then props.MobileAction().Accent else DARK_BTN_BG
			end,
			BackgroundTransparency = function()
				return if actionHolding() then 0.15 else 0.22
			end,
			BorderSizePixel = 0,
			Text = "",
			AutoButtonColor = false,
			ClipsDescendants = true,
			Visible = function()
				return props.Viewport.IsTouch() and not props.AnyModalOpen() and props.MobileAction().Visible
			end,
			ZIndex = 7,
			makeCircleCorner(),
			create("UIScale")({ Scale = touchScaleFn }),
			create("UIStroke")({
				Name = "TouchRing",
				Color = function()
					return if actionHolding() then C.Flash else props.MobileAction().Accent
				end,
				Transparency = 0.15,
				Thickness = 2.5,
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			}),
			VideTheme.PixelIcon({
				Image = function()
					return props.MobileAction().Icon
				end,
				Size = 28,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.new(0.5, 0, 0.40, 0),
				ZIndex = 8,
			}),
			create("TextLabel")({
				Size = UDim2.new(1, -8, 0, 16),
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.new(0.5, 0, 1, -9),
				BackgroundTransparency = 1,
				Font = VideTheme.Fonts.Pixel,
				TextSize = 12,
				TextColor3 = function()
					return if actionHolding() then C.Ink else props.MobileAction().Accent
				end,
				Text = function()
					return props.MobileAction().Label
				end,
				ZIndex = 9,
			}),
			action(function(inst: Instance)
				local unbind = bindHoldButton(inst :: TextButton, function(holding: boolean)
					actionHolding(holding)
					GrabController.SetMobileActionHolding(holding)
				end)
				cleanup(unbind)
			end),
		}),

		create("TextButton")({
			Name = "MobileSkillButton",
			AnchorPoint = Vector2.new(1, 1),
			Position = UDim2.new(1, -133, 1, -124),
			Size = UDim2.fromOffset(78, 78),
			BackgroundColor3 = DARK_BTN_BG,
			BackgroundTransparency = 0.22,
			BorderSizePixel = 0,
			Text = "",
			AutoButtonColor = false,
			ClipsDescendants = true,
			Visible = function()
				return props.Viewport.IsTouch() and not props.AnyModalOpen()
			end,
			ZIndex = 7,
			makeCircleCorner(),
			create("UIScale")({ Scale = touchScaleFn }),
			create("UIStroke")({
				Name = "TouchRing",
				Color = function()
					local _, _, accentCol, cdLeft = getSkillInfo()
					return if cdLeft <= 0.05 then accentCol else C.Dim
				end,
				Thickness = function()
					local _, _, _, cdLeft = getSkillInfo()
					return if cdLeft <= 0.05 then 3 else 2.5
				end,
				Transparency = function()
					local _, _, _, cdLeft = getSkillInfo()
					return if cdLeft <= 0.05 then 0.06 else 0.35
				end,
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			}),
			create("Frame")({
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.new(1, -10, 1, -10),
				BackgroundColor3 = function()
					local cid, _, _, cdLeft = getSkillInfo()
					if cdLeft <= 0.05 then
						return if cid == "Gojo" then Color3.fromRGB(34, 16, 58) else Color3.fromRGB(20, 26, 44)
					end
					return Color3.fromRGB(16, 16, 28)
				end,
				BackgroundTransparency = 0.14,
				BorderSizePixel = 0,
				ZIndex = 7,
				makeCircleCorner(),
				create("UIScale")({
					action(function(inst: Instance)
						innerDiscScaleRef = inst :: UIScale
					end),
				}),
				create("UIStroke")({
					Thickness = 1.5,
					Color = function()
						local _, _, accentCol, cdLeft = getSkillInfo()
						return if cdLeft <= 0.05 then accentCol else C.Dim
					end,
					Transparency = function()
						local _, _, _, cdLeft, _, _, _, _, nowSec = getSkillInfo()
						if cdLeft <= 0.05 then
							return if GuiService.ReducedMotionEnabled then 0.42 else (0.28 + 0.18 * math.sin(nowSec * 3.8))
						end
						return 0.72
					end,
					ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
				}),
			}),
			create("Frame")({
				Size = UDim2.fromOffset(38, 38),
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.new(0.5, 0, 0.39, 0),
				BackgroundTransparency = 1,
				ZIndex = 8,
				create("UIScale")({
					action(function(inst: Instance)
						emblemSlotScaleRef = inst :: UIScale
					end),
				}),
				VideTheme.HollowPurpleEmblem(36, 8, function()
					local cid = getSkillInfo()
					return cid == "Gojo"
				end),
				VideTheme.PixelIcon({
					Image = function()
						local cid = getSkillInfo()
						return CLASS_ICON_MAP[cid] or VideTheme.Icons.Power
					end,
					Size = 34,
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(0.5, 0.5),
					Visible = function()
						local cid = getSkillInfo()
						return cid ~= "Gojo"
					end,
					ImageTransparency = function()
						local _, _, _, cdLeft = getSkillInfo()
						return if cdLeft <= 0.05 then 0 else 0.55
					end,
					ZIndex = 9,
				}),
			}),
			create("Frame")({
				Name = "SkillCdVeil",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.new(1, -4, 1, -4),
				BackgroundColor3 = Color3.new(1, 1, 1),
				BackgroundTransparency = 0,
				BorderSizePixel = 0,
				ZIndex = 10,
				Visible = function()
					local _, _, _, cdLeft = getSkillInfo()
					return cdLeft > 0.05
				end,
				makeCircleCorner(),
				create("UIGradient")({
					Rotation = 90,
					Color = buildSkillCdGradientColor,
					Transparency = buildSkillCdGradientTransparency,
				}),
			}),
			create("TextLabel")({
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.new(0.5, 0, 1, -8),
				Size = UDim2.fromOffset(66, 15),
				BackgroundTransparency = 1,
				Font = VideTheme.Fonts.Pixel,
				TextSize = 11,
				TextColor3 = function()
					local _, _, _, cdLeft = getSkillInfo()
					return if cdLeft <= 0.05 then C.Bright else C.Amber
				end,
				Text = function()
					local cid = getSkillInfo()
					return if cid == "Fighter"
						then "RUSH"
						elseif cid == "Blackhole" then "HOLE"
						elseif cid == "Gojo" then "PURPLE"
						elseif cid == "Void" then "VOID"
						else "SKILL"
				end,
				ZIndex = 12,
				VideTheme.TextOutline(2),
			}),
			create("TextLabel")({
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.new(0.5, 0, 0.42, 0),
				Size = UDim2.fromOffset(64, 24),
				BackgroundTransparency = 1,
				Font = VideTheme.Fonts.Pixel,
				TextSize = 15,
				TextColor3 = C.Bright,
				Text = function()
					local _, _, _, cdLeft = getSkillInfo()
					return if cdLeft <= 0.05 then "" else string.format("%.1fs", cdLeft)
				end,
				Visible = function()
					local _, _, _, cdLeft = getSkillInfo()
					return cdLeft > 0.05
				end,
				ZIndex = 12,
				VideTheme.TextOutline(2),
			}),
			InputBegan = function(input: InputObject)
				if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
					if innerDiscScaleRef then
						TweenService:Create(innerDiscScaleRef, TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 0.90 }):Play()
					end
					if emblemSlotScaleRef then
						TweenService:Create(emblemSlotScaleRef, TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 0.88 }):Play()
					end
				end
			end,
			InputEnded = function()
				if innerDiscScaleRef then
					TweenService:Create(innerDiscScaleRef, TweenInfo.new(0.12, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
				end
				if emblemSlotScaleRef then
					TweenService:Create(emblemSlotScaleRef, TweenInfo.new(0.12, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
				end
			end,
			MouseLeave = function()
				if innerDiscScaleRef then
					TweenService:Create(innerDiscScaleRef, TweenInfo.new(0.12, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
				end
				if emblemSlotScaleRef then
					TweenService:Create(emblemSlotScaleRef, TweenInfo.new(0.12, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
				end
			end,
			Activated = function()
				if UpgradeConfig.GetEquippedClass(localPlayer) == "Void" then
					PunchController.TriggerAbility()
				else
					ClassVfxController.TryUseSkill()
				end
			end,
		}),
	}
end
