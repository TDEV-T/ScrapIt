--!strict
-- 8-bit Amber Phosphor CRT Terminal Theme (aligned with Knowledge/Retro CRT UI Direction.md & src/RetroTheme.luau).

local ToyTheme = {}

ToyTheme.Colors = {
	Bg = Color3.fromRGB(16, 11, 5),         -- CRT Glass #100B05
	Bezel = Color3.fromRGB(28, 20, 11),     -- Deep CRT Bezel #1C140B
	Track = Color3.fromRGB(36, 24, 10),     -- Recessed Track #24180A
	Gold = Color3.fromRGB(255, 174, 34),    -- Primary Amber Phosphor #FFAE22
	Amber = Color3.fromRGB(255, 174, 34),
	Cream = Color3.fromRGB(255, 218, 106),  -- Bright Peak Phosphor #FFDA6A
	Bright = Color3.fromRGB(255, 218, 106),
	Border = Color3.fromRGB(168, 106, 22),  -- Dim Phosphor #A86A16
	Dim = Color3.fromRGB(168, 106, 22),
	Ink = Color3.fromRGB(16, 11, 5),        -- Header Slab Ink
	Alert = Color3.fromRGB(255, 86, 48),    -- Alert Coral #FF5630
	Mint = Color3.fromRGB(218, 245, 112),   -- Credit Phosphor #DAF570
	Cyan = Color3.fromRGB(118, 232, 255),   -- Terminal Tech Cyan
	Flash = Color3.fromRGB(255, 244, 196),  -- Scan Tear Flash
}

ToyTheme.Fonts = {
	Pixel = Enum.Font.Arcade,
	Mono = Enum.Font.Code,
}

ToyTheme.Icons = {
	Scrap = "rbxassetid://136281200804750",
	Cube = "rbxassetid://99004087273470",
	Compactor = "rbxassetid://94004287870231",
	Cash = "rbxassetid://70510990025718",
	Power = "rbxassetid://110063946454732",
	Magnet = "rbxassetid://98177329071908",
	Turbo = "rbxassetid://86297903115876",
	ClassFighter = "rbxassetid://108702854935854",
	ClassBlackhole = "rbxassetid://137911582306950",
	ClassGojo = "rbxassetid://104034812593234",
}

function ToyTheme.MakeIcon(
	parent: Instance,
	imageId: string,
	sizePx: number,
	pos: UDim2,
	zIndex: number?,
	tint: Color3?
): ImageLabel
	local img = Instance.new("ImageLabel")
	img.BackgroundTransparency = 1
	img.Size = UDim2.fromOffset(sizePx, sizePx)
	img.Position = pos
	img.Image = imageId
	img.ResampleMode = Enum.ResamplerMode.Pixelated
	img.ScaleType = Enum.ScaleType.Fit
	if tint then
		img.ImageColor3 = tint
	end
	img.ZIndex = zIndex or 5
	img.Parent = parent
	return img
end

ToyTheme.StrokeThickness = 2

function ToyTheme.StylePanel(frame: GuiObject, strokeColor: Color3?, bgColor: Color3?, bgTransparency: number?)
	frame.BorderSizePixel = 0
	frame.BackgroundColor3 = bgColor or ToyTheme.Colors.Bg
	frame.BackgroundTransparency = if bgTransparency ~= nil then bgTransparency else 0.12
	frame.ClipsDescendants = true

	-- Retro CRT signature: sharp 8-bit corners (zero UICorner)
	for _, ch in frame:GetChildren() do
		if ch:IsA("UICorner") or ch.Name == "ToyBorder" or ch.Name == "RetroBorder" then
			ch:Destroy()
		end
	end

	local stroke = Instance.new("UIStroke")
	stroke.Name = "RetroBorder"
	stroke.Color = strokeColor or ToyTheme.Colors.Dim
	stroke.Thickness = ToyTheme.StrokeThickness
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.LineJoinMode = Enum.LineJoinMode.Miter
	stroke.Parent = frame
end

function ToyTheme.AddCornerTicks(parent: GuiObject, color: Color3?, tickSize: number?)
	for _, ch in parent:GetChildren() do
		if string.sub(ch.Name, 1, 11) == "CornerTick_" then
			ch:Destroy()
		end
	end
	local col = color or ToyTheme.Colors.Bright
	local sz = math.max(3, tickSize or 4)
	local offsets = {
		{ ax = 0, ay = 0, px = 0, ox = 2, py = 0, oy = 2 },
		{ ax = 1, ay = 0, px = 1, ox = -2, py = 0, oy = 2 },
		{ ax = 0, ay = 1, px = 0, ox = 2, py = 1, oy = -2 },
		{ ax = 1, ay = 1, px = 1, ox = -2, py = 1, oy = -2 },
	}
	for i, o in offsets do
		local tick = Instance.new("Frame")
		tick.Name = "CornerTick_" .. tostring(i)
		tick.AnchorPoint = Vector2.new(o.ax, o.ay)
		tick.Position = UDim2.new(o.px, o.ox, o.py, o.oy)
		tick.Size = UDim2.fromOffset(sz, sz)
		tick.BackgroundColor3 = col
		tick.BackgroundTransparency = 0.2
		tick.BorderSizePixel = 0
		tick.ZIndex = 9
		tick.Parent = parent
	end
end

function ToyTheme.AddScanlines(parent: GuiObject, lineCount: number?)
	local existing = parent:FindFirstChild("ScanlinesOverlay")
	if existing then
		existing:Destroy()
	end
	local container = Instance.new("Frame")
	container.Name = "ScanlinesOverlay"
	container.Size = UDim2.fromScale(1, 1)
	container.BackgroundTransparency = 1
	container.BorderSizePixel = 0
	container.ZIndex = 2
	container.Parent = parent

	local count = math.clamp(lineCount or 16, 4, 28)
	for i = 1, count do
		local line = Instance.new("Frame")
		line.Name = "Scan_" .. tostring(i)
		line.Position = UDim2.fromScale(0, (i - 1) / count)
		line.Size = UDim2.new(1, 0, 0, 1)
		line.BackgroundColor3 = Color3.new(0, 0, 0)
		line.BackgroundTransparency = 0.78
		line.BorderSizePixel = 0
		line.ZIndex = 2
		line.Parent = container
	end
end

function ToyTheme.AddHeaderSlab(parent: GuiObject, title: string, heightPx: number?, withCursor: boolean?): TextLabel
	local h = heightPx or 22
	local slab = Instance.new("Frame")
	slab.Name = "HeaderSlab"
	slab.Size = UDim2.new(1, 0, 0, h)
	slab.BackgroundColor3 = ToyTheme.Colors.Amber
	slab.BorderSizePixel = 0
	slab.ZIndex = 4
	slab.Parent = parent

	local lbl = Instance.new("TextLabel")
	lbl.Name = "HeaderText"
	lbl.Size = UDim2.new(1, -14, 1, 0)
	lbl.Position = UDim2.fromOffset(7, 0)
	lbl.BackgroundTransparency = 1
	lbl.Font = ToyTheme.Fonts.Mono
	lbl.TextSize = 13
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.TextColor3 = ToyTheme.Colors.Ink
	lbl.Text = title
	lbl.ZIndex = 5
	lbl.Parent = slab

	if withCursor ~= false then
		local baseTitle = title
		task.spawn(function()
			local on = true
			while slab.Parent and lbl.Parent do
				-- Only append cursor if HeaderText wasn't overwritten by external script, or preserve latest text
				local cur = lbl.Text
				local stripped = if string.sub(cur, -4) == " \226\150\136" then string.sub(cur, 1, #cur - 4) else cur
				if stripped ~= baseTitle then
					baseTitle = stripped
				end
				lbl.Text = if on then (baseTitle .. " \226\150\136") else baseTitle
				on = not on
				task.wait(0.5)
			end
		end)
	end

	return lbl
end

function ToyTheme.PlayGlitchIn(panel: GuiObject, basePosition: UDim2, baseTransparency: number?)
	local finalAlpha = if baseTransparency ~= nil then baseTransparency else 0.12
	local stroke = panel:FindFirstChild("RetroBorder") :: UIStroke?
	local finalStroke = if stroke then stroke.Color else ToyTheme.Colors.Dim

	local nextToken = ((panel:GetAttribute("_GlitchToken") :: number?) or 0) + 1
	panel:SetAttribute("_GlitchToken", nextToken)
	panel.Visible = true

	task.spawn(function()
		local offsets = { -9, 7, -4, 2, 0 }
		local alphas = { 0.42, 0.06, 0.30, 0.14, finalAlpha }

		local tear = Instance.new("Frame")
		tear.Name = "GlitchTear"
		tear.Size = UDim2.new(1, 0, 0, 4)
		tear.Position = UDim2.fromScale(0, 0.25)
		tear.BackgroundColor3 = ToyTheme.Colors.Flash
		tear.BackgroundTransparency = 0.35
		tear.BorderSizePixel = 0
		tear.ZIndex = 25
		tear.Parent = panel

		for step = 1, #offsets do
			if not panel.Parent or panel:GetAttribute("_GlitchToken") ~= nextToken or not panel.Visible then
				break
			end
			local ox = offsets[step]
			panel.Position = UDim2.new(basePosition.X.Scale, basePosition.X.Offset + ox, basePosition.Y.Scale, basePosition.Y.Offset)
			panel.BackgroundTransparency = alphas[step]
			if stroke then
				stroke.Color = if step % 2 == 1 then ToyTheme.Colors.Flash else ToyTheme.Colors.Amber
			end
			if tear.Parent then
				tear.Position = UDim2.new(0, ox, (step * 0.21) % 0.85, 0)
			end
			task.wait(0.026)
		end

		if tear.Parent then
			tear:Destroy()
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

return ToyTheme
