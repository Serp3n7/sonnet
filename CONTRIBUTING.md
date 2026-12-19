# Contributing to Sonnet

Sonnet is community-led. Support for each earbud model comes from a device profile, a small JSON file that someone who owns those earbuds writes and tests. The app has no brand-specific code.

## Add support for your earbuds

1. Read [docs/PROFILE_FORMAT.md](docs/PROFILE_FORMAT.md). It explains the format and how to capture your earbuds' commands.
2. In the app, open Settings → Supported devices → Help add your buds to see your earbuds' Bluetooth services and copy a starter profile.
3. Fill in the commands, then use Paste profile JSON in the app to test it on your earbuds:
   - battery for left, right and case
   - every noise-control mode
   - the connect popup, by turning the earbuds off and on
4. Open a pull request that:
   - adds `assets/profiles/<id>.json`, where the file name equals `id`
   - adds the file name to `profiles` in `assets/profiles/index.json`, and removes the model from `wanted` if it is listed
   - sets `status` to `community-tested` only if you confirmed it on your own earbuds. Otherwise use `unverified`
   - adds yourself to `contributors`

## Pull request checklist

- [ ] The JSON is valid, and the app accepts it in Paste profile JSON with no errors
- [ ] `match.names` is specific enough not to catch other models
- [ ] `notes` says how the commands were found and what is still unknown
- [ ] No Bluetooth addresses, serial numbers, account tokens or personal data in the profile or the PR

## Ground rules

- Only reverse-engineer earbuds you own, for interoperability.
- Don't copy vendor SDK code or firmware into this repository. A profile only describes the commands.
- A profile that could harm hardware, such as a firmware update or a factory reset, will not be merged. Battery and noise control are in scope.

## Code changes

The app is Flutter (`lib/`). Native Android code (`android/app/src/main/kotlin/…`) handles Bluetooth, the connect popup and the home screen widget. Run `flutter analyze` before opening a pull request.
