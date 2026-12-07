--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local FistSkinConfig = require(Shared:WaitForChild("FistSkinConfig"))
local Network = require(Shared:WaitForChild("Network"))

local PlayerDataService = require(script.Parent:WaitForChild("PlayerDataService"))

local FistSkinService = {}

local rng = Random.new()
local lastActionAt: { [Player]: number } = {}

local function isRateLimited(player: Player): boolean
	local now = os.clock()
	if lastActionAt[player] and now - lastActionAt[player] < 0.22 then
		return true
	end
	lastActionAt[player] = now
	return false
end

local function isSkinOwned(player: Player, skinId: FistSkinConfig.FistSkinId): boolean
	return skinId == FistSkinConfig.DEFAULT_SKIN or player:GetAttribute("Skin_" .. skinId) == true
end

function FistSkinService.Init()
	Players.PlayerRemoving:Connect(function(player)
		lastActionAt[player] = nil
	end)

	Network.RollFistSkin.listen(function(_, player: Player)
		if isRateLimited(player) then
			return
		end
		if player:GetAttribute("DataLoaded") ~= true then
			Network.LobbyNotify.sendTo({ message = "Loading profile...", isError = false }, player)
			return
		end

		local scrap = (player:GetAttribute("LobbyScrap") :: number?) or 0
		if scrap < FistSkinConfig.ROLL_COST then
			Network.LobbyNotify.sendTo({
				message = string.format("Need %d Scrap to roll Fist Skin!", FistSkinConfig.ROLL_COST),
				isError = true,
			}, player)
			return
		end

		local curPity = (player:GetAttribute("FistSkinPity") :: number?) or 0
		local pickedId, nextPity = FistSkinConfig.RollFistSkin(rng, curPity)
		local def = FistSkinConfig.SKINS[pickedId]
		local remainingScrap = scrap - FistSkinConfig.ROLL_COST
		local alreadyOwned = isSkinOwned(player, pickedId)
		local refund = 0

		if alreadyOwned then
			refund = def.DuplicateRefund
			remainingScrap += refund
		else
			player:SetAttribute("Skin_" .. pickedId, true)
			player:SetAttribute("EquippedFistSkin", pickedId)
		end

		player:SetAttribute("LobbyScrap", remainingScrap)
		player:SetAttribute("FistSkinPity", nextPity)

		task.spawn(PlayerDataService.SavePlayer, player)
		Network.FistSkinRolled.sendTo({
			SkinId = pickedId,
			IsNew = not alreadyOwned,
			RefundScrap = refund,
		}, player)
	end)

	Network.EquipFistSkin.listen(function(rawId: unknown, player: Player)
		if typeof(rawId) ~= "string" or isRateLimited(player) then
			return
		end
		if player:GetAttribute("DataLoaded") ~= true or not FistSkinConfig.IsValidSkinId(rawId) then
			return
		end

		local skinId = rawId :: FistSkinConfig.FistSkinId
		if not isSkinOwned(player, skinId) then
			Network.LobbyNotify.sendTo({ message = "Unlock this Fist Skin first!", isError = true }, player)
			return
		end

		local def = FistSkinConfig.SKINS[skinId]
		player:SetAttribute("EquippedFistSkin", skinId)
		task.spawn(PlayerDataService.SavePlayer, player)
		Network.LobbyNotify.sendTo({ message = "Equipped skin: " .. def.Name .. " (visible Ingame!)", isError = false }, player)
	end)

	Network.BuyFistSkin.listen(function(rawId: unknown, player: Player)
		if typeof(rawId) ~= "string" or isRateLimited(player) then
			return
		end
		if player:GetAttribute("DataLoaded") ~= true or not FistSkinConfig.IsValidSkinId(rawId) then
			return
		end

		local skinId = rawId :: FistSkinConfig.FistSkinId
		local def = FistSkinConfig.SKINS[skinId]
		if not def.ShopCost then
			Network.LobbyNotify.sendTo({ message = "This skin is Gacha-only!", isError = true }, player)
			return
		end
		if isSkinOwned(player, skinId) then
			player:SetAttribute("EquippedFistSkin", skinId)
			task.spawn(PlayerDataService.SavePlayer, player)
			Network.LobbyNotify.sendTo({ message = "Equipped " .. def.Name .. "!", isError = false }, player)
			return
		end

		local scrap = (player:GetAttribute("LobbyScrap") :: number?) or 0
		if scrap < def.ShopCost then
			Network.LobbyNotify.sendTo({
				message = string.format("Need %d Scrap to buy %s!", def.ShopCost, def.Name),
				isError = true,
			}, player)
			return
		end

		player:SetAttribute("LobbyScrap", scrap - def.ShopCost)
		player:SetAttribute("Skin_" .. skinId, true)
		player:SetAttribute("EquippedFistSkin", skinId)
		task.spawn(PlayerDataService.SavePlayer, player)
		Network.LobbyNotify.sendTo({ message = "Purchased & equipped " .. def.Name .. "!", isError = false }, player)
	end)

	Network.SellFistSkin.listen(function(rawId: unknown, player: Player)
		if typeof(rawId) ~= "string" or isRateLimited(player) then
			return
		end
		if player:GetAttribute("DataLoaded") ~= true or not FistSkinConfig.IsValidSkinId(rawId) then
			return
		end

		local skinId = rawId :: FistSkinConfig.FistSkinId
		local owned = isSkinOwned(player, skinId)
		local canSell, refund = FistSkinConfig.GetCanSellSkin(skinId, owned)
		if not canSell then
			Network.LobbyNotify.sendTo({ message = "Cannot sell this Fist Skin!", isError = true }, player)
			return
		end

		local def = FistSkinConfig.SKINS[skinId]
		player:SetAttribute("Skin_" .. skinId, nil)
		if player:GetAttribute("EquippedFistSkin") == skinId then
			player:SetAttribute("EquippedFistSkin", FistSkinConfig.DEFAULT_SKIN)
		end

		local scrap = (player:GetAttribute("LobbyScrap") :: number?) or 0
		player:SetAttribute("LobbyScrap", scrap + refund)
		task.spawn(PlayerDataService.SavePlayer, player)
		Network.LobbyNotify.sendTo({
			message = string.format("Sold %s for +%d Scrap!", def.Name, refund),
			isError = false,
		}, player)
	end)

	Network.BuyShopItem.listen(function(rawId: unknown, player: Player)
		if typeof(rawId) ~= "string" or isRateLimited(player) then
			return
		end
		if player:GetAttribute("DataLoaded") ~= true then
			return
		end

		local itemId = rawId :: FistSkinConfig.ShopItemId
		local def = FistSkinConfig.SHOP_ITEMS[itemId]
		if not def then
			return
		end

		local scrap = (player:GetAttribute("LobbyScrap") :: number?) or 0
		if scrap < def.Cost then
			Network.LobbyNotify.sendTo({
				message = string.format("Need %d Scrap for %s!", def.Cost, def.Name),
				isError = true,
			}, player)
			return
		end

		if itemId == "ShiftFloat" then
			local cur = math.floor((player:GetAttribute("QueuedShiftCash") :: number?) or 0)
			if cur >= 450 then
				Network.LobbyNotify.sendTo({ message = "Shift Cash Float maxed ($450)!", isError = true }, player)
				return
			end
			player:SetAttribute("QueuedShiftCash", math.min(450, cur + 150))
		elseif itemId == "LuckyCharm" then
			local cur = math.floor((player:GetAttribute("QueuedShiftLuck") :: number?) or 0)
			if cur >= 1 then
				Network.LobbyNotify.sendTo({ message = "Lucky Magnet Charm already stocked!", isError = true }, player)
				return
			end
			player:SetAttribute("QueuedShiftLuck", 1)
		elseif itemId == "OverchargeCell" then
			local cur = math.floor((player:GetAttribute("QueuedShiftBattery") :: number?) or 0)
			if cur >= 1 then
				Network.LobbyNotify.sendTo({ message = "Overcharge Cell already stocked!", isError = true }, player)
				return
			end
			player:SetAttribute("QueuedShiftBattery", 1)
		end

		player:SetAttribute("LobbyScrap", scrap - def.Cost)
		task.spawn(PlayerDataService.SavePlayer, player)
		Network.LobbyNotify.sendTo({ message = "Stocked " .. def.Name .. " for next Shift!", isError = false }, player)
	end)
end

return FistSkinService
