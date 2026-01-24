--!nocheck
-- StarterPlayerScripts/RoundResultsUI.client.lua
-- ============================================================================
-- IMPROVED ROUND RESULTS UI
-- Shows end-of-round stats with:
-- - Placement, kills, survival time, coins earned
-- - Breakdown of coin rewards
-- - Leaderboard of top players
-- - Prevents duplicate displays via roundId tracking
-- ============================================================================

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer

-- Wait for remotes
local Remotes = ReplicatedStorage:WaitForChild("Remotes", 30)
if not Remotes then
	warn("[RoundResultsUI] Remotes folder not found!")
	return
end

local RoundResultsEvent = Remotes:WaitForChild("RoundResultsEvent", 10)
if not RoundResultsEvent then
	warn("[RoundResultsEvent] RoundResultsEvent not found!")
	return
end

-- ============================================================================
-- STATE
-- ============================================================================
local lastRoundId = 0
local gui = nil
local isShowing = false

-- ============================================================================
-- COLORS
-- ============================================================================
local Colors = {
	Background = Color3.fromRGB(18, 18, 28),
	BackgroundDark = Color3.fromRGB(12, 12, 20),
	Accent = Color3.fromRGB(120, 90, 255),
	AccentGold = Color3.fromRGB(255, 200, 80),
	AccentGreen = Color3.fromRGB(80, 200, 120),
	AccentRed = Color3.fromRGB(200, 80, 80),
	TextPrimary = Color3.fromRGB(240, 240, 255),
	TextSecondary = Color3.fromRGB(170, 170, 200),
	TextMuted = Color3.fromRGB(120, 120, 150),
	Border = Color3.fromRGB(60, 60, 80),
	Victory = Color3.fromRGB(255, 215, 0),
	Defeat = Color3.fromRGB(180, 60, 60),
}

-- ============================================================================
-- UI CREATION
-- ============================================================================
local function createUI()
	if gui then return gui end

	gui = Instance.new("ScreenGui")
	gui.Name = "RoundResultsUI"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 9999
	gui.Enabled = false
	gui.Parent = player:WaitForChild("PlayerGui")

	-- Dim background
	local dim = Instance.new("Frame")
	dim.Name = "Dim"
	dim.Size = UDim2.fromScale(1, 1)
	dim.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	dim.BackgroundTransparency = 0.4
	dim.BorderSizePixel = 0
	dim.Parent = gui

	-- Main panel
	local main = Instance.new("Frame")
	main.Name = "Main"
	main.AnchorPoint = Vector2.new(0.5, 0.5)
	main.Position = UDim2.fromScale(0.5, 0.5)
	main.Size = UDim2.fromOffset(800, 550)
	main.BackgroundColor3 = Colors.Background
	main.BorderSizePixel = 0
	main.Parent = dim

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 16)
	corner.Parent = main

	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 2
	stroke.Transparency = 0.3
	stroke.Color = Colors.Border
	stroke.Parent = main

	-- Header
	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.new(1, 0, 0, 80)
	header.BackgroundColor3 = Colors.BackgroundDark
	header.BorderSizePixel = 0
	header.Parent = main

	local headerCorner = Instance.new("UICorner")
	headerCorner.CornerRadius = UDim.new(0, 16)
	headerCorner.Parent = header

	-- Fix corner overlap
	local headerFix = Instance.new("Frame")
	headerFix.Size = UDim2.new(1, 0, 0, 20)
	headerFix.Position = UDim2.fromOffset(0, 60)
	headerFix.BackgroundColor3 = Colors.BackgroundDark
	headerFix.BorderSizePixel = 0
	headerFix.Parent = header

	-- Title
	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.Position = UDim2.fromOffset(24, 16)
	title.Size = UDim2.new(1, -48, 0, 36)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.GothamBold
	title.TextSize = 28
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextColor3 = Colors.TextPrimary
	title.Text = "ROUND OVER"
	title.Parent = header

	-- Subtitle (mode + map)
	local subtitle = Instance.new("TextLabel")
	subtitle.Name = "Subtitle"
	subtitle.Position = UDim2.fromOffset(24, 50)
	subtitle.Size = UDim2.new(1, -48, 0, 20)
	subtitle.BackgroundTransparency = 1
	subtitle.Font = Enum.Font.Gotham
	subtitle.TextSize = 14
	subtitle.TextXAlignment = Enum.TextXAlignment.Left
	subtitle.TextColor3 = Colors.TextSecondary
	subtitle.Text = ""
	subtitle.Parent = header

	-- Close button
	local closeBtn = Instance.new("TextButton")
	closeBtn.Name = "CloseBtn"
	closeBtn.AnchorPoint = Vector2.new(1, 0)
	closeBtn.Position = UDim2.new(1, -16, 0, 16)
	closeBtn.Size = UDim2.fromOffset(80, 36)
	closeBtn.BackgroundColor3 = Colors.Accent
	closeBtn.BorderSizePixel = 0
	closeBtn.Font = Enum.Font.GothamBold
	closeBtn.TextSize = 14
	closeBtn.TextColor3 = Colors.TextPrimary
	closeBtn.Text = "OK"
	closeBtn.Parent = header

	local closeBtnCorner = Instance.new("UICorner")
	closeBtnCorner.CornerRadius = UDim.new(0, 8)
	closeBtnCorner.Parent = closeBtn

	closeBtn.MouseButton1Click:Connect(function()
		hideResults()
	end)

	-- Content area
	local content = Instance.new("Frame")
	content.Name = "Content"
	content.Position = UDim2.fromOffset(0, 80)
	content.Size = UDim2.new(1, 0, 1, -80)
	content.BackgroundTransparency = 1
	content.Parent = main

	local contentPad = Instance.new("UIPadding")
	contentPad.PaddingTop = UDim.new(0, 16)
	contentPad.PaddingBottom = UDim.new(0, 16)
	contentPad.PaddingLeft = UDim.new(0, 24)
	contentPad.PaddingRight = UDim.new(0, 24)
	contentPad.Parent = content

	-- Your stats panel
	local yourStats = Instance.new("Frame")
	yourStats.Name = "YourStats"
	yourStats.Size = UDim2.new(1, 0, 0, 120)
	yourStats.BackgroundColor3 = Colors.BackgroundDark
	yourStats.BorderSizePixel = 0
	yourStats.Parent = content

	local yourStatsCorner = Instance.new("UICorner")
	yourStatsCorner.CornerRadius = UDim.new(0, 12)
	yourStatsCorner.Parent = yourStats

	local yourStatsTitle = Instance.new("TextLabel")
	yourStatsTitle.Name = "YourStatsTitle"
	yourStatsTitle.Position = UDim2.fromOffset(16, 12)
	yourStatsTitle.Size = UDim2.new(1, -32, 0, 24)
	yourStatsTitle.BackgroundTransparency = 1
	yourStatsTitle.Font = Enum.Font.GothamSemibold
	yourStatsTitle.TextSize = 16
	yourStatsTitle.TextXAlignment = Enum.TextXAlignment.Left
	yourStatsTitle.TextColor3 = Colors.TextSecondary
	yourStatsTitle.Text = "YOUR PERFORMANCE"
	yourStatsTitle.Parent = yourStats

	-- Stats row
	local statsRow = Instance.new("Frame")
	statsRow.Name = "StatsRow"
	statsRow.Position = UDim2.fromOffset(16, 44)
	statsRow.Size = UDim2.new(1, -32, 0, 64)
	statsRow.BackgroundTransparency = 1
	statsRow.Parent = yourStats

	local statsLayout = Instance.new("UIListLayout")
	statsLayout.FillDirection = Enum.FillDirection.Horizontal
	statsLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
	statsLayout.Padding = UDim.new(0, 24)
	statsLayout.Parent = statsRow

	-- Create stat boxes
	local function createStatBox(name, label, value, color)
		local box = Instance.new("Frame")
		box.Name = name
		box.Size = UDim2.fromOffset(120, 64)
		box.BackgroundTransparency = 1
		box.Parent = statsRow

		local valueLabel = Instance.new("TextLabel")
		valueLabel.Name = "Value"
		valueLabel.Size = UDim2.new(1, 0, 0, 36)
		valueLabel.BackgroundTransparency = 1
		valueLabel.Font = Enum.Font.GothamBold
		valueLabel.TextSize = 28
		valueLabel.TextXAlignment = Enum.TextXAlignment.Left
		valueLabel.TextColor3 = color or Colors.TextPrimary
		valueLabel.Text = value
		valueLabel.Parent = box

		local labelText = Instance.new("TextLabel")
		labelText.Name = "Label"
		labelText.Position = UDim2.fromOffset(0, 36)
		labelText.Size = UDim2.new(1, 0, 0, 20)
		labelText.BackgroundTransparency = 1
		labelText.Font = Enum.Font.Gotham
		labelText.TextSize = 12
		labelText.TextXAlignment = Enum.TextXAlignment.Left
		labelText.TextColor3 = Colors.TextMuted
		labelText.Text = label
		labelText.Parent = box

		return box
	end

	createStatBox("Placement", "PLACEMENT", "#1", Colors.AccentGold)
	createStatBox("Kills", "KILLS", "0", Colors.AccentRed)
	createStatBox("Survived", "SURVIVED", "0s", Colors.AccentGreen)
	createStatBox("Coins", "COINS EARNED", "+0", Colors.AccentGold)

	-- Reward breakdown
	local breakdown = Instance.new("Frame")
	breakdown.Name = "Breakdown"
	breakdown.Position = UDim2.fromOffset(0, 144)
	breakdown.Size = UDim2.new(0.45, -8, 0, 260)
	breakdown.BackgroundColor3 = Colors.BackgroundDark
	breakdown.BorderSizePixel = 0
	breakdown.Parent = content

	local breakdownCorner = Instance.new("UICorner")
	breakdownCorner.CornerRadius = UDim.new(0, 12)
	breakdownCorner.Parent = breakdown

	local breakdownTitle = Instance.new("TextLabel")
	breakdownTitle.Name = "BreakdownTitle"
	breakdownTitle.Position = UDim2.fromOffset(16, 12)
	breakdownTitle.Size = UDim2.new(1, -32, 0, 24)
	breakdownTitle.BackgroundTransparency = 1
	breakdownTitle.Font = Enum.Font.GothamSemibold
	breakdownTitle.TextSize = 14
	breakdownTitle.TextXAlignment = Enum.TextXAlignment.Left
	breakdownTitle.TextColor3 = Colors.TextSecondary
	breakdownTitle.Text = "COIN BREAKDOWN"
	breakdownTitle.Parent = breakdown

	local breakdownList = Instance.new("Frame")
	breakdownList.Name = "BreakdownList"
	breakdownList.Position = UDim2.fromOffset(16, 44)
	breakdownList.Size = UDim2.new(1, -32, 1, -56)
	breakdownList.BackgroundTransparency = 1
	breakdownList.Parent = breakdown

	local breakdownLayout = Instance.new("UIListLayout")
	breakdownLayout.Padding = UDim.new(0, 8)
	breakdownLayout.SortOrder = Enum.SortOrder.LayoutOrder
	breakdownLayout.Parent = breakdownList

	-- Leaderboard
	local leaderboard = Instance.new("Frame")
	leaderboard.Name = "Leaderboard"
	leaderboard.Position = UDim2.new(0.45, 8, 0, 144)
	leaderboard.Size = UDim2.new(0.55, -8, 0, 260)
	leaderboard.BackgroundColor3 = Colors.BackgroundDark
	leaderboard.BorderSizePixel = 0
	leaderboard.Parent = content

	local leaderboardCorner = Instance.new("UICorner")
	leaderboardCorner.CornerRadius = UDim.new(0, 12)
	leaderboardCorner.Parent = leaderboard

	local leaderboardTitle = Instance.new("TextLabel")
	leaderboardTitle.Name = "LeaderboardTitle"
	leaderboardTitle.Position = UDim2.fromOffset(16, 12)
	leaderboardTitle.Size = UDim2.new(1, -32, 0, 24)
	leaderboardTitle.BackgroundTransparency = 1
	leaderboardTitle.Font = Enum.Font.GothamSemibold
	leaderboardTitle.TextSize = 14
	leaderboardTitle.TextXAlignment = Enum.TextXAlignment.Left
	leaderboardTitle.TextColor3 = Colors.TextSecondary
	leaderboardTitle.Text = "LEADERBOARD"
	leaderboardTitle.Parent = leaderboard

	-- Leaderboard scroll
	local leaderboardScroll = Instance.new("ScrollingFrame")
	leaderboardScroll.Name = "LeaderboardScroll"
	leaderboardScroll.Position = UDim2.fromOffset(8, 44)
	leaderboardScroll.Size = UDim2.new(1, -16, 1, -56)
	leaderboardScroll.BackgroundTransparency = 1
	leaderboardScroll.BorderSizePixel = 0
	leaderboardScroll.ScrollBarThickness = 4
	leaderboardScroll.ScrollBarImageColor3 = Colors.Border
	leaderboardScroll.CanvasSize = UDim2.fromScale(0, 0)
	leaderboardScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	leaderboardScroll.Parent = leaderboard

	local leaderboardLayout = Instance.new("UIListLayout")
	leaderboardLayout.Padding = UDim.new(0, 4)
	leaderboardLayout.SortOrder = Enum.SortOrder.LayoutOrder
	leaderboardLayout.Parent = leaderboardScroll

	return gui
end

-- ============================================================================
-- UPDATE FUNCTIONS
-- ============================================================================
local function clearList(parent)
	for _, child in ipairs(parent:GetChildren()) do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
end

local function createBreakdownRow(label, value, layoutOrder)
	local gui = createUI()
	local list = gui.Dim.Main.Content.Breakdown.BreakdownList

	local row = Instance.new("Frame")
	row.Name = "Row"
	row.Size = UDim2.new(1, 0, 0, 28)
	row.BackgroundTransparency = 1
	row.LayoutOrder = layoutOrder
	row.Parent = list

	local labelText = Instance.new("TextLabel")
	labelText.Size = UDim2.new(0.7, 0, 1, 0)
	labelText.BackgroundTransparency = 1
	labelText.Font = Enum.Font.Gotham
	labelText.TextSize = 13
	labelText.TextXAlignment = Enum.TextXAlignment.Left
	labelText.TextColor3 = Colors.TextSecondary
	labelText.Text = label
	labelText.Parent = row

	local valueText = Instance.new("TextLabel")
	valueText.AnchorPoint = Vector2.new(1, 0)
	valueText.Position = UDim2.fromScale(1, 0)
	valueText.Size = UDim2.new(0.3, 0, 1, 0)
	valueText.BackgroundTransparency = 1
	valueText.Font = Enum.Font.GothamSemibold
	valueText.TextSize = 13
	valueText.TextXAlignment = Enum.TextXAlignment.Right
	valueText.TextColor3 = value > 0 and Colors.AccentGold or Colors.TextMuted
	valueText.Text = "+" .. tostring(value)
	valueText.Parent = row

	return row
end

local function createLeaderboardRow(placement, name, kills, survived, isYou, layoutOrder)
	local gui = createUI()
	local scroll = gui.Dim.Main.Content.Leaderboard.LeaderboardScroll

	local row = Instance.new("Frame")
	row.Name = "Row"
	row.Size = UDim2.new(1, -8, 0, 36)
	row.BackgroundColor3 = isYou and Colors.Accent or Colors.Background
	row.BackgroundTransparency = isYou and 0.8 or 0.5
	row.LayoutOrder = layoutOrder
	row.Parent = scroll

	local rowCorner = Instance.new("UICorner")
	rowCorner.CornerRadius = UDim.new(0, 6)
	rowCorner.Parent = row

	-- Placement
	local placementColor = Colors.TextPrimary
	if placement == 1 then
		placementColor = Colors.AccentGold
	elseif placement == 2 then
		placementColor = Color3.fromRGB(192, 192, 192)
	elseif placement == 3 then
		placementColor = Color3.fromRGB(205, 127, 50)
	end

	local placementLabel = Instance.new("TextLabel")
	placementLabel.Position = UDim2.fromOffset(8, 0)
	placementLabel.Size = UDim2.fromOffset(30, 36)
	placementLabel.BackgroundTransparency = 1
	placementLabel.Font = Enum.Font.GothamBold
	placementLabel.TextSize = 14
	placementLabel.TextXAlignment = Enum.TextXAlignment.Center
	placementLabel.TextColor3 = placementColor
	placementLabel.Text = "#" .. tostring(placement)
	placementLabel.Parent = row

	-- Name
	local nameLabel = Instance.new("TextLabel")
	nameLabel.Position = UDim2.fromOffset(44, 0)
	nameLabel.Size = UDim2.new(0.45, -44, 1, 0)
	nameLabel.BackgroundTransparency = 1
	nameLabel.Font = Enum.Font.GothamSemibold
	nameLabel.TextSize = 13
	nameLabel.TextXAlignment = Enum.TextXAlignment.Left
	nameLabel.TextColor3 = isYou and Colors.TextPrimary or Colors.TextSecondary
	nameLabel.Text = name .. (isYou and " (You)" or "")
	nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
	nameLabel.Parent = row

	-- Kills
	local killsLabel = Instance.new("TextLabel")
	killsLabel.Position = UDim2.fromScale(0.55, 0)
	killsLabel.Size = UDim2.new(0.2, 0, 1, 0)
	killsLabel.BackgroundTransparency = 1
	killsLabel.Font = Enum.Font.Gotham
	killsLabel.TextSize = 12
	killsLabel.TextXAlignment = Enum.TextXAlignment.Center
	killsLabel.TextColor3 = Colors.TextMuted
	killsLabel.Text = kills .. " kills"
	killsLabel.Parent = row

	-- Survived
	local survivedLabel = Instance.new("TextLabel")
	survivedLabel.Position = UDim2.fromScale(0.75, 0)
	survivedLabel.Size = UDim2.new(0.25, -8, 1, 0)
	survivedLabel.BackgroundTransparency = 1
	survivedLabel.Font = Enum.Font.Gotham
	survivedLabel.TextSize = 12
	survivedLabel.TextXAlignment = Enum.TextXAlignment.Right
	survivedLabel.TextColor3 = Colors.TextMuted
	survivedLabel.Text = survived .. "s"
	survivedLabel.Parent = row

	return row
end

local function updateResults(data)
	local gui = createUI()
	local main = gui.Dim.Main
	local content = main.Content

	local isWinner = data.you and data.you.isWinner

	-- Update header
	local title = main.Header.Title
	title.Text = isWinner and "VICTORY!" or "ROUND OVER"
	title.TextColor3 = isWinner and Colors.Victory or Colors.Defeat

	local subtitle = main.Header.Subtitle
	subtitle.Text = string.format("Mode: %s   |   Map: %s", data.mode or "?", data.map or "?")

	-- Update your stats
	local yourStats = content.YourStats.StatsRow
	local you = data.you or {}

	local placement = yourStats:FindFirstChild("Placement")
	if placement then
		local val = placement:FindFirstChild("Value")
		if val then val.Text = "#" .. tostring(you.placement or "?") end
	end

	local kills = yourStats:FindFirstChild("Kills")
	if kills then
		local val = kills:FindFirstChild("Value")
		if val then val.Text = tostring(you.kills or 0) end
	end

	local survived = yourStats:FindFirstChild("Survived")
	if survived then
		local val = survived:FindFirstChild("Value")
		if val then val.Text = tostring(you.survived or 0) .. "s" end
	end

	local coins = yourStats:FindFirstChild("Coins")
	if coins then
		local val = coins:FindFirstChild("Value")
		if val then val.Text = "+" .. tostring(you.coinsEarned or 0) end
	end

	-- Update breakdown
	local breakdownList = content.Breakdown.BreakdownList
	clearList(breakdownList)

	local breakdown = data.breakdown or {}
	for i, item in ipairs(breakdown) do
		createBreakdownRow(item.label or "?", item.value or 0, i)
	end

	-- Total row
	local totalCoins = you.coinsEarned or 0
	local totalRow = createBreakdownRow("TOTAL", totalCoins, #breakdown + 1)
	local totalLabel = totalRow:FindFirstChild("TextLabel")
	if totalLabel then
		totalLabel.Font = Enum.Font.GothamBold
		totalLabel.TextColor3 = Colors.TextPrimary
	end

	-- Update leaderboard
	local scroll = content.Leaderboard.LeaderboardScroll
	clearList(scroll)

	local board = data.board or {}
	for i, entry in ipairs(board) do
		if i > 10 then break end
		local isYou = entry.name == player.Name
		createLeaderboardRow(entry.placement or i, entry.name or "?", entry.kills or 0, entry.survived or 0, isYou, i)
	end
end

-- ============================================================================
-- SHOW/HIDE
-- ============================================================================
local function showResults()
	if isShowing then return end
	isShowing = true

	local gui = createUI()
	gui.Enabled = true

	local main = gui.Dim.Main

	-- Animate in
	main.Position = UDim2.fromScale(0.5, 0.55)
	main.BackgroundTransparency = 0.5

	local tweenInfo = TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(main, tweenInfo, {
		Position = UDim2.fromScale(0.5, 0.5),
		BackgroundTransparency = 0
	}):Play()

	local dim = gui.Dim
	dim.BackgroundTransparency = 1
	TweenService:Create(dim, tweenInfo, {
		BackgroundTransparency = 0.4
	}):Play()
end

function hideResults()
	if not isShowing then return end

	local gui = createUI()
	local main = gui.Dim.Main
	local dim = gui.Dim

	local tweenInfo = TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In)

	TweenService:Create(main, tweenInfo, {
		Position = UDim2.fromScale(0.5, 0.55),
		BackgroundTransparency = 0.5
	}):Play()

	TweenService:Create(dim, tweenInfo, {
		BackgroundTransparency = 1
	}):Play()

	task.delay(0.2, function()
		gui.Enabled = false
		isShowing = false
	end)
end

-- ============================================================================
-- EVENT HANDLER
-- ============================================================================
RoundResultsEvent.OnClientEvent:Connect(function(data)
	if typeof(data) ~= "table" then return end

	local roundId = data.roundId or 0
	if roundId == 0 then return end

	-- Prevent duplicate displays
	if roundId == lastRoundId then return end
	lastRoundId = roundId

	updateResults(data)
	showResults()

	-- Auto-hide after 15 seconds
	task.delay(15, function()
		if lastRoundId == roundId then
			hideResults()
		end
	end)
end)

-- ============================================================================
-- INITIALIZATION
-- ============================================================================
createUI()
print("[RoundResultsUI] Initialized")
