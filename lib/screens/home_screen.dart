import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/singularity_models.dart';
import '../services/native_bridge.dart';
import '../services/singularity_state.dart';
import '../widgets/singularity_drawer.dart';
import 'settings_screen.dart';

class HomeScreen extends StatefulWidget {
  final SingularityState state;
  const HomeScreen({super.key, required this.state});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  static const Color _kBg = Color(0xFF0A0A10);
  static const Color _kSurface = Color(0xFF12121C);
  static const Color _kRed = Color(0xFFFF1A2E);

  final TextEditingController _urlCtrl = TextEditingController();
  int _tabIdx = 0; // 0 = Pull & Queue, 1 = History
  String _historySearch = '';

  // Smart Clipboard URL Detection + Quick-Pull FAB
  DetectedMediaUrl? _clipboardDetected;
  String? _dismissedClipboardUrl;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.state.addListener(_onState);

    NativeBridge.registerCallbacks(
      onSharedUrl: (sharedText) {
        final det = UrlDetector.detect(sharedText);
        if (det != null && mounted) {
          _openSmartPreviewSheet(det.url, platformHint: det.platform);
        }
      },
    );

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final initialShared = await NativeBridge.getInitialSharedText();
      if (initialShared != null && initialShared.isNotEmpty) {
        final det = UrlDetector.detect(initialShared);
        if (det != null && mounted) {
          _openSmartPreviewSheet(det.url, platformHint: det.platform);
          return;
        }
      }
      _checkClipboard();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.state.removeListener(_onState);
    _urlCtrl.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkClipboard();
    }
  }

  void _onState() {
    if (mounted) setState(() {});
  }

  Future<void> _checkClipboard() async {
    if (!widget.state.autoDetectClipboard) {
      if (_clipboardDetected != null) setState(() => _clipboardDetected = null);
      return;
    }
    try {
      final data = await Clipboard.getData('text/plain');
      final det = UrlDetector.detect(data?.text);
      if (!mounted) return;
      if (det != null && det.url != _dismissedClipboardUrl) {
        setState(() => _clipboardDetected = det);
      } else if (det == null && _clipboardDetected != null) {
        setState(() => _clipboardDetected = null);
      }
    } catch (_) {}
  }

  Future<void> _handleEngineUpdate() async {
    final msg = await widget.state.updateEngine();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _openSmartPreviewSheet(String rawUrl, {String? platformHint}) async {
    final url = rawUrl.trim();
    if (url.isEmpty) return;
    _urlCtrl.text = url;
    _dismissedClipboardUrl = url;
    setState(() => _clipboardDetected = null);

    bool loading = true;
    String? fetchError;
    String title = 'Fetching media info...';
    String thumbnail = '';
    String uploader = '';
    int duration = 0;
    List<Map<String, dynamic>> videoOpts = [];
    List<Map<String, dynamic>> audioOpts = [];

    bool audioOnly = widget.state.defaultAudioOnly;
    String selectedQuality = audioOnly ? widget.state.defaultAudioQuality : widget.state.defaultVideoQuality;
    bool startedFetch = false;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF101018),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setM) {
          if (!startedFetch) {
            startedFetch = true;
            NativeBridge.ytdlpFetchInfo(url).then((res) {
              if (!ctx.mounted) return;
              setM(() {
                loading = false;
                if (res['ok'] == true) {
                  title = (res['title'] as String?) ?? 'Media';
                  thumbnail = (res['thumbnail'] as String?) ?? '';
                  uploader = (res['uploader'] as String?) ?? '';
                  duration = (res['duration'] as num?)?.toInt() ?? 0;
                  videoOpts = (res['videoOptions'] as List? ?? [])
                      .map((e) => Map<String, dynamic>.from(e as Map))
                      .toList();
                  audioOpts = (res['audioOptions'] as List? ?? [])
                      .map((e) => Map<String, dynamic>.from(e as Map))
                      .toList();
                  if (!audioOnly && videoOpts.isNotEmpty) {
                    final hasDef = videoOpts.any((o) => o['quality'] == selectedQuality);
                    if (!hasDef) selectedQuality = (videoOpts.first['quality'] as String?) ?? 'best';
                  }
                } else {
                  fetchError = (res['error'] as String?) ?? 'Could not preview link (you can still try direct download)';
                  title = platformHint != null ? '$platformHint Media' : 'Direct Media Link';
                }
              });
            });
          }

          final activeOpts = audioOnly ? audioOpts : videoOpts;

          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.cyclone_rounded, color: _kRed, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          platformHint != null ? 'SMART PREVIEW • ${platformHint.toUpperCase()}' : 'SMART PREVIEW',
                          style: const TextStyle(color: _kRed, fontWeight: FontWeight.w900, fontSize: 12, letterSpacing: 1.3),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded, color: Colors.white54, size: 20),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  const Divider(color: Colors.white12),

                  if (loading)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 28),
                      child: Column(
                        children: [
                          CircularProgressIndicator(color: _kRed),
                          SizedBox(height: 12),
                          Text('Scanning event horizon for formats & sizes...', style: TextStyle(color: Colors.white60, fontSize: 12)),
                        ],
                      ),
                    )
                  else ...[
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: thumbnail.isNotEmpty
                              ? Image.network(
                                  thumbnail,
                                  width: 108,
                                  height: 68,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => _thumbPlaceholder(),
                                )
                              : _thumbPlaceholder(),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13.5)),
                              const SizedBox(height: 4),
                              Text(
                                '${uploader.isNotEmpty ? "$uploader • " : ""}${duration > 0 ? formatDuration(duration) : "Ready"}',
                                style: const TextStyle(color: Colors.white54, fontSize: 11),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (fetchError != null) ...[
                      const SizedBox(height: 8),
                      Text(fetchError!, style: const TextStyle(color: Colors.amberAccent, fontSize: 11)),
                    ],
                    const SizedBox(height: 14),

                    // VIDEO vs AUDIO TOGGLE
                    Row(
                      children: [
                        Expanded(
                          child: _formatTab(Icons.videocam_rounded, 'VIDEO (MP4)', !audioOnly, () {
                            setM(() {
                              audioOnly = false;
                              selectedQuality = videoOpts.isNotEmpty
                                  ? ((videoOpts.first['quality'] as String?) ?? 'best')
                                  : widget.state.defaultVideoQuality;
                            });
                          }),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _formatTab(Icons.music_note_rounded, 'AUDIO (MP3)', audioOnly, () {
                            setM(() {
                              audioOnly = true;
                              selectedQuality = widget.state.defaultAudioQuality;
                            });
                          }),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // QUALITY CHIPS
                    const Text('SELECT QUALITY', style: TextStyle(color: Colors.white54, fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 1.2)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (activeOpts.isEmpty)
                          for (final q in (audioOnly ? ['320kbps', '192kbps', '128kbps'] : ['best', '1080p', '720p', '480p', '360p']))
                            ChoiceChip(
                              label: Text(q.toUpperCase()),
                              selected: selectedQuality == q,
                              selectedColor: _kRed,
                              backgroundColor: const Color(0xFF181826),
                              onSelected: (_) => setM(() => selectedQuality = q),
                            )
                        else
                          for (final o in activeOpts)
                            ChoiceChip(
                              label: Text(
                                '${(o['quality'] as String? ?? 'best').toUpperCase()}${((o['sizeBytes'] as num?)?.toInt() ?? 0) > 0 ? " • ~${formatBytes((o['sizeBytes'] as num).toInt())}" : ""}',
                                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                              ),
                              selected: selectedQuality == o['quality'],
                              selectedColor: _kRed,
                              backgroundColor: const Color(0xFF181826),
                              onSelected: (_) => setM(() => selectedQuality = (o['quality'] as String?) ?? 'best'),
                            ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    SizedBox(
                      height: 48,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _kRed,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        icon: const Icon(Icons.download_rounded),
                        label: Text(
                          'PULL ${audioOnly ? "MP3" : "MP4"} (${selectedQuality.toUpperCase()})',
                          style: const TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1.1),
                        ),
                        onPressed: () {
                          widget.state.enqueueDownload(
                            url: url,
                            title: title,
                            thumbnail: thumbnail,
                            audioOnly: audioOnly,
                            quality: selectedQuality,
                          );
                          Navigator.pop(ctx);
                          setState(() => _tabIdx = 0);
                        },
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _thumbPlaceholder() {
    return Container(
      width: 108,
      height: 68,
      color: const Color(0xFF1A1A28),
      child: const Icon(Icons.cyclone_rounded, color: _kRed, size: 28),
    );
  }

  Widget _formatTab(IconData icon, String label, bool active, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: active ? _kRed.withValues(alpha: 0.22) : const Color(0xFF161622),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: active ? _kRed : Colors.white12, width: active ? 1.5 : 1),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: active ? _kRed : Colors.white54, size: 17),
            const SizedBox(width: 6),
            Text(label, style: TextStyle(color: active ? Colors.white : Colors.white60, fontSize: 11.5, fontWeight: FontWeight.w900)),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    return Scaffold(
      backgroundColor: _kBg,
      drawerEdgeDragWidth: 42,
      drawer: SingularityDrawer(
        state: s,
        searchQuery: _historySearch,
        onSearchChanged: (q) => setState(() {
          _historySearch = q;
          if (q.isNotEmpty) _tabIdx = 1;
        }),
        onSwitchToPull: () => setState(() => _tabIdx = 0),
        onSwitchToHistory: () => setState(() => _tabIdx = 1),
        onUpdateEngine: _handleEngineUpdate,
        onOpenSettings: () => Navigator.push(context, MaterialPageRoute(builder: (_) => SingularitySettingsScreen(state: s))),
      ),
      appBar: AppBar(
        backgroundColor: const Color(0xFF101018),
        foregroundColor: Colors.white,
        title: Row(
          children: [
            Image.asset('assets/app_icon.png', width: 26, height: 26),
            const SizedBox(width: 9),
            const Expanded(
              child: Text('VOID SINGULARITY', style: TextStyle(color: _kRed, fontWeight: FontWeight.w900, fontSize: 14.5, letterSpacing: 1.5), overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_rounded, color: Colors.white70),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => SingularitySettingsScreen(state: s))),
          ),
        ],
      ),
      body: Column(
        children: [
          // TOP MODE SWITCH: PULL & QUEUE | HISTORY
          Container(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
            color: const Color(0xFF0E0E17),
            child: Row(
              children: [
                Expanded(child: _topTab(0, Icons.cyclone_rounded, 'PULL & QUEUE (${s.queue.length})')),
                const SizedBox(width: 8),
                Expanded(child: _topTab(1, Icons.history_rounded, 'HISTORY (${s.history.length})')),
              ],
            ),
          ),

          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: _tabIdx == 0 ? _buildPullAndQueue(s) : _buildHistoryTab(s),
            ),
          ),
        ],
      ),

      // SMART CLIPBOARD QUICK-PULL FAB!
      floatingActionButton: _clipboardDetected != null
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                FloatingActionButton.extended(
                  heroTag: 'quick_pull_fab',
                  backgroundColor: _kRed,
                  foregroundColor: Colors.white,
                  icon: const Icon(Icons.cyclone_rounded),
                  label: Text(
                    'PULL ${_clipboardDetected!.platform.toUpperCase()} LINK',
                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 11.5, letterSpacing: 0.9),
                  ),
                  onPressed: () => _openSmartPreviewSheet(
                    _clipboardDetected!.url,
                    platformHint: _clipboardDetected!.platform,
                  ),
                ),
                const SizedBox(width: 6),
                FloatingActionButton.small(
                  heroTag: 'dismiss_clip_fab',
                  backgroundColor: const Color(0xFF181826),
                  foregroundColor: Colors.white70,
                  onPressed: () => setState(() {
                    _dismissedClipboardUrl = _clipboardDetected!.url;
                    _clipboardDetected = null;
                  }),
                  child: const Icon(Icons.close_rounded, size: 18),
                ),
              ],
            )
          : null,
    );
  }

  Widget _topTab(int idx, IconData icon, String label) {
    final active = _tabIdx == idx;
    return GestureDetector(
      onTap: () => setState(() => _tabIdx = idx),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          color: active ? _kRed.withValues(alpha: 0.2) : const Color(0xFF141420),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: active ? _kRed : Colors.white10),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: active ? _kRed : Colors.white54, size: 16),
            const SizedBox(width: 6),
            Text(label, style: TextStyle(color: active ? Colors.white : Colors.white60, fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 0.8)),
          ],
        ),
      ),
    );
  }

  Widget _buildPullAndQueue(SingularityState s) {
    return ListView(
      key: const ValueKey('tab_pull'),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 90),
      children: [
        // ENGINE STATUS BANNER
        Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            color: _kSurface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _kRed.withValues(alpha: 0.45)),
          ),
          child: Row(
            children: [
              Icon(s.engineReady ? Icons.bolt_rounded : Icons.hourglass_top_rounded, color: s.engineReady ? const Color(0xFF22C55E) : _kRed),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('SINGULARITY ENGINE', style: TextStyle(color: Colors.white54, fontSize: 9.5, fontWeight: FontWeight.w900, letterSpacing: 1.2)),
                    Text(s.engineVersion, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
                  ],
                ),
              ),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: _kRed,
                  side: BorderSide(color: _kRed.withValues(alpha: 0.65)),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                ),
                onPressed: s.engineUpdating ? null : _handleEngineUpdate,
                child: s.engineUpdating
                    ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(color: _kRed, strokeWidth: 2))
                    : const Text('UPDATE', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // URL INPUT CARD
        TextField(
          controller: _urlCtrl,
          style: const TextStyle(color: Colors.white, fontSize: 13),
          decoration: InputDecoration(
            hintText: 'Paste YouTube, TikTok, FB, IG, Reddit, or SoundCloud link...',
            hintStyle: const TextStyle(color: Colors.white38, fontSize: 12),
            filled: true,
            fillColor: _kSurface,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: _kRed)),
            suffixIcon: IconButton(
              tooltip: 'Paste from Clipboard',
              icon: const Icon(Icons.content_paste_rounded, color: _kRed),
              onPressed: () async {
                final data = await Clipboard.getData('text/plain');
                if (data?.text != null && data!.text!.trim().isNotEmpty) {
                  final det = UrlDetector.detect(data.text);
                  _urlCtrl.text = det?.url ?? data.text!.trim();
                  setState(() {});
                }
              },
            ),
          ),
        ),
        const SizedBox(height: 10),

        SizedBox(
          height: 46,
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: _kRed,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            icon: const Icon(Icons.cyclone_rounded),
            label: const Text('PREVIEW & PICK QUALITY', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5, letterSpacing: 1.1)),
            onPressed: () {
              final raw = _urlCtrl.text.trim();
              if (raw.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Paste a media URL first!')));
                return;
              }
              final det = UrlDetector.detect(raw);
              _openSmartPreviewSheet(det?.url ?? raw, platformHint: det?.platform);
            },
          ),
        ),
        const SizedBox(height: 18),

        // ACTIVE QUEUE
        Row(
          children: [
            Text('DOWNLOAD QUEUE (${s.queue.length})', style: const TextStyle(color: Colors.white54, fontSize: 10.5, fontWeight: FontWeight.w900, letterSpacing: 1.2)),
            const Spacer(),
            if (s.queue.any((j) => j.status == JobStatus.completed || j.status == JobStatus.failed))
              GestureDetector(
                onTap: s.clearFinishedJobs,
                child: const Text('CLEAR FINISHED', style: TextStyle(color: _kRed, fontSize: 10, fontWeight: FontWeight.bold)),
              ),
          ],
        ),
        const SizedBox(height: 8),

        if (s.queue.isEmpty)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 34, horizontal: 18),
            decoration: BoxDecoration(
              color: _kSurface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white10),
            ),
            child: const Column(
              children: [
                Icon(Icons.cyclone_rounded, color: Colors.white24, size: 42),
                SizedBox(height: 10),
                Text('Singularity Idle', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold, fontSize: 14)),
                SizedBox(height: 4),
                Text(
                  'Copy any supported video link for the Quick-Pull FAB, or tap Share → Void Singularity from YouTube, TikTok, Facebook, or Chrome.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white38, fontSize: 11.5, height: 1.4),
                ),
              ],
            ),
          )
        else
          for (final job in s.queue) _queueCard(job),
      ],
    );
  }

  Widget _queueCard(DownloadJob job) {
    final color = job.status == JobStatus.completed
        ? const Color(0xFF22C55E)
        : job.status == JobStatus.failed
            ? Colors.amberAccent
            : _kRed;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _kSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(job.audioOnly ? Icons.music_note_rounded : Icons.videocam_rounded, color: color, size: 18),
              const SizedBox(width: 8),
              Expanded(child: Text(job.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13))),
              Text(job.quality.toUpperCase(), style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.w900)),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: job.status == JobStatus.downloading && job.progress == 0 ? null : job.progress,
              minHeight: 5,
              color: color,
              backgroundColor: Colors.white10,
            ),
          ),
          const SizedBox(height: 6),
          Text(job.statusLine, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white54, fontSize: 10.5)),
        ],
      ),
    );
  }

  Widget _buildHistoryTab(SingularityState s) {
    final items = s.history.where((h) {
      if (_historySearch.trim().isEmpty) return true;
      final q = _historySearch.trim().toLowerCase();
      return h.title.toLowerCase().contains(q) || h.fileName.toLowerCase().contains(q);
    }).toList();

    return ListView(
      key: const ValueKey('tab_hist'),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
      children: [
        if (items.isNotEmpty)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    backgroundColor: _kSurface,
                    title: const Text('Clear History?', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                    content: const Text('Remove all items from Void Singularity history?', style: TextStyle(color: Colors.white70)),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('CANCEL', style: TextStyle(color: Colors.white54))),
                      ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: _kRed, foregroundColor: Colors.white), onPressed: () => Navigator.pop(ctx, true), child: const Text('CLEAR')),
                    ],
                  ),
                );
                if (ok == true) await s.clearAllHistory();
              },
              child: const Text('CLEAR ALL', style: TextStyle(color: _kRed, fontSize: 11, fontWeight: FontWeight.bold)),
            ),
          ),
        if (items.isEmpty)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 42),
            decoration: BoxDecoration(color: _kSurface, borderRadius: BorderRadius.circular(14), border: Border.all(color: Colors.white10)),
            child: const Column(
              children: [
                Icon(Icons.history_rounded, color: Colors.white24, size: 40),
                SizedBox(height: 8),
                Text('No downloads yet', style: TextStyle(color: Colors.white60, fontWeight: FontWeight.bold)),
              ],
            ),
          )
        else
          for (final h in items)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(color: _kSurface, borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.white10)),
              child: ListTile(
                dense: true,
                leading: Icon(h.audioOnly ? Icons.music_note_rounded : Icons.movie_rounded, color: _kRed),
                title: Text(h.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                subtitle: Text('${h.quality.toUpperCase()} • ${formatBytes(h.sizeBytes)} • ${h.downloadsPath}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white54, fontSize: 10.5)),
                onTap: () => NativeBridge.openFile(h.localPath, h.mime),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Share',
                      icon: const Icon(Icons.share_rounded, color: Colors.white70, size: 18),
                      onPressed: () => NativeBridge.shareFile(h.localPath, h.mime),
                    ),
                    IconButton(
                      tooltip: 'Delete',
                      icon: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent, size: 18),
                      onPressed: () => s.deleteHistoryItem(h.id),
                    ),
                  ],
                ),
              ),
            ),
      ],
    );
  }
}
