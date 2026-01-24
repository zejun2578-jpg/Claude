--[[
    RoundService.lua
    Main round controller - manages game state machine and round lifecycle

    States: Idle → Intermission → Voting → Loading → Starting → InRound → RoundEnd → Cleanup → Idle
]]

local Players = game:GetService("Players")
local Teams = game:GetService("Teams")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- Flexible module loading
local Modules = ReplicatedStorage:WaitForChild("Modules", 10)

local function safeRequire(parent, name)
    local module = parent:FindFirstChild(name) or parent:FindFirstChild(name, true)
    if module then
        return require(module)
    end
    warn("[RoundService] Could not find module:", name)
    return nil
end

local Config = safeRequire(Modules, "Config")
local RoundState = safeRequire(Modules, "RoundState")
local Signal = safeRequire(Modules, "Signal")

local RoundService = {}

--------------------------------------------------------------------------------
-- SIGNALS (Public Events)
--------------------------------------------------------------------------------
RoundService.PhaseChanged = Signal.new()        -- (newPhase, oldPhase)
RoundService.RoundStarted = Signal.new()        -- (roundInfo)
RoundService.RoundEnded = Signal.new()          -- (roundResult)
RoundService.PlayerJoined = Signal.new()        -- (player)
RoundService.PlayerLeft = Signal.new()          -- (player)
RoundService.PlayerDied = Signal.new()          -- (player, killer)
RoundService.PlayerKill = Signal.new()          -- (killer, victim)
RoundService.TimerTick = Signal.new()           -- (timeRemaining)

--------------------------------------------------------------------------------
-- INTERNAL STATE
--------------------------------------------------------------------------------
local state = {
    phase = RoundState.Phase.Idle,
    roundId = 0,
    mode = nil,
    map = nil,
    timer = 0,
    totalTime = 0,
    startTime = 0,

    -- Player tracking
    participants = {},      -- Players in current round
    alive = {},             -- Currently alive players
    teams = {},             -- Team assignments [teamIndex] = {players}

    -- Stats tracking
    playerStats = {},       -- [player] = stats
    roundStartTime = 0,

    -- Connections
    connections = {},

    -- External service references (set during init)
    VotingService = nil,
    MapService = nil,
    ChaosService = nil,
    RewardService = nil,

    -- Remote events
    RoundEvent = nil,
    ResultEvent = nil,
}

-- Team objects
local LobbyTeam = nil
local LoadingTeam = nil
local GameTeams = {}
local FFATeam = nil

--------------------------------------------------------------------------------
-- REMOTE SETUP
--------------------------------------------------------------------------------

local function setupRemotes()
    local Remotes = ReplicatedStorage:FindFirstChild("Remotes")
    if not Remotes then
        Remotes = Instance.new("Folder")
        Remotes.Name = "Remotes"
        Remotes.Parent = ReplicatedStorage
    end

    state.RoundEvent = Remotes:FindFirstChild("RoundEvent")
    if not state.RoundEvent then
        state.RoundEvent = Instance.new("RemoteEvent")
        state.RoundEvent.Name = "RoundEvent"
        state.RoundEvent.Parent = Remotes
    end

    state.ResultEvent = Remotes:FindFirstChild("ResultEvent")
    if not state.ResultEvent then
        state.ResultEvent = Instance.new("RemoteEvent")
        state.ResultEvent.Name = "ResultEvent"
        state.ResultEvent.Parent = Remotes
    end
end

--------------------------------------------------------------------------------
-- TEAM SETUP
--------------------------------------------------------------------------------

local function setupTeams()
    -- Find or create lobby team
    LobbyTeam = Teams:FindFirstChild("Lobby")
    if not LobbyTeam then
        LobbyTeam = Instance.new("Team")
        LobbyTeam.Name = "Lobby"
        LobbyTeam.AutoAssignable = false
        LobbyTeam.TeamColor = BrickColor.new("Medium stone grey")
        LobbyTeam.Parent = Teams
    end

    -- Find or create loading team
    LoadingTeam = Teams:FindFirstChild("Loading")
    if not LoadingTeam then
        LoadingTeam = Instance.new("Team")
        LoadingTeam.Name = "Loading"
        LoadingTeam.AutoAssignable = false
        LoadingTeam.TeamColor = BrickColor.new("Dark stone grey")
        LoadingTeam.Parent = Teams
    end

    -- Create game teams from config
    for i, teamConfig in ipairs(Config.Teams) do
        local team = Teams:FindFirstChild(teamConfig.Name)
        if not team then
            team = Instance.new("Team")
            team.Name = teamConfig.Name
            team.AutoAssignable = false
            team.TeamColor = teamConfig.Color
        end
        -- Don't parent to Teams yet - we'll do that when needed
        GameTeams[i] = team

        if teamConfig.Name == "FFA" then
            FFATeam = team
        end
    end
end

--------------------------------------------------------------------------------
-- PLAYER UTILITIES
--------------------------------------------------------------------------------

local function isPlayerLoading(player)
    return player.Team == LoadingTeam
end

local function isPlayerAFK(player)
    return player:GetAttribute("AFK") == true
end

local function hasCompletedLoading(player)
    return player:GetAttribute("HasCompletedLoading") == true or
           player:GetAttribute("ReadyToPlay") == true
end

local function isValidParticipant(player)
    if not hasCompletedLoading(player) then return false end
    if isPlayerAFK(player) then return false end
    if isPlayerLoading(player) then return false end
    return true
end

local function getValidPlayerCount()
    local count = 0
    for _, player in ipairs(Players:GetPlayers()) do
        if isValidParticipant(player) then
            count = count + 1
        end
    end
    return count
end

local function getValidPlayers()
    local players = {}
    for _, player in ipairs(Players:GetPlayers()) do
        if isValidParticipant(player) then
            table.insert(players, player)
        end
    end
    return players
end

local function isPlayerAlive(player)
    if player.Team == LobbyTeam or player.Team == LoadingTeam then
        return false
    end

    local character = player.Character
    if not character then return false end

    local humanoid = character:FindFirstChildOfClass("Humanoid")
    if not humanoid then return false end

    return humanoid.Health > 0
end

local function sendToPlayer(player, action, data)
    if state.RoundEvent and player and player.Parent then
        state.RoundEvent:FireClient(player, {
            action = action,
            data = data,
        })
    end
end

local function sendToAll(action, data)
    if state.RoundEvent then
        state.RoundEvent:FireAllClients({
            action = action,
            data = data,
        })
    end
end

local function sendToParticipants(action, data)
    for _, player in ipairs(state.participants) do
        sendToPlayer(player, action, data)
    end
end

--------------------------------------------------------------------------------
-- STATUS DISPLAY
--------------------------------------------------------------------------------

local StatusValue = nil

local function setupStatus()
    local RS = ReplicatedStorage:FindFirstChild("RoundSystemSettings")
    if not RS then
        RS = Instance.new("Folder")
        RS.Name = "RoundSystemSettings"
        RS.Parent = ReplicatedStorage
    end

    StatusValue = RS:FindFirstChild("Status")
    if not StatusValue then
        StatusValue = Instance.new("StringValue")
        StatusValue.Name = "Status"
        StatusValue.Parent = RS
    end

    local TimerValue = RS:FindFirstChild("Timer")
    if not TimerValue then
        TimerValue = Instance.new("IntValue")
        TimerValue.Name = "Timer"
        TimerValue.Parent = RS
    end

    local PhaseValue = RS:FindFirstChild("Phase")
    if not PhaseValue then
        PhaseValue = Instance.new("StringValue")
        PhaseValue.Name = "Phase"
        PhaseValue.Parent = RS
    end

    local GameOnValue = RS:FindFirstChild("GameOn")
    if not GameOnValue then
        GameOnValue = Instance.new("BoolValue")
        GameOnValue.Name = "GameOn"
        GameOnValue.Parent = RS
    end

    local ModeValue = RS:FindFirstChild("CurrentMode")
    if not ModeValue then
        ModeValue = Instance.new("StringValue")
        ModeValue.Name = "CurrentMode"
        ModeValue.Parent = RS
    end
end

local function setStatus(text, duration)
    if StatusValue then
        StatusValue.Value = text or ""
    end

    sendToAll(RoundState.RoundAction.StatusUpdate, {
        status = text or "",
    })

    if duration and duration > 0 then
        task.wait(duration)
    end
end

local function clearStatus()
    setStatus("")
end

local function updatePhaseValue()
    local RS = ReplicatedStorage:FindFirstChild("RoundSystemSettings")
    if RS then
        local PhaseValue = RS:FindFirstChild("Phase")
        if PhaseValue then
            PhaseValue.Value = state.phase
        end

        local GameOnValue = RS:FindFirstChild("GameOn")
        if GameOnValue then
            GameOnValue.Value = (state.phase == RoundState.Phase.InRound)
        end
    end
end

--------------------------------------------------------------------------------
-- PHASE TRANSITIONS
--------------------------------------------------------------------------------

local function setPhase(newPhase)
    local oldPhase = state.phase
    state.phase = newPhase

    updatePhaseValue()

    sendToAll(RoundState.RoundAction.PhaseChange, {
        phase = newPhase,
        oldPhase = oldPhase,
        mode = state.mode and state.mode.Name,
        map = state.map and state.map.Name,
    })

    RoundService.PhaseChanged:Fire(newPhase, oldPhase)

    print("[RoundService] Phase:", oldPhase, "→", newPhase)
end

--------------------------------------------------------------------------------
-- PLAYER STATS TRACKING
--------------------------------------------------------------------------------

local function initPlayerStats(player)
    state.playerStats[player] = RoundState.CreatePlayerStats()
    state.playerStats[player].joinTime = tick()
end

local function updatePlayerSurvivalTime(player)
    local stats = state.playerStats[player]
    if stats and stats.joinTime then
        stats.survivalTime = tick() - stats.joinTime
    end
end

local function recordKill(killer, victim)
    if state.playerStats[killer] then
        state.playerStats[killer].kills = state.playerStats[killer].kills + 1
    end

    if state.playerStats[victim] then
        state.playerStats[victim].deaths = state.playerStats[victim].deaths + 1
        updatePlayerSurvivalTime(victim)
    end

    RoundService.PlayerKill:Fire(killer, victim)
end

--------------------------------------------------------------------------------
-- DEATH HANDLING
--------------------------------------------------------------------------------

local function onPlayerDied(player, character)
    if state.phase ~= RoundState.Phase.InRound then return end
    if not state.alive[player] then return end

    -- Update survival time
    updatePlayerSurvivalTime(player)

    -- Remove from alive list
    state.alive[player] = nil

    -- Find killer from humanoid
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    local killer = nil

    if humanoid then
        local creatorTag = humanoid:FindFirstChild("creator")
        if creatorTag and creatorTag.Value then
            killer = creatorTag.Value
            recordKill(killer, player)
        end
    end

    -- Remove from team tracking
    if state.mode and state.mode.TeamBased then
        for teamIndex, teamPlayers in pairs(state.teams) do
            for i = #teamPlayers, 1, -1 do
                if teamPlayers[i] == player then
                    table.remove(teamPlayers, i)
                    break
                end
            end
        end
    end

    -- Send to lobby
    if LobbyTeam then
        player.Team = LobbyTeam
    end

    RoundService.PlayerDied:Fire(player, killer)

    sendToAll(RoundState.RoundAction.PlayerDied, {
        player = player.Name,
        playerId = player.UserId,
        killer = killer and killer.Name,
    })
end

local function bindPlayerDeath(player)
    local character = player.Character
    if not character then return end

    local humanoid = character:FindFirstChildOfClass("Humanoid")
    if not humanoid then return end

    -- Store connection for cleanup
    local conn = humanoid.Died:Connect(function()
        onPlayerDied(player, character)
    end)

    state.connections[player] = state.connections[player] or {}
    table.insert(state.connections[player], conn)
end

--------------------------------------------------------------------------------
-- TEAM ASSIGNMENT
--------------------------------------------------------------------------------

local function assignTeamsFFA()
    -- Make FFA team visible
    if FFATeam then
        FFATeam.Parent = Teams
    end

    for _, player in ipairs(state.participants) do
        player.Team = FFATeam
        state.alive[player] = true
        initPlayerStats(player)
    end
end

local function assignTeamsRoundRobin()
    local teamCount = state.mode.TeamCount or 4

    -- Make teams visible
    for i = 1, teamCount do
        if GameTeams[i] then
            GameTeams[i].Parent = Teams
        end
        state.teams[i] = {}
    end

    -- Shuffle participants
    local shuffled = {}
    for _, p in ipairs(state.participants) do
        table.insert(shuffled, p)
    end
    for i = #shuffled, 2, -1 do
        local j = math.random(1, i)
        shuffled[i], shuffled[j] = shuffled[j], shuffled[i]
    end

    -- Assign round-robin
    local teamIndex = 1
    for _, player in ipairs(shuffled) do
        local team = GameTeams[teamIndex]
        if team then
            player.Team = team
            table.insert(state.teams[teamIndex], player)
        end
        state.alive[player] = true
        initPlayerStats(player)
        state.playerStats[player].team = teamIndex

        teamIndex = teamIndex + 1
        if teamIndex > teamCount then
            teamIndex = 1
        end
    end
end

local function cleanupTeams()
    -- Move all players to lobby
    for _, player in ipairs(Players:GetPlayers()) do
        if hasCompletedLoading(player) then
            player.Team = LobbyTeam
        end
    end

    -- Hide game teams
    for _, team in ipairs(GameTeams) do
        if team and team.Parent == Teams then
            team.Parent = nil
        end
    end
end

--------------------------------------------------------------------------------
-- RESPAWN HANDLING
--------------------------------------------------------------------------------

local function onPlayerRespawn(player)
    if state.phase ~= RoundState.Phase.InRound then return end
    if not state.mode then return end
    if state.mode.NoRespawn then return end

    -- Re-bind death
    task.wait(0.1)
    bindPlayerDeath(player)

    -- Teleport to spawn
    if state.MapService then
        task.defer(function()
            state.MapService.TeleportPlayerToSpawn(player)
        end)
    end
end

--------------------------------------------------------------------------------
-- WIN CONDITION CHECKING
--------------------------------------------------------------------------------

local function getAliveCount()
    local count = 0
    local lastAlive = nil

    for player, alive in pairs(state.alive) do
        if alive and isPlayerAlive(player) then
            count = count + 1
            lastAlive = player
        else
            state.alive[player] = nil
        end
    end

    return count, lastAlive
end

local function getAliveTeamCount()
    local aliveTeams = 0
    local lastTeamIndex = nil

    for teamIndex, teamPlayers in pairs(state.teams) do
        -- Clean dead players
        for i = #teamPlayers, 1, -1 do
            local player = teamPlayers[i]
            if not isPlayerAlive(player) then
                table.remove(teamPlayers, i)
            end
        end

        if #teamPlayers > 0 then
            aliveTeams = aliveTeams + 1
            lastTeamIndex = teamIndex
        end
    end

    return aliveTeams, lastTeamIndex
end

--------------------------------------------------------------------------------
-- ROUND RESULT
--------------------------------------------------------------------------------

local function createRoundResult(endReason, winner, winnerTeam)
    local result = RoundState.CreateRoundResult()

    result.endReason = endReason
    result.mode = state.mode and state.mode.Name
    result.map = state.map and state.map.Name
    result.duration = tick() - state.roundStartTime

    if winner then
        result.winner = winner
        result.winnerName = winner.Name
    end

    if winnerTeam then
        result.winnerTeam = winnerTeam
    end

    -- Copy player stats
    for player, stats in pairs(state.playerStats) do
        if player and player.Parent then
            updatePlayerSurvivalTime(player)
            result.playerStats[player.UserId] = {
                name = player.Name,
                kills = stats.kills,
                deaths = stats.deaths,
                survivalTime = stats.survivalTime,
                coinsEarned = stats.coinsEarned,
                isWinner = (player == winner),
                team = stats.team,
            }
        end
    end

    -- Build top players list
    local playerList = {}
    for userId, stats in pairs(result.playerStats) do
        table.insert(playerList, {
            userId = userId,
            name = stats.name,
            kills = stats.kills,
            survivalTime = stats.survivalTime,
        })
    end

    -- Sort by kills, then survival time
    table.sort(playerList, function(a, b)
        if a.kills ~= b.kills then
            return a.kills > b.kills
        end
        return a.survivalTime > b.survivalTime
    end)

    -- Assign placements
    for i, entry in ipairs(playerList) do
        entry.placement = i
        if result.playerStats[entry.userId] then
            result.playerStats[entry.userId].placement = i
        end
    end

    result.topPlayers = playerList

    return result
end

--------------------------------------------------------------------------------
-- PHASE IMPLEMENTATIONS
--------------------------------------------------------------------------------

local function runIdlePhase()
    setPhase(RoundState.Phase.Idle)

    while state.phase == RoundState.Phase.Idle do
        local count = getValidPlayerCount()

        if count >= Config.Timings.MinPlayers then
            return true -- Move to intermission
        end

        setStatus("Waiting for " .. Config.Timings.MinPlayers .. " players... (" .. count .. "/" .. Config.Timings.MinPlayers .. ")")
        task.wait(1)
    end

    return false
end

local function runIntermissionPhase()
    setPhase(RoundState.Phase.Intermission)

    for i = Config.Timings.Intermission, 1, -1 do
        if getValidPlayerCount() < Config.Timings.MinPlayers then
            return false -- Back to idle
        end

        setStatus("Intermission: " .. i)

        sendToAll(RoundState.RoundAction.TimerUpdate, {
            phase = RoundState.Phase.Intermission,
            timeRemaining = i,
        })

        RoundService.TimerTick:Fire(i)
        task.wait(1)
    end

    clearStatus()
    return true
end

local function runVotingPhase()
    setPhase(RoundState.Phase.Voting)

    if not state.VotingService then
        warn("[RoundService] VotingService not available!")
        -- Pick random mode and map
        local modes = Config.GetEnabledModes()
        state.mode = modes[math.random(1, #modes)]
        state.map = Config.Maps[math.random(1, #Config.Maps)]
        return true
    end

    -- Start voting
    local success = state.VotingService.StartVoting(Config.Timings.VotingDuration)

    if not success then
        -- Not enough players
        return false
    end

    -- Get results
    local selectedMode, selectedMap = state.VotingService.GetResults()

    state.mode = Config.GetModeByName(selectedMode) or Config.GetEnabledModes()[1]
    state.map = Config.GetMapByName(selectedMap) or Config.Maps[1]

    setStatus("Mode: " .. state.mode.DisplayName .. " | Map: " .. state.map.DisplayName, 2)

    return getValidPlayerCount() >= Config.Timings.MinPlayers
end

local function runLoadingPhase()
    setPhase(RoundState.Phase.Loading)

    setStatus("Loading " .. state.map.DisplayName .. "...")

    -- Load map
    if state.MapService then
        local success = state.MapService.LoadMap(state.map.Name)
        if not success then
            setStatus("Failed to load map!", 2)
            return false
        end
    end

    task.wait(1)
    clearStatus()

    return getValidPlayerCount() >= Config.Timings.MinPlayers
end

local function runStartingPhase()
    setPhase(RoundState.Phase.Starting)

    -- Lock participants
    state.participants = getValidPlayers()
    state.alive = {}
    state.teams = {}
    state.playerStats = {}

    -- Check player count
    if #state.participants < Config.Timings.MinPlayers then
        return false
    end

    -- Assign teams
    if state.mode.TeamBased then
        assignTeamsRoundRobin()
    else
        assignTeamsFFA()
    end

    -- Teleport all players
    if state.MapService then
        state.MapService.TeleportAllToSpawns(state.participants)
    end

    -- Starting countdown
    for i = 5, 1, -1 do
        setStatus("Starting in " .. i .. "...")

        sendToAll(RoundState.RoundAction.TimerUpdate, {
            phase = RoundState.Phase.Starting,
            timeRemaining = i,
        })

        task.wait(1)
    end

    clearStatus()
    return true
end

local function runInRoundPhase()
    setPhase(RoundState.Phase.InRound)

    state.roundId = state.roundId + 1
    local currentRoundId = state.roundId
    state.roundStartTime = tick()

    -- Bind death handlers
    for _, player in ipairs(state.participants) do
        bindPlayerDeath(player)

        -- Bind respawn
        local conn = player.CharacterAdded:Connect(function()
            if state.roundId == currentRoundId then
                onPlayerRespawn(player)
            end
        end)
        state.connections[player] = state.connections[player] or {}
        table.insert(state.connections[player], conn)
    end

    -- Start chaos if enabled
    if state.ChaosService and Config.ChaosSettings.Enabled then
        state.ChaosService.StartChaos()
    end

    -- Send round start
    RoundService.RoundStarted:Fire({
        mode = state.mode,
        map = state.map,
        participants = state.participants,
    })

    sendToAll(RoundState.RoundAction.RoundStart, {
        mode = state.mode.Name,
        modeDisplay = state.mode.DisplayName,
        map = state.map.Name,
        mapDisplay = state.map.DisplayName,
        duration = Config.Timings.RoundDuration,
    })

    -- Update CurrentMode value
    local RS = ReplicatedStorage:FindFirstChild("RoundSystemSettings")
    if RS then
        local ModeValue = RS:FindFirstChild("CurrentMode")
        if ModeValue then
            ModeValue.Value = state.mode.DisplayName
        end
    end

    -- Main round loop
    local roundTimer = Config.Timings.RoundDuration
    local result = nil

    while state.phase == RoundState.Phase.InRound and currentRoundId == state.roundId do
        -- Check player count
        if getValidPlayerCount() < Config.Timings.MinPlayers then
            result = createRoundResult(RoundState.EndReason.NotEnoughPlayers, nil, nil)
            break
        end

        -- Check win condition
        if state.mode.TeamBased then
            local aliveTeams, lastTeam = getAliveTeamCount()

            if aliveTeams <= 1 then
                local winners = state.teams[lastTeam] or {}
                result = createRoundResult(
                    RoundState.EndReason.Winner,
                    winners[1],
                    lastTeam
                )
                result.winnerName = "Team " .. (lastTeam or "?")
                break
            end
        else
            local aliveCount, lastAlive = getAliveCount()

            if aliveCount <= 1 then
                result = createRoundResult(RoundState.EndReason.Winner, lastAlive, nil)
                break
            end
        end

        -- Update timer
        roundTimer = roundTimer - 1
        setStatus("Time: " .. roundTimer)

        sendToAll(RoundState.RoundAction.TimerUpdate, {
            phase = RoundState.Phase.InRound,
            timeRemaining = roundTimer,
        })

        RoundService.TimerTick:Fire(roundTimer)

        if roundTimer <= 0 then
            result = createRoundResult(RoundState.EndReason.TimeUp, nil, nil)
            break
        end

        task.wait(1)
    end

    -- Stop chaos
    if state.ChaosService then
        state.ChaosService.StopChaos()
    end

    -- Disconnect all round connections
    for player, conns in pairs(state.connections) do
        for _, conn in ipairs(conns) do
            if typeof(conn) == "RBXScriptConnection" and conn.Connected then
                conn:Disconnect()
            end
        end
    end
    state.connections = {}

    return result or createRoundResult(RoundState.EndReason.Cancelled, nil, nil)
end

local function runRoundEndPhase(result)
    setPhase(RoundState.Phase.RoundEnd)

    -- Calculate rewards
    if state.RewardService then
        result = state.RewardService.CalculateRewards(result, state.participants, state.mode)
    end

    -- Show winner message
    local winMessage = "Round Over!"
    if result.winner then
        winMessage = result.winnerName .. " wins!"
    elseif result.winnerTeam then
        winMessage = "Team " .. result.winnerTeam .. " wins!"
    elseif result.endReason == RoundState.EndReason.TimeUp then
        winMessage = "Time's Up - Draw!"
    elseif result.endReason == RoundState.EndReason.NotEnoughPlayers then
        winMessage = "Not enough players!"
    end

    setStatus(winMessage)

    -- Send results to clients
    if state.ResultEvent then
        state.ResultEvent:FireAllClients({
            action = RoundState.ResultAction.ShowResults,
            result = {
                endReason = result.endReason,
                mode = result.mode,
                map = result.map,
                duration = result.duration,
                winnerName = result.winnerName,
                winnerTeam = result.winnerTeam,
                topPlayers = result.topPlayers,
                playerStats = result.playerStats,
            },
        })
    end

    RoundService.RoundEnded:Fire(result)

    -- Wait for display time
    task.wait(Config.Timings.RoundEndDisplay)

    return true
end

local function runCleanupPhase()
    setPhase(RoundState.Phase.Cleanup)

    setStatus("Cleaning up...")

    -- Move players to lobby
    cleanupTeams()

    -- Clear state
    state.participants = {}
    state.alive = {}
    state.teams = {}
    state.playerStats = {}
    state.mode = nil

    -- Unload map
    if state.MapService then
        state.MapService.UnloadCurrentMap()
    end

    -- Clear mode display
    local RS = ReplicatedStorage:FindFirstChild("RoundSystemSettings")
    if RS then
        local ModeValue = RS:FindFirstChild("CurrentMode")
        if ModeValue then
            ModeValue.Value = ""
        end
    end

    task.wait(Config.Timings.CleanupDuration)
    clearStatus()

    return true
end

--------------------------------------------------------------------------------
-- MAIN LOOP
--------------------------------------------------------------------------------

local function runMainLoop()
    while true do
        -- Idle - wait for players
        if not runIdlePhase() then
            task.wait(1)
            continue
        end

        -- Intermission
        if not runIntermissionPhase() then
            task.wait(1)
            continue
        end

        -- Voting
        if not runVotingPhase() then
            task.wait(1)
            continue
        end

        -- Loading
        if not runLoadingPhase() then
            task.wait(1)
            continue
        end

        -- Starting countdown
        if not runStartingPhase() then
            runCleanupPhase()
            task.wait(1)
            continue
        end

        -- In Round
        local result = runInRoundPhase()

        -- Round End
        runRoundEndPhase(result)

        -- Cleanup
        runCleanupPhase()

        task.wait(2)
    end
end

--------------------------------------------------------------------------------
-- PLAYER EVENTS
--------------------------------------------------------------------------------

local function onPlayerAdded(player)
    -- Initialize attributes
    if player:GetAttribute("ReadyToPlay") == nil then
        player:SetAttribute("ReadyToPlay", false)
    end
    if player:GetAttribute("HasCompletedLoading") == nil then
        player:SetAttribute("HasCompletedLoading", false)
    end

    -- Put in loading team initially
    if LoadingTeam then
        player.Team = LoadingTeam
    end

    -- Watch for AFK changes
    player:GetAttributeChangedSignal("AFK"):Connect(function()
        if isPlayerAFK(player) and player.Team ~= LoadingTeam then
            player.Team = LobbyTeam
        end
    end)

    -- When loading completes, move to lobby
    player:GetAttributeChangedSignal("HasCompletedLoading"):Connect(function()
        if hasCompletedLoading(player) and player.Team == LoadingTeam then
            player.Team = LobbyTeam
        end
    end)

    player:GetAttributeChangedSignal("ReadyToPlay"):Connect(function()
        if hasCompletedLoading(player) and player.Team == LoadingTeam then
            player.Team = LobbyTeam
        end
    end)

    RoundService.PlayerJoined:Fire(player)
end

local function onPlayerRemoving(player)
    -- Remove from alive list
    state.alive[player] = nil

    -- Remove from teams
    for teamIndex, teamPlayers in pairs(state.teams) do
        for i = #teamPlayers, 1, -1 do
            if teamPlayers[i] == player then
                table.remove(teamPlayers, i)
            end
        end
    end

    -- Remove from participants
    for i = #state.participants, 1, -1 do
        if state.participants[i] == player then
            table.remove(state.participants, i)
        end
    end

    -- Clean up connections
    if state.connections[player] then
        for _, conn in ipairs(state.connections[player]) do
            if typeof(conn) == "RBXScriptConnection" and conn.Connected then
                conn:Disconnect()
            end
        end
        state.connections[player] = nil
    end

    state.playerStats[player] = nil

    RoundService.PlayerLeft:Fire(player)
end

--------------------------------------------------------------------------------
-- PUBLIC API
--------------------------------------------------------------------------------

function RoundService.Initialize()
    setupRemotes()
    setupTeams()
    setupStatus()

    -- Connect player events
    Players.PlayerAdded:Connect(onPlayerAdded)
    Players.PlayerRemoving:Connect(onPlayerRemoving)

    -- Initialize existing players
    for _, player in ipairs(Players:GetPlayers()) do
        task.spawn(onPlayerAdded, player)
    end

    print("[RoundService] Initialized!")
end

function RoundService.Start()
    task.spawn(runMainLoop)
    print("[RoundService] Main loop started!")
end

function RoundService.SetVotingService(service)
    state.VotingService = service
end

function RoundService.SetMapService(service)
    state.MapService = service
end

function RoundService.SetChaosService(service)
    state.ChaosService = service
end

function RoundService.SetRewardService(service)
    state.RewardService = service
end

function RoundService.GetPhase()
    return state.phase
end

function RoundService.GetRoundInfo()
    return {
        phase = state.phase,
        mode = state.mode,
        map = state.map,
        roundId = state.roundId,
        participants = state.participants,
        alive = state.alive,
    }
end

function RoundService.IsInRound()
    return state.phase == RoundState.Phase.InRound
end

function RoundService.GetParticipants()
    return state.participants
end

function RoundService.IsPlayerAlive(player)
    return state.alive[player] == true and isPlayerAlive(player)
end

-- Force end round (admin/debug)
function RoundService.ForceEndRound(reason)
    if state.phase == RoundState.Phase.InRound then
        state.roundId = state.roundId + 1 -- Invalidate current round
    end
end

return RoundService
