--!strict
-- Server-authoritative Shift Contracts / Quests for per-round micro-goals and dopamine payouts.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Network = require(Shared:WaitForChild("Network"))
local NetworkAudience = require(script.Parent:WaitForChild("NetworkAudience"))
local ScrapLoopMath = require(Shared:WaitForChild("ScrapLoopMath"))

local QuestService = {}

local currentRound = 1
local playerQuests: { [Player]: { ScrapLoopMath.ShiftQuest } } = {}

local function cloneQuests(roundNum: number): { ScrapLoopMath.ShiftQuest }
	local template = ScrapLoopMath.BuildQuestsForRound(roundNum)
	local out: { ScrapLoopMath.ShiftQuest } = table.create(#template)
	for i, q in template do
		out[i] = {
			Id = q.Id,
			Kind = q.Kind,
			Title = q.Title,
			Target = q.Target,
			Progress = 0,
			RewardCash = q.RewardCash,
			Completed = false,
		}
	end
	return out
end

local function sendQuests(player: Player, completedTitle: string?, completedCash: number?)
	local list = playerQuests[player]
	if not list or not NetworkAudience.IsReady(player) then
		return
	end
	Network.QuestUpdated.sendTo({ quests = list, completedTitle = completedTitle, completedCash = completedCash }, player)
end

local function initPlayer(player: Player)
	if player:GetAttribute("QuestsCompleted") == nil then
		player:SetAttribute("QuestsCompleted", 0)
	end
	playerQuests[player] = cloneQuests(currentRound)
end

function QuestService.SendState(player: Player)
	if not playerQuests[player] then
		initPlayer(player)
	end
	sendQuests(player, nil, nil)
end

function QuestService.ResetForRound(roundNum: number)
	currentRound = math.max(1, math.floor(roundNum))
	for _, player in Players:GetPlayers() do
		playerQuests[player] = cloneQuests(currentRound)
		sendQuests(player, nil, nil)
	end
end

function QuestService.RecordProgress(
	player: Player?,
	kind: ScrapLoopMath.QuestKind,
	amount: number,
	isMaxMetric: boolean?
)
	if not player or not player.Parent then
		return
	end
	local list = playerQuests[player]
	if not list then
		list = cloneQuests(currentRound)
		playerQuests[player] = list
	end

	local changed = false
	local justCompletedTitle: string? = nil
	local justCompletedCash: number? = nil

	for _, q in list do
		if q.Kind == kind and not q.Completed then
			local prev = q.Progress
			if isMaxMetric then
				q.Progress = math.min(q.Target, math.max(q.Progress, math.floor(amount)))
			else
				q.Progress = math.min(q.Target, q.Progress + math.max(0, math.floor(amount)))
			end

			if q.Progress ~= prev then
				changed = true
			end

			if q.Progress >= q.Target then
				q.Completed = true
				changed = true
				justCompletedTitle = q.Title
				justCompletedCash = q.RewardCash

				local cash = (player:GetAttribute("Cash") :: number?) or 0
				player:SetAttribute("Cash", cash + q.RewardCash)

				local doneCount = (player:GetAttribute("QuestsCompleted") :: number?) or 0
				player:SetAttribute("QuestsCompleted", doneCount + 1)

				-- Bonus battery boost on quest completion
				local maxPwr = (player:GetAttribute("MaxPower") :: number?) or 100
				local pwr = (player:GetAttribute("Power") :: number?) or maxPwr
				player:SetAttribute("Power", math.min(maxPwr, pwr + 15))
			end
		end
	end

	if changed then
		sendQuests(player, justCompletedTitle, justCompletedCash)
	end
end

function QuestService.Init()
	Players.PlayerAdded:Connect(initPlayer)
	for _, player in Players:GetPlayers() do
		initPlayer(player)
	end

	Players.PlayerRemoving:Connect(function(player)
		playerQuests[player] = nil
	end)
end

return QuestService
