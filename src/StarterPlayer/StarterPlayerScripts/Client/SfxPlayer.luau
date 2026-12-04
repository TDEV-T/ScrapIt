--!strict
-- Pooled, preload-safe client SFX player (fail-inert, never yields or breaks gameplay)

local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SoundBank = require(Shared:WaitForChild("SoundBank"))

local SfxPlayer = {}

local VOICE_POOL_SIZE = 4
local pools: { [string]: { Sounds: { Sound }, Index: number, Def: SoundBank.SoundDef } } = {}
local initialized = false

function SfxPlayer.Init()
	if initialized then
		return
	end
	initialized = true

	local folder = SoundService:FindFirstChild("ScrapItSFX")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "ScrapItSFX"
		folder.Parent = SoundService
	end

	local toPreload: { Instance } = {}
	for role, def in SoundBank do
		local voices: { Sound } = {}
		for i = 1, VOICE_POOL_SIZE do
			local s = Instance.new("Sound")
			s.Name = string.format("%s_%d", role, i)
			s.SoundId = def.Id
			s.Volume = def.Volume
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

	task.spawn(function()
		pcall(function()
			ContentProvider:PreloadAsync(toPreload)
		end)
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
		local voices = entry.Sounds
		local sound = voices[entry.Index]
		entry.Index = (entry.Index % #voices) + 1

		local def = entry.Def
		local basePitch = def.PitchMin + math.random() * (def.PitchMax - def.PitchMin)
		sound.PlaybackSpeed = math.clamp(basePitch * (pitchMult or 1), 0.5, 2.0)
		sound.Volume = math.clamp(def.Volume * (volumeMult or 1), 0, 1.5)
		sound.TimePosition = def.StartOffset
		sound:Play()
	end)
end

return SfxPlayer
