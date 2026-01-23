--[[
    ZombieHorde.lua
    Chaos Event: Spawns hostile zombie NPCs that attack players
]]

local PathfindingService = game:GetService("PathfindingService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ZombieHorde = {
    Name = "Zombie Horde",
    Duration = 45,
    Cooldown = 70,
    CanStack = false,
    VFXFolder = "Zombie Horde",
}

local zombieCount = 5
local zombieHealth = 50
local zombieDamage = 15
local zombieWalkSpeed = 12
local activeZombies = {}

local function createZombie(context)
    -- Get zombie model from VFX folder
    local vfxFolder = context.VFXFolder
    local zombieFolder = vfxFolder and vfxFolder:FindFirstChild("Zombie Horde")
    local zombieModel = zombieFolder and zombieFolder:FindFirstChild("Zombie")

    local zombie
    if zombieModel then
        zombie = zombieModel:Clone()
    else
        -- Fallback: create simple zombie
        zombie = Instance.new("Model")
        zombie.Name = "Zombie"

        local torso = Instance.new("Part")
        torso.Name = "Torso"
        torso.Size = Vector3.new(2, 2, 1)
        torso.Color = Color3.fromRGB(50, 100, 50)
        torso.Anchored = false
        torso.Parent = zombie

        local head = Instance.new("Part")
        head.Name = "Head"
        head.Size = Vector3.new(1, 1, 1)
        head.Color = Color3.fromRGB(50, 100, 50)
        head.Position = torso.Position + Vector3.new(0, 1.5, 0)
        head.Anchored = false
        head.Parent = zombie

        local humanoid = Instance.new("Humanoid")
        humanoid.Parent = zombie

        -- Weld head to torso
        local weld = Instance.new("WeldConstraint")
        weld.Part0 = torso
        weld.Part1 = head
        weld.Parent = torso
    end

    -- Setup humanoid
    local humanoid = zombie:FindFirstChildOfClass("Humanoid")
    if humanoid then
        humanoid.Health = zombieHealth
        humanoid.MaxHealth = zombieHealth
        humanoid.WalkSpeed = zombieWalkSpeed
        humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
    end

    -- Random spawn position
    local spawnPos = Vector3.new(
        math.random(-80, 80),
        10,
        math.random(-80, 80)
    )

    zombie:MoveTo(spawnPos)
    zombie.Parent = context.Workspace:FindFirstChild("NPCContainer") or context.Workspace

    return zombie
end

local function zombieAI(zombie, context)
    local humanoid = zombie:FindFirstChildOfClass("Humanoid")
    if not humanoid then return end

    local torso = zombie:FindFirstChild("Torso") or zombie:FindFirstChild("HumanoidRootPart")
    if not torso then return end

    task.spawn(function()
        while zombie.Parent and humanoid.Health > 0 do
            -- Find nearest player
            local nearestPlayer = nil
            local nearestDistance = math.huge

            for _, player in ipairs(context.Players:GetPlayers()) do
                if player.Character and player.Character:FindFirstChild("HumanoidRootPart") then
                    local distance = (player.Character.HumanoidRootPart.Position - torso.Position).Magnitude
                    if distance < nearestDistance then
                        nearestDistance = distance
                        nearestPlayer = player
                    end
                end
            end

            -- Chase nearest player
            if nearestPlayer and nearestPlayer.Character then
                local targetPos = nearestPlayer.Character.HumanoidRootPart.Position
                humanoid:MoveTo(targetPos)

                -- Attack if close enough
                if nearestDistance < 5 then
                    local targetHumanoid = nearestPlayer.Character:FindFirstChild("Humanoid")
                    if targetHumanoid then
                        targetHumanoid:TakeDamage(zombieDamage)
                    end
                end
            end

            task.wait(1) -- Update AI every second
        end

        -- Cleanup when dead
        task.wait(2)
        if zombie and zombie.Parent then
            zombie:Destroy()
        end
    end)
end

function ZombieHorde.Start(context)
    print("[ZombieHorde] Starting zombie horde")

    activeZombies = {}

    -- Spawn zombies
    for i = 1, zombieCount do
        local zombie = createZombie(context)
        table.insert(activeZombies, zombie)
        zombieAI(zombie, context)

        task.wait(0.5) -- Stagger spawns
    end
end

function ZombieHorde.Stop(context)
    print("[ZombieHorde] Stopping zombie horde")

    -- Cleanup all zombies
    for _, zombie in ipairs(activeZombies) do
        if zombie and zombie.Parent then
            zombie:Destroy()
        end
    end

    activeZombies = {}
end

return ZombieHorde
