--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared:WaitForChild("Remotes"))
local UpgradeConfig = require(Shared:WaitForChild("UpgradeConfig"))

local UpgradeService = {}

local lastPurchaseTime: { [Player]: number } = {}

local function applyPlayerSpeed(player: Player)
	local char = player.Character
	local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
	if hum then
		local stats = UpgradeConfig.GetPlayerStats(player)
		hum.WalkSpeed = stats.WalkSpeed
	end
end

local function initPlayerUpgrades(player: Player)
	for _, id in UpgradeConfig.ALL_ORDER do
		local attr = UpgradeConfig.AttrName(id)
		if player:GetAttribute(attr) == nil then
			player:SetAttribute(attr, 1)
		end
	end

	player.CharacterAdded:Connect(function(char)
		char:WaitForChild("Humanoid", 5)
		applyPlayerSpeed(player)
	end)
	if player.Character then
		applyPlayerSpeed(player)
	end
end

function UpgradeService.Init()
	Players.PlayerAdded:Connect(initPlayerUpgrades)
	for _, player in Players:GetPlayers() do
		initPlayerUpgrades(player)
	end

	Players.PlayerRemoving:Connect(function(player)
		lastPurchaseTime[player] = nil
	end)

	local buyRemote = Remotes.Get("BuyUpgrade")
	local boughtRemote = Remotes.Get("UpgradePurchased")

	buyRemote.OnServerEvent:Connect(function(player: Player, rawId: unknown)
		if typeof(rawId) ~= "string" then
			return
		end

		local def = UpgradeConfig.DEFS[rawId :: UpgradeConfig.UpgradeId]
		if not def then
			return
		end
		if not UpgradeConfig.IsUnlocked(player, def.Id) then
			return
		end

		local now = os.clock()
		if lastPurchaseTime[player] and now - lastPurchaseTime[player] < 0.14 then
			return
		end
		lastPurchaseTime[player] = now

		local currentLevel = UpgradeConfig.GetLevel(player, def.Id)
		if currentLevel >= def.MaxLevel then
			return
		end

		local cost = UpgradeConfig.GetCost(def.Id, currentLevel)
		if not cost then
			return
		end

		local cash = (player:GetAttribute("Cash") :: number?) or 0
		if cash < cost then
			return
		end

		local nextLevel = currentLevel + 1
		player:SetAttribute("Cash", cash - cost)
		player:SetAttribute(UpgradeConfig.AttrName(def.Id), nextLevel)
		if def.Id == "BotUnit" and nextLevel >= 2 then
			player:SetAttribute("Bot_Owned", true)
		elseif def.Id == "BotPower" then
			player:SetAttribute("Bot_PowerLevel", nextLevel)
		elseif def.Id == "BotSpeed" then
			player:SetAttribute("Bot_SpeedLevel", nextLevel)
		end
		applyPlayerSpeed(player)

		boughtRemote:FireClient(player, def.Id, nextLevel)
	end)
end

return UpgradeService
