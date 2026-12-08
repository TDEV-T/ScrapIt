--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local GamePassConfig = require(Shared:WaitForChild("GamePassConfig"))
local Network = require(Shared:WaitForChild("Network"))
local NetworkAudience = require(script.Parent:WaitForChild("NetworkAudience"))
local ScrapLoopMath = require(Shared:WaitForChild("ScrapLoopMath"))

local CompactorService = require(script.Parent:WaitForChild("CompactorService"))
local PlayerDataService = require(script.Parent:WaitForChild("PlayerDataService"))
local QuestService = require(script.Parent:WaitForChild("QuestService"))
local ScrapService = require(script.Parent:WaitForChild("ScrapService"))
local TrashService = require(script.Parent:WaitForChild("TrashService"))

local MatchService = {}

export type MatchPhase = "Waiting" | "Spawning" | "Active" | "Cleared" | "TimeUp"

local currentPhase: MatchPhase = "Waiting"
local currentRound = 1
local matchBreaks: { [Player]: number } = {}
local teleportingPlayers: { [Player]: boolean } = {}

local function setMatchAttrs(
	phase: MatchPhase,
	timeLeft: number,
	timeTotal: number,
	rem: number,
	total: number,
	roundSpec: ScrapLoopMath.RoundSpec?
)
	currentPhase = phase
	local spec = roundSpec or ScrapLoopMath.GetRoundSpec(currentRound)
	local cubesStacked = CompactorService.GetRoundCubesStacked()
	local quotaMet = cubesStacked >= spec.QuotaCubes

	ReplicatedStorage:SetAttribute("MatchState", phase)
	ReplicatedStorage:SetAttribute("MatchTimeLeft", math.max(0, math.ceil(timeLeft)))
	ReplicatedStorage:SetAttribute("MatchTimeTotal", math.max(1, timeTotal))
	ReplicatedStorage:SetAttribute("TrashRemaining", math.max(0, rem))
	ReplicatedStorage:SetAttribute("TrashTotal", math.max(0, total))
	ReplicatedStorage:SetAttribute("CurrentRound", currentRound)
	ReplicatedStorage:SetAttribute("RoundQuotaCubes", spec.QuotaCubes)
	ReplicatedStorage:SetAttribute("RoundValueMult", spec.ValueMultiplier)
	ReplicatedStorage:SetAttribute("QuotaMet", quotaMet)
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
	if RunService:IsStudio() then
		warn("[MatchService] Studio Mode: cross-place teleport to Lobby skipped.")
		return
	end
	local ok, err = pcall(TeleportService.TeleportAsync, TeleportService, Config.LOBBY_PLACE_ID, readyList)
	if not ok then
		warn("[MatchService] TeleportAsync to Lobby failed:", tostring(err))
		for _, plr in readyList do
			teleportingPlayers[plr] = nil
		end
	end
end

local function awardEndBonuses(
	cleared: boolean,
	quotaMet: boolean,
	clearedRatio: number,
	roundSpec: ScrapLoopMath.RoundSpec
): ({ [string]: number }, number)
	local bonuses: { [string]: number } = {}
	local totalBreaks = 0
	for plr, cnt in matchBreaks do
		if plr.Parent and cnt > 0 then
			totalBreaks += cnt
		end
	end

	local base = if cleared
		then roundSpec.ClearBonusCash
		elseif quotaMet then math.round(roundSpec.ClearBonusCash * 0.65)
		else math.floor(roundSpec.ClearBonusCash * 0.25 * clearedRatio)
	local lobbyScrapGain = ScrapLoopMath.ComputeEndLobbyScrap(currentRound, cleared, quotaMet, clearedRatio)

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
		local bonus = math.round((base + math.round(roundSpec.ClearBonusCash * 0.5 * share)) * passCashMult)
		local plrScrapGain = math.max(0, math.round(lobbyScrapGain * passScrapMult))
		if bonus > 0 then
			local cash = (plr:GetAttribute("Cash") :: number?) or 0
			plr:SetAttribute("Cash", cash + bonus)
		end
		if plrScrapGain > 0 then
			local scrap = (plr:GetAttribute("LobbyScrap") :: number?) or 0
			plr:SetAttribute("LobbyScrap", scrap + plrScrapGain)
		end
		if cleared or quotaMet then
			local best = (plr:GetAttribute("BestRound") :: number?) or 1
			if currentRound + 1 > best then
				plr:SetAttribute("BestRound", currentRound + 1)
			end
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
			setMatchAttrs("Waiting", 0, 1, 0, 0, ScrapLoopMath.GetRoundSpec(1))
			while not hasPlayers() do
				task.wait(0.5)
			end
		end

		currentRound = 1
		local roundSpec = ScrapLoopMath.GetRoundSpec(1)
		local runDuration = Config.RUN_DURATION or roundSpec.DurationSeconds
		table.clear(matchBreaks)
		table.clear(teleportingPlayers)
		CompactorService.ResetForNewMatch(true)
		CompactorService.ResetRoundCubes()
		QuestService.ResetForRound(1)

		-- 2. Spawning phase: fixed trash yard ready to clear immediately
		local totalPieces = TrashService.SpawnFullYardMountains(1)
		setMatchAttrs("Spawning", Config.MATCH_SPAWN_TIME, Config.MATCH_SPAWN_TIME, totalPieces, totalPieces, roundSpec)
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

		local spawnLeft = Config.MATCH_SPAWN_TIME
		while spawnLeft > 0 and hasPlayers() do
			task.wait(0.25)
			spawnLeft -= 0.25
			local rem, tot = TrashService.GetCounts()
			setMatchAttrs("Spawning", spawnLeft, Config.MATCH_SPAWN_TIME, rem, tot, roundSpec)
		end

		if not hasPlayers() then
			continue
		end

		-- 3. Active phase: clear all fixed trash or play until timer runs out
		local timeLeft = runDuration
		local rem, tot = TrashService.GetCounts()
		setMatchAttrs("Active", timeLeft, runDuration, rem, tot, roundSpec)
		publishMatch({
			kind = "MatchStart",
			data = {
				TotalPieces = tot,
				Duration = runDuration,
				ClearBonus = roundSpec.ClearBonusCash,
				Round = 1,
				QuotaCubes = roundSpec.QuotaCubes,
				ValueMult = roundSpec.ValueMultiplier,
			},
		})

		while timeLeft > 0 and hasPlayers() do
			local curRem, curTot = TrashService.GetCounts()
			if curTot > 0 and curRem <= 0 then
				break
			end
			task.wait(0.25)
			timeLeft = math.max(0, timeLeft - 0.25)
			curRem, curTot = TrashService.GetCounts()
			setMatchAttrs("Active", timeLeft, runDuration, curRem, curTot, roundSpec)
			if curTot > 0 and curRem <= 0 then
				break
			end
		end

		if not hasPlayers() then
			continue
		end

		-- 4. End-of-Run (Cleared or TimeUp): cash out drops, rank MVP, save, then return to Lobby
		local endRem, endTot = TrashService.GetCounts()
		local cleared = (endTot > 0 and endRem <= 0)
		local clearedRatio = if endTot > 0 then (endTot - endRem) / endTot else 0

		ScrapService.CashOutAndClearGround()
		CompactorService.ResetForNewMatch(false)

		local roundStacked = CompactorService.GetRoundCubesStacked()
		local quotaMet = roundStacked >= roundSpec.QuotaCubes
		local bonuses, lobbyScrapGain = awardEndBonuses(cleared, quotaMet, clearedRatio, roundSpec)
		local rankedPlayers, mvpName, mvpBreaks = buildRankedPlayers(bonuses)
		local finalPhase: MatchPhase = if cleared then "Cleared" else "TimeUp"
		local returnAt = workspace:GetServerTimeNow() + (Config.RETURN_TO_LOBBY_DELAY or 15)
		setMatchAttrs(finalPhase, 0, runDuration, endRem, endTot, roundSpec)

		publishMatch({
			kind = finalPhase,
			data = {
				Cleared = cleared,
				QuotaMet = quotaMet,
				QuotaCubes = roundSpec.QuotaCubes,
				RoundCubes = roundStacked,
				Round = 1,
				ClearedRatio = clearedRatio,
				Remaining = endRem,
				Total = endTot,
				TimeRemaining = math.ceil(timeLeft),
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
		if currentPhase == "Cleared" or currentPhase == "TimeUp" then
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

	setMatchAttrs("Waiting", 0, 1, 0, 0, ScrapLoopMath.GetRoundSpec(1))
	task.spawn(runLoop)
end

return MatchService
