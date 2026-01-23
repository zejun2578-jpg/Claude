--[[
    ChaosService.lua (SERVER)
    Manages chaos/disaster events during rounds
    Features: Chaos meter, random selection, forecast, cooldowns, event management
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")

local Config = require(ReplicatedStorage.Modules.Config)
local Signal = require(ReplicatedStorage.Modules.Util.Signal)

local ChaosService = {}
ChaosService.EventStarted = Signal.new()
ChaosService.EventEnded = Signal.new()
ChaosService.ForecastChanged = Signal.new()

-- Private state
local chaosData = {
    chaosMeter = 0,
    chaosThreshold = 100,
    activeEvents = {}, -- {[eventName] = {module, startTime, tickConnection}}
    cooldowns = {}, -- {[eventName] = tick()}
    forecast = {}, -- Array of 3 event names
    isRunning = false,
    lastEventTime = 0,
}

local chaosModules = {} -- Cached chaos event modules
local heartbeatConnection = nil

-- Load all chaos event modules
local function loadChaosModules()
    local chaosFolder = ReplicatedStorage.Modules:FindFirstChild("Chaos")
    if not chaosFolder then
        warn("[ChaosService] Chaos folder not found in ReplicatedStorage.Modules")
        return
    end

    for _, eventName in ipairs(Config.ChaosEvents) do
        local moduleScript = chaosFolder:FindFirstChild(eventName)
        if moduleScript and moduleScript:IsA("ModuleScript") then
            local success, module = pcall(require, moduleScript)
            if success then
                chaosModules[eventName] = module
                print("[ChaosService] Loaded chaos module:", eventName)
            else
                warn("[ChaosService] Failed to load chaos module:", eventName, module)
            end
        else
            warn("[ChaosService] Chaos module not found:", eventName)
        end
    end
end

-- Generate new forecast
local function generateForecast()
    chaosData.forecast = {}
    local availableEvents = {}

    -- Only include events not on cooldown
    for eventName, module in pairs(chaosModules) do
        local cooldownEnd = chaosData.cooldowns[eventName] or 0
        if tick() >= cooldownEnd then
            table.insert(availableEvents, eventName)
        end
    end

    -- Pick 3 random events (or all available if less than 3)
    local count = math.min(Config.ChaosSettings.ForecastCount, #availableEvents)
    for i = 1, count do
        local index = math.random(1, #availableEvents)
        table.insert(chaosData.forecast, availableEvents[index])
        table.remove(availableEvents, index)
    end

    print("[ChaosService] New forecast:", table.concat(chaosData.forecast, ", "))
    ChaosService.ForecastChanged:Fire(chaosData.forecast)
end

-- Check if event is on cooldown
local function isOnCooldown(eventName)
    local module = chaosModules[eventName]
    if not module or not module.Cooldown then return false end

    local cooldownEnd = chaosData.cooldowns[eventName] or 0
    return tick() < cooldownEnd
end

-- Check if event can stack with active events
local function canStack(eventName)
    local module = chaosModules[eventName]
    if not module then return false end

    if module.CanStack then return true end

    -- Check if event is already active
    return chaosData.activeEvents[eventName] == nil
end

-- Get random event from forecast
local function getRandomEventFromForecast()
    if #chaosData.forecast == 0 then
        return nil
    end

    -- Try to pick an event that can stack
    local attempts = 0
    while attempts < 10 do
        local eventName = chaosData.forecast[math.random(1, #chaosData.forecast)]
        if not isOnCooldown(eventName) and canStack(eventName) then
            return eventName
        end
        attempts = attempts + 1
    end

    return nil
end

-- Start a chaos event
local function startEvent(eventName)
    local module = chaosModules[eventName]
    if not module then
        warn("[ChaosService] Chaos module not found:", eventName)
        return false
    end

    -- Check max active events
    local activeCount = 0
    for _ in pairs(chaosData.activeEvents) do
        activeCount = activeCount + 1
    end

    if activeCount >= Config.ChaosSettings.MaxActiveEvents then
        return false
    end

    print("[ChaosService] Starting event:", eventName)

    -- Create context for event
    local context = {
        Players = Players,
        Workspace = game.Workspace,
        VFXFolder = ReplicatedStorage:FindFirstChild("All vfxs + models"),
        EventName = eventName,
    }

    -- Start event
    local success, err = pcall(function()
        if module.Start then
            module.Start(context)
        end
    end)

    if not success then
        warn("[ChaosService] Error starting event:", eventName, err)
        return false
    end

    -- Setup tick connection if module has Tick function
    local tickConnection = nil
    if module.Tick then
        tickConnection = RunService.Heartbeat:Connect(function(dt)
            pcall(function()
                module.Tick(dt, context)
            end)
        end)
    end

    -- Track active event
    chaosData.activeEvents[eventName] = {
        module = module,
        startTime = tick(),
        duration = module.Duration or 30,
        tickConnection = tickConnection,
        context = context,
    }

    -- Set cooldown
    if module.Cooldown then
        chaosData.cooldowns[eventName] = tick() + module.Cooldown
    end

    chaosData.lastEventTime = tick()

    ChaosService.EventStarted:Fire(eventName, module.Duration or 30)
    return true
end

-- Stop a chaos event
local function stopEvent(eventName)
    local eventData = chaosData.activeEvents[eventName]
    if not eventData then return end

    print("[ChaosService] Stopping event:", eventName)

    -- Disconnect tick
    if eventData.tickConnection then
        eventData.tickConnection:Disconnect()
    end

    -- Stop event
    local success, err = pcall(function()
        if eventData.module.Stop then
            eventData.module.Stop(eventData.context)
        end
    end)

    if not success then
        warn("[ChaosService] Error stopping event:", eventName, err)
    end

    -- Remove from active events
    chaosData.activeEvents[eventName] = nil

    ChaosService.EventEnded:Fire(eventName)
end

-- Update loop (called every Heartbeat when running)
local function onHeartbeat(dt)
    if not chaosData.isRunning then return end

    -- Increase chaos meter
    chaosData.chaosMeter = chaosData.chaosMeter + (Config.ChaosSettings.MeterIncreaseRate * dt)

    -- Check if should trigger event
    if chaosData.chaosMeter >= chaosData.chaosThreshold then
        local timeSinceLastEvent = tick() - chaosData.lastEventTime

        if timeSinceLastEvent >= Config.ChaosSettings.MinTimeBetweenEvents then
            local eventName = getRandomEventFromForecast()
            if eventName then
                startEvent(eventName)

                -- Reset meter with random variance
                local variance = math.random(-Config.ChaosSettings.ThresholdVariance, Config.ChaosSettings.ThresholdVariance)
                chaosData.chaosThreshold = Config.ChaosSettings.BaseThreshold + variance
                chaosData.chaosMeter = 0
            end
        end
    end

    -- Check active events for expiration
    for eventName, eventData in pairs(chaosData.activeEvents) do
        local elapsed = tick() - eventData.startTime
        if elapsed >= eventData.duration then
            stopEvent(eventName)
        end
    end
end

-- Public API
function ChaosService.Initialize()
    loadChaosModules()
    print("[ChaosService] Initialized with", #Config.ChaosEvents, "chaos events")
end

function ChaosService.StartChaos()
    chaosData.isRunning = true
    chaosData.chaosMeter = 0
    chaosData.chaosThreshold = Config.ChaosSettings.BaseThreshold
    chaosData.lastEventTime = tick()

    generateForecast()

    if not heartbeatConnection then
        heartbeatConnection = RunService.Heartbeat:Connect(onHeartbeat)
    end

    print("[ChaosService] Chaos system started")
end

function ChaosService.StopChaos()
    chaosData.isRunning = false

    -- Stop all active events
    for eventName in pairs(chaosData.activeEvents) do
        stopEvent(eventName)
    end

    if heartbeatConnection then
        heartbeatConnection:Disconnect()
        heartbeatConnection = nil
    end

    print("[ChaosService] Chaos system stopped")
end

function ChaosService.GetForecast()
    return chaosData.forecast
end

function ChaosService.GetActiveEvents()
    local active = {}
    for eventName in pairs(chaosData.activeEvents) do
        table.insert(active, eventName)
    end
    return active
end

function ChaosService.GetChaosMeter()
    return chaosData.chaosMeter, chaosData.chaosThreshold
end

-- Force trigger a specific event (for testing)
function ChaosService.ForceEvent(eventName)
    if not chaosModules[eventName] then
        warn("[ChaosService] Event not found:", eventName)
        return false
    end

    return startEvent(eventName)
end

return ChaosService
