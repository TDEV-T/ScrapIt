--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ByteNet = require(ReplicatedStorage:WaitForChild("Packages"):WaitForChild("bytenet-max"))

local function packet(fields)
	return ByteNet.definePacket({ value = ByteNet.struct(fields) })
end

return ByteNet.defineNamespace("ScrapItIngame", function()
	local aim = { origin = ByteNet.vec3, direction = ByteNet.vec3 }
	local purchase = { id = ByteNet.string }
	local updated = { id = ByteNet.string, action = ByteNet.string }
	local level = { id = ByteNet.string, level = ByteNet.uint32 }
	local none = ByteNet.definePacket({ value = ByteNet.nothing })

	return {
		packets = {
			ClientReady = none,
			PunchHit = packet({ target = ByteNet.inst, position = ByteNet.vec3, barrage = ByteNet.bool }),
			PunchPlayer = ByteNet.definePacket({ value = ByteNet.inst }),
			PickupScrap = ByteNet.definePacket({ value = ByteNet.string }),
			ThrowScrap = packet({ position = ByteNet.vec3, assistHopper = ByteNet.bool }),
			PickupCube = ByteNet.definePacket({ value = ByteNet.inst }),
			PlaceCubeOnGrid = none,
			BuyUpgrade = packet(purchase),
			RequestReturnToLobby = none,
			BuyFist = packet(purchase),
			SelectFistSkin = packet(purchase),
			PromptGamePass = packet(purchase),
			SelectClass = packet(purchase),
			UpgradeClassSkill = packet(purchase),
			UseClassSkill = packet(aim),
			ShootClassProjectile = packet(aim),
			AbilityRequest = packet({ active = ByteNet.bool, direction = ByteNet.optional(ByteNet.vec3) }),
			BarrierRequest = packet({ action = ByteNet.string }), -- "Field" toggles NULL FIELD, "Repulse" blasts

			TrashDamaged = packet({
				target = ByteNet.inst,
				hp = ByteNet.float64,
				maxHp = ByteNet.float64,
				position = ByteNet.vec3,
				trashType = ByteNet.optional(ByteNet.string),
				direction = ByteNet.vec3,
			}),
			TrashBatchDamaged = packet({
				center = ByteNet.vec3,
				brokenParts = ByteNet.array(ByteNet.inst),
				damagedParts = ByteNet.array(ByteNet.inst),
				samplePositions = ByteNet.array(ByteNet.vec3),
				brokenCount = ByteNet.uint32,
				hitCount = ByteNet.uint32,
			}),
			CompactorUpdated = packet({ stored = ByteNet.uint32, capacity = ByteNet.uint32, state = ByteNet.string }),
			GridUpdated = packet({ placed = ByteNet.uint32, layer = ByteNet.uint32 }),
			CubeSold = packet({ position = ByteNet.vec3, amount = ByteNet.float64, label = ByteNet.string }),
			UpgradePurchased = packet(level),
			MatchUpdated = packet({
				kind = ByteNet.string,
				data = ByteNet.struct({
					Round = ByteNet.uint32,
					QuotaCubes = ByteNet.uint32,
					TotalPieces = ByteNet.optional(ByteNet.uint32),
					Duration = ByteNet.optional(ByteNet.float64),
					ClearBonus = ByteNet.optional(ByteNet.float64),
					ValueMult = ByteNet.optional(ByteNet.float64),
					Cleared = ByteNet.optional(ByteNet.bool),
					QuotaMet = ByteNet.optional(ByteNet.bool),
					RoundCubes = ByteNet.optional(ByteNet.uint32),
					ClearedRatio = ByteNet.optional(ByteNet.float64),
					Remaining = ByteNet.optional(ByteNet.uint32),
					Total = ByteNet.optional(ByteNet.uint32),
					TimeRemaining = ByteNet.optional(ByteNet.uint32),
					StackedCubes = ByteNet.optional(ByteNet.uint32),
					StackedLayers = ByteNet.optional(ByteNet.uint32),
					Bonuses = ByteNet.optional(ByteNet.map(ByteNet.string, ByteNet.float64)),
					LobbyScrapGain = ByteNet.optional(ByteNet.float64),
					MvpName = ByteNet.optional(ByteNet.string),
					MvpBreaks = ByteNet.optional(ByteNet.uint32),
					ReturnAt = ByteNet.optional(ByteNet.float64),
					Players = ByteNet.optional(ByteNet.array(ByteNet.struct({
						UserId = ByteNet.float64,
						DisplayName = ByteNet.string,
						Breaks = ByteNet.uint32,
						Cubes = ByteNet.uint32,
						BonusCash = ByteNet.float64,
						IsMvp = ByteNet.bool,
					}))),
				}),
			}),
			FistUpdated = packet(updated),
			FistSkinUpdated = packet(updated),
			ClassUpdated = packet(updated),
			ClassSkillUpdated = packet(level),
			ClassSkillCast = packet({
				caster = ByteNet.inst,
				classId = ByteNet.string,
				level = ByteNet.uint32,
				origin = ByteNet.vec3,
				direction = ByteNet.vec3,
				targetPosition = ByteNet.vec3,
				duration = ByteNet.float64,
			}),
			ClassProjectileFired = packet({
				caster = ByteNet.inst,
				origin = ByteNet.vec3,
				position = ByteNet.vec3,
				didHit = ByteNet.bool,
			}),
			SpecialScrapPicked = packet({
				kind = ByteNet.string,
				position = ByteNet.vec3,
				cash = ByteNet.float64,
				battery = ByteNet.float64,
			}),
			QuestUpdated = packet({
				quests = ByteNet.array(ByteNet.struct({
					Id = ByteNet.string,
					Kind = ByteNet.string,
					Title = ByteNet.string,
					Target = ByteNet.uint32,
					Progress = ByteNet.uint32,
					RewardCash = ByteNet.float64,
					Completed = ByteNet.bool,
				})),
				completedTitle = ByteNet.optional(ByteNet.string),
				completedCash = ByteNet.optional(ByteNet.float64),
			}),
			OverdriveUpdated = packet({ combo = ByteNet.uint32, untilTime = ByteNet.float64 }),
			Knockback = packet({ velocity = ByteNet.vec3, attacker = ByteNet.inst }),
		},
	}
end).packets
