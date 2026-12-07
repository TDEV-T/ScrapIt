--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local PlayerProfiles = require(ServerScriptService:WaitForChild("PlayerProfiles"))

local Shared = ReplicatedStorage:WaitForChild("Shared")
local FistSkinConfig = require(Shared:WaitForChild("FistSkinConfig"))
local LobbyConfig = require(Shared:WaitForChild("LobbyConfig"))

local PlayerDataService = {}

local function syncLeaderstats(player: Player)
	local ls = player:FindFirstChild("leaderstats")
	if not ls then
		ls = Instance.new("Folder")
		ls.Name = "leaderstats"
		ls.Parent = player
	end

	local function ensureInt(name: string, attrName: string, defaultVal: number): IntValue
		local val = ls:FindFirstChild(name) :: IntValue?
		if not val then
			val = Instance.new("IntValue")
			val.Name = name
			val.Parent = ls
		end
		val.Value = math.floor((player:GetAttribute(attrName) :: number?) or defaultVal)
		return val
	end

	local scrapVal = ensureInt("Scrap", "LobbyScrap", LobbyConfig.STARTER_LOBBY_SCRAP)
	local roundVal = ensureInt("BestShift", "BestRound", 1)
	local cubesVal = ensureInt("Cubes", "CubesMade", 0)

	if not ls:GetAttribute("_Bound") then
		ls:SetAttribute("_Bound", true)
		player:GetAttributeChangedSignal("LobbyScrap"):Connect(function()
			scrapVal.Value = math.floor((player:GetAttribute("LobbyScrap") :: number?) or 0)
		end)
		player:GetAttributeChangedSignal("BestRound"):Connect(function()
			roundVal.Value = math.floor((player:GetAttribute("BestRound") :: number?) or 1)
		end)
		player:GetAttributeChangedSignal("CubesMade"):Connect(function()
			cubesVal.Value = math.floor((player:GetAttribute("CubesMade") :: number?) or 0)
		end)
	end
end

local function serializePlayer(player: Player): { [string]: any }
	local ownedClasses: { [string]: boolean } = {}
	local skillLevels: { [string]: number } = {}
	for _, cid in LobbyConfig.CLASS_ORDER do
		if cid == "Fighter" or player:GetAttribute("Class_" .. cid) == true then
			ownedClasses[cid] = true
		end
		local sl = (player:GetAttribute("ClassSkill_" .. cid) :: number?) or 1
		skillLevels[cid] = math.clamp(math.floor(sl), 1, LobbyConfig.MAX_CLASS_SKILL_LEVEL)
	end

	local ownedFistSkins: { [string]: boolean } = {}
	for _, sid in FistSkinConfig.SKIN_ORDER do
		ownedFistSkins[sid] = (sid == FistSkinConfig.DEFAULT_SKIN or player:GetAttribute("Skin_" .. sid) == true)
	end

	return {
		LobbyScrap = math.max(0, math.floor((player:GetAttribute("LobbyScrap") :: number?) or 0)),
		ClassPity = math.max(0, math.floor((player:GetAttribute("ClassPity") :: number?) or 0)),
		EquippedClass = (player:GetAttribute("EquippedClass") :: string?) or "Fighter",
		OwnedClasses = ownedClasses,
		ClassSkills = skillLevels,
		FistSkinPity = math.max(0, math.floor((player:GetAttribute("FistSkinPity") :: number?) or 0)),
		EquippedFistSkin = (player:GetAttribute("EquippedFistSkin") :: string?) or FistSkinConfig.DEFAULT_SKIN,
		OwnedFistSkins = ownedFistSkins,
		QueuedShiftCash = math.max(0, math.floor((player:GetAttribute("QueuedShiftCash") :: number?) or 0)),
		QueuedShiftLuck = math.max(0, math.floor((player:GetAttribute("QueuedShiftLuck") :: number?) or 0)),
		QueuedShiftBattery = math.max(0, math.floor((player:GetAttribute("QueuedShiftBattery") :: number?) or 0)),
	}
end

local function applyPlayerData(player: Player, data: { [string]: any }?)
	if not player.Parent then
		return
	end
	if data then
		if typeof(data.LobbyScrap) == "number" then
			player:SetAttribute("LobbyScrap", math.max(0, math.floor(data.LobbyScrap)))
		else
			player:SetAttribute("LobbyScrap", LobbyConfig.STARTER_LOBBY_SCRAP)
		end
		if typeof(data.ClassPity) == "number" then
			player:SetAttribute("ClassPity", math.max(0, math.floor(data.ClassPity)))
		end
		if typeof(data.BestRound) == "number" then
			player:SetAttribute("BestRound", math.max(1, math.floor(data.BestRound)))
		end
		if typeof(data.CubesMade) == "number" then
			player:SetAttribute("CubesMade", math.max(0, math.floor(data.CubesMade)))
		end
		if typeof(data.OwnedClasses) == "table" then
			for _, cid in LobbyConfig.CLASS_ORDER do
				if (data.OwnedClasses :: { [string]: unknown })[cid] == true then
					player:SetAttribute("Class_" .. cid, true)
				end
			end
		end
		local rawSkills = data.ClassSkills or data.ClassSkillLevels
		if typeof(rawSkills) == "table" then
			for _, cid in LobbyConfig.CLASS_ORDER do
				local raw = (rawSkills :: { [string]: unknown })[cid]
				if typeof(raw) == "number" then
					player:SetAttribute(
						"ClassSkill_" .. cid,
						math.clamp(math.floor(raw), 1, LobbyConfig.MAX_CLASS_SKILL_LEVEL)
					)
				end
			end
		end
		-- ingame-only classes: keep them owned/equipped through the lobby
		for _, cid in { "Void", "Barrier" } do
			if typeof(data.OwnedClasses) == "table" and data.OwnedClasses[cid] == true then
				player:SetAttribute("Class_" .. cid, true)
				local skill = if typeof(rawSkills) == "table" then rawSkills[cid] else nil
				if typeof(skill) == "number" then
					player:SetAttribute("ClassSkill_" .. cid, math.clamp(math.floor(skill), 1, LobbyConfig.MAX_CLASS_SKILL_LEVEL))
				end
				if data.EquippedClass == cid then
					player:SetAttribute("EquippedClass", cid)
				end
			end
		end
		if typeof(data.EquippedClass) == "string" and LobbyConfig.CLASSES[data.EquippedClass :: LobbyConfig.ClassId] then
			local eq = data.EquippedClass :: LobbyConfig.ClassId
			if eq == "Fighter" or player:GetAttribute("Class_" .. eq) == true then
				player:SetAttribute("EquippedClass", eq)
			end
		end
		if typeof(data.FistSkinPity) == "number" then
			player:SetAttribute("FistSkinPity", math.max(0, math.floor(data.FistSkinPity)))
		end
		if typeof(data.OwnedFistSkins) == "table" then
			for _, sid in FistSkinConfig.SKIN_ORDER do
				if (data.OwnedFistSkins :: { [string]: unknown })[sid] == true then
					player:SetAttribute("Skin_" .. sid, true)
				end
			end
		end
		if typeof(data.EquippedFistSkin) == "string" and FistSkinConfig.IsValidSkinId(data.EquippedFistSkin) then
			local eqSkin = data.EquippedFistSkin :: FistSkinConfig.FistSkinId
			if eqSkin == FistSkinConfig.DEFAULT_SKIN or player:GetAttribute("Skin_" .. eqSkin) == true then
				player:SetAttribute("EquippedFistSkin", eqSkin)
			end
		end
		if typeof(data.QueuedShiftCash) == "number" then
			player:SetAttribute("QueuedShiftCash", math.clamp(math.floor(data.QueuedShiftCash), 0, 450))
		end
		if typeof(data.QueuedShiftLuck) == "number" then
			player:SetAttribute("QueuedShiftLuck", math.clamp(math.floor(data.QueuedShiftLuck), 0, 1))
		end
		if typeof(data.QueuedShiftBattery) == "number" then
			player:SetAttribute("QueuedShiftBattery", math.clamp(math.floor(data.QueuedShiftBattery), 0, 1))
		end
	else
		player:SetAttribute("LobbyScrap", LobbyConfig.STARTER_LOBBY_SCRAP)
	end

	syncLeaderstats(player)
	player:SetAttribute("DataLoaded", true)
end

function PlayerDataService.LoadPlayer(player: Player)
	player:SetAttribute("LobbyScrap", LobbyConfig.STARTER_LOBBY_SCRAP)
	player:SetAttribute("ClassPity", 0)
	player:SetAttribute("BestRound", 1)
	player:SetAttribute("CubesMade", 0)
	player:SetAttribute("EquippedClass", "Fighter")
	player:SetAttribute("Class_Fighter", true)
	player:SetAttribute("FistSkinPity", 0)
	player:SetAttribute("EquippedFistSkin", FistSkinConfig.DEFAULT_SKIN)
	player:SetAttribute("Skin_" .. FistSkinConfig.DEFAULT_SKIN, true)
	player:SetAttribute("QueuedShiftCash", 0)
	player:SetAttribute("QueuedShiftLuck", 0)
	player:SetAttribute("QueuedShiftBattery", 0)
	for _, cid in LobbyConfig.CLASS_ORDER do
		if player:GetAttribute("ClassSkill_" .. cid) == nil then
			player:SetAttribute("ClassSkill_" .. cid, 1)
		end
	end
	syncLeaderstats(player)

	task.spawn(PlayerProfiles.Load, player, applyPlayerData, serializePlayer)
end

function PlayerDataService.SavePlayer(player: Player): boolean
	return PlayerProfiles.Save(player)
end

function PlayerDataService.Init()
	Players.PlayerAdded:Connect(PlayerDataService.LoadPlayer)
	for _, player in Players:GetPlayers() do
		PlayerDataService.LoadPlayer(player)
	end
end

return PlayerDataService
