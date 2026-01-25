--!nocheck
-- ServerScriptService/ChaosSystem.server.lua
-- ============================================================================
-- ULTIMATE CHAOS SYSTEM v2.0 (Server)
-- 30+ Unique Chaos Events with full VFX support
-- ============================================================================

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local RunService = game:GetService("RunService")
local Debris = game:GetService("Debris")
local CollectionService = game:GetService("CollectionService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")
local PhysicsService = game:GetService("PhysicsService")

-- ---------------------------------------------------------------------------
-- Configuration
-- ---------------------------------------------------------------------------
local CONFIG = {
	MIN_COOLDOWN = 12,
	MAX_COOLDOWN = 22,
	ANNOUNCE_DURATION = 2.5,
	DEBUG_MODE = false,
}

-- ---------------------------------------------------------------------------
-- Remotes Setup
-- ---------------------------------------------------------------------------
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

local ChaosControl = Remotes:FindFirstChild("ChaosControl")
if not ChaosControl then
	ChaosControl = Instance.new("BindableFunction")
	ChaosControl.Name = "ChaosControl"
	ChaosControl.Parent = Remotes
end

-- ---------------------------------------------------------------------------
-- Round System Hook
-- ---------------------------------------------------------------------------
local RS = ReplicatedStorage:FindFirstChild("RoundSystemSettings")
local GameOn = RS and RS:FindFirstChild("GameOn")

-- ---------------------------------------------------------------------------
-- Chaos Assets References
-- ---------------------------------------------------------------------------
local ChaosFolder = ReplicatedStorage:FindFirstChild("Chaos")
local ChaosVFX = ChaosFolder and ChaosFolder:FindFirstChild("VFX")
local ChaosModels = ChaosFolder and ChaosFolder:FindFirstChild("Models")

-- Runtime folder for spawned objects
local ChaosRuntime = Workspace:FindFirstChild("ChaosRuntime")
if not ChaosRuntime then
	ChaosRuntime = Instance.new("Folder")
	ChaosRuntime.Name = "ChaosRuntime"
	ChaosRuntime.Parent = Workspace
end

-- ---------------------------------------------------------------------------
-- Utility Functions
-- ---------------------------------------------------------------------------
local function debugPrint(...)
	if CONFIG.DEBUG_MODE then
		print("[ChaosSystem]", ...)
	end
end

local function getHRP(plr)
	local c = plr.Character
	return c and c:FindFirstChild("HumanoidRootPart")
end

local function getHumanoid(plr)
	local c = plr.Character
	return c and c:FindFirstChildOfClass("Humanoid")
end

local function getAlivePlayers()
	local list = {}
	for _, p in ipairs(Players:GetPlayers()) do
		local hrp = getHRP(p)
		local hum = getHumanoid(p)
		if hrp and hum and hum.Health > 0 then
			list[#list + 1] = p
		end
	end
	return list
end

local function getRandomPlayer()
	local alive = getAlivePlayers()
	if #alive == 0 then return nil end
	return alive[math.random(1, #alive)]
end

local function avgCenter(playersList)
	local sum = Vector3.zero
	local n = 0
	for _, p in ipairs(playersList) do
		local hrp = getHRP(p)
		if hrp then
			sum += hrp.Position
			n += 1
		end
	end
	if n <= 0 then
		return Vector3.new(0, 10, 0)
	end
	return sum / n
end

local function raycastDown(origin, maxDist, ignore)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore or {}
	params.IgnoreWater = true
	local result = Workspace:Raycast(origin, Vector3.new(0, -(maxDist or 500), 0), params)
	return result
end

local function clearRuntime()
	for _, child in ipairs(ChaosRuntime:GetChildren()) do
		child:Destroy()
	end
end

local function cloneVFX(folderName, childName)
	if not ChaosVFX then return nil end
	local folder = ChaosVFX:FindFirstChild(folderName)
	if not folder then return nil end
	local obj = folder:FindFirstChild(childName)
	if not obj then return nil end
	return obj:Clone()
end

local function cloneModel(modelName)
	if not ChaosModels then return nil end
	local obj = ChaosModels:FindFirstChild(modelName)
	if not obj then return nil end
	return obj:Clone()
end

-- ---------------------------------------------------------------------------
-- Client Communication
-- ---------------------------------------------------------------------------
local function announce(title, subtitle, duration, color)
	ChaosEvent:FireAllClients({
		event = "Announce",
		title = title,
		subtitle = subtitle or "",
		duration = duration or CONFIG.ANNOUNCE_DURATION,
		color = color or Color3.fromRGB(255, 100, 100)
	})
end

local function countdown(text, seconds)
	ChaosEvent:FireAllClients({
		event = "Countdown",
		text = text,
		seconds = seconds
	})
end

local function clientEffect(effectName, data)
	data = data or {}
	data.event = effectName
	ChaosEvent:FireAllClients(data)
end

local function clientEffectPlayer(player, effectName, data)
	data = data or {}
	data.event = effectName
	ChaosEvent:FireClient(player, data)
end

local function cleanupEffects()
	ChaosEvent:FireAllClients({ event = "Cleanup" })
	clearRuntime()
end

-- ---------------------------------------------------------------------------
-- Damage Helpers
-- ---------------------------------------------------------------------------
local function damagePlayersInRadius(center, radius, damage)
	for _, p in ipairs(getAlivePlayers()) do
		local hrp = getHRP(p)
		local hum = getHumanoid(p)
		if hrp and hum and (hrp.Position - center).Magnitude <= radius then
			hum:TakeDamage(damage)
		end
	end
end

local function damageAllPlayers(damage)
	for _, p in ipairs(getAlivePlayers()) do
		local hum = getHumanoid(p)
		if hum then
			hum:TakeDamage(damage)
		end
	end
end

local function applyImpulseInRadius(center, radius, force)
	for _, p in ipairs(getAlivePlayers()) do
		local hrp = getHRP(p)
		if hrp and (hrp.Position - center).Magnitude <= radius then
			local dir = (hrp.Position - center).Unit
			hrp:ApplyImpulse(dir * force)
		end
	end
end

-- ---------------------------------------------------------------------------
-- Tagged Destruction (only affects parts with "Destructible" tag)
-- ---------------------------------------------------------------------------
local function applyDestruction(center, radius, impulse)
	for _, part in ipairs(CollectionService:GetTagged("Destructible")) do
		if part:IsA("BasePart") and part:IsDescendantOf(Workspace) then
			local dist = (part.Position - center).Magnitude
			if dist <= radius then
				part.Anchored = false
				local dir = (part.Position - center).Unit
				part:ApplyImpulse(dir * part.AssemblyMass * impulse + Vector3.new(0, part.AssemblyMass * impulse * 0.3, 0))
			end
		end
	end
end

-- ===========================================================================
-- CHAOS EVENTS (30+ Unique Events)
-- ===========================================================================

-- ---------------------------------------------------------------------------
-- 1. METEOR SHOWER - Meteors rain from the sky
-- ---------------------------------------------------------------------------
local function event_MeteorShower(center, duration)
	duration = duration or 12
	announce("METEOR SHOWER", "Watch the skies!", 2, Color3.fromRGB(255, 100, 50))
	clientEffect("MeteorShowerStart", { duration = duration })

	local endTime = os.clock() + duration
	while os.clock() < endTime do
		local players = getAlivePlayers()
		if #players == 0 then break end

		-- Target random player or area near center
		local target = players[math.random(1, #players)]
		local hrp = getHRP(target)
		local hitPos = hrp and hrp.Position or center
		hitPos = hitPos + Vector3.new(math.random(-15, 15), 0, math.random(-15, 15))

		-- Warning marker
		clientEffect("MeteorWarning", { position = hitPos, eta = 1.2 })
		task.wait(1.0)

		-- Spawn meteor
		local spawnPos = hitPos + Vector3.new(math.random(-8, 8), 150, math.random(-8, 8))
		local meteor = Instance.new("Part")
		meteor.Name = "ChaosMeteor"
		meteor.Shape = Enum.PartType.Ball
		meteor.Size = Vector3.new(math.random(4, 8), math.random(4, 8), math.random(4, 8))
		meteor.Material = Enum.Material.Slate
		meteor.Color = Color3.fromRGB(80, 50, 40)
		meteor.CanCollide = true
		meteor.Anchored = false
		meteor.CFrame = CFrame.new(spawnPos)
		meteor.Parent = ChaosRuntime
		meteor:SetNetworkOwner(nil)

		-- Fire trail
		local fire = Instance.new("Fire")
		fire.Size = 8
		fire.Heat = 15
		fire.Color = Color3.fromRGB(255, 150, 50)
		fire.Parent = meteor

		-- Velocity
		local bv = Instance.new("BodyVelocity")
		bv.MaxForce = Vector3.new(1e9, 1e9, 1e9)
		bv.Velocity = Vector3.new(math.random(-10, 10), -180, math.random(-10, 10))
		bv.Parent = meteor
		Debris:AddItem(bv, 2)

		-- Impact detection
		local impacted = false
		local conn
		conn = meteor.Touched:Connect(function(hit)
			if impacted then return end
			if hit:IsDescendantOf(ChaosRuntime) then return end
			impacted = true
			if conn then conn:Disconnect() end

			local pos = meteor.Position
			clientEffect("MeteorImpact", { position = pos })

			-- Explosion visual
			local ex = Instance.new("Explosion")
			ex.Position = pos
			ex.BlastRadius = 18
			ex.BlastPressure = 0
			ex.DestroyJointRadiusPercent = 0
			ex.Parent = Workspace

			damagePlayersInRadius(pos, 20, 40)
			applyDestruction(pos, 28, 120)
			meteor:Destroy()
		end)

		Debris:AddItem(meteor, 5)
		task.wait(math.random(8, 15) / 10)
	end

	clientEffect("MeteorShowerEnd")
end

-- ---------------------------------------------------------------------------
-- 2. LIGHTNING FURY - Lightning strikes chase players
-- ---------------------------------------------------------------------------
local function event_LightningFury(center, duration)
	duration = duration or 14
	announce("LIGHTNING FURY", "Dodge the strikes!", 2, Color3.fromRGB(200, 220, 255))
	clientEffect("LightningStart", { duration = duration })

	local endTime = os.clock() + duration
	while os.clock() < endTime do
		countdown("Lightning stops in", math.floor(endTime - os.clock()))

		local players = getAlivePlayers()
		if #players == 0 then break end

		local target = players[math.random(1, #players)]
		local hrp = getHRP(target)
		local pos = hrp and hrp.Position or center

		-- Warning
		clientEffect("LightningWarning", { position = pos, duration = 0.8 })
		task.wait(0.7)

		-- Strike
		local sky = pos + Vector3.new(0, 200, 0)
		local result = raycastDown(sky, 400, { ChaosRuntime })
		local hitPos = result and result.Position or pos

		-- Visual bolt
		local bolt = Instance.new("Part")
		bolt.Name = "LightningBolt"
		bolt.Anchored = true
		bolt.CanCollide = false
		bolt.Transparency = 1
		bolt.Size = Vector3.new(1, 1, 1)
		bolt.CFrame = CFrame.new(hitPos)
		bolt.Parent = ChaosRuntime

		local a0 = Instance.new("Attachment")
		a0.Parent = bolt
		a0.WorldPosition = hitPos + Vector3.new(0, 150, 0)

		local a1 = Instance.new("Attachment")
		a1.Parent = bolt
		a1.WorldPosition = hitPos + Vector3.new(0, 2, 0)

		local beam = Instance.new("Beam")
		beam.Attachment0 = a0
		beam.Attachment1 = a1
		beam.FaceCamera = true
		beam.Width0 = 2
		beam.Width1 = 2
		beam.LightEmission = 1
		beam.Brightness = 3
		beam.Color = ColorSequence.new(Color3.fromRGB(220, 240, 255))
		beam.Parent = bolt

		-- Sound + light flash
		local light = Instance.new("PointLight")
		light.Brightness = 5
		light.Range = 60
		light.Color = Color3.fromRGB(220, 240, 255)
		light.Parent = bolt

		Debris:AddItem(bolt, 0.3)

		clientEffect("LightningStrike", { position = hitPos })
		damagePlayersInRadius(hitPos, 12, 35)

		task.wait(0.4)
	end

	countdown("", 0)
	clientEffect("LightningEnd")
end

-- ---------------------------------------------------------------------------
-- 3. EARTHQUAKE - Ground shakes violently
-- ---------------------------------------------------------------------------
local function event_Earthquake(center, duration)
	duration = duration or 10
	announce("EARTHQUAKE", "The ground trembles!", 2, Color3.fromRGB(139, 90, 43))
	clientEffect("EarthquakeStart", { duration = duration, intensity = 1.2 })

	-- Spawn cracks and rocks
	local groundResult = raycastDown(center + Vector3.new(0, 50, 0), 200, { ChaosRuntime })
	local groundY = groundResult and groundResult.Position.Y or 0

	for i = 1, 15 do
		local rockPos = center + Vector3.new(math.random(-40, 40), groundY + 1, math.random(-40, 40))
		local rock = Instance.new("Part")
		rock.Name = "EarthquakeRock"
		rock.Size = Vector3.new(math.random(2, 5), math.random(2, 4), math.random(2, 5))
		rock.Material = Enum.Material.Slate
		rock.Color = Color3.fromRGB(100, 80, 60)
		rock.Anchored = false
		rock.CFrame = CFrame.new(rockPos) * CFrame.Angles(math.random() * math.pi, math.random() * math.pi, math.random() * math.pi)
		rock.Parent = ChaosRuntime
		rock:ApplyImpulse(Vector3.new(math.random(-50, 50), math.random(100, 200), math.random(-50, 50)))
		Debris:AddItem(rock, duration + 2)
	end

	local endTime = os.clock() + duration
	while os.clock() < endTime do
		countdown("Earthquake ends in", math.floor(endTime - os.clock()))

		-- Periodic damage to players on ground
		for _, p in ipairs(getAlivePlayers()) do
			local hrp = getHRP(p)
			local hum = getHumanoid(p)
			if hrp and hum then
				-- Check if player is on ground
				local rayResult = raycastDown(hrp.Position, 5, { p.Character, ChaosRuntime })
				if rayResult then
					hum:TakeDamage(3)
				end
			end
		end

		task.wait(1)
	end

	countdown("", 0)
	clientEffect("EarthquakeEnd")
end

-- ---------------------------------------------------------------------------
-- 4. FOG OF WAR - Thick fog reduces visibility
-- ---------------------------------------------------------------------------
local function event_FogOfWar(center, duration)
	duration = duration or 18
	announce("FOG OF WAR", "Visibility reduced!", 2, Color3.fromRGB(180, 180, 180))
	clientEffect("FogStart", { density = 0.15, color = Color3.fromRGB(200, 200, 200) })

	local endTime = os.clock() + duration
	while os.clock() < endTime do
		countdown("Fog clears in", math.floor(endTime - os.clock()))
		task.wait(1)
	end

	countdown("", 0)
	clientEffect("FogEnd")
end

-- ---------------------------------------------------------------------------
-- 5. LOW GRAVITY - Everyone floats
-- ---------------------------------------------------------------------------
local function event_LowGravity(center, duration)
	duration = duration or 15
	announce("LOW GRAVITY", "Jump to the moon!", 2, Color3.fromRGB(150, 200, 255))

	local oldGravity = Workspace.Gravity
	Workspace.Gravity = 45
	clientEffect("LowGravityStart", { gravity = 45 })

	local endTime = os.clock() + duration
	while os.clock() < endTime do
		countdown("Normal gravity in", math.floor(endTime - os.clock()))
		task.wait(1)
	end

	Workspace.Gravity = oldGravity
	countdown("", 0)
	clientEffect("LowGravityEnd")
end

-- ---------------------------------------------------------------------------
-- 6. HEAVY GRAVITY - Everything weighs more
-- ---------------------------------------------------------------------------
local function event_HeavyGravity(center, duration)
	duration = duration or 12
	announce("HEAVY GRAVITY", "You feel heavier...", 2, Color3.fromRGB(100, 50, 50))

	local oldGravity = Workspace.Gravity
	Workspace.Gravity = 350
	clientEffect("HeavyGravityStart", { gravity = 350 })

	-- Reduce jump power
	for _, p in ipairs(getAlivePlayers()) do
		local hum = getHumanoid(p)
		if hum then
			hum.JumpPower = hum.JumpPower * 0.5
		end
	end

	local endTime = os.clock() + duration
	while os.clock() < endTime do
		countdown("Heavy gravity ends in", math.floor(endTime - os.clock()))
		task.wait(1)
	end

	Workspace.Gravity = oldGravity
	for _, p in ipairs(getAlivePlayers()) do
		local hum = getHumanoid(p)
		if hum then
			hum.JumpPower = 50 -- Default
		end
	end

	countdown("", 0)
	clientEffect("HeavyGravityEnd")
end

-- ---------------------------------------------------------------------------
-- 7. ACID RAIN - Corrosive rain damages everyone
-- ---------------------------------------------------------------------------
local function event_AcidRain(center, duration)
	duration = duration or 14
	announce("ACID RAIN", "Find cover!", 2, Color3.fromRGB(100, 255, 100))
	clientEffect("AcidRainStart", { duration = duration })

	-- Rain emitter
	local rainPart = Instance.new("Part")
	rainPart.Name = "AcidRainEmitter"
	rainPart.Anchored = true
	rainPart.CanCollide = false
	rainPart.Transparency = 1
	rainPart.Size = Vector3.new(150, 1, 150)
	rainPart.CFrame = CFrame.new(center + Vector3.new(0, 100, 0))
	rainPart.Parent = ChaosRuntime

	local pe = Instance.new("ParticleEmitter")
	pe.Rate = 800
	pe.Lifetime = NumberRange.new(1.5, 2)
	pe.Speed = NumberRange.new(80, 100)
	pe.SpreadAngle = Vector2.new(10, 10)
	pe.EmissionDirection = Enum.NormalId.Bottom
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 0) })
	pe.Color = ColorSequence.new(Color3.fromRGB(100, 255, 100))
	pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 0.8) })
	pe.LightEmission = 0.3
	pe.Parent = rainPart

	local endTime = os.clock() + duration
	while os.clock() < endTime do
		countdown("Acid rain stops in", math.floor(endTime - os.clock()))

		-- Damage players not under cover
		for _, p in ipairs(getAlivePlayers()) do
			local hrp = getHRP(p)
			local hum = getHumanoid(p)
			if hrp and hum then
				-- Check for cover above
				local coverCheck = Workspace:Raycast(hrp.Position, Vector3.new(0, 100, 0), RaycastParams.new())
				if not coverCheck then
					hum:TakeDamage(4)
					clientEffectPlayer(p, "AcidBurn")
				end
			end
		end

		task.wait(1)
	end

	rainPart:Destroy()
	countdown("", 0)
	clientEffect("AcidRainEnd")
end

-- ---------------------------------------------------------------------------
-- 8. SAFE ZONE (Shrinking Circle)
-- ---------------------------------------------------------------------------
local function event_SafeZone(center, duration)
	duration = duration or 25
	announce("SHRINKING ZONE", "Stay inside the ring!", 2, Color3.fromRGB(255, 150, 50))

	local startRadius = 120
	local endRadius = 25
	local startTime = os.clock()
	local endTime = startTime + duration

	clientEffect("ZoneStart", {
		center = center,
		startRadius = startRadius,
		endRadius = endRadius,
		duration = duration
	})

	while os.clock() < endTime do
		local t = (os.clock() - startTime) / duration
		local currentRadius = startRadius + (endRadius - startRadius) * math.clamp(t, 0, 1)
		countdown("Zone shrinking", math.floor(endTime - os.clock()))

		for _, p in ipairs(getAlivePlayers()) do
			local hrp = getHRP(p)
			local hum = getHumanoid(p)
			if hrp and hum then
				local dist = (Vector3.new(hrp.Position.X, 0, hrp.Position.Z) - Vector3.new(center.X, 0, center.Z)).Magnitude
				if dist > currentRadius then
					hum:TakeDamage(5)
					clientEffectPlayer(p, "ZoneDamage")
				end
			end
		end

		task.wait(1)
	end

	countdown("", 0)
	clientEffect("ZoneEnd")
end

-- ---------------------------------------------------------------------------
-- 9. VOLCANIC ERUPTION - Lava bombs and ash
-- ---------------------------------------------------------------------------
local function event_VolcanicEruption(center, duration)
	duration = duration or 15
	announce("VOLCANIC ERUPTION", "Lava incoming!", 2, Color3.fromRGB(255, 100, 0))
	clientEffect("VolcanoStart", { duration = duration })

	local endTime = os.clock() + duration
	while os.clock() < endTime do
		countdown("Eruption ends in", math.floor(endTime - os.clock()))

		-- Spawn lava bombs
		for i = 1, 3 do
			local targetPlayer = getRandomPlayer()
			if not targetPlayer then break end

			local hrp = getHRP(targetPlayer)
			local targetPos = hrp and hrp.Position or center
			targetPos = targetPos + Vector3.new(math.random(-20, 20), 0, math.random(-20, 20))

			local lavaBomb = Instance.new("Part")
			lavaBomb.Name = "LavaBomb"
			lavaBomb.Shape = Enum.PartType.Ball
			lavaBomb.Size = Vector3.new(5, 5, 5)
			lavaBomb.Material = Enum.Material.Neon
			lavaBomb.Color = Color3.fromRGB(255, 100, 0)
			lavaBomb.Anchored = false
			lavaBomb.CFrame = CFrame.new(center + Vector3.new(math.random(-30, 30), 120, math.random(-30, 30)))
			lavaBomb.Parent = ChaosRuntime
			lavaBomb:SetNetworkOwner(nil)

			-- Arc toward target
			local direction = (targetPos - lavaBomb.Position).Unit
			lavaBomb:ApplyImpulse(direction * 500 + Vector3.new(0, 300, 0))

			-- Fire effect
			local fire = Instance.new("Fire")
			fire.Size = 10
			fire.Heat = 20
			fire.Color = Color3.fromRGB(255, 150, 0)
			fire.SecondaryColor = Color3.fromRGB(255, 50, 0)
			fire.Parent = lavaBomb

			local impacted = false
			lavaBomb.Touched:Connect(function(hit)
				if impacted then return end
				if hit:IsDescendantOf(ChaosRuntime) then return end
				impacted = true

				local pos = lavaBomb.Position
				clientEffect("LavaImpact", { position = pos })

				-- Lava pool
				local pool = Instance.new("Part")
				pool.Name = "LavaPool"
				pool.Shape = Enum.PartType.Cylinder
				pool.Size = Vector3.new(1, 15, 15)
				pool.Material = Enum.Material.Neon
				pool.Color = Color3.fromRGB(255, 80, 0)
				pool.Anchored = true
				pool.CanCollide = false
				pool.CFrame = CFrame.new(pos) * CFrame.Angles(0, 0, math.rad(90))
				pool.Parent = ChaosRuntime

				-- Damage on touch
				pool.Touched:Connect(function(touchedPart)
					local player = Players:GetPlayerFromCharacter(touchedPart.Parent)
					if player then
						local hum = getHumanoid(player)
						if hum then hum:TakeDamage(15) end
					end
				end)

				Debris:AddItem(pool, 8)
				damagePlayersInRadius(pos, 12, 30)
				lavaBomb:Destroy()
			end)

			Debris:AddItem(lavaBomb, 6)
		end

		task.wait(1.5)
	end

	countdown("", 0)
	clientEffect("VolcanoEnd")
end

-- ---------------------------------------------------------------------------
-- 10. WIND GUSTS - Random pushes
-- ---------------------------------------------------------------------------
local function event_WindGusts(center, duration)
	duration = duration or 12
	announce("WIND GUSTS", "Hold your ground!", 2, Color3.fromRGB(200, 230, 255))
	clientEffect("WindStart", { duration = duration })

	local endTime = os.clock() + duration
	while os.clock() < endTime do
		countdown("Wind calms in", math.floor(endTime - os.clock()))

		-- Random wind direction
		local windDir = Vector3.new(math.random(-1, 1), 0, math.random(-1, 1)).Unit
		local windForce = math.random(800, 1500)

		clientEffect("WindGust", { direction = windDir, force = windForce })

		for _, p in ipairs(getAlivePlayers()) do
			local hrp = getHRP(p)
			if hrp then
				hrp:ApplyImpulse(windDir * windForce)
			end
		end

		task.wait(math.random(15, 30) / 10)
	end

	countdown("", 0)
	clientEffect("WindEnd")
end

-- ---------------------------------------------------------------------------
-- 11. SLIPPERY GROUND - Ice physics
-- ---------------------------------------------------------------------------
local function event_SlipperyGround(center, duration)
	duration = duration or 15
	announce("SLIPPERY GROUND", "Watch your step!", 2, Color3.fromRGB(180, 220, 255))
	clientEffect("IceStart", { duration = duration })

	-- Store original friction
	local originalFriction = {}

	for _, p in ipairs(getAlivePlayers()) do
		local char = p.Character
		if char then
			for _, part in ipairs(char:GetDescendants()) do
				if part:IsA("BasePart") then
					originalFriction[part] = part.CustomPhysicalProperties or PhysicalProperties.new(0.7, 0.3, 0.5)
					part.CustomPhysicalProperties = PhysicalProperties.new(0.1, 0, 0.1, 1, 1)
				end
			end
		end
	end

	local endTime = os.clock() + duration
	while os.clock() < endTime do
		countdown("Ice melts in", math.floor(endTime - os.clock()))
		task.wait(1)
	end

	-- Restore friction
	for part, props in pairs(originalFriction) do
		if part and part.Parent then
			part.CustomPhysicalProperties = props
		end
	end

	countdown("", 0)
	clientEffect("IceEnd")
end

-- ---------------------------------------------------------------------------
-- 12. TORNADO - Spinning vortex that pulls players
-- ---------------------------------------------------------------------------
local function event_Tornado(center, duration)
	duration = duration or 16
	announce("TORNADO", "Run for your life!", 2, Color3.fromRGB(100, 100, 100))

	-- Create tornado visual
	local tornado = Instance.new("Part")
	tornado.Name = "Tornado"
	tornado.Anchored = true
	tornado.CanCollide = false
	tornado.Transparency = 0.6
	tornado.Material = Enum.Material.SmoothPlastic
	tornado.Color = Color3.fromRGB(150, 150, 150)
	tornado.Size = Vector3.new(20, 100, 20)
	tornado.Shape = Enum.PartType.Cylinder
	tornado.CFrame = CFrame.new(center) * CFrame.Angles(0, 0, math.rad(90))
	tornado.Parent = ChaosRuntime

	clientEffect("TornadoStart", { position = center, duration = duration })

	local startTime = os.clock()
	local endTime = startTime + duration
	local tornadoPos = center

	while os.clock() < endTime do
		countdown("Tornado dissipates in", math.floor(endTime - os.clock()))

		-- Move tornado randomly
		tornadoPos = tornadoPos + Vector3.new(math.random(-5, 5), 0, math.random(-5, 5))
		tornado.CFrame = CFrame.new(tornadoPos) * CFrame.Angles(0, 0, math.rad(90))

		clientEffect("TornadoMove", { position = tornadoPos })

		-- Pull and damage nearby players
		for _, p in ipairs(getAlivePlayers()) do
			local hrp = getHRP(p)
			local hum = getHumanoid(p)
			if hrp and hum then
				local dist = (hrp.Position - tornadoPos).Magnitude
				if dist < 50 then
					-- Pull toward tornado
					local pullDir = (tornadoPos - hrp.Position).Unit
					local pullForce = (50 - dist) * 15
					hrp:ApplyImpulse(pullDir * pullForce + Vector3.new(0, pullForce * 0.5, 0))

					-- Spin effect
					local spinForce = Vector3.new(-pullDir.Z, 0, pullDir.X) * pullForce * 0.5
					hrp:ApplyImpulse(spinForce)

					if dist < 15 then
						hum:TakeDamage(8)
					end
				end
			end
		end

		-- Rotate tornado visual
		tornado.CFrame = tornado.CFrame * CFrame.Angles(0, math.rad(15), 0)

		task.wait(0.1)
	end

	tornado:Destroy()
	countdown("", 0)
	clientEffect("TornadoEnd")
end

-- ---------------------------------------------------------------------------
-- 13. BLACKOUT - Complete darkness
-- ---------------------------------------------------------------------------
local function event_Blackout(center, duration)
	duration = duration or 12
	announce("BLACKOUT", "Lights out!", 2, Color3.fromRGB(20, 20, 40))
	clientEffect("BlackoutStart", { duration = duration })

	local endTime = os.clock() + duration
	while os.clock() < endTime do
		countdown("Lights return in", math.floor(endTime - os.clock()))
		task.wait(1)
	end

	countdown("", 0)
	clientEffect("BlackoutEnd")
end

-- ---------------------------------------------------------------------------
-- 14. GRAVITY FLIP - Gravity reverses temporarily
-- ---------------------------------------------------------------------------
local function event_GravityFlip(center, duration)
	duration = duration or 8
	announce("GRAVITY FLIP", "Hold on tight!", 2, Color3.fromRGB(200, 100, 255))

	-- Can't actually flip gravity in Roblox, so we simulate with upward force
	clientEffect("GravityFlipStart", { duration = duration })

	local endTime = os.clock() + duration
	while os.clock() < endTime do
		countdown("Gravity normalizes in", math.floor(endTime - os.clock()))

		for _, p in ipairs(getAlivePlayers()) do
			local hrp = getHRP(p)
			if hrp then
				-- Apply upward force to simulate flip
				local bf = hrp:FindFirstChild("GravityFlipForce")
				if not bf then
					bf = Instance.new("BodyForce")
					bf.Name = "GravityFlipForce"
					bf.Force = Vector3.new(0, hrp.AssemblyMass * Workspace.Gravity * 2.5, 0)
					bf.Parent = hrp
				end
			end
		end

		task.wait(0.1)
	end

	-- Remove forces
	for _, p in ipairs(Players:GetPlayers()) do
		local hrp = getHRP(p)
		if hrp then
			local bf = hrp:FindFirstChild("GravityFlipForce")
			if bf then bf:Destroy() end
		end
	end

	countdown("", 0)
	clientEffect("GravityFlipEnd")
end

-- ---------------------------------------------------------------------------
-- 15. TIME WARP (Slow Motion)
-- ---------------------------------------------------------------------------
local function event_TimeWarp(center, duration)
	duration = duration or 10
	announce("TIME WARP", "Everything slows down...", 2, Color3.fromRGB(150, 150, 255))
	clientEffect("SlowMoStart", { factor = 0.4 })

	-- Slow all players
	for _, p in ipairs(getAlivePlayers()) do
		local hum = getHumanoid(p)
		if hum then
			hum.WalkSpeed = hum.WalkSpeed * 0.4
			hum.JumpPower = hum.JumpPower * 0.6
		end
	end

	local endTime = os.clock() + duration
	while os.clock() < endTime do
		countdown("Time normalizes in", math.floor(endTime - os.clock()))
		task.wait(1)
	end

	-- Restore speeds
	for _, p in ipairs(getAlivePlayers()) do
		local hum = getHumanoid(p)
		if hum then
			hum.WalkSpeed = 16
			hum.JumpPower = 50
		end
	end

	countdown("", 0)
	clientEffect("SlowMoEnd")
end

-- ---------------------------------------------------------------------------
-- 16. SPEED SURGE - Everyone moves super fast
-- ---------------------------------------------------------------------------
local function event_SpeedSurge(center, duration)
	duration = duration or 12
	announce("SPEED SURGE", "Gotta go fast!", 2, Color3.fromRGB(255, 255, 100))
	clientEffect("SpeedStart")

	for _, p in ipairs(getAlivePlayers()) do
		local hum = getHumanoid(p)
		if hum then
			hum.WalkSpeed = 50
			hum.JumpPower = 80
		end
	end

	local endTime = os.clock() + duration
	while os.clock() < endTime do
		countdown("Speed normalizes in", math.floor(endTime - os.clock()))
		task.wait(1)
	end

	for _, p in ipairs(getAlivePlayers()) do
		local hum = getHumanoid(p)
		if hum then
			hum.WalkSpeed = 16
			hum.JumpPower = 50
		end
	end

	countdown("", 0)
	clientEffect("SpeedEnd")
end

-- ---------------------------------------------------------------------------
-- 17. GIANT MODE - Players grow huge
-- ---------------------------------------------------------------------------
local function event_GiantMode(center, duration)
	duration = duration or 15
	announce("GIANT MODE", "Feel the power!", 2, Color3.fromRGB(255, 200, 100))
	clientEffect("GiantStart")

	local scaledPlayers = {}

	for _, p in ipairs(getAlivePlayers()) do
		local char = p.Character
		local hum = getHumanoid(p)
		if char and hum then
			-- Scale character
			local bodyScale = char:FindFirstChild("BodyHeightScale") or char:FindFirstChildOfClass("Humanoid"):FindFirstChild("BodyHeightScale")
			if not bodyScale then
				-- Use humanoid description scaling
				hum.HipHeight = hum.HipHeight * 2.5
			end

			-- Scale all parts
			for _, part in ipairs(char:GetDescendants()) do
				if part:IsA("BasePart") then
					part.Size = part.Size * 2.5
				end
			end

			hum.WalkSpeed = 24
			scaledPlayers[p] = true
		end
	end

	local endTime = os.clock() + duration
	while os.clock() < endTime do
		countdown("Shrinking back in", math.floor(endTime - os.clock()))
		task.wait(1)
	end

	-- Respawn to reset scale (simplest method)
	for p, _ in pairs(scaledPlayers) do
		if p and p.Character then
			p:LoadCharacter()
		end
	end

	countdown("", 0)
	clientEffect("GiantEnd")
end

-- ---------------------------------------------------------------------------
-- 18. TINY MODE - Players shrink
-- ---------------------------------------------------------------------------
local function event_TinyMode(center, duration)
	duration = duration or 15
	announce("TINY MODE", "Feeling small?", 2, Color3.fromRGB(200, 150, 255))
	clientEffect("TinyStart")

	local scaledPlayers = {}

	for _, p in ipairs(getAlivePlayers()) do
		local char = p.Character
		local hum = getHumanoid(p)
		if char and hum then
			for _, part in ipairs(char:GetDescendants()) do
				if part:IsA("BasePart") then
					part.Size = part.Size * 0.4
				end
			end

			hum.WalkSpeed = 10
			hum.JumpPower = 30
			scaledPlayers[p] = true
		end
	end

	local endTime = os.clock() + duration
	while os.clock() < endTime do
		countdown("Growing back in", math.floor(endTime - os.clock()))
		task.wait(1)
	end

	for p, _ in pairs(scaledPlayers) do
		if p and p.Character then
			p:LoadCharacter()
		end
	end

	countdown("", 0)
	clientEffect("TinyEnd")
end

-- ---------------------------------------------------------------------------
-- 19. RANDOM TELEPORT - Players teleport randomly
-- ---------------------------------------------------------------------------
local function event_RandomTeleport(center, duration)
	duration = duration or 12
	announce("CHAOS TELEPORT", "Where will you end up?", 2, Color3.fromRGB(255, 100, 255))

	local endTime = os.clock() + duration
	while os.clock() < endTime do
		countdown("Teleporting stops in", math.floor(endTime - os.clock()))

		local players = getAlivePlayers()
		if #players < 2 then break end

		-- Teleport 1-2 random players
		for i = 1, math.min(2, #players) do
			local p = players[math.random(1, #players)]
			local hrp = getHRP(p)
			if hrp then
				local randomOffset = Vector3.new(math.random(-50, 50), 5, math.random(-50, 50))
				local newPos = center + randomOffset

				-- Find ground
				local groundResult = raycastDown(newPos + Vector3.new(0, 50, 0), 100, { p.Character, ChaosRuntime })
				if groundResult then
					newPos = groundResult.Position + Vector3.new(0, 3, 0)
				end

				clientEffectPlayer(p, "TeleportOut")
				hrp.CFrame = CFrame.new(newPos)
				clientEffectPlayer(p, "TeleportIn")
			end
		end

		task.wait(math.random(20, 40) / 10)
	end

	countdown("", 0)
end

-- ---------------------------------------------------------------------------
-- 20. HOT POTATO - One player is marked, must tag others
-- ---------------------------------------------------------------------------
local function event_HotPotato(center, duration)
	duration = duration or 20
	announce("HOT POTATO", "Don't be the last one holding it!", 2, Color3.fromRGB(255, 150, 50))

	local players = getAlivePlayers()
	if #players < 2 then return end

	local potatoHolder = players[math.random(1, #players)]
	local potatoHighlight = nil

	local function setPotatoHolder(newHolder)
		if potatoHighlight then
			potatoHighlight:Destroy()
		end

		potatoHolder = newHolder

		if newHolder and newHolder.Character then
			potatoHighlight = Instance.new("Highlight")
			potatoHighlight.FillColor = Color3.fromRGB(255, 100, 0)
			potatoHighlight.OutlineColor = Color3.fromRGB(255, 200, 0)
			potatoHighlight.FillTransparency = 0.5
			potatoHighlight.Parent = newHolder.Character

			clientEffect("HotPotatoHolder", { player = newHolder.Name })
		end
	end

	setPotatoHolder(potatoHolder)

	-- Touch detection
	local touchConns = {}
	local function setupTouchDetection()
		for _, conn in pairs(touchConns) do
			conn:Disconnect()
		end
		touchConns = {}

		if potatoHolder and potatoHolder.Character then
			for _, part in ipairs(potatoHolder.Character:GetDescendants()) do
				if part:IsA("BasePart") then
					local conn = part.Touched:Connect(function(hit)
						local touchedPlayer = Players:GetPlayerFromCharacter(hit.Parent)
						if touchedPlayer and touchedPlayer ~= potatoHolder then
							local hum = getHumanoid(touchedPlayer)
							if hum and hum.Health > 0 then
								setPotatoHolder(touchedPlayer)
								setupTouchDetection()
							end
						end
					end)
					table.insert(touchConns, conn)
				end
			end
		end
	end

	setupTouchDetection()

	local endTime = os.clock() + duration
	while os.clock() < endTime do
		countdown("Potato explodes in", math.floor(endTime - os.clock()))

		-- Damage holder over time
		if potatoHolder then
			local hum = getHumanoid(potatoHolder)
			if hum then
				hum:TakeDamage(2)
			end
		end

		task.wait(1)
	end

	-- Explode on holder
	if potatoHolder then
		local hrp = getHRP(potatoHolder)
		if hrp then
			clientEffect("HotPotatoExplode", { position = hrp.Position })
			local hum = getHumanoid(potatoHolder)
			if hum then
				hum:TakeDamage(50)
			end
		end
	end

	for _, conn in pairs(touchConns) do
		conn:Disconnect()
	end

	if potatoHighlight then
		potatoHighlight:Destroy()
	end

	countdown("", 0)
end

-- ---------------------------------------------------------------------------
-- 21. MAGNETIC PULL - Players are pulled toward center
-- ---------------------------------------------------------------------------
local function event_MagneticPull(center, duration)
	duration = duration or 12
	announce("MAGNETIC PULL", "Resist the attraction!", 2, Color3.fromRGB(100, 100, 255))
	clientEffect("MagnetStart", { center = center })

	local endTime = os.clock() + duration
	while os.clock() < endTime do
		countdown("Magnetism fades in", math.floor(endTime - os.clock()))

		for _, p in ipairs(getAlivePlayers()) do
			local hrp = getHRP(p)
			if hrp then
				local dir = (center - hrp.Position).Unit
				local dist = (center - hrp.Position).Magnitude
				local force = math.clamp(500 - dist * 3, 50, 400)
				hrp:ApplyImpulse(dir * force)
			end
		end

		task.wait(0.2)
	end

	countdown("", 0)
	clientEffect("MagnetEnd")
end

-- ---------------------------------------------------------------------------
-- 22. BOUNCY WORLD - Everything becomes super bouncy
-- ---------------------------------------------------------------------------
local function event_BouncyWorld(center, duration)
	duration = duration or 14
	announce("BOUNCY WORLD", "Boing boing!", 2, Color3.fromRGB(255, 200, 255))
	clientEffect("BouncyStart")

	local originalElasticity = {}

	for _, p in ipairs(getAlivePlayers()) do
		local char = p.Character
		if char then
			for _, part in ipairs(char:GetDescendants()) do
				if part:IsA("BasePart") then
					originalElasticity[part] = part.CustomPhysicalProperties
					part.CustomPhysicalProperties = PhysicalProperties.new(0.5, 0, 2, 1, 1)
				end
			end
		end
	end

	local endTime = os.clock() + duration
	while os.clock() < endTime do
		countdown("Bounciness ends in", math.floor(endTime - os.clock()))
		task.wait(1)
	end

	for part, props in pairs(originalElasticity) do
		if part and part.Parent then
			part.CustomPhysicalProperties = props
		end
	end

	countdown("", 0)
	clientEffect("BouncyEnd")
end

-- ---------------------------------------------------------------------------
-- 23. INVISIBLE PLAYERS - Everyone becomes invisible
-- ---------------------------------------------------------------------------
local function event_InvisiblePlayers(center, duration)
	duration = duration or 12
	announce("INVISIBILITY", "Where did everyone go?", 2, Color3.fromRGB(200, 200, 255))

	local invisibleParts = {}

	for _, p in ipairs(getAlivePlayers()) do
		local char = p.Character
		if char then
			for _, part in ipairs(char:GetDescendants()) do
				if part:IsA("BasePart") then
					invisibleParts[part] = part.Transparency
					part.Transparency = 1
				elseif part:IsA("Decal") or part:IsA("Texture") then
					invisibleParts[part] = part.Transparency
					part.Transparency = 1
				end
			end
			-- Hide nametag
			local head = char:FindFirstChild("Head")
			if head then
				local bg = head:FindFirstChildOfClass("BillboardGui")
				if bg then
					invisibleParts[bg] = bg.Enabled
					bg.Enabled = false
				end
			end
		end
	end

	clientEffect("InvisibleStart")

	local endTime = os.clock() + duration
	while os.clock() < endTime do
		countdown("Visibility returns in", math.floor(endTime - os.clock()))
		task.wait(1)
	end

	for obj, value in pairs(invisibleParts) do
		if obj and obj.Parent then
			if obj:IsA("BillboardGui") then
				obj.Enabled = value
			else
				obj.Transparency = value
			end
		end
	end

	countdown("", 0)
	clientEffect("InvisibleEnd")
end

-- ---------------------------------------------------------------------------
-- 24. FLOOR IS LAVA - Ground damages players
-- ---------------------------------------------------------------------------
local function event_FloorIsLava(center, duration)
	duration = duration or 15
	announce("FLOOR IS LAVA", "Don't touch the ground!", 2, Color3.fromRGB(255, 80, 0))
	clientEffect("LavaFloorStart", { duration = duration })

	local endTime = os.clock() + duration
	while os.clock() < endTime do
		countdown("Lava cools in", math.floor(endTime - os.clock()))

		for _, p in ipairs(getAlivePlayers()) do
			local hrp = getHRP(p)
			local hum = getHumanoid(p)
			if hrp and hum then
				-- Check if on ground
				local groundCheck = raycastDown(hrp.Position, 4, { p.Character, ChaosRuntime })
				if groundCheck then
					hum:TakeDamage(8)
					clientEffectPlayer(p, "LavaBurn")
				end
			end
		end

		task.wait(0.5)
	end

	countdown("", 0)
	clientEffect("LavaFloorEnd")
end

-- ---------------------------------------------------------------------------
-- 25. FREEZE TAG - Random players get frozen
-- ---------------------------------------------------------------------------
local function event_FreezeTag(center, duration)
	duration = duration or 14
	announce("FREEZE WAVE", "Don't get frozen!", 2, Color3.fromRGB(150, 220, 255))

	local frozenPlayers = {}

	local function freezePlayer(player)
		local char = player.Character
		local hrp = getHRP(player)
		if char and hrp then
			frozenPlayers[player] = true

			-- Freeze in place
			local weld = Instance.new("WeldConstraint")
			weld.Name = "FreezeWeld"
			weld.Part0 = hrp
			local anchor = Instance.new("Part")
			anchor.Name = "FreezeAnchor"
			anchor.Anchored = true
			anchor.CanCollide = false
			anchor.Transparency = 1
			anchor.Size = Vector3.new(1, 1, 1)
			anchor.CFrame = hrp.CFrame
			anchor.Parent = ChaosRuntime
			weld.Part1 = anchor
			weld.Parent = hrp

			-- Ice visual
			local ice = Instance.new("Highlight")
			ice.Name = "FreezeHighlight"
			ice.FillColor = Color3.fromRGB(150, 220, 255)
			ice.OutlineColor = Color3.fromRGB(200, 240, 255)
			ice.FillTransparency = 0.3
			ice.Parent = char

			clientEffectPlayer(player, "Frozen")
		end
	end

	local function unfreezePlayer(player)
		frozenPlayers[player] = nil
		local char = player.Character
		local hrp = getHRP(player)
		if char and hrp then
			local weld = hrp:FindFirstChild("FreezeWeld")
			if weld then
				if weld.Part1 then weld.Part1:Destroy() end
				weld:Destroy()
			end
			local ice = char:FindFirstChild("FreezeHighlight")
			if ice then ice:Destroy() end
		end
	end

	local endTime = os.clock() + duration
	while os.clock() < endTime do
		countdown("Freeze wave ends in", math.floor(endTime - os.clock()))

		-- Random freeze
		local players = getAlivePlayers()
		if #players > 0 and math.random() < 0.3 then
			local target = players[math.random(1, #players)]
			if not frozenPlayers[target] then
				freezePlayer(target)
				task.delay(math.random(3, 6), function()
					unfreezePlayer(target)
				end)
			end
		end

		task.wait(1)
	end

	-- Unfreeze all
	for player, _ in pairs(frozenPlayers) do
		unfreezePlayer(player)
	end

	countdown("", 0)
end

-- ---------------------------------------------------------------------------
-- 26. GRAVITY WELLS - Random spots pull players
-- ---------------------------------------------------------------------------
local function event_GravityWells(center, duration)
	duration = duration or 14
	announce("GRAVITY WELLS", "Watch for the vortexes!", 2, Color3.fromRGB(100, 50, 150))

	local wells = {}

	-- Create wells
	for i = 1, 4 do
		local wellPos = center + Vector3.new(math.random(-60, 60), 5, math.random(-60, 60))

		local wellPart = Instance.new("Part")
		wellPart.Name = "GravityWell"
		wellPart.Shape = Enum.PartType.Ball
		wellPart.Size = Vector3.new(8, 8, 8)
		wellPart.Material = Enum.Material.Neon
		wellPart.Color = Color3.fromRGB(100, 50, 150)
		wellPart.Anchored = true
		wellPart.CanCollide = false
		wellPart.Transparency = 0.5
		wellPart.CFrame = CFrame.new(wellPos)
		wellPart.Parent = ChaosRuntime

		table.insert(wells, { part = wellPart, position = wellPos })
	end

	clientEffect("GravityWellsStart", { positions = {} })

	local endTime = os.clock() + duration
	while os.clock() < endTime do
		countdown("Wells collapse in", math.floor(endTime - os.clock()))

		-- Pull players toward wells
		for _, p in ipairs(getAlivePlayers()) do
			local hrp = getHRP(p)
			if hrp then
				for _, well in ipairs(wells) do
					local dist = (hrp.Position - well.position).Magnitude
					if dist < 35 then
						local pullDir = (well.position - hrp.Position).Unit
						local pullForce = (35 - dist) * 8
						hrp:ApplyImpulse(pullDir * pullForce)

						if dist < 8 then
							local hum = getHumanoid(p)
							if hum then hum:TakeDamage(5) end
						end
					end
				end
			end
		end

		-- Pulse effect
		for _, well in ipairs(wells) do
			local size = 8 + math.sin(os.clock() * 5) * 2
			well.part.Size = Vector3.new(size, size, size)
		end

		task.wait(0.1)
	end

	for _, well in ipairs(wells) do
		well.part:Destroy()
	end

	countdown("", 0)
	clientEffect("GravityWellsEnd")
end

-- ---------------------------------------------------------------------------
-- 27. REVERSE CONTROLS - Movement is inverted
-- ---------------------------------------------------------------------------
local function event_ReverseControls(center, duration)
	duration = duration or 10
	announce("REVERSE CONTROLS", "Everything is backwards!", 2, Color3.fromRGB(255, 100, 100))
	clientEffect("ReverseControlsStart", { duration = duration })

	local endTime = os.clock() + duration
	while os.clock() < endTime do
		countdown("Controls normalize in", math.floor(endTime - os.clock()))
		task.wait(1)
	end

	countdown("", 0)
	clientEffect("ReverseControlsEnd")
end

-- ---------------------------------------------------------------------------
-- 28. SCREEN DISTORTION - Visual chaos
-- ---------------------------------------------------------------------------
local function event_ScreenDistortion(center, duration)
	duration = duration or 10
	announce("REALITY GLITCH", "What's happening?!", 2, Color3.fromRGB(150, 100, 200))
	clientEffect("DistortionStart", { intensity = 1.0, duration = duration })

	local endTime = os.clock() + duration
	while os.clock() < endTime do
		countdown("Reality stabilizes in", math.floor(endTime - os.clock()))
		task.wait(1)
	end

	countdown("", 0)
	clientEffect("DistortionEnd")
end

-- ---------------------------------------------------------------------------
-- 29. ZOMBIE HORDE - NPC enemies spawn
-- ---------------------------------------------------------------------------
local function event_ZombieHorde(center, duration)
	duration = duration or 18
	announce("ZOMBIE HORDE", "They're coming!", 2, Color3.fromRGB(100, 150, 100))

	local zombies = {}

	-- Spawn zombies
	for i = 1, 6 do
		local zombie = Instance.new("Model")
		zombie.Name = "ChaosZombie"

		local humanoid = Instance.new("Humanoid")
		humanoid.MaxHealth = 80
		humanoid.Health = 80
		humanoid.WalkSpeed = 14
		humanoid.Parent = zombie

		local torso = Instance.new("Part")
		torso.Name = "HumanoidRootPart"
		torso.Size = Vector3.new(2, 2, 1)
		torso.Material = Enum.Material.SmoothPlastic
		torso.Color = Color3.fromRGB(80, 120, 80)
		torso.CFrame = CFrame.new(center + Vector3.new(math.random(-30, 30), 5, math.random(-30, 30)))
		torso.Parent = zombie

		local head = Instance.new("Part")
		head.Name = "Head"
		head.Size = Vector3.new(1.5, 1.5, 1.5)
		head.Material = Enum.Material.SmoothPlastic
		head.Color = Color3.fromRGB(80, 120, 80)
		head.Parent = zombie

		local neck = Instance.new("Weld")
		neck.Part0 = torso
		neck.Part1 = head
		neck.C0 = CFrame.new(0, 1.5, 0)
		neck.Parent = torso

		zombie.PrimaryPart = torso
		zombie.Parent = ChaosRuntime

		table.insert(zombies, zombie)
	end

	clientEffect("ZombieHordeStart")

	local endTime = os.clock() + duration
	while os.clock() < endTime do
		countdown("Zombies leave in", math.floor(endTime - os.clock()))

		-- Chase nearest player
		for _, zombie in ipairs(zombies) do
			if zombie.Parent then
				local zHum = zombie:FindFirstChildOfClass("Humanoid")
				local zRoot = zombie:FindFirstChild("HumanoidRootPart")
				if zHum and zRoot and zHum.Health > 0 then
					local nearestDist = math.huge
					local nearestPlayer = nil

					for _, p in ipairs(getAlivePlayers()) do
						local hrp = getHRP(p)
						if hrp then
							local dist = (hrp.Position - zRoot.Position).Magnitude
							if dist < nearestDist then
								nearestDist = dist
								nearestPlayer = p
							end
						end
					end

					if nearestPlayer then
						local targetHrp = getHRP(nearestPlayer)
						if targetHrp then
							zHum:MoveTo(targetHrp.Position)

							-- Attack if close
							if nearestDist < 5 then
								local targetHum = getHumanoid(nearestPlayer)
								if targetHum then
									targetHum:TakeDamage(8)
								end
							end
						end
					end
				end
			end
		end

		task.wait(0.5)
	end

	-- Remove zombies
	for _, zombie in ipairs(zombies) do
		if zombie.Parent then
			zombie:Destroy()
		end
	end

	countdown("", 0)
	clientEffect("ZombieHordeEnd")
end

-- ---------------------------------------------------------------------------
-- 30. GOLEM ATTACK - Boss enemy spawns
-- ---------------------------------------------------------------------------
local function event_GolemAttack(center, duration)
	duration = duration or 20
	announce("GOLEM AWAKENS", "Defeat the beast!", 2, Color3.fromRGB(139, 90, 43))

	-- Create golem
	local golem = Instance.new("Model")
	golem.Name = "ChaosGolem"

	local humanoid = Instance.new("Humanoid")
	humanoid.MaxHealth = 500
	humanoid.Health = 500
	humanoid.WalkSpeed = 10
	humanoid.Parent = golem

	local torso = Instance.new("Part")
	torso.Name = "HumanoidRootPart"
	torso.Size = Vector3.new(6, 8, 4)
	torso.Material = Enum.Material.Slate
	torso.Color = Color3.fromRGB(100, 80, 60)
	torso.CFrame = CFrame.new(center + Vector3.new(0, 10, 0))
	torso.Parent = golem

	local head = Instance.new("Part")
	head.Name = "Head"
	head.Size = Vector3.new(4, 4, 4)
	head.Material = Enum.Material.Slate
	head.Color = Color3.fromRGB(100, 80, 60)
	head.Parent = golem

	local neck = Instance.new("Weld")
	neck.Part0 = torso
	neck.Part1 = head
	neck.C0 = CFrame.new(0, 5, 0)
	neck.Parent = torso

	-- Glowing eyes
	local eye1 = Instance.new("Part")
	eye1.Size = Vector3.new(0.8, 0.8, 0.2)
	eye1.Material = Enum.Material.Neon
	eye1.Color = Color3.fromRGB(255, 100, 0)
	eye1.Parent = golem
	local eyeWeld1 = Instance.new("Weld")
	eyeWeld1.Part0 = head
	eyeWeld1.Part1 = eye1
	eyeWeld1.C0 = CFrame.new(-1, 0.5, -2)
	eyeWeld1.Parent = head

	local eye2 = eye1:Clone()
	eye2.Parent = golem
	local eyeWeld2 = Instance.new("Weld")
	eyeWeld2.Part0 = head
	eyeWeld2.Part1 = eye2
	eyeWeld2.C0 = CFrame.new(1, 0.5, -2)
	eyeWeld2.Parent = head

	golem.PrimaryPart = torso
	golem.Parent = ChaosRuntime

	clientEffect("GolemSpawn", { position = center })

	local lastStomp = 0
	local endTime = os.clock() + duration

	while os.clock() < endTime and humanoid.Health > 0 do
		countdown("Golem retreats in", math.floor(endTime - os.clock()))

		local gRoot = golem:FindFirstChild("HumanoidRootPart")
		if not gRoot then break end

		-- Find nearest player
		local nearestDist = math.huge
		local nearestPlayer = nil

		for _, p in ipairs(getAlivePlayers()) do
			local hrp = getHRP(p)
			if hrp then
				local dist = (hrp.Position - gRoot.Position).Magnitude
				if dist < nearestDist then
					nearestDist = dist
					nearestPlayer = p
				end
			end
		end

		if nearestPlayer then
			local targetHrp = getHRP(nearestPlayer)
			if targetHrp then
				humanoid:MoveTo(targetHrp.Position)

				-- Ground stomp attack
				if nearestDist < 20 and os.clock() - lastStomp > 3 then
					lastStomp = os.clock()
					clientEffect("GolemStomp", { position = gRoot.Position })
					damagePlayersInRadius(gRoot.Position, 18, 25)
					applyImpulseInRadius(gRoot.Position, 18, 800)
				end

				-- Melee attack
				if nearestDist < 8 then
					local targetHum = getHumanoid(nearestPlayer)
					if targetHum then
						targetHum:TakeDamage(15)
					end
				end
			end
		end

		task.wait(0.3)
	end

	-- Death or retreat
	if humanoid.Health <= 0 then
		clientEffect("GolemDeath", { position = golem.PrimaryPart and golem.PrimaryPart.Position or center })
		announce("GOLEM DEFEATED", "Victory!", 2, Color3.fromRGB(100, 255, 100))
	end

	golem:Destroy()
	countdown("", 0)
end

-- ---------------------------------------------------------------------------
-- 31. SINKHOLE - Ground collapses
-- ---------------------------------------------------------------------------
local function event_Sinkhole(center, duration)
	duration = duration or 12
	announce("SINKHOLE", "The ground is collapsing!", 2, Color3.fromRGB(80, 60, 40))

	local sinkhole = Instance.new("Part")
	sinkhole.Name = "Sinkhole"
	sinkhole.Shape = Enum.PartType.Cylinder
	sinkhole.Size = Vector3.new(5, 40, 40)
	sinkhole.Material = Enum.Material.Slate
	sinkhole.Color = Color3.fromRGB(30, 25, 20)
	sinkhole.Anchored = true
	sinkhole.CanCollide = false
	sinkhole.CFrame = CFrame.new(center + Vector3.new(0, -3, 0)) * CFrame.Angles(0, 0, math.rad(90))
	sinkhole.Parent = ChaosRuntime

	clientEffect("SinkholeStart", { position = center })

	local startSize = 40
	local endSize = 80

	local startTime = os.clock()
	local endTime = startTime + duration

	while os.clock() < endTime do
		countdown("Sinkhole stabilizes in", math.floor(endTime - os.clock()))

		local t = (os.clock() - startTime) / duration
		local currentSize = startSize + (endSize - startSize) * t
		sinkhole.Size = Vector3.new(5, currentSize, currentSize)

		-- Pull players toward center and down
		for _, p in ipairs(getAlivePlayers()) do
			local hrp = getHRP(p)
			local hum = getHumanoid(p)
			if hrp and hum then
				local dist = (Vector3.new(hrp.Position.X, 0, hrp.Position.Z) - Vector3.new(center.X, 0, center.Z)).Magnitude
				if dist < currentSize / 2 then
					-- Pull toward center and down
					local pullDir = (center - hrp.Position).Unit
					local pullForce = (currentSize / 2 - dist) * 5
					hrp:ApplyImpulse(pullDir * pullForce + Vector3.new(0, -pullForce * 0.5, 0))

					-- Damage if too close to center
					if dist < 10 then
						hum:TakeDamage(10)
					end
				end
			end
		end

		task.wait(0.1)
	end

	sinkhole:Destroy()
	countdown("", 0)
	clientEffect("SinkholeEnd")
end

-- ---------------------------------------------------------------------------
-- 32. WEAPON FATIGUE - Weapons deal less damage (affects game mechanics)
-- ---------------------------------------------------------------------------
local function event_WeaponFatigue(center, duration)
	duration = duration or 15
	announce("WEAPON FATIGUE", "Your weapons feel weak...", 2, Color3.fromRGB(150, 130, 100))
	clientEffect("WeaponFatigueStart", { duration = duration, damageMultiplier = 0.3 })

	-- This event primarily tells the client to apply a damage debuff
	-- The actual implementation depends on how weapons work in your game

	local endTime = os.clock() + duration
	while os.clock() < endTime do
		countdown("Weapons recover in", math.floor(endTime - os.clock()))
		task.wait(1)
	end

	countdown("", 0)
	clientEffect("WeaponFatigueEnd")
end

-- ---------------------------------------------------------------------------
-- 33. STORM - Combined rain, wind, and lightning
-- ---------------------------------------------------------------------------
local function event_Storm(center, duration)
	duration = duration or 16
	announce("MASSIVE STORM", "Take cover!", 2, Color3.fromRGB(80, 80, 120))
	clientEffect("StormStart", { duration = duration })

	-- Rain
	local rainPart = Instance.new("Part")
	rainPart.Name = "StormRain"
	rainPart.Anchored = true
	rainPart.CanCollide = false
	rainPart.Transparency = 1
	rainPart.Size = Vector3.new(200, 1, 200)
	rainPart.CFrame = CFrame.new(center + Vector3.new(0, 120, 0))
	rainPart.Parent = ChaosRuntime

	local pe = Instance.new("ParticleEmitter")
	pe.Rate = 1200
	pe.Lifetime = NumberRange.new(1, 1.5)
	pe.Speed = NumberRange.new(100, 120)
	pe.SpreadAngle = Vector2.new(15, 15)
	pe.EmissionDirection = Enum.NormalId.Bottom
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 0) })
	pe.Color = ColorSequence.new(Color3.fromRGB(180, 200, 220))
	pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 0.8) })
	pe.Parent = rainPart

	local endTime = os.clock() + duration
	while os.clock() < endTime do
		countdown("Storm ends in", math.floor(endTime - os.clock()))

		-- Wind gusts
		if math.random() < 0.3 then
			local windDir = Vector3.new(math.random(-1, 1), 0, math.random(-1, 1)).Unit
			for _, p in ipairs(getAlivePlayers()) do
				local hrp = getHRP(p)
				if hrp then
					hrp:ApplyImpulse(windDir * math.random(300, 600))
				end
			end
		end

		-- Lightning strikes
		if math.random() < 0.2 then
			local target = getRandomPlayer()
			if target then
				local hrp = getHRP(target)
				if hrp then
					local strikePos = hrp.Position + Vector3.new(math.random(-15, 15), 0, math.random(-15, 15))
					clientEffect("LightningStrike", { position = strikePos })
					damagePlayersInRadius(strikePos, 10, 20)
				end
			end
		end

		task.wait(0.8)
	end

	rainPart:Destroy()
	countdown("", 0)
	clientEffect("StormEnd")
end

-- ===========================================================================
-- EVENT REGISTRY
-- ===========================================================================

local Events = {
	-- Natural disasters
	meteor = event_MeteorShower,
	meteorshower = event_MeteorShower,
	lightning = event_LightningFury,
	lightningfury = event_LightningFury,
	quake = event_Earthquake,
	earthquake = event_Earthquake,
	tornado = event_Tornado,
	volcano = event_VolcanicEruption,
	volcaniceruption = event_VolcanicEruption,
	storm = event_Storm,
	sinkhole = event_Sinkhole,

	-- Environmental
	fog = event_FogOfWar,
	fogofwar = event_FogOfWar,
	acidrain = event_AcidRain,
	wind = event_WindGusts,
	windgusts = event_WindGusts,
	ice = event_SlipperyGround,
	slippery = event_SlipperyGround,
	lavafloor = event_FloorIsLava,
	floorislava = event_FloorIsLava,

	-- Gravity/Physics
	lowgrav = event_LowGravity,
	lowgravity = event_LowGravity,
	heavygrav = event_HeavyGravity,
	heavygravity = event_HeavyGravity,
	gravityflip = event_GravityFlip,
	gravitywells = event_GravityWells,
	bouncy = event_BouncyWorld,
	bouncyworld = event_BouncyWorld,
	magnet = event_MagneticPull,
	magneticpull = event_MagneticPull,

	-- Player effects
	speed = event_SpeedSurge,
	speedsurge = event_SpeedSurge,
	slowmo = event_TimeWarp,
	timewarp = event_TimeWarp,
	giant = event_GiantMode,
	giantmode = event_GiantMode,
	tiny = event_TinyMode,
	tinymode = event_TinyMode,
	invisible = event_InvisiblePlayers,
	freeze = event_FreezeTag,
	freezetag = event_FreezeTag,
	teleport = event_RandomTeleport,
	randomteleport = event_RandomTeleport,

	-- Screen/visual
	blackout = event_Blackout,
	distortion = event_ScreenDistortion,
	glitch = event_ScreenDistortion,
	reverse = event_ReverseControls,
	reversecontrols = event_ReverseControls,

	-- Zone/survival
	zone = event_SafeZone,
	safezone = event_SafeZone,
	hotpotato = event_HotPotato,

	-- Combat/enemies
	zombie = event_ZombieHorde,
	zombiehorde = event_ZombieHorde,
	golem = event_GolemAttack,
	golemattack = event_GolemAttack,
	weaponfatigue = event_WeaponFatigue,
}

-- Event pools by category for balanced selection
local EventPools = {
	disasters = { "meteor", "lightning", "quake", "tornado", "volcano", "storm", "sinkhole" },
	environmental = { "fog", "acidrain", "wind", "ice", "lavafloor" },
	physics = { "lowgrav", "heavygrav", "gravityflip", "gravitywells", "bouncy", "magnet" },
	playerEffects = { "speed", "slowmo", "giant", "tiny", "invisible", "freeze", "teleport" },
	visual = { "blackout", "distortion", "reverse" },
	survival = { "zone", "hotpotato" },
	combat = { "zombie", "golem", "weaponfatigue" },
}

-- All events for random selection
local AllEvents = {}
for _, pool in pairs(EventPools) do
	for _, event in ipairs(pool) do
		table.insert(AllEvents, event)
	end
end

-- Event durations
local EventDurations = {
	meteor = 12, lightning = 14, quake = 10, tornado = 16, volcano = 15, storm = 16, sinkhole = 12,
	fog = 18, acidrain = 14, wind = 12, ice = 15, lavafloor = 15,
	lowgrav = 15, heavygrav = 12, gravityflip = 8, gravitywells = 14, bouncy = 14, magnet = 12,
	speed = 12, slowmo = 10, giant = 15, tiny = 15, invisible = 12, freeze = 14, teleport = 12,
	blackout = 12, distortion = 10, reverse = 10,
	zone = 25, hotpotato = 20,
	zombie = 18, golem = 20, weaponfatigue = 15,
}

-- ---------------------------------------------------------------------------
-- RUN EVENT
-- ---------------------------------------------------------------------------
local function runEvent(eventKey, center, duration)
	eventKey = tostring(eventKey or ""):lower():gsub("%s+", "")
	local fn = Events[eventKey]
	if not fn then
		return false, "Unknown chaos event: " .. tostring(eventKey)
	end

	duration = duration or EventDurations[eventKey] or 12
	fn(center, duration)
	return true, "OK"
end

-- ---------------------------------------------------------------------------
-- AUTO CHAOS SYSTEM
-- ---------------------------------------------------------------------------
local autoToken = 0
local lastEventCategory = nil

local function startAutoChaos()
	autoToken += 1
	local myToken = autoToken

	task.spawn(function()
		task.wait(8) -- Initial delay

		while myToken == autoToken do
			if GameOn and GameOn.Value ~= true then break end

			local players = getAlivePlayers()
			if #players < 1 then
				task.wait(2)
				continue
			end

			local center = avgCenter(players)

			-- Pick event from different category than last time
			local categories = { "disasters", "environmental", "physics", "playerEffects", "visual", "survival", "combat" }

			-- Filter out last category for variety
			local availableCategories = {}
			for _, cat in ipairs(categories) do
				if cat ~= lastEventCategory then
					table.insert(availableCategories, cat)
				end
			end

			local category = availableCategories[math.random(1, #availableCategories)]
			lastEventCategory = category

			local pool = EventPools[category]
			local eventKey = pool[math.random(1, #pool)]

			debugPrint("Running event:", eventKey, "from category:", category)
			runEvent(eventKey, center, EventDurations[eventKey])

			-- Cooldown
			local cooldown = math.random(CONFIG.MIN_COOLDOWN, CONFIG.MAX_COOLDOWN)
			for _ = 1, cooldown do
				if myToken ~= autoToken then return end
				if GameOn and GameOn.Value ~= true then return end
				task.wait(1)
			end
		end
	end)
end

local function stopAutoChaos()
	autoToken += 1
	cleanupEffects()
end

-- Hook into round system
if GameOn then
	GameOn.Changed:Connect(function()
		if GameOn.Value == true then
			startAutoChaos()
		else
			stopAutoChaos()
		end
	end)
end

-- ---------------------------------------------------------------------------
-- ADMIN API (BindableFunction)
-- ---------------------------------------------------------------------------
ChaosControl.OnInvoke = function(action, caller, payload)
	action = tostring(action or "")

	if action == "Stop" then
		stopAutoChaos()
		return true, "Stopped + cleaned."
	end

	if action == "Cleanup" then
		cleanupEffects()
		return true, "Cleaned."
	end

	if action == "StartHere" then
		local plr = caller
		if typeof(plr) ~= "Instance" or not plr:IsA("Player") then
			return false, "StartHere requires caller Player"
		end
		local hrp = getHRP(plr)
		if not hrp then
			return false, "No HumanoidRootPart"
		end
		local ev = payload and payload.event or "meteor"
		local dur = payload and payload.duration
		task.spawn(function()
			runEvent(ev, hrp.Position, dur)
		end)
		return true, "Spawned " .. tostring(ev)
	end

	if action == "StartAt" then
		local ev = payload and payload.event or "meteor"
		local pos = payload and payload.position
		local dur = payload and payload.duration
		if typeof(pos) ~= "Vector3" then
			return false, "StartAt requires payload.position Vector3"
		end
		task.spawn(function()
			runEvent(ev, pos, dur)
		end)
		return true, "Spawned " .. tostring(ev)
	end

	if action == "List" then
		local eventList = {}
		for key, _ in pairs(Events) do
			table.insert(eventList, key)
		end
		table.sort(eventList)
		return true, eventList
	end

	if action == "AutoOn" then
		startAutoChaos()
		return true, "Auto chaos ON"
	end

	if action == "AutoOff" then
		stopAutoChaos()
		return true, "Auto chaos OFF"
	end

	if action == "Random" then
		local players = getAlivePlayers()
		local center = #players > 0 and avgCenter(players) or Vector3.new(0, 10, 0)
		local eventKey = AllEvents[math.random(1, #AllEvents)]
		task.spawn(function()
			runEvent(eventKey, center)
		end)
		return true, "Started random event: " .. eventKey
	end

	return false, "Unknown action: " .. action
end

print("[ChaosSystem v2.0] Loaded with", #AllEvents, "unique chaos events!")
