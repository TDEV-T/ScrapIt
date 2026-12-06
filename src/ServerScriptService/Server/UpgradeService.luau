--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared:WaitForChild("Remotes"))
local ScrapLoopMath = require(Shared:WaitForChild("ScrapLoopMath"))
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
	if player:GetAttribute("EquippedFist") == nil then
		player:SetAttribute("EquippedFist", "Boxing")
	end
	player:SetAttribute("Fist_Boxing", true)
	if player:GetAttribute("EquippedClass") == nil then
		player:SetAttribute("EquippedClass", "Fighter")
	end
	player:SetAttribute("Class_Fighter", true)
	for _, cid in ScrapLoopMath.CLASS_ORDER do
		local attr = "ClassSkill_" .. cid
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

	player:GetAttributeChangedSignal("OverdriveUntil"):Connect(function()
		applyPlayerSpeed(player)
	end)
end

function UpgradeService.RefreshSpeed(player: Player)
	applyPlayerSpeed(player)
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

	local buyFistRemote = Remotes.Get("BuyFist")
	local fistUpdatedRemote = Remotes.Get("FistUpdated")

	buyFistRemote.OnServerEvent:Connect(function(player: Player, rawFistId: unknown)
		if typeof(rawFistId) ~= "string" then
			return
		end
		local fistId = rawFistId :: ScrapLoopMath.FistId
		local def = ScrapLoopMath.FIST_DEFS[fistId]
		if not def then
			return
		end

		if UpgradeConfig.IsFistOwned(player, fistId) then
			player:SetAttribute("EquippedFist", fistId)
			fistUpdatedRemote:FireClient(player, fistId, "Equipped")
			return
		end

		local cubesMade = (player:GetAttribute("CubesMade") :: number?) or 0
		if cubesMade < def.RequiredCubes then
			return
		end
		local cash = (player:GetAttribute("Cash") :: number?) or 0
		if cash < def.Cost then
			return
		end

		player:SetAttribute("Cash", cash - def.Cost)
		player:SetAttribute("Fist_" .. fistId, true)
		player:SetAttribute("EquippedFist", fistId)
		fistUpdatedRemote:FireClient(player, fistId, "Purchased")
	end)

	local selectClassRemote = Remotes.Get("SelectClass")
	local classUpdatedRemote = Remotes.Get("ClassUpdated")

	selectClassRemote.OnServerEvent:Connect(function(player: Player, rawClassId: unknown)
		if typeof(rawClassId) ~= "string" then
			return
		end
		local classId = rawClassId :: ScrapLoopMath.ClassId
		local def = ScrapLoopMath.CLASS_DEFS[classId]
		if not def then
			return
		end

		if UpgradeConfig.IsClassOwned(player, classId) then
			player:SetAttribute("EquippedClass", classId)
			applyPlayerSpeed(player)
			classUpdatedRemote:FireClient(player, classId, "Equipped")
			return
		end

		local cubesMade = (player:GetAttribute("CubesMade") :: number?) or 0
		if cubesMade < def.RequiredCubes then
			return
		end
		local cash = (player:GetAttribute("Cash") :: number?) or 0
		if cash < def.Cost then
			return
		end

		player:SetAttribute("Cash", cash - def.Cost)
		player:SetAttribute("Class_" .. classId, true)
		player:SetAttribute("EquippedClass", classId)
		applyPlayerSpeed(player)
		classUpdatedRemote:FireClient(player, classId, "Purchased")
	end)

	local upgradeSkillRemote = Remotes.Get("UpgradeClassSkill")
	local skillUpdatedRemote = Remotes.Get("ClassSkillUpdated")

	upgradeSkillRemote.OnServerEvent:Connect(function(player: Player, rawClassId: unknown)
		if typeof(rawClassId) ~= "string" then
			return
		end
		local classId = rawClassId :: ScrapLoopMath.ClassId
		local def = ScrapLoopMath.CLASS_DEFS[classId]
		if not def or not UpgradeConfig.IsClassOwned(player, classId) then
			return
		end

		local now = os.clock()
		if lastPurchaseTime[player] and now - lastPurchaseTime[player] < 0.14 then
			return
		end
		lastPurchaseTime[player] = now

		local currentLevel = UpgradeConfig.GetClassSkillLevel(player, classId)
		local cost = ScrapLoopMath.GetClassSkillUpgradeCost(classId, currentLevel)
		if not cost then
			return
		end

		local cash = (player:GetAttribute("Cash") :: number?) or 0
		if cash < cost then
			return
		end

		local nextLevel = currentLevel + 1
		player:SetAttribute("Cash", cash - cost)
		player:SetAttribute("ClassSkill_" .. classId, nextLevel)
		skillUpdatedRemote:FireClient(player, classId, nextLevel)
	end)
end

return UpgradeService
