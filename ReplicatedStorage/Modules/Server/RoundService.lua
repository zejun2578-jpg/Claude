--[[
    RoundService.lua (SERVER)
    Main round state machine
    States: Intermission → Voting → Loading → InRound → RoundEnd → Cleanup
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Modules.Config)
local Signal = require(ReplicatedStorage.Modules.Util.Signal)
local Timer = require(ReplicatedStorage.Modules.Util.Timer)

local VotingService = require(ReplicatedStorage.Modules.Server.VotingService)
local MapService = require(ReplicatedStorage.Modules.Server.MapService)
local ChaosService = require(ReplicatedStorage.Modules.Server.ChaosService)

local RoundService = {}
RoundService.StateChanged = Signal.new()
RoundService.TimerTick = Signal.new()
RoundService.RoundEnded = Signal.new()

-- Round states
local States = {
    Intermission = "Intermission",
    Voting = "Voting",
    Loading = "Loading",
    InRound = "InRound",
    RoundEnd = "RoundEnd",
    Cleanup = "Cleanup",
}

-- Private state
local roundData = {
    currentState = States.Intermission,
    stateStartTime = 0,
    roundNumber = 0,
    selectedMode = nil,
    selectedMap = nil,
    timer = nil,
    playerStats = {}, -- {[userId] = {kills = 0, deaths = 0, survived = false}}
    alivePlayers = {},
}

local timerConnection = nil

-- Initialize player stats
local function initPlayerStats()
    roundData.playerStats = {}
    roundData.alivePlayers = {}

    for _, player in ipairs(Players:GetPlayers()) do
        roundData.playerStats[player.UserId] = {
            kills = 0,
            deaths = 0,
            survived = false,
            player = player,
        }
        table.insert(roundData.alivePlayers, player)
    end
end

-- Spawn player at random spawn point
local function spawnPlayer(player)
    if not player.Character then return end

    local humanoid = player.Character:FindFirstChild("Humanoid")
    if not humanoid then return end

    local hrp = player.Character:FindFirstChild("HumanoidRootPart")
    if not hrp then return end

    -- Get spawn point
    local spawnCFrame = MapService.GetRandomSpawnPoint()
    hrp.CFrame = spawnCFrame

    -- Reset health
    humanoid.Health = Config.Player.MaxHealth
    humanoid.WalkSpeed = Config.Player.DefaultWalkSpeed
    humanoid.JumpPower = Config.Player.DefaultJumpPower
end

-- Handle player death
local function onPlayerDeath(player)
    local stats = roundData.playerStats[player.UserId]
    if stats then
        stats.deaths = stats.deaths + 1
        stats.survived = false
    end

    -- Remove from alive players
    for i, p in ipairs(roundData.alivePlayers) do
        if p == player then
            table.remove(roundData.alivePlayers, i)
            break
        end
    end

    -- Check win condition (last player standing)
    if roundData.currentState == States.InRound then
        if #roundData.alivePlayers <= 1 then
            -- Round over!
            task.delay(2, function()
                RoundService.ChangeState(States.RoundEnd)
            end)
        end
    end

    -- Respawn after delay
    task.delay(Config.Player.RespawnTime, function()
        if roundData.currentState == States.InRound then
            local character = player.Character or player.CharacterAdded:Wait()
            if character then
                spawnPlayer(player)
                table.insert(roundData.alivePlayers, player)
            end
        end
    end)
end

-- Setup character for round
local function setupCharacter(player)
    local character = player.Character or player.CharacterAdded:Wait()
    if not character then return end

    local humanoid = character:FindFirstChild("Humanoid")
    if not humanoid then return end

    -- Connect death event
    humanoid.Died:Connect(function()
        onPlayerDeath(player)
    end)

    -- Spawn player
    spawnPlayer(player)
end

-- Get round results
local function getRoundResults()
    local results = {
        winner = nil,
        top3 = {},
        stats = {},
    }

    -- Calculate scores (kills - deaths)
    local scoredPlayers = {}
    for userId, stats in pairs(roundData.playerStats) do
        table.insert(scoredPlayers, {
            userId = userId,
            player = stats.player,
            kills = stats.kills,
            deaths = stats.deaths,
            survived = stats.survived,
            score = stats.kills - stats.deaths,
        })
    end

    -- Sort by score
    table.sort(scoredPlayers, function(a, b)
        if a.score == b.score then
            return a.kills > b.kills
        end
        return a.score > b.score
    end)

    -- Get winner and top 3
    if #scoredPlayers > 0 then
        results.winner = scoredPlayers[1].player
        for i = 1, math.min(3, #scoredPlayers) do
            table.insert(results.top3, scoredPlayers[i].player)
        end
    end

    results.stats = scoredPlayers

    return results
end

-- Award coins to players
local function awardCoins(results)
    for i, playerData in ipairs(results.stats) do
        local player = playerData.player
        if not player then continue end

        local coins = Config.Rewards.ParticipationCoins

        if i == 1 then
            coins = coins + Config.Rewards.WinnerCoins
        elseif i <= 3 then
            coins = coins + Config.Rewards.Top3Coins
        end

        coins = coins + (playerData.kills * Config.Rewards.KillCoins)

        -- Award coins (you can integrate with your currency system here)
        -- player.leaderstats.Coins.Value += coins
        print("[RoundService] Awarded", coins, "coins to", player.Name)
    end
end

-- Timer update loop
local function startTimer(duration)
    if timerConnection then
        timerConnection:Disconnect()
    end

    roundData.timer = Timer.new(duration)

    timerConnection = RunService.Heartbeat:Connect(function()
        local remaining = roundData.timer:GetRemaining()
        RoundService.TimerTick:Fire(remaining)

        if roundData.timer:IsFinished() then
            timerConnection:Disconnect()
            timerConnection = nil
        end
    end)
end

-- State transition functions
local function enterIntermission()
    print("[RoundService] Entering Intermission")
    startTimer(Config.Timings.Intermission)

    -- Wait for timer
    task.wait(Config.Timings.Intermission)

    -- Check minimum players
    if #Players:GetPlayers() >= 2 then
        RoundService.ChangeState(States.Voting)
    else
        print("[RoundService] Not enough players, restarting intermission")
        RoundService.ChangeState(States.Intermission)
    end
end

local function enterVoting()
    print("[RoundService] Entering Voting")
    VotingService.StartVoting()
    startTimer(Config.Timings.Voting)

    -- Wait for vote lock time
    local voteLockDelay = Config.Timings.Voting - Config.Timings.VoteLockTime
    task.wait(voteLockDelay)
    VotingService.LockVoting()

    -- Wait remaining time
    task.wait(Config.Timings.VoteLockTime)

    -- End voting and get results
    local selectedMap, selectedMode = VotingService.EndVoting()
    roundData.selectedMap = selectedMap
    roundData.selectedMode = selectedMode

    RoundService.ChangeState(States.Loading)
end

local function enterLoading()
    print("[RoundService] Entering Loading - Map:", roundData.selectedMap, "Mode:", roundData.selectedMode)
    startTimer(Config.Timings.Loading)

    -- Load map
    MapService.LoadMap(roundData.selectedMap)

    -- Initialize player stats
    initPlayerStats()

    -- Wait for loading
    task.wait(Config.Timings.Loading)

    RoundService.ChangeState(States.InRound)
end

local function enterInRound()
    print("[RoundService] Entering InRound")
    roundData.roundNumber = roundData.roundNumber + 1

    startTimer(Config.Timings.InRound)

    -- Setup all players
    for _, player in ipairs(Players:GetPlayers()) do
        setupCharacter(player)
    end

    -- Start chaos system
    ChaosService.StartChaos()

    -- Wait for round duration
    task.wait(Config.Timings.InRound)

    -- Round time up!
    RoundService.ChangeState(States.RoundEnd)
end

local function enterRoundEnd()
    print("[RoundService] Entering RoundEnd")

    -- Stop chaos
    ChaosService.StopChaos()

    -- Mark survivors
    for _, player in ipairs(roundData.alivePlayers) do
        local stats = roundData.playerStats[player.UserId]
        if stats then
            stats.survived = true
        end
    end

    -- Get results
    local results = getRoundResults()

    -- Award coins
    awardCoins(results)

    -- Fire event
    RoundService.RoundEnded:Fire(results)

    startTimer(Config.Timings.RoundEnd)
    task.wait(Config.Timings.RoundEnd)

    RoundService.ChangeState(States.Cleanup)
end

local function enterCleanup()
    print("[RoundService] Entering Cleanup")
    startTimer(Config.Timings.Cleanup)

    -- Cleanup map
    MapService.UnloadMap()

    task.wait(Config.Timings.Cleanup)

    -- Back to intermission
    RoundService.ChangeState(States.Intermission)
end

-- State handlers
local stateHandlers = {
    [States.Intermission] = enterIntermission,
    [States.Voting] = enterVoting,
    [States.Loading] = enterLoading,
    [States.InRound] = enterInRound,
    [States.RoundEnd] = enterRoundEnd,
    [States.Cleanup] = enterCleanup,
}

-- Public API
function RoundService.ChangeState(newState)
    if roundData.currentState == newState then return end

    print("[RoundService] State change:", roundData.currentState, "→", newState)

    roundData.currentState = newState
    roundData.stateStartTime = tick()

    RoundService.StateChanged:Fire(newState)

    -- Execute state handler
    local handler = stateHandlers[newState]
    if handler then
        task.spawn(handler)
    else
        warn("[RoundService] No handler for state:", newState)
    end
end

function RoundService.GetCurrentState()
    return roundData.currentState
end

function RoundService.GetRoundData()
    return {
        state = roundData.currentState,
        roundNumber = roundData.roundNumber,
        selectedMap = roundData.selectedMap,
        selectedMode = roundData.selectedMode,
        timer = roundData.timer and roundData.timer:GetRemaining() or 0,
    }
end

function RoundService.GetPlayerStats()
    return roundData.playerStats
end

function RoundService.RecordKill(killerUserId, victimUserId)
    local killerStats = roundData.playerStats[killerUserId]
    if killerStats then
        killerStats.kills = killerStats.kills + 1
    end
end

function RoundService.Start()
    print("[RoundService] Starting round system")
    RoundService.ChangeState(States.Intermission)
end

-- Handle player joining mid-round
Players.PlayerAdded:Connect(function(player)
    if roundData.currentState == States.InRound then
        -- Setup player who joined mid-round
        roundData.playerStats[player.UserId] = {
            kills = 0,
            deaths = 0,
            survived = false,
            player = player,
        }
        player.CharacterAdded:Connect(function()
            setupCharacter(player)
        end)
    end
end)

return RoundService
