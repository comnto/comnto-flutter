import 'dart:async';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

// The default token store and the guest details use the secure-storage
// plugin; give every test an empty in-memory one, so nothing one test saves
// reaches the next.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  FlutterSecureStorage.setMockInitialValues({});
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  await testMain();
}
