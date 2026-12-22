import 'dart:io';
import 'package:flutter/services.dart';

class NativeBridge {
  static const MethodChannel _ch = MethodChannel('com.tw1st.void_singularity/native');
  static bool _registered = false;
  static void Function(Map<String, dynamic> task)? _onTaskUpdate;
  static void Function(Map<String, dynamic> task)? _onTaskCompleted;

  static void registerCallbacks({
    void Function(Map<String, dynamic> task)? onTaskUpdate,
    void Function(Map<String, dynamic> task)? onTaskCompleted,
  }) {
    if (onTaskUpdate != null) _onTaskUpdate = onTaskUpdate;
    if (onTaskCompleted != null) _onTaskCompleted = onTaskCompleted;
    if (!_registered) {
      _registered = true;
      _ch.setMethodCallHandler((call) async {
        if (call.method == 'onTaskUpdate' && call.arguments is Map) {
          _onTaskUpdate?.call(Map<String, dynamic>.from(call.arguments as Map));
        } else if (call.method == 'onTaskCompleted' && call.arguments is Map) {
          _onTaskCompleted?.call(Map<String, dynamic>.from(call.arguments as Map));
        }
      });
    }
  }

  static Future<void> playIntroAudio() async {
    if (!Platform.isAndroid) return;
    try { await _ch.invokeMethod('playIntroAudio'); } catch (_) {}
  }

  static Future<void> stopIntroAudio() async {
    if (!Platform.isAndroid) return;
    try { await _ch.invokeMethod('stopIntroAudio'); } catch (_) {}
  }

  static Future<Map<String, dynamic>> ytdlpInit() async {
    if (!Platform.isAndroid) return {'ok': false, 'error': 'Android only'};
    try {
      return (await _ch.invokeMapMethod<String, dynamic>('ytdlpInit')) ?? {'ok': false};
    } catch (e) {
      return {'ok': false, 'error': e.toString()};
    }
  }

  static Future<Map<String, dynamic>> ytdlpUpdate() async {
    if (!Platform.isAndroid) return {'ok': false, 'error': 'Android only'};
    try {
      return (await _ch.invokeMapMethod<String, dynamic>('ytdlpUpdate')) ?? {'ok': false};
    } catch (e) {
      return {'ok': false, 'error': e.toString()};
    }
  }

  static Future<Map<String, dynamic>> ytdlpFetchInfo(String url) async {
    if (!Platform.isAndroid) return {'ok': false, 'error': 'Android only'};
    try {
      return (await _ch.invokeMapMethod<String, dynamic>('ytdlpFetchInfo', {'url': url})) ?? {'ok': false};
    } catch (e) {
      return {'ok': false, 'error': e.toString()};
    }
  }

  static Future<bool> enqueueBgDownload({
    required String jobId,
    required String url,
    required String customName,
    required String thumbnail,
    required bool audioOnly,
    required String quality,
    required String downloadSubfolder,
  }) async {
    if (!Platform.isAndroid) return false;
    try {
      return (await _ch.invokeMethod<bool>('enqueueBgDownload', {
            'jobId': jobId,
            'url': url,
            'customName': customName,
            'thumbnail': thumbnail,
            'audioOnly': audioOnly,
            'quality': quality,
            'downloadSubfolder': downloadSubfolder,
          })) ??
          false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> pauseDownload(String jobId) async {
    if (!Platform.isAndroid) return;
    try { await _ch.invokeMethod('pauseDownload', {'jobId': jobId}); } catch (_) {}
  }

  static Future<void> resumeDownload(String jobId) async {
    if (!Platform.isAndroid) return;
    try { await _ch.invokeMethod('resumeDownload', {'jobId': jobId}); } catch (_) {}
  }

  static Future<void> removeDownload(String jobId) async {
    if (!Platform.isAndroid) return;
    try { await _ch.invokeMethod('removeDownload', {'jobId': jobId}); } catch (_) {}
  }

  static Future<void> clearFinishedDownloads() async {
    if (!Platform.isAndroid) return;
    try { await _ch.invokeMethod('clearFinishedDownloads'); } catch (_) {}
  }

  static Future<List<Map<String, dynamic>>> getActiveTasks() async {
    if (!Platform.isAndroid) return [];
    try {
      final raw = await _ch.invokeMethod<List>('getActiveTasks');
      return (raw ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } catch (_) {
      return [];
    }
  }

  static Future<String> getTechLogs() async {
    if (!Platform.isAndroid) return 'Android only.';
    try {
      return (await _ch.invokeMethod<String>('getTechLogs')) ?? 'No logs.';
    } catch (_) {
      return 'No logs.';
    }
  }

  static Future<void> clearTechLogs() async {
    if (!Platform.isAndroid) return;
    try { await _ch.invokeMethod('clearTechLogs'); } catch (_) {}
  }

  static Future<Map<String, dynamic>> renameLocalFile(String oldPath, String newName) async {
    if (!Platform.isAndroid) return {'ok': false};
    try {
      return (await _ch.invokeMapMethod<String, dynamic>('renameLocalFile', {'oldPath': oldPath, 'newName': newName})) ?? {'ok': false};
    } catch (_) {
      return {'ok': false};
    }
  }

  static Future<bool> setFloatingBubble(bool enable) async {
    if (!Platform.isAndroid) return false;
    try {
      return (await _ch.invokeMethod<bool>('setFloatingBubble', {'enable': enable})) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<Map<String, bool>> getPermissionStatuses() async {
    if (!Platform.isAndroid) {
      return {'notifications': true, 'overlay': true, 'battery': true, 'bubbleRunning': false};
    }
    try {
      final m = await _ch.invokeMapMethod<String, dynamic>('getPermissionStatuses');
      return {
        'notifications': m?['notifications'] == true,
        'overlay': m?['overlay'] == true,
        'battery': m?['battery'] == true,
        'bubbleRunning': m?['bubbleRunning'] == true,
      };
    } catch (_) {
      return {'notifications': false, 'overlay': false, 'battery': false, 'bubbleRunning': false};
    }
  }

  static Future<void> requestNotificationPerm() async {
    if (!Platform.isAndroid) return;
    try { await _ch.invokeMethod('requestNotificationPerm'); } catch (_) {}
  }

  static Future<void> requestOverlayPerm() async {
    if (!Platform.isAndroid) return;
    try { await _ch.invokeMethod('requestOverlayPerm'); } catch (_) {}
  }

  static Future<void> requestBatteryOpt() async {
    if (!Platform.isAndroid) return;
    try { await _ch.invokeMethod('requestBatteryOpt'); } catch (_) {}
  }

  static Future<bool> shareAppApk() async {
    if (!Platform.isAndroid) return false;
    try {
      return (await _ch.invokeMethod<bool>('shareAppApk')) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> shareFile(String path, String mime) async {
    if (!Platform.isAndroid) return false;
    try {
      return (await _ch.invokeMethod<bool>('shareFile', {'path': path, 'mime': mime})) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> openFile(String path, String mime) async {
    if (!Platform.isAndroid) return false;
    try {
      return (await _ch.invokeMethod<bool>('openFile', {'path': path, 'mime': mime})) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> openAppSettings() async {
    if (!Platform.isAndroid) return;
    try { await _ch.invokeMethod('openAppSettings'); } catch (_) {}
  }
}
