--!strict

local ServerStorage = game:GetService("ServerStorage")

return function(context: { Executor: Player }, target: Player?): string
	local player = target or context.Executor
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return "The target has no character to drop junk on."
	end

	local dropJunk = ServerStorage:FindFirstChild("DevDropJunk")
	if not dropJunk or not dropJunk:IsA("BindableFunction") then
		return "Junk rain is not ready yet."
	end

	dropJunk:Invoke(root.Position)
	return string.format("Scheduled a junk drop above %s.", player.Name)
end
