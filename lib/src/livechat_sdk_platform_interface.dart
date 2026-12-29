import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import 'livechat_customer_info.dart';
import 'livechat_event.dart';
import 'livechat_sdk_method_channel.dart';

/// The interface platform implementations of this plugin have to extend.
abstract class LivechatSdkPlatform extends PlatformInterface {
  LivechatSdkPlatform() : super(token: _token);

  static final Object _token = Object();

  static LivechatSdkPlatform _instance = MethodChannelLivechatSdk();

  /// The instance in use. Defaults to [MethodChannelLivechatSdk].
  static LivechatSdkPlatform get instance => _instance;

  static set instance(LivechatSdkPlatform instance) {
    PlatformInterface.verifyToken(instance, _token);
    _instance = instance;
  }

  Future<void> initialize({
    required String licenseId,
    required LivechatCustomerInfo customerInfo,
    required bool interceptLinks,
  }) =>
      throw UnimplementedError('initialize() has not been implemented.');

  Future<void> setCustomerInfo(LivechatCustomerInfo customerInfo) =>
      throw UnimplementedError('setCustomerInfo() has not been implemented.');

  Future<void> show() =>
      throw UnimplementedError('show() has not been implemented.');

  Future<void> hide() =>
      throw UnimplementedError('hide() has not been implemented.');

  Future<void> signOut() =>
      throw UnimplementedError('signOut() has not been implemented.');

  Stream<LivechatEvent> get events =>
      throw UnimplementedError('events has not been implemented.');
}
