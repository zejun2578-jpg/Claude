--!nocheck
-- ServerScriptService/RoundSystem.server.lua
-- ============================================================================
-- COMPLETE ROUND SYSTEM WITH:
-- - Smooth map loading/unloading (NO per-part loops, NO Destroy spike)
-- - Map pooling with PivotTo far away when inactive
-- - Reliable player teleportation (fixes falling through floor)
-- - Loading cinematic support (fires events for client camera)
-- - Kill tracking and round results integration
-- - Supports Folder maps: Game Maps/Foosha (Folder) -> Foosha (Model) inside
-- ============================================================================
--
-- SETUP REQUIREMENTS:
-- 1) Maps in ServerStorage/Game Maps OR ReplicatedStorage/Game Maps
-- 2) Each map needs a "Spawns" folder with children named #1, #2, #3...
-- 3) Put a Part named "MapSpawn" in Workspace (where maps pivot to)
-- 4) Teams: "Lobby" and "Loading" must exist in Teams service
-- ============================================================================

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local ContentProvider = game:GetService("ContentProvider")
local RunService = game:GetService("RunService")
local Teams = game:GetService("Teams")
local ServerStorage = game:GetService("ServerStorage")

-- ============================================================================
-- TEAMS (ObjectValues as children of this script)
-- ============================================================================
local Team1 = script:WaitForChild("Team 1")
local Team2 = script:WaitForChild("Team 2")
local Team3 = script:WaitForChild("Team 3")
local Team4 = script:WaitForChild("Team 4")
local FFATeam = script:WaitForChild("FFA")

local LobbyTeam = Teams:FindFirstChild("Lobby")
local LoadingTeam = Teams:FindFirstChild("Loading")

-- ============================================================================
-- REMOTES SETUP
-- ============================================================================
local Remotes = ReplicatedStorage:FindFirstChild("Remotes")
if not Remotes then
	Remotes = Instance.new("Folder")
	Remotes.Name = "Remotes"
	Remotes.Parent = ReplicatedStorage
end

local function getOrCreateRemote(name, className)
	local remote = Remotes:FindFirstChild(name)
	if not remote then
		remote = Instance.new(className)
		remote.Name = name
		remote.Parent = Remotes
	end
	return remote
end

local VotingEvent = getOrCreateRemote("VotingEvent", "RemoteEvent")
local RoundResultsEvent = getOrCreateRemote("RoundResultsEvent", "RemoteEvent")
local MapLoadingEvent = getOrCreateRemote("MapLoadingEvent", "RemoteEvent")
local KillFeedEvent = getOrCreateRemote("KillFeedEvent", "RemoteEvent")

-- Optional loader hooks (safe if missing)
local SpawnControllerState = ReplicatedStorage:FindFirstChild("SpawnControllerState")

local function safeInvoke(obj, plr)
	if not obj then return nil end
	local ok, res = pcall(function()
		return obj:Invoke(plr)
	end)
	if ok then return res end
	return nil
end

local function HasCompletedLoading(plr)
	local res = safeInvoke(SpawnControllerState, plr)
	if typeof(res) == "boolean" then return res end
	return plr:GetAttribute("HasCompletedLoading") == true or plr:GetAttribute("ReadyToPlay") == true
end

local function IsPlayerReady(plr)
	local res = safeInvoke(SpawnControllerState, plr)
	if typeof(res) == "boolean" then return res end
	return plr:GetAttribute("ReadyToPlay") == true
end

-- ============================================================================
-- ROUND SETTINGS VALUES
-- ============================================================================
local RS = ReplicatedStorage:FindFirstChild("RoundSystemSettings")
if not RS then
	RS = Instance.new("Folder")
	RS.Name = "RoundSystemSettings"
	RS.Parent = ReplicatedStorage
end

local function getOrCreateValue(parent, name, className, defaultValue)
	local val = parent:FindFirstChild(name)
	if not val then
		val = Instance.new(className)
		val.Name = name
		val.Value = defaultValue
		val.Parent = parent
	end
	return val
end

local GameOn = getOrCreateValue(RS, "GameOn", "BoolValue", false)
local Status = getOrCreateValue(RS, "Status", "StringValue", "")
local Timer = getOrCreateValue(RS, "Timer", "IntValue", 0)
local CurrentMode = getOrCreateValue(RS, "CurrentMode", "StringValue", "")
local CurrentMap = getOrCreateValue(RS, "CurrentMap", "StringValue", "")
local RoundNumber = getOrCreateValue(RS, "RoundNumber", "IntValue", 0)

-- ============================================================================
-- MAP TEMPLATES
-- ============================================================================
local MapsTemplates = ServerStorage:FindFirstChild("Game Maps") or ReplicatedStorage:FindFirstChild("Game Maps")
if not MapsTemplates then
	MapsTemplates = Instance.new("Folder")
	MapsTemplates.Name = "Game Maps"
	MapsTemplates.Parent = ServerStorage
	warn("[RoundSystem] Created empty 'Game Maps' folder in ServerStorage - please add maps!")
end

-- ============================================================================
-- WORKSPACE CONTAINERS
-- ============================================================================
local ActiveMapsFolder = workspace:FindFirstChild("Maps") or Instance.new("Folder")
ActiveMapsFolder.Name = "Maps"
ActiveMapsFolder.Parent = workspace

local InactiveMapsFolder = workspace:FindFirstChild("MapsInactive") or Instance.new("Folder")
InactiveMapsFolder.Name = "MapsInactive"
InactiveMapsFolder.Parent = workspace

local RoundRuntime = workspace:FindFirstChild("RoundRuntime") or Instance.new("Folder")
RoundRuntime.Name = "RoundRuntime"
RoundRuntime.Parent = workspace

-- ============================================================================
-- VOTING FOLDERS
-- ============================================================================
local VoteSystemFolder = RS:FindFirstChild("VoteSystem")
local ModeVoteFolder = RS:FindFirstChild("ModeVoteSystem")

local GameModes = { "FFA MODE", "TEAM MODE", "QUICK SWAP MODE" }

-- ============================================================================
-- TUNING CONSTANTS
-- ============================================================================
local MinPlayers = 2
local Intermission = 8
local UnifiedVotingTime = 15
local MapLoadingTime = 5
local StartingCountdown = 4
local RoundDuration = 180
local SwapSlowSeconds = 10
local SwapFastSeconds = 5
local RoundEndDisplayTime = 6

-- ============================================================================
-- MAP ANCHOR SETTINGS
-- ============================================================================
local MapAnchorName = "MapSpawn"
local UseAnchorFullRotation = false
local MapHeightOffset = 0
local MapYawOffset = 0

-- ============================================================================
-- TELEPORT SETTINGS (based on DevForum best practices)
-- ============================================================================
local TeleportHeightOffset = 5 -- Extra Y offset to prevent falling through
local TeleportRetryCount = 3
local TeleportRetryDelay = 0.1

-- ============================================================================
-- UTILITY FUNCTIONS
-- ============================================================================
local function IsAFK(plr)
	return plr:GetAttribute("AFK") == true
end

local function IsValidParticipant(plr)
	if not HasCompletedLoading(plr) then return false end
	if IsAFK(plr) then return false end

	LobbyTeam = LobbyTeam or Teams:FindFirstChild("Lobby")
	LoadingTeam = LoadingTeam or Teams:FindFirstChild("Loading")
	if plr.Team == LoadingTeam then return false end

	return true
end

local function ActivePlayerCount()
	local n = 0
	for _, p in ipairs(Players:GetPlayers()) do
		if IsValidParticipant(p) then
			n += 1
		end
	end
	return n
end

local function say(text, seconds)
	Status.Value = text or ""
	if seconds and seconds > 0 then task.wait(seconds) end
end

local function clear()
	Status.Value = ""
end

local function shuffle(t)
	for i = #t, 2, -1 do
		local j = math.random(1, i)
		t[i], t[j] = t[j], t[i]
	end
end

local function isAlive(plr)
	LobbyTeam = LobbyTeam or Teams:FindFirstChild("Lobby")
	LoadingTeam = LoadingTeam or Teams:FindFirstChild("Loading")
	if plr.Team == LobbyTeam or plr.Team == LoadingTeam then return false end
	local char = plr.Character
	if not char then return false end
	local hum = char:FindFirstChildOfClass("Humanoid")
	return hum and hum.Health > 0
end

local function yawFromLook(v)
	local f = Vector3.new(v.X, 0, v.Z)
	if f.Magnitude < 1e-6 then return 0 end
	return math.atan2(-f.X, -f.Z)
end

local function DisableSkills(character, seconds)
	if not character then return end
	character:SetAttribute("UsingSkill", false)
	character:SetAttribute("SkillsLocked", true)
	character:SetAttribute("CantRun", true)
	character:SetAttribute("CantDash", true)
	character:SetAttribute("Swing", false)
	character:SetAttribute("Attacking", false)

	local bars = character:FindFirstChild("HotbarCooldowns")
	if bars then
		for _, v in ipairs(bars:GetDescendants()) do
			if v:IsA("BoolValue") then v.Value = true end
		end
	end

	if seconds and seconds > 0 then
		task.delay(seconds, function()
			if character.Parent then
				character:SetAttribute("SkillsLocked", false)
				character:SetAttribute("CantRun", false)
				character:SetAttribute("CantDash", false)
			end
		end)
	end
end

local function ForceLobbyIfAFK(plr)
	LobbyTeam = LobbyTeam or Teams:FindFirstChild("Lobby")
	LoadingTeam = LoadingTeam or Teams:FindFirstChild("Loading")
	if IsAFK(plr) and plr.Team ~= LoadingTeam then
		if LobbyTeam then plr.Team = LobbyTeam end
	end
end

local function ForceLobbyIfNotReady(plr)
	LobbyTeam = LobbyTeam or Teams:FindFirstChild("Lobby")
	if not IsPlayerReady(plr) and HasCompletedLoading(plr) then
		if LobbyTeam then plr.Team = LobbyTeam end
	end
end

-- ============================================================================
-- VOTE VALUES SETUP
-- ============================================================================
local function EnsureVoteValues(plr)
	if not plr:FindFirstChild("Vote") then
		local v = Instance.new("StringValue")
		v.Name = "Vote"
		v.Value = "Nothing"
		v.Parent = plr
	end
	if not plr:FindFirstChild("ModeVote") then
		local m = Instance.new("StringValue")
		m.Name = "ModeVote"
		m.Value = "Nothing"
		m.Parent = plr
	end
end

-- ============================================================================
-- PLAYER ADDED/REMOVING
-- ============================================================================
Players.PlayerAdded:Connect(function(p)
	if p:GetAttribute("ReadyToPlay") == nil then p:SetAttribute("ReadyToPlay", false) end
	if p:GetAttribute("HasCompletedLoading") == nil then p:SetAttribute("HasCompletedLoading", false) end

	EnsureVoteValues(p)

	LoadingTeam = LoadingTeam or Teams:FindFirstChild("Loading")
	if LoadingTeam then p.Team = LoadingTeam end

	p:GetAttributeChangedSignal("AFK"):Connect(function() ForceLobbyIfAFK(p) end)
	p:GetAttributeChangedSignal("ReadyToPlay"):Connect(function() ForceLobbyIfNotReady(p) end)
end)

for _, p in ipairs(Players:GetPlayers()) do
	EnsureVoteValues(p)
end

-- ============================================================================
-- VOTE SYSTEM SETUP
-- ============================================================================
local function SetupMaps()
	if not VoteSystemFolder then
		VoteSystemFolder = Instance.new("Folder")
		VoteSystemFolder.Name = "VoteSystem"
		VoteSystemFolder.Parent = RS
	end

	local exists = {}
	for _, f in ipairs(MapsTemplates:GetChildren()) do
		if f:IsA("Folder") or f:IsA("Model") then
			exists[f.Name] = true
			if not VoteSystemFolder:FindFirstChild(f.Name) then
				local v = Instance.new("IntValue")
				v.Name = f.Name
				v.Value = 0
				v.Parent = VoteSystemFolder
			end
		end
	end

	for _, v in ipairs(VoteSystemFolder:GetChildren()) do
		if not exists[v.Name] then
			v:Destroy()
		end
	end
end

local function SetupModes()
	if not ModeVoteFolder then
		ModeVoteFolder = Instance.new("Folder")
		ModeVoteFolder.Name = "ModeVoteSystem"
		ModeVoteFolder.Parent = RS
	end

	for _, m in ipairs(GameModes) do
		if not ModeVoteFolder:FindFirstChild(m) then
			local v = Instance.new("IntValue")
			v.Name = m
			v.Value = 0
			v.Parent = ModeVoteFolder
		end
	end
end

local function ResetVotes()
	if VoteSystemFolder then
		for _, v in ipairs(VoteSystemFolder:GetChildren()) do
			if v:IsA("IntValue") then v.Value = 0 end
		end
	end
	if ModeVoteFolder then
		for _, v in ipairs(ModeVoteFolder:GetChildren()) do
			if v:IsA("IntValue") then v.Value = 0 end
		end
	end
	for _, p in ipairs(Players:GetPlayers()) do
		EnsureVoteValues(p)
		local a = p:FindFirstChild("Vote")
		if a then a.Value = "Nothing" end
		local b = p:FindFirstChild("ModeVote")
		if b then b.Value = "Nothing" end
	end
end

local function FireVotingToReady(phase, payload)
	for _, p in ipairs(Players:GetPlayers()) do
		LoadingTeam = LoadingTeam or Teams:FindFirstChild("Loading")
		if p.Team ~= LoadingTeam and HasCompletedLoading(p) and not IsAFK(p) then
			VotingEvent:FireClient(p, phase, payload)
		end
	end
end

local function EndVotingPhase()
	for _, p in ipairs(Players:GetPlayers()) do
		VotingEvent:FireClient(p, "End", nil)
	end
end

local function GetRandomMaps()
	local pool = {}
	for _, f in ipairs(MapsTemplates:GetChildren()) do
		if f:IsA("Folder") or f:IsA("Model") then
			table.insert(pool, f)
		end
	end

	local out = {}
	local n = math.min(4, #pool)
	for i = 1, n do
		local idx = math.random(1, #pool)
		local m = table.remove(pool, idx)

		local imgId = "0"
		if m:GetAttribute("MapImage") then
			imgId = tostring(m:GetAttribute("MapImage"))
		end

		out[#out + 1] = { MapName = m.Name, MapImage = imgId }
	end
	return out
end

local function StartUnifiedVoting()
	ResetVotes()
	clear()

	if ActivePlayerCount() < MinPlayers then return false end

	say("Vote for mode and map!", 0)
	Timer.Value = UnifiedVotingTime

	local votingData = {
		modes = GameModes,
		maps = GetRandomMaps(),
		timer = UnifiedVotingTime
	}

	FireVotingToReady("StartUnifiedVoting", votingData)

	for i = UnifiedVotingTime, 0, -1 do
		if ActivePlayerCount() < MinPlayers then break end
		Timer.Value = i
		task.wait(1)
	end

	EndVotingPhase()
	clear()
	return true
end

local function GetHighestMode()
	local pick, hv = nil, -1
	for _, v in ipairs(ModeVoteFolder:GetChildren()) do
		if v:IsA("IntValue") and v.Value > hv then
			hv = v.Value
			pick = v.Name
		end
	end
	if not pick then pick = GameModes[math.random(1, #GameModes)] end
	return pick
end

local function GetHighestMap()
	local pick, hv = nil, -1
	for _, v in ipairs(VoteSystemFolder:GetChildren()) do
		if v:IsA("IntValue") and v.Value > hv then
			hv = v.Value
			pick = v.Name
		end
	end
	if not (pick and MapsTemplates:FindFirstChild(pick)) then
		for _, f in ipairs(MapsTemplates:GetChildren()) do
			if f:IsA("Folder") or f:IsA("Model") then
				pick = f.Name
				break
			end
		end
	end
	return pick
end

-- Vote event handler
VotingEvent.OnServerEvent:Connect(function(p, action, data)
	LobbyTeam = LobbyTeam or Teams:FindFirstChild("Lobby")
	LoadingTeam = LoadingTeam or Teams:FindFirstChild("Loading")
	if IsAFK(p) then return end
	if p.Team == LoadingTeam then return end

	EnsureVoteValues(p)

	if action == "VoteMode" then
		local modeName = tostring(data)
		local node = ModeVoteFolder:FindFirstChild(modeName)
		if not (node and node:IsA("IntValue")) then return end

		local mv = p:FindFirstChild("ModeVote")
		if not mv then return end

		if mv.Value ~= "Nothing" then
			local prev = ModeVoteFolder:FindFirstChild(mv.Value)
			if prev and prev:IsA("IntValue") then
				prev.Value = math.max(0, prev.Value - 1)
			end
		end

		mv.Value = modeName
		node.Value += 1

	elseif action == "VoteMap" then
		local mapName = tostring(data)
		local node = VoteSystemFolder:FindFirstChild(mapName)
		if not (node and node:IsA("IntValue")) then return end

		local vv = p:FindFirstChild("Vote")
		if not vv then return end

		if vv.Value ~= "Nothing" then
			local prev = VoteSystemFolder:FindFirstChild(vv.Value)
			if prev and prev:IsA("IntValue") then
				prev.Value = math.max(0, prev.Value - 1)
			end
		end

		vv.Value = mapName
		node.Value += 1
	end
end)

-- ============================================================================
-- MAP MANAGER (SMOOTH / POOLED)
-- ============================================================================
local FAR_CFRAME = CFrame.new(0, -50000, 0)
local MapPool = {} -- [mapName] = {container=Instance, pivotModel=Model}
local CurrentMapPack = nil -- {container, pivotModel, mapName}

local function getAnchorCF()
	local anchor = workspace:FindFirstChild(MapAnchorName)
	if not (anchor and anchor:IsA("BasePart")) then
		return CFrame.new(0, 50, 0)
	end

	local cf = anchor.CFrame
	if not UseAnchorFullRotation then
		cf = CFrame.new(cf.Position) * CFrame.Angles(0, yawFromLook(cf.LookVector), 0)
	end

	if MapHeightOffset ~= 0 then cf = cf * CFrame.new(0, MapHeightOffset, 0) end
	if MapYawOffset ~= 0 then cf = cf * CFrame.Angles(0, math.rad(MapYawOffset), 0) end
	return cf
end

local function ensurePrimary(mapModel)
	if mapModel.PrimaryPart then return true end
	for _, d in ipairs(mapModel:GetDescendants()) do
		if d:IsA("BasePart") then
			mapModel.PrimaryPart = d
			return true
		end
	end
	return false
end

local function extractPivotModel(container)
	if not container then return nil end
	if container:IsA("Model") then return container end
	if container:IsA("Folder") then
		local same = container:FindFirstChild(container.Name)
		if same and same:IsA("Model") then return same end
		for _, c in ipairs(container:GetChildren()) do
			if c:IsA("Model") then return c end
		end
	end
	return nil
end

local function countDescendants(container)
	local count = 0
	for _ in ipairs(container:GetDescendants()) do
		count += 1
	end
	return count
end

local function preloadContainer(container, callback)
	local assets = {}
	for _, d in ipairs(container:GetDescendants()) do
		if d:IsA("Decal") or d:IsA("Texture") or d:IsA("MeshPart") or d:IsA("UnionOperation") or d:IsA("Sound") then
			assets[#assets + 1] = d
		end
	end

	if #assets == 0 then
		if callback then callback(1, 1) end
		return
	end

	local loaded = 0
	local total = #assets

	pcall(function()
		ContentProvider:PreloadAsync(assets, function(assetId, status)
			loaded += 1
			if callback then
				callback(loaded, total)
			end
		end)
	end)
end

local function spawnOrGetMap(mapName)
	local cached = MapPool[mapName]
	if cached and cached.container and cached.container.Parent then
		return cached
	end

	local template = MapsTemplates:FindFirstChild(mapName)
	if not template then return nil end

	local clone = template:Clone()
	clone.Parent = InactiveMapsFolder

	local pivotModel = extractPivotModel(clone)
	if pivotModel and ensurePrimary(pivotModel) then
		pivotModel:PivotTo(FAR_CFRAME)
	end

	MapPool[mapName] = { container = clone, pivotModel = pivotModel, mapName = mapName }

	return MapPool[mapName]
end

local function unloadCurrentMap()
	if not CurrentMapPack then return end
	local pack = CurrentMapPack
	CurrentMapPack = nil

	if pack.pivotModel and ensurePrimary(pack.pivotModel) then
		pack.pivotModel:PivotTo(FAR_CFRAME)
	end
	if pack.container then
		pack.container.Parent = InactiveMapsFolder
	end
end

local function loadMap(mapName, progressCallback)
	unloadCurrentMap()

	local pack = spawnOrGetMap(mapName)
	if not pack then return nil end

	-- Preload assets with progress
	local totalParts = countDescendants(pack.container)

	if progressCallback then
		preloadContainer(pack.container, function(loaded, total)
			progressCallback(loaded, total, totalParts)
		end)
	end

	pack.container.Parent = ActiveMapsFolder

	if pack.pivotModel and ensurePrimary(pack.pivotModel) then
		pack.pivotModel:PivotTo(getAnchorCF())
	end

	CurrentMapPack = pack
	CurrentMap.Value = mapName

	return pack.container
end

-- ============================================================================
-- SPAWN PAD CACHE
-- ============================================================================
local CurrentPads = {}
local UsedPadIndices = {}

local function firstBasePart(inst)
	if inst:IsA("BasePart") then return inst end
	if inst:IsA("Model") then
		if inst.PrimaryPart then return inst.PrimaryPart end
		for _, d in ipairs(inst:GetDescendants()) do
			if d:IsA("BasePart") then return d end
		end
	end
	return nil
end

local function buildPadsCache(mapRoot)
	CurrentPads = {}
	UsedPadIndices = {}

	local spawns = nil
	for _, d in ipairs(mapRoot:GetDescendants()) do
		if d.Name == "Spawns" and (d:IsA("Folder") or d:IsA("Model")) then
			spawns = d
			break
		end
	end

	if not spawns then
		warn("[RoundSystem] No Spawns folder found in map:", mapRoot.Name)
		return
	end

	local pads = {}
	for _, node in ipairs(spawns:GetChildren()) do
		local num = tonumber((node.Name or ""):match("#(%d+)"))
		if num then
			local p = firstBasePart(node)
			if p then
				pads[num] = p
			end
		end
	end

	local keys = {}
	for k in pairs(pads) do keys[#keys + 1] = k end
	table.sort(keys)

	for _, k in ipairs(keys) do
		CurrentPads[#CurrentPads + 1] = pads[k]
	end

	if #CurrentPads == 0 then
		warn("[RoundSystem] Spawns folder exists but no valid #N pads found!")
	else
		print("[RoundSystem] Found", #CurrentPads, "spawn pads")
	end
end

-- ============================================================================
-- RELIABLE TELEPORTATION (DevForum best practices)
-- ============================================================================
local function ensureCharacter(plr, timeout)
	timeout = timeout or 10
	local t0 = os.clock()
	while os.clock() - t0 < timeout do
		local char = plr.Character
		if char then
			local hum = char:FindFirstChildOfClass("Humanoid")
			local hrp = char:FindFirstChild("HumanoidRootPart")
			if hum and hrp and hum.Health > 0 then
				return char, hum, hrp
			end
		end
		task.wait(0.05)
	end
	return nil
end

local function teleportPlayerToPad(plr, pad)
	if not pad then
		warn("[RoundSystem] No pad provided for", plr.Name)
		return false
	end

	local char, hum, hrp = ensureCharacter(plr, 10)
	if not (char and hrp) then
		warn("[RoundSystem] Could not get character for", plr.Name)
		return false
	end

	-- Calculate target position with height offset
	local padHeight = (pad.Size and pad.Size.Y or 2) * 0.5
	local targetCF = pad.CFrame * CFrame.new(0, padHeight + TeleportHeightOffset, 0)

	-- Retry teleportation multiple times (DevForum recommendation)
	for attempt = 1, TeleportRetryCount do
		-- Clear all velocity first
		hrp.AssemblyLinearVelocity = Vector3.zero
		hrp.AssemblyAngularVelocity = Vector3.zero

		-- Anchor briefly to prevent physics interference
		hrp.Anchored = true

		-- Set CFrame directly (more reliable than PivotTo for characters)
		hrp.CFrame = targetCF

		-- Wait a frame for physics to settle
		RunService.Heartbeat:Wait()

		-- Verify teleportation succeeded
		local distance = (hrp.Position - targetCF.Position).Magnitude
		if distance < 5 then
			-- Success - unanchor and return
			task.defer(function()
				task.wait(0.1)
				if hrp and hrp.Parent then
					hrp.Anchored = false
				end
			end)
			return true
		end

		-- Teleport failed, retry
		warn("[RoundSystem] Teleport attempt", attempt, "failed for", plr.Name, "- retrying...")
		task.wait(TeleportRetryDelay)
	end

	-- Final attempt - just unanchor and hope for the best
	hrp.Anchored = false
	warn("[RoundSystem] All teleport attempts failed for", plr.Name)
	return false
end

-- ============================================================================
-- ROUND TOKEN + CONNECTION TRACKING
-- ============================================================================
local currentRoundId = 0
local perRoundConns = {}

local function track(conn)
	if typeof(conn) == "RBXScriptConnection" then
		perRoundConns[#perRoundConns + 1] = conn
	end
	return conn
end

local function newRoundToken()
	currentRoundId += 1
	for _, c in ipairs(perRoundConns) do
		if typeof(c) == "RBXScriptConnection" and c.Connected then
			c:Disconnect()
		end
	end
	perRoundConns = {}
	return currentRoundId
end

-- ============================================================================
-- KILL TRACKING
-- ============================================================================
local RoundKills = {} -- [player] = number
local RoundDeaths = {} -- [player] = number
local RoundStartTime = {} -- [player] = clock
local RoundDeathTime = {} -- [player] = clock or nil

local function trackKill(killer, victim)
	if not GameOn.Value then return end
	if killer and killer ~= victim then
		RoundKills[killer] = (RoundKills[killer] or 0) + 1

		-- Fire kill feed event to all clients
		for _, p in ipairs(Players:GetPlayers()) do
			KillFeedEvent:FireClient(p, {
				killer = killer.Name,
				victim = victim.Name,
				killerKills = RoundKills[killer]
			})
		end
	end
	if victim then
		RoundDeaths[victim] = (RoundDeaths[victim] or 0) + 1
		if not RoundDeathTime[victim] then
			RoundDeathTime[victim] = os.clock()
		end
	end
end

-- ============================================================================
-- PARTICIPANTS / TEAMS
-- ============================================================================
local Participant = {}
local PlayerPadIndex = {}

local function lockParticipants()
	Participant = {}
	RoundKills = {}
	RoundDeaths = {}
	RoundStartTime = {}
	RoundDeathTime = {}

	local now = os.clock()
	for _, p in ipairs(Players:GetPlayers()) do
		if IsValidParticipant(p) then
			Participant[#Participant + 1] = p
			RoundKills[p] = 0
			RoundDeaths[p] = 0
			RoundStartTime[p] = now
		end
	end
end

local function setTeamReliable(plr, team, tries)
	if not team then return false end
	tries = tries or 6
	for _ = 1, tries do
		plr.Team = team
		if plr.Team == team then return true end
		RunService.Heartbeat:Wait()
	end
	return false
end

local function assignTeamsRoundRobin()
	Team1.Parent = Teams
	Team2.Parent = Teams
	Team3.Parent = Teams
	Team4.Parent = Teams

	local idx = 1
	for _, p in ipairs(Participant) do
		local t = Teams:FindFirstChild("Team " .. idx)
		setTeamReliable(p, t)
		idx += 1
		if idx > 4 then idx = 1 end
	end
end

local function assignFFA()
	FFATeam.Parent = Teams
	for _, p in ipairs(Participant) do
		setTeamReliable(p, FFATeam)
	end
end

local function reservePadsFor(listByTeamOrFFA)
	PlayerPadIndex = {}
	UsedPadIndices = {}

	if #CurrentPads == 0 then return end

	local ordered = {}
	if listByTeamOrFFA.FFA then
		for _, p in ipairs(listByTeamOrFFA.FFA) do
			ordered[#ordered + 1] = p
		end
	else
		for i = 1, 4 do
			for _, p in ipairs(listByTeamOrFFA["Team " .. i] or {}) do
				ordered[#ordered + 1] = p
			end
		end
	end

	local availablePads = {}
	for i = 1, #CurrentPads do
		availablePads[i] = i
	end
	shuffle(availablePads)

	for i, p in ipairs(ordered) do
		local padIdx = availablePads[((i - 1) % #availablePads) + 1]
		PlayerPadIndex[p] = padIdx
		if i <= #availablePads then
			UsedPadIndices[padIdx] = p
		end
	end
end

local function teleportAllReserved()
	local success = 0
	local failed = 0

	for _, p in ipairs(Participant) do
		local idx = PlayerPadIndex[p]
		local pad = idx and CurrentPads[idx]
		if pad then
			if teleportPlayerToPad(p, pad) then
				success += 1
			else
				failed += 1
			end
		else
			failed += 1
		end
	end

	print("[RoundSystem] Teleported", success, "players successfully,", failed, "failed")
end

local function getUnusedPadIndex()
	for i = 1, #CurrentPads do
		if not UsedPadIndices[i] then
			return i
		end
	end
	return math.random(1, math.max(1, #CurrentPads))
end

-- ============================================================================
-- ROUND STATE
-- ============================================================================
local RoundState = {
	mode = "FFA",
	FFA = {},
	Teams = { [1] = {}, [2] = {}, [3] = {}, [4] = {} },
	conns = {}
}

local function clearRoundState()
	for _, pack in pairs(RoundState.conns) do
		for _, c in pairs(pack) do
			if typeof(c) == "RBXScriptConnection" and c.Connected then
				c:Disconnect()
			end
		end
	end
	RoundState = {
		mode = "FFA",
		FFA = {},
		Teams = { [1] = {}, [2] = {}, [3] = {}, [4] = {} },
		conns = {}
	}
end

local function bindDeath(plr)
	local char = plr.Character
	if not char then return end

	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hum then return end

	if RoundState.conns[plr] and RoundState.conns[plr].died then
		local old = RoundState.conns[plr].died
		if typeof(old) == "RBXScriptConnection" and old.Connected then
			old:Disconnect()
		end
	end

	local c = hum.Died:Connect(function()
		-- Track kill from creator tag
		local creatorTag = hum:FindFirstChild("creator")
		if creatorTag and creatorTag:IsA("ObjectValue") and creatorTag.Value then
			trackKill(creatorTag.Value, plr)
		else
			trackKill(nil, plr)
		end

		if RoundState.mode == "FFA" then
			RoundState.FFA[plr] = nil
		else
			for i = 1, 4 do
				for idx = #RoundState.Teams[i], 1, -1 do
					if RoundState.Teams[i][idx] == plr then
						table.remove(RoundState.Teams[i], idx)
					end
				end
			end
		end

		local padIdx = PlayerPadIndex[plr]
		if padIdx then
			UsedPadIndices[padIdx] = nil
		end

		LobbyTeam = LobbyTeam or Teams:FindFirstChild("Lobby")
		if LobbyTeam then plr.Team = LobbyTeam end
	end)

	RoundState.conns[plr] = RoundState.conns[plr] or {}
	RoundState.conns[plr].died = c
end

local function bindRespawnTeleport(plr)
	if RoundState.conns[plr] and RoundState.conns[plr].spawn then
		local o = RoundState.conns[plr].spawn
		if typeof(o) == "RBXScriptConnection" and o.Connected then
			o:Disconnect()
		end
	end

	local conn = track(plr.CharacterAdded:Connect(function()
		if not GameOn.Value then return end
		if not IsValidParticipant(plr) then return end

		task.wait(0.2)

		local idx = PlayerPadIndex[plr]
		if not idx or UsedPadIndices[idx] ~= plr then
			idx = getUnusedPadIndex()
			if PlayerPadIndex[plr] then
				UsedPadIndices[PlayerPadIndex[plr]] = nil
			end
			PlayerPadIndex[plr] = idx
			UsedPadIndices[idx] = plr
		end

		local pad = CurrentPads[idx]
		if pad then
			teleportPlayerToPad(plr, pad)
			bindDeath(plr)
		end
	end))

	RoundState.conns[plr] = RoundState.conns[plr] or {}
	RoundState.conns[plr].spawn = conn
end

local function FFAAliveCount()
	local c = 0
	local last = nil
	for p, alive in pairs(RoundState.FFA) do
		if alive and p.Parent == Players and isAlive(p) then
			c += 1
			last = p
		else
			RoundState.FFA[p] = nil
		end
	end
	return c, last
end

local function TeamsAliveCount()
	local aliveTeams = 0
	local lastI = nil
	for i = 1, 4 do
		for idx = #RoundState.Teams[i], 1, -1 do
			local plr = RoundState.Teams[i][idx]
			if not plr.Parent == Players or not isAlive(plr) then
				table.remove(RoundState.Teams[i], idx)
			end
		end
		if #RoundState.Teams[i] > 0 then
			aliveTeams += 1
			lastI = i
		end
	end
	return aliveTeams, lastI
end

local function SwapTeamPositions()
	if RoundState.mode ~= "TEAMS" then return end
	local pos = { [1] = {}, [2] = {}, [3] = {}, [4] = {} }

	for i = 1, 4 do
		for _, p in ipairs(RoundState.Teams[i]) do
			if p.Parent == Players and isAlive(p) then
				local hrp = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
				if hrp then
					pos[i][#pos[i] + 1] = hrp.CFrame
				end
			end
		end
	end

	for i = 1, 4 do
		local nextI = (i % 4) + 1
		for j, p in ipairs(RoundState.Teams[i]) do
			if p.Parent == Players and isAlive(p) then
				local hrp = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
				local dest = pos[nextI][j]
				if hrp and dest then
					hrp.CFrame = dest
				end
			end
		end
	end
end

-- ============================================================================
-- GAME MODES
-- ============================================================================
local function ModeFFA(roundDuration)
	clearRoundState()
	RoundState.mode = "FFA"

	lockParticipants()
	assignFFA()

	for _, p in ipairs(Participant) do
		if IsValidParticipant(p) then
			RoundState.FFA[p] = true
			if p.Character then bindDeath(p) end
			bindRespawnTeleport(p)
		end
	end

	reservePadsFor({ FFA = Participant })
	teleportAllReserved()

	GameOn.Value = true
	local startTime = os.clock()

	while GameOn.Value do
		local elapsed = os.clock() - startTime
		local remaining = math.max(0, roundDuration - elapsed)
		Timer.Value = math.ceil(remaining)

		if remaining <= 0 then
			GameOn.Value = false
			break
		end

		if ActivePlayerCount() < MinPlayers then
			GameOn.Value = false
			break
		end

		local alive, last = FFAAliveCount()
		if alive <= 1 then
			GameOn.Value = false
			if last then
				return { mode = "FFA", winner = last, text = last.Name .. " has won!" }
			end
			return { mode = "FFA", winner = nil, text = "No winner." }
		end

		task.wait(0.5)
	end

	-- Time ran out - find player with most kills
	local bestKills = -1
	local winner = nil
	for p in pairs(RoundState.FFA) do
		if p.Parent == Players and isAlive(p) then
			local kills = RoundKills[p] or 0
			if kills > bestKills then
				bestKills = kills
				winner = p
			end
		end
	end

	if winner then
		return { mode = "FFA", winner = winner, text = winner.Name .. " has won with " .. bestKills .. " kills!" }
	end

	return { mode = "FFA", winner = nil, text = "Round ended - no winner." }
end

local function ModeTeams(swapSec, roundDuration)
	clearRoundState()
	RoundState.mode = "TEAMS"

	lockParticipants()
	assignTeamsRoundRobin()

	local buckets = { ["Team 1"] = {}, ["Team 2"] = {}, ["Team 3"] = {}, ["Team 4"] = {} }

	for _, p in ipairs(Participant) do
		if IsValidParticipant(p) then
			local n = (p.Team and p.Team.Name) or "Team 1"
			buckets[n] = buckets[n] or {}
			table.insert(buckets[n], p)

			local idx = tonumber(n:match("(%d+)")) or 1
			table.insert(RoundState.Teams[idx], p)

			if p.Character then bindDeath(p) end
			bindRespawnTeleport(p)
		end
	end

	reservePadsFor(buckets)
	teleportAllReserved()

	-- Swap positions task
	task.spawn(function()
		while GameOn.Value do
			task.wait(swapSec)
			if GameOn.Value then
				SwapTeamPositions()
			end
		end
	end)

	GameOn.Value = true
	local startTime = os.clock()

	while GameOn.Value do
		local elapsed = os.clock() - startTime
		local remaining = math.max(0, roundDuration - elapsed)
		Timer.Value = math.ceil(remaining)

		if remaining <= 0 then
			GameOn.Value = false
			break
		end

		if ActivePlayerCount() < MinPlayers then
			GameOn.Value = false
			break
		end

		local aliveTeams, lastI = TeamsAliveCount()
		if aliveTeams <= 1 then
			GameOn.Value = false
			if lastI then
				local winners = {}
				for _, plr in ipairs(RoundState.Teams[lastI]) do
					winners[#winners + 1] = plr
				end
				return { mode = "TEAMS", teamIndex = lastI, winners = winners, text = "Team " .. lastI .. " has won!" }
			end
			return { mode = "TEAMS", teamIndex = nil, winners = {}, text = "No winner." }
		end

		task.wait(0.5)
	end

	return { mode = "TEAMS", teamIndex = nil, winners = {}, text = "Round ended." }
end

local Modes = {
	["FFA MODE"] = function() return ModeFFA(RoundDuration) end,
	["TEAM MODE"] = function() return ModeTeams(SwapSlowSeconds, RoundDuration) end,
	["QUICK SWAP MODE"] = function() return ModeTeams(SwapFastSeconds, RoundDuration) end,
}

-- ============================================================================
-- ROUND RESULTS CALCULATION
-- ============================================================================
local function calculateRoundResults(result, roundId, mapName, modeName)
	local now = os.clock()
	local results = {}

	-- Build leaderboard
	local leaderboard = {}
	for _, plr in ipairs(Participant) do
		if plr.Parent == Players then
			local startTime = RoundStartTime[plr] or now
			local deathTime = RoundDeathTime[plr] or now
			local survived = math.floor(deathTime - startTime)
			local kills = RoundKills[plr] or 0
			local deaths = RoundDeaths[plr] or 0

			table.insert(leaderboard, {
				player = plr,
				name = plr.Name,
				kills = kills,
				deaths = deaths,
				survived = survived,
				isAlive = isAlive(plr)
			})
		end
	end

	-- Sort by: alive first, then kills, then survival time
	table.sort(leaderboard, function(a, b)
		if a.isAlive ~= b.isAlive then return a.isAlive end
		if a.kills ~= b.kills then return a.kills > b.kills end
		return a.survived > b.survived
	end)

	-- Assign placements
	for i, entry in ipairs(leaderboard) do
		entry.placement = i
	end

	-- Calculate rewards and send results
	local REWARDS = {
		Participation = 40,
		SurvivalPer10Sec = 5,
		SurvivalCap = 150,
		Kill = 35,
		Placement = { [1] = 100, [2] = 50, [3] = 25 },
		WinFFA = 150,
		WinTeam = 100,
	}

	for _, entry in ipairs(leaderboard) do
		local plr = entry.player
		if plr and plr.Parent == Players then
			local isWinner = false
			if result.mode == "FFA" and result.winner == plr then
				isWinner = true
			elseif result.mode == "TEAMS" and result.winners then
				for _, wp in ipairs(result.winners) do
					if wp == plr then isWinner = true break end
				end
			end

			local survivalBonus = math.min(REWARDS.SurvivalCap, math.floor(entry.survived / 10) * REWARDS.SurvivalPer10Sec)
			local killBonus = entry.kills * REWARDS.Kill
			local placementBonus = REWARDS.Placement[entry.placement] or 0
			local winBonus = isWinner and (result.mode == "FFA" and REWARDS.WinFFA or REWARDS.WinTeam) or 0

			local totalCoins = REWARDS.Participation + survivalBonus + killBonus + placementBonus + winBonus

			-- Add coins to leaderstats
			local leaderstats = plr:FindFirstChild("leaderstats")
			if leaderstats then
				local coins = leaderstats:FindFirstChild("Coins")
				if coins then
					coins.Value += totalCoins
				end

				if isWinner then
					local wins = leaderstats:FindFirstChild("Wins")
					if wins then
						wins.Value += 1
					end
				end
			end

			-- Build board for client
			local board = {}
			for _, e in ipairs(leaderboard) do
				table.insert(board, {
					name = e.name,
					placement = e.placement,
					kills = e.kills,
					survived = e.survived
				})
			end

			-- Fire results to client
			RoundResultsEvent:FireClient(plr, {
				roundId = roundId,
				mode = modeName,
				map = mapName,
				board = board,
				you = {
					placement = entry.placement,
					kills = entry.kills,
					survived = entry.survived,
					coinsEarned = totalCoins,
					isWinner = isWinner
				},
				breakdown = {
					{ label = "Participation", value = REWARDS.Participation },
					{ label = "Survival", value = survivalBonus },
					{ label = "Kills (" .. entry.kills .. ")", value = killBonus },
					{ label = "Placement (#" .. entry.placement .. ")", value = placementBonus },
					{ label = "Win Bonus", value = winBonus },
				}
			})
		end
	end
end

-- ============================================================================
-- MAIN ROUND LOOP
-- ============================================================================
local function RoundSystem()
	LobbyTeam = LobbyTeam or Teams:FindFirstChild("Lobby")

	if ActivePlayerCount() < MinPlayers then
		say("Waiting for " .. MinPlayers .. " ready players...", 1)
		clear()
		return
	end

	-- Intermission
	for i = Intermission, 0, -1 do
		if ActivePlayerCount() < MinPlayers then break end
		say("Intermission: " .. i, 1)
	end
	clear()
	if ActivePlayerCount() < MinPlayers then return end

	-- Setup voting
	SetupMaps()
	SetupModes()

	-- Voting phase
	if not StartUnifiedVoting() then return end
	if ActivePlayerCount() < MinPlayers then return end

	-- Get results
	local pickedMode = GetHighestMode()
	local pickedMapName = GetHighestMap()

	CurrentMode.Value = pickedMode
	RoundNumber.Value += 1
	local roundId = RoundNumber.Value

	say("Mode: " .. pickedMode .. " | Map: " .. (pickedMapName or "Random"), 1.5)
	clear()

	if not pickedMapName then
		say("No valid map!", 2)
		clear()
		return
	end

	-- Fire loading event to clients for cinematic
	for _, p in ipairs(Players:GetPlayers()) do
		MapLoadingEvent:FireClient(p, {
			action = "StartLoading",
			mapName = pickedMapName,
			totalTime = MapLoadingTime
		})
	end

	-- Load map with progress tracking
	say("Loading Map: " .. pickedMapName, 0)

	local container = loadMap(pickedMapName, function(loaded, total, partCount)
		local progress = math.floor((loaded / math.max(1, total)) * 100)
		for _, p in ipairs(Players:GetPlayers()) do
			MapLoadingEvent:FireClient(p, {
				action = "Progress",
				loaded = loaded,
				total = total,
				partCount = partCount,
				percent = progress
			})
		end
	end)

	if not container then
		say("Map missing!", 2)
		clear()
		for _, p in ipairs(Players:GetPlayers()) do
			MapLoadingEvent:FireClient(p, { action = "EndLoading" })
		end
		return
	end

	-- Build pads
	buildPadsCache(container)

	-- Wait for loading time
	for i = MapLoadingTime, 1, -1 do
		say("Loading Map: " .. pickedMapName .. " (" .. i .. ")", 1)
	end

	-- End loading cinematic
	for _, p in ipairs(Players:GetPlayers()) do
		MapLoadingEvent:FireClient(p, { action = "EndLoading" })
	end

	clear()

	-- Starting countdown
	for i = StartingCountdown, 1, -1 do
		if ActivePlayerCount() < MinPlayers then break end
		say("Starting in " .. i .. "...", 1)
	end
	clear()
	if ActivePlayerCount() < MinPlayers then return end

	-- Start new round
	newRoundToken()

	local result = { text = "Round ended." }
	local ok, err = pcall(function()
		local fn = Modes[pickedMode] or Modes["FFA MODE"]
		result = fn()
	end)

	if not ok then
		warn("[RoundSystem] Round crashed:", err)
		result = { text = "Round crashed. Resetting...", mode = "FFA" }
	end

	-- End round
	GameOn.Value = false
	CurrentMode.Value = " "
	say(result.text, 0)

	-- Calculate and send results
	calculateRoundResults(result, roundId, pickedMapName, pickedMode)

	-- Display results for a few seconds
	task.wait(RoundEndDisplayTime)
	clear()

	-- Send everyone to lobby
	for _, p in ipairs(Players:GetPlayers()) do
		if HasCompletedLoading(p) then
			if LobbyTeam then p.Team = LobbyTeam end
		end
	end

	-- Winners skill lock
	if result.mode == "FFA" and result.winner and result.winner.Character then
		DisableSkills(result.winner.Character, 3)
	elseif result.mode == "TEAMS" then
		for _, plr in ipairs(result.winners or {}) do
			if plr and plr.Character then
				DisableSkills(plr.Character, 3)
			end
		end
	end

	-- Cleanup runtime junk
	RoundRuntime:ClearAllChildren()

	-- Unload map (smooth - just pivots far away)
	unloadCurrentMap()
end

-- ============================================================================
-- INITIAL SETUP
-- ============================================================================
SetupMaps()
SetupModes()

print("[RoundSystem] Initialized successfully")

-- ============================================================================
-- MAIN LOOP
-- ============================================================================
while task.wait(2) do
	RoundSystem()
end
