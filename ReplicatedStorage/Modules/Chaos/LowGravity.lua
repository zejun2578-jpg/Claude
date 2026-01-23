--[[
    LowGravity.lua
    Chaos Event: Reduces gravity, making players float and jump higher
]]

local Workspace = game:GetService("Workspace")

local LowGravity = {
    Name = "Low Gravity",
    Duration = 30,
    Cooldown = 45,
    CanStack = false,
    VFXFolder = "Low Gravity",
}

local originalGravity = 0

function LowGravity.Start(context)
    print("[LowGravity] Starting low gravity")

    -- Save and modify workspace gravity
    originalGravity = Workspace.Gravity
    Workspace.Gravity = 50 -- Much lighter than default (196.2)

    -- Optionally modify jump power for extra floatiness
    for _, player in ipairs(context.Players:GetPlayers()) do
        if player.Character then
            local humanoid = player.Character:FindFirstChild("Humanoid")
            if humanoid then
                humanoid.JumpPower = humanoid.JumpPower * 1.5
            end
        end
    end
end

function LowGravity.Stop(context)
    print("[LowGravity] Stopping low gravity")

    -- Restore gravity
    Workspace.Gravity = originalGravity

    -- Restore jump power
    for _, player in ipairs(context.Players:GetPlayers()) do
        if player.Character then
            local humanoid = player.Character:FindFirstChild("Humanoid")
            if humanoid then
                humanoid.JumpPower = humanoid.JumpPower / 1.5
            end
        end
    end
end

return LowGravity
