--!strict
-- Junk rain: during an active shift, junk drops on players who are deep in the yard.
-- A red warning ring shows first (JUNK_RAIN_WARN_TIME), then TrashService.DropJunk lets the piece fall
-- through the normal collapse path, so collapse damage hits and a Barrier NULL FIELD can catch it.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local ScrapLoopMath = require(Shared:WaitForChild("ScrapLoopMath"))

local TrashService = require(script.Parent:WaitForChild("TrashService"))

local JunkRainService = {}

local warnFolder: Folder

local function warnAndDrop(pos: Vector3)
	local d = Config.JUNK_RAIN_WARN_RADIUS * 2
	local ring = Instance.new("Part")
	ring.Name = "JunkRainWarning"
	ring.Shape = Enum.PartType.Cylinder
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CanTouch = false
	ring.CastShadow = false
	ring.Material = Enum.Material.Neon
	ring.Color = Color3.fromRGB(255, 60, 40)
	ring.Transparency = 0.35
	ring.Size = Vector3.new(0.2, d, d)
	ring.CFrame = CFrame.new(pos + Vector3.new(0, 0.15, 0)) * CFrame.Angles(0, 0, math.rad(90))
	ring.Parent = warnFolder
	TweenService:Create(ring, TweenInfo.new(Config.JUNK_RAIN_WARN_TIME), { Size = Vector3.new(0.2, d * 0.35, d * 0.35), Transparency = 0.05 }):Play()
	task.wait(Config.JUNK_RAIN_WARN_TIME)
	ring:Destroy()
	TrashService.DropJunk(pos.X, pos.Z, Config.JUNK_RAIN_HEIGHT)
end

function JunkRainService.Init()
	local folder = Instance.new("Folder")
	folder.Name = "JunkRain"
	folder.Parent = workspace
	warnFolder = folder

	if RunService:IsStudio() then
		-- dev/test hook: ServerStorage.DevDropJunk:Invoke(position) drops junk there with the warning ring
		local hook = Instance.new("BindableFunction")
		hook.Name = "DevDropJunk"
		hook.OnInvoke = function(pos: Vector3)
			task.spawn(warnAndDrop, pos)
			return true
		end
		hook.Parent = ServerStorage
	end

	task.spawn(function()
		local rng = Random.new()
		while true do
			task.wait(Config.JUNK_RAIN_INTERVAL)
			if ReplicatedStorage:GetAttribute("MatchState") ~= "Active" then
				continue
			end
			for _, player in Players:GetPlayers() do
				local character = player.Character
				local hum = character and character:FindFirstChildOfClass("Humanoid")
				local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
				if not hum or not root or hum.Health <= 0 then
					continue
				end
				local flat = Vector3.new(root.Position.X, 0, root.Position.Z).Magnitude
				if ScrapLoopMath.JunkRainHits(flat, Config.JUNK_RAIN_MIN_DIST, rng:NextNumber(), Config.JUNK_RAIN_CHANCE) then
					local a = rng:NextNumber(0, math.pi * 2)
					local r = rng:NextNumber(0, Config.JUNK_RAIN_SPREAD)
					local groundPos = root.Position - Vector3.new(0, 3, 0) + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
					task.spawn(warnAndDrop, groundPos)
				end
			end
		end
	end)
end

return JunkRainService
