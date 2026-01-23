--[[
    MeteorShower.lua
    Chaos Event: Spawns falling meteors that damage players
]]

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MeteorShower = {
    Name = "Meteor Shower",
    Duration = 30,
    Cooldown = 60,
    CanStack = false,
    VFXFolder = "Meteor Shower",
}

local meteorSpawnInterval = 1 -- Spawn meteor every second
local meteorDamage = 25
local meteorSpeed = 100
local activeMeteors = {}

function MeteorShower.Start(context)
    print("[MeteorShower] Starting meteor shower")

    activeMeteors = {}

    -- Get VFX folder
    local vfxFolder = context.VFXFolder
    if not vfxFolder then
        warn("[MeteorShower] VFX folder not found")
        return
    end

    local meteorFolder = vfxFolder:FindFirstChild("Meteor Shower")
    local meteorModel = meteorFolder and meteorFolder:FindFirstChild("Meteor")

    -- Start spawning meteors
    context.SpawnLoop = task.spawn(function()
        while context.SpawnLoop do
            -- Find random target position
            local players = context.Players:GetPlayers()
            if #players > 0 then
                local targetPlayer = players[math.random(1, #players)]
                if targetPlayer.Character and targetPlayer.Character:FindFirstChild("HumanoidRootPart") then
                    local targetPos = targetPlayer.Character.HumanoidRootPart.Position

                    -- Spawn meteor above target
                    local meteor
                    if meteorModel then
                        meteor = meteorModel:Clone()
                    else
                        -- Fallback: create simple meteor
                        meteor = Instance.new("Part")
                        meteor.Size = Vector3.new(4, 4, 4)
                        meteor.Color = Color3.fromRGB(255, 100, 0)
                        meteor.Material = Enum.Material.Neon
                        meteor.Shape = Enum.PartType.Ball
                    end

                    meteor.CanCollide = false
                    meteor.Anchored = false
                    meteor.Position = targetPos + Vector3.new(
                        math.random(-20, 20),
                        80,
                        math.random(-20, 20)
                    )

                    -- Add velocity
                    local bodyVelocity = Instance.new("BodyVelocity")
                    bodyVelocity.Velocity = Vector3.new(0, -meteorSpeed, 0)
                    bodyVelocity.MaxForce = Vector3.new(0, math.huge, 0)
                    bodyVelocity.Parent = meteor

                    -- Damage on touch
                    meteor.Touched:Connect(function(hit)
                        local humanoid = hit.Parent:FindFirstChild("Humanoid")
                        if humanoid then
                            humanoid:TakeDamage(meteorDamage)
                        end

                        -- Create explosion effect
                        local explosion = Instance.new("Explosion")
                        explosion.Position = meteor.Position
                        explosion.BlastRadius = 10
                        explosion.BlastPressure = 0 -- No knockback
                        explosion.Parent = context.Workspace

                        meteor:Destroy()
                    end)

                    meteor.Parent = context.Workspace
                    table.insert(activeMeteors, meteor)

                    -- Auto cleanup after 10 seconds
                    Debris:AddItem(meteor, 10)
                end
            end

            task.wait(meteorSpawnInterval)
        end
    end)
end

function MeteorShower.Stop(context)
    print("[MeteorShower] Stopping meteor shower")

    -- Stop spawn loop
    if context.SpawnLoop then
        task.cancel(context.SpawnLoop)
        context.SpawnLoop = nil
    end

    -- Cleanup active meteors
    for _, meteor in ipairs(activeMeteors) do
        if meteor and meteor.Parent then
            meteor:Destroy()
        end
    end

    activeMeteors = {}
end

return MeteorShower
