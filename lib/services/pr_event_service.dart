import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/pr_event.dart';
import 'app_logger.dart';

/// PR更新履歴をユーザーごとに端末内へ保存・読み込みするサービス。
class PrEventService {
  // ユーザーIDをキーに含め、アカウント間で履歴を混ぜない。
  static String _key(String userId) => 'pr_events_$userId';

  /// 保存したJSONを復元し、正常なイベントだけを新着順で返す。
  static Future<List<PrEvent>> loadEvents(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key(userId));
    if (raw == null || raw.isEmpty) return [];

    final decoded = _tryDecodeList(raw);
    if (decoded == null) return [];

    // Map形式の正常なイベントのみを採用し、壊れた1件で全履歴の読み込みを止めない。
    final events = decoded
        .whereType<Map<String, dynamic>>()
        .map(_tryReadEvent)
        .whereType<PrEvent>()
        .toList();
    events.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return events;
  }

  /// IDの重複を取り除き、作成日時の新しい300件までを保存する。
  static Future<void> saveEvents(String userId, List<PrEvent> events) async {
    final prefs = await SharedPreferences.getInstance();
    final unique = <String, PrEvent>{};

    // 同じIDのイベントが複数あれば、渡されたリストの後の値を採用する。
    for (final event in events) {
      unique[event.id] = event;
    }

    final sorted = unique.values.toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final limited = sorted.take(300).map((e) => e.toJson()).toList();

    await prefs.setString(_key(userId), jsonEncode(limited));
  }

  /// 既存履歴と追加分を結合し、同じ保存ルールを適用する。
  static Future<void> addEvents(String userId, List<PrEvent> events) async {
    if (events.isEmpty) return;

    final current = await loadEvents(userId);
    await saveEvents(userId, [...events, ...current]);
  }

  // JSON全体が壊れている場合や配列でない場合はnullを返す。
  static List<dynamic>? _tryDecodeList(String raw) {
    try {
      final decoded = jsonDecode(raw);
      return decoded is List<dynamic> ? decoded : null;
    } catch (error, stackTrace) {
      AppLogger.error(
        'PR event JSON is corrupt; returning empty PR history.',
        error: error,
        stackTrace: stackTrace,
      );
      return null;
    }
  }

  // 1件だけ復元に失敗した場合も、そのイベントを除外して残りを読み込む。
  static PrEvent? _tryReadEvent(Map<String, dynamic> json) {
    try {
      return PrEvent.fromJson(json);
    } catch (error, stackTrace) {
      AppLogger.warning(
        'Skipped corrupt PR event while loading PR history.',
        error: error,
        stackTrace: stackTrace,
      );
      return null;
    }
  }
}
