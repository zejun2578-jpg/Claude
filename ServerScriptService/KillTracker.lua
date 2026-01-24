--!nocheck
-- ServerScriptService/KillTracker.lua (FIXED)
-- ============================================================================
-- KILL TRACKER
-- Tracks kills and sets the standard "creator" tag on humanoids
-- so RoundSystem can detect killers properly
-- ============================================================================

local KillTracker = {}

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

-- ============================================================================
-- REMOTES
-- ============================================================================
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local KillEffectEvent = Remotes:FindFirstChild("KillEffectEvent")
if not KillEffectEvent then
	KillEffectEvent = Instance.new("RemoteEvent")
	KillEffectEvent.Name = "KillEffectEvent"
	KillEffectEvent.Parent = Remotes
end

-- BindableEvent for RoundSystem to listen to kills directly
local KillRegisteredEvent = Remotes:FindFirstChild("KillRegisteredEvent")
if not KillRegisteredEvent then
	KillRegisteredEvent = Instance.new("BindableEvent")
	KillRegisteredEvent.Name = "KillRegisteredEvent"
	KillRegisteredEvent.Parent = Remotes
end

-- ============================================================================
-- OPTIONAL MODULES
-- ============================================================================
local DataManager = nil
task.spawn(function()
	local ok, mod = pcall(function()
		return require(ServerScriptService:WaitForChild("Data"):WaitForChild("Modules"):WaitForChild("DataManager"))
	end)
	if ok and mod then
		DataManager = mod
		print("[KillTracker] DataManager loaded")
	end
end)

local RoundResultsService = nil
task.spawn(function()
	local ok, mod = pcall(function()
		return require(ServerScriptService:WaitForChild("Modules"):WaitForChild("RoundResultsService"))
	end)
	if ok and mod then
		RoundResultsService = mod
		print("[KillTracker] RoundResultsService loaded")
	end
end)

-- ============================================================================
-- STATE
-- ============================================================================
local LastAttacker = {}
local DAMAGE_CREDIT_DURATION = 15

local DeathConnections = {}
local HealthConnections = {}
local CharacterConnections = {}

-- ============================================================================
-- SET CREATOR TAG (Standard Roblox method for kill attribution)
-- ============================================================================
local function setCreatorTag(humanoid, attackerPlayer)
	if not humanoid then return end

	-- Remove old tag if exists
	local oldTag = humanoid:FindFirstChild("creator")
	if oldTag then
		oldTag:Destroy()
	end

	-- Create new creator tag
	local tag = Instance.new("ObjectValue")
	tag.Name = "creator"
	tag.Value = attackerPlayer
	tag.Parent = humanoid

	-- Auto-remove after duration
	task.delay(DAMAGE_CREDIT_DURATION, function()
		if tag and tag.Parent then
			tag:Destroy()
		end
	end)
end

-- ============================================================================
-- REGISTER DAMAGE
-- ============================================================================
function KillTracker.RegisterDamage(attackerPlayer, attackerCharacter, victimHumanoid, damageAmount)
	if not victimHumanoid then return end

	local victimCharacter = victimHumanoid.Parent
	if not victimCharacter then return end

	-- Don't track self damage
	if victimCharacter == attackerCharacter then return end

	-- Don't track if already dead
	if victimHumanoid.Health <= 0 then return end

	-- Store in LastAttacker table
	LastAttacker[victimCharacter] = {
		attackerPlayer = attackerPlayer,
		attackerCharacter = attackerCharacter,
		timestamp = tick()
	}

	-- SET THE CREATOR TAG (this is what RoundSystem reads!)
	setCreatorTag(victimHumanoid, attackerPlayer)
end

-- ============================================================================
-- GET KILLER
-- ============================================================================
function KillTracker.GetKiller(victimCharacter)
	local data = LastAttacker[victimCharacter]
	if not data then return nil, nil end

	if tick() - data.timestamp > DAMAGE_CREDIT_DURATION then
		LastAttacker[victimCharacter] = nil
		return nil, nil
	end

	return data.attackerPlayer, data.attackerCharacter
end

function KillTracker.ClearVictim(victimCharacter)
	LastAttacker[victimCharacter] = nil
end

-- ============================================================================
-- FIRE KILL EFFECT
-- ============================================================================
local function fireKillEffect(victimCharacter, victimHumanoid)
	if not victimCharacter then return end

	local killerPlayer, killerCharacter = KillTracker.GetKiller(victimCharacter)
	local victimPlayer = Players:GetPlayerFromCharacter(victimCharacter)

	local victimHRP = victimCharacter:FindFirstChild("HumanoidRootPart")
	local deathPosition = victimHRP and victimHRP.Position or Vector3.new(0, 10, 0)

	local killEffectId = ""

	if killerPlayer and killerCharacter then
		killEffectId = killerCharacter:GetAttribute("Equipped_KillEffect") or ""

		-- Don't count self-kills
		if killerPlayer ~= victimPlayer then
			-- ADD LIFETIME KILL
			if DataManager then
				pcall(function()
					DataManager.AddKills(killerPlayer, 1)
				end)
			end

			-- ADD ROUND KILL (for RoundResultsService)
			if RoundResultsService then
				pcall(function()
					RoundResultsService.AddKill(killerPlayer, 1)
				end)
			end

			-- FIRE BINDABLE EVENT (for RoundSystem to catch)
			pcall(function()
				KillRegisteredEvent:Fire(killerPlayer, victimPlayer)
			end)

			print("[KillTracker] Kill registered:", killerPlayer.Name, "killed", victimPlayer and victimPlayer.Name or "Unknown")
		end
	else
		killEffectId = victimCharacter:GetAttribute("Equipped_KillEffect") or ""
	end

	-- Fire visual effect to all clients
	local data = {
		KillerPlayer = killerPlayer,
		KillerCharacter = killerCharacter,
		VictimPlayer = victimPlayer,
		VictimCharacter = victimCharacter,
		KillEffectId = killEffectId,
		DeathPosition = deathPosition,
		IsReset = (killerPlayer == nil),
	}

	KillEffectEvent:FireAllClients(data)
	KillTracker.ClearVictim(victimCharacter)
end

-- ============================================================================
-- SETUP DEATH LISTENER
-- ============================================================================
local function setupDeathListener(player, character)
	if not character then return end

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		humanoid = character:WaitForChild("Humanoid", 10)
	end

	if not humanoid then
		warn("[KillTracker] No Humanoid found for", player.Name)
		return
	end

	-- Cleanup old connections
	if DeathConnections[character] then
		DeathConnections[character]:Disconnect()
		DeathConnections[character] = nil
	end
	if HealthConnections[character] then
		HealthConnections[character]:Disconnect()
		HealthConnections[character] = nil
	end

	-- Connect to death
	DeathConnections[character] = humanoid.Died:Connect(function()
		fireKillEffect(character, humanoid)
	end)
end

-- ============================================================================
-- INITIALIZE
-- ============================================================================
function KillTracker.Initialize()
	-- Setup existing players
	for _, player in ipairs(Players:GetPlayers()) do
		if player.Character then
			setupDeathListener(player, player.Character)
		end

		if CharacterConnections[player] then
			CharacterConnections[player]:Disconnect()
		end

		CharacterConnections[player] = player.CharacterAdded:Connect(function(character)
			task.wait(0.2)
			setupDeathListener(player, character)
		end)
	end

	-- New players
	Players.PlayerAdded:Connect(function(player)
		CharacterConnections[player] = player.CharacterAdded:Connect(function(character)
			task.wait(0.2)
			setupDeathListener(player, character)
		end)

		if player.Character then
			setupDeathListener(player, player.Character)
		end
	end)

	-- Cleanup on leave
	Players.PlayerRemoving:Connect(function(player)
		if CharacterConnections[player] then
			CharacterConnections[player]:Disconnect()
			CharacterConnections[player] = nil
		end

		if player.Character then
			if DeathConnections[player.Character] then
				DeathConnections[player.Character]:Disconnect()
				DeathConnections[player.Character] = nil
			end
			if HealthConnections[player.Character] then
				HealthConnections[player.Character]:Disconnect()
				HealthConnections[player.Character] = nil
			end
			LastAttacker[player.Character] = nil
		end
	end)

	print("[KillTracker] Initialized")
end

-- ============================================================================
-- FORCE KILL EFFECT
-- ============================================================================
function KillTracker.ForceKillEffect(killerPlayer, victimCharacter, effectId)
	if not victimCharacter then return end

	local victimHRP = victimCharacter:FindFirstChild("HumanoidRootPart")
	local pos = victimHRP and victimHRP.Position or Vector3.new(0, 10, 0)

	KillEffectEvent:FireAllClients({
		KillerPlayer = killerPlayer,
		KillerCharacter = killerPlayer and killerPlayer.Character,
		VictimPlayer = Players:GetPlayerFromCharacter(victimCharacter),
		VictimCharacter = victimCharacter,
		KillEffectId = effectId or "ke_explode",
		DeathPosition = pos,
		IsReset = false,
	})
end

return KillTracker
