// Purpose: Prevent duplicate registration + event records on rapid repeated taps.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:agri_planner/models/breeding_event.dart';
import 'package:agri_planner/models/pig.dart';
import 'package:agri_planner/screens/breeding/breeding_form_screen.dart';

import 'helpers/app_tester.dart';
import 'helpers/fake_api.dart';

class _SlowBreedingApi extends FakeApi {
  int calls = 0;
  final gate = Completer<void>();

  @override
  Future<BreedingEvent> saveBreeding(
    BreedingEvent e,
    String sowPigId, {
    bool isNew = false,
  }) async {
    calls++;
    await gate.future;
    return BreedingEvent(
      id: 'event1',
      sowPigId: sowPigId,
      boarPigId: e.boarPigId,
      eventType: e.eventType,
      date: e.date,
      expectedDate: e.expectedDate,
      outcome: e.outcome,
      notes: e.notes,
    );
  }
}

void main() {
  testWidgets('rapid repeated event submit creates one request', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final fake = _SlowBreedingApi();
    setUpApp(fake);
    fake.seedPig(
      Pig(
        id: 'sow1',
        tag: 'SOW-1',
        sex: 'female',
        pigType: 'breeder',
        status: 'active',
      ),
    );

    await pumpScreen(tester, const BreedingFormScreen());
    await selectDropdown(tester, 'Select sow', 'SOW-1');

    final saveButton = find.text('Save');
    await tester.tap(saveButton);
    await tester.tap(saveButton);
    await tester.pump();

    expect(fake.calls, 1);
    fake.gate.complete();
    await settle(tester, 300);
    expect(fake.calls, 1);
  });
}
