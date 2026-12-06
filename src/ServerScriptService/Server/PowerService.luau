--!strict
-- Server-owned battery: charge while standing on the PowerDock, drain elsewhere during an active run.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local UpgradeConfig = require(Shared:WaitForChild("UpgradeConfig"))

local PowerService = {}

local function isOnDock(position: Vector3): boolean
	local dock = workspace:FindFirstChild("PowerDock")
	local pad = dock and dock:FindFirstChild("Pad") :: BasePart?
	if not pad then
		return true -- no dock in the place: never drain, never kill
	end
	local flat = Vector3.new(position.X - pad.Position.X, 0, position.Z - pad.Position.Z)
	return flat.Magnitude <= pad.Size.Z / 2 -- Pad is a lying cylinder: X is height, Z is diameter
end

local function initPlayerPower(player: Player)
	local stats = UpgradeConfig.GetPlayerStats(player)
	player:SetAttribute("MaxPower", stats.MaxPower)
	player:SetAttribute("Power", stats.MaxPower)
	player:SetAttribute("PowerCharging", false)

	player.CharacterAdded:Connect(function()
		local curStats = UpgradeConfig.GetPlayerStats(player)
		player:SetAttribute("MaxPower", curStats.MaxPower)
		player:SetAttribute("Power", curStats.MaxPower)
		player:SetAttribute("PowerCharging", false)
	end)

	player:GetAttributeChangedSignal(UpgradeConfig.AttrName("Battery")):Connect(function()
		local oldMax = (player:GetAttribute("MaxPower") :: number?) or Config.POWER_MAX
		local newStats = UpgradeConfig.GetPlayerStats(player)
		local gain = math.max(0, newStats.MaxPower - oldMax)
		local curPower = (player:GetAttribute("Power") :: number?) or newStats.MaxPower
		player:SetAttribute("MaxPower", newStats.MaxPower)
		player:SetAttribute("Power", math.min(newStats.MaxPower, curPower + gain))
	end)
end

function PowerService.Init()
	Players.PlayerAdded:Connect(initPlayerPower)
	for _, player in Players:GetPlayers() do
		initPlayerPower(player)
	end

	RunService.Heartbeat:Connect(function(dt: number)
		local active = ReplicatedStorage:GetAttribute("MatchState") == "Active"
		for _, player in Players:GetPlayers() do
			local character = player.Character
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if not humanoid or not root or humanoid.Health <= 0 then
				continue
			end
<<<<<<< HEAD

			local stats = UpgradeConfig.GetPlayerStats(player)
			local maxPower = stats.MaxPower
			if player:GetAttribute("MaxPower") ~= maxPower then
				player:SetAttribute("MaxPower", maxPower)
			end

			local power = (player:GetAttribute("Power") :: number?) or maxPower
			local onDock = isOnDock(root.Position)
			if player:GetAttribute("PowerCharging") ~= onDock then
				player:SetAttribute("PowerCharging", onDock)
			end

			if onDock then
				power = math.min(maxPower, power + stats.PowerChargePerSec * dt)
			elseif active then
				power = math.max(0, power - stats.PowerDrainPerSec * dt)
			end

			power = math.clamp(power, 0, maxPower)
=======
			local power = (player:GetAttribute("Power") :: number?) or Config.POWER_MAX
			if isOnDock(root.Position) then
				power = math.min(Config.POWER_MAX, power + Config.POWER_CHARGE_PER_SEC * dt)
			elseif active then
				power = math.max(0, power - Config.POWER_DRAIN_PER_SEC * dt)
			end
>>>>>>> e9f7b4f63185f23951d1d1363c2ca986d9a9af81
			player:SetAttribute("Power", power)
			if power <= 0 then
				humanoid.Health = 0
			end
		end
	end)
end

return PowerService
