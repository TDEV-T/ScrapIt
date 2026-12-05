--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared:WaitForChild("Remotes"))

Remotes.InitServer()

local PlayerDataService = require(script.Parent:WaitForChild("PlayerDataService"))
local ScrapService = require(script.Parent:WaitForChild("ScrapService"))
local UpgradeService = require(script.Parent:WaitForChild("UpgradeService"))
local TrashService = require(script.Parent:WaitForChild("TrashService"))
local CompactorService = require(script.Parent:WaitForChild("CompactorService"))
local YardDecorService = require(script.Parent:WaitForChild("YardDecorService"))
local ScrapBotService = require(script.Parent:WaitForChild("ScrapBotService"))
local MatchService = require(script.Parent:WaitForChild("MatchService"))

PlayerDataService.Init()
ScrapService.Init()
UpgradeService.Init()
TrashService.Init()
CompactorService.Init()
YardDecorService.Init()
ScrapBotService.Init()
MatchService.Init()

print("[Scrap It] Server systems initialized")
