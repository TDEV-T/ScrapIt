--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Packages = ReplicatedStorage:WaitForChild("Packages")
local Vide = require(Packages:WaitForChild("vide"))

local Shared = ReplicatedStorage:WaitForChild("Shared")
local VideTheme = require(Shared:WaitForChild("VideTheme"))

local SfxPlayer = require(script.Parent.Parent:WaitForChild("SfxPlayer"))

local create = Vide.create
local source = Vide.source
local effect = Vide.effect
local cleanup = Vide.cleanup
local action = Vide.action

export type AudioModalProps = {
	Open: () -> boolean,
	OnClose: () -> (),
	Viewport: VideTheme.ViewportState,
}

type AudioRowSpec = {
	Key: string,
	Label: string,
	Max: number,
	Preview: string,
}

local AUDIO_ROWS: { AudioRowSpec } = {
	{ Key = "Master", Label = "MASTER", Max = 1.0, Preview = "UiClick" },
	{ Key = "BGM", Label = "BGM (LOFI)", Max = 1.0, Preview = "" },
	{ Key = "Ambience", Label = "DUST / WIND", Max = 1.0, Preview = "" },
	{ Key = "SFX", Label = "SFX (ALL)", Max = 1.0, Preview = "UiClick" },
	{ Key = "PunchHit", Label = "PUNCH HIT", Max = 1.5, Preview = "HitMetal" },
	{ Key = "Break", Label = "BREAK", Max = 1.5, Preview = "BreakMetal" },
	{ Key = "Pickup", Label = "PICKUP", Max = 1.5, Preview = "PickupScrap" },
	{ Key = "Compactor", Label = "COMPACTOR", Max = 1.5, Preview = "CompactorFeed" },
}

local MODAL_POS = UDim2.fromScale(0.5, 0.5)

local function AudioRow(spec: AudioRowSpec, idx: number, rev: () -> number): Frame
	local C = VideTheme.Colors
	local yPos = 38 + (idx - 1) * 37
	local barRef: TextButton? = nil
	local dragging = false
	local lastPreviewAt = 0

	local function valSource(): number
		rev()
		return math.clamp(SfxPlayer.GetAudioGain(spec.Key), 0, spec.Max)
	end

	local function preview(force: boolean)
		if spec.Preview == "" then
			return
		end
		local now = os.clock()
		if force or (now - lastPreviewAt) >= 0.14 then
			lastPreviewAt = now
			SfxPlayer.Play(spec.Preview, 1.0, 0.8)
		end
	end

	local function applyFromX(screenX: number, allowPreview: boolean)
		local btn = barRef
		if not btn then
			return
		end
		local w = math.max(1, btn.AbsoluteSize.X)
		local alpha = math.clamp((screenX - btn.AbsolutePosition.X) / w, 0, 1)
		local raw = math.round((alpha * spec.Max) * 20) / 20
		SfxPlayer.SetAudioGain(spec.Key, raw)
		if allowPreview then
			preview(false)
		end
	end

	local moveConn = UserInputService.InputChanged:Connect(function(input: InputObject)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			applyFromX(input.Position.X, false)
		end
	end)
	local endConn = UserInputService.InputEnded:Connect(function(input: InputObject)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
			dragging = false
			preview(true)
		end
	end)
	cleanup(function()
		moveConn:Disconnect()
		endConn:Disconnect()
	end)

	return create("Frame")({
		Name = "AudioRow_" .. spec.Key,
		Position = UDim2.fromOffset(14, yPos),
		Size = UDim2.new(1, -28, 0, 30),
		BackgroundColor3 = C.Track,
		BackgroundTransparency = 0.35,
		BorderSizePixel = 0,
		ZIndex = 14,

		create("TextLabel")({
			Size = UDim2.fromOffset(108, 30),
			Position = UDim2.fromOffset(8, 0),
			BackgroundTransparency = 1,
			Font = VideTheme.Fonts.Mono,
			TextSize = 13,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextColor3 = C.Bright,
			Text = spec.Label,
			ZIndex = 15,
		}),

		create("TextButton")({
			Size = UDim2.fromOffset(26, 22),
			Position = UDim2.fromOffset(120, 4),
			BackgroundColor3 = C.Ink,
			BorderSizePixel = 0,
			Font = VideTheme.Fonts.Mono,
			TextSize = 14,
			TextColor3 = C.Amber,
			Text = "-",
			ZIndex = 15,
			Activated = function()
				local cur = SfxPlayer.GetAudioGain(spec.Key)
				SfxPlayer.SetAudioGain(spec.Key, math.max(0, math.round((cur - 0.1) * 100) / 100))
				preview(true)
			end,
		}),

		create("TextButton")({
			Size = UDim2.fromOffset(162, 16),
			Position = UDim2.fromOffset(152, 7),
			BackgroundColor3 = C.TrackSlotEmpty,
			BorderSizePixel = 0,
			Text = "",
			AutoButtonColor = false,
			ZIndex = 15,
			action(function(inst: Instance)
				barRef = inst :: TextButton
			end),
			VideTheme.BorderStroke(C.Dim, 1),
			create("Frame")({
				Size = function()
					return UDim2.fromScale(math.clamp(valSource() / spec.Max, 0, 1), 1)
				end,
				BackgroundColor3 = function()
					local v = valSource()
					return if v <= 0.01 then C.Dim elseif v > 1.0 then C.Cash else C.Amber
				end,
				BorderSizePixel = 0,
				ZIndex = 16,
			}),
			InputBegan = function(input: InputObject)
				if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
					dragging = true
					applyFromX(input.Position.X, true)
				end
			end,
		}),

		create("TextButton")({
			Size = UDim2.fromOffset(26, 22),
			Position = UDim2.fromOffset(320, 4),
			BackgroundColor3 = C.Ink,
			BorderSizePixel = 0,
			Font = VideTheme.Fonts.Mono,
			TextSize = 14,
			TextColor3 = C.Amber,
			Text = "+",
			ZIndex = 15,
			Activated = function()
				local cur = SfxPlayer.GetAudioGain(spec.Key)
				SfxPlayer.SetAudioGain(spec.Key, math.min(spec.Max, math.round((cur + 0.1) * 100) / 100))
				preview(true)
			end,
		}),

		create("TextLabel")({
			Size = UDim2.fromOffset(58, 30),
			Position = UDim2.fromOffset(352, 0),
			BackgroundTransparency = 1,
			Font = VideTheme.Fonts.Pixel,
			TextSize = 14,
			TextXAlignment = Enum.TextXAlignment.Right,
			TextColor3 = function()
				local v = valSource()
				return if v <= 0.01 then C.Dim elseif v > 1.0 then C.Cash else C.Bright
			end,
			Text = function()
				return string.format("%d%%", math.round(valSource() * 100))
			end,
			ZIndex = 15,
		}),
	}) :: Frame
end

return function(props: AudioModalProps): Frame
	local C = VideTheme.Colors
	local rev = source(0)
	local modalRef: Frame? = nil
	local wasOpen = false

	local mounted = true
	SfxPlayer.OnAudioConfigChanged(function()
		if mounted then
			rev(rev() + 1)
		end
	end)
	cleanup(function()
		mounted = false
	end)

	effect(function()
		local isOpen = props.Open()
		if isOpen and not wasOpen and modalRef then
			rev(rev() + 1)
			VideTheme.PlayGlitchIn(modalRef, MODAL_POS, 0.04, C.Amber)
		end
		wasOpen = isOpen
	end)

	local scaleFn = function(): number
		local vp = props.Viewport.ViewportSize()
		local availH = math.max(240, vp.Y - props.Viewport.TopSafeY() - 8)
		return math.clamp(math.min((vp.X - 24) / 444, availH / 382), 0.56, 1.0)
	end

	local rowChildren: { Instance } = {}
	for idx, spec in ipairs(AUDIO_ROWS) do
		table.insert(rowChildren, AudioRow(spec, idx, rev))
	end

	local closeBtn = create("TextButton")({
		Name = "CloseAudioButton",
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
	})

	local footer = {
		VideTheme.TerminalButton({
			Position = UDim2.fromOffset(14, 340),
			Size = UDim2.fromOffset(144, 28),
			Font = VideTheme.Fonts.Mono,
			TextSize = 13,
			Text = "[RESET DEFAULT]",
			TextColor3 = C.Bright,
			BackgroundColor3 = C.Ink,
			StrokeColor = C.Dim,
			ZIndex = 14,
			Activated = function()
				SfxPlayer.ResetAudioConfig()
				SfxPlayer.Play("UiClick")
			end,
		}),
		create("TextLabel")({
			Position = UDim2.fromOffset(168, 340),
			Size = UDim2.new(1, -182, 0, 28),
			BackgroundTransparency = 1,
			Font = VideTheme.Fonts.Mono,
			TextSize = 12,
			TextXAlignment = Enum.TextXAlignment.Right,
			TextColor3 = C.Dim,
			Text = function()
				return if props.Viewport.IsTouch() then "TAP BAR TO ADJUST" else "[O] CLOSE | EDIT Config.AUDIO"
			end,
			ZIndex = 14,
		}),
	}

	local allChildren: { any } = {
		action(function(inst: Instance)
			modalRef = inst :: Frame
		end),
	}
	for _, ch in ipairs(rowChildren) do
		table.insert(allChildren, ch)
	end
	for _, ch in ipairs(footer) do
		table.insert(allChildren, ch)
	end

	return VideTheme.TerminalPanel({
		Name = "AudioConfigModal",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = MODAL_POS,
		Size = UDim2.fromOffset(444, 382),
		Visible = props.Open,
		ZIndex = 13,
		StrokeColor = C.Amber,
		BgColor = C.Bg,
		BgTransparency = 0.04,
		Scale = scaleFn,
		HeaderTitle = "> SYS // AUDIO_CONFIG",
		HeaderHeight = 26,
		HeaderTextSize = 15,
		HeaderChildren = { closeBtn },
		Scanlines = 22,
		CornerTicks = 5,
		Children = allChildren,
	})
end
