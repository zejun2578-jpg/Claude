--!nocheck
-- ServerScriptService/RoundSystem.server.lua
-- ============================================================================
-- COMPLETE ROUND SYSTEM WITH PROGRESSIVE MAP LOADING
-- - Parts appear one by one during loading (like Natural Disaster Survival)
-- - Reliable teleportation
-- - Smooth map unloading
-- ============================================================================

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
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

-- BindableEvent from KillTracker (for direct kill reporting)
local KillRegisteredEvent = Remotes:FindFirstChild("KillRegisteredEvent")
if not KillRegisteredEvent then
	KillRegisteredEvent = Instance.new("BindableEvent")
	KillRegisteredEvent.Name = "KillRegisteredEvent"
	KillRegisteredEvent.Parent = Remotes
end

-- ============================================================================
-- SETTINGS VALUES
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
local CurrentMapName = getOrCreateValue(RS, "CurrentMap", "StringValue", "")
local RoundNumber = getOrCreateValue(RS, "RoundNumber", "IntValue", 0)

-- ============================================================================
-- MAP TEMPLATES
-- ============================================================================
local MapsTemplates = ServerStorage:FindFirstChild("Game Maps") or ReplicatedStorage:FindFirstChild("Game Maps")
if not MapsTemplates then
	MapsTemplates = Instance.new("Folder")
	MapsTemplates.Name = "Game Maps"
	MapsTemplates.Parent = ServerStorage
	warn("[RoundSystem] Created empty 'Game Maps' folder - please add maps!")
end

-- ============================================================================
-- WORKSPACE CONTAINERS
-- ============================================================================
local ActiveMapsFolder = workspace:FindFirstChild("Maps") or Instance.new("Folder")
ActiveMapsFolder.Name = "Maps"
ActiveMapsFolder.Parent = workspace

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
-- TUNING
-- ============================================================================
local MinPlayers = 2
local Intermission = 8
local UnifiedVotingTime = 15
local StartingCountdown = 4
local RoundDuration = 180
local SwapSlowSeconds = 10
local SwapFastSeconds = 5
local RoundEndDisplayTime = 6

-- Progressive loading settings
local PARTS_PER_BATCH = 15  -- Parts to show per frame
local BATCH_DELAY = 0.03    -- Delay between batches

-- ============================================================================
-- MAP ANCHOR
-- ============================================================================
local MapAnchorName = "MapSpawn"

-- ============================================================================
-- UTILITY FUNCTIONS
-- ============================================================================
local function IsAFK(plr)
	return plr:GetAttribute("AFK") == true
end

local function HasCompletedLoading(plr)
	return plr:GetAttribute("HasCompletedLoading") == true or plr:GetAttribute("ReadyToPlay") == true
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
		if IsValidParticipant(p) then n += 1 end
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
-- PLAYER SETUP
-- ============================================================================
Players.PlayerAdded:Connect(function(p)
	if p:GetAttribute("ReadyToPlay") == nil then p:SetAttribute("ReadyToPlay", false) end
	if p:GetAttribute("HasCompletedLoading") == nil then p:SetAttribute("HasCompletedLoading", false) end
	EnsureVoteValues(p)
	LoadingTeam = LoadingTeam or Teams:FindFirstChild("Loading")
	if LoadingTeam then p.Team = LoadingTeam end
end)

for _, p in ipairs(Players:GetPlayers()) do
	EnsureVoteValues(p)
end

-- ============================================================================
-- VOTE SYSTEM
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
		if not exists[v.Name] then v:Destroy() end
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
		local imgId = m:GetAttribute("MapImage") or "0"
		out[#out + 1] = { MapName = m.Name, MapImage = tostring(imgId) }
	end
	return out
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
	return pick or GameModes[math.random(1, #GameModes)]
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
	if IsAFK(p) or p.Team == LoadingTeam then return end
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
-- PROGRESSIVE MAP LOADING (Parts appear one by one)
-- ============================================================================
local CurrentMap = nil
local CurrentPads = {}
local UsedPadIndices = {}

local function getAnchorCF()
	local anchor = workspace:FindFirstChild(MapAnchorName)
	if anchor and anchor:IsA("BasePart") then
		return CFrame.new(anchor.Position)
	end
	return CFrame.new(0, 50, 0)
end

local function extractMainModel(container)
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

local function collectAllParts(container)
	local parts = {}
	for _, desc in ipairs(container:GetDescendants()) do
		if desc:IsA("BasePart") then
			table.insert(parts, desc)
		end
	end
	return parts
end

local function unloadCurrentMap()
	if CurrentMap then
		CurrentMap:Destroy()
		CurrentMap = nil
	end
	-- Clear any leftover maps
	for _, child in ipairs(ActiveMapsFolder:GetChildren()) do
		child:Destroy()
	end
end

local function loadMapProgressively(mapName)
	unloadCurrentMap()

	local template = MapsTemplates:FindFirstChild(mapName)
	if not template then return nil, 0 end

	-- Clone the map
	local clone = template:Clone()
	local mainModel = extractMainModel(clone)

	-- Get all parts
	local allParts = collectAllParts(clone)
	local totalParts = #allParts

	-- Store original transparency for each part
	local originalTransparency = {}
	for _, part in ipairs(allParts) do
		originalTransparency[part] = part.Transparency
		part.Transparency = 1 -- Start invisible
	end

	-- Calculate map offset to position at anchor
	local anchorCF = getAnchorCF()
	if mainModel then
		-- Find the map's current center
		local minBound = Vector3.new(math.huge, math.huge, math.huge)
		local maxBound = Vector3.new(-math.huge, -math.huge, -math.huge)

		for _, part in ipairs(allParts) do
			local pos = part.Position
			minBound = Vector3.new(math.min(minBound.X, pos.X), math.min(minBound.Y, pos.Y), math.min(minBound.Z, pos.Z))
			maxBound = Vector3.new(math.max(maxBound.X, pos.X), math.max(maxBound.Y, pos.Y), math.max(maxBound.Z, pos.Z))
		end

		local mapCenter = (minBound + maxBound) / 2
		local offset = anchorCF.Position - Vector3.new(mapCenter.X, minBound.Y, mapCenter.Z)

		-- Move all parts
		for _, part in ipairs(allParts) do
			part.Position = part.Position + offset
		end
	end

	-- Parent the map
	clone.Parent = ActiveMapsFolder
	CurrentMap = clone
	CurrentMapName.Value = mapName

	-- Fire start event to clients
	for _, p in ipairs(Players:GetPlayers()) do
		MapLoadingEvent:FireClient(p, {
			action = "StartLoading",
			mapName = mapName,
			totalParts = totalParts
		})
	end

	-- Progressively show parts
	local loadedCount = 0
	local batchCount = 0

	for i, part in ipairs(allParts) do
		-- Make part visible
		part.Transparency = originalTransparency[part]
		loadedCount += 1
		batchCount += 1

		-- Send progress update
		if batchCount >= PARTS_PER_BATCH then
			batchCount = 0
			for _, p in ipairs(Players:GetPlayers()) do
				MapLoadingEvent:FireClient(p, {
					action = "Progress",
					loaded = loadedCount,
					total = totalParts
				})
			end
			task.wait(BATCH_DELAY)
		end
	end

	-- Final update
	for _, p in ipairs(Players:GetPlayers()) do
		MapLoadingEvent:FireClient(p, {
			action = "Progress",
			loaded = totalParts,
			total = totalParts
		})
	end

	task.wait(0.5)

	-- End loading
	for _, p in ipairs(Players:GetPlayers()) do
		MapLoadingEvent:FireClient(p, { action = "EndLoading" })
	end

	return clone, totalParts
end

-- ============================================================================
-- SPAWN PAD CACHE
-- ============================================================================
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
		warn("[RoundSystem] No Spawns folder found in map!")
		return
	end

	local pads = {}
	for _, node in ipairs(spawns:GetChildren()) do
		local num = tonumber((node.Name or ""):match("#(%d+)"))
		if num then
			local p = firstBasePart(node)
			if p then pads[num] = p end
		end
	end

	local keys = {}
	for k in pairs(pads) do keys[#keys + 1] = k end
	table.sort(keys)

	for _, k in ipairs(keys) do
		CurrentPads[#CurrentPads + 1] = pads[k]
	end

	print("[RoundSystem] Found", #CurrentPads, "spawn pads")
end

-- ============================================================================
-- RELIABLE TELEPORTATION
-- ============================================================================
local function waitForCharacter(plr, timeout)
	timeout = timeout or 10
	local start = os.clock()
	while os.clock() - start < timeout do
		local char = plr.Character
		if char then
			local hrp = char:FindFirstChild("HumanoidRootPart")
			local hum = char:FindFirstChildOfClass("Humanoid")
			if hrp and hum and hum.Health > 0 then
				return char, hrp, hum
			end
		end
		task.wait(0.1)
	end
	return nil
end

local function teleportPlayer(plr, targetCFrame)
	local char, hrp, hum = waitForCharacter(plr, 10)
	if not (char and hrp) then
		warn("[RoundSystem] Could not teleport", plr.Name, "- no character")
		return false
	end

	-- Disable physics temporarily
	hrp.Anchored = true
	hrp.AssemblyLinearVelocity = Vector3.zero
	hrp.AssemblyAngularVelocity = Vector3.zero

	-- Wait a frame
	RunService.Heartbeat:Wait()

	-- Set position
	hrp.CFrame = targetCFrame

	-- Wait another frame
	RunService.Heartbeat:Wait()

	-- Re-enable physics
	hrp.Anchored = false

	return true
end

local function teleportPlayerToPad(plr, pad)
	if not pad then return false end

	local padHeight = (pad.Size and pad.Size.Y or 2) / 2
	local targetCF = pad.CFrame * CFrame.new(0, padHeight + 5, 0)

	return teleportPlayer(plr, targetCF)
end

-- ============================================================================
-- ROUND STATE
-- ============================================================================
local currentRoundId = 0
local perRoundConns = {}
local Participant = {}
local PlayerPadIndex = {}
local RoundKills = {}
local RoundDeaths = {}
local RoundStartTime = {}
local RoundDeathTime = {}

local RoundState = {
	mode = "FFA",
	FFA = {},
	Teams = { [1] = {}, [2] = {}, [3] = {}, [4] = {} },
	conns = {}
}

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

local function setTeamReliable(plr, team)
	if not team then return false end
	for _ = 1, 5 do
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
		idx = (idx % 4) + 1
	end
end

local function assignFFA()
	FFATeam.Parent = Teams
	for _, p in ipairs(Participant) do
		setTeamReliable(p, FFATeam)
	end
end

local function reservePadsFor(playerList)
	PlayerPadIndex = {}
	UsedPadIndices = {}

	if #CurrentPads == 0 then return end

	local availablePads = {}
	for i = 1, #CurrentPads do
		availablePads[i] = i
	end
	shuffle(availablePads)

	for i, p in ipairs(playerList) do
		local padIdx = availablePads[((i - 1) % #availablePads) + 1]
		PlayerPadIndex[p] = padIdx
		if i <= #availablePads then
			UsedPadIndices[padIdx] = p
		end
	end
end

local function teleportAllPlayers()
	for _, p in ipairs(Participant) do
		local idx = PlayerPadIndex[p]
		local pad = idx and CurrentPads[idx]
		if pad then
			teleportPlayerToPad(p, pad)
		end
	end
end

local function getUnusedPadIndex()
	for i = 1, #CurrentPads do
		if not UsedPadIndices[i] then return i end
	end
	return math.random(1, math.max(1, #CurrentPads))
end

-- ============================================================================
-- KILL TRACKING
-- ============================================================================
local function trackKill(killer, victim)
	if not GameOn.Value then return end
	if killer and killer ~= victim then
		-- Prevent double-counting (check if already tracked this frame)
		local killKey = tostring(killer.UserId) .. "_" .. tostring(victim and victim.UserId or 0)
		if not _G.RecentKills then _G.RecentKills = {} end
		if _G.RecentKills[killKey] and (os.clock() - _G.RecentKills[killKey]) < 1 then
			return -- Already tracked this kill recently
		end
		_G.RecentKills[killKey] = os.clock()

		RoundKills[killer] = (RoundKills[killer] or 0) + 1
		print("[RoundSystem] Kill tracked:", killer.Name, "->", victim and victim.Name or "?", "| Total:", RoundKills[killer])

		for _, p in ipairs(Players:GetPlayers()) do
			KillFeedEvent:FireClient(p, {
				killer = killer.Name,
				victim = victim and victim.Name or "Unknown",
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

-- Listen to KillRegisteredEvent from KillTracker (backup method)
KillRegisteredEvent.Event:Connect(function(killerPlayer, victimPlayer)
	if not GameOn.Value then return end
	if killerPlayer and victimPlayer and killerPlayer ~= victimPlayer then
		trackKill(killerPlayer, victimPlayer)
	end
end)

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
		-- Track death time (kills are tracked via KillRegisteredEvent from KillTracker)
		if not RoundDeathTime[plr] then
			RoundDeathTime[plr] = os.clock()
		end
		RoundDeaths[plr] = (RoundDeaths[plr] or 0) + 1

		-- Also check creator tag as backup (in case KillTracker didn't fire)
		local creatorTag = hum:FindFirstChild("creator")
		if creatorTag and creatorTag:IsA("ObjectValue") and creatorTag.Value then
			local killer = creatorTag.Value
			if killer and killer ~= plr then
				trackKill(killer, plr)
			end
		end

		-- Remove from round state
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
		if padIdx then UsedPadIndices[padIdx] = nil end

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

		task.wait(0.3)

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

-- ============================================================================
-- GAME MODES
-- ============================================================================
local function FFAAliveCount()
	local c, last = 0, nil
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
	local aliveTeams, lastI = 0, nil
	for i = 1, 4 do
		for idx = #RoundState.Teams[i], 1, -1 do
			local plr = RoundState.Teams[i][idx]
			if not (plr.Parent == Players and isAlive(plr)) then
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
				if hrp then pos[i][#pos[i] + 1] = hrp.CFrame end
			end
		end
	end

	for i = 1, 4 do
		local nextI = (i % 4) + 1
		for j, p in ipairs(RoundState.Teams[i]) do
			if p.Parent == Players and isAlive(p) then
				local hrp = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
				local dest = pos[nextI][j]
				if hrp and dest then hrp.CFrame = dest end
			end
		end
	end
end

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

	reservePadsFor(Participant)
	teleportAllPlayers()

	GameOn.Value = true
	local startTime = os.clock()

	while GameOn.Value do
		local elapsed = os.clock() - startTime
		local remaining = math.max(0, roundDuration - elapsed)
		Timer.Value = math.ceil(remaining)

		if remaining <= 0 or ActivePlayerCount() < MinPlayers then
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

	-- Find player with most kills
	local bestKills, winner = -1, nil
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
	return { mode = "FFA", winner = nil, text = "Round ended." }
end

local function ModeTeams(swapSec, roundDuration)
	clearRoundState()
	RoundState.mode = "TEAMS"

	lockParticipants()
	assignTeamsRoundRobin()

	for _, p in ipairs(Participant) do
		if IsValidParticipant(p) then
			local n = (p.Team and p.Team.Name) or "Team 1"
			local idx = tonumber(n:match("(%d+)")) or 1
			table.insert(RoundState.Teams[idx], p)
			if p.Character then bindDeath(p) end
			bindRespawnTeleport(p)
		end
	end

	reservePadsFor(Participant)
	teleportAllPlayers()

	task.spawn(function()
		while GameOn.Value do
			task.wait(swapSec)
			if GameOn.Value then SwapTeamPositions() end
		end
	end)

	GameOn.Value = true
	local startTime = os.clock()

	while GameOn.Value do
		local elapsed = os.clock() - startTime
		local remaining = math.max(0, roundDuration - elapsed)
		Timer.Value = math.ceil(remaining)

		if remaining <= 0 or ActivePlayerCount() < MinPlayers then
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
-- ROUND RESULTS
-- ============================================================================
local function calculateRoundResults(result, roundId, mapName, modeName)
	local now = os.clock()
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

	table.sort(leaderboard, function(a, b)
		if a.isAlive ~= b.isAlive then return a.isAlive end
		if a.kills ~= b.kills then return a.kills > b.kills end
		return a.survived > b.survived
	end)

	for i, entry in ipairs(leaderboard) do
		entry.placement = i
	end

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

			local leaderstats = plr:FindFirstChild("leaderstats")
			if leaderstats then
				local coins = leaderstats:FindFirstChild("Coins")
				if coins then coins.Value += totalCoins end
				if isWinner then
					local wins = leaderstats:FindFirstChild("Wins")
					if wins then wins.Value += 1 end
				end
			end

			local board = {}
			for _, e in ipairs(leaderboard) do
				table.insert(board, {
					name = e.name,
					placement = e.placement,
					kills = e.kills,
					survived = e.survived
				})
			end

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

	for i = Intermission, 0, -1 do
		if ActivePlayerCount() < MinPlayers then break end
		say("Intermission: " .. i, 1)
	end
	clear()
	if ActivePlayerCount() < MinPlayers then return end

	SetupMaps()
	SetupModes()

	if not StartUnifiedVoting() then return end
	if ActivePlayerCount() < MinPlayers then return end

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

	say("Loading Map...", 0)

	-- Load map progressively
	local container, totalParts = loadMapProgressively(pickedMapName)

	if not container then
		say("Map missing!", 2)
		clear()
		return
	end

	buildPadsCache(container)

	task.wait(1)
	clear()

	for i = StartingCountdown, 1, -1 do
		if ActivePlayerCount() < MinPlayers then break end
		say("Starting in " .. i .. "...", 1)
	end
	clear()
	if ActivePlayerCount() < MinPlayers then return end

	newRoundToken()

	local result = { text = "Round ended." }
	local ok, err = pcall(function()
		local fn = Modes[pickedMode] or Modes["FFA MODE"]
		result = fn()
	end)

	if not ok then
		warn("[RoundSystem] Round crashed:", err)
		result = { text = "Round crashed.", mode = "FFA" }
	end

	GameOn.Value = false
	CurrentMode.Value = ""
	say(result.text, 0)

	-- Reset gravity (in case chaos events changed it)
	workspace.Gravity = 196.2

	-- Cleanup chaos effects via remote
	local chaosCleanup = Remotes:FindFirstChild("ChaosEvent")
	if chaosCleanup then
		for _, p in ipairs(Players:GetPlayers()) do
			chaosCleanup:FireClient(p, { event = "Cleanup" })
		end
	end

	calculateRoundResults(result, roundId, pickedMapName, pickedMode)

	task.wait(RoundEndDisplayTime)
	clear()

	for _, p in ipairs(Players:GetPlayers()) do
		if HasCompletedLoading(p) then
			if LobbyTeam then p.Team = LobbyTeam end
		end
	end

	RoundRuntime:ClearAllChildren()
	unloadCurrentMap()
end

-- ============================================================================
-- INITIALIZATION
-- ============================================================================
SetupMaps()
SetupModes()
print("[RoundSystem] Initialized")

while task.wait(2) do
	RoundSystem()
end
