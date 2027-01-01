# API

Call the methods from scenes and QuickApps:

```lua
fibaro.call(ID, "method", ...)
```

`ID` is shown at the bottom of the **Settings** tab. Every method except `refreshStatus`, `getState`, `subscribe` and `unsubscribe` accepts a robot name or ID as an extra last argument. Without it, the robot selected in the UI is used. To pass the robot, fill in all earlier arguments, for example `fibaro.call(ID, "cleanRooms", "Kitchen", 1, "Upstairs")`.

## Control

| Method | Arguments | Notes |
|---|---|---|
| `start` | | Cleans the whole home with the selected settings, or resumes when paused |
| `pause`, `resume`, `stop`, `dock` | | |
| `findRobot` | | The robot plays a sound |
| `cleanRooms` | rooms, passes | `"Kitchen,Living room"` or `"16,17"`. Passes 1-3, optional |
| `runRoutine` | name | A routine from the Roborock app |
| `cleanZone` | x1, y1, x2, y2, passes | Millimetres. The dock is at about 25500, 25500 |
| `goTo` | x, y | Same coordinates |
| `emptyDustbin`, `washMop` | | Requires a dock with the function |
| `startDrying`, `stopDrying` | | |

## Settings

The first five apply from the next start.

| Method | Values |
|---|---|
| `setMode` | `both`, `vacuum`, `mop` |
| `setFanSpeed` | `quiet`, `balanced`, `turbo`, `max`, `maxplus` |
| `setWaterLevel` | `low`, `medium`, `high`, or 1-30 on models with stepless water control |
| `setRoute` | `fast`, `standard`, `deep`, `deepplus` |
| `setPasses` | 1-3 |
| `setVolume` | 0-100 |
| `setChildLock` | `true`, `false` |
| `resetConsumable` | `main_brush`, `side_brush`, `filter`, `sensor`. **Cannot be undone** |

Not every model supports every value. The robot then refuses the command and the QuickApp shows a message.

## Advanced

| Method | Arguments | Notes |
|---|---|---|
| `command` | method, JSON parameters | Sends any Roborock command. The answer arrives as the event `reply` |
| `refreshStatus` | | Reads everything again |

## State

The QuickApp variable `state` always holds the current state as JSON:

```json
{
  "version": "1.0.1", "connected": true, "demo": false, "selected": "Downstairs",
  "robots": [{
    "id": "...", "name": "Downstairs", "model": "roborock.vacuum.xxx", "online": true,
    "activity": "cleaning", "state": 18, "cleaning": true, "docked": false,
    "battery": 84, "room": "Kitchen", "area": 12.5, "minutes": 14, "progress": 40,
    "drying": false, "error": 0, "dockError": 0,
    "rooms": [{ "id": 16, "name": "Kitchen" }], "routines": ["After dinner"],
    "maintenance": { "main_brush": 61, "side_brush": 31, "filter": 67, "sensor": 15 }
  }]
}
```

Fields without a value are left out. `activity` is one of: `connecting`, `offline`, `ready`, `starting`, `cleaning`, `mopping`, `mapping`, `paused`, `returning`, `gowash`, `washing`, `emptying`, `attaching`, `drying`, `charging`, `charged`, `chargeerr`, `error`, `updating`, `goto`, `remote`, `locked`, `off`, `other`.

To receive it once, call `getState` with your own ID and method name. Your method is called with the JSON text.

## Events

### For QuickApps

```lua
fibaro.call(ID, "subscribe", self.id, "onRoborock")

function QuickApp:onRoborock(event, text)
  local data = json.decode(text)
end
```

| Event | Data |
|---|---|
| `state` | The full state, on every change |
| `started`, `finished`, `paused`, `problem`, `lowbattery` | The robot, with the same fields as in `robots` |
| `result` | `command`, `ok`, `error`, `text`, `robot`: the outcome of a command |
| `reply` | `command`, `result`, `robot`: the answer to `command` |

Subscriptions survive restarts. Stop with `fibaro.call(ID, "unsubscribe", self.id)`.

### For scenes

Custom events: `Roborock_started`, `Roborock_finished`, `Roborock_paused`, `Roborock_problem`, `Roborock_lowbattery`. They are created on first use and can be switched off under **Settings**. They do not say which robot caused them: read `state` for that.
