--!strict

local YELLOW = Color3.fromRGB(172, 130, 42)
local SLATE = Color3.fromRGB(52, 65, 79)
local STEEL = Color3.fromRGB(137, 144, 149)
local DARK = Color3.fromRGB(35, 38, 41)
local RUST = Color3.fromRGB(101, 66, 46)

return function(): (Model, Attachment)
	local model = Instance.new("Model")
	model.Name = "RightForearm"

	local function piece(name: string, size: Vector3, position: Vector3, color: Color3,
		shape: Enum.PartType?, rotation: CFrame?, material: Enum.Material?): Part
		local part = Instance.new("Part")
		part.Name = name
		part.Shape = shape or Enum.PartType.Block
		part.Size = size
		part.CFrame = CFrame.new(position) * (rotation or CFrame.identity)
		part.Color = color
		part.Material = material or Enum.Material.Metal
		part.Anchored = true
		part.CanCollide = false
		part.CanTouch = false
		part.CanQuery = false
		part.CastShadow = false
		part.Parent = model
		return part
	end

	local block = Enum.PartType.Block
	local cylinder = Enum.PartType.Cylinder
	local alongArm = CFrame.Angles(0, math.pi / 2, 0)
	local weathered = Enum.Material.CorrodedMetal

	local spine = piece("Spine", Vector3.new(.35, .34, 1.19), Vector3.new(0, 0, -.49), DARK)
	model.PrimaryPart = spine
	spine.PivotOffset = CFrame.new(0, 0, .49)
	piece("ElbowHub", Vector3.new(.60, .58, .58), Vector3.new(0, 0, .06), SLATE, cylinder, nil, weathered)
	piece("ElbowRing", Vector3.new(.035, .48, .48), Vector3.new(-.311, 0, .06), YELLOW, cylinder, nil, weathered)
	piece("ElbowCap", Vector3.new(.045, .35, .35), Vector3.new(-.337, 0, .06), DARK, cylinder)

	piece("LowerRail", Vector3.new(.42, .083, 1.17), Vector3.new(.019, -.18, -.49), SLATE, block, nil, weathered)
	piece("UpperArmor", Vector3.new(.49, .105, .74), Vector3.new(.027, .202, -.27), YELLOW, block, nil, weathered)
	piece("ArmorNose", Vector3.new(.49, .105, .17), Vector3.new(.027, .202, -.724), YELLOW,
		Enum.PartType.Wedge, CFrame.Angles(0, math.pi, 0), weathered)
	piece("WristGuard", Vector3.new(.41, .095, .40), Vector3.new(.013, .144, -.89), SLATE, block, nil, weathered)
	piece("OuterPlate", Vector3.new(.10, .33, .70), Vector3.new(.197, -.005, -.34), YELLOW, block, nil, weathered)

	piece("HydraulicRod", Vector3.new(.68, .059, .059), Vector3.new(-.232, .007, -.717), STEEL, cylinder, alongArm)
	piece("HydraulicBarrel", Vector3.new(.32, .13, .13), Vector3.new(-.232, .007, -.90), YELLOW, cylinder, alongArm, weathered)
	piece("PistonMount", Vector3.new(.094, .155, .155), Vector3.new(-.231, .007, -.385), SLATE, cylinder)
	piece("PistonPin", Vector3.new(.018, .079, .079), Vector3.new(-.282, .007, -.385), STEEL, cylinder)

	piece("WristCollar", Vector3.new(.18, .40, .40), Vector3.new(0, 0, -1.12), SLATE, cylinder, alongArm, weathered)
	piece("Socket", Vector3.new(.109, .30, .30), Vector3.new(0, 0, -1.25), DARK, cylinder, alongArm)
	local ball = piece("WristBall", Vector3.new(.283, .283, .283), Vector3.new(0, 0, -1.38), STEEL, Enum.PartType.Ball)
	piece("BallSeam", Vector3.new(.013, .286, .286), ball.Position, DARK, cylinder, CFrame.Angles(0, 0, math.pi / 2))

	for _, z in { .035, -.55 } do
		piece("ArmorBolt", Vector3.new(.024, .057, .057), Vector3.new(-.166, .258, z), DARK,
			cylinder, CFrame.Angles(0, 0, math.pi / 2))
	end
	for index, z in { .068, -.05, -.24, -.43, -.534, -.60 } do
		local color = if index % 3 == 0 then STEEL else RUST
		piece("EdgeWear", Vector3.new(.031, .003, .023 + index * .005), Vector3.new(.252, .255, z),
			color, block, CFrame.Angles(0, index * .39, 0))
	end

	local tether = Instance.new("Attachment")
	tether.Name = "TetherSource"
	tether.Position = Vector3.new(0, 0, -.14)
	tether.Parent = ball
	return model, tether
end
