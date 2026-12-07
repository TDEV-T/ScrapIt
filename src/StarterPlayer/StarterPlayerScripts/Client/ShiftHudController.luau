--!strict
-- Retro CRT Shift Contracts (Quests) tracker & Break Combo / Overdrive bar.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Network = require(Shared:WaitForChild("Network"))
local RetroTheme = require(Shared:WaitForChild("RetroTheme"))
local ScrapLoopMath = require(Shared:WaitForChild("ScrapLoopMath"))

local SfxPlayer = require(script.Parent:WaitForChild("SfxPlayer"))

local ShiftHudController = {}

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

function ShiftHudController.Init()
	local localPlayer = Players.LocalPlayer
	local playerGui = localPlayer:WaitForChild("PlayerGui")
	local isTouch = computeIsTouch()
	local C = RetroTheme.Colors

	local gui = Instance.new("ScreenGui")
	gui.Name = "ShiftHud"
	gui.DisplayOrder = 9
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.Parent = playerGui

	-- 1. Top-Center Overdrive / Combo Strip (visible when combo >= 2 or Overdrive active)
	local odPanel = Instance.new("Frame")
	odPanel.Name = "OverdriveBar"
	odPanel.AnchorPoint = Vector2.new(0.5, 0)
	odPanel.Position = UDim2.new(0.5, 0, 0, 78)
	odPanel.Size = UDim2.fromOffset(310, 32)
	odPanel.Visible = false
	odPanel.ZIndex = 5
	odPanel.Parent = gui
	RetroTheme.StylePanel(odPanel, C.Overdrive, C.Bg, 0.10)
	RetroTheme.AddCornerTicks(odPanel, C.Flash, 3)

	local odScale = Instance.new("UIScale")
	odScale.Parent = odPanel

	local odLabel = Instance.new("TextLabel")
	odLabel.Size = UDim2.new(1, -12, 0, 18)
	odLabel.Position = UDim2.fromOffset(6, 2)
	odLabel.BackgroundTransparency = 1
	odLabel.Font = RetroTheme.Fonts.Pixel
	odLabel.TextSize = 13
	odLabel.TextColor3 = C.Bright
	odLabel.Text = "COMBO x2"
	odLabel.ZIndex = 6
	odLabel.Parent = odPanel

	local odTrack = Instance.new("Frame")
	odTrack.Position = UDim2.fromOffset(6, 22)
	odTrack.Size = UDim2.new(1, -12, 0, 6)
	odTrack.BackgroundColor3 = C.Track
	odTrack.BorderSizePixel = 0
	odTrack.ZIndex = 6
	odTrack.Parent = odPanel

	local odFill = Instance.new("Frame")
	odFill.Size = UDim2.fromScale(0, 1)
	odFill.BackgroundColor3 = C.Overdrive
	odFill.BorderSizePixel = 0
	odFill.ZIndex = 7
	odFill.Parent = odTrack

	-- 2. Shift Contracts (Quests) Panel (top-left on desktop, collapsible via [J] or button)
	local questPos = UDim2.fromOffset(20, 66)
	local questPanel = Instance.new("Frame")
	questPanel.Name = "ShiftContractsPanel"
	questPanel.Position = questPos
	questPanel.Size = UDim2.fromOffset(276, 114)
	questPanel.Visible = not isTouch
	questPanel.ZIndex = 6
	questPanel.Parent = gui
	RetroTheme.StylePanel(questPanel, C.Dim, C.Bg, 0.08)
	RetroTheme.AddCornerTicks(questPanel, C.Amber, 3)
	RetroTheme.AddScanlines(questPanel, 12, 0.87)

	local questScale = Instance.new("UIScale")
	questScale.Parent = questPanel

	local questHeader = RetroTheme.AddHeaderSlab(questPanel, if isTouch then "> CONTRACTS" else "> CONTRACTS // [J]", 20)
	questHeader.TextSize = 12

	local toggleQuestBtn = Instance.new("TextButton")
	toggleQuestBtn.Name = "QuestTogglePill"
	toggleQuestBtn.Position = questPos
	toggleQuestBtn.Size = UDim2.fromOffset(if isTouch then 132 else 144, if isTouch then 50 else 24)
	toggleQuestBtn.BackgroundColor3 = C.Bg
	toggleQuestBtn.BorderSizePixel = 0
	toggleQuestBtn.Font = RetroTheme.Fonts.Mono
	toggleQuestBtn.TextSize = 12
	toggleQuestBtn.TextColor3 = C.Amber
	toggleQuestBtn.Text = if isTouch then "> CONTRACTS" else "> [J] CONTRACTS"
	toggleQuestBtn.Visible = isTouch
	toggleQuestBtn.ZIndex = 7
	toggleQuestBtn.Parent = gui
	RetroTheme.StylePanel(toggleQuestBtn, C.Amber, C.Bg, 0.14)

	local toggleQuestScale = Instance.new("UIScale")
	toggleQuestScale.Parent = toggleQuestBtn

	local closeQuestBtn = Instance.new("TextButton")
	closeQuestBtn.AnchorPoint = Vector2.new(1, 0)
	closeQuestBtn.Position = UDim2.fromScale(1, 0)
	closeQuestBtn.Size = UDim2.fromOffset(if isTouch then 44 else 28, if isTouch then 24 else 20)
	closeQuestBtn.BackgroundColor3 = C.Ink
	closeQuestBtn.BorderSizePixel = 0
	closeQuestBtn.Font = RetroTheme.Fonts.Mono
	closeQuestBtn.TextSize = 12
	closeQuestBtn.TextColor3 = C.Bright
	closeQuestBtn.Text = "[X]"
	closeQuestBtn.ZIndex = 8
	closeQuestBtn.Parent = questPanel

	local questRows: { TextLabel } = {}
	for i = 1, 3 do
		local lbl = Instance.new("TextLabel")
		lbl.Name = "QuestRow_" .. tostring(i)
		lbl.Position = UDim2.fromOffset(8, 24 + (i - 1) * 28)
		lbl.Size = UDim2.new(1, -16, 0, 26)
		lbl.BackgroundTransparency = 1
		lbl.Font = RetroTheme.Fonts.Mono
		lbl.TextSize = 12
		lbl.TextXAlignment = Enum.TextXAlignment.Left
		lbl.TextColor3 = C.Bright
		lbl.Text = "> LOADING CONTRACT..."
		lbl.ZIndex = 7
		lbl.Parent = questPanel
		table.insert(questRows, lbl)
	end

	local questsOpen = not isTouch
	local function setQuestsOpen(open: boolean)
		questsOpen = open
		questPanel.Visible = open
		toggleQuestBtn.Visible = not open
	end

	closeQuestBtn.Activated:Connect(function()
		SfxPlayer.Play("UiClick")
		setQuestsOpen(false)
	end)
	toggleQuestBtn.Activated:Connect(function()
		SfxPlayer.Play("UiClick")
		setQuestsOpen(true)
	end)
	UserInputService.InputBegan:Connect(function(input: InputObject, gp: boolean)
		if gp then
			return
		end
		if input.KeyCode == Enum.KeyCode.J then
			setQuestsOpen(not questsOpen)
		end
	end)

	local function renderQuests(list: { any })
		local doneCount = 0
		for i = 1, 3 do
			local q = list[i]
			local lbl = questRows[i]
			if q and lbl then
				local title = tostring(q.Title or "TASK")
				local prog = tonumber(q.Progress) or 0
				local target = tonumber(q.Target) or 1
				local reward = tonumber(q.RewardCash) or 0
				local done = q.Completed == true
				if done then
					doneCount += 1
					lbl.TextColor3 = C.Cash
					lbl.Text = string.format("[OK] %s (+$%d)", title, reward)
				else
					lbl.TextColor3 = C.Bright
					lbl.Text = string.format("> %s [%d/%d] +$%d", title, prog, target, reward)
				end
			elseif lbl then
				lbl.Text = ""
			end
		end
		questHeader.Text = if isTouch
			then string.format("> CONTRACTS (%d/3)", doneCount)
			else string.format("> CONTRACTS (%d/3) [J]", doneCount)
		toggleQuestBtn.Text = if isTouch
			then string.format("> CONTRACTS (%d/3)", doneCount)
			else string.format("> [J] CONTRACTS (%d/3)", doneCount)
	end

	Network.QuestUpdated.listen(function(data)
		local list = data.quests
		local completedTitle = data.completedTitle
		local completedCash = data.completedCash
			if typeof(list) == "table" then
				renderQuests(list :: { any })
			end
			if typeof(completedTitle) == "string" and typeof(completedCash) == "number" then
				SfxPlayer.Play("UpgradeBuy", 1.12, 0.95)
				RetroTheme.PlayGlitchPulse(questPanel, C.Cash)
			end
		end)

	local currentCombo = 0
	local overdriveUntil = 0
	local lastComboTime = 0

	Network.OverdriveUpdated.listen(function(data)
		local combo = data.combo
		local untilTime = data.untilTime
		if typeof(combo) == "number" then
			currentCombo = combo
			lastComboTime = workspace:GetServerTimeNow()
		end
		if typeof(untilTime) == "number" then
			local wasActive = overdriveUntil > workspace:GetServerTimeNow()
			overdriveUntil = untilTime
			if not wasActive and untilTime > workspace:GetServerTimeNow() then
				SfxPlayer.Play("CompactorFull", 1.15, 0.85)
				RetroTheme.PlayGlitchPulse(odPanel, C.Flash)
			end
		end
	end)

	local function updateLayout()
		isTouch = computeIsTouch()
		local cam = workspace.CurrentCamera
		local vp = if cam then cam.ViewportSize else Vector2.new(1280, 720)
		local compact = isTouch or vp.X < 920
		local tlInset = GuiService:GetGuiInset()
		local topSafeY = math.max(52, tlInset.Y + 4)

		local sc = if compact
			then math.clamp(math.min(vp.X / 900, vp.Y / 430), 0.72, 0.94)
			else math.clamp(math.min(vp.X / 1180, vp.Y / 640), 0.72, 1.0)
		odScale.Scale = sc
		questScale.Scale = sc
		toggleQuestScale.Scale = sc

		if compact then
			odPanel.Position = UDim2.new(0.5, 0, 0, math.ceil(6 + 48 * sc + 4))
			local qY = math.ceil(topSafeY + 54 * sc + 6)
			questPos = UDim2.fromOffset(10, qY)
			toggleQuestBtn.Size = UDim2.fromOffset(132, 50)
		else
			odPanel.Position = UDim2.new(0.5, 0, 0, 78)
			questPos = UDim2.fromOffset(20, 66)
			toggleQuestBtn.Size = UDim2.fromOffset(144, 24)
		end
		questPanel.Position = questPos
		toggleQuestBtn.Position = questPos
	end

	local vpConn: RBXScriptConnection? = nil
	local function hookViewport()
		if vpConn then
			vpConn:Disconnect()
			vpConn = nil
		end
		local cam = workspace.CurrentCamera
		if cam then
			vpConn = cam:GetPropertyChangedSignal("ViewportSize"):Connect(updateLayout)
		end
		updateLayout()
	end
	hookViewport()
	workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(hookViewport)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(updateLayout)

	RunService.RenderStepped:Connect(function()
		local now = workspace:GetServerTimeNow()
		local odLeft = overdriveUntil - now
		local comboActive = currentCombo >= 2 and (now - lastComboTime) <= ScrapLoopMath.COMBO_WINDOW_SEC

		if odLeft > 0 then
			odPanel.Visible = true
			odLabel.Text = string.format(
				"OVERDRIVE x%.1f! (+1 DMG | +SPD | %.1fs)",
				ScrapLoopMath.GetComboMultiplier(currentCombo),
				odLeft
			)
			odLabel.TextColor3 = C.Flash
			odFill.BackgroundColor3 = C.Overdrive
			odFill.Size = UDim2.fromScale(math.clamp(odLeft / ScrapLoopMath.OVERDRIVE_DURATION_SEC, 0, 1), 1)
		elseif comboActive then
			odPanel.Visible = true
			local pct = math.clamp(currentCombo / ScrapLoopMath.OVERDRIVE_THRESHOLD, 0, 1)
			odLabel.Text = string.format(
				"COMBO x%d -> OVERDRIVE (%d/%d)",
				currentCombo,
				currentCombo,
				ScrapLoopMath.OVERDRIVE_THRESHOLD
			)
			odLabel.TextColor3 = C.Bright
			odFill.BackgroundColor3 = C.Amber
			odFill.Size = UDim2.fromScale(pct, 1)
		else
			odPanel.Visible = false
		end
	end)
end

return ShiftHudController
