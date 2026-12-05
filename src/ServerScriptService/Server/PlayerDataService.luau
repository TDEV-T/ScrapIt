--!strict

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local UpgradeConfig = require(Shared:WaitForChild("UpgradeConfig"))

local PlayerDataService = {}

local STORE_NAME = "ScrapIt_PlayerData_v1"
local store: DataStore? = nil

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

local function serializePlayer(player: Player): { [string]: any }
	local upgs: { [string]: number } = {}
	for _, id in UpgradeConfig.ALL_ORDER do
		upgs[id] = UpgradeConfig.GetLevel(player, id)
	end
	return {
		Cash = (player:GetAttribute("Cash") :: number?) or 0,
		BestRound = (player:GetAttribute("BestRound") :: number?) or 1,
		CubesMade = (player:GetAttribute("CubesMade") :: number?) or 0,
		Upgrades = upgs,
	}
end

local function applyPlayerData(player: Player, data: { [string]: any }?)
	if not player.Parent then
		return
	end
	if data then
		if typeof(data.Cash) == "number" then
			player:SetAttribute("Cash", math.max(0, math.floor(data.Cash)))
		end
		if typeof(data.BestRound) == "number" then
			player:SetAttribute("BestRound", math.max(1, math.floor(data.BestRound)))
		end
		if typeof(data.CubesMade) == "number" then
			player:SetAttribute("CubesMade", math.max(0, math.floor(data.CubesMade)))
		end
		if typeof(data.Upgrades) == "table" then
			for _, id in UpgradeConfig.ALL_ORDER do
				local raw = (data.Upgrades :: { [string]: unknown })[id]
				if typeof(raw) == "number" then
					local def = UpgradeConfig.DEFS[id]
					local clamped = math.clamp(math.floor(raw), 1, def.MaxLevel)
					player:SetAttribute(UpgradeConfig.AttrName(id), clamped)
				end
			end
		end
	end

	-- Sync bot attributes and WalkSpeed after restoring upgrades
	if UpgradeConfig.GetLevel(player, "BotUnit") >= 2 then
		player:SetAttribute("Bot_Owned", true)
	end
	player:SetAttribute("Bot_PowerLevel", UpgradeConfig.GetLevel(player, "BotPower"))
	player:SetAttribute("Bot_SpeedLevel", UpgradeConfig.GetLevel(player, "BotSpeed"))

	local char = player.Character
	local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
	if hum then
		hum.WalkSpeed = UpgradeConfig.GetPlayerStats(player).WalkSpeed
	end

	player:SetAttribute("DataLoaded", true)
end

function PlayerDataService.LoadPlayer(player: Player)
	if player:GetAttribute("BestRound") == nil then
		player:SetAttribute("BestRound", 1)
	end

	local ds = getStore()
	if not ds then
		player:SetAttribute("DataLoaded", true)
		return
	end

	task.spawn(function()
		local key = "Player_" .. tostring(player.UserId)
		local ok, result = pcall(function()
			return ds:GetAsync(key)
		end)
		if not player.Parent then
			return
		end
		if ok and typeof(result) == "table" then
			applyPlayerData(player, result :: { [string]: any })
		else
			player:SetAttribute("DataLoaded", true)
		end
	end)
end

function PlayerDataService.SavePlayer(player: Player)
	if not player:GetAttribute("DataLoaded") then
		return
	end
	local ds = getStore()
	if not ds then
		return
	end

	local payload = serializePlayer(player)
	local key = "Player_" .. tostring(player.UserId)
	pcall(function()
		ds:SetAsync(key, payload)
	end)
end

function PlayerDataService.Init()
	Players.PlayerAdded:Connect(PlayerDataService.LoadPlayer)
	for _, plr in Players:GetPlayers() do
		PlayerDataService.LoadPlayer(plr)
	end

	Players.PlayerRemoving:Connect(function(player)
		PlayerDataService.SavePlayer(player)
	end)

	task.spawn(function()
		while true do
			task.wait(60)
			for _, plr in Players:GetPlayers() do
				task.spawn(PlayerDataService.SavePlayer, plr)
			end
		end
	end)

	game:BindToClose(function()
		for _, plr in Players:GetPlayers() do
			PlayerDataService.SavePlayer(plr)
		end
	end)
end

return PlayerDataService
