import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/singularity_models.dart';
import 'native_bridge.dart';

class SingularityState extends ChangeNotifier {
  SharedPreferences? _prefs;

  // Engine state
  bool engineReady = false;
  bool engineUpdating = false;
  String engineVersion = 'Initializing yt-dlp...';

  // Settings
  bool autoDetectClipboard = true;
  bool defaultAudioOnly = false;
  String defaultVideoQuality = '720p';
  String defaultAudioQuality = '192kbps';

  // Active queue & persisted history
  final List<DownloadJob> queue = [];
  List<HistoryItem> history = [];
  bool _runningQueue = false;

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    autoDetectClipboard = _prefs?.getBool('autoDetectClipboard') ?? true;
    defaultAudioOnly = _prefs?.getBool('defaultAudioOnly') ?? false;
    defaultVideoQuality = _prefs?.getString('defaultVideoQuality') ?? '720p';
    defaultAudioQuality = _prefs?.getString('defaultAudioQuality') ?? '192kbps';

    final rawHist = _prefs?.getString('downloadHistory');
    if (rawHist != null && rawHist.isNotEmpty) {
      try {
        final list = jsonDecode(rawHist) as List;
        history = list.map((e) => HistoryItem.fromJson(Map<String, dynamic>.from(e as Map))).toList();
      } catch (_) {}
    }

    NativeBridge.registerCallbacks(
      onProgress: (jobId, prog, eta, line) {
        final idx = queue.indexWhere((j) => j.id == jobId);
        if (idx >= 0) {
          if (prog >= 0) queue[idx].progress = (prog / 100.0).clamp(0.0, 1.0);
          queue[idx].etaSec = eta;
          if (line.trim().isNotEmpty) queue[idx].statusLine = line.trim();
          notifyListeners();
        }
      },
    );

    notifyListeners();
    await initEngine();
  }

  Future<void> initEngine() async {
    final res = await NativeBridge.ytdlpInit();
    if (res['ok'] == true) {
      engineReady = true;
      engineVersion = 'yt-dlp ${res['version'] ?? 'ready'}';
    } else {
      engineReady = false;
      engineVersion = 'Engine: ${res['error'] ?? 'Unavailable'}';
    }
    notifyListeners();
  }

  Future<String> updateEngine() async {
    engineUpdating = true;
    notifyListeners();
    final res = await NativeBridge.ytdlpUpdate();
    engineUpdating = false;
    if (res['ok'] == true) {
      engineReady = true;
      engineVersion = 'yt-dlp ${res['version'] ?? 'latest'}';
      notifyListeners();
      return 'Engine updated (${res['status'] ?? 'DONE'})';
    }
    notifyListeners();
    return 'Update failed: ${res['error'] ?? 'Unknown error'}';
  }

  void enqueueDownload({
    required String url,
    required String title,
    required String thumbnail,
    required bool audioOnly,
    required String quality,
  }) {
    final job = DownloadJob(
      id: 'job_${DateTime.now().microsecondsSinceEpoch}',
      url: url,
      title: title,
      thumbnail: thumbnail,
      audioOnly: audioOnly,
      quality: quality,
    );
    queue.insert(0, job);
    notifyListeners();
    _processQueue();
  }

  Future<void> _processQueue() async {
    if (_runningQueue) return;
    _runningQueue = true;
    while (true) {
      final nextIdx = queue.lastIndexWhere((j) => j.status == JobStatus.queued);
      if (nextIdx < 0) break;
      final job = queue[nextIdx];
      job.status = JobStatus.downloading;
      job.statusLine = 'Pulling media...';
      notifyListeners();

      final res = await NativeBridge.ytdlpDownload(
        jobId: job.id,
        url: job.url,
        audioOnly: job.audioOnly,
        quality: job.quality,
      );

      if (res['ok'] == true) {
        job.status = JobStatus.completed;
        job.progress = 1.0;
        job.statusLine = 'Saved to ${res['downloadsPath'] ?? 'Downloads/VoidSingularity'}';
        final item = HistoryItem(
          id: job.id,
          title: job.title,
          url: job.url,
          fileName: (res['fileName'] as String?) ?? '${job.title}.mp4',
          localPath: (res['localPath'] as String?) ?? '',
          downloadsPath: (res['downloadsPath'] as String?) ?? 'Downloads/VoidSingularity',
          sizeBytes: (res['sizeBytes'] as num?)?.toInt() ?? 0,
          mime: (res['mime'] as String?) ?? (job.audioOnly ? 'audio/mpeg' : 'video/mp4'),
          audioOnly: job.audioOnly,
          quality: job.quality,
          thumbnail: job.thumbnail,
          completedAt: DateTime.now(),
        );
        history.insert(0, item);
        await _saveHistory();
      } else {
        job.status = JobStatus.failed;
        job.error = (res['error'] as String?) ?? 'Download failed';
        job.statusLine = job.error!;
      }
      notifyListeners();
    }
    _runningQueue = false;
  }

  void clearFinishedJobs() {
    queue.removeWhere((j) => j.status == JobStatus.completed || j.status == JobStatus.failed);
    notifyListeners();
  }

  Future<void> deleteHistoryItem(String id) async {
    final idx = history.indexWhere((h) => h.id == id);
    if (idx >= 0) {
      final path = history[idx].localPath;
      if (path.isNotEmpty) {
        try {
          final f = File(path);
          if (await f.exists()) await f.delete();
        } catch (_) {}
      }
      history.removeAt(idx);
      await _saveHistory();
      notifyListeners();
    }
  }

  Future<void> clearAllHistory() async {
    for (final h in history) {
      if (h.localPath.isNotEmpty) {
        try {
          final f = File(h.localPath);
          if (await f.exists()) await f.delete();
        } catch (_) {}
      }
    }
    history.clear();
    await _saveHistory();
    notifyListeners();
  }

  Future<void> _saveHistory() async {
    await _prefs?.setString('downloadHistory', jsonEncode(history.map((e) => e.toJson()).toList()));
  }

  void setAutoDetectClipboard(bool v) {
    autoDetectClipboard = v;
    _prefs?.setBool('autoDetectClipboard', v);
    notifyListeners();
  }

  void setDefaultAudioOnly(bool v) {
    defaultAudioOnly = v;
    _prefs?.setBool('defaultAudioOnly', v);
    notifyListeners();
  }

  void setDefaultVideoQuality(String q) {
    defaultVideoQuality = q;
    _prefs?.setString('defaultVideoQuality', q);
    notifyListeners();
  }

  void setDefaultAudioQuality(String q) {
    defaultAudioQuality = q;
    _prefs?.setString('defaultAudioQuality', q);
    notifyListeners();
  }
}
