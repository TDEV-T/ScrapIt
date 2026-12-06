--!strict

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local LobbyConfig = require(Shared:WaitForChild("LobbyConfig"))

local PlayerDataService = {}

local STORE_NAME = "ScrapIt_PlayerData_v1"
local store: DataStore? = nil
local cachedRaw: { [Player]: { [string]: any } } = {}

local function getStore(): DataStore?
	if store then
		return store
	end
	local ok, ds = pcall(function()
		return DataStoreService:GetDataStore(STORE_NAME)
	end)
	if ok and ds then
		store = ds
		return ds
	end
	return nil
end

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
	-- Start from loaded raw table so Ingame-only fields (Upgrades, OwnedFists, Scrapdex) are never overwritten
	local base = table.clone(cachedRaw[player] or {})

	local ownedClasses: { [string]: boolean } = {}
	local previousOwnership = base.OwnedClasses
	if typeof(previousOwnership) == "table" and previousOwnership.Void == true then
		ownedClasses.Void = true -- Void is purchased in the yard, outside the lobby catalog.
	end
	local skillLevels: { [string]: number } = {}
	for _, cid in LobbyConfig.CLASS_ORDER do
		if cid == "Fighter" or player:GetAttribute("Class_" .. cid) == true then
			ownedClasses[cid] = true
		end
		local sl = (player:GetAttribute("ClassSkill_" .. cid) :: number?) or 1
		skillLevels[cid] = math.clamp(math.floor(sl), 1, LobbyConfig.MAX_CLASS_SKILL_LEVEL)
	end

	base.LobbyScrap = math.max(0, math.floor((player:GetAttribute("LobbyScrap") :: number?) or 0))
	base.ClassPity = math.max(0, math.floor((player:GetAttribute("ClassPity") :: number?) or 0))
	base.EquippedClass = (player:GetAttribute("EquippedClass") :: string?) or "Fighter"
	base.OwnedClasses = ownedClasses
	base.ClassSkills = skillLevels
	base.BestRound = (player:GetAttribute("BestRound") :: number?) or 1
	base.CubesMade = (player:GetAttribute("CubesMade") :: number?) or 0
	return base
end

local function applyPlayerData(player: Player, data: { [string]: any }?)
	if not player.Parent then
		return
	end
	if data then
		cachedRaw[player] = data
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
		if typeof(data.EquippedClass) == "string" and LobbyConfig.CLASSES[data.EquippedClass :: LobbyConfig.ClassId] then
			local eq = data.EquippedClass :: LobbyConfig.ClassId
			if eq == "Fighter" or player:GetAttribute("Class_" .. eq) == true then
				player:SetAttribute("EquippedClass", eq)
			end
		end
	else
		cachedRaw[player] = {}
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
	for _, cid in LobbyConfig.CLASS_ORDER do
		if player:GetAttribute("ClassSkill_" .. cid) == nil then
			player:SetAttribute("ClassSkill_" .. cid, 1)
		end
	end
	syncLeaderstats(player)

	local ds = getStore()
	if not ds then
		player:SetAttribute("DataLoaded", true)
		return
	end

	task.spawn(function()
		local key = "Player_" .. tostring(player.UserId)
		local ok, result = pcall(function()
			local opts = Instance.new("DataStoreGetOptions")
			opts.UseCache = false
			return ds:GetAsync(key, opts)
		end)
		if not player.Parent then
			return
		end
		if ok and typeof(result) == "table" then
			applyPlayerData(player, result :: { [string]: any })
		else
			applyPlayerData(player, nil)
		end
	end)
end

function PlayerDataService.SavePlayer(player: Player): boolean
	if not player:GetAttribute("DataLoaded") then
		return false
	end
	local ds = getStore()
	if not ds then
		return false
	end
	local payload = serializePlayer(player)
	cachedRaw[player] = payload
	local key = "Player_" .. tostring(player.UserId)
	local ok = pcall(function()
		ds:SetAsync(key, payload)
	end)
	return ok
end

function PlayerDataService.Init()
	Players.PlayerAdded:Connect(PlayerDataService.LoadPlayer)
	for _, plr in Players:GetPlayers() do
		PlayerDataService.LoadPlayer(plr)
	end

	Players.PlayerRemoving:Connect(function(player)
		PlayerDataService.SavePlayer(player)
		cachedRaw[player] = nil
	end)

	game:BindToClose(function()
		for _, plr in Players:GetPlayers() do
			PlayerDataService.SavePlayer(plr)
		end
	end)
end

return PlayerDataService
