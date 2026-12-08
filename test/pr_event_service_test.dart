import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:strive_engineering_showcase/models/pr_event.dart';
import 'package:strive_engineering_showcase/services/pr_event_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('corrupt PR JSON loads as empty instead of throwing', () async {
    SharedPreferences.setMockInitialValues({
      'pr_events_local_demo_user': 'not-json',
    });

    final events = await PrEventService.loadEvents('local_demo_user');

    expect(events, isEmpty);
  });

  test('non-list PR JSON loads as empty instead of throwing', () async {
    SharedPreferences.setMockInitialValues({
      'pr_events_local_demo_user': jsonEncode({'id': 'wrong-shape'}),
    });

    final events = await PrEventService.loadEvents('local_demo_user');

    expect(events, isEmpty);
  });

  test('addEvents recovers from corrupt local PR storage', () async {
    SharedPreferences.setMockInitialValues({
      'pr_events_local_demo_user': 'not-json',
    });

    await PrEventService.addEvents('local_demo_user', [
      _event(id: 'new-pr', createdAt: DateTime(2026, 5, 14)),
    ]);

    final events = await PrEventService.loadEvents('local_demo_user');

    expect(events, hasLength(1));
    expect(events.single.id, 'new-pr');
  });

  test(
    'saveEvents deduplicates by id and keeps newest value for same id',
    () async {
      await PrEventService.saveEvents('local_demo_user', [
        _event(id: 'same-pr', newValue: 100, createdAt: DateTime(2026, 5, 13)),
        _event(id: 'same-pr', newValue: 110, createdAt: DateTime(2026, 5, 14)),
      ]);

      final events = await PrEventService.loadEvents('local_demo_user');

      expect(events, hasLength(1));
      expect(events.single.newValue, 110);
    },
  );

  test('saveEvents caps local PR history at 300 entries', () async {
    final events = List.generate(
      305,
      (index) => _event(
        id: 'pr-$index',
        createdAt: DateTime(2026, 5, 14).add(Duration(minutes: index)),
      ),
    );

    await PrEventService.saveEvents('local_demo_user', events);

    final loaded = await PrEventService.loadEvents('local_demo_user');

    expect(loaded, hasLength(300));
    expect(loaded.first.id, 'pr-304');
    expect(loaded.last.id, 'pr-5');
  });
}

PrEvent _event({
  required String id,
  double newValue = 100,
  required DateTime createdAt,
}) {
  return PrEvent(
    id: id,
    exerciseName: 'Bench Press',
    type: 'maxWeight',
    oldValue: 90,
    newValue: newValue,
    unit: 'kg',
    sessionId: 'session-1',
    createdAt: createdAt,
    createdAtDateKey: '2026-05-14',
  );
}
