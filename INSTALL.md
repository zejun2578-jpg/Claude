# Trade Fate Round System v3.0 - Installation Guide

## Quick Start

1. Copy the folder structure to your Roblox project
2. Configure maps and modes in `ReplicatedStorage/Modules/Config.lua`
3. Add your VFX to `ReplicatedStorage/All vfxs + models/`
4. Run the game!

---

## Folder Structure

```
ReplicatedStorage/
├── Modules/
│   ├── Config.lua                 -- All configuration (maps, modes, chaos, rewards)
│   ├── Shared/
│   │   └── RoundState.lua         -- Shared state definitions
│   ├── Util/
│   │   ├── Signal.lua             -- Custom signal implementation
│   │   └── Timer.lua              -- Timer utilities
│   ├── Server/
│   │   ├── RoundService.lua       -- Main round controller
│   │   ├── VotingService.lua      -- Voting management
│   │   ├── MapService.lua         -- Map loading (optimized)
│   │   ├── ChaosService.lua       -- Chaos events
│   │   └── RewardService.lua      -- Reward calculation
│   └── Chaos/
│       └── Earthquake.lua         -- Sample chaos event (template)
├── Remotes/                       -- Created automatically
└── All vfxs + models/             -- Your VFX folders

ServerScriptService/
└── RoundSystem.server.lua         -- Bootstrap script

StarterPlayerScripts/
├── VotingUI.client.lua            -- Voting interface
├── RoundResultUI.client.lua       -- End-of-round results
├── ChaosFX.client.lua             -- Chaos visual effects
└── RoundHUD.client.lua            -- In-game HUD

ServerStorage/
└── Game Maps/                     -- Your map templates
    ├── Arena/
    │   ├── Arena (Model)
    │   └── Spawns/
    │       ├── Spawn #1
    │       ├── Spawn #2
    │       └── ...
    ├── Volcano/
    └── ...

Workspace/
├── MapSpawn (Part)                -- Anchor point for map placement
├── Maps/                          -- Active maps go here
├── MapsInactive/                  -- Pooled maps stored here
└── RoundRuntime/                  -- Runtime objects (cleaned each round)
```

---

## Adding a New Map

### 1. Create the Map Model

In `ServerStorage/Game Maps/`, create a folder with your map name:

```
Game Maps/
└── MyNewMap/
    ├── MyNewMap (Model)           -- The actual map geometry
    └── Spawns/                    -- Spawn points folder
        ├── Spawn #1               -- Part or Model
        ├── Spawn #2
        ├── Spawn #3
        └── ...
```

### 2. Register in Config

Open `ReplicatedStorage/Modules/Config.lua` and add to `Config.Maps`:

```lua
{
    Name = "MyNewMap",
    DisplayName = "My New Map",
    Description = "An awesome new battleground!",
    Image = "rbxassetid://123456789",  -- Map preview image
    Difficulty = 2,
    MaxPlayers = 20,
    SpawnFolder = "Spawns",
},
```

### 3. Optional: Map Attributes

You can add attributes to your map model:
- `MapImage` (string): Asset ID for preview image

---

## Adding a New Chaos Event

### 1. Create the Module

Create a new file in `ReplicatedStorage/Modules/Chaos/`:

```lua
-- MyEvent.lua
local MyEvent = {}

MyEvent.Name = "MyEvent"
MyEvent.DisplayName = "My Custom Event"
MyEvent.Description = "Something crazy happens!"
MyEvent.Icon = "rbxassetid://6031068420"

MyEvent.Duration = 20       -- Seconds
MyEvent.Cooldown = 45       -- Seconds before can repeat
MyEvent.CanStack = false    -- Can multiple run at once?

function MyEvent.Start(context)
    -- context.Players, context.Workspace, context.VFXFolder
    -- context.RoundRuntime, context.SendToAll
    print("Event started!")
end

function MyEvent.Tick(dt, context)
    -- Called every frame (optional)
end

function MyEvent.Stop(context)
    -- Clean up everything
    print("Event stopped!")
end

return MyEvent
```

### 2. Register in Config

Add to `Config.ChaosEvents` array:

```lua
Config.ChaosEvents = {
    "AcidRain",
    "Earthquake",
    "MyEvent",  -- Add your event name
    -- ...
}
```

### 3. Optional: Set Weight

In `Config.ChaosSettings.EventWeights`:

```lua
EventWeights = {
    MyEvent = 1.0,  -- 1.0 = normal, 0.5 = half as likely, 2.0 = twice as likely
    -- ...
}
```

### 4. Add Client Effects (Optional)

In `StarterPlayerScripts/ChaosFX.client.lua`, add to `eventEffects`:

```lua
["MyEvent"] = function()
    -- Screen effects, atmosphere changes, etc.
    local ccCleanup = setColorCorrection({
        TintColor = Color3.fromRGB(255, 200, 200),
    }, 1)

    return { ccCleanup }  -- Return cleanup functions
end,
```

---

## Adding a New Game Mode

### 1. Register in Config

Add to `Config.Modes`:

```lua
{
    Name = "Survival",
    DisplayName = "Survival Mode",
    Description = "Last player standing wins!",
    Icon = "rbxassetid://6031068421",
    Enabled = true,
    MinPlayers = 3,
    TeamBased = false,
    NoRespawn = true,  -- Custom flag
},
```

### 2. Implement in RoundService

In `ReplicatedStorage/Modules/Server/RoundService.lua`, add mode logic:

```lua
-- Add to the Modes table or create a new function
local function ModeSurvival(rid)
    -- Your custom mode logic
end
```

---

## Configuration Reference

### Timing Settings (`Config.Timings`)

| Setting | Default | Description |
|---------|---------|-------------|
| `MinPlayers` | 2 | Minimum players to start |
| `Intermission` | 15 | Seconds between rounds |
| `VotingDuration` | 20 | Voting phase length |
| `VoteLockTime` | 3 | Lock votes in last N seconds |
| `LoadingDuration` | 5 | Map loading countdown |
| `RoundDuration` | 180 | Max round time |
| `RoundEndDisplay` | 8 | Results display time |

### Reward Settings (`Config.Rewards`)

| Setting | Default | Description |
|---------|---------|-------------|
| `ParticipationCoins` | 10 | Base reward for playing |
| `KillCoins` | 5 | Coins per kill |
| `WinnerCoins` | 50 | Winner bonus (FFA) |
| `TeamWinCoins` | 30 | Winner bonus (Teams) |
| `SurvivalBonusInterval` | 30 | Seconds per survival bonus |
| `SurvivalBonusCoins` | 5 | Coins per survival interval |
| `WinStreakBonus` | 10 | Extra per win streak |
| `MaxStreakBonus` | 50 | Cap on streak bonus |

### Chaos Settings (`Config.ChaosSettings`)

| Setting | Default | Description |
|---------|---------|-------------|
| `Enabled` | true | Enable chaos system |
| `ForecastCount` | 3 | Events shown in forecast |
| `BaseThreshold` | 100 | ChaosMeter trigger point |
| `MeterIncreaseRate` | 5 | Points per second |
| `MinTimeBetweenEvents` | 15 | Cooldown between any events |
| `MaxActiveEvents` | 2 | Max concurrent events |

---

## Connecting to DataManager

The system automatically tries to connect to your DataManager if it exists at:
`ServerScriptService/Data/Modules/DataManager`

Required functions:
- `DataManager.AddCoins(player, amount)`
- `DataManager.AddWins(player, amount)`
- `DataManager.AddKills(player, amount)`

If not found, it falls back to modifying `leaderstats` directly.

---

## Remote Events

The system creates these remotes in `ReplicatedStorage/Remotes/`:

| Remote | Type | Purpose |
|--------|------|---------|
| `VotingEvent` | RemoteEvent | Voting communication |
| `RoundEvent` | RemoteEvent | Round state updates |
| `ChaosEvent` | RemoteEvent | Chaos effects |
| `ResultEvent` | RemoteEvent | Round results |

---

## Troubleshooting

### Maps not loading
- Check that maps are in `ServerStorage/Game Maps/`
- Ensure each map has a `Spawns` folder with numbered spawns
- Verify the map name in Config matches the folder name exactly

### Chaos events not working
- Check module is in `ReplicatedStorage/Modules/Chaos/`
- Verify event name is in `Config.ChaosEvents` array
- Check server console for error messages

### Players not teleporting
- Ensure spawns are named `Spawn #1`, `Spawn #2`, etc.
- Check that spawn points are BaseParts or contain BaseParts
- Verify `MapSpawn` anchor exists in Workspace

### Voting UI not appearing
- Check that player has loaded (HasCompletedLoading attribute)
- Verify remotes are being created
- Check client console for errors

---

## Performance Tips

1. **Map Pooling**: Maps are kept in memory and moved (not destroyed/recreated)
2. **Chunked Cleanup**: Large cleanups happen over multiple frames
3. **Asset Preloading**: Maps preload textures/meshes when pooled
4. **Vote Sync**: Votes sync in batches, not per-vote

---

## Support

For issues or questions, check:
1. Server output for `[RoundService]` logs
2. Client output for `[VotingUI]`, `[ChaosFX]` logs
3. Verify all folders/files are in correct locations
