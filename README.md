# Sonnet

A community-led companion app for true wireless earbuds. It shows battery for left, right and case, switches noise control, has a home screen widget, and shows a connect popup when your earbuds connect, even when the app is closed.

Sonnet has no brand-specific code. Each earbud model is supported by a **device profile**, a small JSON file written and tested by people who own that model.

- Built-in profiles: [`assets/profiles/`](assets/profiles)
- Profile format and how to capture commands: [docs/PROFILE_FORMAT.md](docs/PROFILE_FORMAT.md)
- Adding your earbuds: [CONTRIBUTING.md](CONTRIBUTING.md)

## Status

| Model | Profile status |
|---|---|
| Moondrop Space Travel 2 Ultra | Unverified. Protocol recovered statically and waiting for a hardware test |

## Stack

- **Flutter (`lib/`):** UI (Cupertino with a liquid-glass style), profile validation, and the catalog and import screens
- **Kotlin (`android/app/src/main/kotlin/…`):**
  - `DeviceClient`: runs profiles over RFCOMM or BLE GATT, with GAIA v3 or raw framing
  - `ConnectReceiver`: reacts when earbuds with a profile connect or disconnect
  - `ConnectionService`: holds the control link only while earbuds are connected (main process, no UI)
  - `PopupService`: the connect popup, in its own short-lived `:popup` process that ends when the sheet closes, with a notification fallback
  - `BatteryAncWidget`: the home screen widget
- Android 13 or later

## Build

```sh
flutter test            # validates every built-in profile
flutter build apk --release
```

The test popup on an emulator (debug builds only):

```sh
adb shell am broadcast -a dev.tws.tws_companion.DEBUG_CONNECT -n dev.tws.tws_companion/.ConnectReceiver
```

Icons use the icon font from the Moondrop app (`assets/fonts/MoondropIcons.ttf`). Replace it before any public release.
