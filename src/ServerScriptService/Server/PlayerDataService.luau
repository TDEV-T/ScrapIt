--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local PlayerProfiles = require(ServerScriptService:WaitForChild("PlayerProfiles"))

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local FistSkinConfig = require(Shared:WaitForChild("FistSkinConfig"))
local ScrapLoopMath = require(Shared:WaitForChild("ScrapLoopMath"))
local UpgradeConfig = require(Shared:WaitForChild("UpgradeConfig"))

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

	local cashVal = ensureInt("Cash", "Cash", 0)
	local roundVal = ensureInt("BestShift", "BestRound", 1)
	local cubesVal = ensureInt("Cubes", "CubesMade", 0)

	if not ls:GetAttribute("_Bound") then
		ls:SetAttribute("_Bound", true)
		player:GetAttributeChangedSignal("Cash"):Connect(function()
			cashVal.Value = math.floor((player:GetAttribute("Cash") :: number?) or 0)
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
	local upgs: { [string]: number } = {}
	for _, id in UpgradeConfig.ALL_ORDER do
		upgs[id] = UpgradeConfig.GetLevel(player, id)
	end

	local ownedFists: { [string]: boolean } = {}
	for _, fid in ScrapLoopMath.FIST_ORDER do
		if UpgradeConfig.IsFistOwned(player, fid) then
			ownedFists[fid] = true
		end
	end

	local ownedFistSkins: { [string]: boolean } = {}
	for _, sid in FistSkinConfig.SKIN_ORDER do
		ownedFistSkins[sid] = UpgradeConfig.IsFistSkinOwned(player, sid)
	end

	local ownedClasses: { [string]: boolean } = {}
	local classSkills: { [string]: number } = {}
	for _, cid in ScrapLoopMath.CLASS_ORDER do
		if UpgradeConfig.IsClassOwned(player, cid) then
			ownedClasses[cid] = true
		end
		classSkills[cid] = UpgradeConfig.GetClassSkillLevel(player, cid)
	end

	local dex: { [string]: boolean } = {}
	for _, kind in ScrapLoopMath.SPECIAL_ORDER do
		if kind == "Standard" or player:GetAttribute("Dex_" .. kind) == true then
			dex[kind] = true
		end
	end

	local mutDex: { [string]: boolean } = {}
	for _, mid in ScrapLoopMath.MUTATION_ORDER do
		if player:GetAttribute("DexMut_" .. mid) == true then
			mutDex[mid] = true
		end
	end
	for _, rec in ScrapLoopMath.FUSION_RECIPES do
		if player:GetAttribute("DexMut_" .. rec.Id) == true then
			mutDex[rec.Id] = true
		end
	end

	return {
		LobbyScrap = math.max(0, math.floor((player:GetAttribute("LobbyScrap") :: number?) or 0)),
		ClassPity = math.max(0, math.floor((player:GetAttribute("ClassPity") :: number?) or 0)),
		Cash = (player:GetAttribute("Cash") :: number?) or 0,
		BestRound = (player:GetAttribute("BestRound") :: number?) or 1,
		CubesMade = (player:GetAttribute("CubesMade") :: number?) or 0,
		TotalBreaks = (player:GetAttribute("TotalBreaks") :: number?) or 0,
		QuestsCompleted = (player:GetAttribute("QuestsCompleted") :: number?) or 0,
		EquippedFist = UpgradeConfig.GetEquippedFist(player),
		OwnedFists = ownedFists,
		FistSkinPity = math.max(0, math.floor((player:GetAttribute("FistSkinPity") :: number?) or 0)),
		EquippedFistSkin = UpgradeConfig.GetEquippedFistSkin(player),
		OwnedFistSkins = ownedFistSkins,
		QueuedShiftCash = 0,
		QueuedShiftLuck = 0,
		QueuedShiftBattery = 0,
		EquippedClass = UpgradeConfig.GetEquippedClass(player),
		OwnedClasses = ownedClasses,
		ClassSkills = classSkills,
		DiscoveredDrops = dex,
		DiscoveredMutations = mutDex,
		Upgrades = upgs,
	}
end

local function applyPlayerData(player: Player, data: { [string]: any }?)
	if not player.Parent then
		return
	end
	if data then
		if typeof(data.LobbyScrap) == "number" then
			player:SetAttribute("LobbyScrap", math.max(0, math.floor(data.LobbyScrap)))
		end
		if typeof(data.ClassPity) == "number" then
			player:SetAttribute("ClassPity", math.max(0, math.floor(data.ClassPity)))
		end
		if typeof(data.Cash) == "number" then
			player:SetAttribute("Cash", math.max(0, math.floor(data.Cash)))
		end
		if typeof(data.BestRound) == "number" then
			player:SetAttribute("BestRound", math.max(1, math.floor(data.BestRound)))
		end
		if typeof(data.CubesMade) == "number" then
			player:SetAttribute("CubesMade", math.max(0, math.floor(data.CubesMade)))
		end
		if typeof(data.TotalBreaks) == "number" then
			player:SetAttribute("TotalBreaks", math.max(0, math.floor(data.TotalBreaks)))
		end
		if typeof(data.QuestsCompleted) == "number" then
			player:SetAttribute("QuestsCompleted", math.max(0, math.floor(data.QuestsCompleted)))
		end
		if typeof(data.Upgrades) == "table" then
			local savedUpgrades = data.Upgrades :: { [string]: unknown }
			for _, id in UpgradeConfig.ALL_ORDER do
				local raw = savedUpgrades[id]
				if raw == nil and id == "PunchSpeed" then
					raw = savedUpgrades.Turbo
				elseif raw == nil and id == "Cleave" and typeof(savedUpgrades.Power) == "number" then
					-- The old Power track had two levels with zero cleave.
					local oldPower = math.clamp(math.floor(savedUpgrades.Power), 1, UpgradeConfig.DEFS.Power.MaxLevel)
					raw = if oldPower == UpgradeConfig.DEFS.Power.MaxLevel then oldPower else math.max(1, oldPower - 1)
				end
				if typeof(raw) == "number" then
					local def = UpgradeConfig.DEFS[id]
					local clamped = math.clamp(math.floor(raw), 1, def.MaxLevel)
					player:SetAttribute(UpgradeConfig.AttrName(id), clamped)
				end
			end
		end
		if typeof(data.OwnedFists) == "table" then
			for _, fid in ScrapLoopMath.FIST_ORDER do
				if (data.OwnedFists :: { [string]: unknown })[fid] == true then
					player:SetAttribute("Fist_" .. fid, true)
				end
			end
		end
		if typeof(data.EquippedFist) == "string" and ScrapLoopMath.FIST_DEFS[data.EquippedFist :: ScrapLoopMath.FistId] then
			local eq = data.EquippedFist :: ScrapLoopMath.FistId
			if UpgradeConfig.IsFistOwned(player, eq) then
				player:SetAttribute("EquippedFist", eq)
			end
		end
		if typeof(data.FistSkinPity) == "number" then
			player:SetAttribute("FistSkinPity", math.max(0, math.floor(data.FistSkinPity)))
		end
		if typeof(data.OwnedFistSkins) == "table" then
			for _, sid in FistSkinConfig.SKIN_ORDER do
				if (data.OwnedFistSkins :: { [string]: unknown })[sid] == true then
					player:SetAttribute("Skin_" .. sid, true)
				else
					player:SetAttribute("Skin_" .. sid, nil)
				end
			end
		end
		if typeof(data.EquippedFistSkin) == "string" and FistSkinConfig.IsValidSkinId(data.EquippedFistSkin) then
			local eqSkin = data.EquippedFistSkin :: FistSkinConfig.FistSkinId
			if UpgradeConfig.IsFistSkinOwned(player, eqSkin) then
				player:SetAttribute("EquippedFistSkin", eqSkin)
			else
				player:SetAttribute("EquippedFistSkin", FistSkinConfig.DEFAULT_SKIN)
			end
		end
		-- Consume Lobby Shop Shift supplies upon entering Ingame
		local qCash = if typeof(data.QueuedShiftCash) == "number" then math.clamp(math.floor(data.QueuedShiftCash), 0, 450) else 0
		if qCash > 0 then
			local curCash = (player:GetAttribute("Cash") :: number?) or 0
			player:SetAttribute("Cash", curCash + qCash)
		end
		if typeof(data.QueuedShiftLuck) == "number" and data.QueuedShiftLuck >= 1 then
			player:SetAttribute("ActiveShiftLuck", 0.05)
		end
		if typeof(data.QueuedShiftBattery) == "number" and data.QueuedShiftBattery >= 1 then
			player:SetAttribute("ActiveShiftBatteryBonus", 40)
		end
		if typeof(data.OwnedClasses) == "table" then
			for _, cid in ScrapLoopMath.CLASS_ORDER do
				if (data.OwnedClasses :: { [string]: unknown })[cid] == true then
					player:SetAttribute("Class_" .. cid, true)
				end
			end
		end
		if typeof(data.EquippedClass) == "string" and ScrapLoopMath.CLASS_DEFS[data.EquippedClass :: ScrapLoopMath.ClassId] then
			local eqClass = data.EquippedClass :: ScrapLoopMath.ClassId
			if UpgradeConfig.IsClassOwned(player, eqClass) then
				player:SetAttribute("EquippedClass", eqClass)
			end
		end
		local rawSkills = data.ClassSkills or data.ClassSkillLevels
		if typeof(rawSkills) == "table" then
			for _, cid in ScrapLoopMath.CLASS_ORDER do
				local raw = (rawSkills :: { [string]: unknown })[cid]
				if typeof(raw) == "number" then
					local clamped = math.clamp(math.floor(raw), 1, ScrapLoopMath.MAX_CLASS_SKILL_LEVEL)
					player:SetAttribute("ClassSkill_" .. cid, clamped)
				end
			end
		end
		if typeof(data.DiscoveredDrops) == "table" then
			for _, kind in ScrapLoopMath.SPECIAL_ORDER do
				if (data.DiscoveredDrops :: { [string]: unknown })[kind] == true then
					player:SetAttribute("Dex_" .. kind, true)
				end
			end
		end
		if typeof(data.DiscoveredMutations) == "table" then
			for _, mid in ScrapLoopMath.MUTATION_ORDER do
				if (data.DiscoveredMutations :: { [string]: unknown })[mid] == true then
					player:SetAttribute("DexMut_" .. mid, true)
				end
			end
			for _, rec in ScrapLoopMath.FUSION_RECIPES do
				if (data.DiscoveredMutations :: { [string]: unknown })[rec.Id] == true then
					player:SetAttribute("DexMut_" .. rec.Id, true)
				end
			end
		end
	end

	if RunService:IsStudio() then
		local forcedClass = Config.DEV_FORCE_CLASS :: ScrapLoopMath.ClassId?
		if forcedClass and ScrapLoopMath.CLASS_DEFS[forcedClass] then
			player:SetAttribute("Class_" .. forcedClass, true)
			player:SetAttribute("EquippedClass", forcedClass)
		end

		local startingCash = Config.DEV_FORCE_STARTING_CASH
		if startingCash and startingCash > -math.huge and startingCash < math.huge then
			player:SetAttribute("Cash", math.max(0, math.floor(startingCash)))
		end
	end

	local char = player.Character
	local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
	if hum then
		hum.WalkSpeed = UpgradeConfig.GetPlayerStats(player).WalkSpeed
	end

	syncLeaderstats(player)
	player:SetAttribute("DataLoaded", true)
end

function PlayerDataService.LoadPlayer(player: Player)
	if player:GetAttribute("LobbyScrap") == nil then
		player:SetAttribute("LobbyScrap", 50)
	end
	if player:GetAttribute("ClassPity") == nil then
		player:SetAttribute("ClassPity", 0)
	end
	if player:GetAttribute("BestRound") == nil then
		player:SetAttribute("BestRound", 1)
	end
	if player:GetAttribute("TotalBreaks") == nil then
		player:SetAttribute("TotalBreaks", 0)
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
	player:SetAttribute("Dex_Standard", true)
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
