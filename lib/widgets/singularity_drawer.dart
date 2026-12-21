import 'package:flutter/material.dart';
import '../services/native_bridge.dart';
import '../services/singularity_state.dart';

class SingularityDrawer extends StatefulWidget {
  final SingularityState state;
  final String searchQuery;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onSwitchToPull;
  final VoidCallback onSwitchToHistory;
  final VoidCallback onUpdateEngine;
  final VoidCallback onOpenSettings;

  const SingularityDrawer({
    super.key,
    required this.state,
    required this.searchQuery,
    required this.onSearchChanged,
    required this.onSwitchToPull,
    required this.onSwitchToHistory,
    required this.onUpdateEngine,
    required this.onOpenSettings,
  });

  @override
  State<SingularityDrawer> createState() => _SingularityDrawerState();
}

class _SingularityDrawerState extends State<SingularityDrawer> {
  static const Color _kRed = Color(0xFFFF1A2E);
  late final TextEditingController _searchCtrl;

  // All accordions ALWAYS start collapsed when Drawer opens (Tw1sT Standard)
  final Map<String, bool> _expanded = {
    'workspace': false,
    'engine': false,
    'settings': false,
  };

  @override
  void initState() {
    super.initState();
    _searchCtrl = TextEditingController(text: widget.searchQuery);
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _runAndClose(VoidCallback fn) {
    Navigator.pop(context);
    fn();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    return Drawer(
      width: 288,
      backgroundColor: const Color(0xFF0A0A10),
      child: SafeArea(
        child: Column(
          children: [
            // Tw1sT Sidebar Header
            Container(
              padding: const EdgeInsets.fromLTRB(14, 14, 12, 12),
              decoration: BoxDecoration(
                color: const Color(0xFF101018),
                border: Border(bottom: BorderSide(color: _kRed.withValues(alpha: 0.35))),
              ),
              child: Row(
                children: [
                  Image.asset('assets/app_icon.png', width: 34, height: 34),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'VOID SINGULARITY',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: _kRed, fontSize: 13.5, fontWeight: FontWeight.w900, letterSpacing: 1.5),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: _kRed.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: _kRed.withValues(alpha: 0.55)),
                    ),
                    child: const Text('v0.1', style: TextStyle(color: _kRed, fontSize: 10, fontWeight: FontWeight.w900)),
                  ),
                ],
              ),
            ),

            // Global Search Bar (Searches Download History)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
              child: TextField(
                controller: _searchCtrl,
                onChanged: (v) {
                  widget.onSearchChanged(v);
                  setState(() {});
                },
                style: const TextStyle(color: Colors.white, fontSize: 12.5),
                decoration: InputDecoration(
                  hintText: 'Search download history...',
                  hintStyle: const TextStyle(color: Colors.white38, fontSize: 12),
                  filled: true,
                  fillColor: const Color(0xFF14141F),
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                  prefixIcon: const Icon(Icons.search_rounded, color: _kRed, size: 19),
                  suffixIcon: _searchCtrl.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.close_rounded, color: Colors.white54, size: 17),
                          onPressed: () {
                            _searchCtrl.clear();
                            widget.onSearchChanged('');
                            setState(() {});
                          },
                        )
                      : null,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                ),
              ),
            ),

            // Scrollable Accordions (Collapsed by Default)
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(vertical: 4),
                children: [
                  _accordion(
                    keyId: 'workspace',
                    title: 'SINGULARITY',
                    children: [
                      _item(Icons.cyclone_rounded, 'Pull Media & Queue', () => _runAndClose(widget.onSwitchToPull), count: s.queue.length),
                      _item(Icons.history_rounded, 'Download History', () => _runAndClose(widget.onSwitchToHistory), count: s.history.length),
                    ],
                  ),
                  _accordion(
                    keyId: 'engine',
                    title: 'ENGINE',
                    children: [
                      _item(Icons.cloud_sync_rounded, 'Update yt-dlp Engine', () => _runAndClose(widget.onUpdateEngine)),
                    ],
                  ),
                  _accordion(
                    keyId: 'settings',
                    title: 'CUSTOMIZATION & SYSTEM',
                    children: [
                      _item(Icons.settings_rounded, 'Settings & Permissions', () => _runAndClose(widget.onOpenSettings)),
                    ],
                  ),
                ],
              ),
            ),

            // Pinned Share Void Singularity Button (Tw1sT Standard)
            Container(
              decoration: BoxDecoration(
                color: const Color(0xFF101018),
                border: Border(top: BorderSide(color: _kRed.withValues(alpha: 0.35))),
              ),
              child: ListTile(
                dense: true,
                leading: const Icon(Icons.share_rounded, color: _kRed, size: 20),
                title: const Text('Share Void Singularity', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                subtitle: const Text('Send Void Singularity APK via Android Share', style: TextStyle(color: Colors.white38, fontSize: 10)),
                onTap: () {
                  Navigator.pop(context);
                  NativeBridge.shareAppApk();
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _accordion({required String keyId, required String title, required List<Widget> children}) {
    final open = _expanded[keyId] ?? false;
    return Column(
      children: [
        InkWell(
          onTap: () => setState(() => _expanded[keyId] = !open),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                Text(title, style: TextStyle(color: open ? _kRed : Colors.white54, fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 1.4)),
                const Spacer(),
                AnimatedRotation(
                  turns: open ? 0.25 : 0.0,
                  duration: const Duration(milliseconds: 180),
                  child: Icon(Icons.keyboard_arrow_right_rounded, color: open ? _kRed : Colors.white38, size: 18),
                ),
              ],
            ),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 190),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: open ? Column(mainAxisSize: MainAxisSize.min, children: children) : const SizedBox.shrink(),
        ),
      ],
    );
  }

  Widget _item(IconData icon, String label, VoidCallback onTap, {int count = 0}) {
    return ListTile(
      dense: true,
      contentPadding: const EdgeInsets.only(left: 22, right: 14),
      leading: Icon(icon, color: _kRed, size: 19),
      title: Text(label, style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600)),
      trailing: count > 0
          ? Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(color: _kRed, borderRadius: BorderRadius.circular(10)),
              child: Text('$count', style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
            )
          : null,
      onTap: onTap,
    );
  }
}
