--[[
    VolcanicEruption.lua
    Chaos Event: Spawns lava pools and fire particles
]]

local Debris = game:GetService("Debris")

local VolcanicEruption = {
    Name = "Volcanic Eruption",
    Duration = 40,
    Cooldown = 60,
    CanStack = false,
    VFXFolder = "Volcanic Eruption",
}

local lavaSpawnInterval = 3
local lavaDamage = 10
local lavaDuration = 15
local activeLavaPools = {}

function VolcanicEruption.Start(context)
    print("[VolcanicEruption] Starting volcanic eruption")

    activeLavaPools = {}

    -- Get VFX folder
    local vfxFolder = context.VFXFolder
    local volcanicFolder = vfxFolder and vfxFolder:FindFirstChild("Volcanic Eruption")
    local lavaModel = volcanicFolder and volcanicFolder:FindFirstChild("LavaPool")

    -- Spawn lava pools
    context.SpawnLoop = task.spawn(function()
        while context.SpawnLoop do
            -- Random position on map
            local randomX = math.random(-100, 100)
            local randomZ = math.random(-100, 100)
            local position = Vector3.new(randomX, 5, randomZ)

            -- Create lava pool
            local lavaPool
            if lavaModel then
                lavaPool = lavaModel:Clone()
                lavaPool.Position = position
            else
                -- Fallback: create simple lava pool
                lavaPool = Instance.new("Part")
                lavaPool.Size = Vector3.new(10, 1, 10)
                lavaPool.Color = Color3.fromRGB(255, 50, 0)
                lavaPool.Material = Enum.Material.Neon
                lavaPool.Anchored = true
                lavaPool.CanCollide = false
                lavaPool.Position = position
                lavaPool.Transparency = 0.3
            end

            -- Damage players who touch lava
            local damageConnection = lavaPool.Touched:Connect(function(hit)
                local humanoid = hit.Parent:FindFirstChild("Humanoid")
                if humanoid then
                    humanoid:TakeDamage(lavaDamage)
                end
            end)

            lavaPool.Parent = context.Workspace
            table.insert(activeLavaPools, {part = lavaPool, connection = damageConnection})

            -- Auto cleanup
            task.delay(lavaDuration, function()
                damageConnection:Disconnect()
                lavaPool:Destroy()
            end)

            task.wait(lavaSpawnInterval)
        end
    end)
end

function VolcanicEruption.Stop(context)
    print("[VolcanicEruption] Stopping volcanic eruption")

    if context.SpawnLoop then
        task.cancel(context.SpawnLoop)
        context.SpawnLoop = nil
    end

    -- Cleanup active lava pools
    for _, poolData in ipairs(activeLavaPools) do
        if poolData.connection then
            poolData.connection:Disconnect()
        end
        if poolData.part and poolData.part.Parent then
            poolData.part:Destroy()
        end
    end

    activeLavaPools = {}
end

return VolcanicEruption
