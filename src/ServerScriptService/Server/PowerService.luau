--!strict
-- Server-owned battery: charge while standing on the PowerDock, drain elsewhere during an active run.
-- Exposes LowPowerRisk bonus luck when battery <= 45% off-dock, and drops 35% loose scrap on 0-battery shutdown.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local ScrapLoopMath = require(Shared:WaitForChild("ScrapLoopMath"))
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

function PowerService.RestorePower(player: Player, amount: number): number
	if not player.Parent or amount <= 0 then
		return 0
	end
	local stats = UpgradeConfig.GetPlayerStats(player)
	local cur = (player:GetAttribute("Power") :: number?) or stats.MaxPower
	local nextPwr = math.min(stats.MaxPower, cur + amount)
	player:SetAttribute("Power", nextPwr)
	return nextPwr - cur
end

local function initPlayerPower(player: Player)
	local stats = UpgradeConfig.GetPlayerStats(player)
	player:SetAttribute("MaxPower", stats.MaxPower)
	player:SetAttribute("Power", stats.MaxPower)
	player:SetAttribute("PowerCharging", false)
	player:SetAttribute("LowPowerRisk", false)

	player.CharacterAdded:Connect(function()
		local curStats = UpgradeConfig.GetPlayerStats(player)
		player:SetAttribute("MaxPower", curStats.MaxPower)
		player:SetAttribute("Power", curStats.MaxPower)
		player:SetAttribute("PowerCharging", false)
		player:SetAttribute("LowPowerRisk", false)
	end)

	local function syncMaxPowerFromStats()
		local oldMax = (player:GetAttribute("MaxPower") :: number?) or Config.POWER_MAX
		local newStats = UpgradeConfig.GetPlayerStats(player)
		local gain = math.max(0, newStats.MaxPower - oldMax)
		local curPower = (player:GetAttribute("Power") :: number?) or newStats.MaxPower
		player:SetAttribute("MaxPower", newStats.MaxPower)
		player:SetAttribute("Power", math.min(newStats.MaxPower, curPower + gain))
	end

	player:GetAttributeChangedSignal(UpgradeConfig.AttrName("Battery")):Connect(syncMaxPowerFromStats)
	player:GetAttributeChangedSignal("ActiveShiftBatteryBonus"):Connect(syncMaxPowerFromStats)
end

-- Spawn on top of the dock, wherever it sits in the place, so every join and respawn starts charging.
local function moveSpawnToDock()
	local dock = workspace:FindFirstChild("PowerDock")
	local pad = dock and dock:FindFirstChild("Pad") :: BasePart?
	local spawn = workspace:FindFirstChildWhichIsA("SpawnLocation")
	if not dock or not pad or not spawn then
		return
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { dock }
	local hit = workspace:Raycast(Vector3.new(pad.Position.X, pad.Position.Y + 30, pad.Position.Z), Vector3.new(0, -60, 0), params)
	local topY = if hit then hit.Position.Y else pad.Position.Y + pad.Size.X / 2
	spawn.CFrame = CFrame.new(pad.Position.X, topY + spawn.Size.Y / 2 + 0.05, pad.Position.Z)
	spawn.Neutral = true
	spawn.Enabled = true
end

function PowerService.Init()
	moveSpawnToDock()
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
			player:SetAttribute("Power", power)

			local risk = (not onDock) and active and (power / math.max(1, maxPower) <= Config.LOW_POWER_RISK_RATIO)
			if player:GetAttribute("LowPowerRisk") ~= risk then
				player:SetAttribute("LowPowerRisk", risk)
			end

			if power <= 0 then
				local curScrap = (player:GetAttribute("Scrap") :: number?) or 0
				local loss = ScrapLoopMath.ComputeBatteryDeathScrapLoss(curScrap)
				if loss > 0 then
					player:SetAttribute("Scrap", math.max(0, curScrap - loss))
					player:SetAttribute("BagFullWarn", string.format("BATTERY DEAD! LOST %d LOOSE SCRAP!", loss))
					player:SetAttribute("BagFullWarnAt", os.clock())
				end
				humanoid.Health = 0
			end
		end
	end)
end

return PowerService
