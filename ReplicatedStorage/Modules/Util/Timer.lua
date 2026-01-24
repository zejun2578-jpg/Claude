--[[
    Timer.lua
    Utility for countdown timers with callbacks
]]

local RunService = game:GetService("RunService")
local Signal = require(script.Parent.Signal)

local Timer = {}
Timer.__index = Timer

--------------------------------------------------------------------------------
-- TIMER CLASS
--------------------------------------------------------------------------------

function Timer.new(duration)
    local self = setmetatable({}, Timer)

    self.Duration = duration or 0
    self.TimeRemaining = duration or 0
    self.IsRunning = false
    self.IsPaused = false

    -- Signals
    self.Tick = Signal.new()            -- Fires every second
    self.Completed = Signal.new()       -- Fires when timer reaches 0
    self.Cancelled = Signal.new()       -- Fires when timer is cancelled

    self._connection = nil
    self._startTime = 0
    self._pausedAt = 0

    return self
end

function Timer:Start()
    if self.IsRunning then return end

    self.IsRunning = true
    self.IsPaused = false
    self._startTime = tick()
    self.TimeRemaining = self.Duration

    local lastSecond = math.ceil(self.TimeRemaining)

    self._connection = RunService.Heartbeat:Connect(function()
        if not self.IsRunning or self.IsPaused then return end

        local elapsed = tick() - self._startTime
        self.TimeRemaining = math.max(0, self.Duration - elapsed)

        local currentSecond = math.ceil(self.TimeRemaining)
        if currentSecond ~= lastSecond then
            lastSecond = currentSecond
            self.Tick:Fire(currentSecond)
        end

        if self.TimeRemaining <= 0 then
            self:_finish()
        end
    end)
end

function Timer:Pause()
    if not self.IsRunning or self.IsPaused then return end

    self.IsPaused = true
    self._pausedAt = tick()
end

function Timer:Resume()
    if not self.IsRunning or not self.IsPaused then return end

    local pauseDuration = tick() - self._pausedAt
    self._startTime = self._startTime + pauseDuration
    self.IsPaused = false
end

function Timer:Cancel()
    if not self.IsRunning then return end

    self.IsRunning = false
    self.IsPaused = false

    if self._connection then
        self._connection:Disconnect()
        self._connection = nil
    end

    self.Cancelled:Fire()
end

function Timer:Reset(newDuration)
    self:Cancel()
    self.Duration = newDuration or self.Duration
    self.TimeRemaining = self.Duration
end

function Timer:SetDuration(duration)
    self.Duration = duration
    if not self.IsRunning then
        self.TimeRemaining = duration
    end
end

function Timer:AddTime(seconds)
    self.Duration = self.Duration + seconds
    if self.IsRunning then
        -- Adjust start time to add time
        self._startTime = self._startTime - seconds
    else
        self.TimeRemaining = self.TimeRemaining + seconds
    end
end

function Timer:_finish()
    self.IsRunning = false
    self.TimeRemaining = 0

    if self._connection then
        self._connection:Disconnect()
        self._connection = nil
    end

    self.Completed:Fire()
end

function Timer:Destroy()
    self:Cancel()
    self.Tick:Destroy()
    self.Completed:Destroy()
    self.Cancelled:Destroy()
    setmetatable(self, nil)
end

--------------------------------------------------------------------------------
-- STATIC METHODS
--------------------------------------------------------------------------------

-- Simple countdown that returns a promise-like pattern
function Timer.Countdown(duration, tickCallback)
    local timer = Timer.new(duration)

    if tickCallback then
        timer.Tick:Connect(tickCallback)
    end

    timer:Start()
    timer.Completed:Wait()
    timer:Destroy()

    return true
end

-- Run a function after delay (like task.delay but cancellable)
function Timer.After(delay, callback)
    local timer = Timer.new(delay)
    timer.Completed:Once(callback)
    timer:Start()
    return timer -- Return so it can be cancelled
end

-- Run a function at interval (like while true do task.wait())
function Timer.Every(interval, callback, maxIterations)
    local iterations = 0
    local cancelled = false

    local function run()
        while not cancelled do
            task.wait(interval)
            if cancelled then break end

            iterations = iterations + 1
            local result = callback(iterations)

            if result == false then break end
            if maxIterations and iterations >= maxIterations then break end
        end
    end

    task.spawn(run)

    return {
        Cancel = function()
            cancelled = true
        end,
        GetIterations = function()
            return iterations
        end,
    }
end

return Timer
