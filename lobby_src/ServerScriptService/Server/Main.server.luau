--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared:WaitForChild("Remotes"))

Remotes.InitServer()

local PlayerDataService = require(script.Parent:WaitForChild("PlayerDataService"))
local TeleportGuard = require(script.Parent:WaitForChild("TeleportGuard"))
local ClassService = require(script.Parent:WaitForChild("ClassService"))
local LobbyPortalService = require(script.Parent:WaitForChild("LobbyPortalService"))

PlayerDataService.Init()
TeleportGuard.Init()
ClassService.Init()
LobbyPortalService.Init()

print("[Scrap It Lobby] Server systems initialized")
