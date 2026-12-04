--!strict

local FirstPersonView = require(script.Parent:WaitForChild("FirstPersonView"))
local SfxPlayer = require(script.Parent:WaitForChild("SfxPlayer"))
local PunchController = require(script.Parent:WaitForChild("PunchController"))
local GrabController = require(script.Parent:WaitForChild("GrabController"))
local HUDController = require(script.Parent:WaitForChild("HUDController"))
local AtmosphereController = require(script.Parent:WaitForChild("AtmosphereController"))

SfxPlayer.Init()
FirstPersonView.Init()
PunchController.Init()
GrabController.Init()
HUDController.Init()
AtmosphereController.Init()

print("[Scrap It] Client initialized")
