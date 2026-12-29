import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:livechat_sdk_plus/livechat_sdk_plus.dart';
import 'package:livechat_sdk_plus/src/livechat_sdk_method_channel.dart';
import 'package:livechat_sdk_plus/src/livechat_sdk_platform_interface.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  late List<MethodCall> calls;
  MockStreamHandlerEventSink? sink;

  /// Whether the fake platform opens and closes the chat when asked to.
  late bool respond;

  setUp(() {
    calls = [];
    sink = null;
    respond = true;
    LivechatSdkPlatform.instance = MethodChannelLivechatSdk();
    messenger.setMockStreamHandler(
      MethodChannelLivechatSdk.eventChannel,
      MockStreamHandler.inline(onListen: (_, events) => sink = events),
    );
    messenger.setMockMethodCallHandler(MethodChannelLivechatSdk.methodChannel, (
      call,
    ) async {
      calls.add(call);
      if (respond) {
        if (call.method == 'show') sink?.success({'type': 'opened'});
        if (call.method == 'hide' || call.method == 'signOut') {
          sink?.success({'type': 'closed'});
        }
      }
      return null;
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(
      MethodChannelLivechatSdk.methodChannel,
      null,
    );
    messenger.setMockStreamHandler(MethodChannelLivechatSdk.eventChannel, null);
  });

  test('initialize passes all arguments', () async {
    await LivechatSdk().initialize(
      licenseId: ' 123 ',
      customerInfo: const LivechatCustomerInfo(
        name: 'Joe',
        email: 'joe@example.com',
        groupId: '7',
        customParams: {'plan': 'pro'},
      ),
      interceptLinks: true,
    );

    expect(calls.single.method, 'initialize');
    expect(calls.single.arguments, {
      'licenseId': '123',
      'customerInfo': {
        'name': 'Joe',
        'email': 'joe@example.com',
        'groupId': '7',
        'customParams': {'plan': 'pro'},
      },
      'interceptLinks': true,
    });
  });

  test('initialize rejects an empty license', () async {
    await expectLater(
      LivechatSdk().initialize(licenseId: ' '),
      throwsArgumentError,
    );
    expect(calls, isEmpty);
  });

  test('show and hide complete when the chat window follows', () async {
    final sdk = LivechatSdk();
    await sdk.initialize(licenseId: '123');
    respond = false;

    var shown = false;
    final showing = sdk.show().then((opened) => shown = opened);
    await pumpEventQueue();
    expect(shown, isFalse);
    expect(sdk.isChatOpen, isFalse);

    sink!.success({'type': 'opened'});
    await showing;
    expect(shown, isTrue);
    expect(sdk.isChatOpen, isTrue);

    var hidden = false;
    final hiding = sdk.hide().then((closed) => hidden = closed);
    await pumpEventQueue();
    expect(hidden, isFalse);

    // The customer closing the window is an event of the SDK.
    sink!.success({'type': 'closed'});
    await hiding;
    expect(hidden, isTrue);
    expect(sdk.isChatOpen, isFalse);
  });

  test('hide releases a show which is still waiting', () async {
    final sdk = LivechatSdk();
    await sdk.initialize(licenseId: '123');
    respond = false;

    final showing = sdk.show();
    await pumpEventQueue();
    expect(await sdk.hide(), isTrue);
    expect(await showing, isFalse);
    expect(sdk.isChatOpen, isFalse);
  });

  test('other methods are forwarded', () async {
    final sdk = LivechatSdk();
    await sdk.initialize(licenseId: '123');
    calls.clear();
    await sdk.setCustomerInfo(const LivechatCustomerInfo(name: 'Joe'));
    await sdk.show();
    await sdk.hide();
    await sdk.signOut();

    expect(calls.map((c) => c.method), [
      'setCustomerInfo',
      'show',
      'hide',
      'signOut',
    ]);
    expect(calls.first.arguments, {
      'name': 'Joe',
      'email': null,
      'groupId': null,
      'customParams': <String, String>{},
    });
  });

  test('platform errors reach the caller', () async {
    messenger.setMockMethodCallHandler(
      MethodChannelLivechatSdk.methodChannel,
      (_) async => throw PlatformException(code: 'not_initialized'),
    );
    await expectLater(
      LivechatSdk().show(),
      throwsA(
        isA<PlatformException>().having(
          (e) => e.code,
          'code',
          'not_initialized',
        ),
      ),
    );
  });

  test('events are parsed and unknown ones skipped', () async {
    messenger.setMockStreamHandler(
      MethodChannelLivechatSdk.eventChannel,
      MockStreamHandler.inline(
        onListen: (_, sink) {
          for (final event in <Map<String, Object?>>[
            {'type': 'opened'},
            {'type': 'fromTheFuture'},
            {
              'type': 'message',
              'id': 'm1',
              'text': 'Hi',
              'authorName': 'Agent',
              'timestamp': 1632478822776,
              'isChatVisible': true,
            },
            {'type': 'message'},
            {'type': 'linkTapped', 'url': 'https://example.com/a?b=c'},
            {'type': 'error', 'errorType': 'network', 'message': 'offline'},
            {'type': 'error', 'errorType': 'other'},
            {'type': 'filePickerNotFound'},
            {'type': 'closed'},
          ]) {
            sink.success(event);
          }
          sink.endOfStream();
        },
      ),
    );

    final events = await LivechatSdk().events.toList();

    expect(events, hasLength(8));
    expect(events[0], isA<LivechatOpened>());
    final message = events[1] as LivechatMessageReceived;
    expect(message.id, 'm1');
    expect(message.text, 'Hi');
    expect(message.authorName, 'Agent');
    expect(message.timestamp!.millisecondsSinceEpoch, 1632478822776);
    expect(message.isChatVisible, isTrue);
    final emptyMessage = events[2] as LivechatMessageReceived;
    expect(emptyMessage.text, isNull);
    expect(emptyMessage.isChatVisible, isFalse);
    expect(
      (events[3] as LivechatLinkTapped).url,
      Uri.parse('https://example.com/a?b=c'),
    );
    expect((events[4] as LivechatError).type, LivechatErrorType.network);
    expect((events[4] as LivechatError).message, 'offline');
    expect((events[5] as LivechatError).type, LivechatErrorType.unknown);
    expect(events[6], isA<LivechatFilePickerNotFound>());
    expect(events[7], isA<LivechatClosed>());
  });

  test('all listeners share one platform stream', () async {
    var listens = 0;
    messenger.setMockStreamHandler(
      MethodChannelLivechatSdk.eventChannel,
      MockStreamHandler.inline(
        onListen: (_, sink) {
          listens++;
          sink.success({'type': 'opened'});
        },
      ),
    );
    final first = LivechatSdk().events.first;
    final second = LivechatSdk().events.first;
    expect(await first, isA<LivechatOpened>());
    expect(await second, isA<LivechatOpened>());
    expect(listens, 1);
  });

  test('copyWith replaces only the given fields', () {
    const info = LivechatCustomerInfo(
      name: 'Joe',
      email: 'joe@mail.com',
      customParams: {'a': '1'},
    );
    expect(
      info.copyWith(name: 'Ann', groupId: '2'),
      const LivechatCustomerInfo(
        name: 'Ann',
        email: 'joe@mail.com',
        groupId: '2',
        customParams: {'a': '1'},
      ),
    );
    expect(info.copyWith(), info);
  });

  test('customer info has value equality', () {
    LivechatCustomerInfo info(String value) =>
        LivechatCustomerInfo(name: 'Joe', customParams: {'a': value});
    expect(info('1'), info('1'));
    expect(info('1').hashCode, info('1').hashCode);
    expect(info('1'), isNot(info('2')));
  });
}
