--!strict
-- Simulator-tuned, Creator Store & Studio-verified SFX/BGM catalog (IsLoaded + TimeLength gated)

export type SoundDef = {
	Id: string,
	Length: number,
	Volume: number,
	PitchMin: number,
	PitchMax: number,
	StartOffset: number,
	MinGap: number?,
	Looped: boolean?,
}

local SoundBank: { [string]: SoundDef } = {
	-- Subtle breezy swish on punches (low volume so hits/pops stay crisp)
	PunchWhoosh = {
		Id = "rbxassetid://9120729007",
		Length = 0.650,
		Volume = 0.14,
		PitchMin = 0.90,
		PitchMax = 1.00,
		StartOffset = 0.02,
		MinGap = 0.09,
	},
	PunchWhooshHeavy = {
		Id = "rbxassetid://9120728815",
		Length = 0.666,
		Volume = 0.18,
		PitchMin = 0.84,
		PitchMax = 0.92,
		StartOffset = 0.02,
		MinGap = 0.12,
	},
	-- Snappy cardboard box punch crunch (ProSoundEffects stock)
	HitCardboard = {
		Id = "rbxassetid://9113720176",
		Length = 0.928,
		Volume = 0.34,
		PitchMin = 0.90,
		PitchMax = 1.02,
		StartOffset = 0.015,
		MinGap = 0.055,
	},
	-- Real meaty blunt boxing punch hit (warmed under SimLimiter)
	HitMetal = {
		Id = "rbxassetid://126976659766267",
		Length = 1.529,
		Volume = 0.34,
		PitchMin = 0.90,
		PitchMax = 1.02,
		StartOffset = 0.02,
		MinGap = 0.055,
	},
	-- Punchy meaty thump on delivered cubes
	HitCube = {
		Id = "rbxassetid://9116488438",
		Length = 2.240,
		Volume = 0.32,
		PitchMin = 0.92,
		PitchMax = 1.00,
		StartOffset = 0.015,
		MinGap = 0.08,
	},
	-- Crisp ASMR Cartoon Pop when breaking cardboard/soft mounds
	BreakCardboard = {
		Id = "rbxassetid://6586979979",
		Length = 0.191,
		Volume = 0.28,
		PitchMin = 0.92,
		PitchMax = 1.04,
		StartOffset = 0.005,
		MinGap = 0.065,
	},
	-- Crunchy scrap-box shatter layered with punch impact on final hit
	BreakMetal = {
		Id = "rbxassetid://129111641485452",
		Length = 1.639,
		Volume = 0.30,
		PitchMin = 0.90,
		PitchMax = 1.00,
		StartOffset = 0.015,
		MinGap = 0.065,
	},
	-- Clean gentle Simulator coin pickup pop
	PickupScrap = {
		Id = "rbxassetid://6787582810",
		Length = 0.189,
		Volume = 0.16,
		PitchMin = 0.86,
		PitchMax = 0.92,
		StartOffset = 0.005,
		MinGap = 0.08,
	},
	-- Warm cube grab pop
	PickupCube = {
		Id = "rbxassetid://140323850218372",
		Length = 0.202,
		Volume = 0.28,
		PitchMin = 0.80,
		PitchMax = 0.88,
		StartOffset = 0.01,
		MinGap = 0.08,
	},
	-- Polite soft error boop when bag is full or compactor busy
	BagFull = {
		Id = "rbxassetid://130976242036855",
		Length = 0.231,
		Volume = 0.16,
		PitchMin = 0.86,
		PitchMax = 0.92,
		StartOffset = 0.005,
		MinGap = 0.25,
	},
	-- Light air-toss pop when throwing scrap out in open yard
	ThrowScrap = {
		Id = "rbxassetid://102822111971881",
		Length = 0.283,
		Volume = 0.14,
		PitchMin = 0.84,
		PitchMax = 0.92,
		StartOffset = 0.005,
		MinGap = 0.12,
	},
	-- Clean rhythmic bubble bloop when feeding compactor hopper (rises 1..10)
	CompactorFeed = {
		Id = "rbxassetid://126269603852501",
		Length = 0.283,
		Volume = 0.24,
		PitchMin = 0.82,
		PitchMax = 0.88,
		StartOffset = 0.005,
		MinGap = 0.10,
	},
	-- Warm deep hydraulic crunch thump (no harsh metal screech)
	CompactorSlam = {
		Id = "rbxassetid://9116488438",
		Length = 2.240,
		Volume = 0.34,
		PitchMin = 0.82,
		PitchMax = 0.88,
		StartOffset = 0.015,
		MinGap = 0.40,
	},
	-- Cheerful microwave/oven bell ding when TrashCube is ready
	CubeEject = {
		Id = "rbxassetid://18103166788",
		Length = 1.320,
		Volume = 0.24,
		PitchMin = 0.86,
		PitchMax = 0.92,
		StartOffset = 0.01,
		MinGap = 0.30,
	},
	-- Crisp tactile switch snap on 4x4 Delivery Grid lock
	GridPlace = {
		Id = "rbxassetid://9116284949",
		Length = 0.738,
		Volume = 0.26,
		PitchMin = 0.88,
		PitchMax = 0.96,
		StartOffset = 0.01,
		MinGap = 0.08,
	},
	-- Classic warm Simulator cash register cha-ching
	CashEarned = {
		Id = "rbxassetid://18264787819",
		Length = 0.889,
		Volume = 0.26,
		PitchMin = 0.90,
		PitchMax = 0.98,
		StartOffset = 0.01,
		MinGap = 0.08,
	},
	-- Subtle grounded dirt footstep
	FootstepDirt = {
		Id = "rbxassetid://80932364310315",
		Length = 0.496,
		Volume = 0.09,
		PitchMin = 0.86,
		PitchMax = 1.02,
		StartOffset = 0.015,
		MinGap = 0.18,
	},
	-- Soft landing thud
	LandDirt = {
		Id = "rbxassetid://135139856111678",
		Length = 0.561,
		Volume = 0.18,
		PitchMin = 0.86,
		PitchMax = 0.96,
		StartOffset = 0.015,
		MinGap = 0.15,
	},
	-- Rewarding Simulator level-up fanfare chime on upgrades
	UpgradeBuy = {
		Id = "rbxassetid://72113358333237",
		Length = 1.370,
		Volume = 0.26,
		PitchMin = 0.94,
		PitchMax = 1.00,
		StartOffset = 0.01,
		MinGap = 0.12,
	},
	-- Soft UI modal open/close click
	UiOpen = {
		Id = "rbxassetid://15051647685",
		Length = 0.235,
		Volume = 0.15,
		PitchMin = 0.88,
		PitchMax = 0.94,
		StartOffset = 0.005,
		MinGap = 0.06,
	},
	-- Crisp subtle UI tick
	UiClick = {
		Id = "rbxassetid://88442833509532",
		Length = 0.034,
		Volume = 0.14,
		PitchMin = 0.90,
		PitchMax = 0.98,
		StartOffset = 0,
		MinGap = 0.05,
	},
	-- Cozy Sunset Chill Lo-Fi simulator bed track (APMOfficial)
	SimBGM = {
		Id = "rbxassetid://9046862941",
		Length = 134.165,
		Volume = 0.075,
		PitchMin = 1.0,
		PitchMax = 1.0,
		StartOffset = 0,
		MinGap = 1.0,
		Looped = true,
	},
}

return SoundBank
