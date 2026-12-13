// Purpose: offline PocketBase + RecordService test double + canned auth + created records.
import 'package:pocketbase/pocketbase.dart';

/// In-memory PocketBase client used by auth widget tests. Subclasses
/// [PocketBase] and [RecordService] so AppSession.login/register work fully
/// offline (no network) against canned records.
const String kFakeToken =
    'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJleHAiOjk5OTk5OTk5OTl9.abc';

class FakeRecordService extends RecordService {
  FakeRecordService(PocketBase client, this.name) : super(client, name);

  final String name;
  bool failAuth = false;
  int _n = 0;

  String nextId(String prefix) => '$prefix${++_n}';

  /// Role stamped onto the record returned by the next authWithPassword
  /// call. Tests flip this to 'admin' to exercise the console-only route.
  String nextAuthRole = 'user';

  /// Bodies captured from users.create(), so tests can assert what the app
  /// actually sends at registration.
  final List<Map<String, dynamic>> createdUsers = [];

  @override
  Future<RecordAuth> authWithPassword(
    String usernameOrEmail,
    String password, {
    String? expand,
    String? fields,
    Map<String, dynamic> body = const {},
    Map<String, dynamic> query = const {},
    Map<String, String> headers = const {},
  }) async {
    if (failAuth) {
      throw ClientException(
        statusCode: 400,
        response: {'message': 'Invalid credentials.'},
      );
    }
    final rec = RecordModel.fromJson({
      'id': nextId('u'),
      'email': usernameOrEmail,
      'role': nextAuthRole,
    });
    client.authStore.save(kFakeToken, rec);
    return RecordAuth(record: rec, token: kFakeToken);
  }

  @override
  Future<RecordAuth> authRefresh({
    String? expand,
    String? fields,
    Map<String, dynamic> body = const {},
    Map<String, dynamic> query = const {},
    Map<String, String> headers = const {},
  }) async {
    final rec = RecordModel.fromJson({'id': 'u1', 'email': 't@test.local'});
    client.authStore.save(kFakeToken, rec);
    return RecordAuth(record: rec, token: kFakeToken);
  }

  @override
  Future<RecordModel> create({
    Map<String, dynamic> body = const {},
    Map<String, dynamic> query = const {},
    List<dynamic> files = const [],
    Map<String, String> headers = const {},
    String? expand,
    String? fields,
  }) async {
    final data = Map<String, dynamic>.of(body);
    data['id'] = nextId(name == 'farms' ? 'farm' : 'rec');
    if (name == 'users') {
      createdUsers.add(Map<String, dynamic>.of(data));
    }
    return RecordModel.fromJson(data);
  }

  @override
  Future<RecordModel> getFirstListItem(
    String filter, {
    String? expand,
    String? fields,
    Map<String, dynamic> query = const {},
    Map<String, String> headers = const {},
  }) async {
    return RecordModel.fromJson({
      'id': 'farm1',
      'name': 'Test Farm',
      'location': '',
      'currency': 'PHP',
    });
  }
}

class FakePocketBase extends PocketBase {
  FakePocketBase() : super('http://127.0.0.1:8090');

  late final users = FakeRecordService(this, 'users');
  late final farms = FakeRecordService(this, 'farms');

  /// Role for the next successful auth — delegated to the users service,
  /// which is where authWithPassword is implemented.
  String get nextAuthRole => users.nextAuthRole;
  set nextAuthRole(String role) => users.nextAuthRole = role;

  /// Bodies the app sent to users.create().
  List<Map<String, dynamic>> get createdUsers => users.createdUsers;

  @override
  RecordService collection(String collectionIdOrName) {
    switch (collectionIdOrName) {
      case 'users':
        return users;
      case 'farms':
        return farms;
      default:
        return super.collection(collectionIdOrName);
    }
  }
}
