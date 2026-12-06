--!strict
-- Simulator-tuned, Creator Store & Studio-verified SFX/BGM catalog (IsLoaded + TimeLength gated)

export type AudioCategory = "PunchHit" | "Break" | "Pickup" | "Compactor" | "BGM" | "UI" | "Movement"

export type SoundDef = {
	Id: string,
	Length: number,
	Volume: number,
	PitchMin: number,
	PitchMax: number,
	StartOffset: number,
	MinGap: number?,
	Looped: boolean?,
	IsMusic: boolean?,
	WarmDeep: boolean?,
	Category: AudioCategory?,
}

local SoundBank: { [string]: SoundDef } = {
	-- Light breezy swish on punches (kept subtle so hits/breaks/pickups stay clean)
	PunchWhoosh = {
		Id = "rbxassetid://9120729007",
		Length = 0.650,
		Volume = 0.11,
		PitchMin = 0.94,
		PitchMax = 1.04,
		StartOffset = 0.02,
		MinGap = 0.08,
		Category = "PunchHit",
	},
	PunchWhooshHeavy = {
		Id = "rbxassetid://9120728815",
		Length = 0.666,
		Volume = 0.14,
		PitchMin = 0.86,
		PitchMax = 0.94,
		StartOffset = 0.02,
		MinGap = 0.11,
		Category = "PunchHit",
	},
	-- Bright snappy punch impact for cardboard/light crates
	HitCardboard = {
		Id = "rbxassetid://109316755832781",
		Length = 0.642,
		Volume = 0.26,
		PitchMin = 1.02,
		PitchMax = 1.12,
		StartOffset = 0.01,
		MinGap = 0.045,
		Category = "PunchHit",
	},
	-- Crisp lively punch impact for metal & junk piles
	HitMetal = {
		Id = "rbxassetid://98642142686121",
		Length = 0.443,
		Volume = 0.27,
		PitchMin = 0.98,
		PitchMax = 1.08,
		StartOffset = 0.01,
		MinGap = 0.045,
		Category = "PunchHit",
	},
	-- Bright punchy impact on delivered cubes
	HitCube = {
		Id = "rbxassetid://132504023010884",
		Length = 0.620,
		Volume = 0.26,
		PitchMin = 1.00,
		PitchMax = 1.08,
		StartOffset = 0.01,
		MinGap = 0.06,
		Category = "PunchHit",
	},
	-- Light sub-thump layered softly under punch hit without muddying brightness
	HitPunchSub = {
		Id = "rbxassetid://9113437465",
		Length = 0.934,
		Volume = 0.12,
		PitchMin = 0.92,
		PitchMax = 1.00,
		StartOffset = 0.01,
		MinGap = 0.045,
		Category = "PunchHit",
	},
	-- Original crisp pop on cardboard break, tuned to a gentler volume
	BreakCardboard = {
		Id = "rbxassetid://6586979979",
		Length = 0.191,
		Volume = 0.20,
		PitchMin = 0.90,
		PitchMax = 1.00,
		StartOffset = 0.005,
		MinGap = 0.065,
		Category = "Break",
	},
	-- Original crisp scrap-box shatter on metal break, tuned to a gentler volume
	BreakMetal = {
		Id = "rbxassetid://129111641485452",
		Length = 1.639,
		Volume = 0.22,
		PitchMin = 0.88,
		PitchMax = 0.96,
		StartOffset = 0.015,
		MinGap = 0.065,
		Category = "Break",
	},
	-- Crisp satisfying item pickup pop (rises with pickup streak)
	PickupScrap = {
		Id = "rbxassetid://134602992766192",
		Length = 0.235,
		Volume = 0.54,
		PitchMin = 0.92,
		PitchMax = 0.98,
		StartOffset = 0,
		MinGap = 0.055,
		Category = "Pickup",
	},
	-- Warm gem sparkle layered softly under pickups for juicy dopamine feedback
	PickupSparkle = {
		Id = "rbxassetid://4612375233",
		Length = 0.906,
		Volume = 0.26,
		PitchMin = 0.94,
		PitchMax = 1.00,
		StartOffset = 0.005,
		MinGap = 0.055,
		Category = "Pickup",
	},
	-- Satisfying cube grab pop
	PickupCube = {
		Id = "rbxassetid://140323850218372",
		Length = 0.202,
		Volume = 0.52,
		PitchMin = 0.86,
		PitchMax = 0.94,
		StartOffset = 0.005,
		MinGap = 0.07,
		Category = "Pickup",
	},
	-- Polite soft error boop when bag is full or compactor busy
	BagFull = {
		Id = "rbxassetid://130976242036855",
		Length = 0.231,
		Volume = 0.22,
		PitchMin = 0.86,
		PitchMax = 0.92,
		StartOffset = 0.005,
		MinGap = 0.25,
		Category = "UI",
	},
	-- Light air-toss pop when throwing scrap out in open yard
	ThrowScrap = {
		Id = "rbxassetid://102822111971881",
		Length = 0.283,
		Volume = 0.22,
		PitchMin = 0.86,
		PitchMax = 0.94,
		StartOffset = 0.005,
		MinGap = 0.10,
		Category = "Pickup",
	},
	-- Same crisp pickup pop when feeding scrap into compactor hopper (rises 1..10 until full)
	CompactorFeed = {
		Id = "rbxassetid://134602992766192",
		Length = 0.235,
		Volume = 0.44,
		PitchMin = 0.92,
		PitchMax = 0.98,
		StartOffset = 0,
		MinGap = 0.05,
		Category = "Compactor",
	},
	-- Full-charge power-up chime when hopper reaches 10/10 capacity
	CompactorFull = {
		Id = "rbxassetid://3406813517",
		Length = 1.895,
		Volume = 0.32,
		PitchMin = 0.94,
		PitchMax = 0.98,
		StartOffset = 0.01,
		MinGap = 0.30,
		Category = "Compactor",
	},
	-- Continuous spatial machine hum scaling pitch/volume as hopper fills 1..9/10 (APMOfficial)
	CompactorProgressHum = {
		Id = "rbxassetid://1842359866",
		Length = 40.533,
		Volume = 0.28,
		PitchMin = 0.78,
		PitchMax = 1.24,
		StartOffset = 0,
		Looped = true,
		Category = "Compactor",
	},
	-- Continuous hydraulic pump progress loop during active compacting cycle
	CompactorCrushLoop = {
		Id = "rbxassetid://75792460827319",
		Length = 3.393,
		Volume = 0.36,
		PitchMin = 0.88,
		PitchMax = 1.32,
		StartOffset = 0,
		Looped = true,
		Category = "Compactor",
	},
	-- Warm deep hydraulic crunch thump on slam
	CompactorSlam = {
		Id = "rbxassetid://9116488438",
		Length = 2.240,
		Volume = 0.48,
		PitchMin = 0.80,
		PitchMax = 0.86,
		StartOffset = 0.015,
		MinGap = 0.35,
		WarmDeep = true,
		Category = "Compactor",
	},
	-- Cheerful microwave/oven bell ding when TrashCube is ready
	CubeEject = {
		Id = "rbxassetid://18103166788",
		Length = 1.320,
		Volume = 0.36,
		PitchMin = 0.90,
		PitchMax = 0.96,
		StartOffset = 0.01,
		MinGap = 0.25,
		Category = "Compactor",
	},
	-- Crisp tactile switch snap on 4x4 Delivery Grid lock
	GridPlace = {
		Id = "rbxassetid://9116284949",
		Length = 0.738,
		Volume = 0.34,
		PitchMin = 0.88,
		PitchMax = 0.96,
		StartOffset = 0.01,
		MinGap = 0.08,
		Category = "UI",
	},
	-- Classic warm Simulator cash register cha-ching
	CashEarned = {
		Id = "rbxassetid://18264787819",
		Length = 0.889,
		Volume = 0.36,
		PitchMin = 0.92,
		PitchMax = 0.98,
		StartOffset = 0.01,
		MinGap = 0.08,
		Category = "UI",
	},
	-- Subtle grounded dirt footstep
	FootstepDirt = {
		Id = "rbxassetid://80932364310315",
		Length = 0.496,
		Volume = 0.11,
		PitchMin = 0.86,
		PitchMax = 1.02,
		StartOffset = 0.015,
		MinGap = 0.18,
		Category = "Movement",
	},
	-- Soft landing thud
	LandDirt = {
		Id = "rbxassetid://135139856111678",
		Length = 0.561,
		Volume = 0.22,
		PitchMin = 0.86,
		PitchMax = 0.96,
		StartOffset = 0.015,
		MinGap = 0.15,
		Category = "Movement",
	},
	-- Rewarding Simulator level-up fanfare chime on upgrades
	UpgradeBuy = {
		Id = "rbxassetid://72113358333237",
		Length = 1.370,
		Volume = 0.32,
		PitchMin = 0.94,
		PitchMax = 1.00,
		StartOffset = 0.01,
		MinGap = 0.12,
		Category = "UI",
	},
	-- Soft UI modal open/close click
	UiOpen = {
		Id = "rbxassetid://15051647685",
		Length = 0.235,
		Volume = 0.18,
		PitchMin = 0.88,
		PitchMax = 0.94,
		StartOffset = 0.005,
		MinGap = 0.06,
		Category = "UI",
	},
	-- Crisp subtle UI tick
	UiClick = {
		Id = "rbxassetid://88442833509532",
		Length = 0.034,
		Volume = 0.16,
		PitchMin = 0.90,
		PitchMax = 0.98,
		StartOffset = 0,
		MinGap = 0.05,
		Category = "UI",
	},
	-- Dark moody dystopian wasteland bed track (APMOfficial)
	SimBGM = {
		Id = "rbxassetid://1838056301",
		Length = 149.180,
		Volume = 0.14,
		PitchMin = 0.96,
		PitchMax = 0.96,
		StartOffset = 0,
		MinGap = 1.0,
		Looped = true,
		IsMusic = true,
		Category = "BGM",
	},
}

return SoundBank
