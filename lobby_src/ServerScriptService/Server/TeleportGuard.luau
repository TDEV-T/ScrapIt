--!strict
-- Safe TeleportAsync wrapper (LihFolk Vault V2 pattern: save before hop, bounded retries, TeleportInitFailed recovery).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local TeleportService = game:GetService("TeleportService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Network = require(Shared:WaitForChild("Network"))
local TeleportRoutes = require(ServerScriptService:WaitForChild("TeleportRoutes"))

local PlayerDataService = require(script.Parent:WaitForChild("PlayerDataService"))

local MAX_CALL_TRIES = 4
local MAX_LATE_RETRIES = 2
local BACKOFF = { 1, 2, 4 }

local lateRetries: { [Player]: number } = {}
local teleportingPlayers: { [Player]: boolean } = {}

local TeleportGuard = {}

local function notifyPlayers(group: { Player }, msg: string, isError: boolean)
	for _, plr in group do
		if plr.Parent then
			Network.LobbyNotify.sendTo({ message = msg, isError = isError }, plr)
		end
	end
end

function TeleportGuard.IsTeleporting(player: Player): boolean
	return teleportingPlayers[player] == true
end

local function release(group: { Player })
	for _, player in group do
		teleportingPlayers[player] = nil
		lateRetries[player] = nil
	end
end

local function teleport(placeId: number, group: { Player }, options: TeleportOptions?): boolean
	for attempt = 1, MAX_CALL_TRIES do
		local present: { Player } = {}
		for _, player in group do
			if player.Parent == Players and teleportingPlayers[player] then
				table.insert(present, player)
			end
		end
		if #present == 0 then
			break
		end

		local ok, err = pcall(TeleportService.TeleportAsync, TeleportService, placeId, present, options)
		if ok then
			return true
		end
		warn(`[TeleportGuard] TeleportAsync {game.PlaceId} -> {placeId}, try {attempt} failed: {err}`)
		if attempt < MAX_CALL_TRIES then
			task.wait(BACKOFF[attempt])
		end
	end

	release(group)
	notifyPlayers(group, "Teleport failed — please try again in a moment!", true)
	return false
end

function TeleportGuard.Send(group: { Player }, options: TeleportOptions?): boolean
	if #group == 0 then
		return false
	end

	local placeId = TeleportRoutes.LobbyToIngame[game.PlaceId]
	local isStudio = RunService:IsStudio()
	if not isStudio and not placeId then
		warn(`[TeleportGuard] No Ingame destination configured for Lobby place {game.PlaceId}`)
		notifyPlayers(group, "This Lobby has no Ingame destination configured.", true)
		return false
	end

	local validGroup: { Player } = {}
	for _, plr in group do
		if plr.Parent and not teleportingPlayers[plr] then
			teleportingPlayers[plr] = true
			table.insert(validGroup, plr)
		end
	end
	if #validGroup == 0 then
		return false
	end

	-- The source holds the profile lock until PlayerRemoving. The destination waits for the final save.
	for _, plr in validGroup do
		if not PlayerDataService.SavePlayer(plr) then
			for _, member in validGroup do
				teleportingPlayers[member] = nil
			end
			notifyPlayers(validGroup, "A squad member's profile is still loading. Try again shortly.", true)
			return false
		end
	end

	if isStudio then
		notifyPlayers(validGroup, "Studio Mode: Publish & play in Roblox Client to teleport to Ingame!", false)
		task.delay(2.5, release, validGroup)
		return true
	end
	assert(placeId)

	for _, plr in validGroup do
		if plr.Parent == Players and not PlayerDataService.SavePlayer(plr) then
			release(validGroup)
			notifyPlayers(validGroup, "Could not save player data. Please try again!", true)
			return false
		end
	end

	notifyPlayers(validGroup, "Teleporting to Scrap Yard...", false)
	return teleport(placeId, validGroup, options)
end

local function shouldRetry(result: Enum.TeleportResult): boolean
	return result == Enum.TeleportResult.Flooded or result == Enum.TeleportResult.Failure
end

function TeleportGuard.Init()
	TeleportService.TeleportInitFailed:Connect(function(player, result, message, placeId, retryOptions)
		if not teleportingPlayers[player] then
			return
		end
		local used = lateRetries[player] or 0
		if not shouldRetry(result) or used >= MAX_LATE_RETRIES then
			release({ player })
			warn(
				string.format(
					"[TeleportGuard] %s stayed in Lobby: %s (%s)",
					player.Name,
					result.Name,
					tostring(message)
				)
			)
			notifyPlayers({ player }, "Could not join Ingame (" .. result.Name .. "). Try again!", true)
			return
		end

		lateRetries[player] = used + 1
		notifyPlayers({ player }, "Server busy, retrying teleport...", false)
		task.wait(if result == Enum.TeleportResult.Flooded then 8 else 2)
		if player.Parent == Players and lateRetries[player] == used + 1 then
			teleport(placeId, { player }, retryOptions)
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		lateRetries[player] = nil
		teleportingPlayers[player] = nil
	end)
end

return TeleportGuard
