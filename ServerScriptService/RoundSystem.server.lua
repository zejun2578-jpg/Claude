--[[
    RoundSystem.server.lua
    Main server bootstrapper for Trade Fate round system
    Initializes all services and connects remote events
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

-- Create folder structure if it doesn't exist
local function ensureFolder(parent, name)
    local folder = parent:FindFirstChild(name)
    if not folder then
        folder = Instance.new("Folder")
        folder.Name = name
        folder.Parent = parent
    end
    return folder
end

local function ensureRemoteEvent(parent, name)
    local remote = parent:FindFirstChild(name)
    if not remote then
        remote = Instance.new("RemoteEvent")
        remote.Name = name
        remote.Parent = parent
    end
    return remote
end

-- Setup folder structure
local remotesFolder = ensureFolder(ReplicatedStorage, "Remotes")
local votingEvent = ensureRemoteEvent(remotesFolder, "VotingEvent")
local roundEvent = ensureRemoteEvent(remotesFolder, "RoundEvent")
local chaosEvent = ensureRemoteEvent(remotesFolder, "ChaosEvent")

print("[RoundSystem] Remote events created")

-- Require services
local RoundService = require(ReplicatedStorage.Modules.Server.RoundService)
local VotingService = require(ReplicatedStorage.Modules.Server.VotingService)
local MapService = require(ReplicatedStorage.Modules.Server.MapService)
local ChaosService = require(ReplicatedStorage.Modules.Server.ChaosService)

print("[RoundSystem] Services loaded")

-- Initialize chaos service
ChaosService.Initialize()

-- Connect VotingService events
VotingService.VoteChanged:Connect(function()
    -- Broadcast vote update to all clients
    local voteResults = VotingService.GetVoteResults()
    votingEvent:FireAllClients({
        action = "update",
        mapVotes = voteResults.mapVotes,
        modeVotes = voteResults.modeVotes,
        votingOpen = voteResults.votingOpen,
        voteLocked = voteResults.voteLocked,
    })
end)

-- Handle voting from clients
votingEvent.OnServerEvent:Connect(function(player, data)
    if not data or type(data) ~= "table" then return end

    if data.action == "vote" then
        local success = VotingService.ProcessVote(player, data.voteType, data.choice)

        if success then
            -- Broadcast updated votes
            local voteResults = VotingService.GetVoteResults()
            votingEvent:FireAllClients({
                action = "update",
                mapVotes = voteResults.mapVotes,
                modeVotes = voteResults.modeVotes,
                votingOpen = voteResults.votingOpen,
                voteLocked = voteResults.voteLocked,
            })
        end
    elseif data.action == "request" then
        -- Client requesting current vote state
        local voteResults = VotingService.GetVoteResults()
        votingEvent:FireClient(player, {
            action = "update",
            mapVotes = voteResults.mapVotes,
            modeVotes = voteResults.modeVotes,
            votingOpen = voteResults.votingOpen,
            voteLocked = voteResults.voteLocked,
        })
    end
end)

-- Connect RoundService events
RoundService.StateChanged:Connect(function(newState)
    -- Broadcast state change to all clients
    local roundData = RoundService.GetRoundData()

    roundEvent:FireAllClients({
        action = "stateChange",
        state = newState,
        roundNumber = roundData.roundNumber,
        selectedMap = roundData.selectedMap,
        selectedMode = roundData.selectedMode,
    })

    print("[RoundSystem] State changed to:", newState)
end)

RoundService.TimerTick:Connect(function(timeRemaining)
    -- Broadcast timer update to all clients (throttled every second)
    roundEvent:FireAllClients({
        action = "timerUpdate",
        timeRemaining = math.ceil(timeRemaining),
    })
end)

RoundService.RoundEnded:Connect(function(results)
    -- Broadcast round results to all clients
    local statsData = {}
    for i, playerData in ipairs(results.stats) do
        table.insert(statsData, {
            playerName = playerData.player.Name,
            kills = playerData.kills,
            deaths = playerData.deaths,
            survived = playerData.survived,
            score = playerData.score,
        })
    end

    roundEvent:FireAllClients({
        action = "roundEnd",
        winner = results.winner and results.winner.Name or "None",
        top3 = results.top3,
        stats = statsData,
    })
end)

-- Connect ChaosService events
ChaosService.EventStarted:Connect(function(eventName, duration)
    -- Broadcast chaos event start to all clients
    chaosEvent:FireAllClients({
        action = "start",
        eventName = eventName,
        duration = duration,
    })

    print("[RoundSystem] Chaos event started:", eventName)
end)

ChaosService.EventEnded:Connect(function(eventName)
    -- Broadcast chaos event end to all clients
    chaosEvent:FireAllClients({
        action = "stop",
        eventName = eventName,
    })

    print("[RoundSystem] Chaos event ended:", eventName)
end)

ChaosService.ForecastChanged:Connect(function(forecast)
    -- Broadcast forecast to all clients
    chaosEvent:FireAllClients({
        action = "forecast",
        forecast = forecast,
    })

    print("[RoundSystem] Chaos forecast updated:", table.concat(forecast, ", "))
end)

-- Start the round system
print("[RoundSystem] Starting round system...")
task.wait(2) -- Wait for players to load

RoundService.Start()

print("[RoundSystem] Round system initialized successfully!")
