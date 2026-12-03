--!strict

local FirstPersonView = require(script.Parent:WaitForChild("FirstPersonView"))
local PunchController = require(script.Parent:WaitForChild("PunchController"))
local GrabController = require(script.Parent:WaitForChild("GrabController"))
local HUDController = require(script.Parent:WaitForChild("HUDController"))

FirstPersonView.Init()
PunchController.Init()
GrabController.Init()
HUDController.Init()

print("[Scrap It] Client initialized")
