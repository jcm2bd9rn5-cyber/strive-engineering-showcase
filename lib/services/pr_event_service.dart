import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/pr_event.dart';
import 'app_logger.dart';

class PrEventService {
  static String _key(String userId) => 'pr_events_$userId';

  static Future<List<PrEvent>> loadEvents(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key(userId));
    if (raw == null || raw.isEmpty) return [];

    final decoded = _tryDecodeList(raw);
    if (decoded == null) return [];

    final events = decoded
        .whereType<Map<String, dynamic>>()
        .map(_tryReadEvent)
        .whereType<PrEvent>()
        .toList();
    events.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return events;
  }

  static Future<void> saveEvents(String userId, List<PrEvent> events) async {
    final prefs = await SharedPreferences.getInstance();
    final unique = <String, PrEvent>{};

    for (final event in events) {
      unique[event.id] = event;
    }

    final sorted = unique.values.toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final limited = sorted.take(300).map((e) => e.toJson()).toList();

    await prefs.setString(_key(userId), jsonEncode(limited));
  }

  static Future<void> addEvents(String userId, List<PrEvent> events) async {
    if (events.isEmpty) return;

    final current = await loadEvents(userId);
    await saveEvents(userId, [...events, ...current]);
  }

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
