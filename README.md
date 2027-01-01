# Roborock for Fibaro HC3

A QuickApp that brings Roborock robot vacuums to Fibaro Home Center 3 (and Yubii Home): guided sign-in, a graphical dashboard, six languages, child devices, and an API for scenes and other QuickApps.

<p align="center">
  <img src="docs/screenshots/4-cleaning.png" width="30%" alt="Dashboard while cleaning">
  <img src="docs/screenshots/5-rooms.png" width="30%" alt="Room selection and cleaning settings">
  <img src="docs/screenshots/6-care.png" width="30%" alt="Maintenance status">
</p>

> [!IMPORTANT]
> **This version has not been tested with a real robot yet.** It was developed with a simulated robot. If you own a Roborock, please try it and [report how it went](../../issues). See [Test status](#test-status).

## Features

- **Guided sign-in.** Pick your e-mail from a list, receive a code, enter it on the built-in keypad. The region is found automatically.
- **Dashboard.** Battery, activity, current room, area, time and progress in one card.
- **Cleaning.** Whole home or selected rooms, with mode, suction, water, route and number of passes.
- **Routines** from the Roborock app.
- **Dock.** Empty the dustbin, wash the mop, start and stop drying.
- **Maintenance.** Remaining life of brushes, filter and sensors, and lifetime totals.
- **Several robots** on one account.
- **Languages.** English, Danish, Swedish, Norwegian, German and Polish.
- **Automation.** Child devices, scene events, and an [API](docs/API.md).
- **Demo mode.** Try everything without a robot or an account.

## Installation

You need a Home Center 3 with internet access, and a robot that is already set up in the **Roborock** app (not Mi Home).

1. Download `Roborock-HC3-v1.0.3.fqa` from [Releases](../../releases/latest).
2. In the HC3 web interface, open **Settings → Devices → Add device → Other device → Upload file** and choose the file.
3. Open the new *Roborock* device and choose your language.
4. Choose the e-mail address you use in the Roborock app and press **Send me a code**. The list contains the addresses of your HC3 users. If yours is missing, enter it in the QuickApp variable `email` and save.
5. Enter the code from the e-mail on the keypad.

Your robots appear when sign-in is complete. No robot? Press **Try the demo**.

<p align="center">
  <img src="docs/screenshots/1-welcome.png" width="30%" alt="Step 1: choose language and e-mail">
  <img src="docs/screenshots/2-code.png" width="30%" alt="Step 2: enter the code">
  <img src="docs/screenshots/3-ready.png" width="30%" alt="Dashboard after sign-in">
</p>

<p align="center">
  <img src="docs/screenshots/7-settings.png" width="30%" alt="Settings">
  <img src="docs/screenshots/8-german.png" width="30%" alt="Dashboard in German">
</p>

*Screenshots show demo mode in the flua emulator. Details may look slightly different on HC3.*

## Child devices

Created for each robot. Choose which ones you want under **Settings → Devices in HC3**.

| Device | Type | Value |
|---|---|---|
| Start/stop switch | `binarySwitch` | On while working. Turning it on starts cleaning, turning it off sends the robot to the dock |
| Battery | `multilevelSensor` | % |
| Problem | `binarySensor` | True when the robot or dock reports an error |
| Maintenance | `multilevelSensor` | Remaining life of the most worn part, in % |

## Scenes and other QuickApps

```lua
fibaro.call(123, "cleanRooms", "Kitchen,Living room", 1)   -- 123 = ID of the Roborock device
fibaro.call(123, "runRoutine", "After dinner")
fibaro.call(123, "dock")
```

Scenes can be triggered by `Roborock_started`, `Roborock_finished`, `Roborock_paused`, `Roborock_problem` and `Roborock_lowbattery`. The full list of methods, events and state fields is in **[docs/API.md](docs/API.md)**, with ready-made scripts in **[examples/](examples/)**.

## Test status

| Part | Status |
|---|---|
| Dashboard, child devices and API | Exercised on an HC3 (firmware 5.222.51) with the simulated robot |
| Encryption, message format, sign-in sequence and commands | Automated tests against a simulated Roborock cloud |
| Roborock's server | Reached from an HC3. An unknown account is correctly refused |
| Sign-in with a real account | **Not tested** |
| MQTT connection from HC3 and control of a real robot | **Not tested** |

### Models

The QuickApp speaks Roborock's "1.0" protocol, used by most of its robot vacuums. No model has been confirmed yet.

Not supported: newer Q-series models with another protocol, Dyad, Zeo, and robots connected to Mi Home.

## Limitations

- All communication goes through the Roborock cloud. There is no local control.
- There is no map.
- Status is polled: every 15 seconds while cleaning, every 1.5 to 3 minutes when idle or docked.

## Troubleshooting

| Problem | Solution |
|---|---|
| Cards appear as HTML text | In the device's **Advanced** tab, switch off *Use the new views in mobile application* |
| "No Roborock account with this e-mail" | Check the address. Sign-in with Mi Home accounts does not work |
| "Accept the user agreement first" | Open the Roborock app and accept the agreement, then try again |
| "Too many codes requested" | Roborock limits requests. Wait before trying again |
| Region problems | Choose the region by hand on the welcome page |
| Robot is offline | Check it in the Roborock app. The QuickApp reconnects by itself |

When you report a problem, include the robot model, HC3 firmware and log lines. **Never share your sign-in code**, and remove e-mail addresses from logs.

## Privacy and security

- Your e-mail address and sign-in code are sent only to Roborock.
- The session is kept in the QuickApp's hidden internal storage, not in global variables. **Sign out** clears it. HC3 backups may contain it.
- Connections are encrypted and restricted to `roborock.com` hosts.
- The public `state` variable contains robot and room names, but no keys.

## Development

Requires [flua](https://github.com/jangabrielsson/flua), an offline QuickApp emulator.

```bash
flua --api local --ui 8090 main.lua   # run it and open http://127.0.0.1:8090
tests/run.sh                          # run the tests
./build.sh                            # test and package the .fqa
```

| File | Responsibility |
|---|---|
| `main.lua` | Start-up, UI rows, wiring |
| `src/rr_mqtt.lua` | MQTT connection, message format, commands and replies |
| `src/rr_cloud.lua` | Sign-in, region, signed calls, rooms and routines |
| `src/rr_crypto.lua` | MD5, SHA-256, HMAC, AES, CRC |
| `src/rr_robot.lua` | Status and commands for one robot |
| `src/rr_onboarding.lua` | Sign-in guide |
| `src/rr_view.lua` | Sends pages to HC3 in the right order |
| `src/rr_ui.lua`, `src/rr_art.lua` | Pages and SVG cards |
| `src/rr_i18n.lua` | Translations |
| `src/rr_children.lua`, `src/rr_api.lua` | Child devices, public API |
| `src/rr_demo.lua` | Simulated robot |

To add a language, add a column in `src/rr_i18n.lua`. Corrections to the existing translations are welcome.

## Credits

The protocol was understood with help from the [Home Assistant Roborock integration](https://www.home-assistant.io/integrations/roborock/) and [python-roborock](https://github.com/Python-roborock/python-roborock).

## License

[PolyForm Noncommercial 1.0.0](LICENSE.md): free for noncommercial use.

This is an independent project. It is not affiliated with or endorsed by Roborock or Fibaro. Product names belong to their owners.
