import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scryfall_app/app/providers.dart';
import 'package:scryfall_app/sync_ui/update_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:wakelock_plus_platform_interface/wakelock_plus_platform_interface.dart';

class _FakeWakelock extends WakelockPlusPlatformInterface {
  @override
  bool get isMock => true;

  @override
  Future<void> toggle({required bool enable}) async {}

  @override
  Future<bool> get enabled async => false;
}

ImagePackStatus _status(int downloaded) => (
  downloaded: downloaded,
  cardTotal: 100,
  cardMissing: 100 - downloaded,
  printTotal: 200,
  printMissing: 200 - downloaded,
);

void main() {
  testWidgets('never shows a stale image count while recounting', (
    tester,
  ) async {
    WakelockPlusPlatformInterface.instance = _FakeWakelock();
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    var count = Completer<ImagePackStatus>();
    final container = ProviderContainer(
      overrides: [
        prefsProvider.overrideWithValue(prefs),
        metaProvider.overrideWith((ref) async => const {}),
        updateCheckProvider.overrideWith((ref) async => false),
        tagPackStatusProvider.overrideWith((ref) async => null),
        imagePackStatusProvider.overrideWith((ref) => count.future),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: UpdateScreen()),
      ),
    );
    await tester.pump();
    expect(find.text('Counting images…'), findsOneWidget);
    expect(find.text('No card data yet.'), findsNothing);

    count.complete(_status(0));
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('0 of 100 images'), findsOneWidget);

    count = Completer();
    container.invalidate(imagePackStatusProvider);
    await tester.pump();
    expect(find.text('Counting images…'), findsOneWidget);
    expect(find.textContaining('0 of 100 images'), findsNothing);

    count.complete(_status(40));
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('40 of 100 images'), findsOneWidget);
  });
}
