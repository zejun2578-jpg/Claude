--[[
    VotingService.lua (SERVER)
    Manages voting for maps and modes
    Features: Re-voting, spam prevention, vote lock, AFK auto-vote
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local Config = require(ReplicatedStorage.Modules.Config)
local Signal = require(ReplicatedStorage.Modules.Util.Signal)

local VotingService = {}
VotingService.VoteChanged = Signal.new()

-- Private state
local votingData = {
    mapVotes = {}, -- {[mapName] = {count = 0, voters = {[userId] = true}}}
    modeVotes = {}, -- {[modeName] = {count = 0, voters = {[userId] = true}}}
    votingOpen = false,
    voteLocked = false,
    lastVoteTime = {}, -- {[userId] = tick()}
}

-- Initialize vote data for all maps and modes
local function initializeVoteData()
    votingData.mapVotes = {}
    votingData.modeVotes = {}

    for _, map in ipairs(Config.Maps) do
        votingData.mapVotes[map.Name] = {
            count = 0,
            voters = {}
        }
    end

    for _, mode in ipairs(Config.GetEnabledModes()) do
        votingData.modeVotes[mode.Name] = {
            count = 0,
            voters = {}
        }
    end
end

-- Remove player's previous vote
local function removePreviousVote(userId, voteType)
    local voteTable = voteType == "map" and votingData.mapVotes or votingData.modeVotes

    for name, voteData in pairs(voteTable) do
        if voteData.voters[userId] then
            voteData.voters[userId] = nil
            voteData.count = math.max(0, voteData.count - 1)
        end
    end
end

-- Add vote for player
local function addVote(userId, voteType, choice)
    local voteTable = voteType == "map" and votingData.mapVotes or votingData.modeVotes

    if not voteTable[choice] then
        warn("[VotingService] Invalid choice:", choice)
        return false
    end

    -- Remove previous vote
    removePreviousVote(userId, voteType)

    -- Add new vote
    voteTable[choice].voters[userId] = true
    voteTable[choice].count = voteTable[choice].count + 1

    return true
end

-- Check spam prevention
local function canVote(userId)
    local lastTime = votingData.lastVoteTime[userId]
    if not lastTime then return true end

    local timeSince = tick() - lastTime
    return timeSince >= Config.Voting.VoteCooldown
end

-- Get vote results (for broadcasting to clients)
function VotingService.GetVoteResults()
    local mapResults = {}
    local modeResults = {}

    for name, data in pairs(votingData.mapVotes) do
        mapResults[name] = data.count
    end

    for name, data in pairs(votingData.modeVotes) do
        modeResults[name] = data.count
    end

    return {
        mapVotes = mapResults,
        modeVotes = modeResults,
        votingOpen = votingData.votingOpen,
        voteLocked = votingData.voteLocked,
    }
end

-- Get winning choices
function VotingService.GetWinners()
    local winningMap = nil
    local winningMode = nil
    local maxMapVotes = 0
    local maxModeVotes = 0

    -- Find map with most votes
    for name, data in pairs(votingData.mapVotes) do
        if data.count > maxMapVotes then
            maxMapVotes = data.count
            winningMap = name
        elseif data.count == maxMapVotes and maxMapVotes > 0 then
            -- Tie: random pick
            if math.random() > 0.5 then
                winningMap = name
            end
        end
    end

    -- Find mode with most votes
    for name, data in pairs(votingData.modeVotes) do
        if data.count > maxModeVotes then
            maxModeVotes = data.count
            winningMode = name
        elseif data.count == maxModeVotes and maxModeVotes > 0 then
            -- Tie: random pick
            if math.random() > 0.5 then
                winningMode = name
            end
        end
    end

    -- Fallback to random if no votes
    if not winningMap then
        winningMap = Config.GetRandomMap().Name
    end
    if not winningMode then
        winningMode = Config.GetRandomMode().Name
    end

    return winningMap, winningMode
end

-- Handle AFK players (auto-vote to current leader or random)
function VotingService.HandleAFKVotes()
    if not Config.Voting.AFKAutoVote then return end

    for _, player in ipairs(Players:GetPlayers()) do
        local userId = player.UserId

        -- Check if player hasn't voted for map
        local hasMapVote = false
        for _, data in pairs(votingData.mapVotes) do
            if data.voters[userId] then
                hasMapVote = true
                break
            end
        end

        if not hasMapVote then
            -- Auto-vote for random map
            local randomMap = Config.Maps[math.random(1, #Config.Maps)]
            addVote(userId, "map", randomMap.Name)
        end

        -- Check if player hasn't voted for mode
        local hasModeVote = false
        for _, data in pairs(votingData.modeVotes) do
            if data.voters[userId] then
                hasModeVote = true
                break
            end
        end

        if not hasModeVote then
            -- Auto-vote for random mode
            local modes = Config.GetEnabledModes()
            local randomMode = modes[math.random(1, #modes)]
            addVote(userId, "mode", randomMode.Name)
        end
    end
end

-- Start voting phase
function VotingService.StartVoting()
    initializeVoteData()
    votingData.votingOpen = true
    votingData.voteLocked = false
    votingData.lastVoteTime = {}

    print("[VotingService] Voting started")
end

-- Lock voting (last 3 seconds)
function VotingService.LockVoting()
    votingData.voteLocked = true
    print("[VotingService] Voting locked")
end

-- End voting phase
function VotingService.EndVoting()
    VotingService.HandleAFKVotes()
    votingData.votingOpen = false
    votingData.voteLocked = true

    local winningMap, winningMode = VotingService.GetWinners()
    print("[VotingService] Voting ended - Map:", winningMap, "Mode:", winningMode)

    return winningMap, winningMode
end

-- Handle player vote (called from RemoteEvent)
function VotingService.ProcessVote(player, voteType, choice)
    local userId = player.UserId

    -- Validation
    if not votingData.votingOpen then
        warn("[VotingService] Voting is not open")
        return false
    end

    if votingData.voteLocked then
        warn("[VotingService] Voting is locked")
        return false
    end

    if not canVote(userId) then
        warn("[VotingService] Player voting too fast:", player.Name)
        return false
    end

    if voteType ~= "map" and voteType ~= "mode" then
        warn("[VotingService] Invalid vote type:", voteType)
        return false
    end

    -- Process vote
    local success = addVote(userId, voteType, choice)

    if success then
        votingData.lastVoteTime[userId] = tick()
        VotingService.VoteChanged:Fire()
        print("[VotingService]", player.Name, "voted for", voteType, ":", choice)
    end

    return success
end

-- Get current vote status (for debugging)
function VotingService.GetStatus()
    return {
        votingOpen = votingData.votingOpen,
        voteLocked = votingData.voteLocked,
        mapVotes = votingData.mapVotes,
        modeVotes = votingData.modeVotes,
    }
end

return VotingService
