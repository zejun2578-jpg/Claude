--!nocheck
-- StarterPlayerScripts/MapLoadingCinematic.client.lua
-- ============================================================================
-- MAP LOADING CINEMATIC
-- Shows the map being built with parts appearing progressively
-- Camera spins around the map while loading
-- Like Natural Disaster Survival style loading
-- ============================================================================

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

-- Wait for remotes
local Remotes = ReplicatedStorage:WaitForChild("Remotes", 30)
if not Remotes then return end

local MapLoadingEvent = Remotes:WaitForChild("MapLoadingEvent", 10)
if not MapLoadingEvent then return end

-- ============================================================================
-- STATE
-- ============================================================================
local isLoading = false
local loadingGui = nil
local spinConnection = nil
local originalCameraType = nil
local currentAngle = 0
local totalParts = 0
local loadedParts = 0

-- ============================================================================
-- CAMERA SETTINGS
-- ============================================================================
local CAMERA_DISTANCE = 200
local CAMERA_HEIGHT = 150
local SPIN_SPEED = 0.3 -- radians per second
local CAMERA_TILT = -25 -- degrees looking down

-- ============================================================================
-- CREATE LOADING UI
-- ============================================================================
local function createLoadingUI()
	if loadingGui then
		loadingGui:Destroy()
	end

	loadingGui = Instance.new("ScreenGui")
	loadingGui.Name = "MapLoadingUI"
	loadingGui.IgnoreGuiInset = true
	loadingGui.ResetOnSpawn = false
	loadingGui.DisplayOrder = 10000
	loadingGui.Parent = player:WaitForChild("PlayerGui")

	-- Semi-transparent dark overlay at edges
	local overlay = Instance.new("Frame")
	overlay.Name = "Overlay"
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.BackgroundTransparency = 1
	overlay.Parent = loadingGui

	-- Top bar
	local topBar = Instance.new("Frame")
	topBar.Name = "TopBar"
	topBar.Size = UDim2.new(1, 0, 0, 120)
	topBar.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	topBar.BackgroundTransparency = 0.3
	topBar.BorderSizePixel = 0
	topBar.Parent = overlay

	local topGradient = Instance.new("UIGradient")
	topGradient.Rotation = 90
	topGradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.7, 0),
		NumberSequenceKeypoint.new(1, 1)
	})
	topGradient.Parent = topBar

	-- Bottom bar
	local bottomBar = Instance.new("Frame")
	bottomBar.Name = "BottomBar"
	bottomBar.AnchorPoint = Vector2.new(0, 1)
	bottomBar.Position = UDim2.fromScale(0, 1)
	bottomBar.Size = UDim2.new(1, 0, 0, 200)
	bottomBar.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	bottomBar.BackgroundTransparency = 0.3
	bottomBar.BorderSizePixel = 0
	bottomBar.Parent = overlay

	local bottomGradient = Instance.new("UIGradient")
	bottomGradient.Rotation = -90
	bottomGradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.7, 0),
		NumberSequenceKeypoint.new(1, 1)
	})
	bottomGradient.Parent = bottomBar

	-- "Loading Map" title
	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.AnchorPoint = Vector2.new(0.5, 0)
	title.Position = UDim2.new(0.5, 0, 0, 30)
	title.Size = UDim2.new(0.8, 0, 0, 60)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.GothamBold
	title.TextColor3 = Color3.fromRGB(180, 50, 50)
	title.TextScaled = true
	title.Text = "Loading Map"
	title.TextStrokeTransparency = 0.5
	title.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
	title.Parent = overlay

	-- Progress counter (601/793 style)
	local progressLabel = Instance.new("TextLabel")
	progressLabel.Name = "ProgressLabel"
	progressLabel.AnchorPoint = Vector2.new(0.5, 1)
	progressLabel.Position = UDim2.new(0.5, 0, 1, -40)
	progressLabel.Size = UDim2.new(0.6, 0, 0, 80)
	progressLabel.BackgroundTransparency = 1
	progressLabel.Font = Enum.Font.GothamBold
	progressLabel.TextColor3 = Color3.fromRGB(180, 50, 50)
	progressLabel.TextScaled = true
	progressLabel.Text = "0/0"
	progressLabel.TextStrokeTransparency = 0.5
	progressLabel.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
	progressLabel.Parent = overlay

	-- Scanlines effect
	local scanlines = Instance.new("Frame")
	scanlines.Name = "Scanlines"
	scanlines.Size = UDim2.fromScale(1, 1)
	scanlines.BackgroundTransparency = 1
	scanlines.Parent = overlay

	for i = 0, 100 do
		local line = Instance.new("Frame")
		line.Size = UDim2.new(1, 0, 0, 1)
		line.Position = UDim2.new(0, 0, i / 100, 0)
		line.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
		line.BackgroundTransparency = 0.9
		line.BorderSizePixel = 0
		line.Parent = scanlines
	end

	return loadingGui
end

-- ============================================================================
-- GET MAP CENTER
-- ============================================================================
local function getMapCenter()
	local mapsFolder = workspace:FindFirstChild("Maps")
	if not mapsFolder then return Vector3.new(0, 50, 0), 100 end

	local minBound = Vector3.new(math.huge, math.huge, math.huge)
	local maxBound = Vector3.new(-math.huge, -math.huge, -math.huge)
	local foundParts = false

	for _, desc in ipairs(mapsFolder:GetDescendants()) do
		if desc:IsA("BasePart") and desc.Transparency < 1 then
			foundParts = true
			local pos = desc.Position
			minBound = Vector3.new(
				math.min(minBound.X, pos.X),
				math.min(minBound.Y, pos.Y),
				math.min(minBound.Z, pos.Z)
			)
			maxBound = Vector3.new(
				math.max(maxBound.X, pos.X),
				math.max(maxBound.Y, pos.Y),
				math.max(maxBound.Z, pos.Z)
			)
		end
	end

	if not foundParts then
		return Vector3.new(0, 50, 0), 100
	end

	local center = (minBound + maxBound) / 2
	local size = (maxBound - minBound).Magnitude

	return center, math.max(100, size * 0.6)
end

-- ============================================================================
-- START CAMERA SPIN
-- ============================================================================
local function startCameraSpin()
	if spinConnection then
		spinConnection:Disconnect()
	end

	originalCameraType = camera.CameraType
	camera.CameraType = Enum.CameraType.Scriptable
	currentAngle = 0

	spinConnection = RunService.RenderStepped:Connect(function(dt)
		if not isLoading then return end

		currentAngle = currentAngle + SPIN_SPEED * dt
		if currentAngle > math.pi * 2 then
			currentAngle = currentAngle - math.pi * 2
		end

		local center, dist = getMapCenter()
		local actualDist = math.max(CAMERA_DISTANCE, dist)
		local actualHeight = math.max(CAMERA_HEIGHT, dist * 0.5)

		local x = center.X + math.cos(currentAngle) * actualDist
		local z = center.Z + math.sin(currentAngle) * actualDist
		local y = center.Y + actualHeight

		local cameraPos = Vector3.new(x, y, z)
		local lookAt = center

		camera.CFrame = CFrame.lookAt(cameraPos, lookAt) * CFrame.Angles(math.rad(CAMERA_TILT), 0, 0)
	end)
end

-- ============================================================================
-- STOP CAMERA SPIN
-- ============================================================================
local function stopCameraSpin()
	if spinConnection then
		spinConnection:Disconnect()
		spinConnection = nil
	end

	if originalCameraType then
		camera.CameraType = originalCameraType
		originalCameraType = nil
	end
end

-- ============================================================================
-- UPDATE PROGRESS
-- ============================================================================
local function updateProgress(loaded, total)
	loadedParts = loaded
	totalParts = total

	if loadingGui then
		local label = loadingGui:FindFirstChild("Overlay")
		if label then
			local progressLabel = label:FindFirstChild("ProgressLabel")
			if progressLabel then
				progressLabel.Text = tostring(loaded) .. "/" .. tostring(total)
			end
		end
	end
end

-- ============================================================================
-- START LOADING
-- ============================================================================
local function startLoading(data)
	if isLoading then return end
	isLoading = true

	totalParts = data.totalParts or 0
	loadedParts = 0

	createLoadingUI()
	updateProgress(0, totalParts)

	-- Delay camera spin slightly so map starts appearing
	task.delay(0.2, function()
		if isLoading then
			startCameraSpin()
		end
	end)
end

-- ============================================================================
-- END LOADING
-- ============================================================================
local function endLoading()
	if not isLoading then return end
	isLoading = false

	stopCameraSpin()

	if loadingGui then
		-- Fade out
		local overlay = loadingGui:FindFirstChild("Overlay")
		if overlay then
			for _, child in ipairs(overlay:GetChildren()) do
				if child:IsA("GuiObject") then
					TweenService:Create(child, TweenInfo.new(0.5), {
						BackgroundTransparency = 1
					}):Play()
				end
				if child:IsA("TextLabel") then
					TweenService:Create(child, TweenInfo.new(0.5), {
						TextTransparency = 1,
						TextStrokeTransparency = 1
					}):Play()
				end
			end
		end

		task.delay(0.6, function()
			if loadingGui then
				loadingGui:Destroy()
				loadingGui = nil
			end
		end)
	end
end

-- ============================================================================
-- EVENT HANDLER
-- ============================================================================
MapLoadingEvent.OnClientEvent:Connect(function(data)
	if typeof(data) ~= "table" then return end

	local action = data.action

	if action == "StartLoading" then
		startLoading(data)

	elseif action == "Progress" then
		if isLoading then
			updateProgress(data.loaded or 0, data.total or 0)
		end

	elseif action == "EndLoading" then
		endLoading()
	end
end)

-- ============================================================================
-- CLEANUP ON CHARACTER RESPAWN
-- ============================================================================
player.CharacterAdded:Connect(function()
	if isLoading then
		endLoading()
	end
end)

print("[MapLoadingCinematic] Initialized")
