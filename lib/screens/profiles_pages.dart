import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';

import '../profiles/device_profile.dart';
import '../profiles/profile_repository.dart';
import '../theme.dart';
import '../widgets/battery_ring.dart';
import '../widgets/glass.dart';

/// Glass page pushed on top of Settings, with a back button.
class _SubPage extends StatelessWidget {
  const _SubPage({
    required this.title,
    required this.back,
    required this.children,
    this.subtitle,
  });
  final String title, back;
  final String? subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => CupertinoPageScaffold(
    backgroundColor: const Color(0x00000000),
    child: GlassBackdrop(
      child: GlassPage(
        title: title,
        subtitle: subtitle,
        leading: CupertinoNavigationBarBackButton(
          previousPageTitle: back,
          onPressed: () => Navigator.pop(context),
        ),
        children: children,
      ),
    ),
  );
}

void _push(BuildContext context, Widget page) =>
    Navigator.of(context).push(CupertinoPageRoute<void>(builder: (_) => page));

Widget _statusBadge(BuildContext context, DeviceProfile p) {
  final color = switch (p.status) {
    'verified' => Palette.green(context),
    'community-tested' => Palette.blue(context),
    _ => CupertinoColors.systemOrange.resolveFrom(context),
  };
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.14),
      borderRadius: BorderRadius.circular(6),
    ),
    child: Text(
      p.statusLabel,
      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: color),
    ),
  );
}

// ---------------------------------------------------------------------------
// Catalog

class SupportedDevicesPage extends StatelessWidget {
  const SupportedDevicesPage({super.key, required this.repo});
  final ProfileRepository repo;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: repo,
      builder: (context, _) => _SubPage(
        title: 'Supported devices',
        back: 'Settings',
        subtitle: 'Each model is supported by a community profile. Sonnet uses the first one whose name matches your earbuds.',
        children: [
          GlassSection(
            header: 'Built in',
            footer: 'Added to Sonnet by pull request on GitHub',
            children: [for (final p in repo.builtIn) _profileRow(context, p)],
          ),
          if (repo.user.isNotEmpty)
            GlassSection(
              header: 'Added by you',
              footer: 'Profiles you imported override a built-in profile with the same id',
              children: [for (final p in repo.user) _profileRow(context, p)],
            ),
          GlassSection(
            header: 'Add your buds',
            footer: 'Write a profile for your earbuds, test it here, then share it so everyone with the same model gets support. See CONTRIBUTING.md in the repository.',
            children: [
              GlassRow(
                icon: MdIcons.signal,
                tile: CupertinoColors.systemBlue.resolveFrom(context),
                title: 'Help add your buds',
                chevron: true,
                onTap: () => _push(context, HelpAddPage(repo: repo)),
              ),
              GlassRow(
                icon: MdIcons.import,
                tile: CupertinoColors.systemGreen.resolveFrom(context),
                title: 'Import profile file',
                onTap: () => _importFile(context),
              ),
              GlassRow(
                icon: MdIcons.paste,
                tile: CupertinoColors.systemIndigo.resolveFrom(context),
                title: 'Paste profile JSON',
                chevron: true,
                onTap: () => _push(context, PasteProfilePage(repo: repo)),
              ),
            ],
          ),
          if (repo.wanted.isNotEmpty)
            GlassSection(
              header: 'Looking for contributors',
              footer: 'No profile yet. If you own one of these, you can add support.',
              children: [
                for (final w in repo.wanted)
                  GlassRow(
                    leading: Icon(
                      MdIcons.earbuds,
                      size: 22,
                      color: Palette.text3(context),
                    ),
                    title: w,
                    titleColor: Palette.text2(context),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _profileRow(BuildContext context, DeviceProfile p) => GlassRow(
    leading: Icon(MdIcons.earbuds, size: 24, color: Palette.blue(context)),
    title: p.displayName,
    trailing: _statusBadge(context, p),
    chevron: true,
    onTap: () => _push(context, ProfileDetailPage(repo: repo, profile: p)),
  );

  Future<void> _importFile(BuildContext context) async {
    final text = await repo.pickFile();
    if (text == null || !context.mounted) return;
    await saveWithFeedback(context, repo, text);
  }
}

/// Validates, saves and reports the outcome in a dialog.
Future<bool> saveWithFeedback(
  BuildContext context,
  ProfileRepository repo,
  String raw,
) async {
  try {
    final p = await repo.save(raw);
    if (context.mounted) {
      await showCupertinoDialog<void>(
        context: context,
        builder: (ctx) => CupertinoAlertDialog(
          title: Text('${p.displayName} added'),
          content: Text(
            'Sonnet will use this profile next time earbuds named “${p.matchNames.first}” connect.',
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
    return true;
  } on ProfileError catch (e) {
    if (context.mounted) {
      await showCupertinoDialog<void>(
        context: context,
        builder: (ctx) => CupertinoAlertDialog(
          title: const Text('This profile has problems'),
          content: Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              e.errors.map((x) => '• $x').join('\n'),
              textAlign: TextAlign.left,
            ),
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
    return false;
  }
}

// ---------------------------------------------------------------------------
// Detail

class ProfileDetailPage extends StatelessWidget {
  const ProfileDetailPage({
    super.key,
    required this.repo,
    required this.profile,
  });
  final ProfileRepository repo;
  final DeviceProfile profile;

  @override
  Widget build(BuildContext context) {
    final p = profile;
    final mono = TextStyle(
      fontFamily: 'monospace',
      fontSize: 12,
      height: 1.45,
      color: Palette.text2(context),
    );
    Widget value(String s) =>
        Text(s, style: TextStyle(fontSize: 15, color: Palette.text2(context)));
    return _SubPage(
      title: p.name,
      back: 'Devices',
      subtitle: p.brand.isEmpty ? null : p.brand,
      children: [
        GlassSection(
          header: 'Profile',
          footer: p.notes,
          children: [
            GlassRow(
              leading: Icon(
                MdIcons.verified,
                size: 22,
                color: Palette.text2(context),
              ),
              title: 'Status',
              trailing: _statusBadge(context, p),
            ),
            GlassRow(
              leading: Icon(
                MdIcons.signal,
                size: 22,
                color: Palette.text2(context),
              ),
              title: 'Connection',
              trailing: value(p.transportType == 'ble' ? 'BLE' : 'RFCOMM'),
            ),
            GlassRow(
              leading: Icon(
                MdIcons.document,
                size: 22,
                color: Palette.text2(context),
              ),
              title: 'Protocol',
              trailing: value(p.codecLabel),
            ),
            GlassRow(
              leading: Icon(
                MdIcons.earbuds,
                size: 22,
                color: Palette.text2(context),
              ),
              title: 'Matches',
              trailing: value(p.matchNames.join(', ')),
            ),
          ],
        ),
        GlassSection(
          header: 'Features',
          children: [
            GlassRow(
              leading: Icon(
                MdIcons.check,
                size: 22,
                color: Palette.text2(context),
              ),
              title: 'Battery',
              trailing: value(
                !p.hasBattery
                    ? 'Not supported'
                    : p.isSingle
                    ? 'Headphones'
                    : 'Left, right, case',
              ),
            ),
            GlassRow(
              leading: Icon(
                MdIcons.ancOn,
                size: 22,
                color: Palette.text2(context),
              ),
              title: 'Noise control',
              trailing: value(
                p.hasAnc ? '${p.ancModes.length} modes' : 'Not supported',
              ),
            ),
          ],
        ),
        if (p.hasImages)
          GlassSection(
            header: 'Device images',
            footer:
                'Shown inside the battery rings in the app, popup and widget',
            padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 8),
            children: [
              BatteryRow(
                profile: p,
                left: p.isSingle ? null : 100,
                right: p.isSingle ? null : 100,
                box: p.isSingle ? null : 100,
                single: p.isSingle ? 100 : null,
              ),
            ],
          ),
        if (p.contributors.isNotEmpty)
          GlassSection(
            header: 'Contributors',
            children: [
              GlassRow(
                leading: Icon(
                  MdIcons.community,
                  size: 22,
                  color: Palette.text2(context),
                ),
                title: p.contributors.join(', '),
              ),
            ],
          ),
        GlassSection(
          header: 'Share',
          footer: p.builtIn
              ? 'Built-in profiles change through pull requests'
              : null,
          children: [
            GlassRow(
              icon: MdIcons.share,
              tile: CupertinoColors.systemBlue.resolveFrom(context),
              title: 'Copy profile JSON',
              titleColor: Palette.blue(context),
              onTap: () async {
                await Clipboard.setData(ClipboardData(text: p.pretty()));
                if (context.mounted) _toast(context, 'Profile copied');
              },
            ),
            if (!p.builtIn)
              GlassRow(
                icon: MdIcons.trash,
                tile: CupertinoColors.systemRed.resolveFrom(context),
                title: 'Delete profile',
                titleColor: Palette.red(context),
                onTap: () async {
                  await repo.delete(p.id);
                  if (context.mounted) Navigator.pop(context);
                },
              ),
          ],
        ),
        GlassSection(
          header: 'JSON',
          padding: const EdgeInsets.all(16),
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Text(p.pretty(), style: mono),
            ),
          ],
        ),
      ],
    );
  }
}

void _toast(BuildContext context, String msg) {
  final overlay = Overlay.of(context);
  late OverlayEntry entry;
  entry = OverlayEntry(
    builder: (ctx) => Positioned(
      left: 0,
      right: 0,
      bottom: MediaQuery.paddingOf(ctx).bottom + 100,
      child: Center(
        child: Glass(
          radius: 20,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Text(
            msg,
            style: TextStyle(fontSize: 15, color: Palette.text(ctx)),
          ),
        ),
      ),
    ),
  );
  overlay.insert(entry);
  Future.delayed(const Duration(milliseconds: 1600), entry.remove);
}

// ---------------------------------------------------------------------------
// Paste

class PasteProfilePage extends StatefulWidget {
  const PasteProfilePage({super.key, required this.repo, this.initial});
  final ProfileRepository repo;
  final String? initial;
  @override
  State<PasteProfilePage> createState() => _PasteProfilePageState();
}

class _PasteProfilePageState extends State<PasteProfilePage> {
  late final TextEditingController text = TextEditingController(
    text: widget.initial ?? '',
  );
  bool saving = false;

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _SubPage(
      title: widget.initial == null ? 'Paste profile' : 'New profile',
      back: 'Devices',
      subtitle: 'Paste a profile someone shared, or edit the starter profile. It is checked before saving.',
      children: [
        GlassSection(
          padding: const EdgeInsets.all(4),
          children: [
            CupertinoTextField(
              controller: text,
              minLines: 12,
              maxLines: 24,
              placeholder: '{ "schema": 1, "id": "brand-model", … }',
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 13,
                color: Palette.text(context),
              ),
              decoration: const BoxDecoration(color: Color(0x00000000)),
              padding: const EdgeInsets.all(12),
            ),
          ],
        ),
        GlassSection(
          children: [
            GlassRow(
              icon: MdIcons.paste,
              tile: CupertinoColors.systemGrey.resolveFrom(context),
              title: 'Paste from clipboard',
              onTap: () async {
                final d = await Clipboard.getData(Clipboard.kTextPlain);
                if (d?.text != null) text.text = d!.text!;
              },
            ),
            GlassRow(
              icon: MdIcons.download,
              tile: CupertinoColors.systemGreen.resolveFrom(context),
              title: saving ? 'Saving…' : 'Check and save',
              titleColor: Palette.blue(context),
              onTap: saving
                  ? null
                  : () async {
                      setState(() => saving = true);
                      final ok = await saveWithFeedback(
                        context,
                        widget.repo,
                        text.text,
                      );
                      if (mounted) setState(() => saving = false);
                      if (ok && context.mounted) Navigator.pop(context);
                    },
            ),
          ],
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Help add your buds

class HelpAddPage extends StatefulWidget {
  const HelpAddPage({super.key, required this.repo});
  final ProfileRepository repo;
  @override
  State<HelpAddPage> createState() => _HelpAddPageState();
}

class _HelpAddPageState extends State<HelpAddPage> {
  List<PairedDevice>? devices;

  @override
  void initState() {
    super.initState();
    widget.repo.pairedDevices().then((d) {
      if (mounted) setState(() => devices = d);
    });
  }

  @override
  Widget build(BuildContext context) {
    final list = devices;
    return _SubPage(
      title: 'Help add your buds',
      back: 'Devices',
      subtitle: 'Your paired earbuds and the Bluetooth services they advertise. Pick one to start a profile.',
      children: [
        if (list == null)
          const Padding(
            padding: EdgeInsets.all(32),
            child: CupertinoActivityIndicator(),
          )
        else if (list.isEmpty)
          const GlassSection(
            footer: 'Pair your earbuds in Android Bluetooth settings first, then come back.',
            children: [GlassRow(title: 'No paired devices')],
          )
        else
          GlassSection(
            header: 'Paired devices',
            footer: 'Devices with a profile already work. Others need a profile: start from the template, then fill in the commands from a capture (docs/PROFILE_FORMAT.md).',
            children: [
              for (final d in list)
                GlassRow(
                  leading: Icon(
                    d.audio ? MdIcons.earbuds : MdIcons.bluetooth,
                    size: 22,
                    color: d.profileId != null
                        ? Palette.blue(context)
                        : Palette.text2(context),
                  ),
                  title: d.name,
                  subtitle:
                      '${d.profileId != null ? 'Supported' : 'No profile'} · ${d.type} · ${d.uuids.length} services',
                  chevron: true,
                  onTap: () => _push(
                    context,
                    _PairedDevicePage(repo: widget.repo, device: d),
                  ),
                ),
            ],
          ),
        GlassSection(
          header: 'Guide',
          children: [
            GlassRow(
              leading: Icon(
                MdIcons.help,
                size: 22,
                color: Palette.text2(context),
              ),
              title: 'Capture the official app',
              subtitle: 'Enable Bluetooth HCI snoop log, change modes in the vendor app, read btsnoop_hci.log in Wireshark',
            ),
          ],
        ),
      ],
    );
  }
}

class _PairedDevicePage extends StatelessWidget {
  const _PairedDevicePage({required this.repo, required this.device});
  final ProfileRepository repo;
  final PairedDevice device;

  static const _known = {
    '00001107-d102-11e1-9b23-00025b00a5a5': 'Qualcomm GAIA (RFCOMM)',
    '00001101-0000-1000-8000-00805f9b34fb': 'Serial port (SPP)',
    '0000110b-0000-1000-8000-00805f9b34fb': 'Audio sink (A2DP)',
    '0000111e-0000-1000-8000-00805f9b34fb': 'Hands-free (HFP)',
    '0000110e-0000-1000-8000-00805f9b34fb': 'Remote control (AVRCP)',
    '0000fe2c-0000-1000-8000-00805f9b34fb': 'Google Fast Pair',
  };

  @override
  Widget build(BuildContext context) {
    final mono = TextStyle(
      fontFamily: 'monospace',
      fontSize: 12,
      color: Palette.text(context),
    );
    final template = DeviceProfile.template(
      btName: device.name,
      uuids: device.uuids,
    );
    return _SubPage(
      title: device.name,
      back: 'Help',
      children: [
        GlassSection(
          header: 'Advertised services',
          footer: 'Vendor-specific UUIDs (not in the standard list) are usually the control channel',
          children: [
            if (device.uuids.isEmpty)
              const GlassRow(
                title:
                    'None reported yet. Connect the earbuds once and reopen.',
              ),
            for (final u in device.uuids)
              GlassRow(
                title: _known[u.toLowerCase()] ?? 'Vendor-specific',
                subtitle: u,
                titleColor: _known.containsKey(u.toLowerCase())
                    ? null
                    : Palette.blue(context),
              ),
          ],
        ),
        GlassSection(
          header: 'Start a profile',
          children: [
            GlassRow(
              icon: MdIcons.add,
              tile: CupertinoColors.systemBlue.resolveFrom(context),
              title: 'Edit starter profile',
              chevron: true,
              onTap: () => _push(
                context,
                PasteProfilePage(repo: repo, initial: template),
              ),
            ),
            GlassRow(
              icon: MdIcons.share,
              tile: CupertinoColors.systemGrey.resolveFrom(context),
              title: 'Copy starter profile',
              onTap: () async {
                await Clipboard.setData(ClipboardData(text: template));
                if (context.mounted) _toast(context, 'Starter profile copied');
              },
            ),
          ],
        ),
        GlassSection(
          header: 'Starter profile',
          padding: const EdgeInsets.all(16),
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Text(template, style: mono),
            ),
          ],
        ),
      ],
    );
  }
}
