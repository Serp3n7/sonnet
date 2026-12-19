# Device profile format (schema 1)

A device profile is a JSON file that teaches Sonnet how to talk to one earbud model: how to recognise it, how to connect, how to read battery, and how to switch noise control. Sonnet has no model-specific code. Everything a model needs is in its profile.

Built-in profiles live in [`assets/profiles/`](../assets/profiles) and are listed in `assets/profiles/index.json`. Users can also import a profile in the app (Settings → Supported devices → Import profile file / Paste profile JSON) to try it before it is merged.

## Example

```json
{
  "schema": 1,
  "id": "moondrop-space-travel-2-ultra",
  "brand": "Moondrop",
  "name": "Space Travel 2 Ultra",
  "status": "unverified",
  "match": { "names": ["space travel 2 ultra"] },
  "transport": { "type": "rfcomm", "uuid": "00001107-D102-11E1-9B23-00025B00A5A5" },
  "codec": { "type": "gaia_v3", "vendor": 29, "version": 1 },
  "battery": {
    "request": { "feature": 13, "command": 1, "payload": "010203" },
    "pollSeconds": 60,
    "report": { "feature": 13, "command": 1 },
    "format": "id_level_pairs",
    "ids": { "left": 1, "right": 2, "case": 3 }
  },
  "anc": {
    "modes": { "off": 0, "adaptive": 3, "transparency": 2, "deepAnc": 1 },
    "set": { "feature": 33, "command": 4, "payload": "{mode}" },
    "get": { "feature": 33, "command": 3 },
    "reports": [{ "feature": 33, "command": 3, "type": "response", "offset": 0 }]
  },
  "contributors": ["your-github-handle"],
  "notes": "How the commands were found and what is still unconfirmed."
}
```

## Fields

| Field | Required | Meaning |
|---|---|---|
| `schema` | yes | Always `1` for this format. |
| `id` | yes | Unique, lowercase, `brand-model` with dashes. It is also the file name. |
| `brand`, `name` | yes | Shown in the app. |
| `status` | yes | `unverified` (commands found but not confirmed on hardware), `community-tested` (confirmed by at least one owner) or `verified` (confirmed by maintainers). |
| `match.names` | yes | Case-insensitive substrings of the Bluetooth name. The first profile that matches the connected earbuds is used. |
| `transport` | yes | How to open the control channel. See below. |
| `codec` | yes | How messages are framed. See below. |
| `battery` | no | Omit it if the model does not report battery. |
| `anc` | no | Omit it if the model has no noise control. |
| `images` | no | Product images for the battery rings. See below. |
| `contributors`, `notes` | no | Credit, and what is still unknown. |

### transport

- RFCOMM (classic Bluetooth serial): `{ "type": "rfcomm", "uuid": "<service UUID>" }`
- BLE GATT: `{ "type": "ble", "service": "<uuid>", "write": "<characteristic uuid>", "notify": "<characteristic uuid>" }`

### codec

- `gaia_v3`: Qualcomm GAIA v3 framing, `FF | version | flags | length | vendor(2) | command(2) | payload`, big-endian, where `command = feature << 9 | type << 7 | id`. Commands and reports use `feature` and `command`. `vendor` defaults to 29 (0x001D) and `version` to 1.
- `raw`: no framing. Each command is a hex string and is sent as-is. A report matches when an incoming packet starts with `prefix`.

### Commands

| Codec | Shape |
|---|---|
| `gaia_v3` | `{ "feature": 33, "command": 4, "payload": "{mode}" }` |
| `raw` | `{ "hex": "AA0401{mode}" }` |

`payload` and `hex` are hex strings. `{mode}` is replaced with the device value of the chosen noise-control mode as one byte. `{ids}` is replaced with the battery ids found by `battery.discover`.

### Reports (incoming)

| Codec | Shape |
|---|---|
| `gaia_v3` | `{ "feature": 33, "command": 1, "type": "notification", "offset": 0 }` (`type` is `response`, `notification` or omitted for either) |
| `raw` | `{ "prefix": "AA05", "offset": 3 }` |

`offset` is the byte position of the value inside the payload (`gaia_v3`) or inside the whole packet (`raw`).

### battery

- `request`: the command to send. It is sent on connect and then every `pollSeconds` (default 60).
- `report`: which incoming message carries the levels.
- `format`:
  - `id_level_pairs`: the payload is `[id, level, id, level, …]`, and `ids` maps `left`, `right` and `case` to those ids.
  - `offsets`: `offsets` maps `left`, `right` and `case` to byte positions.

Levels are 0–100. A value of 255 or above 100 is treated as unknown.

#### Battery discovery (recommended for GAIA)

Some earbuds report which batteries they have. Moondrop earbuds do this through GAIA battery command 0. Add `discover`, and put `{ids}` in the levels request so it sends exactly the ids the earbuds reported:

```json
"battery": {
  "discover": { "request": { "feature": 13, "command": 0 }, "report": { "feature": 13, "command": 0 } },
  "request": { "feature": 13, "command": 1, "payload": "{ids}" },
  "report": { "feature": 13, "command": 1 },
  "format": "id_level_pairs",
  "ids": { "left": 1, "right": 2, "case": 3, "single": 0 }
}
```

#### Headphones

Use the `single` slot for one battery. A profile whose battery map has `single` but no `left` or `right` is shown as headphones: one ring in the app, popup and widget.

### images (optional)

Product images shown inside the battery rings instead of the drawn icons. Use one per slot: `left`, `right`, `case` or `single`.

```json
"images": {
  "left": "images/acme-buds-pro-left.png",
  "right": "images/acme-buds-pro-right.png",
  "case": "images/acme-buds-pro-case.png"
}
```

- **Built-in profiles:** add the files to `assets/profiles/images/`. Follow the guidelines in [its README](../assets/profiles/images/README.md).
- **Imported or shared profiles:** a value can also be a `data:image/png;base64,…` URI, so the whole profile stays one file. Keep each image under about 100 KB.

### anc

- `modes`: maps the app's modes `off`, `adaptive`, `transparency` and `deepAnc` to the device's values. Leave a mode out if the model doesn't have it, and its button is disabled.
- `set`: the command, with `{mode}` in its payload.
- `get` (optional): sent on connect to read the current mode.
- `reports`: incoming messages that carry the current mode at `offset`.

## How to find the commands for your buds

1. **Find the channel.** In Sonnet, open Settings → Supported devices → Help add your buds. It lists your paired earbuds with the Bluetooth service UUIDs they advertise, and can copy a starter profile. `00001107-D102-11E1-9B23-00025B00A5A5` means Qualcomm GAIA over RFCOMM.
2. **Capture the vendor app.** Turn on Developer options → Enable Bluetooth HCI snoop log, open your earbuds' official app, then:
   - let it read battery
   - switch through every noise-control mode, one at a time, noting the order
3. **Read the log.** Pull it with `adb bugreport` and open `btsnoop_hci.log` in Wireshark. Filter on `btrfcomm` or `btatt`, and match each mode change to the bytes sent.
4. **Write and test the profile.** Write it, then import it in Sonnet with Paste profile JSON. Check battery and every mode.
5. **Contribute it.** Open a pull request that adds `assets/profiles/<id>.json` and lists it in `index.json`. See [CONTRIBUTING.md](../CONTRIBUTING.md).

Only use captures from earbuds you own, and don't commit Bluetooth addresses, serial numbers or account data from logs.
