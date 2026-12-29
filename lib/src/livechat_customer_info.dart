import 'package:flutter/foundation.dart';

/// Information about the current customer, passed to LiveChat to pre-fill the
/// pre-chat form and to give agents more context.
@immutable
class LivechatCustomerInfo {
  const LivechatCustomerInfo({
    this.name,
    this.email,
    this.groupId,
    this.customParams = const <String, String>{},
  });

  final String? name;

  final String? email;

  /// Id of the LiveChat group the chat is routed to. Defaults to `0`.
  ///
  /// It has to be an existing group, otherwise the chat may fail to load.
  final String? groupId;

  /// Additional session variables shown to the agent.
  final Map<String, String> customParams;

  /// Returns a copy with the given fields replaced.
  ///
  /// A field can't be reset to `null` this way, create a new object for that.
  LivechatCustomerInfo copyWith({
    String? name,
    String? email,
    String? groupId,
    Map<String, String>? customParams,
  }) =>
      LivechatCustomerInfo(
        name: name ?? this.name,
        email: email ?? this.email,
        groupId: groupId ?? this.groupId,
        customParams: customParams ?? this.customParams,
      );

  /// Serializes this object for the platform side.
  Map<String, Object?> toMap() => <String, Object?>{
        'name': name,
        'email': email,
        'groupId': groupId,
        'customParams': customParams,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LivechatCustomerInfo &&
          other.name == name &&
          other.email == email &&
          other.groupId == groupId &&
          mapEquals(other.customParams, customParams);

  @override
  int get hashCode => Object.hash(
        name,
        email,
        groupId,
        Object.hashAllUnordered(
          customParams.entries.map((e) => Object.hash(e.key, e.value)),
        ),
      );
}
