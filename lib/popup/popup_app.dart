import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:home_widget/home_widget.dart';

import '../theme.dart';
import '../widgets/battery_ring.dart';
import '../widgets/glass.dart';
import '../profiles/device_profile.dart';
import '../profiles/profile_repository.dart';

/// Connect popup, rendered by a separate Flutter engine that the native
/// PopupService attaches to a full-screen overlay window when the earbuds connect.
class PopupApp extends StatelessWidget {
  const PopupApp({
    super.key,
    this.appearance = Appearance.system,
    this.glass = true,
  });

  /// The choice from Settings → Appearance; system follows the phone.
  final Appearance appearance;

  /// Settings → Liquid glass; off draws solid surfaces.
  final bool glass;

  @override
  Widget build(BuildContext context) => CupertinoApp(
    debugShowCheckedModeBanner: false,
    color: const Color(0x00000000),
    theme: CupertinoThemeData(brightness: appearance.brightness),
    builder: (context, child) =>
        GlassScope(notifier: ValueNotifier(glass), child: child!),
    home: const _PopupSheet(),
  );
}

class _PopupSheet extends StatefulWidget {
  const _PopupSheet();
  @override
  State<_PopupSheet> createState() => _PopupSheetState();
}

class _PopupSheetState extends State<_PopupSheet>
    with SingleTickerProviderStateMixin {
  static const _channel = MethodChannel('tws/popup');
  late final AnimationController _in = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  )..forward();

  String name = 'Earbuds';
  int? left, right, box, single;
  DeviceProfile? profile;
  final _repo = ProfileRepository();

  @override
  void initState() {
    super.initState();
    _channel.setMethodCallHandler((call) async {
      // The popup runs in its own process, where SharedPreferences are cached; new levels
      // arrive with the refresh call instead of being re-read from storage.
      if (call.method == 'refresh' && call.arguments is Map) {
        _apply(call.arguments as Map);
      }
    });
    _load();
  }

  @override
  void dispose() {
    _in.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    int? v(int? x) => x == null || x < 0 ? null : x;
    final n = await HomeWidget.getWidgetData<String>('name');
    final l = await HomeWidget.getWidgetData<int>('left');
    final r = await HomeWidget.getWidgetData<int>('right');
    final cs = await HomeWidget.getWidgetData<int>('case');
    final sg = await HomeWidget.getWidgetData<int>('single');
    final demo = await HomeWidget.getWidgetData<bool>('demo') ?? false;
    final profileId = await HomeWidget.getWidgetData<String>('profile');
    if (!_repo.loaded) await _repo.load();
    if (!mounted) return;
    setState(() {
      name = (n == null || n.isEmpty) ? 'Earbuds' : n;
      left = v(l);
      right = v(r);
      box = v(cs);
      single = v(sg);
      // Demo previews the first built-in model; otherwise the connected earbuds' profile.
      profile = demo ? _repo.demoProfile : _repo.byId(profileId);
    });
  }

  void _apply(Map<dynamic, dynamic> m) {
    int? v(Object? x) => x is int && x >= 0 ? x : null;
    if (!mounted) return;
    setState(() {
      final n = m['name'];
      if (n is String && n.isNotEmpty) name = n;
      left = v(m['left']);
      right = v(m['right']);
      box = v(m['case']);
      single = v(m['single']);
    });
  }

  Future<void> _close() async {
    await _in.reverse();
    await _channel.invokeMethod('dismiss');
  }

  @override
  Widget build(BuildContext context) {
    final curve = CurvedAnimation(
      parent: _in,
      curve: const Cubic(0.22, 1, 0.36, 1),
    );
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _close, // tap outside the sheet dismisses, like the AirPods popup
      child: Align(
        alignment: Alignment.bottomCenter,
        child: FadeTransition(
          opacity: curve,
          child: SlideTransition(
            position: Tween(
              begin: const Offset(0, 0.25),
              end: Offset.zero,
            ).animate(curve),
            child: GestureDetector(
              onTap: () {}, // taps on the sheet itself stay inside
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  10,
                  0,
                  10,
                  MediaQuery.paddingOf(context).bottom + 10,
                ),
                child: Glass(
                  radius: 38,
                  // Over other apps the system blurs behind the window; a denser tint keeps text readable.
                  tint: CupertinoTheme.brightnessOf(context) == Brightness.dark
                      ? const Color(0xC71C1C1E)
                      : const Color(0xD9FFFFFF),
                  padding: const EdgeInsets.fromLTRB(20, 14, 14, 20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          const SizedBox(width: 34),
                          Expanded(
                            child: Text(
                              name,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w600,
                                color: Palette.text(context),
                              ),
                            ),
                          ),
                          GestureDetector(
                            onTap: _close,
                            child: SizedBox.square(
                              dimension: 34,
                              child: Glass(
                                shape: BoxShape.circle,
                                blur: 6,
                                child: Center(
                                  child: Icon(
                                    MdIcons.close,
                                    size: 16,
                                    color: Palette.text2(context),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: BatteryRow(
                          profile: profile,
                          left: left,
                          right: right,
                          box: box,
                          single: single,
                          ringSize: 76,
                        ),
                      ),
                      const SizedBox(height: 22),
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: SizedBox(
                          width: double.infinity,
                          child: CupertinoButton.filled(
                            borderRadius: BorderRadius.circular(16),
                            onPressed: () => _channel.invokeMethod('openApp'),
                            child: const Text('Open Sonnet'),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
