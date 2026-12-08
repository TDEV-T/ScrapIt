--!strict

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GamePassConfig = require(Shared:WaitForChild("GamePassConfig"))
local Network = require(Shared:WaitForChild("Network"))
local Signal = require(ReplicatedStorage:WaitForChild("Packages"):WaitForChild("signal"))

local PassService = {}
PassService.Changed = Signal.new()

local owned: { [Player]: { [string]: boolean } } = {}

local keyById: { [number]: GamePassConfig.GamePassKey } = {}
for key, def in GamePassConfig.PASSES do
	if def.PassId ~= 0 then
		keyById[def.PassId] = key
	end
end

local function setOwned(player: Player, key: GamePassConfig.GamePassKey, value: boolean)
	local t = owned[player]
	if not t or t[key] == value then
		return
	end
	t[key] = value
	player:SetAttribute(GamePassConfig.AttrName(key), value)
	PassService.Changed:Fire(player, key, value)
end

local function ownsWithRetry(userId: number, passId: number): boolean?
	for attempt = 1, 3 do
		local ok, result = pcall(MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, userId, passId)
		if ok then
			return result == true
		end
		task.wait(attempt)
	end
	return nil
end

local function loadPasses(player: Player)
	owned[player] = {}
	for _, key in GamePassConfig.PASS_ORDER do
		local def = GamePassConfig.PASSES[key]
		if def.PassId ~= 0 then
			task.spawn(function()
				local result = ownsWithRetry(player.UserId, def.PassId)
				if result == nil then
					warn(string.format("[PassService] ownership unknown for %s, will recheck", key))
					task.delay(30, function()
						if player.Parent and owned[player] and not owned[player][key] then
							local again = ownsWithRetry(player.UserId, def.PassId)
							if again then
								setOwned(player, key, true)
							end
						end
					end)
				elseif player.Parent and owned[player] then
					setOwned(player, key, result)
				end
			end)
		end
	end
end

function PassService.Owns(player: Player, key: GamePassConfig.GamePassKey): boolean
	local t = owned[player]
	return t ~= nil and t[key] == true
end

function PassService.Prompt(player: Player, rawKey: unknown)
	if not GamePassConfig.IsValidKey(rawKey) then
		Network.LobbyNotify.sendTo({ message = "Invalid GamePass key.", isError = true }, player)
		return
	end
	local key = rawKey :: GamePassConfig.GamePassKey
	local def = GamePassConfig.PASSES[key]
	if not def then
		return
	end
	if PassService.Owns(player, key) then
		Network.LobbyNotify.sendTo({ message = "You already own " .. def.Name .. "!", isError = false }, player)
		return
	end
	if def.PassId == 0 then
		Network.LobbyNotify.sendTo({
			message = string.format("%s (%d R$) — set PassId in GamePassConfig!", def.Name, def.PriceRobux),
			isError = false,
		}, player)
		return
	end
	pcall(MarketplaceService.PromptGamePassPurchase, MarketplaceService, player, def.PassId)
end

function PassService.Init()
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player: Player, passId: number, wasPurchased: boolean)
		local key = keyById[passId]
		if key and wasPurchased and player.Parent then
			setOwned(player, key, true)
			local def = GamePassConfig.PASSES[key]
			if def then
				Network.LobbyNotify.sendTo({
					message = string.format("UNLOCKED GAMEPASS: %s!", def.Name),
					isError = false,
				}, player)
			end
		end
	end)

	Network.PromptGamePass.listen(function(rawKey, player: Player)
		PassService.Prompt(player, rawKey)
	end)

	Players.PlayerAdded:Connect(loadPasses)
	for _, p in Players:GetPlayers() do
		task.spawn(loadPasses, p)
	end
	Players.PlayerRemoving:Connect(function(player)
		owned[player] = nil
	end)
end

return PassService
