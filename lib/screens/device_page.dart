import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart';

import '../device/device_controller.dart';
import '../profiles/device_profile.dart';
import '../profiles/profile_repository.dart';
import '../theme.dart';
import '../widgets/battery_ring.dart';
import '../widgets/glass.dart';

class DevicePage extends StatefulWidget {
  const DevicePage({super.key, required this.controller, required this.repo});
  final DeviceController controller;
  final ProfileRepository repo;

  @override
  State<DevicePage> createState() => _DevicePageState();
}

class _DevicePageState extends State<DevicePage> with WidgetsBindingObserver {
  DeviceController get c => widget.controller;

  /// Profile driving the connected earbuds; null in demo mode, where every mode is available.
  DeviceProfile? get profile => c.demo ? null : widget.repo.byId(c.profileId);

  /// Model whose images the battery rings show; demo previews the first built-in model.
  DeviceProfile? get shownProfile =>
      c.demo ? widget.repo.demoProfile : widget.repo.byId(c.profileId);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// The home screen widget can change the ANC mode while the app is in the background.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) c.load();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([c, widget.repo]),
      builder: (context, _) => GlassPage(
        title: 'Sonnet',
        subtitle: 'Battery and noise control for your earbuds',
        children: [_connection(context), _battery(context), _noise(context)],
      ),
    );
  }

  Widget _connection(BuildContext context) {
    final title = c.demo
        ? 'Demo earbuds'
        : (c.connected ? c.deviceName ?? 'Earbuds' : 'No earbuds connected');
    final sub = c.demo
        ? 'Battery and noise control are simulated'
        : (c.connected
              ? (profile != null
                    ? 'Connected · ${profile!.statusLabel} profile'
                    : 'Connected')
              : 'Turn on your earbuds to connect');
    return GlassSection(
      footer: c.scanStatus.isEmpty ? null : c.scanStatus,
      children: [
        GlassRow(
          leading: _Led(on: c.hasDevice),
          title: title,
          subtitle: sub,
        ),
        GlassRow(
          icon: MdIcons.find,
          tile: CupertinoColors.systemBlue.resolveFrom(context),
          title: c.scanning ? 'Scanning…' : 'Find nearby earbuds',
          titleColor: Palette.blue(context),
          trailing: c.scanning ? const CupertinoActivityIndicator() : null,
          onTap: c.scanning ? null : c.startScan,
        ),
      ],
    );
  }

  Widget _battery(BuildContext context) => GlassSection(
    header: 'Battery',
    trailing: c.demo
        ? 'Demo data'
        : (c.connected ? null : 'Waiting for device'),
    padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 8),
    children: [
      BatteryRow(
        profile: shownProfile,
        left: c.left,
        right: c.right,
        box: c.box,
        single: c.single,
      ),
    ],
  );

  Widget _noise(BuildContext context) => GlassSection(
    header: 'Noise control',
    footer: c.demo
        ? 'Demo mode · noise control changes are previews'
        : 'Connect supported earbuds to change noise control',
    padding: const EdgeInsets.fromLTRB(8, 20, 8, 16),
    children: [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final m in AncMode.values)
            Expanded(
              child: _AncButton(
                mode: m,
                // No earbuds: greyed out, and no mode shown as current.
                selected: c.hasDevice && c.anc == m,
                enabled:
                    c.hasDevice &&
                    (profile == null || profile!.ancModes.contains(m.name)),
                onTap: () => _pickAnc(m),
              ),
            ),
        ],
      ),
    ],
  );

  Future<void> _pickAnc(AncMode m) async {
    final ok = await c.setAnc(m);
    if (!ok && mounted) {
      showCupertinoDialog<void>(
        context: context,
        builder: (ctx) => CupertinoAlertDialog(
          title: const Text('No earbuds connected'),
          content: const Text(
            kDebugMode
                ? 'Connect your earbuds or turn on demo mode in Settings to change noise control.'
                : 'Connect your earbuds to change noise control.',
          ),
          actions: [
            CupertinoDialogAction(
              isDefaultAction: true,
              onPressed: () => Navigator.pop(ctx),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    }
  }
}

/// The charging case LED: amber when earbuds (or the demo) are present.
class _Led extends StatelessWidget {
  const _Led({required this.on});
  final bool on;
  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: const Duration(milliseconds: 180),
    width: 10,
    height: 10,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: on ? Palette.led : Palette.ledOff,
    ),
  );
}

/// Glass lens per mode, like AirPods noise control; the selected one fills with system blue.
class _AncButton extends StatelessWidget {
  const _AncButton({
    required this.mode,
    required this.selected,
    required this.onTap,
    this.enabled = true,
  });
  final AncMode mode;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  static const icons = {
    AncMode.off: MdIcons.ancOff,
    AncMode.adaptive: MdIcons.ancAdaptive,
    AncMode.transparency: MdIcons.ancTransparency,
    AncMode.deepAnc: MdIcons.ancOn,
  };

  @override
  Widget build(BuildContext context) {
    final blue = Palette.blue(context);
    return Semantics(
      button: true,
      selected: selected,
      label: mode.label,
      enabled: enabled,
      child: GestureDetector(
        onTap: enabled ? onTap : null,
        behavior: HitTestBehavior.opaque,
        child: Opacity(
          // A mode the earbuds' profile doesn't list.
          opacity: enabled ? 1 : 0.35,
          child: Column(
            children: [
              SizedBox.square(
                dimension: 58,
                child: Glass(
                  shape: BoxShape.circle,
                  blur: 0, // the card behind is already blurred; skip a pass per button
                  tint: selected ? blue.withValues(alpha: 0.92) : null,
                  child: Center(
                    child: Icon(
                      icons[mode],
                      size: 28,
                      color: selected
                          ? CupertinoColors.white
                          : Palette.text(context),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                mode.label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  color: selected
                      ? Palette.text(context)
                      : Palette.text2(context),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
