enum JobStatus { queued, downloading, paused, completed, failed }

class DownloadJob {
  final String id;
  final String url;
  final String title;
  final String thumbnail;
  final bool audioOnly;
  final String quality;
  JobStatus status;
  double progress; // 0.0 .. 1.0
  double downloadedMb;
  double totalMb;
  String? error;

  DownloadJob({
    required this.id,
    required this.url,
    required this.title,
    this.thumbnail = '',
    required this.audioOnly,
    required this.quality,
    this.status = JobStatus.queued,
    this.progress = 0.0,
    this.downloadedMb = 0.0,
    this.totalMb = 0.0,
    this.error,
  });

  factory DownloadJob.fromNativeMap(Map<String, dynamic> m) {
    final stStr = (m['status'] as String?) ?? 'queued';
    final st = JobStatus.values.firstWhere((s) => s.name == stStr, orElse: () => JobStatus.queued);
    final errStr = (m['errorText'] as String?) ?? '';
    return DownloadJob(
      id: (m['jobId'] as String?) ?? '',
      url: (m['url'] as String?) ?? '',
      title: (m['title'] as String?) ?? 'Media',
      thumbnail: (m['thumbnail'] as String?) ?? '',
      audioOnly: (m['audioOnly'] as bool?) ?? false,
      quality: (m['quality'] as String?) ?? 'best',
      status: st,
      progress: ((m['progress'] as num?) ?? 0.0).toDouble().clamp(0.0, 1.0),
      downloadedMb: ((m['downloadedMb'] as num?) ?? 0.0).toDouble(),
      totalMb: ((m['totalMb'] as num?) ?? 0.0).toDouble(),
      error: errStr.isNotEmpty ? errStr : null,
    );
  }
}

class HistoryItem {
  final String id;
  String title;
  final String url;
  String fileName;
  String localPath;
  final String downloadsPath;
  final int sizeBytes;
  final String mime;
  final bool audioOnly;
  final String quality;
  final String thumbnail;
  final DateTime completedAt;

  HistoryItem({
    required this.id,
    required this.title,
    required this.url,
    required this.fileName,
    required this.localPath,
    required this.downloadsPath,
    required this.sizeBytes,
    required this.mime,
    required this.audioOnly,
    required this.quality,
    required this.thumbnail,
    required this.completedAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'url': url,
        'fileName': fileName,
        'localPath': localPath,
        'downloadsPath': downloadsPath,
        'sizeBytes': sizeBytes,
        'mime': mime,
        'audioOnly': audioOnly,
        'quality': quality,
        'thumbnail': thumbnail,
        'completedAt': completedAt.toIso8601String(),
      };

  factory HistoryItem.fromJson(Map<String, dynamic> j) => HistoryItem(
        id: (j['id'] as String?) ?? '',
        title: (j['title'] as String?) ?? 'Media',
        url: (j['url'] as String?) ?? '',
        fileName: (j['fileName'] as String?) ?? '',
        localPath: (j['localPath'] as String?) ?? '',
        downloadsPath: (j['downloadsPath'] as String?) ?? 'Downloads/Void Pull',
        sizeBytes: (j['sizeBytes'] as num?)?.toInt() ?? 0,
        mime: (j['mime'] as String?) ?? 'video/mp4',
        audioOnly: (j['audioOnly'] as bool?) ?? false,
        quality: (j['quality'] as String?) ?? 'best',
        thumbnail: (j['thumbnail'] as String?) ?? '',
        completedAt: DateTime.tryParse((j['completedAt'] as String?) ?? '') ?? DateTime.now(),
      );
}

class DetectedMediaUrl {
  final String url;
  final String platform;
  const DetectedMediaUrl({required this.url, required this.platform});
}

class UrlDetector {
  static final RegExp _urlRegex = RegExp(r'https?://[^\s<>"]+', caseSensitive: false);

  static const Map<String, String> _supportedHosts = {
    'youtube.com': 'YouTube',
    'youtu.be': 'YouTube',
    'music.youtube.com': 'YouTube Music',
    'tiktok.com': 'TikTok',
    'vm.tiktok.com': 'TikTok',
    'vt.tiktok.com': 'TikTok',
    'facebook.com': 'Facebook',
    'fb.watch': 'Facebook',
    'm.facebook.com': 'Facebook',
    'instagram.com': 'Instagram',
    'instagr.am': 'Instagram',
    'x.com': 'X / Twitter',
    'twitter.com': 'X / Twitter',
    'reddit.com': 'Reddit',
    'redd.it': 'Reddit',
    'soundcloud.com': 'SoundCloud',
    'vimeo.com': 'Vimeo',
    'twitch.tv': 'Twitch',
    'clips.twitch.tv': 'Twitch',
    'dailymotion.com': 'Dailymotion',
    'bilibili.com': 'Bilibili',
    'b23.tv': 'Bilibili',
    'pinterest.com': 'Pinterest',
    'pin.it': 'Pinterest',
    'bandcamp.com': 'Bandcamp',
    'rumble.com': 'Rumble',
    'streamable.com': 'Streamable',
  };

  static DetectedMediaUrl? detect(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final match = _urlRegex.firstMatch(raw);
    if (match == null) return null;
    final url = match.group(0)!.replaceAll(RegExp(r'[),.;!?]+$'), '');
    final uri = Uri.tryParse(url);
    if (uri == null || uri.host.isEmpty) return null;
    final host = uri.host.toLowerCase().replaceFirst(RegExp(r'^www\.'), '');
    for (final entry in _supportedHosts.entries) {
      if (host == entry.key || host.endsWith('.${entry.key}')) {
        return DetectedMediaUrl(url: url, platform: entry.value);
      }
    }
    return null;
  }
}

String formatBytes(int bytes) {
  if (bytes <= 0) return '—';
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  if (bytes < 1024 * 1024 * 1024) return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
}

String formatDuration(int seconds) {
  if (seconds <= 0) return '0:00';
  final h = seconds ~/ 3600;
  final m = (seconds % 3600) ~/ 60;
  final s = seconds % 60;
  if (h > 0) return '$h:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  return '$m:${s.toString().padLeft(2, '0')}';
}
