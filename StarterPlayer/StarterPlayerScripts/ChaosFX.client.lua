--!nocheck
-- StarterPlayerScripts/ChaosFX.client.lua
-- ============================================================================
-- CHAOS EFFECTS (CLIENT)
-- Visual effects for chaos/disaster events
-- Uses CameraOverlay module and existing VFX assets from Chaos folder
-- ============================================================================

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local Debris = game:GetService("Debris")

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

-- Wait for remotes
local Remotes = ReplicatedStorage:WaitForChild("Remotes", 30)
if not Remotes then return end

local ChaosEvent = Remotes:WaitForChild("ChaosEvent", 10)
if not ChaosEvent then return end

-- ============================================================================
-- CHAOS ASSETS (from ReplicatedStorage/Chaos folder)
-- ============================================================================
local ChaosFolder = ReplicatedStorage:WaitForChild("Chaos", 10)
local ModulesFolder = ChaosFolder and ChaosFolder:FindFirstChild("Modules")
local VFXSFolder = ChaosFolder and ChaosFolder:FindFirstChild("VFXS")
local ModelsFolder = ChaosFolder and ChaosFolder:FindFirstChild("Models")

-- Load CameraOverlay module if available
local CameraOverlay = nil
if ModulesFolder then
	local overlayModule = ModulesFolder:FindFirstChild("CameraOverlay")
	if overlayModule then
		local ok, result = pcall(function()
			return require(overlayModule)
		end)
		if ok then
			CameraOverlay = result
			print("[ChaosFX] CameraOverlay module loaded")
		end
	end
end

-- ============================================================================
-- HELPER: Get VFX particles
-- ============================================================================
local function getVFXParticles(name)
	if not VFXSFolder then return nil end
	local vfx = VFXSFolder:FindFirstChild(name)
	if vfx then
		-- Check for particles folder or direct children
		local particles = vfx:FindFirstChild("ScreenParticles") or vfx
		local result = {}
		for _, child in ipairs(particles:GetDescendants()) do
			if child:IsA("ParticleEmitter") then
				table.insert(result, child)
			end
		end
		if #result > 0 then return result end
		return particles:GetChildren()
	end
	return nil
end

local function getModel(name)
	if not ModelsFolder then return nil end
	return ModelsFolder:FindFirstChild(name)
end

-- ============================================================================
-- STATE
-- ============================================================================
local ActiveEffects = {}
local ActiveOverlays = {}
local ScreenShakeConnection = nil
local OriginalLightingSettings = {}

-- ============================================================================
-- UI SETUP
-- ============================================================================
local gui = nil
local announceLabel = nil
local ZoneCircle = nil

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

	-- Zone indicator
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
	AcidRain = "ACID RAIN!",
	Slippery = "SLIPPERY SURFACES!",
	Lava = "RISING LAVA!",
	ZoneShrink = "ZONE SHRINKING!",
	Burn = "BURNING!",
	Storm = "STORM INCOMING!",
	Volcanic = "VOLCANIC ERUPTION!",
	Zombie = "ZOMBIE HORDE!",
}

local function showAnnouncement(eventName)
	if not announceLabel then return end

	local text = EventNames[eventName] or eventName:upper() .. "!"
	announceLabel.Text = text
	announceLabel.TextTransparency = 1

	TweenService:Create(announceLabel, TweenInfo.new(0.3), {
		TextTransparency = 0,
		TextStrokeTransparency = 0.5
	}):Play()

	task.delay(2.5, function()
		TweenService:Create(announceLabel, TweenInfo.new(0.5), {
			TextTransparency = 1,
			TextStrokeTransparency = 1
		}):Play()
	end)
end

-- ============================================================================
-- CAMERA OVERLAY EFFECTS (using your CameraOverlay module)
-- ============================================================================
local function startCameraOverlay(vfxName, duration, overlayKey)
	if not CameraOverlay then return nil end

	local particles = getVFXParticles(vfxName)
	if not particles then
		-- Try getting from ScreenParticles subfolder
		if VFXSFolder then
			local screenParticles = VFXSFolder:FindFirstChild("ScreenParticles")
			if screenParticles then
				local folder = screenParticles:FindFirstChild(vfxName)
				if folder then
					particles = folder:GetChildren()
				end
			end
		end
	end

	if not particles or #particles == 0 then
		warn("[ChaosFX] No particles found for:", vfxName)
		return nil
	end

	local overlay = CameraOverlay:Start(particles, duration)
	if overlay and overlayKey then
		ActiveOverlays[overlayKey] = overlay
	end
	return overlay
end

local function stopCameraOverlay(overlayKey)
	local overlay = ActiveOverlays[overlayKey]
	if overlay and overlay.Parent then
		overlay:SetAttribute("Destroy", true)
	end
	ActiveOverlays[overlayKey] = nil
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

	-- Use Meteor Explosion VFX if available
	local explosionVFX = getVFXParticles("Meteor Explosion")
	if explosionVFX then
		local part = Instance.new("Part")
		part.Size = Vector3.new(1, 1, 1)
		part.Position = position
		part.Anchored = true
		part.CanCollide = false
		part.Transparency = 1
		part.Parent = workspace

		for _, emitter in ipairs(explosionVFX) do
			local clone = emitter:Clone()
			clone.Parent = part
			clone.Enabled = true
			task.delay(0.5, function()
				clone.Enabled = false
			end)
		end

		Debris:AddItem(part, 3)
	else
		-- Fallback explosion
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

		TweenService:Create(flash, TweenInfo.new(0.3), {
			Size = Vector3.new(30, 30, 30),
			Transparency = 1
		}):Play()

		Debris:AddItem(flash, 0.5)
	end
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
	-- Screen flash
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

	-- Use Lightning model if available
	local lightningModel = getModel("Lightning")
	if lightningModel then
		local clone = lightningModel:Clone()
		clone:PivotTo(CFrame.new(position + Vector3.new(0, 100, 0)))
		clone.Parent = workspace

		-- Enable any particle effects
		for _, desc in ipairs(clone:GetDescendants()) do
			if desc:IsA("ParticleEmitter") then
				desc.Enabled = true
				task.delay(0.3, function()
					desc.Enabled = false
				end)
			end
		end

		Debris:AddItem(clone, 2)
	else
		-- Fallback bolt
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

		TweenService:Create(bolt, TweenInfo.new(0.2), {
			Transparency = 1
		}):Play()

		Debris:AddItem(bolt, 0.3)
	end

	startScreenShake(1.5, 0.3)
end

-- ============================================================================
-- LIGHTING EFFECTS (Fog, Rain, Storm)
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

	ActiveEffects.fog = { endTime = os.clock() + duration }
end

local function endFog()
	restoreLightingSettings()
	ActiveEffects.fog = nil
end

-- ============================================================================
-- RAIN / ACID RAIN (using your VFX)
-- ============================================================================
local function startRain(intensity, duration, isAcid)
	saveLightingSettings()

	TweenService:Create(Lighting, TweenInfo.new(2), {
		Brightness = 0.7,
		Ambient = Color3.fromRGB(100, 100, 120)
	}):Play()

	-- Use CameraOverlay with rain particles
	local vfxName = isAcid and "Acid Rain" or "Rain"
	startCameraOverlay(vfxName, duration, "rain")

	-- Also try to use GroundHitRain if available
	local groundRain = getVFXParticles("GroundHitRain")
	if groundRain then
		-- Spawn ground rain particles around player
		ActiveEffects.rainLoop = RunService.RenderStepped:Connect(function()
			local char = player.Character
			if not char then return end
			local hrp = char:FindFirstChild("HumanoidRootPart")
			if not hrp then return end

			if math.random() > 0.95 then
				local offset = Vector3.new(math.random(-30, 30), 0, math.random(-30, 30))
				local rayResult = workspace:Raycast(hrp.Position + offset + Vector3.new(0, 50, 0), Vector3.new(0, -100, 0))
				if rayResult then
					local splash = Instance.new("Part")
					splash.Size = Vector3.new(0.5, 0.5, 0.5)
					splash.Position = rayResult.Position
					splash.Anchored = true
					splash.CanCollide = false
					splash.Transparency = 1
					splash.Parent = workspace

					for _, emitter in ipairs(groundRain) do
						local clone = emitter:Clone()
						clone.Parent = splash
						clone:Emit(5)
					end

					Debris:AddItem(splash, 1)
				end
			end
		end)
	end

	ActiveEffects.rain = { endTime = os.clock() + duration }
end

local function endRain()
	stopCameraOverlay("rain")

	if ActiveEffects.rainLoop then
		ActiveEffects.rainLoop:Disconnect()
		ActiveEffects.rainLoop = nil
	end

	restoreLightingSettings()
	ActiveEffects.rain = nil
end

-- ============================================================================
-- BURN SCREEN EFFECT
-- ============================================================================
local function startBurnScreen(duration)
	-- Use BurnScreen or BurningScreen VFX
	startCameraOverlay("BurnScreen", duration, "burn")
	if not ActiveOverlays.burn then
		startCameraOverlay("BurningScreen", duration, "burn")
	end

	ActiveEffects.burn = { endTime = os.clock() + duration }
end

local function endBurnScreen()
	stopCameraOverlay("burn")
	ActiveEffects.burn = nil
end

-- ============================================================================
-- WIND EFFECTS
-- ============================================================================
local WindConnection = nil

local function startWind(direction, force, duration)
	if WindConnection then
		WindConnection:Disconnect()
	end

	-- Use Wind Gusts VFX if available
	startCameraOverlay("Wind Gusts", duration, "wind")

	local windGui = Instance.new("Frame")
	windGui.Name = "WindEffect"
	windGui.Size = UDim2.fromScale(1, 1)
	windGui.BackgroundTransparency = 1
	windGui.Parent = gui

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

	ActiveEffects.wind = { gui = windGui, endTime = os.clock() + duration }
end

local function endWind()
	if WindConnection then
		WindConnection:Disconnect()
		WindConnection = nil
	end

	stopCameraOverlay("wind")

	if ActiveEffects.wind and ActiveEffects.wind.gui then
		ActiveEffects.wind.gui:Destroy()
	end
	ActiveEffects.wind = nil
end

-- ============================================================================
-- GRAVITY INDICATOR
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

	-- Use Low Gravity Ground VFX if not heavy
	if not heavy then
		startCameraOverlay("Low Gravity Ground", duration, "gravity")
	end

	ActiveEffects.gravity = { indicator = indicator, endTime = os.clock() + duration }
end

local function hideGravityIndicator()
	if ActiveEffects.gravity and ActiveEffects.gravity.indicator then
		ActiveEffects.gravity.indicator:Destroy()
	end
	stopCameraOverlay("gravity")
	ActiveEffects.gravity = nil
end

-- ============================================================================
-- ZONE SHRINK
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

	-- Use Safe Zone Edge VFX if available
	local safeZoneVFX = getModel("Safe Zone Edge")
	local zonePart

	if safeZoneVFX then
		zonePart = safeZoneVFX:Clone()
		zonePart:PivotTo(CFrame.new(center))
		zonePart.Parent = workspace
	else
		zonePart = Instance.new("Part")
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
	end

	ActiveEffects.zone = { part = zonePart, data = ZoneShrinkData }

	-- Also use Storm Wall FX around edges
	startCameraOverlay("Storm Wall FX", duration, "stormwall")

	ZoneConnection = RunService.RenderStepped:Connect(function()
		if not ZoneShrinkData then return end

		local elapsed = os.clock() - ZoneShrinkData.startTime
		local progress = math.min(1, elapsed / ZoneShrinkData.duration)
		local currentRadius = ZoneShrinkData.startRadius - (ZoneShrinkData.startRadius - ZoneShrinkData.endRadius) * progress

		if zonePart and zonePart.Parent and zonePart:IsA("Part") then
			zonePart.Size = Vector3.new(5, currentRadius * 2, currentRadius * 2)
		end

		-- Red vignette when outside
		local char = player.Character
		if char then
			local hrp = char:FindFirstChild("HumanoidRootPart")
			if hrp then
				local dist = (Vector3.new(hrp.Position.X, 0, hrp.Position.Z) - Vector3.new(center.X, 0, center.Z)).Magnitude
				if dist > currentRadius then
					startCameraOverlay("ScreenDistortionGlow", 1, "zonedamage")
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

	stopCameraOverlay("stormwall")
	stopCameraOverlay("zonedamage")
	ActiveEffects.zone = nil
end

-- ============================================================================
-- LAVA / VOLCANIC
-- ============================================================================
local function startLava()
	-- Use Volcanic Eruption VFX
	startCameraOverlay("Volcanic Eruption", 999, "lava")

	local tint = Instance.new("Frame")
	tint.Name = "LavaTint"
	tint.Size = UDim2.fromScale(1, 1)
	tint.BackgroundColor3 = Color3.fromRGB(255, 100, 0)
	tint.BackgroundTransparency = 0.9
	tint.BorderSizePixel = 0
	tint.Parent = gui

	ActiveEffects.lava = { tint = tint }
end

local function endLava()
	stopCameraOverlay("lava")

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

	-- Use Slippery Ground VFX
	startCameraOverlay("Slippery Ground", duration, "slippery")

	ActiveEffects.slippery = { indicator = indicator, endTime = os.clock() + duration }
end

local function hideSlipperyIndicator()
	if ActiveEffects.slippery and ActiveEffects.slippery.indicator then
		ActiveEffects.slippery.indicator:Destroy()
	end
	stopCameraOverlay("slippery")
	ActiveEffects.slippery = nil
end

-- ============================================================================
-- EARTHQUAKE
-- ============================================================================
local function startEarthquake(intensity, duration)
	startScreenShake(intensity, duration)
	startCameraOverlay("Earthquake", duration, "earthquake")

	-- Use ScreenDistortionGlow for visual effect
	startCameraOverlay("ScreenDistortionGlow", duration, "quakedistort")
end

local function endEarthquake()
	stopScreenShake()
	stopCameraOverlay("earthquake")
	stopCameraOverlay("quakedistort")
end

-- ============================================================================
-- STORM
-- ============================================================================
local function startStorm(duration)
	saveLightingSettings()

	TweenService:Create(Lighting, TweenInfo.new(2), {
		Brightness = 0.3,
		Ambient = Color3.fromRGB(50, 50, 70),
		FogEnd = 300,
		FogColor = Color3.fromRGB(80, 80, 100)
	}):Play()

	startCameraOverlay("Storm Visuals", duration, "storm")

	-- Spawn dark clouds model
	local darkClouds = getModel("DarkClouds")
	if darkClouds then
		local clone = darkClouds:Clone()
		clone.Parent = workspace
		ActiveEffects.stormClouds = clone
	end

	ActiveEffects.storm = { endTime = os.clock() + duration }
end

local function endStorm()
	restoreLightingSettings()
	stopCameraOverlay("storm")

	if ActiveEffects.stormClouds then
		ActiveEffects.stormClouds:Destroy()
		ActiveEffects.stormClouds = nil
	end

	ActiveEffects.storm = nil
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
	endBurnScreen()
	endEarthquake()
	endStorm()
	restoreLightingSettings()

	-- Stop all camera overlays
	for key, _ in pairs(ActiveOverlays) do
		stopCameraOverlay(key)
	end
	ActiveOverlays = {}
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
		startEarthquake(data.intensity or 3, data.duration or 5)

	elseif event == "EarthquakeEnd" then
		endEarthquake()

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
		startRain(data.intensity or 0.8, data.duration or 20, false)

	elseif event == "RainEnd" then
		endRain()

	elseif event == "AcidRainStart" then
		showAnnouncement("AcidRain")
		startRain(data.intensity or 0.8, data.duration or 20, true)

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

	-- Burn events
	elseif event == "BurnStart" then
		showAnnouncement("Burn")
		startBurnScreen(data.duration or 10)

	elseif event == "BurnEnd" then
		endBurnScreen()

	-- Storm events
	elseif event == "StormStart" then
		showAnnouncement("Storm")
		startStorm(data.duration or 30)

	elseif event == "StormEnd" then
		endStorm()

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

print("[ChaosFX] Initialized - Using Chaos folder assets")
