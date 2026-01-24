--[[
    Signal.lua
    Lightweight custom signal implementation for event-driven architecture

    Usage:
        local signal = Signal.new()
        local connection = signal:Connect(function(arg1, arg2) ... end)
        signal:Fire(arg1, arg2)
        connection:Disconnect()
        signal:Destroy()
]]

local Signal = {}
Signal.__index = Signal

local Connection = {}
Connection.__index = Connection

--------------------------------------------------------------------------------
-- CONNECTION CLASS
--------------------------------------------------------------------------------

function Connection.new(signal, callback)
    local self = setmetatable({}, Connection)
    self._signal = signal
    self._callback = callback
    self._connected = true
    return self
end

function Connection:Disconnect()
    if not self._connected then return end
    self._connected = false

    local signal = self._signal
    if signal and signal._connections then
        for i, conn in ipairs(signal._connections) do
            if conn == self then
                table.remove(signal._connections, i)
                break
            end
        end
    end

    self._signal = nil
    self._callback = nil
end

Connection.disconnect = Connection.Disconnect

--------------------------------------------------------------------------------
-- SIGNAL CLASS
--------------------------------------------------------------------------------

function Signal.new()
    local self = setmetatable({}, Signal)
    self._connections = {}
    self._waitingThreads = {}
    return self
end

function Signal:Connect(callback)
    assert(typeof(callback) == "function", "Signal:Connect expects a function")

    local connection = Connection.new(self, callback)
    table.insert(self._connections, connection)
    return connection
end

Signal.connect = Signal.Connect

function Signal:Once(callback)
    assert(typeof(callback) == "function", "Signal:Once expects a function")

    local connection
    connection = self:Connect(function(...)
        connection:Disconnect()
        callback(...)
    end)
    return connection
end

Signal.once = Signal.Once

function Signal:Fire(...)
    -- Copy connections to avoid issues if connections are added/removed during fire
    local connections = table.clone(self._connections)

    for _, connection in ipairs(connections) do
        if connection._connected and connection._callback then
            task.spawn(connection._callback, ...)
        end
    end

    -- Resume waiting threads
    local threads = self._waitingThreads
    self._waitingThreads = {}

    for _, thread in ipairs(threads) do
        task.spawn(thread, ...)
    end
end

Signal.fire = Signal.Fire

function Signal:Wait()
    local thread = coroutine.running()
    table.insert(self._waitingThreads, thread)
    return coroutine.yield()
end

Signal.wait = Signal.Wait

function Signal:DisconnectAll()
    for _, connection in ipairs(self._connections) do
        connection._connected = false
        connection._signal = nil
        connection._callback = nil
    end
    self._connections = {}

    -- Clear waiting threads
    for _, thread in ipairs(self._waitingThreads) do
        task.cancel(thread)
    end
    self._waitingThreads = {}
end

Signal.disconnectAll = Signal.DisconnectAll

function Signal:Destroy()
    self:DisconnectAll()
    setmetatable(self, nil)
end

Signal.destroy = Signal.Destroy

function Signal:GetConnectionCount()
    return #self._connections
end

return Signal
