--!strict

export type TrashDef = {
	Id: string,
	DisplayName: string,
	MaxHP: number,
	ScrapDropMin: number,
	ScrapDropMax: number,
	Color: Color3,
	AccentColor: Color3,
	GrimeColor: Color3,
	Size: Vector3,
	Material: Enum.Material,
}

export type LowPolyPieceSpec = {
	DisplayName: string,
	MaxHP: number,
	ScrapDropMin: number,
	ScrapDropMax: number,
	TrashTypeId: string,
}

local TrashTypes: any = {
	HEAVY_MIN_HP = 36,
	CardboardBox = {
		Id = "CardboardBox",
		DisplayName = "Soggy Cardboard Box",
		MaxHP = 2,
		ScrapDropMin = 1,
		ScrapDropMax = 1,
		Color = Color3.fromRGB(128, 98, 68),
		AccentColor = Color3.fromRGB(88, 70, 50),
		GrimeColor = Color3.fromRGB(68, 60, 48),
		Size = Vector3.new(3.6, 2.8, 3.6),
		Material = Enum.Material.Cardboard,
	},
	RustyBarrel = {
		Id = "RustyBarrel",
		DisplayName = "Rusted Drum",
		MaxHP = 2,
		ScrapDropMin = 1,
		ScrapDropMax = 1,
		Color = Color3.fromRGB(118, 58, 38),
		AccentColor = Color3.fromRGB(62, 64, 68),
		GrimeColor = Color3.fromRGB(82, 46, 32),
		Size = Vector3.new(3.2, 4.0, 3.2),
		Material = Enum.Material.CorrodedMetal,
	},
	ScrapHeap = {
		Id = "ScrapHeap",
		DisplayName = "Old Junk Pile",
		MaxHP = 3,
		ScrapDropMin = 1,
		ScrapDropMax = 1,
		Color = Color3.fromRGB(78, 84, 88),
		AccentColor = Color3.fromRGB(138, 102, 52),
		GrimeColor = Color3.fromRGB(94, 58, 38),
		Size = Vector3.new(4.6, 3.2, 4.6),
		Material = Enum.Material.CorrodedMetal,
	},
}

local PIECE_SPECS: { [string]: LowPolyPieceSpec } = {
	-- Tier 1 Light Junk: 16 HP, 1 scrap per piece
	LP_Can = { DisplayName = "Crushed Tin Can", MaxHP = 16, ScrapDropMin = 1, ScrapDropMax = 1, TrashTypeId = "ScrapHeap" },
	LP_GearSmall = { DisplayName = "Small Rust Gear", MaxHP = 16, ScrapDropMin = 1, ScrapDropMax = 1, TrashTypeId = "ScrapHeap" },
	LP_Bracket = { DisplayName = "Steel Bracket", MaxHP = 16, ScrapDropMin = 1, ScrapDropMax = 1, TrashTypeId = "ScrapHeap" },
	LP_Foil1 = { DisplayName = "Scrap Metal Foil", MaxHP = 16, ScrapDropMin = 1, ScrapDropMax = 1, TrashTypeId = "ScrapHeap" },
	LP_Foil2 = { DisplayName = "Scrap Metal Foil", MaxHP = 16, ScrapDropMin = 1, ScrapDropMax = 1, TrashTypeId = "ScrapHeap" },
	LP_Spring = { DisplayName = "Coil Spring", MaxHP = 16, ScrapDropMin = 1, ScrapDropMax = 1, TrashTypeId = "ScrapHeap" },
	LP_WireMesh = { DisplayName = "Wire Mesh", MaxHP = 16, ScrapDropMin = 1, ScrapDropMax = 1, TrashTypeId = "ScrapHeap" },
	LP_Fan = { DisplayName = "Broken Fan", MaxHP = 16, ScrapDropMin = 1, ScrapDropMax = 1, TrashTypeId = "ScrapHeap" },

	-- Tier 2 Medium Junk: 20–24 HP, 1–3 scrap per piece
	LP_Crate = { DisplayName = "Battered Wood Crate", MaxHP = 24, ScrapDropMin = 2, ScrapDropMax = 3, TrashTypeId = "CardboardBox" },
	LP_Drum = { DisplayName = "Scrap Oil Drum", MaxHP = 24, ScrapDropMin = 2, ScrapDropMax = 3, TrashTypeId = "RustyBarrel" },
	LP_DrumBlue = { DisplayName = "Blue Chemical Drum", MaxHP = 24, ScrapDropMin = 2, ScrapDropMax = 3, TrashTypeId = "RustyBarrel" },
	LP_DrumRust = { DisplayName = "Rusted Drum", MaxHP = 24, ScrapDropMin = 2, ScrapDropMax = 3, TrashTypeId = "RustyBarrel" },
	LP_Radio = { DisplayName = "Busted Radio", MaxHP = 20, ScrapDropMin = 1, ScrapDropMax = 2, TrashTypeId = "ScrapHeap" },
	LP_TV = { DisplayName = "Broken TV", MaxHP = 24, ScrapDropMin = 2, ScrapDropMax = 3, TrashTypeId = "ScrapHeap" },
	LP_CRT = { DisplayName = "Smashed CRT", MaxHP = 24, ScrapDropMin = 2, ScrapDropMax = 3, TrashTypeId = "ScrapHeap" },
	LP_Gear = { DisplayName = "Heavy Iron Gear", MaxHP = 24, ScrapDropMin = 2, ScrapDropMax = 3, TrashTypeId = "ScrapHeap" },
	LP_Tire = { DisplayName = "Worn Scrap Tire", MaxHP = 20, ScrapDropMin = 1, ScrapDropMax = 2, TrashTypeId = "CardboardBox" },
	LP_Wheel = { DisplayName = "Scrap Wheel", MaxHP = 24, ScrapDropMin = 2, ScrapDropMax = 3, TrashTypeId = "ScrapHeap" },
	LP_WheelCrushed = { DisplayName = "Crushed Wheel", MaxHP = 20, ScrapDropMin = 1, ScrapDropMax = 2, TrashTypeId = "ScrapHeap" },
	LP_Pipe = { DisplayName = "Rusted Pipe", MaxHP = 24, ScrapDropMin = 2, ScrapDropMax = 3, TrashTypeId = "ScrapHeap" },
	LP_PipeElbow = { DisplayName = "Pipe Elbow", MaxHP = 20, ScrapDropMin = 1, ScrapDropMax = 2, TrashTypeId = "ScrapHeap" },
	LP_PipeTee = { DisplayName = "Pipe Tee", MaxHP = 20, ScrapDropMin = 1, ScrapDropMax = 2, TrashTypeId = "ScrapHeap" },
	LP_Exhaust = { DisplayName = "Rusty Exhaust", MaxHP = 24, ScrapDropMin = 2, ScrapDropMax = 3, TrashTypeId = "ScrapHeap" },
	LP_DoorRed = { DisplayName = "Red Car Door", MaxHP = 24, ScrapDropMin = 2, ScrapDropMax = 3, TrashTypeId = "ScrapHeap" },
	LP_DoorGreen = { DisplayName = "Green Car Door", MaxHP = 24, ScrapDropMin = 2, ScrapDropMax = 3, TrashTypeId = "ScrapHeap" },
	LP_Corrugated = { DisplayName = "Corrugated Sheet", MaxHP = 20, ScrapDropMin = 1, ScrapDropMax = 2, TrashTypeId = "ScrapHeap" },
	LP_Sheet = { DisplayName = "Scrap Metal Sheet", MaxHP = 20, ScrapDropMin = 1, ScrapDropMax = 2, TrashTypeId = "ScrapHeap" },
	LP_SheetOrange = { DisplayName = "Painted Steel Sheet", MaxHP = 20, ScrapDropMin = 1, ScrapDropMax = 2, TrashTypeId = "ScrapHeap" },
	LP_SheetCrumpled = { DisplayName = "Crumpled Sheet", MaxHP = 20, ScrapDropMin = 1, ScrapDropMax = 2, TrashTypeId = "ScrapHeap" },
	LP_OilPan = { DisplayName = "Rusted Oil Pan", MaxHP = 24, ScrapDropMin = 2, ScrapDropMax = 3, TrashTypeId = "ScrapHeap" },
	LP_Axle = { DisplayName = "Steel Axle", MaxHP = 24, ScrapDropMin = 2, ScrapDropMax = 3, TrashTypeId = "ScrapHeap" },
	LP_Rebar = { DisplayName = "Tangled Rebar", MaxHP = 24, ScrapDropMin = 2, ScrapDropMax = 3, TrashTypeId = "ScrapHeap" },

	-- Tier 3 Heavy / Big Junk: multi-scrap rewards
	LP_ScrapCube = { DisplayName = "Dense Scrap Cube", MaxHP = 36, ScrapDropMin = 3, ScrapDropMax = 5, TrashTypeId = "ScrapHeap" },
	LP_ScrapCubeRust = { DisplayName = "Rusted Scrap Cube", MaxHP = 36, ScrapDropMin = 3, ScrapDropMax = 5, TrashTypeId = "ScrapHeap" },
	LP_Engine = { DisplayName = "Junk Engine", MaxHP = 36, ScrapDropMin = 3, ScrapDropMax = 5, TrashTypeId = "ScrapHeap" },
	LP_EngineBlock = { DisplayName = "Heavy Engine Block", MaxHP = 36, ScrapDropMin = 3, ScrapDropMax = 5, TrashTypeId = "ScrapHeap" },
	LP_BeamBent = { DisplayName = "Bent Steel Beam", MaxHP = 36, ScrapDropMin = 3, ScrapDropMax = 5, TrashTypeId = "ScrapHeap" },
	LP_BeamTwisted = { DisplayName = "Twisted Girder", MaxHP = 36, ScrapDropMin = 3, ScrapDropMax = 5, TrashTypeId = "ScrapHeap" },

	-- Extra Large Junk (cars / shipping containers): high multi-scrap
	LP_CarBlue = { DisplayName = "Wrecked Sedan", MaxHP = 52, ScrapDropMin = 5, ScrapDropMax = 7, TrashTypeId = "ScrapHeap" },
	LP_CarRust = { DisplayName = "Rusted Car Wreck", MaxHP = 52, ScrapDropMin = 5, ScrapDropMax = 7, TrashTypeId = "ScrapHeap" },
	LP_CarYellow = { DisplayName = "Battered Taxi", MaxHP = 52, ScrapDropMin = 5, ScrapDropMax = 7, TrashTypeId = "ScrapHeap" },
	LP_ContainerBlue = { DisplayName = "Blue Cargo Container", MaxHP = 72, ScrapDropMin = 7, ScrapDropMax = 9, TrashTypeId = "ScrapHeap" },
	LP_ContainerRed = { DisplayName = "Red Cargo Container", MaxHP = 72, ScrapDropMin = 7, ScrapDropMax = 9, TrashTypeId = "ScrapHeap" },
	LP_ContainerRust = { DisplayName = "Rusted Container", MaxHP = 72, ScrapDropMin = 7, ScrapDropMax = 9, TrashTypeId = "ScrapHeap" },
}

local DEFAULT_PIECE_SPEC: LowPolyPieceSpec = {
	DisplayName = "Junk Piece",
	MaxHP = 20,
	ScrapDropMin = 1,
	ScrapDropMax = 1,
	TrashTypeId = "ScrapHeap",
}

function TrashTypes.GetPieceSpec(pieceName: string): LowPolyPieceSpec
	return PIECE_SPECS[pieceName] or DEFAULT_PIECE_SPEC
end

return TrashTypes
