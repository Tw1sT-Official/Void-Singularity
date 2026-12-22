import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/singularity_models.dart';
import '../services/native_bridge.dart';
import '../services/singularity_state.dart';
import '../widgets/singularity_drawer.dart';
import 'downloads_screen.dart';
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
  DetectedMediaUrl? _clipboardDetected;
  String? _dismissedClipboardUrl;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.state.addListener(_onState);
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkClipboard());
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
      widget.state.syncActiveBackgroundTasks();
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

  Future<void> _openSmartPreviewSheet(String rawUrl, {String? platformHint}) async {
    final url = rawUrl.trim();
    if (url.isEmpty) return;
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

    final renameCtrl = TextEditingController();
    bool audioOnly = widget.state.defaultAudioOnly;
    String selectedQuality = audioOnly ? widget.state.defaultAudioQuality : widget.state.defaultVideoQuality;
    bool startedFetch = false;

    await showDialog(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.72),
      builder: (ctx) => Dialog(
        backgroundColor: const Color(0xFF101018),
        insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: _kRed.withValues(alpha: 0.55), width: 1.3),
        ),
        child: StatefulBuilder(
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
                    renameCtrl.text = title;
                    videoOpts = (res['videoOptions'] as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
                    audioOpts = (res['audioOptions'] as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
                    if (!audioOnly && videoOpts.isNotEmpty) {
                      if (!videoOpts.any((o) => o['quality'] == selectedQuality)) {
                        selectedQuality = (videoOpts.first['quality'] as String?) ?? 'best';
                      }
                    }
                  } else {
                    fetchError = (res['error'] as String?) ?? 'Could not preview link (you can still pull directly).';
                    title = platformHint != null ? '$platformHint Media' : 'Direct Media';
                    renameCtrl.text = title;
                  }
                });
              });
            }

            final activeOpts = audioOnly ? audioOpts : videoOpts;

            return ConstrainedBox(
              constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.82),
              child: SingleChildScrollView(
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
                        IconButton(icon: const Icon(Icons.close_rounded, color: Colors.white54, size: 20), onPressed: () => Navigator.pop(ctx)),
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
                            Text('Scanning link for formats & sizes...', style: TextStyle(color: Colors.white60, fontSize: 12)),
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
                                ? Image.network(thumbnail, width: 104, height: 64, fit: BoxFit.cover, errorBuilder: (_, _, _) => _thumbPlaceholder())
                                : _thumbPlaceholder(),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                                const SizedBox(height: 4),
                                Text('${uploader.isNotEmpty ? "$uploader • " : ""}${duration > 0 ? formatDuration(duration) : "Ready"}', style: const TextStyle(color: Colors.white54, fontSize: 11)),
                              ],
                            ),
                          ),
                        ],
                      ),
                      if (fetchError != null) ...[
                        const SizedBox(height: 8),
                        Text(fetchError!, style: const TextStyle(color: Colors.amberAccent, fontSize: 11)),
                      ],
                      const SizedBox(height: 12),

                      // EDITABLE FILENAME BEFORE PULLING
                      TextField(
                        controller: renameCtrl,
                        style: const TextStyle(color: Colors.white, fontSize: 13),
                        decoration: InputDecoration(
                          labelText: 'Filename',
                          labelStyle: const TextStyle(color: Colors.white54, fontSize: 11),
                          filled: true,
                          fillColor: const Color(0xFF181826),
                          isDense: true,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: _kRed)),
                        ),
                      ),
                      const SizedBox(height: 12),

                      Row(
                        children: [
                          Expanded(
                            child: _formatTab(Icons.videocam_rounded, 'VIDEO (MP4)', !audioOnly, () {
                              setM(() {
                                audioOnly = false;
                                selectedQuality = videoOpts.isNotEmpty ? ((videoOpts.first['quality'] as String?) ?? 'best') : widget.state.defaultVideoQuality;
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
                          label: Text('PULL ${audioOnly ? "MP3" : "MP4"} (${selectedQuality.toUpperCase()})', style: const TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1.1)),
                          onPressed: () {
                            final finalName = renameCtrl.text.trim().isEmpty ? title : renameCtrl.text.trim();
                            widget.state.enqueueDownload(
                              url: url,
                              customName: finalName,
                              thumbnail: thumbnail,
                              audioOnly: audioOnly,
                              quality: selectedQuality,
                            );
                            // Auto-clear URL input box immediately after starting download!
                            _urlCtrl.clear();
                            Navigator.pop(ctx);
                            setState(() {});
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
      ),
    );
    renameCtrl.dispose();
  }

  Widget _thumbPlaceholder() {
    return Container(width: 104, height: 64, color: const Color(0xFF1A1A28), child: const Icon(Icons.cyclone_rounded, color: _kRed, size: 28));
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
        searchQuery: '',
        onSearchSubmit: (q) => Navigator.push(context, MaterialPageRoute(builder: (_) => DownloadsScreen(state: s, initialQuery: q))),
        onOpenDownloads: () => Navigator.push(context, MaterialPageRoute(builder: (_) => DownloadsScreen(state: s))),
        onOpenSettings: () => Navigator.push(context, MaterialPageRoute(builder: (_) => SingularitySettingsScreen(state: s))),
      ),
      appBar: AppBar(
        backgroundColor: const Color(0xFF101018),
        foregroundColor: Colors.white,
        title: Row(
          children: [
            Image.asset('assets/app_icon.png', width: 26, height: 26),
            const SizedBox(width: 9),
            const Text('VOID PULL', style: TextStyle(color: _kRed, fontWeight: FontWeight.w900, fontSize: 15.5, letterSpacing: 1.7)),
          ],
        ),
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 20, 18, 92),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight - 112),
              child: Column(
                mainAxisAlignment: s.queue.isEmpty ? MainAxisAlignment.center : MainAxisAlignment.start,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (s.queue.isNotEmpty) const SizedBox(height: 28),
                  // CENTERED HERO: URL FIELD + DOWNLOAD BUTTON IN THE MIDDLE OF THE SCREEN
                  Column(
                    children: [
                      Image.asset('assets/app_icon.png', width: 58, height: 58),
                      const SizedBox(height: 12),
                      const Text(
                        'READY TO PULL',
                        style: TextStyle(
                          color: _kRed,
                          fontWeight: FontWeight.w900,
                          fontSize: 17,
                          letterSpacing: 2.0,
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Paste a media link or copy a URL for Quick-Pull',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.white54, fontSize: 12),
                      ),
                    ],
                  ),
                  const SizedBox(height: 22),

                  // CLEAN URL INPUT + PULL BUTTON
                  TextField(
                    controller: _urlCtrl,
                    style: const TextStyle(color: Colors.white, fontSize: 13.5),
                    decoration: InputDecoration(
                      hintText: 'Paste YouTube, TikTok, FB, IG, Reddit, or SoundCloud link...',
                      hintStyle: const TextStyle(color: Colors.white38, fontSize: 12),
                      filled: true,
                      fillColor: _kSurface,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: _kRed, width: 1.4),
                      ),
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
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 48,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _kRed,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      icon: const Icon(Icons.download_rounded),
                      label: const Text('PREVIEW & DOWNLOAD', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, letterSpacing: 1.1)),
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

                  if (s.queue.isNotEmpty) ...[
                    const SizedBox(height: 28),
                    Row(
                      children: [
                        Text('ACTIVE DOWNLOADS (${s.queue.length})', style: const TextStyle(color: Colors.white54, fontSize: 10.5, fontWeight: FontWeight.w900, letterSpacing: 1.2)),
                        const Spacer(),
                        if (s.queue.any((j) => j.status == JobStatus.completed || j.status == JobStatus.failed))
                          GestureDetector(
                            onTap: s.clearFinishedJobs,
                            child: const Text('CLEAR FINISHED', style: TextStyle(color: _kRed, fontSize: 10, fontWeight: FontWeight.bold)),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    for (final job in s.queue) _cleanQueueCard(job, s),
                  ],
                ],
              ),
            ),
          );
        },
      ),

      // IN-APP QUICK-PULL FAB WHEN CLIPBOARD HAS SUPPORTED LINK
      floatingActionButton: _clipboardDetected != null
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                FloatingActionButton.extended(
                  heroTag: 'quick_pull_fab',
                  backgroundColor: _kRed,
                  foregroundColor: Colors.white,
                  icon: const Icon(Icons.cyclone_rounded),
                  label: Text('PULL ${_clipboardDetected!.platform.toUpperCase()} LINK', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 11.5, letterSpacing: 0.9)),
                  onPressed: () => _openSmartPreviewSheet(_clipboardDetected!.url, platformHint: _clipboardDetected!.platform),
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

  /// Ultra-clean download card: ONLY Filename, %, MB downloaded / Total MB, and Pause/Resume.
  /// Shows human-readable error text ONLY if failed!
  Widget _cleanQueueCard(DownloadJob job, SingularityState s) {
    final isDone = job.status == JobStatus.completed;
    final isPaused = job.status == JobStatus.paused;
    final isFailed = job.status == JobStatus.failed;
    final color = isDone
        ? const Color(0xFF22C55E)
        : isFailed
            ? Colors.amberAccent
            : isPaused
                ? Colors.cyanAccent
                : _kRed;

    final pct = (job.progress * 100).round();
    final mbText = job.totalMb > 0
        ? '${job.downloadedMb.toStringAsFixed(1)} MB / ${job.totalMb.toStringAsFixed(1)} MB'
        : (isDone ? 'Complete' : (isPaused ? 'Paused' : 'Connecting...'));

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
              Expanded(
                child: Text(job.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
              ),
              if (job.status == JobStatus.downloading)
                IconButton(
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                  tooltip: 'Pause',
                  icon: const Icon(Icons.pause_circle_outline_rounded, color: Colors.white70, size: 22),
                  onPressed: () => s.pauseJob(job.id),
                )
              else if (isPaused || isFailed)
                IconButton(
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                  tooltip: isPaused ? 'Resume' : 'Retry',
                  icon: Icon(isPaused ? Icons.play_circle_outline_rounded : Icons.refresh_rounded, color: color, size: 22),
                  onPressed: () => s.resumeJob(job.id),
                ),
              IconButton(
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                tooltip: 'Remove',
                icon: const Icon(Icons.close_rounded, color: Colors.white38, size: 18),
                onPressed: () => s.removeJob(job.id),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: (job.status == JobStatus.downloading && job.progress == 0) ? null : job.progress,
              minHeight: 5,
              color: color,
              backgroundColor: Colors.white10,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Text(mbText, style: const TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w600)),
              const Spacer(),
              Text('$pct%', style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w900)),
            ],
          ),
          if (isFailed && job.error != null) ...[
            const SizedBox(height: 6),
            Text(job.error!, style: const TextStyle(color: Colors.amberAccent, fontSize: 11.5, fontWeight: FontWeight.w600)),
          ],
        ],
      ),
    );
  }
}
