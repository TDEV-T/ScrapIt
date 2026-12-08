--!strict

local Players = game:GetService("Players")

return function(context: { Executor: Player }, amount: number, target: Player?): string
	if amount < 1 or amount > 1000000 then
		return "Amount must be from 1 to 1,000,000."
	end

	local player = target or context.Executor
	local cash = player:GetAttribute("Cash")
	if player.Parent ~= Players or player:GetAttribute("DataLoaded") ~= true or typeof(cash) ~= "number" then
		return "The player's Cash is not loaded yet."
	end

	local balance = cash + amount
	player:SetAttribute("Cash", balance)
	return string.format("Added %d Cash to %s. Balance: %d.", amount, player.Name, balance)
end
