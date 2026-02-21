-- ServerScriptService/KillTracker.lua
-- ============================================================================
-- KILL TRACKER
-- Tracks kills and sets the standard "creator" tag on humanoids
-- so RoundSystem can detect killers properly
-- ============================================================================
local KillTracker = {}

--// Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

-- ============================================================================
-- REMOTES / EVENTS
-- ============================================================================
local Remotes = ReplicatedStorage:FindFirstChild("Remotes")
if not Remotes then
	Remotes = Instance.new("Folder")
	Remotes.Name = "Remotes"
	Remotes.Parent = ReplicatedStorage
end

-- KillEffectEvent MUST be RemoteEvent
local KillEffectEvent = Remotes:FindFirstChild("KillEffectEvent")
if KillEffectEvent and not KillEffectEvent:IsA("RemoteEvent") then
	warn("[KillTracker] KillEffectEvent existed but was " .. KillEffectEvent.ClassName .. " - replacing with RemoteEvent")
	KillEffectEvent:Destroy()
	KillEffectEvent = nil
end
if not KillEffectEvent then
	KillEffectEvent = Instance.new("RemoteEvent")
	KillEffectEvent.Name = "KillEffectEvent"
	KillEffectEvent.Parent = Remotes
end

-- KillRegisteredEvent MUST be BindableEvent (server-only)
local KillRegisteredEvent = Remotes:FindFirstChild("KillRegisteredEvent")
if KillRegisteredEvent and not KillRegisteredEvent:IsA("BindableEvent") then
	warn("[KillTracker] KillRegisteredEvent existed but was " .. KillRegisteredEvent.ClassName .. " - replacing with BindableEvent")
	KillRegisteredEvent:Destroy()
	KillRegisteredEvent = nil
end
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
local DAMAGE_CREDIT_DURATION = 15

-- weak keys so destroyed characters don't leak memory
local LastAttacker = setmetatable({}, { __mode = "k" })        -- [victimCharacter] = { attackerPlayer, attackerCharacter, t }

-- Strong table for death debounce: weak keys can be GC'd mid-death causing
-- the debounce to fail and duplicate kills to fire
local DeathProcessed = {}                                      -- [victimCharacter] = true (debounce)

local DeathConnections = setmetatable({}, { __mode = "k" })   -- [character] = RBXScriptConnection
local CharacterConnections = {}                               -- [player] = RBXScriptConnection

-- Prevent Initialize stacking
KillTracker._initialized = KillTracker._initialized or false

-- ============================================================================
-- UTIL
-- ============================================================================
local function now()
	-- os.clock() is monotonic; good for durations
	return os.clock()
end

local function isValidPlayer(plr)
	return typeof(plr) == "Instance" and plr:IsA("Player") and plr.Parent == Players
end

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

	-- Only set if attacker is a real Player
	if not isValidPlayer(attackerPlayer) then
		return
	end

	local tag = Instance.new("ObjectValue")
	tag.Name = "creator"
	tag.Value = attackerPlayer
	tag.Parent = humanoid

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
	if victimHumanoid.Health <= 0 then return end

	local victimCharacter = victimHumanoid.Parent
	if not victimCharacter then return end

	-- attackerCharacter can be nil (NPC), so only block true self-damage if both exist
	if attackerCharacter and victimCharacter == attackerCharacter then
		return
	end

	LastAttacker[victimCharacter] = {
		attackerPlayer = attackerPlayer,
		attackerCharacter = attackerCharacter,
		timestamp = now(),
	}

	-- This is what your RoundSystem likely reads
	setCreatorTag(victimHumanoid, attackerPlayer)
end

-- ============================================================================
-- GET KILLER
-- ============================================================================
function KillTracker.GetKiller(victimCharacter)
	local data = LastAttacker[victimCharacter]
	if not data then return nil, nil end

	if now() - data.timestamp > DAMAGE_CREDIT_DURATION then
		LastAttacker[victimCharacter] = nil
		return nil, nil
	end

	-- validate player is still in game
	if data.attackerPlayer and not isValidPlayer(data.attackerPlayer) then
		LastAttacker[victimCharacter] = nil
		return nil, nil
	end

	return data.attackerPlayer, data.attackerCharacter
end

function KillTracker.ClearVictim(victimCharacter)
	LastAttacker[victimCharacter] = nil
	DeathProcessed[victimCharacter] = nil
end

-- ============================================================================
-- FIRE KILL EFFECT (DEBOUNCED)
-- ============================================================================
local function fireKillEffect(victimCharacter)
	if not victimCharacter then return end

	-- HARD DEBOUNCE: prevents duplicate kills from double connections / double Died fires
	if DeathProcessed[victimCharacter] then
		return
	end
	DeathProcessed[victimCharacter] = true

	local victimHumanoid = victimCharacter:FindFirstChildOfClass("Humanoid")
	local killerPlayer, killerCharacter = KillTracker.GetKiller(victimCharacter)
	local victimPlayer = Players:GetPlayerFromCharacter(victimCharacter)

	local victimHRP = victimCharacter:FindFirstChild("HumanoidRootPart")
	local deathPosition = victimHRP and victimHRP.Position or Vector3.new(0, 10, 0)

	local killEffectId = ""

	-- Determine effect + register kill only if it's a real player kill (not self)
	if isValidPlayer(killerPlayer) and killerCharacter then
		killEffectId = killerCharacter:GetAttribute("Equipped_KillEffect") or ""

		if killerPlayer ~= victimPlayer then
			-- lifetime kills
			if DataManager then
				pcall(function()
					if DataManager.AddKills then
						DataManager.AddKills(killerPlayer, 1)
					elseif DataManager.AddKill then
						DataManager.AddKill(killerPlayer, 1)
					end
				end)
			end

			-- round kills
			if RoundResultsService then
				pcall(function()
					if RoundResultsService.AddKill then
						RoundResultsService.AddKill(killerPlayer, 1)
					elseif RoundResultsService.AddKills then
						RoundResultsService.AddKills(killerPlayer, 1)
					end
				end)
			end

			-- bindable for RoundSystem
			pcall(function()
				KillRegisteredEvent:Fire(killerPlayer, victimPlayer)
			end)

			print("[KillTracker] Kill registered: " .. killerPlayer.Name .. " killed " .. (victimPlayer and victimPlayer.Name or "Unknown"))
		end
	else
		-- If no killer credit, use victim equipped effect (reset/death)
		killEffectId = victimCharacter:GetAttribute("Equipped_KillEffect") or ""
	end

	-- Visual effect to clients
	local payload = {
		KillerPlayer = killerPlayer,
		KillerCharacter = killerCharacter,
		VictimPlayer = victimPlayer,
		VictimCharacter = victimCharacter,
		KillEffectId = killEffectId,
		DeathPosition = deathPosition,
		IsReset = (killerPlayer == nil),
	}

	KillEffectEvent:FireAllClients(payload)

	-- cleanup credit
	KillTracker.ClearVictim(victimCharacter)
end

-- ============================================================================
-- SETUP DEATH LISTENER (SAFE)
-- ============================================================================
local function disconnectCharacter(character)
	if DeathConnections[character] then
		DeathConnections[character]:Disconnect()
		DeathConnections[character] = nil
	end
end

local function setupDeathListener(player, character)
	if not character then return end

	local humanoid = character:FindFirstChildOfClass("Humanoid") or character:WaitForChild("Humanoid", 10)
	if not humanoid then
		warn("[KillTracker] No Humanoid found for " .. (player and player.Name or "UnknownPlayer"))
		return
	end

	-- If humanoid is already dead, skip — don't connect a stale listener
	if humanoid.Health <= 0 then
		return
	end

	-- Disconnect old connection for THIS character instance
	disconnectCharacter(character)

	-- Clear debounce for fresh lives (in case something reused tables)
	DeathProcessed[character] = nil

	DeathConnections[character] = humanoid.Died:Connect(function()
		fireKillEffect(character)
	end)
end

-- ============================================================================
-- INITIALIZE
-- ============================================================================
function KillTracker.Initialize()
	if KillTracker._initialized then
		warn("[KillTracker] Initialize() called more than once - ignored to prevent duplicates")
		return
	end
	KillTracker._initialized = true

	-- Existing players
	for _, player in ipairs(Players:GetPlayers()) do
		if CharacterConnections[player] then
			CharacterConnections[player]:Disconnect()
			CharacterConnections[player] = nil
		end

		CharacterConnections[player] = player.CharacterAdded:Connect(function(character)
			task.wait(0.2)
			setupDeathListener(player, character)
		end)

		if player.Character then
			setupDeathListener(player, player.Character)
		end
	end

	-- New players
	Players.PlayerAdded:Connect(function(player)
		if CharacterConnections[player] then
			CharacterConnections[player]:Disconnect()
		end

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

		local char = player.Character
		if char then
			disconnectCharacter(char)
			KillTracker.ClearVictim(char)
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

-- Optional: auto-init safely (won't duplicate because of _initialized guard)
task.defer(function()
	if not KillTracker._initialized then
		KillTracker.Initialize()
	end
end)

return KillTracker
