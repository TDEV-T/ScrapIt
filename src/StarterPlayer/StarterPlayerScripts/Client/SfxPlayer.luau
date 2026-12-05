--!strict
-- Pooled, preload-safe client SFX & Chill BGM mixer (Compressor + Warm EQ + per-role cooldowns)

local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SoundBank = require(Shared:WaitForChild("SoundBank"))

local SfxPlayer = {}

local VOICE_POOL_SIZE = 4
local pools: { [string]: { Sounds: { Sound }, Index: number, Def: SoundBank.SoundDef } } = {}
local lastPlayedAt: { [string]: number } = {}
local bgmSound: Sound? = nil
local musicGroupRef: SoundGroup? = nil
local musicMuted = false
local initialized = false

function SfxPlayer.Init()
	if initialized then
		return
	end
	initialized = true

	-- Main Simulator SFX bus with Compressor + Warm EQ so overlapping pops never spike loudly
	local soundGroup = SoundService:FindFirstChild("ScrapItSFXGroup") :: SoundGroup?
	if not soundGroup then
		soundGroup = Instance.new("SoundGroup")
		soundGroup.Name = "ScrapItSFXGroup"
		soundGroup.Volume = 0.88
		soundGroup.Parent = SoundService
	end

	if not soundGroup:FindFirstChild("SimLimiter") then
		local comp = Instance.new("CompressorSoundEffect")
		comp.Name = "SimLimiter"
		comp.Threshold = -14
		comp.Ratio = 4.5
		comp.Attack = 0.01
		comp.Release = 0.12
		comp.GainMakeup = 0
		comp.Parent = soundGroup
	end

	local existingEq = soundGroup:FindFirstChild("WarmMixEQ")
	if existingEq and existingEq:IsA("EqualizerSoundEffect") then
		existingEq.HighGain = -6.0
		existingEq.MidGain = -1.0
		existingEq.LowGain = 1.5
	else
		local eq = Instance.new("EqualizerSoundEffect")
		eq.Name = "WarmMixEQ"
		eq.HighGain = -6.0
		eq.MidGain = -1.0
		eq.LowGain = 1.5
		eq.Parent = soundGroup
	end

	-- Separate Music bus so chill sunset lofi stays gentle under SFX and supports instant mute toggle
	local musicGroup = SoundService:FindFirstChild("ScrapItMusicGroup") :: SoundGroup?
	if not musicGroup then
		musicGroup = Instance.new("SoundGroup")
		musicGroup.Name = "ScrapItMusicGroup"
		musicGroup.Volume = 1.0
		musicGroup.Parent = SoundService

		local musicEq = Instance.new("EqualizerSoundEffect")
		musicEq.Name = "WarmMusicEQ"
		musicEq.HighGain = -3.0
		musicEq.MidGain = 0
		musicEq.LowGain = 1.0
		musicEq.Parent = musicGroup
	end

	musicGroupRef = musicGroup

	local folder = SoundService:FindFirstChild("ScrapItSFX")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "ScrapItSFX"
		folder.Parent = SoundService
	end

	local toPreload: { Instance } = {}
	for role, def in SoundBank do
		if def.Looped then
			local m = Instance.new("Sound")
			m.Name = role
			m.SoundId = def.Id
			m.Volume = def.Volume
			m.Looped = true
			m.SoundGroup = musicGroup
			m.Parent = folder
			bgmSound = m
			table.insert(toPreload, m)
		else
			local voices: { Sound } = {}
			for i = 1, VOICE_POOL_SIZE do
				local s = Instance.new("Sound")
				s.Name = string.format("%s_%d", role, i)
				s.SoundId = def.Id
				s.Volume = def.Volume
				s.SoundGroup = soundGroup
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
			bgmSound:Play()
		end
	end)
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

		local basePitch = def.PitchMin + math.random() * (def.PitchMax - def.PitchMin)
		sound.PlaybackSpeed = math.clamp(basePitch * (pitchMult or 1), 0.5, 1.65)
		sound.Volume = math.clamp(def.Volume * (volumeMult or 1), 0, 0.9)
		sound.TimePosition = def.StartOffset
		sound:Play()
	end)
end

function SfxPlayer.IsMusicMuted(): boolean
	return musicMuted
end

function SfxPlayer.SetMusicMuted(muted: boolean)
	musicMuted = muted
	pcall(function()
		if musicGroupRef then
			musicGroupRef.Volume = if muted then 0 else 1.0
		end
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
