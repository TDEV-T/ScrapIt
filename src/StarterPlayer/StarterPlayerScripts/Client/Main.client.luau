--!strict

local FirstPersonView = require(script.Parent:WaitForChild("FirstPersonView"))
local SfxPlayer = require(script.Parent:WaitForChild("SfxPlayer"))
local PunchController = require(script.Parent:WaitForChild("PunchController"))
local GrabController = require(script.Parent:WaitForChild("GrabController"))
local HUDController = require(script.Parent:WaitForChild("HUDController"))
local AtmosphereController = require(script.Parent:WaitForChild("AtmosphereController"))
local ScrapBotController = require(script.Parent:WaitForChild("ScrapBotController"))
local PowerHud = require(script.Parent:WaitForChild("PowerHud"))
local LowPowerGlitchController = require(script.Parent:WaitForChild("LowPowerGlitchController"))

SfxPlayer.Init()
FirstPersonView.Init()
PunchController.Init()
GrabController.Init()
HUDController.Init()
AtmosphereController.Init()
ScrapBotController.Init()
PowerHud.Init()
LowPowerGlitchController.Init()

print("[Scrap It] Client initialized")
