--[[
    RewardService.lua
    Calculates and distributes end-of-round rewards

    Features:
    - Participation rewards
    - Kill rewards
    - Winner bonuses
    - Survival time bonuses
    - Win streak bonuses
    - Special achievements
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Modules = ReplicatedStorage:WaitForChild("Modules", 10)
local Config = require(Modules:WaitForChild("Config"))
local RoundState = require(Modules:WaitForChild("RoundState"))
local Signal = require(Modules:WaitForChild("Signal"))

local RewardService = {}

--------------------------------------------------------------------------------
-- SIGNALS
--------------------------------------------------------------------------------
RewardService.RewardCalculated = Signal.new()   -- (player, rewardData)
RewardService.RewardGiven = Signal.new()        -- (player, amount, reason)

--------------------------------------------------------------------------------
-- STATE
--------------------------------------------------------------------------------
local state = {
    -- Win streaks: [userId] = streakCount
    winStreaks = {},

    -- First blood tracking
    firstBloodClaimed = false,

    -- Remote
    ResultEvent = nil,

    -- Data manager reference (set during init)
    DataManager = nil,
}

--------------------------------------------------------------------------------
-- UTILITIES
--------------------------------------------------------------------------------

local function getDataManager()
    if state.DataManager then return state.DataManager end

    -- Try to require DataManager
    pcall(function()
        local DataFolder = game:GetService("ServerScriptService"):FindFirstChild("Data")
        if DataFolder then
            local ModulesFolder = DataFolder:FindFirstChild("Modules")
            if ModulesFolder then
                local DM = ModulesFolder:FindFirstChild("DataManager")
                if DM then
                    state.DataManager = require(DM)
                end
            end
        end
    end)

    return state.DataManager
end

local function addCoins(player, amount)
    local dm = getDataManager()
    if dm and dm.AddCoins then
        return dm.AddCoins(player, amount)
    end

    -- Fallback to leaderstats
    local leaderstats = player:FindFirstChild("leaderstats")
    if leaderstats then
        local coins = leaderstats:FindFirstChild("Coins")
        if coins then
            coins.Value = coins.Value + amount
            return coins.Value
        end
    end

    return 0
end

local function addWins(player, amount)
    local dm = getDataManager()
    if dm and dm.AddWins then
        return dm.AddWins(player, amount or 1)
    end

    -- Fallback to leaderstats
    local leaderstats = player:FindFirstChild("leaderstats")
    if leaderstats then
        local wins = leaderstats:FindFirstChild("Wins")
        if wins then
            wins.Value = wins.Value + (amount or 1)
            return wins.Value
        end
    end

    return 0
end

local function addKills(player, amount)
    local dm = getDataManager()
    if dm and dm.AddKills then
        return dm.AddKills(player, amount or 1)
    end

    -- Fallback to leaderstats
    local leaderstats = player:FindFirstChild("leaderstats")
    if leaderstats then
        local kills = leaderstats:FindFirstChild("Kills")
        if kills then
            kills.Value = kills.Value + (amount or 1)
            return kills.Value
        end
    end

    return 0
end

--------------------------------------------------------------------------------
-- REWARD CALCULATION
--------------------------------------------------------------------------------

local function calculatePlayerReward(player, stats, isWinner, mode)
    local rewards = {
        total = 0,
        breakdown = {},
        achievements = {},
    }

    -- 1. Participation reward
    local participation = Config.Rewards.ParticipationCoins
    rewards.breakdown.participation = participation
    rewards.total = rewards.total + participation

    -- 2. Kill rewards
    local kills = stats.kills or 0
    local killReward = kills * Config.Rewards.KillCoins
    if killReward > 0 then
        rewards.breakdown.kills = killReward
        rewards.total = rewards.total + killReward
    end

    -- 3. Survival time bonus
    local survivalTime = stats.survivalTime or 0
    local survivalIntervals = math.floor(survivalTime / Config.Rewards.SurvivalBonusInterval)
    local survivalReward = survivalIntervals * Config.Rewards.SurvivalBonusCoins
    if survivalReward > 0 then
        rewards.breakdown.survival = survivalReward
        rewards.total = rewards.total + survivalReward
    end

    -- 4. Winner bonus
    if isWinner then
        local winnerReward
        if mode and mode.TeamBased then
            winnerReward = Config.Rewards.TeamWinCoins
        else
            winnerReward = Config.Rewards.WinnerCoins
        end

        rewards.breakdown.winner = winnerReward
        rewards.total = rewards.total + winnerReward

        -- Win streak bonus
        local userId = player.UserId
        state.winStreaks[userId] = (state.winStreaks[userId] or 0) + 1
        local streak = state.winStreaks[userId]

        if streak > 1 then
            local streakBonus = math.min(
                (streak - 1) * Config.Rewards.WinStreakBonus,
                Config.Rewards.MaxStreakBonus
            )
            rewards.breakdown.streak = streakBonus
            rewards.total = rewards.total + streakBonus
            table.insert(rewards.achievements, {
                name = "Win Streak",
                value = streak,
                icon = "🔥",
            })
        end
    else
        -- Reset win streak
        state.winStreaks[player.UserId] = 0
    end

    -- 5. First blood bonus (first kill of round)
    if stats.firstBlood then
        rewards.breakdown.firstBlood = Config.Rewards.FirstBloodBonus
        rewards.total = rewards.total + Config.Rewards.FirstBloodBonus
        table.insert(rewards.achievements, {
            name = "First Blood",
            icon = "🩸",
        })
    end

    -- 6. Last standing bonus (last alive on losing team)
    if stats.lastStanding and not isWinner then
        rewards.breakdown.lastStanding = Config.Rewards.LastStandingBonus
        rewards.total = rewards.total + Config.Rewards.LastStandingBonus
        table.insert(rewards.achievements, {
            name = "Last Standing",
            icon = "💪",
        })
    end

    return rewards
end

--------------------------------------------------------------------------------
-- PUBLIC API
--------------------------------------------------------------------------------

function RewardService.Initialize()
    local Remotes = ReplicatedStorage:FindFirstChild("Remotes")
    if Remotes then
        state.ResultEvent = Remotes:FindFirstChild("ResultEvent")
    end

    print("[RewardService] Initialized!")
end

function RewardService.CalculateRewards(roundResult, participants, mode)
    state.firstBloodClaimed = false

    local winnerIds = {}

    -- Determine winners
    if roundResult.winner then
        winnerIds[roundResult.winner.UserId] = true
    elseif roundResult.winnerTeam and roundResult.winners then
        for _, player in ipairs(roundResult.winners) do
            if player then
                winnerIds[player.UserId] = true
            end
        end
    end

    -- Calculate rewards for each participant
    for _, player in ipairs(participants) do
        if player and player.Parent then
            local userId = player.UserId
            local stats = roundResult.playerStats[userId] or RoundState.CreatePlayerStats()

            local isWinner = winnerIds[userId] == true
            local rewardData = calculatePlayerReward(player, stats, isWinner, mode)

            -- Store in result
            if roundResult.playerStats[userId] then
                roundResult.playerStats[userId].coinsEarned = rewardData.total
                roundResult.playerStats[userId].rewards = rewardData.breakdown
                roundResult.playerStats[userId].achievements = rewardData.achievements
                roundResult.playerStats[userId].isWinner = isWinner
            end

            -- Give rewards
            if rewardData.total > 0 then
                addCoins(player, rewardData.total)
            end

            -- Update kills stat
            if stats.kills and stats.kills > 0 then
                addKills(player, stats.kills)
            end

            -- Update wins
            if isWinner then
                addWins(player, 1)
            end

            RewardService.RewardCalculated:Fire(player, rewardData)

            print("[RewardService]", player.Name, "earned", rewardData.total, "coins")
        end
    end

    return roundResult
end

function RewardService.ClaimFirstBlood(player)
    if state.firstBloodClaimed then return false end
    state.firstBloodClaimed = true
    return true
end

function RewardService.GetWinStreak(player)
    return state.winStreaks[player.UserId] or 0
end

function RewardService.ResetWinStreak(player)
    state.winStreaks[player.UserId] = 0
end

-- Give bonus coins outside of normal reward flow
function RewardService.GiveBonus(player, amount, reason)
    if not player or not player.Parent then return false end

    addCoins(player, amount)

    RewardService.RewardGiven:Fire(player, amount, reason)

    -- Notify client
    if state.ResultEvent then
        state.ResultEvent:FireClient(player, {
            action = RoundState.ResultAction.RewardGiven,
            amount = amount,
            reason = reason,
        })
    end

    return true
end

function RewardService.SetDataManager(dataManager)
    state.DataManager = dataManager
end

return RewardService
