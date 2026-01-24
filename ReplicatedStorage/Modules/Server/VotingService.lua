--[[
    VotingService.lua
    Manages map and mode voting with live sync

    Features:
    - Live vote count sync to all clients
    - Vote lock in last N seconds
    - AFK auto-vote
    - Anti-exploit cooldowns
    - Chaos forecast display
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Modules = ReplicatedStorage:WaitForChild("Modules", 10)
local Config = require(Modules:WaitForChild("Config"))
local RoundState = require(Modules:WaitForChild("RoundState"))
local Signal = require(Modules:WaitForChild("Signal"))

local VotingService = {}

--------------------------------------------------------------------------------
-- SIGNALS
--------------------------------------------------------------------------------
VotingService.VotingStarted = Signal.new()
VotingService.VotingEnded = Signal.new()
VotingService.VoteReceived = Signal.new()
VotingService.VoteLocked = Signal.new()

--------------------------------------------------------------------------------
-- STATE
--------------------------------------------------------------------------------
local state = {
    isVoting = false,
    isLocked = false,
    timeRemaining = 0,
    startTime = 0,

    -- Vote options
    availableMaps = {},
    availableModes = {},

    -- Vote counts
    mapVotes = {},      -- [mapName] = count
    modeVotes = {},     -- [modeName] = count

    -- Player votes
    playerMapVotes = {},    -- [player] = mapName
    playerModeVotes = {},   -- [player] = modeName

    -- Anti-exploit
    lastVoteTime = {},      -- [player] = timestamp
    voteCooldown = 0.5,     -- Seconds between votes

    -- Remote
    VotingEvent = nil,
}

--------------------------------------------------------------------------------
-- REMOTE SETUP
--------------------------------------------------------------------------------

local function setupRemote()
    local Remotes = ReplicatedStorage:FindFirstChild("Remotes")
    if not Remotes then
        Remotes = Instance.new("Folder")
        Remotes.Name = "Remotes"
        Remotes.Parent = ReplicatedStorage
    end

    state.VotingEvent = Remotes:FindFirstChild("VotingEvent")
    if not state.VotingEvent then
        state.VotingEvent = Instance.new("RemoteEvent")
        state.VotingEvent.Name = "VotingEvent"
        state.VotingEvent.Parent = Remotes
    end

    -- Handle incoming votes
    state.VotingEvent.OnServerEvent:Connect(function(player, data)
        if not data or typeof(data) ~= "table" then return end

        if data.action == RoundState.VoteAction.CastVote then
            VotingService.CastVote(player, data.voteType, data.choice)
        elseif data.action == RoundState.VoteAction.RequestState then
            VotingService.SendStateToPlayer(player)
        end
    end)
end

--------------------------------------------------------------------------------
-- UTILITIES
--------------------------------------------------------------------------------

local function isValidVoter(player)
    if not player or not player.Parent then return false end
    if player:GetAttribute("AFK") == true then return false end
    if player:GetAttribute("HasCompletedLoading") ~= true and
       player:GetAttribute("ReadyToPlay") ~= true then
        return false
    end
    return true
end

local function getValidVoters()
    local voters = {}
    for _, player in ipairs(Players:GetPlayers()) do
        if isValidVoter(player) then
            table.insert(voters, player)
        end
    end
    return voters
end

local function sendToAll(action, data)
    if state.VotingEvent then
        state.VotingEvent:FireAllClients({
            action = action,
            data = data,
        })
    end
end

local function sendToPlayer(player, action, data)
    if state.VotingEvent and player and player.Parent then
        state.VotingEvent:FireClient(player, {
            action = action,
            data = data,
        })
    end
end

--------------------------------------------------------------------------------
-- VOTE STATE BROADCAST
--------------------------------------------------------------------------------

local function buildVoteState()
    local mapsData = {}
    for _, map in ipairs(state.availableMaps) do
        table.insert(mapsData, {
            name = map.Name,
            displayName = map.DisplayName,
            image = map.Image,
            description = map.Description,
            votes = state.mapVotes[map.Name] or 0,
        })
    end

    local modesData = {}
    for _, mode in ipairs(state.availableModes) do
        table.insert(modesData, {
            name = mode.Name,
            displayName = mode.DisplayName,
            description = mode.Description,
            icon = mode.Icon,
            votes = state.modeVotes[mode.Name] or 0,
        })
    end

    return {
        isVoting = state.isVoting,
        isLocked = state.isLocked,
        timeRemaining = state.timeRemaining,
        maps = mapsData,
        modes = modesData,
        totalVoters = #getValidVoters(),
    }
end

local function broadcastVoteUpdate()
    sendToAll(RoundState.VoteAction.VoteUpdate, buildVoteState())
end

function VotingService.SendStateToPlayer(player)
    if not state.isVoting then return end

    local voteState = buildVoteState()

    -- Add player's current votes
    voteState.myMapVote = state.playerMapVotes[player]
    voteState.myModeVote = state.playerModeVotes[player]

    sendToPlayer(player, RoundState.VoteAction.VoteUpdate, voteState)
end

--------------------------------------------------------------------------------
-- VOTING LOGIC
--------------------------------------------------------------------------------

function VotingService.CastVote(player, voteType, choice)
    -- Validate
    if not state.isVoting then return false, "Voting not active" end
    if state.isLocked then return false, "Votes are locked" end
    if not isValidVoter(player) then return false, "Not a valid voter" end

    -- Anti-exploit cooldown
    local now = tick()
    if state.lastVoteTime[player] and (now - state.lastVoteTime[player]) < state.voteCooldown then
        return false, "Voting too fast"
    end
    state.lastVoteTime[player] = now

    if voteType == "map" then
        -- Validate map choice
        local validMap = false
        for _, map in ipairs(state.availableMaps) do
            if map.Name == choice then
                validMap = true
                break
            end
        end

        if not validMap then return false, "Invalid map" end

        -- Remove previous vote
        local previousVote = state.playerMapVotes[player]
        if previousVote and state.mapVotes[previousVote] then
            state.mapVotes[previousVote] = math.max(0, state.mapVotes[previousVote] - 1)
        end

        -- Add new vote
        state.playerMapVotes[player] = choice
        state.mapVotes[choice] = (state.mapVotes[choice] or 0) + 1

        VotingService.VoteReceived:Fire(player, "map", choice)

    elseif voteType == "mode" then
        -- Validate mode choice
        local validMode = false
        for _, mode in ipairs(state.availableModes) do
            if mode.Name == choice then
                validMode = true
                break
            end
        end

        if not validMode then return false, "Invalid mode" end

        -- Remove previous vote
        local previousVote = state.playerModeVotes[player]
        if previousVote and state.modeVotes[previousVote] then
            state.modeVotes[previousVote] = math.max(0, state.modeVotes[previousVote] - 1)
        end

        -- Add new vote
        state.playerModeVotes[player] = choice
        state.modeVotes[choice] = (state.modeVotes[choice] or 0) + 1

        VotingService.VoteReceived:Fire(player, "mode", choice)
    else
        return false, "Invalid vote type"
    end

    -- Broadcast update
    broadcastVoteUpdate()

    -- Send confirmation to voter
    sendToPlayer(player, RoundState.VoteAction.PlayerVoted, {
        voteType = voteType,
        choice = choice,
    })

    return true
end

--------------------------------------------------------------------------------
-- AFK AUTO-VOTE
--------------------------------------------------------------------------------

local function autoVoteAFK()
    -- Find current leaders
    local topMap, topMapVotes = nil, 0
    for mapName, votes in pairs(state.mapVotes) do
        if votes > topMapVotes then
            topMapVotes = votes
            topMap = mapName
        end
    end

    local topMode, topModeVotes = nil, 0
    for modeName, votes in pairs(state.modeVotes) do
        if votes > topModeVotes then
            topModeVotes = votes
            topMode = modeName
        end
    end

    -- Auto-vote for players who haven't voted
    for _, player in ipairs(getValidVoters()) do
        -- Map vote
        if not state.playerMapVotes[player] then
            local choice = topMap
            if not choice and #state.availableMaps > 0 then
                choice = state.availableMaps[math.random(1, #state.availableMaps)].Name
            end
            if choice then
                state.playerMapVotes[player] = choice
                state.mapVotes[choice] = (state.mapVotes[choice] or 0) + 1
            end
        end

        -- Mode vote
        if not state.playerModeVotes[player] then
            local choice = topMode
            if not choice and #state.availableModes > 0 then
                choice = state.availableModes[math.random(1, #state.availableModes)].Name
            end
            if choice then
                state.playerModeVotes[player] = choice
                state.modeVotes[choice] = (state.modeVotes[choice] or 0) + 1
            end
        end
    end
end

--------------------------------------------------------------------------------
-- VOTING FLOW
--------------------------------------------------------------------------------

function VotingService.StartVoting(duration)
    duration = duration or Config.Timings.VotingDuration

    -- Check player count
    if #getValidVoters() < Config.Timings.MinPlayers then
        return false
    end

    -- Reset state
    state.isVoting = true
    state.isLocked = false
    state.timeRemaining = duration
    state.startTime = tick()

    state.mapVotes = {}
    state.modeVotes = {}
    state.playerMapVotes = {}
    state.playerModeVotes = {}
    state.lastVoteTime = {}

    -- Get available options
    state.availableMaps = Config.GetRandomMapsForVoting(4)
    state.availableModes = Config.GetEnabledModes()

    -- Initialize vote counts
    for _, map in ipairs(state.availableMaps) do
        state.mapVotes[map.Name] = 0
    end
    for _, mode in ipairs(state.availableModes) do
        state.modeVotes[mode.Name] = 0
    end

    -- Notify clients
    sendToAll(RoundState.VoteAction.StartVoting, buildVoteState())

    VotingService.VotingStarted:Fire()

    print("[VotingService] Voting started for", duration, "seconds")

    -- Timer loop
    for i = duration, 0, -1 do
        state.timeRemaining = i

        -- Check if still have enough players
        if #getValidVoters() < Config.Timings.MinPlayers then
            VotingService.EndVoting(true)
            return false
        end

        -- Lock votes in last N seconds
        if i <= Config.Timings.VoteLockTime and not state.isLocked then
            state.isLocked = true
            autoVoteAFK() -- Auto-vote for non-voters

            sendToAll(RoundState.VoteAction.VoteLocked, {
                timeRemaining = i,
            })

            VotingService.VoteLocked:Fire()
            print("[VotingService] Votes locked!")
        end

        -- Broadcast timer update
        broadcastVoteUpdate()

        task.wait(1)
    end

    VotingService.EndVoting(false)
    return true
end

function VotingService.EndVoting(cancelled)
    if not state.isVoting then return end

    state.isVoting = false

    -- Get results
    local selectedMode, selectedMap = VotingService.GetResults()

    -- Notify clients
    sendToAll(RoundState.VoteAction.VoteResult, {
        cancelled = cancelled or false,
        selectedMode = selectedMode,
        selectedMap = selectedMap,
        finalMapVotes = state.mapVotes,
        finalModeVotes = state.modeVotes,
    })

    VotingService.VotingEnded:Fire(selectedMode, selectedMap)

    print("[VotingService] Voting ended. Mode:", selectedMode, "Map:", selectedMap)
end

function VotingService.GetResults()
    -- Find highest voted map
    local topMap, topMapVotes = nil, -1
    for mapName, votes in pairs(state.mapVotes) do
        if votes > topMapVotes then
            topMapVotes = votes
            topMap = mapName
        elseif votes == topMapVotes and topMap then
            -- Tie-breaker: random
            if math.random() > 0.5 then
                topMap = mapName
            end
        end
    end

    -- Find highest voted mode
    local topMode, topModeVotes = nil, -1
    for modeName, votes in pairs(state.modeVotes) do
        if votes > topModeVotes then
            topModeVotes = votes
            topMode = modeName
        elseif votes == topModeVotes and topMode then
            -- Tie-breaker: random
            if math.random() > 0.5 then
                topMode = modeName
            end
        end
    end

    -- Fallback to random if no votes
    if not topMap and #state.availableMaps > 0 then
        topMap = state.availableMaps[math.random(1, #state.availableMaps)].Name
    end

    if not topMode and #state.availableModes > 0 then
        topMode = state.availableModes[math.random(1, #state.availableModes)].Name
    end

    return topMode, topMap
end

--------------------------------------------------------------------------------
-- PLAYER EVENTS
--------------------------------------------------------------------------------

local function onPlayerRemoving(player)
    if not state.isVoting then return end

    -- Remove their votes
    local mapVote = state.playerMapVotes[player]
    if mapVote and state.mapVotes[mapVote] then
        state.mapVotes[mapVote] = math.max(0, state.mapVotes[mapVote] - 1)
    end

    local modeVote = state.playerModeVotes[player]
    if modeVote and state.modeVotes[modeVote] then
        state.modeVotes[modeVote] = math.max(0, state.modeVotes[modeVote] - 1)
    end

    state.playerMapVotes[player] = nil
    state.playerModeVotes[player] = nil
    state.lastVoteTime[player] = nil

    broadcastVoteUpdate()
end

--------------------------------------------------------------------------------
-- PUBLIC API
--------------------------------------------------------------------------------

function VotingService.Initialize()
    setupRemote()

    Players.PlayerRemoving:Connect(onPlayerRemoving)

    print("[VotingService] Initialized!")
end

function VotingService.IsVotingActive()
    return state.isVoting
end

function VotingService.IsLocked()
    return state.isLocked
end

function VotingService.GetTimeRemaining()
    return state.timeRemaining
end

function VotingService.GetCurrentVotes()
    return {
        maps = state.mapVotes,
        modes = state.modeVotes,
    }
end

function VotingService.GetPlayerVote(player)
    return {
        map = state.playerMapVotes[player],
        mode = state.playerModeVotes[player],
    }
end

-- Force a specific result (admin/debug)
function VotingService.ForceResult(modeName, mapName)
    if modeName then
        state.modeVotes = {}
        state.modeVotes[modeName] = 999
    end
    if mapName then
        state.mapVotes = {}
        state.mapVotes[mapName] = 999
    end
end

return VotingService
