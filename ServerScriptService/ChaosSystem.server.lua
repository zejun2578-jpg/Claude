--!nocheck
-- ServerScriptService/ChaosSystem.server.lua
-- ============================================================================
-- ULTIMATE CHAOS SYSTEM v3.0 (Server)
-- Fully self-contained - NO external VFX dependencies required
-- Uses modern physics (LinearVelocity) instead of deprecated BodyMovers
-- ============================================================================

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Debris = game:GetService("Debris")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

-- ═══════════════════════════════════════════════════════════════════════════
-- CONFIGURATION
-- ═══════════════════════════════════════════════════════════════════════════
local CONFIG = {
	MIN_COOLDOWN = 15,
	MAX_COOLDOWN = 25,
	DEBUG_MODE = false,
}

-- ═══════════════════════════════════════════════════════════════════════════
-- REMOTES SETUP
-- ═══════════════════════════════════════════════════════════════════════════
local Remotes = ReplicatedStorage:FindFirstChild("Remotes") or Instance.new("Folder")
Remotes.Name = "Remotes"
Remotes.Parent = ReplicatedStorage

local ChaosEvent = Remotes:FindFirstChild("ChaosEvent") or Instance.new("RemoteEvent")
ChaosEvent.Name = "ChaosEvent"
ChaosEvent.Parent = Remotes

local ChaosControl = Remotes:FindFirstChild("ChaosControl") or Instance.new("BindableFunction")
ChaosControl.Name = "ChaosControl"
ChaosControl.Parent = Remotes

-- ═══════════════════════════════════════════════════════════════════════════
-- ROUND SYSTEM HOOK
-- ═══════════════════════════════════════════════════════════════════════════
local RS = ReplicatedStorage:FindFirstChild("RoundSystemSettings")
local GameOn = RS and RS:FindFirstChild("GameOn")

-- ═══════════════════════════════════════════════════════════════════════════
-- RUNTIME FOLDER
-- ═══════════════════════════════════════════════════════════════════════════
local ChaosRuntime = Workspace:FindFirstChild("ChaosRuntime") or Instance.new("Folder")
ChaosRuntime.Name = "ChaosRuntime"
ChaosRuntime.Parent = Workspace

-- ═══════════════════════════════════════════════════════════════════════════
-- UTILITY FUNCTIONS
-- ═══════════════════════════════════════════════════════════════════════════
local function log(...)
	if CONFIG.DEBUG_MODE then
		print("[Chaos]", ...)
	end
end

local function getCharacter(plr)
	return plr and plr.Character
end

local function getHRP(plr)
	local char = getCharacter(plr)
	return char and char:FindFirstChild("HumanoidRootPart")
end

local function getHumanoid(plr)
	local char = getCharacter(plr)
	return char and char:FindFirstChildOfClass("Humanoid")
end

local function isAlive(plr)
	local hum = getHumanoid(plr)
	return hum and hum.Health > 0
end

local function getAlivePlayers()
	local list = {}
	for _, p in ipairs(Players:GetPlayers()) do
		if isAlive(p) then
			table.insert(list, p)
		end
	end
	return list
end

local function getRandomPlayer()
	local alive = getAlivePlayers()
	return #alive > 0 and alive[math.random(#alive)] or nil
end

local function getPlayersCenter()
	local sum, count = Vector3.zero, 0
	for _, p in ipairs(getAlivePlayers()) do
		local hrp = getHRP(p)
		if hrp then
			sum = sum + hrp.Position
			count = count + 1
		end
	end
	return count > 0 and (sum / count) or Vector3.new(0, 10, 0)
end

local function rayDown(origin, maxDist)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = {ChaosRuntime}
	local result = Workspace:Raycast(origin, Vector3.new(0, -(maxDist or 500), 0), params)
	return result and result.Position or (origin - Vector3.new(0, 50, 0))
end

local function clearRuntime()
	for _, child in ipairs(ChaosRuntime:GetChildren()) do
		child:Destroy()
	end
end

-- ═══════════════════════════════════════════════════════════════════════════
-- CLIENT COMMUNICATION
-- ═══════════════════════════════════════════════════════════════════════════
local function fireAll(data)
	ChaosEvent:FireAllClients(data)
end

local function firePlayer(plr, data)
	ChaosEvent:FireClient(plr, data)
end

local function announce(title, subtitle, duration, color)
	fireAll({
		type = "announce",
		title = title,
		subtitle = subtitle or "",
		duration = duration or 3,
		color = color and {color.R, color.G, color.B} or {1, 0.4, 0.4}
	})
end

local function countdown(text, seconds)
	fireAll({
		type = "countdown",
		text = seconds > 0 and text or "",
		seconds = seconds
	})
end

local function screenEffect(effectType, data)
	data = data or {}
	data.type = "effect"
	data.effect = effectType
	fireAll(data)
end

local function cleanup()
	fireAll({ type = "cleanup" })
	clearRuntime()
end

-- ═══════════════════════════════════════════════════════════════════════════
-- DAMAGE HELPERS
-- ═══════════════════════════════════════════════════════════════════════════
local function damagePlayer(plr, amount)
	local hum = getHumanoid(plr)
	if hum then
		hum:TakeDamage(amount)
	end
end

local function damageInRadius(center, radius, damage)
	for _, p in ipairs(getAlivePlayers()) do
		local hrp = getHRP(p)
		if hrp and (hrp.Position - center).Magnitude <= radius then
			damagePlayer(p, damage)
		end
	end
end

local function damageAll(damage)
	for _, p in ipairs(getAlivePlayers()) do
		damagePlayer(p, damage)
	end
end

-- ═══════════════════════════════════════════════════════════════════════════
-- PHYSICS HELPERS (Modern - uses LinearVelocity)
-- ═══════════════════════════════════════════════════════════════════════════
local function applyImpulse(hrp, velocity, duration)
	if not hrp then return end

	local attachment = hrp:FindFirstChild("RootAttachment") or Instance.new("Attachment")
	attachment.Name = "RootAttachment"
	attachment.Parent = hrp

	local lv = Instance.new("LinearVelocity")
	lv.Name = "ChaosImpulse"
	lv.Attachment0 = attachment
	lv.VectorVelocity = velocity
	lv.MaxForce = 50000
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.Parent = hrp

	Debris:AddItem(lv, duration or 0.3)
	return lv
end

local function pushFromCenter(center, radius, force)
	for _, p in ipairs(getAlivePlayers()) do
		local hrp = getHRP(p)
		if hrp then
			local offset = hrp.Position - center
			local dist = offset.Magnitude
			if dist <= radius and dist > 0.1 then
				local dir = offset.Unit
				local strength = (1 - dist/radius) * force
				applyImpulse(hrp, dir * strength + Vector3.new(0, strength * 0.3, 0), 0.3)
			end
		end
	end
end

local function pullToCenter(center, radius, force)
	for _, p in ipairs(getAlivePlayers()) do
		local hrp = getHRP(p)
		if hrp then
			local offset = center - hrp.Position
			local dist = offset.Magnitude
			if dist <= radius and dist > 2 then
				local dir = offset.Unit
				local strength = (1 - dist/radius) * force
				applyImpulse(hrp, dir * strength, 0.2)
			end
		end
	end
end

-- ═══════════════════════════════════════════════════════════════════════════
-- VFX CREATION HELPERS (Self-contained - no external assets needed)
-- ═══════════════════════════════════════════════════════════════════════════
local function createMeteor(size)
	local meteor = Instance.new("Part")
	meteor.Name = "Meteor"
	meteor.Shape = Enum.PartType.Ball
	meteor.Size = Vector3.new(size, size, size)
	meteor.Material = Enum.Material.Basalt
	meteor.Color = Color3.fromRGB(60, 40, 30)
	meteor.Anchored = false
	meteor.CanCollide = true

	-- Fire effect
	local fire = Instance.new("Fire")
	fire.Size = size * 1.5
	fire.Heat = size * 2
	fire.Color = Color3.fromRGB(255, 150, 50)
	fire.SecondaryColor = Color3.fromRGB(255, 80, 20)
	fire.Parent = meteor

	-- Light
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 150, 50)
	light.Brightness = 2
	light.Range = size * 4
	light.Parent = meteor

	-- Smoke trail
	local smoke = Instance.new("Smoke")
	smoke.Size = size
	smoke.Opacity = 0.5
	smoke.Color = Color3.fromRGB(50, 50, 50)
	smoke.RiseVelocity = -5
	smoke.Parent = meteor

	return meteor
end

local function createExplosion(position, radius, damage)
	-- Visual explosion
	local explosion = Instance.new("Explosion")
	explosion.Position = position
	explosion.BlastRadius = radius
	explosion.BlastPressure = 0 -- No physics damage to map
	explosion.DestroyJointRadiusPercent = 0
	explosion.Parent = Workspace

	-- Damage players
	damageInRadius(position, radius, damage)

	-- Push players
	pushFromCenter(position, radius * 1.2, 80)

	-- Screen shake for nearby players
	for _, p in ipairs(getAlivePlayers()) do
		local hrp = getHRP(p)
		if hrp then
			local dist = (hrp.Position - position).Magnitude
			if dist <= radius * 3 then
				local intensity = math.clamp(1 - dist/(radius*3), 0.2, 1)
				firePlayer(p, { type = "effect", effect = "shake", intensity = intensity, duration = 0.4 })
			end
		end
	end
end

local function createLightningBolt(startPos, endPos)
	local bolt = Instance.new("Part")
	bolt.Name = "LightningBolt"
	bolt.Anchored = true
	bolt.CanCollide = false
	bolt.Transparency = 1
	bolt.Size = Vector3.new(1, 1, 1)
	bolt.CFrame = CFrame.new(endPos)
	bolt.Parent = ChaosRuntime

	local a0 = Instance.new("Attachment")
	a0.WorldPosition = startPos
	a0.Parent = bolt

	local a1 = Instance.new("Attachment")
	a1.WorldPosition = endPos
	a1.Parent = bolt

	local beam = Instance.new("Beam")
	beam.Attachment0 = a0
	beam.Attachment1 = a1
	beam.FaceCamera = true
	beam.Width0 = 3
	beam.Width1 = 3
	beam.LightEmission = 1
	beam.Brightness = 5
	beam.Color = ColorSequence.new(Color3.fromRGB(200, 220, 255))
	beam.Transparency = NumberSequence.new(0)
	beam.Parent = bolt

	-- Bright flash
	local light = Instance.new("PointLight")
	light.Brightness = 8
	light.Range = 80
	light.Color = Color3.fromRGB(200, 220, 255)
	light.Parent = bolt

	-- Fade out by tweening width (Transparency is NumberSequence, can't tween)
	task.delay(0.1, function()
		TweenService:Create(beam, TweenInfo.new(0.15), { Width0 = 0, Width1 = 0 }):Play()
		TweenService:Create(light, TweenInfo.new(0.15), { Brightness = 0 }):Play()
	end)

	Debris:AddItem(bolt, 0.3)
	return bolt
end

local function createWarningCircle(position, radius, duration, color)
	local circle = Instance.new("Part")
	circle.Name = "WarningCircle"
	circle.Shape = Enum.PartType.Cylinder
	circle.Size = Vector3.new(0.5, radius * 2, radius * 2)
	circle.Material = Enum.Material.Neon
	circle.Color = color or Color3.fromRGB(255, 100, 100)
	circle.Anchored = true
	circle.CanCollide = false
	circle.Transparency = 0.5
	circle.CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90))
	circle.Parent = ChaosRuntime

	-- Pulsing effect
	task.spawn(function()
		local startTime = os.clock()
		while circle.Parent and os.clock() - startTime < duration do
			local t = (os.clock() - startTime) / duration
			local pulse = 1 + math.sin(os.clock() * 10) * 0.2
			circle.Size = Vector3.new(0.5, radius * 2 * pulse, radius * 2 * pulse)
			circle.Transparency = 0.3 + t * 0.5
			task.wait()
		end
	end)

	Debris:AddItem(circle, duration)
	return circle
end

local function createLavaPool(position, radius, lifetime)
	local pool = Instance.new("Part")
	pool.Name = "LavaPool"
	pool.Shape = Enum.PartType.Cylinder
	pool.Size = Vector3.new(2, radius * 2, radius * 2)
	pool.Material = Enum.Material.Neon
	pool.Color = Color3.fromRGB(255, 100, 0)
	pool.Anchored = true
	pool.CanCollide = false
	pool.CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90))
	pool.Parent = ChaosRuntime

	-- Damage on touch
	local damageCD = {}
	pool.Touched:Connect(function(hit)
		local plr = Players:GetPlayerFromCharacter(hit.Parent)
		if plr and not damageCD[plr] then
			damageCD[plr] = true
			damagePlayer(plr, 20)
			firePlayer(plr, { type = "effect", effect = "burn" })
			task.delay(0.5, function() damageCD[plr] = nil end)
		end
	end)

	-- Fire particles
	local fire = Instance.new("Fire")
	fire.Size = radius
	fire.Heat = 10
	fire.Color = Color3.fromRGB(255, 150, 0)
	fire.Parent = pool

	-- Light
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 100, 0)
	light.Brightness = 2
	light.Range = radius * 3
	light.Parent = pool

	Debris:AddItem(pool, lifetime)
	return pool
end

-- ═══════════════════════════════════════════════════════════════════════════
-- CHAOS EVENTS
-- ═══════════════════════════════════════════════════════════════════════════

-- ───────────────────────────────────────────────────────────────────────────
-- 1. METEOR SHOWER
-- ───────────────────────────────────────────────────────────────────────────
local function event_MeteorShower(center, duration)
	duration = duration or 12
	announce("METEOR SHOWER", "Watch the skies!", 2.5, Color3.fromRGB(255, 120, 50))
	screenEffect("colorshift", { color = {1, 0.9, 0.8}, intensity = 0.2 })

	local endTime = os.clock() + duration
	while os.clock() < endTime do
		countdown("Meteors stop in", math.ceil(endTime - os.clock()))

		local target = getRandomPlayer()
		if not target then break end

		local hrp = getHRP(target)
		local targetPos = hrp and hrp.Position or center
		targetPos = targetPos + Vector3.new(math.random(-15, 15), 0, math.random(-15, 15))

		-- Ground position
		local groundPos = rayDown(targetPos + Vector3.new(0, 50, 0), 200)

		-- Warning circle
		createWarningCircle(groundPos + Vector3.new(0, 0.5, 0), 8, 1.2, Color3.fromRGB(255, 150, 50))

		task.wait(1)

		-- Spawn meteor
		local meteorSize = math.random(4, 7)
		local meteor = createMeteor(meteorSize)
		meteor.CFrame = CFrame.new(groundPos + Vector3.new(math.random(-5, 5), 120, math.random(-5, 5)))
		meteor.Parent = ChaosRuntime
		meteor:SetNetworkOwner(nil)

		-- Apply downward velocity
		local attachment = Instance.new("Attachment")
		attachment.Parent = meteor

		local lv = Instance.new("LinearVelocity")
		lv.Attachment0 = attachment
		lv.VectorVelocity = Vector3.new(math.random(-20, 20), -150, math.random(-20, 20))
		lv.MaxForce = math.huge
		lv.Parent = meteor

		-- Impact detection
		local impacted = false
		meteor.Touched:Connect(function(hit)
			if impacted or hit:IsDescendantOf(ChaosRuntime) then return end
			impacted = true

			local pos = meteor.Position
			createExplosion(pos, 15, 35)
			screenEffect("shake", { intensity = 0.8, duration = 0.5 })
			meteor:Destroy()
		end)

		Debris:AddItem(meteor, 5)
		task.wait(math.random(8, 14) / 10)
	end

	countdown("", 0)
	screenEffect("colorshift_end")
end

-- ───────────────────────────────────────────────────────────────────────────
-- 2. LIGHTNING FURY
-- ───────────────────────────────────────────────────────────────────────────
local function event_LightningFury(center, duration)
	duration = duration or 14
	announce("LIGHTNING FURY", "Dodge the strikes!", 2.5, Color3.fromRGB(180, 200, 255))
	screenEffect("darken", { intensity = 0.3 })

	local endTime = os.clock() + duration
	while os.clock() < endTime do
		countdown("Lightning stops in", math.ceil(endTime - os.clock()))

		local target = getRandomPlayer()
		if not target then break end

		local hrp = getHRP(target)
		local strikePos = hrp and hrp.Position or center
		strikePos = strikePos + Vector3.new(math.random(-8, 8), 0, math.random(-8, 8))

		local groundPos = rayDown(strikePos + Vector3.new(0, 20, 0), 100)

		-- Warning
		createWarningCircle(groundPos + Vector3.new(0, 0.3, 0), 6, 0.7, Color3.fromRGB(180, 200, 255))
		fireAll({ type = "effect", effect = "lightning_warning", position = {groundPos.X, groundPos.Y, groundPos.Z} })

		task.wait(0.6)

		-- Strike!
		local skyPos = groundPos + Vector3.new(0, 200, 0)
		createLightningBolt(skyPos, groundPos)

		-- Flash screen
		screenEffect("flash", { color = {1, 1, 1}, intensity = 0.6, duration = 0.1 })

		-- Damage
		damageInRadius(groundPos, 10, 30)
		pushFromCenter(groundPos, 15, 50)

		task.wait(0.4)
	end

	countdown("", 0)
	screenEffect("darken_end")
end

-- ───────────────────────────────────────────────────────────────────────────
-- 3. EARTHQUAKE
-- ───────────────────────────────────────────────────────────────────────────
local function event_Earthquake(center, duration)
	duration = duration or 10
	announce("EARTHQUAKE", "The ground trembles!", 2.5, Color3.fromRGB(150, 120, 80))

	-- Spawn debris rocks
	local groundY = rayDown(center + Vector3.new(0, 50, 0), 200).Y
	for i = 1, 12 do
		local rock = Instance.new("Part")
		rock.Name = "DebrisRock"
		rock.Size = Vector3.new(math.random(2, 4), math.random(2, 3), math.random(2, 4))
		rock.Material = Enum.Material.Slate
		rock.Color = Color3.fromRGB(80 + math.random(20), 70 + math.random(20), 60 + math.random(20))
		rock.Anchored = false
		rock.CFrame = CFrame.new(
			center.X + math.random(-35, 35),
			groundY + 1,
			center.Z + math.random(-35, 35)
		) * CFrame.Angles(math.random() * math.pi, math.random() * math.pi, math.random() * math.pi)
		rock.Parent = ChaosRuntime

		-- Erupt upward
		local attachment = Instance.new("Attachment")
		attachment.Parent = rock
		local lv = Instance.new("LinearVelocity")
		lv.Attachment0 = attachment
		lv.VectorVelocity = Vector3.new(math.random(-30, 30), math.random(40, 80), math.random(-30, 30))
		lv.MaxForce = 10000
		lv.Parent = rock
		Debris:AddItem(lv, 0.5)
		Debris:AddItem(rock, duration + 2)
	end

	-- Continuous shake and damage
	local endTime = os.clock() + duration
	while os.clock() < endTime do
		countdown("Earthquake ends in", math.ceil(endTime - os.clock()))

		-- Screen shake
		screenEffect("shake", { intensity = 0.6 + math.random() * 0.4, duration = 0.3 })

		-- Damage grounded players
		for _, p in ipairs(getAlivePlayers()) do
			local hrp = getHRP(p)
			if hrp then
				local groundCheck = rayDown(hrp.Position + Vector3.new(0, 1, 0), 5)
				if groundCheck then
					damagePlayer(p, 3)
				end
			end
		end

		-- Random stumble
		if math.random() < 0.3 then
			for _, p in ipairs(getAlivePlayers()) do
				local hrp = getHRP(p)
				if hrp then
					applyImpulse(hrp, Vector3.new(math.random(-20, 20), 10, math.random(-20, 20)), 0.2)
				end
			end
		end

		task.wait(0.8)
	end

	countdown("", 0)
end

-- ───────────────────────────────────────────────────────────────────────────
-- 4. TORNADO
-- ───────────────────────────────────────────────────────────────────────────
local function event_Tornado(center, duration)
	duration = duration or 16
	announce("TORNADO", "Run for your life!", 2.5, Color3.fromRGB(120, 120, 120))
	screenEffect("darken", { intensity = 0.25 })

	-- Create tornado visual
	local tornadoBase = Instance.new("Part")
	tornadoBase.Name = "TornadoBase"
	tornadoBase.Anchored = true
	tornadoBase.CanCollide = false
	tornadoBase.Transparency = 1
	tornadoBase.Size = Vector3.new(1, 1, 1)
	tornadoBase.CFrame = CFrame.new(center)
	tornadoBase.Parent = ChaosRuntime

	-- Particle funnel
	local particles = {}
	for i = 1, 3 do
		local ring = Instance.new("Part")
		ring.Name = "TornadoRing" .. i
		ring.Shape = Enum.PartType.Cylinder
		ring.Size = Vector3.new(5 + i * 8, 15 + i * 5, 15 + i * 5)
		ring.Material = Enum.Material.SmoothPlastic
		ring.Color = Color3.fromRGB(100, 100, 100)
		ring.Transparency = 0.6 + i * 0.1
		ring.Anchored = true
		ring.CanCollide = false
		ring.CFrame = CFrame.new(center + Vector3.new(0, i * 20, 0)) * CFrame.Angles(0, 0, math.rad(90))
		ring.Parent = ChaosRuntime
		table.insert(particles, ring)
	end

	-- Debris particles
	local debris = Instance.new("ParticleEmitter")
	debris.Rate = 50
	debris.Lifetime = NumberRange.new(2, 4)
	debris.Speed = NumberRange.new(20, 40)
	debris.SpreadAngle = Vector2.new(180, 180)
	debris.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(1, 0.5)
	})
	debris.Color = ColorSequence.new(Color3.fromRGB(100, 90, 80))
	debris.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.5),
		NumberSequenceKeypoint.new(1, 1)
	})
	debris.Parent = tornadoBase

	local tornadoPos = center
	local startTime = os.clock()
	local endTime = startTime + duration

	while os.clock() < endTime do
		countdown("Tornado dissipates in", math.ceil(endTime - os.clock()))

		-- Move tornado randomly
		tornadoPos = tornadoPos + Vector3.new(math.random(-3, 3), 0, math.random(-3, 3))
		tornadoBase.CFrame = CFrame.new(tornadoPos)

		-- Update ring positions with rotation
		local angle = os.clock() * 3
		for i, ring in ipairs(particles) do
			ring.CFrame = CFrame.new(tornadoPos + Vector3.new(0, i * 20, 0))
				* CFrame.Angles(0, angle + i, math.rad(90))
		end

		-- Pull and spin players
		for _, p in ipairs(getAlivePlayers()) do
			local hrp = getHRP(p)
			if hrp then
				local offset = tornadoPos - hrp.Position
				local dist = offset.Magnitude

				if dist < 45 and dist > 2 then
					-- Pull toward center
					local pullDir = offset.Unit
					local pullStrength = (45 - dist) * 1.5

					-- Spin around tornado (perpendicular force)
					local spinDir = Vector3.new(-pullDir.Z, 0, pullDir.X)
					local spinStrength = pullStrength * 1.5

					-- Lift up
					local liftStrength = pullStrength * 0.8

					local totalForce = pullDir * pullStrength + spinDir * spinStrength + Vector3.new(0, liftStrength, 0)
					applyImpulse(hrp, totalForce, 0.15)

					-- Damage in core
					if dist < 12 then
						damagePlayer(p, 6)
					end
				end
			end
		end

		task.wait(0.1)
	end

	-- Cleanup
	tornadoBase:Destroy()
	for _, ring in ipairs(particles) do
		ring:Destroy()
	end

	countdown("", 0)
	screenEffect("darken_end")
end

-- ───────────────────────────────────────────────────────────────────────────
-- 5. VOLCANIC ERUPTION
-- ───────────────────────────────────────────────────────────────────────────
local function event_VolcanicEruption(center, duration)
	duration = duration or 15
	announce("VOLCANIC ERUPTION", "Lava incoming!", 2.5, Color3.fromRGB(255, 100, 0))
	screenEffect("colorshift", { color = {1, 0.7, 0.5}, intensity = 0.3 })

	local endTime = os.clock() + duration
	while os.clock() < endTime do
		countdown("Eruption ends in", math.ceil(endTime - os.clock()))

		-- Spawn lava bombs targeting players
		for i = 1, 2 do
			local target = getRandomPlayer()
			if not target then break end

			local hrp = getHRP(target)
			local targetPos = hrp and hrp.Position or center
			targetPos = targetPos + Vector3.new(math.random(-15, 15), 0, math.random(-15, 15))

			-- Create lava bomb
			local bomb = Instance.new("Part")
			bomb.Name = "LavaBomb"
			bomb.Shape = Enum.PartType.Ball
			bomb.Size = Vector3.new(4, 4, 4)
			bomb.Material = Enum.Material.Neon
			bomb.Color = Color3.fromRGB(255, 100, 0)
			bomb.Anchored = false
			bomb.CFrame = CFrame.new(center + Vector3.new(math.random(-20, 20), 80, math.random(-20, 20)))
			bomb.Parent = ChaosRuntime
			bomb:SetNetworkOwner(nil)

			-- Fire effect
			local fire = Instance.new("Fire")
			fire.Size = 8
			fire.Heat = 15
			fire.Color = Color3.fromRGB(255, 150, 0)
			fire.Parent = bomb

			-- Light
			local light = Instance.new("PointLight")
			light.Color = Color3.fromRGB(255, 100, 0)
			light.Brightness = 3
			light.Range = 20
			light.Parent = bomb

			-- Arc toward target
			local dir = (targetPos - bomb.Position).Unit
			local attachment = Instance.new("Attachment")
			attachment.Parent = bomb
			local lv = Instance.new("LinearVelocity")
			lv.Attachment0 = attachment
			lv.VectorVelocity = dir * 60 + Vector3.new(0, 40, 0)
			lv.MaxForce = 20000
			lv.Parent = bomb
			Debris:AddItem(lv, 0.8)

			-- Impact
			local impacted = false
			bomb.Touched:Connect(function(hit)
				if impacted or hit:IsDescendantOf(ChaosRuntime) then return end
				impacted = true

				local pos = bomb.Position
				createExplosion(pos, 10, 25)
				createLavaPool(rayDown(pos, 20), 8, 8)
				bomb:Destroy()
			end)

			Debris:AddItem(bomb, 6)
		end

		-- Screen shake
		screenEffect("shake", { intensity = 0.3, duration = 0.2 })

		task.wait(1.2)
	end

	countdown("", 0)
	screenEffect("colorshift_end")
end

-- ───────────────────────────────────────────────────────────────────────────
-- 6. FOG OF WAR
-- ───────────────────────────────────────────────────────────────────────────
local function event_FogOfWar(center, duration)
	duration = duration or 16
	announce("FOG OF WAR", "Visibility reduced!", 2.5, Color3.fromRGB(180, 180, 180))
	screenEffect("fog", { density = 0.08, color = {0.7, 0.7, 0.7} })

	local endTime = os.clock() + duration
	while os.clock() < endTime do
		countdown("Fog clears in", math.ceil(endTime - os.clock()))
		task.wait(1)
	end

	countdown("", 0)
	screenEffect("fog_end")
end

-- ───────────────────────────────────────────────────────────────────────────
-- 7. ACID RAIN
-- ───────────────────────────────────────────────────────────────────────────
local function event_AcidRain(center, duration)
	duration = duration or 14
	announce("ACID RAIN", "Find cover!", 2.5, Color3.fromRGB(100, 255, 100))
	screenEffect("colorshift", { color = {0.7, 1, 0.7}, intensity = 0.25 })

	-- Rain emitter
	local rainPart = Instance.new("Part")
	rainPart.Name = "AcidRainEmitter"
	rainPart.Anchored = true
	rainPart.CanCollide = false
	rainPart.Transparency = 1
	rainPart.Size = Vector3.new(120, 1, 120)
	rainPart.CFrame = CFrame.new(center + Vector3.new(0, 80, 0))
	rainPart.Parent = ChaosRuntime

	local rain = Instance.new("ParticleEmitter")
	rain.Rate = 500
	rain.Lifetime = NumberRange.new(1, 1.5)
	rain.Speed = NumberRange.new(80, 100)
	rain.SpreadAngle = Vector2.new(5, 5)
	rain.EmissionDirection = Enum.NormalId.Bottom
	rain.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.3),
		NumberSequenceKeypoint.new(1, 0.1)
	})
	rain.Color = ColorSequence.new(Color3.fromRGB(100, 255, 100))
	rain.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.3),
		NumberSequenceKeypoint.new(1, 0.8)
	})
	rain.LightEmission = 0.3
	rain.Parent = rainPart

	local endTime = os.clock() + duration
	while os.clock() < endTime do
		countdown("Acid rain stops in", math.ceil(endTime - os.clock()))

		-- Damage players not under cover
		for _, p in ipairs(getAlivePlayers()) do
			local hrp = getHRP(p)
			if hrp then
				local coverParams = RaycastParams.new()
				coverParams.FilterType = Enum.RaycastFilterType.Exclude
				coverParams.FilterDescendantsInstances = {p.Character, ChaosRuntime}
				local coverCheck = Workspace:Raycast(hrp.Position + Vector3.new(0, 3, 0), Vector3.new(0, 100, 0), coverParams)

				if not coverCheck then
					-- No roof above - take acid damage
					damagePlayer(p, 5)
					firePlayer(p, { type = "effect", effect = "acid_burn" })
				end
			end
		end

		task.wait(1)
	end

	rainPart:Destroy()
	countdown("", 0)
	screenEffect("colorshift_end")
end

-- ───────────────────────────────────────────────────────────────────────────
-- 8. LOW GRAVITY
-- ───────────────────────────────────────────────────────────────────────────
local function event_LowGravity(center, duration)
	duration = duration or 15
	announce("LOW GRAVITY", "Float like a feather!", 2.5, Color3.fromRGB(150, 180, 255))

	local oldGravity = Workspace.Gravity
	Workspace.Gravity = 50
	screenEffect("colorshift", { color = {0.85, 0.9, 1}, intensity = 0.15 })

	local endTime = os.clock() + duration
	while os.clock() < endTime do
		countdown("Gravity normalizes in", math.ceil(endTime - os.clock()))
		task.wait(1)
	end

	Workspace.Gravity = oldGravity
	countdown("", 0)
	screenEffect("colorshift_end")
end

-- ───────────────────────────────────────────────────────────────────────────
-- 9. HEAVY GRAVITY
-- ───────────────────────────────────────────────────────────────────────────
local function event_HeavyGravity(center, duration)
	duration = duration or 12
	announce("HEAVY GRAVITY", "You feel heavier...", 2.5, Color3.fromRGB(100, 80, 80))

	local oldGravity = Workspace.Gravity
	Workspace.Gravity = 400
	screenEffect("colorshift", { color = {0.8, 0.7, 0.7}, intensity = 0.2 })
	screenEffect("blur", { intensity = 4 })

	-- Reduce jump power
	local originalJumps = {}
	for _, p in ipairs(getAlivePlayers()) do
		local hum = getHumanoid(p)
		if hum then
			originalJumps[p] = hum.JumpPower
			hum.JumpPower = hum.JumpPower * 0.4
		end
	end

	local endTime = os.clock() + duration
	while os.clock() < endTime do
		countdown("Heavy gravity ends in", math.ceil(endTime - os.clock()))
		task.wait(1)
	end

	Workspace.Gravity = oldGravity

	-- Restore jump power
	for p, jp in pairs(originalJumps) do
		local hum = getHumanoid(p)
		if hum then
			hum.JumpPower = jp
		end
	end

	countdown("", 0)
	screenEffect("colorshift_end")
	screenEffect("blur_end")
end

-- ───────────────────────────────────────────────────────────────────────────
-- 10. BLACKOUT
-- ───────────────────────────────────────────────────────────────────────────
local function event_Blackout(center, duration)
	duration = duration or 12
	announce("BLACKOUT", "Lights out!", 2.5, Color3.fromRGB(30, 30, 50))
	screenEffect("blackout", { intensity = 0.95 })

	local endTime = os.clock() + duration
	while os.clock() < endTime do
		countdown("Lights return in", math.ceil(endTime - os.clock()))
		task.wait(1)
	end

	countdown("", 0)
	screenEffect("blackout_end")
end

-- ───────────────────────────────────────────────────────────────────────────
-- 11. SAFE ZONE (Shrinking Circle)
-- ───────────────────────────────────────────────────────────────────────────
local function event_SafeZone(center, duration)
	duration = duration or 25
	announce("SHRINKING ZONE", "Stay inside!", 2.5, Color3.fromRGB(255, 150, 50))

	local startRadius = 100
	local endRadius = 20
	local startTime = os.clock()
	local endTime = startTime + duration

	-- Create zone visual
	local zone = Instance.new("Part")
	zone.Name = "SafeZone"
	zone.Shape = Enum.PartType.Cylinder
	zone.Size = Vector3.new(3, startRadius * 2, startRadius * 2)
	zone.Material = Enum.Material.ForceField
	zone.Color = Color3.fromRGB(255, 150, 50)
	zone.Transparency = 0.7
	zone.Anchored = true
	zone.CanCollide = false
	zone.CFrame = CFrame.new(center) * CFrame.Angles(0, 0, math.rad(90))
	zone.Parent = ChaosRuntime

	fireAll({ type = "zone_start", center = {center.X, center.Y, center.Z}, startRadius = startRadius, endRadius = endRadius, duration = duration })

	while os.clock() < endTime do
		local t = (os.clock() - startTime) / duration
		local currentRadius = startRadius + (endRadius - startRadius) * t

		countdown("Zone shrinking", math.ceil(endTime - os.clock()))

		-- Update visual
		zone.Size = Vector3.new(3, currentRadius * 2, currentRadius * 2)

		-- Damage outside
		for _, p in ipairs(getAlivePlayers()) do
			local hrp = getHRP(p)
			if hrp then
				local dist = (Vector3.new(hrp.Position.X, 0, hrp.Position.Z) - Vector3.new(center.X, 0, center.Z)).Magnitude
				if dist > currentRadius then
					damagePlayer(p, 6)
					firePlayer(p, { type = "effect", effect = "zone_damage" })
				end
			end
		end

		task.wait(1)
	end

	zone:Destroy()
	countdown("", 0)
	fireAll({ type = "zone_end" })
end

-- ───────────────────────────────────────────────────────────────────────────
-- 12. WIND GUSTS
-- ───────────────────────────────────────────────────────────────────────────
local function event_WindGusts(center, duration)
	duration = duration or 12
	announce("WIND GUSTS", "Hold your ground!", 2.5, Color3.fromRGB(200, 220, 255))

	local endTime = os.clock() + duration
	while os.clock() < endTime do
		countdown("Wind calms in", math.ceil(endTime - os.clock()))

		-- Random powerful gust
		local windDir = Vector3.new(math.random(-10, 10), 0, math.random(-10, 10)).Unit
		local windForce = math.random(60, 120)

		fireAll({ type = "effect", effect = "wind_gust", direction = {windDir.X, windDir.Y, windDir.Z} })

		for _, p in ipairs(getAlivePlayers()) do
			local hrp = getHRP(p)
			if hrp then
				applyImpulse(hrp, windDir * windForce + Vector3.new(0, windForce * 0.2, 0), 0.4)
			end
		end

		task.wait(math.random(12, 25) / 10)
	end

	countdown("", 0)
end

-- ───────────────────────────────────────────────────────────────────────────
-- 13. SLIPPERY GROUND (Ice)
-- ───────────────────────────────────────────────────────────────────────────
local function event_SlipperyGround(center, duration)
	duration = duration or 14
	announce("SLIPPERY GROUND", "Watch your step!", 2.5, Color3.fromRGB(180, 220, 255))
	screenEffect("colorshift", { color = {0.85, 0.95, 1}, intensity = 0.15 })

	local originalProps = {}

	for _, p in ipairs(getAlivePlayers()) do
		local char = getCharacter(p)
		if char then
			for _, part in ipairs(char:GetDescendants()) do
				if part:IsA("BasePart") then
					originalProps[part] = part.CustomPhysicalProperties
					part.CustomPhysicalProperties = PhysicalProperties.new(0.3, 0, 0.05, 1, 1)
				end
			end
		end
	end

	local endTime = os.clock() + duration
	while os.clock() < endTime do
		countdown("Ice melts in", math.ceil(endTime - os.clock()))
		task.wait(1)
	end

	-- Restore
	for part, props in pairs(originalProps) do
		if part and part.Parent then
			part.CustomPhysicalProperties = props or PhysicalProperties.new(0.5, 0.3, 0.5)
		end
	end

	countdown("", 0)
	screenEffect("colorshift_end")
end

-- ───────────────────────────────────────────────────────────────────────────
-- 14. SPEED SURGE
-- ───────────────────────────────────────────────────────────────────────────
local function event_SpeedSurge(center, duration)
	duration = duration or 12
	announce("SPEED SURGE", "Gotta go fast!", 2.5, Color3.fromRGB(255, 255, 100))
	screenEffect("colorshift", { color = {1, 1, 0.8}, intensity = 0.15 })

	local originalSpeeds = {}
	for _, p in ipairs(getAlivePlayers()) do
		local hum = getHumanoid(p)
		if hum then
			originalSpeeds[p] = { walk = hum.WalkSpeed, jump = hum.JumpPower }
			hum.WalkSpeed = 45
			hum.JumpPower = 70
		end
	end

	local endTime = os.clock() + duration
	while os.clock() < endTime do
		countdown("Speed normalizes in", math.ceil(endTime - os.clock()))
		task.wait(1)
	end

	for p, speeds in pairs(originalSpeeds) do
		local hum = getHumanoid(p)
		if hum then
			hum.WalkSpeed = speeds.walk
			hum.JumpPower = speeds.jump
		end
	end

	countdown("", 0)
	screenEffect("colorshift_end")
end

-- ───────────────────────────────────────────────────────────────────────────
-- 15. TIME WARP (Slow Motion)
-- ───────────────────────────────────────────────────────────────────────────
local function event_TimeWarp(center, duration)
	duration = duration or 10
	announce("TIME WARP", "Everything slows...", 2.5, Color3.fromRGB(150, 150, 255))
	screenEffect("colorshift", { color = {0.8, 0.8, 1}, intensity = 0.2 })
	screenEffect("blur", { intensity = 6 })

	local originalSpeeds = {}
	for _, p in ipairs(getAlivePlayers()) do
		local hum = getHumanoid(p)
		if hum then
			originalSpeeds[p] = { walk = hum.WalkSpeed, jump = hum.JumpPower }
			hum.WalkSpeed = hum.WalkSpeed * 0.35
			hum.JumpPower = hum.JumpPower * 0.5
		end
	end

	local endTime = os.clock() + duration
	while os.clock() < endTime do
		countdown("Time normalizes in", math.ceil(endTime - os.clock()))
		task.wait(1)
	end

	for p, speeds in pairs(originalSpeeds) do
		local hum = getHumanoid(p)
		if hum then
			hum.WalkSpeed = speeds.walk
			hum.JumpPower = speeds.jump
		end
	end

	countdown("", 0)
	screenEffect("colorshift_end")
	screenEffect("blur_end")
end

-- ───────────────────────────────────────────────────────────────────────────
-- 16. RANDOM TELEPORT
-- ───────────────────────────────────────────────────────────────────────────
local function event_RandomTeleport(center, duration)
	duration = duration or 12
	announce("CHAOS TELEPORT", "Where will you end up?", 2.5, Color3.fromRGB(200, 100, 255))

	local endTime = os.clock() + duration
	while os.clock() < endTime do
		countdown("Teleporting stops in", math.ceil(endTime - os.clock()))

		local players = getAlivePlayers()
		if #players >= 1 then
			-- Teleport 1-2 random players
			local numToTeleport = math.min(math.random(1, 2), #players)
			local shuffled = {}
			for _, p in ipairs(players) do table.insert(shuffled, p) end
			for i = #shuffled, 2, -1 do
				local j = math.random(i)
				shuffled[i], shuffled[j] = shuffled[j], shuffled[i]
			end

			for i = 1, numToTeleport do
				local p = shuffled[i]
				local hrp = getHRP(p)
				if hrp then
					firePlayer(p, { type = "effect", effect = "teleport_out" })

					task.wait(0.2)

					local newPos = center + Vector3.new(math.random(-40, 40), 0, math.random(-40, 40))
					local groundPos = rayDown(newPos + Vector3.new(0, 50, 0), 100)
					hrp.CFrame = CFrame.new(groundPos + Vector3.new(0, 3, 0))

					firePlayer(p, { type = "effect", effect = "teleport_in" })
				end
			end
		end

		task.wait(math.random(20, 35) / 10)
	end

	countdown("", 0)
end

-- ───────────────────────────────────────────────────────────────────────────
-- 17. MAGNETIC PULL
-- ───────────────────────────────────────────────────────────────────────────
local function event_MagneticPull(center, duration)
	duration = duration or 12
	announce("MAGNETIC PULL", "Resist the attraction!", 2.5, Color3.fromRGB(100, 100, 255))
	screenEffect("colorshift", { color = {0.8, 0.8, 1}, intensity = 0.15 })

	-- Visual magnet
	local magnet = Instance.new("Part")
	magnet.Name = "Magnet"
	magnet.Shape = Enum.PartType.Ball
	magnet.Size = Vector3.new(8, 8, 8)
	magnet.Material = Enum.Material.Neon
	magnet.Color = Color3.fromRGB(100, 100, 255)
	magnet.Anchored = true
	magnet.CanCollide = false
	magnet.Transparency = 0.5
	magnet.CFrame = CFrame.new(center + Vector3.new(0, 5, 0))
	magnet.Parent = ChaosRuntime

	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(100, 100, 255)
	light.Brightness = 3
	light.Range = 50
	light.Parent = magnet

	local endTime = os.clock() + duration
	while os.clock() < endTime do
		countdown("Magnetism fades in", math.ceil(endTime - os.clock()))

		pullToCenter(center, 60, 40)

		-- Pulse effect
		local pulse = 8 + math.sin(os.clock() * 5) * 2
		magnet.Size = Vector3.new(pulse, pulse, pulse)

		task.wait(0.15)
	end

	magnet:Destroy()
	countdown("", 0)
	screenEffect("colorshift_end")
end

-- ───────────────────────────────────────────────────────────────────────────
-- 18. GRAVITY WELLS
-- ───────────────────────────────────────────────────────────────────────────
local function event_GravityWells(center, duration)
	duration = duration or 14
	announce("GRAVITY WELLS", "Watch for vortexes!", 2.5, Color3.fromRGB(150, 50, 200))

	local wells = {}

	-- Create 4 wells
	for i = 1, 4 do
		local wellPos = center + Vector3.new(math.random(-50, 50), 5, math.random(-50, 50))

		local well = Instance.new("Part")
		well.Name = "GravityWell"
		well.Shape = Enum.PartType.Ball
		well.Size = Vector3.new(6, 6, 6)
		well.Material = Enum.Material.Neon
		well.Color = Color3.fromRGB(150, 50, 200)
		well.Anchored = true
		well.CanCollide = false
		well.Transparency = 0.4
		well.CFrame = CFrame.new(wellPos)
		well.Parent = ChaosRuntime

		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(150, 50, 200)
		light.Brightness = 2
		light.Range = 30
		light.Parent = well

		table.insert(wells, { part = well, position = wellPos })
	end

	local endTime = os.clock() + duration
	while os.clock() < endTime do
		countdown("Wells collapse in", math.ceil(endTime - os.clock()))

		for _, p in ipairs(getAlivePlayers()) do
			local hrp = getHRP(p)
			if hrp then
				for _, well in ipairs(wells) do
					local offset = well.position - hrp.Position
					local dist = offset.Magnitude

					if dist < 30 and dist > 2 then
						local pullDir = offset.Unit
						local pullForce = (30 - dist) * 2
						applyImpulse(hrp, pullDir * pullForce, 0.15)

						if dist < 6 then
							damagePlayer(p, 8)
						end
					end
				end
			end
		end

		-- Pulse wells
		for _, well in ipairs(wells) do
			local pulse = 6 + math.sin(os.clock() * 6) * 1.5
			well.part.Size = Vector3.new(pulse, pulse, pulse)
		end

		task.wait(0.1)
	end

	for _, well in ipairs(wells) do
		well.part:Destroy()
	end

	countdown("", 0)
end

-- ───────────────────────────────────────────────────────────────────────────
-- 19. FLOOR IS LAVA
-- ───────────────────────────────────────────────────────────────────────────
local function event_FloorIsLava(center, duration)
	duration = duration or 14
	announce("FLOOR IS LAVA", "Don't touch the ground!", 2.5, Color3.fromRGB(255, 80, 0))
	screenEffect("colorshift", { color = {1, 0.7, 0.5}, intensity = 0.25 })

	local endTime = os.clock() + duration
	while os.clock() < endTime do
		countdown("Lava cools in", math.ceil(endTime - os.clock()))

		for _, p in ipairs(getAlivePlayers()) do
			local hrp = getHRP(p)
			if hrp then
				local groundCheck = rayDown(hrp.Position + Vector3.new(0, 1, 0), 4)
				if groundCheck then
					damagePlayer(p, 12)
					firePlayer(p, { type = "effect", effect = "burn" })
				end
			end
		end

		task.wait(0.5)
	end

	countdown("", 0)
	screenEffect("colorshift_end")
end

-- ───────────────────────────────────────────────────────────────────────────
-- 20. INVISIBLE PLAYERS
-- ───────────────────────────────────────────────────────────────────────────
local function event_InvisiblePlayers(center, duration)
	duration = duration or 12
	announce("INVISIBILITY", "Where did everyone go?", 2.5, Color3.fromRGB(200, 200, 255))

	local hiddenParts = {}

	for _, p in ipairs(getAlivePlayers()) do
		local char = getCharacter(p)
		if char then
			for _, obj in ipairs(char:GetDescendants()) do
				if obj:IsA("BasePart") then
					hiddenParts[obj] = obj.Transparency
					obj.Transparency = 1
				elseif obj:IsA("Decal") or obj:IsA("Texture") then
					hiddenParts[obj] = obj.Transparency
					obj.Transparency = 1
				end
			end
		end
	end

	local endTime = os.clock() + duration
	while os.clock() < endTime do
		countdown("Visibility returns in", math.ceil(endTime - os.clock()))
		task.wait(1)
	end

	for obj, trans in pairs(hiddenParts) do
		if obj and obj.Parent then
			obj.Transparency = trans
		end
	end

	countdown("", 0)
end

-- ───────────────────────────────────────────────────────────────────────────
-- 21. BOUNCY WORLD
-- ───────────────────────────────────────────────────────────────────────────
local function event_BouncyWorld(center, duration)
	duration = duration or 14
	announce("BOUNCY WORLD", "Boing boing!", 2.5, Color3.fromRGB(255, 150, 255))
	screenEffect("colorshift", { color = {1, 0.85, 1}, intensity = 0.15 })

	local originalProps = {}

	for _, p in ipairs(getAlivePlayers()) do
		local char = getCharacter(p)
		if char then
			for _, part in ipairs(char:GetDescendants()) do
				if part:IsA("BasePart") then
					originalProps[part] = part.CustomPhysicalProperties
					part.CustomPhysicalProperties = PhysicalProperties.new(0.3, 0, 2, 1, 1)
				end
			end
		end
	end

	local endTime = os.clock() + duration
	while os.clock() < endTime do
		countdown("Bounciness ends in", math.ceil(endTime - os.clock()))
		task.wait(1)
	end

	for part, props in pairs(originalProps) do
		if part and part.Parent then
			part.CustomPhysicalProperties = props or PhysicalProperties.new(0.5, 0.3, 0.5)
		end
	end

	countdown("", 0)
	screenEffect("colorshift_end")
end

-- ───────────────────────────────────────────────────────────────────────────
-- 22. SCREEN DISTORTION
-- ───────────────────────────────────────────────────────────────────────────
local function event_ScreenDistortion(center, duration)
	duration = duration or 10
	announce("REALITY GLITCH", "What's happening?!", 2.5, Color3.fromRGB(200, 100, 255))
	screenEffect("distortion", { intensity = 1, duration = duration })

	local endTime = os.clock() + duration
	while os.clock() < endTime do
		countdown("Reality stabilizes in", math.ceil(endTime - os.clock()))
		task.wait(1)
	end

	countdown("", 0)
	screenEffect("distortion_end")
end

-- ───────────────────────────────────────────────────────────────────────────
-- 23. SINKHOLE
-- ───────────────────────────────────────────────────────────────────────────
local function event_Sinkhole(center, duration)
	duration = duration or 12
	announce("SINKHOLE", "The ground is collapsing!", 2.5, Color3.fromRGB(80, 60, 40))

	local groundY = rayDown(center + Vector3.new(0, 20, 0), 100).Y
	local sinkCenter = Vector3.new(center.X, groundY, center.Z)

	local sinkhole = Instance.new("Part")
	sinkhole.Name = "Sinkhole"
	sinkhole.Shape = Enum.PartType.Cylinder
	sinkhole.Size = Vector3.new(10, 30, 30)
	sinkhole.Material = Enum.Material.Slate
	sinkhole.Color = Color3.fromRGB(30, 25, 20)
	sinkhole.Anchored = true
	sinkhole.CanCollide = false
	sinkhole.CFrame = CFrame.new(sinkCenter - Vector3.new(0, 5, 0)) * CFrame.Angles(0, 0, math.rad(90))
	sinkhole.Parent = ChaosRuntime

	local startSize = 30
	local endSize = 70
	local startTime = os.clock()
	local endTime = startTime + duration

	while os.clock() < endTime do
		countdown("Sinkhole stabilizes in", math.ceil(endTime - os.clock()))

		local t = (os.clock() - startTime) / duration
		local currentSize = startSize + (endSize - startSize) * t
		sinkhole.Size = Vector3.new(10, currentSize, currentSize)

		-- Pull players toward center and down
		for _, p in ipairs(getAlivePlayers()) do
			local hrp = getHRP(p)
			if hrp then
				local offset = sinkCenter - hrp.Position
				local dist = (Vector3.new(hrp.Position.X, 0, hrp.Position.Z) - Vector3.new(sinkCenter.X, 0, sinkCenter.Z)).Magnitude

				if dist < currentSize / 2 then
					local pullDir = Vector3.new(offset.X, 0, offset.Z).Unit
					local pullForce = (currentSize / 2 - dist) * 0.8
					applyImpulse(hrp, pullDir * pullForce + Vector3.new(0, -pullForce * 0.5, 0), 0.15)

					if dist < 8 then
						damagePlayer(p, 15)
					end
				end
			end
		end

		screenEffect("shake", { intensity = 0.3, duration = 0.15 })
		task.wait(0.1)
	end

	sinkhole:Destroy()
	countdown("", 0)
end

-- ───────────────────────────────────────────────────────────────────────────
-- 24. STORM (Combined Weather)
-- ───────────────────────────────────────────────────────────────────────────
local function event_Storm(center, duration)
	duration = duration or 16
	announce("MASSIVE STORM", "Take cover!", 2.5, Color3.fromRGB(80, 90, 120))
	screenEffect("darken", { intensity = 0.35 })
	screenEffect("fog", { density = 0.04, color = {0.4, 0.45, 0.5} })

	-- Rain
	local rainPart = Instance.new("Part")
	rainPart.Name = "StormRain"
	rainPart.Anchored = true
	rainPart.CanCollide = false
	rainPart.Transparency = 1
	rainPart.Size = Vector3.new(150, 1, 150)
	rainPart.CFrame = CFrame.new(center + Vector3.new(0, 100, 0))
	rainPart.Parent = ChaosRuntime

	local rain = Instance.new("ParticleEmitter")
	rain.Rate = 800
	rain.Lifetime = NumberRange.new(1, 1.5)
	rain.Speed = NumberRange.new(100, 120)
	rain.SpreadAngle = Vector2.new(10, 10)
	rain.EmissionDirection = Enum.NormalId.Bottom
	rain.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 0.1) })
	rain.Color = ColorSequence.new(Color3.fromRGB(180, 190, 210))
	rain.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 0.8) })
	rain.Parent = rainPart

	local endTime = os.clock() + duration
	while os.clock() < endTime do
		countdown("Storm ends in", math.ceil(endTime - os.clock()))

		-- Wind gusts
		if math.random() < 0.25 then
			local windDir = Vector3.new(math.random(-10, 10), 0, math.random(-10, 10)).Unit
			for _, p in ipairs(getAlivePlayers()) do
				local hrp = getHRP(p)
				if hrp then
					applyImpulse(hrp, windDir * math.random(40, 70), 0.3)
				end
			end
		end

		-- Lightning
		if math.random() < 0.2 then
			local target = getRandomPlayer()
			if target then
				local hrp = getHRP(target)
				if hrp then
					local strikePos = hrp.Position + Vector3.new(math.random(-12, 12), 0, math.random(-12, 12))
					local groundPos = rayDown(strikePos + Vector3.new(0, 20, 0), 100)
					createLightningBolt(groundPos + Vector3.new(0, 150, 0), groundPos)
					damageInRadius(groundPos, 8, 20)
					screenEffect("flash", { color = {1, 1, 1}, intensity = 0.5, duration = 0.08 })
				end
			end
		end

		task.wait(0.7)
	end

	rainPart:Destroy()
	countdown("", 0)
	screenEffect("darken_end")
	screenEffect("fog_end")
end

-- ═══════════════════════════════════════════════════════════════════════════
-- EVENT REGISTRY
-- ═══════════════════════════════════════════════════════════════════════════
local Events = {
	-- Disasters
	meteor = { fn = event_MeteorShower, duration = 12, category = "Disaster" },
	lightning = { fn = event_LightningFury, duration = 14, category = "Disaster" },
	quake = { fn = event_Earthquake, duration = 10, category = "Disaster" },
	tornado = { fn = event_Tornado, duration = 16, category = "Disaster" },
	volcano = { fn = event_VolcanicEruption, duration = 15, category = "Disaster" },
	storm = { fn = event_Storm, duration = 16, category = "Disaster" },
	sinkhole = { fn = event_Sinkhole, duration = 12, category = "Disaster" },

	-- Environmental
	fog = { fn = event_FogOfWar, duration = 16, category = "Environment" },
	acidrain = { fn = event_AcidRain, duration = 14, category = "Environment" },
	wind = { fn = event_WindGusts, duration = 12, category = "Environment" },
	ice = { fn = event_SlipperyGround, duration = 14, category = "Environment" },
	lavafloor = { fn = event_FloorIsLava, duration = 14, category = "Environment" },

	-- Physics
	lowgrav = { fn = event_LowGravity, duration = 15, category = "Physics" },
	heavygrav = { fn = event_HeavyGravity, duration = 12, category = "Physics" },
	magnet = { fn = event_MagneticPull, duration = 12, category = "Physics" },
	gravitywells = { fn = event_GravityWells, duration = 14, category = "Physics" },
	bouncy = { fn = event_BouncyWorld, duration = 14, category = "Physics" },

	-- Player
	speed = { fn = event_SpeedSurge, duration = 12, category = "Player" },
	slowmo = { fn = event_TimeWarp, duration = 10, category = "Player" },
	teleport = { fn = event_RandomTeleport, duration = 12, category = "Player" },
	invisible = { fn = event_InvisiblePlayers, duration = 12, category = "Player" },

	-- Visual
	blackout = { fn = event_Blackout, duration = 12, category = "Visual" },
	distortion = { fn = event_ScreenDistortion, duration = 10, category = "Visual" },

	-- Survival
	zone = { fn = event_SafeZone, duration = 25, category = "Survival" },
}

-- Aliases
Events.meteorshower = Events.meteor
Events.earthquake = Events.quake
Events.lightningfury = Events.lightning
Events.volcaniceruption = Events.volcano
Events.fogofwar = Events.fog
Events.windgusts = Events.wind
Events.slippery = Events.ice
Events.floorislava = Events.lavafloor
Events.lowgravity = Events.lowgrav
Events.heavygravity = Events.heavygrav
Events.magneticpull = Events.magnet
Events.speedsurge = Events.speed
Events.timewarp = Events.slowmo
Events.randomteleport = Events.teleport
Events.safezone = Events.zone
Events.glitch = Events.distortion

-- All event names for random selection
local EventNames = {}
for name, data in pairs(Events) do
	if not Events[name .. "shower"] and not Events[name .. "fury"] then -- Skip aliases
		table.insert(EventNames, name)
	end
end

-- ═══════════════════════════════════════════════════════════════════════════
-- RUN EVENT
-- ═══════════════════════════════════════════════════════════════════════════
local function runEvent(eventKey, center, duration)
	eventKey = tostring(eventKey or ""):lower():gsub("%s+", "")
	local eventData = Events[eventKey]

	if not eventData then
		return false, "Unknown event: " .. eventKey
	end

	duration = duration or eventData.duration
	eventData.fn(center, duration)
	return true, "OK"
end

-- ═══════════════════════════════════════════════════════════════════════════
-- AUTO CHAOS
-- ═══════════════════════════════════════════════════════════════════════════
local autoToken = 0
local lastCategory = nil

local function startAutoChaos()
	autoToken = autoToken + 1
	local myToken = autoToken

	task.spawn(function()
		task.wait(8)

		while myToken == autoToken do
			if GameOn and GameOn.Value ~= true then break end

			local players = getAlivePlayers()
			if #players < 1 then
				task.wait(2)
				continue
			end

			local center = getPlayersCenter()

			-- Pick from different category than last
			local available = {}
			for _, name in ipairs(EventNames) do
				local data = Events[name]
				if data and data.category ~= lastCategory then
					table.insert(available, name)
				end
			end

			if #available == 0 then
				available = EventNames
			end

			local pick = available[math.random(#available)]
			lastCategory = Events[pick].category

			log("Running:", pick)
			runEvent(pick, center)

			-- Cooldown
			local cooldown = math.random(CONFIG.MIN_COOLDOWN, CONFIG.MAX_COOLDOWN)
			for _ = 1, cooldown do
				if myToken ~= autoToken or (GameOn and GameOn.Value ~= true) then return end
				task.wait(1)
			end
		end
	end)
end

local function stopAutoChaos()
	autoToken = autoToken + 1
	cleanup()
end

-- Hook to round system
if GameOn then
	GameOn.Changed:Connect(function()
		if GameOn.Value == true then
			startAutoChaos()
		else
			stopAutoChaos()
		end
	end)
end

-- ═══════════════════════════════════════════════════════════════════════════
-- ADMIN API
-- ═══════════════════════════════════════════════════════════════════════════
ChaosControl.OnInvoke = function(action, caller, payload)
	action = tostring(action or "")

	if action == "Stop" then
		stopAutoChaos()
		return true, "Stopped"
	end

	if action == "Cleanup" then
		cleanup()
		return true, "Cleaned"
	end

	if action == "StartHere" then
		local hrp = caller and getHRP(caller)
		if not hrp then return false, "No HRP" end

		local ev = payload and payload.event or "meteor"
		local dur = payload and payload.duration

		task.spawn(function()
			runEvent(ev, hrp.Position, dur)
		end)
		return true, "Started " .. ev
	end

	if action == "StartAt" then
		local pos = payload and payload.position
		if typeof(pos) ~= "Vector3" then return false, "Need position" end

		local ev = payload and payload.event or "meteor"
		local dur = payload and payload.duration

		task.spawn(function()
			runEvent(ev, pos, dur)
		end)
		return true, "Started " .. ev
	end

	if action == "Random" then
		local center = getPlayersCenter()
		local pick = EventNames[math.random(#EventNames)]

		task.spawn(function()
			runEvent(pick, center)
		end)
		return true, "Started " .. pick
	end

	if action == "List" then
		local list = {}
		for name, _ in pairs(Events) do
			table.insert(list, name)
		end
		table.sort(list)
		return true, list
	end

	if action == "AutoOn" then
		startAutoChaos()
		return true, "Auto ON"
	end

	if action == "AutoOff" then
		stopAutoChaos()
		return true, "Auto OFF"
	end

	return false, "Unknown: " .. action
end

print("[ChaosSystem v3.0] Loaded -", #EventNames, "unique events")
