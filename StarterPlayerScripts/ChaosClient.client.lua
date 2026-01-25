--!nocheck
-- StarterPlayerScripts/ChaosClient.client.lua
-- ============================================================================
-- ULTIMATE CHAOS SYSTEM v3.0 (Client)
-- Proper camera shake, lighting effects, and UI
-- Based on DevForum best practices
-- ============================================================================

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local Debris = game:GetService("Debris")

local Player = Players.LocalPlayer
local PlayerGui = Player:WaitForChild("PlayerGui")
local Camera = workspace.CurrentCamera

-- ═══════════════════════════════════════════════════════════════════════════
-- WAIT FOR REMOTES
-- ═══════════════════════════════════════════════════════════════════════════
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

-- ═══════════════════════════════════════════════════════════════════════════
-- SAVE ORIGINAL LIGHTING
-- ═══════════════════════════════════════════════════════════════════════════
local OriginalLighting = {
	Ambient = Lighting.Ambient,
	Brightness = Lighting.Brightness,
	FogEnd = Lighting.FogEnd,
	FogStart = Lighting.FogStart,
	FogColor = Lighting.FogColor,
}

-- ═══════════════════════════════════════════════════════════════════════════
-- UI CREATION
-- ═══════════════════════════════════════════════════════════════════════════
local ChaosUI = Instance.new("ScreenGui")
ChaosUI.Name = "ChaosUI"
ChaosUI.ResetOnSpawn = false
ChaosUI.IgnoreGuiInset = true
ChaosUI.DisplayOrder = 100
ChaosUI.Parent = PlayerGui

-- Announcement Frame
local AnnouncementFrame = Instance.new("Frame")
AnnouncementFrame.Name = "Announcement"
AnnouncementFrame.Size = UDim2.new(1, 0, 0, 140)
AnnouncementFrame.Position = UDim2.new(0, 0, 0.12, 0)
AnnouncementFrame.BackgroundTransparency = 1
AnnouncementFrame.Parent = ChaosUI

local TitleLabel = Instance.new("TextLabel")
TitleLabel.Name = "Title"
TitleLabel.Size = UDim2.new(1, 0, 0, 60)
TitleLabel.Position = UDim2.new(0, 0, 0, 0)
TitleLabel.BackgroundTransparency = 1
TitleLabel.Font = Enum.Font.GothamBlack
TitleLabel.TextSize = 52
TitleLabel.TextColor3 = Color3.new(1, 0.4, 0.4)
TitleLabel.TextStrokeColor3 = Color3.new(0, 0, 0)
TitleLabel.TextStrokeTransparency = 0.3
TitleLabel.TextTransparency = 1
TitleLabel.Text = ""
TitleLabel.Parent = AnnouncementFrame

local SubtitleLabel = Instance.new("TextLabel")
SubtitleLabel.Name = "Subtitle"
SubtitleLabel.Size = UDim2.new(1, 0, 0, 35)
SubtitleLabel.Position = UDim2.new(0, 0, 0, 60)
SubtitleLabel.BackgroundTransparency = 1
SubtitleLabel.Font = Enum.Font.GothamMedium
SubtitleLabel.TextSize = 26
SubtitleLabel.TextColor3 = Color3.new(1, 1, 1)
SubtitleLabel.TextStrokeColor3 = Color3.new(0, 0, 0)
SubtitleLabel.TextStrokeTransparency = 0.5
SubtitleLabel.TextTransparency = 1
SubtitleLabel.Text = ""
SubtitleLabel.Parent = AnnouncementFrame

-- Countdown Frame
local CountdownFrame = Instance.new("Frame")
CountdownFrame.Name = "Countdown"
CountdownFrame.Size = UDim2.new(0, 350, 0, 45)
CountdownFrame.Position = UDim2.new(0.5, -175, 0, 15)
CountdownFrame.BackgroundColor3 = Color3.fromRGB(20, 20, 25)
CountdownFrame.BackgroundTransparency = 0.4
CountdownFrame.BorderSizePixel = 0
CountdownFrame.Visible = false
CountdownFrame.Parent = ChaosUI

local CountdownCorner = Instance.new("UICorner")
CountdownCorner.CornerRadius = UDim.new(0, 10)
CountdownCorner.Parent = CountdownFrame

local CountdownStroke = Instance.new("UIStroke")
CountdownStroke.Color = Color3.fromRGB(255, 100, 100)
CountdownStroke.Thickness = 2
CountdownStroke.Transparency = 0.5
CountdownStroke.Parent = CountdownFrame

local CountdownLabel = Instance.new("TextLabel")
CountdownLabel.Name = "Text"
CountdownLabel.Size = UDim2.new(1, 0, 1, 0)
CountdownLabel.BackgroundTransparency = 1
CountdownLabel.Font = Enum.Font.GothamBold
CountdownLabel.TextSize = 20
CountdownLabel.TextColor3 = Color3.new(1, 1, 1)
CountdownLabel.Text = ""
CountdownLabel.Parent = CountdownFrame

-- Zone Warning
local ZoneWarning = Instance.new("Frame")
ZoneWarning.Name = "ZoneWarning"
ZoneWarning.Size = UDim2.new(0, 220, 0, 35)
ZoneWarning.Position = UDim2.new(0.5, -110, 1, -70)
ZoneWarning.BackgroundColor3 = Color3.fromRGB(255, 80, 50)
ZoneWarning.BackgroundTransparency = 0.3
ZoneWarning.BorderSizePixel = 0
ZoneWarning.Visible = false
ZoneWarning.Parent = ChaosUI

Instance.new("UICorner", ZoneWarning).CornerRadius = UDim.new(0, 8)

local ZoneLabel = Instance.new("TextLabel")
ZoneLabel.Size = UDim2.new(1, 0, 1, 0)
ZoneLabel.BackgroundTransparency = 1
ZoneLabel.Font = Enum.Font.GothamBold
ZoneLabel.TextSize = 16
ZoneLabel.TextColor3 = Color3.new(1, 1, 1)
ZoneLabel.Text = "OUTSIDE SAFE ZONE!"
ZoneLabel.Parent = ZoneWarning

-- Overlay Effects Frame
local OverlayFrame = Instance.new("Frame")
OverlayFrame.Name = "Overlays"
OverlayFrame.Size = UDim2.new(1, 0, 1, 0)
OverlayFrame.BackgroundTransparency = 1
OverlayFrame.Parent = ChaosUI

-- Blackout Overlay
local BlackoutOverlay = Instance.new("Frame")
BlackoutOverlay.Name = "Blackout"
BlackoutOverlay.Size = UDim2.new(1, 0, 1, 0)
BlackoutOverlay.BackgroundColor3 = Color3.new(0, 0, 0)
BlackoutOverlay.BackgroundTransparency = 1
BlackoutOverlay.ZIndex = 10
BlackoutOverlay.Parent = OverlayFrame

-- Flash Overlay
local FlashOverlay = Instance.new("Frame")
FlashOverlay.Name = "Flash"
FlashOverlay.Size = UDim2.new(1, 0, 1, 0)
FlashOverlay.BackgroundColor3 = Color3.new(1, 1, 1)
FlashOverlay.BackgroundTransparency = 1
FlashOverlay.ZIndex = 15
FlashOverlay.Parent = OverlayFrame

-- Damage Vignette
local DamageVignette = Instance.new("ImageLabel")
DamageVignette.Name = "DamageVignette"
DamageVignette.Size = UDim2.new(1, 0, 1, 0)
DamageVignette.BackgroundTransparency = 1
DamageVignette.ImageColor3 = Color3.new(1, 0, 0)
DamageVignette.ImageTransparency = 1
DamageVignette.Image = "rbxassetid://2778860846"
DamageVignette.ScaleType = Enum.ScaleType.Stretch
DamageVignette.ZIndex = 8
DamageVignette.Parent = OverlayFrame

-- ═══════════════════════════════════════════════════════════════════════════
-- POST-PROCESSING EFFECTS (Created properly in Lighting)
-- ═══════════════════════════════════════════════════════════════════════════
local function getOrCreateEffect(className, name)
	local existing = Lighting:FindFirstChild(name)
	if existing and existing:IsA(className) then
		return existing
	end
	local effect = Instance.new(className)
	effect.Name = name
	effect.Parent = Lighting
	return effect
end

local ChaosColorCorrection = getOrCreateEffect("ColorCorrectionEffect", "ChaosColorCorrection")
ChaosColorCorrection.Enabled = false

local ChaosBlur = getOrCreateEffect("BlurEffect", "ChaosBlur")
ChaosBlur.Size = 0
ChaosBlur.Enabled = false

-- ═══════════════════════════════════════════════════════════════════════════
-- CAMERA SHAKE SYSTEM (Based on DevForum best practices)
-- ═══════════════════════════════════════════════════════════════════════════
local ShakeData = {
	intensity = 0,
	duration = 0,
	startTime = 0,
	decay = true,
}

local shakeConnection = nil

local function updateCameraShake()
	if ShakeData.intensity <= 0 then
		return
	end

	local elapsed = os.clock() - ShakeData.startTime
	local remaining = ShakeData.duration - elapsed

	if remaining <= 0 then
		ShakeData.intensity = 0
		return
	end

	-- Apply decay
	local currentIntensity = ShakeData.intensity
	if ShakeData.decay then
		currentIntensity = ShakeData.intensity * (remaining / ShakeData.duration)
	end

	-- Calculate shake offset using Perlin noise for smoother shake
	local time = os.clock() * 15
	local offsetX = (math.noise(time, 0, 0) * 2 - 0.5) * currentIntensity
	local offsetY = (math.noise(0, time, 0) * 2 - 0.5) * currentIntensity
	local offsetZ = (math.noise(0, 0, time) * 2 - 0.5) * currentIntensity * 0.5

	-- Apply rotation shake
	local rotX = (math.noise(time * 0.7, 100, 0) - 0.5) * currentIntensity * 0.02
	local rotZ = (math.noise(100, time * 0.7, 0) - 0.5) * currentIntensity * 0.01

	Camera.CFrame = Camera.CFrame
		* CFrame.new(offsetX, offsetY, offsetZ)
		* CFrame.Angles(rotX, 0, rotZ)
end

local function startShake(intensity, duration, decay)
	ShakeData.intensity = intensity
	ShakeData.duration = duration
	ShakeData.startTime = os.clock()
	ShakeData.decay = decay ~= false

	if not shakeConnection then
		shakeConnection = RunService.RenderStepped:Connect(function()
			if ShakeData.intensity <= 0 then
				return
			end
			updateCameraShake()
		end)
	end
end

local function stopShake()
	ShakeData.intensity = 0
end

-- ═══════════════════════════════════════════════════════════════════════════
-- EFFECT FUNCTIONS
-- ═══════════════════════════════════════════════════════════════════════════

local function showAnnouncement(title, subtitle, duration, color)
	TitleLabel.Text = title
	TitleLabel.TextColor3 = color
	SubtitleLabel.Text = subtitle

	-- Animate in
	TitleLabel.TextTransparency = 1
	SubtitleLabel.TextTransparency = 1
	TitleLabel.TextSize = 65

	local fadeIn = TweenService:Create(TitleLabel, TweenInfo.new(0.25), { TextTransparency = 0, TextSize = 52 })
	local fadeInSub = TweenService:Create(SubtitleLabel, TweenInfo.new(0.25), { TextTransparency = 0 })
	fadeIn:Play()
	fadeInSub:Play()

	-- Animate out after duration
	task.delay(duration, function()
		local fadeOut = TweenService:Create(TitleLabel, TweenInfo.new(0.4), { TextTransparency = 1 })
		local fadeOutSub = TweenService:Create(SubtitleLabel, TweenInfo.new(0.4), { TextTransparency = 1 })
		fadeOut:Play()
		fadeOutSub:Play()
	end)
end

local function updateCountdown(text, seconds)
	if not text or text == "" or seconds <= 0 then
		CountdownFrame.Visible = false
		return
	end

	CountdownFrame.Visible = true
	CountdownLabel.Text = text .. " " .. tostring(seconds) .. "s"
end

local function flashScreen(color, intensity, duration)
	FlashOverlay.BackgroundColor3 = color
	FlashOverlay.BackgroundTransparency = 1 - intensity

	TweenService:Create(FlashOverlay, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		BackgroundTransparency = 1
	}):Play()
end

local function flashDamage(color, intensity)
	DamageVignette.ImageColor3 = color or Color3.new(1, 0, 0)
	DamageVignette.ImageTransparency = 1 - (intensity or 0.5)

	TweenService:Create(DamageVignette, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		ImageTransparency = 1
	}):Play()
end

local function setColorShift(color, intensity)
	ChaosColorCorrection.Enabled = true
	ChaosColorCorrection.TintColor = Color3.new(
		1 + (color[1] - 1) * intensity,
		1 + (color[2] - 1) * intensity,
		1 + (color[3] - 1) * intensity
	)
	ChaosColorCorrection.Saturation = -intensity * 0.3
	ChaosColorCorrection.Contrast = intensity * 0.1
end

local function clearColorShift()
	TweenService:Create(ChaosColorCorrection, TweenInfo.new(1), {
		TintColor = Color3.new(1, 1, 1),
		Saturation = 0,
		Contrast = 0
	}):Play()
	task.delay(1, function()
		ChaosColorCorrection.Enabled = false
	end)
end

local function setBlur(intensity)
	ChaosBlur.Enabled = true
	TweenService:Create(ChaosBlur, TweenInfo.new(0.5), { Size = intensity }):Play()
end

local function clearBlur()
	TweenService:Create(ChaosBlur, TweenInfo.new(0.5), { Size = 0 }):Play()
	task.delay(0.5, function()
		ChaosBlur.Enabled = false
	end)
end

local function setFog(density, color)
	local fogEnd = math.clamp(50 / density, 50, 10000)
	TweenService:Create(Lighting, TweenInfo.new(2), {
		FogEnd = fogEnd,
		FogStart = fogEnd * 0.1,
		FogColor = Color3.new(color[1], color[2], color[3])
	}):Play()
end

local function clearFog()
	TweenService:Create(Lighting, TweenInfo.new(2), {
		FogEnd = OriginalLighting.FogEnd,
		FogStart = OriginalLighting.FogStart,
		FogColor = OriginalLighting.FogColor
	}):Play()
end

local function setDarken(intensity)
	local targetAmbient = OriginalLighting.Ambient:Lerp(Color3.new(0, 0, 0), intensity)
	local targetBrightness = OriginalLighting.Brightness * (1 - intensity * 0.5)
	TweenService:Create(Lighting, TweenInfo.new(1), {
		Ambient = targetAmbient,
		Brightness = targetBrightness
	}):Play()
end

local function clearDarken()
	TweenService:Create(Lighting, TweenInfo.new(1), {
		Ambient = OriginalLighting.Ambient,
		Brightness = OriginalLighting.Brightness
	}):Play()
end

local function setBlackout(intensity)
	TweenService:Create(BlackoutOverlay, TweenInfo.new(1), {
		BackgroundTransparency = 1 - intensity
	}):Play()

	TweenService:Create(Lighting, TweenInfo.new(1), {
		Ambient = Color3.new(0.02, 0.02, 0.03),
		Brightness = 0.1
	}):Play()
end

local function clearBlackout()
	TweenService:Create(BlackoutOverlay, TweenInfo.new(1), {
		BackgroundTransparency = 1
	}):Play()

	TweenService:Create(Lighting, TweenInfo.new(1), {
		Ambient = OriginalLighting.Ambient,
		Brightness = OriginalLighting.Brightness
	}):Play()
end

-- Distortion effect using color cycling
local distortionConnection = nil
local function startDistortion(intensity, duration)
	if distortionConnection then
		distortionConnection:Disconnect()
	end

	ChaosColorCorrection.Enabled = true
	setBlur(8)

	local startTime = os.clock()
	distortionConnection = RunService.RenderStepped:Connect(function()
		local elapsed = os.clock() - startTime
		if elapsed > duration then
			distortionConnection:Disconnect()
			distortionConnection = nil
			return
		end

		local t = os.clock() * 3
		ChaosColorCorrection.TintColor = Color3.new(
			0.9 + math.sin(t) * 0.1,
			0.85 + math.sin(t * 1.3) * 0.15,
			1 + math.sin(t * 0.7) * 0.1
		)
		ChaosColorCorrection.Saturation = math.sin(t * 2) * 0.3
		ChaosColorCorrection.Contrast = 0.2 + math.sin(t * 1.5) * 0.1

		-- Random mini-shakes
		if math.random() < 0.1 then
			startShake(0.3 * intensity, 0.1, true)
		end
	end)
end

local function stopDistortion()
	if distortionConnection then
		distortionConnection:Disconnect()
		distortionConnection = nil
	end
	clearColorShift()
	clearBlur()
end

-- ═══════════════════════════════════════════════════════════════════════════
-- ZONE TRACKING
-- ═══════════════════════════════════════════════════════════════════════════
local zoneData = nil
local zoneConnection = nil

local function startZoneTracking(center, startRadius, endRadius, duration)
	local centerVec = Vector3.new(center[1], center[2], center[3])
	zoneData = {
		center = centerVec,
		startRadius = startRadius,
		endRadius = endRadius,
		startTime = os.clock(),
		duration = duration
	}

	if zoneConnection then
		zoneConnection:Disconnect()
	end

	zoneConnection = RunService.Heartbeat:Connect(function()
		if not zoneData then return end

		local char = Player.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		if not hrp then return end

		local t = math.clamp((os.clock() - zoneData.startTime) / zoneData.duration, 0, 1)
		local currentRadius = zoneData.startRadius + (zoneData.endRadius - zoneData.startRadius) * t

		local dist = (Vector3.new(hrp.Position.X, 0, hrp.Position.Z) - Vector3.new(zoneData.center.X, 0, zoneData.center.Z)).Magnitude

		ZoneWarning.Visible = dist > currentRadius
	end)
end

local function stopZoneTracking()
	zoneData = nil
	ZoneWarning.Visible = false
	if zoneConnection then
		zoneConnection:Disconnect()
		zoneConnection = nil
	end
end

-- ═══════════════════════════════════════════════════════════════════════════
-- CLEANUP
-- ═══════════════════════════════════════════════════════════════════════════
local function cleanupAll()
	-- Reset lighting
	Lighting.Ambient = OriginalLighting.Ambient
	Lighting.Brightness = OriginalLighting.Brightness
	Lighting.FogEnd = OriginalLighting.FogEnd
	Lighting.FogStart = OriginalLighting.FogStart
	Lighting.FogColor = OriginalLighting.FogColor

	-- Reset effects
	ChaosColorCorrection.Enabled = false
	ChaosColorCorrection.TintColor = Color3.new(1, 1, 1)
	ChaosColorCorrection.Saturation = 0
	ChaosColorCorrection.Contrast = 0

	ChaosBlur.Size = 0
	ChaosBlur.Enabled = false

	-- Reset overlays
	BlackoutOverlay.BackgroundTransparency = 1
	FlashOverlay.BackgroundTransparency = 1
	DamageVignette.ImageTransparency = 1

	-- Hide UI
	CountdownFrame.Visible = false
	ZoneWarning.Visible = false

	-- Stop effects
	stopShake()
	stopDistortion()
	stopZoneTracking()
end

-- ═══════════════════════════════════════════════════════════════════════════
-- EVENT HANDLERS
-- ═══════════════════════════════════════════════════════════════════════════
local function handleEvent(data)
	if not data then return end

	local eventType = data.type

	-- Announcement
	if eventType == "announce" then
		local color = data.color and Color3.new(data.color[1], data.color[2], data.color[3]) or Color3.new(1, 0.4, 0.4)
		showAnnouncement(data.title, data.subtitle, data.duration, color)
		return
	end

	-- Countdown
	if eventType == "countdown" then
		updateCountdown(data.text, data.seconds)
		return
	end

	-- Cleanup
	if eventType == "cleanup" then
		cleanupAll()
		return
	end

	-- Zone
	if eventType == "zone_start" then
		startZoneTracking(data.center, data.startRadius, data.endRadius, data.duration)
		return
	end

	if eventType == "zone_end" then
		stopZoneTracking()
		return
	end

	-- Screen Effects
	if eventType == "effect" then
		local effect = data.effect

		-- Shake
		if effect == "shake" then
			startShake(data.intensity or 1, data.duration or 0.5, true)

		-- Flash
		elseif effect == "flash" then
			local color = data.color and Color3.new(data.color[1], data.color[2], data.color[3]) or Color3.new(1, 1, 1)
			flashScreen(color, data.intensity or 0.8, data.duration or 0.15)

		-- Color shift
		elseif effect == "colorshift" then
			setColorShift(data.color or {1, 1, 1}, data.intensity or 0.2)
		elseif effect == "colorshift_end" then
			clearColorShift()

		-- Blur
		elseif effect == "blur" then
			setBlur(data.intensity or 10)
		elseif effect == "blur_end" then
			clearBlur()

		-- Fog
		elseif effect == "fog" then
			setFog(data.density or 0.05, data.color or {0.7, 0.7, 0.7})
		elseif effect == "fog_end" then
			clearFog()

		-- Darken
		elseif effect == "darken" then
			setDarken(data.intensity or 0.3)
		elseif effect == "darken_end" then
			clearDarken()

		-- Blackout
		elseif effect == "blackout" then
			setBlackout(data.intensity or 0.95)
		elseif effect == "blackout_end" then
			clearBlackout()

		-- Distortion
		elseif effect == "distortion" then
			startDistortion(data.intensity or 1, data.duration or 10)
		elseif effect == "distortion_end" then
			stopDistortion()

		-- Damage effects
		elseif effect == "burn" or effect == "acid_burn" then
			local color = effect == "acid_burn" and Color3.fromRGB(100, 255, 100) or Color3.fromRGB(255, 100, 0)
			flashDamage(color, 0.4)

		elseif effect == "zone_damage" then
			flashDamage(Color3.fromRGB(255, 100, 50), 0.3)

		-- Teleport effects
		elseif effect == "teleport_out" then
			flashScreen(Color3.fromRGB(150, 100, 255), 0.7, 0.2)
			setBlur(20)
		elseif effect == "teleport_in" then
			flashScreen(Color3.fromRGB(150, 100, 255), 0.5, 0.3)
			clearBlur()

		-- Lightning warning
		elseif effect == "lightning_warning" then
			-- Could add sound or additional visual here

		-- Wind gust
		elseif effect == "wind_gust" then
			startShake(0.4, 0.5, true)
		end
	end
end

-- ═══════════════════════════════════════════════════════════════════════════
-- CONNECT EVENT LISTENER
-- ═══════════════════════════════════════════════════════════════════════════
ChaosEvent.OnClientEvent:Connect(handleEvent)

-- ═══════════════════════════════════════════════════════════════════════════
-- CLEANUP ON RESPAWN
-- ═══════════════════════════════════════════════════════════════════════════
Player.CharacterAdded:Connect(function()
	ZoneWarning.Visible = false
end)

print("[ChaosClient v3.0] Loaded and ready!")
