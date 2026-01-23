--[[
    EarthquakeEvent.lua
    Chaos Event: Shakes the camera and creates tremors
]]

local EarthquakeEvent = {
    Name = "Earthquake",
    Duration = 25,
    Cooldown = 40,
    CanStack = false,
    VFXFolder = "Earthquake",
}

local shakeIntensity = 0.5
local shakeDamageInterval = 3
local shakeDamage = 5

function EarthquakeEvent.Start(context)
    print("[EarthquakeEvent] Starting earthquake")

    context.Running = true

    -- Periodic damage from earthquake
    context.DamageLoop = task.spawn(function()
        while context.Running do
            task.wait(shakeDamageInterval)

            -- Damage all players slightly
            for _, player in ipairs(context.Players:GetPlayers()) do
                if player.Character then
                    local humanoid = player.Character:FindFirstChild("Humanoid")
                    if humanoid and humanoid.Health > 0 then
                        -- Random chance to take damage
                        if math.random() > 0.5 then
                            humanoid:TakeDamage(shakeDamage)
                        end
                    end
                end
            end
        end
    end)
end

function EarthquakeEvent.Tick(dt, context)
    -- Shake all players' cameras (handled client-side via ChaosEvent remote)
    -- Server just needs to keep event active
end

function EarthquakeEvent.Stop(context)
    print("[EarthquakeEvent] Stopping earthquake")

    context.Running = false

    if context.DamageLoop then
        task.cancel(context.DamageLoop)
        context.DamageLoop = nil
    end
end

return EarthquakeEvent
