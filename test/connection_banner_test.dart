import 'dart:io';

import 'package:diacare/database/sync_service.dart';
import 'package:diacare/provider/sync_provider.dart';
import 'package:diacare/services/api_service.dart';
import 'package:diacare/widgets/connection_banner.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  var up = false;

  setUp(() {
    up = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('dev.fluttercommunity.plus/connectivity'),
      (_) async => up ? ['wifi'] : ['none'],
    );
    ApiService().configureForTesting(
      client: MockClient((_) async => up
          ? http.Response('{"status": "healthy"}', 200)
          : throw const SocketException('unreachable')),
      baseUrl: 'http://test',
    );
  });

  testWidgets('the banner says online or offline on top of every screen', (tester) async {
    late SyncNotifier notifier;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          syncProvider.overrideWith(
            (ref) => notifier = SyncNotifier(ref, SyncService(), enableBackgroundSync: false),
          ),
        ],
        child: MaterialApp(
          builder: (_, child) => WithConnectionBanner(child: child!),
          home: const Scaffold(body: Text('A screen')),
        ),
      ),
    );
    expect(find.text('Checking connection...'), findsOneWidget);
    expect(find.text('A screen'), findsOneWidget);
    up = true;
    await tester.runAsync(() => notifier.checkConnection());
    await tester.pump();
    expect(find.text('Online'), findsOneWidget);
    up = false;
    await tester.runAsync(() => notifier.checkConnection());
    await tester.pump();
    expect(find.text('Offline. No internet connection.'), findsOneWidget);
  });

  test('the banner explains what happens to the records', () {
    String text(SyncState s) => ConnectionBanner.messageFor(s, signedIn: true);
    expect(
      text(const SyncState(connection: ConnectionStatus.noInternet, pendingCount: 2)),
      'Offline. No internet connection. 2 entries saved on this phone will upload later.',
    );
    expect(
      text(const SyncState(connection: ConnectionStatus.serverUnreachable)),
      contains('server cannot be reached'),
    );
    expect(
      text(const SyncState(connection: ConnectionStatus.online, needsSignIn: true)),
      contains('not backed up'),
    );
  });
}
