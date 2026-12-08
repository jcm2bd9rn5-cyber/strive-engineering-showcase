import 'package:flutter/foundation.dart';

class AppLogger {
  const AppLogger._();

  static void info(String message) {
    if (!kDebugMode) return;
    debugPrint('[Strive] $message');
  }

  static void warning(String message, {Object? error, StackTrace? stackTrace}) {
    if (!kDebugMode) return;
    debugPrint('[Strive][WARN] $message${_formatError(error)}');
    if (stackTrace != null) {
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  static void error(String message, {Object? error, StackTrace? stackTrace}) {
    debugPrint('[Strive][ERROR] $message${_formatError(error)}');
    if (kDebugMode && stackTrace != null) {
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  static String reason(Object error) {
    final text = error.toString().trim();
    if (text.isEmpty) return error.runtimeType.toString();
    return text.length <= 180 ? text : '${text.substring(0, 180)}...';
  }

  static String _formatError(Object? error) {
    if (error == null) return '';
    return ': ${reason(error)}';
  }
}
