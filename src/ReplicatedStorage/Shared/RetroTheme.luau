--!strict

local RetroTheme = {}

RetroTheme.Colors = {
	Bg = Color3.fromRGB(16, 11, 5),
	Bezel = Color3.fromRGB(34, 24, 13),
	Track = Color3.fromRGB(38, 25, 10),
	TrackSlotEmpty = Color3.fromRGB(52, 34, 14),
	Amber = Color3.fromRGB(255, 174, 34),
	Bright = Color3.fromRGB(255, 220, 112),
	Dim = Color3.fromRGB(168, 106, 22),
	Ink = Color3.fromRGB(16, 11, 5),
	Alert = Color3.fromRGB(255, 86, 48),
	Cash = Color3.fromRGB(224, 248, 116),
	Cube = Color3.fromRGB(255, 198, 72),
	Flash = Color3.fromRGB(255, 246, 200),
}

RetroTheme.Fonts = {
	Pixel = Enum.Font.Arcade,
	Mono = Enum.Font.Code,
}

RetroTheme.StrokeThickness = 2

function RetroTheme.StylePanel(
	frame: GuiObject,
	strokeColor: Color3?,
	bgColor: Color3?,
	bgTransparency: number?
)
	frame.BorderSizePixel = 0
	frame.BackgroundColor3 = bgColor or RetroTheme.Colors.Bg
	frame.BackgroundTransparency = if bgTransparency ~= nil then bgTransparency else 0.14
	frame.ClipsDescendants = true

	for _, ch in frame:GetChildren() do
		if ch:IsA("UICorner") or ch.Name == "RetroBorder" then
			ch:Destroy()
		end
	end

	local stroke = Instance.new("UIStroke")
	stroke.Name = "RetroBorder"
	stroke.Color = strokeColor or RetroTheme.Colors.Dim
	stroke.Thickness = RetroTheme.StrokeThickness
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.LineJoinMode = Enum.LineJoinMode.Miter
	stroke.Parent = frame
end

function RetroTheme.AddCornerTicks(parent: GuiObject, color: Color3?, tickSize: number?)
	local col = color or RetroTheme.Colors.Bright
	local sz = tickSize or 4
	local offsets = {
		{ ax = 0, ay = 0, px = 0, py = 0 },
		{ ax = 1, ay = 0, px = 1, py = 0 },
		{ ax = 0, ay = 1, px = 0, py = 1 },
		{ ax = 1, ay = 1, px = 1, py = 1 },
	}
	for i, o in offsets do
		local tick = Instance.new("Frame")
		tick.Name = "CornerTick_" .. tostring(i)
		tick.AnchorPoint = Vector2.new(o.ax, o.ay)
		tick.Position = UDim2.fromScale(o.px, o.py)
		tick.Size = UDim2.fromOffset(sz, sz)
		tick.BackgroundColor3 = col
		tick.BorderSizePixel = 0
		tick.ZIndex = 7
		tick.Parent = parent
	end
end

function RetroTheme.AddScanlines(parent: GuiObject, lineCount: number?, transparency: number?)
	local existing = parent:FindFirstChild("ScanlinesOverlay")
	if existing then
		existing:Destroy()
	end

	local overlay = Instance.new("Frame")
	overlay.Name = "ScanlinesOverlay"
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.BackgroundTransparency = 1
	overlay.ClipsDescendants = true
	overlay.ZIndex = 6
	overlay.Parent = parent

	local count = lineCount or 18
	local alpha = transparency or 0.85
	for i = 0, count - 1 do
		local line = Instance.new("Frame")
		line.Name = "Scan" .. tostring(i)
		line.Size = UDim2.new(1, 0, 0, 1)
		line.Position = UDim2.new(0, 0, (i + 0.5) / count, 0)
		line.BackgroundColor3 = Color3.new(0, 0, 0)
		line.BackgroundTransparency = alpha
		line.BorderSizePixel = 0
		line.ZIndex = 6
		line.Parent = overlay
	end
end

function RetroTheme.AddHeaderSlab(parent: GuiObject, title: string, heightPx: number?): TextLabel
	local h = heightPx or 20
	local slab = Instance.new("Frame")
	slab.Name = "HeaderSlab"
	slab.Size = UDim2.new(1, 0, 0, h)
	slab.Position = UDim2.fromOffset(0, 0)
	slab.BackgroundColor3 = RetroTheme.Colors.Amber
	slab.BorderSizePixel = 0
	slab.ZIndex = 3
	slab.Parent = parent

	local lbl = Instance.new("TextLabel")
	lbl.Name = "HeaderText"
	lbl.Size = UDim2.new(1, -12, 1, 0)
	lbl.Position = UDim2.fromOffset(6, 0)
	lbl.BackgroundTransparency = 1
	lbl.Font = RetroTheme.Fonts.Mono
	lbl.TextSize = 13
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.TextColor3 = RetroTheme.Colors.Ink
	lbl.Text = title
	lbl.ZIndex = 4
	lbl.Parent = slab

	return lbl
end

function RetroTheme.BuildSegmentedBar(
	parent: GuiObject,
	segments: number,
	pos: UDim2,
	size: UDim2
): (Frame, { Frame })
	local container = Instance.new("Frame")
	container.Name = "SegmentedBar"
	container.Position = pos
	container.Size = size
	container.BackgroundColor3 = RetroTheme.Colors.Track
	container.BorderSizePixel = 0
	container.ZIndex = 3
	container.Parent = parent

	local stroke = Instance.new("UIStroke")
	stroke.Color = RetroTheme.Colors.Dim
	stroke.Thickness = 1
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = container

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Left
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Padding = UDim.new(0, 2)
	layout.Parent = container

	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 2)
	pad.PaddingRight = UDim.new(0, 2)
	pad.PaddingTop = UDim.new(0, 2)
	pad.PaddingBottom = UDim.new(0, 2)
	pad.Parent = container

	local cells: { Frame } = {}
	for i = 1, segments do
		local cell = Instance.new("Frame")
		cell.Name = "Seg_" .. tostring(i)
		cell.Size = UDim2.new(1 / segments, -2, 1, 0)
		cell.BackgroundColor3 = RetroTheme.Colors.TrackSlotEmpty
		cell.BorderSizePixel = 0
		cell.ZIndex = 4
		cell.Parent = container
		table.insert(cells, cell)
	end

	return container, cells
end

function RetroTheme.UpdateSegmentedBar(cells: { Frame }, filled: number, fillColor: Color3?)
	local activeCol = fillColor or RetroTheme.Colors.Amber
	for i, cell in cells do
		if i <= filled then
			cell.BackgroundColor3 = activeCol
			cell.BackgroundTransparency = 0
		else
			cell.BackgroundColor3 = RetroTheme.Colors.TrackSlotEmpty
			cell.BackgroundTransparency = 0.2
		end
	end
end

function RetroTheme.AddTextStroke(lbl: TextLabel, thickness: number?)
	local stroke = Instance.new("UIStroke")
	stroke.Color = RetroTheme.Colors.Ink
	stroke.Thickness = thickness or 2
	stroke.LineJoinMode = Enum.LineJoinMode.Bevel
	stroke.Parent = lbl
end

return RetroTheme
