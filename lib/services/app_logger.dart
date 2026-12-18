import 'package:flutter/foundation.dart';

/// アプリ内のログ形式を統一する。情報・警告はデバッグ時のみ、エラーは本番でも出力する。
class AppLogger {
  const AppLogger._();

  /// 処理結果やパフォーマンス計測などの補助情報を記録する。
  static void info(String message) {
    if (!kDebugMode) return;
    debugPrint('[Strive] $message');
  }

  /// 処理を続行できる異常を記録し、必要に応じてスタックトレースも出力する。
  static void warning(String message, {Object? error, StackTrace? stackTrace}) {
    if (!kDebugMode) return;
    debugPrint('[Strive][WARN] $message${_formatError(error)}');
    if (stackTrace != null) {
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  /// エラー内容は常に記録する。スタックトレースはデバッグ時に限り出力する。
  static void error(String message, {Object? error, StackTrace? stackTrace}) {
    debugPrint('[Strive][ERROR] $message${_formatError(error)}');
    if (kDebugMode && stackTrace != null) {
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  /// 例外を保存・表示しやすい短い文字列にする。空なら例外の型名を使う。
  static String reason(Object error) {
    final text = error.toString().trim();
    if (text.isEmpty) return error.runtimeType.toString();
    return text.length <= 180 ? text : '${text.substring(0, 180)}...';
  }

  // 例外が渡された場合だけ、ログに理由を付加する。
  static String _formatError(Object? error) {
    if (error == null) return '';
    return ': ${reason(error)}';
  }
}
