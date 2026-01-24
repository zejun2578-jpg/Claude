--[[
    RoundSystem.server.lua
    Main server bootstrap script for Trade Fate Round System

    This script initializes all services and starts the main game loop.

    Place in: ServerScriptService
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

--------------------------------------------------------------------------------
-- WAIT FOR MODULES
--------------------------------------------------------------------------------

local Modules = ReplicatedStorage:WaitForChild("Modules", 30)
if not Modules then
    error("[RoundSystem] Modules folder not found in ReplicatedStorage!")
end

local ServerModules = Modules:WaitForChild("Server", 10)
if not ServerModules then
    error("[RoundSystem] Server modules folder not found!")
end

--------------------------------------------------------------------------------
-- REQUIRE SERVICES
--------------------------------------------------------------------------------

print("[RoundSystem] Loading services...")

local Config = require(Modules:WaitForChild("Config"))
local RoundService = require(ServerModules:WaitForChild("RoundService"))
local VotingService = require(ServerModules:WaitForChild("VotingService"))
local MapService = require(ServerModules:WaitForChild("MapService"))
local ChaosService = require(ServerModules:WaitForChild("ChaosService"))
local RewardService = require(ServerModules:WaitForChild("RewardService"))

--------------------------------------------------------------------------------
-- INITIALIZE SERVICES
--------------------------------------------------------------------------------

print("[RoundSystem] Initializing services...")

-- Initialize in order
MapService.Initialize()
VotingService.Initialize()
ChaosService.Initialize()
RewardService.Initialize()
RoundService.Initialize()

-- Connect services together
RoundService.SetVotingService(VotingService)
RoundService.SetMapService(MapService)
RoundService.SetChaosService(ChaosService)
RoundService.SetRewardService(RewardService)

-- Try to connect to DataManager if available
pcall(function()
    local DataFolder = game:GetService("ServerScriptService"):FindFirstChild("Data")
    if DataFolder then
        local ModulesFolder = DataFolder:FindFirstChild("Modules")
        if ModulesFolder then
            local DataManager = ModulesFolder:FindFirstChild("DataManager")
            if DataManager then
                local DM = require(DataManager)
                RewardService.SetDataManager(DM)
                print("[RoundSystem] Connected to DataManager")
            end
        end
    end
end)

--------------------------------------------------------------------------------
-- EVENT CONNECTIONS
--------------------------------------------------------------------------------

-- Log round events
RoundService.PhaseChanged:Connect(function(newPhase, oldPhase)
    print("[RoundSystem] Phase changed:", oldPhase, "->", newPhase)
end)

RoundService.RoundStarted:Connect(function(roundInfo)
    print("[RoundSystem] Round started!")
    print("  Mode:", roundInfo.mode and roundInfo.mode.DisplayName or "?")
    print("  Map:", roundInfo.map and roundInfo.map.DisplayName or "?")
    print("  Players:", #roundInfo.participants)
end)

RoundService.RoundEnded:Connect(function(result)
    print("[RoundSystem] Round ended!")
    print("  Reason:", result.endReason)
    print("  Duration:", math.floor(result.duration), "seconds")
    if result.winnerName then
        print("  Winner:", result.winnerName)
    end
end)

RoundService.PlayerDied:Connect(function(player, killer)
    local killerName = killer and killer.Name or "Unknown"
    print("[RoundSystem]", player.Name, "was killed by", killerName)
end)

-- Log chaos events
ChaosService.EventStarted:Connect(function(eventName, duration)
    print("[RoundSystem] Chaos event started:", eventName, "for", duration, "seconds")
end)

ChaosService.EventEnded:Connect(function(eventName)
    print("[RoundSystem] Chaos event ended:", eventName)
end)

-- Log voting
VotingService.VotingStarted:Connect(function()
    print("[RoundSystem] Voting started!")
end)

VotingService.VotingEnded:Connect(function(mode, map)
    print("[RoundSystem] Voting ended - Mode:", mode, "Map:", map)
end)

--------------------------------------------------------------------------------
-- START THE GAME
--------------------------------------------------------------------------------

print("========================================")
print("  TRADE FATE ROUND SYSTEM v3.0")
print("========================================")
print("  Modes:", #Config.GetEnabledModes())
print("  Maps:", #Config.Maps)
print("  Chaos Events:", #Config.ChaosEvents)
print("  Min Players:", Config.Timings.MinPlayers)
print("========================================")

-- Start the main loop
RoundService.Start()

print("[RoundSystem] Main loop started!")
print("[RoundSystem] System ready!")
