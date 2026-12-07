--!strict
-- Barrier class client: [R] field / [F] REPULSE requests + visuals for every player's field.
-- Server decides everything; this only reads attributes (BarrierField, BarrierRepulseAt, BarrierRepulseReadyAt)
-- and the "BarrierHeld" tag TrashService puts on trash stopped by a field.
-- SFX reuse existing SoundBank roles, pitched: field hum = CompactorProgressHum, "ting" = PickupSparkle,
-- blast = CompactorSlam. shortcut: no dedicated Barrier sounds yet, swap roles once verified IDs exist.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Network = require(Shared:WaitForChild("Network"))
local UpgradeConfig = require(Shared:WaitForChild("UpgradeConfig"))
local SfxPlayer = require(script.Parent:WaitForChild("SfxPlayer"))

local BarrierController = {}

local localPlayer = Players.LocalPlayer
local SHELL_COLOR = Color3.fromRGB(150, 220, 255)
local AURA_COLOR = Color3.fromRGB(110, 205, 255)
local HELD_TAG = "BarrierHeld"

local fxFolder: Folder
local shells: { [Player]: { Shell: Part, Hum: Sound? } } = {}
local auras: { [Instance]: Highlight } = {}
local heldBase: { [BasePart]: CFrame } = {} -- held piece -> CFrame it stopped at (client wobble/spin around it)
local lastTingAt = 0
local lastNullLabelAt = 0
local shakeAmp = 0 -- studs of camera shake left (decays)
local charging = false

local function rootOf(player: Player): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function fxPart(name: string, shape: Enum.PartType, color: Color3, material: Enum.Material, transparency: number): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = shape
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Color = color
	p.Material = material
	p.Transparency = transparency
	p.Parent = fxFolder
	return p
end

local function nearLocal(pos: Vector3): boolean
	local me = rootOf(localPlayer)
	return me ~= nil and (me.Position - pos).Magnitude <= Config.BARRIER_FX_NEAR_RADIUS
end

-- NULL FIELD shell: glass ball (Glass + transparency refracts the world behind it) + thin neon rim
local function showShell(player: Player)
	if shells[player] then
		return
	end
	local d = Config.BARRIER_FIELD_RADIUS * 2
	local shell = fxPart("BarrierShell", Enum.PartType.Ball, SHELL_COLOR, Enum.Material.Glass, 0.86)
	shell.Size = Vector3.new(d, d, d)
	local rim = fxPart("BarrierRim", Enum.PartType.Ball, Color3.fromRGB(235, 250, 255), Enum.Material.ForceField, 0.2)
	rim.Size = shell.Size * 1.02
	rim.Parent = shell
	local hum = SfxPlayer.CreateSpatialLoop("CompactorProgressHum", shell, 6, 40)
	if hum then
		hum.PlaybackSpeed = 1.6
		hum.Volume = 0.12
		hum:Play()
	end
	if player == localPlayer then
		SfxPlayer.Play("PickupSparkle", 1.2, 0.5)
		-- caster stands inside the ball and Roblox doesn't draw inside faces:
		-- show the field as a glowing blue screen edge + light blue tint instead
		local gui = Instance.new("ScreenGui")
		gui.Name = "BarrierEdge"
		gui.IgnoreGuiInset = true
		gui.ResetOnSpawn = false
		gui.DisplayOrder = -1 -- under the HUD
		for i, alpha in { 0.15, 0.45, 0.7 } do
			local frame = Instance.new("Frame")
			frame.BackgroundTransparency = 1
			local th = 10 * i
			-- stroke draws outside the frame: inset by its thickness so it lands on screen
			frame.AnchorPoint = Vector2.new(0.5, 0.5)
			frame.Position = UDim2.fromScale(0.5, 0.5)
			frame.Size = UDim2.new(1, -2 * th, 1, -2 * th)
			local stroke = Instance.new("UIStroke")
			stroke.Color = SHELL_COLOR
			stroke.Thickness = th
			stroke.Transparency = alpha
			stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
			stroke.Parent = frame
			frame.Parent = gui
		end
		gui.Parent = localPlayer:WaitForChild("PlayerGui")
		local tint = Instance.new("ColorCorrectionEffect")
		tint.Name = "BarrierTint"
		tint.TintColor = Color3.fromRGB(205, 232, 255)
		tint.Brightness = 0.03
		tint.Parent = game:GetService("Lighting")
		shell.Destroying:Connect(function()
			gui:Destroy()
			tint:Destroy()
		end)
	end
	-- pop in
	shell.Size = Vector3.new(1, 1, 1)
	TweenService:Create(shell, TweenInfo.new(0.22, Enum.EasingStyle.Back), { Size = Vector3.new(d, d, d) }):Play()
	shells[player] = { Shell = shell, Hum = hum }
end

local function hideShell(player: Player)
	local entry = shells[player]
	if not entry then
		return
	end
	shells[player] = nil
	local shell = entry.Shell
	TweenService:Create(shell, TweenInfo.new(0.18), { Size = Vector3.new(1, 1, 1), Transparency = 1 }):Play()
	task.delay(0.2, function()
		shell:Destroy()
	end)
end

local function shake(amount: number)
	shakeAmp = math.max(shakeAmp, amount)
end

-- floating Retro-style word at a world point
local function popLabel(at: Vector3, text: string, color: Color3, size: number)
	local anchor = fxPart("BarrierLabel", Enum.PartType.Block, color, Enum.Material.SmoothPlastic, 1)
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.Position = at
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(size * 6, size * 1.6)
	bb.AlwaysOnTop = true
	bb.LightInfluence = 0
	bb.Parent = anchor
	local lbl = Instance.new("TextLabel")
	lbl.BackgroundTransparency = 1
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.Font = Enum.Font.Arcade
	lbl.Text = text
	lbl.TextScaled = true
	lbl.TextColor3 = color
	lbl.TextStrokeTransparency = 0
	lbl.TextStrokeColor3 = Color3.fromRGB(10, 20, 40)
	lbl.Parent = bb
	TweenService:Create(anchor, TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = at + Vector3.new(0, 4, 0) }):Play()
	TweenService:Create(lbl, TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	task.delay(0.85, function()
		anchor:Destroy()
	end)
end

local function shockRing(pos: Vector3, d: number, delay: number, color: Color3, life: number)
	task.delay(delay, function()
		local ring = fxPart("RepulseRing", Enum.PartType.Cylinder, color, Enum.Material.Neon, 0.1)
		ring.Size = Vector3.new(0.5, 2, 2)
		ring.CFrame = CFrame.new(pos - Vector3.new(0, 2.5, 0)) * CFrame.Angles(0, 0, math.rad(90))
		TweenService:Create(ring, TweenInfo.new(life, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
			Size = Vector3.new(0.5, d, d),
			Transparency = 1,
		}):Play()
		task.delay(life + 0.05, function()
			ring:Destroy()
		end)
	end)
end

-- REPULSE: size follows the server's charge; two shock rings, a refracting glass wave, dust, shake
local function playRepulse(player: Player)
	local root = rootOf(player)
	if not root then
		return
	end
	local charge = (player:GetAttribute("BarrierRepulseCharge") :: number?) or 0
	local radius = Config.BARRIER_REPULSE_RADIUS_MIN + (Config.BARRIER_REPULSE_RADIUS_MAX - Config.BARRIER_REPULSE_RADIUS_MIN) * charge
	local pos = root.Position
	local d = radius * 2
	shockRing(pos, d, 0, SHELL_COLOR, 0.45)
	shockRing(pos, d * 0.75, 0.09, Color3.fromRGB(235, 250, 255), 0.55)
	local wave = fxPart("RepulseWave", Enum.PartType.Ball, Color3.fromRGB(200, 235, 255), Enum.Material.Glass, 0.55)
	wave.Size = Vector3.new(2, 2, 2)
	wave.Position = pos
	TweenService:Create(wave, TweenInfo.new(0.4, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
		Size = Vector3.new(d, d, d),
		Transparency = 1,
	}):Play()
	local dust = Instance.new("Attachment")
	dust.WorldPosition = pos - Vector3.new(0, 2.5, 0)
	dust.Parent = workspace.Terrain
	local pe = Instance.new("ParticleEmitter")
	pe.Color = ColorSequence.new(Color3.fromRGB(205, 190, 160))
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.5), NumberSequenceKeypoint.new(1, 4) })
	pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1) })
	pe.Lifetime = NumberRange.new(0.5, 0.9)
	pe.Speed = NumberRange.new(radius * 1.2, radius * 2)
	pe.SpreadAngle = Vector2.new(180, 8)
	pe.EmissionDirection = Enum.NormalId.Top
	pe.Rate = 0
	pe.Parent = dust
	pe:Emit(math.floor(24 + 40 * charge))
	task.delay(1, function()
		wave:Destroy()
		dust:Destroy()
	end)
	if charge >= 1 then
		popLabel(pos + Vector3.new(0, 5, 0), "INFINITY!", Color3.fromRGB(150, 225, 255), 24)
	end
	if nearLocal(pos) then
		SfxPlayer.Play("CompactorSlam", 1.0 + 0.45 * (1 - charge), 0.7 + 0.25 * charge)
		local me = rootOf(localPlayer)
		local dist = if me then (me.Position - pos).Magnitude else 0
		shake((0.25 + 0.55 * charge) * math.clamp(1 - dist / Config.BARRIER_FX_NEAR_RADIUS, 0.2, 1))
	end
end

-- field switched off with trash held: everything bursts outward
local function playRelease(player: Player)
	local root = rootOf(player)
	if not root then
		return
	end
	local pos = root.Position
	shockRing(pos, Config.BARRIER_FIELD_RADIUS * 3, 0, Color3.fromRGB(235, 250, 255), 0.35)
	popLabel(pos + Vector3.new(0, 4, 0), "RELEASE!", Color3.fromRGB(235, 250, 255), 18)
	if nearLocal(pos) then
		SfxPlayer.Play("CompactorSlam", 1.5, 0.6)
		if player == localPlayer then
			shake(0.3)
		end
	end
end

local function watchPlayer(player: Player)
	player:GetAttributeChangedSignal("BarrierField"):Connect(function()
		if player:GetAttribute("BarrierField") == true then
			showShell(player)
		else
			hideShell(player)
		end
	end)
	player:GetAttributeChangedSignal("BarrierRepulseAt"):Connect(function()
		playRepulse(player)
	end)
	player:GetAttributeChangedSignal("BarrierReleaseAt"):Connect(function()
		playRelease(player)
	end)
	if player:GetAttribute("BarrierField") == true then
		showShell(player)
	end
end

local function addAura(inst: Instance)
	if auras[inst] or not inst:IsA("BasePart") then
		return
	end
	local hl = Instance.new("Highlight")
	hl.FillColor = AURA_COLOR
	hl.FillTransparency = 0.6
	hl.OutlineColor = Color3.fromRGB(235, 250, 255)
	hl.DepthMode = Enum.HighlightDepthMode.Occluded
	hl.Adornee = inst
	hl.Parent = fxFolder
	auras[inst] = hl
	-- the server tween is still moving it to the shell: start the wobble once it arrives
	task.delay(Config.COLLAPSE_GRAVITY_DURATION_MAX + 0.05, function()
		if auras[inst] then
			heldBase[inst] = inst.CFrame
		end
	end)
	local now = os.clock()
	if now - lastTingAt > 0.08 and nearLocal(inst.Position) then
		lastTingAt = now
		SfxPlayer.Play("PickupSparkle", 1.6, 0.45)
	end
	if now - lastNullLabelAt > 0.6 and nearLocal(inst.Position) then
		lastNullLabelAt = now
		popLabel(inst.Position + Vector3.new(0, 2, 0), "NULL!", AURA_COLOR, 14)
	end
end

local function removeAura(inst: Instance)
	local hl = auras[inst]
	if hl then
		auras[inst] = nil
		hl:Destroy()
	end
	heldBase[inst :: BasePart] = nil
end

local function canAct(): boolean
	return not localPlayer:GetAttribute("ShopOpen") and UpgradeConfig.GetEquippedClass(localPlayer) == "Barrier"
end

local function beginCharge()
	local readyAt = (localPlayer:GetAttribute("BarrierRepulseReadyAt") :: number?) or 0
	if workspace:GetServerTimeNow() < readyAt then
		SfxPlayer.Play("BagFull", 0.92, 0.35)
		return
	end
	charging = true
	Network.BarrierRequest.send({ action = "RepulseStart" })
	task.spawn(function()
		-- rising charge tone, one tick per 0.25 s until full
		local t0 = os.clock()
		while charging do
			local c = math.clamp((os.clock() - t0) / Config.BARRIER_REPULSE_CHARGE_TIME, 0, 1)
			SfxPlayer.Play("PickupSparkle", 0.8 + 0.8 * c, 0.3 + 0.3 * c)
			if c >= 1 then
				shake(0.06)
			end
			task.wait(0.25)
		end
	end)
end

local function endCharge()
	if not charging then
		return
	end
	charging = false
	Network.BarrierRequest.send({ action = "RepulseRelease" })
end

-- red screen-edge flash whenever the local character loses health (collapse damage, etc.)
local function watchDamage(character: Model)
	local hum = character:WaitForChild("Humanoid", 10) :: Humanoid?
	if not hum then
		return
	end
	local last = hum.Health
	hum.HealthChanged:Connect(function(h: number)
		if h < last - 0.5 then
			local gui = Instance.new("ScreenGui")
			gui.Name = "HurtFlash"
			gui.IgnoreGuiInset = true
			local frame = Instance.new("Frame")
			frame.AnchorPoint = Vector2.new(0.5, 0.5)
			frame.Position = UDim2.fromScale(0.5, 0.5)
			frame.Size = UDim2.new(1, -40, 1, -40)
			frame.BackgroundTransparency = 1
			local stroke = Instance.new("UIStroke")
			stroke.Color = Color3.fromRGB(255, 40, 40)
			stroke.Thickness = 20
			stroke.Transparency = 0.2
			stroke.Parent = frame
			frame.Parent = gui
			gui.Parent = localPlayer:WaitForChild("PlayerGui")
			TweenService:Create(stroke, TweenInfo.new(0.45), { Transparency = 1 }):Play()
			task.delay(0.5, function()
				gui:Destroy()
			end)
			SfxPlayer.Play("HitMetal", 0.6, 0.8)
			shake(0.35)
		end
		last = h
	end)
end

function BarrierController.Init()
	local folder = Instance.new("Folder")
	folder.Name = "BarrierFX"
	folder.Parent = workspace
	fxFolder = folder

	Players.PlayerAdded:Connect(watchPlayer)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
	Players.PlayerRemoving:Connect(hideShell)

	CollectionService:GetInstanceAddedSignal(HELD_TAG):Connect(addAura)
	CollectionService:GetInstanceRemovedSignal(HELD_TAG):Connect(removeAura)
	for _, inst in CollectionService:GetTagged(HELD_TAG) do
		addAura(inst)
	end

	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed then
			return
		end
		if not canAct() then
			return
		end
		if input.KeyCode == Enum.KeyCode.R then
			Network.BarrierRequest.send({ action = "Field" })
		elseif input.KeyCode == Enum.KeyCode.F then -- class skill key, same as every class: hold to charge
			beginCharge()
		end
	end)
	UserInputService.InputEnded:Connect(function(input: InputObject)
		if input.KeyCode == Enum.KeyCode.F then
			endCharge()
		end
	end)

	localPlayer.CharacterAdded:Connect(watchDamage)
	if localPlayer.Character then
		task.spawn(watchDamage, localPlayer.Character)
	end

	RunService.RenderStepped:Connect(function(dt: number)
		-- camera shake through Humanoid.CameraOffset (FirstPersonView owns the camera CFrame)
		local myChar = localPlayer.Character
		local myHum = myChar and myChar:FindFirstChildOfClass("Humanoid")
		if myHum then
			if shakeAmp > 0.005 then
				myHum.CameraOffset = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * shakeAmp
				shakeAmp *= math.exp(-dt * 9)
			elseif shakeAmp > 0 then
				shakeAmp = 0
				myHum.CameraOffset = Vector3.zero
			end
		end
		-- held trash hangs in the field: slow spin + tremble around where it stopped
		local t = os.clock()
		for part, base in heldBase do
			local seed = (base.Position.X + base.Position.Z) * 0.37
			part.CFrame = base
				* CFrame.new(math.sin(t * 23 + seed) * 0.06, math.sin(t * 1.3 + seed) * 0.25, math.cos(t * 19 + seed) * 0.06)
				* CFrame.Angles(0, (t + seed) * 0.6 % (math.pi * 2), math.sin(t * 0.8 + seed) * 0.15)
		end
		for player, entry in shells do
			local root = rootOf(player)
			if root then
				entry.Shell.Position = root.Position
				for _, child in entry.Shell:GetChildren() do
					if child:IsA("BasePart") then
						child.Position = root.Position
					end
				end
			end
		end
	end)
end

return BarrierController
