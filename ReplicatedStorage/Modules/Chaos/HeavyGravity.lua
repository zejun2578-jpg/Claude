--[[
    HeavyGravity.lua
    Chaos Event: Increases gravity, making players slower and jumps weaker
]]

local Workspace = game:GetService("Workspace")

local HeavyGravity = {
    Name = "Heavy Gravity",
    Duration = 35,
    Cooldown = 45,
    CanStack = false,
    VFXFolder = "Heavy Gravity",
}

local originalGravity = 0
local modifiedPlayers = {}

function HeavyGravity.Start(context)
    print("[HeavyGravity] Starting heavy gravity")

    -- Save and modify workspace gravity
    originalGravity = Workspace.Gravity
    Workspace.Gravity = 300 -- Much heavier than default (196.2)

    -- Modify player movement
    modifiedPlayers = {}
    for _, player in ipairs(context.Players:GetPlayers()) do
        if player.Character then
            local humanoid = player.Character:FindFirstChild("Humanoid")
            if humanoid then
                local originalWalkSpeed = humanoid.WalkSpeed
                local originalJumpPower = humanoid.JumpPower

                humanoid.WalkSpeed = humanoid.WalkSpeed * 0.7 -- 30% slower
                humanoid.JumpPower = humanoid.JumpPower * 0.5 -- 50% weaker jumps

                table.insert(modifiedPlayers, {
                    humanoid = humanoid,
                    originalWalkSpeed = originalWalkSpeed,
                    originalJumpPower = originalJumpPower,
                })
            end
        end
    end
end

function HeavyGravity.Stop(context)
    print("[HeavyGravity] Stopping heavy gravity")

    -- Restore gravity
    Workspace.Gravity = originalGravity

    -- Restore player movement
    for _, data in ipairs(modifiedPlayers) do
        if data.humanoid and data.humanoid.Parent then
            data.humanoid.WalkSpeed = data.originalWalkSpeed
            data.humanoid.JumpPower = data.originalJumpPower
        end
    end

    modifiedPlayers = {}
end

return HeavyGravity
