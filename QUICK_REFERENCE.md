# Trade Fate - Quick Reference Guide

## 📁 Project Structure

```
ReplicatedStorage/
├── All vfxs + models/          # Your existing VFX folder
├── Remotes/                    # Auto-created by server
│   ├── VotingEvent
│   ├── RoundEvent
│   └── ChaosEvent
└── Modules/
    ├── Config.lua              # ⚙️ Main configuration
    ├── Server/
    │   ├── RoundService.lua    # Round state machine
    │   ├── VotingService.lua   # Voting logic
    │   ├── MapService.lua      # Map loading/cleanup
    │   └── ChaosService.lua    # Chaos event manager
    ├── Util/
    │   ├── Signal.lua          # Event system
    │   ├── Cleanup.lua         # Cleanup utilities
    │   └── Timer.lua           # Timer utilities
    └── Chaos/                  # 🎲 Chaos event modules
        ├── MeteorShower.lua
        ├── FogOfWar.lua
        ├── HeavyGravity.lua
        ├── LowGravity.lua
        ├── LightningStrikes.lua
        ├── EarthquakeEvent.lua
        ├── VolcanicEruption.lua
        └── ZombieHorde.lua

ServerScriptService/
└── RoundSystem.server.lua      # 🚀 Main bootstrapper

StarterPlayer/StarterPlayerScripts/
├── VotingUI.client.lua         # 🗳️ Voting UI
└── ChaosFX.client.lua          # ✨ Screen effects

ServerStorage/
└── Maps/                       # 🗺️ Your maps
    ├── DefaultArena/
    │   └── Spawns/
    ├── CityRuins/
    │   └── Spawns/
    └── VolcanicIsland/
        └── Spawns/

Workspace/
├── MapContainer/               # Current map loads here
└── NPCContainer/               # NPCs spawn here
```

## 🎯 Common Tasks

### Add a New Map

1. Build map in Workspace
2. Create "Spawns" folder with SpawnLocation parts
3. Move to ServerStorage/Maps/
4. Edit Config.lua:

```lua
{
    Name = "DesertOasis",
    DisplayName = "Desert Oasis",
    ModelName = "DesertOasis",
    MinPlayers = 2,
    MaxPlayers = 16,
    Description = "Sandy battleground",
}
```

### Add a New Chaos Event

1. Create in ReplicatedStorage/Modules/Chaos/

```lua
local MyEvent = {
    Name = "My Event",
    Duration = 30,
    Cooldown = 60,
    CanStack = false,
    VFXFolder = "MyVFXFolder",
}

function MyEvent.Start(context)
    -- Server-side logic
end

function MyEvent.Stop(context)
    -- Cleanup
end

return MyEvent
```

2. Add to Config.lua:
```lua
Config.ChaosEvents = {
    "MeteorShower",
    "MyEvent", -- Add here
}
```

### Modify Round Timings

Edit Config.lua:
```lua
Config.Timings = {
    Intermission = 15,
    Voting = 20,
    Loading = 5,
    InRound = 120,
    RoundEnd = 10,
    Cleanup = 3,
}
```

### Change Chaos Frequency

Edit Config.lua:
```lua
Config.ChaosSettings = {
    MeterIncreaseRate = 1.5,    -- Higher = more frequent
    BaseThreshold = 100,        -- Lower = more frequent
    MaxActiveEvents = 2,        -- More simultaneous events
}
```

## 🔧 Key Configuration Values

### Player Settings
```lua
Config.Player = {
    StartingHealth = 100,
    MaxHealth = 100,
    RespawnTime = 5,
    DefaultWalkSpeed = 16,
    DefaultJumpPower = 50,
}
```

### Rewards
```lua
Config.Rewards = {
    WinnerCoins = 100,
    Top3Coins = 50,
    ParticipationCoins = 10,
    KillCoins = 5,
}
```

### Performance
```lua
Config.Performance = {
    CleanupBatchSize = 50,  -- Parts destroyed per frame
}
```

## 📡 Remote Events API

### Client → Server

**VotingEvent:**
```lua
-- Cast vote
votingEvent:FireServer({
    action = "vote",
    voteType = "map", -- or "mode"
    choice = "DefaultArena"
})

-- Request vote state
votingEvent:FireServer({action = "request"})
```

### Server → Client

**RoundEvent:**
```lua
{
    action = "stateChange",
    state = "Voting",
    roundNumber = 1,
    selectedMap = "DefaultArena",
    selectedMode = "FFA",
}

{
    action = "timerUpdate",
    timeRemaining = 45,
}

{
    action = "roundEnd",
    winner = "PlayerName",
    stats = { ... },
}
```

**ChaosEvent:**
```lua
{
    action = "start",
    eventName = "Meteor Shower",
    duration = 30,
}

{
    action = "stop",
    eventName = "Meteor Shower",
}

{
    action = "forecast",
    forecast = {"Event1", "Event2", "Event3"},
}
```

## 🎨 Chaos Event Context

When a chaos event runs, it receives a context table:

```lua
context = {
    Players = game:GetService("Players"),
    Workspace = game.Workspace,
    VFXFolder = ReplicatedStorage["All vfxs + models"],
    EventName = "Meteor Shower",
}
```

### Example Usage:
```lua
function MyEvent.Start(context)
    -- Get all players
    for _, player in ipairs(context.Players:GetPlayers()) do
        -- Do something with player
    end

    -- Access VFX
    local myVFX = context.VFXFolder:FindFirstChild("MyVFXFolder")
    if myVFX then
        local effect = myVFX.SomeEffect:Clone()
        effect.Parent = context.Workspace
    end
end
```

## 🎭 State Machine Flow

```
Intermission (15s)
    ↓ (Check 2+ players)
Voting (20s)
    ↓ (Lock at 17s, end at 20s)
Loading (5s)
    ↓ (Load map, init stats)
InRound (120s)
    ↓ (Chaos events trigger)
RoundEnd (10s)
    ↓ (Show results, award coins)
Cleanup (3s)
    ↓ (Batched destroy map)
Back to Intermission
```

## 📊 Chaos Event Types

### Visual Effects
- FogOfWar - Lighting changes
- LowGravity - Workspace.Gravity change

### Hazards
- MeteorShower - Spawns falling parts
- LightningStrikes - Area damage
- VolcanicEruption - Lava pools

### Environmental
- HeavyGravity - Physics change + player speed
- EarthquakeEvent - Continuous shake + damage

### NPCs
- ZombieHorde - Spawns hostile NPCs

## 🛠️ Debugging Commands

Add to RoundSystem.server.lua for testing:

```lua
-- Skip to voting
Players.PlayerAdded:Connect(function(player)
    player.Chatted:Connect(function(msg)
        if player.UserId == YOUR_USER_ID then
            if msg == "/vote" then
                RoundService.ChangeState("Voting")
            elseif msg == "/round" then
                RoundService.ChangeState("InRound")
            elseif msg:match("/chaos ") then
                local eventName = msg:gsub("/chaos ", "")
                ChaosService.ForceEvent(eventName)
            end
        end
    end)
end)
```

## 📝 Chaos Event Checklist

When creating a chaos event:

- [ ] Name is descriptive
- [ ] Duration is reasonable (20-60s)
- [ ] Cooldown prevents spam (≥ Duration)
- [ ] CanStack is set appropriately
- [ ] VFXFolder matches your folder name
- [ ] Start() handles all setup
- [ ] Stop() cleans up properly
- [ ] Tick() is optional, use sparingly
- [ ] Server handles gameplay (damage, physics)
- [ ] Client handles visuals (screen FX)
- [ ] Added to Config.ChaosEvents

## 🎮 Client FX Functions

Available in ChaosFX.client.lua:

```lua
-- Camera shake (instant)
cameraShake(intensity, duration)
-- Example: cameraShake(0.5, 2)

-- Screen flash
screenFlash(color, duration)
-- Example: screenFlash(Color3.fromRGB(255, 0, 0), 0.3)

-- Color distortion
screenDistortion(saturation, brightness, duration)
-- Example: screenDistortion(-0.5, -0.1, 30)

-- Continuous shake
continuousShake(intensity, eventName)

-- Burn overlay
burnScreen(intensity, eventName)
```

## 🔥 Performance Tips

✅ **DO:**
- Use batched cleanup for large objects
- Cache references (VFX folders, players)
- Use task.wait() for periodic checks
- Disconnect connections in Stop()
- Use CollectionService for tagging

❌ **DON'T:**
- Loop through workspace every frame
- Destroy 100+ parts in one frame
- Create RemoteEvents dynamically
- Spam RemoteEvents from client
- Use wait() without task.

## 🏆 Integrating with Your Systems

### Leaderboard Integration
In RoundService.lua, modify `awardCoins()`:
```lua
local leaderstats = player:FindFirstChild("leaderstats")
if leaderstats then
    local coins = leaderstats:FindFirstChild("Coins")
    if coins then
        coins.Value = coins.Value + coins
    end
end
```

### Kill Tracking
When a player eliminates another:
```lua
RoundService.RecordKill(killerPlayer.UserId, victimPlayer.UserId)
```

### Custom Teams
Modify RoundService `enterInRound()`:
```lua
if roundData.selectedMode == "Teams" then
    -- Your team assignment logic
end
```

## 📞 Support

**Console Logs:**
- `[RoundSystem]` - Main system
- `[RoundService]` - State changes
- `[VotingService]` - Voting
- `[MapService]` - Map loading
- `[ChaosService]` - Chaos events
- `[VotingUI]` - Client voting
- `[ChaosFX]` - Client effects

**Check F9 Console for errors!**

---

**Quick Start:**
1. Install files (see INSTALLATION_GUIDE.md)
2. Create 2+ maps in ServerStorage/Maps/
3. Configure Config.lua
4. Press Play!

**Files Included:**
- 4 Core Services
- 3 Utility Modules
- 7 Example Chaos Events
- 2 Client Scripts
- 1 Server Bootstrapper
- Full Documentation

Happy developing! 🎮
