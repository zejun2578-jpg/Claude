--[[
    ChaosService.lua
    Manages chaos/disaster events with forecast system

    Features:
    - Chaos Forecast: shows 3 possible events, server picks one
    - ChaosMeter builds up over time
    - Multiple active events with stacking rules
    - Server handles gameplay, client handles VFX
    - Uses VFX from ReplicatedStorage["All vfxs + models"]
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Modules = ReplicatedStorage:WaitForChild("Modules", 10)
local Config = require(Modules:WaitForChild("Config"))
local RoundState = require(Modules:WaitForChild("RoundState"))
local Signal = require(Modules:WaitForChild("Signal"))

local ChaosService = {}

--------------------------------------------------------------------------------
-- SIGNALS
--------------------------------------------------------------------------------
ChaosService.EventStarted = Signal.new()    -- (eventName, duration)
ChaosService.EventEnded = Signal.new()      -- (eventName)
ChaosService.ForecastChanged = Signal.new() -- (forecast)
ChaosService.MeterChanged = Signal.new()    -- (meter, threshold)

--------------------------------------------------------------------------------
-- STATE
--------------------------------------------------------------------------------
local state = {
    isRunning = false,

    -- Chaos meter
    chaosMeter = 0,
    chaosThreshold = 100,

    -- Active events: [eventName] = { module, startTime, duration, tickConnection, context }
    activeEvents = {},

    -- Cooldowns: [eventName] = endTime
    cooldowns = {},

    -- Forecast: upcoming possible events
    forecast = {},
    forecastTime = 0,

    -- Timing
    lastEventTime = 0,
    lastForecastTime = 0,

    -- Remote
    ChaosEvent = nil,

    -- Heartbeat connection
    heartbeatConnection = nil,
}

-- Loaded chaos event modules
local chaosModules = {}

--------------------------------------------------------------------------------
-- REMOTE SETUP
--------------------------------------------------------------------------------

local function setupRemote()
    local Remotes = ReplicatedStorage:FindFirstChild("Remotes")
    if not Remotes then
        Remotes = Instance.new("Folder")
        Remotes.Name = "Remotes"
        Remotes.Parent = ReplicatedStorage
    end

    state.ChaosEvent = Remotes:FindFirstChild("ChaosEvent")
    if not state.ChaosEvent then
        state.ChaosEvent = Instance.new("RemoteEvent")
        state.ChaosEvent.Name = "ChaosEvent"
        state.ChaosEvent.Parent = Remotes
    end
end

local function sendToAll(action, data)
    if state.ChaosEvent then
        state.ChaosEvent:FireAllClients({
            action = action,
            data = data,
        })
    end
end

--------------------------------------------------------------------------------
-- MODULE LOADING
--------------------------------------------------------------------------------

local function loadChaosModules()
    local chaosFolder = ReplicatedStorage.Modules:FindFirstChild("Chaos")
    if not chaosFolder then
        warn("[ChaosService] Chaos modules folder not found at ReplicatedStorage.Modules.Chaos")
        return
    end

    for _, eventName in ipairs(Config.ChaosEvents) do
        local moduleScript = chaosFolder:FindFirstChild(eventName)
        if moduleScript and moduleScript:IsA("ModuleScript") then
            local success, module = pcall(require, moduleScript)
            if success then
                chaosModules[eventName] = module
                print("[ChaosService] Loaded event:", eventName)
            else
                warn("[ChaosService] Failed to load:", eventName, module)
            end
        else
            -- Create stub module for missing events
            chaosModules[eventName] = {
                Name = eventName,
                DisplayName = eventName:gsub("(%u)", " %1"):gsub("^%s", ""),
                Duration = 20,
                Cooldown = 45,
                CanStack = false,
                Start = function(context)
                    print("[ChaosService] Stub event started:", eventName)
                end,
                Stop = function(context)
                    print("[ChaosService] Stub event stopped:", eventName)
                end,
            }
        end
    end

    print("[ChaosService] Loaded", #Config.ChaosEvents, "chaos events")
end

--------------------------------------------------------------------------------
-- UTILITIES
--------------------------------------------------------------------------------

local function getVFXFolder()
    return ReplicatedStorage:FindFirstChild("All vfxs + models")
end

local function isOnCooldown(eventName)
    local cooldownEnd = state.cooldowns[eventName] or 0
    return tick() < cooldownEnd
end

local function canStack(eventName)
    local module = chaosModules[eventName]
    if not module then return false end

    if module.CanStack then return true end

    return state.activeEvents[eventName] == nil
end

local function getActiveEventCount()
    local count = 0
    for _ in pairs(state.activeEvents) do
        count = count + 1
    end
    return count
end

local function createEventContext(eventName)
    return {
        EventName = eventName,
        Players = Players,
        Workspace = workspace,
        VFXFolder = getVFXFolder(),
        RoundRuntime = workspace:FindFirstChild("RoundRuntime"),
        SendToAll = sendToAll,
    }
end

--------------------------------------------------------------------------------
-- FORECAST SYSTEM
--------------------------------------------------------------------------------

local function generateForecast()
    state.forecast = {}

    -- Get available events (not on cooldown)
    local availableEvents = {}
    for eventName, module in pairs(chaosModules) do
        if not isOnCooldown(eventName) then
            -- Apply weight
            local weight = Config.GetChaosEventWeight(eventName)
            for _ = 1, math.ceil(weight * 10) do
                table.insert(availableEvents, eventName)
            end
        end
    end

    -- Shuffle
    for i = #availableEvents, 2, -1 do
        local j = math.random(1, i)
        availableEvents[i], availableEvents[j] = availableEvents[j], availableEvents[i]
    end

    -- Pick unique events for forecast
    local picked = {}
    local count = math.min(Config.ChaosSettings.ForecastCount, #availableEvents)

    for _, eventName in ipairs(availableEvents) do
        if not picked[eventName] then
            picked[eventName] = true
            table.insert(state.forecast, eventName)
            if #state.forecast >= count then break end
        end
    end

    state.lastForecastTime = tick()

    -- Calculate probabilities for display
    local forecastData = {}
    local totalWeight = 0

    for _, eventName in ipairs(state.forecast) do
        local weight = Config.GetChaosEventWeight(eventName)
        totalWeight = totalWeight + weight
    end

    for _, eventName in ipairs(state.forecast) do
        local module = chaosModules[eventName]
        local weight = Config.GetChaosEventWeight(eventName)
        local chance = math.floor((weight / totalWeight) * 100)

        table.insert(forecastData, {
            name = eventName,
            displayName = module.DisplayName or eventName,
            icon = module.Icon,
            chance = chance,
            duration = module.Duration or 20,
        })
    end

    -- Notify clients
    sendToAll(RoundState.ChaosAction.ForecastUpdate, {
        forecast = forecastData,
        timeUntilEvent = Config.ChaosSettings.BaseThreshold / Config.ChaosSettings.MeterIncreaseRate,
    })

    ChaosService.ForecastChanged:Fire(forecastData)

    print("[ChaosService] Forecast:", table.concat(state.forecast, ", "))
    return forecastData
end

local function selectEventFromForecast()
    if #state.forecast == 0 then return nil end

    -- Filter available events
    local available = {}
    for _, eventName in ipairs(state.forecast) do
        if not isOnCooldown(eventName) and canStack(eventName) then
            local weight = Config.GetChaosEventWeight(eventName)
            for _ = 1, math.ceil(weight * 10) do
                table.insert(available, eventName)
            end
        end
    end

    if #available == 0 then return nil end

    return available[math.random(1, #available)]
end

--------------------------------------------------------------------------------
-- EVENT MANAGEMENT
--------------------------------------------------------------------------------

local function startEvent(eventName)
    local module = chaosModules[eventName]
    if not module then return false end

    -- Check max active
    if getActiveEventCount() >= Config.ChaosSettings.MaxActiveEvents then
        return false
    end

    -- Check cooldown and stacking
    if isOnCooldown(eventName) or not canStack(eventName) then
        return false
    end

    print("[ChaosService] Starting event:", eventName)

    local context = createEventContext(eventName)
    local duration = module.Duration or 20

    -- Start the event
    local success, err = pcall(function()
        if module.Start then
            module.Start(context)
        end
    end)

    if not success then
        warn("[ChaosService] Error starting event:", eventName, err)
        return false
    end

    -- Set up tick connection if needed
    local tickConnection = nil
    if module.Tick then
        tickConnection = RunService.Heartbeat:Connect(function(dt)
            pcall(function()
                module.Tick(dt, context)
            end)
        end)
    end

    -- Store active event
    state.activeEvents[eventName] = {
        module = module,
        startTime = tick(),
        duration = duration,
        tickConnection = tickConnection,
        context = context,
    }

    -- Set cooldown
    if module.Cooldown then
        state.cooldowns[eventName] = tick() + module.Cooldown
    end

    state.lastEventTime = tick()

    -- Notify clients
    sendToAll(RoundState.ChaosAction.EventStart, {
        eventName = eventName,
        displayName = module.DisplayName or eventName,
        duration = duration,
        icon = module.Icon,
    })

    ChaosService.EventStarted:Fire(eventName, duration)
    return true
end

local function stopEvent(eventName)
    local eventData = state.activeEvents[eventName]
    if not eventData then return end

    print("[ChaosService] Stopping event:", eventName)

    -- Disconnect tick
    if eventData.tickConnection then
        eventData.tickConnection:Disconnect()
    end

    -- Call stop function
    pcall(function()
        if eventData.module.Stop then
            eventData.module.Stop(eventData.context)
        end
    end)

    -- Remove from active
    state.activeEvents[eventName] = nil

    -- Notify clients
    sendToAll(RoundState.ChaosAction.EventEnd, {
        eventName = eventName,
    })

    ChaosService.EventEnded:Fire(eventName)
end

local function stopAllEvents()
    for eventName in pairs(state.activeEvents) do
        stopEvent(eventName)
    end
end

--------------------------------------------------------------------------------
-- MAIN LOOP
--------------------------------------------------------------------------------

local function onHeartbeat(dt)
    if not state.isRunning then return end

    -- Increase chaos meter
    state.chaosMeter = state.chaosMeter + (Config.ChaosSettings.MeterIncreaseRate * dt)

    -- Check for event trigger
    if state.chaosMeter >= state.chaosThreshold then
        local timeSinceLastEvent = tick() - state.lastEventTime

        if timeSinceLastEvent >= Config.ChaosSettings.MinTimeBetweenEvents then
            -- Select and start event
            local eventName = selectEventFromForecast()
            if eventName then
                startEvent(eventName)

                -- Reset meter with variance
                local variance = math.random(
                    -Config.ChaosSettings.ThresholdVariance,
                    Config.ChaosSettings.ThresholdVariance
                )
                state.chaosThreshold = Config.ChaosSettings.BaseThreshold + variance
                state.chaosMeter = 0

                -- Generate new forecast
                task.defer(function()
                    task.wait(2) -- Small delay before showing next forecast
                    if state.isRunning then
                        generateForecast()
                    end
                end)
            end
        end
    end

    -- Check for event completion
    for eventName, eventData in pairs(state.activeEvents) do
        local elapsed = tick() - eventData.startTime
        if elapsed >= eventData.duration then
            stopEvent(eventName)
        end
    end

    -- Broadcast meter update occasionally (every 0.5s)
    if math.floor(tick() * 2) ~= math.floor((tick() - dt) * 2) then
        sendToAll(RoundState.ChaosAction.MeterUpdate, {
            meter = state.chaosMeter,
            threshold = state.chaosThreshold,
            percentage = math.min(100, math.floor((state.chaosMeter / state.chaosThreshold) * 100)),
        })

        ChaosService.MeterChanged:Fire(state.chaosMeter, state.chaosThreshold)
    end
end

--------------------------------------------------------------------------------
-- PUBLIC API
--------------------------------------------------------------------------------

function ChaosService.Initialize()
    setupRemote()
    loadChaosModules()
    print("[ChaosService] Initialized!")
end

function ChaosService.StartChaos()
    if state.isRunning then return end

    state.isRunning = true
    state.chaosMeter = 0
    state.chaosThreshold = Config.ChaosSettings.BaseThreshold
    state.lastEventTime = tick()
    state.cooldowns = {}

    -- Generate initial forecast
    generateForecast()

    -- Start heartbeat
    if not state.heartbeatConnection then
        state.heartbeatConnection = RunService.Heartbeat:Connect(onHeartbeat)
    end

    print("[ChaosService] Chaos started!")
end

function ChaosService.StopChaos()
    if not state.isRunning then return end

    state.isRunning = false

    -- Stop all active events
    stopAllEvents()

    -- Disconnect heartbeat
    if state.heartbeatConnection then
        state.heartbeatConnection:Disconnect()
        state.heartbeatConnection = nil
    end

    -- Clear forecast
    state.forecast = {}

    sendToAll(RoundState.ChaosAction.ForecastUpdate, {
        forecast = {},
        timeUntilEvent = 0,
    })

    print("[ChaosService] Chaos stopped!")
end

function ChaosService.GetForecast()
    return state.forecast
end

function ChaosService.GetActiveEvents()
    local events = {}
    for eventName, data in pairs(state.activeEvents) do
        table.insert(events, {
            name = eventName,
            elapsed = tick() - data.startTime,
            duration = data.duration,
            remaining = data.duration - (tick() - data.startTime),
        })
    end
    return events
end

function ChaosService.GetChaosMeter()
    return state.chaosMeter, state.chaosThreshold
end

function ChaosService.IsRunning()
    return state.isRunning
end

-- Force a specific event (admin/debug)
function ChaosService.ForceEvent(eventName)
    if not chaosModules[eventName] then
        return false, "Event not found"
    end
    return startEvent(eventName)
end

-- Force stop a specific event
function ChaosService.ForceStopEvent(eventName)
    if state.activeEvents[eventName] then
        stopEvent(eventName)
        return true
    end
    return false
end

-- Add custom event at runtime
function ChaosService.RegisterEvent(eventName, module)
    chaosModules[eventName] = module
    table.insert(Config.ChaosEvents, eventName)
end

return ChaosService
