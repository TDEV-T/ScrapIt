--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

if ReplicatedStorage:GetAttribute("DayCycleStart") == nil then
	ReplicatedStorage:SetAttribute("DayCycleStart", workspace:GetServerTimeNow())
end

local NetworkAudience = require(script.Parent:WaitForChild("NetworkAudience"))

local PlayerDataService = require(script.Parent:WaitForChild("PlayerDataService"))
local PassService = require(script.Parent:WaitForChild("PassService"))
local QuestService = require(script.Parent:WaitForChild("QuestService"))
local ScrapService = require(script.Parent:WaitForChild("ScrapService"))
local UpgradeService = require(script.Parent:WaitForChild("UpgradeService"))
local TrashService = require(script.Parent:WaitForChild("TrashService"))
local CompactorService = require(script.Parent:WaitForChild("CompactorService"))
local YardDecorService = require(script.Parent:WaitForChild("YardDecorService"))
local ScrapBotService = require(script.Parent:WaitForChild("ScrapBotService"))
local MatchService = require(script.Parent:WaitForChild("MatchService"))
local PowerService = require(script.Parent:WaitForChild("PowerService"))
local ClassSkillService = require(script.Parent:WaitForChild("ClassSkillService"))
local AbilityService = require(script.Parent:WaitForChild("AbilityService"))
local BarrierService = require(script.Parent:WaitForChild("BarrierService"))
local JunkRainService = require(script.Parent:WaitForChild("JunkRainService"))

PlayerDataService.Init()
PassService.Init()
QuestService.Init()
ScrapService.Init()
UpgradeService.Init()
TrashService.Init()
CompactorService.Init()
YardDecorService.Init()
ScrapBotService.Init()
MatchService.Init()
PowerService.Init()
ClassSkillService.Init()
AbilityService.Init()
BarrierService.Init()
JunkRainService.Init()

NetworkAudience.Init(function(player)
	QuestService.SendState(player)
	CompactorService.SendState(player)
	MatchService.SendState(player)
end)

print("[Scrap It] Server systems initialized")
