--!strict

local ContentProvider = game:GetService("ContentProvider")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Packages = ReplicatedStorage:WaitForChild("Packages")
local Vide = require(Packages:WaitForChild("vide"))

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local FistSkinConfig = require(Shared:WaitForChild("FistSkinConfig"))
local GamePassConfig = require(Shared:WaitForChild("GamePassConfig"))
local Network = require(Shared:WaitForChild("Network"))
local ScrapLoopMath = require(Shared:WaitForChild("ScrapLoopMath"))
local UpgradeConfig = require(Shared:WaitForChild("UpgradeConfig"))
local VideTheme = require(Shared:WaitForChild("VideTheme"))

local GrabController = require(script.Parent:WaitForChild("GrabController"))
local PunchController = require(script.Parent:WaitForChild("PunchController"))
local SfxPlayer = require(script.Parent:WaitForChild("SfxPlayer"))

local UI = script.Parent:WaitForChild("UI")
local AudioModal = require(UI:WaitForChild("AudioModal"))
local CombatHud = require(UI:WaitForChild("CombatHud"))
local SummaryModal = require(UI:WaitForChild("SummaryModal"))
local UpgradeBayModal = require(UI:WaitForChild("UpgradeBayModal"))

local create = Vide.create
local source = Vide.source
local batch = Vide.batch

local COMPACTOR_STEAM_TEXTURE = "rbxassetid://118454347940956"

local localPlayer = Players.LocalPlayer
local HUDController = {}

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

local function getCompactorAnchor(): Instance?
	local compactor = workspace:FindFirstChild("Compactor")
	if not compactor then
		return nil
	end
	return compactor:FindFirstChild("HopperZone") or compactor:FindFirstChild("StatusScreen") or compactor
end

function HUDController.Init()
	local playerGui = localPlayer:WaitForChild("PlayerGui")
	local C = VideTheme.Colors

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
				VideTheme.Icons.Scrap,
				VideTheme.Icons.Cube,
				VideTheme.Icons.Compactor,
				VideTheme.Icons.Cash,
				VideTheme.Icons.Power,
				VideTheme.Icons.Magnet,
				VideTheme.Icons.Turbo,
			})
		end)
	end)

	-- Reactive coordinator state
	local shopOpen = source(false)
	local audioOpen = source(false)
	local summaryOpen = source(false)
	local cursorFree = source(false)
	local musicMuted = source(SfxPlayer.IsMusicMuted())

	local compactorStored = source(0)
	local compactorCapacity = source(Config.COMPACTOR_CAPACITY)
	local compactorState = source("Idle")
	local gridPlaced = source(0)
	local gridLayer = source(1)

	local summaryData = source(nil :: SummaryModal.SummaryData?)
	local returnToLobbyAt = source(0)
	local nowSec = source(workspace:GetServerTimeNow())
	local hitMarkerTimer = source(0)

	local toastId = 0
	local toastSignal = source(nil :: { Id: number, Text: string, BgColor: Color3 }?)
	local function showToast(msg: string, accentBg: Color3)
		toastId += 1
		toastSignal({ Id = toastId, Text = msg, BgColor = accentBg })
	end

	local targetPrompt = source({
		Visible = false,
		Key = "",
		Text = "",
		TextColor = C.Bright,
		StrokeColor = C.Amber,
		Width = 296,
		ShowHp = false,
		HpRatio = 1,
		CrosshairSize = 6,
		CrosshairColor = C.Amber,
	} :: CombatHud.TargetPromptState)

	local mobileAction = source({
		Visible = false,
		Label = "GRAB",
		Icon = VideTheme.Icons.Scrap,
		Accent = C.Bright,
	} :: CombatHud.MobileActionState)

	local function anyModalOpen(): boolean
		return shopOpen() or audioOpen() or summaryOpen()
	end

	local headStart = GamePassConfig.PASSES.HeadStart
	local previewHeadStart = RunService:IsStudio() and headStart.PassId == 0
	local headStartPrice = source(if previewHeadStart then headStart.PriceRobux else nil :: number?)
	local headStartBasePrice = source(if previewHeadStart then 79 else nil :: number?)
	if headStart.PassId > 0 then
		task.spawn(function()
			local ok, info = pcall(MarketplaceService.GetProductInfoAsync, MarketplaceService, headStart.PassId, Enum.InfoType.GamePass)
			if ok and info.IsForSale and typeof(info.PriceInRobux) == "number" then
				batch(function()
					headStartPrice(info.PriceInRobux)
					if typeof(info.UserBasePriceInRobux) == "number" then
						headStartBasePrice(info.UserBasePriceInRobux)
					end
				end)
			end
		end)
	end

	local function buyHeadStart()
		if anyModalOpen() or not headStartPrice() or GamePassConfig.IsOwned(localPlayer, "HeadStart") then
			return
		end
		if previewHeadStart then
			showToast("HEAD START PREVIEW - PURCHASE DISABLED", C.Bright)
			return
		end
		Network.PromptGamePass.send({ id = "HeadStart" })
	end

	local function syncMouseState()
		local modalOpen = anyModalOpen()
		local free = cursorFree() or modalOpen
		localPlayer:SetAttribute("CursorFree", cursorFree())
		localPlayer:SetAttribute("ShopOpen", modalOpen)
		UserInputService.MouseIconEnabled = free
		if free then
			UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		else
			UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
		end
	end

	local function setCursorFree(free: boolean)
		if cursorFree() == free then
			return
		end
		cursorFree(free)
		syncMouseState()
		SfxPlayer.Play("UiClick", if free then 1.0 else 0.90, 0.65)
	end

	local function setAudioOpen(open: boolean)
		if audioOpen() == open then
			return
		end
		batch(function()
			if open and shopOpen() then
				shopOpen(false)
			end
			audioOpen(open)
		end)
		if open then
			GrabController.SetMobilePunchHolding(false)
			GrabController.SetMobileActionHolding(false)
		end
		syncMouseState()
		SfxPlayer.Play("UiOpen", if open then 1.0 else 0.88, 0.85)
	end

	local function setShopOpen(open: boolean)
		if shopOpen() == open then
			return
		end
		batch(function()
			if open and audioOpen() then
				audioOpen(false)
			end
			shopOpen(open)
		end)
		if open then
			GrabController.SetMobilePunchHolding(false)
			GrabController.SetMobileActionHolding(false)
		end
		syncMouseState()
		SfxPlayer.Play("UiOpen", if open then 1.0 else 0.88, 0.85)
	end

	local function toggleMusic()
		SfxPlayer.ToggleMusic()
		musicMuted(SfxPlayer.IsMusicMuted())
	end

	syncMouseState()

	-- Viewport state initialized inside Vide.mount root scope
	local vpState: VideTheme.ViewportState

	-- Mount ScrapItHUD via Vide
	Vide.mount(function()
		vpState = VideTheme.useViewport()
		local hudList = CombatHud({
			Viewport = vpState,
			AnyModalOpen = anyModalOpen,
			CursorFree = cursorFree,
			MusicMuted = musicMuted,
			CompactorStored = compactorStored,
			CompactorCapacity = compactorCapacity,
			CompactorState = compactorState,
			GridPlaced = gridPlaced,
			GridLayer = gridLayer,
			NowSec = nowSec,
			HitMarkerTimer = hitMarkerTimer,
			TargetPrompt = targetPrompt,
			MobileAction = mobileAction,
			ToastSignal = toastSignal,
			OnToggleShop = function()
				setShopOpen(not shopOpen())
			end,
			OnOpenShop = function()
				setShopOpen(true)
			end,
			OnToggleAudio = function()
				setAudioOpen(not audioOpen())
			end,
			OnToggleMusic = toggleMusic,
		})

		local children: { any } = {
			Name = "ScrapItHUD",
			DisplayOrder = 10,
			ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
			ResetOnSpawn = false,
			ScreenInsets = Enum.ScreenInsets.None,
			ClipToDeviceSafeArea = false,
			SafeAreaCompatibility = Enum.SafeAreaCompatibility.None,
		}
		for _, item in ipairs(hudList) do
			table.insert(children, item)
		end
		local ownsHeadStart = VideTheme.useAttribute(localPlayer, GamePassConfig.AttrName("HeadStart"), false)
		local function discountPercent(): number
			local price = headStartPrice()
			local base = headStartBasePrice()
			return if price and base and base > price then math.floor(100 * (base - price) / base) else 0
		end
		table.insert(children, create("ImageButton")({
			Name = "HeadStartQuickBuy",
			AnchorPoint = Vector2.new(0, 0.5),
			Position = function()
				return UDim2.new(0, 20, if vpState.IsTouch() then 0.26 else 0.42, 0)
			end,
			Size = UDim2.fromOffset(96, 112),
			BackgroundTransparency = 1,
			AutoButtonColor = false,
			ZIndex = 4,
			Visible = function()
				return headStartPrice() ~= nil and not ownsHeadStart() and not anyModalOpen()
			end,
			Activated = buyHeadStart,
			create("UIScale")({ Scale = 0.8 }),
			create("ImageLabel")({
				Name = "PackIcon",
				BackgroundTransparency = 1,
				Position = UDim2.fromOffset(8, 0),
				Size = UDim2.fromOffset(80, 80),
				Image = "rbxassetid://124858923998587",
				ScaleType = Enum.ScaleType.Fit,
			}),
			create("TextLabel")({
				Name = "Discount",
				Position = UDim2.fromOffset(54, 3),
				Size = UDim2.fromOffset(46, 19),
				Rotation = 8,
				BackgroundColor3 = Color3.fromRGB(255, 204, 64),
				TextColor3 = Color3.fromRGB(42, 29, 17),
				Font = Enum.Font.GothamBold,
				TextSize = 12,
				ZIndex = 5,
				Visible = function()
					return discountPercent() > 0
				end,
				Text = function()
					return string.format("-%d%%", discountPercent())
				end,
				create("UICorner")({ CornerRadius = UDim.new(0, 5) }),
				create("UIStroke")({ ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Color = Color3.fromRGB(52, 34, 18) }),
			}),
			create("TextLabel")({
				Name = "PackName",
				Position = UDim2.fromOffset(0, 73),
				Size = UDim2.fromOffset(96, 16),
				BackgroundTransparency = 1,
				Text = "HEAD START",
				TextColor3 = Color3.fromRGB(255, 246, 216),
				TextStrokeColor3 = Color3.fromRGB(28, 21, 17),
				TextStrokeTransparency = 0,
				Font = Enum.Font.GothamBold,
				TextSize = 12,
			}),
			create("TextButton")({
				Name = "Price",
				Position = UDim2.fromOffset(6, 90),
				Size = UDim2.fromOffset(84, 22),
				BackgroundColor3 = Color3.fromRGB(35, 123, 65),
				TextColor3 = Color3.fromRGB(255, 255, 238),
				Font = Enum.Font.GothamBold,
				TextSize = 13,
				ZIndex = 5,
				Activated = buyHeadStart,
				Text = function()
					local hotkey = if vpState.IsTouch() then "" else "  [B]"
					return string.format("R$ %d%s", headStartPrice() or 0, hotkey)
				end,
				create("UICorner")({ CornerRadius = UDim.new(1, 0) }),
				create("UIStroke")({ ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Color = Color3.fromRGB(19, 53, 28) }),
			}),
		}))
		table.insert(children, SummaryModal({
			Open = summaryOpen,
			Data = summaryData,
			ReturnAt = returnToLobbyAt,
			NowSec = nowSec,
			Viewport = vpState,
			OnClose = function()
				summaryOpen(false)
				syncMouseState()
			end,
			OnReturnLobby = function()
				if not RunService:IsStudio() then
					Network.RequestReturnToLobby.send(nil)
				end
			end,
		}))
		table.insert(children, UpgradeBayModal({
			Open = shopOpen,
			MusicMuted = musicMuted,
			Viewport = vpState,
			OnClose = function()
				setShopOpen(false)
			end,
			OnToggleAudio = function()
				setAudioOpen(not audioOpen())
			end,
			OnToggleMusic = toggleMusic,
			OnToast = showToast,
		}))
		table.insert(children, AudioModal({
			Open = audioOpen,
			OnClose = function()
				setAudioOpen(false)
			end,
			Viewport = vpState,
		}))

		return create("ScreenGui")(children)
	end, playerGui)

	-- Attribute & Input wiring
	localPlayer:GetAttributeChangedSignal("ToggleShopAt"):Connect(function()
		setShopOpen(not shopOpen())
	end)
	localPlayer:GetAttributeChangedSignal("OpenShopAt"):Connect(function()
		setShopOpen(true)
	end)
	localPlayer:GetAttributeChangedSignal("BagFullWarnAt"):Connect(function()
		local warnMsg = localPlayer:GetAttribute("BagFullWarn")
		if typeof(warnMsg) == "string" and #warnMsg > 0 then
			showToast(warnMsg, C.Alert)
		end
	end)

	local prevNotifiedScrap = (localPlayer:GetAttribute("Scrap") :: number?) or 0
	localPlayer:GetAttributeChangedSignal("Scrap"):Connect(function()
		local scrapNow = (localPlayer:GetAttribute("Scrap") :: number?) or 0
		local maxScrapNow = UpgradeConfig.GetPlayerStats(localPlayer).MaxScrap
		if scrapNow >= maxScrapNow and prevNotifiedScrap < maxScrapNow then
			showToast("SCRAP BAG FULL! FEED COMPACTOR!", C.Bright)
		end
		prevNotifiedScrap = scrapNow
	end)

	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if input.KeyCode == Enum.KeyCode.LeftShift or input.KeyCode == Enum.KeyCode.RightShift then
			if gameProcessed or UserInputService:GetFocusedTextBox() then
				return
			end
			setCursorFree(not cursorFree())
			return
		end
		if input.KeyCode == Enum.KeyCode.Escape then
			if audioOpen() then
				setAudioOpen(false)
				return
			end
			if shopOpen() then
				setShopOpen(false)
				return
			end
		end
		if gameProcessed then
			return
		end
		if input.KeyCode == Enum.KeyCode.U then
			setShopOpen(not shopOpen())
		elseif input.KeyCode == Enum.KeyCode.B then
			buyHeadStart()
		elseif input.KeyCode == Enum.KeyCode.O then
			setAudioOpen(not audioOpen())
		elseif input.KeyCode == Enum.KeyCode.M then
			toggleMusic()
			SfxPlayer.Play("UiClick")
		end
	end)

	-- Network feedback listeners
	Network.TrashDamaged.listen(function(data)
		local hitPos = data.position
		local cam = workspace.CurrentCamera
		local stats = UpgradeConfig.GetPlayerStats(localPlayer)
		local maxDist = if stats.PrimaryMode == "Projectile" then stats.ProjectileRange + 6 else Config.PUNCH_RANGE + 5
		if cam and typeof(hitPos) == "Vector3" and (cam.CFrame.Position - hitPos).Magnitude <= maxDist then
			task.delay(0.035, function()
				hitMarkerTimer(0.13)
			end)
		end
	end)

	Network.UpgradePurchased.listen(function(data)
		SfxPlayer.Play("UpgradeBuy")
		local id = data.id
		local newLevel = data.level
		local def = if typeof(id) == "string" then UpgradeConfig.DEFS[id :: UpgradeConfig.UpgradeId] else nil
		if def and typeof(newLevel) == "number" then
			showToast(string.format("%s UPGRADED -> LV.%d!", def.Name, newLevel), C.Cash)
		end
	end)

	Network.ClassUpdated.listen(function(data)
		SfxPlayer.Play("UpgradeBuy", 1.08, 0.95)
		local classId = data.id
		local def = if typeof(classId) == "string" then ScrapLoopMath.CLASS_DEFS[classId :: ScrapLoopMath.ClassId] else nil
		if def then
			local verb = if data.action == "Purchased" then "UNLOCKED & EQUIPPED" else "EQUIPPED"
			showToast(string.format("CLASS %s %s!", def.Name, verb), C.Cash)
		end
	end)

	Network.ClassSkillUpdated.listen(function(data)
		SfxPlayer.Play("UpgradeBuy", 1.12, 0.95)
		local classId = data.id
		local newLevel = data.level
		local def = if typeof(classId) == "string" then ScrapLoopMath.CLASS_DEFS[classId :: ScrapLoopMath.ClassId] else nil
		if def and typeof(newLevel) == "number" then
			showToast(string.format("%s SKILL -> LV.%d!", def.SkillName, newLevel), C.Cash)
		end
	end)

	Network.FistUpdated.listen(function(data)
		SfxPlayer.Play("UpgradeBuy", 1.05, 0.95)
		local fistId = data.id
		local def = if typeof(fistId) == "string" then ScrapLoopMath.FIST_DEFS[fistId :: ScrapLoopMath.FistId] else nil
		if def then
			local verb = if data.action == "Purchased" then "UNLOCKED & EQUIPPED" else "EQUIPPED"
			showToast(string.format("%s %s!", def.Name, verb), C.Cash)
		end
	end)

	Network.FistSkinUpdated.listen(function(data)
		SfxPlayer.Play("UpgradeBuy", 1.15, 0.9)
		local skinId = data.id
		local def = if typeof(skinId) == "string" then FistSkinConfig.SKINS[skinId :: FistSkinConfig.FistSkinId] else nil
		if def then
			showToast(string.format("SKIN EQUIPPED: %s!", def.Name), C.Cash)
		end
	end)

	Network.CubeSold.listen(function(data)
		local label = if typeof(data.label) == "string" then data.label else "PLACED!"
		showToast(string.format("%s +$%s", label, tostring(data.amount)), C.Cash)
	end)

	-- Compactor spatial loops & state
	local compactorAudioEpoch = 0
	local progressHumSound: Sound? = nil
	local crushLoopSound: Sound? = nil
	local prevCompactorStored = 0
	local prevCompactorState = "Idle"

	local function ensureCompactorLoops()
		local anchor = getCompactorAnchor()
		if not anchor then
			return
		end
		if not progressHumSound or not progressHumSound.Parent then
			progressHumSound = SfxPlayer.CreateSpatialLoop("CompactorChargeHum", anchor, 14, 75)
		end
		if not crushLoopSound or not crushLoopSound.Parent then
			crushLoopSound = SfxPlayer.CreateSpatialLoop("CompactorWorkLoop", anchor, 14, 75)
		end
	end

	local function updateCompactorProgressAudio(nextStored: number, capacity: number, nextState: string)
		ensureCompactorLoops()
		local ratio = math.clamp(nextStored / math.max(1, capacity), 0, 1)
		local compGain = SfxPlayer.GetCategoryGain("Compactor")

		if progressHumSound then
			local def = SfxPlayer.GetDef("CompactorChargeHum")
			local baseVol = (if def then def.Volume else 0.14) * compGain
			local minP = if def then def.PitchMin else 0.80
			local maxP = if def then def.PitchMax else 1.00

			if nextState == "Idle" and nextStored > 0 then
				if not progressHumSound.IsPlaying then
					progressHumSound.Volume = 0.01
					progressHumSound.PlaybackSpeed = minP
					progressHumSound:Play()
				end
				TweenService:Create(
					progressHumSound,
					TweenInfo.new(0.24, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
					{ Volume = baseVol * (0.55 + ratio * 0.45), PlaybackSpeed = minP + (maxP - minP) * ratio }
				):Play()
			elseif progressHumSound.IsPlaying then
				local hum = progressHumSound
				local fadeOut = TweenService:Create(hum, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Volume = 0 })
				fadeOut:Play()
				fadeOut.Completed:Once(function()
					if compactorState() ~= "Idle" or compactorStored() <= 0 then
						hum:Stop()
					end
				end)
			end
		end

		if crushLoopSound then
			local def = SfxPlayer.GetDef("CompactorWorkLoop")
			local baseVol = (if def then def.Volume else 0.22) * compGain
			local minP = if def then def.PitchMin else 0.82
			local maxP = if def then def.PitchMax else 1.04

			if nextState == "Compacting" then
				if not crushLoopSound.IsPlaying then
					crushLoopSound.Volume = 0.02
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
			elseif crushLoopSound.IsPlaying then
				local workLoop = crushLoopSound
				local fadeOut = TweenService:Create(workLoop, TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Volume = 0 })
				fadeOut:Play()
				fadeOut.Completed:Once(function()
					if compactorState() ~= "Compacting" then
						workLoop:Stop()
					end
				end)
			end
		end
	end

	SfxPlayer.AudioConfigChanged:Connect(function()
		musicMuted(SfxPlayer.IsMusicMuted())
		updateCompactorProgressAudio(compactorStored(), compactorCapacity(), compactorState())
	end)

	Network.CompactorUpdated.listen(function(data)
		local nextStored = if typeof(data.stored) == "number" then data.stored else compactorStored()
		local nextCap = if typeof(data.capacity) == "number" then data.capacity else compactorCapacity()
		local nextState = if typeof(data.state) == "string" then data.state else compactorState()

		batch(function()
			compactorStored(nextStored)
			compactorCapacity(nextCap)
			compactorState(nextState)
		end)

		if nextStored > prevCompactorStored and nextState ~= "Compacting" then
			local ratio = math.clamp(nextStored / math.max(1, nextCap), 0, 1)
			SfxPlayer.Play("CompactorFeed", 0.86 + ratio * 0.20, 0.92)
		end

		if nextState == "Compacting" then
			if prevCompactorState ~= "Compacting" then
				compactorAudioEpoch += 1
				local myEpoch = compactorAudioEpoch
				local dur = math.clamp(UpgradeConfig.GetPlayerStats(localPlayer).CompactDuration, 0.45, 2.2)
				local slamDelay = math.min(0.28, dur * 0.28)
				SfxPlayer.Play("CompactorWorkTick", 0.88, 0.85)
				task.delay(slamDelay * 0.55, function()
					if compactorAudioEpoch ~= myEpoch then
						return
					end
					SfxPlayer.Play("CompactorWorkTick", 0.95, 0.90)
				end)
				task.delay(slamDelay, function()
					if compactorAudioEpoch ~= myEpoch then
						return
					end
					SfxPlayer.Play("CompactorSlam", 0.84, 0.72)
					spawnCompactorSteamBurst()
				end)
				task.delay(math.max(slamDelay + 0.14, dur * 0.65), function()
					if compactorAudioEpoch ~= myEpoch then
						return
					end
					SfxPlayer.Play("CompactorWorkTick", 1.03, 0.95)
					SfxPlayer.Play("CompactorEjectWhoosh", 0.96, 0.80)
				end)
			end
			showToast("COMPACTING TRASH CUBE...", C.Amber)
		elseif nextState == "Idle" then
			if prevCompactorState == "Compacting" then
				compactorAudioEpoch += 1
				local myEpoch = compactorAudioEpoch
				SfxPlayer.Play("CompactorEjectPop", 1.0, 1.0)
				task.delay(0.08, function()
					if compactorAudioEpoch ~= myEpoch then
						return
					end
					SfxPlayer.Play("CubeEject", 0.92, 0.85)
				end)
			end
			if nextStored == 0 then
				local comp = workspace:FindFirstChild("Compactor")
				local forgedLabel = if comp then comp:GetAttribute("LastForgedCubeLabel") else nil
				local forgedAt = if comp then comp:GetAttribute("LastForgedCubeAt") else nil
				local made = (localPlayer:GetAttribute("CubesMade") :: number?) or 0
				if typeof(forgedLabel) == "string" and typeof(forgedAt) == "number" and (os.clock() - forgedAt) < 2.5 then
					showToast(string.format("FORGED %s! [E] TO COLLECT", forgedLabel), C.Cash)
				elseif made > 0 then
					showToast(if vpState.IsTouch() then "CUBE READY! TAP TO COLLECT" else "CUBE READY! [E] TO COLLECT", C.Bright)
				end
			end
		end

		updateCompactorProgressAudio(nextStored, nextCap, nextState)
		prevCompactorStored = nextStored
		prevCompactorState = nextState
	end)

	Network.GridUpdated.listen(function(data)
		batch(function()
			if typeof(data.placed) == "number" then
				gridPlaced(data.placed)
			end
			if typeof(data.layer) == "number" then
				gridLayer(data.layer)
			end
		end)
	end)

	Network.MatchUpdated.listen(function(packet)
		local kind = packet.kind
		local payload = if typeof(packet.data) == "table" then (packet.data :: { [string]: any }) else {}

		if kind == "Spawning" then
			summaryOpen(false)
			syncMouseState()
			SfxPlayer.Play("CompactorSlam", 0.88, 0.72)
			showToast(string.format("DROPPING %d TALL JUNK PIECES!", tonumber(payload.TotalPieces) or 0), C.Bright)
		elseif kind == "MatchStart" then
			summaryOpen(false)
			syncMouseState()
			showToast("SMASH ALL PILES & STACK CUBES HIGH!", C.Amber)
		elseif kind == "YardMilestone" then
			local percent = math.round((tonumber(payload.ClearedRatio) or 0) * 100)
			local cash = tonumber(payload.ClearBonus) or 0
			SfxPlayer.Play("CashEarned", 1.0, 0.9)
			showToast(string.format("YARD %d%% CLEARED! +$%d TEAM BONUS", percent, cash), C.Cash)
		elseif kind == "Cleared" then
			local roundCubes = tonumber(payload.RoundCubes) or 0
			local mvpName = tostring(payload.MvpName or "NONE")
			local mvpBreaks = tonumber(payload.MvpBreaks) or 0
			local lobbyGain = math.floor(tonumber(payload.LobbyScrapGain) or 0)
			SfxPlayer.Play("UpgradeBuy", 1.05, 0.92)

			local bonuses = if typeof(payload.Bonuses) == "table" then (payload.Bonuses :: { [string]: number }) else {}
			local myBonus = bonuses[tostring(localPlayer.UserId)] or 0
			local layers = tonumber(payload.StackedLayers) or gridLayer()
			local retAt = tonumber(payload.ReturnAt) or (workspace:GetServerTimeNow() + (Config.RETURN_TO_LOBBY_DELAY or 15))

			local myScrapMult = (if GamePassConfig.IsOwned(localPlayer, "DoubleCash") then 1.5 else 1.0)
				* (if GamePassConfig.IsOwned(localPlayer, "VipScrapper") then 1.25 else 1.0)
			local myScrapGain = math.max(0, math.round(lobbyGain * myScrapMult))

			local rawPlayers = if typeof(payload.Players) == "table" then (payload.Players :: { SummaryModal.SummaryPlayerEntry }) else {}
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

			batch(function()
				returnToLobbyAt(retAt)
				summaryData({
					Header = "> RUN COMPLETE // YARD CLEARED!",
					StatsLine = string.format("YARD: 100%% CLEARED  |  MVP: %s (%d BREAKS)", mvpName, mvpBreaks),
					CashRewardText = string.format("+$%d\nCASH", myBonus),
					ScrapRewardText = string.format("+%d\nLOBBY SCRAP", myScrapGain),
					CubeSummaryText = string.format("%d CUBES\nTOWER L%d", roundCubes, layers),
					Players = rawPlayers,
					IsWin = true,
				})
				if shopOpen() then
					shopOpen(false)
				end
				if audioOpen() then
					audioOpen(false)
				end
				summaryOpen(true)
			end)
			syncMouseState()
			showToast(string.format("RUN COMPLETE! +$%d & +%d LOBBY SCRAP!", myBonus, myScrapGain), C.Cash)
		end
	end)

	-- Keep MatchState auto-closing summary when a new round begins
	ReplicatedStorage:GetAttributeChangedSignal("MatchState"):Connect(function()
		local phase = tostring(ReplicatedStorage:GetAttribute("MatchState") or "Waiting")
		if (phase == "Active" or phase == "Spawning" or phase == "Waiting") and summaryOpen() then
			summaryOpen(false)
			syncMouseState()
		end
	end)

	-- Per-frame look context & cooldown/hitMarker updates
	local lastPromptKey = ""
	local lastPromptText = ""
	local lastPromptHp = -1
	local lastActionKey = ""

	RunService.RenderStepped:Connect(function(dt: number)
		batch(function()
			local hm = hitMarkerTimer()
			if hm > 0 then
				hitMarkerTimer(math.max(0, hm - dt))
			end

			nowSec(workspace:GetServerTimeNow())

			local isTouch = vpState.IsTouch()
			local showTouchAction = isTouch and not anyModalOpen() and not cursorFree()
			local ctx = GrabController.GetLookContext()

			local function pushTarget(key: string, text: string, txtCol: Color3, strokeCol: Color3, width: number, showHp: boolean, hpRatio: number, chSize: number, chCol: Color3)
				if lastPromptKey ~= key or lastPromptText ~= text or math.abs(lastPromptHp - hpRatio) > 0.005 then
					lastPromptKey = key
					lastPromptText = text
					lastPromptHp = hpRatio
					targetPrompt({
						Visible = true,
						Key = key,
						Text = text,
						TextColor = txtCol,
						StrokeColor = strokeCol,
						Width = width,
						ShowHp = showHp,
						HpRatio = hpRatio,
						CrosshairSize = chSize,
						CrosshairColor = chCol,
					})
				end
			end

			local function pushAction(vis: boolean, lbl: string, ico: string, col: Color3)
				local ak = if vis then (lbl .. ":" .. ico) else "OFF"
				if lastActionKey ~= ak then
					lastActionKey = ak
					mobileAction({
						Visible = vis,
						Label = lbl,
						Icon = ico,
						Accent = col,
					})
				end
			end

			if ctx.Kind == "TrashCube" then
				local cubeCount = if ctx.Target then (ctx.Target:GetAttribute("CubeCount") :: number?) or 1 else 1
				local cMut = if ctx.Target then (ctx.Target:GetAttribute("CubeMutDisplay") :: string?) else nil
				local cMult = if ctx.Target then (ctx.Target:GetAttribute("CubeMutMult") :: number?) else nil
				local hasMut = typeof(cMut) == "string" and cMut ~= "NORMAL" and cMut ~= "None"
				local col = if hasMut then C.Cash else C.Cube
				local text = if cubeCount > 1
					then string.format("> %s %d cubes", if isTouch then "Pick up" else "[E] Pick up", cubeCount)
					elseif hasMut
					then string.format("> %s [%s x%.1f]", if isTouch then "Pick up" else "[E] Pick up", cMut, cMult or 1.0)
					elseif isTouch then "> Pick up cube"
					else "> [E] Pick up cube"
				pushTarget("TrashCube:" .. tostring(ctx.Target), text, col, col, if hasMut then 346 else 290, false, 1, 10, col)
				pushAction(showTouchAction, "CUBE", VideTheme.Icons.Cube, col)
				return
			elseif ctx.Kind == "GridStation" then
				local text = if isTouch
					then string.format("> Sell & stack cubes (L%d | %d)", gridLayer(), gridPlaced())
					else string.format("> [E] Sell & stack cubes (L%d | %d)", gridLayer(), gridPlaced())
				pushTarget("GridStation", text, C.Cash, C.Cash, 336, false, 1, 10, C.Cash)
				pushAction(showTouchAction, "SELL", VideTheme.Icons.Cash, C.Cash)
				return
			elseif ctx.Kind == "CompactorFar" then
				pushTarget("CompactorFar", "> Go to the front to load scrap", C.Amber, C.Amber, 336, false, 1, 8, C.Amber)
				pushAction(false, "WAIT", VideTheme.Icons.Compactor, C.Amber)
				return
			elseif ctx.Kind == "Compactor" then
				local st = compactorStored()
				local cap = compactorCapacity()
				local compBusy = compactorState() == "Compacting" or st >= cap
				local text = if compBusy
					then "> [BUSY] Compacting scrap..."
					elseif isTouch then string.format("> Hold to load scrap (%d/%d)", st, cap)
					else string.format("> [E] Load scrap (%d/%d)", st, cap)
				local col = if compBusy then C.Alert else C.Amber
				pushTarget("Compactor", text, if compBusy then C.Alert else C.Bright, col, if compBusy then 320 else 296, false, 1, 10, if compBusy then C.Alert else C.Bright)
				pushAction(showTouchAction, if compBusy then "WAIT" else "FEED", VideTheme.Icons.Compactor, col)
				return
			elseif ctx.Kind == "UpgradeComputer" then
				local text = if isTouch then "> Open Upgrades & Audio" else "> [E] Open Upgrades & Audio"
				pushTarget("UpgradeComputer", text, C.Cash, C.Cash, 304, false, 1, 10, C.Cash)
				pushAction(showTouchAction, "PC", VideTheme.Icons.Compactor, C.Cash)
				return
			elseif ctx.Kind == "ContractBoard" then
				local text = if isTouch then "> View contracts" else "> [E] View contracts"
				pushTarget("ContractBoard", text, C.Amber, C.Amber, 296, false, 1, 10, C.Amber)
				pushAction(showTouchAction, "QUEST", VideTheme.Icons.Cube, C.Amber)
				return
			elseif ctx.Kind == "PowerDock" then
				local text = if isTouch then "> Open Power Dock shop" else "> [E] Open Power Dock shop"
				pushTarget("PowerDock", text, C.Cash, C.Cash, 296, false, 1, 10, C.Cash)
				pushAction(showTouchAction, "SHOP", VideTheme.Icons.Power, C.Cash)
				return
			end

			pushAction(false, "", VideTheme.Icons.Scrap, C.Bright)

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
				local text = if mDef
					then string.format("[%s x%.2f] %s [%d/%d]", mDef.DisplayName, mDef.Multiplier, string.upper(displayName), hp, maxHp)
					else string.format("%s [%d/%d]", string.upper(displayName), hp, maxHp)
				pushTarget(
					"Trash:" .. tostring(hoveredTrash),
					text,
					if mDef then promptCol else C.Bright,
					promptCol,
					if mDef then 320 else 276,
					true,
					math.clamp(hp / math.max(maxHp, 1), 0, 1),
					10,
					if mDef then promptCol else C.Bright
				)
				return
			end

			if lastPromptKey ~= "" then
				lastPromptKey = ""
				lastPromptText = ""
				lastPromptHp = -1
				targetPrompt({
					Visible = false,
					Key = "",
					Text = "",
					TextColor = C.Bright,
					StrokeColor = C.Amber,
					Width = 296,
					ShowHp = false,
					HpRatio = 1,
					CrosshairSize = 6,
					CrosshairColor = C.Amber,
				})
			end
		end)
	end)
end

return HUDController
