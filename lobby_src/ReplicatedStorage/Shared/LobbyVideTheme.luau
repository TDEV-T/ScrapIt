--!strict

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Packages = ReplicatedStorage:WaitForChild("Packages")
local Vide = require(Packages:WaitForChild("vide"))

local ToyTheme = require(script.Parent:WaitForChild("ToyTheme"))

local create = Vide.create
local source = Vide.source
local cleanup = Vide.cleanup
local read = Vide.read

type Prop<T> = T | () -> T

local LobbyVideTheme = {}
LobbyVideTheme.Colors = ToyTheme.Colors
LobbyVideTheme.Fonts = ToyTheme.Fonts
LobbyVideTheme.Icons = ToyTheme.Icons

function LobbyVideTheme.useAttribute<T>(inst: Instance, attrName: string, defaultValue: T): () -> T
	local function fetch(): T
		local v = inst:GetAttribute(attrName)
		return if v ~= nil then (v :: any) else defaultValue
	end
	local s = source(fetch())
	local conn = inst:GetAttributeChangedSignal(attrName):Connect(function()
		s(fetch())
	end)
	cleanup(conn)
	return s
end

export type ViewportState = {
	ViewportSize: () -> Vector2,
	HudScale: () -> number,
	ModalScale: () -> number,
}

function LobbyVideTheme.useViewport(): ViewportState
	local cam0 = workspace.CurrentCamera
	local vpSrc = source(if cam0 then cam0.ViewportSize else Vector2.new(1280, 720))

	local vpConn: RBXScriptConnection? = nil
	local function refresh()
		local cam = workspace.CurrentCamera
		vpSrc(if cam then cam.ViewportSize else Vector2.new(1280, 720))
	end
	local function hookCam()
		if vpConn then
			vpConn:Disconnect()
			vpConn = nil
		end
		local cam = workspace.CurrentCamera
		if cam then
			vpConn = cam:GetPropertyChangedSignal("ViewportSize"):Connect(refresh)
		end
		refresh()
	end
	hookCam()
	local c1 = workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(hookCam)
	local c2 = UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(refresh)
	local c3 = GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(refresh)
	cleanup(function()
		if vpConn then
			vpConn:Disconnect()
		end
		c1:Disconnect()
		c2:Disconnect()
		c3:Disconnect()
	end)

	return {
		ViewportSize = vpSrc,
		HudScale = function()
			local vp = vpSrc()
			return math.clamp(math.min(vp.X / 1120, vp.Y / 620), 0.68, 1.0)
		end,
		ModalScale = function()
			local vp = vpSrc()
			return math.clamp(math.min((vp.X - 24) / 760, (vp.Y - 24) / 540), 0.54, 1.0)
		end,
	}
end

function LobbyVideTheme.BorderStroke(color: Prop<Color3>?, thickness: number?): UIStroke
	return create("UIStroke")({
		Name = "RetroBorder",
		Color = color or ToyTheme.Colors.Dim,
		Thickness = thickness or ToyTheme.StrokeThickness,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		LineJoinMode = Enum.LineJoinMode.Miter,
	}) :: UIStroke
end

function LobbyVideTheme.StrokeSafePad(rightExtra: number?): UIPadding
	return create("UIPadding")({
		PaddingLeft = UDim.new(0, 4),
		PaddingRight = UDim.new(0, 4 + (rightExtra or 0)),
		PaddingTop = UDim.new(0, 4),
		PaddingBottom = UDim.new(0, 4),
	}) :: UIPadding
end

function LobbyVideTheme.PixelIcon(props: {
	Image: Prop<string>,
	Size: Prop<UDim2 | number>,
	Position: Prop<UDim2>?,
	AnchorPoint: Vector2?,
	ImageColor3: Prop<Color3>?,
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
	return create("ImageLabel")({
		BackgroundTransparency = 1,
		Size = szProp,
		Position = props.Position or UDim2.new(),
		AnchorPoint = props.AnchorPoint or Vector2.zero,
		Image = props.Image,
		ImageColor3 = props.ImageColor3 or Color3.new(1, 1, 1),
		Visible = if props.Visible ~= nil then props.Visible else true,
		ResampleMode = Enum.ResamplerMode.Pixelated,
		ScaleType = Enum.ScaleType.Fit,
		ZIndex = props.ZIndex or 5,
	}) :: ImageLabel
end

local function makeCornerTicks(color: Prop<Color3>?, tickSize: number, zIdx: number): { Frame }
	local col = color or ToyTheme.Colors.Bright
	local sz = math.max(3, tickSize)
	local specs = {
		{ ax = 0, ay = 0, px = 0, ox = 2, py = 0, oy = 2 },
		{ ax = 1, ay = 0, px = 1, ox = -2, py = 0, oy = 2 },
		{ ax = 0, ay = 1, px = 0, ox = 2, py = 1, oy = -2 },
		{ ax = 1, ay = 1, px = 1, ox = -2, py = 1, oy = -2 },
	}
	local ticks: { Frame } = {}
	for i, o in ipairs(specs) do
		table.insert(ticks, create("Frame")({
			Name = "CornerTick_" .. tostring(i),
			AnchorPoint = Vector2.new(o.ax, o.ay),
			Position = UDim2.new(o.px, o.ox, o.py, o.oy),
			Size = UDim2.fromOffset(sz, sz),
			BackgroundColor3 = col,
			BackgroundTransparency = 0.2,
			BorderSizePixel = 0,
			ZIndex = zIdx,
		}) :: Frame)
	end
	return ticks
end

local function makeScanlines(lineCount: number, zIdx: number): Frame
	local count = math.clamp(lineCount, 4, 28)
	local children: { any } = {
		Name = "ScanlinesOverlay",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = zIdx,
	}
	for i = 1, count do
		table.insert(children, create("Frame")({
			Name = "Scan_" .. tostring(i),
			Position = UDim2.fromScale(0, (i - 1) / count),
			Size = UDim2.new(1, 0, 0, 1),
			BackgroundColor3 = Color3.new(0, 0, 0),
			BackgroundTransparency = 0.78,
			BorderSizePixel = 0,
			ZIndex = zIdx,
		}))
	end
	return create("Frame")(children) :: Frame
end

function LobbyVideTheme.TerminalPanel(props: {
	Name: string?,
	Position: Prop<UDim2>?,
	Size: Prop<UDim2>,
	AnchorPoint: Prop<Vector2>?,
	Visible: Prop<boolean>?,
	LayoutOrder: number?,
	ZIndex: number?,
	StrokeColor: Prop<Color3>?,
	StrokeThickness: Prop<number>?,
	BgColor: Prop<Color3>?,
	BgTransparency: Prop<number>?,
	Scale: Prop<number>?,
	HeaderTitle: Prop<string>?,
	HeaderHeight: number?,
	HeaderTextSize: number?,
	HeaderChildren: { any }?,
	Scanlines: number?,
	CornerTicks: number?,
	Children: { any }?,
}): Frame
	local zBase = props.ZIndex or 4
	local tbl: { [any]: any } = {
		Name = props.Name or "Panel",
		Position = props.Position or UDim2.new(),
		Size = props.Size,
		AnchorPoint = props.AnchorPoint or Vector2.zero,
		Visible = if props.Visible ~= nil then props.Visible else true,
		LayoutOrder = props.LayoutOrder or 0,
		ZIndex = zBase,
		BackgroundColor3 = props.BgColor or ToyTheme.Colors.Bg,
		BackgroundTransparency = if props.BgTransparency ~= nil then props.BgTransparency else 0.12,
		BorderSizePixel = 0,
		ClipsDescendants = true,
	}
	table.insert(tbl, LobbyVideTheme.BorderStroke(props.StrokeColor, read(props.StrokeThickness) or ToyTheme.StrokeThickness))
	if props.Scale ~= nil then
		table.insert(tbl, create("UIScale")({ Scale = props.Scale }))
	end
	if props.Scanlines then
		table.insert(tbl, makeScanlines(props.Scanlines, 2))
	end
	if props.CornerTicks then
		for _, tk in ipairs(makeCornerTicks(ToyTheme.Colors.Gold, props.CornerTicks, 9)) do
			table.insert(tbl, tk)
		end
	end
	if props.HeaderTitle then
		local h = props.HeaderHeight or 24
		local cursorOn = source(true)
		local alive = true
		task.spawn(function()
			while alive do
				task.wait(0.5)
				if alive then
					cursorOn(not cursorOn())
				end
			end
		end)
		cleanup(function()
			alive = false
		end)
		local slabChildren: { any } = {
			Name = "HeaderSlab",
			Size = UDim2.new(1, 0, 0, h),
			BackgroundColor3 = ToyTheme.Colors.Amber,
			BorderSizePixel = 0,
			ZIndex = zBase + 1,
			create("TextLabel")({
				Name = "HeaderText",
				Size = UDim2.new(1, -14, 1, 0),
				Position = UDim2.fromOffset(7, 0),
				BackgroundTransparency = 1,
				Font = ToyTheme.Fonts.Mono,
				TextSize = props.HeaderTextSize or 13,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextColor3 = ToyTheme.Colors.Ink,
				Text = function()
					local base = read(props.HeaderTitle :: Prop<string>) or ""
					return if cursorOn() then (base .. " \226\150\136") else base
				end,
				ZIndex = zBase + 2,
			}),
		}
		if props.HeaderChildren then
			for _, ch in ipairs(props.HeaderChildren) do
				table.insert(slabChildren, ch)
			end
		end
		table.insert(tbl, create("Frame")(slabChildren))
	end
	if props.Children then
		for _, ch in ipairs(props.Children) do
			table.insert(tbl, ch)
		end
	end
	return create("Frame")(tbl) :: Frame
end

function LobbyVideTheme.TerminalButton(props: {
	Name: string?,
	Position: Prop<UDim2>?,
	Size: Prop<UDim2>,
	AnchorPoint: Prop<Vector2>?,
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
	local tbl: { [any]: any } = {
		Name = props.Name or "Button",
		Position = props.Position or UDim2.new(),
		Size = props.Size,
		AnchorPoint = props.AnchorPoint or Vector2.zero,
		LayoutOrder = props.LayoutOrder or 0,
		Visible = if props.Visible ~= nil then props.Visible else true,
		ZIndex = props.ZIndex or 16,
		Font = props.Font or ToyTheme.Fonts.Pixel,
		TextSize = props.TextSize or 13,
		TextWrapped = if props.TextWrapped ~= nil then props.TextWrapped else false,
		Text = props.Text or "",
		TextColor3 = props.TextColor3 or ToyTheme.Colors.Ink,
		BackgroundColor3 = props.BackgroundColor3 or ToyTheme.Colors.Gold,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Activated = props.Activated,
	}
	table.insert(tbl, LobbyVideTheme.BorderStroke(props.StrokeColor or ToyTheme.Colors.Ink, ToyTheme.StrokeThickness))
	if props.Children then
		for _, ch in ipairs(props.Children) do
			table.insert(tbl, ch)
		end
	end
	return create("TextButton")(tbl) :: TextButton
end

LobbyVideTheme.PlayGlitchIn = ToyTheme.PlayGlitchIn

return LobbyVideTheme
