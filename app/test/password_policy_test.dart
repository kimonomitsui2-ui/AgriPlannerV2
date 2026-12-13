// Purpose: Verify strong registration password requirements.
import 'package:flutter_test/flutter_test.dart';

import 'package:agri_planner/screens/auth/login_screen.dart';

void main() {
  test('registration requires 8+ chars + uppercase + number + special', () {
    expect(validateStrongPassword(''), isNotNull);
    expect(validateStrongPassword('shor1A!'), isNotNull); // 7 chars
    expect(validateStrongPassword('password1!'), isNotNull); // no uppercase
    expect(validateStrongPassword('Password!'), isNotNull); // no number
    expect(validateStrongPassword('Password1'), isNotNull); // no special
    expect(validateStrongPassword('Password1!'), isNull);
    expect(validateStrongPassword('S3curePass!'), isNull);
  });
}
