--!nocheck
-- StarterPlayerScripts/VotingUIHandler.client.lua
-- Redesigned: clean, minimal, fully responsive (mobile/tablet/desktop/Xbox)
-- Same server contract:
--   VotingEvent:FireClient(plr, "StartUnifiedVoting", {modes={}, maps={}, timer=15})
--   VotingEvent:FireServer("VoteMode", modeName)
--   VotingEvent:FireServer("VoteMap", mapName)
--   VotingEvent:FireClient(plr, "End")

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")

local Player = Players.LocalPlayer
local PlayerGui = Player:WaitForChild("PlayerGui")

-- ===== deps =====
local Remotes = ReplicatedStorage:WaitForChild("Remotes", 30)
if not Remotes then warn("[VotingUI] Remotes missing") return end

local VotingEvent = Remotes:WaitForChild("VotingEvent", 30)
if not VotingEvent then warn("[VotingUI] VotingEvent missing") return end

local RS = ReplicatedStorage:WaitForChild("RoundSystemSettings", 30)
if not RS then warn("[VotingUI] RoundSystemSettings missing") return end

local TimerValue = RS:FindFirstChild("Timer") or RS:WaitForChild("Timer", 10)

local MapsFolder = ReplicatedStorage:FindFirstChild("Game Maps") -- optional

-- ===== helpers =====
local function tween(obj, ti, props)
	local t = TweenService:Create(obj, ti, props)
	t:Play()
	return t
end

local function clamp(x, a, b)
	if x < a then return a end
	if x > b then return b end
	return x
end

local function destroyOld()
	for _, g in ipairs(PlayerGui:GetChildren()) do
		if g:IsA("ScreenGui") and (g.Name == "TradeFateVotingGui" or g.Name == "RiftVotingGui" or g.Name == "VotingGui" or g.Name == "VotingUI") then
			g:Destroy()
		end
	end
end

local function fmtVotes(v)
	local n = tonumber(v) or 0
	return tostring(n) .. (n == 1 and " vote" or " votes")
end

local function safeInsetTop()
	local inset = GuiService:GetGuiInset()
	return inset.Y
end

local function getViewport()
	local cam = workspace.CurrentCamera
	local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
	return vp.X, vp.Y
end

local function isMobile()
	local w, h = getViewport()
	return w < 700
end

local function isTablet()
	local w, h = getViewport()
	return w >= 700 and w < 1000
end

-- ===== ICON SOURCES =====
local MODE_ICON = {
	["FFA MODE"] = "",
	["TEAM MODE"] = "",
	["QUICK SWAP MODE"] = "",
}

local CHAOS = {
	{key = "METEORS", emoji = "☄️"}, {key = "FOG", emoji = "🌫️"}, {key = "LAVA", emoji = "🌋"},
	{key = "FIRE", emoji = "🔥"}, {key = "WIND", emoji = "🌪️"}, {key = "ACID", emoji = "🧪"},
	{key = "GRAV", emoji = "🪐"}, {key = "ZOMBIE", emoji = "🧟"},
}

local function pickEmojiMode(name)
	name = tostring(name)
	if name:find("FFA") then return "⚔️" end
	if name:find("TEAM") then return "👥" end
	if name:find("SWAP") or name:find("QUICK") then return "⚡" end
	return "🎮"
end

local function getMapIconFromTemplate(mapName)
	if not (MapsFolder and mapName) then return "" end
	local tpl = MapsFolder:FindFirstChild(mapName)
	if not tpl then return "" end
	local attr = tpl:GetAttribute("MapIcon")
	if attr and tostring(attr) ~= "" and tostring(attr) ~= "0" then
		local s = tostring(attr)
		if not s:find("rbxassetid://") then s = "rbxassetid://" .. s end
		return s
	end
	return ""
end

-- ===== theme (refined, softer palette) =====
local C = {
	BG        = Color3.fromRGB(12, 12, 20),
	PANEL     = Color3.fromRGB(18, 18, 30),
	CARD      = Color3.fromRGB(26, 26, 44),
	CARD_HOV  = Color3.fromRGB(34, 34, 56),
	CARD_SEL  = Color3.fromRGB(38, 34, 62),
	DIVIDER   = Color3.fromRGB(40, 40, 65),

	TEXT      = Color3.fromRGB(240, 240, 255),
	TEXT_SEC  = Color3.fromRGB(160, 158, 185),
	TEXT_MUTE = Color3.fromRGB(110, 108, 135),

	ACCENT    = Color3.fromRGB(120, 90, 235),
	ACCENT_LT = Color3.fromRGB(160, 130, 255),
	CYAN      = Color3.fromRGB(80, 200, 240),
	GREEN     = Color3.fromRGB(90, 230, 160),
	YELLOW    = Color3.fromRGB(240, 200, 100),
	RED       = Color3.fromRGB(235, 95, 95),

	STROKE    = Color3.fromRGB(60, 58, 90),
	STROKE_LT = Color3.fromRGB(80, 78, 120),
}

-- ===== build gui =====
destroyOld()

local Gui = Instance.new("ScreenGui")
Gui.Name = "TradeFateVotingGui"
Gui.IgnoreGuiInset = true
Gui.ResetOnSpawn = false
Gui.DisplayOrder = 900
Gui.Parent = PlayerGui

-- Overlay
local Overlay = Instance.new("Frame")
Overlay.Name = "Overlay"
Overlay.Size = UDim2.fromScale(1, 1)
Overlay.BackgroundColor3 = Color3.new(0, 0, 0)
Overlay.BackgroundTransparency = 1
Overlay.Visible = false
Overlay.Parent = Gui

local OverlayBlock = Instance.new("TextButton")
OverlayBlock.Size = UDim2.fromScale(1, 1)
OverlayBlock.BackgroundTransparency = 1
OverlayBlock.Text = ""
OverlayBlock.AutoButtonColor = false
OverlayBlock.Active = true
OverlayBlock.Parent = Overlay

-- Main panel (responsive container)
local Panel = Instance.new("Frame")
Panel.Name = "Panel"
Panel.AnchorPoint = Vector2.new(0.5, 0.5)
Panel.Position = UDim2.fromScale(0.5, 0.5)
Panel.Size = UDim2.fromOffset(960, 600)
Panel.BackgroundColor3 = C.PANEL
Panel.BackgroundTransparency = 0.02
Panel.BorderSizePixel = 0
Panel.Visible = false
Panel.ClipsDescendants = true
Panel.Parent = Gui

local PanelCorner = Instance.new("UICorner")
PanelCorner.CornerRadius = UDim.new(0, 16)
PanelCorner.Parent = Panel

local PanelStroke = Instance.new("UIStroke")
PanelStroke.Color = C.STROKE
PanelStroke.Transparency = 0.4
PanelStroke.Thickness = 1.5
PanelStroke.Parent = Panel

-- subtle gradient on stroke
local PanelStrokeGrad = Instance.new("UIGradient")
PanelStrokeGrad.Rotation = 135
PanelStrokeGrad.Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, C.CYAN),
	ColorSequenceKeypoint.new(0.5, C.ACCENT),
	ColorSequenceKeypoint.new(1, C.CYAN),
})
PanelStrokeGrad.Parent = PanelStroke

-- inner shadow effect via gradient overlay
local InnerGlow = Instance.new("Frame")
InnerGlow.Size = UDim2.fromScale(1, 1)
InnerGlow.BackgroundColor3 = Color3.new(1, 1, 1)
InnerGlow.BackgroundTransparency = 0.97
InnerGlow.BorderSizePixel = 0
InnerGlow.ZIndex = 0
InnerGlow.Parent = Panel
Instance.new("UICorner", InnerGlow).CornerRadius = UDim.new(0, 16)

local InnerGrad = Instance.new("UIGradient")
InnerGrad.Rotation = 180
InnerGrad.Transparency = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0.85),
	NumberSequenceKeypoint.new(0.3, 1),
	NumberSequenceKeypoint.new(1, 1),
})
InnerGrad.Parent = InnerGlow

-- ===== HEADER =====
local Header = Instance.new("Frame")
Header.Name = "Header"
Header.Size = UDim2.new(1, 0, 0, 72)
Header.BackgroundColor3 = C.CARD
Header.BackgroundTransparency = 0.3
Header.BorderSizePixel = 0
Header.Parent = Panel
Instance.new("UICorner", Header).CornerRadius = UDim.new(0, 0)

-- bottom divider line
local HeaderDiv = Instance.new("Frame")
HeaderDiv.Size = UDim2.new(1, 0, 0, 1)
HeaderDiv.Position = UDim2.new(0, 0, 1, 0)
HeaderDiv.AnchorPoint = Vector2.new(0, 1)
HeaderDiv.BackgroundColor3 = C.DIVIDER
HeaderDiv.BackgroundTransparency = 0.3
HeaderDiv.BorderSizePixel = 0
HeaderDiv.Parent = Header

local HeaderPad = Instance.new("UIPadding")
HeaderPad.PaddingLeft = UDim.new(0, 20)
HeaderPad.PaddingRight = UDim.new(0, 16)
HeaderPad.PaddingTop = UDim.new(0, 0)
HeaderPad.PaddingBottom = UDim.new(0, 0)
HeaderPad.Parent = Header

-- Title area (left side)
local TitleFrame = Instance.new("Frame")
TitleFrame.BackgroundTransparency = 1
TitleFrame.Size = UDim2.new(1, -260, 1, 0)
TitleFrame.Position = UDim2.new(0, 0, 0, 0)
TitleFrame.Parent = Header

local Title = Instance.new("TextLabel")
Title.BackgroundTransparency = 1
Title.Size = UDim2.new(1, 0, 0, 22)
Title.Position = UDim2.new(0, 0, 0, 14)
Title.TextXAlignment = Enum.TextXAlignment.Left
Title.Text = "VOTE"
Title.Font = Enum.Font.GothamBlack
Title.TextSize = 18
Title.TextColor3 = C.TEXT
Title.Parent = TitleFrame

local Sub = Instance.new("TextLabel")
Sub.BackgroundTransparency = 1
Sub.Position = UDim2.new(0, 0, 0, 38)
Sub.Size = UDim2.new(1, 0, 0, 16)
Sub.TextXAlignment = Enum.TextXAlignment.Left
Sub.Text = "Choose a mode and a map. You can change your vote anytime."
Sub.Font = Enum.Font.Gotham
Sub.TextSize = 12
Sub.TextColor3 = C.TEXT_SEC
Sub.Parent = TitleFrame

-- Right side: Timer pill + Close
local RightControls = Instance.new("Frame")
RightControls.BackgroundTransparency = 1
RightControls.AnchorPoint = Vector2.new(1, 0.5)
RightControls.Position = UDim2.new(1, 0, 0.5, 0)
RightControls.Size = UDim2.fromOffset(240, 44)
RightControls.Parent = Header

local RightLayout = Instance.new("UIListLayout")
RightLayout.FillDirection = Enum.FillDirection.Horizontal
RightLayout.SortOrder = Enum.SortOrder.LayoutOrder
RightLayout.Padding = UDim.new(0, 10)
RightLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
RightLayout.VerticalAlignment = Enum.VerticalAlignment.Center
RightLayout.Parent = RightControls

-- Timer pill
local TimerPill = Instance.new("Frame")
TimerPill.LayoutOrder = 1
TimerPill.Size = UDim2.fromOffset(130, 38)
TimerPill.BackgroundColor3 = C.ACCENT
TimerPill.BackgroundTransparency = 0.08
TimerPill.BorderSizePixel = 0
TimerPill.Parent = RightControls
Instance.new("UICorner", TimerPill).CornerRadius = UDim.new(0, 10)

local TimerIcon = Instance.new("TextLabel")
TimerIcon.BackgroundTransparency = 1
TimerIcon.Size = UDim2.fromOffset(20, 38)
TimerIcon.Position = UDim2.new(0, 12, 0, 0)
TimerIcon.Text = "⏱"
TimerIcon.Font = Enum.Font.Gotham
TimerIcon.TextSize = 14
TimerIcon.TextColor3 = C.TEXT
TimerIcon.Parent = TimerPill

local TimerText = Instance.new("TextLabel")
TimerText.BackgroundTransparency = 1
TimerText.Size = UDim2.new(1, -38, 1, 0)
TimerText.Position = UDim2.new(0, 36, 0, 0)
TimerText.TextXAlignment = Enum.TextXAlignment.Left
TimerText.Text = "15s"
TimerText.Font = Enum.Font.GothamBlack
TimerText.TextSize = 16
TimerText.TextColor3 = C.TEXT
TimerText.Parent = TimerPill

-- Close button
local Close = Instance.new("TextButton")
Close.LayoutOrder = 2
Close.Size = UDim2.fromOffset(38, 38)
Close.BackgroundColor3 = C.CARD
Close.BackgroundTransparency = 0.2
Close.BorderSizePixel = 0
Close.Text = "✕"
Close.Font = Enum.Font.GothamBold
Close.TextSize = 14
Close.TextColor3 = C.TEXT_SEC
Close.AutoButtonColor = false
Close.Parent = RightControls
Instance.new("UICorner", Close).CornerRadius = UDim.new(0, 10)

local CloseStroke = Instance.new("UIStroke")
CloseStroke.Color = C.STROKE
CloseStroke.Transparency = 0.5
CloseStroke.Thickness = 1
CloseStroke.Parent = Close

-- ===== PROGRESS BAR =====
local BarContainer = Instance.new("Frame")
BarContainer.Name = "BarContainer"
BarContainer.Position = UDim2.new(0, 0, 0, 72)
BarContainer.Size = UDim2.new(1, 0, 0, 3)
BarContainer.BackgroundColor3 = C.DIVIDER
BarContainer.BackgroundTransparency = 0.5
BarContainer.BorderSizePixel = 0
BarContainer.Parent = Panel

local Fill = Instance.new("Frame")
Fill.Size = UDim2.new(1, 0, 1, 0)
Fill.BackgroundColor3 = C.ACCENT
Fill.BorderSizePixel = 0
Fill.Parent = BarContainer

local FillGrad = Instance.new("UIGradient")
FillGrad.Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, C.CYAN),
	ColorSequenceKeypoint.new(1, C.ACCENT),
})
FillGrad.Parent = Fill

-- ===== BODY (split: modes left, maps right) =====
local Body = Instance.new("Frame")
Body.BackgroundTransparency = 1
Body.Position = UDim2.new(0, 0, 0, 75)
Body.Size = UDim2.new(1, 0, 1, -75)
Body.Parent = Panel

local BodyPad = Instance.new("UIPadding")
BodyPad.PaddingTop = UDim.new(0, 12)
BodyPad.PaddingBottom = UDim.new(0, 12)
BodyPad.PaddingLeft = UDim.new(0, 14)
BodyPad.PaddingRight = UDim.new(0, 14)
BodyPad.Parent = Body

local BodyLayout = Instance.new("UIListLayout")
BodyLayout.FillDirection = Enum.FillDirection.Horizontal
BodyLayout.SortOrder = Enum.SortOrder.LayoutOrder
BodyLayout.Padding = UDim.new(0, 12)
BodyLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
BodyLayout.VerticalAlignment = Enum.VerticalAlignment.Top
BodyLayout.Parent = Body

-- ===== LEFT COLUMN: Modes =====
local Left = Instance.new("Frame")
Left.LayoutOrder = 1
Left.Size = UDim2.new(0.38, -6, 1, 0)
Left.BackgroundColor3 = C.CARD
Left.BackgroundTransparency = 0.4
Left.BorderSizePixel = 0
Left.Parent = Body
Instance.new("UICorner", Left).CornerRadius = UDim.new(0, 14)

local LeftStroke = Instance.new("UIStroke")
LeftStroke.Color = C.STROKE
LeftStroke.Transparency = 0.6
LeftStroke.Thickness = 1
LeftStroke.Parent = Left

local LeftPad = Instance.new("UIPadding")
LeftPad.PaddingTop = UDim.new(0, 14)
LeftPad.PaddingBottom = UDim.new(0, 14)
LeftPad.PaddingLeft = UDim.new(0, 14)
LeftPad.PaddingRight = UDim.new(0, 14)
LeftPad.Parent = Left

local ModeHdr = Instance.new("TextLabel")
ModeHdr.BackgroundTransparency = 1
ModeHdr.Size = UDim2.new(1, 0, 0, 18)
ModeHdr.TextXAlignment = Enum.TextXAlignment.Left
ModeHdr.Text = "GAME MODE"
ModeHdr.Font = Enum.Font.GothamBlack
ModeHdr.TextSize = 11
ModeHdr.TextColor3 = C.CYAN
ModeHdr.Parent = Left

local ModeHdrLine = Instance.new("Frame")
ModeHdrLine.Size = UDim2.new(1, 0, 0, 1)
ModeHdrLine.Position = UDim2.new(0, 0, 0, 22)
ModeHdrLine.BackgroundColor3 = C.DIVIDER
ModeHdrLine.BackgroundTransparency = 0.4
ModeHdrLine.BorderSizePixel = 0
ModeHdrLine.Parent = Left

local ModeScroll = Instance.new("ScrollingFrame")
ModeScroll.Position = UDim2.new(0, 0, 0, 30)
ModeScroll.Size = UDim2.new(1, 0, 1, -68)
ModeScroll.BackgroundTransparency = 1
ModeScroll.BorderSizePixel = 0
ModeScroll.ScrollBarThickness = 4
ModeScroll.ScrollBarImageColor3 = C.STROKE_LT
ModeScroll.ScrollingDirection = Enum.ScrollingDirection.Y
ModeScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
ModeScroll.Parent = Left

local ModeLayout = Instance.new("UIListLayout")
ModeLayout.Padding = UDim.new(0, 8)
ModeLayout.SortOrder = Enum.SortOrder.LayoutOrder
ModeLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
ModeLayout.VerticalAlignment = Enum.VerticalAlignment.Top
ModeLayout.Parent = ModeScroll

-- "Your vote" label at bottom
local YourMode = Instance.new("TextLabel")
YourMode.BackgroundTransparency = 1
YourMode.AnchorPoint = Vector2.new(0, 1)
YourMode.Position = UDim2.new(0, 0, 1, 0)
YourMode.Size = UDim2.new(1, 0, 0, 28)
YourMode.TextXAlignment = Enum.TextXAlignment.Left
YourMode.RichText = true
YourMode.Text = "<font color=\"#A09EB9\">Your vote:</font> —"
YourMode.Font = Enum.Font.GothamBold
YourMode.TextSize = 12
YourMode.TextColor3 = C.TEXT
YourMode.Parent = Left

-- ===== RIGHT COLUMN: Maps =====
local Right = Instance.new("Frame")
Right.LayoutOrder = 2
Right.Size = UDim2.new(0.62, -6, 1, 0)
Right.BackgroundColor3 = C.CARD
Right.BackgroundTransparency = 0.4
Right.BorderSizePixel = 0
Right.Parent = Body
Instance.new("UICorner", Right).CornerRadius = UDim.new(0, 14)

local RightStroke = Instance.new("UIStroke")
RightStroke.Color = C.STROKE
RightStroke.Transparency = 0.6
RightStroke.Thickness = 1
RightStroke.Parent = Right

local RightPad = Instance.new("UIPadding")
RightPad.PaddingTop = UDim.new(0, 14)
RightPad.PaddingBottom = UDim.new(0, 14)
RightPad.PaddingLeft = UDim.new(0, 14)
RightPad.PaddingRight = UDim.new(0, 14)
RightPad.Parent = Right

local MapHdr = Instance.new("TextLabel")
MapHdr.BackgroundTransparency = 1
MapHdr.Size = UDim2.new(1, 0, 0, 18)
MapHdr.TextXAlignment = Enum.TextXAlignment.Left
MapHdr.Text = "MAP"
MapHdr.Font = Enum.Font.GothamBlack
MapHdr.TextSize = 11
MapHdr.TextColor3 = C.CYAN
MapHdr.Parent = Right

local MapHdrLine = Instance.new("Frame")
MapHdrLine.Size = UDim2.new(1, 0, 0, 1)
MapHdrLine.Position = UDim2.new(0, 0, 0, 22)
MapHdrLine.BackgroundColor3 = C.DIVIDER
MapHdrLine.BackgroundTransparency = 0.4
MapHdrLine.BorderSizePixel = 0
MapHdrLine.Parent = Right

local MapScroll = Instance.new("ScrollingFrame")
MapScroll.Position = UDim2.new(0, 0, 0, 30)
MapScroll.Size = UDim2.new(1, 0, 1, -68)
MapScroll.BackgroundTransparency = 1
MapScroll.BorderSizePixel = 0
MapScroll.ScrollBarThickness = 4
MapScroll.ScrollBarImageColor3 = C.STROKE_LT
MapScroll.ScrollingDirection = Enum.ScrollingDirection.Y
MapScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
MapScroll.Parent = Right

local Grid = Instance.new("UIGridLayout")
Grid.CellPadding = UDim2.fromOffset(10, 10)
Grid.CellSize = UDim2.new(0.5, -5, 0, 105)
Grid.SortOrder = Enum.SortOrder.LayoutOrder
Grid.HorizontalAlignment = Enum.HorizontalAlignment.Center
Grid.VerticalAlignment = Enum.VerticalAlignment.Top
Grid.Parent = MapScroll

local YourMap = Instance.new("TextLabel")
YourMap.BackgroundTransparency = 1
YourMap.AnchorPoint = Vector2.new(0, 1)
YourMap.Position = UDim2.new(0, 0, 1, 0)
YourMap.Size = UDim2.new(1, 0, 0, 28)
YourMap.TextXAlignment = Enum.TextXAlignment.Left
YourMap.RichText = true
YourMap.Text = "<font color=\"#A09EB9\">Your vote:</font> —"
YourMap.Font = Enum.Font.GothamBold
YourMap.TextSize = 12
YourMap.TextColor3 = C.TEXT
YourMap.Parent = Right

-- ===== CHAOS FORECAST (subtle bottom-right badge) =====
local ForecastBadge = Instance.new("Frame")
ForecastBadge.AnchorPoint = Vector2.new(1, 1)
ForecastBadge.Position = UDim2.new(1, -6, 1, -6)
ForecastBadge.Size = UDim2.fromOffset(200, 30)
ForecastBadge.BackgroundColor3 = C.BG
ForecastBadge.BackgroundTransparency = 0.3
ForecastBadge.BorderSizePixel = 0
ForecastBadge.Parent = Panel
Instance.new("UICorner", ForecastBadge).CornerRadius = UDim.new(0, 8)

local ForecastLabel = Instance.new("TextLabel")
ForecastLabel.BackgroundTransparency = 1
ForecastLabel.Size = UDim2.fromScale(1, 1)
ForecastLabel.Text = "☄️ FOG  🌋 FIRE  🌪️ WIND"
ForecastLabel.Font = Enum.Font.GothamBold
ForecastLabel.TextSize = 11
ForecastLabel.TextColor3 = C.TEXT_MUTE
ForecastLabel.Parent = ForecastBadge
local ForecastPad = Instance.new("UIPadding")
ForecastPad.PaddingLeft = UDim.new(0, 8)
ForecastPad.PaddingRight = UDim.new(0, 8)
ForecastPad.Parent = ForecastBadge

local forecastLocked = false

local function random3()
	local pool = {}
	for i = 1, #CHAOS do pool[i] = i end
	local out = {}
	for i = 1, 3 do
		out[i] = CHAOS[table.remove(pool, math.random(1, #pool))]
	end
	return out
end

local function refreshForecast()
	local pick = random3()
	local parts = {}
	for i = 1, 3 do
		parts[i] = pick[i].emoji .. " " .. pick[i].key
	end
	ForecastLabel.Text = table.concat(parts, "   ")
end

local function lockForecast()
	forecastLocked = true
	ForecastLabel.TextColor3 = C.YELLOW
end

-- ===== Reopen mini button =====
local Reopen = Instance.new("TextButton")
Reopen.Visible = false
Reopen.Text = "VOTE"
Reopen.Font = Enum.Font.GothamBlack
Reopen.TextSize = 13
Reopen.TextColor3 = C.TEXT
Reopen.BackgroundColor3 = C.ACCENT
Reopen.BackgroundTransparency = 0.05
Reopen.AutoButtonColor = false
Reopen.Size = UDim2.fromOffset(90, 36)
Reopen.Position = UDim2.new(0, 16, 0, safeInsetTop() + 12)
Reopen.Parent = Gui
Instance.new("UICorner", Reopen).CornerRadius = UDim.new(0, 10)

local ReopenStroke = Instance.new("UIStroke")
ReopenStroke.Color = C.ACCENT_LT
ReopenStroke.Transparency = 0.4
ReopenStroke.Thickness = 1
ReopenStroke.Parent = Reopen

-- ===== state =====
local currentVoting = false
local locallyHidden = false
local totalSeconds = 15
local selectedMode = nil
local selectedMap = nil

local modeCards = {} -- [name] = {root, votesLabel, selectStroke, statusLabel}
local mapCards = {} -- [name] = {root, votesLabel, selectStroke, statusLabel}

local modeHooks = {}
local mapHooks = {}

local function disconnectAll(t)
	for _, c in ipairs(t) do
		if typeof(c) == "RBXScriptConnection" and c.Connected then
			c:Disconnect()
		end
	end
	table.clear(t)
end

local function getModeFolder() return RS:FindFirstChild("ModeVoteSystem") end
local function getMapFolder() return RS:FindFirstChild("VoteSystem") end

-- ===== responsive layout =====
local function applyResponsive()
	local w, h = getViewport()
	local topInset = safeInsetTop()

	if w < 700 then
		-- MOBILE: full-screen, vertical stack
		Panel.Size = UDim2.new(1, -16, 1, -(topInset + 16))
		Panel.Position = UDim2.new(0.5, 0, 0, topInset + 8)
		Panel.AnchorPoint = Vector2.new(0.5, 0)
		PanelCorner.CornerRadius = UDim.new(0, 12)

		-- vertical stack
		BodyLayout.FillDirection = Enum.FillDirection.Vertical
		Left.Size = UDim2.new(1, 0, 0.4, -6)
		Right.Size = UDim2.new(1, 0, 0.6, -6)

		Grid.CellSize = UDim2.new(0.5, -5, 0, 90)
		Grid.CellPadding = UDim2.fromOffset(8, 8)

		Title.TextSize = 16
		Sub.TextSize = 11

		ForecastBadge.Visible = false
	elseif w < 1000 then
		-- TABLET
		local panelW = math.floor(w * 0.92)
		local panelH = math.floor(h * 0.82)
		Panel.Size = UDim2.fromOffset(clamp(panelW, 680, 920), clamp(panelH, 480, 660))
		Panel.Position = UDim2.new(0.5, 0, 0.5, math.floor(topInset * 0.15))
		Panel.AnchorPoint = Vector2.new(0.5, 0.5)
		PanelCorner.CornerRadius = UDim.new(0, 14)

		BodyLayout.FillDirection = Enum.FillDirection.Horizontal
		Left.Size = UDim2.new(0.38, -6, 1, 0)
		Right.Size = UDim2.new(0.62, -6, 1, 0)

		Grid.CellSize = UDim2.new(0.5, -5, 0, 100)
		Grid.CellPadding = UDim2.fromOffset(8, 8)

		Title.TextSize = 17
		Sub.TextSize = 11

		ForecastBadge.Visible = true
	else
		-- DESKTOP
		local panelW = math.floor(clamp(w * 0.72, 840, 1060))
		local panelH = math.floor(clamp(h * 0.76, 520, 700))
		Panel.Size = UDim2.fromOffset(panelW, panelH)
		Panel.Position = UDim2.new(0.5, 0, 0.5, math.floor(topInset * 0.15))
		Panel.AnchorPoint = Vector2.new(0.5, 0.5)
		PanelCorner.CornerRadius = UDim.new(0, 16)

		BodyLayout.FillDirection = Enum.FillDirection.Horizontal
		Left.Size = UDim2.new(0.38, -6, 1, 0)
		Right.Size = UDim2.new(0.62, -6, 1, 0)

		Grid.CellSize = UDim2.new(0.5, -5, 0, 105)
		Grid.CellPadding = UDim2.fromOffset(10, 10)

		Title.TextSize = 18
		Sub.TextSize = 12

		ForecastBadge.Visible = true
	end

	Reopen.Position = UDim2.new(0, 16, 0, topInset + 12)
end

applyResponsive()
if workspace.CurrentCamera then
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(applyResponsive)
end

-- ===== show/hide with smooth animations =====
local function showUI()
	currentVoting = true
	locallyHidden = false
	Overlay.Visible = true
	Panel.Visible = true
	Reopen.Visible = false

	Overlay.BackgroundTransparency = 1
	Panel.GroupTransparency = 1

	applyResponsive()

	-- Save target position, animate from offset
	local targetPos = Panel.Position
	Panel.Position = targetPos + UDim2.fromOffset(0, 20)

	tween(Overlay, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {BackgroundTransparency = 0.5})
	tween(Panel, TweenInfo.new(0.3, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
		Position = targetPos,
		GroupTransparency = 0,
	})
end

local function hideUI(keepMini)
	currentVoting = false
	tween(Overlay, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {BackgroundTransparency = 1})
	tween(Panel, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		GroupTransparency = 1,
	})

	task.delay(0.22, function()
		Overlay.Visible = false
		Panel.Visible = false
		Reopen.Visible = keepMini == true
	end)
end

-- ===== timer =====
local function updateTimer(sec)
	local s = math.max(0, math.floor(tonumber(sec) or 0))
	TimerText.Text = tostring(s) .. "s"

	local ratio = (totalSeconds > 0) and (s / totalSeconds) or 0
	tween(Fill, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = UDim2.new(clamp(ratio, 0, 1), 0, 1, 0)
	})

	if s <= 3 then
		TimerPill.BackgroundColor3 = C.RED
		TimerPill.BackgroundTransparency = 0.05
		if not forecastLocked then lockForecast() end
	elseif s <= 6 then
		TimerPill.BackgroundColor3 = C.YELLOW
		TimerPill.BackgroundTransparency = 0.15
		TimerText.TextColor3 = C.BG
		TimerIcon.TextColor3 = C.BG
	else
		TimerPill.BackgroundColor3 = C.ACCENT
		TimerPill.BackgroundTransparency = 0.08
		TimerText.TextColor3 = C.TEXT
		TimerIcon.TextColor3 = C.TEXT
	end
end

if TimerValue then
	TimerValue.Changed:Connect(function()
		if currentVoting and Panel.Visible and not locallyHidden then
			updateTimer(TimerValue.Value)
		end
	end)
end

-- ===== card builders =====
local function rebuildModeScrollCanvas()
	task.defer(function()
		ModeScroll.CanvasSize = UDim2.new(0, 0, 0, ModeLayout.AbsoluteContentSize.Y + 8)
	end)
end

local function rebuildMapScrollCanvas()
	task.defer(function()
		MapScroll.CanvasSize = UDim2.new(0, 0, 0, Grid.AbsoluteContentSize.Y + 8)
	end)
end

local function setModeSelected(name)
	selectedMode = name
	if name then
		YourMode.Text = "<font color=\"#A09EB9\">Your vote:</font> " .. name
	else
		YourMode.Text = "<font color=\"#A09EB9\">Your vote:</font> —"
	end

	for mode, pack in pairs(modeCards) do
		local sel = (mode == name)
		if pack.selectStroke then
			pack.selectStroke.Enabled = sel
		end
		if pack.root then
			pack.root.BackgroundColor3 = sel and C.CARD_SEL or C.CARD
			pack.root.BackgroundTransparency = sel and 0 or 0.15
		end
		if pack.statusLabel then
			if sel then
				pack.statusLabel.Text = "✓ VOTED"
				pack.statusLabel.TextColor3 = C.GREEN
			else
				pack.statusLabel.Text = ""
				pack.statusLabel.TextColor3 = C.TEXT_MUTE
			end
		end
	end
end

local function setMapSelected(name)
	selectedMap = name
	if name then
		YourMap.Text = "<font color=\"#A09EB9\">Your vote:</font> " .. name
	else
		YourMap.Text = "<font color=\"#A09EB9\">Your vote:</font> —"
	end

	for map, pack in pairs(mapCards) do
		local sel = (map == name)
		if pack.selectStroke then
			pack.selectStroke.Enabled = sel
		end
		if pack.root then
			pack.root.BackgroundColor3 = sel and C.CARD_SEL or C.CARD
			pack.root.BackgroundTransparency = sel and 0 or 0.15
		end
		if pack.statusLabel then
			if sel then
				pack.statusLabel.Text = "✓ VOTED"
				pack.statusLabel.TextColor3 = C.GREEN
			else
				pack.statusLabel.Text = ""
				pack.statusLabel.TextColor3 = C.TEXT_MUTE
			end
		end
	end
end

local function pressPop(btn)
	local s = btn:FindFirstChild("UIPressScale")
	if not s then
		s = Instance.new("UIScale")
		s.Name = "UIPressScale"
		s.Scale = 1
		s.Parent = btn
	end
	tween(s, TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {Scale = 0.96})
	task.delay(0.09, function()
		if s and s.Parent then
			tween(s, TweenInfo.new(0.15, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {Scale = 1})
		end
	end)
end

local function makeModeCard(modeName)
	local root = Instance.new("TextButton")
	root.AutoButtonColor = false
	root.Text = ""
	root.Size = UDim2.new(1, 0, 0, 64)
	root.BackgroundColor3 = C.CARD
	root.BackgroundTransparency = 0.15
	root.BorderSizePixel = 0
	root.Parent = ModeScroll
	Instance.new("UICorner", root).CornerRadius = UDim.new(0, 12)

	local st = Instance.new("UIStroke")
	st.Color = C.STROKE
	st.Transparency = 0.6
	st.Thickness = 1
	st.Parent = root

	local selectStroke = Instance.new("UIStroke")
	selectStroke.Color = C.GREEN
	selectStroke.Thickness = 2
	selectStroke.Enabled = false
	selectStroke.Parent = root

	-- Emoji icon
	local emoji = Instance.new("TextLabel")
	emoji.BackgroundColor3 = C.DIVIDER
	emoji.BackgroundTransparency = 0.4
	emoji.Size = UDim2.fromOffset(36, 36)
	emoji.Position = UDim2.new(0, 12, 0.5, 0)
	emoji.AnchorPoint = Vector2.new(0, 0.5)
	emoji.Text = pickEmojiMode(modeName)
	emoji.Font = Enum.Font.GothamBlack
	emoji.TextSize = 16
	emoji.TextColor3 = C.TEXT
	emoji.Parent = root
	Instance.new("UICorner", emoji).CornerRadius = UDim.new(0, 8)

	-- Asset icon overlay (hidden if no asset)
	local iconId = MODE_ICON[modeName] or ""
	if iconId ~= "" and not iconId:find("rbxassetid://") then iconId = "rbxassetid://" .. iconId end
	if iconId ~= "" then
		local img = Instance.new("ImageLabel")
		img.BackgroundTransparency = 1
		img.Size = UDim2.fromOffset(22, 22)
		img.Position = UDim2.new(0.5, 0, 0.5, 0)
		img.AnchorPoint = Vector2.new(0.5, 0.5)
		img.Image = iconId
		img.Parent = emoji
		emoji.Text = ""
	end

	local name = Instance.new("TextLabel")
	name.BackgroundTransparency = 1
	name.Position = UDim2.new(0, 58, 0, 13)
	name.Size = UDim2.new(1, -170, 0, 20)
	name.TextXAlignment = Enum.TextXAlignment.Left
	name.Text = modeName
	name.Font = Enum.Font.GothamBold
	name.TextSize = 13
	name.TextColor3 = C.TEXT
	name.Parent = root

	local statusLabel = Instance.new("TextLabel")
	statusLabel.BackgroundTransparency = 1
	statusLabel.Position = UDim2.new(0, 58, 0, 34)
	statusLabel.Size = UDim2.new(1, -170, 0, 16)
	statusLabel.TextXAlignment = Enum.TextXAlignment.Left
	statusLabel.Text = ""
	statusLabel.Font = Enum.Font.GothamBold
	statusLabel.TextSize = 10
	statusLabel.TextColor3 = C.TEXT_MUTE
	statusLabel.Parent = root

	-- Vote count badge
	local votes = Instance.new("TextLabel")
	votes.BackgroundColor3 = C.ACCENT
	votes.BackgroundTransparency = 0.75
	votes.AnchorPoint = Vector2.new(1, 0.5)
	votes.Position = UDim2.new(1, -10, 0.5, 0)
	votes.Size = UDim2.fromOffset(90, 26)
	votes.Text = fmtVotes(0)
	votes.Font = Enum.Font.GothamBold
	votes.TextSize = 11
	votes.TextColor3 = C.ACCENT_LT
	votes.Parent = root
	Instance.new("UICorner", votes).CornerRadius = UDim.new(0, 8)

	-- Hover effects
	root.MouseEnter:Connect(function()
		if selectedMode ~= modeName then
			tween(root, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {BackgroundColor3 = C.CARD_HOV, BackgroundTransparency = 0.05})
			tween(st, TweenInfo.new(0.12), {Transparency = 0.35, Color = C.STROKE_LT})
		end
	end)
	root.MouseLeave:Connect(function()
		if selectedMode ~= modeName then
			tween(root, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {BackgroundColor3 = C.CARD, BackgroundTransparency = 0.15})
			tween(st, TweenInfo.new(0.12), {Transparency = 0.6, Color = C.STROKE})
		end
	end)

	root.MouseButton1Click:Connect(function()
		if not currentVoting then return end
		pressPop(root)
		setModeSelected(modeName)
		VotingEvent:FireServer("VoteMode", modeName)
	end)

	modeCards[modeName] = {root = root, votesLabel = votes, selectStroke = selectStroke, statusLabel = statusLabel}
end

local function makeMapCard(mapName, mapImageId)
	local root = Instance.new("TextButton")
	root.AutoButtonColor = false
	root.Text = ""
	root.BackgroundColor3 = C.CARD
	root.BackgroundTransparency = 0.15
	root.BorderSizePixel = 0
	root.ClipsDescendants = true
	root.Parent = MapScroll
	Instance.new("UICorner", root).CornerRadius = UDim.new(0, 12)

	local st = Instance.new("UIStroke")
	st.Color = C.STROKE
	st.Transparency = 0.6
	st.Thickness = 1
	st.Parent = root

	local selectStroke = Instance.new("UIStroke")
	selectStroke.Color = C.GREEN
	selectStroke.Thickness = 2
	selectStroke.Enabled = false
	selectStroke.Parent = root

	-- Map thumbnail (fills left portion)
	local thumb = Instance.new("ImageLabel")
	thumb.BackgroundColor3 = Color3.fromRGB(16, 16, 28)
	thumb.BackgroundTransparency = 0
	thumb.Size = UDim2.new(1, 0, 0, 55)
	thumb.Position = UDim2.new(0, 0, 0, 0)
	thumb.ScaleType = Enum.ScaleType.Crop
	thumb.ImageTransparency = 0.08
	thumb.Image = ""
	thumb.BorderSizePixel = 0
	thumb.Parent = root

	-- Gradient overlay on thumbnail for text readability
	local thumbGrad = Instance.new("UIGradient")
	thumbGrad.Rotation = 90
	thumbGrad.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.4),
		NumberSequenceKeypoint.new(0.7, 0.1),
		NumberSequenceKeypoint.new(1, 0),
	})
	thumbGrad.Parent = thumb

	if mapImageId and tostring(mapImageId) ~= "0" and tostring(mapImageId) ~= "" then
		local id = tostring(mapImageId)
		if not id:find("rbxassetid://") then id = "rbxassetid://" .. id end
		thumb.Image = id
	end

	local mapIconId = getMapIconFromTemplate(mapName)
	if mapIconId ~= "" then
		local icon = Instance.new("ImageLabel")
		icon.BackgroundTransparency = 1
		icon.Size = UDim2.fromOffset(20, 20)
		icon.Position = UDim2.new(0, 6, 0, 6)
		icon.Image = mapIconId
		icon.ZIndex = 2
		icon.Parent = root
	end

	-- Map name
	local name = Instance.new("TextLabel")
	name.BackgroundTransparency = 1
	name.Position = UDim2.new(0, 10, 0, 58)
	name.Size = UDim2.new(1, -20, 0, 18)
	name.TextXAlignment = Enum.TextXAlignment.Left
	name.Text = mapName
	name.Font = Enum.Font.GothamBold
	name.TextSize = 12
	name.TextColor3 = C.TEXT
	name.TextTruncate = Enum.TextTruncate.AtEnd
	name.Parent = root

	-- Vote count + status row
	local bottomRow = Instance.new("Frame")
	bottomRow.BackgroundTransparency = 1
	bottomRow.Position = UDim2.new(0, 10, 0, 78)
	bottomRow.Size = UDim2.new(1, -20, 0, 20)
	bottomRow.Parent = root

	local votes = Instance.new("TextLabel")
	votes.BackgroundTransparency = 1
	votes.Size = UDim2.new(0.6, 0, 1, 0)
	votes.TextXAlignment = Enum.TextXAlignment.Left
	votes.Text = fmtVotes(0)
	votes.Font = Enum.Font.GothamBold
	votes.TextSize = 11
	votes.TextColor3 = C.ACCENT_LT
	votes.Parent = bottomRow

	local statusLabel = Instance.new("TextLabel")
	statusLabel.BackgroundTransparency = 1
	statusLabel.AnchorPoint = Vector2.new(1, 0)
	statusLabel.Position = UDim2.new(1, 0, 0, 0)
	statusLabel.Size = UDim2.new(0.4, 0, 1, 0)
	statusLabel.TextXAlignment = Enum.TextXAlignment.Right
	statusLabel.Text = ""
	statusLabel.Font = Enum.Font.GothamBold
	statusLabel.TextSize = 10
	statusLabel.TextColor3 = C.TEXT_MUTE
	statusLabel.Parent = bottomRow

	-- Hover
	root.MouseEnter:Connect(function()
		if selectedMap ~= mapName then
			tween(root, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {BackgroundColor3 = C.CARD_HOV, BackgroundTransparency = 0.05})
			tween(st, TweenInfo.new(0.12), {Transparency = 0.35, Color = C.STROKE_LT})
		end
	end)
	root.MouseLeave:Connect(function()
		if selectedMap ~= mapName then
			tween(root, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {BackgroundColor3 = C.CARD, BackgroundTransparency = 0.15})
			tween(st, TweenInfo.new(0.12), {Transparency = 0.6, Color = C.STROKE})
		end
	end)

	root.MouseButton1Click:Connect(function()
		if not currentVoting then return end
		pressPop(root)
		setMapSelected(mapName)
		VotingEvent:FireServer("VoteMap", mapName)
	end)

	mapCards[mapName] = {root = root, votesLabel = votes, selectStroke = selectStroke, statusLabel = statusLabel}
end

local function clearCards()
	for _, ch in ipairs(ModeScroll:GetChildren()) do
		if ch:IsA("TextButton") then ch:Destroy() end
	end
	for _, ch in ipairs(MapScroll:GetChildren()) do
		if ch:IsA("TextButton") then ch:Destroy() end
	end
	modeCards = {}
	mapCards = {}
	selectedMode = nil
	selectedMap = nil
	YourMode.Text = "<font color=\"#A09EB9\">Your vote:</font> —"
	YourMap.Text = "<font color=\"#A09EB9\">Your vote:</font> —"
	disconnectAll(modeHooks)
	disconnectAll(mapHooks)
end

-- ===== live vote syncing =====
local function hookModeIntValue(iv)
	if not iv or not iv:IsA("IntValue") then return end
	modeHooks[#modeHooks + 1] = iv.Changed:Connect(function()
		local pack = modeCards[iv.Name]
		if pack and pack.votesLabel then pack.votesLabel.Text = fmtVotes(iv.Value) end
	end)
	local pack = modeCards[iv.Name]
	if pack and pack.votesLabel then pack.votesLabel.Text = fmtVotes(iv.Value) end
end

local function hookMapIntValue(iv)
	if not iv or not iv:IsA("IntValue") then return end
	mapHooks[#mapHooks + 1] = iv.Changed:Connect(function()
		local pack = mapCards[iv.Name]
		if pack and pack.votesLabel then pack.votesLabel.Text = fmtVotes(iv.Value) end
	end)
	local pack = mapCards[iv.Name]
	if pack and pack.votesLabel then pack.votesLabel.Text = fmtVotes(iv.Value) end
end

local function connectVoteSync()
	disconnectAll(modeHooks)
	disconnectAll(mapHooks)

	local mf = getModeFolder()
	if mf then
		for _, iv in ipairs(mf:GetChildren()) do hookModeIntValue(iv) end
		modeHooks[#modeHooks + 1] = mf.ChildAdded:Connect(hookModeIntValue)
	end

	local vf = getMapFolder()
	if vf then
		for _, iv in ipairs(vf:GetChildren()) do hookMapIntValue(iv) end
		mapHooks[#mapHooks + 1] = vf.ChildAdded:Connect(hookMapIntValue)
	end
end

-- ===== interactions =====
Close.MouseEnter:Connect(function()
	tween(Close, TweenInfo.new(0.12), {BackgroundColor3 = C.RED, BackgroundTransparency = 0.3})
	Close.TextColor3 = C.TEXT
end)
Close.MouseLeave:Connect(function()
	tween(Close, TweenInfo.new(0.12), {BackgroundColor3 = C.CARD, BackgroundTransparency = 0.2})
	Close.TextColor3 = C.TEXT_SEC
end)

Close.MouseButton1Click:Connect(function()
	locallyHidden = true
	hideUI(true)
	Reopen.Visible = true
end)

Reopen.MouseEnter:Connect(function()
	tween(Reopen, TweenInfo.new(0.12), {BackgroundTransparency = 0})
end)
Reopen.MouseLeave:Connect(function()
	tween(Reopen, TweenInfo.new(0.12), {BackgroundTransparency = 0.05})
end)

Reopen.MouseButton1Click:Connect(function()
	locallyHidden = false
	showUI()
end)

UserInputService.InputBegan:Connect(function(input, gpe)
	if gpe then return end
	if input.KeyCode == Enum.KeyCode.Escape and Panel.Visible then
		locallyHidden = true
		hideUI(true)
	end
end)

-- ===== build from server payload =====
local function buildFromPayload(data)
	clearCards()

	local modes = (data and data.modes) or {}
	local maps = (data and data.maps) or {}

	for _, m in ipairs(modes) do
		makeModeCard(m)
	end
	rebuildModeScrollCanvas()

	for _, md in ipairs(maps) do
		if md and md.MapName then
			makeMapCard(md.MapName, md.MapImage)
		end
	end
	rebuildMapScrollCanvas()

	connectVoteSync()
end

-- ===== server event =====
VotingEvent.OnClientEvent:Connect(function(action, data)
	if action == "StartUnifiedVoting" then
		locallyHidden = false
		forecastLocked = false
		ForecastLabel.TextColor3 = C.TEXT_MUTE

		totalSeconds = (data and data.timer) or 15
		updateTimer(totalSeconds)

		refreshForecast()
		buildFromPayload(data)
		showUI()

	elseif action == "End" then
		locallyHidden = false
		Reopen.Visible = false
		hideUI(false)
		clearCards()
	end
end)

-- ===== forecast tick =====
task.spawn(function()
	while Gui and Gui.Parent do
		task.wait(0.75)
		if currentVoting and Panel.Visible and not locallyHidden and not forecastLocked then
			refreshForecast()
		end
	end
end)

-- safety reset on respawn
Player.CharacterAdded:Connect(function()
	currentVoting = false
	locallyHidden = false
	Reopen.Visible = false
	Overlay.Visible = false
	Panel.Visible = false
	Overlay.BackgroundTransparency = 1
end)
