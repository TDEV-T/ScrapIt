--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Network = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Network"))

local FirstPersonView = require(script.Parent:WaitForChild("FirstPersonView"))
local SfxPlayer = require(script.Parent:WaitForChild("SfxPlayer"))
local PunchController = require(script.Parent:WaitForChild("PunchController"))
local GrabController = require(script.Parent:WaitForChild("GrabController"))
local HUDController = require(script.Parent:WaitForChild("HUDController"))
local AtmosphereController = require(script.Parent:WaitForChild("AtmosphereController"))
local ScrapBotController = require(script.Parent:WaitForChild("ScrapBotController"))
local PowerHud = require(script.Parent:WaitForChild("PowerHud"))
local LowPowerGlitchController = require(script.Parent:WaitForChild("LowPowerGlitchController"))
local ShiftHudController = require(script.Parent:WaitForChild("ShiftHudController"))
local MutationVfxController = require(script.Parent:WaitForChild("MutationVfxController"))
local ClassVfxController = require(script.Parent:WaitForChild("ClassVfxController"))
local VoidController = require(script.Parent:WaitForChild("VoidController"))
local BarrierController = require(script.Parent:WaitForChild("BarrierController"))

SfxPlayer.Init()
FirstPersonView.Init()
PunchController.Init()
GrabController.Init()
HUDController.Init()
AtmosphereController.Init()
ScrapBotController.Init()
PowerHud.Init()
LowPowerGlitchController.Init()
ShiftHudController.Init()
MutationVfxController.Init()
ClassVfxController.Init()
VoidController.Init()
BarrierController.Init()

while ReplicatedStorage:GetAttribute("IngameNetworkReady") ~= true do
	ReplicatedStorage:GetAttributeChangedSignal("IngameNetworkReady"):Wait()
end
local player = Players.LocalPlayer
while player:GetAttribute("DataLoaded") ~= true do
	player:GetAttributeChangedSignal("DataLoaded"):Wait()
end
Network.ClientReady.send(nil)

print("[Scrap It] Client initialized")
