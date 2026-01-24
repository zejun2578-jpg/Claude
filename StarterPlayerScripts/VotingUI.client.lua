--[[
    VotingUI.client.lua
    Professional, interactive voting UI for Trade Fate

    Features:
    - Glassmorphism design with blur effects
    - Animated vote counts
    - Visual feedback on selection
    - Live vote sync
    - Chaos forecast preview
    - Timer countdown with urgency animation
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

--------------------------------------------------------------------------------
-- WAIT FOR REMOTES
--------------------------------------------------------------------------------

print("[VotingUI] Initializing...")

local Remotes = ReplicatedStorage:WaitForChild("Remotes", 30)
if not Remotes then
    warn("[VotingUI] Remotes folder not found!")
    return
end

local VotingEvent = Remotes:WaitForChild("VotingEvent", 30)
local RoundEvent = Remotes:WaitForChild("RoundEvent", 30)
local ChaosEvent = Remotes:WaitForChild("ChaosEvent", 30)

local Modules = ReplicatedStorage:WaitForChild("Modules", 10)
local RoundState = require(Modules:WaitForChild("RoundState", 10))

--------------------------------------------------------------------------------
-- UI THEME
--------------------------------------------------------------------------------

local Theme = {
    Background = Color3.fromRGB(15, 15, 20),
    BackgroundLight = Color3.fromRGB(25, 25, 35),
    Card = Color3.fromRGB(35, 35, 45),
    CardHover = Color3.fromRGB(45, 45, 60),
    CardSelected = Color3.fromRGB(40, 90, 70),
    Accent = Color3.fromRGB(100, 200, 150),
    AccentDim = Color3.fromRGB(60, 140, 100),
    Danger = Color3.fromRGB(255, 80, 80),
    Warning = Color3.fromRGB(255, 180, 50),
    Text = Color3.fromRGB(255, 255, 255),
    TextDim = Color3.fromRGB(150, 150, 160),
    TextMuted = Color3.fromRGB(100, 100, 110),

    -- Map card gradients
    MapColors = {
        Color3.fromRGB(80, 130, 200),
        Color3.fromRGB(130, 80, 200),
        Color3.fromRGB(200, 80, 130),
        Color3.fromRGB(80, 200, 130),
        Color3.fromRGB(200, 150, 80),
        Color3.fromRGB(80, 180, 200),
    },
}

--------------------------------------------------------------------------------
-- STATE
--------------------------------------------------------------------------------

local state = {
    isOpen = false,
    isLocked = false,
    timeRemaining = 0,

    mapVotes = {},
    modeVotes = {},
    myMapVote = nil,
    myModeVote = nil,

    maps = {},
    modes = {},
    chaosForecast = {},
}

-- UI References
local votingUI = nil
local mapCards = {}
local modeButtons = {}

--------------------------------------------------------------------------------
-- TWEEN HELPERS
--------------------------------------------------------------------------------

local function quickTween(object, props, duration)
    duration = duration or 0.2
    local tween = TweenService:Create(object, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props)
    tween:Play()
    return tween
end

local function bounceTween(object, props, duration)
    duration = duration or 0.3
    local tween = TweenService:Create(object, TweenInfo.new(duration, Enum.EasingStyle.Back, Enum.EasingDirection.Out), props)
    tween:Play()
    return tween
end

--------------------------------------------------------------------------------
-- CREATE UI ELEMENTS
--------------------------------------------------------------------------------

local function createCorner(parent, radius)
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, radius or 8)
    corner.Parent = parent
    return corner
end

local function createStroke(parent, color, thickness)
    local stroke = Instance.new("UIStroke")
    stroke.Color = color or Theme.Accent
    stroke.Thickness = thickness or 2
    stroke.Transparency = 0.5
    stroke.Parent = parent
    return stroke
end

local function createShadow(parent)
    local shadow = Instance.new("ImageLabel")
    shadow.Name = "Shadow"
    shadow.BackgroundTransparency = 1
    shadow.Image = "rbxassetid://5554236805"
    shadow.ImageColor3 = Color3.fromRGB(0, 0, 0)
    shadow.ImageTransparency = 0.6
    shadow.ScaleType = Enum.ScaleType.Slice
    shadow.SliceCenter = Rect.new(23, 23, 277, 277)
    shadow.Size = UDim2.new(1, 30, 1, 30)
    shadow.Position = UDim2.new(0, -15, 0, -10)
    shadow.ZIndex = -1
    shadow.Parent = parent
    return shadow
end

--------------------------------------------------------------------------------
-- CREATE MODE BUTTON
--------------------------------------------------------------------------------

local function createModeButton(parent, modeData, index)
    local button = Instance.new("TextButton")
    button.Name = modeData.name
    button.Size = UDim2.new(1, 0, 0, 90)
    button.BackgroundColor3 = Theme.Card
    button.BorderSizePixel = 0
    button.AutoButtonColor = false
    button.Text = ""
    button.LayoutOrder = index
    button.ClipsDescendants = true

    createCorner(button, 12)

    -- Glow effect (hidden by default)
    local glow = Instance.new("Frame")
    glow.Name = "Glow"
    glow.Size = UDim2.new(1, 0, 1, 0)
    glow.BackgroundColor3 = Theme.Accent
    glow.BackgroundTransparency = 1
    glow.BorderSizePixel = 0
    glow.ZIndex = 0
    glow.Parent = button
    createCorner(glow, 12)

    -- Content container
    local content = Instance.new("Frame")
    content.Name = "Content"
    content.Size = UDim2.new(1, 0, 1, 0)
    content.BackgroundTransparency = 1
    content.Parent = button

    -- Icon
    local icon = Instance.new("ImageLabel")
    icon.Name = "Icon"
    icon.Size = UDim2.new(0, 50, 0, 50)
    icon.Position = UDim2.new(0, 15, 0.5, 0)
    icon.AnchorPoint = Vector2.new(0, 0.5)
    icon.BackgroundTransparency = 1
    icon.Image = modeData.icon or "rbxassetid://6031075938"
    icon.ImageColor3 = Theme.Text
    icon.Parent = content

    -- Mode name
    local nameLabel = Instance.new("TextLabel")
    nameLabel.Name = "Name"
    nameLabel.Size = UDim2.new(1, -130, 0, 28)
    nameLabel.Position = UDim2.new(0, 75, 0, 15)
    nameLabel.BackgroundTransparency = 1
    nameLabel.Text = modeData.displayName
    nameLabel.TextColor3 = Theme.Text
    nameLabel.Font = Enum.Font.GothamBold
    nameLabel.TextSize = 20
    nameLabel.TextXAlignment = Enum.TextXAlignment.Left
    nameLabel.Parent = content

    -- Description
    local descLabel = Instance.new("TextLabel")
    descLabel.Name = "Description"
    descLabel.Size = UDim2.new(1, -130, 0, 20)
    descLabel.Position = UDim2.new(0, 75, 0, 45)
    descLabel.BackgroundTransparency = 1
    descLabel.Text = modeData.description or ""
    descLabel.TextColor3 = Theme.TextMuted
    descLabel.Font = Enum.Font.Gotham
    descLabel.TextSize = 14
    descLabel.TextXAlignment = Enum.TextXAlignment.Left
    descLabel.Parent = content

    -- Vote count badge
    local voteBadge = Instance.new("Frame")
    voteBadge.Name = "VoteBadge"
    voteBadge.Size = UDim2.new(0, 50, 0, 50)
    voteBadge.Position = UDim2.new(1, -65, 0.5, 0)
    voteBadge.AnchorPoint = Vector2.new(0, 0.5)
    voteBadge.BackgroundColor3 = Theme.BackgroundLight
    voteBadge.Parent = content
    createCorner(voteBadge, 25)

    local voteCount = Instance.new("TextLabel")
    voteCount.Name = "Count"
    voteCount.Size = UDim2.new(1, 0, 1, 0)
    voteCount.BackgroundTransparency = 1
    voteCount.Text = "0"
    voteCount.TextColor3 = Theme.Accent
    voteCount.Font = Enum.Font.GothamBold
    voteCount.TextSize = 22
    voteCount.Parent = voteBadge

    -- Selection indicator
    local checkmark = Instance.new("ImageLabel")
    checkmark.Name = "Checkmark"
    checkmark.Size = UDim2.new(0, 24, 0, 24)
    checkmark.Position = UDim2.new(0, 75, 0, 62)
    checkmark.BackgroundTransparency = 1
    checkmark.Image = "rbxassetid://6031068420"
    checkmark.ImageColor3 = Theme.Accent
    checkmark.Visible = false
    checkmark.Parent = content

    -- Interactions
    button.MouseEnter:Connect(function()
        if state.myModeVote ~= modeData.name then
            quickTween(button, {BackgroundColor3 = Theme.CardHover})
        end
    end)

    button.MouseLeave:Connect(function()
        if state.myModeVote ~= modeData.name then
            quickTween(button, {BackgroundColor3 = Theme.Card})
        end
    end)

    button.Activated:Connect(function()
        if state.isLocked then return end

        state.myModeVote = modeData.name
        updateModeSelection()

        VotingEvent:FireServer({
            action = RoundState.VoteAction.CastVote,
            voteType = "mode",
            choice = modeData.name,
        })

        -- Click animation
        bounceTween(button, {Size = UDim2.new(1, 0, 0, 85)}, 0.1)
        task.wait(0.1)
        bounceTween(button, {Size = UDim2.new(1, 0, 0, 90)}, 0.15)
    end)

    button.Parent = parent
    return button
end

--------------------------------------------------------------------------------
-- CREATE MAP CARD
--------------------------------------------------------------------------------

local function createMapCard(parent, mapData, index)
    local card = Instance.new("TextButton")
    card.Name = mapData.name
    card.BackgroundColor3 = Theme.Card
    card.BorderSizePixel = 0
    card.AutoButtonColor = false
    card.Text = ""
    card.LayoutOrder = index
    card.ClipsDescendants = true

    createCorner(card, 16)
    createShadow(card)

    -- Preview gradient
    local preview = Instance.new("Frame")
    preview.Name = "Preview"
    preview.Size = UDim2.new(1, 0, 0.65, 0)
    preview.BackgroundColor3 = Theme.MapColors[(index % #Theme.MapColors) + 1]
    preview.BorderSizePixel = 0
    preview.Parent = card

    local previewCorner = Instance.new("UICorner")
    previewCorner.CornerRadius = UDim.new(0, 16)
    previewCorner.Parent = preview

    -- Fix bottom corners of preview
    local previewFix = Instance.new("Frame")
    previewFix.Size = UDim2.new(1, 0, 0, 16)
    previewFix.Position = UDim2.new(0, 0, 1, -16)
    previewFix.BackgroundColor3 = Theme.MapColors[(index % #Theme.MapColors) + 1]
    previewFix.BorderSizePixel = 0
    previewFix.Parent = preview

    -- Gradient overlay
    local gradient = Instance.new("UIGradient")
    gradient.Color = ColorSequence.new{
        ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
        ColorSequenceKeypoint.new(1, Color3.fromRGB(160, 160, 160))
    }
    gradient.Rotation = 45
    gradient.Parent = preview

    -- Map icon
    local mapIcon = Instance.new("ImageLabel")
    mapIcon.Size = UDim2.new(0, 60, 0, 60)
    mapIcon.Position = UDim2.new(0.5, 0, 0.4, 0)
    mapIcon.AnchorPoint = Vector2.new(0.5, 0.5)
    mapIcon.BackgroundTransparency = 1
    mapIcon.Image = "rbxassetid://6031082533"
    mapIcon.ImageColor3 = Color3.fromRGB(255, 255, 255)
    mapIcon.ImageTransparency = 0.3
    mapIcon.Parent = preview

    -- Info section
    local info = Instance.new("Frame")
    info.Name = "Info"
    info.Size = UDim2.new(1, 0, 0.35, 0)
    info.Position = UDim2.new(0, 0, 0.65, 0)
    info.BackgroundTransparency = 1
    info.Parent = card

    -- Map name
    local nameLabel = Instance.new("TextLabel")
    nameLabel.Name = "Name"
    nameLabel.Size = UDim2.new(1, -80, 0, 26)
    nameLabel.Position = UDim2.new(0, 12, 0, 8)
    nameLabel.BackgroundTransparency = 1
    nameLabel.Text = mapData.displayName
    nameLabel.TextColor3 = Theme.Text
    nameLabel.Font = Enum.Font.GothamBold
    nameLabel.TextSize = 18
    nameLabel.TextXAlignment = Enum.TextXAlignment.Left
    nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
    nameLabel.Parent = info

    -- Description
    local descLabel = Instance.new("TextLabel")
    descLabel.Name = "Description"
    descLabel.Size = UDim2.new(1, -20, 0, 18)
    descLabel.Position = UDim2.new(0, 12, 0, 34)
    descLabel.BackgroundTransparency = 1
    descLabel.Text = mapData.description or ""
    descLabel.TextColor3 = Theme.TextMuted
    descLabel.Font = Enum.Font.Gotham
    descLabel.TextSize = 12
    descLabel.TextXAlignment = Enum.TextXAlignment.Left
    descLabel.TextTruncate = Enum.TextTruncate.AtEnd
    descLabel.Parent = info

    -- Vote count
    local voteFrame = Instance.new("Frame")
    voteFrame.Name = "VoteFrame"
    voteFrame.Size = UDim2.new(0, 60, 0, 34)
    voteFrame.Position = UDim2.new(1, -72, 0, 8)
    voteFrame.BackgroundColor3 = Theme.BackgroundLight
    voteFrame.Parent = info
    createCorner(voteFrame, 8)

    local voteCount = Instance.new("TextLabel")
    voteCount.Name = "Count"
    voteCount.Size = UDim2.new(1, 0, 1, 0)
    voteCount.BackgroundTransparency = 1
    voteCount.Text = "0"
    voteCount.TextColor3 = Theme.Accent
    voteCount.Font = Enum.Font.GothamBold
    voteCount.TextSize = 18
    voteCount.Parent = voteFrame

    -- Selection border
    local selectionBorder = Instance.new("UIStroke")
    selectionBorder.Name = "SelectionBorder"
    selectionBorder.Color = Theme.Accent
    selectionBorder.Thickness = 3
    selectionBorder.Transparency = 1
    selectionBorder.Parent = card

    -- Checkmark overlay
    local checkOverlay = Instance.new("Frame")
    checkOverlay.Name = "CheckOverlay"
    checkOverlay.Size = UDim2.new(0, 40, 0, 40)
    checkOverlay.Position = UDim2.new(1, -50, 0, 10)
    checkOverlay.BackgroundColor3 = Theme.Accent
    checkOverlay.Visible = false
    checkOverlay.Parent = card
    createCorner(checkOverlay, 20)

    local checkIcon = Instance.new("ImageLabel")
    checkIcon.Size = UDim2.new(0.6, 0, 0.6, 0)
    checkIcon.Position = UDim2.new(0.2, 0, 0.2, 0)
    checkIcon.BackgroundTransparency = 1
    checkIcon.Image = "rbxassetid://6031068420"
    checkIcon.ImageColor3 = Color3.fromRGB(255, 255, 255)
    checkIcon.Parent = checkOverlay

    -- Interactions
    card.MouseEnter:Connect(function()
        if state.myMapVote ~= mapData.name then
            quickTween(card, {BackgroundColor3 = Theme.CardHover})
            quickTween(preview, {BackgroundTransparency = 0.1})
        end
    end)

    card.MouseLeave:Connect(function()
        if state.myMapVote ~= mapData.name then
            quickTween(card, {BackgroundColor3 = Theme.Card})
            quickTween(preview, {BackgroundTransparency = 0})
        end
    end)

    card.Activated:Connect(function()
        if state.isLocked then return end

        state.myMapVote = mapData.name
        updateMapSelection()

        VotingEvent:FireServer({
            action = RoundState.VoteAction.CastVote,
            voteType = "map",
            choice = mapData.name,
        })

        -- Click animation
        bounceTween(card, {Position = card.Position + UDim2.new(0, 0, 0, 5)}, 0.1)
        task.wait(0.1)
        bounceTween(card, {Position = card.Position - UDim2.new(0, 0, 0, 5)}, 0.15)
    end)

    card.Parent = parent
    return card
end

--------------------------------------------------------------------------------
-- CREATE MAIN UI
--------------------------------------------------------------------------------

local function createVotingUI()
    local screenGui = Instance.new("ScreenGui")
    screenGui.Name = "VotingUI"
    screenGui.ResetOnSpawn = false
    screenGui.IgnoreGuiInset = true
    screenGui.DisplayOrder = 100
    screenGui.Enabled = false

    -- Background blur
    local bgBlur = Instance.new("Frame")
    bgBlur.Name = "Background"
    bgBlur.Size = UDim2.new(1, 0, 1, 0)
    bgBlur.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
    bgBlur.BackgroundTransparency = 0.4
    bgBlur.BorderSizePixel = 0
    bgBlur.Parent = screenGui

    -- Main container
    local container = Instance.new("Frame")
    container.Name = "Container"
    container.Size = UDim2.new(0, 1200, 0, 700)
    container.Position = UDim2.new(0.5, 0, 0.5, 0)
    container.AnchorPoint = Vector2.new(0.5, 0.5)
    container.BackgroundColor3 = Theme.Background
    container.BorderSizePixel = 0
    container.ClipsDescendants = true
    container.Parent = screenGui

    createCorner(container, 20)
    createShadow(container)

    -- Header
    local header = Instance.new("Frame")
    header.Name = "Header"
    header.Size = UDim2.new(1, 0, 0, 80)
    header.BackgroundColor3 = Theme.BackgroundLight
    header.BorderSizePixel = 0
    header.Parent = container

    local headerCorner = Instance.new("UICorner")
    headerCorner.CornerRadius = UDim.new(0, 20)
    headerCorner.Parent = header

    local headerFix = Instance.new("Frame")
    headerFix.Size = UDim2.new(1, 0, 0, 20)
    headerFix.Position = UDim2.new(0, 0, 1, -20)
    headerFix.BackgroundColor3 = Theme.BackgroundLight
    headerFix.BorderSizePixel = 0
    headerFix.Parent = header

    -- Title
    local title = Instance.new("TextLabel")
    title.Name = "Title"
    title.Size = UDim2.new(0.5, 0, 1, 0)
    title.Position = UDim2.new(0, 30, 0, 0)
    title.BackgroundTransparency = 1
    title.Text = "VOTE FOR NEXT ROUND"
    title.TextColor3 = Theme.Text
    title.Font = Enum.Font.GothamBold
    title.TextSize = 28
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.Parent = header

    -- Timer
    local timerFrame = Instance.new("Frame")
    timerFrame.Name = "TimerFrame"
    timerFrame.Size = UDim2.new(0, 120, 0, 50)
    timerFrame.Position = UDim2.new(1, -150, 0.5, 0)
    timerFrame.AnchorPoint = Vector2.new(0, 0.5)
    timerFrame.BackgroundColor3 = Theme.Card
    timerFrame.Parent = header
    createCorner(timerFrame, 12)

    local timerLabel = Instance.new("TextLabel")
    timerLabel.Name = "Timer"
    timerLabel.Size = UDim2.new(1, 0, 1, 0)
    timerLabel.BackgroundTransparency = 1
    timerLabel.Text = "20s"
    timerLabel.TextColor3 = Theme.Accent
    timerLabel.Font = Enum.Font.GothamBold
    timerLabel.TextSize = 28
    timerLabel.Parent = timerFrame

    -- Content
    local content = Instance.new("Frame")
    content.Name = "Content"
    content.Size = UDim2.new(1, -40, 1, -100)
    content.Position = UDim2.new(0, 20, 0, 90)
    content.BackgroundTransparency = 1
    content.Parent = container

    -- Left panel (Modes)
    local leftPanel = Instance.new("Frame")
    leftPanel.Name = "LeftPanel"
    leftPanel.Size = UDim2.new(0.35, -15, 1, 0)
    leftPanel.BackgroundTransparency = 1
    leftPanel.Parent = content

    local modesTitle = Instance.new("TextLabel")
    modesTitle.Name = "Title"
    modesTitle.Size = UDim2.new(1, 0, 0, 35)
    modesTitle.BackgroundTransparency = 1
    modesTitle.Text = "GAME MODE"
    modesTitle.TextColor3 = Theme.TextDim
    modesTitle.Font = Enum.Font.GothamBold
    modesTitle.TextSize = 16
    modesTitle.TextXAlignment = Enum.TextXAlignment.Left
    modesTitle.Parent = leftPanel

    local modesScroll = Instance.new("ScrollingFrame")
    modesScroll.Name = "ModesList"
    modesScroll.Size = UDim2.new(1, 0, 1, -45)
    modesScroll.Position = UDim2.new(0, 0, 0, 45)
    modesScroll.BackgroundTransparency = 1
    modesScroll.ScrollBarThickness = 4
    modesScroll.ScrollBarImageColor3 = Theme.TextMuted
    modesScroll.BorderSizePixel = 0
    modesScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
    modesScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
    modesScroll.Parent = leftPanel

    local modesLayout = Instance.new("UIListLayout")
    modesLayout.Padding = UDim.new(0, 12)
    modesLayout.SortOrder = Enum.SortOrder.LayoutOrder
    modesLayout.Parent = modesScroll

    -- Right panel (Maps)
    local rightPanel = Instance.new("Frame")
    rightPanel.Name = "RightPanel"
    rightPanel.Size = UDim2.new(0.65, -15, 1, 0)
    rightPanel.Position = UDim2.new(0.35, 15, 0, 0)
    rightPanel.BackgroundTransparency = 1
    rightPanel.Parent = content

    local mapsTitle = Instance.new("TextLabel")
    mapsTitle.Name = "Title"
    mapsTitle.Size = UDim2.new(1, 0, 0, 35)
    mapsTitle.BackgroundTransparency = 1
    mapsTitle.Text = "SELECT MAP"
    mapsTitle.TextColor3 = Theme.TextDim
    mapsTitle.Font = Enum.Font.GothamBold
    mapsTitle.TextSize = 16
    mapsTitle.TextXAlignment = Enum.TextXAlignment.Left
    mapsTitle.Parent = rightPanel

    local mapsScroll = Instance.new("ScrollingFrame")
    mapsScroll.Name = "MapsList"
    mapsScroll.Size = UDim2.new(1, 0, 1, -45)
    mapsScroll.Position = UDim2.new(0, 0, 0, 45)
    mapsScroll.BackgroundTransparency = 1
    mapsScroll.ScrollBarThickness = 6
    mapsScroll.ScrollBarImageColor3 = Theme.TextMuted
    mapsScroll.BorderSizePixel = 0
    mapsScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
    mapsScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
    mapsScroll.Parent = rightPanel

    local mapsGrid = Instance.new("UIGridLayout")
    mapsGrid.CellSize = UDim2.new(0.5, -10, 0, 200)
    mapsGrid.CellPadding = UDim2.new(0, 15, 0, 15)
    mapsGrid.SortOrder = Enum.SortOrder.LayoutOrder
    mapsGrid.Parent = mapsScroll

    -- Lock overlay
    local lockOverlay = Instance.new("Frame")
    lockOverlay.Name = "LockOverlay"
    lockOverlay.Size = UDim2.new(1, 0, 1, 0)
    lockOverlay.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
    lockOverlay.BackgroundTransparency = 1
    lockOverlay.BorderSizePixel = 0
    lockOverlay.ZIndex = 100
    lockOverlay.Visible = false
    lockOverlay.Parent = container

    local lockText = Instance.new("TextLabel")
    lockText.Name = "LockText"
    lockText.Size = UDim2.new(1, 0, 0, 60)
    lockText.Position = UDim2.new(0, 0, 0.5, 0)
    lockText.AnchorPoint = Vector2.new(0, 0.5)
    lockText.BackgroundTransparency = 1
    lockText.Text = "VOTES LOCKED"
    lockText.TextColor3 = Theme.Danger
    lockText.Font = Enum.Font.GothamBold
    lockText.TextSize = 40
    lockText.Parent = lockOverlay

    screenGui.Parent = playerGui
    return screenGui
end

--------------------------------------------------------------------------------
-- UPDATE FUNCTIONS
--------------------------------------------------------------------------------

local function updateModeSelection()
    for modeName, button in pairs(modeButtons) do
        local isSelected = (modeName == state.myModeVote)
        local glow = button:FindFirstChild("Glow")
        local checkmark = button.Content:FindFirstChild("Checkmark")

        if isSelected then
            quickTween(button, {BackgroundColor3 = Theme.CardSelected})
            if glow then quickTween(glow, {BackgroundTransparency = 0.85}) end
            if checkmark then checkmark.Visible = true end
        else
            quickTween(button, {BackgroundColor3 = Theme.Card})
            if glow then quickTween(glow, {BackgroundTransparency = 1}) end
            if checkmark then checkmark.Visible = false end
        end
    end
end

local function updateMapSelection()
    for mapName, card in pairs(mapCards) do
        local isSelected = (mapName == state.myMapVote)
        local border = card:FindFirstChild("SelectionBorder")
        local checkOverlay = card:FindFirstChild("CheckOverlay")

        if isSelected then
            quickTween(card, {BackgroundColor3 = Theme.CardSelected})
            if border then quickTween(border, {Transparency = 0}) end
            if checkOverlay then
                checkOverlay.Visible = true
                bounceTween(checkOverlay, {Size = UDim2.new(0, 40, 0, 40)})
            end
        else
            quickTween(card, {BackgroundColor3 = Theme.Card})
            if border then quickTween(border, {Transparency = 1}) end
            if checkOverlay then checkOverlay.Visible = false end
        end
    end
end

local function updateVoteCounts()
    -- Update mode counts
    for modeName, button in pairs(modeButtons) do
        local count = state.modeVotes[modeName] or 0
        local badge = button.Content:FindFirstChild("VoteBadge")
        if badge then
            local countLabel = badge:FindFirstChild("Count")
            if countLabel then
                countLabel.Text = tostring(count)

                -- Animate if changed
                bounceTween(badge, {Size = UDim2.new(0, 55, 0, 55)}, 0.1)
                task.delay(0.1, function()
                    quickTween(badge, {Size = UDim2.new(0, 50, 0, 50)})
                end)
            end
        end
    end

    -- Update map counts
    for mapName, card in pairs(mapCards) do
        local count = state.mapVotes[mapName] or 0
        local voteFrame = card.Info:FindFirstChild("VoteFrame")
        if voteFrame then
            local countLabel = voteFrame:FindFirstChild("Count")
            if countLabel then
                countLabel.Text = tostring(count)

                -- Animate if changed
                bounceTween(voteFrame, {Size = UDim2.new(0, 65, 0, 38)}, 0.1)
                task.delay(0.1, function()
                    quickTween(voteFrame, {Size = UDim2.new(0, 60, 0, 34)})
                end)
            end
        end
    end
end

local function updateTimer(time)
    if not votingUI then return end

    local timerFrame = votingUI.Container.Header:FindFirstChild("TimerFrame")
    if not timerFrame then return end

    local timerLabel = timerFrame:FindFirstChild("Timer")
    if timerLabel then
        timerLabel.Text = time .. "s"

        if time <= 5 then
            timerLabel.TextColor3 = Theme.Danger
            -- Pulse animation
            bounceTween(timerFrame, {Size = UDim2.new(0, 130, 0, 55)}, 0.2)
            task.delay(0.2, function()
                quickTween(timerFrame, {Size = UDim2.new(0, 120, 0, 50)})
            end)
        elseif time <= 10 then
            timerLabel.TextColor3 = Theme.Warning
        else
            timerLabel.TextColor3 = Theme.Accent
        end
    end
end

local function showLockOverlay()
    if not votingUI then return end

    local overlay = votingUI.Container:FindFirstChild("LockOverlay")
    if overlay then
        overlay.Visible = true
        quickTween(overlay, {BackgroundTransparency = 0.7}, 0.3)
    end
end

--------------------------------------------------------------------------------
-- POPULATE UI
--------------------------------------------------------------------------------

local function populateUI(data)
    if not votingUI then return end

    local modesScroll = votingUI.Container.Content.LeftPanel:FindFirstChild("ModesList")
    local mapsScroll = votingUI.Container.Content.RightPanel:FindFirstChild("MapsList")

    -- Clear existing
    for _, child in ipairs(modesScroll:GetChildren()) do
        if child:IsA("TextButton") then child:Destroy() end
    end
    for _, child in ipairs(mapsScroll:GetChildren()) do
        if child:IsA("TextButton") then child:Destroy() end
    end

    modeButtons = {}
    mapCards = {}

    -- Create mode buttons
    for i, mode in ipairs(data.modes or {}) do
        local button = createModeButton(modesScroll, mode, i)
        modeButtons[mode.name] = button
    end

    -- Create map cards
    for i, map in ipairs(data.maps or {}) do
        local card = createMapCard(mapsScroll, map, i)
        mapCards[map.name] = card
    end

    -- Store data
    state.modes = data.modes or {}
    state.maps = data.maps or {}
    state.mapVotes = {}
    state.modeVotes = {}

    for _, mode in ipairs(state.modes) do
        state.modeVotes[mode.name] = mode.votes or 0
    end
    for _, map in ipairs(state.maps) do
        state.mapVotes[map.name] = map.votes or 0
    end

    updateVoteCounts()
end

--------------------------------------------------------------------------------
-- SHOW/HIDE UI
--------------------------------------------------------------------------------

local function showVotingUI()
    if not votingUI then
        votingUI = createVotingUI()
    end

    state.isOpen = true
    state.isLocked = false
    state.myMapVote = nil
    state.myModeVote = nil

    -- Reset lock overlay
    local overlay = votingUI.Container:FindFirstChild("LockOverlay")
    if overlay then
        overlay.Visible = false
        overlay.BackgroundTransparency = 1
    end

    votingUI.Enabled = true

    -- Animate in
    local container = votingUI.Container
    container.Position = UDim2.new(0.5, 0, 1.5, 0)
    bounceTween(container, {Position = UDim2.new(0.5, 0, 0.5, 0)}, 0.4)

    -- Request current state
    task.wait(0.1)
    VotingEvent:FireServer({action = RoundState.VoteAction.RequestState})
end

local function hideVotingUI()
    if not votingUI then return end

    state.isOpen = false

    -- Animate out
    local container = votingUI.Container
    quickTween(container, {Position = UDim2.new(0.5, 0, -0.5, 0)}, 0.3)

    task.wait(0.3)
    votingUI.Enabled = false
end

--------------------------------------------------------------------------------
-- EVENT HANDLERS
--------------------------------------------------------------------------------

VotingEvent.OnClientEvent:Connect(function(packet)
    if not packet or not packet.action then return end

    local action = packet.action
    local data = packet.data

    if action == RoundState.VoteAction.StartVoting then
        showVotingUI()
        if data then
            populateUI(data)
            updateTimer(data.timeRemaining or 20)
        end

    elseif action == RoundState.VoteAction.VoteUpdate then
        if not state.isOpen then return end

        -- Update vote counts
        if data.modes then
            for _, mode in ipairs(data.modes) do
                state.modeVotes[mode.name] = mode.votes or 0
            end
        end
        if data.maps then
            for _, map in ipairs(data.maps) do
                state.mapVotes[map.name] = map.votes or 0
            end
        end

        state.isLocked = data.isLocked or false
        state.timeRemaining = data.timeRemaining or 0

        updateVoteCounts()
        updateTimer(state.timeRemaining)

        if state.isLocked then
            showLockOverlay()
        end

    elseif action == RoundState.VoteAction.VoteLocked then
        state.isLocked = true
        showLockOverlay()

    elseif action == RoundState.VoteAction.VoteResult then
        -- Close after short delay
        task.delay(1, function()
            hideVotingUI()
        end)

    elseif action == RoundState.VoteAction.PlayerVoted then
        -- Confirmation of our vote
        print("[VotingUI] Vote confirmed:", data.voteType, data.choice)
    end
end)

-- Listen for round phase changes
RoundEvent.OnClientEvent:Connect(function(packet)
    if not packet or not packet.action then return end

    if packet.action == RoundState.RoundAction.PhaseChange then
        local phase = packet.data and packet.data.phase

        if phase == "Voting" then
            -- Voting phase started by RoundService
            -- VotingEvent will handle the actual UI
        elseif phase ~= "Voting" and state.isOpen then
            hideVotingUI()
        end
    end
end)

--------------------------------------------------------------------------------
-- INITIALIZATION
--------------------------------------------------------------------------------

print("[VotingUI] Initialized!")
