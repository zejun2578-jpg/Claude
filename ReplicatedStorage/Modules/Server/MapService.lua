--[[
    MapService.lua (SERVER)
    Handles loading and graceful cleanup of maps
    Features: Batched destruction, no lag spikes, spawn point management
]]

local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Modules.Config)
local Cleanup = require(ReplicatedStorage.Modules.Util.Cleanup)
local Signal = require(ReplicatedStorage.Modules.Util.Signal)

local MapService = {}
MapService.MapLoaded = Signal.new()
MapService.MapUnloaded = Signal.new()

-- Private state
local currentMap = nil
local currentMapName = nil
local mapContainer = nil
local cleanupConnection = nil
local spawnPoints = {}

-- Initialize map container
local function initializeContainer()
    mapContainer = Workspace:FindFirstChild("MapContainer")
    if not mapContainer then
        mapContainer = Instance.new("Folder")
        mapContainer.Name = "MapContainer"
        mapContainer.Parent = Workspace
    end
end

-- Find spawn points in the map
local function findSpawnPoints(map)
    local spawns = {}
    local spawnsFolder = map:FindFirstChild("Spawns")

    if spawnsFolder then
        for _, spawn in ipairs(spawnsFolder:GetChildren()) do
            if spawn:IsA("SpawnLocation") or spawn:IsA("Part") then
                table.insert(spawns, spawn)
            end
        end
    end

    -- Fallback: search for any SpawnLocation in the map
    if #spawns == 0 then
        for _, descendant in ipairs(map:GetDescendants()) do
            if descendant:IsA("SpawnLocation") then
                table.insert(spawns, descendant)
            end
        end
    end

    -- Final fallback: create a default spawn at map center
    if #spawns == 0 then
        warn("[MapService] No spawn points found in map, creating default")
        local defaultSpawn = Instance.new("SpawnLocation")
        defaultSpawn.Name = "DefaultSpawn"
        defaultSpawn.Size = Vector3.new(10, 1, 10)
        defaultSpawn.Transparency = 0.5
        defaultSpawn.CanCollide = true
        defaultSpawn.Anchored = true
        defaultSpawn.Position = Vector3.new(0, 50, 0)
        defaultSpawn.Parent = map
        table.insert(spawns, defaultSpawn)
    end

    return spawns
end

-- Load a map by name
function MapService.LoadMap(mapName)
    -- Cleanup current map first
    if currentMap then
        MapService.UnloadMap()
    end

    initializeContainer()

    -- Find map in ServerStorage
    local mapsFolder = ServerStorage:FindFirstChild("Maps")
    if not mapsFolder then
        warn("[MapService] Maps folder not found in ServerStorage")
        return false
    end

    local mapConfig = Config.GetMapByName(mapName)
    if not mapConfig then
        warn("[MapService] Map config not found:", mapName)
        return false
    end

    local mapModel = mapsFolder:FindFirstChild(mapConfig.ModelName)
    if not mapModel then
        warn("[MapService] Map model not found:", mapConfig.ModelName)
        return false
    end

    -- Clone and load map
    print("[MapService] Loading map:", mapName)
    local mapClone = mapModel:Clone()
    mapClone.Name = "CurrentMap"
    mapClone.Parent = mapContainer

    currentMap = mapClone
    currentMapName = mapName

    -- Find spawn points
    spawnPoints = findSpawnPoints(mapClone)
    print("[MapService] Found", #spawnPoints, "spawn points")

    MapService.MapLoaded:Fire(mapName, mapClone)
    return true
end

-- Unload current map with graceful cleanup
function MapService.UnloadMap(onComplete)
    if not currentMap then
        if onComplete then onComplete() end
        return
    end

    print("[MapService] Unloading map:", currentMapName)

    -- Fire event
    MapService.MapUnloaded:Fire(currentMapName)

    -- Cancel any ongoing cleanup
    if cleanupConnection then
        cleanupConnection:Disconnect()
        cleanupConnection = nil
    end

    -- Graceful batched cleanup
    local mapToCleanup = currentMap
    currentMap = nil
    currentMapName = nil
    spawnPoints = {}

    -- Use batched cleanup to prevent lag
    cleanupConnection = Cleanup.destroyDescendantsBatched(
        mapToCleanup,
        Config.Performance.CleanupBatchSize,
        function()
            print("[MapService] Map cleanup complete")
            cleanupConnection = nil
            if onComplete then onComplete() end
        end
    )
end

-- Get random spawn point
function MapService.GetRandomSpawnPoint()
    if #spawnPoints == 0 then
        warn("[MapService] No spawn points available")
        return CFrame.new(0, 50, 0)
    end

    local spawn = spawnPoints[math.random(1, #spawnPoints)]
    return spawn.CFrame + Vector3.new(0, 3, 0) -- Spawn slightly above
end

-- Get all spawn points
function MapService.GetAllSpawnPoints()
    return spawnPoints
end

-- Get current map
function MapService.GetCurrentMap()
    return currentMap, currentMapName
end

-- Check if map is loaded
function MapService.IsMapLoaded()
    return currentMap ~= nil
end

return MapService
