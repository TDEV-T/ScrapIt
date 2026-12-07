--!strict

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local ProfileStore = require(ServerScriptService:WaitForChild("ServerPackages"):WaitForChild("profilestore"))
local SaveData = require(script.SaveData)

local legacyStore = if RunService:IsStudio() then nil else DataStoreService:GetDataStore("ScrapIt_PlayerData_v1")
local store = ProfileStore.New("ScrapIt_PlayerProfiles_v2", { LegacyImported = false, Player = {} })
local sessionStore = if RunService:IsStudio() then store.Mock else store
local LOAD_TIMEOUT = 45

local PlayerProfiles = {}
local loading: { [Player]: boolean } = {}
local sessions: { [Player]: { profile: typeof(store:StartSessionAsync("")), ending: boolean } } = {}

local function loadFailed(player: Player, reason: unknown)
	warn("[PlayerProfiles] Failed to load", player.UserId, reason)
	if player.Parent == Players and not ProfileStore.IsClosing then
		player:Kick("Your save could not be loaded. Please rejoin.")
	end
end

function PlayerProfiles.Load(
	player: Player,
	apply: (Player, SaveData.Fields) -> (),
	capture: (Player) -> SaveData.Fields
)
	if loading[player] or sessions[player] or player.Parent ~= Players then
		return
	end
	loading[player] = true
	local key = "Player_" .. tostring(player.UserId)
	local deadline = os.clock() + LOAD_TIMEOUT
	local ok, profile = pcall(function()
		return sessionStore:StartSessionAsync(key, {
			Cancel = function()
				return player.Parent ~= Players or os.clock() >= deadline
			end,
		})
	end)
	if not ok or not profile then
		loading[player] = nil
		loadFailed(player, if ok then "No profile session" else profile)
		return
	end
	if player.Parent ~= Players then
		loading[player] = nil
		profile:EndSession()
		return
	end

	local session = { profile = profile, ending = false }
	sessions[player] = session
	loading[player] = nil
	profile.OnSessionEnd:Connect(function()
		sessions[player] = nil
		player:SetAttribute("DataLoaded", false)
		if not session.ending and player.Parent == Players and not ProfileStore.IsClosing then
			player:Kick("Your save session ended. Please rejoin.")
		end
	end)
	profile:AddUserId(player.UserId)
	profile:Reconcile()
	local data: SaveData.Record = profile.Data
	if not data.LegacyImported then
		local imported, raw = pcall(function()
			if legacyStore then
				local options = Instance.new("DataStoreGetOptions")
				options.UseCache = false
				return legacyStore:GetAsync(key, options)
			end
			return nil
		end)
		if not profile:IsActive() then
			return
		end
		if player.Parent ~= Players or not imported or not SaveData.ImportLegacy(data, raw) then
			session.ending = true
			profile:EndSession()
			if player.Parent == Players then
				loadFailed(player, if imported then "Invalid legacy save" else raw)
			end
			return
		end
	end

	profile.OnSave:Connect(function()
		if player:GetAttribute("DataLoaded") == true then
			SaveData.Merge(data.Player, capture(player))
		end
	end)
	local applied, err = pcall(apply, player, data.Player)
	if not applied then
		session.ending = true
		profile:EndSession()
		loadFailed(player, err)
	end
end

function PlayerProfiles.Save(player: Player): boolean
	local session = sessions[player]
	local profile = if session then session.profile else nil
	if not profile or not profile:IsActive() or player:GetAttribute("DataLoaded") ~= true then
		return false
	end
	profile:Save()
	return true
end

Players.PlayerRemoving:Connect(function(player)
	local session = sessions[player]
	if session and session.profile then
		session.ending = true
		session.profile:EndSession()
	end
end)

return PlayerProfiles
