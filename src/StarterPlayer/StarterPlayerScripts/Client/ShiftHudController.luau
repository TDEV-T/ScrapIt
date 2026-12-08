--!strict
-- Declarative Vide Shift Contracts (Quests) HUD + Break Combo / Overdrive bar + World ContractBoard SurfaceGui.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Packages = ReplicatedStorage:WaitForChild("Packages")
local Vide = require(Packages:WaitForChild("vide"))
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Network = require(Shared:WaitForChild("Network"))
local ScrapLoopMath = require(Shared:WaitForChild("ScrapLoopMath"))
local VideTheme = require(Shared:WaitForChild("VideTheme"))

local SfxPlayer = require(script.Parent:WaitForChild("SfxPlayer"))

local cleanup = Vide.cleanup
local create = Vide.create
local derive = Vide.derive
local mount = Vide.mount
local source = Vide.source

local ShiftHudController = {}

type QuestRowData = {
	Text: string,
	Color: Color3,
}

local function formatQuestRow(q: any, C: typeof(VideTheme.Colors)): QuestRowData
	local title = tostring(q.Title or "TASK")
	local prog = tonumber(q.Progress) or 0
	local target = tonumber(q.Target) or 1
	local reward = tonumber(q.RewardCash) or 0
	if q.Completed == true then
		return { Text = string.format("[OK] %s (+$%d)", title, reward), Color = C.Cash }
	end
	return { Text = string.format("> %s [%d/%d] +$%d", title, prog, target, reward), Color = C.Bright }
end

function ShiftHudController.Init()
	local localPlayer = Players.LocalPlayer
	local playerGui = localPlayer:WaitForChild("PlayerGui")
	local C = VideTheme.Colors

	mount(function()
		local vp = VideTheme.useViewport()
		local questsOpen = source(not VideTheme.computeIsTouch())

		local questsList = source({} :: { any })
		local currentCombo = source(0)
		local overdriveUntil = source(0)
		local lastComboTime = source(0)
		local nowSec = source(workspace:GetServerTimeNow())

		local parsedQuests = derive(function()
			local list = questsList()
			local rows: { QuestRowData } = {}
			local doneCount = 0
			for i = 1, 3 do
				local q = list[i]
				if q then
					if q.Completed == true then
						doneCount += 1
					end
					rows[i] = formatQuestRow(q, C)
				else
					rows[i] = { Text = if #list == 0 and i == 1 then "> LOADING CONTRACT..." else "", Color = C.Bright }
				end
			end
			return { Rows = rows, DoneCount = doneCount }
		end)

		local odPanelRef = source(nil :: Frame?)
		local questPanelRef = source(nil :: Frame?)

		local odState = derive(function()
			local now = nowSec()
			local combo = currentCombo()
			local odUntil = overdriveUntil()
			local odLeft = odUntil - now
			local comboActive = combo >= 2 and (now - lastComboTime()) <= ScrapLoopMath.COMBO_WINDOW_SEC
			if odLeft > 0 then
				return {
					Visible = true,
					Text = string.format("OVERDRIVE x%.1f! (+1 DMG | +SPD | %.1fs)", ScrapLoopMath.GetComboMultiplier(combo), odLeft),
					Color = C.Flash,
					BarColor = C.Overdrive,
					Fill = math.clamp(odLeft / ScrapLoopMath.OVERDRIVE_DURATION_SEC, 0, 1),
				}
			elseif comboActive then
				return {
					Visible = true,
					Text = string.format("COMBO x%d -> OVERDRIVE (%d/%d)", combo, combo, ScrapLoopMath.OVERDRIVE_THRESHOLD),
					Color = C.Bright,
					BarColor = C.Amber,
					Fill = math.clamp(combo / ScrapLoopMath.OVERDRIVE_THRESHOLD, 0, 1),
				}
			end
			return { Visible = false, Text = "", Color = C.Bright, BarColor = C.Amber, Fill = 0 }
		end)

		local questPos = derive(function()
			if vp.Compact() then
				return UDim2.fromOffset(10, vp.TopSafeY())
			end
			return UDim2.fromOffset(20, 66)
		end)

		local function openContracts()
			SfxPlayer.Play("UiOpen", 1.0, 0.9)
			questsOpen(true)
		end

		local qNetConn = Network.QuestUpdated.listen(function(data)
			if typeof(data.quests) == "table" then
				questsList(data.quests :: { any })
			end
			if typeof(data.completedTitle) == "string" and typeof(data.completedCash) == "number" then
				SfxPlayer.Play("UpgradeBuy", 1.12, 0.95)
				local qp = questPanelRef()
				if qp and qp.Visible then
					VideTheme.PlayGlitchPulse(qp, C.Cash)
				end
			end
		end)

		local odNetConn = Network.OverdriveUpdated.listen(function(data)
			if typeof(data.combo) == "number" then
				currentCombo(data.combo)
				lastComboTime(workspace:GetServerTimeNow())
			end
			if typeof(data.untilTime) == "number" then
				local wasActive = overdriveUntil() > workspace:GetServerTimeNow()
				overdriveUntil(data.untilTime)
				local p = odPanelRef()
				if not wasActive and data.untilTime > workspace:GetServerTimeNow() and p then
					SfxPlayer.Play("CompactorFull", 1.15, 0.85)
					VideTheme.PlayGlitchPulse(p, C.Flash)
				end
			end
		end)

		local attrConn = localPlayer:GetAttributeChangedSignal("OpenContractsAt"):Connect(openContracts)
		local keyConn = UserInputService.InputBegan:Connect(function(input: InputObject, gp: boolean)
			if not gp and input.KeyCode == Enum.KeyCode.J then
				questsOpen(not questsOpen())
			end
		end)
		local stepConn = RunService.RenderStepped:Connect(function()
			nowSec(workspace:GetServerTimeNow())
		end)

		cleanup(function()
			qNetConn()
			odNetConn()
			attrConn:Disconnect()
			keyConn:Disconnect()
			stepConn:Disconnect()
		end)

		-- World ContractBoard 3D SurfaceGui mounted into workspace.ContractBoard.CB_BoardScreen
		task.spawn(function()
			local cb = workspace:WaitForChild("ContractBoard", 15)
			if not cb then return end
			local scr: Instance? = nil
			local promptInst: Instance? = nil
			for _ = 1, 40 do
				scr = cb:FindFirstChild("CB_BoardScreen", true)
				promptInst = cb:FindFirstChild("ContractBoardPrompt", true)
				if scr and scr:IsA("BasePart") and promptInst and promptInst:IsA("ProximityPrompt") then
					break
				end
				task.wait(0.25)
			end
			if scr and scr:IsA("BasePart") then
				for _, old in scr:GetChildren() do
					if old.Name == "ContractBoardSurface" then
						old:Destroy()
					end
				end
				mount(function()
					local rows: { any } = {}
					for i = 1, 3 do
						table.insert(
							rows,
							create "TextLabel" {
								Position = UDim2.fromScale(0.05, 0.25 + (i - 1) * 0.23),
								Size = UDim2.fromScale(0.90, 0.20),
								BackgroundTransparency = 1,
								Font = VideTheme.Fonts.Mono,
								TextScaled = true,
								TextXAlignment = Enum.TextXAlignment.Left,
								TextColor3 = function()
									return parsedQuests().Rows[i].Color
								end,
								Text = function()
									return parsedQuests().Rows[i].Text
								end,
							}
						)
					end
					return create "SurfaceGui" {
						Name = "ContractBoardSurface",
						Face = Enum.NormalId.Front,
						SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud,
						PixelsPerStud = 42,
						LightInfluence = 0.2,
						AlwaysOnTop = false,
						create "Frame" {
							Size = UDim2.fromScale(1, 1),
							BackgroundColor3 = C.Bg,
							BorderSizePixel = 0,
							create "TextLabel" {
								Size = UDim2.fromScale(1, 0.22),
								BackgroundColor3 = C.Amber,
								BorderSizePixel = 0,
								Font = VideTheme.Fonts.Pixel,
								TextScaled = true,
								TextColor3 = C.Ink,
								Text = function()
									return string.format("> CONTRACTS (%d/3)", parsedQuests().DoneCount)
								end,
							},
							rows,
						},
					}
				end, scr)

				local prompt = cb:FindFirstChild("ContractBoardPrompt", true)
				if prompt and prompt:IsA("ProximityPrompt") then
					prompt.Triggered:Connect(function(triggerPlr: Player)
						if triggerPlr == localPlayer then
							openContracts()
						end
					end)
				end
			end
		end)

		local odPanel = VideTheme.TerminalPanel {
			Name = "OverdriveBar",
			AnchorPoint = Vector2.new(0.5, 0),
			Position = function()
				if vp.Compact() then
					return UDim2.new(0.5, 0, 0, math.ceil(6 + 48 * vp.HudScale() + 4))
				end
				return UDim2.new(0.5, 0, 0, 78)
			end,
			Size = UDim2.fromOffset(310, 32),
			Visible = function()
				return odState().Visible
			end,
			StrokeColor = C.Overdrive,
			BgTransparency = 0.10,
			Scale = vp.HudScale,
			CornerTicks = 3,
			ZIndex = 5,
			Children = {
				create "TextLabel" {
					Size = UDim2.new(1, -12, 0, 18),
					Position = UDim2.fromOffset(6, 2),
					BackgroundTransparency = 1,
					Font = VideTheme.Fonts.Pixel,
					TextSize = 13,
					TextColor3 = function()
						return odState().Color
					end,
					Text = function()
						return odState().Text
					end,
					ZIndex = 6,
				},
				create "Frame" {
					Position = UDim2.fromOffset(6, 22),
					Size = UDim2.new(1, -12, 0, 6),
					BackgroundColor3 = C.Track,
					BorderSizePixel = 0,
					ZIndex = 6,
					create "Frame" {
						Size = function()
							return UDim2.fromScale(odState().Fill, 1)
						end,
						BackgroundColor3 = function()
							return odState().BarColor
						end,
						BorderSizePixel = 0,
						ZIndex = 7,
					},
				},
			},
		}
		odPanelRef(odPanel)

		local questRowsUI: { any } = {
			create "TextButton" {
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.fromScale(1, 0),
				Size = function()
					return if vp.IsTouch() then UDim2.fromOffset(44, 24) else UDim2.fromOffset(28, 20)
				end,
				BackgroundColor3 = C.Ink,
				BorderSizePixel = 0,
				Font = VideTheme.Fonts.Mono,
				TextSize = 12,
				TextColor3 = C.Bright,
				Text = "[X]",
				ZIndex = 8,
				Activated = function()
					SfxPlayer.Play("UiClick")
					questsOpen(false)
				end,
			},
		}
		for i = 1, 3 do
			table.insert(
				questRowsUI,
				create "TextLabel" {
					Name = "QuestRow_" .. tostring(i),
					Position = UDim2.fromOffset(8, 24 + (i - 1) * 28),
					Size = UDim2.new(1, -16, 0, 26),
					BackgroundTransparency = 1,
					Font = VideTheme.Fonts.Mono,
					TextSize = 12,
					TextXAlignment = Enum.TextXAlignment.Left,
					TextColor3 = function()
						return parsedQuests().Rows[i].Color
					end,
					Text = function()
						return parsedQuests().Rows[i].Text
					end,
					ZIndex = 7,
				}
			)
		end

		local questPanel = VideTheme.TerminalPanel {
			Name = "ShiftContractsPanel",
			Position = questPos,
			Size = UDim2.fromOffset(276, 114),
			Visible = questsOpen,
			StrokeColor = C.Dim,
			BgTransparency = 0.08,
			Scale = vp.HudScale,
			HeaderTitle = function()
				local done = parsedQuests().DoneCount
				return if vp.IsTouch()
					then string.format("> CONTRACTS (%d/3)", done)
					else string.format("> CONTRACTS (%d/3) [J]", done)
			end,
			HeaderHeight = 20,
			HeaderTextSize = 12,
			Scanlines = 10,
			CornerTicks = 3,
			ZIndex = 6,
			Children = questRowsUI,
		}
		questPanelRef(questPanel)

		local toggleQuestBtn = create "TextButton" {
			Name = "QuestTogglePill",
			Position = questPos,
			Size = function()
				return if vp.Compact() then UDim2.fromOffset(132, 50) else UDim2.fromOffset(144, 24)
			end,
			BackgroundColor3 = C.Bg,
			BackgroundTransparency = 0.14,
			BorderSizePixel = 0,
			Font = VideTheme.Fonts.Mono,
			TextSize = 12,
			TextColor3 = C.Amber,
			Text = function()
				return string.format("> [J] CONTRACTS (%d/3)", parsedQuests().DoneCount)
			end,
			Visible = function()
				return (not questsOpen()) and (not vp.IsTouch())
			end,
			ZIndex = 7,
			Activated = function()
				SfxPlayer.Play("UiClick")
				questsOpen(true)
			end,
			{
				VideTheme.BorderStroke(C.Amber, 2),
				create "UIScale" { Scale = vp.HudScale },
			},
		}

		return create "ScreenGui" {
			Name = "ShiftHud",
			DisplayOrder = 9,
			ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
			ResetOnSpawn = false,
			IgnoreGuiInset = true,
			{ odPanel, questPanel, toggleQuestBtn },
		}
	end, playerGui)
end

return ShiftHudController
