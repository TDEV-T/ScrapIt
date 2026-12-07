--!strict

local SaveData = require("../src/ServerScriptService/PlayerProfiles/SaveData")

local legacy = {
	Cash = 420,
	EquippedClass = "Void",
	OwnedClasses = { Fighter = true, Void = true },
	ClassSkillLevels = { Fighter = 2, Void = 4 },
	Upgrades = { Power = 5 },
	DiscoveredDrops = { Copper = true },
}
local record: SaveData.Record = { LegacyImported = false, Player = {} }
assert(SaveData.ImportLegacy(record, legacy))
assert(record.Player.Cash == 420 and record.Player.ClassSkills.Void == 4)

SaveData.Merge(record.Player, {
	LobbyScrap = 73,
	ClassSkills = { Fighter = 3 },
	OwnedClasses = { Fighter = true, Gojo = true },
	EquippedFistSkin = "VoltDriver",
	OwnedFistSkins = { CrimsonClassic = true, VoltDriver = true, ScrapIron = true },
})
assert(record.Player.EquippedClass == "Void" and record.Player.OwnedClasses.Void)
assert(record.Player.ClassSkills.Fighter == 3 and record.Player.ClassSkills.Void == 4)
assert(record.Player.Upgrades.Power == 5 and record.Player.DiscoveredDrops.Copper)
assert(record.Player.EquippedFistSkin == "VoltDriver" and record.Player.OwnedFistSkins.ScrapIron)
SaveData.Merge(record.Player, {
	EquippedFistSkin = "CrimsonClassic",
	OwnedFistSkins = { CrimsonClassic = true, VoltDriver = true, ScrapIron = false },
})
assert(record.Player.EquippedFistSkin == "CrimsonClassic" and record.Player.OwnedFistSkins.ScrapIron == false)
assert(legacy.OwnedClasses.Gojo == nil and legacy.ClassSkillLevels.Fighter == 2)
assert(SaveData.ImportLegacy(record, { Cash = 0, LobbyScrap = 0 }))
assert(record.Player.Cash == 420 and record.Player.LobbyScrap == 73)
print("[PASS] Import is idempotent and Lobby changes preserve In-game fields")

local fresh: SaveData.Record = { LegacyImported = false, Player = {} }
assert(not SaveData.ImportLegacy(fresh, 123) and not fresh.LegacyImported)
assert(SaveData.ImportLegacy(fresh, nil) and fresh.LegacyImported and next(fresh.Player) == nil)
print("[PASS] Malformed legacy data stays retryable and a missing legacy save initializes a new profile")
