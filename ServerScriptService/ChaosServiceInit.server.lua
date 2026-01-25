--!nocheck
-- ServerScriptService/ChaosServiceInit.server.lua
-- ============================================================================
-- CHAOS SERVICE INITIALIZER
-- Loads and starts the ChaosService module
-- ============================================================================

local ServerScriptService = game:GetService("ServerScriptService")

-- Wait for modules folder
local Modules = ServerScriptService:WaitForChild("Modules", 30)
if not Modules then
	warn("[ChaosServiceInit] Modules folder not found!")
	return
end

-- Load ChaosService
local ChaosService = nil
local ok, err = pcall(function()
	ChaosService = require(Modules:WaitForChild("ChaosService", 10))
end)

if not ok or not ChaosService then
	warn("[ChaosServiceInit] Failed to load ChaosService:", err)
	return
end

-- ChaosService auto-starts itself when RoundSystemSettings is ready
print("[ChaosServiceInit] ChaosService module loaded successfully")
