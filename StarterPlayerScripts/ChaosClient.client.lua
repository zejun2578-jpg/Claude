--!nocheck
-- StarterPlayerScripts/ChaosClient.client.lua
-- ============================================================================
-- ULTIMATE CHAOS SYSTEM v2.0 (Client)
-- Handles all visual effects, UI, and client-side chaos mechanics
-- ============================================================================

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local Debris = game:GetService("Debris")
local SoundService = game:GetService("SoundService")
local UserInputService = game:GetService("UserInputService")
local StarterGui = game:GetService("StarterGui")

local Player = Players.LocalPlayer
local PlayerGui = Player:WaitForChild("PlayerGui")

-- ---------------------------------------------------------------------------
-- Wait for Remotes
-- ---------------------------------------------------------------------------
local Remotes = ReplicatedStorage:WaitForChild("Remotes", 30)
if not Remotes then
	warn("[ChaosClient] Remotes folder not found!")
	return
end

local ChaosEvent = Remotes:WaitForChild("ChaosEvent", 10)
if not ChaosEvent then
	warn("[ChaosClient] ChaosEvent not found!")
	return
end

-- ---------------------------------------------------------------------------
-- Chaos Assets
-- ---------------------------------------------------------------------------
local ChaosFolder = ReplicatedStorage:FindFirstChild("Chaos")
local ChaosVFX = ChaosFolder and ChaosFolder:FindFirstChild("VFX")

-- ---------------------------------------------------------------------------
-- UI Setup
-- ---------------------------------------------------------------------------
local ChaosUI = Instance.new("ScreenGui")
ChaosUI.Name = "ChaosUI"
ChaosUI.ResetOnSpawn = false
ChaosUI.IgnoreGuiInset = true
ChaosUI.DisplayOrder = 100
ChaosUI.Parent = PlayerGui

-- Announcement frame
local AnnouncementFrame = Instance.new("Frame")
AnnouncementFrame.Name = "AnnouncementFrame"
AnnouncementFrame.Size = UDim2.new(1, 0, 0, 120)
AnnouncementFrame.Position = UDim2.new(0, 0, 0.15, 0)
AnnouncementFrame.BackgroundTransparency = 1
AnnouncementFrame.Parent = ChaosUI

local TitleLabel = Instance.new("TextLabel")
TitleLabel.Name = "Title"
TitleLabel.Size = UDim2.new(1, 0, 0.6, 0)
TitleLabel.Position = UDim2.new(0, 0, 0, 0)
TitleLabel.BackgroundTransparency = 1
TitleLabel.Font = Enum.Font.GothamBlack
TitleLabel.TextSize = 48
TitleLabel.TextColor3 = Color3.fromRGB(255, 100, 100)
TitleLabel.TextStrokeTransparency = 0.5
TitleLabel.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
TitleLabel.Text = ""
TitleLabel.Parent = AnnouncementFrame

local SubtitleLabel = Instance.new("TextLabel")
SubtitleLabel.Name = "Subtitle"
SubtitleLabel.Size = UDim2.new(1, 0, 0.4, 0)
SubtitleLabel.Position = UDim2.new(0, 0, 0.6, 0)
SubtitleLabel.BackgroundTransparency = 1
SubtitleLabel.Font = Enum.Font.GothamMedium
SubtitleLabel.TextSize = 24
SubtitleLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
SubtitleLabel.TextStrokeTransparency = 0.7
SubtitleLabel.Text = ""
SubtitleLabel.Parent = AnnouncementFrame

-- Countdown frame
local CountdownFrame = Instance.new("Frame")
CountdownFrame.Name = "CountdownFrame"
CountdownFrame.Size = UDim2.new(0, 400, 0, 50)
CountdownFrame.Position = UDim2.new(0.5, -200, 0, 10)
CountdownFrame.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
CountdownFrame.BackgroundTransparency = 0.5
CountdownFrame.BorderSizePixel = 0
CountdownFrame.Visible = false
CountdownFrame.Parent = ChaosUI

local CountdownCorner = Instance.new("UICorner")
CountdownCorner.CornerRadius = UDim.new(0, 8)
CountdownCorner.Parent = CountdownFrame

local CountdownLabel = Instance.new("TextLabel")
CountdownLabel.Name = "Text"
CountdownLabel.Size = UDim2.new(1, 0, 1, 0)
CountdownLabel.BackgroundTransparency = 1
CountdownLabel.Font = Enum.Font.GothamBold
CountdownLabel.TextSize = 22
CountdownLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
CountdownLabel.Text = ""
CountdownLabel.Parent = CountdownFrame

-- Zone indicator
local ZoneIndicator = Instance.new("Frame")
ZoneIndicator.Name = "ZoneIndicator"
ZoneIndicator.Size = UDim2.new(0, 200, 0, 30)
ZoneIndicator.Position = UDim2.new(0.5, -100, 1, -80)
ZoneIndicator.BackgroundColor3 = Color3.fromRGB(255, 100, 50)
ZoneIndicator.BackgroundTransparency = 0.3
ZoneIndicator.BorderSizePixel = 0
ZoneIndicator.Visible = false
ZoneIndicator.Parent = ChaosUI

Instance.new("UICorner", ZoneIndicator).CornerRadius = UDim.new(0, 6)

local ZoneLabel = Instance.new("TextLabel")
ZoneLabel.Size = UDim2.new(1, 0, 1, 0)
ZoneLabel.BackgroundTransparency = 1
ZoneLabel.Font = Enum.Font.GothamBold
ZoneLabel.TextSize = 16
ZoneLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
ZoneLabel.Text = "OUTSIDE SAFE ZONE"
ZoneLabel.Parent = ZoneIndicator

-- Hot Potato indicator
local HotPotatoFrame = Instance.new("Frame")
HotPotatoFrame.Name = "HotPotatoIndicator"
HotPotatoFrame.Size = UDim2.new(0, 250, 0, 40)
HotPotatoFrame.Position = UDim2.new(0.5, -125, 0.8, 0)
HotPotatoFrame.BackgroundColor3 = Color3.fromRGB(255, 100, 0)
HotPotatoFrame.BackgroundTransparency = 0.3
HotPotatoFrame.Visible = false
HotPotatoFrame.Parent = ChaosUI

Instance.new("UICorner", HotPotatoFrame).CornerRadius = UDim.new(0, 8)

local HotPotatoLabel = Instance.new("TextLabel")
HotPotatoLabel.Size = UDim2.new(1, 0, 1, 0)
HotPotatoLabel.BackgroundTransparency = 1
HotPotatoLabel.Font = Enum.Font.GothamBold
HotPotatoLabel.TextSize = 18
HotPotatoLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
HotPotatoLabel.Text = "HOT POTATO HOLDER: ???"
HotPotatoLabel.Parent = HotPotatoFrame

-- ---------------------------------------------------------------------------
-- Effect Layers
-- ---------------------------------------------------------------------------
local EffectFrame = Instance.new("Frame")
EffectFrame.Name = "EffectFrame"
EffectFrame.Size = UDim2.new(1, 0, 1, 0)
EffectFrame.BackgroundTransparency = 1
EffectFrame.Parent = ChaosUI

-- Blackout overlay
local BlackoutOverlay = Instance.new("Frame")
BlackoutOverlay.Name = "Blackout"
BlackoutOverlay.Size = UDim2.new(1, 0, 1, 0)
BlackoutOverlay.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
BlackoutOverlay.BackgroundTransparency = 1
BlackoutOverlay.ZIndex = 50
BlackoutOverlay.Parent = EffectFrame

-- Damage vignette
local DamageVignette = Instance.new("ImageLabel")
DamageVignette.Name = "DamageVignette"
DamageVignette.Size = UDim2.new(1, 0, 1, 0)
DamageVignette.BackgroundTransparency = 1
DamageVignette.ImageColor3 = Color3.fromRGB(255, 0, 0)
DamageVignette.ImageTransparency = 1
DamageVignette.Image = "rbxassetid://2778860846" -- Radial gradient
DamageVignette.ScaleType = Enum.ScaleType.Stretch
DamageVignette.ZIndex = 40
DamageVignette.Parent = EffectFrame

-- Burn overlay
local BurnOverlay = Instance.new("Frame")
BurnOverlay.Name = "BurnOverlay"
BurnOverlay.Size = UDim2.new(1, 0, 1, 0)
BurnOverlay.BackgroundColor3 = Color3.fromRGB(255, 100, 0)
BurnOverlay.BackgroundTransparency = 1
BurnOverlay.ZIndex = 35
BurnOverlay.Parent = EffectFrame

-- ---------------------------------------------------------------------------
-- Camera & Lighting State
-- ---------------------------------------------------------------------------
local Camera = workspace.CurrentCamera
local originalAmbient = Lighting.Ambient
local originalBrightness = Lighting.Brightness
local originalFogEnd = Lighting.FogEnd
local originalFogColor = Lighting.FogColor

-- ---------------------------------------------------------------------------
-- Screen Shake System
-- ---------------------------------------------------------------------------
local shakeIntensity = 0
local shakeConnection = nil

local function startScreenShake(intensity, duration)
	shakeIntensity = intensity

	if shakeConnection then return end

	shakeConnection = RunService.RenderStepped:Connect(function()
		if shakeIntensity <= 0 then
			if shakeConnection then
				shakeConnection:Disconnect()
				shakeConnection = nil
			end
			return
		end

		local offset = Vector3.new(
			(math.random() - 0.5) * shakeIntensity,
			(math.random() - 0.5) * shakeIntensity,
			(math.random() - 0.5) * shakeIntensity
		)
		Camera.CFrame = Camera.CFrame * CFrame.new(offset)
	end)

	if duration then
		task.delay(duration, function()
			shakeIntensity = 0
		end)
	end
end

local function stopScreenShake()
	shakeIntensity = 0
end

-- ---------------------------------------------------------------------------
-- Reverse Controls System
-- ---------------------------------------------------------------------------
local reverseControlsActive = false
local originalMoveDirection = nil

-- ---------------------------------------------------------------------------
-- Zone Visualization
-- ---------------------------------------------------------------------------
local zoneCircle = nil
local zoneConnection = nil

local function createZoneCircle(center, radius)
	if zoneCircle then zoneCircle:Destroy() end

	zoneCircle = Instance.new("Part")
	zoneCircle.Name = "SafeZoneVisual"
	zoneCircle.Shape = Enum.PartType.Cylinder
	zoneCircle.Size = Vector3.new(2, radius * 2, radius * 2)
	zoneCircle.Material = Enum.Material.Neon
	zoneCircle.Color = Color3.fromRGB(255, 150, 50)
	zoneCircle.Anchored = true
	zoneCircle.CanCollide = false
	zoneCircle.Transparency = 0.7
	zoneCircle.CFrame = CFrame.new(center) * CFrame.Angles(0, 0, math.rad(90))
	zoneCircle.Parent = workspace
end

local function updateZoneCircle(center, radius)
	if zoneCircle then
		zoneCircle.Size = Vector3.new(2, radius * 2, radius * 2)
		zoneCircle.CFrame = CFrame.new(center) * CFrame.Angles(0, 0, math.rad(90))
	end
end

local function destroyZoneCircle()
	if zoneCircle then
		zoneCircle:Destroy()
		zoneCircle = nil
	end
	if zoneConnection then
		zoneConnection:Disconnect()
		zoneConnection = nil
	end
end

-- ---------------------------------------------------------------------------
-- Color Correction Effects
-- ---------------------------------------------------------------------------
local colorCorrection = nil

local function applyColorCorrection(brightness, contrast, saturation, tintColor)
	if not colorCorrection then
		colorCorrection = Instance.new("ColorCorrectionEffect")
		colorCorrection.Name = "ChaosColorCorrection"
		colorCorrection.Parent = Lighting
	end
	colorCorrection.Brightness = brightness or 0
	colorCorrection.Contrast = contrast or 0
	colorCorrection.Saturation = saturation or 0
	colorCorrection.TintColor = tintColor or Color3.fromRGB(255, 255, 255)
	colorCorrection.Enabled = true
end

local function removeColorCorrection()
	if colorCorrection then
		colorCorrection:Destroy()
		colorCorrection = nil
	end
end

-- ---------------------------------------------------------------------------
-- Blur Effect
-- ---------------------------------------------------------------------------
local blurEffect = nil

local function applyBlur(size)
	if not blurEffect then
		blurEffect = Instance.new("BlurEffect")
		blurEffect.Name = "ChaosBlur"
		blurEffect.Parent = Lighting
	end
	blurEffect.Size = size or 10
	blurEffect.Enabled = true
end

local function removeBlur()
	if blurEffect then
		blurEffect:Destroy()
		blurEffect = nil
	end
end

-- ---------------------------------------------------------------------------
-- Warning Markers
-- ---------------------------------------------------------------------------
local function createWarningMarker(position, duration, color)
	color = color or Color3.fromRGB(255, 100, 100)
	duration = duration or 1

	local marker = Instance.new("Part")
	marker.Name = "WarningMarker"
	marker.Shape = Enum.PartType.Cylinder
	marker.Size = Vector3.new(0.5, 10, 10)
	marker.Material = Enum.Material.Neon
	marker.Color = color
	marker.Anchored = true
	marker.CanCollide = false
	marker.Transparency = 0.5
	marker.CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90))
	marker.Parent = workspace

	-- Pulsing animation
	task.spawn(function()
		local startTime = os.clock()
		while os.clock() - startTime < duration and marker.Parent do
			local t = (os.clock() - startTime) / duration
			local scale = 1 + math.sin(t * math.pi * 6) * 0.3
			marker.Size = Vector3.new(0.5, 10 * scale, 10 * scale)
			marker.Transparency = 0.3 + t * 0.5
			task.wait()
		end
		marker:Destroy()
	end)

	return marker
end

-- ---------------------------------------------------------------------------
-- Impact Effects
-- ---------------------------------------------------------------------------
local function createImpactEffect(position, color, size)
	color = color or Color3.fromRGB(255, 150, 50)
	size = size or 15

	-- Ring expansion effect
	local ring = Instance.new("Part")
	ring.Name = "ImpactRing"
	ring.Shape = Enum.PartType.Cylinder
	ring.Size = Vector3.new(1, 1, 1)
	ring.Material = Enum.Material.Neon
	ring.Color = color
	ring.Anchored = true
	ring.CanCollide = false
	ring.Transparency = 0.3
	ring.CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90))
	ring.Parent = workspace

	TweenService:Create(ring, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(1, size, size),
		Transparency = 1
	}):Play()

	Debris:AddItem(ring, 0.6)

	-- Flash
	local flash = Instance.new("PointLight")
	flash.Brightness = 5
	flash.Range = 40
	flash.Color = color
	flash.Parent = ring

	TweenService:Create(flash, TweenInfo.new(0.3), { Brightness = 0 }):Play()
end

-- ---------------------------------------------------------------------------
-- Damage Flash
-- ---------------------------------------------------------------------------
local function flashDamage(color, intensity)
	color = color or Color3.fromRGB(255, 0, 0)
	intensity = intensity or 0.5

	DamageVignette.ImageColor3 = color
	DamageVignette.ImageTransparency = 1 - intensity

	TweenService:Create(DamageVignette, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		ImageTransparency = 1
	}):Play()
end

-- ---------------------------------------------------------------------------
-- Announcement System
-- ---------------------------------------------------------------------------
local function showAnnouncement(title, subtitle, duration, color)
	duration = duration or 2.5
	color = color or Color3.fromRGB(255, 100, 100)

	TitleLabel.Text = title
	TitleLabel.TextColor3 = color
	SubtitleLabel.Text = subtitle or ""

	-- Animate in
	TitleLabel.TextTransparency = 1
	SubtitleLabel.TextTransparency = 1

	TweenService:Create(TitleLabel, TweenInfo.new(0.3), { TextTransparency = 0 }):Play()
	TweenService:Create(SubtitleLabel, TweenInfo.new(0.3), { TextTransparency = 0 }):Play()

	-- Scale pop effect
	local originalSize = TitleLabel.TextSize
	TitleLabel.TextSize = originalSize * 1.3
	TweenService:Create(TitleLabel, TweenInfo.new(0.2, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		TextSize = originalSize
	}):Play()

	task.delay(duration, function()
		TweenService:Create(TitleLabel, TweenInfo.new(0.3), { TextTransparency = 1 }):Play()
		TweenService:Create(SubtitleLabel, TweenInfo.new(0.3), { TextTransparency = 1 }):Play()
	end)
end

-- ---------------------------------------------------------------------------
-- Countdown System
-- ---------------------------------------------------------------------------
local function updateCountdown(text, seconds)
	if not text or text == "" or seconds <= 0 then
		CountdownFrame.Visible = false
		return
	end

	CountdownFrame.Visible = true
	CountdownLabel.Text = text .. " " .. tostring(seconds) .. "s"
end

-- ---------------------------------------------------------------------------
-- Cleanup All Effects
-- ---------------------------------------------------------------------------
local function cleanupAllEffects()
	-- Reset lighting
	Lighting.Ambient = originalAmbient
	Lighting.Brightness = originalBrightness
	Lighting.FogEnd = originalFogEnd
	Lighting.FogColor = originalFogColor

	-- Remove effects
	removeColorCorrection()
	removeBlur()
	stopScreenShake()
	destroyZoneCircle()

	-- Reset overlays
	BlackoutOverlay.BackgroundTransparency = 1
	DamageVignette.ImageTransparency = 1
	BurnOverlay.BackgroundTransparency = 1

	-- Hide UI
	CountdownFrame.Visible = false
	ZoneIndicator.Visible = false
	HotPotatoFrame.Visible = false

	-- Reset controls
	reverseControlsActive = false
end

-- ===========================================================================
-- EVENT HANDLERS
-- ===========================================================================

local EventHandlers = {}

-- Announcements
EventHandlers.Announce = function(data)
	showAnnouncement(data.title, data.subtitle, data.duration, data.color)
end

-- Countdown
EventHandlers.Countdown = function(data)
	updateCountdown(data.text, data.seconds)
end

-- Cleanup
EventHandlers.Cleanup = function()
	cleanupAllEffects()
end

-- ---------------------------------------------------------------------------
-- METEOR EVENTS
-- ---------------------------------------------------------------------------
EventHandlers.MeteorShowerStart = function(data)
	applyColorCorrection(0.1, 0.1, 0, Color3.fromRGB(255, 220, 200))
end

EventHandlers.MeteorWarning = function(data)
	createWarningMarker(data.position, data.eta or 1, Color3.fromRGB(255, 100, 50))
end

EventHandlers.MeteorImpact = function(data)
	createImpactEffect(data.position, Color3.fromRGB(255, 150, 50), 20)
	startScreenShake(0.8, 0.3)
end

EventHandlers.MeteorShowerEnd = function()
	removeColorCorrection()
end

-- ---------------------------------------------------------------------------
-- LIGHTNING EVENTS
-- ---------------------------------------------------------------------------
EventHandlers.LightningStart = function(data)
	-- Darken sky
	Lighting.Ambient = Color3.fromRGB(80, 80, 100)
end

EventHandlers.LightningWarning = function(data)
	createWarningMarker(data.position, data.duration or 0.8, Color3.fromRGB(200, 220, 255))
end

EventHandlers.LightningStrike = function(data)
	-- Flash screen
	BlackoutOverlay.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	BlackoutOverlay.BackgroundTransparency = 0.3
	TweenService:Create(BlackoutOverlay, TweenInfo.new(0.2), { BackgroundTransparency = 1 }):Play()

	createImpactEffect(data.position, Color3.fromRGB(200, 220, 255), 15)
	startScreenShake(0.5, 0.15)
end

EventHandlers.LightningEnd = function()
	Lighting.Ambient = originalAmbient
end

-- ---------------------------------------------------------------------------
-- EARTHQUAKE EVENTS
-- ---------------------------------------------------------------------------
EventHandlers.EarthquakeStart = function(data)
	startScreenShake(data.intensity or 1.2, data.duration)
	applyColorCorrection(0, 0.1, -0.1, Color3.fromRGB(200, 180, 150))
end

EventHandlers.EarthquakeEnd = function()
	stopScreenShake()
	removeColorCorrection()
end

-- ---------------------------------------------------------------------------
-- FOG EVENTS
-- ---------------------------------------------------------------------------
EventHandlers.FogStart = function(data)
	local density = data.density or 0.15
	local color = data.color or Color3.fromRGB(200, 200, 200)

	TweenService:Create(Lighting, TweenInfo.new(2), {
		FogEnd = 100 / density,
		FogColor = color
	}):Play()
end

EventHandlers.FogEnd = function()
	TweenService:Create(Lighting, TweenInfo.new(2), {
		FogEnd = originalFogEnd,
		FogColor = originalFogColor
	}):Play()
end

-- ---------------------------------------------------------------------------
-- GRAVITY EVENTS
-- ---------------------------------------------------------------------------
EventHandlers.LowGravityStart = function(data)
	applyColorCorrection(0.05, 0, 0.1, Color3.fromRGB(200, 220, 255))
end

EventHandlers.LowGravityEnd = function()
	removeColorCorrection()
end

EventHandlers.HeavyGravityStart = function(data)
	applyColorCorrection(-0.1, 0.1, -0.1, Color3.fromRGB(150, 100, 100))
	applyBlur(4)
end

EventHandlers.HeavyGravityEnd = function()
	removeColorCorrection()
	removeBlur()
end

EventHandlers.GravityFlipStart = function(data)
	applyColorCorrection(0, 0.2, 0, Color3.fromRGB(200, 150, 255))
end

EventHandlers.GravityFlipEnd = function()
	removeColorCorrection()
end

-- ---------------------------------------------------------------------------
-- ACID RAIN EVENTS
-- ---------------------------------------------------------------------------
EventHandlers.AcidRainStart = function(data)
	applyColorCorrection(0, 0.1, 0.2, Color3.fromRGB(150, 255, 150))
	Lighting.FogColor = Color3.fromRGB(150, 200, 150)
	Lighting.FogEnd = 500
end

EventHandlers.AcidBurn = function()
	flashDamage(Color3.fromRGB(100, 255, 100), 0.4)
end

EventHandlers.AcidRainEnd = function()
	removeColorCorrection()
	Lighting.FogColor = originalFogColor
	Lighting.FogEnd = originalFogEnd
end

-- ---------------------------------------------------------------------------
-- SAFE ZONE EVENTS
-- ---------------------------------------------------------------------------
EventHandlers.ZoneStart = function(data)
	createZoneCircle(data.center, data.startRadius)

	local startRadius = data.startRadius
	local endRadius = data.endRadius
	local duration = data.duration
	local center = data.center
	local startTime = os.clock()

	zoneConnection = RunService.Heartbeat:Connect(function()
		local t = math.clamp((os.clock() - startTime) / duration, 0, 1)
		local currentRadius = startRadius + (endRadius - startRadius) * t
		updateZoneCircle(center, currentRadius)

		-- Check if player is outside
		local char = Player.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		if hrp then
			local dist = (Vector3.new(hrp.Position.X, 0, hrp.Position.Z) - Vector3.new(center.X, 0, center.Z)).Magnitude
			ZoneIndicator.Visible = dist > currentRadius
		end
	end)
end

EventHandlers.ZoneDamage = function()
	flashDamage(Color3.fromRGB(255, 150, 50), 0.3)
end

EventHandlers.ZoneEnd = function()
	destroyZoneCircle()
	ZoneIndicator.Visible = false
end

-- ---------------------------------------------------------------------------
-- VOLCANIC ERUPTION EVENTS
-- ---------------------------------------------------------------------------
EventHandlers.VolcanoStart = function(data)
	applyColorCorrection(0.1, 0.15, 0, Color3.fromRGB(255, 180, 150))
	Lighting.Ambient = Color3.fromRGB(150, 80, 50)
end

EventHandlers.LavaImpact = function(data)
	createImpactEffect(data.position, Color3.fromRGB(255, 100, 0), 18)
	startScreenShake(0.6, 0.25)
end

EventHandlers.VolcanoEnd = function()
	removeColorCorrection()
	Lighting.Ambient = originalAmbient
end

-- ---------------------------------------------------------------------------
-- WIND EVENTS
-- ---------------------------------------------------------------------------
EventHandlers.WindStart = function(data)
	-- Could add wind audio/particles here
end

EventHandlers.WindGust = function(data)
	-- Screen tilt effect
	startScreenShake(0.3, 0.5)
end

EventHandlers.WindEnd = function()
end

-- ---------------------------------------------------------------------------
-- ICE/SLIPPERY EVENTS
-- ---------------------------------------------------------------------------
EventHandlers.IceStart = function(data)
	applyColorCorrection(0.1, 0, 0.1, Color3.fromRGB(200, 230, 255))
end

EventHandlers.IceEnd = function()
	removeColorCorrection()
end

-- ---------------------------------------------------------------------------
-- TORNADO EVENTS
-- ---------------------------------------------------------------------------
EventHandlers.TornadoStart = function(data)
	applyColorCorrection(-0.1, 0.1, -0.2, Color3.fromRGB(150, 150, 150))
	Lighting.Ambient = Color3.fromRGB(100, 100, 100)
end

EventHandlers.TornadoMove = function(data)
	-- Could add directional wind particles here
end

EventHandlers.TornadoEnd = function()
	removeColorCorrection()
	Lighting.Ambient = originalAmbient
end

-- ---------------------------------------------------------------------------
-- BLACKOUT EVENTS
-- ---------------------------------------------------------------------------
EventHandlers.BlackoutStart = function(data)
	TweenService:Create(BlackoutOverlay, TweenInfo.new(1), {
		BackgroundTransparency = 0.05
	}):Play()

	-- Very dim lighting
	TweenService:Create(Lighting, TweenInfo.new(1), {
		Ambient = Color3.fromRGB(5, 5, 10),
		Brightness = 0.1
	}):Play()
end

EventHandlers.BlackoutEnd = function()
	TweenService:Create(BlackoutOverlay, TweenInfo.new(1), {
		BackgroundTransparency = 1
	}):Play()

	TweenService:Create(Lighting, TweenInfo.new(1), {
		Ambient = originalAmbient,
		Brightness = originalBrightness
	}):Play()
end

-- ---------------------------------------------------------------------------
-- TIME WARP / SLOW MO EVENTS
-- ---------------------------------------------------------------------------
EventHandlers.SlowMoStart = function(data)
	applyColorCorrection(0, 0.2, -0.3, Color3.fromRGB(200, 200, 255))
	applyBlur(6)
end

EventHandlers.SlowMoEnd = function()
	removeColorCorrection()
	removeBlur()
end

-- ---------------------------------------------------------------------------
-- SPEED SURGE EVENTS
-- ---------------------------------------------------------------------------
EventHandlers.SpeedStart = function()
	applyColorCorrection(0.1, 0.1, 0.2, Color3.fromRGB(255, 255, 200))
end

EventHandlers.SpeedEnd = function()
	removeColorCorrection()
end

-- ---------------------------------------------------------------------------
-- SIZE CHANGE EVENTS
-- ---------------------------------------------------------------------------
EventHandlers.GiantStart = function()
	applyColorCorrection(0.05, 0.1, 0, Color3.fromRGB(255, 220, 200))
end

EventHandlers.GiantEnd = function()
	removeColorCorrection()
end

EventHandlers.TinyStart = function()
	applyColorCorrection(-0.05, 0.1, 0.1, Color3.fromRGB(220, 200, 255))
end

EventHandlers.TinyEnd = function()
	removeColorCorrection()
end

-- ---------------------------------------------------------------------------
-- TELEPORT EVENTS
-- ---------------------------------------------------------------------------
EventHandlers.TeleportOut = function()
	-- Flash and blur
	BlackoutOverlay.BackgroundColor3 = Color3.fromRGB(150, 100, 255)
	BlackoutOverlay.BackgroundTransparency = 0.3
	applyBlur(20)
end

EventHandlers.TeleportIn = function()
	TweenService:Create(BlackoutOverlay, TweenInfo.new(0.3), { BackgroundTransparency = 1 }):Play()
	task.delay(0.1, removeBlur)
end

-- ---------------------------------------------------------------------------
-- HOT POTATO EVENTS
-- ---------------------------------------------------------------------------
EventHandlers.HotPotatoHolder = function(data)
	HotPotatoFrame.Visible = true
	HotPotatoLabel.Text = "HOT POTATO: " .. (data.player or "???")

	if data.player == Player.Name then
		HotPotatoFrame.BackgroundColor3 = Color3.fromRGB(255, 50, 0)
		flashDamage(Color3.fromRGB(255, 150, 50), 0.5)
	else
		HotPotatoFrame.BackgroundColor3 = Color3.fromRGB(255, 150, 50)
	end
end

EventHandlers.HotPotatoExplode = function(data)
	HotPotatoFrame.Visible = false
	createImpactEffect(data.position, Color3.fromRGB(255, 100, 0), 25)
	startScreenShake(1.2, 0.5)
end

-- ---------------------------------------------------------------------------
-- MAGNETIC PULL EVENTS
-- ---------------------------------------------------------------------------
EventHandlers.MagnetStart = function(data)
	applyColorCorrection(0, 0.1, 0, Color3.fromRGB(150, 150, 255))
end

EventHandlers.MagnetEnd = function()
	removeColorCorrection()
end

-- ---------------------------------------------------------------------------
-- BOUNCY WORLD EVENTS
-- ---------------------------------------------------------------------------
EventHandlers.BouncyStart = function()
	applyColorCorrection(0.1, 0.1, 0.2, Color3.fromRGB(255, 200, 255))
end

EventHandlers.BouncyEnd = function()
	removeColorCorrection()
end

-- ---------------------------------------------------------------------------
-- INVISIBLE EVENTS
-- ---------------------------------------------------------------------------
EventHandlers.InvisibleStart = function()
	applyColorCorrection(0, 0, -0.5, Color3.fromRGB(200, 200, 255))
end

EventHandlers.InvisibleEnd = function()
	removeColorCorrection()
end

-- ---------------------------------------------------------------------------
-- FLOOR IS LAVA EVENTS
-- ---------------------------------------------------------------------------
EventHandlers.LavaFloorStart = function(data)
	applyColorCorrection(0.1, 0.15, 0, Color3.fromRGB(255, 150, 100))
end

EventHandlers.LavaBurn = function()
	flashDamage(Color3.fromRGB(255, 100, 0), 0.5)
	BurnOverlay.BackgroundTransparency = 0.7
	TweenService:Create(BurnOverlay, TweenInfo.new(0.3), { BackgroundTransparency = 1 }):Play()
end

EventHandlers.LavaFloorEnd = function()
	removeColorCorrection()
end

-- ---------------------------------------------------------------------------
-- FREEZE EVENTS
-- ---------------------------------------------------------------------------
EventHandlers.Frozen = function()
	applyColorCorrection(0.1, 0, 0.1, Color3.fromRGB(150, 200, 255))
	applyBlur(8)
end

-- ---------------------------------------------------------------------------
-- GRAVITY WELLS EVENTS
-- ---------------------------------------------------------------------------
EventHandlers.GravityWellsStart = function(data)
	applyColorCorrection(-0.05, 0.1, 0, Color3.fromRGB(150, 100, 200))
end

EventHandlers.GravityWellsEnd = function()
	removeColorCorrection()
end

-- ---------------------------------------------------------------------------
-- REVERSE CONTROLS EVENTS
-- ---------------------------------------------------------------------------
EventHandlers.ReverseControlsStart = function(data)
	reverseControlsActive = true
	applyColorCorrection(0, 0.2, -0.2, Color3.fromRGB(255, 150, 150))

	-- Show warning
	showAnnouncement("CONTROLS REVERSED", "Movement is inverted!", 2, Color3.fromRGB(255, 100, 100))
end

EventHandlers.ReverseControlsEnd = function()
	reverseControlsActive = false
	removeColorCorrection()
end

-- ---------------------------------------------------------------------------
-- SCREEN DISTORTION EVENTS
-- ---------------------------------------------------------------------------
EventHandlers.DistortionStart = function(data)
	applyColorCorrection(0, 0.3, -0.3, Color3.fromRGB(200, 150, 255))
	applyBlur(8)

	-- Chromatic aberration simulation with color shifts
	task.spawn(function()
		local intensity = data.intensity or 1
		local duration = data.duration or 10
		local startTime = os.clock()

		while os.clock() - startTime < duration do
			if colorCorrection then
				local t = os.clock() * 3
				colorCorrection.TintColor = Color3.fromRGB(
					200 + math.sin(t) * 55,
					150 + math.sin(t * 1.3) * 55,
					255 + math.sin(t * 0.7) * 0
				)
			end
			task.wait(0.05)
		end
	end)
end

EventHandlers.DistortionEnd = function()
	removeColorCorrection()
	removeBlur()
end

-- ---------------------------------------------------------------------------
-- ZOMBIE/GOLEM EVENTS
-- ---------------------------------------------------------------------------
EventHandlers.ZombieHordeStart = function()
	applyColorCorrection(-0.1, 0.1, -0.2, Color3.fromRGB(150, 180, 150))
	Lighting.Ambient = Color3.fromRGB(80, 100, 80)
end

EventHandlers.ZombieHordeEnd = function()
	removeColorCorrection()
	Lighting.Ambient = originalAmbient
end

EventHandlers.GolemSpawn = function(data)
	createImpactEffect(data.position, Color3.fromRGB(139, 90, 43), 30)
	startScreenShake(1.5, 1)
end

EventHandlers.GolemStomp = function(data)
	createImpactEffect(data.position, Color3.fromRGB(139, 90, 43), 25)
	startScreenShake(1.2, 0.5)
end

EventHandlers.GolemDeath = function(data)
	createImpactEffect(data.position, Color3.fromRGB(255, 200, 100), 40)
	startScreenShake(2, 1)
end

-- ---------------------------------------------------------------------------
-- SINKHOLE EVENTS
-- ---------------------------------------------------------------------------
EventHandlers.SinkholeStart = function(data)
	applyColorCorrection(-0.1, 0.1, -0.1, Color3.fromRGB(150, 130, 100))
	startScreenShake(0.5, nil) -- Continuous shake
end

EventHandlers.SinkholeEnd = function()
	removeColorCorrection()
	stopScreenShake()
end

-- ---------------------------------------------------------------------------
-- STORM EVENTS
-- ---------------------------------------------------------------------------
EventHandlers.StormStart = function(data)
	applyColorCorrection(-0.15, 0.1, -0.2, Color3.fromRGB(120, 130, 150))
	Lighting.Ambient = Color3.fromRGB(60, 70, 80)
	Lighting.FogEnd = 300
	Lighting.FogColor = Color3.fromRGB(100, 110, 120)
end

EventHandlers.StormEnd = function()
	removeColorCorrection()
	Lighting.Ambient = originalAmbient
	Lighting.FogEnd = originalFogEnd
	Lighting.FogColor = originalFogColor
end

-- ---------------------------------------------------------------------------
-- WEAPON FATIGUE EVENTS
-- ---------------------------------------------------------------------------
EventHandlers.WeaponFatigueStart = function(data)
	applyColorCorrection(-0.05, 0, -0.1, Color3.fromRGB(180, 160, 140))
end

EventHandlers.WeaponFatigueEnd = function()
	removeColorCorrection()
end

-- ===========================================================================
-- REVERSE CONTROLS IMPLEMENTATION
-- ===========================================================================

-- Hook into player movement for reverse controls
local function setupReverseControls()
	local character = Player.Character or Player.CharacterAdded:Wait()
	local humanoid = character:WaitForChild("Humanoid")

	-- We can't directly reverse controls, but we can provide visual feedback
	-- The actual movement reversal would need to be handled by modifying the
	-- ControlModule or using ContextActionService

	-- For now, we'll just apply visual effects to indicate reversed controls
	-- A full implementation would require modifying the default control scripts
end

Player.CharacterAdded:Connect(setupReverseControls)
if Player.Character then
	setupReverseControls()
end

-- ===========================================================================
-- MAIN EVENT LISTENER
-- ===========================================================================

ChaosEvent.OnClientEvent:Connect(function(data)
	if not data or not data.event then return end

	local handler = EventHandlers[data.event]
	if handler then
		handler(data)
	else
		warn("[ChaosClient] Unknown event:", data.event)
	end
end)

-- ===========================================================================
-- CLEANUP ON RESET
-- ===========================================================================

Player.CharacterAdded:Connect(function()
	-- Don't fully cleanup - some effects should persist across respawns
	-- Only cleanup player-specific stuff
	ZoneIndicator.Visible = false
end)

print("[ChaosClient v2.0] Loaded and ready!")
