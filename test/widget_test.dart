import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lgu_registry/registry_app.dart';
import 'package:lgu_registry/registry_data.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

class TestDeviceStorage extends PathProviderPlatform {
  @override
  Future<String?> getApplicationSupportPath() async => null;
}

RegistryStore demo() {
  PathProviderPlatform.instance = TestDeviceStorage();
  SharedPreferencesAsyncPlatform.instance =
      InMemorySharedPreferencesAsync.empty();
  return RegistryStore(SharedPreferencesAsync(), null);
}

void main() {
  testWidgets('admin review is reflected in the staff workspace', (
    tester,
  ) async {
    final store = demo();
    await tester.binding.setSurfaceSize(const Size(412, 915));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(RegistryApp(store));
    await tester.tap(find.text('Open as Admin'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Avery Sample'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Approve'));
    await tester.tap(find.text('Approve'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();
    expect(find.text('No records awaiting review.'), findsOneWidget);

    await tester.tap(find.byTooltip('Sign out'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open as Staff'));
    await tester.pumpAndSettle();
    expect(find.text('Approved'), findsWidgets);
    expect(find.text('New record'), findsOneWidget);
  });

  test('staff submissions persist and staff cannot review', () async {
    final store = demo();
    await store.signIn('staff@demo.test', 'RegistryDemo26!');
    await store.submit(RecordType.death, DateTime(2025, 4, 5), 'Demo Town', [
      'Jordan Sample',
      '',
    ]);
    final row = (await store.records()).first;
    expect(row.names.first, 'Jordan Sample');
    expect(row.status, 'pending');
    await expectLater(store.review(row, 'approved', ''), throwsStateError);
    await store.signOut();
    expect(await store.records(), isEmpty);
    expect(await store.signIn('admin@demo.test', 'RegistryDemo26!'), 'admin');
    await store.review(row, 'approved', '');
    await expectLater(
      store.review(row, 'rejected', 'Duplicate'),
      throwsStateError,
    );
  });

  testWidgets('staff can select a record type and reach its form', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(412, 915));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(RegistryApp(demo()));
    await tester.tap(find.text('Open as Staff'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('New record'));
    await tester.pumpAndSettle();
    expect(find.text('First name'), findsOneWidget);
    await tester.tap(find.text('Birth'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Marriage').last);
    await tester.pumpAndSettle();
    expect(find.text('First spouse’s full name'), findsOneWidget);
    expect(find.text('Date of marriage'), findsOneWidget);
  });
}
