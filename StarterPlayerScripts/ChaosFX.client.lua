--[[
    ChaosFX.client.lua (CLIENT)
    Handles client-side visual effects for chaos events
    Camera shake, screen flash, distortion, etc.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

-- Wait for remotes
local remotesFolder = ReplicatedStorage:WaitForChild("Remotes")
local chaosEvent = remotesFolder:WaitForChild("ChaosEvent")

-- Active effects
local activeEffects = {}
local activeConnections = {}

-- VFX folder
local vfxFolder = ReplicatedStorage:WaitForChild("All vfxs + models")

-- Screen GUI for effects
local screenGui = Instance.new("ScreenGui")
screenGui.Name = "ChaosEffects"
screenGui.ResetOnSpawn = false
screenGui.DisplayOrder = 100
screenGui.Parent = player:WaitForChild("PlayerGui")

-- Effect: Camera Shake
local function cameraShake(intensity, duration)
    local shakeConnection
    local startTime = tick()

    shakeConnection = RunService.RenderStepped:Connect(function()
        local elapsed = tick() - startTime
        if elapsed >= duration then
            shakeConnection:Disconnect()
            camera.CFrame = camera.CFrame - camera.CFrame.Position + camera.CFrame.Position
            return
        end

        -- Apply shake
        local shakeFactor = 1 - (elapsed / duration)
        local shake = Vector3.new(
            math.random(-100, 100) / 100 * intensity * shakeFactor,
            math.random(-100, 100) / 100 * intensity * shakeFactor,
            math.random(-100, 100) / 100 * intensity * shakeFactor
        )

        camera.CFrame = camera.CFrame * CFrame.new(shake)
    end)

    return shakeConnection
end

-- Effect: Screen Flash
local function screenFlash(color, duration)
    local flashFrame = Instance.new("Frame")
    flashFrame.Name = "Flash"
    flashFrame.Size = UDim2.new(1, 0, 1, 0)
    flashFrame.BackgroundColor3 = color
    flashFrame.BackgroundTransparency = 0
    flashFrame.BorderSizePixel = 0
    flashFrame.ZIndex = 1000
    flashFrame.Parent = screenGui

    -- Fade out
    local tween = TweenService:Create(
        flashFrame,
        TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
        {BackgroundTransparency = 1}
    )

    tween:Play()
    tween.Completed:Connect(function()
        flashFrame:Destroy()
    end)

    return flashFrame
end

-- Effect: Screen Distortion (color correction)
local function screenDistortion(saturation, brightness, duration)
    local colorCorrection = Instance.new("ColorCorrectionEffect")
    colorCorrection.Name = "ChaosDistortion"
    colorCorrection.Saturation = saturation
    colorCorrection.Brightness = brightness
    colorCorrection.Parent = game.Lighting

    -- Fade out
    task.delay(duration, function()
        local tween = TweenService:Create(
            colorCorrection,
            TweenInfo.new(1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
            {Saturation = 0, Brightness = 0}
        )
        tween:Play()
        tween.Completed:Connect(function()
            colorCorrection:Destroy()
        end)
    end)

    return colorCorrection
end

-- Effect: Screen Shake (continuous for earthquakes)
local function continuousShake(intensity, eventName)
    local shakeConnection = RunService.RenderStepped:Connect(function()
        local shake = Vector3.new(
            math.random(-100, 100) / 100 * intensity,
            math.random(-100, 100) / 100 * intensity,
            math.random(-100, 100) / 100 * intensity
        )

        camera.CFrame = camera.CFrame * CFrame.new(shake)
    end)

    activeConnections[eventName] = shakeConnection
    return shakeConnection
end

-- Effect: Burn screen (red overlay)
local function burnScreen(intensity, eventName)
    local vfxBurnFolder = vfxFolder:FindFirstChild("BurnScreen")
    local burnFrame = Instance.new("Frame")
    burnFrame.Name = "BurnEffect"
    burnFrame.Size = UDim2.new(1, 0, 1, 0)
    burnFrame.BackgroundColor3 = Color3.fromRGB(255, 100, 0)
    burnFrame.BackgroundTransparency = 1 - intensity
    burnFrame.BorderSizePixel = 0
    burnFrame.ZIndex = 999
    burnFrame.Parent = screenGui

    activeEffects[eventName] = {burnFrame}
    return burnFrame
end

-- Chaos Event Handlers
local chaosHandlers = {
    ["Earthquake"] = function(action, eventName, duration)
        if action == "start" then
            -- Screen shake + flash
            screenFlash(Color3.fromRGB(139, 69, 19), 0.5)
            continuousShake(0.3, eventName)
        elseif action == "stop" then
            -- Stop shake
            if activeConnections[eventName] then
                activeConnections[eventName]:Disconnect()
                activeConnections[eventName] = nil
            end
        end
    end,

    ["Meteor Shower"] = function(action, eventName, duration)
        if action == "start" then
            screenFlash(Color3.fromRGB(255, 100, 0), 0.3)
            screenDistortion(-0.5, -0.1, duration)
        end
    end,

    ["Lightning Strikes"] = function(action, eventName, duration)
        if action == "start" then
            -- Periodic flashes
            local flashLoop = task.spawn(function()
                while activeEffects[eventName] do
                    task.wait(math.random(1, 3))
                    screenFlash(Color3.fromRGB(255, 255, 200), 0.1)
                end
            end)
            activeEffects[eventName] = {flashLoop}
        elseif action == "stop" then
            if activeEffects[eventName] then
                for _, effect in ipairs(activeEffects[eventName]) do
                    if typeof(effect) == "thread" then
                        task.cancel(effect)
                    end
                end
                activeEffects[eventName] = nil
            end
        end
    end,

    ["Fog of War"] = function(action, eventName, duration)
        if action == "start" then
            screenDistortion(-0.7, -0.2, duration)
        end
    end,

    ["Heavy Gravity"] = function(action, eventName, duration)
        if action == "start" then
            screenDistortion(0, -0.15, duration)
        end
    end,

    ["Low Gravity"] = function(action, eventName, duration)
        if action == "start" then
            screenDistortion(0.3, 0.1, duration)
        end
    end,

    ["Volcanic Eruption"] = function(action, eventName, duration)
        if action == "start" then
            screenFlash(Color3.fromRGB(255, 50, 0), 0.5)
            burnScreen(0.2, eventName)
            cameraShake(0.2, 2)
        elseif action == "stop" then
            if activeEffects[eventName] then
                for _, effect in ipairs(activeEffects[eventName]) do
                    if typeof(effect) == "Instance" then
                        effect:Destroy()
                    end
                end
                activeEffects[eventName] = nil
            end
        end
    end,

    ["Zombie Horde"] = function(action, eventName, duration)
        if action == "start" then
            screenFlash(Color3.fromRGB(100, 0, 0), 0.3)
            screenDistortion(-0.3, -0.1, duration)
        end
    end,
}

-- Default handler for events without specific FX
local function defaultHandler(action, eventName, duration)
    if action == "start" then
        screenFlash(Color3.fromRGB(255, 255, 255), 0.2)
    end
end

-- Handle chaos events from server
chaosEvent.OnClientEvent:Connect(function(data)
    if not data then return end

    local action = data.action
    local eventName = data.eventName
    local duration = data.duration
    local forecast = data.forecast

    if action == "start" or action == "stop" then
        -- Get handler for this event
        local handler = chaosHandlers[eventName] or defaultHandler

        -- Execute handler
        pcall(function()
            handler(action, eventName, duration)
        end)

        print("[ChaosFX]", action, "chaos effect:", eventName)

    elseif action == "forecast" then
        -- Handle forecast (display upcoming events)
        print("[ChaosFX] Chaos forecast:", table.concat(forecast, ", "))
        -- You can create a UI element to show forecast here
    end
end)

-- Cleanup on player reset
player.CharacterAdded:Connect(function()
    -- Clear active effects
    for eventName, effects in pairs(activeEffects) do
        if type(effects) == "table" then
            for _, effect in ipairs(effects) do
                if typeof(effect) == "Instance" then
                    effect:Destroy()
                elseif typeof(effect) == "thread" then
                    task.cancel(effect)
                end
            end
        end
    end
    activeEffects = {}

    -- Disconnect connections
    for eventName, connection in pairs(activeConnections) do
        connection:Disconnect()
    end
    activeConnections = {}
end)

print("[ChaosFX] Chaos FX client loaded")
