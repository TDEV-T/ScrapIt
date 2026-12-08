--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Packages = ReplicatedStorage:WaitForChild("Packages")
local Vide = require(Packages:WaitForChild("vide"))

local Shared = ReplicatedStorage:WaitForChild("Shared")
local VideTheme = require(Shared:WaitForChild("VideTheme"))

local SfxPlayer = require(script.Parent.Parent:WaitForChild("SfxPlayer"))

local create = Vide.create
local source = Vide.source
local effect = Vide.effect
local indexes = Vide.indexes
local action = Vide.action

export type SummaryPlayerEntry = {
	UserId: number?,
	DisplayName: string?,
	Breaks: number?,
	Cubes: number?,
	BonusCash: number?,
	IsMvp: boolean?,
}

export type SummaryData = {
	Header: string,
	StatsLine: string,
	CashRewardText: string,
	ScrapRewardText: string,
	CubeSummaryText: string,
	Players: { SummaryPlayerEntry },
	IsWin: boolean,
}

export type SummaryModalProps = {
	Open: () -> boolean,
	Data: () -> SummaryData?,
	ReturnAt: () -> number,
	NowSec: () -> number,
	Viewport: VideTheme.ViewportState,
	OnClose: () -> (),
	OnReturnLobby: () -> (),
}

local localPlayer = Players.LocalPlayer
local thumbnailCache: { [number]: string } = {}
local SUMMARY_POS = UDim2.fromScale(0.5, 0.5)

local function RewardPill(order: number, iconId: string, labelName: string, borderCol: Color3, textFn: () -> string): Frame
	local C = VideTheme.Colors
	return VideTheme.TerminalPanel({
		Name = labelName .. "Pill",
		LayoutOrder = order,
		Size = UDim2.new(1 / 3, -6, 1, 0),
		ZIndex = 17,
		StrokeColor = borderCol,
		BgColor = C.Track,
		BgTransparency = 0.08,
		Children = {
			VideTheme.PixelIcon({
				Image = iconId,
				Size = 28,
				AnchorPoint = Vector2.new(0, 0.5),
				Position = UDim2.new(0, 8, 0.5, 0),
				ZIndex = 18,
			}),
			create("TextLabel")({
				Name = labelName,
				Position = UDim2.fromOffset(42, 3),
				Size = UDim2.new(1, -48, 1, -6),
				BackgroundTransparency = 1,
				Font = VideTheme.Fonts.Pixel,
				TextSize = 13,
				TextWrapped = true,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextColor3 = borderCol,
				Text = textFn,
				ZIndex = 18,
			}),
		},
	})
end

local function LeaderboardRow(entryFn: () -> SummaryPlayerEntry, rank: number): Frame
	local C = VideTheme.Colors
	local avatarUrl = source("")

	effect(function()
		local uid = tonumber(entryFn().UserId) or 0
		if uid <= 0 then
			avatarUrl("")
			return
		end
		local cached = thumbnailCache[uid]
		if cached then
			avatarUrl(cached)
			return
		end
		avatarUrl("")
		task.spawn(function()
			local ok, url, isReady = pcall(function()
				return Players:GetUserThumbnailAsync(uid, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100)
			end)
			if ok and typeof(url) == "string" and #url > 0 then
				if isReady ~= false then
					thumbnailCache[uid] = url
				end
				if (tonumber(entryFn().UserId) or 0) == uid then
					avatarUrl(url)
				end
			end
		end)
	end)

	local function isMvp(): boolean
		return entryFn().IsMvp == true
	end
	local function isSelf(): boolean
		return (tonumber(entryFn().UserId) or 0) == localPlayer.UserId
	end

	return VideTheme.TerminalPanel({
		Name = "PlayerRow_" .. tostring(rank),
		LayoutOrder = rank,
		Size = UDim2.new(1, -6, 0, 66),
		ZIndex = 17,
		StrokeColor = function()
			return if isMvp() then C.Cash elseif isSelf() then C.Bright else C.Dim
		end,
		BgColor = function()
			return if isMvp() then Color3.fromRGB(34, 28, 12) else C.Track
		end,
		BgTransparency = 0.08,
		Children = {
			create("TextLabel")({
				Position = UDim2.fromOffset(8, 8),
				Size = UDim2.fromOffset(70, 50),
				BackgroundColor3 = function()
					return if isMvp() then C.Cash else C.Ink
				end,
				BorderSizePixel = 0,
				Font = VideTheme.Fonts.Pixel,
				TextSize = function()
					return if isMvp() then 13 else 15
				end,
				TextWrapped = true,
				TextColor3 = function()
					return if isMvp() then C.Ink else C.Amber
				end,
				Text = function()
					return if isMvp() then "#1\nMVP" else "#" .. tostring(rank)
				end,
				ZIndex = 18,
			}),
			create("Frame")({
				Position = UDim2.fromOffset(86, 9),
				Size = UDim2.fromOffset(48, 48),
				BackgroundColor3 = C.Ink,
				BorderSizePixel = 0,
				ZIndex = 18,
				VideTheme.BorderStroke(function()
					return if isMvp() then C.Cash else C.Amber
				end, 2),
				create("ImageLabel")({
					Size = UDim2.fromScale(1, 1),
					BackgroundTransparency = 1,
					ScaleType = Enum.ScaleType.Fit,
					Image = avatarUrl,
					ZIndex = 19,
				}),
			}),
			create("TextLabel")({
				Position = UDim2.fromOffset(144, 8),
				Size = UDim2.new(1, -256, 0, 22),
				BackgroundTransparency = 1,
				Font = VideTheme.Fonts.Pixel,
				TextSize = 15,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextTruncate = Enum.TextTruncate.AtEnd,
				TextColor3 = function()
					return if isSelf() then C.Bright else C.Amber
				end,
				Text = function()
					local dispName = tostring(entryFn().DisplayName or "SCRAPPER")
					return if isSelf() then (dispName .. " (YOU)") else dispName
				end,
				ZIndex = 18,
			}),
			VideTheme.PixelIcon({
				Image = VideTheme.Icons.Cube,
				Size = 16,
				Position = UDim2.fromOffset(144, 37),
				ZIndex = 18,
			}),
			create("TextLabel")({
				Position = UDim2.fromOffset(164, 34),
				Size = UDim2.new(1, -276, 0, 22),
				BackgroundTransparency = 1,
				Font = VideTheme.Fonts.Mono,
				TextSize = 13,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextColor3 = C.Bright,
				Text = function()
					local e = entryFn()
					local cubes = math.floor(tonumber(e.Cubes) or 0)
					local breaks = math.floor(tonumber(e.Breaks) or 0)
					return string.format("CUBES: %d  |  BREAKS: %d", cubes, breaks)
				end,
				ZIndex = 18,
			}),
			VideTheme.PixelIcon({
				Image = VideTheme.Icons.Cash,
				Size = 18,
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, -104, 0.5, 0),
				ZIndex = 18,
			}),
			create("TextLabel")({
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, -12, 0.5, 0),
				Size = UDim2.fromOffset(88, 32),
				BackgroundTransparency = 1,
				Font = VideTheme.Fonts.Pixel,
				TextSize = 15,
				TextXAlignment = Enum.TextXAlignment.Right,
				TextColor3 = C.Cash,
				Text = function()
					local bonusCash = math.floor(tonumber(entryFn().BonusCash) or 0)
					return string.format("+$%d", bonusCash)
				end,
				ZIndex = 18,
			}),
		},
	})
end

return function(props: SummaryModalProps): Frame
	local C = VideTheme.Colors
	local cardRef: Frame? = nil
	local returnClicked = source(false)
	local wasOpen = false

	effect(function()
		local open = props.Open()
		if open and not wasOpen and cardRef then
			returnClicked(false)
			local d = props.Data()
			local col = if d and d.IsWin then C.Cash else C.Alert
			VideTheme.PlayGlitchIn(cardRef, SUMMARY_POS, 0.06, col)
		end
		wasOpen = open
	end)

	local scaleFn = function(): number
		local vp = props.Viewport.ViewportSize()
		local availH = math.max(240, vp.Y - props.Viewport.TopSafeY() - 8)
		return math.clamp(math.min((vp.X - 24) / 560, availH / 428), 0.50, 1.0)
	end

	local function playerListFn(): { SummaryPlayerEntry }
		local d = props.Data()
		return if d then d.Players else {}
	end

	local returnBtnText = function(): string
		if returnClicked() then
			return if RunService:IsStudio() then "> STUDIO: PUBLISH TO TELEPORT" else "> RETURNING TO LOBBY..."
		end
		local retAt = props.ReturnAt()
		if retAt > 0 then
			local remSec = math.max(0, math.ceil(retAt - props.NowSec()))
			if RunService:IsStudio() then
				return if remSec > 0 then string.format("> RETURN TO LOBBY (%ds STUDIO)", remSec) else "> STUDIO: PUBLISH TO TELEPORT"
			else
				return if remSec > 0 then string.format("> RETURN TO LOBBY (%ds)", remSec) else "> RETURNING TO LOBBY..."
			end
		end
		return "> RETURN TO LOBBY"
	end

	return VideTheme.TerminalPanel({
		Name = "MatchSummaryCard",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = SUMMARY_POS,
		Size = UDim2.fromOffset(560, 420),
		Visible = props.Open,
		ZIndex = 16,
		StrokeColor = function()
			local d = props.Data()
			return if d and d.IsWin then C.Cash else C.Alert
		end,
		BgColor = C.Bg,
		BgTransparency = 0.04,
		Scale = scaleFn,
		HeaderTitle = function()
			local d = props.Data()
			return if d then d.Header else "> RUN_COMPLETE // MVP REPORT"
		end,
		HeaderHeight = 28,
		HeaderTextSize = 15,
		Scanlines = 28,
		CornerTicks = 5,
		Children = {
			action(function(inst: Instance)
				cardRef = inst :: Frame
			end),

			create("TextLabel")({
				Name = "SummaryStats",
				Position = UDim2.fromOffset(14, 34),
				Size = UDim2.new(1, -28, 0, 24),
				BackgroundColor3 = C.Track,
				BackgroundTransparency = 0.25,
				BorderSizePixel = 0,
				Font = VideTheme.Fonts.Mono,
				TextSize = 13,
				TextColor3 = C.Bright,
				Text = function()
					local d = props.Data()
					return if d then d.StatsLine else ""
				end,
				ZIndex = 17,
			}),

			create("Frame")({
				Name = "SummaryRewardsRow",
				Position = UDim2.fromOffset(14, 62),
				Size = UDim2.new(1, -28, 0, 46),
				BackgroundTransparency = 1,
				ZIndex = 17,
				create("UIListLayout")({
					FillDirection = Enum.FillDirection.Horizontal,
					Padding = UDim.new(0, 8),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
				RewardPill(1, VideTheme.Icons.Cash, "CashReward", C.Cash, function()
					local d = props.Data()
					return if d then d.CashRewardText else ""
				end),
				RewardPill(2, VideTheme.Icons.Scrap, "LobbyScrapReward", C.Amber, function()
					local d = props.Data()
					return if d then d.ScrapRewardText else ""
				end),
				RewardPill(3, VideTheme.Icons.Cube, "CubesSummary", C.Cube, function()
					local d = props.Data()
					return if d then d.CubeSummaryText else ""
				end),
			}),

			create("ScrollingFrame")({
				Name = "SummaryLeaderboard",
				Position = UDim2.fromOffset(14, 116),
				Size = UDim2.new(1, -28, 1, -182),
				BackgroundTransparency = 1,
				BorderSizePixel = 0,
				CanvasSize = UDim2.new(),
				AutomaticCanvasSize = Enum.AutomaticSize.Y,
				ScrollBarThickness = 5,
				ScrollBarImageColor3 = C.Amber,
				ZIndex = 17,
				VideTheme.StrokeSafePad(6),
				create("UIListLayout")({
					Padding = UDim.new(0, 8),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
				indexes(playerListFn, LeaderboardRow),
			}),

			VideTheme.TerminalButton({
				Name = "ReturnLobbyButton",
				Position = UDim2.new(0, 14, 1, -54),
				Size = UDim2.new(1, -156, 0, 40),
				BackgroundColor3 = C.Cash,
				Font = VideTheme.Fonts.Pixel,
				TextSize = 15,
				TextColor3 = C.Ink,
				StrokeColor = C.Bright,
				Text = returnBtnText,
				ZIndex = 18,
				Activated = function()
					SfxPlayer.Play("UiClick")
					returnClicked(true)
					props.OnReturnLobby()
				end,
			}),

			VideTheme.TerminalButton({
				Name = "HideSummaryButton",
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, -14, 1, -54),
				Size = UDim2.fromOffset(122, 40),
				BackgroundColor3 = C.Track,
				Font = VideTheme.Fonts.Mono,
				TextSize = 13,
				TextColor3 = C.Bright,
				StrokeColor = C.Dim,
				Text = "[X] VIEW YARD",
				ZIndex = 18,
				Activated = function()
					SfxPlayer.Play("UiClick")
					props.OnClose()
				end,
			}),
		},
	})
end
