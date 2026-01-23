# Trade Fate - Round System Installation Guide

## 📋 Prerequisites

- Roblox Studio installed
- Your existing VFX folder: `ReplicatedStorage/"All vfxs + models"`
- Basic understanding of Roblox folder structure

## 🚀 Installation Steps

### Step 1: Prepare Your VFX Folder

Ensure your existing VFX folder is located at:
```
ReplicatedStorage
└── All vfxs + models/
    ├── Acid Rain/
    ├── BurnScreen/
    ├── Earthquake/
    ├── Fog of War/
    ├── Golem/
    ├── Heavy Gravity/
    ├── Lightning Strikes/
    ├── Low Gravity/
    ├── Meteor Shower/
    └── ... (all your VFX folders)
```

### Step 2: Create Folder Structure in ReplicatedStorage

Create the following folders in **ReplicatedStorage**:

```
ReplicatedStorage/
├── Modules/
│   ├── Server/
│   ├── Util/
│   └── Chaos/
└── Remotes/
```

**How to create:**
1. Right-click ReplicatedStorage
2. Insert Object → Folder
3. Name it "Modules"
4. Repeat for "Remotes"
5. Inside Modules, create folders: "Server", "Util", "Chaos"

### Step 3: Add Scripts to ReplicatedStorage

Copy the following scripts into their respective folders:

#### In `ReplicatedStorage/Modules/`:
- ✅ **Config.lua** (ModuleScript)

#### In `ReplicatedStorage/Modules/Util/`:
- ✅ **Signal.lua** (ModuleScript)
- ✅ **Cleanup.lua** (ModuleScript)
- ✅ **Timer.lua** (ModuleScript)

#### In `ReplicatedStorage/Modules/Server/`:
- ✅ **RoundService.lua** (ModuleScript)
- ✅ **VotingService.lua** (ModuleScript)
- ✅ **MapService.lua** (ModuleScript)
- ✅ **ChaosService.lua** (ModuleScript)

#### In `ReplicatedStorage/Modules/Chaos/`:
- ✅ **MeteorShower.lua** (ModuleScript)
- ✅ **FogOfWar.lua** (ModuleScript)
- ✅ **HeavyGravity.lua** (ModuleScript)
- ✅ **LowGravity.lua** (ModuleScript)
- ✅ **LightningStrikes.lua** (ModuleScript)
- ✅ **EarthquakeEvent.lua** (ModuleScript)
- ✅ **VolcanicEruption.lua** (ModuleScript)
- ✅ **ZombieHorde.lua** (ModuleScript)

**Note:** `Remotes/` folder will be auto-populated by the server script.

### Step 4: Add Server Script

In **ServerScriptService**:
- ✅ **RoundSystem.server.lua** (Script)

**How to add:**
1. Right-click ServerScriptService
2. Insert Object → Script
3. Name it "RoundSystem"
4. Paste the code

### Step 5: Add Client Scripts

In **StarterPlayer → StarterPlayerScripts**:
- ✅ **VotingUI.client.lua** (LocalScript)
- ✅ **ChaosFX.client.lua** (LocalScript)

**How to add:**
1. Navigate to StarterPlayer → StarterPlayerScripts
2. Insert Object → LocalScript
3. Name it "VotingUI" (or "ChaosFX")
4. Paste the code

### Step 6: Create Maps Folder in ServerStorage

1. Open **ServerStorage**
2. Create a folder named **"Maps"**

```
ServerStorage/
└── Maps/
    ├── DefaultArena/
    │   ├── Spawns/ (Folder with SpawnLocation parts)
    │   └── ... (map parts)
    ├── CityRuins/
    │   └── Spawns/
    └── VolcanicIsland/
        └── Spawns/
```

### Step 7: Create Your First Map

**Creating a map:**
1. Build your map in Workspace
2. Inside your map model, create a folder named **"Spawns"**
3. Add **SpawnLocation** parts inside the Spawns folder (these are where players spawn)
4. Select your entire map model
5. Move it to **ServerStorage/Maps/**
6. Name it (e.g., "DefaultArena")

**Important:** Each map MUST have a "Spawns" folder with SpawnLocation parts!

### Step 8: Create Workspace Containers

In **Workspace**, create these folders:

```
Workspace/
├── MapContainer (Folder) - Current map loads here
└── NPCContainer (Folder) - NPCs spawn here (optional)
```

**How to create:**
1. Right-click Workspace
2. Insert Object → Folder
3. Name it "MapContainer"
4. Repeat for "NPCContainer"

### Step 9: Configure Your Game

Open **ReplicatedStorage/Modules/Config.lua**

#### Add Your Maps:
```lua
Config.Maps = {
    {
        Name = "DefaultArena",
        DisplayName = "Default Arena",
        ModelName = "DefaultArena", -- Name in ServerStorage/Maps/
        MinPlayers = 2,
        MaxPlayers = 16,
        Description = "Classic battle arena",
    },
    {
        Name = "CityRuins",
        DisplayName = "City Ruins",
        ModelName = "CityRuins",
        MinPlayers = 4,
        MaxPlayers = 16,
        Description = "Urban warfare zone",
    },
    -- Add more maps here
}
```

#### Adjust Timings (Optional):
```lua
Config.Timings = {
    Intermission = 15,  -- Seconds before voting
    Voting = 20,        -- Voting duration
    VoteLockTime = 3,   -- Lock votes in last 3 seconds
    Loading = 5,        -- Map loading time
    InRound = 120,      -- Round duration (2 minutes)
    RoundEnd = 10,      -- Show results
    Cleanup = 3,        -- Cleanup time
}
```

### Step 10: Test the System

1. Click **Play** (F5) in Roblox Studio
2. Wait for the server to start
3. You should see console messages:
   ```
   [RoundSystem] Services loaded
   [ChaosService] Initialized with X chaos events
   [RoundSystem] Starting round system...
   [RoundService] Entering Intermission
   ```

4. After intermission, voting UI should appear
5. Vote for a map and mode
6. Map should load, round should start, chaos events should trigger

## 🐛 Troubleshooting

### Issue: "Maps folder not found in ServerStorage"
**Solution:** Create ServerStorage/Maps/ folder and add at least one map

### Issue: "No spawn points found in map"
**Solution:** Add a "Spawns" folder to your map with SpawnLocation parts

### Issue: "Voting UI not appearing"
**Solution:**
- Check StarterPlayerScripts has VotingUI.client.lua
- Check browser console (F9) for errors
- Voting UI auto-creates if not found

### Issue: "Chaos events not working"
**Solution:**
- Verify chaos modules are in ReplicatedStorage/Modules/Chaos/
- Check Config.ChaosEvents list matches your module names
- Check console for error messages

### Issue: "Map doesn't load"
**Solution:**
- Verify map name in Config.Maps matches ServerStorage/Maps/ model name
- Check map has Spawns folder with SpawnLocation parts

## 📝 Adding New Content

### Adding a New Map

1. **Build your map** in Workspace
2. **Add Spawns folder** with SpawnLocation parts
3. **Move to ServerStorage/Maps/**
4. **Edit Config.lua:**
```lua
{
    Name = "MyNewMap",
    DisplayName = "My New Map",
    ModelName = "MyNewMap", -- Must match folder name in ServerStorage
    MinPlayers = 2,
    MaxPlayers = 16,
    Description = "Your description here",
}
```

### Adding a New Chaos Event

1. **Create ModuleScript** in `ReplicatedStorage/Modules/Chaos/`
2. **Use this template:**
```lua
local MyEvent = {
    Name = "My Event",
    Duration = 30,
    Cooldown = 60,
    CanStack = false,
    VFXFolder = "MyVFXFolder", -- Name in "All vfxs + models"
}

function MyEvent.Start(context)
    print("[MyEvent] Starting")
    -- Your logic here
    -- context.Players - all players
    -- context.Workspace - workspace
    -- context.VFXFolder - your VFX folder
end

function MyEvent.Stop(context)
    print("[MyEvent] Stopping")
    -- Cleanup here
end

-- Optional: Called every frame
function MyEvent.Tick(dt, context)
    -- Continuous logic here
end

return MyEvent
```

3. **Add to Config.lua:**
```lua
Config.ChaosEvents = {
    "MeteorShower",
    "FogOfWar",
    "MyEvent", -- Add your event name
}
```

4. **(Optional) Add client FX** in ChaosFX.client.lua:
```lua
["My Event"] = function(action, eventName, duration)
    if action == "start" then
        screenFlash(Color3.fromRGB(255, 0, 255), 0.3)
    end
end,
```

### Adding a New Mode

1. **Edit Config.lua:**
```lua
{
    Name = "MyMode",
    DisplayName = "My Game Mode",
    MinPlayers = 2,
    MaxPlayers = 16,
    Teams = false,
    Description = "Your description",
    Enabled = true,
}
```

2. **Implement mode logic** in RoundService.lua (optional)
   - Most modes work with FFA by default
   - Teams support is stubbed, ready for expansion

## 🎮 Player Experience Flow

1. **Intermission** (15s) - Players wait for round
2. **Voting** (20s) - UI appears, players vote for map/mode
3. **Loading** (5s) - Map loads into workspace
4. **InRound** (120s) - Gameplay with chaos events
5. **RoundEnd** (10s) - Show winner, award coins
6. **Cleanup** (3s) - Gracefully remove map
7. Loop back to Intermission

## 🎨 Customizing the Voting UI

The provided UI is functional but basic. To create a custom UI:

1. **Create a ScreenGui** in StarterGui named "VotingUI"
2. **Required structure:**
```
VotingUI (ScreenGui)
└── MainFrame (Frame)
    ├── MapsFrame (Frame)
    │   └── Scroll (ScrollingFrame)
    └── ModesFrame (Frame)
        └── Scroll (ScrollingFrame)
```

3. The script will auto-populate vote buttons
4. If not found, a simple UI is auto-created

## 📊 Performance Notes

✅ **Optimized:**
- Maps cleanup in batches (50 parts/frame) - no lag spikes
- Chaos events use minimal loops
- RemoteEvents throttled
- CollectionService ready

✅ **StreamingEnabled Compatible:**
- Maps unparent before destroy
- Batched cleanup respects frame budget
- No workspace scans

## 🔧 Advanced Configuration

### Chaos Meter Settings
```lua
Config.ChaosSettings = {
    MeterIncreaseRate = 1.5,     -- Points/second
    BaseThreshold = 100,         -- Trigger at 100 points
    ThresholdVariance = 20,      -- Random ±20
    MaxActiveEvents = 2,         -- Max simultaneous events
    ForecastCount = 3,           -- Show 3 upcoming events
    MinTimeBetweenEvents = 15,   -- Min 15s between triggers
}
```

### Reward Configuration
```lua
Config.Rewards = {
    WinnerCoins = 100,
    Top3Coins = 50,
    ParticipationCoins = 10,
    KillCoins = 5,
}
```

**Note:** Coin system requires you to integrate with your currency system in RoundService.lua (line where coins are awarded).

## ✅ Verification Checklist

Before publishing your game, verify:

- [ ] At least 2 maps in ServerStorage/Maps/
- [ ] Each map has Spawns folder with SpawnLocation parts
- [ ] Config.lua maps list matches ServerStorage maps
- [ ] All chaos modules load without errors
- [ ] Voting UI appears during voting phase
- [ ] Round timer counts down correctly
- [ ] Chaos events trigger during rounds
- [ ] Map cleanup doesn't cause lag
- [ ] Winner is announced at round end
- [ ] System loops back to intermission

## 🎉 You're Done!

Your round-based chaos game system is now fully operational!

**Next Steps:**
- Create more maps
- Add custom chaos events
- Customize the UI
- Integrate with your weapon/combat system
- Add leaderboards
- Fine-tune timings and rewards

For questions or issues, check the console (F9) for error messages.

---

**System Components:**
- ✅ Round State Machine
- ✅ Voting System (with vote lock & AFK auto-vote)
- ✅ Map Loader (graceful cleanup)
- ✅ Chaos/Disaster System (with forecast)
- ✅ 7 Example Chaos Events
- ✅ Client UI & FX
- ✅ Production-ready, optimized, expandable

**Made for Trade Fate** 🎮
