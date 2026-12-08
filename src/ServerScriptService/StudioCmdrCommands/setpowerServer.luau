--!strict

local Players = game:GetService("Players")

return function(context: { Executor: Player }, percent: number, target: Player?): string
	if percent < 0 or percent > 100 then
		return "Battery percentage must be from 0 to 100."
	end

	local player = target or context.Executor
	local maxPower = player:GetAttribute("MaxPower")
	if player.Parent ~= Players or typeof(maxPower) ~= "number" then
		return "The player's battery is not ready yet."
	end

	player:SetAttribute("Power", maxPower * percent / 100)
	return string.format("Set %s's battery to %d%%.", player.Name, percent)
end
