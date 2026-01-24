--[[
    RoundHUD.client.lua
    In-game HUD showing round status, timer, and player count

    Features:
    - Status bar at top of screen
    - Round timer with urgency animation
    - Mode and map display
    - Alive player count
    - Kill feed / notifications
    - Phase indicators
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

print("[RoundHUD] Initializing...")

local Remotes = ReplicatedStorage:WaitForChild("Remotes", 30)
if not Remotes then
    warn("[RoundHUD] Remotes folder not found!")
    return
end

local RoundEvent = Remotes:WaitForChild("RoundEvent", 30)

local Modules = ReplicatedStorage:WaitForChild("Modules", 10)
local RoundState = require(Modules:WaitForChild("RoundState", 10))

--------------------------------------------------------------------------------
-- THEME
--------------------------------------------------------------------------------

local Theme = {
    Background = Color3.fromRGB(15, 15, 20),
    BackgroundLight = Color3.fromRGB(25, 25, 35),
    Card = Color3.fromRGB(35, 35, 48),
    Accent = Color3.fromRGB(100, 200, 150),
    Warning = Color3.fromRGB(255, 180, 50),
    Danger = Color3.fromRGB(255, 80, 80),
    Text = Color3.fromRGB(255, 255, 255),
    TextDim = Color3.fromRGB(150, 150, 160),
}

--------------------------------------------------------------------------------
-- STATE
--------------------------------------------------------------------------------

local state = {
    phase = "Idle",
    mode = "",
    map = "",
    timeRemaining = 0,
    status = "",
}

local roundHUD = nil
local killFeedItems = {}
local maxKillFeed = 5

--------------------------------------------------------------------------------
-- HELPERS
--------------------------------------------------------------------------------

local function quickTween(object, props, duration)
    duration = duration or 0.3
    local tween = TweenService:Create(object, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props)
    tween:Play()
    return tween
end

local function formatTime(seconds)
    local mins = math.floor(seconds / 60)
    local secs = math.floor(seconds % 60)
    return string.format("%d:%02d", mins, secs)
end

--------------------------------------------------------------------------------
-- CREATE HUD
--------------------------------------------------------------------------------

local function createRoundHUD()
    local screenGui = Instance.new("ScreenGui")
    screenGui.Name = "RoundHUD"
    screenGui.ResetOnSpawn = false
    screenGui.IgnoreGuiInset = true
    screenGui.DisplayOrder = 10

    -- Top bar container
    local topBar = Instance.new("Frame")
    topBar.Name = "TopBar"
    topBar.Size = UDim2.new(0, 400, 0, 60)
    topBar.Position = UDim2.new(0.5, 0, 0, 10)
    topBar.AnchorPoint = Vector2.new(0.5, 0)
    topBar.BackgroundColor3 = Theme.Background
    topBar.BackgroundTransparency = 0.3
    topBar.BorderSizePixel = 0
    topBar.Parent = screenGui

    local topBarCorner = Instance.new("UICorner")
    topBarCorner.CornerRadius = UDim.new(0, 12)
    topBarCorner.Parent = topBar

    -- Timer (center)
    local timerFrame = Instance.new("Frame")
    timerFrame.Name = "TimerFrame"
    timerFrame.Size = UDim2.new(0, 100, 0, 45)
    timerFrame.Position = UDim2.new(0.5, 0, 0.5, 0)
    timerFrame.AnchorPoint = Vector2.new(0.5, 0.5)
    timerFrame.BackgroundColor3 = Theme.Card
    timerFrame.Parent = topBar

    local timerCorner = Instance.new("UICorner")
    timerCorner.CornerRadius = UDim.new(0, 8)
    timerCorner.Parent = timerFrame

    local timerLabel = Instance.new("TextLabel")
    timerLabel.Name = "Timer"
    timerLabel.Size = UDim2.new(1, 0, 1, 0)
    timerLabel.BackgroundTransparency = 1
    timerLabel.Text = "0:00"
    timerLabel.TextColor3 = Theme.Accent
    timerLabel.TextSize = 28
    timerLabel.Font = Enum.Font.GothamBold
    timerLabel.Parent = timerFrame

    -- Mode (left)
    local modeLabel = Instance.new("TextLabel")
    modeLabel.Name = "Mode"
    modeLabel.Size = UDim2.new(0, 130, 0, 25)
    modeLabel.Position = UDim2.new(0, 15, 0, 8)
    modeLabel.BackgroundTransparency = 1
    modeLabel.Text = ""
    modeLabel.TextColor3 = Theme.Text
    modeLabel.TextXAlignment = Enum.TextXAlignment.Left
    modeLabel.TextSize = 16
    modeLabel.Font = Enum.Font.GothamBold
    modeLabel.Parent = topBar

    local mapLabel = Instance.new("TextLabel")
    mapLabel.Name = "Map"
    mapLabel.Size = UDim2.new(0, 130, 0, 20)
    mapLabel.Position = UDim2.new(0, 15, 0, 32)
    mapLabel.BackgroundTransparency = 1
    mapLabel.Text = ""
    mapLabel.TextColor3 = Theme.TextDim
    mapLabel.TextXAlignment = Enum.TextXAlignment.Left
    mapLabel.TextSize = 12
    mapLabel.Font = Enum.Font.Gotham
    mapLabel.Parent = topBar

    -- Alive count (right)
    local aliveFrame = Instance.new("Frame")
    aliveFrame.Name = "AliveFrame"
    aliveFrame.Size = UDim2.new(0, 80, 0, 45)
    aliveFrame.Position = UDim2.new(1, -95, 0.5, 0)
    aliveFrame.AnchorPoint = Vector2.new(0, 0.5)
    aliveFrame.BackgroundTransparency = 1
    aliveFrame.Parent = topBar

    local aliveIcon = Instance.new("TextLabel")
    aliveIcon.Size = UDim2.new(0, 30, 1, 0)
    aliveIcon.BackgroundTransparency = 1
    aliveIcon.Text = "👥"
    aliveIcon.TextSize = 20
    aliveIcon.Parent = aliveFrame

    local aliveLabel = Instance.new("TextLabel")
    aliveLabel.Name = "AliveCount"
    aliveLabel.Size = UDim2.new(0, 50, 1, 0)
    aliveLabel.Position = UDim2.new(0, 30, 0, 0)
    aliveLabel.BackgroundTransparency = 1
    aliveLabel.Text = "0"
    aliveLabel.TextColor3 = Theme.Text
    aliveLabel.TextXAlignment = Enum.TextXAlignment.Left
    aliveLabel.TextSize = 24
    aliveLabel.Font = Enum.Font.GothamBold
    aliveLabel.Parent = aliveFrame

    -- Status bar (below top bar)
    local statusBar = Instance.new("Frame")
    statusBar.Name = "StatusBar"
    statusBar.Size = UDim2.new(0, 500, 0, 40)
    statusBar.Position = UDim2.new(0.5, 0, 0, 80)
    statusBar.AnchorPoint = Vector2.new(0.5, 0)
    statusBar.BackgroundColor3 = Theme.Background
    statusBar.BackgroundTransparency = 0.5
    statusBar.BorderSizePixel = 0
    statusBar.Visible = false
    statusBar.Parent = screenGui

    local statusCorner = Instance.new("UICorner")
    statusCorner.CornerRadius = UDim.new(0, 8)
    statusCorner.Parent = statusBar

    local statusLabel = Instance.new("TextLabel")
    statusLabel.Name = "StatusText"
    statusLabel.Size = UDim2.new(1, 0, 1, 0)
    statusLabel.BackgroundTransparency = 1
    statusLabel.Text = ""
    statusLabel.TextColor3 = Theme.Text
    statusLabel.TextSize = 18
    statusLabel.Font = Enum.Font.GothamBold
    statusLabel.Parent = statusBar

    -- Kill feed (right side)
    local killFeed = Instance.new("Frame")
    killFeed.Name = "KillFeed"
    killFeed.Size = UDim2.new(0, 300, 0, 200)
    killFeed.Position = UDim2.new(1, -20, 0, 80)
    killFeed.AnchorPoint = Vector2.new(1, 0)
    killFeed.BackgroundTransparency = 1
    killFeed.Parent = screenGui

    local killFeedLayout = Instance.new("UIListLayout")
    killFeedLayout.Padding = UDim.new(0, 5)
    killFeedLayout.SortOrder = Enum.SortOrder.LayoutOrder
    killFeedLayout.VerticalAlignment = Enum.VerticalAlignment.Top
    killFeedLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
    killFeedLayout.Parent = killFeed

    -- Phase indicator (bottom center)
    local phaseIndicator = Instance.new("Frame")
    phaseIndicator.Name = "PhaseIndicator"
    phaseIndicator.Size = UDim2.new(0, 200, 0, 30)
    phaseIndicator.Position = UDim2.new(0.5, 0, 1, -50)
    phaseIndicator.AnchorPoint = Vector2.new(0.5, 1)
    phaseIndicator.BackgroundColor3 = Theme.Card
    phaseIndicator.BackgroundTransparency = 0.5
    phaseIndicator.Visible = false
    phaseIndicator.Parent = screenGui

    local phaseCorner = Instance.new("UICorner")
    phaseCorner.CornerRadius = UDim.new(0, 6)
    phaseCorner.Parent = phaseIndicator

    local phaseLabel = Instance.new("TextLabel")
    phaseLabel.Name = "PhaseText"
    phaseLabel.Size = UDim2.new(1, 0, 1, 0)
    phaseLabel.BackgroundTransparency = 1
    phaseLabel.Text = "INTERMISSION"
    phaseLabel.TextColor3 = Theme.TextDim
    phaseLabel.TextSize = 14
    phaseLabel.Font = Enum.Font.GothamBold
    phaseLabel.Parent = phaseIndicator

    screenGui.Parent = playerGui
    return screenGui
end

--------------------------------------------------------------------------------
-- UPDATE FUNCTIONS
--------------------------------------------------------------------------------

local function updateTimer(time)
    if not roundHUD then return end

    local timerFrame = roundHUD.TopBar:FindFirstChild("TimerFrame")
    if not timerFrame then return end

    local timerLabel = timerFrame:FindFirstChild("Timer")
    if timerLabel then
        timerLabel.Text = formatTime(time)

        -- Urgency colors
        if time <= 10 then
            timerLabel.TextColor3 = Theme.Danger
            -- Pulse effect
            quickTween(timerFrame, {Size = UDim2.new(0, 110, 0, 50)}, 0.2)
            task.delay(0.2, function()
                if timerFrame.Parent then
                    quickTween(timerFrame, {Size = UDim2.new(0, 100, 0, 45)}, 0.2)
                end
            end)
        elseif time <= 30 then
            timerLabel.TextColor3 = Theme.Warning
        else
            timerLabel.TextColor3 = Theme.Accent
        end
    end
end

local function updateModeMap(mode, map)
    if not roundHUD then return end

    local modeLabel = roundHUD.TopBar:FindFirstChild("Mode")
    local mapLabel = roundHUD.TopBar:FindFirstChild("Map")

    if modeLabel then
        modeLabel.Text = mode or ""
    end
    if mapLabel then
        mapLabel.Text = map or ""
    end
end

local function updateStatus(text)
    if not roundHUD then return end

    local statusBar = roundHUD:FindFirstChild("StatusBar")
    if not statusBar then return end

    if text and text ~= "" then
        local statusText = statusBar:FindFirstChild("StatusText")
        if statusText then
            statusText.Text = text
        end
        statusBar.Visible = true

        -- Animate in if needed
        if statusBar.Position.Y.Offset < 75 then
            statusBar.Position = UDim2.new(0.5, 0, 0, 60)
            quickTween(statusBar, {Position = UDim2.new(0.5, 0, 0, 80)}, 0.3)
        end
    else
        statusBar.Visible = false
    end
end

local function updatePhase(phase)
    if not roundHUD then return end

    local phaseIndicator = roundHUD:FindFirstChild("PhaseIndicator")
    if not phaseIndicator then return end

    local phaseText = phaseIndicator:FindFirstChild("PhaseText")
    if not phaseText then return end

    local phaseNames = {
        Idle = "WAITING FOR PLAYERS",
        Intermission = "INTERMISSION",
        Voting = "VOTING",
        Loading = "LOADING MAP",
        Starting = "STARTING",
        InRound = "",
        RoundEnd = "ROUND OVER",
        Cleanup = "CLEANUP",
    }

    local displayText = phaseNames[phase] or phase:upper()

    if displayText == "" then
        phaseIndicator.Visible = false
    else
        phaseText.Text = displayText
        phaseIndicator.Visible = true
    end

    -- Color based on phase
    if phase == "InRound" then
        phaseText.TextColor3 = Theme.Accent
    elseif phase == "Voting" then
        phaseText.TextColor3 = Theme.Warning
    elseif phase == "RoundEnd" then
        phaseText.TextColor3 = Theme.Danger
    else
        phaseText.TextColor3 = Theme.TextDim
    end
end

local function showTopBar(show)
    if not roundHUD then return end

    local topBar = roundHUD:FindFirstChild("TopBar")
    if topBar then
        if show then
            topBar.Position = UDim2.new(0.5, 0, 0, -70)
            topBar.Visible = true
            quickTween(topBar, {Position = UDim2.new(0.5, 0, 0, 10)}, 0.4)
        else
            quickTween(topBar, {Position = UDim2.new(0.5, 0, 0, -70)}, 0.3)
            task.delay(0.3, function()
                if topBar.Position.Y.Offset < 0 then
                    topBar.Visible = false
                end
            end)
        end
    end
end

--------------------------------------------------------------------------------
-- KILL FEED
--------------------------------------------------------------------------------

local function addKillFeedItem(text, color)
    if not roundHUD then return end

    local killFeed = roundHUD:FindFirstChild("KillFeed")
    if not killFeed then return end

    local item = Instance.new("Frame")
    item.Size = UDim2.new(0, 280, 0, 25)
    item.BackgroundColor3 = Theme.Background
    item.BackgroundTransparency = 0.5
    item.LayoutOrder = #killFeedItems + 1
    item.Parent = killFeed

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 4)
    corner.Parent = item

    local label = Instance.new("TextLabel")
    label.Size = UDim2.new(1, -10, 1, 0)
    label.Position = UDim2.new(0, 5, 0, 0)
    label.BackgroundTransparency = 1
    label.Text = text
    label.TextColor3 = color or Theme.Text
    label.TextXAlignment = Enum.TextXAlignment.Right
    label.TextSize = 14
    label.Font = Enum.Font.Gotham
    label.TextTruncate = Enum.TextTruncate.AtEnd
    label.Parent = item

    table.insert(killFeedItems, item)

    -- Animate in
    item.Position = UDim2.new(0.5, 0, 0, 0)
    item.BackgroundTransparency = 1
    label.TextTransparency = 1
    quickTween(item, {Position = UDim2.new(0, 0, 0, 0), BackgroundTransparency = 0.5}, 0.3)
    quickTween(label, {TextTransparency = 0}, 0.3)

    -- Remove old items
    while #killFeedItems > maxKillFeed do
        local oldItem = table.remove(killFeedItems, 1)
        quickTween(oldItem, {BackgroundTransparency = 1}, 0.2)
        task.delay(0.2, function()
            if oldItem.Parent then oldItem:Destroy() end
        end)
    end

    -- Auto-remove after 5 seconds
    task.delay(5, function()
        for i, v in ipairs(killFeedItems) do
            if v == item then
                table.remove(killFeedItems, i)
                break
            end
        end

        if item.Parent then
            quickTween(item, {BackgroundTransparency = 1}, 0.3)
            task.delay(0.3, function()
                if item.Parent then item:Destroy() end
            end)
        end
    end)
end

--------------------------------------------------------------------------------
-- EVENT HANDLERS
--------------------------------------------------------------------------------

RoundEvent.OnClientEvent:Connect(function(packet)
    if not packet or not packet.action then return end

    local action = packet.action
    local data = packet.data

    if action == RoundState.RoundAction.PhaseChange then
        state.phase = data.phase
        updatePhase(data.phase)

        if data.phase == "InRound" then
            showTopBar(true)
            updateModeMap(data.modeDisplay or data.mode, data.mapDisplay or data.map)
        elseif data.phase == "Idle" or data.phase == "Cleanup" then
            showTopBar(false)
        end

    elseif action == RoundState.RoundAction.TimerUpdate then
        state.timeRemaining = data.timeRemaining
        updateTimer(data.timeRemaining)

    elseif action == RoundState.RoundAction.StatusUpdate then
        updateStatus(data.status)

    elseif action == RoundState.RoundAction.RoundStart then
        showTopBar(true)
        updateModeMap(data.modeDisplay, data.mapDisplay)
        updateTimer(data.duration or 180)

    elseif action == RoundState.RoundAction.PlayerDied then
        local text = data.player .. " was eliminated"
        if data.killer then
            text = data.killer .. " ⚔️ " .. data.player
        end
        addKillFeedItem(text, Theme.Danger)

    elseif action == RoundState.RoundAction.RoundEnd then
        updatePhase("RoundEnd")
    end
end)

--------------------------------------------------------------------------------
-- LISTEN TO REPLICATED VALUES (FALLBACK)
--------------------------------------------------------------------------------

local function connectToStatusValue()
    local RS = ReplicatedStorage:FindFirstChild("RoundSystemSettings")
    if not RS then return end

    local StatusValue = RS:FindFirstChild("Status")
    if StatusValue then
        StatusValue.Changed:Connect(function()
            updateStatus(StatusValue.Value)
        end)
    end

    local TimerValue = RS:FindFirstChild("Timer")
    if TimerValue then
        TimerValue.Changed:Connect(function()
            updateTimer(TimerValue.Value)
        end)
    end

    local PhaseValue = RS:FindFirstChild("Phase")
    if PhaseValue then
        PhaseValue.Changed:Connect(function()
            updatePhase(PhaseValue.Value)
        end)
    end

    local ModeValue = RS:FindFirstChild("CurrentMode")
    if ModeValue then
        ModeValue.Changed:Connect(function()
            local topBar = roundHUD and roundHUD:FindFirstChild("TopBar")
            if topBar then
                local modeLabel = topBar:FindFirstChild("Mode")
                if modeLabel then
                    modeLabel.Text = ModeValue.Value or ""
                end
            end
        end)
    end
end

--------------------------------------------------------------------------------
-- INITIALIZATION
--------------------------------------------------------------------------------

roundHUD = createRoundHUD()
connectToStatusValue()

print("[RoundHUD] Initialized!")
