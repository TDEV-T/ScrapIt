--!strict
-- Verified Creator Store SFX asset IDs & measured durations (Studio IsLoaded + TimeLength gate)

export type SoundDef = {
	Id: string,
	Length: number,
	Volume: number,
	PitchMin: number,
	PitchMax: number,
	StartOffset: number,
}

local SoundBank: { [string]: SoundDef } = {
	-- Whoosh Heavy Punches 3 (ProSoundEffects)
	PunchWhoosh = {
		Id = "rbxassetid://9120729007",
		Length = 0.650,
		Volume = 0.36,
		PitchMin = 0.98,
		PitchMax = 1.12,
		StartOffset = 0.02,
	},
	-- Whoosh Heavy Punches 1 (ProSoundEffects)
	PunchWhooshHeavy = {
		Id = "rbxassetid://9120728815",
		Length = 0.666,
		Volume = 0.48,
		PitchMin = 0.88,
		PitchMax = 0.96,
		StartOffset = 0.02,
	},
	-- Body Impact 9 (ProSoundEffects) - dry punchy thud for cardboard
	HitCardboard = {
		Id = "rbxassetid://9113526423",
		Length = 1.488,
		Volume = 0.62,
		PitchMin = 0.96,
		PitchMax = 1.08,
		StartOffset = 0.025,
	},
	-- Metal Box Hits Bumps Second Has Clang 2 (ProSoundEffects)
	HitMetal = {
		Id = "rbxassetid://9116524438",
		Length = 1.353,
		Volume = 0.56,
		PitchMin = 0.94,
		PitchMax = 1.07,
		StartOffset = 0.025,
	},
	-- Trash Can Kick Metal Garbage Can 8 (ProSoundEffects)
	HitCube = {
		Id = "rbxassetid://9120256662",
		Length = 1.769,
		Volume = 0.58,
		PitchMin = 0.95,
		PitchMax = 1.06,
		StartOffset = 0.025,
	},
	-- Wood Break 1 (ProSoundEffects)
	BreakCardboard = {
		Id = "rbxassetid://9120801590",
		Length = 1.475,
		Volume = 0.68,
		PitchMin = 0.94,
		PitchMax = 1.05,
		StartOffset = 0.02,
	},
	-- Metal Impact Heavy Clunking Hits Scraping 1 (ProSoundEffects)
	BreakMetal = {
		Id = "rbxassetid://9116673678",
		Length = 1.463,
		Volume = 0.68,
		PitchMin = 0.92,
		PitchMax = 1.04,
		StartOffset = 0.02,
	},
	-- Scrap magnet pickup (coin chime, pitch-stepped on streak)
	PickupScrap = {
		Id = "rbxassetid://83107417896713",
		Length = 0.530,
		Volume = 0.34,
		PitchMin = 0.98,
		PitchMax = 1.02,
		StartOffset = 0.015,
	},
	-- Cube pickup pop
	PickupCube = {
		Id = "rbxassetid://140323850218372",
		Length = 0.202,
		Volume = 0.45,
		PitchMin = 0.94,
		PitchMax = 1.06,
		StartOffset = 0.01,
	},
	-- Soft warning buzz when bag is full
	BagFull = {
		Id = "rbxassetid://117724084168887",
		Length = 1.000,
		Volume = 0.32,
		PitchMin = 0.96,
		PitchMax = 1.02,
		StartOffset = 0.02,
	},
	-- Throw scrap light whoosh (ProSoundEffects)
	ThrowScrap = {
		Id = "rbxassetid://9120729412",
		Length = 0.701,
		Volume = 0.32,
		PitchMin = 1.04,
		PitchMax = 1.16,
		StartOffset = 0.02,
	},
	-- Scrap clunk into compactor hopper (ProSoundEffects)
	CompactorFeed = {
		Id = "rbxassetid://9116537007",
		Length = 2.713,
		Volume = 0.44,
		PitchMin = 1.02,
		PitchMax = 1.14,
		StartOffset = 0.02,
	},
	-- Compactor hydraulic slam (APMOfficial)
	CompactorSlam = {
		Id = "rbxassetid://1837829565",
		Length = 3.760,
		Volume = 0.65,
		PitchMin = 0.92,
		PitchMax = 1.00,
		StartOffset = 0.02,
	},
	-- Compactor cube eject pop
	CubeEject = {
		Id = "rbxassetid://140323850218372",
		Length = 0.202,
		Volume = 0.62,
		PitchMin = 0.76,
		PitchMax = 0.84,
		StartOffset = 0.01,
	},
	-- Delivery grid cube lock clank (ProSoundEffects)
	GridPlace = {
		Id = "rbxassetid://9113157481",
		Length = 1.933,
		Volume = 0.55,
		PitchMin = 0.94,
		PitchMax = 1.06,
		StartOffset = 0.02,
	},
	-- Cash register ding reward
	CashEarned = {
		Id = "rbxassetid://2415965014",
		Length = 0.701,
		Volume = 0.50,
		PitchMin = 0.98,
		PitchMax = 1.06,
		StartOffset = 0.01,
	},
	-- Wasteland dirt footstep
	FootstepDirt = {
		Id = "rbxassetid://80932364310315",
		Length = 0.496,
		Volume = 0.22,
		PitchMin = 0.88,
		PitchMax = 1.12,
		StartOffset = 0.015,
	},
	-- Heavy landing thud
	LandDirt = {
		Id = "rbxassetid://135139856111678",
		Length = 0.561,
		Volume = 0.42,
		PitchMin = 0.90,
		PitchMax = 1.04,
		StartOffset = 0.015,
	},
}

return SoundBank
