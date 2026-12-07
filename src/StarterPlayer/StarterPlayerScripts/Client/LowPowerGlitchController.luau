--!strict
-- Subtle, burst-paced Retro CRT screen glitch when near death (low battery or low HP).
-- Edge-focused and burst-limited so it warns clearly without obscuring gameplay or annoying the player.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Janitor = require(ReplicatedStorage:WaitForChild("Packages"):WaitForChild("janitor"))
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local LowPowerGlitchMath = require(Shared:WaitForChild("LowPowerGlitchMath"))
local RetroTheme = require(Shared:WaitForChild("RetroTheme"))
local UpgradeConfig = require(Shared:WaitForChild("UpgradeConfig"))

local LowPowerGlitchController = {}

local function isReducedMotion(): boolean
	local ok, val = pcall(function()
		return (GuiService :: any).ReducedMotionEnabled == true
	end)
	return ok and val == true
end

local function makeEdgeStrip(
	parent: Instance,
	name: string,
	pos: UDim2,
	size: UDim2,
	color: Color3,
	rotationDeg: number?
): (Frame, UIGradient?)
	local f = Instance.new("Frame")
	f.Name = name
	f.Position = pos
	f.Size = size
	f.BackgroundColor3 = color
	f.BackgroundTransparency = 1
	f.BorderSizePixel = 0
	f.Active = false
	f.ZIndex = 1
	f.Parent = parent

	local grad: UIGradient? = nil
	if rotationDeg ~= nil then
		local g = Instance.new("UIGradient")
		g.Rotation = rotationDeg
		g.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(1, 1),
		})
		g.Parent = f
		grad = g
	end
	return f, grad
end

function LowPowerGlitchController.Init()
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")
	local C = RetroTheme.Colors
	local G = Config.LOW_POWER_GLITCH

	local gui = Instance.new("ScreenGui")
	gui.Name = "LowPowerGlitchGui"
	gui.DisplayOrder = 4 -- behind PowerHud (5) and ScrapItHUD (10) so buttons/text stay clear
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.Enabled = false
	gui.Parent = playerGui

	local edgeFrame = Instance.new("Frame")
	edgeFrame.Name = "EdgeFrame"
	edgeFrame.Size = UDim2.fromScale(1, 1)
	edgeFrame.BackgroundTransparency = 1
	edgeFrame.Active = false
	edgeFrame.ZIndex = 1
	edgeFrame.Parent = gui

	-- Soft outer vignette strips (fading inward via UIGradient) + crisp 2px inner CRT edge lines
	local edgeVignettes: { Frame } = {}
	local edgeLines: { Frame } = {}

	local vTop = makeEdgeStrip(edgeFrame, "VignetteTop", UDim2.fromOffset(0, 0), UDim2.new(1, 0, 0, 26), C.Alert, 90)
	local vBot = makeEdgeStrip(edgeFrame, "VignetteBottom", UDim2.new(0, 0, 1, -26), UDim2.new(1, 0, 0, 26), C.Alert, 270)
	local vLeft = makeEdgeStrip(edgeFrame, "VignetteLeft", UDim2.fromOffset(0, 0), UDim2.new(0, 22, 1, 0), C.Alert, 0)
	local vRight = makeEdgeStrip(edgeFrame, "VignetteRight", UDim2.new(1, -22, 0, 0), UDim2.new(0, 22, 1, 0), C.Alert, 180)
	table.insert(edgeVignettes, vTop)
	table.insert(edgeVignettes, vBot)
	table.insert(edgeVignettes, vLeft)
	table.insert(edgeVignettes, vRight)

	local lTop = makeEdgeStrip(edgeFrame, "LineTop", UDim2.fromOffset(0, 0), UDim2.new(1, 0, 0, 2), C.Alert, nil)
	local lBot = makeEdgeStrip(edgeFrame, "LineBottom", UDim2.new(0, 0, 1, -2), UDim2.new(1, 0, 0, 2), C.Alert, nil)
	local lLeft = makeEdgeStrip(edgeFrame, "LineLeft", UDim2.fromOffset(0, 0), UDim2.new(0, 2, 1, 0), C.Alert, nil)
	local lRight = makeEdgeStrip(edgeFrame, "LineRight", UDim2.new(1, -2, 0, 0), UDim2.new(0, 2, 1, 0), C.Alert, nil)
	table.insert(edgeLines, lTop)
	table.insert(edgeLines, lBot)
	table.insert(edgeLines, lLeft)
	table.insert(edgeLines, lRight)

	-- Sharp 8-bit corner pixel brackets
	local cornerParts: { Frame } = {}
	local inset = 8
	local armLen = 14
	local cornerSpecs = {
		{ ax = 0, ay = 0, px = 0, ox = inset, py = 0, oy = inset, w = armLen, h = 2 },
		{ ax = 0, ay = 0, px = 0, ox = inset, py = 0, oy = inset, w = 2, h = armLen },
		{ ax = 1, ay = 0, px = 1, ox = -inset, py = 0, oy = inset, w = armLen, h = 2 },
		{ ax = 1, ay = 0, px = 1, ox = -inset, py = 0, oy = inset, w = 2, h = armLen },
		{ ax = 0, ay = 1, px = 0, ox = inset, py = 1, oy = -inset, w = armLen, h = 2 },
		{ ax = 0, ay = 1, px = 0, ox = inset, py = 1, oy = -inset, w = 2, h = armLen },
		{ ax = 1, ay = 1, px = 1, ox = -inset, py = 1, oy = -inset, w = armLen, h = 2 },
		{ ax = 1, ay = 1, px = 1, ox = -inset, py = 1, oy = -inset, w = 2, h = armLen },
	}
	for i, sp in ipairs(cornerSpecs) do
		local tick = Instance.new("Frame")
		tick.Name = "CornerBracket_" .. tostring(i)
		tick.AnchorPoint = Vector2.new(sp.ax, sp.ay)
		tick.Position = UDim2.new(sp.px, sp.ox, sp.py, sp.oy)
		tick.Size = UDim2.fromOffset(sp.w, sp.h)
		tick.BackgroundColor3 = C.Alert
		tick.BackgroundTransparency = 1
		tick.BorderSizePixel = 0
		tick.Active = false
		tick.ZIndex = 2
		tick.Parent = edgeFrame
		table.insert(cornerParts, tick)
	end

	-- Pooled CRT horizontal scan-tear slices (never created/destroyed mid-frame)
	local tearSlices: { Frame } = {}
	local sliceConfigs = {
		{ Name = "TearPrimary", Color = C.Alert, Height = 2 },
		{ Name = "TearChroma", Color = C.Bright, Height = 1 },
		{ Name = "TearDropout", Color = C.Bg, Height = 3 },
	}
	for _, cfg in ipairs(sliceConfigs) do
		local s = Instance.new("Frame")
		s.Name = cfg.Name
		s.Size = UDim2.new(0.45, 0, 0, cfg.Height)
		s.BackgroundColor3 = cfg.Color
		s.BackgroundTransparency = 1
		s.BorderSizePixel = 0
		s.Visible = false
		s.Active = false
		s.ZIndex = 3
		s.Parent = gui
		table.insert(tearSlices, s)
	end

	-- Camera-scoped ColorCorrectionEffect (keeps Lighting untouched so AtmosphereController owns PostApocCC)
	local cc: ColorCorrectionEffect? = nil
	local function ensureCC()
		local cam = workspace.CurrentCamera
		if not cam then
			return
		end
		if cc and cc.Parent == cam then
			return
		end
		if cc then
			cc:Destroy()
		end
		local existing = cam:FindFirstChild("LowPowerGlitchCC")
		if existing and existing:IsA("ColorCorrectionEffect") then
			cc = existing
		else
			local created = Instance.new("ColorCorrectionEffect")
			created.Name = "LowPowerGlitchCC"
			created.Enabled = false
			created.Saturation = 0
			created.TintColor = Color3.new(1, 1, 1)
			created.Parent = cam
			cc = created
		end
	end
	ensureCC()
	workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(ensureCC)

	local targetSeverity = 0
	local smoothedSeverity = 0
	local burstTimer = 0
	local burstStepTimer = 0
	local burstStep = 0
	local nextBurstIn = 0.6
	local lastBurstAt = -10
	local currentHumanoid: Humanoid? = nil
	local boundCharacter: Model? = nil
	local characterCleanup = Janitor.new()

	local function hideBurstSlices()
		for _, sl in ipairs(tearSlices) do
			sl.Visible = false
		end
		edgeFrame.Position = UDim2.fromOffset(0, 0)
	end

	local function resetVisualsImmediate()
		targetSeverity = 0
		smoothedSeverity = 0
		burstTimer = 0
		burstStep = 0
		hideBurstSlices()
		gui.Enabled = false
		if cc then
			cc.Enabled = false
			cc.Saturation = 0
			cc.TintColor = Color3.new(1, 1, 1)
		end
	end

	local function recomputeSeverity()
		local hum = currentHumanoid
		local isAlive = hum ~= nil and hum.Health > 0
		if not isAlive then
			targetSeverity = 0
			return
		end

		local stats = UpgradeConfig.GetPlayerStats(player)
		local maxP = (player:GetAttribute("MaxPower") :: number?) or stats.MaxPower or Config.POWER_MAX
		local curP = (player:GetAttribute("Power") :: number?) or maxP
		local charging = player:GetAttribute("PowerCharging") == true

		local powerRatio = curP / math.max(1, maxP)
		local healthRatio = if hum then hum.Health / math.max(1, hum.MaxHealth) else 1

		local prevZero = targetSeverity <= 0
		targetSeverity = LowPowerGlitchMath.ComputeSeverity(
			powerRatio,
			healthRatio,
			charging,
			isAlive,
			G.START_RATIO,
			G.CRITICAL_RATIO
		)

		-- Nudge next burst soon upon crossing into danger, guarded by MIN_BURST_GAP
		if prevZero and targetSeverity > 0 then
			nextBurstIn = math.min(nextBurstIn, 0.08)
		end
	end

	local function hookCharacter(character: Model?)
		if character == boundCharacter or (character ~= nil and character ~= player.Character) then
			return
		end
		boundCharacter = character
		characterCleanup:Cleanup()
		currentHumanoid = nil

		if not character then
			resetVisualsImmediate()
			return
		end

		local hum = character:FindFirstChildOfClass("Humanoid")
			or character:WaitForChild("Humanoid", 3) :: Humanoid?
		if boundCharacter ~= character then
			return
		end
		if not hum or not character.Parent then
			resetVisualsImmediate()
			return
		end
		currentHumanoid = hum
		characterCleanup:Add(hum.HealthChanged:Connect(recomputeSeverity))
		characterCleanup:Add(hum.Died:Connect(resetVisualsImmediate))
		recomputeSeverity()
	end

	player.CharacterAdded:Connect(hookCharacter)
	player.CharacterRemoving:Connect(function(character)
		if boundCharacter == character then
			hookCharacter(nil)
		end
	end)
	if player.Character then
		task.spawn(hookCharacter, player.Character)
	end

	player:GetAttributeChangedSignal("Power"):Connect(recomputeSeverity)
	player:GetAttributeChangedSignal("MaxPower"):Connect(recomputeSeverity)
	player:GetAttributeChangedSignal("PowerCharging"):Connect(recomputeSeverity)
	recomputeSeverity()

	local function applyBurstStep(sev: number, stepIndex: number)
		local jitterMax = math.max(4, math.round(G.MAX_SLICE_JITTER_PX * (0.45 + 0.55 * sev)))
		local dir = if stepIndex % 2 == 1 then 1 else -1
		local jitterX = dir * math.random(4, jitterMax)

		-- Keep slices strictly in outer top/bottom bands (never blocking center crosshair)
		local topBand = math.random() < 0.5
		local yA = if topBand then (0.04 + math.random() * 0.16) else (0.78 + math.random() * 0.16)
		local yB = if topBand then (0.79 + math.random() * 0.15) else (0.05 + math.random() * 0.15)

		local slPrimary = tearSlices[1]
		local slChroma = tearSlices[2]
		local slDropout = tearSlices[3]

		local widthA = 0.28 + math.random() * 0.42
		local xStartA = math.clamp(math.random() * (1 - widthA), 0, 1 - widthA)
		slPrimary.Position = UDim2.new(xStartA, jitterX, yA, 0)
		slPrimary.Size = UDim2.new(widthA, 0, 0, 2)
		slPrimary.BackgroundColor3 = if stepIndex == 2 then C.Amber else C.Alert
		slPrimary.BackgroundTransparency = math.clamp(0.76 - 0.16 * sev, 0.54, 0.80)
		slPrimary.Visible = true

		slChroma.Position = UDim2.new(xStartA, -math.round(jitterX * 0.7), yA, 4)
		slChroma.Size = UDim2.new(widthA * 0.85, 0, 0, 1)
		slChroma.BackgroundColor3 = if stepIndex == 1 then C.Flash else C.Bright
		slChroma.BackgroundTransparency = math.clamp(0.82 - 0.14 * sev, 0.62, 0.86)
		slChroma.Visible = true

		local widthB = 0.35 + math.random() * 0.50
		local xStartB = math.clamp(math.random() * (1 - widthB), 0, 1 - widthB)
		slDropout.Position = UDim2.new(xStartB, -jitterX, yB, 0)
		slDropout.Size = UDim2.new(widthB, 0, 0, 2)
		slDropout.BackgroundTransparency = math.clamp(0.72 - 0.14 * sev, 0.52, 0.78)
		slDropout.Visible = true

		local edgeShift = math.clamp(math.round(jitterX * 0.25), -4, 4)
		edgeFrame.Position = UDim2.fromOffset(edgeShift, 0)
	end

	RunService.RenderStepped:Connect(function(dt: number)
		local safeDt = math.min(dt, 0.05)
		local fadeSpeed = if targetSeverity > smoothedSeverity then 8.0 else 5.5
		smoothedSeverity += (targetSeverity - smoothedSeverity) * math.min(1, safeDt * fadeSpeed)

		if targetSeverity <= 0 and smoothedSeverity < 0.015 then
			if gui.Enabled or (cc and cc.Enabled) then
				resetVisualsImmediate()
			end
			return
		end

		gui.Enabled = true
		local reduced = isReducedMotion()

		-- Calm breathing edge perimeter (no rapid strobing)
		local pulseFreq = 1.15 + smoothedSeverity * 1.05
		local pulseWave = 0.5 + 0.5 * math.sin(os.clock() * pulseFreq * math.pi * 2)
		local baseEdgeAlpha = G.MIN_EDGE_ALPHA - (G.MIN_EDGE_ALPHA - G.MAX_EDGE_ALPHA) * smoothedSeverity
		local edgeAlpha = math.clamp(baseEdgeAlpha - (0.05 * pulseWave * smoothedSeverity), 0.56, 0.96)
		local vigAlpha = math.clamp(edgeAlpha + 0.09, 0.68, 0.98)

		for _, v in ipairs(edgeVignettes) do
			v.BackgroundTransparency = vigAlpha
		end
		for _, l in ipairs(edgeLines) do
			l.BackgroundTransparency = edgeAlpha
		end
		local cornerAlpha = math.clamp(edgeAlpha - 0.12, 0.42, 0.92)
		for _, cPart in ipairs(cornerParts) do
			cPart.BackgroundTransparency = cornerAlpha
		end

		if cc then
			cc.Enabled = true
			cc.Saturation = G.MAX_DESATURATION * smoothedSeverity
			cc.TintColor = Color3.new(1, 1, 1):Lerp(C.Alert, 0.08 * smoothedSeverity)
		end

		if reduced or targetSeverity <= 0 then
			if burstTimer > 0 then
				burstTimer = 0
				hideBurstSlices()
			end
			return
		end

		-- Burst scheduler: brief ~110ms 3-step CRT sync-tear separated by 0.85–2.1s calm intervals
		if burstTimer > 0 then
			burstTimer -= safeDt
			burstStepTimer -= safeDt
			if burstTimer <= 0 then
				burstTimer = 0
				hideBurstSlices()
			elseif burstStepTimer <= 0 then
				burstStep += 1
				burstStepTimer = G.BURST_DURATION / 3
				applyBurstStep(smoothedSeverity, burstStep)
			end
		else
			nextBurstIn -= safeDt
			local now = os.clock()
			if nextBurstIn <= 0 and (now - lastBurstAt) >= G.MIN_BURST_GAP then
				lastBurstAt = now
				burstTimer = G.BURST_DURATION
				burstStep = 1
				burstStepTimer = G.BURST_DURATION / 3
				applyBurstStep(smoothedSeverity, burstStep)

				local baseInterval = LowPowerGlitchMath.ComputeBurstInterval(
					targetSeverity,
					G.BURST_INTERVAL_MIN,
					G.BURST_INTERVAL_MAX
				)
				nextBurstIn = baseInterval * (0.82 + math.random() * 0.36)
			end
		end
	end)
end

return LowPowerGlitchController
