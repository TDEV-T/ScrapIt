--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PlayerDataService = require(script.Parent:WaitForChild("PlayerDataService"))
local TeleportGuard = require(script.Parent:WaitForChild("TeleportGuard"))
local ClassService = require(script.Parent:WaitForChild("ClassService"))
local FistSkinService = require(script.Parent:WaitForChild("FistSkinService"))
local PassService = require(script.Parent:WaitForChild("PassService"))
local LobbyPortalService = require(script.Parent:WaitForChild("LobbyPortalService"))

PlayerDataService.Init()
TeleportGuard.Init()
ClassService.Init()
FistSkinService.Init()
PassService.Init()
LobbyPortalService.Init()
ReplicatedStorage:SetAttribute("LobbyNetworkReady", true)

print("[Scrap It Lobby] Server systems initialized")
