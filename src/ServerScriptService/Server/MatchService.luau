--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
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
local restartRequested = false
local nextShiftRequested = false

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

local function getMvp(): (string, number)
	local bestName = "NONE"
	local bestCount = 0
	for plr, cnt in matchBreaks do
		if plr.Parent and cnt > bestCount then
			bestCount = cnt
			bestName = plr.DisplayName
		end
	end
	return bestName, bestCount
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
		local contrib = matchBreaks[plr] or 0
		local share = if totalBreaks > 0 then (contrib / totalBreaks) else 0
		local bonus = base + math.round(roundSpec.ClearBonusCash * 0.5 * share)
		if bonus > 0 then
			local cash = (plr:GetAttribute("Cash") :: number?) or 0
			plr:SetAttribute("Cash", cash + bonus)
		end
		if lobbyScrapGain > 0 then
			local scrap = (plr:GetAttribute("LobbyScrap") :: number?) or 0
			plr:SetAttribute("LobbyScrap", scrap + lobbyScrapGain)
		end
		if cleared or quotaMet then
			local best = (plr:GetAttribute("BestRound") :: number?) or 1
			if currentRound + 1 > best then
				plr:SetAttribute("BestRound", currentRound + 1)
			end
		end
		bonuses[tostring(plr.UserId)] = bonus
		task.spawn(PlayerDataService.SavePlayer, plr)
	end

	return bonuses, lobbyScrapGain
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
		restartRequested = false
		nextShiftRequested = false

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

		local roundSpec = ScrapLoopMath.GetRoundSpec(currentRound)
		table.clear(matchBreaks)
		CompactorService.ResetForNewMatch(currentRound == 1)
		CompactorService.ResetRoundCubes()
		QuestService.ResetForRound(currentRound)

		-- 2. Spawning phase: drop scaled trash mountains across the yard
		local totalPieces = TrashService.SpawnFullYardMountains(currentRound)
		setMatchAttrs("Spawning", Config.MATCH_SPAWN_TIME, Config.MATCH_SPAWN_TIME, totalPieces, totalPieces, roundSpec)
		publishMatch({
			kind = "Spawning",
			data = {
				TotalPieces = totalPieces,
				Duration = Config.MATCH_SPAWN_TIME,
				Round = currentRound,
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

		-- 3. Active phase: clear piles & hit cube quota before time runs out
		local timeLeft = roundSpec.DurationSeconds
		local rem, tot = TrashService.GetCounts()
		setMatchAttrs("Active", timeLeft, roundSpec.DurationSeconds, rem, tot, roundSpec)
		publishMatch({
			kind = "MatchStart",
			data = {
				TotalPieces = tot,
				Duration = roundSpec.DurationSeconds,
				ClearBonus = roundSpec.ClearBonusCash,
				Round = currentRound,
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
			setMatchAttrs("Active", timeLeft, roundSpec.DurationSeconds, curRem, curTot, roundSpec)
			if curTot > 0 and curRem <= 0 then
				break
			end
		end

		if not hasPlayers() then
			continue
		end

		-- 4. End-of-Run (Cleared or TimeUp): cash out loose drops/hopper, KEEP stacked cube tower!
		local endRem, endTot = TrashService.GetCounts()
		local cleared = (endTot > 0 and endRem <= 0)
		local clearedRatio = if endTot > 0 then (endTot - endRem) / endTot else 0

		ScrapService.CashOutAndClearGround()
		CompactorService.ResetForNewMatch(false)

		local roundStacked = CompactorService.GetRoundCubesStacked()
		local quotaMet = roundStacked >= roundSpec.QuotaCubes
		local bonuses, lobbyScrapGain = awardEndBonuses(cleared, quotaMet, clearedRatio, roundSpec)
		local mvpName, mvpBreaks = getMvp()
		local finalPhase: MatchPhase = if cleared then "Cleared" else "TimeUp"
		setMatchAttrs(finalPhase, 0, roundSpec.DurationSeconds, endRem, endTot, roundSpec)

		publishMatch({
			kind = finalPhase,
			data = {
				Cleared = cleared,
				QuotaMet = quotaMet,
				QuotaCubes = roundSpec.QuotaCubes,
				RoundCubes = roundStacked,
				Round = currentRound,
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
			},
		})

		while hasPlayers() and not restartRequested and not nextShiftRequested do
			task.wait(0.25)
		end

		if nextShiftRequested and (cleared or quotaMet) then
			currentRound += 1
		end
	end
end

function MatchService.Init()
	TrashService.SetProgressHandler(function(remaining: number, total: number, breaker: Player?)
		if breaker and breaker.Parent then
			matchBreaks[breaker] = (matchBreaks[breaker] or 0) + 1
		end
		ReplicatedStorage:SetAttribute("TrashRemaining", remaining)
		ReplicatedStorage:SetAttribute("TrashTotal", total)
	end)

	Network.RequestRestartMatch.listen(function(_, player: Player)
		if player:GetAttribute("DataLoaded") ~= true then
			return
		end
		if currentPhase == "Cleared" or currentPhase == "TimeUp" then
			restartRequested = true
		end
	end)

	Network.RequestNextShift.listen(function(_, player: Player)
		if player:GetAttribute("DataLoaded") ~= true then
			return
		end
		if currentPhase == "Cleared" or currentPhase == "TimeUp" then
			local spec = ScrapLoopMath.GetRoundSpec(currentRound)
			local rem, tot = TrashService.GetCounts()
			local cleared = (tot > 0 and rem <= 0)
			if cleared or CompactorService.GetRoundCubesStacked() >= spec.QuotaCubes then
				nextShiftRequested = true
			end
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		matchBreaks[player] = nil
	end)

	setMatchAttrs("Waiting", 0, 1, 0, 0, ScrapLoopMath.GetRoundSpec(1))
	task.spawn(runLoop)
end

return MatchService
