--[[
    RoundResultUI.client.lua
    Animated end-of-round results display for Trade Fate

    Features:
    - Winner announcement with celebration effects
    - Personal stats: kills, coins, survival time, placement
    - Reward breakdown with animated counters
    - Achievements display
    - Top players leaderboard
    - Smooth entrance/exit animations
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

--------------------------------------------------------------------------------
-- WAIT FOR REMOTES
--------------------------------------------------------------------------------

print("[RoundResultUI] Initializing...")

local Remotes = ReplicatedStorage:WaitForChild("Remotes", 30)
if not Remotes then
    warn("[RoundResultUI] Remotes folder not found!")
    return
end

local ResultEvent = Remotes:WaitForChild("ResultEvent", 30)
local RoundEvent = Remotes:WaitForChild("RoundEvent", 30)

local Modules = ReplicatedStorage:WaitForChild("Modules", 10)
local RoundState = require(Modules:WaitForChild("RoundState", 10))

--------------------------------------------------------------------------------
-- THEME
--------------------------------------------------------------------------------

local Theme = {
    Background = Color3.fromRGB(10, 10, 15),
    Card = Color3.fromRGB(25, 25, 35),
    CardLight = Color3.fromRGB(35, 35, 48),
    Accent = Color3.fromRGB(100, 200, 150),
    Gold = Color3.fromRGB(255, 215, 0),
    Silver = Color3.fromRGB(192, 192, 192),
    Bronze = Color3.fromRGB(205, 127, 50),
    Text = Color3.fromRGB(255, 255, 255),
    TextDim = Color3.fromRGB(150, 150, 160),
    TextMuted = Color3.fromRGB(100, 100, 110),
    Winner = Color3.fromRGB(255, 215, 100),
    Danger = Color3.fromRGB(255, 80, 80),
    Success = Color3.fromRGB(80, 255, 120),
}

--------------------------------------------------------------------------------
-- STATE
--------------------------------------------------------------------------------

local resultUI = nil
local isShowing = false

--------------------------------------------------------------------------------
-- HELPERS
--------------------------------------------------------------------------------

local function quickTween(object, props, duration)
    duration = duration or 0.3
    local tween = TweenService:Create(object, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props)
    tween:Play()
    return tween
end

local function bounceTween(object, props, duration)
    duration = duration or 0.4
    local tween = TweenService:Create(object, TweenInfo.new(duration, Enum.EasingStyle.Back, Enum.EasingDirection.Out), props)
    tween:Play()
    return tween
end

local function createCorner(parent, radius)
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, radius or 8)
    corner.Parent = parent
    return corner
end

local function formatTime(seconds)
    local mins = math.floor(seconds / 60)
    local secs = math.floor(seconds % 60)
    if mins > 0 then
        return string.format("%dm %ds", mins, secs)
    end
    return string.format("%ds", secs)
end

local function animateNumber(label, targetValue, duration)
    duration = duration or 0.8
    local startValue = 0
    local elapsed = 0

    local connection
    connection = RunService.RenderStepped:Connect(function(dt)
        elapsed = elapsed + dt
        local progress = math.min(elapsed / duration, 1)
        -- Ease out
        progress = 1 - (1 - progress) ^ 3

        local current = math.floor(startValue + (targetValue - startValue) * progress)
        label.Text = tostring(current)

        if progress >= 1 then
            connection:Disconnect()
            label.Text = tostring(targetValue)
        end
    end)

    return connection
end

--------------------------------------------------------------------------------
-- CREATE UI
--------------------------------------------------------------------------------

local function createStatCard(parent, icon, label, value, color, delay)
    local card = Instance.new("Frame")
    card.Size = UDim2.new(0.23, 0, 1, 0)
    card.BackgroundColor3 = Theme.Card
    card.BorderSizePixel = 0
    card.Parent = parent

    createCorner(card, 12)

    -- Icon
    local iconLabel = Instance.new("TextLabel")
    iconLabel.Size = UDim2.new(1, 0, 0, 35)
    iconLabel.Position = UDim2.new(0, 0, 0, 10)
    iconLabel.BackgroundTransparency = 1
    iconLabel.Text = icon
    iconLabel.TextSize = 28
    iconLabel.Font = Enum.Font.GothamBold
    iconLabel.Parent = card

    -- Value
    local valueLabel = Instance.new("TextLabel")
    valueLabel.Name = "Value"
    valueLabel.Size = UDim2.new(1, 0, 0, 40)
    valueLabel.Position = UDim2.new(0, 0, 0, 45)
    valueLabel.BackgroundTransparency = 1
    valueLabel.Text = "0"
    valueLabel.TextColor3 = color or Theme.Accent
    valueLabel.TextSize = 32
    valueLabel.Font = Enum.Font.GothamBold
    valueLabel.Parent = card

    -- Label
    local labelText = Instance.new("TextLabel")
    labelText.Size = UDim2.new(1, 0, 0, 20)
    labelText.Position = UDim2.new(0, 0, 0, 85)
    labelText.BackgroundTransparency = 1
    labelText.Text = label
    labelText.TextColor3 = Theme.TextMuted
    labelText.TextSize = 14
    labelText.Font = Enum.Font.Gotham
    labelText.Parent = card

    -- Animation
    card.Position = UDim2.new(card.Position.X.Scale, 0, 1, 0)
    task.delay(delay or 0, function()
        bounceTween(card, {Position = UDim2.new(card.Position.X.Scale, 0, 0, 0)}, 0.5)

        task.wait(0.3)
        animateNumber(valueLabel, tonumber(value) or 0, 0.6)
    end)

    return card
end

local function createPlayerRow(parent, data, rank, delay)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, 0, 0, 50)
    row.BackgroundColor3 = (rank <= 3) and Theme.CardLight or Theme.Card
    row.BorderSizePixel = 0
    row.LayoutOrder = rank
    row.Parent = parent

    createCorner(row, 8)

    -- Rank badge
    local rankBadge = Instance.new("Frame")
    rankBadge.Size = UDim2.new(0, 40, 0, 40)
    rankBadge.Position = UDim2.new(0, 5, 0.5, 0)
    rankBadge.AnchorPoint = Vector2.new(0, 0.5)
    rankBadge.BorderSizePixel = 0
    rankBadge.Parent = row

    local rankColor = Theme.TextMuted
    if rank == 1 then rankColor = Theme.Gold
    elseif rank == 2 then rankColor = Theme.Silver
    elseif rank == 3 then rankColor = Theme.Bronze
    end

    rankBadge.BackgroundColor3 = rankColor
    createCorner(rankBadge, 20)

    local rankText = Instance.new("TextLabel")
    rankText.Size = UDim2.new(1, 0, 1, 0)
    rankText.BackgroundTransparency = 1
    rankText.Text = "#" .. rank
    rankText.TextColor3 = (rank <= 3) and Theme.Background or Theme.Text
    rankText.TextSize = 16
    rankText.Font = Enum.Font.GothamBold
    rankText.Parent = rankBadge

    -- Player name
    local nameLabel = Instance.new("TextLabel")
    nameLabel.Size = UDim2.new(0.4, -60, 1, 0)
    nameLabel.Position = UDim2.new(0, 55, 0, 0)
    nameLabel.BackgroundTransparency = 1
    nameLabel.Text = data.name or "Unknown"
    nameLabel.TextColor3 = (rank == 1) and Theme.Gold or Theme.Text
    nameLabel.TextXAlignment = Enum.TextXAlignment.Left
    nameLabel.TextSize = 18
    nameLabel.Font = (rank == 1) and Enum.Font.GothamBold or Enum.Font.Gotham
    nameLabel.Parent = row

    -- Kills
    local killsLabel = Instance.new("TextLabel")
    killsLabel.Size = UDim2.new(0.2, 0, 1, 0)
    killsLabel.Position = UDim2.new(0.45, 0, 0, 0)
    killsLabel.BackgroundTransparency = 1
    killsLabel.Text = (data.kills or 0) .. " kills"
    killsLabel.TextColor3 = Theme.TextDim
    killsLabel.TextSize = 16
    killsLabel.Font = Enum.Font.Gotham
    killsLabel.Parent = row

    -- Survival
    local survivalLabel = Instance.new("TextLabel")
    survivalLabel.Size = UDim2.new(0.2, 0, 1, 0)
    survivalLabel.Position = UDim2.new(0.65, 0, 0, 0)
    survivalLabel.BackgroundTransparency = 1
    survivalLabel.Text = formatTime(data.survivalTime or 0)
    survivalLabel.TextColor3 = Theme.TextDim
    survivalLabel.TextSize = 16
    survivalLabel.Font = Enum.Font.Gotham
    survivalLabel.Parent = row

    -- Coins earned
    local coinsLabel = Instance.new("TextLabel")
    coinsLabel.Size = UDim2.new(0.15, 0, 1, 0)
    coinsLabel.Position = UDim2.new(0.85, 0, 0, 0)
    coinsLabel.BackgroundTransparency = 1
    coinsLabel.Text = "+" .. (data.coinsEarned or 0)
    coinsLabel.TextColor3 = Theme.Gold
    coinsLabel.TextSize = 18
    coinsLabel.Font = Enum.Font.GothamBold
    coinsLabel.Parent = row

    -- Animation
    row.BackgroundTransparency = 1
    row.Position = UDim2.new(-0.5, 0, 0, 0)

    task.delay(delay or 0, function()
        quickTween(row, {Position = UDim2.new(0, 0, 0, 0), BackgroundTransparency = 0}, 0.4)
    end)

    return row
end

local function createRewardRow(parent, label, amount, delay)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, 0, 0, 35)
    row.BackgroundTransparency = 1
    row.Parent = parent

    local labelText = Instance.new("TextLabel")
    labelText.Size = UDim2.new(0.7, 0, 1, 0)
    labelText.BackgroundTransparency = 1
    labelText.Text = label
    labelText.TextColor3 = Theme.TextDim
    labelText.TextXAlignment = Enum.TextXAlignment.Left
    labelText.TextSize = 16
    labelText.Font = Enum.Font.Gotham
    labelText.Parent = row

    local amountText = Instance.new("TextLabel")
    amountText.Name = "Amount"
    amountText.Size = UDim2.new(0.3, 0, 1, 0)
    amountText.Position = UDim2.new(0.7, 0, 0, 0)
    amountText.BackgroundTransparency = 1
    amountText.Text = "0"
    amountText.TextColor3 = Theme.Gold
    amountText.TextXAlignment = Enum.TextXAlignment.Right
    amountText.TextSize = 18
    amountText.Font = Enum.Font.GothamBold
    amountText.Parent = row

    -- Animation
    row.Position = UDim2.new(0.5, 0, 0, 0)
    labelText.TextTransparency = 1
    amountText.TextTransparency = 1

    task.delay(delay or 0, function()
        quickTween(row, {Position = UDim2.new(0, 0, 0, 0)}, 0.3)
        quickTween(labelText, {TextTransparency = 0}, 0.3)
        quickTween(amountText, {TextTransparency = 0}, 0.3)

        task.wait(0.2)
        animateNumber(amountText, amount, 0.4)
    end)

    return row
end

local function createResultUI()
    local screenGui = Instance.new("ScreenGui")
    screenGui.Name = "RoundResultUI"
    screenGui.ResetOnSpawn = false
    screenGui.IgnoreGuiInset = true
    screenGui.DisplayOrder = 150
    screenGui.Enabled = false

    -- Background
    local bg = Instance.new("Frame")
    bg.Name = "Background"
    bg.Size = UDim2.new(1, 0, 1, 0)
    bg.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
    bg.BackgroundTransparency = 0.5
    bg.BorderSizePixel = 0
    bg.Parent = screenGui

    -- Main container
    local container = Instance.new("Frame")
    container.Name = "Container"
    container.Size = UDim2.new(0, 900, 0, 650)
    container.Position = UDim2.new(0.5, 0, 0.5, 0)
    container.AnchorPoint = Vector2.new(0.5, 0.5)
    container.BackgroundColor3 = Theme.Background
    container.BorderSizePixel = 0
    container.ClipsDescendants = true
    container.Parent = screenGui

    createCorner(container, 24)

    -- Header with winner
    local header = Instance.new("Frame")
    header.Name = "Header"
    header.Size = UDim2.new(1, 0, 0, 120)
    header.BackgroundTransparency = 1
    header.Parent = container

    local winnerLabel = Instance.new("TextLabel")
    winnerLabel.Name = "WinnerLabel"
    winnerLabel.Size = UDim2.new(1, 0, 0, 50)
    winnerLabel.Position = UDim2.new(0, 0, 0, 20)
    winnerLabel.BackgroundTransparency = 1
    winnerLabel.Text = "ROUND OVER"
    winnerLabel.TextColor3 = Theme.Winner
    winnerLabel.TextSize = 42
    winnerLabel.Font = Enum.Font.GothamBold
    winnerLabel.Parent = header

    local subtitleLabel = Instance.new("TextLabel")
    subtitleLabel.Name = "Subtitle"
    subtitleLabel.Size = UDim2.new(1, 0, 0, 30)
    subtitleLabel.Position = UDim2.new(0, 0, 0, 75)
    subtitleLabel.BackgroundTransparency = 1
    subtitleLabel.Text = ""
    subtitleLabel.TextColor3 = Theme.TextDim
    subtitleLabel.TextSize = 20
    subtitleLabel.Font = Enum.Font.Gotham
    subtitleLabel.Parent = header

    -- Content area
    local content = Instance.new("Frame")
    content.Name = "Content"
    content.Size = UDim2.new(1, -40, 1, -140)
    content.Position = UDim2.new(0, 20, 0, 125)
    content.BackgroundTransparency = 1
    content.Parent = container

    -- Left side: Personal stats
    local leftPanel = Instance.new("Frame")
    leftPanel.Name = "LeftPanel"
    leftPanel.Size = UDim2.new(0.45, -10, 1, 0)
    leftPanel.BackgroundTransparency = 1
    leftPanel.Parent = content

    local yourStatsTitle = Instance.new("TextLabel")
    yourStatsTitle.Size = UDim2.new(1, 0, 0, 30)
    yourStatsTitle.BackgroundTransparency = 1
    yourStatsTitle.Text = "YOUR STATS"
    yourStatsTitle.TextColor3 = Theme.TextDim
    yourStatsTitle.TextXAlignment = Enum.TextXAlignment.Left
    yourStatsTitle.TextSize = 16
    yourStatsTitle.Font = Enum.Font.GothamBold
    yourStatsTitle.Parent = leftPanel

    -- Stats grid
    local statsGrid = Instance.new("Frame")
    statsGrid.Name = "StatsGrid"
    statsGrid.Size = UDim2.new(1, 0, 0, 120)
    statsGrid.Position = UDim2.new(0, 0, 0, 35)
    statsGrid.BackgroundTransparency = 1
    statsGrid.Parent = leftPanel

    local statsLayout = Instance.new("UIListLayout")
    statsLayout.FillDirection = Enum.FillDirection.Horizontal
    statsLayout.Padding = UDim.new(0.02, 0)
    statsLayout.SortOrder = Enum.SortOrder.LayoutOrder
    statsLayout.Parent = statsGrid

    -- Rewards section
    local rewardsTitle = Instance.new("TextLabel")
    rewardsTitle.Size = UDim2.new(1, 0, 0, 30)
    rewardsTitle.Position = UDim2.new(0, 0, 0, 170)
    rewardsTitle.BackgroundTransparency = 1
    rewardsTitle.Text = "REWARDS"
    rewardsTitle.TextColor3 = Theme.TextDim
    rewardsTitle.TextXAlignment = Enum.TextXAlignment.Left
    rewardsTitle.TextSize = 16
    rewardsTitle.Font = Enum.Font.GothamBold
    rewardsTitle.Parent = leftPanel

    local rewardsFrame = Instance.new("Frame")
    rewardsFrame.Name = "RewardsFrame"
    rewardsFrame.Size = UDim2.new(1, 0, 0, 180)
    rewardsFrame.Position = UDim2.new(0, 0, 0, 205)
    rewardsFrame.BackgroundColor3 = Theme.Card
    rewardsFrame.Parent = leftPanel
    createCorner(rewardsFrame, 12)

    local rewardsContent = Instance.new("Frame")
    rewardsContent.Name = "Content"
    rewardsContent.Size = UDim2.new(1, -30, 1, -20)
    rewardsContent.Position = UDim2.new(0, 15, 0, 10)
    rewardsContent.BackgroundTransparency = 1
    rewardsContent.Parent = rewardsFrame

    local rewardsLayout = Instance.new("UIListLayout")
    rewardsLayout.Padding = UDim.new(0, 5)
    rewardsLayout.SortOrder = Enum.SortOrder.LayoutOrder
    rewardsLayout.Parent = rewardsContent

    -- Total line
    local totalFrame = Instance.new("Frame")
    totalFrame.Name = "TotalFrame"
    totalFrame.Size = UDim2.new(1, 0, 0, 50)
    totalFrame.Position = UDim2.new(0, 0, 0, 395)
    totalFrame.BackgroundColor3 = Theme.CardLight
    totalFrame.Parent = leftPanel
    createCorner(totalFrame, 10)

    local totalLabel = Instance.new("TextLabel")
    totalLabel.Size = UDim2.new(0.5, 0, 1, 0)
    totalLabel.Position = UDim2.new(0, 15, 0, 0)
    totalLabel.BackgroundTransparency = 1
    totalLabel.Text = "TOTAL EARNED"
    totalLabel.TextColor3 = Theme.Text
    totalLabel.TextXAlignment = Enum.TextXAlignment.Left
    totalLabel.TextSize = 18
    totalLabel.Font = Enum.Font.GothamBold
    totalLabel.Parent = totalFrame

    local totalAmount = Instance.new("TextLabel")
    totalAmount.Name = "TotalAmount"
    totalAmount.Size = UDim2.new(0.5, -15, 1, 0)
    totalAmount.Position = UDim2.new(0.5, 0, 0, 0)
    totalAmount.BackgroundTransparency = 1
    totalAmount.Text = "0"
    totalAmount.TextColor3 = Theme.Gold
    totalAmount.TextXAlignment = Enum.TextXAlignment.Right
    totalAmount.TextSize = 28
    totalAmount.Font = Enum.Font.GothamBold
    totalAmount.Parent = totalFrame

    -- Right side: Leaderboard
    local rightPanel = Instance.new("Frame")
    rightPanel.Name = "RightPanel"
    rightPanel.Size = UDim2.new(0.55, -10, 1, 0)
    rightPanel.Position = UDim2.new(0.45, 10, 0, 0)
    rightPanel.BackgroundTransparency = 1
    rightPanel.Parent = content

    local leaderboardTitle = Instance.new("TextLabel")
    leaderboardTitle.Size = UDim2.new(1, 0, 0, 30)
    leaderboardTitle.BackgroundTransparency = 1
    leaderboardTitle.Text = "LEADERBOARD"
    leaderboardTitle.TextColor3 = Theme.TextDim
    leaderboardTitle.TextXAlignment = Enum.TextXAlignment.Left
    leaderboardTitle.TextSize = 16
    leaderboardTitle.Font = Enum.Font.GothamBold
    leaderboardTitle.Parent = rightPanel

    local leaderboardScroll = Instance.new("ScrollingFrame")
    leaderboardScroll.Name = "Leaderboard"
    leaderboardScroll.Size = UDim2.new(1, 0, 1, -40)
    leaderboardScroll.Position = UDim2.new(0, 0, 0, 40)
    leaderboardScroll.BackgroundTransparency = 1
    leaderboardScroll.ScrollBarThickness = 4
    leaderboardScroll.ScrollBarImageColor3 = Theme.TextMuted
    leaderboardScroll.BorderSizePixel = 0
    leaderboardScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
    leaderboardScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
    leaderboardScroll.Parent = rightPanel

    local leaderboardLayout = Instance.new("UIListLayout")
    leaderboardLayout.Padding = UDim.new(0, 8)
    leaderboardLayout.SortOrder = Enum.SortOrder.LayoutOrder
    leaderboardLayout.Parent = leaderboardScroll

    screenGui.Parent = playerGui
    return screenGui
end

--------------------------------------------------------------------------------
-- SHOW/HIDE
--------------------------------------------------------------------------------

local function showResults(result)
    if isShowing then return end
    isShowing = true

    if not resultUI then
        resultUI = createResultUI()
    end

    local container = resultUI.Container
    local header = container.Header
    local content = container.Content
    local leftPanel = content.LeftPanel
    local rightPanel = content.RightPanel

    -- Reset positions
    container.Position = UDim2.new(0.5, 0, 1.5, 0)
    container.Size = UDim2.new(0, 0, 0, 0)

    -- Clear old data
    for _, child in ipairs(leftPanel.StatsGrid:GetChildren()) do
        if not child:IsA("UIListLayout") then child:Destroy() end
    end
    for _, child in ipairs(leftPanel.RewardsFrame.Content:GetChildren()) do
        if not child:IsA("UIListLayout") then child:Destroy() end
    end
    for _, child in ipairs(rightPanel.Leaderboard:GetChildren()) do
        if not child:IsA("UIListLayout") then child:Destroy() end
    end

    -- Set winner text
    local winnerLabel = header:FindFirstChild("WinnerLabel")
    local subtitleLabel = header:FindFirstChild("Subtitle")

    if result.winnerName then
        winnerLabel.Text = result.winnerName .. " WINS!"
        winnerLabel.TextColor3 = Theme.Winner
    elseif result.winnerTeam then
        winnerLabel.Text = "TEAM " .. result.winnerTeam .. " WINS!"
        winnerLabel.TextColor3 = Theme.Winner
    else
        winnerLabel.Text = "ROUND OVER"
        winnerLabel.TextColor3 = Theme.Text
    end

    -- Subtitle
    local durationStr = formatTime(result.duration or 0)
    subtitleLabel.Text = (result.mode or "FFA") .. " on " .. (result.map or "Unknown") .. " - " .. durationStr

    -- Enable and animate in
    resultUI.Enabled = true

    bounceTween(container, {
        Position = UDim2.new(0.5, 0, 0.5, 0),
        Size = UDim2.new(0, 900, 0, 650)
    }, 0.5)

    task.wait(0.3)

    -- Get my stats
    local myStats = result.playerStats and result.playerStats[player.UserId]
    local myRewards = myStats and myStats.rewards or {}
    local myAchievements = myStats and myStats.achievements or {}

    -- Create stat cards
    local statsGrid = leftPanel.StatsGrid

    createStatCard(statsGrid, "⚔️", "KILLS", myStats and myStats.kills or 0, Theme.Danger, 0.1)
    createStatCard(statsGrid, "🏆", "PLACEMENT", myStats and myStats.placement or "?", Theme.Accent, 0.2)
    createStatCard(statsGrid, "⏱️", "SURVIVED", formatTime(myStats and myStats.survivalTime or 0), Theme.TextDim, 0.3)
    createStatCard(statsGrid, "💀", "DEATHS", myStats and myStats.deaths or 0, Theme.TextMuted, 0.4)

    -- Create reward rows
    local rewardsContent = leftPanel.RewardsFrame.Content
    local totalCoins = 0
    local rowDelay = 0.5

    if myRewards.participation then
        createRewardRow(rewardsContent, "Participation", myRewards.participation, rowDelay)
        totalCoins = totalCoins + myRewards.participation
        rowDelay = rowDelay + 0.1
    end

    if myRewards.kills and myRewards.kills > 0 then
        createRewardRow(rewardsContent, "Kill Bonus", myRewards.kills, rowDelay)
        totalCoins = totalCoins + myRewards.kills
        rowDelay = rowDelay + 0.1
    end

    if myRewards.survival and myRewards.survival > 0 then
        createRewardRow(rewardsContent, "Survival Bonus", myRewards.survival, rowDelay)
        totalCoins = totalCoins + myRewards.survival
        rowDelay = rowDelay + 0.1
    end

    if myRewards.winner then
        createRewardRow(rewardsContent, "Winner Bonus", myRewards.winner, rowDelay)
        totalCoins = totalCoins + myRewards.winner
        rowDelay = rowDelay + 0.1
    end

    if myRewards.streak and myRewards.streak > 0 then
        createRewardRow(rewardsContent, "Win Streak", myRewards.streak, rowDelay)
        totalCoins = totalCoins + myRewards.streak
        rowDelay = rowDelay + 0.1
    end

    if myRewards.firstBlood then
        createRewardRow(rewardsContent, "First Blood", myRewards.firstBlood, rowDelay)
        totalCoins = totalCoins + myRewards.firstBlood
        rowDelay = rowDelay + 0.1
    end

    -- Total
    task.delay(rowDelay + 0.2, function()
        local totalAmount = leftPanel.TotalFrame:FindFirstChild("TotalAmount")
        if totalAmount then
            animateNumber(totalAmount, myStats and myStats.coinsEarned or totalCoins, 0.8)
        end
    end)

    -- Create leaderboard
    local leaderboard = rightPanel.Leaderboard
    local topPlayers = result.topPlayers or {}

    for i, playerData in ipairs(topPlayers) do
        if i <= 10 then
            createPlayerRow(leaderboard, playerData, i, 0.4 + (i * 0.08))
        end
    end
end

local function hideResults()
    if not isShowing then return end
    if not resultUI then return end

    local container = resultUI.Container

    quickTween(container, {
        Position = UDim2.new(0.5, 0, -0.5, 0),
        Size = UDim2.new(0, 800, 0, 550)
    }, 0.3)

    task.wait(0.3)
    resultUI.Enabled = false
    isShowing = false
end

--------------------------------------------------------------------------------
-- EVENT HANDLERS
--------------------------------------------------------------------------------

ResultEvent.OnClientEvent:Connect(function(packet)
    if not packet or not packet.action then return end

    if packet.action == RoundState.ResultAction.ShowResults then
        showResults(packet.result or {})

    elseif packet.action == RoundState.ResultAction.RewardGiven then
        -- Bonus notification (not part of round end)
        print("[RoundResultUI] Bonus received:", packet.amount, packet.reason)
    end
end)

-- Auto-hide on phase change
RoundEvent.OnClientEvent:Connect(function(packet)
    if not packet or not packet.action then return end

    if packet.action == RoundState.RoundAction.PhaseChange then
        local phase = packet.data and packet.data.phase

        if phase == "Voting" or phase == "Intermission" then
            hideResults()
        end
    end
end)

--------------------------------------------------------------------------------
-- INITIALIZATION
--------------------------------------------------------------------------------

print("[RoundResultUI] Initialized!")
