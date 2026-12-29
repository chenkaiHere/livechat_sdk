import 'dart:async';

import 'livechat_customer_info.dart';
import 'livechat_event.dart';
import 'livechat_sdk_platform_interface.dart';

/// Entry point of the plugin.
///
/// ```dart
/// final livechat = LivechatSdk();
/// await livechat.initialize(licenseId: '<LICENSE_ID>');
/// await livechat.show();
/// ```
///
/// What the app asks for is a method whose future reports the result. Only
/// what the chat reports by itself, such as a new message or the customer
/// closing the window, arrives through [events].
class LivechatSdk {
  /// Returns the shared instance.
  factory LivechatSdk() => _instance;

  LivechatSdk._();

  static final LivechatSdk _instance = LivechatSdk._();

  LivechatSdkPlatform get _platform => LivechatSdkPlatform.instance;

  /// How long [show] and [hide] wait for the chat window at most.
  static const _settleTimeout = Duration(seconds: 15);

  LivechatSdkPlatform? _observed;
  StreamSubscription<LivechatEvent>? _subscription;
  final _changes = StreamController<void>.broadcast();
  bool _isChatOpen = false;
  int _request = 0;

  /// Whether the chat window is currently open.
  ///
  /// Tracked from the first call of [initialize] on.
  bool get isChatOpen => _isChatOpen;

  /// Follows the state of the chat window, so that the app doesn't have to
  /// listen to [events] for the result of its own calls.
  void _observe() {
    final platform = _platform;
    if (identical(platform, _observed)) return;
    _subscription?.cancel();
    _observed = platform;
    _isChatOpen = false;
    _subscription = platform.events.listen((event) {
      if (event is! LivechatOpened && event is! LivechatClosed) return;
      _isChatOpen = event is LivechatOpened;
      _changes.add(null);
    }, onError: (Object _) {});
  }

  /// Completes once the chat window is [open], a later call asks for something
  /// else, or the timeout elapses. Returns whether the window is [open] then.
  Future<bool> _settle(bool open) async {
    final request = ++_request;
    _changes.add(null);
    if (_isChatOpen != open) {
      await _changes.stream
          .firstWhere((_) => _isChatOpen == open || request != _request)
          .timeout(_settleTimeout, onTimeout: () {});
    }
    return _isChatOpen == open;
  }

  /// Initializes the SDK. Must complete before any other method is called.
  ///
  /// Calling it again with the same [licenseId] keeps the loaded chat and only
  /// updates [customerInfo] and [interceptLinks].
  ///
  /// When [interceptLinks] is `true`, links tapped in the chat are reported as
  /// [LivechatLinkTapped] instead of being opened in the browser. It has no
  /// effect on Web.
  Future<void> initialize({
    required String licenseId,
    LivechatCustomerInfo customerInfo = const LivechatCustomerInfo(),
    bool interceptLinks = false,
  }) async {
    final license = licenseId.trim();
    if (license.isEmpty) {
      throw ArgumentError.value(licenseId, 'licenseId', 'must not be empty');
    }
    _observe();
    await _platform.initialize(
      licenseId: license,
      customerInfo: customerInfo,
      interceptLinks: interceptLinks,
    );
  }

  /// Replaces all customer information.
  ///
  /// If the chat was already loaded, it reloads to pick up the change. On
  /// Android a chat which is currently visible reloads the next time it opens.
  Future<void> setCustomerInfo(LivechatCustomerInfo customerInfo) =>
      _platform.setCustomerInfo(customerInfo);

  /// Opens the chat window on top of the app.
  ///
  /// Returns `true` once the window is open, so the result doesn't have to be
  /// picked up from [events]. Returns `false` if the window did not open
  /// within 15 seconds, or [hide] or [signOut] was called in the meantime.
  Future<bool> show() async {
    _observe();
    await _platform.show();
    return _settle(true);
  }

  /// Closes the chat window. The conversation is kept, and new messages are
  /// still reported through [events].
  ///
  /// Returns `true` once the window is closed, and `false` if it did not close
  /// within 15 seconds or [show] was called in the meantime.
  Future<bool> hide() async {
    _observe();
    await _platform.hide();
    return _settle(false);
  }

  /// Ends the customer's session: closes the chat window, clears the session
  /// stored on the device and resets the customer information.
  ///
  /// Call it when the user logs out of your app. On Android the official SDK
  /// does this by clearing the cookies and storage of *all* WebViews in the
  /// app. On Web the widget is destroyed, but the session cookie, which belongs
  /// to LiveChat's domain, can't be cleared.
  Future<void> signOut() async {
    _observe();
    await _platform.signOut();
    await _settle(false);
  }

  /// Broadcast stream of what the chat reports by itself: new messages, tapped
  /// links, load errors, and the window being closed by the customer. Events
  /// which occur while there is no listener are dropped.
  ///
  /// [LivechatOpened] and [LivechatClosed] are emitted for [show] and [hide]
  /// too, but there is no need to listen for those: await the call instead.
  Stream<LivechatEvent> get events => _platform.events;
}
