--[[
    Config.lua
    Central configuration for Trade Fate game
    All timings, maps, modes, and chaos events defined here
]]

local Config = {}

-- Round Timings (in seconds)
Config.Timings = {
    Intermission = 15,
    Voting = 20,
    VoteLockTime = 3, -- Last 3 seconds, votes are locked
    Loading = 5,
    InRound = 120, -- 2 minutes default
    RoundEnd = 10,
    Cleanup = 3,
}

-- Game Modes
Config.Modes = {
    {
        Name = "FFA",
        DisplayName = "Free For All",
        MinPlayers = 2,
        MaxPlayers = 16,
        Teams = false,
        Description = "Every player for themselves!",
    },
    {
        Name = "Teams",
        DisplayName = "Team Deathmatch",
        MinPlayers = 4,
        MaxPlayers = 16,
        Teams = true,
        Description = "Work together to win! (Coming Soon)",
        Enabled = false, -- Stub for future
    },
    {
        Name = "QuickSwap",
        DisplayName = "Quick Swap",
        MinPlayers = 3,
        MaxPlayers = 12,
        Teams = false,
        Description = "Fast-paced chaos! (Coming Soon)",
        Enabled = false, -- Stub for future
    },
}

-- Maps Configuration
-- Maps should be stored in ServerStorage/Maps/
-- Each map must have a "Spawns" folder with SpawnLocation parts
Config.Maps = {
    {
        Name = "DefaultArena",
        DisplayName = "Default Arena",
        ModelName = "DefaultArena", -- Name in ServerStorage/Maps/
        MinPlayers = 2,
        MaxPlayers = 16,
        Description = "Classic battle arena",
    },
    {
        Name = "CityRuins",
        DisplayName = "City Ruins",
        ModelName = "CityRuins",
        MinPlayers = 4,
        MaxPlayers = 16,
        Description = "Urban warfare zone",
    },
    {
        Name = "VolcanicIsland",
        DisplayName = "Volcanic Island",
        ModelName = "VolcanicIsland",
        MinPlayers = 2,
        MaxPlayers = 12,
        Description = "Lava and chaos",
    },
}

-- Chaos Events Configuration
-- Event modules should be in ReplicatedStorage/Modules/Chaos/
Config.ChaosEvents = {
    "MeteorShower",
    "FogOfWar",
    "HeavyGravity",
    "LowGravity",
    "LightningStrikes",
    "EarthquakeEvent",
    "VolcanicEruption",
    "ZombieHorde",
}

-- Chaos System Settings
Config.ChaosSettings = {
    MeterIncreaseRate = 1.5, -- Points per second
    BaseThreshold = 100, -- Trigger event at this meter value
    ThresholdVariance = 20, -- Random ±20 variance
    MaxActiveEvents = 2, -- Max simultaneous chaos events
    ForecastCount = 3, -- Show 3 upcoming possible events
    MinTimeBetweenEvents = 15, -- Minimum seconds between events
}

-- Player Settings
Config.Player = {
    StartingHealth = 100,
    MaxHealth = 100,
    RespawnTime = 5, -- Seconds to respawn
    DefaultWalkSpeed = 16,
    DefaultJumpPower = 50,
}

-- Rewards
Config.Rewards = {
    WinnerCoins = 100,
    Top3Coins = 50,
    ParticipationCoins = 10,
    KillCoins = 5,
}

-- Voting Settings
Config.Voting = {
    VoteCooldown = 0.5, -- Seconds between vote changes per player
    AFKAutoVote = true, -- Auto-vote for AFK players
}

-- Performance Settings
Config.Performance = {
    CleanupBatchSize = 50, -- Destroy this many instances per Heartbeat
    CleanupBatchDelay = 0, -- Delay between batches (0 = every Heartbeat)
}

-- Helper Functions
function Config.GetModeByName(name)
    for _, mode in ipairs(Config.Modes) do
        if mode.Name == name then
            return mode
        end
    end
    return nil
end

function Config.GetMapByName(name)
    for _, map in ipairs(Config.Maps) do
        if map.Name == name then
            return map
        end
    end
    return nil
end

function Config.GetEnabledModes()
    local enabled = {}
    for _, mode in ipairs(Config.Modes) do
        if mode.Enabled ~= false then
            table.insert(enabled, mode)
        end
    end
    return enabled
end

function Config.GetRandomMap()
    local maps = Config.Maps
    return maps[math.random(1, #maps)]
end

function Config.GetRandomMode()
    local modes = Config.GetEnabledModes()
    return modes[math.random(1, #modes)]
end

return Config
