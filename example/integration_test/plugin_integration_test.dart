// Runs against the real native SDKs. The license is LiveChat's own, which the
// official sample apps use as well. No messages are sent.
//
//   flutter test integration_test -d <device>

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:livechat_sdk_plus/livechat_sdk_plus.dart';

const _license = String.fromEnvironment(
  'LIVECHAT_LICENSE',
  defaultValue: '1520',
);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final sdk = LivechatSdk();

  Future<void> expectNext<T>(Future<void> Function() action) async {
    final event = sdk.events
        .firstWhere((e) => e is T)
        .timeout(const Duration(seconds: 15));
    await action();
    await event;
  }

  testWidgets('chat lifecycle', (tester) async {
    await expectLater(
      sdk.show(),
      throwsA(
        isA<PlatformException>().having(
          (e) => e.code,
          'code',
          'not_initialized',
        ),
      ),
    );

    await sdk.initialize(
      licenseId: _license,
      customerInfo: const LivechatCustomerInfo(
        name: 'Integration test',
        customParams: {'a': '1'},
      ),
    );

    // The calls report their result themselves.
    expect(await sdk.show(), isTrue);
    expect(sdk.isChatOpen, isTrue);
    expect(await sdk.show(), isTrue); // No-op while open.
    expect(await sdk.hide(), isTrue);
    expect(sdk.isChatOpen, isFalse);
    expect(await sdk.hide(), isTrue); // No-op while closed.

    await sdk.setCustomerInfo(const LivechatCustomerInfo(name: 'Changed'));
    await expectNext<LivechatOpened>(sdk.show);
    await sdk.setCustomerInfo(const LivechatCustomerInfo(name: 'While open'));
    await expectNext<LivechatClosed>(sdk.signOut);

    // The chat can be opened again after signing out.
    await expectNext<LivechatOpened>(sdk.show);
    await expectNext<LivechatClosed>(sdk.hide);
  });

  testWidgets('show() directly followed by hide() ends up closed', (
    tester,
  ) async {
    await sdk.initialize(licenseId: _license);
    final events = <LivechatEvent>[];
    final subscription = sdk.events.listen(events.add);
    final shown = sdk.show();
    await sdk.hide();
    await shown;
    await Future<void>.delayed(const Duration(seconds: 3));
    await subscription.cancel();
    expect(
      events.whereType<LivechatOpened>().length,
      events.whereType<LivechatClosed>().length,
    );
  });
}
