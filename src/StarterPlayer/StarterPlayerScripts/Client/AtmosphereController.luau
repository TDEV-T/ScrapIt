--!strict
-- Wasteland atmosphere: synced Day/Night cycle, bright golden-ochre dusty mist (no rain), and ambient beds.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local SfxPlayer = require(script.Parent:WaitForChild("SfxPlayer"))

local AtmosphereController = {}

local WIND_SOUND = "rbxassetid://9125742262" -- ProSoundEffects windy bed
local RUMBLE_SOUND = "rbxassetid://9112775624" -- ProSoundEffects eerie wasteland rumble
local DUST_PUFF_TEX = "rbxassetid://118454347940956"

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
		Brightness = 2.65,
		Exposure = 0.12,
		Ambient = Color3.fromRGB(132, 122, 108),
		OutdoorAmbient = Color3.fromRGB(184, 176, 158),
		AtmoDensity = 0.15,
		AtmoHaze = 1.4,
		AtmoGlare = 0.22,
		AtmoColor = Color3.fromRGB(245, 222, 168),
		AtmoDecay = Color3.fromRGB(140, 184, 224),
		CCBrightness = 0.04,
		CCContrast = 0.05,
		CCSaturation = 0.10,
		CCTint = Color3.fromRGB(255, 248, 232),
		CloudCover = 0.42,
		CloudDensity = 0.46,
		CloudColor = Color3.fromRGB(255, 246, 226),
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

local function loopSound(id: string, volume: number): Sound
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Looped = true
	s.Volume = volume
	s.Parent = SoundService
	pcall(function()
		s:Play()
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

	-- Subtle dark wasteland wind + low rumble bed under moody BGM (scaled by Audio Config)
	local ambScale = SfxPlayer.GetAmbienceScale()
	local wind = loopSound(WIND_SOUND, 0.055 * ambScale)
	local rumble = loopSound(RUMBLE_SOUND, 0.042 * ambScale)
	SfxPlayer.OnAudioConfigChanged(function()
		rumble.Volume = 0.042 * SfxPlayer.GetAmbienceScale()
	end)

	RunService.RenderStepped:Connect(function()
		local cam = Workspace.CurrentCamera
		if cam then
			dustAnchor.CFrame = CFrame.new(cam.CFrame.Position + Vector3.new(0, 2, 0))
		end

		local serverTime = Workspace:GetServerTimeNow()
		local debugHour = Workspace:GetAttribute("DebugClockTime")
		local hour = if typeof(debugHour) == "number"
			then (debugHour % 24)
			else (Config.START_CLOCK_TIME + (serverTime / Config.DAY_CYCLE_SECONDS) * 24) % 24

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
		wind.Volume = (0.04 + gust * 0.045) * SfxPlayer.GetAmbienceScale()
	end)
end

return AtmosphereController
