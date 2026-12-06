--!strict
-- Safe TeleportAsync wrapper (LihFolk Vault V2 pattern: save before hop, bounded retries, TeleportInitFailed recovery).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared:WaitForChild("Remotes"))

local PlayerDataService = require(script.Parent:WaitForChild("PlayerDataService"))

local MAX_CALL_TRIES = 4
local MAX_LATE_RETRIES = 2
local BACKOFF = { 1, 2, 4, 8 }

local lateRetries: { [Player]: number } = {}
local teleportingPlayers: { [Player]: boolean } = {}

local TeleportGuard = {}

local function notifyPlayers(group: { Player }, msg: string, isError: boolean)
	local re = Remotes.Get("LobbyNotify")
	for _, plr in group do
		if plr.Parent then
			re:FireClient(plr, msg, isError)
		end
	end
end

function TeleportGuard.IsTeleporting(player: Player): boolean
	return teleportingPlayers[player] == true
end

function TeleportGuard.Send(placeId: number, group: { Player }, options: TeleportOptions?): boolean
	if #group == 0 then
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

	-- Flush DataStore saves before leaving source server to prevent save/load race
	for _, plr in validGroup do
		PlayerDataService.SavePlayer(plr)
	end

	if RunService:IsStudio() then
		notifyPlayers(validGroup, "Studio Mode: Publish & play in Roblox Client to teleport to Ingame!", false)
		task.delay(2.5, function()
			for _, plr in validGroup do
				teleportingPlayers[plr] = nil
			end
		end)
		return true
	end

	notifyPlayers(validGroup, "Teleporting to Scrap Yard...", false)

	for try = 1, MAX_CALL_TRIES do
		local ok, err = pcall(TeleportService.TeleportAsync, TeleportService, placeId, validGroup, options)
		if ok then
			return true
		end
		warn(string.format("[TeleportGuard] TeleportAsync try %d failed: %s", try, tostring(err)))
		task.wait(BACKOFF[try] or 8)
	end

	for _, plr in validGroup do
		teleportingPlayers[plr] = nil
	end
	notifyPlayers(validGroup, "Teleport failed — please try again in a moment!", true)
	return false
end

local function shouldRetry(result: Enum.TeleportResult): boolean
	return result == Enum.TeleportResult.Flooded or result == Enum.TeleportResult.Failure
end

function TeleportGuard.Init()
	TeleportService.TeleportInitFailed:Connect(function(player, result, message, placeId, retryOptions)
		local used = lateRetries[player] or 0
		if not shouldRetry(result) or used >= MAX_LATE_RETRIES then
			lateRetries[player] = nil
			teleportingPlayers[player] = nil
			warn(string.format("[TeleportGuard] %s stayed in Lobby: %s (%s)", player.Name, result.Name, tostring(message)))
			notifyPlayers({ player }, "Could not join Ingame (" .. result.Name .. "). Try again!", true)
			return
		end

		lateRetries[player] = used + 1
		teleportingPlayers[player] = nil
		notifyPlayers({ player }, "Server busy, retrying teleport...", false)
		task.wait(if result == Enum.TeleportResult.Flooded then 8 else 2)
		if player.Parent then
			TeleportGuard.Send(placeId, { player }, retryOptions)
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		lateRetries[player] = nil
		teleportingPlayers[player] = nil
	end)
end

return TeleportGuard
