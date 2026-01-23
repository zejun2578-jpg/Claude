--[[
    FogOfWar.lua
    Chaos Event: Reduces visibility with thick fog
]]

local Lighting = game:GetService("Lighting")

local FogOfWar = {
    Name = "Fog of War",
    Duration = 40,
    Cooldown = 50,
    CanStack = false,
    VFXFolder = "Fog of War",
}

local originalFogEnd = 0
local originalFogStart = 0
local originalFogColor = Color3.new(1, 1, 1)

function FogOfWar.Start(context)
    print("[FogOfWar] Starting fog")

    -- Save original fog settings
    originalFogEnd = Lighting.FogEnd
    originalFogStart = Lighting.FogStart
    originalFogColor = Lighting.FogColor

    -- Apply thick fog
    Lighting.FogEnd = 50
    Lighting.FogStart = 0
    Lighting.FogColor = Color3.fromRGB(100, 100, 100)

    -- Optional: Add atmosphere fog if exists
    local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
    if atmosphere then
        context.OriginalAtmosphereDensity = atmosphere.Density
        atmosphere.Density = 0.8
    end
end

function FogOfWar.Stop(context)
    print("[FogOfWar] Stopping fog")

    -- Restore original fog
    Lighting.FogEnd = originalFogEnd
    Lighting.FogStart = originalFogStart
    Lighting.FogColor = originalFogColor

    -- Restore atmosphere
    local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
    if atmosphere and context.OriginalAtmosphereDensity then
        atmosphere.Density = context.OriginalAtmosphereDensity
    end
end

return FogOfWar
