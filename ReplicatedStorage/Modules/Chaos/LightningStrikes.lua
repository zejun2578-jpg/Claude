--[[
    LightningStrikes.lua
    Chaos Event: Random lightning strikes that damage players
]]

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LightningStrikes = {
    Name = "Lightning Strikes",
    Duration = 35,
    Cooldown = 50,
    CanStack = false,
    VFXFolder = "Lightning Strikes",
}

local strikeInterval = 2 -- Strike every 2 seconds
local strikeDamage = 30
local strikeRadius = 10

function LightningStrikes.Start(context)
    print("[LightningStrikes] Starting lightning strikes")

    -- Get VFX folder
    local vfxFolder = context.VFXFolder
    local lightningFolder = vfxFolder and vfxFolder:FindFirstChild("Lightning Strikes")
    local lightningBolt = lightningFolder and lightningFolder:FindFirstChild("LightningBolt")

    -- Start striking
    context.StrikeLoop = task.spawn(function()
        while context.StrikeLoop do
            -- Find random target
            local players = context.Players:GetPlayers()
            if #players > 0 then
                local targetPlayer = players[math.random(1, #players)]
                if targetPlayer.Character and targetPlayer.Character:FindFirstChild("HumanoidRootPart") then
                    local targetPos = targetPlayer.Character.HumanoidRootPart.Position

                    -- Create lightning effect
                    local lightning
                    if lightningBolt then
                        lightning = lightningBolt:Clone()
                        lightning.Position = targetPos
                    else
                        -- Fallback: create simple lightning part
                        lightning = Instance.new("Part")
                        lightning.Size = Vector3.new(2, 100, 2)
                        lightning.Color = Color3.fromRGB(255, 255, 100)
                        lightning.Material = Enum.Material.Neon
                        lightning.Anchored = true
                        lightning.CanCollide = false
                        lightning.Position = targetPos + Vector3.new(0, 50, 0)
                    end

                    lightning.Parent = context.Workspace

                    -- Damage nearby players
                    for _, player in ipairs(players) do
                        if player.Character and player.Character:FindFirstChild("HumanoidRootPart") then
                            local distance = (player.Character.HumanoidRootPart.Position - targetPos).Magnitude
                            if distance <= strikeRadius then
                                local humanoid = player.Character:FindFirstChild("Humanoid")
                                if humanoid then
                                    humanoid:TakeDamage(strikeDamage)
                                end
                            end
                        end
                    end

                    -- Visual effect
                    local light = Instance.new("PointLight")
                    light.Brightness = 10
                    light.Range = 30
                    light.Color = Color3.fromRGB(255, 255, 200)
                    light.Parent = lightning

                    -- Cleanup
                    Debris:AddItem(lightning, 0.5)
                end
            end

            task.wait(strikeInterval)
        end
    end)
end

function LightningStrikes.Stop(context)
    print("[LightningStrikes] Stopping lightning strikes")

    if context.StrikeLoop then
        task.cancel(context.StrikeLoop)
        context.StrikeLoop = nil
    end
end

return LightningStrikes
