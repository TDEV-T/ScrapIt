--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared:WaitForChild("Remotes"))

Remotes.InitServer()

local ScrapService = require(script.Parent:WaitForChild("ScrapService"))
local TrashService = require(script.Parent:WaitForChild("TrashService"))
local CompactorService = require(script.Parent:WaitForChild("CompactorService"))

ScrapService.Init()
TrashService.Init()
CompactorService.Init()

print("[Scrap It] Server systems initialized")
