--!nocheck
-- StarterPlayerScripts/VotingUI.client.lua
-- ============================================================================
-- VOTING UI
-- Displays map and mode voting during voting phase
-- ============================================================================

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer

-- Wait for remotes
local Remotes = ReplicatedStorage:WaitForChild("Remotes", 30)
if not Remotes then
	warn("[VotingUI] Remotes folder not found!")
	return
end

local VotingEvent = Remotes:WaitForChild("VotingEvent", 10)
if not VotingEvent then
	warn("[VotingUI] VotingEvent not found!")
	return
end

-- Wait for settings
local RS = ReplicatedStorage:WaitForChild("RoundSystemSettings", 10)
local VoteSystemFolder = RS and RS:WaitForChild("VoteSystem", 5)
local ModeVoteFolder = RS and RS:WaitForChild("ModeVoteSystem", 5)

-- ============================================================================
-- COLORS
-- ============================================================================
local Colors = {
	Background = Color3.fromRGB(18, 18, 28),
	BackgroundDark = Color3.fromRGB(12, 12, 20),
	Accent = Color3.fromRGB(120, 90, 255),
	AccentHover = Color3.fromRGB(140, 110, 255),
	TextPrimary = Color3.fromRGB(240, 240, 255),
	TextSecondary = Color3.fromRGB(170, 170, 200),
	Border = Color3.fromRGB(60, 60, 80),
	Selected = Color3.fromRGB(80, 200, 120),
}

-- ============================================================================
-- STATE
-- ============================================================================
local gui = nil
local isVoting = false
local selectedMap = nil
local selectedMode = nil
local mapButtons = {}
local modeButtons = {}

-- ============================================================================
-- UI CREATION
-- ============================================================================
local function createUI()
	if gui then return gui end

	gui = Instance.new("ScreenGui")
	gui.Name = "VotingUI"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 5000
	gui.Enabled = false
	gui.Parent = player:WaitForChild("PlayerGui")

	-- Main panel
	local main = Instance.new("Frame")
	main.Name = "Main"
	main.AnchorPoint = Vector2.new(0.5, 0.5)
	main.Position = UDim2.fromScale(0.5, 0.5)
	main.Size = UDim2.fromOffset(700, 500)
	main.BackgroundColor3 = Colors.Background
	main.BackgroundTransparency = 0.1
	main.BorderSizePixel = 0
	main.Parent = gui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 16)
	corner.Parent = main

	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 2
	stroke.Transparency = 0.3
	stroke.Color = Colors.Border
	stroke.Parent = main

	-- Title
	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.Position = UDim2.fromOffset(24, 16)
	title.Size = UDim2.new(1, -48, 0, 40)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.GothamBold
	title.TextSize = 28
	title.TextXAlignment = Enum.TextXAlignment.Center
	title.TextColor3 = Colors.TextPrimary
	title.Text = "VOTE FOR MAP & MODE"
	title.Parent = main

	-- Timer
	local timer = Instance.new("TextLabel")
	timer.Name = "Timer"
	timer.AnchorPoint = Vector2.new(1, 0)
	timer.Position = UDim2.new(1, -16, 0, 16)
	timer.Size = UDim2.fromOffset(60, 40)
	timer.BackgroundTransparency = 1
	timer.Font = Enum.Font.GothamBold
	timer.TextSize = 24
	timer.TextXAlignment = Enum.TextXAlignment.Right
	timer.TextColor3 = Colors.Accent
	timer.Text = "15"
	timer.Parent = main

	-- Mode section
	local modeSection = Instance.new("Frame")
	modeSection.Name = "ModeSection"
	modeSection.Position = UDim2.fromOffset(24, 70)
	modeSection.Size = UDim2.new(1, -48, 0, 100)
	modeSection.BackgroundTransparency = 1
	modeSection.Parent = main

	local modeTitle = Instance.new("TextLabel")
	modeTitle.Name = "Title"
	modeTitle.Size = UDim2.new(1, 0, 0, 24)
	modeTitle.BackgroundTransparency = 1
	modeTitle.Font = Enum.Font.GothamSemibold
	modeTitle.TextSize = 14
	modeTitle.TextXAlignment = Enum.TextXAlignment.Left
	modeTitle.TextColor3 = Colors.TextSecondary
	modeTitle.Text = "GAME MODE"
	modeTitle.Parent = modeSection

	local modeContainer = Instance.new("Frame")
	modeContainer.Name = "Container"
	modeContainer.Position = UDim2.fromOffset(0, 30)
	modeContainer.Size = UDim2.new(1, 0, 0, 60)
	modeContainer.BackgroundTransparency = 1
	modeContainer.Parent = modeSection

	local modeLayout = Instance.new("UIListLayout")
	modeLayout.FillDirection = Enum.FillDirection.Horizontal
	modeLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	modeLayout.Padding = UDim.new(0, 12)
	modeLayout.Parent = modeContainer

	-- Map section
	local mapSection = Instance.new("Frame")
	mapSection.Name = "MapSection"
	mapSection.Position = UDim2.fromOffset(24, 180)
	mapSection.Size = UDim2.new(1, -48, 0, 280)
	mapSection.BackgroundTransparency = 1
	mapSection.Parent = main

	local mapTitle = Instance.new("TextLabel")
	mapTitle.Name = "Title"
	mapTitle.Size = UDim2.new(1, 0, 0, 24)
	mapTitle.BackgroundTransparency = 1
	mapTitle.Font = Enum.Font.GothamSemibold
	mapTitle.TextSize = 14
	mapTitle.TextXAlignment = Enum.TextXAlignment.Left
	mapTitle.TextColor3 = Colors.TextSecondary
	mapTitle.Text = "SELECT MAP"
	mapTitle.Parent = mapSection

	local mapContainer = Instance.new("Frame")
	mapContainer.Name = "Container"
	mapContainer.Position = UDim2.fromOffset(0, 30)
	mapContainer.Size = UDim2.new(1, 0, 1, -30)
	mapContainer.BackgroundTransparency = 1
	mapContainer.Parent = mapSection

	local mapLayout = Instance.new("UIGridLayout")
	mapLayout.CellSize = UDim2.fromOffset(150, 180)
	mapLayout.CellPadding = UDim2.fromOffset(16, 16)
	mapLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	mapLayout.Parent = mapContainer

	return gui
end

local function createModeButton(modeName, voteCount)
	local gui = createUI()
	local container = gui.Main.ModeSection.Container

	local btn = Instance.new("TextButton")
	btn.Name = modeName
	btn.Size = UDim2.fromOffset(180, 50)
	btn.BackgroundColor3 = Colors.BackgroundDark
	btn.BorderSizePixel = 0
	btn.Font = Enum.Font.GothamSemibold
	btn.TextSize = 14
	btn.TextColor3 = Colors.TextPrimary
	btn.Text = modeName .. " (" .. voteCount .. ")"
	btn.Parent = container

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = btn

	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 2
	stroke.Transparency = 0.5
	stroke.Color = Colors.Border
	stroke.Parent = btn

	btn.MouseEnter:Connect(function()
		if selectedMode ~= modeName then
			TweenService:Create(btn, TweenInfo.new(0.15), {
				BackgroundColor3 = Colors.AccentHover
			}):Play()
		end
	end)

	btn.MouseLeave:Connect(function()
		if selectedMode ~= modeName then
			TweenService:Create(btn, TweenInfo.new(0.15), {
				BackgroundColor3 = Colors.BackgroundDark
			}):Play()
		end
	end)

	btn.MouseButton1Click:Connect(function()
		selectedMode = modeName
		VotingEvent:FireServer("VoteMode", modeName)
		updateModeSelection()
	end)

	modeButtons[modeName] = btn
	return btn
end

local function createMapButton(mapName, imageId, voteCount)
	local gui = createUI()
	local container = gui.Main.MapSection.Container

	local btn = Instance.new("TextButton")
	btn.Name = mapName
	btn.Size = UDim2.fromOffset(150, 180)
	btn.BackgroundColor3 = Colors.BackgroundDark
	btn.BorderSizePixel = 0
	btn.Text = ""
	btn.Parent = container

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 12)
	corner.Parent = btn

	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 2
	stroke.Transparency = 0.5
	stroke.Color = Colors.Border
	stroke.Parent = btn

	-- Image
	local img = Instance.new("ImageLabel")
	img.Name = "Image"
	img.Position = UDim2.fromOffset(8, 8)
	img.Size = UDim2.new(1, -16, 0, 100)
	img.BackgroundColor3 = Color3.fromRGB(30, 30, 40)
	img.BorderSizePixel = 0
	if imageId and imageId ~= "0" then
		img.Image = "rbxassetid://" .. imageId
	end
	img.ScaleType = Enum.ScaleType.Crop
	img.Parent = btn

	local imgCorner = Instance.new("UICorner")
	imgCorner.CornerRadius = UDim.new(0, 8)
	imgCorner.Parent = img

	-- Name
	local nameLabel = Instance.new("TextLabel")
	nameLabel.Name = "MapName"
	nameLabel.Position = UDim2.fromOffset(8, 116)
	nameLabel.Size = UDim2.new(1, -16, 0, 24)
	nameLabel.BackgroundTransparency = 1
	nameLabel.Font = Enum.Font.GothamSemibold
	nameLabel.TextSize = 12
	nameLabel.TextColor3 = Colors.TextPrimary
	nameLabel.Text = mapName
	nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
	nameLabel.Parent = btn

	-- Vote count
	local voteLabel = Instance.new("TextLabel")
	voteLabel.Name = "Votes"
	voteLabel.Position = UDim2.fromOffset(8, 144)
	voteLabel.Size = UDim2.new(1, -16, 0, 24)
	voteLabel.BackgroundTransparency = 1
	voteLabel.Font = Enum.Font.GothamBold
	voteLabel.TextSize = 18
	voteLabel.TextColor3 = Colors.Accent
	voteLabel.Text = tostring(voteCount) .. " votes"
	voteLabel.Parent = btn

	btn.MouseEnter:Connect(function()
		if selectedMap ~= mapName then
			TweenService:Create(btn, TweenInfo.new(0.15), {
				BackgroundColor3 = Colors.AccentHover
			}):Play()
		end
	end)

	btn.MouseLeave:Connect(function()
		if selectedMap ~= mapName then
			TweenService:Create(btn, TweenInfo.new(0.15), {
				BackgroundColor3 = Colors.BackgroundDark
			}):Play()
		end
	end)

	btn.MouseButton1Click:Connect(function()
		selectedMap = mapName
		VotingEvent:FireServer("VoteMap", mapName)
		updateMapSelection()
	end)

	mapButtons[mapName] = btn
	return btn
end

local function updateModeSelection()
	for name, btn in pairs(modeButtons) do
		if name == selectedMode then
			btn.BackgroundColor3 = Colors.Selected
			local stroke = btn:FindFirstChildOfClass("UIStroke")
			if stroke then stroke.Color = Colors.Selected end
		else
			btn.BackgroundColor3 = Colors.BackgroundDark
			local stroke = btn:FindFirstChildOfClass("UIStroke")
			if stroke then stroke.Color = Colors.Border end
		end
	end
end

local function updateMapSelection()
	for name, btn in pairs(mapButtons) do
		if name == selectedMap then
			btn.BackgroundColor3 = Colors.Selected
			local stroke = btn:FindFirstChildOfClass("UIStroke")
			if stroke then stroke.Color = Colors.Selected end
		else
			btn.BackgroundColor3 = Colors.BackgroundDark
			local stroke = btn:FindFirstChildOfClass("UIStroke")
			if stroke then stroke.Color = Colors.Border end
		end
	end
end

local function clearVotingUI()
	if not gui then return end

	local modeContainer = gui.Main.ModeSection.Container
	for _, child in ipairs(modeContainer:GetChildren()) do
		if child:IsA("TextButton") then
			child:Destroy()
		end
	end

	local mapContainer = gui.Main.MapSection.Container
	for _, child in ipairs(mapContainer:GetChildren()) do
		if child:IsA("TextButton") then
			child:Destroy()
		end
	end

	mapButtons = {}
	modeButtons = {}
	selectedMap = nil
	selectedMode = nil
end

-- ============================================================================
-- VOTE COUNT UPDATES
-- ============================================================================
local function updateVoteCounts()
	if not isVoting then return end

	-- Update mode vote counts
	if ModeVoteFolder then
		for name, btn in pairs(modeButtons) do
			local val = ModeVoteFolder:FindFirstChild(name)
			if val and val:IsA("IntValue") then
				btn.Text = name .. " (" .. val.Value .. ")"
			end
		end
	end

	-- Update map vote counts
	if VoteSystemFolder then
		for name, btn in pairs(mapButtons) do
			local val = VoteSystemFolder:FindFirstChild(name)
			local voteLabel = btn:FindFirstChild("Votes")
			if val and val:IsA("IntValue") and voteLabel then
				voteLabel.Text = val.Value .. " votes"
			end
		end
	end
end

-- Connect to vote changes
if VoteSystemFolder then
	for _, v in ipairs(VoteSystemFolder:GetChildren()) do
		if v:IsA("IntValue") then
			v.Changed:Connect(updateVoteCounts)
		end
	end
end

if ModeVoteFolder then
	for _, v in ipairs(ModeVoteFolder:GetChildren()) do
		if v:IsA("IntValue") then
			v.Changed:Connect(updateVoteCounts)
		end
	end
end

-- ============================================================================
-- TIMER UPDATE
-- ============================================================================
local timerConnection = nil

local function startTimer(duration)
	if timerConnection then
		timerConnection:Disconnect()
	end

	local gui = createUI()
	local timerLabel = gui.Main.Timer
	local remaining = duration

	timerConnection = game:GetService("RunService").Heartbeat:Connect(function(dt)
		remaining -= dt
		if remaining <= 0 then
			timerLabel.Text = "0"
			if timerConnection then
				timerConnection:Disconnect()
				timerConnection = nil
			end
		else
			timerLabel.Text = tostring(math.ceil(remaining))
		end
	end)
end

-- ============================================================================
-- EVENT HANDLER
-- ============================================================================
VotingEvent.OnClientEvent:Connect(function(phase, data)
	if phase == "StartUnifiedVoting" then
		createUI()
		clearVotingUI()

		isVoting = true

		-- Create mode buttons
		for _, modeName in ipairs(data.modes or {}) do
			createModeButton(modeName, 0)
		end

		-- Create map buttons
		for _, mapData in ipairs(data.maps or {}) do
			createMapButton(mapData.MapName, mapData.MapImage, 0)
		end

		-- Start timer
		startTimer(data.timer or 15)

		-- Show UI
		gui.Enabled = true

		local main = gui.Main
		main.Position = UDim2.fromScale(0.5, 0.55)
		main.BackgroundTransparency = 0.5

		TweenService:Create(main, TweenInfo.new(0.3, Enum.EasingStyle.Quad), {
			Position = UDim2.fromScale(0.5, 0.5),
			BackgroundTransparency = 0.1
		}):Play()

	elseif phase == "End" then
		isVoting = false

		if timerConnection then
			timerConnection:Disconnect()
			timerConnection = nil
		end

		if gui then
			local main = gui.Main
			TweenService:Create(main, TweenInfo.new(0.2, Enum.EasingStyle.Quad), {
				Position = UDim2.fromScale(0.5, 0.55),
				BackgroundTransparency = 0.5
			}):Play()

			task.delay(0.2, function()
				gui.Enabled = false
			end)
		end
	end
end)

-- ============================================================================
-- INITIALIZATION
-- ============================================================================
createUI()
print("[VotingUI] Initialized")
