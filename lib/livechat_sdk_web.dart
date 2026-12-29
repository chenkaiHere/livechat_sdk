import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter/services.dart';
import 'package:flutter_web_plugins/flutter_web_plugins.dart';
import 'package:web/web.dart' as web;

import 'src/livechat_customer_info.dart';
import 'src/livechat_event.dart';
import 'src/livechat_sdk_platform_interface.dart';

/// Web implementation, based on the Chat Widget JavaScript API:
/// https://platform.text.com/docs/extending-chat-widget/javascript-api
class LivechatSdkWeb extends LivechatSdkPlatform {
  LivechatSdkWeb();

  static void registerWith(Registrar registrar) {
    LivechatSdkPlatform.instance = LivechatSdkWeb();
  }

  final _events = StreamController<LivechatEvent>.broadcast();

  String? _licenseId;
  LivechatCustomerInfo _customerInfo = const LivechatCustomerInfo();

  _LiveChatWidget? _widget;
  bool _ready = false;
  bool _visible = false;

  /// Whether the app wants the chat to be open. Until the first [show] the
  /// widget, including its minimized bubble, is kept hidden like on mobile.
  bool _shown = false;

  /// Completes when the script of [_widget] has run, or failed to load.
  Completer<void>? _loading;

  /// Calls run one after another, as unloading a widget has to wait.
  Future<void> _queue = Future<void>.value();

  Future<void> _enqueue(FutureOr<void> Function() action) {
    final result = _queue.then((_) => action());
    _queue = result.then((_) {}, onError: (_) {});
    return result;
  }

  @override
  Stream<LivechatEvent> get events => _events.stream;

  @override
  Future<void> initialize({
    required String licenseId,
    required LivechatCustomerInfo customerInfo,
    required bool interceptLinks,
  }) =>
      _enqueue(() async {
        if (int.tryParse(licenseId) == null) {
          throw PlatformException(
            code: 'invalid_argument',
            message: 'licenseId must be a number, got "$licenseId".',
          );
        }
        if (_licenseId == licenseId) {
          await _setCustomerInfo(customerInfo);
          return;
        }
        await _unload();
        _licenseId = licenseId;
        _customerInfo = customerInfo;
        _load();
      });

  @override
  Future<void> setCustomerInfo(LivechatCustomerInfo customerInfo) =>
      _enqueue(() => _setCustomerInfo(customerInfo));

  Future<void> _setCustomerInfo(LivechatCustomerInfo customerInfo) async {
    _ensureInitialized();
    final groupChanged = customerInfo.groupId != _customerInfo.groupId;
    _customerInfo = customerInfo;
    if (_widget == null) return;
    if (groupChanged) {
      // The group is only read when the widget loads.
      final reopen = _shown;
      await _unload();
      _shown = reopen;
      _load();
    } else {
      _applyCustomerInfo();
    }
  }

  @override
  Future<void> show() => _enqueue(() {
        _ensureInitialized();
        _shown = true;
        if (_widget == null) _load();
        _widget!.call('maximize');
      });

  @override
  Future<void> hide() => _enqueue(() {
        _ensureInitialized();
        _shown = false;
        _widget?.call('hide');
      });

  @override
  Future<void> signOut() => _enqueue(() async {
        _ensureInitialized();
        await _unload();
        _customerInfo = const LivechatCustomerInfo();
      });

  void _ensureInitialized() {
    if (_licenseId == null) {
      throw PlatformException(
        code: 'not_initialized',
        message: 'Call initialize() first.',
      );
    }
  }

  void _load() {
    final config = JSObject()
      ..['license'] = int.parse(_licenseId!).toJS
      ..['asyncInit'] = true.toJS
      ..['integration_name'] = 'livechat_sdk_flutter'.toJS;
    final group = int.tryParse(_customerInfo.groupId ?? '');
    if (group != null) config['group'] = group.toJS;
    globalContext['__lc'] = config;

    final snippet = web.document.createElement('script')
        as web.HTMLScriptElement
      ..text = _snippet;
    web.document.head!.appendChild(snippet);
    snippet.remove();

    final widget = _liveChatWidget;
    if (widget == null) {
      throw PlatformException(
        code: 'load_failed',
        message: 'The LiveChat snippet did not run. Check the Content Security '
            'Policy of the page.',
      );
    }
    _widget = widget;
    final loading = _loading = Completer<void>();

    // Callbacks of a widget which was unloaded in the meantime are ignored.
    void on(String event, void Function(JSObject? data) handler) {
      widget.on(
        event,
        (JSAny? data) {
          if (identical(_widget, widget)) handler(data as JSObject?);
        }.toJS,
      );
    }

    on('ready', _onReady);
    on('visibility_changed', _onVisibilityChanged);
    on('new_event', _onNewEvent);

    if (!_shown) widget.call('hide');
    _applyCustomerInfo();
    widget.init();

    final script = _trackingScript;
    script?.onerror = (JSAny? _) {
      if (!loading.isCompleted) loading.complete();
      if (!identical(_widget, widget)) return;
      _removeWidget();
      _events.add(
        const LivechatError(
          type: LivechatErrorType.network,
          message: 'Unable to load the LiveChat script.',
        ),
      );
    }.toJS;
  }

  Future<void> _unload() async {
    final widget = _widget;
    if (widget == null) return;
    // A script which is being loaded can't be stopped, and would start with the
    // configuration of the next widget.
    await _loading?.future.timeout(_loadTimeout, onTimeout: () {});
    // The script failed to load, which removed the widget already.
    if (!identical(_widget, widget)) return;
    _removeWidget();
    if (_ready) {
      widget.call('destroy');
    } else {
      // Not loaded yet: destroy it as soon as it is.
      widget.on('ready', ((JSAny? _) => widget.call('destroy')).toJS);
    }
    _ready = false;
    _setVisible(false);
  }

  void _removeWidget() {
    _trackingScript?.remove();
    _widget = null;
    _shown = false;
    globalContext.delete('LiveChatWidget'.toJS);
    globalContext.delete('__lc'.toJS);
  }

  void _applyCustomerInfo() {
    final widget = _widget!;
    final info = _customerInfo;
    if (info.name case final name?) {
      widget.call('set_customer_name', name.toJS);
    }
    if (info.email case final email?) {
      widget.call('set_customer_email', email.toJS);
    }
    widget.call('set_session_variables', info.customParams.jsify());
  }

  void _onReady(JSObject? data) {
    _ready = true;
    if (!_loading!.isCompleted) _loading!.complete();
    // The initial visibility is not reported by `visibility_changed`.
    final state = data?['state'] as JSObject?;
    _setVisible(state?.string('visibility') == 'maximized');
    if (_visible != _shown) _widget!.call(_shown ? 'maximize' : 'hide');
  }

  void _onVisibilityChanged(JSObject? data) {
    final visible = data?.string('visibility') == 'maximized';
    // The customer can open and minimize the widget as well.
    if (_ready) _shown = visible;
    _setVisible(visible);
  }

  void _setVisible(bool visible) {
    if (visible == _visible) return;
    _visible = visible;
    _events.add(visible ? const LivechatOpened() : const LivechatClosed());
  }

  void _onNewEvent(JSObject? data) {
    final author = data?['author'] as JSObject?;
    if (data == null || author?.string('type') != 'agent') return;
    final timestamp = data['timestamp'];
    _events.add(
      LivechatMessageReceived(
        id: data.string('id'),
        text: data.string('text'),
        authorName: author?.string('name'),
        timestamp: timestamp != null && timestamp.typeofEquals('number')
            ? DateTime.fromMillisecondsSinceEpoch(
                (timestamp as JSNumber).toDartDouble.toInt(),
              )
            : null,
        // Greetings can arrive before `ready`.
        isChatVisible: _shown,
      ),
    );
  }
}

extension on JSObject {
  String? string(String key) {
    final value = this[key];
    return value != null && value.typeofEquals('string')
        ? (value as JSString).toDart
        : null;
  }
}

@JS('LiveChatWidget')
external _LiveChatWidget? get _liveChatWidget;

extension type _LiveChatWidget._(JSObject _) implements JSObject {
  external void on(String event, JSFunction handler);
  external void call(String method, [JSAny? data]);
  external void init();
}

const _loadTimeout = Duration(seconds: 15);

const _trackingUrl = 'https://cdn.livechatinc.com/tracking.js';

web.HTMLScriptElement? get _trackingScript =>
    web.document.querySelector('script[src="$_trackingUrl"]')
        as web.HTMLScriptElement?;

/// The official installation snippet.
const _snippet = '''
;(function(n,t,c){function i(n){return e._h?e._h.apply(null,n):e._q.push(n)}
var e={_q:[],_h:null,_v:"2.0",
on:function(){i(["on",c.call(arguments)])},
once:function(){i(["once",c.call(arguments)])},
off:function(){i(["off",c.call(arguments)])},
get:function(){if(!e._h)throw new Error("[LiveChatWidget] You can't use getters before load.");return i(["get",c.call(arguments)])},
call:function(){i(["call",c.call(arguments)])},
init:function(){var n=t.createElement("script");n.async=!0,n.type="text/javascript",n.src="$_trackingUrl",t.head.appendChild(n)}};
!n.__lc.asyncInit&&e.init(),n.LiveChatWidget=n.LiveChatWidget||e}(window,document,[].slice))
''';
