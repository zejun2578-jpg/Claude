--!nocheck
-- ServerScriptService/Modules/ChaosService.lua
-- ============================================================================
-- CHAOS SERVICE
-- Manages chaos/disaster events during rounds
-- Syncs with RoundSystem via GameOn value
-- ============================================================================

local ChaosService = {}

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local RunService = game:GetService("RunService")

-- ============================================================================
-- REMOTES SETUP
-- ============================================================================
local Remotes = ReplicatedStorage:FindFirstChild("Remotes")
if not Remotes then
	Remotes = Instance.new("Folder")
	Remotes.Name = "Remotes"
	Remotes.Parent = ReplicatedStorage
end

local ChaosEvent = Remotes:FindFirstChild("ChaosEvent")
if not ChaosEvent then
	ChaosEvent = Instance.new("RemoteEvent")
	ChaosEvent.Name = "ChaosEvent"
	ChaosEvent.Parent = Remotes
end

-- ============================================================================
-- ROUND SYSTEM SETTINGS
-- ============================================================================
local RS = ReplicatedStorage:FindFirstChild("RoundSystemSettings")
local GameOn = RS and RS:FindFirstChild("GameOn")

-- ============================================================================
-- CHAOS SETTINGS
-- ============================================================================
local Config = {
	-- How often to trigger events (in seconds)
	EventInterval = { Min = 8, Max = 20 },

	-- Warning time before event hits (seconds)
	WarningTime = 2,

	-- Maximum concurrent events
	MaxConcurrentEvents = 2,

	-- Event weights (higher = more likely)
	EventWeights = {
		Meteor = 15,
		Lightning = 20,
		Earthquake = 10,
		Wind = 12,
		Fog = 8,
		HeavyGravity = 6,
		LowGravity = 8,
		Rain = 15,
		Slippery = 5,
		Lava = 3,
		ZoneShrink = 2,
	},

	-- Event-specific settings
	Meteor = {
		Count = { Min = 3, Max = 8 },
		Damage = 50,
		Radius = 15,
		SpawnHeight = 200,
		FallSpeed = 80,
	},

	Lightning = {
		Count = { Min = 2, Max = 5 },
		Damage = 35,
		Radius = 8,
		WarningDuration = 1.5,
	},

	Earthquake = {
		Duration = 5,
		Intensity = 3,
		DamagePerSecond = 5,
	},

	Wind = {
		Duration = 8,
		Force = 50,
		Direction = nil, -- Random each time
	},

	Fog = {
		Duration = 15,
		Density = 0.8,
	},

	HeavyGravity = {
		Duration = 10,
		Multiplier = 2.5,
	},

	LowGravity = {
		Duration = 12,
		Multiplier = 0.3,
	},

	Rain = {
		Duration = 20,
		Intensity = 0.8,
	},

	Slippery = {
		Duration = 15,
		Friction = 0.05,
	},

	Lava = {
		RiseSpeed = 2,
		MaxHeight = 30,
		DamagePerSecond = 20,
	},

	ZoneShrink = {
		ShrinkTime = 60,
		DamageOutside = 10,
		MinRadius = 30,
	},
}

-- ============================================================================
-- STATE
-- ============================================================================
local ActiveEvents = {}
local EventQueue = {}
local Running = false
local MainLoop = nil
local CurrentZone = nil
local OriginalGravity = workspace.Gravity

-- ============================================================================
-- UTILITY FUNCTIONS
-- ============================================================================
local function isGameOn()
	return GameOn and GameOn.Value == true
end

local function getAlivePlayers()
	local alive = {}
	for _, plr in ipairs(Players:GetPlayers()) do
		local char = plr.Character
		if char then
			local hum = char:FindFirstChildOfClass("Humanoid")
			if hum and hum.Health > 0 then
				table.insert(alive, plr)
			end
		end
	end
	return alive
end

local function getRandomPosition()
	-- Get position near a random player
	local alive = getAlivePlayers()
	if #alive == 0 then return Vector3.new(0, 50, 0) end

	local target = alive[math.random(1, #alive)]
	local char = target.Character
	if not char then return Vector3.new(0, 50, 0) end

	local hrp = char:FindFirstChild("HumanoidRootPart")
	if not hrp then return Vector3.new(0, 50, 0) end

	-- Random offset within 50 studs
	local offset = Vector3.new(
		math.random(-50, 50),
		0,
		math.random(-50, 50)
	)

	return hrp.Position + offset
end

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
			minBound = Vector3.new(math.min(minBound.X, pos.X), math.min(minBound.Y, pos.Y), math.min(minBound.Z, pos.Z))
			maxBound = Vector3.new(math.max(maxBound.X, pos.X), math.max(maxBound.Y, pos.Y), math.max(maxBound.Z, pos.Z))
		end
	end

	if not foundParts then return Vector3.new(0, 50, 0), 100 end

	local center = (minBound + maxBound) / 2
	local radius = (maxBound - minBound).Magnitude / 2

	return center, radius
end

local function selectRandomEvent()
	local totalWeight = 0
	for _, weight in pairs(Config.EventWeights) do
		totalWeight = totalWeight + weight
	end

	local roll = math.random() * totalWeight
	local cumulative = 0

	for eventName, weight in pairs(Config.EventWeights) do
		cumulative = cumulative + weight
		if roll <= cumulative then
			return eventName
		end
	end

	return "Lightning" -- Fallback
end

local function fireToAllClients(data)
	for _, plr in ipairs(Players:GetPlayers()) do
		ChaosEvent:FireClient(plr, data)
	end
end

-- ============================================================================
-- EVENT IMPLEMENTATIONS
-- ============================================================================

-- METEOR SHOWER
function ChaosService.SpawnMeteor()
	if not isGameOn() then return end

	local config = Config.Meteor
	local count = math.random(config.Count.Min, config.Count.Max)

	-- Announce to clients
	fireToAllClients({
		event = "MeteorWarning",
		count = count,
	})

	task.wait(Config.WarningTime)

	for i = 1, count do
		if not isGameOn() then break end

		local targetPos = getRandomPosition()
		local spawnPos = targetPos + Vector3.new(0, config.SpawnHeight, 0)

		-- Create meteor
		local meteor = Instance.new("Part")
		meteor.Name = "Meteor"
		meteor.Shape = Enum.PartType.Ball
		meteor.Size = Vector3.new(8, 8, 8)
		meteor.Position = spawnPos
		meteor.Anchored = false
		meteor.CanCollide = true
		meteor.BrickColor = BrickColor.new("Bright orange")
		meteor.Material = Enum.Material.Neon
		meteor.Parent = workspace

		-- Fire trail
		local fire = Instance.new("Fire")
		fire.Size = 10
		fire.Heat = 15
		fire.Parent = meteor

		-- Point light
		local light = Instance.new("PointLight")
		light.Brightness = 2
		light.Range = 20
		light.Color = Color3.fromRGB(255, 100, 0)
		light.Parent = meteor

		-- Apply downward velocity
		meteor.AssemblyLinearVelocity = Vector3.new(0, -config.FallSpeed, 0)

		-- Tell clients
		fireToAllClients({
			event = "MeteorSpawn",
			position = spawnPos,
			targetPosition = targetPos,
		})

		-- Handle impact
		local connection
		connection = meteor.Touched:Connect(function(hit)
			if hit == meteor then return end
			if hit:IsA("BasePart") and hit.Parent ~= meteor then
				connection:Disconnect()

				local impactPos = meteor.Position

				-- Explosion effect
				local explosion = Instance.new("Explosion")
				explosion.Position = impactPos
				explosion.BlastRadius = config.Radius
				explosion.BlastPressure = 0
				explosion.DestroyJointRadiusPercent = 0
				explosion.Parent = workspace

				-- Damage nearby players
				for _, plr in ipairs(getAlivePlayers()) do
					local char = plr.Character
					if char then
						local hrp = char:FindFirstChild("HumanoidRootPart")
						local hum = char:FindFirstChildOfClass("Humanoid")
						if hrp and hum then
							local dist = (hrp.Position - impactPos).Magnitude
							if dist <= config.Radius then
								local damage = config.Damage * (1 - dist / config.Radius)
								hum:TakeDamage(damage)
							end
						end
					end
				end

				-- Tell clients
				fireToAllClients({
					event = "MeteorImpact",
					position = impactPos,
				})

				meteor:Destroy()
			end
		end)

		Debris:AddItem(meteor, 10)

		task.wait(math.random(3, 8) / 10)
	end
end

-- LIGHTNING STRIKE
function ChaosService.SpawnLightning()
	if not isGameOn() then return end

	local config = Config.Lightning
	local count = math.random(config.Count.Min, config.Count.Max)

	for i = 1, count do
		if not isGameOn() then break end

		local targetPos = getRandomPosition()

		-- Warning indicator to clients
		fireToAllClients({
			event = "LightningWarning",
			position = targetPos,
			duration = config.WarningDuration,
		})

		task.wait(config.WarningDuration)

		if not isGameOn() then break end

		-- Strike!
		fireToAllClients({
			event = "LightningStrike",
			position = targetPos,
		})

		-- Damage players in radius
		for _, plr in ipairs(getAlivePlayers()) do
			local char = plr.Character
			if char then
				local hrp = char:FindFirstChild("HumanoidRootPart")
				local hum = char:FindFirstChildOfClass("Humanoid")
				if hrp and hum then
					local dist = (Vector3.new(hrp.Position.X, 0, hrp.Position.Z) - Vector3.new(targetPos.X, 0, targetPos.Z)).Magnitude
					if dist <= config.Radius then
						hum:TakeDamage(config.Damage)
					end
				end
			end
		end

		task.wait(math.random(10, 20) / 10)
	end
end

-- EARTHQUAKE
function ChaosService.SpawnEarthquake()
	if not isGameOn() then return end

	local config = Config.Earthquake

	fireToAllClients({
		event = "EarthquakeStart",
		duration = config.Duration,
		intensity = config.Intensity,
	})

	local startTime = os.clock()
	while os.clock() - startTime < config.Duration and isGameOn() do
		-- Damage players on ground
		for _, plr in ipairs(getAlivePlayers()) do
			local char = plr.Character
			if char then
				local hum = char:FindFirstChildOfClass("Humanoid")
				if hum and hum.FloorMaterial ~= Enum.Material.Air then
					hum:TakeDamage(config.DamagePerSecond * 0.5)
				end
			end
		end
		task.wait(0.5)
	end

	fireToAllClients({
		event = "EarthquakeEnd",
	})
end

-- WIND
function ChaosService.SpawnWind()
	if not isGameOn() then return end

	local config = Config.Wind
	local direction = Vector3.new(math.random(-1, 1), 0, math.random(-1, 1)).Unit

	fireToAllClients({
		event = "WindStart",
		duration = config.Duration,
		direction = direction,
		force = config.Force,
	})

	local startTime = os.clock()
	while os.clock() - startTime < config.Duration and isGameOn() do
		for _, plr in ipairs(getAlivePlayers()) do
			local char = plr.Character
			if char then
				local hrp = char:FindFirstChild("HumanoidRootPart")
				if hrp then
					-- Apply force
					local bodyForce = hrp:FindFirstChild("WindForce")
					if not bodyForce then
						bodyForce = Instance.new("BodyForce")
						bodyForce.Name = "WindForce"
						bodyForce.Parent = hrp
					end
					bodyForce.Force = direction * config.Force * hrp.AssemblyMass
				end
			end
		end
		task.wait(0.1)
	end

	-- Cleanup wind forces
	for _, plr in ipairs(Players:GetPlayers()) do
		local char = plr.Character
		if char then
			local hrp = char:FindFirstChild("HumanoidRootPart")
			if hrp then
				local force = hrp:FindFirstChild("WindForce")
				if force then force:Destroy() end
			end
		end
	end

	fireToAllClients({
		event = "WindEnd",
	})
end

-- FOG
function ChaosService.SpawnFog()
	if not isGameOn() then return end

	local config = Config.Fog

	fireToAllClients({
		event = "FogStart",
		duration = config.Duration,
		density = config.Density,
	})

	task.wait(config.Duration)

	if isGameOn() then
		fireToAllClients({
			event = "FogEnd",
		})
	end
end

-- HEAVY GRAVITY
function ChaosService.SpawnHeavyGravity()
	if not isGameOn() then return end

	local config = Config.HeavyGravity

	OriginalGravity = workspace.Gravity
	workspace.Gravity = OriginalGravity * config.Multiplier

	fireToAllClients({
		event = "GravityChange",
		multiplier = config.Multiplier,
		duration = config.Duration,
		heavy = true,
	})

	task.wait(config.Duration)

	workspace.Gravity = OriginalGravity

	fireToAllClients({
		event = "GravityNormal",
	})
end

-- LOW GRAVITY
function ChaosService.SpawnLowGravity()
	if not isGameOn() then return end

	local config = Config.LowGravity

	OriginalGravity = workspace.Gravity
	workspace.Gravity = OriginalGravity * config.Multiplier

	fireToAllClients({
		event = "GravityChange",
		multiplier = config.Multiplier,
		duration = config.Duration,
		heavy = false,
	})

	task.wait(config.Duration)

	workspace.Gravity = OriginalGravity

	fireToAllClients({
		event = "GravityNormal",
	})
end

-- RAIN
function ChaosService.SpawnRain()
	if not isGameOn() then return end

	local config = Config.Rain

	fireToAllClients({
		event = "RainStart",
		duration = config.Duration,
		intensity = config.Intensity,
	})

	task.wait(config.Duration)

	if isGameOn() then
		fireToAllClients({
			event = "RainEnd",
		})
	end
end

-- SLIPPERY SURFACES
function ChaosService.SpawnSlippery()
	if not isGameOn() then return end

	local config = Config.Slippery
	local mapsFolder = workspace:FindFirstChild("Maps")
	if not mapsFolder then return end

	local originalMaterials = {}

	-- Make all parts slippery
	for _, part in ipairs(mapsFolder:GetDescendants()) do
		if part:IsA("BasePart") then
			originalMaterials[part] = {
				material = part.Material,
				friction = part.CustomPhysicalProperties and part.CustomPhysicalProperties.Friction or 0.3
			}

			local props = PhysicalProperties.new(
				0.7, -- Density
				config.Friction, -- Friction
				0.5, -- Elasticity
				1, -- FrictionWeight
				1  -- ElasticityWeight
			)
			part.CustomPhysicalProperties = props
		end
	end

	fireToAllClients({
		event = "SlipperyStart",
		duration = config.Duration,
	})

	task.wait(config.Duration)

	-- Restore original materials
	for part, data in pairs(originalMaterials) do
		if part and part.Parent then
			part.CustomPhysicalProperties = nil
		end
	end

	fireToAllClients({
		event = "SlipperyEnd",
	})
end

-- RISING LAVA
function ChaosService.SpawnLava()
	if not isGameOn() then return end

	local config = Config.Lava
	local mapCenter, mapRadius = getMapCenter()

	-- Create lava plane
	local lava = Instance.new("Part")
	lava.Name = "RisingLava"
	lava.Size = Vector3.new(mapRadius * 3, 2, mapRadius * 3)
	lava.Position = Vector3.new(mapCenter.X, mapCenter.Y - 50, mapCenter.Z)
	lava.Anchored = true
	lava.CanCollide = false
	lava.BrickColor = BrickColor.new("Bright orange")
	lava.Material = Enum.Material.Neon
	lava.Transparency = 0.3
	lava.Parent = workspace

	fireToAllClients({
		event = "LavaStart",
		position = lava.Position,
	})

	local targetY = mapCenter.Y + config.MaxHeight

	while lava and lava.Parent and lava.Position.Y < targetY and isGameOn() do
		lava.Position = lava.Position + Vector3.new(0, config.RiseSpeed * 0.1, 0)

		-- Damage players in lava
		for _, plr in ipairs(getAlivePlayers()) do
			local char = plr.Character
			if char then
				local hrp = char:FindFirstChild("HumanoidRootPart")
				local hum = char:FindFirstChildOfClass("Humanoid")
				if hrp and hum and hrp.Position.Y < lava.Position.Y + 1 then
					hum:TakeDamage(config.DamagePerSecond * 0.1)
				end
			end
		end

		task.wait(0.1)
	end

	if lava and lava.Parent then
		fireToAllClients({
			event = "LavaEnd",
		})

		-- Slowly lower and remove
		for i = 1, 20 do
			if lava and lava.Parent then
				lava.Position = lava.Position - Vector3.new(0, 5, 0)
				lava.Transparency = lava.Transparency + 0.035
			end
			task.wait(0.1)
		end

		if lava and lava.Parent then
			lava:Destroy()
		end
	end
end

-- ZONE SHRINK (Battle Royale style)
function ChaosService.SpawnZoneShrink()
	if not isGameOn() then return end
	if CurrentZone then return end -- Only one at a time

	local config = Config.ZoneShrink
	local mapCenter, mapRadius = getMapCenter()

	local startRadius = mapRadius * 1.5
	local endRadius = config.MinRadius

	-- Create zone cylinder (visual only)
	CurrentZone = {
		center = mapCenter,
		radius = startRadius,
	}

	fireToAllClients({
		event = "ZoneShrinkStart",
		center = mapCenter,
		startRadius = startRadius,
		endRadius = endRadius,
		duration = config.ShrinkTime,
	})

	local startTime = os.clock()
	while os.clock() - startTime < config.ShrinkTime and isGameOn() do
		local progress = (os.clock() - startTime) / config.ShrinkTime
		CurrentZone.radius = startRadius - (startRadius - endRadius) * progress

		-- Damage players outside zone
		for _, plr in ipairs(getAlivePlayers()) do
			local char = plr.Character
			if char then
				local hrp = char:FindFirstChild("HumanoidRootPart")
				local hum = char:FindFirstChildOfClass("Humanoid")
				if hrp and hum then
					local dist = (Vector3.new(hrp.Position.X, 0, hrp.Position.Z) - Vector3.new(mapCenter.X, 0, mapCenter.Z)).Magnitude
					if dist > CurrentZone.radius then
						hum:TakeDamage(config.DamageOutside * 0.5)
					end
				end
			end
		end

		task.wait(0.5)
	end

	CurrentZone = nil

	fireToAllClients({
		event = "ZoneShrinkEnd",
	})
end

-- ============================================================================
-- EVENT DISPATCHER
-- ============================================================================
local EventFunctions = {
	Meteor = ChaosService.SpawnMeteor,
	Lightning = ChaosService.SpawnLightning,
	Earthquake = ChaosService.SpawnEarthquake,
	Wind = ChaosService.SpawnWind,
	Fog = ChaosService.SpawnFog,
	HeavyGravity = ChaosService.SpawnHeavyGravity,
	LowGravity = ChaosService.SpawnLowGravity,
	Rain = ChaosService.SpawnRain,
	Slippery = ChaosService.SpawnSlippery,
	Lava = ChaosService.SpawnLava,
	ZoneShrink = ChaosService.SpawnZoneShrink,
}

local function runEvent(eventName)
	if #ActiveEvents >= Config.MaxConcurrentEvents then return end

	local fn = EventFunctions[eventName]
	if not fn then return end

	table.insert(ActiveEvents, eventName)

	-- Announce event
	fireToAllClients({
		event = "Announce",
		eventName = eventName,
	})

	task.spawn(function()
		local ok, err = pcall(fn)
		if not ok then
			warn("[ChaosService] Event error:", eventName, err)
		end

		-- Remove from active
		for i, name in ipairs(ActiveEvents) do
			if name == eventName then
				table.remove(ActiveEvents, i)
				break
			end
		end
	end)
end

-- ============================================================================
-- MAIN LOOP
-- ============================================================================
local function chaosLoop()
	while Running do
		if isGameOn() then
			local eventName = selectRandomEvent()
			runEvent(eventName)
		end

		local interval = math.random(Config.EventInterval.Min, Config.EventInterval.Max)
		task.wait(interval)
	end
end

-- ============================================================================
-- PUBLIC API
-- ============================================================================
function ChaosService.Start()
	if Running then return end
	Running = true

	-- Wait for RoundSystemSettings
	RS = ReplicatedStorage:WaitForChild("RoundSystemSettings", 10)
	if RS then
		GameOn = RS:WaitForChild("GameOn", 5)
	end

	MainLoop = task.spawn(chaosLoop)
	print("[ChaosService] Started")
end

function ChaosService.Stop()
	Running = false

	-- Cleanup any active effects
	workspace.Gravity = OriginalGravity
	CurrentZone = nil
	ActiveEvents = {}

	-- Tell clients to cleanup
	fireToAllClients({
		event = "Cleanup",
	})

	print("[ChaosService] Stopped")
end

function ChaosService.TriggerEvent(eventName)
	if EventFunctions[eventName] then
		runEvent(eventName)
	else
		warn("[ChaosService] Unknown event:", eventName)
	end
end

function ChaosService.SetEventWeight(eventName, weight)
	if Config.EventWeights[eventName] ~= nil then
		Config.EventWeights[eventName] = weight
	end
end

function ChaosService.SetEventInterval(min, max)
	Config.EventInterval.Min = min
	Config.EventInterval.Max = max
end

function ChaosService.GetActiveEvents()
	return ActiveEvents
end

function ChaosService.IsRunning()
	return Running
end

-- ============================================================================
-- INITIALIZATION
-- ============================================================================

-- Auto-start when game begins
task.spawn(function()
	RS = ReplicatedStorage:WaitForChild("RoundSystemSettings", 30)
	if RS then
		GameOn = RS:WaitForChild("GameOn", 10)
		if GameOn then
			-- Start chaos service
			ChaosService.Start()
		end
	end
end)

return ChaosService
