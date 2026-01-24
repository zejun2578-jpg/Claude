--[[
    RoundState.lua
    Shared state definitions and constants for the round system
    Used by both server and client
]]

local RoundState = {}

--------------------------------------------------------------------------------
-- ROUND PHASES
--------------------------------------------------------------------------------
RoundState.Phase = {
    Idle = "Idle",                  -- Waiting for players
    Intermission = "Intermission",  -- Between rounds
    Voting = "Voting",              -- Map/mode selection
    Loading = "Loading",            -- Loading map
    Starting = "Starting",          -- Countdown before round
    InRound = "InRound",            -- Active gameplay
    RoundEnd = "RoundEnd",          -- Showing results
    Cleanup = "Cleanup",            -- Cleaning up
}

--------------------------------------------------------------------------------
-- VOTING STATE
--------------------------------------------------------------------------------
RoundState.VotingState = {
    Open = "Open",                  -- Voting is open
    Locked = "Locked",              -- Votes locked (last few seconds)
    Closed = "Closed",              -- Voting ended
}

--------------------------------------------------------------------------------
-- PLAYER STATE
--------------------------------------------------------------------------------
RoundState.PlayerState = {
    Lobby = "Lobby",                -- In lobby
    Loading = "Loading",            -- Still loading
    Ready = "Ready",                -- Ready to play
    InGame = "InGame",              -- In current round
    Dead = "Dead",                  -- Died this round
    Spectating = "Spectating",      -- Watching others
    AFK = "AFK",                    -- Away from keyboard
}

--------------------------------------------------------------------------------
-- ROUND END REASONS
--------------------------------------------------------------------------------
RoundState.EndReason = {
    Winner = "Winner",              -- Someone won
    TimeUp = "TimeUp",              -- Round timer expired
    NotEnoughPlayers = "NotEnoughPlayers",
    AllDead = "AllDead",            -- Everyone died
    Draw = "Draw",                  -- Tie
    Cancelled = "Cancelled",        -- Round cancelled
}

--------------------------------------------------------------------------------
-- CHAOS EVENT STATE
--------------------------------------------------------------------------------
RoundState.ChaosState = {
    Idle = "Idle",
    Forecasting = "Forecasting",    -- Showing upcoming events
    Active = "Active",              -- Event running
    Ending = "Ending",              -- Event winding down
}

--------------------------------------------------------------------------------
-- NETWORK ACTIONS
--------------------------------------------------------------------------------

-- Round events
RoundState.RoundAction = {
    PhaseChange = "PhaseChange",
    TimerUpdate = "TimerUpdate",
    PlayerJoined = "PlayerJoined",
    PlayerLeft = "PlayerLeft",
    PlayerDied = "PlayerDied",
    PlayerKill = "PlayerKill",
    RoundStart = "RoundStart",
    RoundEnd = "RoundEnd",
    StatusUpdate = "StatusUpdate",
}

-- Voting events
RoundState.VoteAction = {
    StartVoting = "StartVoting",
    VoteUpdate = "VoteUpdate",
    VoteLocked = "VoteLocked",
    VoteResult = "VoteResult",
    PlayerVoted = "PlayerVoted",
    RequestState = "RequestState",
    CastVote = "CastVote",
}

-- Chaos events
RoundState.ChaosAction = {
    ForecastUpdate = "ForecastUpdate",
    EventStart = "EventStart",
    EventTick = "EventTick",
    EventEnd = "EventEnd",
    MeterUpdate = "MeterUpdate",
}

-- Result events
RoundState.ResultAction = {
    ShowResults = "ShowResults",
    RewardGiven = "RewardGiven",
    StatsUpdate = "StatsUpdate",
}

--------------------------------------------------------------------------------
-- DATA STRUCTURES
--------------------------------------------------------------------------------

-- Round info sent to clients
function RoundState.CreateRoundInfo()
    return {
        phase = RoundState.Phase.Idle,
        mode = nil,
        map = nil,
        timeRemaining = 0,
        totalTime = 0,
        players = {},
        teams = {},
        winner = nil,
        endReason = nil,
    }
end

-- Vote state sent to clients
function RoundState.CreateVoteState()
    return {
        state = RoundState.VotingState.Closed,
        timeRemaining = 0,
        maps = {},           -- { name, displayName, image, votes }
        modes = {},          -- { name, displayName, icon, votes }
        myMapVote = nil,
        myModeVote = nil,
        totalVoters = 0,
    }
end

-- Player round stats
function RoundState.CreatePlayerStats()
    return {
        kills = 0,
        deaths = 0,
        damageDealt = 0,
        damageTaken = 0,
        survivalTime = 0,
        coinsEarned = 0,
        isWinner = false,
        placement = 0,
        team = nil,
    }
end

-- Round result data
function RoundState.CreateRoundResult()
    return {
        endReason = RoundState.EndReason.TimeUp,
        mode = nil,
        map = nil,
        duration = 0,
        winner = nil,           -- Player or team
        winnerName = nil,
        winnerTeam = nil,
        topPlayers = {},        -- { userId, name, kills, coins, placement }
        playerStats = {},       -- [userId] = PlayerStats
        chaosEvents = {},       -- Events that occurred
    }
end

-- Chaos forecast data
function RoundState.CreateChaosForecast()
    return {
        events = {},            -- { name, displayName, icon, chance }
        selectedEvent = nil,
        timeUntilEvent = 0,
    }
end

return RoundState
