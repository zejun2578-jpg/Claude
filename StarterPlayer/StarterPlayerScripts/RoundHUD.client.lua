--!nocheck
-- StarterPlayerScripts/RoundHUD.client.lua
-- ============================================================================
-- ROUND HUD
-- Shows round status, timer, and current mode during gameplay
-- ============================================================================

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer

-- Wait for settings
local RS = ReplicatedStorage:WaitForChild("RoundSystemSettings", 30)
if not RS then
	warn("[RoundHUD] RoundSystemSettings not found!")
	return
end

local GameOn = RS:WaitForChild("GameOn", 5)
local Status = RS:WaitForChild("Status", 5)
local Timer = RS:WaitForChild("Timer", 5)
local CurrentMode = RS:WaitForChild("CurrentMode", 5)
local CurrentMap = RS:FindFirstChild("CurrentMap")

-- ============================================================================
-- COLORS
-- ============================================================================
local Colors = {
	Background = Color3.fromRGB(0, 0, 0),
	TextPrimary = Color3.fromRGB(255, 255, 255),
	TextSecondary = Color3.fromRGB(180, 180, 180),
	Accent = Color3.fromRGB(120, 90, 255),
	Warning = Color3.fromRGB(255, 200, 80),
	Danger = Color3.fromRGB(255, 80, 80),
}

-- ============================================================================
-- UI SETUP
-- ============================================================================
local gui = nil
local statusLabel = nil
local timerLabel = nil
local modeLabel = nil

local function createUI()
	if gui then return gui end

	gui = Instance.new("ScreenGui")
	gui.Name = "RoundHUD"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 100
	gui.Parent = player:WaitForChild("PlayerGui")

	-- Top center container
	local topCenter = Instance.new("Frame")
	topCenter.Name = "TopCenter"
	topCenter.AnchorPoint = Vector2.new(0.5, 0)
	topCenter.Position = UDim2.new(0.5, 0, 0, 10)
	topCenter.Size = UDim2.fromOffset(400, 90)
	topCenter.BackgroundTransparency = 1
	topCenter.Parent = gui

	-- Status text (big announcement text)
	statusLabel = Instance.new("TextLabel")
	statusLabel.Name = "Status"
	statusLabel.AnchorPoint = Vector2.new(0.5, 0)
	statusLabel.Position = UDim2.fromScale(0.5, 0)
	statusLabel.Size = UDim2.new(1, 0, 0, 40)
	statusLabel.BackgroundTransparency = 1
	statusLabel.Font = Enum.Font.GothamBold
	statusLabel.TextSize = 24
	statusLabel.TextColor3 = Colors.TextPrimary
	statusLabel.TextStrokeTransparency = 0.5
	statusLabel.TextStrokeColor3 = Colors.Background
	statusLabel.Text = ""
	statusLabel.Parent = topCenter

	-- Timer (below status)
	timerLabel = Instance.new("TextLabel")
	timerLabel.Name = "Timer"
	timerLabel.AnchorPoint = Vector2.new(0.5, 0)
	timerLabel.Position = UDim2.fromOffset(0, 45)
	timerLabel.Position = UDim2.new(0.5, 0, 0, 45)
	timerLabel.Size = UDim2.fromOffset(100, 40)
	timerLabel.BackgroundColor3 = Colors.Background
	timerLabel.BackgroundTransparency = 0.5
	timerLabel.BorderSizePixel = 0
	timerLabel.Font = Enum.Font.GothamBold
	timerLabel.TextSize = 28
	timerLabel.TextColor3 = Colors.TextPrimary
	timerLabel.Text = ""
	timerLabel.Visible = false
	timerLabel.Parent = topCenter

	local timerCorner = Instance.new("UICorner")
	timerCorner.CornerRadius = UDim.new(0, 8)
	timerCorner.Parent = timerLabel

	-- Mode indicator (top right)
	modeLabel = Instance.new("TextLabel")
	modeLabel.Name = "Mode"
	modeLabel.AnchorPoint = Vector2.new(1, 0)
	modeLabel.Position = UDim2.new(1, -20, 0, 10)
	modeLabel.Size = UDim2.fromOffset(200, 30)
	modeLabel.BackgroundColor3 = Colors.Accent
	modeLabel.BackgroundTransparency = 0.3
	modeLabel.BorderSizePixel = 0
	modeLabel.Font = Enum.Font.GothamSemibold
	modeLabel.TextSize = 14
	modeLabel.TextColor3 = Colors.TextPrimary
	modeLabel.Text = ""
	modeLabel.Visible = false
	modeLabel.Parent = gui

	local modeCorner = Instance.new("UICorner")
	modeCorner.CornerRadius = UDim.new(0, 6)
	modeCorner.Parent = modeLabel

	return gui
end

-- ============================================================================
-- UPDATE FUNCTIONS
-- ============================================================================
local function updateStatus()
	if not statusLabel then return end

	local text = Status.Value or ""
	statusLabel.Text = text

	-- Animate on change
	if text ~= "" then
		statusLabel.TextTransparency = 1
		TweenService:Create(statusLabel, TweenInfo.new(0.2), {
			TextTransparency = 0
		}):Play()
	end
end

local function updateTimer()
	if not timerLabel then return end

	local time = Timer.Value or 0

	if time > 0 and GameOn.Value then
		timerLabel.Visible = true
		timerLabel.Text = tostring(time)

		-- Color based on time remaining
		if time <= 10 then
			timerLabel.TextColor3 = Colors.Danger
		elseif time <= 30 then
			timerLabel.TextColor3 = Colors.Warning
		else
			timerLabel.TextColor3 = Colors.TextPrimary
		end
	else
		timerLabel.Visible = false
	end
end

local function updateMode()
	if not modeLabel then return end

	local mode = CurrentMode.Value or ""
	local map = CurrentMap and CurrentMap.Value or ""

	if mode ~= "" and mode ~= " " and GameOn.Value then
		modeLabel.Visible = true
		if map ~= "" then
			modeLabel.Text = mode .. " | " .. map
		else
			modeLabel.Text = mode
		end
	else
		modeLabel.Visible = false
	end
end

local function updateGameState()
	updateTimer()
	updateMode()
end

-- ============================================================================
-- EVENT CONNECTIONS
-- ============================================================================
createUI()

if Status then
	Status.Changed:Connect(updateStatus)
	updateStatus()
end

if Timer then
	Timer.Changed:Connect(updateTimer)
	updateTimer()
end

if CurrentMode then
	CurrentMode.Changed:Connect(updateMode)
	updateMode()
end

if CurrentMap then
	CurrentMap.Changed:Connect(updateMode)
end

if GameOn then
	GameOn.Changed:Connect(updateGameState)
	updateGameState()
end

print("[RoundHUD] Initialized")
