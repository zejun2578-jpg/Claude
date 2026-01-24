--[[
    Config.lua
    Central configuration for Trade Fate Round System
    Easy to add new maps, modes, and chaos events
]]

local Config = {}

--------------------------------------------------------------------------------
-- TIMING SETTINGS
--------------------------------------------------------------------------------
Config.Timings = {
    MinPlayers = 2,                     -- Minimum players to start
    Intermission = 15,                  -- Seconds between rounds
    VotingDuration = 20,                -- Seconds for voting phase
    VoteLockTime = 3,                   -- Lock votes in last N seconds
    LoadingDuration = 5,                -- Map loading countdown
    RoundDuration = 180,                -- Max round time (3 minutes)
    RoundEndDisplay = 8,                -- Show results for N seconds
    CleanupDuration = 3,                -- Cleanup phase duration

    -- Team swap settings
    TeamSwapSlow = 10,                  -- Team mode swap interval
    TeamSwapFast = 5,                   -- Quick swap mode interval
}

--------------------------------------------------------------------------------
-- GAME MODES
--------------------------------------------------------------------------------
Config.Modes = {
    {
        Name = "FFA",
        DisplayName = "Free For All",
        Description = "Every player for themselves!",
        Icon = "rbxassetid://6031075938",
        Enabled = true,
        MinPlayers = 2,
        TeamBased = false,
    },
    {
        Name = "Teams",
        DisplayName = "Team Battle",
        Description = "4 teams fight for dominance!",
        Icon = "rbxassetid://6031082533",
        Enabled = true,
        MinPlayers = 4,
        TeamBased = true,
        TeamCount = 4,
        SwapInterval = 10,
    },
    {
        Name = "QuickSwap",
        DisplayName = "Quick Swap",
        Description = "Teams swap positions rapidly!",
        Icon = "rbxassetid://6031068420",
        Enabled = true,
        MinPlayers = 4,
        TeamBased = true,
        TeamCount = 4,
        SwapInterval = 5,
    },
    {
        Name = "LastStanding",
        DisplayName = "Last Standing",
        Description = "One life - no respawns!",
        Icon = "rbxassetid://6031068421",
        Enabled = false, -- Stub for future
        MinPlayers = 3,
        TeamBased = false,
        NoRespawn = true,
    },
}

--------------------------------------------------------------------------------
-- MAPS
--------------------------------------------------------------------------------
Config.Maps = {
    {
        Name = "Arena",
        DisplayName = "The Arena",
        Description = "Classic battle arena",
        Image = "rbxassetid://0",
        Difficulty = 1,
        MaxPlayers = 20,
        SpawnFolder = "Spawns",
    },
    {
        Name = "Volcano",
        DisplayName = "Volcanic Pit",
        Description = "Fight above molten lava!",
        Image = "rbxassetid://0",
        Difficulty = 3,
        MaxPlayers = 16,
        SpawnFolder = "Spawns",
    },
    {
        Name = "Sky",
        DisplayName = "Sky Islands",
        Description = "Floating platforms above the clouds",
        Image = "rbxassetid://0",
        Difficulty = 2,
        MaxPlayers = 18,
        SpawnFolder = "Spawns",
    },
    {
        Name = "Ruins",
        DisplayName = "Ancient Ruins",
        Description = "Crumbling ancient structures",
        Image = "rbxassetid://0",
        Difficulty = 2,
        MaxPlayers = 20,
        SpawnFolder = "Spawns",
    },
}

--------------------------------------------------------------------------------
-- CHAOS EVENTS
--------------------------------------------------------------------------------
Config.ChaosEvents = {
    "AcidRain",
    "Earthquake",
    "FogOfWar",
    "HeavyGravity",
    "LowGravity",
    "LightningStrikes",
    "MeteorShower",
    "SlipperyGround",
    "VolcanicEruption",
    "WeaponFatigue",
    "WindGusts",
    "ZombieHorde",
    "Golem",
    "Storm",
}

Config.ChaosSettings = {
    Enabled = true,
    ForecastCount = 3,                  -- Show 3 possible events
    BaseThreshold = 100,                -- ChaosMeter threshold to trigger
    ThresholdVariance = 20,             -- Randomness in threshold
    MeterIncreaseRate = 5,              -- Points per second
    MinTimeBetweenEvents = 15,          -- Minimum seconds between events
    MaxActiveEvents = 2,                -- Max concurrent events

    -- Weights for random selection (higher = more likely)
    EventWeights = {
        AcidRain = 1.0,
        Earthquake = 0.8,
        FogOfWar = 1.2,
        HeavyGravity = 0.9,
        LowGravity = 1.1,
        LightningStrikes = 0.7,
        MeteorShower = 0.6,
        SlipperyGround = 1.0,
        VolcanicEruption = 0.5,
        WeaponFatigue = 0.8,
        WindGusts = 1.0,
        ZombieHorde = 0.4,
        Golem = 0.3,
        Storm = 0.7,
    },
}

--------------------------------------------------------------------------------
-- REWARDS
--------------------------------------------------------------------------------
Config.Rewards = {
    -- Base rewards
    ParticipationCoins = 10,            -- Just for playing
    KillCoins = 5,                      -- Per kill
    WinnerCoins = 50,                   -- Winner bonus
    TeamWinCoins = 30,                  -- Team win bonus

    -- Survival bonus (per 30 seconds survived)
    SurvivalBonusInterval = 30,
    SurvivalBonusCoins = 5,

    -- Streak bonuses
    WinStreakBonus = 10,                -- Extra coins per win streak
    MaxStreakBonus = 50,                -- Cap on streak bonus

    -- Special achievements
    FirstBloodBonus = 10,
    LastStandingBonus = 20,             -- If you were last alive on losing team
}

--------------------------------------------------------------------------------
-- UI SETTINGS
--------------------------------------------------------------------------------
Config.UI = {
    VotingColors = {
        Default = Color3.fromRGB(40, 40, 45),
        Hover = Color3.fromRGB(55, 55, 60),
        Selected = Color3.fromRGB(50, 120, 80),
        Locked = Color3.fromRGB(80, 40, 40),
    },

    MapCardColors = {
        Color3.fromRGB(80, 120, 180),
        Color3.fromRGB(120, 80, 180),
        Color3.fromRGB(180, 80, 120),
        Color3.fromRGB(80, 180, 120),
        Color3.fromRGB(180, 140, 80),
        Color3.fromRGB(100, 180, 180),
    },

    ChaosForecastColors = {
        Warning = Color3.fromRGB(255, 180, 0),
        Danger = Color3.fromRGB(255, 80, 80),
        Active = Color3.fromRGB(255, 50, 50),
    },
}

--------------------------------------------------------------------------------
-- MAP LOADING SETTINGS
--------------------------------------------------------------------------------
Config.MapLoader = {
    PoolMaps = true,                    -- Keep maps loaded in pool
    FarPosition = Vector3.new(0, -50000, 0),
    CleanupBatchSize = 50,              -- Instances per frame during cleanup
    PreloadAssets = true,               -- Preload textures/meshes
}

--------------------------------------------------------------------------------
-- TEAM SETTINGS
--------------------------------------------------------------------------------
Config.Teams = {
    {
        Name = "Team 1",
        Color = BrickColor.new("Bright red"),
        DisplayColor = Color3.fromRGB(255, 85, 85),
    },
    {
        Name = "Team 2",
        Color = BrickColor.new("Bright blue"),
        DisplayColor = Color3.fromRGB(85, 170, 255),
    },
    {
        Name = "Team 3",
        Color = BrickColor.new("Bright green"),
        DisplayColor = Color3.fromRGB(85, 255, 127),
    },
    {
        Name = "Team 4",
        Color = BrickColor.new("Bright yellow"),
        DisplayColor = Color3.fromRGB(255, 255, 85),
    },
    {
        Name = "FFA",
        Color = BrickColor.new("White"),
        DisplayColor = Color3.fromRGB(255, 255, 255),
    },
}

--------------------------------------------------------------------------------
-- HELPER FUNCTIONS
--------------------------------------------------------------------------------

function Config.GetEnabledModes()
    local enabled = {}
    for _, mode in ipairs(Config.Modes) do
        if mode.Enabled then
            table.insert(enabled, mode)
        end
    end
    return enabled
end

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

function Config.GetChaosEventWeight(eventName)
    return Config.ChaosSettings.EventWeights[eventName] or 1.0
end

function Config.GetRandomMapsForVoting(count)
    count = count or 4
    local available = {}
    for _, map in ipairs(Config.Maps) do
        table.insert(available, map)
    end

    -- Shuffle
    for i = #available, 2, -1 do
        local j = math.random(1, i)
        available[i], available[j] = available[j], available[i]
    end

    local selected = {}
    for i = 1, math.min(count, #available) do
        table.insert(selected, available[i])
    end

    return selected
end

return Config
