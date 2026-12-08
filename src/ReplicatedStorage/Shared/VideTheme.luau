--!strict
-- Declarative Vide 0.4.1 CRT Terminal UI Primitives & Reactive Hooks.
-- Reads all colors, fonts, icons, and glitch animations from RetroTheme (single source of truth).

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Packages = ReplicatedStorage:WaitForChild("Packages")
local Vide = require(Packages:WaitForChild("vide"))
local RetroTheme = require(script.Parent:WaitForChild("RetroTheme"))

local create = Vide.create
local source = Vide.source
local derive = Vide.derive
local cleanup = Vide.cleanup
local untrack = Vide.untrack

local VideTheme = {}

VideTheme.Colors = RetroTheme.Colors
VideTheme.Fonts = RetroTheme.Fonts
VideTheme.Icons = RetroTheme.Icons
VideTheme.PlayGlitchIn = RetroTheme.PlayGlitchIn
VideTheme.PlayGlitchPulse = RetroTheme.PlayGlitchPulse

export type Prop<T> = T | () -> T

function VideTheme.computeIsTouch(): boolean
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

-- Subscribes to an Instance attribute inside the active Vide scope and returns its reactive source.
function VideTheme.useAttribute<T>(inst: Instance, attrName: string, defaultValue: T): () -> T
	local s = source(defaultValue)
	local raw = inst:GetAttribute(attrName)
	if raw ~= nil then
		s(raw :: any)
	end
	local conn = inst:GetAttributeChangedSignal(attrName):Connect(function()
		local nextVal = inst:GetAttribute(attrName)
		s(if nextVal ~= nil then (nextVal :: any) else defaultValue)
	end)
	cleanup(function()
		conn:Disconnect()
	end)
	return s
end

-- Subscribes to Camera viewport size, touch mode, safe topbar Y, and HUD scale.
function VideTheme.useViewport()
	local vpSize = source(if workspace.CurrentCamera then workspace.CurrentCamera.ViewportSize else Vector2.new(1280, 720))
	local touchState = source(VideTheme.computeIsTouch())
	local insetY = source(math.max(52, GuiService:GetGuiInset().Y + 4))

	local vpConn: RBXScriptConnection? = nil
	local function syncAll()
		local cam = workspace.CurrentCamera
		if cam and cam.ViewportSize.X > 10 then
			vpSize(cam.ViewportSize)
		end
		touchState(VideTheme.computeIsTouch())
		insetY(math.max(52, GuiService:GetGuiInset().Y + 4))
	end
	local function hookCamera()
		if vpConn then
			vpConn:Disconnect()
			vpConn = nil
		end
		local cam = workspace.CurrentCamera
		if cam then
			vpConn = cam:GetPropertyChangedSignal("ViewportSize"):Connect(syncAll)
		end
		syncAll()
	end

	hookCamera()
	local camConn = workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(hookCamera)
	local inputConn = UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(syncAll)
	local insetConn = GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(syncAll)
	task.delay(0.25, syncAll)

	local compact = derive(function()
		return touchState() or vpSize().X < 920
	end)
	local hudScale = derive(function()
		local vp = vpSize()
		if compact() then
			return math.clamp(math.min(vp.X / 900, vp.Y / 430), 0.72, 0.94)
		end
		return math.clamp(math.min(vp.X / 1180, vp.Y / 640), 0.72, 1.0)
	end)

	cleanup(function()
		if vpConn then
			vpConn:Disconnect()
		end
		camConn:Disconnect()
		inputConn:Disconnect()
		insetConn:Disconnect()
	end)

	return {
		ViewportSize = vpSize,
		IsTouch = touchState,
		Compact = compact,
		TopSafeY = insetY,
		HudScale = hudScale,
	}
end

function VideTheme.BorderStroke(color: Prop<Color3>?, thickness: number?): UIStroke
	return create "UIStroke" {
		Name = "RetroBorder",
		Color = color or RetroTheme.Colors.Dim,
		Thickness = thickness or RetroTheme.StrokeThickness,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		LineJoinMode = Enum.LineJoinMode.Miter,
	} :: UIStroke
end

function VideTheme.TextOutline(thickness: number?): UIStroke
	return create "UIStroke" {
		Color = RetroTheme.Colors.Ink,
		Thickness = thickness or 2,
		LineJoinMode = Enum.LineJoinMode.Bevel,
	} :: UIStroke
end

function VideTheme.StrokeSafePad(rightExtra: number?): UIPadding
	return create "UIPadding" {
		PaddingLeft = UDim.new(0, 4),
		PaddingRight = UDim.new(0, 4 + (rightExtra or 0)),
		PaddingTop = UDim.new(0, 4),
		PaddingBottom = UDim.new(0, 4),
	} :: UIPadding
end

function VideTheme.PixelIcon(props: {
	Image: Prop<string>,
	Size: Prop<UDim2 | number>,
	Position: Prop<UDim2>?,
	AnchorPoint: Vector2?,
	ImageColor3: Prop<Color3>?,
	ImageTransparency: Prop<number>?,
	Visible: Prop<boolean>?,
	ZIndex: number?,
}): ImageLabel
	local sz = props.Size
	local szProp: Prop<UDim2>
	if typeof(sz) == "number" then
		szProp = UDim2.fromOffset(sz, sz)
	elseif typeof(sz) == "function" then
		local szFn = sz :: () -> any
		szProp = function(): UDim2
			local v = szFn()
			return if typeof(v) == "number" then UDim2.fromOffset(v, v) else v
		end
	else
		szProp = sz :: Prop<UDim2>
	end
	return create "ImageLabel" {
		BackgroundTransparency = 1,
		Size = szProp,
		Position = props.Position or UDim2.fromOffset(0, 0),
		AnchorPoint = props.AnchorPoint or Vector2.zero,
		Image = props.Image,
		ImageColor3 = props.ImageColor3 or Color3.new(1, 1, 1),
		ImageTransparency = props.ImageTransparency or 0,
		Visible = if props.Visible ~= nil then props.Visible else true,
		ResampleMode = Enum.ResamplerMode.Pixelated,
		ScaleType = Enum.ScaleType.Fit,
		ZIndex = props.ZIndex or 5,
	} :: ImageLabel
end

local function makeScanlinesOverlay(lineCount: number, alpha: number): Frame
	local children: { Instance } = {}
	for i = 1, lineCount do
		table.insert(
			children,
			create "Frame" {
				Size = UDim2.new(1, 0, 0, 1),
				Position = UDim2.fromScale(0, i / (lineCount + 1)),
				BackgroundColor3 = RetroTheme.Colors.Ink,
				BackgroundTransparency = alpha,
				BorderSizePixel = 0,
				ZIndex = 2,
			}
		)
	end
	return create "Frame" {
		Name = "ScanlinesOverlay",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = 2,
		children,
	} :: Frame
end

local function makeCornerTicks(color: Color3, tickPx: number, zBase: number): { Frame }
	local sz = math.max(3, math.min(4, tickPx))
	local offsets = {
		{ ax = 0, ay = 0, px = 0, ox = 2, py = 0, oy = 2 },
		{ ax = 1, ay = 0, px = 1, ox = -2, py = 0, oy = 2 },
		{ ax = 0, ay = 1, px = 0, ox = 2, py = 1, oy = -2 },
		{ ax = 1, ay = 1, px = 1, ox = -2, py = 1, oy = -2 },
	}
	local list: { Frame } = {}
	for i, o in offsets do
		table.insert(
			list,
			create "Frame" {
				Name = "CornerTick_" .. tostring(i),
				AnchorPoint = Vector2.new(o.ax, o.ay),
				Position = UDim2.new(o.px, o.ox, o.py, o.oy),
				Size = UDim2.fromOffset(sz, sz),
				BackgroundColor3 = color,
				BackgroundTransparency = 0.55,
				BorderSizePixel = 0,
				ZIndex = zBase,
			} :: Frame
		)
	end
	return list
end

-- Sharp 90-degree CRT Terminal panel with optional header slab, scanlines, corner ticks, and scale.
function VideTheme.TerminalPanel(props: {
	Name: string?,
	Position: Prop<UDim2>?,
	Size: Prop<UDim2>,
	AnchorPoint: Prop<Vector2>?,
	Visible: Prop<boolean>?,
	LayoutOrder: number?,
	ZIndex: number?,
	StrokeColor: Prop<Color3>?,
	BgColor: Prop<Color3>?,
	BgTransparency: Prop<number>?,
	ClipsDescendants: boolean?,
	Scale: Prop<number>?,
	HeaderTitle: Prop<string>?,
	HeaderHeight: number?,
	HeaderTextSize: number?,
	HeaderChildren: { any }?,
	Scanlines: number?,
	CornerTicks: number?,
	Children: { any }?,
}): Frame
	local C = RetroTheme.Colors
	local zBase = props.ZIndex or 4
	local items: { any } = {
		VideTheme.BorderStroke(props.StrokeColor or C.Dim, RetroTheme.StrokeThickness),
	}
	if props.Scale ~= nil then
		table.insert(
			items,
			create "UIScale" {
				Scale = props.Scale,
			}
		)
	end
	if props.Scanlines and props.Scanlines > 0 then
		table.insert(items, makeScanlinesOverlay(math.clamp(props.Scanlines, 4, 12), 0.92))
	end
	if props.CornerTicks and props.CornerTicks > 0 then
		for _, tick in makeCornerTicks(C.Amber, props.CornerTicks, zBase + 3) do
			table.insert(items, tick)
		end
	end
	if props.HeaderTitle ~= nil then
		local h = props.HeaderHeight or 20
		local headerContents: { any } = {
			create "TextLabel" {
				Name = "HeaderText",
				Size = UDim2.new(1, -12, 1, 0),
				Position = UDim2.fromOffset(6, 0),
				BackgroundTransparency = 1,
				Font = RetroTheme.Fonts.Mono,
				TextSize = props.HeaderTextSize or 13,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextColor3 = C.Ink,
				Text = props.HeaderTitle,
				ZIndex = zBase + 2,
			},
		}
		if props.HeaderChildren then
			for _, hc in props.HeaderChildren do
				table.insert(headerContents, hc)
			end
		end
		table.insert(
			items,
			create "Frame" {
				Name = "HeaderSlab",
				Size = UDim2.new(1, 0, 0, h),
				Position = UDim2.fromOffset(0, 0),
				BackgroundColor3 = C.Amber,
				BorderSizePixel = 0,
				ZIndex = zBase + 1,
				headerContents,
			}
		)
	end
	if props.Children then
		for _, child in props.Children do
			table.insert(items, child)
		end
	end

	return create "Frame" {
		Name = props.Name or "TerminalPanel",
		AnchorPoint = props.AnchorPoint or Vector2.zero,
		Position = props.Position or UDim2.fromOffset(0, 0),
		Size = props.Size,
		Visible = if props.Visible ~= nil then props.Visible else true,
		LayoutOrder = props.LayoutOrder or 0,
		BackgroundColor3 = props.BgColor or C.Bg,
		BackgroundTransparency = if props.BgTransparency ~= nil then props.BgTransparency else 0.08,
		BorderSizePixel = 0,
		ClipsDescendants = if props.ClipsDescendants ~= nil then props.ClipsDescendants else true,
		ZIndex = zBase,
		items,
	} :: Frame
end

-- Sharp CRT TextButton with Miter border stroke.
function VideTheme.TerminalButton(props: {
	Name: string?,
	Position: Prop<UDim2>?,
	Size: Prop<UDim2>,
	AnchorPoint: Vector2?,
	LayoutOrder: number?,
	Visible: Prop<boolean>?,
	ZIndex: number?,
	Font: Enum.Font?,
	TextSize: number?,
	TextWrapped: boolean?,
	Text: Prop<string>?,
	TextColor3: Prop<Color3>?,
	BackgroundColor3: Prop<Color3>?,
	StrokeColor: Prop<Color3>?,
	Activated: (() -> ())?,
	Children: { any }?,
}): TextButton
	local C = RetroTheme.Colors
	local children: { any } = {
		VideTheme.BorderStroke(props.StrokeColor or C.Dim, 2),
	}
	if props.Children then
		for _, ch in props.Children do
			table.insert(children, ch)
		end
	end
	return create "TextButton" {
		Name = props.Name or "TerminalButton",
		AnchorPoint = props.AnchorPoint or Vector2.zero,
		Position = props.Position or UDim2.fromOffset(0, 0),
		Size = props.Size,
		LayoutOrder = props.LayoutOrder or 0,
		Visible = if props.Visible ~= nil then props.Visible else true,
		BackgroundColor3 = props.BackgroundColor3 or C.Track,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Font = props.Font or RetroTheme.Fonts.Mono,
		TextSize = props.TextSize or 14,
		TextWrapped = props.TextWrapped == true,
		TextColor3 = props.TextColor3 or C.Amber,
		Text = props.Text or "",
		ZIndex = props.ZIndex or 15,
		Activated = props.Activated,
		children,
	} :: TextButton
end

-- Grid container (scrolling or static) with built-in UIPadding so child UIStrokes never clip.
function VideTheme.StrokeSafeGrid(props: {
	Name: string?,
	Position: UDim2?,
	Size: UDim2,
	Visible: Prop<boolean>?,
	ZIndex: number?,
	Scroll: boolean?,
	CellSize: Prop<UDim2>,
	CellPadding: UDim2?,
	Children: { any },
}): Frame | ScrollingFrame
	local C = RetroTheme.Colors
	local contents: { any } = {
		VideTheme.StrokeSafePad(if props.Scroll then 6 else 0),
		create "UIGridLayout" {
			CellSize = props.CellSize,
			CellPadding = props.CellPadding or UDim2.fromOffset(12, 10),
			SortOrder = Enum.SortOrder.LayoutOrder,
		},
	}
	for _, ch in props.Children do
		table.insert(contents, ch)
	end

	if props.Scroll then
		return create "ScrollingFrame" {
			Name = props.Name or "ScrollGrid",
			Position = props.Position or UDim2.fromOffset(0, 0),
			Size = props.Size,
			Visible = if props.Visible ~= nil then props.Visible else true,
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			CanvasSize = UDim2.new(),
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			ScrollBarThickness = 5,
			ScrollBarImageColor3 = C.Amber,
			TopImage = "rbxasset://textures/ui/Scroll/scroll-middle.png",
			BottomImage = "rbxasset://textures/ui/Scroll/scroll-middle.png",
			ZIndex = props.ZIndex or 13,
			contents,
		} :: ScrollingFrame
	end

	return create "Frame" {
		Name = props.Name or "StaticGrid",
		Position = props.Position or UDim2.fromOffset(0, 0),
		Size = props.Size,
		Visible = if props.Visible ~= nil then props.Visible else true,
		BackgroundTransparency = 1,
		ClipsDescendants = false,
		ZIndex = props.ZIndex or 13,
		contents,
	} :: Frame
end

-- Reactive segmented meter bar (Seg_01..Seg_NN ordered cleanly via LayoutOrder).
function VideTheme.SegmentedBar(props: {
	Segments: number,
	Filled: Prop<number>,
	FillColor: Prop<Color3>?,
	Position: UDim2,
	Size: UDim2,
	ZIndex: number?,
}): Frame
	local C = RetroTheme.Colors
	local z = props.ZIndex or 15
	local filledFn = if type(props.Filled) == "function"
		then props.Filled :: () -> number
		else function()
			return props.Filled :: number
		end
	local colorFn = if type(props.FillColor) == "function"
		then props.FillColor :: () -> Color3
		else function()
			return (props.FillColor :: Color3?) or C.Amber
		end

	local children: { any } = {
		VideTheme.BorderStroke(C.Dim, 1),
		create "UIListLayout" {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Left,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 2),
		},
		create "UIPadding" {
			PaddingLeft = UDim.new(0, 2),
			PaddingRight = UDim.new(0, 2),
			PaddingTop = UDim.new(0, 2),
			PaddingBottom = UDim.new(0, 2),
		},
	}

	local count = math.max(1, props.Segments)
	for i = 1, count do
		table.insert(
			children,
			create "Frame" {
				Name = string.format("Seg_%02d", i),
				LayoutOrder = i,
				Size = UDim2.new(1 / count, -2, 1, 0),
				BorderSizePixel = 0,
				BackgroundColor3 = function()
					return if i <= filledFn() then colorFn() else C.TrackSlotEmpty
				end,
				BackgroundTransparency = function()
					return if i <= filledFn() then 0 else 0.2
				end,
				ZIndex = z + 1,
			}
		)
	end

	return create "Frame" {
		Name = "SegmentedBar",
		Position = props.Position,
		Size = props.Size,
		BackgroundColor3 = C.Track,
		BorderSizePixel = 0,
		ZIndex = z,
		children,
	} :: Frame
end

local function makeCircle(size: UDim2, pos: UDim2, bg: Color3, transp: number, z: number, strokeCol: Color3?, strokeThick: number?): Frame
	local children: { any } = {
		create "UICorner" { CornerRadius = UDim.new(0.5, 0) },
	}
	if strokeCol then
		table.insert(
			children,
			create "UIStroke" {
				Thickness = strokeThick or 1.5,
				Color = strokeCol,
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			}
		)
	end
	return create "Frame" {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = pos,
		Size = size,
		BackgroundColor3 = bg,
		BackgroundTransparency = transp,
		BorderSizePixel = 0,
		ZIndex = z,
		children,
	} :: Frame
end

-- Procedural Gojo Hollow Purple orb emblem (Blue + Red converging into Violet core).
function VideTheme.HollowPurpleEmblem(sizePx: number, zBase: number, visible: Prop<boolean>?): Frame
	return create "Frame" {
		Name = "HollowPurpleEmblem",
		Size = UDim2.fromOffset(sizePx, sizePx),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		BackgroundTransparency = 1,
		Visible = if visible ~= nil then visible else true,
		ZIndex = zBase,
		{
			makeCircle(UDim2.fromScale(1, 1), UDim2.fromScale(0.5, 0.5), Color3.fromRGB(150, 44, 245), 0.42, zBase, Color3.fromRGB(232, 184, 255), math.max(1.5, math.round(sizePx * 0.055))),
			makeCircle(UDim2.fromScale(0.38, 0.38), UDim2.fromScale(0.22, 0.5), Color3.fromRGB(82, 214, 255), 0.05, zBase + 1, Color3.fromRGB(205, 246, 255), 1.5),
			makeCircle(UDim2.fromScale(0.38, 0.38), UDim2.fromScale(0.78, 0.5), Color3.fromRGB(255, 88, 134), 0.05, zBase + 1, Color3.fromRGB(255, 215, 226), 1.5),
			makeCircle(UDim2.fromScale(0.62, 0.62), UDim2.fromScale(0.5, 0.5), Color3.fromRGB(168, 52, 255), 0.02, zBase + 2, Color3.fromRGB(244, 214, 255), math.max(1.5, math.round(sizePx * 0.06))),
			makeCircle(UDim2.fromScale(0.26, 0.26), UDim2.fromScale(0.5, 0.5), Color3.fromRGB(246, 226, 255), 0.08, zBase + 3, nil, nil),
		},
	} :: Frame
end

return VideTheme
