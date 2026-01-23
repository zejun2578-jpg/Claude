--[[
    VotingUI.client.lua (CLIENT)
    Professional voting UI - Fixed remote waiting
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

print("[VotingUI] Client loading...")

-- Wait for remotes to be created by server
local remotesFolder = ReplicatedStorage:WaitForChild("Remotes", 30)
if not remotesFolder then
    warn("[VotingUI] RemoteFolder not found! Server may not be running RoundSystem")
    return
end

local votingEvent = remotesFolder:WaitForChild("VotingEvent", 30)
local roundEvent = remotesFolder:WaitForChild("RoundEvent", 30)

if not votingEvent or not roundEvent then
    warn("[VotingUI] Remote events not found! Check RoundSystem.server.lua")
    return
end

-- Wait for config
local modulesFolder = ReplicatedStorage:WaitForChild("Modules", 10)
if not modulesFolder then
    warn("[VotingUI] Modules folder not found!")
    return
end

local Config = require(modulesFolder:WaitForChild("Config"))

print("[VotingUI] All dependencies loaded successfully")

-- Voting state
local votingState = {
    mapVotes = {},
    modeVotes = {},
    votingOpen = false,
    voteLocked = false,
    myMapVote = nil,
    myModeVote = nil,
}

-- UI references
local votingUI
local mapButtons = {}
local modeButtons = {}

-- Map colors for visual variety
local mapColors = {
    Color3.fromRGB(80, 120, 180),
    Color3.fromRGB(120, 80, 180),
    Color3.fromRGB(180, 80, 120),
    Color3.fromRGB(80, 180, 120),
    Color3.fromRGB(180, 140, 80),
    Color3.fromRGB(100, 180, 180),
}

-- Create the voting UI
local function createVotingUI()
    local screenGui = Instance.new("ScreenGui")
    screenGui.Name = "VotingUI"
    screenGui.ResetOnSpawn = false
    screenGui.Enabled = false
    screenGui.DisplayOrder = 10
    screenGui.IgnoreGuiInset = true

    -- Background blur
    local blur = Instance.new("Frame")
    blur.Name = "Blur"
    blur.Size = UDim2.new(1, 0, 1, 0)
    blur.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
    blur.BackgroundTransparency = 0.3
    blur.BorderSizePixel = 0
    blur.Parent = screenGui

    -- Main container
    local container = Instance.new("Frame")
    container.Name = "Container"
    container.Size = UDim2.new(0, 1100, 0, 700)
    container.Position = UDim2.new(0.5, 0, 0.5, 0)
    container.AnchorPoint = Vector2.new(0.5, 0.5)
    container.BackgroundColor3 = Color3.fromRGB(25, 25, 30)
    container.BorderSizePixel = 0
    container.Parent = screenGui

    local containerCorner = Instance.new("UICorner")
    containerCorner.CornerRadius = UDim.new(0, 12)
    containerCorner.Parent = container

    -- Header
    local header = Instance.new("Frame")
    header.Name = "Header"
    header.Size = UDim2.new(1, 0, 0, 70)
    header.BackgroundColor3 = Color3.fromRGB(35, 35, 40)
    header.BorderSizePixel = 0
    header.Parent = container

    local headerCorner = Instance.new("UICorner")
    headerCorner.CornerRadius = UDim.new(0, 12)
    headerCorner.Parent = header

    -- Fix bottom corners
    local headerFix = Instance.new("Frame")
    headerFix.Size = UDim2.new(1, 0, 0, 12)
    headerFix.Position = UDim2.new(0, 0, 1, -12)
    headerFix.BackgroundColor3 = Color3.fromRGB(35, 35, 40)
    headerFix.BorderSizePixel = 0
    headerFix.Parent = header

    -- Title
    local title = Instance.new("TextLabel")
    title.Name = "Title"
    title.Size = UDim2.new(0, 400, 1, 0)
    title.Position = UDim2.new(0, 30, 0, 0)
    title.BackgroundTransparency = 1
    title.Text = "VOTE FOR MAP & MODE"
    title.TextColor3 = Color3.fromRGB(255, 255, 255)
    title.Font = Enum.Font.GothamBold
    title.TextSize = 28
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.Parent = header

    -- Timer
    local timer = Instance.new("TextLabel")
    timer.Name = "Timer"
    timer.Size = UDim2.new(0, 200, 1, 0)
    timer.Position = UDim2.new(1, -230, 0, 0)
    timer.BackgroundTransparency = 1
    timer.Text = "20s"
    timer.TextColor3 = Color3.fromRGB(100, 255, 100)
    timer.Font = Enum.Font.GothamBold
    timer.TextSize = 24
    timer.TextXAlignment = Enum.TextXAlignment.Right
    timer.Parent = header

    -- Content area
    local content = Instance.new("Frame")
    content.Name = "Content"
    content.Size = UDim2.new(1, -40, 1, -90)
    content.Position = UDim2.new(0, 20, 0, 80)
    content.BackgroundTransparency = 1
    content.Parent = container

    -- Mode section (left side)
    local modeSection = Instance.new("Frame")
    modeSection.Name = "ModeSection"
    modeSection.Size = UDim2.new(0.3, -10, 1, 0)
    modeSection.Position = UDim2.new(0, 0, 0, 0)
    modeSection.BackgroundTransparency = 1
    modeSection.Parent = content

    local modeTitle = Instance.new("TextLabel")
    modeTitle.Name = "Title"
    modeTitle.Size = UDim2.new(1, 0, 0, 40)
    modeTitle.BackgroundTransparency = 1
    modeTitle.Text = "GAME MODE"
    modeTitle.TextColor3 = Color3.fromRGB(200, 200, 200)
    modeTitle.Font = Enum.Font.GothamBold
    modeTitle.TextSize = 20
    modeTitle.TextXAlignment = Enum.TextXAlignment.Left
    modeTitle.Parent = modeSection

    local modeList = Instance.new("ScrollingFrame")
    modeList.Name = "ModeList"
    modeList.Size = UDim2.new(1, 0, 1, -50)
    modeList.Position = UDim2.new(0, 0, 0, 50)
    modeList.BackgroundTransparency = 1
    modeList.ScrollBarThickness = 4
    modeList.ScrollBarImageColor3 = Color3.fromRGB(100, 100, 100)
    modeList.BorderSizePixel = 0
    modeList.CanvasSize = UDim2.new(0, 0, 0, 0)
    modeList.AutomaticCanvasSize = Enum.AutomaticSize.Y
    modeList.Parent = modeSection

    local modeLayout = Instance.new("UIListLayout")
    modeLayout.Padding = UDim.new(0, 10)
    modeLayout.SortOrder = Enum.SortOrder.LayoutOrder
    modeLayout.Parent = modeList

    -- Map section (right side)
    local mapSection = Instance.new("Frame")
    mapSection.Name = "MapSection"
    mapSection.Size = UDim2.new(0.7, -10, 1, 0)
    mapSection.Position = UDim2.new(0.3, 10, 0, 0)
    mapSection.BackgroundTransparency = 1
    mapSection.Parent = content

    local mapTitle = Instance.new("TextLabel")
    mapTitle.Name = "Title"
    mapTitle.Size = UDim2.new(1, 0, 0, 40)
    mapTitle.BackgroundTransparency = 1
    mapTitle.Text = "SELECT MAP"
    mapTitle.TextColor3 = Color3.fromRGB(200, 200, 200)
    mapTitle.Font = Enum.Font.GothamBold
    mapTitle.TextSize = 20
    mapTitle.TextXAlignment = Enum.TextXAlignment.Left
    mapTitle.Parent = mapSection

    local mapScroll = Instance.new("ScrollingFrame")
    mapScroll.Name = "MapScroll"
    mapScroll.Size = UDim2.new(1, 0, 1, -50)
    mapScroll.Position = UDim2.new(0, 0, 0, 50)
    mapScroll.BackgroundTransparency = 1
    mapScroll.ScrollBarThickness = 6
    mapScroll.ScrollBarImageColor3 = Color3.fromRGB(100, 100, 100)
    mapScroll.BorderSizePixel = 0
    mapScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
    mapScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
    mapScroll.Parent = mapSection

    local mapGrid = Instance.new("UIGridLayout")
    mapGrid.CellSize = UDim2.new(0, 230, 0, 180)
    mapGrid.CellPadding = UDim2.new(0, 15, 0, 15)
    mapGrid.SortOrder = Enum.SortOrder.LayoutOrder
    mapGrid.Parent = mapScroll

    screenGui.Parent = playerGui
    return screenGui
end

-- Create mode button
local function createModeButton(parent, modeData)
    local button = Instance.new("TextButton")
    button.Name = modeData.Name
    button.Size = UDim2.new(1, 0, 0, 80)
    button.BackgroundColor3 = Color3.fromRGB(40, 40, 45)
    button.BorderSizePixel = 0
    button.AutoButtonColor = false
    button.Text = ""

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 8)
    corner.Parent = button

    -- Mode name
    local nameLabel = Instance.new("TextLabel")
    nameLabel.Name = "ModeName"
    nameLabel.Size = UDim2.new(1, -20, 0, 30)
    nameLabel.Position = UDim2.new(0, 10, 0, 10)
    nameLabel.BackgroundTransparency = 1
    nameLabel.Text = modeData.DisplayName
    nameLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
    nameLabel.Font = Enum.Font.GothamBold
    nameLabel.TextSize = 18
    nameLabel.TextXAlignment = Enum.TextXAlignment.Left
    nameLabel.Parent = button

    -- Vote count
    local voteCount = Instance.new("TextLabel")
    voteCount.Name = "VoteCount"
    voteCount.Size = UDim2.new(1, -20, 0, 20)
    voteCount.Position = UDim2.new(0, 10, 1, -30)
    voteCount.BackgroundTransparency = 1
    voteCount.Text = "0 votes"
    voteCount.TextColor3 = Color3.fromRGB(150, 150, 150)
    voteCount.Font = Enum.Font.Gotham
    voteCount.TextSize = 14
    voteCount.TextXAlignment = Enum.TextXAlignment.Left
    voteCount.Parent = button

    -- Checkmark
    local checkmark = Instance.new("ImageLabel")
    checkmark.Name = "Checkmark"
    checkmark.Size = UDim2.new(0, 24, 0, 24)
    checkmark.Position = UDim2.new(1, -34, 0, 10)
    checkmark.BackgroundTransparency = 1
    checkmark.Image = "rbxasset://textures/ui/LuaChat/icons/ic-check.png"
    checkmark.ImageColor3 = Color3.fromRGB(100, 255, 100)
    checkmark.Visible = false
    checkmark.Parent = button

    -- Click handler
    button.Activated:Connect(function()
        if not votingState.votingOpen or votingState.voteLocked then
            return
        end

        -- Update local state immediately
        votingState.myModeVote = modeData.Name
        updateVoteDisplay()

        -- Send vote to server
        votingEvent:FireServer({
            action = "vote",
            voteType = "mode",
            choice = modeData.Name,
        })

        print("[VotingUI] Voted for mode:", modeData.Name)
    end)

    -- Hover effect
    button.MouseEnter:Connect(function()
        if votingState.myModeVote ~= modeData.Name then
            TweenService:Create(button, TweenInfo.new(0.2), {
                BackgroundColor3 = Color3.fromRGB(50, 50, 55)
            }):Play()
        end
    end)

    button.MouseLeave:Connect(function()
        if votingState.myModeVote ~= modeData.Name then
            TweenService:Create(button, TweenInfo.new(0.2), {
                BackgroundColor3 = Color3.fromRGB(40, 40, 45)
            }):Play()
        end
    end)

    button.Parent = parent
    return button
end

-- Create map preview with gradient
local function createMapPreview(index)
    local preview = Instance.new("Frame")
    preview.Size = UDim2.new(1, 0, 1, -50)
    preview.BackgroundColor3 = mapColors[(index % #mapColors) + 1]
    preview.BorderSizePixel = 0

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 6)
    corner.Parent = preview

    -- Gradient
    local gradient = Instance.new("UIGradient")
    gradient.Color = ColorSequence.new{
        ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
        ColorSequenceKeypoint.new(1, Color3.fromRGB(180, 180, 180))
    }
    gradient.Rotation = 45
    gradient.Parent = preview

    -- Map icon
    local icon = Instance.new("ImageLabel")
    icon.Size = UDim2.new(0, 60, 0, 60)
    icon.Position = UDim2.new(0.5, 0, 0.5, 0)
    icon.AnchorPoint = Vector2.new(0.5, 0.5)
    icon.BackgroundTransparency = 1
    icon.Image = "rbxasset://textures/ui/TopBar/inventoryOn.png"
    icon.ImageColor3 = Color3.fromRGB(255, 255, 255)
    icon.ImageTransparency = 0.3
    icon.Parent = preview

    return preview
end

-- Create map card
local function createMapCard(parent, mapData, index)
    local card = Instance.new("TextButton")
    card.Name = mapData.Name
    card.BackgroundColor3 = Color3.fromRGB(40, 40, 45)
    card.BorderSizePixel = 0
    card.AutoButtonColor = false
    card.Text = ""

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 10)
    corner.Parent = card

    -- Preview
    local preview = createMapPreview(index)
    preview.Position = UDim2.new(0, 0, 0, 0)
    preview.Parent = card

    -- Map name
    local nameLabel = Instance.new("TextLabel")
    nameLabel.Name = "MapName"
    nameLabel.Size = UDim2.new(1, -10, 0, 25)
    nameLabel.Position = UDim2.new(0, 5, 1, -45)
    nameLabel.BackgroundTransparency = 1
    nameLabel.Text = mapData.DisplayName
    nameLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
    nameLabel.Font = Enum.Font.GothamBold
    nameLabel.TextSize = 16
    nameLabel.TextXAlignment = Enum.TextXAlignment.Left
    nameLabel.Parent = card

    -- Vote count
    local voteCount = Instance.new("TextLabel")
    voteCount.Name = "VoteCount"
    voteCount.Size = UDim2.new(1, -10, 0, 18)
    voteCount.Position = UDim2.new(0, 5, 1, -22)
    voteCount.BackgroundTransparency = 1
    voteCount.Text = "0 votes"
    voteCount.TextColor3 = Color3.fromRGB(150, 150, 150)
    voteCount.Font = Enum.Font.Gotham
    voteCount.TextSize = 12
    voteCount.TextXAlignment = Enum.TextXAlignment.Left
    voteCount.Parent = card

    -- Checkmark
    local checkmark = Instance.new("ImageLabel")
    checkmark.Name = "Checkmark"
    checkmark.Size = UDim2.new(0, 40, 0, 40)
    checkmark.Position = UDim2.new(1, -50, 0, 10)
    checkmark.BackgroundTransparency = 1
    checkmark.Image = "rbxasset://textures/ui/LuaChat/icons/ic-check.png"
    checkmark.ImageColor3 = Color3.fromRGB(100, 255, 100)
    checkmark.Visible = false
    checkmark.Parent = card

    -- Border
    local border = Instance.new("UIStroke")
    border.Name = "Border"
    border.Color = Color3.fromRGB(100, 255, 100)
    border.Thickness = 3
    border.Enabled = false
    border.Parent = card

    -- Click handler
    card.Activated:Connect(function()
        if not votingState.votingOpen or votingState.voteLocked then
            return
        end

        -- Update local state immediately
        votingState.myMapVote = mapData.Name
        updateVoteDisplay()

        -- Send vote to server
        votingEvent:FireServer({
            action = "vote",
            voteType = "map",
            choice = mapData.Name,
        })

        print("[VotingUI] Voted for map:", mapData.Name)
    end)

    -- Hover effect
    card.MouseEnter:Connect(function()
        if votingState.myMapVote ~= mapData.Name then
            TweenService:Create(card, TweenInfo.new(0.2), {
                BackgroundColor3 = Color3.fromRGB(50, 50, 55)
            }):Play()
        end
    end)

    card.MouseLeave:Connect(function()
        if votingState.myMapVote ~= mapData.Name then
            TweenService:Create(card, TweenInfo.new(0.2), {
                BackgroundColor3 = Color3.fromRGB(40, 40, 45)
            }):Play()
        end
    end)

    card.Parent = parent
    return card
end

-- Populate UI
local function populateVotingUI()
    if not votingUI then return end

    local container = votingUI:FindFirstChild("Container")
    if not container then return end

    local modeList = container.Content.ModeSection.ModeList
    local mapScroll = container.Content.MapSection.MapScroll

    -- Clear existing
    for _, child in ipairs(modeList:GetChildren()) do
        if child:IsA("TextButton") then
            child:Destroy()
        end
    end

    for _, child in ipairs(mapScroll:GetChildren()) do
        if child:IsA("TextButton") then
            child:Destroy()
        end
    end

    mapButtons = {}
    modeButtons = {}

    -- Create mode buttons
    for _, mode in ipairs(Config.GetEnabledModes()) do
        local button = createModeButton(modeList, mode)
        modeButtons[mode.Name] = button
    end

    -- Create map cards
    for i, map in ipairs(Config.Maps) do
        local card = createMapCard(mapScroll, map, i)
        mapButtons[map.Name] = card
    end

    print("[VotingUI] Populated UI with", #Config.GetEnabledModes(), "modes and", #Config.Maps, "maps")
end

-- Update vote display
function updateVoteDisplay()
    -- Update modes
    for modeName, button in pairs(modeButtons) do
        local count = votingState.modeVotes[modeName] or 0
        local voteLabel = button:FindFirstChild("VoteCount")
        local checkmark = button:FindFirstChild("Checkmark")

        if voteLabel then
            voteLabel.Text = count .. (count == 1 and " vote" or " votes")
        end

        local isMyVote = votingState.myModeVote == modeName
        if checkmark then
            checkmark.Visible = isMyVote
        end

        button.BackgroundColor3 = isMyVote and Color3.fromRGB(50, 100, 50) or Color3.fromRGB(40, 40, 45)
    end

    -- Update maps
    for mapName, card in pairs(mapButtons) do
        local count = votingState.mapVotes[mapName] or 0
        local voteLabel = card:FindFirstChild("VoteCount")
        local checkmark = card:FindFirstChild("Checkmark")
        local border = card:FindFirstChild("Border")

        if voteLabel then
            voteLabel.Text = count .. (count == 1 and " vote" or " votes")
        end

        local isMyVote = votingState.myMapVote == mapName
        if checkmark then
            checkmark.Visible = isMyVote
        end
        if border then
            border.Enabled = isMyVote
        end

        card.BackgroundColor3 = isMyVote and Color3.fromRGB(50, 100, 50) or Color3.fromRGB(40, 40, 45)
    end
end

-- Handle vote updates from server
votingEvent.OnClientEvent:Connect(function(data)
    if data.action == "update" then
        votingState.mapVotes = data.mapVotes
        votingState.modeVotes = data.modeVotes
        votingState.votingOpen = data.votingOpen
        votingState.voteLocked = data.voteLocked

        updateVoteDisplay()

        if votingUI and votingUI.Enabled then
            local timer = votingUI.Container.Header:FindFirstChild("Timer")
            if timer and data.voteLocked then
                timer.TextColor3 = Color3.fromRGB(255, 100, 100)
                timer.Text = "LOCKED"
            end
        end
    end
end)

-- Handle round state changes
roundEvent.OnClientEvent:Connect(function(data)
    if data.action == "stateChange" then
        if data.state == "Voting" then
            print("[VotingUI] Voting phase started!")

            -- Reset state
            votingState.votingOpen = true
            votingState.voteLocked = false
            votingState.myMapVote = nil
            votingState.myModeVote = nil

            -- Create UI if needed
            if not votingUI then
                votingUI = createVotingUI()
            end

            populateVotingUI()
            votingUI.Enabled = true

            -- Animate in
            local container = votingUI.Container
            container.Size = UDim2.new(0, 0, 0, 0)
            TweenService:Create(container, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
                Size = UDim2.new(0, 1100, 0, 700)
            }):Play()

            -- Request vote state
            task.wait(0.1)
            votingEvent:FireServer({action = "request"})
        else
            -- Close UI
            if votingUI and votingUI.Enabled then
                local container = votingUI.Container
                TweenService:Create(container, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
                    Size = UDim2.new(0, 0, 0, 0)
                }):Play()

                task.wait(0.2)
                votingUI.Enabled = false
            end

            print("[VotingUI] Voting closed")
        end
    elseif data.action == "timerUpdate" then
        -- Update timer
        if votingUI and votingUI.Enabled then
            local timer = votingUI.Container.Header:FindFirstChild("Timer")
            if timer and not votingState.voteLocked then
                timer.Text = data.timeRemaining .. "s"

                if data.timeRemaining <= 5 then
                    timer.TextColor3 = Color3.fromRGB(255, 100, 100)
                else
                    timer.TextColor3 = Color3.fromRGB(100, 255, 100)
                end
            end
        end
    end
end)

print("[VotingUI] Voting UI loaded successfully!")
