--[[
    ChaosFX.client.lua
    Client-side chaos event visual effects handler

    Features:
    - Chaos forecast HUD showing upcoming events
    - Screen effects (shake, flash, distortion)
    - Atmosphere changes (fog, color correction)
    - Event-specific VFX from "All vfxs + models" folder
    - ChaosMeter UI showing buildup to next event
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local camera = workspace.CurrentCamera

--------------------------------------------------------------------------------
-- WAIT FOR REMOTES
--------------------------------------------------------------------------------

print("[ChaosFX] Initializing...")

local Remotes = ReplicatedStorage:WaitForChild("Remotes", 30)
if not Remotes then
    warn("[ChaosFX] Remotes folder not found!")
    return
end

local ChaosEvent = Remotes:WaitForChild("ChaosEvent", 30)

local Modules = ReplicatedStorage:WaitForChild("Modules", 10)
local RoundState = require(Modules:WaitForChild("RoundState", 10))

--------------------------------------------------------------------------------
-- VFX FOLDER
--------------------------------------------------------------------------------

local VFXFolder = ReplicatedStorage:FindFirstChild("All vfxs + models")
if not VFXFolder then
    warn("[ChaosFX] VFX folder 'All vfxs + models' not found!")
end

--------------------------------------------------------------------------------
-- THEME
--------------------------------------------------------------------------------

local Theme = {
    Background = Color3.fromRGB(20, 20, 25),
    Card = Color3.fromRGB(30, 30, 40),
    Warning = Color3.fromRGB(255, 180, 50),
    Danger = Color3.fromRGB(255, 80, 80),
    Accent = Color3.fromRGB(100, 200, 150),
    Text = Color3.fromRGB(255, 255, 255),
    TextDim = Color3.fromRGB(150, 150, 160),
}

--------------------------------------------------------------------------------
-- STATE
--------------------------------------------------------------------------------

local state = {
    forecast = {},
    activeEvents = {},
    chaosMeter = 0,
    chaosThreshold = 100,
}

local chaosUI = nil
local activeEffects = {}  -- [eventName] = { cleanup functions }

--------------------------------------------------------------------------------
-- SCREEN EFFECTS
--------------------------------------------------------------------------------

local screenShakeConnection = nil
local screenShakeIntensity = 0

local function startScreenShake(intensity, duration)
    screenShakeIntensity = intensity or 1

    if not screenShakeConnection then
        local originalCFrame = camera.CFrame

        screenShakeConnection = RunService.RenderStepped:Connect(function()
            if screenShakeIntensity <= 0 then
                screenShakeConnection:Disconnect()
                screenShakeConnection = nil
                return
            end

            local offsetX = (math.random() - 0.5) * screenShakeIntensity * 0.1
            local offsetY = (math.random() - 0.5) * screenShakeIntensity * 0.1
            camera.CFrame = camera.CFrame * CFrame.new(offsetX, offsetY, 0)
        end)
    end

    if duration then
        task.delay(duration, function()
            screenShakeIntensity = 0
        end)
    end
end

local function stopScreenShake()
    screenShakeIntensity = 0
end

local function screenFlash(color, duration)
    local flash = Instance.new("Frame")
    flash.Size = UDim2.new(1, 0, 1, 0)
    flash.BackgroundColor3 = color or Color3.fromRGB(255, 255, 255)
    flash.BackgroundTransparency = 0.3
    flash.BorderSizePixel = 0
    flash.ZIndex = 1000
    flash.Parent = playerGui:FindFirstChild("ChaosFXScreenGui") or playerGui

    local tween = TweenService:Create(flash, TweenInfo.new(duration or 0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
        BackgroundTransparency = 1
    })
    tween:Play()
    tween.Completed:Connect(function()
        flash:Destroy()
    end)
end

--------------------------------------------------------------------------------
-- ATMOSPHERE EFFECTS
--------------------------------------------------------------------------------

local originalAtmosphere = nil
local currentAtmosphere = nil

local function saveAtmosphere()
    local atmo = Lighting:FindFirstChildOfClass("Atmosphere")
    if atmo then
        originalAtmosphere = {
            Density = atmo.Density,
            Color = atmo.Color,
            Decay = atmo.Decay,
            Glare = atmo.Glare,
            Haze = atmo.Haze,
        }
    end
end

local function setAtmosphere(props, duration)
    local atmo = Lighting:FindFirstChildOfClass("Atmosphere")
    if not atmo then
        atmo = Instance.new("Atmosphere")
        atmo.Parent = Lighting
    end

    currentAtmosphere = atmo

    local tweenInfo = TweenInfo.new(duration or 2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
    local tween = TweenService:Create(atmo, tweenInfo, props)
    tween:Play()

    return function()
        if originalAtmosphere and atmo.Parent then
            local resetTween = TweenService:Create(atmo, tweenInfo, originalAtmosphere)
            resetTween:Play()
        end
    end
end

--------------------------------------------------------------------------------
-- COLOR CORRECTION
--------------------------------------------------------------------------------

local currentColorCorrection = nil

local function setColorCorrection(props, duration)
    local cc = Lighting:FindFirstChild("ChaosColorCorrection")
    if not cc then
        cc = Instance.new("ColorCorrectionEffect")
        cc.Name = "ChaosColorCorrection"
        cc.Parent = Lighting
    end

    currentColorCorrection = cc

    local tweenInfo = TweenInfo.new(duration or 1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
    local tween = TweenService:Create(cc, tweenInfo, props)
    tween:Play()

    return function()
        if cc.Parent then
            local resetTween = TweenService:Create(cc, TweenInfo.new(1), {
                Saturation = 0,
                Contrast = 0,
                Brightness = 0,
                TintColor = Color3.fromRGB(255, 255, 255)
            })
            resetTween:Play()
            resetTween.Completed:Wait()
            cc:Destroy()
        end
    end
end

--------------------------------------------------------------------------------
-- EVENT-SPECIFIC EFFECTS
--------------------------------------------------------------------------------

local eventEffects = {
    ["AcidRain"] = function()
        local cleanup = setColorCorrection({
            TintColor = Color3.fromRGB(150, 255, 150),
            Saturation = 0.2,
        }, 2)

        local atmCleanup = setAtmosphere({
            Density = 0.4,
            Color = Color3.fromRGB(100, 150, 100),
        }, 2)

        return { cleanup, atmCleanup }
    end,

    ["Earthquake"] = function()
        startScreenShake(3, nil) -- Continuous until stopped

        return {
            function()
                stopScreenShake()
            end
        }
    end,

    ["FogOfWar"] = function()
        local atmCleanup = setAtmosphere({
            Density = 0.8,
            Color = Color3.fromRGB(100, 100, 100),
            Haze = 2,
        }, 3)

        return { atmCleanup }
    end,

    ["HeavyGravity"] = function()
        local ccCleanup = setColorCorrection({
            Brightness = -0.1,
            Contrast = 0.1,
        }, 1)

        screenFlash(Color3.fromRGB(100, 50, 50), 0.5)

        return { ccCleanup }
    end,

    ["LowGravity"] = function()
        local ccCleanup = setColorCorrection({
            Brightness = 0.1,
            TintColor = Color3.fromRGB(200, 200, 255),
        }, 1)

        screenFlash(Color3.fromRGB(150, 150, 255), 0.3)

        return { ccCleanup }
    end,

    ["LightningStrikes"] = function()
        local cleanups = {}

        -- Periodic flashes
        local running = true
        task.spawn(function()
            while running do
                task.wait(math.random(3, 8))
                if not running then break end

                screenFlash(Color3.fromRGB(255, 255, 255), 0.15)
                startScreenShake(2, 0.3)
            end
        end)

        table.insert(cleanups, function()
            running = false
        end)

        return cleanups
    end,

    ["MeteorShower"] = function()
        local ccCleanup = setColorCorrection({
            TintColor = Color3.fromRGB(255, 200, 150),
            Contrast = 0.2,
        }, 2)

        local atmCleanup = setAtmosphere({
            Color = Color3.fromRGB(255, 150, 100),
            Density = 0.3,
        }, 2)

        return { ccCleanup, atmCleanup }
    end,

    ["SlipperyGround"] = function()
        local ccCleanup = setColorCorrection({
            TintColor = Color3.fromRGB(200, 220, 255),
            Saturation = -0.2,
        }, 1)

        return { ccCleanup }
    end,

    ["VolcanicEruption"] = function()
        local ccCleanup = setColorCorrection({
            TintColor = Color3.fromRGB(255, 150, 100),
            Contrast = 0.3,
            Brightness = 0.1,
        }, 3)

        local atmCleanup = setAtmosphere({
            Color = Color3.fromRGB(200, 100, 50),
            Density = 0.5,
        }, 3)

        startScreenShake(1.5, nil)

        return {
            ccCleanup,
            atmCleanup,
            function() stopScreenShake() end
        }
    end,

    ["WeaponFatigue"] = function()
        local ccCleanup = setColorCorrection({
            Saturation = -0.3,
            Contrast = -0.1,
        }, 2)

        return { ccCleanup }
    end,

    ["WindGusts"] = function()
        local running = true
        task.spawn(function()
            while running do
                task.wait(math.random(2, 5))
                if not running then break end
                startScreenShake(0.5, 1)
            end
        end)

        return {
            function() running = false; stopScreenShake() end
        }
    end,

    ["ZombieHorde"] = function()
        local ccCleanup = setColorCorrection({
            TintColor = Color3.fromRGB(150, 200, 150),
            Saturation = -0.1,
        }, 2)

        local atmCleanup = setAtmosphere({
            Density = 0.3,
            Color = Color3.fromRGB(100, 150, 100),
        }, 2)

        return { ccCleanup, atmCleanup }
    end,

    ["Golem"] = function()
        startScreenShake(1, 2)

        local ccCleanup = setColorCorrection({
            TintColor = Color3.fromRGB(200, 180, 150),
        }, 1)

        return { ccCleanup }
    end,

    ["Storm"] = function()
        local ccCleanup = setColorCorrection({
            Brightness = -0.15,
            TintColor = Color3.fromRGB(150, 150, 200),
        }, 2)

        local atmCleanup = setAtmosphere({
            Density = 0.6,
            Color = Color3.fromRGB(80, 80, 100),
        }, 2)

        -- Periodic lightning
        local running = true
        task.spawn(function()
            while running do
                task.wait(math.random(4, 10))
                if not running then break end
                screenFlash(Color3.fromRGB(255, 255, 255), 0.1)
            end
        end)

        return {
            ccCleanup,
            atmCleanup,
            function() running = false end
        }
    end,
}

local function startEventEffect(eventName)
    if activeEffects[eventName] then return end

    local effectFn = eventEffects[eventName]
    if effectFn then
        activeEffects[eventName] = effectFn()
        print("[ChaosFX] Started effect:", eventName)
    else
        -- Default effect
        screenFlash(Theme.Warning, 0.3)
        activeEffects[eventName] = {}
        print("[ChaosFX] No specific effect for:", eventName)
    end
end

local function stopEventEffect(eventName)
    local cleanups = activeEffects[eventName]
    if cleanups then
        for _, cleanup in ipairs(cleanups) do
            if typeof(cleanup) == "function" then
                pcall(cleanup)
            end
        end
        activeEffects[eventName] = nil
        print("[ChaosFX] Stopped effect:", eventName)
    end
end

local function stopAllEffects()
    for eventName in pairs(activeEffects) do
        stopEventEffect(eventName)
    end
end

--------------------------------------------------------------------------------
-- CHAOS UI (Forecast + Meter)
--------------------------------------------------------------------------------

local function createChaosUI()
    local screenGui = Instance.new("ScreenGui")
    screenGui.Name = "ChaosFXScreenGui"
    screenGui.ResetOnSpawn = false
    screenGui.IgnoreGuiInset = true
    screenGui.DisplayOrder = 50
    screenGui.Enabled = false

    -- Main container (bottom right)
    local container = Instance.new("Frame")
    container.Name = "ChaosContainer"
    container.Size = UDim2.new(0, 250, 0, 180)
    container.Position = UDim2.new(1, -20, 1, -200)
    container.AnchorPoint = Vector2.new(1, 1)
    container.BackgroundColor3 = Theme.Background
    container.BackgroundTransparency = 0.2
    container.BorderSizePixel = 0
    container.Parent = screenGui

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 12)
    corner.Parent = container

    -- Title
    local title = Instance.new("TextLabel")
    title.Name = "Title"
    title.Size = UDim2.new(1, 0, 0, 30)
    title.BackgroundTransparency = 1
    title.Text = "CHAOS FORECAST"
    title.TextColor3 = Theme.Warning
    title.TextSize = 14
    title.Font = Enum.Font.GothamBold
    title.Parent = container

    -- Forecast list
    local forecastList = Instance.new("Frame")
    forecastList.Name = "ForecastList"
    forecastList.Size = UDim2.new(1, -20, 0, 90)
    forecastList.Position = UDim2.new(0, 10, 0, 30)
    forecastList.BackgroundTransparency = 1
    forecastList.Parent = container

    local listLayout = Instance.new("UIListLayout")
    listLayout.Padding = UDim.new(0, 5)
    listLayout.SortOrder = Enum.SortOrder.LayoutOrder
    listLayout.Parent = forecastList

    -- Chaos meter
    local meterFrame = Instance.new("Frame")
    meterFrame.Name = "MeterFrame"
    meterFrame.Size = UDim2.new(1, -20, 0, 25)
    meterFrame.Position = UDim2.new(0, 10, 1, -40)
    meterFrame.BackgroundColor3 = Theme.Card
    meterFrame.Parent = container

    local meterCorner = Instance.new("UICorner")
    meterCorner.CornerRadius = UDim.new(0, 6)
    meterCorner.Parent = meterFrame

    local meterFill = Instance.new("Frame")
    meterFill.Name = "Fill"
    meterFill.Size = UDim2.new(0, 0, 1, 0)
    meterFill.BackgroundColor3 = Theme.Warning
    meterFill.BorderSizePixel = 0
    meterFill.Parent = meterFrame

    local fillCorner = Instance.new("UICorner")
    fillCorner.CornerRadius = UDim.new(0, 6)
    fillCorner.Parent = meterFill

    local meterLabel = Instance.new("TextLabel")
    meterLabel.Name = "Label"
    meterLabel.Size = UDim2.new(1, 0, 1, 0)
    meterLabel.BackgroundTransparency = 1
    meterLabel.Text = "CHAOS: 0%"
    meterLabel.TextColor3 = Theme.Text
    meterLabel.TextSize = 12
    meterLabel.Font = Enum.Font.GothamBold
    meterLabel.ZIndex = 2
    meterLabel.Parent = meterFrame

    -- Active event indicator
    local activeFrame = Instance.new("Frame")
    activeFrame.Name = "ActiveEvent"
    activeFrame.Size = UDim2.new(1, -20, 0, 25)
    activeFrame.Position = UDim2.new(0, 10, 1, -70)
    activeFrame.BackgroundColor3 = Theme.Danger
    activeFrame.BackgroundTransparency = 0.3
    activeFrame.Visible = false
    activeFrame.Parent = container

    local activeCorner = Instance.new("UICorner")
    activeCorner.CornerRadius = UDim.new(0, 6)
    activeCorner.Parent = activeFrame

    local activeLabel = Instance.new("TextLabel")
    activeLabel.Name = "Label"
    activeLabel.Size = UDim2.new(1, 0, 1, 0)
    activeLabel.BackgroundTransparency = 1
    activeLabel.Text = "EVENT ACTIVE"
    activeLabel.TextColor3 = Theme.Text
    activeLabel.TextSize = 12
    activeLabel.Font = Enum.Font.GothamBold
    activeLabel.Parent = activeFrame

    screenGui.Parent = playerGui
    return screenGui
end

local function updateForecastUI()
    if not chaosUI then return end

    local forecastList = chaosUI.ChaosContainer:FindFirstChild("ForecastList")
    if not forecastList then return end

    -- Clear existing
    for _, child in ipairs(forecastList:GetChildren()) do
        if child:IsA("Frame") then child:Destroy() end
    end

    -- Create forecast items
    for i, event in ipairs(state.forecast) do
        local item = Instance.new("Frame")
        item.Size = UDim2.new(1, 0, 0, 25)
        item.BackgroundColor3 = Theme.Card
        item.BackgroundTransparency = 0.5
        item.LayoutOrder = i
        item.Parent = forecastList

        local itemCorner = Instance.new("UICorner")
        itemCorner.CornerRadius = UDim.new(0, 4)
        itemCorner.Parent = item

        local nameLabel = Instance.new("TextLabel")
        nameLabel.Size = UDim2.new(0.7, 0, 1, 0)
        nameLabel.Position = UDim2.new(0, 10, 0, 0)
        nameLabel.BackgroundTransparency = 1
        nameLabel.Text = event.displayName or event.name
        nameLabel.TextColor3 = Theme.Text
        nameLabel.TextXAlignment = Enum.TextXAlignment.Left
        nameLabel.TextSize = 12
        nameLabel.Font = Enum.Font.Gotham
        nameLabel.Parent = item

        local chanceLabel = Instance.new("TextLabel")
        chanceLabel.Size = UDim2.new(0.3, -10, 1, 0)
        chanceLabel.Position = UDim2.new(0.7, 0, 0, 0)
        chanceLabel.BackgroundTransparency = 1
        chanceLabel.Text = (event.chance or 33) .. "%"
        chanceLabel.TextColor3 = Theme.Warning
        chanceLabel.TextXAlignment = Enum.TextXAlignment.Right
        chanceLabel.TextSize = 12
        chanceLabel.Font = Enum.Font.GothamBold
        chanceLabel.Parent = item
    end
end

local function updateMeterUI(percentage)
    if not chaosUI then return end

    local meterFrame = chaosUI.ChaosContainer:FindFirstChild("MeterFrame")
    if not meterFrame then return end

    local fill = meterFrame:FindFirstChild("Fill")
    local label = meterFrame:FindFirstChild("Label")

    if fill then
        TweenService:Create(fill, TweenInfo.new(0.3), {
            Size = UDim2.new(percentage / 100, 0, 1, 0)
        }):Play()

        -- Change color based on percentage
        local color = Theme.Accent
        if percentage >= 80 then
            color = Theme.Danger
        elseif percentage >= 50 then
            color = Theme.Warning
        end

        TweenService:Create(fill, TweenInfo.new(0.3), {
            BackgroundColor3 = color
        }):Play()
    end

    if label then
        label.Text = "CHAOS: " .. math.floor(percentage) .. "%"
    end
end

local function showActiveEvent(eventName)
    if not chaosUI then return end

    local activeFrame = chaosUI.ChaosContainer:FindFirstChild("ActiveEvent")
    if activeFrame then
        activeFrame.Visible = true
        local label = activeFrame:FindFirstChild("Label")
        if label then
            label.Text = eventName:upper() .. " ACTIVE!"
        end
    end
end

local function hideActiveEvent()
    if not chaosUI then return end

    local activeFrame = chaosUI.ChaosContainer:FindFirstChild("ActiveEvent")
    if activeFrame then
        activeFrame.Visible = false
    end
end

local function showChaosUI()
    if not chaosUI then
        chaosUI = createChaosUI()
    end
    chaosUI.Enabled = true
end

local function hideChaosUI()
    if chaosUI then
        chaosUI.Enabled = false
    end
    stopAllEffects()
end

--------------------------------------------------------------------------------
-- EVENT HANDLERS
--------------------------------------------------------------------------------

ChaosEvent.OnClientEvent:Connect(function(packet)
    if not packet or not packet.action then return end

    local action = packet.action
    local data = packet.data

    if action == RoundState.ChaosAction.ForecastUpdate then
        state.forecast = data.forecast or {}
        updateForecastUI()

        if #state.forecast > 0 then
            showChaosUI()
        end

    elseif action == RoundState.ChaosAction.EventStart then
        local eventName = data.eventName
        print("[ChaosFX] Event starting:", eventName)

        showActiveEvent(data.displayName or eventName)
        startEventEffect(eventName)

        -- Warning flash
        screenFlash(Theme.Warning, 0.3)

    elseif action == RoundState.ChaosAction.EventEnd then
        local eventName = data.eventName
        print("[ChaosFX] Event ending:", eventName)

        stopEventEffect(eventName)
        hideActiveEvent()

    elseif action == RoundState.ChaosAction.MeterUpdate then
        state.chaosMeter = data.meter or 0
        state.chaosThreshold = data.threshold or 100
        updateMeterUI(data.percentage or 0)
    end
end)

-- Listen for round phase changes
local RoundEvent = Remotes:WaitForChild("RoundEvent", 10)
if RoundEvent then
    RoundEvent.OnClientEvent:Connect(function(packet)
        if not packet or not packet.action then return end

        if packet.action == RoundState.RoundAction.PhaseChange then
            local phase = packet.data and packet.data.phase

            if phase == "InRound" then
                showChaosUI()
            elseif phase ~= "InRound" then
                hideChaosUI()
            end
        end
    end)
end

--------------------------------------------------------------------------------
-- INITIALIZATION
--------------------------------------------------------------------------------

saveAtmosphere()
print("[ChaosFX] Initialized!")
