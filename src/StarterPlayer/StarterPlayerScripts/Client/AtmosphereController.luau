--!strict
-- Wasteland ambience: drifting dust around the camera, gusts, and looping wind/rumble beds.

local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local AtmosphereController = {}

local WIND_SOUND = "rbxassetid://9125742262" -- ProSoundEffects "Plasma Trails Constant Airy Whooshing Windy"
local RUMBLE_SOUND = "rbxassetid://9112775624" -- ProSoundEffects "Eerie Presence 3"

local function loop(id: string, volume: number): Sound
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Looped = true
	s.Volume = volume
	s.Parent = SoundService
	s:Play()
	return s
end

local function emitter(parent: Attachment, rate: number, size: number, speed: number, transparency: number): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/smoke_main.dds"
	e.Color = ColorSequence.new(Color3.fromRGB(190, 156, 112), Color3.fromRGB(150, 118, 84))
	e.LightEmission = 0.05
	e.LightInfluence = 1
	e.Rate = rate
	e.Lifetime = NumberRange.new(4, 7)
	e.Speed = NumberRange.new(speed * 0.5, speed)
	e.SpreadAngle = Vector2.new(180, 25)
	e.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, size * 0.6),
		NumberSequenceKeypoint.new(1, size * 1.4),
	})
	e.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.3, transparency),
		NumberSequenceKeypoint.new(0.7, transparency),
		NumberSequenceKeypoint.new(1, 1),
	})
	e.Rotation = NumberRange.new(0, 360)
	e.RotSpeed = NumberRange.new(-20, 20)
	e.WindAffectsDrag = true
	e.Parent = parent
	return e
end

function AtmosphereController.Init()
	-- invisible anchor that follows the camera so dust is always around the player
	local anchor = Instance.new("Part")
	anchor.Name = "DustAnchor"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(70, 1, 70)
	anchor.Parent = Workspace

	local att = Instance.new("Attachment")
	att.Parent = anchor
	-- big soft haze puffs + small fast grit
	local haze = emitter(att, 6, 18, 6, 0.86)
	local grit = emitter(att, 40, 0.35, 14, 0.55)
	anchor.Shape = Enum.PartType.Block
	haze.Shape = Enum.ParticleEmitterShape.Box
	grit.Shape = Enum.ParticleEmitterShape.Box
	grit.Lifetime = NumberRange.new(1.5, 3)

	local wind = loop(WIND_SOUND, 0.35)
	loop(RUMBLE_SOUND, 0.18)

	local t = 0
	RunService.RenderStepped:Connect(function(dt)
		local cam = Workspace.CurrentCamera
		if cam then
			anchor.CFrame = CFrame.new(cam.CFrame.Position + Vector3.new(0, 2, 0))
		end
		-- slow gusts: wind, dust and volume swell together
		t += dt
		local gust = 0.5 + 0.5 * math.sin(t * 0.35) * math.sin(t * 0.13 + 1)
		Workspace.GlobalWind = Vector3.new(10 + gust * 18, 0, 4 + gust * 6)
		grit.Rate = 25 + gust * 60
		wind.Volume = 0.25 + gust * 0.3
	end)
end

return AtmosphereController
