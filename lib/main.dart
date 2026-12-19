import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:home_widget/home_widget.dart';

import 'device/device_controller.dart';
import 'profiles/profile_repository.dart';
import 'popup/popup_app.dart';
import 'screens/device_page.dart';
import 'screens/settings_page.dart';
import 'theme.dart';
import 'widgets/glass.dart';
import 'widgets/liquid_lens.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await LiquidLens.load();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  final controller = DeviceController()..load();
  final repo = ProfileRepository()..load();
  final appearance = AppearanceController()..load();
  final glass = GlassController()..load(controller.sdkInt);
  runApp(
    CompanionApp(
      controller: controller,
      repo: repo,
      appearance: appearance,
      glass: glass,
    ),
  );
}

/// Entry point for the connect popup engine started by the native PopupService.
@pragma('vm:entry-point')
Future<void> popupMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  await LiquidLens.load();
  final appearance = Appearance.parse(
    await HomeWidget.getWidgetData<String>(AppearanceController.key),
  );
  final glass =
      (await HomeWidget.getWidgetData<String>(GlassController.key)) != 'off';
  runApp(PopupApp(appearance: appearance, glass: glass));
}

class CompanionApp extends StatelessWidget {
  const CompanionApp({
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
  Widget build(BuildContext context) {
    // Appearance.system leaves brightness null, so Cupertino follows the phone's setting.
    return ValueListenableBuilder<Appearance>(
      valueListenable: appearance,
      builder: (context, mode, _) => CupertinoApp(
        title: 'Sonnet',
        debugShowCheckedModeBanner: false,
        theme: CupertinoThemeData(brightness: mode.brightness),
        builder: (context, child) => GlassScope(notifier: glass, child: child!),
        home: Shell(
          controller: controller,
          repo: repo,
          appearance: appearance,
          glass: glass,
        ),
      ),
    );
  }
}

class Shell extends StatefulWidget {
  const Shell({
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
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int tab = 0;

  @override
  Widget build(BuildContext context) {
    final dark = CupertinoTheme.brightnessOf(context) == Brightness.dark;
    final icons = dark ? Brightness.light : Brightness.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: const Color(0x00000000),
        systemNavigationBarColor: const Color(0x00000000),
        systemNavigationBarContrastEnforced: false,
        systemStatusBarContrastEnforced: false,
        statusBarIconBrightness: icons,
        systemNavigationBarIconBrightness: icons,
      ),
      child: CupertinoPageScaffold(
        backgroundColor: const Color(0x00000000),
        child: GlassBackdrop(
          child: Stack(
            children: [
              Positioned.fill(
                child: IndexedStack(
                  index: tab,
                  children: [
                    DevicePage(
                      controller: widget.controller,
                      repo: widget.repo,
                    ),
                    SettingsPage(
                      controller: widget.controller,
                      repo: widget.repo,
                      appearance: widget.appearance,
                      glass: widget.glass,
                    ),
                  ],
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: MediaQuery.paddingOf(context).bottom + 12,
                child: Center(
                  child: GlassTabBar(
                    index: tab,
                    onChanged: (i) => setState(() => tab = i),
                    items: const [
                      (MdIcons.earbuds, 'Earbuds'),
                      (MdIcons.settings, 'Settings'),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
