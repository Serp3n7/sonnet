import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:home_widget/home_widget.dart';

/// iOS system colors resolve per brightness through CupertinoDynamicColor,
/// so the app follows the phone's light/dark setting with no extra code.
class Palette {
  Palette._();

  /// The charging case LED: the app's one signature color, used only for connection state.
  static const led = Color(0xFFF5A524);
  static const ledOff = Color(0x5A8E8E93);

  static Color bg(BuildContext c) =>
      CupertinoColors.systemGroupedBackground.resolveFrom(c);
  static Color card(BuildContext c) =>
      CupertinoColors.secondarySystemGroupedBackground.resolveFrom(c);
  static Color fill(BuildContext c) =>
      CupertinoColors.tertiarySystemFill.resolveFrom(c);
  static Color text(BuildContext c) => CupertinoColors.label.resolveFrom(c);
  static Color text2(BuildContext c) =>
      CupertinoColors.secondaryLabel.resolveFrom(c);
  static Color text3(BuildContext c) =>
      CupertinoColors.tertiaryLabel.resolveFrom(c);
  static Color blue(BuildContext c) =>
      CupertinoColors.systemBlue.resolveFrom(c);
  static Color green(BuildContext c) =>
      CupertinoColors.systemGreen.resolveFrom(c);
  static Color red(BuildContext c) => CupertinoColors.systemRed.resolveFrom(c);
  static Color indigo(BuildContext c) =>
      CupertinoColors.systemIndigo.resolveFrom(c);
}

const tabular = [FontFeature.tabularFigures()];

/// Glyphs from the Moondrop app's icon font (assets/fonts/MoondropIcons.ttf).
/// Codepoints recovered from the font's cmap; names follow the original glyph names.
class MdIcons {
  MdIcons._();
  static const _f = 'MoondropIcons';

  static const earbuds = IconData(
    0xe664,
    fontFamily: _f,
  ); // ic_index_tab_device
  static const settings = IconData(
    0xe65e,
    fontFamily: _f,
  ); // ic_input_source (gear)
  static const find = IconData(0xe685, fontFamily: _f); // ic_device_fc_find
  static const search = IconData(0xe66c, fontFamily: _f); // ic_search_v3
  static const bluetooth = IconData(0xe613, fontFamily: _f); // lanya
  static const headphones = IconData(
    0xe6c6,
    fontFamily: _f,
  ); // ic_headphone_ota
  static const guide = IconData(0xe682, fontFamily: _f); // ic_device_fc_guide
  static const about = IconData(
    0xe682,
    fontFamily: _f,
  ); // ic_device_fc_guide (info)
  static const popup = IconData(0xe65a, fontFamily: _f); // ic_gallery
  static const play = IconData(0xe674, fontFamily: _f); // ic_amap_play
  static const check = IconData(0xe69c, fontFamily: _f); // ic_checked_v3
  static const next = IconData(
    0xe6a8,
    fontFamily: _f,
  ); // ic_profile_game_next_v3
  static const close = IconData(0xe69e, fontFamily: _f); // ic_close_small_v3
  static const theme = IconData(0xe6a3, fontFamily: _f); // ic_theme_v3

  // Community profiles
  static const share = IconData(0xe654, fontFamily: _f); // ic_profile_share
  static const import = IconData(0xe655, fontFamily: _f); // ic_import_profile
  static const download = IconData(
    0xe656,
    fontFamily: _f,
  ); // ic_profile_download
  static const trash = IconData(0xe66e, fontFamily: _f); // ic_deleted_wn
  static const document = IconData(0xe6a9, fontFamily: _f); // ic_guide_v3
  static const paste = IconData(0xe6a0, fontFamily: _f); // ic_feedback_v3
  static const signal = IconData(0xe6af, fontFamily: _f); // ic_speaker_ble
  static const verified = IconData(0xe6c4, fontFamily: _f); // ic_fb_replyed
  static const help = IconData(0xe695, fontFamily: _f); // ic_device_fc_problem1
  static const add = IconData(0xe6a5, fontFamily: _f); // ic_add_pic_v3
  static const community = IconData(
    0xe6a7,
    fontFamily: _f,
  ); // ic_language_v3 (globe)

  // Noise control
  static const ancOff = IconData(
    0xe68f,
    fontFamily: _f,
  ); // ic_device_fc_anc_close1
  static const ancTransparency = IconData(
    0xe680,
    fontFamily: _f,
  ); // ic_device_fc_anc_tt
  static const ancOn = IconData(0xe68e, fontFamily: _f); // ic_device_fc_anc1
  static const ancAdaptive = IconData(
    0xe697,
    fontFamily: _f,
  ); // ic_device_fc_gain_middle
}

/// Light, dark, or follow the phone. Saved with the other shared settings (home_widget
/// preferences) so the popup process reads the same choice when it starts.
enum Appearance {
  system('System', null),
  light('Light', Brightness.light),
  dark('Dark', Brightness.dark);

  const Appearance(this.label, this.brightness);
  final String label;

  /// null means follow the system setting.
  final Brightness? brightness;

  static Appearance parse(String? name) => Appearance.values.firstWhere(
    (a) => a.name == name,
    orElse: () => Appearance.system,
  );
}

class AppearanceController extends ValueNotifier<Appearance> {
  AppearanceController() : super(Appearance.system);
  static const key = 'appearance';

  Future<void> load() async =>
      value = Appearance.parse(await HomeWidget.getWidgetData<String>(key));

  Future<void> set(Appearance a) async {
    value = a;
    await HomeWidget.saveWidgetData<String>(key, a.name);
  }
}

/// Liquid glass on or off. Unset means "default for this device": on from Android 13,
/// off on Android 12 and older, where blurs are costlier. Saved with the shared settings
/// so the popup process uses the same choice.
class GlassController extends ValueNotifier<bool> {
  GlassController() : super(true);
  static const key = 'glass';

  /// First Android version where glass is on by default (13).
  static const defaultOnFromSdk = 33;

  int sdkInt = 99;
  bool get isOldAndroid => sdkInt < defaultOnFromSdk;

  Future<void> load(Future<int?> Function() readSdk) async {
    sdkInt = await readSdk() ?? 99;
    final saved = await HomeWidget.getWidgetData<String>(key);
    value = saved == null ? !isOldAndroid : saved == 'on';
    // Persist the effective choice so the popup process (which can't ask the SDK) matches.
    await HomeWidget.saveWidgetData<String>(key, value ? 'on' : 'off');
  }

  Future<void> set(bool on) async {
    value = on;
    await HomeWidget.saveWidgetData<String>(key, on ? 'on' : 'off');
  }
}
