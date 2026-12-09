--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Network = require(Shared:WaitForChild("Network"))
local NetworkAudience = require(script.Parent:WaitForChild("NetworkAudience"))
local ScrapLoopMath = require(Shared:WaitForChild("ScrapLoopMath"))
local UpgradeConfig = require(Shared:WaitForChild("UpgradeConfig"))

local CompactorService = require(script.Parent:WaitForChild("CompactorService"))
local ScrapService = require(script.Parent:WaitForChild("ScrapService"))
local TrashService = require(script.Parent:WaitForChild("TrashService"))

local ClassSkillService = {}

local lastProjectileAt: { [Player]: number } = {}
local lastSkillAt: { [Player]: number } = {}

local function buildServerCastParams(character: Model): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local excludes: { Instance } = { character }
	local scrapDrops = workspace:FindFirstChild("ScrapDrops")
	if scrapDrops then
		table.insert(excludes, scrapDrops)
	end
	local trashSpawns = workspace:FindFirstChild("TrashSpawns")
	if trashSpawns then
		table.insert(excludes, trashSpawns)
	end
	local clientPool = workspace:FindFirstChild("ClientVFXPool")
	if clientPool then
		table.insert(excludes, clientPool)
	end
	params.FilterDescendantsInstances = excludes
	return params
end

local function resolveTrashPart(inst: Instance?): (BasePart?, string?)
	if not inst then
		return nil, nil
	end
	if inst:IsA("BasePart") and CollectionService:HasTag(inst, "TrashCube") then
		return inst, "Cube"
	end
	if inst:IsA("BasePart") and CollectionService:HasTag(inst, "PunchableTrash") then
		return inst, "Trash"
	end
	local model = if inst:IsA("Model") then inst else inst:FindFirstAncestorWhichIsA("Model")
	if model and CollectionService:HasTag(model, "PunchableTrash") then
		local primary = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart")
		if primary then
			return primary, "Trash"
		end
	end
	return nil, nil
end

local function sanitizeOriginAndDir(player: Player, rawOrigin: unknown, rawDir: unknown): (Model?, BasePart?, Vector3?, Vector3?)
	if typeof(rawOrigin) ~= "Vector3" or typeof(rawDir) ~= "Vector3"
		or not (rawOrigin.Magnitude < math.huge and rawDir.Magnitude < math.huge)
	then
		return nil, nil, nil, nil
	end
	local char = player.Character
	local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
	local root = if char then char:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
	if not char or not hum or hum.Health <= 0 or not root then
		return nil, nil, nil, nil
	end
	local dir = rawDir :: Vector3
	if dir.Magnitude < 0.01 then
		return nil, nil, nil, nil
	end
	dir = dir.Unit
	local origin = rawOrigin :: Vector3
	if (origin - root.Position).Magnitude > 16 then
		origin = root.Position + Vector3.new(0, 1.5, 0)
	end
	return char, root, origin, dir
end

function ClassSkillService.Init()

	Players.PlayerAdded:Connect(function(player)
		player:SetAttribute("ClassSkillReadyAt", 0)
	end)
	for _, plr in Players:GetPlayers() do
		plr:SetAttribute("ClassSkillReadyAt", 0)
	end

	Players.PlayerRemoving:Connect(function(player)
		lastProjectileAt[player] = nil
		lastSkillAt[player] = nil
	end)

	Network.ShootClassProjectile.listen(function(data, player: Player)
		if player:GetAttribute("DataLoaded") ~= true then
			return
		end
		local rawOrigin = data.origin
		local rawDir = data.direction
		local stats = UpgradeConfig.GetPlayerStats(player)
		if stats.PrimaryMode ~= "Projectile" then
			return
		end

		local now = os.clock()
		if lastProjectileAt[player] and now - lastProjectileAt[player] < stats.PunchCooldown * 0.72 then
			return
		end
		lastProjectileAt[player] = now

		local char, root, origin, dir = sanitizeOriginAndDir(player, rawOrigin, rawDir)
		if not char or not root or not origin or not dir then
			return
		end

		local range = math.max(18, stats.ProjectileRange)
		local params = buildServerCastParams(char)
		local result = workspace:Raycast(origin, dir * range, params)
		if not result or not resolveTrashPart(result.Instance) then
			result = workspace:Spherecast(origin, 1.35, dir * range, params)
		end

		local hitPos = origin + dir * range
		local didHit = false
		if result then
			hitPos = result.Position
			local hitPart, kind = resolveTrashPart(result.Instance)
			if hitPart and kind == "Cube" then
				didHit = true
				local pushDir = Vector3.new(dir.X, 0, dir.Z)
				pushDir = if pushDir.Magnitude > 0.01 then pushDir.Unit else root.CFrame.LookVector
				pcall(function()
					hitPart:SetNetworkOwner(nil)
				end)
				hitPart.AssemblyLinearVelocity = pushDir * Config.CUBE_PUNCH_IMPULSE + Vector3.new(0, 14, 0)
				Network.TrashDamaged.sendToList({
					target = hitPart,
					hp = 1,
					maxHp = 1,
					position = hitPos,
					trashType = "TrashCube",
					direction = pushDir,
				}, NetworkAudience.GetPlayers())
			elseif hitPart and kind == "Trash" then
				didHit = true
				TrashService.HitTrashPiece(
					player,
					hitPart,
					hitPos,
					root.Position,
					stats.PunchDamage,
					math.max(1, stats.PunchCleaveCount),
					math.max(6.5, stats.PunchCleaveRadius),
					stats.ChainEveryNHits
				)
			end
		end

		local muzzleOrigin = origin + dir * 2.2 + Vector3.new(0, -0.25, 0)
		Network.ClassProjectileFired.sendToList({
			caster = player,
			origin = muzzleOrigin,
			position = hitPos,
			didHit = didHit,
		}, NetworkAudience.GetPlayers())
	end)

	Network.UseClassSkill.listen(function(data, player: Player)
		if player:GetAttribute("DataLoaded") ~= true then
			return
		end
		local rawOrigin = data.origin
		local rawDir = data.direction
		local stats = UpgradeConfig.GetPlayerStats(player)
		if stats.EquippedClass == "Void" or stats.EquippedClass == "Barrier" then -- these use their own keys
			return
		end
		local spec = ScrapLoopMath.GetClassSkillSpec(stats.EquippedClass, stats.ClassSkillLevel, stats.PunchDamage)

		local now = os.clock()
		if lastSkillAt[player] and now - lastSkillAt[player] < spec.Cooldown * 0.92 then
			return
		end

		local char, root, origin, dir = sanitizeOriginAndDir(player, rawOrigin, rawDir)
		if not char or not root or not origin or not dir then
			return
		end

		lastSkillAt[player] = now
		player:SetAttribute("ClassSkillReadyAt", workspace:GetServerTimeNow() + spec.Cooldown)

		if spec.ClassId == "Fighter" then
			local previewEnd = origin + dir * spec.Range
			Network.ClassSkillCast.sendToList({
				caster = player,
				classId = "Fighter",
				level = spec.SkillLevel,
				origin = origin,
				direction = dir,
				targetPosition = previewEnd,
				duration = spec.Duration,
			}, NetworkAudience.GetPlayers())

			task.spawn(function()
				local tickInterval = spec.Duration / math.max(1, spec.TickCount)
				for i = 1, spec.TickCount do
					task.wait(tickInterval * 0.85)
					if not player.Parent or not char.Parent or not root.Parent then
						return
					end
					local liveLook = Vector3.new(root.CFrame.LookVector.X, dir.Y, root.CFrame.LookVector.Z)
					local liveDir = if liveLook.Magnitude > 0.01 then liveLook.Unit else dir
					local boxCenter = root.Position + liveDir * (spec.Range * 0.52) + Vector3.new(0, 1.0, 0)
					local boxCF = CFrame.lookAt(boxCenter, boxCenter + liveDir)
					local boxSize = Vector3.new(spec.Radius * 1.15, spec.Radius * 1.15, spec.Range)
					TrashService.DamageBox(boxCF, boxSize, spec.DamagePerTick, root.Position, player, 14)

					if i == spec.TickCount then
						local finisherPos = root.Position + liveDir * (spec.Range * 0.62) + Vector3.new(0, 0.8, 0)
						TrashService.DamageArea(finisherPos, spec.Radius * 1.25, spec.FinisherDamage, root.Position, player, 22)
					end
				end
			end)
		elseif spec.ClassId == "Blackhole" then
			local matchState = ReplicatedStorage:GetAttribute("MatchState")
			local round = ReplicatedStorage:GetAttribute("CurrentRound")
			local params = buildServerCastParams(char)
			local hit = workspace:Raycast(origin, dir * spec.Range, params)
			local targetPos = if hit then hit.Position + Vector3.new(0, 3.2, 0) else origin + dir * (spec.Range * 0.65)
			Network.ClassSkillCast.sendToList({
				caster = player,
				classId = "Blackhole",
				level = spec.SkillLevel,
				origin = origin,
				direction = dir,
				targetPosition = targetPos,
				duration = spec.Duration,
			}, NetworkAudience.GetPlayers())

			task.spawn(function()
				local pullElapsed = 0
				local nextDmgTick = 0.18
				local dmgStep = (spec.Duration - 0.25) / math.max(1, spec.TickCount)
				local ticksDone = 0
				while pullElapsed < spec.Duration do
					local dt = task.wait(0.12)
					pullElapsed += dt
					if not player.Parent then
						return
					end
					ScrapService.PullScrapToward(targetPos, spec.PullRadius, 40)
					if pullElapsed >= nextDmgTick and ticksDone < spec.TickCount then
						ticksDone += 1
						nextDmgTick += dmgStep
						TrashService.DamageArea(targetPos, spec.Radius, spec.DamagePerTick, targetPos, player, 18)
					end
				end
				if player.Parent then
					TrashService.DamageArea(targetPos, spec.Radius * 1.2, spec.FinisherDamage, targetPos, player, 24)
					if
						spec.CompactsScrap
						and matchState == ReplicatedStorage:GetAttribute("MatchState")
						and round == ReplicatedStorage:GetAttribute("CurrentRound")
					then
						local towardCaster = Vector3.new(-dir.X, 0, -dir.Z)
						local launchDir = if towardCaster.Magnitude > 0.01 then towardCaster.Unit else Vector3.zAxis
						CompactorService.TryEjectScrapStack(
							player,
							CFrame.lookAlong(targetPos, launchDir),
							spec.PullRadius
						)
					end
					ScrapService.PullScrapToward(targetPos, spec.PullRadius, 36)
				end
			end)
		elseif spec.ClassId == "Gojo" then
			local endPos = origin + dir * spec.Range
			Network.ClassSkillCast.sendToList({
				caster = player,
				classId = "Gojo",
				level = spec.SkillLevel,
				origin = origin,
				direction = dir,
				targetPosition = endPos,
				duration = spec.Duration,
			}, NetworkAudience.GetPlayers())

			task.spawn(function()
				local travelTime = spec.Duration - Config.HOLLOW_PURPLE_CHARGE
				local startOffset = Config.HOLLOW_PURPLE_START_OFFSET
				local nextDelay = Config.HOLLOW_PURPLE_CHARGE
				local prevDistance = startOffset
				for i = 1, spec.TickCount do
					local distance = spec.Range * i / spec.TickCount
					nextDelay += travelTime * (distance - prevDistance) / (spec.Range - startOffset)
					task.wait(nextDelay)
					if not player.Parent or not char.Parent then
						return
					end
					local pos = origin + dir * distance
					local dmg = if i == spec.TickCount then spec.FinisherDamage else spec.DamagePerTick
					local rad = if i == spec.TickCount then spec.Radius * 1.25 else spec.Radius
					TrashService.DamageArea(pos, rad, dmg, origin, player, 22)
					prevDistance = distance
					nextDelay = 0
				end
			end)
		end
	end)
end

return ClassSkillService
