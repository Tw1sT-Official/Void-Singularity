import 'package:flutter/material.dart';
import '../models/singularity_models.dart';
import '../services/native_bridge.dart';
import '../services/singularity_state.dart';

class DownloadsScreen extends StatefulWidget {
  final SingularityState state;
  final String initialQuery;
  const DownloadsScreen({super.key, required this.state, this.initialQuery = ''});

  @override
  State<DownloadsScreen> createState() => _DownloadsScreenState();
}

class _DownloadsScreenState extends State<DownloadsScreen> {
  static const Color _kRed = Color(0xFFFF1A2E);
  static const Color _kSurface = Color(0xFF12121C);
  late final TextEditingController _searchCtrl;

  @override
  void initState() {
    super.initState();
    _searchCtrl = TextEditingController(text: widget.initialQuery);
    widget.state.addListener(_onUpdate);
  }

  @override
  void dispose() {
    widget.state.removeListener(_onUpdate);
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onUpdate() {
    if (mounted) setState(() {});
  }

  Future<void> _renameItem(HistoryItem item) async {
    final ctrl = TextEditingController(text: item.title);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _kSurface,
        title: const Text('RENAME DOWNLOAD', style: TextStyle(color: _kRed, fontWeight: FontWeight.w900, fontSize: 13.5, letterSpacing: 1.2)),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(labelText: 'New Filename', labelStyle: TextStyle(color: Colors.white54)),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('CANCEL', style: TextStyle(color: Colors.white54))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: _kRed, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('RENAME', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
    if (ok == true && ctrl.text.trim().isNotEmpty) {
      await widget.state.renameHistoryItem(item.id, ctrl.text.trim());
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = _searchCtrl.text.trim().toLowerCase();
    final items = widget.state.history.where((h) {
      if (q.isEmpty) return true;
      return h.title.toLowerCase().contains(q) || h.fileName.toLowerCase().contains(q);
    }).toList();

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
          title: Text('DOWNLOADS (${items.length})', style: const TextStyle(color: _kRed, fontWeight: FontWeight.w900, fontSize: 15, letterSpacing: 1.4)),
          actions: [
            if (widget.state.history.isNotEmpty)
              TextButton(
                onPressed: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      backgroundColor: _kSurface,
                      title: const Text('Clear All Downloads?', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                      content: const Text('Remove all items from Void Pull history?', style: TextStyle(color: Colors.white70)),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('CANCEL', style: TextStyle(color: Colors.white54))),
                        ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: _kRed, foregroundColor: Colors.white), onPressed: () => Navigator.pop(ctx, true), child: const Text('CLEAR')),
                      ],
                    ),
                  );
                  if (ok == true) await widget.state.clearAllHistory();
                },
                child: const Text('CLEAR', style: TextStyle(color: _kRed, fontSize: 11, fontWeight: FontWeight.bold)),
              ),
          ],
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
              child: TextField(
                controller: _searchCtrl,
                onChanged: (_) => setState(() {}),
                style: const TextStyle(color: Colors.white, fontSize: 13),
                decoration: InputDecoration(
                  hintText: 'Filter downloaded files...',
                  hintStyle: const TextStyle(color: Colors.white38, fontSize: 12),
                  filled: true,
                  fillColor: _kSurface,
                  isDense: true,
                  prefixIcon: const Icon(Icons.search_rounded, color: _kRed, size: 19),
                  suffixIcon: _searchCtrl.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.close_rounded, color: Colors.white54, size: 17),
                          onPressed: () {
                            _searchCtrl.clear();
                            setState(() {});
                          },
                        )
                      : null,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                ),
              ),
            ),
            Expanded(
              child: items.isEmpty
                  ? const Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.download_done_rounded, color: Colors.white24, size: 44),
                          SizedBox(height: 10),
                          Text('No downloads yet', style: TextStyle(color: Colors.white60, fontWeight: FontWeight.bold)),
                        ],
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(14, 6, 14, 24),
                      itemCount: items.length,
                      itemBuilder: (_, idx) {
                        final h = items[idx];
                        return Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          decoration: BoxDecoration(
                            color: _kSurface,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.white10),
                          ),
                          child: ListTile(
                            dense: true,
                            leading: Icon(h.audioOnly ? Icons.music_note_rounded : Icons.movie_rounded, color: _kRed),
                            title: Text(h.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                            subtitle: Text('${h.quality.toUpperCase()} • ${formatBytes(h.sizeBytes)} • ${h.downloadsPath}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white54, fontSize: 10.5)),
                            onTap: () => NativeBridge.openFile(h.localPath, h.mime),
                            trailing: PopupMenuButton<String>(
                              color: const Color(0xFF181826),
                              icon: const Icon(Icons.more_vert_rounded, color: Colors.white54, size: 19),
                              onSelected: (v) async {
                                if (v == 'open') await NativeBridge.openFile(h.localPath, h.mime);
                                if (v == 'rename') await _renameItem(h);
                                if (v == 'share') await NativeBridge.shareFile(h.localPath, h.mime);
                                if (v == 'del') await widget.state.deleteHistoryItem(h.id);
                              },
                              itemBuilder: (_) => const [
                                PopupMenuItem(value: 'open', child: Text('Open', style: TextStyle(color: Colors.white))),
                                PopupMenuItem(value: 'rename', child: Text('Rename', style: TextStyle(color: Colors.white))),
                                PopupMenuItem(value: 'share', child: Text('Share', style: TextStyle(color: Colors.white))),
                                PopupMenuItem(value: 'del', child: Text('Delete', style: TextStyle(color: Colors.redAccent))),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
