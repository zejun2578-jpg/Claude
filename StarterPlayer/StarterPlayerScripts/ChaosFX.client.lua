--!nocheck
-- StarterPlayerScripts/ChaosFX.client.lua
-- ============================================================================
-- CHAOS EFFECTS (CLIENT)
-- Visual effects for chaos/disaster events
-- Handles meteors, lightning, fog, rain, screen shake, etc.
-- ============================================================================

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local SoundService = game:GetService("SoundService")
local Debris = game:GetService("Debris")

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

-- Wait for remotes
local Remotes = ReplicatedStorage:WaitForChild("Remotes", 30)
if not Remotes then return end

local ChaosEvent = Remotes:WaitForChild("ChaosEvent", 10)
if not ChaosEvent then return end

-- ============================================================================
-- STATE
-- ============================================================================
local ActiveEffects = {}
local ScreenShakeConnection = nil
local RainEmitter = nil
local FogEffect = nil
local WindLines = nil
local ZoneCircle = nil
local OriginalLightingSettings = {}

-- ============================================================================
-- UI SETUP
-- ============================================================================
local gui = nil
local announceLabel = nil

local function createUI()
	if gui then return end

	gui = Instance.new("ScreenGui")
	gui.Name = "ChaosUI"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 9000
	gui.Parent = player:WaitForChild("PlayerGui")

	-- Event announcement
	announceLabel = Instance.new("TextLabel")
	announceLabel.Name = "Announce"
	announceLabel.AnchorPoint = Vector2.new(0.5, 0)
	announceLabel.Position = UDim2.new(0.5, 0, 0.15, 0)
	announceLabel.Size = UDim2.new(0.6, 0, 0, 60)
	announceLabel.BackgroundTransparency = 1
	announceLabel.Font = Enum.Font.GothamBold
	announceLabel.TextColor3 = Color3.fromRGB(255, 100, 100)
	announceLabel.TextScaled = true
	announceLabel.TextStrokeTransparency = 0.5
	announceLabel.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
	announceLabel.Text = ""
	announceLabel.TextTransparency = 1
	announceLabel.Parent = gui

	-- Zone indicator (minimap-style)
	ZoneCircle = Instance.new("Frame")
	ZoneCircle.Name = "ZoneIndicator"
	ZoneCircle.AnchorPoint = Vector2.new(1, 0)
	ZoneCircle.Position = UDim2.new(1, -20, 0, 20)
	ZoneCircle.Size = UDim2.fromOffset(150, 150)
	ZoneCircle.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	ZoneCircle.BackgroundTransparency = 0.7
	ZoneCircle.Visible = false
	ZoneCircle.Parent = gui

	local zoneCorner = Instance.new("UICorner")
	zoneCorner.CornerRadius = UDim.new(0.5, 0)
	zoneCorner.Parent = ZoneCircle

	local zoneBorder = Instance.new("UIStroke")
	zoneBorder.Color = Color3.fromRGB(255, 50, 50)
	zoneBorder.Thickness = 3
	zoneBorder.Parent = ZoneCircle
end

-- ============================================================================
-- ANNOUNCEMENT SYSTEM
-- ============================================================================
local EventNames = {
	Meteor = "METEOR SHOWER!",
	Lightning = "LIGHTNING STORM!",
	Earthquake = "EARTHQUAKE!",
	Wind = "STRONG WINDS!",
	Fog = "DENSE FOG!",
	HeavyGravity = "HEAVY GRAVITY!",
	LowGravity = "LOW GRAVITY!",
	Rain = "HEAVY RAIN!",
	Slippery = "SLIPPERY SURFACES!",
	Lava = "RISING LAVA!",
	ZoneShrink = "ZONE SHRINKING!",
}

local function showAnnouncement(eventName)
	if not announceLabel then return end

	local text = EventNames[eventName] or eventName:upper() .. "!"
	announceLabel.Text = text
	announceLabel.TextTransparency = 1

	-- Fade in
	TweenService:Create(announceLabel, TweenInfo.new(0.3), {
		TextTransparency = 0,
		TextStrokeTransparency = 0.5
	}):Play()

	-- Hold then fade out
	task.delay(2.5, function()
		TweenService:Create(announceLabel, TweenInfo.new(0.5), {
			TextTransparency = 1,
			TextStrokeTransparency = 1
		}):Play()
	end)
end

-- ============================================================================
-- SCREEN SHAKE
-- ============================================================================
local shakeIntensity = 0
local shakeDuration = 0
local shakeStartTime = 0

local function startScreenShake(intensity, duration)
	shakeIntensity = intensity
	shakeDuration = duration
	shakeStartTime = os.clock()

	if ScreenShakeConnection then return end

	local originalCFrame = camera.CFrame

	ScreenShakeConnection = RunService.RenderStepped:Connect(function(dt)
		if os.clock() - shakeStartTime > shakeDuration or shakeIntensity <= 0 then
			if ScreenShakeConnection then
				ScreenShakeConnection:Disconnect()
				ScreenShakeConnection = nil
			end
			shakeIntensity = 0
			return
		end

		local progress = (os.clock() - shakeStartTime) / shakeDuration
		local currentIntensity = shakeIntensity * (1 - progress)

		local shakeOffset = CFrame.new(
			math.random(-100, 100) / 100 * currentIntensity,
			math.random(-100, 100) / 100 * currentIntensity,
			math.random(-100, 100) / 100 * currentIntensity
		)

		camera.CFrame = camera.CFrame * shakeOffset
	end)
end

local function stopScreenShake()
	if ScreenShakeConnection then
		ScreenShakeConnection:Disconnect()
		ScreenShakeConnection = nil
	end
	shakeIntensity = 0
end

-- ============================================================================
-- METEOR EFFECTS
-- ============================================================================
local function createMeteorWarningIndicator(position)
	local indicator = Instance.new("Part")
	indicator.Name = "MeteorWarning"
	indicator.Shape = Enum.PartType.Cylinder
	indicator.Size = Vector3.new(1, 20, 20)
	indicator.CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90))
	indicator.Anchored = true
	indicator.CanCollide = false
	indicator.Material = Enum.Material.Neon
	indicator.BrickColor = BrickColor.new("Really red")
	indicator.Transparency = 0.7
	indicator.Parent = workspace

	-- Pulse effect
	task.spawn(function()
		for i = 1, 10 do
			if indicator and indicator.Parent then
				indicator.Transparency = 0.5 + math.sin(i * 0.5) * 0.3
			end
			task.wait(0.1)
		end
		if indicator and indicator.Parent then
			indicator:Destroy()
		end
	end)

	Debris:AddItem(indicator, 3)
end

local function createMeteorImpact(position)
	-- Screen shake
	local char = player.Character
	if char then
		local hrp = char:FindFirstChild("HumanoidRootPart")
		if hrp then
			local dist = (hrp.Position - position).Magnitude
			if dist < 100 then
				local intensity = math.max(0.5, 3 - dist / 30)
				startScreenShake(intensity, 0.5)
			end
		end
	end

	-- Flash effect
	local flash = Instance.new("Part")
	flash.Name = "ImpactFlash"
	flash.Shape = Enum.PartType.Ball
	flash.Size = Vector3.new(5, 5, 5)
	flash.Position = position
	flash.Anchored = true
	flash.CanCollide = false
	flash.Material = Enum.Material.Neon
	flash.BrickColor = BrickColor.new("Bright orange")
	flash.Parent = workspace

	local light = Instance.new("PointLight")
	light.Brightness = 5
	light.Range = 40
	light.Color = Color3.fromRGB(255, 150, 0)
	light.Parent = flash

	-- Expand and fade
	TweenService:Create(flash, TweenInfo.new(0.3), {
		Size = Vector3.new(30, 30, 30),
		Transparency = 1
	}):Play()

	TweenService:Create(light, TweenInfo.new(0.3), {
		Brightness = 0
	}):Play()

	Debris:AddItem(flash, 0.5)
end

-- ============================================================================
-- LIGHTNING EFFECTS
-- ============================================================================
local function createLightningWarning(position, duration)
	local warning = Instance.new("Part")
	warning.Name = "LightningWarning"
	warning.Shape = Enum.PartType.Cylinder
	warning.Size = Vector3.new(1, 16, 16)
	warning.CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90))
	warning.Anchored = true
	warning.CanCollide = false
	warning.Material = Enum.Material.Neon
	warning.BrickColor = BrickColor.new("Bright yellow")
	warning.Transparency = 0.6
	warning.Parent = workspace

	-- Pulse
	task.spawn(function()
		local elapsed = 0
		while warning and warning.Parent and elapsed < duration do
			warning.Transparency = 0.4 + math.sin(elapsed * 15) * 0.3
			elapsed = elapsed + 0.05
			task.wait(0.05)
		end
	end)

	Debris:AddItem(warning, duration + 0.5)
end

local function createLightningBolt(position)
	-- Flash screen
	local flash = Instance.new("Frame")
	flash.Size = UDim2.fromScale(1, 1)
	flash.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	flash.BackgroundTransparency = 0.3
	flash.BorderSizePixel = 0
	flash.ZIndex = 100
	flash.Parent = gui

	TweenService:Create(flash, TweenInfo.new(0.15), {
		BackgroundTransparency = 1
	}):Play()

	Debris:AddItem(flash, 0.2)

	-- Lightning bolt visual
	local boltHeight = 200
	local bolt = Instance.new("Part")
	bolt.Name = "LightningBolt"
	bolt.Size = Vector3.new(3, boltHeight, 3)
	bolt.CFrame = CFrame.new(position + Vector3.new(0, boltHeight / 2, 0))
	bolt.Anchored = true
	bolt.CanCollide = false
	bolt.Material = Enum.Material.Neon
	bolt.BrickColor = BrickColor.new("Bright yellow")
	bolt.Parent = workspace

	local light = Instance.new("PointLight")
	light.Brightness = 10
	light.Range = 60
	light.Color = Color3.fromRGB(255, 255, 200)
	light.Parent = bolt

	-- Quick fade
	TweenService:Create(bolt, TweenInfo.new(0.2), {
		Transparency = 1
	}):Play()

	Debris:AddItem(bolt, 0.3)

	-- Screen shake
	startScreenShake(1.5, 0.3)
end

-- ============================================================================
-- FOG EFFECTS
-- ============================================================================
local function saveLightingSettings()
	OriginalLightingSettings.FogEnd = Lighting.FogEnd
	OriginalLightingSettings.FogStart = Lighting.FogStart
	OriginalLightingSettings.FogColor = Lighting.FogColor
	OriginalLightingSettings.Brightness = Lighting.Brightness
	OriginalLightingSettings.Ambient = Lighting.Ambient
end

local function restoreLightingSettings()
	if OriginalLightingSettings.FogEnd then
		TweenService:Create(Lighting, TweenInfo.new(2), {
			FogEnd = OriginalLightingSettings.FogEnd,
			FogStart = OriginalLightingSettings.FogStart,
			FogColor = OriginalLightingSettings.FogColor,
			Brightness = OriginalLightingSettings.Brightness,
			Ambient = OriginalLightingSettings.Ambient
		}):Play()
	end
end

local function startFog(density, duration)
	saveLightingSettings()

	local targetFogEnd = 100 * (1 - density)

	TweenService:Create(Lighting, TweenInfo.new(3), {
		FogEnd = targetFogEnd,
		FogStart = 0,
		FogColor = Color3.fromRGB(150, 150, 150),
		Brightness = 0.5,
		Ambient = Color3.fromRGB(80, 80, 80)
	}):Play()

	FogEffect = {
		endTime = os.clock() + duration
	}
end

local function endFog()
	restoreLightingSettings()
	FogEffect = nil
end

-- ============================================================================
-- RAIN EFFECTS
-- ============================================================================
local function startRain(intensity, duration)
	if RainEmitter then return end

	-- Create rain attachment
	local attachment = Instance.new("Attachment")
	attachment.Name = "RainAttachment"
	attachment.Parent = workspace.Terrain

	RainEmitter = Instance.new("ParticleEmitter")
	RainEmitter.Name = "Rain"
	RainEmitter.Rate = 500 * intensity
	RainEmitter.Lifetime = NumberRange.new(1, 2)
	RainEmitter.Speed = NumberRange.new(50, 80)
	RainEmitter.SpreadAngle = Vector2.new(10, 10)
	RainEmitter.Rotation = NumberRange.new(0, 0)
	RainEmitter.RotSpeed = NumberRange.new(0, 0)
	RainEmitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.1),
		NumberSequenceKeypoint.new(1, 0.1)
	})
	RainEmitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.3),
		NumberSequenceKeypoint.new(1, 0.7)
	})
	RainEmitter.Color = ColorSequence.new(Color3.fromRGB(180, 200, 255))
	RainEmitter.EmissionDirection = Enum.NormalId.Bottom
	RainEmitter.Parent = attachment

	-- Darken scene
	saveLightingSettings()
	TweenService:Create(Lighting, TweenInfo.new(2), {
		Brightness = 0.7,
		Ambient = Color3.fromRGB(100, 100, 120)
	}):Play()

	ActiveEffects.rain = {
		attachment = attachment,
		emitter = RainEmitter,
		endTime = os.clock() + duration
	}
end

local function endRain()
	if ActiveEffects.rain then
		if ActiveEffects.rain.emitter then
			ActiveEffects.rain.emitter.Enabled = false
		end
		task.delay(2, function()
			if ActiveEffects.rain and ActiveEffects.rain.attachment then
				ActiveEffects.rain.attachment:Destroy()
			end
			ActiveEffects.rain = nil
			RainEmitter = nil
		end)
	end

	restoreLightingSettings()
end

-- ============================================================================
-- WIND EFFECTS
-- ============================================================================
local WindConnection = nil

local function startWind(direction, force, duration)
	-- Create wind lines visual
	if WindConnection then
		WindConnection:Disconnect()
	end

	local windGui = Instance.new("Frame")
	windGui.Name = "WindEffect"
	windGui.Size = UDim2.fromScale(1, 1)
	windGui.BackgroundTransparency = 1
	windGui.Parent = gui

	-- Create streaking lines
	WindConnection = RunService.RenderStepped:Connect(function()
		if math.random() > 0.7 then
			local line = Instance.new("Frame")
			line.Size = UDim2.new(0, math.random(50, 150), 0, 2)
			line.Position = UDim2.fromScale(math.random(), math.random())
			line.BackgroundColor3 = Color3.fromRGB(200, 200, 200)
			line.BackgroundTransparency = 0.7
			line.Rotation = math.deg(math.atan2(direction.Z, direction.X))
			line.BorderSizePixel = 0
			line.Parent = windGui

			TweenService:Create(line, TweenInfo.new(0.3), {
				Position = line.Position + UDim2.fromOffset(direction.X * 100, direction.Z * 100),
				BackgroundTransparency = 1
			}):Play()

			Debris:AddItem(line, 0.35)
		end
	end)

	ActiveEffects.wind = {
		gui = windGui,
		endTime = os.clock() + duration
	}
end

local function endWind()
	if WindConnection then
		WindConnection:Disconnect()
		WindConnection = nil
	end

	if ActiveEffects.wind and ActiveEffects.wind.gui then
		ActiveEffects.wind.gui:Destroy()
	end
	ActiveEffects.wind = nil
end

-- ============================================================================
-- GRAVITY EFFECTS
-- ============================================================================
local function showGravityIndicator(multiplier, duration, heavy)
	local indicator = Instance.new("TextLabel")
	indicator.Name = "GravityIndicator"
	indicator.AnchorPoint = Vector2.new(0.5, 1)
	indicator.Position = UDim2.new(0.5, 0, 0.95, 0)
	indicator.Size = UDim2.new(0.3, 0, 0, 40)
	indicator.BackgroundColor3 = heavy and Color3.fromRGB(100, 50, 50) or Color3.fromRGB(50, 100, 100)
	indicator.BackgroundTransparency = 0.5
	indicator.Font = Enum.Font.GothamBold
	indicator.TextColor3 = Color3.fromRGB(255, 255, 255)
	indicator.TextScaled = true
	indicator.Text = heavy and "HEAVY GRAVITY" or "LOW GRAVITY"
	indicator.Parent = gui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = indicator

	ActiveEffects.gravity = {
		indicator = indicator,
		endTime = os.clock() + duration
	}
end

local function hideGravityIndicator()
	if ActiveEffects.gravity and ActiveEffects.gravity.indicator then
		ActiveEffects.gravity.indicator:Destroy()
	end
	ActiveEffects.gravity = nil
end

-- ============================================================================
-- ZONE SHRINK EFFECTS
-- ============================================================================
local ZoneShrinkData = nil
local ZoneConnection = nil

local function startZoneShrink(center, startRadius, endRadius, duration)
	ZoneShrinkData = {
		center = center,
		startRadius = startRadius,
		endRadius = endRadius,
		startTime = os.clock(),
		duration = duration
	}

	if ZoneCircle then
		ZoneCircle.Visible = true
	end

	-- 3D zone visualization
	local zonePart = Instance.new("Part")
	zonePart.Name = "ZoneWall"
	zonePart.Shape = Enum.PartType.Cylinder
	zonePart.Size = Vector3.new(5, startRadius * 2, startRadius * 2)
	zonePart.CFrame = CFrame.new(center) * CFrame.Angles(0, 0, math.rad(90))
	zonePart.Anchored = true
	zonePart.CanCollide = false
	zonePart.Material = Enum.Material.ForceField
	zonePart.BrickColor = BrickColor.new("Really red")
	zonePart.Transparency = 0.8
	zonePart.Parent = workspace

	ActiveEffects.zone = {
		part = zonePart,
		data = ZoneShrinkData
	}

	ZoneConnection = RunService.RenderStepped:Connect(function()
		if not ZoneShrinkData then return end

		local elapsed = os.clock() - ZoneShrinkData.startTime
		local progress = math.min(1, elapsed / ZoneShrinkData.duration)
		local currentRadius = ZoneShrinkData.startRadius - (ZoneShrinkData.startRadius - ZoneShrinkData.endRadius) * progress

		if zonePart and zonePart.Parent then
			zonePart.Size = Vector3.new(5, currentRadius * 2, currentRadius * 2)
		end

		-- Check if player is outside zone
		local char = player.Character
		if char then
			local hrp = char:FindFirstChild("HumanoidRootPart")
			if hrp then
				local dist = (Vector3.new(hrp.Position.X, 0, hrp.Position.Z) - Vector3.new(center.X, 0, center.Z)).Magnitude
				if dist > currentRadius then
					-- Red vignette warning
					-- Already handled by damage
				end
			end
		end
	end)
end

local function endZoneShrink()
	ZoneShrinkData = nil

	if ZoneConnection then
		ZoneConnection:Disconnect()
		ZoneConnection = nil
	end

	if ZoneCircle then
		ZoneCircle.Visible = false
	end

	if ActiveEffects.zone and ActiveEffects.zone.part then
		ActiveEffects.zone.part:Destroy()
	end
	ActiveEffects.zone = nil
end

-- ============================================================================
-- LAVA EFFECTS
-- ============================================================================
local function startLava()
	-- Add red tint to screen when lava is rising
	local tint = Instance.new("Frame")
	tint.Name = "LavaTint"
	tint.Size = UDim2.fromScale(1, 1)
	tint.BackgroundColor3 = Color3.fromRGB(255, 100, 0)
	tint.BackgroundTransparency = 0.9
	tint.BorderSizePixel = 0
	tint.Parent = gui

	ActiveEffects.lava = {
		tint = tint
	}
end

local function endLava()
	if ActiveEffects.lava and ActiveEffects.lava.tint then
		TweenService:Create(ActiveEffects.lava.tint, TweenInfo.new(1), {
			BackgroundTransparency = 1
		}):Play()

		task.delay(1.1, function()
			if ActiveEffects.lava and ActiveEffects.lava.tint then
				ActiveEffects.lava.tint:Destroy()
			end
			ActiveEffects.lava = nil
		end)
	end
end

-- ============================================================================
-- SLIPPERY INDICATOR
-- ============================================================================
local function showSlipperyIndicator(duration)
	local indicator = Instance.new("TextLabel")
	indicator.Name = "SlipperyIndicator"
	indicator.AnchorPoint = Vector2.new(0.5, 1)
	indicator.Position = UDim2.new(0.5, 0, 0.95, 0)
	indicator.Size = UDim2.new(0.3, 0, 0, 40)
	indicator.BackgroundColor3 = Color3.fromRGB(100, 200, 255)
	indicator.BackgroundTransparency = 0.5
	indicator.Font = Enum.Font.GothamBold
	indicator.TextColor3 = Color3.fromRGB(255, 255, 255)
	indicator.TextScaled = true
	indicator.Text = "SLIPPERY!"
	indicator.Parent = gui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = indicator

	ActiveEffects.slippery = {
		indicator = indicator,
		endTime = os.clock() + duration
	}
end

local function hideSlipperyIndicator()
	if ActiveEffects.slippery and ActiveEffects.slippery.indicator then
		ActiveEffects.slippery.indicator:Destroy()
	end
	ActiveEffects.slippery = nil
end

-- ============================================================================
-- CLEANUP
-- ============================================================================
local function cleanupAllEffects()
	stopScreenShake()
	endFog()
	endRain()
	endWind()
	hideGravityIndicator()
	endZoneShrink()
	endLava()
	hideSlipperyIndicator()
	restoreLightingSettings()
end

-- ============================================================================
-- EVENT HANDLER
-- ============================================================================
createUI()

ChaosEvent.OnClientEvent:Connect(function(data)
	if typeof(data) ~= "table" then return end

	local event = data.event

	-- Announcements
	if event == "Announce" then
		showAnnouncement(data.eventName)

	-- Meteor events
	elseif event == "MeteorWarning" then
		showAnnouncement("Meteor")

	elseif event == "MeteorSpawn" then
		if data.targetPosition then
			createMeteorWarningIndicator(data.targetPosition)
		end

	elseif event == "MeteorImpact" then
		if data.position then
			createMeteorImpact(data.position)
		end

	-- Lightning events
	elseif event == "LightningWarning" then
		if data.position and data.duration then
			createLightningWarning(data.position, data.duration)
		end

	elseif event == "LightningStrike" then
		if data.position then
			createLightningBolt(data.position)
		end

	-- Earthquake events
	elseif event == "EarthquakeStart" then
		showAnnouncement("Earthquake")
		startScreenShake(data.intensity or 3, data.duration or 5)

	elseif event == "EarthquakeEnd" then
		stopScreenShake()

	-- Wind events
	elseif event == "WindStart" then
		showAnnouncement("Wind")
		startWind(data.direction or Vector3.new(1, 0, 0), data.force or 50, data.duration or 8)

	elseif event == "WindEnd" then
		endWind()

	-- Fog events
	elseif event == "FogStart" then
		showAnnouncement("Fog")
		startFog(data.density or 0.8, data.duration or 15)

	elseif event == "FogEnd" then
		endFog()

	-- Gravity events
	elseif event == "GravityChange" then
		if data.heavy then
			showAnnouncement("HeavyGravity")
		else
			showAnnouncement("LowGravity")
		end
		showGravityIndicator(data.multiplier, data.duration, data.heavy)

	elseif event == "GravityNormal" then
		hideGravityIndicator()

	-- Rain events
	elseif event == "RainStart" then
		showAnnouncement("Rain")
		startRain(data.intensity or 0.8, data.duration or 20)

	elseif event == "RainEnd" then
		endRain()

	-- Slippery events
	elseif event == "SlipperyStart" then
		showAnnouncement("Slippery")
		showSlipperyIndicator(data.duration or 15)

	elseif event == "SlipperyEnd" then
		hideSlipperyIndicator()

	-- Lava events
	elseif event == "LavaStart" then
		showAnnouncement("Lava")
		startLava()

	elseif event == "LavaEnd" then
		endLava()

	-- Zone shrink events
	elseif event == "ZoneShrinkStart" then
		showAnnouncement("ZoneShrink")
		startZoneShrink(data.center, data.startRadius, data.endRadius, data.duration)

	elseif event == "ZoneShrinkEnd" then
		endZoneShrink()

	-- Cleanup
	elseif event == "Cleanup" then
		cleanupAllEffects()
	end
end)

-- ============================================================================
-- CHARACTER CLEANUP
-- ============================================================================
player.CharacterAdded:Connect(function()
	cleanupAllEffects()
end)

print("[ChaosFX] Initialized")
