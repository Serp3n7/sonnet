import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart';

import '../profiles/profile_repository.dart';
import '../device/device_controller.dart';
import '../theme.dart';
import '../widgets/glass.dart';
import 'profiles_pages.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({
    super.key,
    required this.controller,
    required this.repo,
    required this.appearance,
    required this.glass,
  });
  final DeviceController controller;
  final ProfileRepository repo;
  final AppearanceController appearance;
  final GlassController glass;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage>
    with WidgetsBindingObserver {
  DeviceController get c => widget.controller;
  bool overlay = false;
  String? popupResult;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    final ok = await c.hasOverlayPermission();
    if (mounted) setState(() => overlay = ok);
  }

  Future<void> _testPopup() async {
    final r = await c.previewPopup();
    if (mounted) setState(() => popupResult = r);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([c, widget.repo]),
      builder: (context, _) => GlassPage(
        title: 'Settings',
        children: [
          GlassSection(
            header: 'Devices',
            children: [
              GlassRow(
                icon: MdIcons.headphones,
                tile: CupertinoColors.systemBlue.resolveFrom(context),
                title: 'Supported devices',
                trailing: Text(
                  '${widget.repo.all.length}',
                  style: TextStyle(
                    fontSize: 17,
                    color: Palette.text2(context),
                    fontFeatures: tabular,
                  ),
                ),
                chevron: true,
                onTap: () => Navigator.of(context).push(
                  CupertinoPageRoute<void>(
                    builder: (_) => SupportedDevicesPage(repo: widget.repo),
                  ),
                ),
              ),
              GlassRow(
                icon: MdIcons.community,
                tile: CupertinoColors.systemTeal.resolveFrom(context),
                title: 'Add your buds',
                chevron: true,
                onTap: () => Navigator.of(context).push(
                  CupertinoPageRoute<void>(
                    builder: (_) => HelpAddPage(repo: widget.repo),
                  ),
                ),
              ),
              if (kDebugMode) // demo mode is a development aid, not in release builds
                GlassRow(
                  icon: MdIcons.earbuds,
                  tile: CupertinoColors.systemIndigo.resolveFrom(context),
                  title: 'Demo mode',
                  trailing: CupertinoSwitch(
                    value: c.demo,
                    onChanged: c.setDemo,
                  ),
                  onTap: () => c.setDemo(!c.demo),
                ),
            ],
          ),
          GlassSection(
            header: 'Connect popup',
            footer:
                popupResult ??
                (kDebugMode
                    ? 'Shows battery over other apps when your earbuds connect, even when Sonnet is closed. Test popup shows it now with the current data.'
                    : 'Shows battery over other apps when your earbuds connect, even when Sonnet is closed.'),
            children: [
              GlassRow(
                icon: MdIcons.popup,
                tile: CupertinoColors.systemGreen.resolveFrom(context),
                title: 'Display over other apps',
                trailing: Text(
                  overlay ? 'Allowed' : 'Off',
                  style: TextStyle(fontSize: 17, color: Palette.text2(context)),
                ),
                chevron: true,
                onTap: c.requestOverlayPermission,
              ),
              GlassRow(
                icon: MdIcons.ancOn,
                tile: CupertinoColors.systemBlue.resolveFrom(context),
                title: 'Add noise control widget',
                titleColor: Palette.blue(context),
                onTap: () async {
                  final ok = await c.requestPinWidget(anc: true);
                  if (!ok && mounted) {
                    setState(
                      () => popupResult = 'Your launcher can’t add widgets from apps. Long-press the home screen and add Sonnet from Widgets.',
                    );
                  }
                },
              ),
              GlassRow(
                icon: MdIcons.add,
                tile: CupertinoColors.systemIndigo.resolveFrom(context),
                title: 'Add battery widget',
                titleColor: Palette.blue(context),
                onTap: () async {
                  final ok = await c.requestPinWidget();
                  if (!ok && mounted) {
                    setState(
                      () => popupResult = 'Your launcher can’t add widgets from apps. Long-press the home screen and add Sonnet from Widgets.',
                    );
                  }
                },
              ),
              if (kDebugMode) // development aid only, not in release builds
                GlassRow(
                  icon: MdIcons.play,
                  tile: CupertinoColors.systemOrange.resolveFrom(context),
                  title: 'Test popup',
                  titleColor: Palette.blue(context),
                  onTap: _testPopup,
                ),
            ],
          ),
          GlassSection(
            header: 'Appearance',
            footer: 'System follows your phone’s light and dark setting. The home screen widget always follows the phone.',
            padding: const EdgeInsets.all(12),
            children: [
              ValueListenableBuilder<Appearance>(
                valueListenable: widget.appearance,
                builder: (context, mode, _) => SizedBox(
                  width: double.infinity,
                  child: CupertinoSlidingSegmentedControl<Appearance>(
                    groupValue: mode,
                    onValueChanged: (a) {
                      if (a != null) widget.appearance.set(a);
                    },
                    children: {
                      for (final a in Appearance.values)
                        a: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Text(
                            a.label,
                            style: const TextStyle(fontSize: 15),
                          ),
                        ),
                    },
                  ),
                ),
              ),
            ],
          ),
          ValueListenableBuilder<bool>(
            valueListenable: widget.glass,
            builder: (context, on, _) => GlassSection(
              header: 'Effects',
              footer: widget.glass.isOldAndroid
                  ? 'Off by default on Android 12 and older, where blur effects use more battery and can stutter. Turn it on if your phone keeps up.'
                  : 'Turn off for solid surfaces: less transparency and a little less battery use.',
              children: [
                GlassRow(
                  icon: MdIcons.theme,
                  tile: CupertinoColors.systemPurple.resolveFrom(context),
                  title: 'Liquid glass',
                  trailing: CupertinoSwitch(
                    value: on,
                    onChanged: widget.glass.set,
                  ),
                  onTap: () => widget.glass.set(!on),
                ),
              ],
            ),
          ),
          GlassSection(
            header: 'About',
            children: [
              GlassRow(
                icon: MdIcons.about,
                tile: CupertinoColors.systemGrey.resolveFrom(context),
                title: 'Version',
                trailing: Text(
                  '1.0.0',
                  style: TextStyle(fontSize: 17, color: Palette.text2(context)),
                ),
              ),
              GlassRow(
                icon: MdIcons.bluetooth,
                tile: CupertinoColors.systemBlue.resolveFrom(context),
                title: 'Device support',
                trailing: Text(
                  'Community profiles',
                  style: TextStyle(fontSize: 15, color: Palette.text2(context)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
