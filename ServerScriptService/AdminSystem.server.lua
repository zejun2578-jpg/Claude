--!nocheck
--// ServerScriptService/AdminSystem.server.lua
--// Admin system with lobby bypass, NPC spawning, damage testing, kill effects, and FULL CHAOS CONTROL

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

-- =========================
-- CONFIG
-- =========================
local PREFIX = "!"
local NPC_FOLDER_PATH = "DialogueNPCS"
local SPAWN_FOLDER_NAME = "SpawnedDummies"
local ADMIN_GROUP_ID = 2837404
local MIN_ADMIN_RANK = 253

-- =========================
-- LOAD KILL TRACKER (for damage registration)
-- =========================
local KillTracker = nil
pcall(function()
	KillTracker = require(ServerStorage:WaitForChild("Modules"):WaitForChild("KillTracker"))
end)

-- =========================
-- REMOTE EVENT SETUP
-- =========================
local AdminNotifyEvent = ReplicatedStorage:FindFirstChild("AdminNotifyEvent")
if not AdminNotifyEvent then
	AdminNotifyEvent = Instance.new("RemoteEvent")
	AdminNotifyEvent.Name = "AdminNotifyEvent"
	AdminNotifyEvent.Parent = ReplicatedStorage
end

-- Kill Effect Remote
local Remotes = ReplicatedStorage:FindFirstChild("Remotes")
local KillEffectEvent = Remotes and Remotes:FindFirstChild("KillEffectEvent")

-- =========================
-- UTILITY FUNCTIONS
-- =========================
local function getGroupRankSafe(plr: Player): number
	local success, rank = pcall(function()
		return plr:GetRankInGroup(ADMIN_GROUP_ID)
	end)
	return (success and type(rank) == "number") and rank or 0
end

local function isAdmin(plr: Player): boolean
	if RunService:IsStudio() then
		return true
	end
	if game.CreatorType == Enum.CreatorType.User and plr.UserId == game.CreatorId then
		return true
	end
	return getGroupRankSafe(plr) >= MIN_ADMIN_RANK
end

local function getOrCreateSpawnFolder(): Folder
	local folder = Workspace:FindFirstChild(SPAWN_FOLDER_NAME)
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = SPAWN_FOLDER_NAME
		folder.Parent = Workspace
	end
	return folder
end

local function getHRP(plr: Player): BasePart?
	local char = plr.Character
	return char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function getFirstBasePart(model: Instance): BasePart?
	if model:IsA("BasePart") then
		return model
	end
	if model:IsA("Model") then
		if model.PrimaryPart then
			return model.PrimaryPart
		end
		local hrp = model:FindFirstChild("HumanoidRootPart")
		if hrp and hrp:IsA("BasePart") then
			return hrp
		end
		return model:FindFirstChildWhichIsA("BasePart", true)
	end
	return model:FindFirstChildWhichIsA("BasePart", true)
end

local function splitWords(msg: string): {string}
	local words = {}
	for word in msg:gmatch("%S+") do
		table.insert(words, word)
	end
	return words
end

local function findPlayerByName(name: string): Player?
	if not name or name == "" then
		return nil
	end
	local lower = name:lower()

	for _, p in Players:GetPlayers() do
		if p.Name:lower() == lower or p.DisplayName:lower() == lower then
			return p
		end
	end

	for _, p in Players:GetPlayers() do
		if p.Name:lower():sub(1, #lower) == lower or p.DisplayName:lower():sub(1, #lower) == lower then
			return p
		end
	end
	return nil
end

-- =========================
-- NOTIFICATION SYSTEM
-- =========================
local function notify(plr: Player, text: string)
	AdminNotifyEvent:FireClient(plr, text)
end

local function notifyAll(text: string)
	AdminNotifyEvent:FireAllClients(text)
end

-- =========================
-- COINS SYSTEM
-- =========================
local function getOrCreateCoinsValue(plr: Player): IntValue
	local leaderstats = plr:FindFirstChild("leaderstats")
	if not leaderstats then
		leaderstats = Instance.new("Folder")
		leaderstats.Name = "leaderstats"
		leaderstats.Parent = plr
	end

	local coins = leaderstats:FindFirstChild("Coins")
	if coins and coins:IsA("IntValue") then
		return coins
	end

	local existing = plr:FindFirstChild("Coins", true)
	if existing and existing:IsA("IntValue") then
		return existing
	end

	coins = Instance.new("IntValue")
	coins.Name = "Coins"
	coins.Value = 0
	coins.Parent = leaderstats
	return coins
end

local function setCoins(plr: Player, amount: number)
	amount = math.floor(tonumber(amount) or 0)

	if plr:GetAttribute("Coins") ~= nil then
		plr:SetAttribute("Coins", amount)
		return
	elseif plr:GetAttribute("coins") ~= nil then
		plr:SetAttribute("coins", amount)
		return
	end

	local coins = getOrCreateCoinsValue(plr)
	coins.Value = amount
end

-- =========================
-- LOBBY BYPASS SYSTEM
-- =========================
local SavedState: {[Player]: {
	enabled: boolean,
	prevTeam: Team?,
	prevNeutral: boolean?,
	prevInLobby: any,
}} = {}

local function setLobbyBypass(plr: Player, enabled: boolean)
	SavedState[plr] = SavedState[plr] or {
		enabled = false,
		prevTeam = nil,
		prevNeutral = nil,
		prevInLobby = nil,
	}
	local state = SavedState[plr]

	if enabled then
		if not state.enabled then
			state.prevTeam = plr.Team
			state.prevNeutral = plr.Neutral
			local char = plr.Character
			if char then
				state.prevInLobby = char:GetAttribute("InLobby")
			end
		end

		plr:SetAttribute("LobbyBypass", true)
		plr.Neutral = true
		plr.Team = nil

		local char = plr.Character
		if char then
			char:SetAttribute("LobbyBypass", true)
			char:SetAttribute("InLobby", false)
		end

		state.enabled = true
		notify(plr, "Lobby bypass ENABLED")
	else
		plr:SetAttribute("LobbyBypass", false)

		if state.enabled then
			if state.prevNeutral ~= nil then
				plr.Neutral = state.prevNeutral
			end
			plr.Team = state.prevTeam

			local char = plr.Character
			if char then
				char:SetAttribute("LobbyBypass", false)
				char:SetAttribute("InLobby", state.prevInLobby)
			end
		end

		state.enabled = false
		notify(plr, "Lobby bypass DISABLED")
	end
end

local function hookRespawn(plr: Player)
	plr.CharacterAdded:Connect(function(char)
		task.wait(0.1)
		local state = SavedState[plr]
		if state and state.enabled then
			plr.Neutral = true
			plr.Team = nil
			plr:SetAttribute("LobbyBypass", true)
			char:SetAttribute("LobbyBypass", true)
			char:SetAttribute("InLobby", false)
		end
	end)
end

-- =========================
-- NPC SPAWNER SYSTEM
-- =========================
local function getNpcFolder(): Folder?
	local folder = Workspace:FindFirstChild(NPC_FOLDER_PATH)
	return (folder and folder:IsA("Folder")) and folder or nil
end

local function findNpcTemplate(name: string): Model?
	local folder = getNpcFolder()
	if not folder then
		return nil
	end

	local direct = folder:FindFirstChild(name)
	if direct and direct:IsA("Model") then
		return direct
	end

	for _, desc in folder:GetDescendants() do
		if desc:IsA("Model") and desc.Name == name then
			return desc
		end
	end
	return nil
end

local function getAvailableNpcNames(): {string}
	local folder = getNpcFolder()
	if not folder then
		return {}
	end

	local names = {}
	for _, child in folder:GetChildren() do
		if child:IsA("Model") then
			table.insert(names, child.Name)
		end
	end
	table.sort(names)
	return names
end

local function spawnNpc(plr: Player, npcName: string, count: number)
	count = math.clamp(math.floor(count), 1, 25)

	local hrp = getHRP(plr)
	if not hrp then
		notify(plr, "Cannot spawn: No character found")
		return
	end

	local template = findNpcTemplate(npcName)
	if not template then
		local available = getAvailableNpcNames()
		if #available > 0 then
			notify(plr, "NPC '" .. npcName .. "' not found. Available: " .. table.concat(available, ", "))
		else
			notify(plr, "NPC folder '" .. NPC_FOLDER_PATH .. "' is empty or not found")
		end
		return
	end

	pcall(function()
		template.Archivable = true
	end)

	local spawnFolder = getOrCreateSpawnFolder()
	local baseCF = hrp.CFrame * CFrame.new(0, 0, -12)

	for i = 1, count do
		local clone = template:Clone()
		clone.Name = string.format("Spawn_%s_%s_%d", plr.Name, npcName, os.time())
		clone:SetAttribute("IsSpawnedDummy", true)
		clone:SetAttribute("SpawnedByUserId", plr.UserId)
		clone.Parent = spawnFolder

		local offsetX = ((i - 1) % 5) * 6
		local offsetZ = math.floor((i - 1) / 5) * 6
		local placeCF = baseCF * CFrame.new(offsetX, 0, -offsetZ)

		local primaryPart = getFirstBasePart(clone)
		if clone:IsA("Model") and primaryPart then
			if not clone.PrimaryPart then
				clone.PrimaryPart = primaryPart
			end
			clone:PivotTo(placeCF)
		elseif primaryPart then
			primaryPart.CFrame = placeCF
		end

		local humanoid = clone:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
			humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
		end
	end

	notify(plr, string.format("Spawned %d x %s", count, npcName))
end

-- =========================
-- SPAWNED USER AVATARS
-- =========================
local SpawnedDummies = {}

local function spawnUserAvatar(adminPlayer: Player, username: string): Model?
	local userId = nil
	local success, err = pcall(function()
		userId = Players:GetUserIdFromNameAsync(username)
	end)

	if not success or not userId then
		notify(adminPlayer, "User '" .. username .. "' not found on Roblox!")
		return nil
	end

	local model = nil
	local createSuccess, createErr = pcall(function()
		model = Players:CreateHumanoidModelFromUserId(userId)
	end)

	if not createSuccess or not model then
		notify(adminPlayer, "Failed to create avatar: " .. tostring(createErr))
		return nil
	end

	local dummyName = username .. "_Clone"
	model.Name = dummyName
	model:SetAttribute("IsSpawnedDummy", true)
	model:SetAttribute("SpawnedByUserId", adminPlayer.UserId)
	model:SetAttribute("OriginalUsername", username)

	local hrp = getHRP(adminPlayer)
	if hrp then
		local spawnPos = hrp.Position + hrp.CFrame.LookVector * 8 + Vector3.new(0, 3, 0)
		model:SetPrimaryPartCFrame(CFrame.new(spawnPos))
	end

	local folder = getOrCreateSpawnFolder()
	model.Parent = folder

	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Viewer
		humanoid.HealthDisplayDistance = 100
		humanoid.NameDisplayDistance = 100
	end

	SpawnedDummies[dummyName:lower()] = model

	model.Destroying:Connect(function()
		SpawnedDummies[dummyName:lower()] = nil
	end)

	return model
end

local function findDummy(name: string): Model?
	local lower = name:lower()

	if SpawnedDummies[lower] then
		return SpawnedDummies[lower]
	end

	if SpawnedDummies[lower .. "_clone"] then
		return SpawnedDummies[lower .. "_clone"]
	end

	local folder = Workspace:FindFirstChild(SPAWN_FOLDER_NAME)
	if folder then
		for _, child in folder:GetChildren() do
			if child.Name:lower() == lower or child.Name:lower():find(lower) then
				return child
			end
		end
	end

	return nil
end

-- =========================
-- KILL EFFECT SYSTEM
-- =========================
local AdminEquippedEffect = {}

local function setAdminKillEffect(plr: Player, effectId: string)
	AdminEquippedEffect[plr.UserId] = effectId
	plr:SetAttribute("Equipped_KillEffect", effectId)
	if plr.Character then
		plr.Character:SetAttribute("Equipped_KillEffect", effectId)
	end
end

local function getAdminKillEffect(plr: Player): string
	return AdminEquippedEffect[plr.UserId] or plr:GetAttribute("Equipped_KillEffect") or "ke_explode"
end

local function fireKillEffect(attacker: Player, victimModel: Model, effectId: string)
	if not KillEffectEvent then
		local remotes = ReplicatedStorage:FindFirstChild("Remotes")
		KillEffectEvent = remotes and remotes:FindFirstChild("KillEffectEvent")
	end

	if not KillEffectEvent then
		notify(attacker, "KillEffectEvent not found!")
		return
	end

	local hrp = victimModel:FindFirstChild("HumanoidRootPart")
	local pos = hrp and hrp.Position or Vector3.new(0, 5, 0)

	KillEffectEvent:FireAllClients({
		KillerPlayer = attacker,
		KillerCharacter = attacker.Character,
		VictimPlayer = Players:GetPlayerFromCharacter(victimModel),
		VictimCharacter = victimModel,
		KillEffectId = effectId,
		DeathPosition = pos,
	})
end

-- =========================
-- DAMAGE/KILL TESTING SYSTEM
-- =========================
local function dealDamageToTarget(attacker: Player, targetName: string, damage: number)
	local target = findPlayerByName(targetName)
	if not target then
		return false, "Player not found"
	end

	local char = target.Character
	if not char then
		return false, "Target has no character"
	end

	local humanoid = char:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return false, "Target has no humanoid"
	end

	if KillTracker and KillTracker.RegisterDamage then
		KillTracker.RegisterDamage(attacker, attacker.Character, humanoid)
	end

	humanoid:TakeDamage(damage)

	return true, string.format("Dealt %d damage to %s (Health: %d/%d)",
		damage, target.Name, math.floor(humanoid.Health), math.floor(humanoid.MaxHealth))
end

local function killTarget(attacker: Player, targetName: string, useAdminEffect: boolean)
	local target = findPlayerByName(targetName)
	local targetModel = nil
	local isDummy = false

	if target then
		targetModel = target.Character
	else
		targetModel = findDummy(targetName)
		isDummy = targetModel ~= nil
	end

	if not targetModel then
		return false, "Target not found (player or dummy)"
	end

	local humanoid = targetModel:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return false, "Target has no humanoid"
	end

	local effectId = getAdminKillEffect(attacker)

	if useAdminEffect or isDummy then
		fireKillEffect(attacker, targetModel, effectId)
	else
		if KillTracker and KillTracker.RegisterDamage then
			KillTracker.RegisterDamage(attacker, attacker.Character, humanoid)
		end
	end

	humanoid.Health = 0
	local tn = target and target.Name or targetModel.Name
	return true, "Killed " .. tn .. " with effect: " .. effectId
end

local function setDamageMultiplier(plr: Player, multiplier: number)
	plr:SetAttribute("DamageMultiplier", multiplier)
	local char = plr.Character
	if char then
		char:SetAttribute("DamageMultiplier", multiplier)
	end
	return true, string.format("Damage multiplier set to %.1fx", multiplier)
end

-- =========================
-- CHAOS CONTROL SYSTEM
-- =========================
local function getChaosControl()
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	if not remotes then return nil end
	local cc = remotes:FindFirstChild("ChaosControl")
	if cc and cc:IsA("BindableFunction") then
		return cc
	end
	return nil
end

local function chaosInvoke(plr: Player, action: string, payload: table?)
	local cc = getChaosControl()
	if not cc then
		notify(plr, "ChaosControl not found. Is ChaosSystem running?")
		return false, "ChaosControl not found"
	end
	local ok, result, extra = pcall(function()
		return cc:Invoke(action, plr, payload)
	end)
	if not ok then
		notify(plr, "Chaos error: " .. tostring(result))
		return false, tostring(result)
	end
	return result, extra
end

-- All chaos events with their default durations
local CHAOS_EVENTS = {
	-- Natural Disasters
	{ name = "meteor", aliases = {"meteorshower"}, duration = 12, category = "Disasters" },
	{ name = "lightning", aliases = {"lightningfury"}, duration = 14, category = "Disasters" },
	{ name = "quake", aliases = {"earthquake"}, duration = 10, category = "Disasters" },
	{ name = "tornado", aliases = {}, duration = 16, category = "Disasters" },
	{ name = "volcano", aliases = {"volcaniceruption"}, duration = 15, category = "Disasters" },
	{ name = "storm", aliases = {}, duration = 16, category = "Disasters" },
	{ name = "sinkhole", aliases = {}, duration = 12, category = "Disasters" },

	-- Environmental
	{ name = "fog", aliases = {"fogofwar"}, duration = 18, category = "Environmental" },
	{ name = "acidrain", aliases = {}, duration = 14, category = "Environmental" },
	{ name = "wind", aliases = {"windgusts"}, duration = 12, category = "Environmental" },
	{ name = "ice", aliases = {"slippery"}, duration = 15, category = "Environmental" },
	{ name = "lavafloor", aliases = {"floorislava"}, duration = 15, category = "Environmental" },

	-- Physics/Gravity
	{ name = "lowgrav", aliases = {"lowgravity"}, duration = 15, category = "Physics" },
	{ name = "heavygrav", aliases = {"heavygravity"}, duration = 12, category = "Physics" },
	{ name = "gravityflip", aliases = {}, duration = 8, category = "Physics" },
	{ name = "gravitywells", aliases = {}, duration = 14, category = "Physics" },
	{ name = "bouncy", aliases = {"bouncyworld"}, duration = 14, category = "Physics" },
	{ name = "magnet", aliases = {"magneticpull"}, duration = 12, category = "Physics" },

	-- Player Effects
	{ name = "speed", aliases = {"speedsurge"}, duration = 12, category = "Player" },
	{ name = "slowmo", aliases = {"timewarp"}, duration = 10, category = "Player" },
	{ name = "giant", aliases = {"giantmode"}, duration = 15, category = "Player" },
	{ name = "tiny", aliases = {"tinymode"}, duration = 15, category = "Player" },
	{ name = "invisible", aliases = {}, duration = 12, category = "Player" },
	{ name = "freeze", aliases = {"freezetag"}, duration = 14, category = "Player" },
	{ name = "teleport", aliases = {"randomteleport"}, duration = 12, category = "Player" },

	-- Screen/Visual
	{ name = "blackout", aliases = {}, duration = 12, category = "Visual" },
	{ name = "distortion", aliases = {"glitch"}, duration = 10, category = "Visual" },
	{ name = "reverse", aliases = {"reversecontrols"}, duration = 10, category = "Visual" },

	-- Survival
	{ name = "zone", aliases = {"safezone"}, duration = 25, category = "Survival" },
	{ name = "hotpotato", aliases = {}, duration = 20, category = "Survival" },

	-- Combat/Enemies
	{ name = "zombie", aliases = {"zombiehorde"}, duration = 18, category = "Combat" },
	{ name = "golem", aliases = {"golemattack"}, duration = 20, category = "Combat" },
	{ name = "weaponfatigue", aliases = {}, duration = 15, category = "Combat" },
}

local function findChaosEvent(name: string)
	local lower = name:lower()
	for _, ev in ipairs(CHAOS_EVENTS) do
		if ev.name == lower then
			return ev
		end
		for _, alias in ipairs(ev.aliases) do
			if alias == lower then
				return ev
			end
		end
	end
	return nil
end

-- =========================
-- COMMAND HELP LIST
-- =========================
local COMMANDS = {
	"=== LOBBY/PLAYER ===",
	"lb [on|off] - Toggle lobby bypass",
	"god - Toggle god mode",
	"coins <amount> [player] - Set coins",
	"",
	"=== DAMAGE ===",
	"dmg <player> <amount> - Deal damage",
	"kill <target> - Kill player/dummy with your fx",
	"power <multiplier> - Set damage multiplier",
	"",
	"=== KILL EFFECTS ===",
	"fx <effect_id> - Set your kill effect",
	"fxlist - Show all effect IDs",
	"",
	"=== SPAWNING ===",
	"spawnuser <username> - Spawn Roblox user avatar",
	"spawn <NPC> [count] - Spawn dialogue NPCs",
	"list - List available NPCs",
	"clear - Clear your spawned stuff",
	"",
	"=== CHAOS EVENTS (33 Total) ===",
	"chaos <event> [seconds] - Spawn chaos at you",
	"chaoslist - Show all chaos events by category",
	"chaosstop - Stop all chaos + cleanup",
	"chaosrandom - Trigger random chaos event",
	"chaosauto [on|off] - Toggle auto chaos",
	"",
	"=== CHAOS SHORTCUTS ===",
	"<event>here [sec] - Quick spawn (e.g. meteorhere, tornadohere)",
	"",
	"help - Show this list",
}

local GodMode = {}

-- =========================
-- COMMAND HANDLER
-- =========================
local function handleCommand(plr: Player, msg: string)
	if type(msg) ~= "string" or msg:sub(1, #PREFIX) ~= PREFIX then
		return
	end

	local words = splitWords(msg)
	local cmd = (words[1] or ""):sub(#PREFIX + 1):lower()

	if cmd == "" then
		return
	end

	if not isAdmin(plr) then
		plr:Kick("Not permitted to use admin commands.")
		return
	end

	-- ===========================
	-- HELP COMMAND
	-- ===========================
	if cmd == "help" or cmd == "cmds" or cmd == "?" then
		notify(plr, "=== Admin Commands ===")
		for _, cmdHelp in ipairs(COMMANDS) do
			if cmdHelp ~= "" then
				notify(plr, PREFIX .. cmdHelp)
			else
				notify(plr, "")
			end
		end
		return
	end

	-- ===========================
	-- LOBBY BYPASS
	-- ===========================
	if cmd == "lobbybypass" or cmd == "lb" then
		local arg = (words[2] or ""):lower()
		if arg == "on" or arg == "1" or arg == "true" then
			setLobbyBypass(plr, true)
		elseif arg == "off" or arg == "0" or arg == "false" then
			setLobbyBypass(plr, false)
		else
			local state = SavedState[plr]
			setLobbyBypass(plr, not (state and state.enabled))
		end
		return
	end

	-- ===========================
	-- GOD MODE
	-- ===========================
	if cmd == "god" or cmd == "godmode" then
		GodMode[plr] = not GodMode[plr]

		if GodMode[plr] then
			local char = plr.Character
			if char then
				local hum = char:FindFirstChildOfClass("Humanoid")
				if hum then
					hum.MaxHealth = math.huge
					hum.Health = math.huge
				end
			end
			notify(plr, "God mode ENABLED")
		else
			local char = plr.Character
			if char then
				local hum = char:FindFirstChildOfClass("Humanoid")
				if hum then
					hum.MaxHealth = 100
					hum.Health = 100
				end
			end
			notify(plr, "God mode DISABLED")
		end
		return
	end

	-- ===========================
	-- COINS
	-- ===========================
	if cmd == "coins" or cmd == "setcoins" then
		local amount = tonumber(words[2])
		if not amount then
			notify(plr, "Usage: " .. PREFIX .. "coins <amount> [player]")
			return
		end

		local target = plr
		if words[3] and words[3] ~= "" then
			target = findPlayerByName(words[3])
			if not target then
				notify(plr, "Player '" .. words[3] .. "' not found")
				return
			end
		end

		setCoins(target, amount)
		notify(plr, string.format("Set %s's coins to %d", target.Name, math.floor(amount)))
		return
	end

	-- ===========================
	-- DAMAGE
	-- ===========================
	if cmd == "damage" or cmd == "dmg" or cmd == "hurt" then
		local targetName = words[2]
		local amount = tonumber(words[3]) or 100

		if not targetName then
			notify(plr, "Usage: " .. PREFIX .. "dmg <player> [amount]")
			return
		end

		local success, result = dealDamageToTarget(plr, targetName, amount)
		notify(plr, result)
		return
	end

	-- ===========================
	-- KILL
	-- ===========================
	if cmd == "kill" or cmd == "slay" then
		local targetName = words[2]

		if not targetName then
			notify(plr, "Usage: " .. PREFIX .. "kill <player_or_dummy>")
			notify(plr, "Current effect: " .. getAdminKillEffect(plr))
			return
		end

		local success, result = killTarget(plr, targetName, true)
		notify(plr, result)
		return
	end

	-- ===========================
	-- FX COMMAND
	-- ===========================
	if cmd == "fx" or cmd == "effect" or cmd == "setfx" then
		local effectId = words[2]

		if not effectId then
			local current = getAdminKillEffect(plr)
			notify(plr, "Current effect: " .. current)
			notify(plr, "Usage: " .. PREFIX .. "fx <effect_id>")
			return
		end

		setAdminKillEffect(plr, effectId)
		notify(plr, "Kill effect set to: " .. effectId)
		return
	end

	-- ===========================
	-- FX LIST
	-- ===========================
	if cmd == "fxlist" or cmd == "effectlist" or cmd == "effects" then
		notify(plr, "=== KILL EFFECTS ===")
		notify(plr, "--- BASIC ---")
		notify(plr, "ke_ragdoll, ke_poof, ke_shatter, ke_deflate")
		notify(plr, "--- STANDARD ---")
		notify(plr, "ke_dissolve, ke_melt, ke_explode, ke_electrocute, ke_burn")
		notify(plr, "--- COOL ---")
		notify(plr, "ke_soul_rise, ke_pixelate, ke_freeze_shatter, ke_vaporize, ke_petrify, ke_lightning_strike")
		notify(plr, "--- PREMIUM ---")
		notify(plr, "ke_soul_harvest, ke_void_consume, ke_disintegrate, ke_angelic, ke_demonic, ke_cherry_blossom, ke_meteor")
		notify(plr, "--- EPIC ---")
		notify(plr, "ke_anime_slice, ke_ora_barrage, ke_galaxy_warp, ke_timestop, ke_judgement, ke_cursed_seal")
		notify(plr, "--- LEGENDARY ---")
		notify(plr, "ke_domain, ke_supernova, ke_reaper, ke_phoenix, ke_infinity")
		notify(plr, "--- ULTIMATE ---")
		notify(plr, "ke_reality_break, ke_big_bang, ke_erasure, ke_hakai")
		return
	end

	-- ===========================
	-- SPAWN USER
	-- ===========================
	if cmd == "spawnuser" or cmd == "su" then
		local username = words[2]
		if not username then
			notify(plr, "Usage: " .. PREFIX .. "spawnuser <roblox_username>")
			return
		end

		notify(plr, "Loading " .. username .. "'s avatar...")
		local model = spawnUserAvatar(plr, username)
		if model then
			notify(plr, "Spawned " .. username .. "! Use !kill " .. username .. "_Clone to test")
		end
		return
	end

	-- ===========================
	-- SPAWN NPC
	-- ===========================
	if cmd == "spawn" or cmd == "spawnnpc" then
		local npcName = words[2]
		local count = tonumber(words[3]) or 1
		if not npcName or npcName == "" then
			notify(plr, "Usage: " .. PREFIX .. "spawn <NPC_Name> [count]")
			local available = getAvailableNpcNames()
			if #available > 0 then
				notify(plr, "Available: " .. table.concat(available, ", "))
			end
			return
		end
		spawnNpc(plr, npcName, count)
		return
	end

	-- ===========================
	-- LIST NPCs
	-- ===========================
	if cmd == "list" or cmd == "listnpcs" then
		local names = getAvailableNpcNames()
		if #names > 0 then
			notify(plr, "Available NPCs: " .. table.concat(names, ", "))
		else
			notify(plr, "No NPCs found in " .. NPC_FOLDER_PATH)
		end
		return
	end

	-- ===========================
	-- CLEAR
	-- ===========================
	if cmd == "clear" or cmd == "cleardummies" or cmd == "cdummies" then
		local folder = Workspace:FindFirstChild(SPAWN_FOLDER_NAME)
		if folder then
			local count = 0
			for _, child in folder:GetChildren() do
				if child:GetAttribute("SpawnedByUserId") == plr.UserId then
					child:Destroy()
					count += 1
				end
			end
			SpawnedDummies = {}
			notify(plr, "Cleared " .. count .. " spawned model(s)")
		else
			notify(plr, "Nothing to clear")
		end
		return
	end

	-- ===========================
	-- POWER
	-- ===========================
	if cmd == "power" or cmd == "dmgmult" or cmd == "damagemult" then
		local mult = tonumber(words[2]) or 1
		local success, result = setDamageMultiplier(plr, mult)
		notify(plr, result)
		return
	end

	-- ===========================
	-- CHAOS LIST - Show all events by category
	-- ===========================
	if cmd == "chaoslist" or cmd == "chaosevents" then
		notify(plr, "=== ALL 33 CHAOS EVENTS ===")
		notify(plr, "")

		local categories = {}
		for _, ev in ipairs(CHAOS_EVENTS) do
			if not categories[ev.category] then
				categories[ev.category] = {}
			end
			table.insert(categories[ev.category], ev.name)
		end

		local categoryOrder = {"Disasters", "Environmental", "Physics", "Player", "Visual", "Survival", "Combat"}
		for _, cat in ipairs(categoryOrder) do
			if categories[cat] then
				notify(plr, "--- " .. cat:upper() .. " ---")
				notify(plr, table.concat(categories[cat], ", "))
			end
		end
		notify(plr, "")
		notify(plr, "Use: !chaos <event> [seconds]")
		notify(plr, "Or: !<event>here [seconds]  (e.g. !tornadohere)")
		return
	end

	-- ===========================
	-- CHAOS STOP
	-- ===========================
	if cmd == "chaosstop" or cmd == "stopchaos" then
		chaosInvoke(plr, "Stop", {})
		notify(plr, "Chaos stopped and cleaned up!")
		return
	end

	-- ===========================
	-- CHAOS CLEANUP
	-- ===========================
	if cmd == "chaoscleanup" or cmd == "chaosclear" then
		chaosInvoke(plr, "Cleanup", {})
		notify(plr, "Chaos effects cleaned up!")
		return
	end

	-- ===========================
	-- CHAOS RANDOM
	-- ===========================
	if cmd == "chaosrandom" or cmd == "randomchaos" then
		local ok, result = chaosInvoke(plr, "Random", {})
		if ok then
			notify(plr, "Random chaos triggered!")
		end
		return
	end

	-- ===========================
	-- CHAOS AUTO
	-- ===========================
	if cmd == "chaosauto" or cmd == "autochaos" then
		local arg = (words[2] or ""):lower()
		if arg == "on" or arg == "1" or arg == "true" then
			chaosInvoke(plr, "AutoOn", {})
			notify(plr, "Auto chaos ENABLED")
		elseif arg == "off" or arg == "0" or arg == "false" then
			chaosInvoke(plr, "AutoOff", {})
			notify(plr, "Auto chaos DISABLED")
		else
			notify(plr, "Usage: !chaosauto [on|off]")
		end
		return
	end

	-- ===========================
	-- CHAOS <event> [duration] - Main chaos command
	-- ===========================
	if cmd == "chaos" or cmd == "chaoshere" then
		local eventName = words[2]
		local duration = tonumber(words[3])

		if not eventName then
			notify(plr, "Usage: !chaos <event> [seconds]")
			notify(plr, "Use !chaoslist to see all events")
			return
		end

		local ev = findChaosEvent(eventName)
		if not ev then
			notify(plr, "Unknown event: " .. eventName)
			notify(plr, "Use !chaoslist to see all events")
			return
		end

		duration = duration or ev.duration
		chaosInvoke(plr, "StartHere", { event = ev.name, duration = duration })
		notify(plr, string.format("Spawning %s at your position (%ds)", ev.name:upper(), duration))
		return
	end

	-- ===========================
	-- SHORTHAND: <event>here [duration]
	-- e.g., !meteorhere, !tornadohere 20, !blackouthere
	-- ===========================
	local hereMatch = cmd:match("^(.+)here$")
	if hereMatch then
		local ev = findChaosEvent(hereMatch)
		if ev then
			local duration = tonumber(words[2]) or ev.duration
			chaosInvoke(plr, "StartHere", { event = ev.name, duration = duration })
			notify(plr, string.format("%s HERE (%ds)", ev.name:upper(), duration))
			return
		end
	end

	-- ===========================
	-- DIRECT EVENT NAMES (without "here" suffix)
	-- e.g., !meteor 15, !tornado, !blackout 10
	-- ===========================
	local ev = findChaosEvent(cmd)
	if ev then
		local duration = tonumber(words[2]) or ev.duration
		chaosInvoke(plr, "StartHere", { event = ev.name, duration = duration })
		notify(plr, string.format("%s spawned at your position (%ds)", ev.name:upper(), duration))
		return
	end

	-- Unknown command
	notify(plr, "Unknown command. Use " .. PREFIX .. "help")
end

-- =========================
-- PLAYER CONNECTIONS
-- =========================
local function setupPlayer(plr: Player)
	hookRespawn(plr)
	plr.Chatted:Connect(function(msg)
		handleCommand(plr, msg)
	end)

	plr.CharacterAdded:Connect(function(char)
		task.wait(0.2)
		if GodMode[plr] then
			local hum = char:FindFirstChildOfClass("Humanoid")
			if hum then
				hum.MaxHealth = math.huge
				hum.Health = math.huge
			end
		end
		local fx = AdminEquippedEffect[plr.UserId]
		if fx then
			char:SetAttribute("Equipped_KillEffect", fx)
		end
	end)
end

Players.PlayerAdded:Connect(setupPlayer)

for _, plr in Players:GetPlayers() do
	setupPlayer(plr)
end

Players.PlayerRemoving:Connect(function(plr)
	SavedState[plr] = nil
	GodMode[plr] = nil
	AdminEquippedEffect[plr.UserId] = nil
end)

print("[AdminSystem] Loaded with full Chaos System integration (33 events)")
