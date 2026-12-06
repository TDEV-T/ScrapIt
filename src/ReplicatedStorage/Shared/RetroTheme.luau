--!strict

local RetroTheme = {}

RetroTheme.Colors = {
	Bg = Color3.fromRGB(28, 38, 64),             -- Crisp Toy-Box Navy panel base
	Bezel = Color3.fromRGB(40, 54, 88),          -- Toy-Box Bezel slate
	Track = Color3.fromRGB(19, 27, 46),          -- Recessed dark navy meter track
	TrackSlotEmpty = Color3.fromRGB(54, 72, 112),-- Unlit brick slot
	Amber = Color3.fromRGB(255, 206, 56),        -- Primary Sunny Toy Gold
	Bright = Color3.fromRGB(255, 248, 224),      -- Crisp Cream-White text/active
	Dim = Color3.fromRGB(98, 138, 198),          -- Toy Sky-Steel border
	Ink = Color3.fromRGB(18, 26, 44),            -- Deep Navy outline/header ink
	Alert = Color3.fromRGB(255, 92, 82),         -- Toy Coral Red
	Cash = Color3.fromRGB(122, 248, 146),        -- Fresh Toy Mint-Lime
	Cube = Color3.fromRGB(255, 214, 72),         -- Sunny Cube Gold
	Flash = Color3.fromRGB(255, 252, 232),       -- Bright highlight flash
	Tech = Color3.fromRGB(82, 218, 255),         -- Toy Sky Cyan
	Battery = Color3.fromRGB(108, 244, 168),     -- Toy Mint Battery
	Overdrive = Color3.fromRGB(255, 148, 54),    -- Vibrant Tangerine
}

RetroTheme.Fonts = {
	Pixel = Enum.Font.Arcade,
	Mono = Enum.Font.Code,
}

RetroTheme.Icons = {
	Scrap = "rbxassetid://136281200804750",
	Cube = "rbxassetid://99004087273470",
	Compactor = "rbxassetid://94004287870231",
	Cash = "rbxassetid://70510990025718",
	Power = "rbxassetid://110063946454732",
	Magnet = "rbxassetid://98177329071908",
	Turbo = "rbxassetid://86297903115876",
}

RetroTheme.StrokeThickness = 3

function RetroTheme.StylePanel(
	frame: GuiObject,
	strokeColor: Color3?,
	bgColor: Color3?,
	bgTransparency: number?
)
	frame.BorderSizePixel = 0
	frame.BackgroundColor3 = bgColor or RetroTheme.Colors.Bg
	frame.BackgroundTransparency = if bgTransparency ~= nil then bgTransparency else 0.08
	frame.ClipsDescendants = true

	for _, ch in frame:GetChildren() do
		if ch:IsA("UICorner") or ch.Name == "RetroBorder" then
			ch:Destroy()
		end
	end

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = frame

	local stroke = Instance.new("UIStroke")
	stroke.Name = "RetroBorder"
	stroke.Color = strokeColor or RetroTheme.Colors.Dim
	stroke.Thickness = RetroTheme.StrokeThickness
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.LineJoinMode = Enum.LineJoinMode.Round
	stroke.Parent = frame
	return stroke
end

function RetroTheme.AddCornerTicks(parent: GuiObject, color: Color3?, tickSize: number?)
	-- Toy-brick corner stud rivets
	local col = color or RetroTheme.Colors.Bright
	local sz = math.max(4, tickSize or 4)
	local offsets = {
		{ ax = 0, ay = 0, px = 0, ox = 4, py = 0, oy = 4 },
		{ ax = 1, ay = 0, px = 1, ox = -4, py = 0, oy = 4 },
		{ ax = 0, ay = 1, px = 0, ox = 4, py = 1, oy = -4 },
		{ ax = 1, ay = 1, px = 1, ox = -4, py = 1, oy = -4 },
	}
	for i, o in offsets do
		local tick = Instance.new("Frame")
		tick.Name = "CornerTick_" .. tostring(i)
		tick.AnchorPoint = Vector2.new(o.ax, o.ay)
		tick.Position = UDim2.new(o.px, o.ox, o.py, o.oy)
		tick.Size = UDim2.fromOffset(sz, sz)
		tick.BackgroundColor3 = col
		tick.BackgroundTransparency = 0.25
		tick.BorderSizePixel = 0
		tick.ZIndex = 7
		tick.Parent = parent

		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(1, 0)
		c.Parent = tick
	end
end

function RetroTheme.AddScanlines(parent: GuiObject, _lineCount: number?, _transparency: number?)
	-- Toy-Brick glossy plastic top sheen (replaces dark CRT scanlines)
	local existing = parent:FindFirstChild("ScanlinesOverlay")
	if existing then
		existing:Destroy()
	end

	local overlay = Instance.new("Frame")
	overlay.Name = "ScanlinesOverlay"
	overlay.Size = UDim2.new(1, 0, 0.28, 0)
	overlay.Position = UDim2.fromOffset(0, 0)
	overlay.BackgroundColor3 = Color3.new(1, 1, 1)
	overlay.BackgroundTransparency = 0.90
	overlay.BorderSizePixel = 0
	overlay.ZIndex = 2
	overlay.Parent = parent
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

	-- Toy-brick raised stud dots across header slab (placed cleanly on right-center away from title & [X])
	local dotSize = math.max(4, math.floor(h * 0.28))
	for i = 1, 3 do
		local stud = Instance.new("Frame")
		stud.Name = "HeaderStud_" .. tostring(i)
		stud.AnchorPoint = Vector2.new(1, 0.5)
		stud.Position = UDim2.new(1, -38 - (i - 1) * (dotSize + 5), 0.5, 0)
		stud.Size = UDim2.fromOffset(dotSize, dotSize)
		stud.BackgroundColor3 = RetroTheme.Colors.Flash
		stud.BackgroundTransparency = 0.68
		stud.BorderSizePixel = 0
		stud.ZIndex = 3
		stud.Parent = slab

		local sc = Instance.new("UICorner")
		sc.CornerRadius = UDim.new(1, 0)
		sc.Parent = stud
	end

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
	layout.SortOrder = Enum.SortOrder.LayoutOrder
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
		cell.Name = string.format("Seg_%02d", i)
		cell.LayoutOrder = i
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

local function spawnTearSlice(parent: GuiObject, yScale: number, heightPx: number, color: Color3, alpha: number): Frame
	local slice = Instance.new("Frame")
	slice.Name = "GlitchTear"
	slice.Size = UDim2.new(1, 0, 0, heightPx)
	slice.Position = UDim2.fromScale(0, yScale)
	slice.BackgroundColor3 = color
	slice.BackgroundTransparency = alpha
	slice.BorderSizePixel = 0
	slice.ZIndex = 9
	slice.Parent = parent
	return slice
end

function RetroTheme.PlayGlitchIn(
	panel: GuiObject,
	basePosition: UDim2,
	baseTransparency: number?,
	baseStrokeColor: Color3?
)
	local finalAlpha = if baseTransparency ~= nil then baseTransparency else 0.14
	local stroke = panel:FindFirstChild("RetroBorder") :: UIStroke?
	local finalStroke = baseStrokeColor or (if stroke then stroke.Color else RetroTheme.Colors.Dim)

	local nextToken = ((panel:GetAttribute("_GlitchToken") :: number?) or 0) + 1
	panel:SetAttribute("_GlitchToken", nextToken)
	panel.Visible = true

	task.spawn(function()
		local offsets = { -11, 9, -6, 4, -2, 0 }
		local alphas = { 0.45, 0.04, 0.34, 0.08, 0.22, finalAlpha }
		local tears: { Frame } = {}

		local sliceA = spawnTearSlice(panel, 0.22, 5, RetroTheme.Colors.Flash, 0.35)
		local sliceB = spawnTearSlice(panel, 0.68, 3, RetroTheme.Colors.Bright, 0.45)
		table.insert(tears, sliceA)
		table.insert(tears, sliceB)

		for step = 1, #offsets do
			if not panel.Parent or panel:GetAttribute("_GlitchToken") ~= nextToken or not panel.Visible then
				break
			end
			local ox = offsets[step]
			panel.Position = UDim2.new(
				basePosition.X.Scale,
				basePosition.X.Offset + ox,
				basePosition.Y.Scale,
				basePosition.Y.Offset
			)
			panel.BackgroundTransparency = alphas[step]
			if stroke then
				stroke.Color = if step % 2 == 1 then RetroTheme.Colors.Flash else RetroTheme.Colors.Amber
			end
			if sliceA.Parent then
				sliceA.Position = UDim2.new(0, ox * 1.4, (step * 0.19) % 0.85, 0)
				sliceA.BackgroundTransparency = if step == #offsets then 1 else 0.28 + step * 0.08
			end
			if sliceB.Parent then
				sliceB.Position = UDim2.new(0, -ox, ((step * 0.37) + 0.4) % 0.88, 0)
				sliceB.BackgroundTransparency = if step == #offsets then 1 else 0.35 + step * 0.08
			end
			task.wait(0.028)
		end

		for _, sl in tears do
			if sl.Parent then
				sl:Destroy()
			end
		end

		if panel.Parent and panel:GetAttribute("_GlitchToken") == nextToken then
			panel.Position = basePosition
			panel.BackgroundTransparency = finalAlpha
			if stroke then
				stroke.Color = finalStroke
			end
		end
	end)
end

function RetroTheme.PlayGlitchPulse(panel: GuiObject, baseStrokeColor: Color3?)
	local stroke = panel:FindFirstChild("RetroBorder") :: UIStroke?
	local finalStroke = baseStrokeColor or (if stroke then stroke.Color else RetroTheme.Colors.Dim)
	local nextToken = ((panel:GetAttribute("_PulseToken") :: number?) or 0) + 1
	panel:SetAttribute("_PulseToken", nextToken)

	task.spawn(function()
		local tear = spawnTearSlice(panel, math.random() * 0.75, 4, RetroTheme.Colors.Flash, 0.42)
		for step = 1, 3 do
			if not panel.Parent or panel:GetAttribute("_PulseToken") ~= nextToken then
				break
			end
			if stroke then
				stroke.Color = if step % 2 == 1 then RetroTheme.Colors.Bright else RetroTheme.Colors.Amber
			end
			tear.Position = UDim2.fromScale(0, ((step * 0.31) + 0.12) % 0.85)
			tear.BackgroundTransparency = 0.4 + step * 0.14
			task.wait(0.03)
		end
		if tear.Parent then
			tear:Destroy()
		end
		if panel.Parent and stroke and panel:GetAttribute("_PulseToken") == nextToken then
			stroke.Color = finalStroke
		end
	end)
end

return RetroTheme
