--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local LobbyConfig = require(Shared:WaitForChild("LobbyConfig"))
local Network = require(Shared:WaitForChild("Network"))

local TeleportGuard = require(script.Parent:WaitForChild("TeleportGuard"))

local LobbyPortalService = {}

local PAD_QUERY_HEIGHT = 9
local COLOR_PAD_EMPTY = Color3.fromRGB(58, 62, 68)
local COLOR_PAD_OPEN = Color3.fromRGB(48, 72, 58)
local COLOR_PAD_FRIENDS = Color3.fromRGB(78, 62, 32)
local COLOR_PAD_LAUNCH = Color3.fromRGB(64, 96, 52)

local COLOR_GLOW_EMPTY = Color3.fromRGB(255, 174, 34)
local COLOR_GLOW_OPEN = Color3.fromRGB(122, 248, 146)
local COLOR_GLOW_FRIENDS = Color3.fromRGB(255, 218, 106)
local COLOR_GLOW_FULL = Color3.fromRGB(255, 86, 48)

export type PodState = "Empty" | "Open" | "Launching"

type PodEntry = {
	Id: number,
	Model: Model,
	Pad: BasePart,
	PortalField: BasePart?,
	CreateBtnPart: BasePart?,
	GlowParts: { BasePart },
	TitleLabel: TextLabel?,
	StatusLabel: TextLabel?,
	SubLabel: TextLabel?,
	Prompt: ProximityPrompt?,
	State: PodState,
	Host: Player?,
	Members: { Player },
	MaxPlayers: number,
	FriendsOnly: boolean,
	Paused: boolean,
	TimeLeft: number,
	LastWholeSec: number,
	CreateGraceUntil: number,
	RejectCooldown: { [Player]: number },
}

local pods: { PodEntry } = {}
local snapshotPlayers: { Player } = {}
local lastQuickPlay: { [Player]: number } = {}
local friendCache: { [string]: { ok: boolean, at: number } } = {}

local function notify(player: Player, msg: string, isError: boolean)
	if table.find(snapshotPlayers, player) then
		Network.LobbyNotify.sendTo({ message = msg, isError = isError }, player)
	end
end

local function isFriend(player: Player, host: Player): boolean
	if player == host then
		return true
	end
	local key = tostring(player.UserId) .. ":" .. tostring(host.UserId)
	local cached = friendCache[key]
	if cached and os.clock() - cached.at < 30 then
		return cached.ok
	end
	local ok, result = pcall(function()
		return player:IsFriendsWithAsync(host.UserId)
	end)
	if not ok then
		ok, result = pcall(function()
			return player:IsFriendsWith(host.UserId)
		end)
	end
	local yes = (ok and result == true)
	friendCache[key] = { ok = yes, at = os.clock() }
	return yes
end

local function getPlayersOnPad(pad: BasePart): { Player }
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	local chars: { Instance } = {}
	for _, plr in Players:GetPlayers() do
		if plr.Character then
			table.insert(chars, plr.Character)
		end
	end
	if #chars == 0 then
		return {}
	end
	params.FilterDescendantsInstances = chars

	local boxCF = pad.CFrame * CFrame.new(0, pad.Size.Y * 0.5 + PAD_QUERY_HEIGHT * 0.5, 0)
	local boxSize = Vector3.new(pad.Size.X + 0.6, PAD_QUERY_HEIGHT, pad.Size.Z + 0.6)
	local seen: { [Player]: boolean } = {}
	local list: { Player } = {}

	for _, part in workspace:GetPartBoundsInBox(boxCF, boxSize, params) do
		local model = part:FindFirstAncestorOfClass("Model")
		local plr = if model then Players:GetPlayerFromCharacter(model) else nil
		if model and plr and not seen[plr] and not TeleportGuard.IsTeleporting(plr) then
			local hum = model:FindFirstChildOfClass("Humanoid")
			if hum and hum.Health > 0 then
				seen[plr] = true
				table.insert(list, plr)
			end
		end
	end
	return list
end

local function findPlayerPod(player: Player): PodEntry?
	for _, pod in pods do
		for _, member in pod.Members do
			if member == player then
				return pod
			end
		end
	end
	return nil
end

local function placeOutsidePod(player: Player, pad: BasePart)
	local char = player.Character
	local hrp = if char then char:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
	if hrp then
		hrp.CFrame = pad.CFrame * CFrame.new(0, 3.2, pad.Size.Z * 0.5 + 3.2)
	end
end

local function ensureInsidePod(player: Player, pad: BasePart)
	local char = player.Character
	local hrp = if char then char:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
	if not hrp then
		return
	end
	local rel = pad.CFrame:PointToObjectSpace(hrp.Position)
	local halfX = pad.Size.X * 0.5 - 1.0
	local halfZ = pad.Size.Z * 0.5 - 1.0
	if math.abs(rel.X) > halfX or math.abs(rel.Z) > halfZ then
		hrp.CFrame = pad.CFrame * CFrame.new(0, 3.2, 0)
	end
end

local function updatePodVisuals(pod: PodEntry)
	local padCol = COLOR_PAD_EMPTY
	local glowCol = COLOR_GLOW_EMPTY
	local titleTxt = string.format("> BAY_0%d // IDLE", pod.Id)
	local statusTxt = "[E] CREATE_ROOM"
	local subTxt = "FRIENDS WALK IN FRAME TO JOIN"
	local promptEnabled = (pod.State == "Empty")

	if pod.State == "Open" and pod.Host then
		local isFull = #pod.Members >= pod.MaxPlayers
		padCol = if pod.FriendsOnly then COLOR_PAD_FRIENDS else COLOR_PAD_OPEN
		glowCol = if isFull then COLOR_GLOW_FULL elseif pod.FriendsOnly then COLOR_GLOW_FRIENDS else COLOR_GLOW_OPEN

		titleTxt = string.format("> BAY_0%d // @%s", pod.Id, string.upper(pod.Host.DisplayName))
		if pod.Paused then
			statusTxt = string.format("SQUAD %d/%d [PAUSED]", #pod.Members, pod.MaxPlayers)
		else
			statusTxt = string.format("SQUAD %d/%d [T-%ds]", #pod.Members, pod.MaxPlayers, math.max(1, math.ceil(pod.TimeLeft)))
		end

		if isFull then
			subTxt = "BAY AT MAX CAPACITY"
		elseif pod.FriendsOnly then
			subTxt = "FRIENDS ONLY • WALK IN FRAME"
		else
			subTxt = "WALK IN FRAME TO JOIN!"
		end
	elseif pod.State == "Launching" then
		padCol = COLOR_PAD_LAUNCH
		glowCol = COLOR_GLOW_OPEN
		titleTxt = string.format("> BAY_0%d // DISPATCH", pod.Id)
		statusTxt = string.format("TELEPORTING %d...", #pod.Members)
		subTxt = "ENTERING SCRAP SECTOR"
	end

	pod.Pad.Color = padCol
	for _, gp in pod.GlowParts do
		gp.Color = glowCol
	end
	if pod.CreateBtnPart then
		pod.CreateBtnPart.Color = if pod.State == "Empty" then Color3.fromRGB(122, 248, 146) else glowCol
	end
	if pod.PortalField then
		pod.PortalField.Color = glowCol
		pod.PortalField.Transparency = if pod.State == "Empty" then 0.86 elseif pod.State == "Open" then 0.72 else 0.50
	end
	if pod.TitleLabel then
		pod.TitleLabel.Text = titleTxt
		pod.TitleLabel.TextColor3 = glowCol
	end
	if pod.StatusLabel then
		pod.StatusLabel.Text = statusTxt
	end
	if pod.SubLabel then
		pod.SubLabel.Text = subTxt
		pod.SubLabel.TextColor3 = glowCol
	end
	if pod.Prompt then
		pod.Prompt.Enabled = promptEnabled
	end
end

local function buildSnapshot(): { Network.PodSnapshot }
	local snap: { Network.PodSnapshot } = {}
	for _, pod in pods do
		local names: { string } = {}
		local userIds: { number } = {}
		for _, m in pod.Members do
			if m.Parent then
				table.insert(names, m.DisplayName)
				table.insert(userIds, m.UserId)
			end
		end
		table.insert(snap, {
			Id = pod.Id,
			State = pod.State,
			HostUserId = if pod.Host then pod.Host.UserId else nil,
			HostName = if pod.Host then pod.Host.DisplayName else nil,
			MemberNames = names,
			MemberUserIds = userIds,
			MaxPlayers = pod.MaxPlayers,
			FriendsOnly = pod.FriendsOnly,
			Paused = pod.Paused,
			TimeLeft = math.max(0, math.ceil(pod.TimeLeft)),
		})
	end
	return snap
end

local function broadcastPods()
	if #snapshotPlayers > 0 then
		Network.PodsSnapshot.sendToList(buildSnapshot(), snapshotPlayers)
	end
end

local function resetPod(pod: PodEntry)
	pod.State = "Empty"
	pod.Host = nil
	table.clear(pod.Members)
	table.clear(pod.RejectCooldown)
	pod.MaxPlayers = LobbyConfig.POD_DEFAULT_MAX_PLAYERS
	pod.FriendsOnly = false
	pod.Paused = false
	pod.TimeLeft = LobbyConfig.POD_COUNTDOWN_SEC
	pod.LastWholeSec = LobbyConfig.POD_COUNTDOWN_SEC
	pod.CreateGraceUntil = 0
	updatePodVisuals(pod)
end

local function removeMember(pod: PodEntry, player: Player, teleportOut: boolean)
	local idx = table.find(pod.Members, player)
	if not idx then
		return
	end
	table.remove(pod.Members, idx)
	if teleportOut and player.Parent then
		placeOutsidePod(player, pod.Pad)
	end

	if #pod.Members == 0 then
		resetPod(pod)
		return
	end

	if pod.Host == player then
		pod.Host = pod.Members[1]
		if pod.Host then
			notify(pod.Host, string.format("Previous host left — you are now Host of Pod %d!", pod.Id), false)
		end
	end
	updatePodVisuals(pod)
end

local function launchPod(pod: PodEntry)
	if pod.State ~= "Open" then
		return
	end
	local group: { Player } = {}
	for _, m in pod.Members do
		if m.Parent and not TeleportGuard.IsTeleporting(m) then
			table.insert(group, m)
		end
	end
	if #group == 0 then
		resetPod(pod)
		broadcastPods()
		return
	end

	pod.State = "Launching"
	updatePodVisuals(pod)
	broadcastPods()

	local opt = Instance.new("TeleportOptions")
	opt.ShouldReserveServer = true
	local members = pod.Members
	if not TeleportGuard.Send(LobbyConfig.INGAME_PLACE_ID, group, opt) then
		if pod.State == "Launching" and pod.Members == members then
			pod.State = "Open"
			pod.TimeLeft = LobbyConfig.POD_COUNTDOWN_SEC
			pod.LastWholeSec = LobbyConfig.POD_COUNTDOWN_SEC
			pod.Paused = true
			updatePodVisuals(pod)
			broadcastPods()
		end
		return
	end

	task.delay(2.2, function()
		if pod.State == "Launching" and pod.Members == members then
			resetPod(pod)
			broadcastPods()
		end
	end)
end

local function createRoom(player: Player, pod: PodEntry)
	if pod.State ~= "Empty" or TeleportGuard.IsTeleporting(player) then
		return
	end

	-- Ensure player isn't far across the map
	local char = player.Character
	local hrp = if char then char:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
	if not hrp or (hrp.Position - pod.Pad.Position).Magnitude > 24 then
		notify(player, "Walk closer to that Pod to create a room!", true)
		return
	end

	-- Leave any previous pod cleanly
	local prev = findPlayerPod(player)
	if prev then
		removeMember(prev, player, false)
	end

	pod.State = "Open"
	pod.Host = player
	pod.Members = { player }
	pod.MaxPlayers = LobbyConfig.POD_DEFAULT_MAX_PLAYERS
	pod.FriendsOnly = false
	pod.Paused = false
	pod.TimeLeft = LobbyConfig.POD_COUNTDOWN_SEC
	pod.LastWholeSec = LobbyConfig.POD_COUNTDOWN_SEC
	pod.CreateGraceUntil = os.clock() + 0.65
	table.clear(pod.RejectCooldown)

	ensureInsidePod(player, pod.Pad)
	updatePodVisuals(pod)
	broadcastPods()
	notify(player, string.format("Created Room in Pod %d! Friends can walk inside the frame!", pod.Id), false)
end

local function getPodById(podId: number): PodEntry?
	for _, pod in pods do
		if pod.Id == podId then
			return pod
		end
	end
	return nil
end

function LobbyPortalService.Init()
<<<<<<< HEAD
	local quickPlayRemote = Remotes.Get("QuickPlayTeleport")
	local podActionRemote = Remotes.Get("PodAction")
	local snapshotRemote = Remotes.Get("PodsSnapshot")

	quickPlayRemote.OnServerEvent:Connect(function(player: Player)
		if TeleportGuard.IsTeleporting(player) then
=======
	Network.QuickPlayTeleport.listen(function(_, player: Player)
		if not table.find(snapshotPlayers, player) then
>>>>>>> 414b8d9fb4597f718d96d0f7f2f4064237cab791
			return
		end
		local now = os.clock()
		if lastQuickPlay[player] and now - lastQuickPlay[player] < 2.0 then
			return
		end
		lastQuickPlay[player] = now
		local curPod = findPlayerPod(player)
		if curPod then
			removeMember(curPod, player, false)
			broadcastPods()
		end
		TeleportGuard.Send(LobbyConfig.INGAME_PLACE_ID, { player }, nil)
	end)

	-- Animate Class Gacha floating orb
	local lobbyWorld = workspace:FindFirstChild("LobbyWorld")
	local classStation = lobbyWorld and lobbyWorld:FindFirstChild("ClassStation")
	local capsuleCore = classStation and classStation:FindFirstChild("CapsuleCore") :: BasePart?
	if capsuleCore then
		local baseCF = capsuleCore.CFrame
		RunService.Heartbeat:Connect(function()
			if capsuleCore.Parent then
				local t = os.clock()
				capsuleCore.CFrame = baseCF
					* CFrame.new(0, math.sin(t * 2.4) * 0.45, 0)
					* CFrame.Angles(0, t * 1.4, 0)
			end
		end)
	end

	-- Discover all PartyPods built in Studio
	local podsFolder = lobbyWorld and lobbyWorld:FindFirstChild("PartyPods")
	if podsFolder then
		local list = podsFolder:GetChildren()
		table.sort(list, function(a, b)
			return a.Name < b.Name
		end)
		for _, child in list do
			if child:IsA("Model") then
				local pad = child:FindFirstChild("Pad") :: BasePart?
				if pad then
					local id = (child:GetAttribute("PodId") :: number?) or (#pods + 1)
					local glowParts: { BasePart } = {}
					for _, gName in { "GlowN", "GlowS", "GlowW", "GlowE" } do
						local gp = child:FindFirstChild(gName)
						if gp and gp:IsA("BasePart") then
							table.insert(glowParts, gp)
						end
					end
					local prompt = child:FindFirstChildWhichIsA("ProximityPrompt", true)
					local entry: PodEntry = {
						Id = id,
						Model = child,
						Pad = pad,
						PortalField = child:FindFirstChild("PortalField") :: BasePart?,
						CreateBtnPart = child:FindFirstChild("CreateButtonPart") :: BasePart?,
						GlowParts = glowParts,
						TitleLabel = child:FindFirstChild("TitleLabel", true) :: TextLabel?,
						StatusLabel = child:FindFirstChild("StatusLabel", true) :: TextLabel?,
						SubLabel = child:FindFirstChild("SubLabel", true) :: TextLabel?,
						Prompt = prompt,
						State = "Empty",
						Host = nil,
						Members = {},
						MaxPlayers = LobbyConfig.POD_DEFAULT_MAX_PLAYERS,
						FriendsOnly = false,
						Paused = false,
						TimeLeft = LobbyConfig.POD_COUNTDOWN_SEC,
						LastWholeSec = LobbyConfig.POD_COUNTDOWN_SEC,
						CreateGraceUntil = 0,
						RejectCooldown = {},
					}
					resetPod(entry)
					table.insert(pods, entry)

					if prompt then
						prompt.Triggered:Connect(function(plr: Player)
							createRoom(plr, entry)
						end)
					end
				end
			end
		end
	end

	Network.PodAction.listen(function(data, player: Player)
		if not table.find(snapshotPlayers, player) then
			return
		end
		local action = data.action
		if action == "Create" then
			if data.podId == nil then
				return
			end
			local pod = getPodById(data.podId)
			if pod then
				createRoom(player, pod)
			end
			return
		end

		local pod = findPlayerPod(player)
		if not pod then
			return
		end

		if action == "Leave" then
			removeMember(pod, player, true)
			broadcastPods()
			return
		end

		if pod.Host ~= player or pod.State ~= "Open" then
			return
		end

		if action == "Launch" then
			launchPod(pod)
		elseif action == "CycleMaxPlayers" then
			local nxt = pod.MaxPlayers + 1
			if nxt > LobbyConfig.POD_MAX_PLAYERS then
				nxt = math.max(#pod.Members, LobbyConfig.POD_MIN_PLAYERS)
			end
			pod.MaxPlayers = math.clamp(nxt, math.max(#pod.Members, LobbyConfig.POD_MIN_PLAYERS), LobbyConfig.POD_MAX_PLAYERS)
			updatePodVisuals(pod)
			broadcastPods()
		elseif action == "ToggleFriendsOnly" then
			pod.FriendsOnly = not pod.FriendsOnly
			updatePodVisuals(pod)
			broadcastPods()
		elseif action == "TogglePaused" then
			pod.Paused = not pod.Paused
			updatePodVisuals(pod)
			broadcastPods()
		end
	end)

	Network.ClientReady.listen(function(_, player: Player)
		if player.Parent ~= Players or table.find(snapshotPlayers, player) then
			return
		end
		table.insert(snapshotPlayers, player)
		Network.PodsSnapshot.sendTo(buildSnapshot(), player)
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		local subscriber = table.find(snapshotPlayers, player)
		if subscriber then
			table.remove(snapshotPlayers, subscriber)
		end
		lastQuickPlay[player] = nil
		local pod = findPlayerPod(player)
		if pod then
			removeMember(pod, player, false)
			broadcastPods()
		end
	end)

	-- Poll each pod's walk-in frame every 0.25s
	task.spawn(function()
		while true do
			task.wait(0.25)
			local dirty = false
			local now = os.clock()

			for _, pod in pods do
				if pod.State == "Open" then
					local onPad = getPlayersOnPad(pod.Pad)
					local onPadSet: { [Player]: boolean } = {}
					for _, plr in onPad do
						onPadSet[plr] = true
					end

					-- 1. Check members who stepped out of the frame
					if now >= pod.CreateGraceUntil then
						local removedList: { Player } = {}
						for _, member in pod.Members do
							if not member.Parent or not onPadSet[member] or TeleportGuard.IsTeleporting(member) then
								table.insert(removedList, member)
							end
						end
						for _, r in removedList do
							removeMember(pod, r, false)
							dirty = true
						end
					end

					if pod.State == "Open" and pod.Host then
						-- 2. Check new players who walked into the frame
						for _, plr in onPad do
							if not table.find(pod.Members, plr) and findPlayerPod(plr) == nil then
								local lastWarn = pod.RejectCooldown[plr] or 0
								if #pod.Members >= pod.MaxPlayers then
									if now - lastWarn >= 3.0 then
										pod.RejectCooldown[plr] = now
										notify(plr, string.format("Pod %d is full (%d/%d)!", pod.Id, #pod.Members, pod.MaxPlayers), true)
									end
								elseif pod.FriendsOnly and not isFriend(plr, pod.Host) then
									if now - lastWarn >= 3.0 then
										pod.RejectCooldown[plr] = now
										notify(plr, string.format("Pod %d is Friends Only!", pod.Id), true)
									end
								else
									table.insert(pod.Members, plr)
									notify(plr, string.format("Joined Pod %d (%d/%d)! Walk out to leave.", pod.Id, #pod.Members, pod.MaxPlayers), false)
									dirty = true
								end
							end
						end

						-- 3. Countdown tick
						if not pod.Paused and #pod.Members > 0 then
							pod.TimeLeft -= 0.25
							local whole = math.max(0, math.ceil(pod.TimeLeft))
							if whole ~= pod.LastWholeSec then
								pod.LastWholeSec = whole
								dirty = true
							end
							if pod.TimeLeft <= 0 then
								task.spawn(launchPod, pod)
								continue
							end
						end

						if dirty then
							updatePodVisuals(pod)
						end
					end
				end
			end

			if dirty then
				broadcastPods()
			end
		end
	end)
end

return LobbyPortalService
