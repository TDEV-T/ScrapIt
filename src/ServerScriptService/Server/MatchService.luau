--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local TeleportService = game:GetService("TeleportService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local GamePassConfig = require(Shared:WaitForChild("GamePassConfig"))
local Network = require(Shared:WaitForChild("Network"))
local NetworkAudience = require(script.Parent:WaitForChild("NetworkAudience"))
local ScrapLoopMath = require(Shared:WaitForChild("ScrapLoopMath"))
local TeleportRoutes = require(ServerScriptService:WaitForChild("TeleportRoutes"))

local CompactorService = require(script.Parent:WaitForChild("CompactorService"))
local PlayerDataService = require(script.Parent:WaitForChild("PlayerDataService"))
local QuestService = require(script.Parent:WaitForChild("QuestService"))
local ScrapBotService = require(script.Parent:WaitForChild("ScrapBotService"))
local ScrapService = require(script.Parent:WaitForChild("ScrapService"))
local TrashService = require(script.Parent:WaitForChild("TrashService"))

local MatchService = {}

export type MatchPhase = "Waiting" | "Spawning" | "Active" | "Cleared"

local currentPhase: MatchPhase = "Waiting"
local currentRound = 1
local matchBreaks: { [Player]: number } = {}
local teleportingPlayers: { [Player]: boolean } = {}

local function setMatchAttrs(phase: MatchPhase, rem: number, total: number, roundSpec: ScrapLoopMath.RoundSpec)
	currentPhase = phase
	ReplicatedStorage:SetAttribute("MatchState", phase)
	ReplicatedStorage:SetAttribute("TrashRemaining", math.max(0, rem))
	ReplicatedStorage:SetAttribute("TrashTotal", math.max(0, total))
	ReplicatedStorage:SetAttribute("CurrentRound", currentRound)
	ReplicatedStorage:SetAttribute("RoundQuotaCubes", roundSpec.QuotaCubes)
	ReplicatedStorage:SetAttribute("RoundValueMult", roundSpec.ValueMultiplier)
end

function MatchService.GetPhase(): MatchPhase
	return currentPhase
end

local function hasPlayers(): boolean
	for _, player in Players:GetPlayers() do
		if player:GetAttribute("DataLoaded") == true then
			return true
		end
	end
	return false
end

local function returnPlayersToLobby(targets: { Player })
	if RunService:IsStudio() then
		warn("[MatchService] Studio Mode: cross-place teleport to Lobby skipped.")
		return
	end
	local lobbyPlaceId = TeleportRoutes.IngameToLobby[game.PlaceId]
	if not lobbyPlaceId then
		warn(`[MatchService] No Lobby destination configured for Ingame place {game.PlaceId}`)
		return
	end

	local readyList: { Player } = {}
	for _, plr in targets do
		if plr.Parent == Players and not teleportingPlayers[plr] then
			teleportingPlayers[plr] = true
			PlayerDataService.SavePlayer(plr)
			table.insert(readyList, plr)
		end
	end
	if #readyList == 0 then
		return
	end
	local ok, err = pcall(TeleportService.TeleportAsync, TeleportService, lobbyPlaceId, readyList)
	if not ok then
		warn(`[MatchService] TeleportAsync {game.PlaceId} -> {lobbyPlaceId} failed: {err}`)
		for _, plr in readyList do
			teleportingPlayers[plr] = nil
		end
	end
end

local function awardClearBonuses(roundSpec: ScrapLoopMath.RoundSpec): ({ [string]: number }, number)
	local bonuses: { [string]: number } = {}
	local totalBreaks = 0
	for plr, cnt in matchBreaks do
		if plr.Parent and cnt > 0 then
			totalBreaks += cnt
		end
	end

	local lobbyScrapGain = ScrapLoopMath.ComputeEndLobbyScrap(currentRound, true, false, 1)

	for _, plr in Players:GetPlayers() do
		if plr:GetAttribute("DataLoaded") ~= true then
			continue
		end
		local hasDouble = GamePassConfig.IsOwned(plr, "DoubleCash")
		local hasVip = GamePassConfig.IsOwned(plr, "VipScrapper")
		local passCashMult = (if hasDouble then 2.0 else 1.0) * (if hasVip then 1.5 else 1.0)
		local passScrapMult = (if hasDouble then 1.5 else 1.0) * (if hasVip then 1.25 else 1.0)
		local contrib = matchBreaks[plr] or 0
		local share = if totalBreaks > 0 then (contrib / totalBreaks) else 0
		local contributionBonus = math.round(roundSpec.ClearBonusCash * 0.5 * share)
		local bonus = math.round((roundSpec.ClearBonusCash + contributionBonus) * passCashMult)
		local plrScrapGain = math.max(0, math.round(lobbyScrapGain * passScrapMult))
		if bonus > 0 then
			local cash = (plr:GetAttribute("Cash") :: number?) or 0
			plr:SetAttribute("Cash", cash + bonus)
		end
		if plrScrapGain > 0 then
			local scrap = (plr:GetAttribute("LobbyScrap") :: number?) or 0
			plr:SetAttribute("LobbyScrap", scrap + plrScrapGain)
		end
		local best = (plr:GetAttribute("BestRound") :: number?) or 1
		if currentRound + 1 > best then
			plr:SetAttribute("BestRound", currentRound + 1)
		end
		bonuses[tostring(plr.UserId)] = bonus
		PlayerDataService.SavePlayer(plr)
	end

	return bonuses, lobbyScrapGain
end

local function buildRankedPlayers(bonuses: { [string]: number }): ({ ScrapLoopMath.MatchPlayerSummary }, string, number)
	local inputs: { ScrapLoopMath.MatchPlayerInput } = {}
	for _, plr in Players:GetPlayers() do
		if plr:GetAttribute("DataLoaded") == true then
			table.insert(inputs, {
				UserId = plr.UserId,
				DisplayName = plr.DisplayName,
				Breaks = matchBreaks[plr] or 0,
				Cubes = CompactorService.GetPlayerCubes(plr),
				BonusCash = bonuses[tostring(plr.UserId)] or 0,
			})
		end
	end

	local ranked = ScrapLoopMath.RankMatchPlayers(inputs)
	if #ranked > 0 and ranked[1].IsMvp then
		return ranked, ranked[1].DisplayName, ranked[1].Breaks
	end
	return ranked, "NONE", 0
end

type MatchUpdate = { kind: string, data: { [string]: any } }
local lastMatchUpdate: MatchUpdate? = nil

local function publishMatch(update: MatchUpdate)
	lastMatchUpdate = update
	Network.MatchUpdated.sendToList(update, NetworkAudience.GetPlayers())
end

local function awardMilestoneCash(clearedRatio: number, cash: number, roundSpec: ScrapLoopMath.RoundSpec)
	for _, player in Players:GetPlayers() do
		if player:GetAttribute("DataLoaded") == true then
			player:SetAttribute("Cash", ((player:GetAttribute("Cash") :: number?) or 0) + cash)
		end
	end
	Network.MatchUpdated.sendToList({
		kind = "YardMilestone",
		data = {
			Round = roundSpec.Round,
			QuotaCubes = roundSpec.QuotaCubes,
			ClearedRatio = clearedRatio,
			ClearBonus = cash,
		},
	}, NetworkAudience.GetPlayers())
end

function MatchService.SendState(player: Player)
	if lastMatchUpdate then
		Network.MatchUpdated.sendTo(lastMatchUpdate, player)
	end
end

local function runLoop()
	while true do
		-- 1. Wait for at least 1 player to enter
		if not hasPlayers() then
			lastMatchUpdate = nil
			currentRound = 1
			TrashService.ClearYard()
			CompactorService.ResetRoundCubes()
			setMatchAttrs("Waiting", 0, 0, ScrapLoopMath.GetRoundSpec(1))
			while not hasPlayers() do
				task.wait(0.5)
			end
		end

		currentRound = 1
		local roundSpec = ScrapLoopMath.GetRoundSpec(1)
		table.clear(matchBreaks)
		table.clear(teleportingPlayers)
		CompactorService.ResetForNewMatch(true)
		CompactorService.ResetRoundCubes()
		QuestService.ResetForRound(1)

		-- 2. Spawning phase: fixed trash yard ready to clear immediately
		local totalPieces = TrashService.SpawnFullYardMountains(1)
		local spawnLeft = Config.MATCH_SPAWN_TIME
		ReplicatedStorage:SetAttribute("MatchSpawnTimeLeft", math.ceil(spawnLeft))
		setMatchAttrs("Spawning", totalPieces, totalPieces, roundSpec)
		publishMatch({
			kind = "Spawning",
			data = {
				TotalPieces = totalPieces,
				Duration = Config.MATCH_SPAWN_TIME,
				Round = 1,
				QuotaCubes = roundSpec.QuotaCubes,
				ValueMult = roundSpec.ValueMultiplier,
			},
		})

		while spawnLeft > 0 and hasPlayers() do
			task.wait(0.25)
			spawnLeft -= 0.25
			ReplicatedStorage:SetAttribute("MatchSpawnTimeLeft", math.max(0, math.ceil(spawnLeft)))
		end

		if not hasPlayers() then
			continue
		end

		-- 3. Active phase: clear all tracked trash
		local rem, tot = TrashService.GetCounts()
		setMatchAttrs("Active", rem, tot, roundSpec)
		publishMatch({
			kind = "MatchStart",
			data = {
				TotalPieces = tot,
				ClearBonus = roundSpec.ClearBonusCash,
				Round = 1,
				QuotaCubes = roundSpec.QuotaCubes,
				ValueMult = roundSpec.ValueMultiplier,
			},
		})

		local milestoneIndex = 1
		while hasPlayers() and (tot <= 0 or rem > 0) do
			task.wait(0.25)
			rem, tot = TrashService.GetCounts()
			if tot > 0 then
				local cleared = tot - rem
				local milestoneCash = 0
				local milestoneRatio = 0
				local milestone = Config.YARD_CLEAR_MILESTONES[milestoneIndex]
				while milestone and cleared >= math.ceil(tot * milestone.Fraction) do
					milestoneCash += milestone.Cash
					milestoneRatio = milestone.Fraction
					milestoneIndex += 1
					milestone = Config.YARD_CLEAR_MILESTONES[milestoneIndex]
				end
				if milestoneCash > 0 then
					awardMilestoneCash(milestoneRatio, milestoneCash, roundSpec)
				end
			end
		end

		if not hasPlayers() then
			continue
		end

		-- 4. Cash out drops, rank MVP, save, then return to Lobby
		ScrapService.CashOutAndClearGround()
		CompactorService.ResetForNewMatch(false)
		ScrapBotService.CashOutCollectors()

		local roundStacked = CompactorService.GetRoundCubesStacked()
		local quotaMet = roundStacked >= roundSpec.QuotaCubes
		local bonuses, lobbyScrapGain = awardClearBonuses(roundSpec)
		local rankedPlayers, mvpName, mvpBreaks = buildRankedPlayers(bonuses)
		local returnAt = workspace:GetServerTimeNow() + (Config.RETURN_TO_LOBBY_DELAY or 15)
		setMatchAttrs("Cleared", rem, tot, roundSpec)

		publishMatch({
			kind = "Cleared",
			data = {
				Cleared = true,
				QuotaMet = quotaMet,
				QuotaCubes = roundSpec.QuotaCubes,
				RoundCubes = roundStacked,
				Round = 1,
				ClearedRatio = 1,
				Remaining = rem,
				Total = tot,
				StackedCubes = CompactorService.GetStackedCount(),
				StackedLayers = CompactorService.GetStackedLayers(),
				Bonuses = bonuses,
				LobbyScrapGain = lobbyScrapGain,
				MvpName = mvpName,
				MvpBreaks = mvpBreaks,
				ReturnAt = returnAt,
				Players = rankedPlayers,
			},
		})

		-- Auto-return players to Lobby once countdown expires; reset only when server empties
		local autoReturned = false
		while hasPlayers() do
			if not autoReturned and workspace:GetServerTimeNow() >= returnAt then
				autoReturned = true
				returnPlayersToLobby(Players:GetPlayers())
			end
			task.wait(0.25)
		end
	end
end

function MatchService.Init()
	TrashService.ProgressChanged:Connect(function(remaining: number, total: number, breaker: Player?)
		if breaker and breaker.Parent then
			matchBreaks[breaker] = (matchBreaks[breaker] or 0) + 1
		end
		ReplicatedStorage:SetAttribute("TrashRemaining", remaining)
		ReplicatedStorage:SetAttribute("TrashTotal", total)
	end)

	Network.RequestReturnToLobby.listen(function(_, player: Player)
		if player:GetAttribute("DataLoaded") ~= true then
			return
		end
		if currentPhase == "Cleared" then
			returnPlayersToLobby({ player })
		end
	end)

	TeleportService.TeleportInitFailed:Connect(function(player)
		teleportingPlayers[player] = nil
	end)

	Players.PlayerRemoving:Connect(function(player)
		matchBreaks[player] = nil
		teleportingPlayers[player] = nil
	end)

	setMatchAttrs("Waiting", 0, 0, ScrapLoopMath.GetRoundSpec(1))
	task.spawn(runLoop)
end

return MatchService
