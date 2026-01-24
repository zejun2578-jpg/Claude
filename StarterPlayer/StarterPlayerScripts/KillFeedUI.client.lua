--!nocheck
-- StarterPlayerScripts/KillFeedUI.client.lua
-- ============================================================================
-- KILL FEED UI
-- Shows recent kills in the game with smooth animations
-- ============================================================================

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer

-- Wait for remotes
local Remotes = ReplicatedStorage:WaitForChild("Remotes", 30)
if not Remotes then
	warn("[KillFeedUI] Remotes folder not found!")
	return
end

local KillFeedEvent = Remotes:WaitForChild("KillFeedEvent", 10)
if not KillFeedEvent then
	warn("[KillFeedUI] KillFeedEvent not found!")
	return
end

-- ============================================================================
-- SETTINGS
-- ============================================================================
local MAX_ENTRIES = 5
local ENTRY_LIFETIME = 5
local ENTRY_HEIGHT = 32
local ENTRY_PADDING = 4

-- ============================================================================
-- COLORS
-- ============================================================================
local Colors = {
	Background = Color3.fromRGB(0, 0, 0),
	TextKiller = Color3.fromRGB(255, 100, 100),
	TextVictim = Color3.fromRGB(200, 200, 200),
	TextAction = Color3.fromRGB(150, 150, 150),
	TextSelf = Color3.fromRGB(255, 215, 0),
}

-- ============================================================================
-- UI SETUP
-- ============================================================================
local gui = nil
local container = nil
local entries = {}

local function createUI()
	if gui then return gui end

	gui = Instance.new("ScreenGui")
	gui.Name = "KillFeedUI"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 8000
	gui.Parent = player:WaitForChild("PlayerGui")

	container = Instance.new("Frame")
	container.Name = "Container"
	container.AnchorPoint = Vector2.new(1, 0)
	container.Position = UDim2.new(1, -20, 0, 100)
	container.Size = UDim2.fromOffset(300, (ENTRY_HEIGHT + ENTRY_PADDING) * MAX_ENTRIES)
	container.BackgroundTransparency = 1
	container.Parent = gui

	return gui
end

local function createEntry(killer, victim, isYouKiller, isYouVictim)
	createUI()

	local entry = Instance.new("Frame")
	entry.Name = "Entry"
	entry.Size = UDim2.new(1, 0, 0, ENTRY_HEIGHT)
	entry.BackgroundColor3 = Colors.Background
	entry.BackgroundTransparency = 0.5
	entry.BorderSizePixel = 0
	entry.Parent = container

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = entry

	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 8)
	padding.PaddingRight = UDim.new(0, 8)
	padding.Parent = entry

	-- Killer name
	local killerLabel = Instance.new("TextLabel")
	killerLabel.Name = "Killer"
	killerLabel.Size = UDim2.new(0.4, 0, 1, 0)
	killerLabel.BackgroundTransparency = 1
	killerLabel.Font = Enum.Font.GothamBold
	killerLabel.TextSize = 12
	killerLabel.TextXAlignment = Enum.TextXAlignment.Right
	killerLabel.TextColor3 = isYouKiller and Colors.TextSelf or Colors.TextKiller
	killerLabel.Text = killer
	killerLabel.TextTruncate = Enum.TextTruncate.AtEnd
	killerLabel.Parent = entry

	-- Action text
	local actionLabel = Instance.new("TextLabel")
	actionLabel.Name = "Action"
	actionLabel.Position = UDim2.fromScale(0.4, 0)
	actionLabel.Size = UDim2.new(0.2, 0, 1, 0)
	actionLabel.BackgroundTransparency = 1
	actionLabel.Font = Enum.Font.Gotham
	actionLabel.TextSize = 11
	actionLabel.TextXAlignment = Enum.TextXAlignment.Center
	actionLabel.TextColor3 = Colors.TextAction
	actionLabel.Text = "killed"
	actionLabel.Parent = entry

	-- Victim name
	local victimLabel = Instance.new("TextLabel")
	victimLabel.Name = "Victim"
	victimLabel.Position = UDim2.fromScale(0.6, 0)
	victimLabel.Size = UDim2.new(0.4, 0, 1, 0)
	victimLabel.BackgroundTransparency = 1
	victimLabel.Font = Enum.Font.GothamSemibold
	victimLabel.TextSize = 12
	victimLabel.TextXAlignment = Enum.TextXAlignment.Left
	victimLabel.TextColor3 = isYouVictim and Colors.TextSelf or Colors.TextVictim
	victimLabel.Text = victim
	victimLabel.TextTruncate = Enum.TextTruncate.AtEnd
	victimLabel.Parent = entry

	return entry
end

local function addKillEntry(killer, victim)
	local isYouKiller = killer == player.Name
	local isYouVictim = victim == player.Name

	local entry = createEntry(killer, victim, isYouKiller, isYouVictim)

	-- Animate in from right
	entry.Position = UDim2.new(1, 50, 0, 0)
	entry.BackgroundTransparency = 1

	-- Add to entries list
	table.insert(entries, 1, {
		frame = entry,
		spawnTime = tick()
	})

	-- Remove excess entries
	while #entries > MAX_ENTRIES do
		local old = table.remove(entries)
		if old.frame then
			old.frame:Destroy()
		end
	end

	-- Reposition all entries
	for i, e in ipairs(entries) do
		local targetY = (i - 1) * (ENTRY_HEIGHT + ENTRY_PADDING)
		TweenService:Create(e.frame, TweenInfo.new(0.2, Enum.EasingStyle.Quad), {
			Position = UDim2.new(0, 0, 0, targetY),
			BackgroundTransparency = 0.5
		}):Play()
	end

	-- Schedule removal
	task.delay(ENTRY_LIFETIME, function()
		-- Find and remove this entry
		for i, e in ipairs(entries) do
			if e.frame == entry then
				-- Fade out
				TweenService:Create(entry, TweenInfo.new(0.3), {
					BackgroundTransparency = 1,
					Position = entry.Position + UDim2.fromOffset(50, 0)
				}):Play()

				task.delay(0.3, function()
					entry:Destroy()
				end)

				table.remove(entries, i)

				-- Reposition remaining
				for j, remaining in ipairs(entries) do
					local targetY = (j - 1) * (ENTRY_HEIGHT + ENTRY_PADDING)
					TweenService:Create(remaining.frame, TweenInfo.new(0.2), {
						Position = UDim2.new(0, 0, 0, targetY)
					}):Play()
				end

				break
			end
		end
	end)
end

-- ============================================================================
-- EVENT HANDLER
-- ============================================================================
KillFeedEvent.OnClientEvent:Connect(function(data)
	if typeof(data) ~= "table" then return end

	local killer = data.killer or "Unknown"
	local victim = data.victim or "Unknown"

	addKillEntry(killer, victim)
end)

-- ============================================================================
-- INITIALIZATION
-- ============================================================================
createUI()
print("[KillFeedUI] Initialized")
