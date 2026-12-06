--!strict
-- Pooled, preload-safe client SFX & Dusty Wind BGM/Ambience mixer (Compressor + Warm/Dusty EQ + Live Audio Config)

local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local SoundBank = require(Shared:WaitForChild("SoundBank"))

local SfxPlayer = {}

local VOICE_POOL_SIZE = 4
local BASE_SFX_BUS_VOLUME = 0.95

local pools: { [string]: { Sounds: { Sound }, Index: number, Def: SoundBank.SoundDef } } = {}
local lastPlayedAt: { [string]: number } = {}
local bgmSound: Sound? = nil
local musicGroupRef: SoundGroup? = nil
local ambienceGroupRef: SoundGroup? = nil
local sfxGroupRef: SoundGroup? = nil
local musicMuted = false
local initialized = false

local audioMix: { [string]: number } = {}
for k, v in pairs(Config.AUDIO) do
	audioMix[k] = v
end

local configListeners: { () -> () } = {}

local function clampGain(key: string, val: number): number
	if key == "Master" or key == "BGM" or key == "SFX" or key == "Ambience" then
		return math.clamp(val, 0, 1.0)
	end
	return math.clamp(val, 0, 1.5)
end

local function applyBusMix()
	pcall(function()
		local master = audioMix.Master or 1.0
		local sfx = audioMix.SFX or 1.0
		local bgm = audioMix.BGM or 1.0

		if sfxGroupRef then
			sfxGroupRef.Volume = math.clamp(BASE_SFX_BUS_VOLUME * master * sfx, 0, 1.0)
		end
		if musicGroupRef then
			musicGroupRef.Volume = if musicMuted then 0 else math.clamp(master * bgm, 0, 1.0)
		end
		if ambienceGroupRef then
			ambienceGroupRef.Volume = math.clamp(master * (audioMix.Ambience or 1.0), 0, 1.0)
		end
		if bgmSound then
			local def = SoundBank.SimBGM
			if def then
				bgmSound.Volume = def.Volume
			end
		end
	end)
end

local function notifyConfigListeners()
	applyBusMix()
	for _, cb in ipairs(configListeners) do
		task.spawn(cb)
	end
end

local function applyWarmDeepEQ(sound: Sound)
	if sound:FindFirstChild("WarmDeepEQ") then
		return
	end
	local deepEq = Instance.new("EqualizerSoundEffect")
	deepEq.Name = "WarmDeepEQ"
	deepEq.HighGain = -12.0
	deepEq.MidGain = -2.5
	deepEq.LowGain = 5.0
	deepEq.Parent = sound
end

function SfxPlayer.Init()
	if initialized then
		return
	end
	initialized = true

	-- Main Simulator SFX bus with gentle limiter so hits never duck breaks or pickups
	local soundGroup = SoundService:FindFirstChild("ScrapItSFXGroup") :: SoundGroup?
	if not soundGroup then
		soundGroup = Instance.new("SoundGroup")
		soundGroup.Name = "ScrapItSFXGroup"
		soundGroup.Parent = SoundService
	end
	sfxGroupRef = soundGroup

	local existingComp = soundGroup:FindFirstChild("SimLimiter")
	local comp: CompressorSoundEffect
	if existingComp and existingComp:IsA("CompressorSoundEffect") then
		comp = existingComp
	else
		comp = Instance.new("CompressorSoundEffect")
		comp.Name = "SimLimiter"
		comp.Parent = soundGroup
	end
	comp.Threshold = -6
	comp.Ratio = 2.0
	comp.Attack = 0.02
	comp.Release = 0.10
	comp.GainMakeup = 0.5

	local existingEq = soundGroup:FindFirstChild("WarmMixEQ")
	local eq: EqualizerSoundEffect
	if existingEq and existingEq:IsA("EqualizerSoundEffect") then
		eq = existingEq
	else
		eq = Instance.new("EqualizerSoundEffect")
		eq.Name = "WarmMixEQ"
		eq.Parent = soundGroup
	end
	-- Lo-fi rounded SFX shelf: roll off harsh digital highs while keeping warm mid/low punch
	eq.HighGain = -4.5
	eq.MidGain = 1.2
	eq.LowGain = 2.2

	local existingReverb = soundGroup:FindFirstChild("LofiRoom")
	local sfxReverb: ReverbSoundEffect
	if existingReverb and existingReverb:IsA("ReverbSoundEffect") then
		sfxReverb = existingReverb
	else
		sfxReverb = Instance.new("ReverbSoundEffect")
		sfxReverb.Name = "LofiRoom"
		sfxReverb.Parent = soundGroup
	end
	sfxReverb.DryLevel = 0
	sfxReverb.WetLevel = -22
	sfxReverb.DecayTime = 0.42
	sfxReverb.Density = 0.65
	sfxReverb.Diffusion = 0.65

	-- Separate Music bus tuned warm & lo-fi tape under SFX, with instant mute toggle
	local musicGroup = SoundService:FindFirstChild("ScrapItMusicGroup") :: SoundGroup?
	if not musicGroup then
		musicGroup = Instance.new("SoundGroup")
		musicGroup.Name = "ScrapItMusicGroup"
		musicGroup.Parent = SoundService
	end

	local existingMusicEq = musicGroup:FindFirstChild("WarmMusicEQ")
	local musicEq: EqualizerSoundEffect
	if existingMusicEq and existingMusicEq:IsA("EqualizerSoundEffect") then
		musicEq = existingMusicEq
	else
		musicEq = Instance.new("EqualizerSoundEffect")
		musicEq.Name = "WarmMusicEQ"
		musicEq.Parent = musicGroup
	end
	-- Authentic lo-fi vinyl/cassette roll-off
	musicEq.HighGain = -8.0
	musicEq.MidGain = 1.5
	musicEq.LowGain = 2.8

	local existingChorus = musicGroup:FindFirstChild("LofiTapeWow")
	local tapeWow: ChorusSoundEffect
	if existingChorus and existingChorus:IsA("ChorusSoundEffect") then
		tapeWow = existingChorus
	else
		tapeWow = Instance.new("ChorusSoundEffect")
		tapeWow.Name = "LofiTapeWow"
		tapeWow.Parent = musicGroup
	end
	tapeWow.Depth = 0.09
	tapeWow.Mix = 0.14
	tapeWow.Rate = 0.35

	musicGroupRef = musicGroup

	-- Dedicated Ambience bus for dusty wind beds & sparse gust one-shots (never masks gameplay SFX)
	local ambienceGroup = SoundService:FindFirstChild("ScrapItAmbienceGroup") :: SoundGroup?
	if not ambienceGroup then
		ambienceGroup = Instance.new("SoundGroup")
		ambienceGroup.Name = "ScrapItAmbienceGroup"
		ambienceGroup.Parent = SoundService
	end

	local existingAmbEq = ambienceGroup:FindFirstChild("DustyWindEQ")
	local ambEq: EqualizerSoundEffect
	if existingAmbEq and existingAmbEq:IsA("EqualizerSoundEffect") then
		ambEq = existingAmbEq
	else
		ambEq = Instance.new("EqualizerSoundEffect")
		ambEq.Name = "DustyWindEQ"
		ambEq.Parent = ambienceGroup
	end
	ambEq.HighGain = -6.0
	ambEq.MidGain = 0.0
	ambEq.LowGain = 2.0

	ambienceGroupRef = ambienceGroup
	applyBusMix()

	local folder = SoundService:FindFirstChild("ScrapItSFX")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "ScrapItSFX"
		folder.Parent = SoundService
	end

	local toPreload: { Instance } = {}
	for role, def in SoundBank do
		if def.IsMusic then
			local m = Instance.new("Sound")
			m.Name = role
			m.SoundId = def.Id
			m.Volume = 0
			m.PlaybackSpeed = def.PitchMin
			m.Looped = true
			m.SoundGroup = musicGroup
			m.Parent = folder
			bgmSound = m
			table.insert(toPreload, m)
		elseif def.Looped or def.Category == "Ambience" then
			local t = Instance.new("Sound")
			t.Name = role .. "_Template"
			t.SoundId = def.Id
			t.Volume = 0
			t.Looped = def.Looped == true
			t.SoundGroup = if def.Category == "Ambience" then ambienceGroup else soundGroup
			t.Parent = folder
			table.insert(toPreload, t)
		else
			local voices: { Sound } = {}
			for i = 1, VOICE_POOL_SIZE do
				local s = Instance.new("Sound")
				s.Name = string.format("%s_%d", role, i)
				s.SoundId = def.Id
				s.Volume = def.Volume
				s.SoundGroup = soundGroup
				if def.WarmDeep then
					applyWarmDeepEQ(s)
				end
				s.Parent = folder
				table.insert(voices, s)
				if i == 1 then
					table.insert(toPreload, s)
				end
			end
			pools[role] = {
				Sounds = voices,
				Index = 1,
				Def = def,
			}
		end
	end

	task.spawn(function()
		pcall(function()
			ContentProvider:PreloadAsync(toPreload)
		end)
		if bgmSound and not musicMuted and not bgmSound.IsPlaying then
			local def = SoundBank.SimBGM
			if def and def.Length > 10 then
				bgmSound.TimePosition = math.random() * (def.Length * 0.65)
			end
			bgmSound.Volume = 0
			bgmSound:Play()
			TweenService:Create(
				bgmSound,
				TweenInfo.new(2.0, Enum.EasingStyle.Sine, Enum.EasingDirection.Out),
				{ Volume = if def then def.Volume else 0.15 }
			):Play()
		end
	end)
end

function SfxPlayer.GetAudioGain(key: string): number
	return audioMix[key] or 1.0
end

function SfxPlayer.GetAudioConfig(): { [string]: number }
	local copy: { [string]: number } = {}
	for k, v in pairs(audioMix) do
		copy[k] = v
	end
	return copy
end

function SfxPlayer.GetCategoryGain(category: string?): number
	if not category then
		return 1.0
	end
	return audioMix[category] or 1.0
end

function SfxPlayer.GetAmbienceScale(): number
	return (audioMix.Master or 1.0) * (audioMix.Ambience or 1.0)
end

function SfxPlayer.GetAmbienceGroup(): SoundGroup?
	if not initialized then
		SfxPlayer.Init()
	end
	return ambienceGroupRef
end

function SfxPlayer.SetAudioGain(key: string, value: number)
	audioMix[key] = clampGain(key, value)
	if key == "BGM" and musicMuted and audioMix[key] > 0 then
		musicMuted = false
	end
	notifyConfigListeners()
end

function SfxPlayer.ResetAudioConfig()
	for k, v in pairs(Config.AUDIO) do
		audioMix[k] = v
	end
	musicMuted = false
	notifyConfigListeners()
end

function SfxPlayer.OnAudioConfigChanged(callback: () -> ())
	table.insert(configListeners, callback)
end

function SfxPlayer.Play(role: string, pitchMult: number?, volumeMult: number?)
	pcall(function()
		if not initialized then
			SfxPlayer.Init()
		end
		local entry = pools[role]
		if not entry then
			return
		end

		local def = entry.Def
		local now = os.clock()
		local minGap = def.MinGap or 0.045
		if lastPlayedAt[role] and now - lastPlayedAt[role] < minGap then
			return
		end
		lastPlayedAt[role] = now

		local voices = entry.Sounds
		local sound = voices[entry.Index]
		entry.Index = (entry.Index % #voices) + 1

		local catGain = SfxPlayer.GetCategoryGain(def.Category)
		local basePitch = def.PitchMin + math.random() * (def.PitchMax - def.PitchMin)
		sound.PlaybackSpeed = math.clamp(basePitch * (pitchMult or 1), 0.5, 1.65)
		sound.Volume = math.clamp(def.Volume * (volumeMult or 1) * catGain, 0, 0.95)
		sound.TimePosition = def.StartOffset
		sound:Play()
	end)
end

function SfxPlayer.CreateSpatialLoop(role: string, parent: Instance, minDist: number?, maxDist: number?): Sound?
	local created: Sound? = nil
	pcall(function()
		if not initialized then
			SfxPlayer.Init()
		end
		local def = SoundBank[role]
		if not def then
			return
		end
		local existing = parent:FindFirstChild("Loop_" .. role)
		if existing and existing:IsA("Sound") then
			created = existing
			return
		end
		local s = Instance.new("Sound")
		s.Name = "Loop_" .. role
		s.SoundId = def.Id
		s.Volume = 0
		s.PlaybackSpeed = def.PitchMin
		s.Looped = true
		s.RollOffMode = Enum.RollOffMode.InverseTapered
		s.RollOffMinDistance = minDist or 14
		s.RollOffMaxDistance = maxDist or 75
		if sfxGroupRef then
			s.SoundGroup = sfxGroupRef
		end
		if def.WarmDeep then
			applyWarmDeepEQ(s)
		end
		s.Parent = parent
		created = s
	end)
	return created
end

function SfxPlayer.GetDef(role: string): SoundBank.SoundDef?
	return SoundBank[role]
end

function SfxPlayer.IsMusicMuted(): boolean
	return musicMuted
end

function SfxPlayer.SetMusicMuted(muted: boolean)
	musicMuted = muted
	pcall(function()
		applyBusMix()
		if bgmSound then
			if muted then
				bgmSound:Pause()
			else
				bgmSound:Resume()
				if not bgmSound.IsPlaying then
					bgmSound:Play()
				end
			end
		end
	end)
end

function SfxPlayer.ToggleMusic(): boolean
	SfxPlayer.SetMusicMuted(not musicMuted)
	return musicMuted
end

return SfxPlayer
