import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'livechat_customer_info.dart';
import 'livechat_event.dart';
import 'livechat_sdk_platform_interface.dart';

/// Implementation of [LivechatSdkPlatform] used on Android and iOS.
class MethodChannelLivechatSdk extends LivechatSdkPlatform {
  @visibleForTesting
  static const methodChannel = MethodChannel('livechat_sdk');

  @visibleForTesting
  static const eventChannel = EventChannel('livechat_sdk/events');

  // The platform side supports a single sink, so all listeners have to share
  // one stream.
  @override
  late final Stream<LivechatEvent> events = eventChannel
      .receiveBroadcastStream()
      .map((event) => LivechatEvent.fromMap(event as Map<Object?, Object?>))
      .where((event) => event != null)
      .cast<LivechatEvent>();

  @override
  Future<void> initialize({
    required String licenseId,
    required LivechatCustomerInfo customerInfo,
    required bool interceptLinks,
  }) =>
      methodChannel.invokeMethod<void>('initialize', <String, Object?>{
        'licenseId': licenseId,
        'customerInfo': customerInfo.toMap(),
        'interceptLinks': interceptLinks,
      });

  @override
  Future<void> setCustomerInfo(LivechatCustomerInfo customerInfo) =>
      methodChannel.invokeMethod<void>('setCustomerInfo', customerInfo.toMap());

  @override
  Future<void> show() => methodChannel.invokeMethod<void>('show');

  @override
  Future<void> hide() => methodChannel.invokeMethod<void>('hide');

  @override
  Future<void> signOut() => methodChannel.invokeMethod<void>('signOut');
}
