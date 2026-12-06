--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local LobbyConfig = require(Shared:WaitForChild("LobbyConfig"))
local Remotes = require(Shared:WaitForChild("Remotes"))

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
	local rollRemote = Remotes.Get("RollClass")
	local buyRemote = Remotes.Get("BuyOrEquipClass")
	local rolledEvent = Remotes.Get("ClassRolled")
	local notifyEvent = Remotes.Get("LobbyNotify")

	rollRemote.OnServerEvent:Connect(function(player: Player)
		if isRateLimited(player) then
			return
		end
		if not player:GetAttribute("DataLoaded") then
			notifyEvent:FireClient(player, "Loading profile...", false)
			return
		end

		local scrap = (player:GetAttribute("LobbyScrap") :: number?) or 0
		if scrap < LobbyConfig.ROLL_COST then
			notifyEvent:FireClient(
				player,
				string.format("Need %d Scrap to roll! (Play Ingame to earn Scrap)", LobbyConfig.ROLL_COST),
				true
			)
			return
		end

		local curPity = (player:GetAttribute("ClassPity") :: number?) or 0
		local pickedId, nextPity = LobbyConfig.RollClass(rng, curPity)
		local def = LobbyConfig.CLASSES[pickedId]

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
		rolledEvent:FireClient(player, {
			ClassId = pickedId,
			Name = def.Name,
			Rarity = def.Rarity,
			IsNew = not alreadyOwned,
			SkillLevel = nextSkill,
			RefundScrap = refund,
			Pity = nextPity,
			ColorRGB = def.ColorRGB,
		})
	end)

	buyRemote.OnServerEvent:Connect(function(player: Player, rawId: unknown)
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
			notifyEvent:FireClient(player, "Equipped " .. def.Name .. "!", false)
			task.spawn(PlayerDataService.SavePlayer, player)
			return
		end

		notifyEvent:FireClient(player, "Roll the Class Capsule to unlock " .. def.Name .. "!", true)
	end)

	Players.PlayerRemoving:Connect(function(player)
		lastActionAt[player] = nil
	end)
end

return ClassService
