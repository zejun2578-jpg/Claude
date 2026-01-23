--[[
    Cleanup.lua
    Utility for managing cleanup of instances, connections, and tasks
]]

local Cleanup = {}

-- Cleans up a single item (Instance, RBXScriptConnection, table with Disconnect/Destroy, function)
function Cleanup.cleanupItem(item)
    if not item then return end

    local itemType = typeof(item)

    if itemType == "Instance" then
        item:Destroy()
    elseif itemType == "RBXScriptConnection" then
        item:Disconnect()
    elseif itemType == "function" then
        item()
    elseif itemType == "table" then
        if item.Disconnect then
            item:Disconnect()
        elseif item.Destroy then
            item:Destroy()
        elseif item.destroy then
            item:destroy()
        end
    elseif itemType == "thread" then
        task.cancel(item)
    end
end

-- Cleans up an array of items
function Cleanup.cleanupArray(items)
    for _, item in ipairs(items) do
        Cleanup.cleanupItem(item)
    end
end

-- Cleans up a dictionary of items
function Cleanup.cleanupDictionary(items)
    for _, item in pairs(items) do
        Cleanup.cleanupItem(item)
    end
end

-- Creates a cleanup tracker that can batch cleanup operations
function Cleanup.createTracker()
    local tracker = {
        _items = {}
    }

    function tracker:Add(item)
        table.insert(self._items, item)
        return item
    end

    function tracker:Cleanup()
        Cleanup.cleanupArray(self._items)
        self._items = {}
    end

    return tracker
end

-- Gracefully destroys descendants in batches (prevents lag spikes)
function Cleanup.destroyDescendantsBatched(instance, batchSize, onComplete)
    batchSize = batchSize or 50

    if not instance or not instance:IsDescendantOf(game) then
        if onComplete then onComplete() end
        return
    end

    -- Unparent first for instant visual removal
    local parent = instance.Parent
    instance.Parent = nil

    -- Get all descendants
    local descendants = instance:GetDescendants()
    local totalCount = #descendants
    local destroyedCount = 0

    if totalCount == 0 then
        instance:Destroy()
        if onComplete then onComplete() end
        return
    end

    -- Destroy in batches
    local connection
    connection = game:GetService("RunService").Heartbeat:Connect(function()
        local batchEnd = math.min(destroyedCount + batchSize, totalCount)

        for i = destroyedCount + 1, batchEnd do
            if descendants[i] and descendants[i].Parent then
                descendants[i]:Destroy()
            end
        end

        destroyedCount = batchEnd

        -- Complete when all destroyed
        if destroyedCount >= totalCount then
            connection:Disconnect()
            instance:Destroy()
            if onComplete then onComplete() end
        end
    end)

    return connection
end

return Cleanup
