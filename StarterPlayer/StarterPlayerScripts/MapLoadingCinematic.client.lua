--!nocheck
-- StarterPlayerScripts/MapLoadingCinematic.client.lua
-- ============================================================================
-- LOADING MAP CINEMATIC
-- Shows a spinning aerial view of the map while loading with progress counter
-- Based on DevForum camera animation techniques with TweenService
-- ============================================================================

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

-- Wait for remotes
local Remotes = ReplicatedStorage:WaitForChild("Remotes", 30)
if not Remotes then
	warn("[MapLoadingCinematic] Remotes folder not found!")
	return
end

local MapLoadingEvent = Remotes:WaitForChild("MapLoadingEvent", 10)
if not MapLoadingEvent then
	warn("[MapLoadingCinematic] MapLoadingEvent not found!")
	return
end

-- ============================================================================
-- UI SETUP
-- ============================================================================
local loadingGui = nil
local mainFrame = nil
local titleLabel = nil
local progressLabel = nil
local progressBar = nil
local progressBarFill = nil
local mapNameLabel = nil

local function createLoadingUI()
	if loadingGui then return end

	loadingGui = Instance.new("ScreenGui")
	loadingGui.Name = "MapLoadingCinematic"
	loadingGui.IgnoreGuiInset = true
	loadingGui.ResetOnSpawn = false
	loadingGui.DisplayOrder = 10000
	loadingGui.Enabled = false
	loadingGui.Parent = player:WaitForChild("PlayerGui")

	-- Background dim
	local bg = Instance.new("Frame")
	bg.Name = "Background"
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	bg.BackgroundTransparency = 0.3
	bg.BorderSizePixel = 0
	bg.Parent = loadingGui

	-- Main container
	mainFrame = Instance.new("Frame")
	mainFrame.Name = "MainFrame"
	mainFrame.AnchorPoint = Vector2.new(0.5, 0.5)
	mainFrame.Position = UDim2.fromScale(0.5, 0.5)
	mainFrame.Size = UDim2.fromScale(0.8, 0.8)
	mainFrame.BackgroundTransparency = 1
	mainFrame.Parent = loadingGui

	-- Title "Loading Map"
	titleLabel = Instance.new("TextLabel")
	titleLabel.Name = "Title"
	titleLabel.AnchorPoint = Vector2.new(0.5, 0)
	titleLabel.Position = UDim2.fromScale(0.5, 0.05)
	titleLabel.Size = UDim2.fromScale(0.8, 0.1)
	titleLabel.BackgroundTransparency = 1
	titleLabel.Font = Enum.Font.GothamBold
	titleLabel.TextColor3 = Color3.fromRGB(180, 60, 60)
	titleLabel.TextScaled = true
	titleLabel.Text = "Loading Map"
	titleLabel.TextStrokeTransparency = 0.5
	titleLabel.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
	titleLabel.Parent = mainFrame

	-- Map name label
	mapNameLabel = Instance.new("TextLabel")
	mapNameLabel.Name = "MapName"
	mapNameLabel.AnchorPoint = Vector2.new(0.5, 0)
	mapNameLabel.Position = UDim2.fromScale(0.5, 0.15)
	mapNameLabel.Size = UDim2.fromScale(0.6, 0.06)
	mapNameLabel.BackgroundTransparency = 1
	mapNameLabel.Font = Enum.Font.GothamSemibold
	mapNameLabel.TextColor3 = Color3.fromRGB(200, 200, 200)
	mapNameLabel.TextScaled = true
	mapNameLabel.Text = ""
	mapNameLabel.Parent = mainFrame

	-- Progress counter (like 601/793 in screenshot)
	progressLabel = Instance.new("TextLabel")
	progressLabel.Name = "Progress"
	progressLabel.AnchorPoint = Vector2.new(0.5, 1)
	progressLabel.Position = UDim2.fromScale(0.5, 0.92)
	progressLabel.Size = UDim2.fromScale(0.5, 0.15)
	progressLabel.BackgroundTransparency = 1
	progressLabel.Font = Enum.Font.GothamBold
	progressLabel.TextColor3 = Color3.fromRGB(180, 60, 60)
	progressLabel.TextScaled = true
	progressLabel.Text = "0/0"
	progressLabel.TextStrokeTransparency = 0.5
	progressLabel.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
	progressLabel.Parent = mainFrame

	-- Progress bar background
	progressBar = Instance.new("Frame")
	progressBar.Name = "ProgressBar"
	progressBar.AnchorPoint = Vector2.new(0.5, 1)
	progressBar.Position = UDim2.fromScale(0.5, 0.78)
	progressBar.Size = UDim2.fromScale(0.6, 0.02)
	progressBar.BackgroundColor3 = Color3.fromRGB(40, 40, 50)
	progressBar.BorderSizePixel = 0
	progressBar.Parent = mainFrame

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = progressBar

	-- Progress bar fill
	progressBarFill = Instance.new("Frame")
	progressBarFill.Name = "Fill"
	progressBarFill.Size = UDim2.fromScale(0, 1)
	progressBarFill.BackgroundColor3 = Color3.fromRGB(180, 60, 60)
	progressBarFill.BorderSizePixel = 0
	progressBarFill.Parent = progressBar

	local fillCorner = Instance.new("UICorner")
	fillCorner.CornerRadius = UDim.new(0.5, 0)
	fillCorner.Parent = progressBarFill

	-- Scanline effect (like in screenshot)
	local scanlines = Instance.new("Frame")
	scanlines.Name = "Scanlines"
	scanlines.Size = UDim2.fromScale(1, 1)
	scanlines.BackgroundTransparency = 0.95
	scanlines.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	scanlines.BorderSizePixel = 0
	scanlines.ZIndex = 5
	scanlines.Parent = loadingGui

	-- Create horizontal scanline pattern
	for i = 0, 50 do
		local line = Instance.new("Frame")
		line.Size = UDim2.new(1, 0, 0, 1)
		line.Position = UDim2.fromScale(0, i / 50)
		line.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
		line.BackgroundTransparency = 0.8
		line.BorderSizePixel = 0
		line.Parent = scanlines
	end

	-- Vignette effect
	local vignette = Instance.new("ImageLabel")
	vignette.Name = "Vignette"
	vignette.Size = UDim2.fromScale(1, 1)
	vignette.BackgroundTransparency = 1
	vignette.ImageColor3 = Color3.fromRGB(0, 0, 0)
	vignette.ImageTransparency = 0.3
	vignette.Image = "rbxassetid://1049219073" -- Radial gradient vignette
	vignette.ZIndex = 4
	vignette.Parent = loadingGui
end

-- ============================================================================
-- CAMERA CINEMATIC
-- ============================================================================
local isLoading = false
local originalCameraType = nil
local originalCameraCFrame = nil
local spinConnection = nil

local cameraDistance = 150
local cameraHeight = 100
local spinSpeed = 0.15 -- Radians per second
local currentAngle = 0

local function getMapCenter()
	-- Find the active map container
	local mapsFolder = workspace:FindFirstChild("Maps")
	if not mapsFolder then return Vector3.new(0, 50, 0) end

	local map = mapsFolder:FindFirstChildWhichIsA("Model") or mapsFolder:FindFirstChildWhichIsA("Folder")
	if not map then return Vector3.new(0, 50, 0) end

	-- Try to get the center of the map
	local minBound = Vector3.new(math.huge, math.huge, math.huge)
	local maxBound = Vector3.new(-math.huge, -math.huge, -math.huge)
	local foundParts = false

	for _, desc in ipairs(map:GetDescendants()) do
		if desc:IsA("BasePart") then
			foundParts = true
			local pos = desc.Position
			local size = desc.Size / 2
			minBound = Vector3.new(
				math.min(minBound.X, pos.X - size.X),
				math.min(minBound.Y, pos.Y - size.Y),
				math.min(minBound.Z, pos.Z - size.Z)
			)
			maxBound = Vector3.new(
				math.max(maxBound.X, pos.X + size.X),
				math.max(maxBound.Y, pos.Y + size.Y),
				math.max(maxBound.Z, pos.Z + size.Z)
			)
		end
	end

	if not foundParts then
		return Vector3.new(0, 50, 0)
	end

	local center = (minBound + maxBound) / 2
	local size = maxBound - minBound

	-- Adjust camera distance based on map size
	cameraDistance = math.max(100, math.max(size.X, size.Z) * 0.8)
	cameraHeight = math.max(50, size.Y + 50)

	return center
end

local function startCameraSpinning()
	if spinConnection then
		spinConnection:Disconnect()
	end

	-- Store original camera state
	originalCameraType = camera.CameraType
	originalCameraCFrame = camera.CFrame

	-- Set camera to scriptable
	camera.CameraType = Enum.CameraType.Scriptable

	local mapCenter = getMapCenter()
	currentAngle = 0

	spinConnection = RunService.RenderStepped:Connect(function(deltaTime)
		if not isLoading then return end

		currentAngle += spinSpeed * deltaTime
		if currentAngle >= math.pi * 2 then
			currentAngle -= math.pi * 2
		end

		-- Refresh map center periodically as map loads
		mapCenter = getMapCenter()

		-- Calculate camera position in orbit
		local x = mapCenter.X + math.cos(currentAngle) * cameraDistance
		local z = mapCenter.Z + math.sin(currentAngle) * cameraDistance
		local y = mapCenter.Y + cameraHeight

		local cameraPos = Vector3.new(x, y, z)

		-- Tilt camera down to look at map center
		local lookAt = mapCenter + Vector3.new(0, -20, 0)

		camera.CFrame = CFrame.lookAt(cameraPos, lookAt)
	end)
end

local function stopCameraSpinning()
	if spinConnection then
		spinConnection:Disconnect()
		spinConnection = nil
	end

	-- Smoothly transition back to player camera
	if originalCameraType then
		-- Tween back smoothly
		local targetCFrame = originalCameraCFrame or camera.CFrame
		local tweenInfo = TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

		local tween = TweenService:Create(camera, tweenInfo, {
			CFrame = targetCFrame
		})
		tween:Play()
		tween.Completed:Wait()

		camera.CameraType = originalCameraType
	end
end

-- ============================================================================
-- LOADING STATE
-- ============================================================================
local function startLoading(data)
	if isLoading then return end
	isLoading = true

	createLoadingUI()

	-- Update UI
	if mapNameLabel then
		mapNameLabel.Text = data.mapName or "Unknown Map"
	end
	if progressLabel then
		progressLabel.Text = "0/0"
	end
	if progressBarFill then
		progressBarFill.Size = UDim2.fromScale(0, 1)
	end

	-- Show UI with fade in
	loadingGui.Enabled = true

	local mainFrameTween = TweenService:Create(mainFrame, TweenInfo.new(0.3), {})
	mainFrameTween:Play()

	-- Start camera spinning
	task.delay(0.5, function()
		if isLoading then
			startCameraSpinning()
		end
	end)
end

local function updateProgress(data)
	if not isLoading then return end

	local loaded = data.loaded or 0
	local total = data.total or 1
	local partCount = data.partCount or total
	local percent = data.percent or 0

	if progressLabel then
		progressLabel.Text = string.format("%d/%d", loaded, total)
	end

	if progressBarFill then
		local progress = math.clamp(loaded / math.max(1, total), 0, 1)
		TweenService:Create(progressBarFill, TweenInfo.new(0.2), {
			Size = UDim2.fromScale(progress, 1)
		}):Play()
	end
end

local function endLoading()
	if not isLoading then return end

	-- Fill progress bar completely
	if progressBarFill then
		TweenService:Create(progressBarFill, TweenInfo.new(0.3), {
			Size = UDim2.fromScale(1, 1)
		}):Play()
	end

	task.wait(0.5)

	-- Stop camera spinning
	stopCameraSpinning()

	-- Fade out UI
	if loadingGui then
		local bg = loadingGui:FindFirstChild("Background")
		if bg then
			TweenService:Create(bg, TweenInfo.new(0.5), {
				BackgroundTransparency = 1
			}):Play()
		end

		task.wait(0.5)
		loadingGui.Enabled = false
	end

	isLoading = false
end

-- ============================================================================
-- EVENT HANDLER
-- ============================================================================
MapLoadingEvent.OnClientEvent:Connect(function(data)
	if not data or typeof(data) ~= "table" then return end

	local action = data.action

	if action == "StartLoading" then
		startLoading(data)
	elseif action == "Progress" then
		updateProgress(data)
	elseif action == "EndLoading" then
		endLoading()
	end
end)

-- ============================================================================
-- CLEANUP
-- ============================================================================
player.CharacterAdded:Connect(function()
	-- Reset camera if character respawns during loading
	if isLoading then
		stopCameraSpinning()
	end
end)

print("[MapLoadingCinematic] Initialized")
