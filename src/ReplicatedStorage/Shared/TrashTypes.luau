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

local TrashTypes: { [string]: TrashDef } = {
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

return TrashTypes
