--!strict
-- Class ability [F], dispatched by equipped class. Server owns start, duration, cooldown and power.
-- Fighter SCRAP BARRAGE: 3s rapid punches (TrashService trusts "AbilityActive" for barrage hits).
-- Void SCRAP SINGULARITY: black hole at the aim point swallows junk, then bursts into one scrap pile.
-- Clients only ask (AbilityRequest); HUD reads AbilityActive / AbilityEndsAt / AbilityReadyAt /
-- AbilityDuration / AbilityCooldown.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Network = require(Shared:WaitForChild("Network"))
local NetworkAudience = require(script.Parent:WaitForChild("NetworkAudience"))
local ScrapLoopMath = require(Shared:WaitForChild("ScrapLoopMath"))
local UpgradeConfig = require(Shared:WaitForChild("UpgradeConfig"))

local AbilityService = {}

local startedAt: { [Player]: number } = {}
local cooldownUntil: { [Player]: number } = {}

local function humanoidOf(player: Player): Humanoid?
	local character = player.Character
	return character and character:FindFirstChildOfClass("Humanoid")
end

local TrashService -- lazy: avoids a require cycle at load
local IS_STUDIO = RunService:IsStudio()

local function cooldownFor(classId: string): number
	local dev = if IS_STUDIO then Config.DEV_ABILITY_COOLDOWN else nil
	if typeof(dev) == "number" then
		return dev
	end
	return if classId == "Void" then Config.VOID_COOLDOWN else Config.BARRAGE_COOLDOWN
end

local function beginCooldown(player: Player, classId: string)
	local cd = cooldownFor(classId)
	cooldownUntil[player] = workspace:GetServerTimeNow() + cd
	player:SetAttribute("AbilityCooldown", cd)
	player:SetAttribute("AbilityReadyAt", cooldownUntil[player])
	player:SetAttribute("AbilityActive", false)
end

local function stopBarrage(player: Player, finished: boolean?)
	if not startedAt[player] then
		return
	end
	if finished then
		-- closing heavy punch: area hit in front of the player, only when the barrage ran its full time
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			TrashService = TrashService or require(script.Parent:WaitForChild("TrashService"))
			local stats = UpgradeConfig.GetPlayerStats(player)
			local center = root.Position + root.CFrame.LookVector * (Config.PUNCH_RANGE * 0.6)
			TrashService.DamageArea(
				center,
				Config.BARRAGE_FINISHER_RADIUS,
				ScrapLoopMath.BarrageFinisherDamage(stats.PunchDamage, Config.BARRAGE_FINISHER_MULT),
				root.Position,
				player
			)
		end
	end
	startedAt[player] = nil
	beginCooldown(player, "Fighter")
	local hum = humanoidOf(player)
	if hum then
		hum.WalkSpeed = UpgradeConfig.GetPlayerStats(player).WalkSpeed
	end
end

local function startBarrage(player: Player)
	local now = workspace:GetServerTimeNow()
	local power = (player:GetAttribute("Power") :: number?) or 0
	local hum = humanoidOf(player)
	if not hum or hum.Health <= 0 then
		return
	end
	if not ScrapLoopMath.CanStartBarrage(
		UpgradeConfig.GetPlayerStats(player).BarrageUnlocked,
		startedAt[player] ~= nil,
		now,
		cooldownUntil[player] or 0,
		power
	) then
		return
	end
	startedAt[player] = now
	player:SetAttribute("AbilityDuration", Config.BARRAGE_MAX_DURATION)
	player:SetAttribute("AbilityEndsAt", now + Config.BARRAGE_MAX_DURATION)
	player:SetAttribute("AbilityActive", true)
	hum.WalkSpeed = UpgradeConfig.GetPlayerStats(player).WalkSpeed * Config.BARRAGE_WALK_MULT
end

-- ===== Void: SCRAP SINGULARITY =====
local holesFolder: Folder? = nil
local voidBusy: { [Player]: boolean } = {}

local function runVoidHole(player: Player, center: Vector3, startAt: number)
	TrashService = TrashService or require(script.Parent:WaitForChild("TrashService"))
	local hole = Instance.new("Part") -- invisible marker; every client renders the hole from its attributes
	hole.Name = "VoidHole"
	hole.Anchored = true
	hole.CanCollide = false
	hole.CanQuery = false
	hole.CanTouch = false
	hole.Transparency = 1
	hole.Size = Vector3.new(1, 1, 1)
	hole.Position = center
	local landAt = startAt + Config.VOID_FX_THROW_TIME
	local endsAt = startAt + Config.VOID_DURATION
	hole:SetAttribute("OwnerId", player.UserId)
	hole:SetAttribute("StartAt", startAt)
	hole:SetAttribute("LandAt", landAt)
	hole:SetAttribute("EndsAt", endsAt)
	hole:SetAttribute("Count", 0)
	hole.Parent = holesFolder

	local taken: { any } = {}
	task.wait(Config.VOID_FX_THROW_TIME)
	while workspace:GetServerTimeNow() < endsAt - 0.3 do
		local fresh = TrashService.VoidCapture(center, Config.VOID_PULL_RADIUS, #taken, Config.VOID_MAX_PIECES)
		for _, rec in fresh do
			table.insert(taken, rec)
			local part = rec.Part :: BasePart
			local remain = math.max(0.3, endsAt - 0.3 - workspace:GetServerTimeNow())
			task.spawn(function()
				-- spiral in: 3 legs, each 120 degrees round and closer, spinning + shrinking (anchored, no physics)
				local rel = part.Position - center
				local r0 = Vector3.new(rel.X, 0, rel.Z).Magnitude
				local ang0 = math.atan2(rel.Z, rel.X)
				local y0 = rel.Y
				local size0 = part.Size
				for leg = 1, 3 do
					local k = leg / 3
					local ang = ang0 + k * math.rad(240)
					local r = r0 * (1 - k)
					local pos = center + Vector3.new(math.cos(ang) * r, y0 * (1 - k) + math.sin(k * math.pi) * 3, math.sin(ang) * r)
					local tw = TweenService:Create(part, TweenInfo.new(remain / 3, if leg == 3 then Enum.EasingStyle.Quad else Enum.EasingStyle.Linear, Enum.EasingDirection.In), {
						CFrame = CFrame.new(pos) * CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6),
						Size = size0 * (1 - 0.75 * k),
					})
					tw:Play()
					tw.Completed:Wait()
					if not part.Parent then
						return
					end
				end
			end)
		end
		hole:SetAttribute("Count", #taken)
		task.wait(Config.VOID_PULL_INTERVAL)
	end
	task.wait(math.max(0, endsAt - workspace:GetServerTimeNow()))

	-- collapse: everything swallowed breaks at the core (one scrap pile), blast hits what is left nearby
	TrashService.VoidRelease(taken, center, player)
	TrashService.DamageArea(center, Config.VOID_BLAST_RADIUS, UpgradeConfig.GetPlayerStats(player).PunchDamage * 2, center, player)
	hole:SetAttribute("Collapsed", true)
	if player.Parent then
		beginCooldown(player, "Void")
	end
	voidBusy[player] = nil
	task.delay(1.5, function()
		hole:Destroy()
	end)
end

local function startVoid(player: Player, lookDir: unknown)
	local now = workspace:GetServerTimeNow()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = humanoidOf(player)
	local power = (player:GetAttribute("Power") :: number?) or 0
	if not root or not hum or hum.Health <= 0 or voidBusy[player] then
		return
	end
	if not UpgradeConfig.IsClassOwned(player, "Void") or now < (cooldownUntil[player] or 0) or power < Config.VOID_POWER_COST then
		return
	end
	-- trust only the direction from the client; origin, range and landing spot are decided here
	local dir = if typeof(lookDir) == "Vector3" and lookDir.Magnitude > 0.01 and lookDir.Magnitude < math.huge
		then lookDir.Unit
		else root.CFrame.LookVector
	local origin = root.Position + Vector3.new(0, 1.5, 0)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character :: Model, holesFolder :: Folder }
	local hit = workspace:Raycast(origin, dir * Config.VOID_RANGE, params)
	local point = origin + dir * ScrapLoopMath.VoidThrowDistance(if hit then hit.Distance else nil, Config.VOID_RANGE)
	local ground = workspace:Raycast(point + Vector3.new(0, 4, 0), Vector3.new(0, -80, 0), params)
	local center = (if ground then ground.Position else point) + Vector3.new(0, 9, 0) -- floats above the pile

	voidBusy[player] = true
	player:SetAttribute("Power", power - Config.VOID_POWER_COST)
	player:SetAttribute("AbilityDuration", Config.VOID_DURATION)
	player:SetAttribute("AbilityEndsAt", now + Config.VOID_DURATION)
	player:SetAttribute("AbilityActive", true)
	task.spawn(runVoidHole, player, center, now)
end

function AbilityService.Init()
	local folder = Instance.new("Folder")
	folder.Name = "VoidHoles"
	folder.Parent = workspace
	holesFolder = folder

	-- Player vs player punch: no damage, the target's own client applies a small knockback
	local lastPvp: { [Player]: number } = {}
	Network.PunchPlayer.listen(function(target: unknown, player: Player)
		if player:GetAttribute("DataLoaded") ~= true then
			return
		end
		if typeof(target) ~= "Instance" or not target:IsA("Player") or target == player or not NetworkAudience.IsReady(target) then
			return
		end
		local now = os.clock()
		if now - (lastPvp[player] or 0) < Config.PVP_PUNCH_COOLDOWN then
			return
		end
		local a = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local b = target.Character and target.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not a or not b or (a.Position - b.Position).Magnitude > Config.PUNCH_RANGE + 4 then
			return
		end
		lastPvp[player] = now
		local flat = Vector3.new(b.Position.X - a.Position.X, 0, b.Position.Z - a.Position.Z)
		local dir = if flat.Magnitude > 0.01 then flat.Unit else a.CFrame.LookVector
		Network.Knockback.sendTo({
			velocity = dir * Config.PVP_KNOCKBACK + Vector3.new(0, Config.PVP_KNOCKBACK_UP, 0),
			attacker = player,
		}, target)
	end)
	Players.PlayerRemoving:Connect(function(p: Player)
		lastPvp[p] = nil
	end)

	Network.AbilityRequest.listen(function(data, player: Player)
		if player:GetAttribute("DataLoaded") ~= true then
			return
		end
		local wantOn = data.active
		local lookDir = data.direction
		local classId = UpgradeConfig.GetEquippedClass(player)
		if classId == "Void" then
			if wantOn == true then
				startVoid(player, lookDir) -- a thrown hole can't be cancelled
			end
		elseif wantOn == true then
			startBarrage(player)
		elseif wantOn == false then
			stopBarrage(player)
		end
	end)

	Players.PlayerAdded:Connect(function(player: Player)
		player:SetAttribute("AbilityActive", false)
		player:SetAttribute("AbilityReadyAt", 0)
		player.CharacterAdded:Connect(function()
			stopBarrage(player) -- died mid-barrage: end it (cooldown still applies)
		end)
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		startedAt[player] = nil
		cooldownUntil[player] = nil
		voidBusy[player] = nil
	end)

	RunService.Heartbeat:Connect(function(dt: number)
		local now = workspace:GetServerTimeNow()
		for player, t0 in startedAt do
			local power = math.max(0, ((player:GetAttribute("Power") :: number?) or 0) - Config.BARRAGE_POWER_DRAIN * dt)
			player:SetAttribute("Power", power)
			local hum = humanoidOf(player)
			if not hum or hum.Health <= 0 then
				stopBarrage(player)
			elseif ScrapLoopMath.BarrageShouldStop(now, t0, Config.BARRAGE_MAX_DURATION, power) then
				stopBarrage(player, now - t0 >= Config.BARRAGE_MAX_DURATION) -- full run earns the finisher
			end
		end
	end)
end

return AbilityService
