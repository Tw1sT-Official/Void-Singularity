import 'dart:io';
import 'package:flutter/services.dart';

class NativeBridge {
  static const MethodChannel _ch = MethodChannel('com.tw1st.void_singularity/native');
  static bool _registered = false;
  static void Function(String jobId, double progress, int eta, String line)? _onProgress;
  static void Function(String sharedText)? _onSharedUrl;

  static void registerCallbacks({
    void Function(String jobId, double progress, int eta, String line)? onProgress,
    void Function(String sharedText)? onSharedUrl,
  }) {
    if (onProgress != null) _onProgress = onProgress;
    if (onSharedUrl != null) _onSharedUrl = onSharedUrl;
    if (!_registered) {
      _registered = true;
      _ch.setMethodCallHandler((call) async {
        if (call.method == 'onYtDlpProgress' && call.arguments is Map) {
          final m = call.arguments as Map;
          _onProgress?.call(
            (m['jobId'] as String?) ?? '',
            (m['progress'] as num?)?.toDouble() ?? 0.0,
            (m['eta'] as num?)?.toInt() ?? 0,
            (m['line'] as String?) ?? '',
          );
        } else if (call.method == 'onSharedUrl' && call.arguments is String) {
          _onSharedUrl?.call(call.arguments as String);
        }
      });
    }
  }

  static Future<String?> getInitialSharedText() async {
    if (!Platform.isAndroid) return null;
    try {
      return await _ch.invokeMethod<String>('getInitialSharedText');
    } catch (_) {
      return null;
    }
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

  static Future<Map<String, dynamic>> ytdlpDownload({
    required String jobId,
    required String url,
    required bool audioOnly,
    required String quality,
  }) async {
    if (!Platform.isAndroid) return {'ok': false, 'error': 'Android only'};
    try {
      return (await _ch.invokeMapMethod<String, dynamic>('ytdlpDownload', {
            'jobId': jobId,
            'url': url,
            'audioOnly': audioOnly,
            'quality': quality,
          })) ??
          {'ok': false};
    } catch (e) {
      return {'ok': false, 'error': e.toString()};
    }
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
    try {
      await _ch.invokeMethod('openAppSettings');
    } catch (_) {}
  }
}
