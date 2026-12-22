import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/native_bridge.dart';
import '../services/singularity_state.dart';

class SingularitySettingsScreen extends StatefulWidget {
  final SingularityState state;
  const SingularitySettingsScreen({super.key, required this.state});

  @override
  State<SingularitySettingsScreen> createState() => _SingularitySettingsScreenState();
}

class _SingularitySettingsScreenState extends State<SingularitySettingsScreen> with WidgetsBindingObserver {
  static const Color _kRed = Color(0xFFFF1A2E);
  static const Color _kSurface = Color(0xFF12121C);

  Map<String, bool> _perms = {'notifications': false, 'overlay': false, 'battery': false, 'bubbleRunning': false};
  String _techLogs = 'Loading logs...';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refreshPermsAndLogs();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshPermsAndLogs();
  }

  Future<void> _refreshPermsAndLogs() async {
    final p = await NativeBridge.getPermissionStatuses();
    final logs = await NativeBridge.getTechLogs();
    if (!mounted) return;
    setState(() {
      _perms = p;
      _techLogs = logs;
    });
  }

  Future<void> _editDownloadFolder() async {
    final s = widget.state;
    final ctrl = TextEditingController(text: s.downloadSubfolder);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _kSurface,
        title: const Text('DOWNLOAD LOCATION', style: TextStyle(color: _kRed, fontWeight: FontWeight.w900, fontSize: 13.5, letterSpacing: 1.2)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Subfolder inside Android Downloads:', style: TextStyle(color: Colors.white60, fontSize: 11.5)),
            const SizedBox(height: 8),
            TextField(
              controller: ctrl,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(prefixText: 'Downloads/', prefixStyle: TextStyle(color: _kRed, fontWeight: FontWeight.bold), hintText: 'Void Pull'),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              children: ['Void Pull', 'Videos', 'Music', ''].map((preset) {
                return ActionChip(
                  backgroundColor: const Color(0xFF1A1A28),
                  label: Text(preset.isEmpty ? 'Downloads (Root)' : preset, style: const TextStyle(color: Colors.white, fontSize: 11)),
                  onPressed: () => ctrl.text = preset,
                );
              }).toList(),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('CANCEL', style: TextStyle(color: Colors.white54))),
          ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: _kRed, foregroundColor: Colors.white), onPressed: () => Navigator.pop(ctx, true), child: const Text('SAVE')),
        ],
      ),
    );
    if (ok == true) {
      setState(() => s.setDownloadSubfolder(ctrl.text));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    final dlPathDisplay = s.downloadSubfolder.isEmpty ? 'Downloads/' : 'Downloads/${s.downloadSubfolder}/';

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragEnd: (d) {
        if ((d.primaryVelocity ?? 0) < -380) Navigator.pop(context);
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF0A0A10),
        appBar: AppBar(
          backgroundColor: const Color(0xFF101018),
          foregroundColor: Colors.white,
          title: const Text('SETTINGS', style: TextStyle(color: _kRed, fontWeight: FontWeight.w900, fontSize: 15, letterSpacing: 1.5)),
        ),
        body: ListView(
          padding: const EdgeInsets.all(14),
          children: [
            const Text('QUICK-PULL & DOWNLOADS', style: TextStyle(color: _kRed, fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 1.3)),
            const SizedBox(height: 6),
            SwitchListTile(
              activeThumbColor: _kRed,
              title: const Text('Floating Quick-Pull Bubble', style: TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w600)),
              subtitle: const Text('Appears automatically when you copy a video link, pre-loads in background, and auto-hides after 1 min or drag to ✕.', style: TextStyle(color: Colors.white54, fontSize: 11.5)),
              value: s.floatingBubbleEnabled,
              onChanged: (v) async {
                final messenger = ScaffoldMessenger.of(context);
                if (v && _perms['overlay'] != true) {
                  await NativeBridge.requestOverlayPerm();
                  return;
                }
                final ok = await s.setFloatingBubbleEnabled(v);
                if (!ok) {
                  messenger.showSnackBar(const SnackBar(content: Text('Enable "Display over other apps" permission first.')));
                }
                await _refreshPermsAndLogs();
              },
            ),
            SwitchListTile(
              activeThumbColor: _kRed,
              title: const Text('Auto-Detect Copied Links In-App', style: TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w600)),
              value: s.autoDetectClipboard,
              onChanged: (v) => setState(() => s.setAutoDetectClipboard(v)),
            ),
            ListTile(
              leading: const Icon(Icons.folder_rounded, color: _kRed),
              title: const Text('Download Location', style: TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w600)),
              subtitle: Text(dlPathDisplay, style: const TextStyle(color: _kRed, fontSize: 12, fontWeight: FontWeight.bold)),
              trailing: const Icon(Icons.edit_rounded, color: Colors.white54, size: 18),
              onTap: _editDownloadFolder,
            ),
            SwitchListTile(
              activeThumbColor: _kRed,
              title: const Text('Default to Audio Only (MP3)', style: TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w600)),
              value: s.defaultAudioOnly,
              onChanged: (v) => setState(() => s.setDefaultAudioOnly(v)),
            ),
            ListTile(
              title: const Text('Preferred Video Quality', style: TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w600)),
              trailing: DropdownButton<String>(
                value: s.defaultVideoQuality,
                dropdownColor: const Color(0xFF161624),
                style: const TextStyle(color: _kRed, fontWeight: FontWeight.bold, fontSize: 13),
                underline: const SizedBox.shrink(),
                items: const ['best', '1080p', '720p', '480p', '360p'].map((q) => DropdownMenuItem(value: q, child: Text(q.toUpperCase()))).toList(),
                onChanged: (v) {
                  if (v != null) setState(() => s.setDefaultVideoQuality(v));
                },
              ),
            ),
            ListTile(
              title: const Text('Preferred Audio Bitrate', style: TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w600)),
              trailing: DropdownButton<String>(
                value: s.defaultAudioQuality,
                dropdownColor: const Color(0xFF161624),
                style: const TextStyle(color: _kRed, fontWeight: FontWeight.bold, fontSize: 13),
                underline: const SizedBox.shrink(),
                items: const ['320kbps', '192kbps', '128kbps'].map((q) => DropdownMenuItem(value: q, child: Text(q))).toList(),
                onChanged: (v) {
                  if (v != null) setState(() => s.setDefaultAudioQuality(v));
                },
              ),
            ),

            const Divider(color: Colors.white12, height: 24),
            const Text('ENGINE (AUTO-UPDATES ON LAUNCH)', style: TextStyle(color: _kRed, fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 1.3)),
            const SizedBox(height: 6),
            ListTile(
              leading: const Icon(Icons.cloud_sync_rounded, color: _kRed),
              title: Text(s.engineVersion, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold)),
              subtitle: const Text('Auto-updates silently on app open & on extractor errors.', style: TextStyle(color: Colors.white54, fontSize: 11)),
              trailing: ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: _kRed, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 12)),
                onPressed: s.engineUpdating
                    ? null
                    : () async {
                        final messenger = ScaffoldMessenger.of(context);
                        final msg = await s.updateEngineManual();
                        messenger.showSnackBar(SnackBar(content: Text(msg)));
                        await _refreshPermsAndLogs();
                      },
                child: s.engineUpdating
                    ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                    : const Text('UPDATE', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900)),
              ),
            ),

            const Divider(color: Colors.white12, height: 24),
            Row(
              children: [
                const Icon(Icons.verified_user_rounded, color: _kRed, size: 18),
                const SizedBox(width: 8),
                const Text('PERMISSIONS', style: TextStyle(color: _kRed, fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 1.3)),
                const Spacer(),
                TextButton(onPressed: NativeBridge.openAppSettings, child: const Text('SYSTEM SETTINGS', style: TextStyle(color: Colors.white54, fontSize: 10.5))),
              ],
            ),
            _permTile(Icons.notifications_active_rounded, 'Notifications', 'Live background download progress bar', _perms['notifications'] == true, () async {
              await NativeBridge.requestNotificationPerm();
              await _refreshPermsAndLogs();
            }),
            _permTile(Icons.bubble_chart_rounded, 'Display Over Other Apps', 'Required for Floating Quick-Pull Bubble over YouTube/TikTok', _perms['overlay'] == true, () async {
              await NativeBridge.requestOverlayPerm();
            }),
            _permTile(Icons.battery_charging_full_rounded, 'Unrestricted Background', 'Prevents Android from killing long background downloads', _perms['battery'] == true, () async {
              await NativeBridge.requestBatteryOpt();
            }),

            const Divider(color: Colors.white12, height: 24),
            Row(
              children: [
                const Icon(Icons.terminal_rounded, color: _kRed, size: 18),
                const SizedBox(width: 8),
                const Text('TECHNICAL LOGS', style: TextStyle(color: _kRed, fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 1.3)),
                const Spacer(),
                TextButton.icon(
                  icon: const Icon(Icons.copy_rounded, color: _kRed, size: 15),
                  label: const Text('COPY LOGS', style: TextStyle(color: _kRed, fontSize: 11, fontWeight: FontWeight.bold)),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: _techLogs));
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Technical logs copied to clipboard!')));
                  },
                ),
                TextButton(
                  onPressed: () async {
                    await NativeBridge.clearTechLogs();
                    await _refreshPermsAndLogs();
                  },
                  child: const Text('CLEAR', style: TextStyle(color: Colors.white54, fontSize: 10.5)),
                ),
              ],
            ),
            Container(
              height: 150,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: const Color(0xFF0E0E17), borderRadius: BorderRadius.circular(10), border: Border.all(color: Colors.white12)),
              child: SingleChildScrollView(
                child: SelectableText(_techLogs, style: const TextStyle(color: Colors.white60, fontFamily: 'monospace', fontSize: 10.5)),
              ),
            ),

            const Divider(color: Colors.white12, height: 24),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: _kSurface, borderRadius: BorderRadius.circular(14), border: Border.all(color: _kRed.withValues(alpha: 0.45))),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Image.asset('assets/app_icon.png', width: 42, height: 42),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('VOID PULL v0.2', style: TextStyle(color: _kRed, fontWeight: FontWeight.w900, fontSize: 14, letterSpacing: 1.3)),
                            Text('Background Media Downloader & Floating Quick-Pull', style: TextStyle(color: Colors.white54, fontSize: 11)),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const Divider(color: Colors.white12, height: 20),
                  Row(
                    children: [
                      Image.asset('assets/twist_logo.png', height: 22),
                      const SizedBox(width: 10),
                      const Text('Made by Tw1sT', style: TextStyle(color: _kRed, fontWeight: FontWeight.bold, fontSize: 12)),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _permTile(IconData icon, String title, String sub, bool granted, VoidCallback onTap) {
    return ListTile(
      dense: true,
      leading: Icon(icon, color: granted ? const Color(0xFF22C55E) : Colors.white54, size: 20),
      title: Text(title, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600)),
      subtitle: Text(sub, style: const TextStyle(color: Colors.white54, fontSize: 11)),
      trailing: granted
          ? const Text('ON', style: TextStyle(color: Color(0xFF22C55E), fontWeight: FontWeight.w900, fontSize: 11))
          : OutlinedButton(
              style: OutlinedButton.styleFrom(foregroundColor: _kRed, side: const BorderSide(color: _kRed), padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2)),
              onPressed: onTap,
              child: const Text('ENABLE', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900)),
            ),
    );
  }
}
