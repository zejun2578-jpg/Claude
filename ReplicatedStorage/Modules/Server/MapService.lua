--[[
    MapService.lua
    Optimized map loading with pooling and chunked cleanup

    Features:
    - Map pooling: clone once, move to position (no lag spikes)
    - Chunked cleanup: destroy instances in batches via Heartbeat
    - Asset preloading for smoother loading
    - Spawn point management
]]

local Players = game:GetService("Players")
local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ContentProvider = game:GetService("ContentProvider")
local RunService = game:GetService("RunService")
local Workspace = workspace

local Modules = ReplicatedStorage:WaitForChild("Modules", 10)
local Config = require(Modules:WaitForChild("Config"))
local Signal = require(Modules:WaitForChild("Signal"))

local MapService = {}

--------------------------------------------------------------------------------
-- SIGNALS
--------------------------------------------------------------------------------
MapService.MapLoaded = Signal.new()
MapService.MapUnloaded = Signal.new()
MapService.CleanupProgress = Signal.new()

--------------------------------------------------------------------------------
-- CONSTANTS
--------------------------------------------------------------------------------
local FAR_POSITION = Config.MapLoader.FarPosition or Vector3.new(0, -50000, 0)
local FAR_CFRAME = CFrame.new(FAR_POSITION)
local CLEANUP_BATCH_SIZE = Config.MapLoader.CleanupBatchSize or 50

--------------------------------------------------------------------------------
-- STATE
--------------------------------------------------------------------------------
local state = {
    -- Map templates source
    templatesFolder = nil,

    -- Workspace containers
    activeMapsFolder = nil,
    inactiveMapsFolder = nil,
    roundRuntimeFolder = nil,

    -- Map pool: [mapName] = { container, pivotModel, spawns }
    mapPool = {},

    -- Currently active map
    currentMap = nil,
    currentMapName = nil,

    -- Spawn management
    currentSpawns = {},
    usedSpawnIndices = {},
    playerSpawnIndex = {},

    -- Map anchor
    mapAnchor = nil,
}

--------------------------------------------------------------------------------
-- WORKSPACE SETUP
--------------------------------------------------------------------------------

local function setupFolders()
    -- Find or create Maps folder
    state.activeMapsFolder = Workspace:FindFirstChild("Maps")
    if not state.activeMapsFolder then
        state.activeMapsFolder = Instance.new("Folder")
        state.activeMapsFolder.Name = "Maps"
        state.activeMapsFolder.Parent = Workspace
    end

    -- Find or create MapsInactive folder
    state.inactiveMapsFolder = Workspace:FindFirstChild("MapsInactive")
    if not state.inactiveMapsFolder then
        state.inactiveMapsFolder = Instance.new("Folder")
        state.inactiveMapsFolder.Name = "MapsInactive"
        state.inactiveMapsFolder.Parent = Workspace
    end

    -- Find or create RoundRuntime folder
    state.roundRuntimeFolder = Workspace:FindFirstChild("RoundRuntime")
    if not state.roundRuntimeFolder then
        state.roundRuntimeFolder = Instance.new("Folder")
        state.roundRuntimeFolder.Name = "RoundRuntime"
        state.roundRuntimeFolder.Parent = Workspace
    end

    -- Find map templates
    state.templatesFolder = ServerStorage:FindFirstChild("Game Maps")
        or ReplicatedStorage:FindFirstChild("Game Maps")

    if not state.templatesFolder then
        warn("[MapService] No 'Game Maps' folder found!")
    end

    -- Find map anchor
    state.mapAnchor = Workspace:FindFirstChild("MapSpawn")
end

--------------------------------------------------------------------------------
-- UTILITIES
--------------------------------------------------------------------------------

local function getAnchorCFrame()
    if state.mapAnchor and state.mapAnchor:IsA("BasePart") then
        local cf = state.mapAnchor.CFrame
        -- Only use yaw rotation, ignore pitch/roll
        local y, _, _ = cf:ToEulerAnglesYXZ()
        return CFrame.new(cf.Position) * CFrame.Angles(0, y, 0)
    end
    return CFrame.new(0, 0, 0)
end

local function ensurePrimaryPart(model)
    if model.PrimaryPart then return true end

    -- Find first BasePart
    for _, descendant in ipairs(model:GetDescendants()) do
        if descendant:IsA("BasePart") then
            model.PrimaryPart = descendant
            return true
        end
    end

    return false
end

local function extractPivotModel(container)
    if not container then return nil end

    -- If it's already a model, use it
    if container:IsA("Model") then return container end

    -- If it's a folder, find the main model inside
    if container:IsA("Folder") then
        -- First try finding a model with the same name
        local sameName = container:FindFirstChild(container.Name)
        if sameName and sameName:IsA("Model") then
            return sameName
        end

        -- Otherwise find any model
        for _, child in ipairs(container:GetChildren()) do
            if child:IsA("Model") then
                return child
            end
        end
    end

    return nil
end

local function getFirstBasePart(instance)
    if instance:IsA("BasePart") then return instance end

    if instance:IsA("Model") then
        if instance.PrimaryPart then return instance.PrimaryPart end
        for _, descendant in ipairs(instance:GetDescendants()) do
            if descendant:IsA("BasePart") then
                return descendant
            end
        end
    end

    return nil
end

--------------------------------------------------------------------------------
-- ASSET PRELOADING
--------------------------------------------------------------------------------

local function preloadAssets(container)
    if not Config.MapLoader.PreloadAssets then return end

    local assets = {}

    for _, descendant in ipairs(container:GetDescendants()) do
        if descendant:IsA("Decal") or
           descendant:IsA("Texture") or
           descendant:IsA("MeshPart") or
           descendant:IsA("UnionOperation") or
           descendant:IsA("Sound") then
            table.insert(assets, descendant)
        end
    end

    if #assets > 0 then
        pcall(function()
            ContentProvider:PreloadAsync(assets)
        end)
    end

    print("[MapService] Preloaded", #assets, "assets")
end

--------------------------------------------------------------------------------
-- SPAWN POINT EXTRACTION
--------------------------------------------------------------------------------

local function extractSpawns(mapRoot)
    local spawns = {}

    -- Find Spawns folder
    local spawnsFolder = nil
    for _, descendant in ipairs(mapRoot:GetDescendants()) do
        if descendant.Name == "Spawns" and (descendant:IsA("Folder") or descendant:IsA("Model")) then
            spawnsFolder = descendant
            break
        end
    end

    if not spawnsFolder then
        warn("[MapService] No Spawns folder found in map!")
        return spawns
    end

    -- Extract numbered spawns
    local numberedSpawns = {}

    for _, node in ipairs(spawnsFolder:GetChildren()) do
        local num = tonumber(node.Name:match("#(%d+)") or node.Name:match("(%d+)"))
        if num then
            local part = getFirstBasePart(node)
            if part then
                numberedSpawns[num] = part
            end
        end
    end

    -- Sort by number
    local keys = {}
    for k in pairs(numberedSpawns) do
        table.insert(keys, k)
    end
    table.sort(keys)

    for _, k in ipairs(keys) do
        table.insert(spawns, numberedSpawns[k])
    end

    -- If no numbered spawns, just grab all SpawnLocations
    if #spawns == 0 then
        for _, descendant in ipairs(spawnsFolder:GetDescendants()) do
            if descendant:IsA("SpawnLocation") or descendant:IsA("BasePart") then
                table.insert(spawns, descendant)
            end
        end
    end

    print("[MapService] Found", #spawns, "spawn points")
    return spawns
end

--------------------------------------------------------------------------------
-- MAP POOLING
--------------------------------------------------------------------------------

local function getTemplate(mapName)
    if not state.templatesFolder then return nil end
    return state.templatesFolder:FindFirstChild(mapName)
end

local function spawnOrGetMap(mapName)
    -- Check if already in pool
    if state.mapPool[mapName] and
       state.mapPool[mapName].container and
       state.mapPool[mapName].container.Parent then
        return state.mapPool[mapName]
    end

    -- Get template
    local template = getTemplate(mapName)
    if not template then
        warn("[MapService] Map template not found:", mapName)
        return nil
    end

    -- Clone template
    local clone = template:Clone()
    clone.Parent = state.inactiveMapsFolder

    -- Find pivot model
    local pivotModel = extractPivotModel(clone)
    if pivotModel and ensurePrimaryPart(pivotModel) then
        -- Move far away initially
        pivotModel:PivotTo(FAR_CFRAME)
    end

    -- Extract spawns
    local spawns = extractSpawns(clone)

    -- Store in pool
    state.mapPool[mapName] = {
        container = clone,
        pivotModel = pivotModel,
        spawns = spawns,
    }

    -- Preload assets in background
    task.defer(function()
        preloadAssets(clone)
    end)

    print("[MapService] Map added to pool:", mapName)
    return state.mapPool[mapName]
end

--------------------------------------------------------------------------------
-- MAP LOADING/UNLOADING
--------------------------------------------------------------------------------

function MapService.LoadMap(mapName)
    -- Unload current map first
    MapService.UnloadCurrentMap()

    -- Get or create pooled map
    local mapPack = spawnOrGetMap(mapName)
    if not mapPack then
        return false
    end

    -- Move to active folder
    mapPack.container.Parent = state.activeMapsFolder

    -- Move to anchor position
    if mapPack.pivotModel and ensurePrimaryPart(mapPack.pivotModel) then
        mapPack.pivotModel:PivotTo(getAnchorCFrame())
    end

    -- Update state
    state.currentMap = mapPack
    state.currentMapName = mapName
    state.currentSpawns = mapPack.spawns or {}
    state.usedSpawnIndices = {}
    state.playerSpawnIndex = {}

    MapService.MapLoaded:Fire(mapName, mapPack.container)

    print("[MapService] Map loaded:", mapName)
    return true
end

function MapService.UnloadCurrentMap()
    if not state.currentMap then return end

    local mapPack = state.currentMap
    local mapName = state.currentMapName

    -- Move far away
    if mapPack.pivotModel and ensurePrimaryPart(mapPack.pivotModel) then
        mapPack.pivotModel:PivotTo(FAR_CFRAME)
    end

    -- Move to inactive folder
    if mapPack.container then
        mapPack.container.Parent = state.inactiveMapsFolder
    end

    -- Clear state
    state.currentMap = nil
    state.currentMapName = nil
    state.currentSpawns = {}
    state.usedSpawnIndices = {}
    state.playerSpawnIndex = {}

    -- Clear runtime folder
    MapService.ClearRuntimeFolder()

    MapService.MapUnloaded:Fire(mapName)

    print("[MapService] Map unloaded:", mapName)
end

--------------------------------------------------------------------------------
-- CHUNKED CLEANUP
--------------------------------------------------------------------------------

function MapService.ClearRuntimeFolder()
    local folder = state.roundRuntimeFolder
    if not folder then return end

    local children = folder:GetChildren()
    if #children == 0 then return end

    -- Destroy in batches to avoid lag
    local index = 1
    local total = #children

    local connection
    connection = RunService.Heartbeat:Connect(function()
        local batchEnd = math.min(index + CLEANUP_BATCH_SIZE - 1, total)

        for i = index, batchEnd do
            local child = children[i]
            if child and child.Parent then
                child:Destroy()
            end
        end

        index = batchEnd + 1
        MapService.CleanupProgress:Fire(index - 1, total)

        if index > total then
            connection:Disconnect()
        end
    end)
end

-- Full map cleanup (destroys pooled maps - use sparingly)
function MapService.DestroyPooledMap(mapName)
    local mapPack = state.mapPool[mapName]
    if not mapPack then return end

    if mapPack.container then
        local children = mapPack.container:GetDescendants()
        local total = #children

        -- Batch destroy
        local index = 1
        while index <= total do
            local batchEnd = math.min(index + CLEANUP_BATCH_SIZE - 1, total)

            for i = index, batchEnd do
                local child = children[i]
                if child and child.Parent then
                    child:Destroy()
                end
            end

            index = batchEnd + 1
            RunService.Heartbeat:Wait()
        end

        mapPack.container:Destroy()
    end

    state.mapPool[mapName] = nil
    print("[MapService] Pool destroyed:", mapName)
end

--------------------------------------------------------------------------------
-- SPAWN MANAGEMENT
--------------------------------------------------------------------------------

local function shuffleArray(arr)
    local copy = {}
    for _, v in ipairs(arr) do
        table.insert(copy, v)
    end
    for i = #copy, 2, -1 do
        local j = math.random(1, i)
        copy[i], copy[j] = copy[j], copy[i]
    end
    return copy
end

function MapService.ReserveSpawnsForPlayers(players)
    state.usedSpawnIndices = {}
    state.playerSpawnIndex = {}

    if #state.currentSpawns == 0 then
        warn("[MapService] No spawns available!")
        return
    end

    -- Create shuffled spawn indices
    local availableIndices = {}
    for i = 1, #state.currentSpawns do
        table.insert(availableIndices, i)
    end
    availableIndices = shuffleArray(availableIndices)

    -- Assign spawns to players
    for i, player in ipairs(players) do
        local spawnIndex = availableIndices[((i - 1) % #availableIndices) + 1]
        state.playerSpawnIndex[player] = spawnIndex

        if i <= #availableIndices then
            state.usedSpawnIndices[spawnIndex] = player
        end
    end

    print("[MapService] Reserved spawns for", #players, "players")
end

function MapService.GetUnusedSpawnIndex()
    for i = 1, #state.currentSpawns do
        if not state.usedSpawnIndices[i] then
            return i
        end
    end
    return math.random(1, math.max(1, #state.currentSpawns))
end

function MapService.GetSpawnForPlayer(player)
    local index = state.playerSpawnIndex[player]
    if index then
        return state.currentSpawns[index]
    end
    return nil
end

--------------------------------------------------------------------------------
-- TELEPORTATION
--------------------------------------------------------------------------------

local function ensureCharacter(player, timeout)
    timeout = timeout or 8
    local startTime = os.clock()

    while os.clock() - startTime < timeout do
        local character = player.Character
        if character then
            local humanoid = character:FindFirstChildOfClass("Humanoid")
            local hrp = character:FindFirstChild("HumanoidRootPart")
            if humanoid and hrp then
                return character, humanoid, hrp
            end
        end
        task.wait(0.05)
    end

    return nil
end

function MapService.TeleportPlayerToSpawn(player, spawnPart)
    if not player or not player.Parent then return false end

    -- Get spawn
    spawnPart = spawnPart or MapService.GetSpawnForPlayer(player)
    if not spawnPart then
        -- Try to get an unused spawn
        local index = MapService.GetUnusedSpawnIndex()
        spawnPart = state.currentSpawns[index]

        if spawnPart then
            state.playerSpawnIndex[player] = index
            state.usedSpawnIndices[index] = player
        end
    end

    if not spawnPart then
        warn("[MapService] No spawn available for", player.Name)
        return false
    end

    -- Wait for character
    local character, humanoid, hrp = ensureCharacter(player, 8)
    if not (character and hrp) then
        warn("[MapService] Character not ready for", player.Name)
        return false
    end

    -- Calculate position above spawn
    local spawnHeight = (spawnPart.Size and spawnPart.Size.Y) or 2
    local targetCFrame = spawnPart.CFrame * CFrame.new(0, spawnHeight / 2 + 4, 0)

    -- Stop velocity
    hrp.AssemblyLinearVelocity = Vector3.zero
    hrp.AssemblyAngularVelocity = Vector3.zero

    -- Anchor briefly for teleport
    hrp.Anchored = true
    character:PivotTo(targetCFrame)

    RunService.Heartbeat:Wait()

    task.defer(function()
        if hrp and hrp.Parent then
            hrp.Anchored = false
        end
    end)

    return true
end

function MapService.TeleportAllToSpawns(players)
    MapService.ReserveSpawnsForPlayers(players)

    for _, player in ipairs(players) do
        task.spawn(function()
            MapService.TeleportPlayerToSpawn(player)
        end)
    end

    print("[MapService] Teleported", #players, "players to spawns")
end

--------------------------------------------------------------------------------
-- RUNTIME SPAWNING
--------------------------------------------------------------------------------

function MapService.SpawnInRuntime(instance)
    if state.roundRuntimeFolder then
        instance.Parent = state.roundRuntimeFolder
    end
    return instance
end

function MapService.GetRuntimeFolder()
    return state.roundRuntimeFolder
end

--------------------------------------------------------------------------------
-- PUBLIC API
--------------------------------------------------------------------------------

function MapService.Initialize()
    setupFolders()

    -- Pre-pool all maps if enabled
    if Config.MapLoader.PoolMaps then
        for _, map in ipairs(Config.Maps) do
            task.spawn(function()
                spawnOrGetMap(map.Name)
            end)
        end
    end

    print("[MapService] Initialized!")
end

function MapService.GetCurrentMap()
    return state.currentMapName, state.currentMap
end

function MapService.GetCurrentSpawns()
    return state.currentSpawns
end

function MapService.GetMapContainer()
    return state.currentMap and state.currentMap.container
end

function MapService.IsMapLoaded()
    return state.currentMap ~= nil
end

function MapService.GetAvailableMaps()
    if not state.templatesFolder then return {} end

    local maps = {}
    for _, child in ipairs(state.templatesFolder:GetChildren()) do
        if child:IsA("Folder") or child:IsA("Model") then
            table.insert(maps, child.Name)
        end
    end
    return maps
end

return MapService
