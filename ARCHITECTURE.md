# Trade Fate - Round System Architecture

## Overview
Production-quality round-based chaos game system with voting, optimized map loading, and disaster events.

## System Architecture

### State Machine Flow
```
Intermission (15s)
    ↓
Voting (20s) - Players vote for Mode + Map
    ↓
Loading (5s) - Map loads, players spawn
    ↓
InRound (90-180s) - Gameplay with chaos events
    ↓
RoundEnd (10s) - Show results, award coins
    ↓
Cleanup (3s) - Graceful map cleanup
    ↓
(back to Intermission)
```

### Core Services

#### 1. RoundService (State Machine)
- **Responsibility**: Orchestrates game flow, state transitions
- **State Data**:
```lua
{
    currentState = "Intermission" | "Voting" | "Loading" | "InRound" | "RoundEnd" | "Cleanup",
    stateStartTime = tick(),
    roundNumber = 1,
    selectedMode = "FFA",
    selectedMap = "DefaultMap",
    roundTimer = 0,
    playerStats = {
        [userId] = {kills = 0, deaths = 0, survived = false}
    }
}
```

#### 2. VotingService
- **Responsibility**: Manages vote collection, validation, tallying
- **Vote Data Structure**:
```lua
{
    mapVotes = {
        [mapName] = {
            count = 0,
            voters = {[userId] = true}
        }
    },
    modeVotes = {
        [modeName] = {
            count = 0,
            voters = {[userId] = true}
        }
    },
    votingOpen = true,
    voteLocked = false, -- locks 3 seconds before end
    lastVoteTime = {[userId] = tick()} -- spam prevention
}
```
- **Features**:
  - Vote changes (re-voting)
  - Spam prevention (0.5s cooldown per player)
  - Vote lock (last 3 seconds)
  - AFK auto-vote (assigns to leader if no vote)

#### 3. MapService
- **Responsibility**: Load/unload maps with graceful cleanup
- **Map Pool Strategy**:
```lua
{
    currentMap = nil,
    mapContainer = workspace.MapContainer,
    cleanupQueue = {}, -- instances to destroy in batches
    cleanupBatchSize = 50 -- destroy 50 instances per Heartbeat
}
```
- **Graceful Cleanup Process**:
  1. Unparent map from workspace (instant visual removal)
  2. Queue all descendants for batched destruction
  3. Destroy 50 instances per Heartbeat (prevents lag spikes)
  4. Clear queue when complete

#### 4. ChaosService
- **Responsibility**: Schedule and execute chaos events
- **Chaos Scheduling**:
```lua
{
    chaosMeter = 0, -- increases over time
    chaosThreshold = 100, -- trigger event at this value
    activeEvents = {
        [eventName] = {
            module = ChaosModule,
            startTime = tick(),
            duration = 30,
            tickConnection = nil
        }
    },
    forecast = {"Meteor Shower", "Fog of War", "Lightning Strikes"}, -- preview
    cooldowns = {[eventName] = tick()}
}
```
- **Chaos Event Module Template**:
```lua
{
    Name = "EventName",
    Duration = 30,
    Cooldown = 60,
    CanStack = false,
    VFXFolder = "Meteor Shower",

    Start = function(context) end,
    Stop = function(context) end,
    Tick = function(dt, context) end -- optional
}
```

### Network Communication

#### RemoteEvents Structure
```
ReplicatedStorage/Remotes/
    ├── VotingEvent (Remote)
    │   Client → Server: {action="vote", voteType="map"|"mode", choice="MapName"}
    │   Server → Client: {action="update", mapVotes={...}, modeVotes={...}}
    │
    ├── RoundEvent (Remote)
    │   Server → Client: {
    │       action="stateChange"|"timerUpdate"|"roundEnd",
    │       state="Voting"|...,
    │       timer=15,
    │       results={winner=..., stats=...}
    │   }
    │
    └── ChaosEvent (Remote)
        Server → Client: {
            action="start"|"stop"|"forecast",
            eventName="Meteor Shower",
            duration=30,
            forecast={"...", "...", "..."}
        }
```

### Data Flow Examples

#### Voting Flow
```
1. Client clicks vote button
2. Client → VotingEvent:FireServer({action="vote", voteType="map", choice="CityArena"})
3. Server validates (spam check, voting open, valid choice)
4. Server updates vote data, removes previous vote if exists
5. Server → All Clients: VotingEvent:FireAllClients({action="update", mapVotes={...}, modeVotes={...}})
6. Client updates UI with new vote counts
7. At voting end: Server locks votes, picks winner, broadcasts final result
```

#### Chaos Event Flow
```
1. RoundService in "InRound" state
2. ChaosService chaosMeter reaches threshold
3. Server picks random event from forecast (e.g., "Meteor Shower")
4. Server calls ChaosModule:Start(context)
5. Server → All Clients: ChaosEvent:FireAllClients({action="start", eventName="Meteor Shower"})
6. Client receives, plays screen effects (flash, shake)
7. Server runs Tick(dt) every Heartbeat for server-side effects (damage, spawning)
8. After duration: Server calls ChaosModule:Stop(context)
9. Server → All Clients: ChaosEvent:FireAllClients({action="stop", eventName="Meteor Shower"})
```

### Performance Optimizations

#### Map Cleanup (Graceful)
- **Problem**: Destroying 1000+ parts in one frame = lag spike
- **Solution**:
  1. `map.Parent = nil` (instant visual removal, players see map disappear)
  2. Queue all descendants: `cleanupQueue = map:GetDescendants()`
  3. Heartbeat connection destroys 50 instances/frame
  4. Complete cleanup over ~20 frames (333ms at 60fps)

#### Chaos Event Throttling
- Events have cooldowns (prevent same event spamming)
- Server-authoritative (clients can't trigger chaos)
- Tick functions use deltaTime, not every frame

#### Vote Spam Prevention
- Per-player cooldown (0.5s between votes)
- Server validates all votes, ignores invalid requests
- Vote lock prevents last-second exploits

## Extra Features Included

### 1. Chaos Forecast
- At round start, server picks 3 random chaos events
- Broadcasts to clients for UI preview
- During round, server picks from these 3

### 2. Graceful Cleanup
- Implemented in MapService
- Batched destruction via Heartbeat

### 3. Vote Lock
- Last 3 seconds of voting, votes are locked
- Prevents last-millisecond vote changes

## Folder Structure
```
ReplicatedStorage/
├── Remotes/
│   ├── VotingEvent (RemoteEvent)
│   ├── RoundEvent (RemoteEvent)
│   └── ChaosEvent (RemoteEvent)
├── Modules/
│   ├── Config.lua
│   ├── Util/
│   │   ├── Signal.lua
│   │   ├── Cleanup.lua
│   │   └── Timer.lua
│   ├── Server/ (require from server only)
│   │   ├── RoundService.lua
│   │   ├── VotingService.lua
│   │   ├── MapService.lua
│   │   └── ChaosService.lua
│   └── Chaos/ (chaos event modules)
│       ├── MeteorShower.lua
│       ├── FogOfWar.lua
│       ├── HeavyGravity.lua
│       └── ... (add more)
└── All vfxs + models/ (your existing VFX)

ServerScriptService/
└── RoundSystem.server.lua

StarterPlayer/StarterPlayerScripts/
├── VotingUI.client.lua
└── ChaosFX.client.lua

Workspace/
├── MapContainer (Folder)
└── NPCContainer (Folder, optional)

ServerStorage/
└── Maps/ (your map models)
    ├── CityArena
    │   ├── Spawns (Folder of SpawnLocation parts)
    │   └── ... (map geometry)
    └── ...
```

## Extensibility

### Adding a New Map
1. Create map model in ServerStorage/Maps/
2. Add "Spawns" folder with SpawnLocation parts
3. Add to Config.lua:
```lua
Maps = {
    {Name = "CityArena", Model = "CityArena", MinPlayers = 2}
}
```

### Adding a New Chaos Event
1. Create module in ReplicatedStorage/Modules/Chaos/
2. Follow template:
```lua
return {
    Name = "MyEvent",
    Duration = 30,
    Cooldown = 60,
    CanStack = false,
    VFXFolder = "MyVFXFolder",
    Start = function(context) end,
    Stop = function(context) end,
}
```
3. Add to Config.lua:
```lua
ChaosEvents = {"MeteorShower", "FogOfWar", "MyEvent"}
```

### Adding a New Mode
1. Add to Config.lua:
```lua
Modes = {
    {Name = "FFA", MinPlayers = 2, Teams = false},
    {Name = "Teams", MinPlayers = 4, Teams = true}
}
```
2. Implement team logic in RoundService (stub provided)

## Next Steps
1. Implement all modules (Config, Utils, Services)
2. Create example chaos events
3. Implement server bootstrapper
4. Implement client scripts
5. Create installation guide
