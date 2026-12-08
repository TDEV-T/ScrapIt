--!strict

local RunService = game:GetService("RunService")
if not RunService:IsStudio() then
	return
end

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextChatService = game:GetService("TextChatService")

local Cmdr = require(ReplicatedStorage:WaitForChild("CmdrClient"))
Cmdr:SetActivationKeys({ Enum.KeyCode.F2 })
Cmdr:SetActivationUnlocksMouse(true)

local chatCommand = TextChatService:WaitForChild("StudioCmdrChatCommand") :: TextChatCommand
chatCommand.Triggered:Connect(function(textSource)
	if textSource.UserId == Players.LocalPlayer.UserId then
		Cmdr:Show()
	end
end)
