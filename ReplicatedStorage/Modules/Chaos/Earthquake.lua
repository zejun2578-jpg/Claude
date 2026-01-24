--[[
    Earthquake.lua
    Sample chaos event module

    This is a template for creating new chaos events.
    Server handles gameplay (damage, physics), client handles VFX.
]]

local RunService = game:GetService("RunService")

local Earthquake = {}

--------------------------------------------------------------------------------
-- CONFIGURATION
--------------------------------------------------------------------------------

Earthquake.Name = "Earthquake"
Earthquake.DisplayName = "Earthquake"
Earthquake.Description = "The ground shakes violently!"
Earthquake.Icon = "rbxassetid://6031068420"

Earthquake.Duration = 25           -- How long the event lasts (seconds)
Earthquake.Cooldown = 60           -- Cooldown before it can happen again
Earthquake.CanStack = false        -- Can multiple earthquakes run at once?

-- Event-specific settings
Earthquake.Settings = {
    ShakeInterval = 3,             -- Time between big shakes
    DamagePerShake = 5,            -- Damage dealt per shake
    TripChance = 0.3,              -- Chance to ragdoll/trip players
}

--------------------------------------------------------------------------------
-- STATE (per-event-instance)
--------------------------------------------------------------------------------

local activeState = {
    connection = nil,
    lastShake = 0,
}

--------------------------------------------------------------------------------
-- START EVENT
-- Called when the chaos event begins
-- context contains: Players, Workspace, VFXFolder, EventName, RoundRuntime, SendToAll
--------------------------------------------------------------------------------

function Earthquake.Start(context)
    print("[Earthquake] Starting earthquake!")

    activeState.lastShake = tick()

    -- Example: Spawn hazards from VFX folder
    if context.VFXFolder then
        local earthquakeVFX = context.VFXFolder:FindFirstChild("Earthquake")
        if earthquakeVFX then
            -- Clone and place effects
            local clone = earthquakeVFX:Clone()
            clone.Parent = context.RoundRuntime
        end
    end

    -- Periodic damage/effects
    activeState.connection = RunService.Heartbeat:Connect(function()
        local now = tick()

        if now - activeState.lastShake >= Earthquake.Settings.ShakeInterval then
            activeState.lastShake = now

            -- Damage all players
            for _, player in ipairs(context.Players:GetPlayers()) do
                if player.Character then
                    local humanoid = player.Character:FindFirstChildOfClass("Humanoid")
                    if humanoid and humanoid.Health > 0 then
                        humanoid:TakeDamage(Earthquake.Settings.DamagePerShake)

                        -- Random trip
                        if math.random() < Earthquake.Settings.TripChance then
                            local hrp = player.Character:FindFirstChild("HumanoidRootPart")
                            if hrp then
                                -- Apply force to simulate stumble
                                local force = Vector3.new(
                                    (math.random() - 0.5) * 50,
                                    20,
                                    (math.random() - 0.5) * 50
                                )
                                hrp.AssemblyLinearVelocity = hrp.AssemblyLinearVelocity + force
                            end
                        end
                    end
                end
            end

            -- Notify clients for screen shake
            context.SendToAll("EventTick", {
                eventName = "Earthquake",
                shake = true,
            })
        end
    end)
end

--------------------------------------------------------------------------------
-- TICK (optional)
-- Called every frame while the event is active
-- Use for continuous effects
--------------------------------------------------------------------------------

function Earthquake.Tick(dt, context)
    -- This runs every frame
    -- Use for real-time effects if needed
end

--------------------------------------------------------------------------------
-- STOP EVENT
-- Called when the chaos event ends
-- Clean up all effects and connections
--------------------------------------------------------------------------------

function Earthquake.Stop(context)
    print("[Earthquake] Stopping earthquake!")

    if activeState.connection then
        activeState.connection:Disconnect()
        activeState.connection = nil
    end

    -- Clean up any spawned objects
    if context.RoundRuntime then
        for _, child in ipairs(context.RoundRuntime:GetChildren()) do
            if child.Name == "Earthquake" or child:GetAttribute("ChaosEvent") == "Earthquake" then
                child:Destroy()
            end
        end
    end
end

return Earthquake
