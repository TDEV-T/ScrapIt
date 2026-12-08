--!strict

local RunService = game:GetService("RunService")
if not RunService:IsStudio() then
	return
end

local ServerScriptService = game:GetService("ServerScriptService")
local TextChatService = game:GetService("TextChatService")
local Cmdr = require(ServerScriptService:WaitForChild("ServerPackages"):WaitForChild("Cmdr"))

Cmdr.Registry:RegisterHook("BeforeRun", function()
	if not RunService:IsStudio() then
		return "Cmdr is only available in Studio."
	end
	return nil
end)

Cmdr.Registry:RegisterDefaultCommands(function(command)
	return command.Name == "help" or command.Name == "position"
end)

local commands = ServerScriptService:FindFirstChild("StudioCmdrCommands")
if commands then
	Cmdr.Registry:RegisterCommandsIn(commands)
end

local chatCommand = Instance.new("TextChatCommand")
chatCommand.Name = "StudioCmdrChatCommand"
chatCommand.PrimaryAlias = "/cmdr"
chatCommand.Parent = TextChatService
