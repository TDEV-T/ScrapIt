--!strict
-- Pure animation binder for Studio-placed workspace.YardDecor (no procedural map/prop spawning in code).

local RunService = game:GetService("RunService")

local YardDecorService = {}

function YardDecorService.Init()
	local decor = workspace:FindFirstChild("YardDecor")
	if not decor then
		return
	end

	local bot = decor:FindFirstChild("ScrappyMascotBot")
	local headGroup = if bot then bot:FindFirstChild("BotHeadGroup") :: Model? else nil
	local faceLabel = if bot then bot:FindFirstChild("FaceLabel", true) :: TextLabel? else nil
	local headBaseCF = if headGroup then headGroup:GetPivot() else nil

	local starsFolder = decor:FindFirstChild("ZoneStars")
	local stars: { { Part: BasePart, BaseCF: CFrame, Phase: number } } = {}
	if starsFolder then
		for idx, ch in starsFolder:GetChildren() do
			if ch:IsA("BasePart") then
				local phaseAttr = ch:GetAttribute("Phase")
				local phase = if typeof(phaseAttr) == "number" then phaseAttr else idx * 1.7
				table.insert(stars, { Part = ch, BaseCF = ch.CFrame, Phase = phase })
			end
		end
	end

	local FACES = { "^ v ^", "^ w ^", "o . o", "* v *" }
	local faceTimer = 0
	local faceIdx = 1

	RunService.Heartbeat:Connect(function(dt: number)
		local t = os.clock()
		if headGroup and headGroup.Parent and headBaseCF then
			local bobCF = headBaseCF * CFrame.new(0, math.sin(t * 2.2) * 0.14, 0) * CFrame.Angles(0, math.sin(t * 1.1) * 0.12, 0)
			headGroup:PivotTo(bobCF)
		end

		if faceLabel and faceLabel.Parent then
			faceTimer += dt
			if faceTimer >= 2.8 then
				faceTimer = 0
				faceIdx = (faceIdx % #FACES) + 1
				faceLabel.Text = FACES[faceIdx]
			end
		end

		for _, s in stars do
			if s.Part.Parent then
				s.Part.CFrame = s.BaseCF
					* CFrame.new(0, math.sin(t * 1.6 + s.Phase) * 0.85, 0)
					* CFrame.Angles(0, t * 1.1 + s.Phase, 0)
			end
		end
	end)
end

return YardDecorService
