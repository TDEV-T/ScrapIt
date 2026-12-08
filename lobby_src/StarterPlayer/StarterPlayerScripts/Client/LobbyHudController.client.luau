--!strict

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Packages = ReplicatedStorage:WaitForChild("Packages")
local Vide = require(Packages:WaitForChild("vide"))

local Shared = ReplicatedStorage:WaitForChild("Shared")
local FistSkinConfig = require(Shared:WaitForChild("FistSkinConfig"))
local LobbyConfig = require(Shared:WaitForChild("LobbyConfig"))
local LobbyVideTheme = require(Shared:WaitForChild("LobbyVideTheme"))
local Network = require(Shared:WaitForChild("Network"))

local FistArmoryController = require(script.Parent:WaitForChild("FistArmoryController"))

local create = Vide.create
local source = Vide.source
local effect = Vide.effect
local cleanup = Vide.cleanup
local action = Vide.action
local batch = Vide.batch

local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui")
local C = LobbyVideTheme.Colors

-- Warm Lo-Fi Lobby BGM & Ambience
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

	local wind = Instance.new("Sound")
	wind.Name = "LobbyDustWind"
	wind.SoundId = "rbxassetid://9120697823"
	wind.Volume = 0.06
	wind.Looped = true
	wind.Parent = SoundService
	wind:Play()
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

-- Shared Reactive Lobby State
local activeModal = source("None" :: "None" | "Class" | "Armory")
local armoryTab = source("Gacha" :: FistArmoryController.ArmoryTab)

local toastMsg = source("")
local toastIsError = source(false)
local toastVisible = source(false)
local toastToken = 0
local function showToast(msg: string, isError: boolean)
	toastToken += 1
	local myToken = toastToken
	batch(function()
		toastMsg(msg)
		toastIsError(isError)
		toastVisible(true)
	end)
	task.delay(3.5, function()
		if toastToken == myToken then
			toastVisible(false)
		end
	end)
end

local isRollingClass = source(false)
local spinHighlightCid = source(nil :: string?)
local spinWinnerCid = source(nil :: string?)
local rollPreviewImgId = source(LobbyConfig.CLASSES.Fighter.PortraitImage)
local rollPreviewStrokeCol = source(C.Gold)
local resultBannerText = source("DUPLICATES UPGRADE SKILL LV + REFUND 20 SCRAP!")
local resultBannerCol = source(C.Cream)

local latestPods = source({} :: { Network.PodSnapshot })
local nearEmptyPodId = source(nil :: number?)

local function getMyPod(): Network.PodSnapshot?
	for _, pod in ipairs(latestPods()) do
		if typeof(pod.MemberUserIds) == "table" then
			for _, uid in ipairs(pod.MemberUserIds) do
				if uid == localPlayer.UserId then
					return pod
				end
			end
		end
	end
	return nil
end

local function makeSideTile(
	name: string,
	order: number,
	bgCol: Color3,
	borderCol: Color3,
	iconId: string | () -> string,
	labelText: string,
	keyTag: string,
	onClick: () -> ()
): TextButton
	return LobbyVideTheme.TerminalPanel({
		Name = name,
		LayoutOrder = order,
		Size = UDim2.fromOffset(74, 74),
		ZIndex = 11,
		StrokeColor = borderCol,
		BgColor = bgCol,
		BgTransparency = 0.04,
		Scanlines = 6,
		CornerTicks = 3,
		Children = {
			create("TextButton")({
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 1,
				Text = "",
				ZIndex = 15,
				Activated = onClick,
			}),
			LobbyVideTheme.PixelIcon({
				Image = iconId,
				Size = 42,
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.new(0.5, 0, 0, 7),
				ZIndex = 13,
			}),
			create("TextLabel")({
				Position = UDim2.fromOffset(4, 2),
				Size = UDim2.fromOffset(22, 14),
				BackgroundTransparency = 1,
				Font = LobbyVideTheme.Fonts.Mono,
				TextSize = 10,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextColor3 = C.Cream,
				Text = keyTag,
				ZIndex = 14,
			}),
			create("TextLabel")({
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.new(0.5, 0, 1, -3),
				Size = UDim2.new(1, -6, 0, 18),
				BackgroundTransparency = 1,
				Font = LobbyVideTheme.Fonts.Pixel,
				TextSize = 12,
				TextColor3 = C.Cream,
				Text = labelText,
				ZIndex = 14,
			}),
		},
	}) :: any
end

-- Mount unified LobbyHUD ScreenGui in Vide
Vide.mount(function()
	local vpState = LobbyVideTheme.useViewport()

	local scrapAttr = LobbyVideTheme.useAttribute(localPlayer, "LobbyScrap", 0)
	local eqClassAttr = LobbyVideTheme.useAttribute(localPlayer, "EquippedClass", "Fighter")
	local pityAttr = LobbyVideTheme.useAttribute(localPlayer, "ClassPity", 0)
	local eqSkinAttr = LobbyVideTheme.useAttribute(localPlayer, "EquippedFistSkin", FistSkinConfig.DEFAULT_SKIN)

	local classOwnedAttrs: { [LobbyConfig.ClassId]: () -> any } = {}
	local classSkillAttrs: { [LobbyConfig.ClassId]: () -> any } = {}
	for _, cid in LobbyConfig.CLASS_ORDER do
		classOwnedAttrs[cid] = LobbyVideTheme.useAttribute(localPlayer, "Class_" .. cid, nil :: any)
		classSkillAttrs[cid] = LobbyVideTheme.useAttribute(localPlayer, "ClassSkill_" .. cid, 1)
	end

	local function getEquippedClass(): LobbyConfig.ClassId
		local raw = tostring(eqClassAttr() or "Fighter")
		return if LobbyConfig.CLASSES[raw :: LobbyConfig.ClassId] then (raw :: LobbyConfig.ClassId) else "Fighter"
	end

	local classModalRef: Frame? = nil
	local wasClassOpen = false
	effect(function()
		local open = activeModal() == "Class"
		if open and not wasClassOpen and classModalRef then
			LobbyVideTheme.PlayGlitchIn(classModalRef, UDim2.fromScale(0.5, 0.5), 0.08)
		end
		wasClassOpen = open
	end)

	-- Class Cards
	local classCards: { any } = {}
	for idx, cid in LobbyConfig.CLASS_ORDER do
		local def = LobbyConfig.CLASSES[cid]
		local col = Color3.fromRGB(def.ColorRGB[1], def.ColorRGB[2], def.ColorRGB[3])
		local classIconId = if cid == "Fighter"
			then LobbyVideTheme.Icons.Power
			elseif cid == "Blackhole" then LobbyVideTheme.Icons.Magnet
			else LobbyVideTheme.Icons.Turbo

		local function isOwned(): boolean
			classOwnedAttrs[cid]()
			return (cid == "Fighter") or (localPlayer:GetAttribute("Class_" .. cid) == true)
		end

		table.insert(classCards, LobbyVideTheme.TerminalPanel({
			Name = "ClassCard_" .. cid,
			LayoutOrder = idx,
			Size = UDim2.new(1 / 3, -8, 1, 0),
			ZIndex = 16,
			StrokeColor = function()
				if spinHighlightCid() == cid or spinWinnerCid() == cid then
					return C.Flash
				elseif getEquippedClass() == cid then
					return C.Mint
				end
				return col
			end,
			BgColor = function()
				return if spinHighlightCid() == cid then C.Track else C.Bezel
			end,
			BgTransparency = 0.06,
			Children = {
				LobbyVideTheme.TerminalPanel({
					Position = UDim2.fromOffset(10, 10),
					Size = UDim2.fromOffset(82, 82),
					ZIndex = 17,
					StrokeColor = col,
					BgColor = C.Ink,
					BgTransparency = 0,
					Children = {
						LobbyVideTheme.PixelIcon({
							Image = def.PortraitImage,
							Size = UDim2.new(1, -6, 1, -6),
							Position = UDim2.fromOffset(3, 3),
							ZIndex = 18,
						}),
					},
				}),
				create("TextLabel")({
					Position = UDim2.fromOffset(100, 12),
					Size = UDim2.new(1, -108, 0, 18),
					BackgroundTransparency = 1,
					Font = LobbyVideTheme.Fonts.Mono,
					TextSize = 11,
					TextXAlignment = Enum.TextXAlignment.Left,
					TextColor3 = col,
					Text = string.upper(def.Rarity) .. string.format(" %.0f%%", LobbyConfig.GetOddsPercent(cid)),
					ZIndex = 17,
				}),
				create("TextLabel")({
					Position = UDim2.fromOffset(100, 32),
					Size = UDim2.new(1, -108, 0, 26),
					BackgroundTransparency = 1,
					Font = LobbyVideTheme.Fonts.Pixel,
					TextSize = 16,
					TextXAlignment = Enum.TextXAlignment.Left,
					TextColor3 = C.Cream,
					Text = def.Name,
					ZIndex = 17,
				}),
				create("TextLabel")({
					Position = UDim2.fromOffset(100, 60),
					Size = UDim2.new(1, -108, 0, 30),
					BackgroundTransparency = 1,
					Font = LobbyVideTheme.Fonts.Mono,
					TextSize = 11,
					TextWrapped = true,
					TextXAlignment = Enum.TextXAlignment.Left,
					TextColor3 = function()
						return if isOwned() then C.Mint else C.Alert
					end,
					Text = function()
						if isOwned() then
							local lv = tonumber(classSkillAttrs[cid]()) or 1
							return string.format("OWNED | SKILL LV.%d", lv)
						end
						return "LOCKED"
					end,
					ZIndex = 17,
				}),
				LobbyVideTheme.PixelIcon({
					Image = classIconId,
					Size = 20,
					Position = UDim2.fromOffset(10, 102),
					ImageColor3 = col,
					ZIndex = 17,
				}),
				create("TextLabel")({
					Position = UDim2.fromOffset(36, 102),
					Size = UDim2.new(1, -46, 1, -158),
					BackgroundTransparency = 1,
					Font = LobbyVideTheme.Fonts.Mono,
					TextSize = 12,
					TextWrapped = true,
					TextXAlignment = Enum.TextXAlignment.Left,
					TextYAlignment = Enum.TextYAlignment.Top,
					TextColor3 = C.Cream,
					Text = string.format("[%s]\n%s", def.SkillName, def.PerkSummary),
					ZIndex = 17,
				}),
				LobbyVideTheme.TerminalButton({
					AnchorPoint = Vector2.new(0, 1),
					Position = UDim2.new(0, 10, 1, -10),
					Size = UDim2.new(1, -20, 0, 42),
					Font = LobbyVideTheme.Fonts.Pixel,
					TextSize = 14,
					ZIndex = 17,
					Text = function()
						if getEquippedClass() == cid then
							return "> EQUIPPED"
						elseif isOwned() then
							return "> EQUIP"
						end
						return "[GACHA ONLY]"
					end,
					BackgroundColor3 = function()
						if getEquippedClass() == cid then
							return C.Mint
						elseif isOwned() then
							return C.Cyan
						end
						return C.Track
					end,
					TextColor3 = function()
						return if isOwned() then C.Ink else C.Border
					end,
					Activated = function()
						if not isOwned() then
							playUiSound("rbxassetid://9114057128", 0.2, 0.8)
							showToast("Locked! Roll the Class Capsule to unlock " .. def.Name .. "!", true)
							return
						end
						Network.BuyOrEquipClass.send(cid)
					end,
				}),
			},
		}))
	end

	local armoryModalInst = FistArmoryController({
		Open = function()
			return activeModal() == "Armory"
		end,
		ActiveTab = armoryTab,
		SetTab = function(t)
			armoryTab(t)
		end,
		OnClose = function()
			activeModal("None")
		end,
		Viewport = vpState,
		ShowToast = showToast,
		PlaySound = playUiSound,
	})

	local rollTimeoutThread: thread? = nil
	local function triggerRollClass()
		if isRollingClass() then
			return
		end
		local scrap = tonumber(scrapAttr()) or 0
		if scrap < LobbyConfig.ROLL_COST then
			playUiSound("rbxassetid://9114057128", 0.2, 0.75)
			showToast(string.format("Need %d Scrap to roll!", LobbyConfig.ROLL_COST), true)
			return
		end
		batch(function()
			isRollingClass(true)
			resultBannerCol(C.Amber)
			resultBannerText("> INITIALIZING CAPSULE ROULETTE...")
		end)
		playUiSound("rbxassetid://9114057128", 0.22, 1.0)
		Network.RollClass.send(nil)
		rollTimeoutThread = task.delay(3.5, function()
			if isRollingClass() and resultBannerText() == "> INITIALIZING CAPSULE ROULETTE..." then
				isRollingClass(false)
			end
		end)
	end

	local rolledConn = Network.ClassRolled.listen(function(data)
		if rollTimeoutThread then
			task.cancel(rollTimeoutThread)
			rollTimeoutThread = nil
		end
		local targetId = data.ClassId :: LobbyConfig.ClassId
		local winDef = LobbyConfig.CLASSES[targetId]
		local targetIdx = table.find(LobbyConfig.CLASS_ORDER, targetId)
		if not winDef or not targetIdx then
			isRollingClass(false)
			return
		end

		isRollingClass(true)
		local totalSteps = 12 + targetIdx
		local intervals = { 0.055, 0.06, 0.065, 0.07, 0.08, 0.09, 0.10, 0.12, 0.14, 0.17, 0.20, 0.24, 0.28, 0.32, 0.36 }
		for step = 1, totalSteps do
			local pickIdx = ((step - 1) % #LobbyConfig.CLASS_ORDER) + 1
			local curCid = LobbyConfig.CLASS_ORDER[pickIdx]
			local curDef = LobbyConfig.CLASSES[curCid]
			batch(function()
				resultBannerCol(C.Bright)
				resultBannerText(string.format("> SCANNING CAPSULE: [ %s ] ...", curDef.Name))
				rollPreviewImgId(curDef.PortraitImage)
				rollPreviewStrokeCol(Color3.fromRGB(curDef.ColorRGB[1], curDef.ColorRGB[2], curDef.ColorRGB[3]))
				spinHighlightCid(curCid)
			end)
			playUiSound("rbxassetid://9114057128", 0.16, 0.9 + step * 0.025)
			task.wait(intervals[step] or 0.32)
		end

		local winCol = Color3.fromRGB(winDef.ColorRGB[1], winDef.ColorRGB[2], winDef.ColorRGB[3])
		batch(function()
			spinHighlightCid(nil)
			spinWinnerCid(targetId)
			rollPreviewImgId(winDef.PortraitImage)
			rollPreviewStrokeCol(winCol)
			resultBannerCol(winCol)
			if data.IsNew then
				resultBannerText(string.format("UNLOCKED [%s] %s! (AUTO-EQUIPPED)", string.upper(winDef.Rarity), winDef.Name))
			else
				resultBannerText(string.format("%s DUPE -> SKILL LV.%d (+%d SCRAP REFUND)", winDef.Name, data.SkillLevel, data.RefundScrap))
			end
			isRollingClass(false)
		end)
		if data.IsNew then
			showToast("NEW CLASS UNLOCKED: " .. winDef.Name .. "!", false)
			playUiSound("rbxassetid://6586979979", 0.28, 1.05)
		else
			showToast(string.format("DUPLICATE %s -> +%d SCRAP!", winDef.Name, data.RefundScrap), false)
			playUiSound("rbxassetid://134602992766192", 0.25, 1.0)
		end
		task.delay(0.45, function()
			spinWinnerCid(nil)
		end)
	end)

	local podsConn = Network.PodsSnapshot.listen(function(snapshot)
		latestPods(snapshot)
	end)
	local notifyConn = Network.LobbyNotify.listen(function(data)
		showToast(data.message, data.isError)
	end)

	local inputConn = UserInputService.InputBegan:Connect(function(input: InputObject, gp: boolean)
		if gp then
			return
		end
		if input.KeyCode == Enum.KeyCode.G then
			activeModal(if activeModal() == "Class" then "None" else "Class")
		elseif input.KeyCode == Enum.KeyCode.F then
			if activeModal() == "Armory" and armoryTab() == "Gacha" then
				activeModal("None")
			else
				armoryTab("Gacha")
				activeModal("Armory")
			end
		elseif input.KeyCode == Enum.KeyCode.B then
			if activeModal() == "Armory" and armoryTab() == "Shop" then
				activeModal("None")
			else
				armoryTab("Shop")
				activeModal("Armory")
			end
		elseif input.KeyCode == Enum.KeyCode.Escape then
			if activeModal() ~= "None" then
				activeModal("None")
			end
		elseif input.KeyCode == Enum.KeyCode.E then
			local lw = workspace:FindFirstChild("LobbyWorld")
			local hrp = localPlayer.Character and localPlayer.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if not lw or not hrp then
				return
			end
			local cs = lw:FindFirstChild("ClassStation")
			local cBooth = cs and cs:FindFirstChild("BoothBody") :: BasePart?
			if cBooth and (hrp.Position - cBooth.Position).Magnitude <= 14 then
				activeModal("Class")
				return
			end
			local fs = lw:FindFirstChild("FistStation")
			local fBooth = fs and fs:FindFirstChild("BoothBody") :: BasePart?
			if fBooth and (hrp.Position - fBooth.Position).Magnitude <= 14 then
				armoryTab("Gacha")
				activeModal("Armory")
			end
		end
	end)

	-- Connect Station Prompts & Pod Proximity Scanner
	local alive = true
	task.defer(function()
		local lw = workspace:WaitForChild("LobbyWorld", 10)
		if not lw or not alive then
			return
		end
		local cs = lw:FindFirstChild("ClassStation") or lw:WaitForChild("ClassStation", 10)
		local cPrompt = cs and cs:FindFirstChildWhichIsA("ProximityPrompt", true)
		if cPrompt and cPrompt:IsA("ProximityPrompt") then
			cPrompt.Triggered:Connect(function()
				activeModal("Class")
			end)
		end
		local fs = lw:FindFirstChild("FistStation") or lw:WaitForChild("FistStation", 10)
		local fPrompt = fs and fs:FindFirstChildWhichIsA("ProximityPrompt", true)
		if fPrompt and fPrompt:IsA("ProximityPrompt") then
			fPrompt.Triggered:Connect(function()
				armoryTab("Gacha")
				activeModal("Armory")
			end)
		end
	end)

	task.defer(function()
		local lw = workspace:WaitForChild("LobbyWorld", 10)
		local podsFolder = lw and lw:WaitForChild("PartyPods", 10)
		if not podsFolder then
			return
		end
		while alive do
			task.wait(0.25)
			if not alive then
				return
			end
			local foundId: number? = nil
			local char = localPlayer.Character
			local hrp = if char then char:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
			if hrp and not getMyPod() then
				for _, podModel in podsFolder:GetChildren() do
					local id = podModel:GetAttribute("PodId") :: number?
					local pad = podModel:FindFirstChild("Pad") :: BasePart?
					if id and pad then
						local isEmpty = false
						for _, snap in ipairs(latestPods()) do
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
			if foundId ~= nearEmptyPodId() then
				nearEmptyPodId(foundId)
			end
		end
	end)

	cleanup(function()
		alive = false
		rolledConn()
		podsConn()
		notifyConn()
		inputConn:Disconnect()
		if rollTimeoutThread then
			task.cancel(rollTimeoutThread)
		end
	end)

	return create("ScreenGui")({
		Name = "LobbyHUD",
		DisplayOrder = 10,
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,

		-- 1. Top-Center DISPATCH / SOLO DROP
		LobbyVideTheme.TerminalPanel({
			Name = "PlayCard",
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, 12),
			Size = UDim2.fromOffset(374, 62),
			ZIndex = 4,
			Scale = vpState.HudScale,
			StrokeColor = C.Gold,
			BgColor = C.Bg,
			BgTransparency = 0.12,
			Scanlines = 6,
			CornerTicks = 4,
			Children = {
				LobbyVideTheme.TerminalButton({
					Name = "PlaySoloButton",
					Position = UDim2.fromOffset(10, 10),
					Size = UDim2.fromOffset(158, 42),
					ZIndex = 4,
					BackgroundColor3 = C.Mint,
					StrokeColor = C.Cream,
					Activated = function()
						Network.QuickPlayTeleport.send(nil)
					end,
					Children = {
						LobbyVideTheme.PixelIcon({
							Image = LobbyVideTheme.Icons.Turbo,
							Size = 24,
							AnchorPoint = Vector2.new(0, 0.5),
							Position = UDim2.new(0, 8, 0.5, 0),
							ImageColor3 = C.Ink,
							ZIndex = 5,
						}),
						create("TextLabel")({
							Position = UDim2.fromOffset(36, 0),
							Size = UDim2.new(1, -40, 1, 0),
							BackgroundTransparency = 1,
							Font = LobbyVideTheme.Fonts.Pixel,
							TextSize = 14,
							TextXAlignment = Enum.TextXAlignment.Left,
							TextColor3 = C.Ink,
							Text = "SOLO DROP",
							ZIndex = 5,
						}),
					},
				}),
				create("TextLabel")({
					Position = UDim2.fromOffset(176, 8),
					Size = UDim2.new(1, -184, 1, -16),
					BackgroundTransparency = 1,
					Font = LobbyVideTheme.Fonts.Mono,
					TextSize = 12,
					TextWrapped = true,
					TextXAlignment = Enum.TextXAlignment.Left,
					TextColor3 = function()
						local myPod = getMyPod()
						if myPod then
							return if myPod.State == "Launching" then C.Mint else C.Gold
						end
						return C.Cream
					end,
					Text = function()
						local myPod = getMyPod()
						if myPod then
							if myPod.State == "Launching" then
								return string.format("BAY_0%d LAUNCHING!\nENTERING SECTOR...", myPod.Id)
							end
							local cnt = if typeof(myPod.MemberUserIds) == "table" then #myPod.MemberUserIds else 1
							return string.format(
								"IN BAY_0%d [%d/%d]\n%s",
								myPod.Id,
								cnt,
								myPod.MaxPlayers or 4,
								if myPod.Paused then "TIMER PAUSED" else string.format("DISPATCH T-%ds", tonumber(myPod.TimeLeft) or 0)
							)
						end
						return "PRESS [E] AT BAY 01-04\nOR CLICK SOLO DROP"
					end,
					ZIndex = 4,
				}),
			},
		}),

		-- 2. Top-Right Operator Stats Card
		LobbyVideTheme.TerminalPanel({
			Name = "StatsCard",
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -18, 0, 64),
			Size = UDim2.fromOffset(274, 114),
			Scale = vpState.HudScale,
			StrokeColor = C.Border,
			BgColor = C.Bg,
			BgTransparency = 0.12,
			Scanlines = 8,
			CornerTicks = 4,
			HeaderTitle = "> SYS // OPERATOR_LOG",
			HeaderHeight = 22,
			Children = {
				LobbyVideTheme.PixelIcon({
					Image = LobbyVideTheme.Icons.Scrap,
					Size = 22,
					Position = UDim2.fromOffset(10, 28),
					ZIndex = 5,
				}),
				create("TextLabel")({
					Position = UDim2.fromOffset(38, 27),
					Size = UDim2.new(1, -48, 0, 24),
					BackgroundTransparency = 1,
					Font = LobbyVideTheme.Fonts.Pixel,
					TextSize = 17,
					TextXAlignment = Enum.TextXAlignment.Left,
					TextColor3 = C.Gold,
					Text = function()
						return string.format("SCRAP: %d", tonumber(scrapAttr()) or 0)
					end,
					ZIndex = 4,
				}),
				LobbyVideTheme.PixelIcon({
					Image = function()
						return LobbyConfig.CLASSES[getEquippedClass()].PortraitImage
					end,
					Size = 22,
					Position = UDim2.fromOffset(10, 55),
					ZIndex = 5,
				}),
				create("TextLabel")({
					Position = UDim2.fromOffset(38, 55),
					Size = UDim2.new(1, -48, 0, 22),
					BackgroundTransparency = 1,
					Font = LobbyVideTheme.Fonts.Mono,
					TextSize = 13,
					TextXAlignment = Enum.TextXAlignment.Left,
					TextColor3 = C.Cyan,
					Text = function()
						local eq = getEquippedClass()
						local lv = tonumber(classSkillAttrs[eq]()) or 1
						return string.format("CLASS: %s [LV.%d]", string.upper(eq), lv)
					end,
					ZIndex = 4,
				}),
				LobbyVideTheme.PixelIcon({
					Image = LobbyVideTheme.Icons.Power,
					Size = 20,
					Position = UDim2.fromOffset(11, 82),
					ImageColor3 = function()
						local eqSkin = tostring(eqSkinAttr() or FistSkinConfig.DEFAULT_SKIN)
						local skinDef = FistSkinConfig.SKINS[eqSkin :: FistSkinConfig.FistSkinId] or FistSkinConfig.SKINS[FistSkinConfig.DEFAULT_SKIN]
						return Color3.fromRGB(skinDef.AccentRGB[1], skinDef.AccentRGB[2], skinDef.AccentRGB[3])
					end,
					ZIndex = 5,
				}),
				create("TextLabel")({
					Position = UDim2.fromOffset(38, 81),
					Size = UDim2.new(1, -48, 0, 22),
					BackgroundTransparency = 1,
					Font = LobbyVideTheme.Fonts.Mono,
					TextSize = 12,
					TextXAlignment = Enum.TextXAlignment.Left,
					TextColor3 = C.Mint,
					Text = function()
						local eqSkin = tostring(eqSkinAttr() or FistSkinConfig.DEFAULT_SKIN)
						local skinDef = FistSkinConfig.SKINS[eqSkin :: FistSkinConfig.FistSkinId] or FistSkinConfig.SKINS[FistSkinConfig.DEFAULT_SKIN]
						return string.format("SKIN: %s", skinDef.Name)
					end,
					ZIndex = 4,
				}),
			},
		}),

		-- 3. Left-Edge Side Dock
		create("Frame")({
			Name = "SideMenuDock",
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 14, 0.5, 24),
			Size = UDim2.fromOffset(76, 242),
			BackgroundTransparency = 1,
			ZIndex = 10,
			create("UIScale")({ Scale = vpState.HudScale }),
			create("UIListLayout")({
				FillDirection = Enum.FillDirection.Vertical,
				Padding = UDim.new(0, 10),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
			makeSideTile(
				"OpenGachaButton",
				1,
				Color3.fromRGB(58, 42, 16),
				C.Gold,
				function()
					return LobbyConfig.CLASSES[getEquippedClass()].PortraitImage
				end,
				"CLASS",
				"[G]",
				function()
					activeModal(if activeModal() == "Class" then "None" else "Class")
				end
			),
			makeSideTile(
				"OpenFistGachaButton",
				2,
				Color3.fromRGB(24, 58, 44),
				C.Mint,
				LobbyVideTheme.Icons.Power,
				"SKINS",
				"[F]",
				function()
					if activeModal() == "Armory" and armoryTab() == "Gacha" then
						activeModal("None")
					else
						armoryTab("Gacha")
						activeModal("Armory")
					end
				end
			),
			makeSideTile(
				"OpenShopButton",
				3,
				Color3.fromRGB(132, 28, 86),
				Color3.fromRGB(255, 118, 198),
				LobbyVideTheme.Icons.Cash,
				"SHOP",
				"[B]",
				function()
					if activeModal() == "Armory" and armoryTab() == "Shop" then
						activeModal("None")
					else
						armoryTab("Shop")
						activeModal("Armory")
					end
				end
			),
		}),

		-- 4. Toast Banner
		LobbyVideTheme.TerminalPanel({
			Name = "ToastBanner",
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, 84),
			Size = UDim2.fromOffset(420, 34),
			Visible = toastVisible,
			ZIndex = 20,
			StrokeColor = function()
				return if toastIsError() then C.Alert else C.Mint
			end,
			BgColor = C.Bg,
			BgTransparency = 0.04,
			Children = {
				create("TextLabel")({
					Size = UDim2.fromScale(1, 1),
					BackgroundTransparency = 1,
					Font = LobbyVideTheme.Fonts.Mono,
					TextSize = 14,
					TextColor3 = function()
						return if toastIsError() then C.Alert else C.Cream
					end,
					Text = toastMsg,
					ZIndex = 21,
				}),
			},
		}),

		-- 5. Class Gacha Modal
		LobbyVideTheme.TerminalPanel({
			Name = "ClassGachaModal",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(680, 510),
			Visible = function()
				return activeModal() == "Class"
			end,
			ZIndex = 15,
			Scale = vpState.ModalScale,
			StrokeColor = C.Gold,
			BgColor = C.Bg,
			BgTransparency = 0.08,
			Scanlines = 24,
			CornerTicks = 5,
			HeaderTitle = "> CAPSULE // CLASS_SYNTH_TERM",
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
					Activated = function()
						activeModal("None")
					end,
				}),
			},
			Children = {
				action(function(inst: Instance)
					classModalRef = inst :: Frame
				end),
				create("TextLabel")({
					Position = UDim2.fromOffset(16, 36),
					Size = UDim2.new(1, -32, 0, 22),
					BackgroundTransparency = 1,
					Font = LobbyVideTheme.Fonts.Mono,
					TextSize = 13,
					TextXAlignment = Enum.TextXAlignment.Left,
					TextColor3 = C.Cyan,
					Text = string.format(
						"ODDS: FIGHTER %.0f%% (COMMON)  |  BLACKHOLE %.0f%% (EPIC)  |  GOJO %.0f%% (MYTHIC)",
						LobbyConfig.GetOddsPercent("Fighter"),
						LobbyConfig.GetOddsPercent("Blackhole"),
						LobbyConfig.GetOddsPercent("Gojo")
					),
					ZIndex = 16,
				}),
				create("TextLabel")({
					Position = UDim2.fromOffset(16, 60),
					Size = UDim2.new(1, -32, 0, 20),
					BackgroundTransparency = 1,
					Font = LobbyVideTheme.Fonts.Mono,
					TextSize = 13,
					TextXAlignment = Enum.TextXAlignment.Left,
					TextColor3 = C.Gold,
					Text = function()
						return string.format("MYTHIC PITY: %d / %d  (EPIC+ AT %d)", tonumber(pityAttr()) or 0, LobbyConfig.PITY_MYTHIC, LobbyConfig.PITY_EPIC)
					end,
					ZIndex = 16,
				}),
				LobbyVideTheme.TerminalButton({
					Position = UDim2.fromOffset(16, 88),
					Size = UDim2.fromOffset(238, 66),
					BackgroundColor3 = function()
						return if isRollingClass() then C.Amber else C.Mint
					end,
					StrokeColor = C.Ink,
					ZIndex = 16,
					Activated = triggerRollClass,
					Children = {
						LobbyVideTheme.PixelIcon({
							Image = LobbyVideTheme.Icons.Scrap,
							Size = 28,
							AnchorPoint = Vector2.new(0, 0.5),
							Position = UDim2.new(0, 12, 0.5, 0),
							ZIndex = 17,
						}),
						create("TextLabel")({
							Position = UDim2.fromOffset(46, 0),
							Size = UDim2.new(1, -54, 1, 0),
							BackgroundTransparency = 1,
							Font = LobbyVideTheme.Fonts.Pixel,
							TextSize = 15,
							TextWrapped = true,
							TextColor3 = C.Ink,
							Text = function()
								return if isRollingClass() then "ROLLING..." else string.format("ROLL CLASS\n(%d SCRAP)", LobbyConfig.ROLL_COST)
							end,
							ZIndex = 17,
						}),
					},
				}),
				LobbyVideTheme.TerminalPanel({
					Name = "RollPreviewBox",
					Position = UDim2.fromOffset(266, 88),
					Size = UDim2.fromOffset(66, 66),
					ZIndex = 16,
					StrokeColor = rollPreviewStrokeCol,
					BgColor = C.Ink,
					BgTransparency = 0,
					Children = {
						LobbyVideTheme.PixelIcon({
							Image = rollPreviewImgId,
							Position = UDim2.fromOffset(3, 3),
							Size = UDim2.new(1, -6, 1, -6),
							ZIndex = 17,
						}),
					},
				}),
				LobbyVideTheme.TerminalPanel({
					Position = UDim2.fromOffset(344, 88),
					Size = UDim2.new(1, -360, 0, 66),
					ZIndex = 16,
					StrokeColor = C.Border,
					BgColor = C.Track,
					BgTransparency = 0.1,
					Children = {
						create("TextLabel")({
							Size = UDim2.fromScale(1, 1),
							BackgroundTransparency = 1,
							Font = LobbyVideTheme.Fonts.Mono,
							TextSize = 14,
							TextWrapped = true,
							TextColor3 = resultBannerCol,
							Text = resultBannerText,
							ZIndex = 17,
						}),
					},
				}),
				create("Frame")({
					Position = UDim2.fromOffset(16, 168),
					Size = UDim2.new(1, -32, 1, -184),
					BackgroundTransparency = 1,
					ZIndex = 16,
					create("UIListLayout")({
						FillDirection = Enum.FillDirection.Horizontal,
						Padding = UDim.new(0, 12),
						SortOrder = Enum.SortOrder.LayoutOrder,
					}),
					table.unpack(classCards),
				}),
			},
		}),

		-- 6. Armory Modal (Skins + Shop + Gamepasses)
		armoryModalInst,

		-- 7. Pod Control Panel
		LobbyVideTheme.TerminalPanel({
			Name = "PodControlPanel",
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -18),
			Size = function()
				local myPod = getMyPod()
				if myPod then
					local isHost = (myPod.HostUserId == localPlayer.UserId)
					return UDim2.fromOffset(if isHost then 514 else 360, 118)
				end
				return UDim2.fromOffset(390, 110)
			end,
			Visible = function()
				if activeModal() ~= "None" then
					return false
				end
				return getMyPod() ~= nil or nearEmptyPodId() ~= nil
			end,
			ZIndex = 12,
			Scale = vpState.HudScale,
			StrokeColor = C.Gold,
			BgColor = C.Bg,
			BgTransparency = 0.10,
			Scanlines = 10,
			CornerTicks = 4,
			HeaderTitle = function()
				local myPod = getMyPod()
				if myPod then
					local statusWord = if myPod.State == "Launching"
						then "LAUNCHING!"
						elseif myPod.Paused then "PAUSED"
						else string.format("%ds", tonumber(myPod.TimeLeft) or 0)
					return string.format(
						"> BAY_0%d // @%s [%d/%d] [%s]",
						myPod.Id,
						string.upper(tostring(myPod.HostName or "HOST")),
						if typeof(myPod.MemberUserIds) == "table" then #myPod.MemberUserIds else 1,
						myPod.MaxPlayers or 4,
						statusWord
					)
				end
				return string.format("> BAY_0%d // IDLE_SLOT", nearEmptyPodId() or 1)
			end,
			HeaderHeight = 24,
			Children = {
				create("TextLabel")({
					Position = UDim2.fromOffset(12, 30),
					Size = UDim2.new(1, -24, 0, 30),
					BackgroundTransparency = 1,
					Font = LobbyVideTheme.Fonts.Mono,
					TextSize = 13,
					TextWrapped = true,
					TextXAlignment = Enum.TextXAlignment.Left,
					TextColor3 = C.Cream,
					Text = function()
						local myPod = getMyPod()
						if myPod then
							local namesStr = if typeof(myPod.MemberNames) == "table" then table.concat(myPod.MemberNames, "  |  ") else ""
							return string.format(
								"SQUAD: %s\n%s",
								namesStr,
								if myPod.FriendsOnly then "ACCESS: FRIENDS ONLY (WALK IN FRAME)" else "ACCESS: OPEN TO ALL (FRIENDS WALK IN FRAME!)"
							)
						end
						return "PRESS [E] OR CLICK BUTTON TO INITIALIZE SQUAD BAY"
					end,
					ZIndex = 13,
				}),
				create("Frame")({
					Position = UDim2.fromOffset(12, 66),
					Size = UDim2.new(1, -24, 0, 40),
					BackgroundTransparency = 1,
					ZIndex = 13,
					create("UIListLayout")({
						FillDirection = Enum.FillDirection.Horizontal,
						Padding = UDim.new(0, 8),
						SortOrder = Enum.SortOrder.LayoutOrder,
					}),
					LobbyVideTheme.TerminalButton({
						Name = "CreateBtn",
						LayoutOrder = 1,
						Size = UDim2.fromOffset(210, 38),
						BackgroundColor3 = C.Mint,
						Text = function()
							return string.format("[E] INIT BAY_0%d", nearEmptyPodId() or 1)
						end,
						Visible = function()
							return getMyPod() == nil and nearEmptyPodId() ~= nil
						end,
						ZIndex = 14,
						Activated = function()
							local pid = nearEmptyPodId()
							if pid then
								Network.PodAction.send({ action = "Create", podId = pid })
							end
						end,
					}),
					LobbyVideTheme.TerminalButton({
						Name = "LaunchBtn",
						LayoutOrder = 2,
						Size = UDim2.fromOffset(114, 38),
						BackgroundColor3 = C.Mint,
						Text = "LAUNCH!",
						Visible = function()
							local myPod = getMyPod()
							return myPod ~= nil and myPod.HostUserId == localPlayer.UserId and myPod.State == "Open"
						end,
						ZIndex = 14,
						Activated = function()
							Network.PodAction.send({ action = "Launch" })
						end,
					}),
					LobbyVideTheme.TerminalButton({
						Name = "MaxBtn",
						LayoutOrder = 3,
						Size = UDim2.fromOffset(86, 38),
						BackgroundColor3 = C.Cyan,
						Text = function()
							local myPod = getMyPod()
							return string.format("MAX: %dP", if myPod then (myPod.MaxPlayers or 4) else 4)
						end,
						Visible = function()
							local myPod = getMyPod()
							return myPod ~= nil and myPod.HostUserId == localPlayer.UserId and myPod.State == "Open"
						end,
						ZIndex = 14,
						Activated = function()
							Network.PodAction.send({ action = "CycleMaxPlayers" })
						end,
					}),
					LobbyVideTheme.TerminalButton({
						Name = "AccessBtn",
						LayoutOrder = 4,
						Size = UDim2.fromOffset(108, 38),
						BackgroundColor3 = function()
							local myPod = getMyPod()
							return if myPod and myPod.FriendsOnly then C.Gold else C.Cyan
						end,
						Text = function()
							local myPod = getMyPod()
							return if myPod and myPod.FriendsOnly then "FRIENDS ONLY" else "ALL WELCOME"
						end,
						Visible = function()
							local myPod = getMyPod()
							return myPod ~= nil and myPod.HostUserId == localPlayer.UserId and myPod.State == "Open"
						end,
						ZIndex = 14,
						Activated = function()
							Network.PodAction.send({ action = "ToggleFriendsOnly" })
						end,
					}),
					LobbyVideTheme.TerminalButton({
						Name = "PauseBtn",
						LayoutOrder = 5,
						Size = UDim2.fromOffset(76, 38),
						BackgroundColor3 = function()
							local myPod = getMyPod()
							return if myPod and myPod.Paused then C.Gold else C.Bezel
						end,
						TextColor3 = function()
							local myPod = getMyPod()
							return if myPod and myPod.Paused then C.Ink else C.Cream
						end,
						Text = function()
							local myPod = getMyPod()
							return if myPod and myPod.Paused then "RESUME" else "PAUSE"
						end,
						Visible = function()
							local myPod = getMyPod()
							return myPod ~= nil and myPod.HostUserId == localPlayer.UserId and myPod.State == "Open"
						end,
						ZIndex = 14,
						Activated = function()
							Network.PodAction.send({ action = "TogglePaused" })
						end,
					}),
					LobbyVideTheme.TerminalButton({
						Name = "LeaveBtn",
						LayoutOrder = 6,
						Size = UDim2.fromOffset(70, 38),
						BackgroundColor3 = C.Alert,
						TextColor3 = C.Cream,
						Text = "LEAVE",
						Visible = function()
							local myPod = getMyPod()
							return myPod ~= nil and myPod.State == "Open"
						end,
						ZIndex = 14,
						Activated = function()
							Network.PodAction.send({ action = "Leave" })
						end,
					}),
				}),
			},
		}),
	})
end, playerGui)

while ReplicatedStorage:GetAttribute("LobbyNetworkReady") ~= true do
	ReplicatedStorage:GetAttributeChangedSignal("LobbyNetworkReady"):Wait()
end
Network.ClientReady.send(nil)
