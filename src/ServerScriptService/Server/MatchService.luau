--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local CompactorService = require(script.Parent:WaitForChild("CompactorService"))
local ScrapService = require(script.Parent:WaitForChild("ScrapService"))
local TrashService = require(script.Parent:WaitForChild("TrashService"))

local MatchService = {}

export type MatchPhase = "Waiting" | "Spawning" | "Active" | "Cleared" | "TimeUp"

local CLEAR_BASE_BONUS = 150
local currentPhase: MatchPhase = "Waiting"
local matchBreaks: { [Player]: number } = {}
local restartRequested = false

local function setMatchAttrs(phase: MatchPhase, timeLeft: number, timeTotal: number, rem: number, total: number)
	currentPhase = phase
	ReplicatedStorage:SetAttribute("MatchState", phase)
	ReplicatedStorage:SetAttribute("MatchTimeLeft", math.max(0, math.ceil(timeLeft)))
	ReplicatedStorage:SetAttribute("MatchTimeTotal", math.max(1, timeTotal))
	ReplicatedStorage:SetAttribute("TrashRemaining", math.max(0, rem))
	ReplicatedStorage:SetAttribute("TrashTotal", math.max(0, total))
end

function MatchService.GetPhase(): MatchPhase
	return currentPhase
end

local function hasPlayers(): boolean
	return #Players:GetPlayers() > 0
end

local function awardEndBonuses(cleared: boolean, clearedRatio: number): { [string]: number }
	local bonuses: { [string]: number } = {}
	local totalBreaks = 0
	for plr, cnt in matchBreaks do
		if plr.Parent and cnt > 0 then
			totalBreaks += cnt
		end
	end

	local base = if cleared
		then CLEAR_BASE_BONUS
		else math.floor(CLEAR_BASE_BONUS * 0.35 * clearedRatio)

	for _, plr in Players:GetPlayers() do
		local contrib = matchBreaks[plr] or 0
		local share = if totalBreaks > 0 then (contrib / totalBreaks) else 0
		local bonus = base + math.round(CLEAR_BASE_BONUS * 0.5 * share)
		if bonus > 0 then
			local cash = (plr:GetAttribute("Cash") :: number?) or 0
			plr:SetAttribute("Cash", cash + bonus)
		end
		bonuses[tostring(plr.UserId)] = bonus
	end

	return bonuses
end

local function runLoop()
	local matchRemote = Remotes.Get("MatchUpdated")

	while true do
		restartRequested = false

		-- 1. Wait for at least 1 player to enter from Lobby
		if not hasPlayers() then
			TrashService.ClearYard()
			setMatchAttrs("Waiting", 0, 1, 0, 0)
			while not hasPlayers() do
				task.wait(0.5)
			end
		end

		table.clear(matchBreaks)
		CompactorService.ResetForNewMatch(true)

		-- 2. Spawning phase: drop tall trash mountains across the yard
		local totalPieces = TrashService.SpawnFullYardMountains()
		setMatchAttrs("Spawning", Config.MATCH_SPAWN_TIME, Config.MATCH_SPAWN_TIME, totalPieces, totalPieces)
		matchRemote:FireAllClients("Spawning", {
			TotalPieces = totalPieces,
			Duration = Config.MATCH_SPAWN_TIME,
		})

		local spawnLeft = Config.MATCH_SPAWN_TIME
		while spawnLeft > 0 and hasPlayers() do
			task.wait(0.25)
			spawnLeft -= 0.25
			local rem, tot = TrashService.GetCounts()
			setMatchAttrs("Spawning", spawnLeft, Config.MATCH_SPAWN_TIME, rem, tot)
		end

		if not hasPlayers() then
			continue
		end

		-- 3. Active phase: clear all tall piles & compact higher and higher until empty or time runs out
		local timeLeft = Config.MATCH_DURATION
		local rem, tot = TrashService.GetCounts()
		setMatchAttrs("Active", timeLeft, Config.MATCH_DURATION, rem, tot)
		matchRemote:FireAllClients("MatchStart", {
			TotalPieces = tot,
			Duration = Config.MATCH_DURATION,
			ClearBonus = CLEAR_BASE_BONUS,
		})

		while timeLeft > 0 and hasPlayers() do
			local curRem, curTot = TrashService.GetCounts()
			if curTot > 0 and curRem <= 0 then
				break
			end
			task.wait(0.25)
			timeLeft = math.max(0, timeLeft - 0.25)
			curRem, curTot = TrashService.GetCounts()
			setMatchAttrs("Active", timeLeft, Config.MATCH_DURATION, curRem, curTot)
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

		local bonuses = awardEndBonuses(cleared, clearedRatio)
		local finalPhase: MatchPhase = if cleared then "Cleared" else "TimeUp"
		setMatchAttrs(finalPhase, 0, Config.MATCH_DURATION, endRem, endTot)

		matchRemote:FireAllClients(finalPhase, {
			Cleared = cleared,
			ClearedRatio = clearedRatio,
			Remaining = endRem,
			Total = endTot,
			TimeRemaining = math.ceil(timeLeft),
			StackedCubes = CompactorService.GetStackedCount(),
			StackedLayers = CompactorService.GetStackedLayers(),
			Bonuses = bonuses,
		})

		-- Hold in end-of-run state until players exit (future Lobby teleport) or trigger New Run
		while hasPlayers() and not restartRequested do
			task.wait(0.25)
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

	Remotes.Get("RequestRestartMatch").OnServerEvent:Connect(function(_player: Player)
		if currentPhase == "Cleared" or currentPhase == "TimeUp" then
			restartRequested = true
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		matchBreaks[player] = nil
	end)

	setMatchAttrs("Waiting", 0, 1, 0, 0)
	task.spawn(runLoop)
end

return MatchService
