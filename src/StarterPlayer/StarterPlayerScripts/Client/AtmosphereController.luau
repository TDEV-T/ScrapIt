--!strict
-- Wasteland atmosphere: synced Day/Night cycle, bright golden-ochre dusty mist, and layered dusty wind soundscape.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local SfxPlayer = require(script.Parent:WaitForChild("SfxPlayer"))

local AtmosphereController = {}

local DUST_PUFF_TEX = "rbxassetid://118454347940956"
local DUST_GUST_ROLES = { "DustGust1", "DustGust2", "DustGust3" }

type LightingKeyframe = {
	Hour: number,
	Brightness: number,
	Exposure: number,
	Ambient: Color3,
	OutdoorAmbient: Color3,
	AtmoDensity: number,
	AtmoHaze: number,
	AtmoGlare: number,
	AtmoColor: Color3,
	AtmoDecay: Color3,
	CCBrightness: number,
	CCContrast: number,
	CCSaturation: number,
	CCTint: Color3,
	CloudCover: number,
	CloudDensity: number,
	CloudColor: Color3,
	WorklightGain: number,
}

-- WALL-E bright warm sunlit aesthetic: clear sunny blue-sky overhead blending into light honey-gold
-- horizon dust so compacted trash skyscrapers pop vividly for kids; night stays bright cobalt twilight.
local KEYFRAMES: { LightingKeyframe } = {
	{
		Hour = 0.0,
		Brightness = 1.55,
		Exposure = 0.14,
		Ambient = Color3.fromRGB(98, 106, 138),
		OutdoorAmbient = Color3.fromRGB(146, 158, 196),
		AtmoDensity = 0.14,
		AtmoHaze = 1.4,
		AtmoGlare = 0.16,
		AtmoColor = Color3.fromRGB(134, 158, 206),
		AtmoDecay = Color3.fromRGB(88, 102, 148),
		CCBrightness = 0.03,
		CCContrast = 0.05,
		CCSaturation = 0.04,
		CCTint = Color3.fromRGB(238, 242, 255),
		CloudCover = 0.42,
		CloudDensity = 0.44,
		CloudColor = Color3.fromRGB(142, 154, 192),
		WorklightGain = 1.0,
	},
	{
		Hour = 6.5,
		Brightness = 2.45,
		Exposure = 0.16,
		Ambient = Color3.fromRGB(134, 122, 104),
		OutdoorAmbient = Color3.fromRGB(186, 174, 152),
		AtmoDensity = 0.16,
		AtmoHaze = 1.5,
		AtmoGlare = 0.25,
		AtmoColor = Color3.fromRGB(246, 212, 156),
		AtmoDecay = Color3.fromRGB(168, 186, 216),
		CCBrightness = 0.04,
		CCContrast = 0.05,
		CCSaturation = 0.08,
		CCTint = Color3.fromRGB(255, 246, 224),
		CloudCover = 0.44,
		CloudDensity = 0.46,
		CloudColor = Color3.fromRGB(255, 238, 204),
		WorklightGain = 0.35,
	},
	{
		Hour = 12.0,
		Brightness = 2.85,
		Exposure = 0.14,
		Ambient = Color3.fromRGB(142, 134, 122),
		OutdoorAmbient = Color3.fromRGB(198, 190, 174),
		AtmoDensity = 0.12,
		AtmoHaze = 1.25,
		AtmoGlare = 0.24,
		AtmoColor = Color3.fromRGB(248, 226, 176),
		AtmoDecay = Color3.fromRGB(140, 192, 238),
		CCBrightness = 0.05,
		CCContrast = 0.06,
		CCSaturation = 0.15,
		CCTint = Color3.fromRGB(255, 250, 238),
		CloudCover = 0.42,
		CloudDensity = 0.46,
		CloudColor = Color3.fromRGB(255, 248, 232),
		WorklightGain = 0.10,
	},
	{
		Hour = 17.5,
		Brightness = 2.30,
		Exposure = 0.15,
		Ambient = Color3.fromRGB(134, 118, 98),
		OutdoorAmbient = Color3.fromRGB(186, 166, 142),
		AtmoDensity = 0.18,
		AtmoHaze = 1.6,
		AtmoGlare = 0.28,
		AtmoColor = Color3.fromRGB(250, 198, 134),
		AtmoDecay = Color3.fromRGB(172, 146, 186),
		CCBrightness = 0.04,
		CCContrast = 0.06,
		CCSaturation = 0.08,
		CCTint = Color3.fromRGB(255, 242, 218),
		CloudCover = 0.46,
		CloudDensity = 0.48,
		CloudColor = Color3.fromRGB(255, 214, 168),
		WorklightGain = 0.55,
	},
	{
		Hour = 20.0,
		Brightness = 1.65,
		Exposure = 0.14,
		Ambient = Color3.fromRGB(106, 110, 142),
		OutdoorAmbient = Color3.fromRGB(156, 164, 198),
		AtmoDensity = 0.15,
		AtmoHaze = 1.45,
		AtmoGlare = 0.16,
		AtmoColor = Color3.fromRGB(148, 168, 212),
		AtmoDecay = Color3.fromRGB(102, 114, 158),
		CCBrightness = 0.03,
		CCContrast = 0.05,
		CCSaturation = 0.05,
		CCTint = Color3.fromRGB(242, 244, 255),
		CloudCover = 0.44,
		CloudDensity = 0.46,
		CloudColor = Color3.fromRGB(154, 164, 198),
		WorklightGain = 0.90,
	},
}

-- Post-collapse grade: push every keyframe toward a dim, dusty grey-ochre world with heavy distance haze.
local RUIN_TINT = Color3.fromRGB(150, 138, 118)
for _, k in ipairs(KEYFRAMES) do
	k.Brightness *= 0.62
	k.Exposure -= 0.06
	k.Ambient = k.Ambient:Lerp(RUIN_TINT, 0.45)
	k.OutdoorAmbient = k.OutdoorAmbient:Lerp(RUIN_TINT, 0.5)
	k.AtmoDensity = math.min(0.55, k.AtmoDensity * 2.3)
	k.AtmoHaze *= 1.7
	k.AtmoColor = k.AtmoColor:Lerp(Color3.fromRGB(176, 150, 116), 0.6)
	k.AtmoDecay = k.AtmoDecay:Lerp(Color3.fromRGB(110, 98, 88), 0.6)
	k.CCContrast += 0.08
	k.CCSaturation -= 0.28
	k.CCTint = k.CCTint:Lerp(Color3.fromRGB(226, 208, 178), 0.55)
	k.CloudCover = math.min(1, k.CloudCover + 0.3)
	k.CloudDensity = math.min(1, k.CloudDensity + 0.2)
	k.CloudColor = k.CloudColor:Lerp(Color3.fromRGB(120, 110, 100), 0.6)
end

local function lerpNum(a: number, b: number, t: number): number
	return a + (b - a) * t
end

local function sampleKeyframes(hour: number): (LightingKeyframe, LightingKeyframe, number)
	local h = hour % 24
	for i = 1, #KEYFRAMES - 1 do
		local a = KEYFRAMES[i]
		local b = KEYFRAMES[i + 1]
		if h >= a.Hour and h <= b.Hour then
			local alpha = (h - a.Hour) / math.max(0.001, b.Hour - a.Hour)
			return a, b, alpha
		end
	end
	local a = KEYFRAMES[#KEYFRAMES]
	local b = KEYFRAMES[1]
	local alpha = (h - a.Hour) / math.max(0.001, 24.0 - a.Hour)
	return a, b, math.clamp(alpha, 0, 1)
end

-- Create a looped ambient bed on the Ambience SoundGroup with random start offset & gentle fade-in
local function createAmbienceBed(role: string, targetVol: number): Sound?
	local def = SfxPlayer.GetDef(role)
	if not def then
		return nil
	end
	local folder = SoundService:FindFirstChild("ScrapItSFX") or SoundService
	local ambGroup = SfxPlayer.GetAmbienceGroup()

	local s = Instance.new("Sound")
	s.Name = role
	s.SoundId = def.Id
	s.Looped = true
	s.Volume = 0
	s.PlaybackSpeed = def.PitchMin
	if ambGroup then
		s.SoundGroup = ambGroup
	end
	s.Parent = folder
	pcall(function()
		if def.Length > 4 then
			s.TimePosition = math.random() * (def.Length * 0.7)
		end
		s:Play()
		TweenService:Create(
			s,
			TweenInfo.new(2.0, Enum.EasingStyle.Sine, Enum.EasingDirection.Out),
			{ Volume = targetVol }
		):Play()
	end)
	return s
end

local function createDustEmitter(
	parent: Attachment,
	rate: number,
	size: number,
	speed: number,
	transparency: number
): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Texture = DUST_PUFF_TEX
	e.Color = ColorSequence.new(Color3.fromRGB(224, 192, 114), Color3.fromRGB(178, 146, 82))
	e.LightEmission = 0.06
	e.LightInfluence = 0.90
	e.Rate = rate
	e.Lifetime = NumberRange.new(3.5, 6.5)
	e.Speed = NumberRange.new(speed * 0.5, speed)
	e.SpreadAngle = Vector2.new(180, 25)
	e.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, size * 0.65),
		NumberSequenceKeypoint.new(1, size * 1.45),
	})
	e.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.28, transparency),
		NumberSequenceKeypoint.new(0.72, transparency),
		NumberSequenceKeypoint.new(1, 1),
	})
	e.Rotation = NumberRange.new(0, 360)
	e.RotSpeed = NumberRange.new(-18, 18)
	e.WindAffectsDrag = true
	e.Shape = Enum.ParticleEmitterShape.Box
	e.Parent = parent
	return e
end

local function ensureWorklight(target: BasePart?, name: string, baseBrightness: number): PointLight?
	if not target then
		return nil
	end
	local existing = target:FindFirstChild(name)
	if existing and existing:IsA("PointLight") then
		existing.Color = Color3.fromRGB(255, 192, 96)
		return existing
	end
	local light = Instance.new("PointLight")
	light.Name = name
	light.Color = Color3.fromRGB(255, 192, 96)
	light.Range = 38
	light.Brightness = baseBrightness
	light.Shadows = false
	light.Parent = target
	return light
end

function AtmosphereController.Init()
	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
	if not atmosphere then
		atmosphere = Instance.new("Atmosphere")
		atmosphere.Parent = Lighting
	end

	local cc = Lighting:FindFirstChild("PostApocCC") :: ColorCorrectionEffect?
	if not cc then
		cc = Instance.new("ColorCorrectionEffect")
		cc.Name = "PostApocCC"
		cc.Parent = Lighting
	end

	local bloom = Lighting:FindFirstChildOfClass("BloomEffect")
	if bloom then
		bloom.Intensity = 0.34
		bloom.Size = 24
		bloom.Threshold = 1.65
	end

	-- Far blur: near/mid stays sharp, the distant junk skyline softens into the haze
	local dof = Lighting:FindFirstChildOfClass("DepthOfFieldEffect")
	if not dof then
		dof = Instance.new("DepthOfFieldEffect")
		dof.Parent = Lighting
	end
	dof.FarIntensity = 0.75
	dof.NearIntensity = 0
	dof.FocusDistance = 45
	dof.InFocusRadius = 35

	local sunRays = Lighting:FindFirstChildOfClass("SunRaysEffect")
	if sunRays then
		sunRays.Intensity = 0.07
		sunRays.Spread = 0.55
	end

	local clouds = Workspace.Terrain:FindFirstChildOfClass("Clouds")
	if not clouds then
		clouds = Instance.new("Clouds")
		clouds.Parent = Workspace.Terrain
	end

	local compactor = Workspace:FindFirstChild("Compactor")
	local compLight = ensureWorklight(
		if compactor then compactor:FindFirstChild("StatusScreen") :: BasePart? else nil,
		"WorkLight",
		1.2
	)
	local gridStation = Workspace:FindFirstChild("CubeDeliveryStation")
	local gridLight = ensureWorklight(
		if gridStation then gridStation:FindFirstChild("GridScreen") :: BasePart? else nil,
		"WorkLight",
		1.2
	)
	local powerDock = Workspace:FindFirstChild("PowerDock")
	local dockLed = if powerDock then powerDock:FindFirstChild("LED") else nil
	local dockLight = if dockLed then dockLed:FindFirstChildOfClass("PointLight") else nil
	if dockLight then
		dockLight.Color = Color3.fromRGB(255, 192, 96)
	end

	-- Golden dusty haze drifting around camera (no rain)
	local dustAnchor = Instance.new("Part")
	dustAnchor.Name = "DustAnchor"
	dustAnchor.Anchored = true
	dustAnchor.CanCollide = false
	dustAnchor.CanQuery = false
	dustAnchor.CanTouch = false
	dustAnchor.Transparency = 1
	dustAnchor.Size = Vector3.new(75, 1, 75)
	dustAnchor.Parent = Workspace

	local dustAtt = Instance.new("Attachment")
	dustAtt.Parent = dustAnchor
	local haze = createDustEmitter(dustAtt, 4, 18, 5, 0.90)
	local grit = createDustEmitter(dustAtt, 18, 0.32, 12, 0.66)
	grit.Lifetime = NumberRange.new(1.5, 3.0)

	-- Layered dusty wind soundscape (LihFolk Vault Ambient Soundscapes pattern: bed stack + sparse one-shot pool)
	local desertWind = createAmbienceBed("AmbienceDesertWind", 0.075)
	local windHowl = createAmbienceBed("AmbienceWindHowl", 0.035)
	local windRumble = createAmbienceBed("AmbienceRumble", 0.032)

	-- 3-voice positional dust-gust one-shot pool (never repeats the same variant back-to-back)
	local ambGroup = SfxPlayer.GetAmbienceGroup()
	local gustVoices: { { Attach: Attachment, Sound: Sound, BusyUntil: number } } = {}
	for i = 1, 3 do
		local att = Instance.new("Attachment")
		att.Name = "DustGustAttach_" .. tostring(i)
		att.Parent = dustAnchor

		local s = Instance.new("Sound")
		s.Name = "DustGustVoice_" .. tostring(i)
		s.RollOffMode = Enum.RollOffMode.InverseTapered
		s.RollOffMinDistance = 12
		s.RollOffMaxDistance = 75
		if ambGroup then
			s.SoundGroup = ambGroup
		end
		s.Parent = att
		table.insert(gustVoices, { Attach = att, Sound = s, BusyUntil = 0 })
	end

	task.spawn(function()
		local lastIdx = 0
		while dustAnchor.Parent do
			task.wait(7 + math.random() * 8)
			local idx = math.random(1, #DUST_GUST_ROLES)
			if idx == lastIdx then
				idx = (idx % #DUST_GUST_ROLES) + 1
			end
			lastIdx = idx

			local role = DUST_GUST_ROLES[idx]
			local def = SfxPlayer.GetDef(role)
			if def then
				local now = os.clock()
				local chosen = gustVoices[1]
				for _, v in ipairs(gustVoices) do
					if v.BusyUntil <= now then
						chosen = v
						break
					elseif v.BusyUntil < chosen.BusyUntil then
						chosen = v
					end
				end

				local angle = math.random() * math.pi * 2
				local radius = 14 + math.random() * 20
				chosen.Attach.Position = Vector3.new(math.cos(angle) * radius, math.random() * 5, math.sin(angle) * radius)
				local pitch = def.PitchMin + math.random() * (def.PitchMax - def.PitchMin)
				chosen.Sound.SoundId = def.Id
				chosen.Sound.PlaybackSpeed = pitch
				chosen.Sound.Volume = def.Volume * (0.75 + math.random() * 0.4)
				chosen.Sound.TimePosition = def.StartOffset
				pcall(function()
					chosen.Sound:Play()
				end)
				chosen.BusyUntil = now + (def.Length / math.max(0.5, pitch)) + 0.2
			end
		end
	end)

	local bedsReady = false
	task.delay(2.1, function()
		bedsReady = true
	end)

	local fallbackCycleStart = Workspace:GetServerTimeNow()

	RunService.RenderStepped:Connect(function()
		local cam = Workspace.CurrentCamera
		if cam then
			dustAnchor.CFrame = CFrame.new(cam.CFrame.Position + Vector3.new(0, 2, 0))
		end

		local serverTime = Workspace:GetServerTimeNow()
		local cycleStartAttr = ReplicatedStorage:GetAttribute("DayCycleStart")
		local cycleStart = if typeof(cycleStartAttr) == "number" then cycleStartAttr else fallbackCycleStart
		local elapsed = math.max(0, serverTime - cycleStart)
		local debugHour = Workspace:GetAttribute("DebugClockTime")
		local hour = if typeof(debugHour) == "number"
			then (debugHour % 24)
			else (Config.START_CLOCK_TIME + (elapsed / Config.DAY_CYCLE_SECONDS) * 24) % 24

		local a, b, alpha = sampleKeyframes(hour)

		Lighting.ClockTime = hour
		Lighting.Brightness = lerpNum(a.Brightness, b.Brightness, alpha)
		Lighting.ExposureCompensation = lerpNum(a.Exposure, b.Exposure, alpha)
		Lighting.Ambient = a.Ambient:Lerp(b.Ambient, alpha)
		Lighting.OutdoorAmbient = a.OutdoorAmbient:Lerp(b.OutdoorAmbient, alpha)

		atmosphere.Density = lerpNum(a.AtmoDensity, b.AtmoDensity, alpha)
		atmosphere.Haze = lerpNum(a.AtmoHaze, b.AtmoHaze, alpha)
		atmosphere.Glare = lerpNum(a.AtmoGlare, b.AtmoGlare, alpha)
		atmosphere.Color = a.AtmoColor:Lerp(b.AtmoColor, alpha)
		atmosphere.Decay = a.AtmoDecay:Lerp(b.AtmoDecay, alpha)

		cc.Brightness = lerpNum(a.CCBrightness, b.CCBrightness, alpha)
		cc.Contrast = lerpNum(a.CCContrast, b.CCContrast, alpha)
		cc.Saturation = lerpNum(a.CCSaturation, b.CCSaturation, alpha)
		cc.TintColor = a.CCTint:Lerp(b.CCTint, alpha)

		clouds.Cover = lerpNum(a.CloudCover, b.CloudCover, alpha)
		clouds.Density = lerpNum(a.CloudDensity, b.CloudDensity, alpha)
		clouds.Color = a.CloudColor:Lerp(b.CloudColor, alpha)

		local workGain = lerpNum(a.WorklightGain, b.WorklightGain, alpha)
		if compLight then
			compLight.Brightness = 0.35 + workGain * 1.75
		end
		if gridLight then
			gridLight.Brightness = 0.35 + workGain * 1.75
		end
		if dockLight then
			dockLight.Brightness = 0.45 + workGain * 1.9
		end

		local gust = 0.5 + 0.5 * math.sin(serverTime * 0.35) * math.sin(serverTime * 0.13 + 1)
		Workspace.GlobalWind = Vector3.new(9 + gust * 15, 0, 3 + gust * 5)
		grit.Rate = 14 + gust * 22
		haze.Rate = 3 + gust * 3

		if bedsReady then
			if desertWind then
				desertWind.Volume = 0.075 + gust * 0.06
			end
			if windHowl then
				windHowl.Volume = 0.02 + gust * 0.04
			end
			if windRumble then
				windRumble.Volume = 0.025 + gust * 0.018
			end
		end
	end)
end

return AtmosphereController
