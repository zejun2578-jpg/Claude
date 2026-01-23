--[[
    Timer.lua
    Simple timer utility for countdown and elapsed time tracking
]]

local Timer = {}
Timer.__index = Timer

function Timer.new(duration)
    local self = setmetatable({}, Timer)
    self.duration = duration
    self.startTime = tick()
    self.isPaused = false
    self.pauseTime = 0
    self.totalPausedTime = 0
    return self
end

function Timer:GetElapsed()
    if self.isPaused then
        return self.pauseTime - self.startTime - self.totalPausedTime
    else
        return tick() - self.startTime - self.totalPausedTime
    end
end

function Timer:GetRemaining()
    return math.max(0, self.duration - self:GetElapsed())
end

function Timer:IsFinished()
    return self:GetElapsed() >= self.duration
end

function Timer:Pause()
    if not self.isPaused then
        self.isPaused = true
        self.pauseTime = tick()
    end
end

function Timer:Resume()
    if self.isPaused then
        self.totalPausedTime = self.totalPausedTime + (tick() - self.pauseTime)
        self.isPaused = false
    end
end

function Timer:Reset(newDuration)
    self.duration = newDuration or self.duration
    self.startTime = tick()
    self.isPaused = false
    self.pauseTime = 0
    self.totalPausedTime = 0
end

function Timer:GetProgress()
    return math.clamp(self:GetElapsed() / self.duration, 0, 1)
end

return Timer
