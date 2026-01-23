--[[
    VotingUI.client.lua (CLIENT)
    Handles voting UI, vote lock, and communication with server

    NOTE: This is a functional script that connects to your UI
    You'll need to create the actual GUI in StarterGui
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local StarterGui = game:GetService("StarterGui")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

-- Wait for config
local Config = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("Config"))

-- Wait for remotes
local remotesFolder = ReplicatedStorage:WaitForChild("Remotes")
local votingEvent = remotesFolder:WaitForChild("VotingEvent")
local roundEvent = remotesFolder:WaitForChild("RoundEvent")

-- Voting state
local votingState = {
    mapVotes = {},
    modeVotes = {},
    votingOpen = false,
    voteLocked = false,
    myMapVote = nil,
    myModeVote = nil,
}

-- UI References (you'll need to create these in StarterGui)
-- Expected structure: PlayerGui/VotingUI
local votingUI = playerGui:WaitForChild("VotingUI", 5) -- Wait up to 5 seconds

-- Helper: Create simple voting UI if it doesn't exist
local function createSimpleVotingUI()
    local screenGui = Instance.new("ScreenGui")
    screenGui.Name = "VotingUI"
    screenGui.ResetOnSpawn = false
    screenGui.Enabled = false

    -- Main frame
    local mainFrame = Instance.new("Frame")
    mainFrame.Name = "MainFrame"
    mainFrame.Size = UDim2.new(0.6, 0, 0.7, 0)
    mainFrame.Position = UDim2.new(0.2, 0, 0.15, 0)
    mainFrame.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
    mainFrame.BackgroundTransparency = 0.2
    mainFrame.BorderSizePixel = 0
    mainFrame.Parent = screenGui

    -- Corner
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 10)
    corner.Parent = mainFrame

    -- Title
    local title = Instance.new("TextLabel")
    title.Name = "Title"
    title.Size = UDim2.new(1, 0, 0.1, 0)
    title.Position = UDim2.new(0, 0, 0, 0)
    title.BackgroundTransparency = 1
    title.Text = "VOTE FOR MAP AND MODE"
    title.TextColor3 = Color3.new(1, 1, 1)
    title.TextScaled = true
    title.Font = Enum.Font.GothamBold
    title.Parent = mainFrame

    -- Maps container
    local mapsFrame = Instance.new("Frame")
    mapsFrame.Name = "MapsFrame"
    mapsFrame.Size = UDim2.new(0.45, 0, 0.8, 0)
    mapsFrame.Position = UDim2.new(0.025, 0, 0.15, 0)
    mapsFrame.BackgroundColor3 = Color3.fromRGB(40, 40, 40)
    mapsFrame.Parent = mainFrame

    local mapsTitle = Instance.new("TextLabel")
    mapsTitle.Name = "Title"
    mapsTitle.Size = UDim2.new(1, 0, 0.1, 0)
    mapsTitle.BackgroundTransparency = 1
    mapsTitle.Text = "MAPS"
    mapsTitle.TextColor3 = Color3.new(1, 1, 1)
    mapsTitle.TextScaled = true
    mapsTitle.Font = Enum.Font.GothamBold
    mapsTitle.Parent = mapsFrame

    local mapsScroll = Instance.new("ScrollingFrame")
    mapsScroll.Name = "Scroll"
    mapsScroll.Size = UDim2.new(1, 0, 0.9, 0)
    mapsScroll.Position = UDim2.new(0, 0, 0.1, 0)
    mapsScroll.BackgroundTransparency = 1
    mapsScroll.ScrollBarThickness = 6
    mapsScroll.Parent = mapsFrame

    local mapsLayout = Instance.new("UIListLayout")
    mapsLayout.Padding = UDim.new(0, 5)
    mapsLayout.SortOrder = Enum.SortOrder.LayoutOrder
    mapsLayout.Parent = mapsScroll

    -- Modes container
    local modesFrame = Instance.new("Frame")
    modesFrame.Name = "ModesFrame"
    modesFrame.Size = UDim2.new(0.45, 0, 0.8, 0)
    modesFrame.Position = UDim2.new(0.525, 0, 0.15, 0)
    modesFrame.BackgroundColor3 = Color3.fromRGB(40, 40, 40)
    modesFrame.Parent = mainFrame

    local modesTitle = Instance.new("TextLabel")
    modesTitle.Name = "Title"
    modesTitle.Size = UDim2.new(1, 0, 0.1, 0)
    modesTitle.BackgroundTransparency = 1
    modesTitle.Text = "MODES"
    modesTitle.TextColor3 = Color3.new(1, 1, 1)
    modesTitle.TextScaled = true
    modesTitle.Font = Enum.Font.GothamBold
    modesTitle.Parent = modesFrame

    local modesScroll = Instance.new("ScrollingFrame")
    modesScroll.Name = "Scroll"
    modesScroll.Size = UDim2.new(1, 0, 0.9, 0)
    modesScroll.Position = UDim2.new(0, 0, 0.1, 0)
    modesScroll.BackgroundTransparency = 1
    modesScroll.ScrollBarThickness = 6
    modesScroll.Parent = modesFrame

    local modesLayout = Instance.new("UIListLayout")
    modesLayout.Padding = UDim.new(0, 5)
    modesLayout.SortOrder = Enum.SortOrder.LayoutOrder
    modesLayout.Parent = modesScroll

    screenGui.Parent = playerGui
    return screenGui
end

-- Create UI if it doesn't exist
if not votingUI then
    print("[VotingUI] Creating simple voting UI")
    votingUI = createSimpleVotingUI()
end

local mainFrame = votingUI:WaitForChild("MainFrame")
local mapsFrame = mainFrame:WaitForChild("MapsFrame")
local modesFrame = mainFrame:WaitForChild("ModesFrame")
local mapsScroll = mapsFrame:WaitForChild("Scroll")
local modesScroll = modesFrame:WaitForChild("Scroll")

-- Create vote button
local function createVoteButton(parent, name, voteType, displayName, description)
    local button = Instance.new("TextButton")
    button.Name = name
    button.Size = UDim2.new(1, -10, 0, 60)
    button.BackgroundColor3 = Color3.fromRGB(50, 50, 50)
    button.TextColor3 = Color3.new(1, 1, 1)
    button.Font = Enum.Font.Gotham
    button.TextSize = 18
    button.Text = displayName
    button.Parent = parent

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 5)
    corner.Parent = button

    -- Vote count label
    local voteCount = Instance.new("TextLabel")
    voteCount.Name = "VoteCount"
    voteCount.Size = UDim2.new(0.3, 0, 1, 0)
    voteCount.Position = UDim2.new(0.7, 0, 0, 0)
    voteCount.BackgroundTransparency = 1
    voteCount.Text = "0 votes"
    voteCount.TextColor3 = Color3.fromRGB(200, 200, 200)
    voteCount.Font = Enum.Font.Gotham
    voteCount.TextSize = 14
    voteCount.Parent = button

    -- Click handler
    button.Activated:Connect(function()
        voteFor(voteType, name)
    end)

    return button
end

-- Populate voting options
local function populateVotingUI()
    -- Clear existing
    for _, child in ipairs(mapsScroll:GetChildren()) do
        if child:IsA("TextButton") then
            child:Destroy()
        end
    end

    for _, child in ipairs(modesScroll:GetChildren()) do
        if child:IsA("TextButton") then
            child:Destroy()
        end
    end

    -- Add maps
    for _, map in ipairs(Config.Maps) do
        createVoteButton(mapsScroll, map.Name, "map", map.DisplayName, map.Description)
    end

    -- Add modes
    for _, mode in ipairs(Config.GetEnabledModes()) do
        createVoteButton(modesScroll, mode.Name, "mode", mode.DisplayName, mode.Description)
    end
end

-- Send vote to server
function voteFor(voteType, choice)
    if not votingState.votingOpen then
        print("[VotingUI] Voting is not open")
        return
    end

    if votingState.voteLocked then
        print("[VotingUI] Voting is locked!")
        -- Show warning to player
        StarterGui:SetCore("ChatMakeSystemMessage", {
            Text = "[System] Voting is locked!",
            Color = Color3.fromRGB(255, 100, 100),
        })
        return
    end

    -- Send vote to server
    votingEvent:FireServer({
        action = "vote",
        voteType = voteType,
        choice = choice,
    })

    -- Track local vote
    if voteType == "map" then
        votingState.myMapVote = choice
    elseif voteType == "mode" then
        votingState.myModeVote = choice
    end

    print("[VotingUI] Voted for", voteType, ":", choice)
end

-- Update UI with vote counts
local function updateVoteCounts()
    -- Update map buttons
    for _, button in ipairs(mapsScroll:GetChildren()) do
        if button:IsA("TextButton") then
            local mapName = button.Name
            local voteCount = votingState.mapVotes[mapName] or 0
            local voteLabel = button:FindFirstChild("VoteCount")
            if voteLabel then
                voteLabel.Text = voteCount .. " votes"
            end

            -- Highlight if player voted for this
            if votingState.myMapVote == mapName then
                button.BackgroundColor3 = Color3.fromRGB(70, 120, 70)
            else
                button.BackgroundColor3 = Color3.fromRGB(50, 50, 50)
            end
        end
    end

    -- Update mode buttons
    for _, button in ipairs(modesScroll:GetChildren()) do
        if button:IsA("TextButton") then
            local modeName = button.Name
            local voteCount = votingState.modeVotes[modeName] or 0
            local voteLabel = button:FindFirstChild("VoteCount")
            if voteLabel then
                voteLabel.Text = voteCount .. " votes"
            end

            -- Highlight if player voted for this
            if votingState.myModeVote == modeName then
                button.BackgroundColor3 = Color3.fromRGB(70, 120, 70)
            else
                button.BackgroundColor3 = Color3.fromRGB(50, 50, 50)
            end
        end
    end
end

-- Handle vote updates from server
votingEvent.OnClientEvent:Connect(function(data)
    if data.action == "update" then
        votingState.mapVotes = data.mapVotes
        votingState.modeVotes = data.modeVotes
        votingState.votingOpen = data.votingOpen
        votingState.voteLocked = data.voteLocked

        updateVoteCounts()
    end
end)

-- Handle round state changes
roundEvent.OnClientEvent:Connect(function(data)
    if data.action == "stateChange" then
        if data.state == "Voting" then
            -- Open voting UI
            votingState.votingOpen = true
            votingState.voteLocked = false
            votingState.myMapVote = nil
            votingState.myModeVote = nil

            populateVotingUI()
            votingUI.Enabled = true

            -- Request current vote state
            votingEvent:FireServer({action = "request"})
        else
            -- Close voting UI
            votingUI.Enabled = false
        end
    end
end)

print("[VotingUI] Voting UI client loaded")
