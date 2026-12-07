--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local LobbyConfig = require(Shared:WaitForChild("LobbyConfig"))
local Network = require(Shared:WaitForChild("Network"))

local PlayerDataService = require(script.Parent:WaitForChild("PlayerDataService"))

local ClassService = {}

local rng = Random.new()
local lastActionAt: { [Player]: number } = {}

local function isRateLimited(player: Player): boolean
	local now = os.clock()
	if lastActionAt[player] and now - lastActionAt[player] < 0.25 then
		return true
	end
	lastActionAt[player] = now
	return false
end

function ClassService.Init()
	Network.RollClass.listen(function(_, player: Player)
		if isRateLimited(player) then
			return
		end
		if not player:GetAttribute("DataLoaded") then
			Network.LobbyNotify.sendTo({ message = "Loading profile...", isError = false }, player)
			return
		end

		local scrap = (player:GetAttribute("LobbyScrap") :: number?) or 0
		if scrap < LobbyConfig.ROLL_COST then
			Network.LobbyNotify.sendTo({
				message = string.format("Need %d Scrap to roll! (Play Ingame to earn Scrap)", LobbyConfig.ROLL_COST),
				isError = true,
			}, player)
			return
		end

		local curPity = (player:GetAttribute("ClassPity") :: number?) or 0
		local pickedId, nextPity = LobbyConfig.RollClass(rng, curPity)
		local remainingScrap = scrap - LobbyConfig.ROLL_COST
		local alreadyOwned = (pickedId == "Fighter") or (player:GetAttribute("Class_" .. pickedId) == true)
		local skillAttr = "ClassSkill_" .. pickedId
		local curSkill = (player:GetAttribute(skillAttr) :: number?) or 1
		local nextSkill = curSkill
		local refund = 0

		if alreadyOwned then
			if curSkill < LobbyConfig.MAX_CLASS_SKILL_LEVEL then
				nextSkill = curSkill + 1
				player:SetAttribute(skillAttr, nextSkill)
				refund = LobbyConfig.DUPLICATE_SCRAP_REFUND
			else
				-- Extra scrap refund when duplicate drops on an already-maxed class
				refund = LobbyConfig.DUPLICATE_SCRAP_REFUND + 15
			end
			remainingScrap += refund
		else
			player:SetAttribute("Class_" .. pickedId, true)
			player:SetAttribute(skillAttr, 1)
			player:SetAttribute("EquippedClass", pickedId)
		end

		player:SetAttribute("LobbyScrap", remainingScrap)
		player:SetAttribute("ClassPity", nextPity)

		task.spawn(PlayerDataService.SavePlayer, player)
		Network.ClassRolled.sendTo({
			ClassId = pickedId,
			IsNew = not alreadyOwned,
			SkillLevel = nextSkill,
			RefundScrap = refund,
		}, player)
	end)

	Network.BuyOrEquipClass.listen(function(rawId: unknown, player: Player)
		if typeof(rawId) ~= "string" or isRateLimited(player) then
			return
		end
		if not player:GetAttribute("DataLoaded") then
			return
		end

		local classId = rawId :: LobbyConfig.ClassId
		local def = LobbyConfig.CLASSES[classId]
		if not def then
			return
		end

		local owned = (classId == "Fighter") or (player:GetAttribute("Class_" .. classId) == true)
		if owned then
			player:SetAttribute("EquippedClass", classId)
			Network.LobbyNotify.sendTo({ message = "Equipped " .. def.Name .. "!", isError = false }, player)
			task.spawn(PlayerDataService.SavePlayer, player)
			return
		end

		Network.LobbyNotify.sendTo({ message = "Roll the Class Capsule to unlock " .. def.Name .. "!", isError = true }, player)
	end)

	Players.PlayerRemoving:Connect(function(player)
		lastActionAt[player] = nil
	end)
end

return ClassService
