import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/singularity_models.dart';
import 'native_bridge.dart';

class SingularityState extends ChangeNotifier {
  SharedPreferences? _prefs;

  // Engine state (auto-updated silently in background!)
  bool engineReady = false;
  bool engineUpdating = false;
  String engineVersion = 'Initializing...';

  // Settings
  bool autoDetectClipboard = true;
  bool floatingBubbleEnabled = false;
  bool defaultAudioOnly = false;
  String defaultVideoQuality = '720p';
  String defaultAudioQuality = '192kbps';
  String downloadSubfolder = 'Void Pull'; // Saved under Downloads/Void Pull

  // Active background queue & persisted downloads history
  final List<DownloadJob> queue = [];
  List<HistoryItem> history = [];

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    autoDetectClipboard = _prefs?.getBool('autoDetectClipboard') ?? true;
    floatingBubbleEnabled = _prefs?.getBool('floatingBubbleEnabled') ?? false;
    defaultAudioOnly = _prefs?.getBool('defaultAudioOnly') ?? false;
    defaultVideoQuality = _prefs?.getString('defaultVideoQuality') ?? '720p';
    defaultAudioQuality = _prefs?.getString('defaultAudioQuality') ?? '192kbps';
    downloadSubfolder = _prefs?.getString('downloadSubfolder') ?? 'Void Pull';

    final rawHist = _prefs?.getString('downloadHistory');
    if (rawHist != null && rawHist.isNotEmpty) {
      try {
        final list = jsonDecode(rawHist) as List;
        history = list.map((e) => HistoryItem.fromJson(Map<String, dynamic>.from(e as Map))).toList();
      } catch (_) {}
    }

    NativeBridge.registerCallbacks(
      onTaskUpdate: _handleNativeTaskUpdate,
      onTaskCompleted: _handleNativeTaskCompleted,
    );

    await syncActiveBackgroundTasks();
    if (floatingBubbleEnabled) {
      NativeBridge.setFloatingBubble(true);
    }
    notifyListeners();

    // Auto-init & silent auto-update yt-dlp on every app open!
    await _initAndSilentAutoUpdate();
  }

  Future<void> _initAndSilentAutoUpdate() async {
    final initRes = await NativeBridge.ytdlpInit();
    if (initRes['ok'] == true) {
      engineReady = true;
      engineVersion = 'yt-dlp ${initRes['version'] ?? 'ready'}';
      notifyListeners();
    }
    // Silent background auto-update
    final upd = await NativeBridge.ytdlpUpdate();
    if (upd['ok'] == true) {
      engineReady = true;
      engineVersion = 'yt-dlp ${upd['version'] ?? 'latest'}';
      notifyListeners();
    }
  }

  Future<void> syncActiveBackgroundTasks() async {
    final list = await NativeBridge.getActiveTasks();
    queue
      ..clear()
      ..addAll(list.map(DownloadJob.fromNativeMap));
    notifyListeners();
  }

  void _handleNativeTaskUpdate(Map<String, dynamic> map) {
    final updated = DownloadJob.fromNativeMap(map);
    final idx = queue.indexWhere((j) => j.id == updated.id);
    if (idx >= 0) {
      queue[idx] = updated;
    } else {
      queue.insert(0, updated);
    }
    notifyListeners();
  }

  Future<void> _handleNativeTaskCompleted(Map<String, dynamic> map) async {
    final id = (map['jobId'] as String?) ?? '';
    if (history.any((h) => h.id == id)) return;
    final item = HistoryItem(
      id: id,
      title: (map['title'] as String?) ?? 'Media',
      url: (map['url'] as String?) ?? '',
      fileName: (map['fileName'] as String?) ?? 'Media.mp4',
      localPath: (map['localPath'] as String?) ?? '',
      downloadsPath: (map['downloadsPath'] as String?) ?? 'Downloads/$downloadSubfolder',
      sizeBytes: (map['sizeBytes'] as num?)?.toInt() ?? 0,
      mime: (map['mime'] as String?) ?? 'video/mp4',
      audioOnly: (map['audioOnly'] as bool?) ?? false,
      quality: (map['quality'] as String?) ?? 'best',
      thumbnail: (map['thumbnail'] as String?) ?? '',
      completedAt: DateTime.now(),
    );
    history.insert(0, item);
    await _saveHistory();
    notifyListeners();
  }

  Future<String> updateEngineManual() async {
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
    return (res['error'] as String?) ?? 'Engine update failed.';
  }

  Future<void> enqueueDownload({
    required String url,
    required String customName,
    required String thumbnail,
    required bool audioOnly,
    required String quality,
  }) async {
    final jobId = 'vp_${DateTime.now().microsecondsSinceEpoch}';
    final job = DownloadJob(
      id: jobId,
      url: url,
      title: customName,
      thumbnail: thumbnail,
      audioOnly: audioOnly,
      quality: quality,
    );
    queue.insert(0, job);
    notifyListeners();
    await NativeBridge.enqueueBgDownload(
      jobId: jobId,
      url: url,
      customName: customName,
      thumbnail: thumbnail,
      audioOnly: audioOnly,
      quality: quality,
      downloadSubfolder: downloadSubfolder,
    );
  }

  Future<void> pauseJob(String jobId) async {
    await NativeBridge.pauseDownload(jobId);
  }

  Future<void> resumeJob(String jobId) async {
    await NativeBridge.resumeDownload(jobId);
  }

  Future<void> removeJob(String jobId) async {
    await NativeBridge.removeDownload(jobId);
    queue.removeWhere((j) => j.id == jobId);
    notifyListeners();
  }

  Future<void> clearFinishedJobs() async {
    await NativeBridge.clearFinishedDownloads();
    queue.removeWhere((j) => j.status == JobStatus.completed || j.status == JobStatus.failed);
    notifyListeners();
  }

  Future<bool> renameHistoryItem(String id, String newName) async {
    final idx = history.indexWhere((h) => h.id == id);
    if (idx < 0 || newName.trim().isEmpty) return false;
    final item = history[idx];
    if (item.localPath.isNotEmpty) {
      final res = await NativeBridge.renameLocalFile(item.localPath, newName.trim());
      if (res['ok'] == true) {
        item.localPath = (res['newPath'] as String?) ?? item.localPath;
        item.fileName = (res['newFileName'] as String?) ?? item.fileName;
      }
    }
    item.title = newName.trim();
    await _saveHistory();
    notifyListeners();
    return true;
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

  Future<bool> setFloatingBubbleEnabled(bool v) async {
    final ok = await NativeBridge.setFloatingBubble(v);
    if (ok) {
      floatingBubbleEnabled = v;
      _prefs?.setBool('floatingBubbleEnabled', v);
      notifyListeners();
    }
    return ok;
  }

  void setDownloadSubfolder(String folder) {
    downloadSubfolder = folder.trim();
    _prefs?.setString('downloadSubfolder', downloadSubfolder);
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
