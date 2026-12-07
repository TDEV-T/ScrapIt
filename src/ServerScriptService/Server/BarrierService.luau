--!strict
-- Barrier class. Server owns field state, power drain, cooldown and every trash effect.
-- NULL FIELD [R]: sphere around the player; TrashService's collapse asks the fall guard here and
--   stops pieces at the shell (tagged "BarrierHeld", up to BARRIER_HOLD_MAX per field). A piece held
--   BARRIER_HOLD_CRUSH_TIME is crushed into scrap. Switching the field off blasts every held piece into
--   scrap; losing it (power out, death, class change) or walking away lets held trash fall instead.
-- REPULSE [F]: hold to charge (server times it), release to break trash around you into scrap; radius and
--   piece cap grow with charge. Full charge also turns every held piece into shrapnel. Touches no player.
-- Clients only ask (BarrierRequest: Field / RepulseStart / RepulseRelease); VFX read attributes
--   BarrierField, BarrierChargeStartAt, BarrierRepulseAt, BarrierRepulseCharge, BarrierRepulseReadyAt, BarrierReleaseAt.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Network = require(Shared:WaitForChild("Network"))
local ScrapLoopMath = require(Shared:WaitForChild("ScrapLoopMath"))
local UpgradeConfig = require(Shared:WaitForChild("UpgradeConfig"))

local TrashService = require(script.Parent:WaitForChild("TrashService"))

local BarrierService = {}

-- Anchor: where held trash was last re-checked. Held: piece -> os.clock() it was caught
type Field = { Center: Vector3, Anchor: Vector3, Held: { [BasePart]: number }, HeldCount: number }
local fields: { [Player]: Field } = {}
local lastToggleAt: { [Player]: number } = {}
local chargeStartedAt: { [Player]: number } = {}

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hum or hum.Health <= 0 or not root then
		return nil
	end
	return root
end

local function isBarrier(player: Player): boolean
	return UpgradeConfig.GetEquippedClass(player) == "Barrier" and UpgradeConfig.IsClassOwned(player, "Barrier")
end

local function heldList(field: Field): { BasePart }
	local list: { BasePart } = {}
	for part in field.Held do
		table.insert(list, part)
	end
	return list
end

-- blast = true: the player switched it off, every held piece bursts into scrap. Otherwise held trash falls.
local function closeField(player: Player, blast: boolean?)
	local field = fields[player]
	if not field then
		return
	end
	fields[player] = nil
	if player.Parent then
		player:SetAttribute("BarrierField", false)
	end
	if blast and field.HeldCount > 0 then
		TrashService.BreakPieces(heldList(field), Config.BARRIER_RELEASE_DAMAGE, field.Center, player)
		player:SetAttribute("BarrierReleaseAt", workspace:GetServerTimeNow())
	end
	TrashService.RecheckArea(field.Center, Config.BARRIER_FIELD_RADIUS + 4) -- anything still held drops now
end

local function toggleField(player: Player)
	local now = os.clock()
	if now - (lastToggleAt[player] or 0) < Config.BARRIER_FIELD_TOGGLE_GAP then
		return
	end
	lastToggleAt[player] = now
	if fields[player] then
		closeField(player, true)
		return
	end
	local root = rootOf(player)
	local power = (player:GetAttribute("Power") :: number?) or 0
	if not root or not isBarrier(player) or not ScrapLoopMath.BarrierCanOpenField(power, Config.BARRIER_FIELD_MIN_POWER) then
		return
	end
	fields[player] = { Center = root.Position, Anchor = root.Position, Held = {}, HeldCount = 0 }
	player:SetAttribute("BarrierField", true)
end

local function canRepulse(player: Player): boolean
	local now = workspace:GetServerTimeNow()
	local readyAt = (player:GetAttribute("BarrierRepulseReadyAt") :: number?) or 0
	local power = (player:GetAttribute("Power") :: number?) or 0
	return rootOf(player) ~= nil
		and isBarrier(player)
		and ScrapLoopMath.BarrierCanRepulse(now, readyAt, power, Config.BARRIER_REPULSE_POWER_COST)
end

local function startCharge(player: Player)
	if chargeStartedAt[player] or not canRepulse(player) then
		return
	end
	chargeStartedAt[player] = os.clock()
	player:SetAttribute("BarrierChargeStartAt", workspace:GetServerTimeNow())
end

local function releaseCharge(player: Player)
	local startedAt = chargeStartedAt[player]
	chargeStartedAt[player] = nil
	player:SetAttribute("BarrierChargeStartAt", 0)
	local root = rootOf(player)
	if not startedAt or not root or not canRepulse(player) then
		return
	end
	local charge = ScrapLoopMath.BarrierRepulseCharge(os.clock() - startedAt, Config.BARRIER_REPULSE_CHARGE_TIME)
	local radius, maxPieces = ScrapLoopMath.BarrierRepulseSpec(
		charge,
		Config.BARRIER_REPULSE_RADIUS_MIN,
		Config.BARRIER_REPULSE_RADIUS_MAX,
		Config.BARRIER_REPULSE_PIECES_MIN,
		Config.BARRIER_REPULSE_PIECES_MAX
	)
	local now = workspace:GetServerTimeNow()
	local power = (player:GetAttribute("Power") :: number?) or 0
	player:SetAttribute("Power", power - Config.BARRIER_REPULSE_POWER_COST)
	player:SetAttribute("BarrierRepulseReadyAt", now + Config.BARRIER_REPULSE_COOLDOWN)
	player:SetAttribute("BarrierRepulseCharge", charge)
	player:SetAttribute("BarrierRepulseAt", now)

	local center = root.Position
	local field = fields[player]
	if charge >= 1 and field and field.HeldCount > 0 then
		-- full charge: held trash becomes shrapnel, each blasting junk around where it hung
		local held = heldList(field)
		for i = 1, math.min(#held, Config.BARRIER_SHRAPNEL_MAX) do
			local part = held[i]
			if part.Parent then
				TrashService.DamageArea(part.Position, Config.BARRIER_SHRAPNEL_RADIUS, Config.BARRIER_REPULSE_DAMAGE, center, player, 8)
			end
		end
		TrashService.BreakPieces(held, Config.BARRIER_REPULSE_DAMAGE, center, player)
		table.clear(field.Held)
		field.HeldCount = 0
	end
	TrashService.DamageArea(center, radius, Config.BARRIER_REPULSE_DAMAGE, center, player, maxPieces)
end

-- Collapse asks this for every falling piece: highest stop among all open fields wins
local function fallGuard(part: BasePart, x: number, z: number, halfXZ: number, startBottomY: number, targetBottomY: number): number?
	local best: number? = nil
	local owner: Field? = nil
	for _, field in fields do
		if field.HeldCount >= Config.BARRIER_HOLD_MAX and not field.Held[part] then
			continue -- full field: this piece falls through
		end
		local c = field.Center
		local stopY = ScrapLoopMath.BarrierFallStopY(x, z, halfXZ, startBottomY, targetBottomY, c.X, c.Y, c.Z, Config.BARRIER_FIELD_RADIUS)
		if stopY and (best == nil or stopY > best) then
			best, owner = stopY, field
		end
	end
	if owner and not owner.Held[part] then
		owner.Held[part] = os.clock()
		owner.HeldCount += 1
	end
	return best
end

function BarrierService.Init()
	TrashService.SetFallGuard(fallGuard)

	Network.BarrierRequest.listen(function(data, player: Player)
		if player:GetAttribute("DataLoaded") ~= true then
			return
		end
		if data.action == "Field" then
			toggleField(player)
		elseif data.action == "RepulseStart" then
			startCharge(player)
		elseif data.action == "RepulseRelease" then
			releaseCharge(player)
		end
	end)

	local function setup(player: Player)
		player:SetAttribute("BarrierField", false)
		player:SetAttribute("BarrierRepulseReadyAt", 0)
		player:SetAttribute("BarrierChargeStartAt", 0)
		player.CharacterAdded:Connect(function()
			closeField(player)
			chargeStartedAt[player] = nil
			player:SetAttribute("BarrierChargeStartAt", 0)
		end)
	end
	Players.PlayerAdded:Connect(setup)
	for _, player in Players:GetPlayers() do
		setup(player)
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		closeField(player)
		lastToggleAt[player] = nil
		chargeStartedAt[player] = nil
	end)

	RunService.Heartbeat:Connect(function(dt: number)
		for player, field in fields do
			local root = rootOf(player)
			if not root or not isBarrier(player) then
				closeField(player)
				continue
			end
			local power = math.max(0, ((player:GetAttribute("Power") :: number?) or 0) - Config.BARRIER_FIELD_DRAIN * dt)
			player:SetAttribute("Power", power)
			if power <= 0 then
				closeField(player)
				continue
			end
			field.Center = root.Position
			-- forget pieces that fell or broke; crush the ones held too long
			local clockNow = os.clock()
			local crush: { BasePart } = {}
			for part, heldAt in field.Held do
				if not part.Parent or part:GetAttribute("Broken") == true or not CollectionService:HasTag(part, "BarrierHeld") then
					field.Held[part] = nil
					field.HeldCount -= 1
				elseif ScrapLoopMath.BarrierShouldCrush(heldAt, clockNow, Config.BARRIER_HOLD_CRUSH_TIME) then
					table.insert(crush, part)
					field.Held[part] = nil
					field.HeldCount -= 1
				end
			end
			if #crush > 0 then
				TrashService.BreakPieces(crush, Config.BARRIER_RELEASE_DAMAGE, field.Center, player)
			end
			if (field.Center - field.Anchor).Magnitude >= Config.BARRIER_FIELD_RECHECK_MOVE then
				-- trash held at the old spot falls (or re-catches on the new shell)
				TrashService.RecheckArea(field.Anchor, Config.BARRIER_FIELD_RADIUS + 4)
				field.Anchor = field.Center
			end
		end
	end)
end

return BarrierService
