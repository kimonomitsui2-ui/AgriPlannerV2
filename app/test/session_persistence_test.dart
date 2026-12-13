// Purpose: Verify persisted auth session + single-session id restoration after process restart.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:agri_planner/core/app_session.dart';

String _segment(Map<String, dynamic> value) =>
    base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');

String _jwt() {
  final expires =
      DateTime.now().add(const Duration(days: 1)).millisecondsSinceEpoch ~/
      1000;
  return '${_segment({'alg': 'HS256', 'typ': 'JWT'})}.'
      '${_segment({'id': 'u1', 'exp': expires})}.signature';
}

void main() {
  test('init restores saved sessionId for process restart', () async {
    final savedToken = _jwt();
    SharedPreferences.setMockInitialValues({
      'serverUrl': 'http://127.0.0.1:1',
      'token': savedToken,
      'sessionId': 'persisted-session-id',
      'userJson': jsonEncode({'id': 'u1', 'role': 'user'}),
      'farmJson': jsonEncode({'id': 'farm1'}),
    });

    final session = AppSession.instance;
    session.user = null;
    session.farm = null;
    session.sessionId = null;
    session.serverUrl = '';

    await session.init();

    expect(session.sessionId, 'persisted-session-id');
    expect(session.user?.id, 'u1');
    expect(session.farm?.id, 'farm1');
    expect(session.pb.authStore.token, savedToken);
    expect(session.authenticated, isTrue);
  });
}
