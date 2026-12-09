--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local FistSkinConfig = require(Shared:WaitForChild("FistSkinConfig"))
local Network = require(Shared:WaitForChild("Network"))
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
	if player:GetAttribute("EquippedFistSkin") == nil then
		player:SetAttribute("EquippedFistSkin", FistSkinConfig.DEFAULT_SKIN)
	end
	player:SetAttribute("Skin_" .. FistSkinConfig.DEFAULT_SKIN, true)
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
	player:GetAttributeChangedSignal("Pass_VipScrapper"):Connect(function()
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

	Network.PreviewUpgradeSkip.listen(function(data, player: Player)
		if not RunService:IsStudio() or player:GetAttribute("DataLoaded") ~= true then
			return
		end
		local cash = (player:GetAttribute("Cash") :: number?) or 0
		local classId = data.id :: ScrapLoopMath.ClassId
		if ScrapLoopMath.CLASS_DEFS[classId] then
			if UpgradeConfig.GetEquippedClass(player) ~= classId or not UpgradeConfig.IsClassOwned(player, classId) then
				return
			end
			local level = UpgradeConfig.GetClassSkillLevel(player, classId)
			local cost = ScrapLoopMath.GetClassSkillUpgradeCost(classId, level)
			if cost and cash < cost and data.level == level + 1 then
				player:SetAttribute("ClassSkill_" .. classId, data.level)
				Network.ClassSkillUpdated.sendTo({ id = classId, level = data.level }, player)
			end
			return
		end

		local id = data.id :: UpgradeConfig.UpgradeId
		if not UpgradeConfig.DEFS[id] or not UpgradeConfig.IsUnlocked(player, id) then
			return
		end
		local currentLevel = UpgradeConfig.GetLevel(player, id)
		local cost = UpgradeConfig.GetCost(id, currentLevel)
		if not cost or cash >= cost or data.level ~= currentLevel + 1 then
			return
		end
		player:SetAttribute(UpgradeConfig.AttrName(id), data.level)
		applyPlayerSpeed(player)
		Network.UpgradePurchased.sendTo({ id = id, level = data.level }, player)
	end)

	Network.BuyUpgrade.listen(function(data, player: Player)
		if player:GetAttribute("DataLoaded") ~= true then
			return
		end
		local rawId = data.id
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
		applyPlayerSpeed(player)

		Network.UpgradePurchased.sendTo({ id = def.Id, level = nextLevel }, player)
	end)

	Network.BuyFist.listen(function(data, player: Player)
		if player:GetAttribute("DataLoaded") ~= true then
			return
		end
		local rawFistId = data.id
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
			Network.FistUpdated.sendTo({ id = fistId, action = "Equipped" }, player)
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
		Network.FistUpdated.sendTo({ id = fistId, action = "Purchased" }, player)
	end)

	Network.SelectFistSkin.listen(function(data, player: Player)
		if player:GetAttribute("DataLoaded") ~= true then
			return
		end
		local rawSkinId = data.id
		if not FistSkinConfig.IsValidSkinId(rawSkinId) then
			return
		end
		local skinId = rawSkinId :: FistSkinConfig.FistSkinId
		if not UpgradeConfig.IsFistSkinOwned(player, skinId) then
			return
		end
		player:SetAttribute("EquippedFistSkin", skinId)
		Network.FistSkinUpdated.sendTo({ id = skinId, action = "Equipped" }, player)
	end)

	-- Classes are unlocked and equipped in Lobby only; in-game only allows upgrading class skills.
	Network.SelectClass.listen(function(_data, _player: Player)
		return
	end)

	Network.UpgradeClassSkill.listen(function(data, player: Player)
		if player:GetAttribute("DataLoaded") ~= true then
			return
		end
		local rawClassId = data.id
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
		Network.ClassSkillUpdated.sendTo({ id = classId, level = nextLevel }, player)
	end)
end

return UpgradeService
