import 'package:flutter/material.dart';
import '../services/native_bridge.dart';
import '../services/singularity_state.dart';

class SingularitySettingsScreen extends StatefulWidget {
  final SingularityState state;
  const SingularitySettingsScreen({super.key, required this.state});

  @override
  State<SingularitySettingsScreen> createState() => _SingularitySettingsScreenState();
}

class _SingularitySettingsScreenState extends State<SingularitySettingsScreen> {
  static const Color _kRed = Color(0xFFFF1A2E);

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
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
            const Text('QUICK-PULL & DEFAULTS', style: TextStyle(color: _kRed, fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 1.3)),
            const SizedBox(height: 6),
            SwitchListTile(
              activeThumbColor: _kRed,
              title: const Text('Auto-Detect Copied Media Links', style: TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w600)),
              subtitle: const Text('Show the Quick-Pull FAB whenever a supported video URL is copied.', style: TextStyle(color: Colors.white54, fontSize: 11.5)),
              value: s.autoDetectClipboard,
              onChanged: (v) => setState(() => s.setAutoDetectClipboard(v)),
            ),
            SwitchListTile(
              activeThumbColor: _kRed,
              title: const Text('Default to Audio Only (MP3)', style: TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w600)),
              subtitle: const Text('Pre-select MP3 audio mode inside the Smart Preview sheet.', style: TextStyle(color: Colors.white54, fontSize: 11.5)),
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
                items: const ['best', '1080p', '720p', '480p', '360p']
                    .map((q) => DropdownMenuItem(value: q, child: Text(q.toUpperCase())))
                    .toList(),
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
                items: const ['320kbps', '192kbps', '128kbps']
                    .map((q) => DropdownMenuItem(value: q, child: Text(q)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => s.setDefaultAudioQuality(v));
                },
              ),
            ),
            const Divider(color: Colors.white12, height: 24),
            Row(
              children: [
                const Icon(Icons.verified_user_rounded, color: _kRed, size: 18),
                const SizedBox(width: 8),
                const Text('PERMISSIONS & STORAGE', style: TextStyle(color: _kRed, fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 1.3)),
                const Spacer(),
                TextButton(
                  onPressed: NativeBridge.openAppSettings,
                  child: const Text('SYSTEM SETTINGS', style: TextStyle(color: Colors.white54, fontSize: 10.5)),
                ),
              ],
            ),
            const ListTile(
              dense: true,
              leading: Icon(Icons.check_circle_rounded, color: Color(0xFF22C55E), size: 20),
              title: Text('Android MediaStore Downloads', style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600)),
              subtitle: Text('Saves MP4 & MP3 cleanly to Downloads/VoidSingularity with zero invasive storage permissions.', style: TextStyle(color: Colors.white54, fontSize: 11)),
            ),
            const Divider(color: Colors.white12, height: 24),
            // Official Tw1sT About Card (with Official Tw1sT Logo)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF12121C),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: _kRed.withValues(alpha: 0.45)),
              ),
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
                            Text('VOID SINGULARITY v0.1', style: TextStyle(color: _kRed, fontWeight: FontWeight.w900, fontSize: 14, letterSpacing: 1.3)),
                            Text('Cosmic Self-Updating Media Downloader', style: TextStyle(color: Colors.white54, fontSize: 11)),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Pull videos and MP3 audio from YouTube, TikTok, Facebook, Instagram, Reddit, SoundCloud, and more—with Smart Clipboard Quick-Pull, Share-to-App support, and 1-tap yt-dlp engine updates.',
                    style: TextStyle(color: Colors.white70, fontSize: 11.5, height: 1.4),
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
}
