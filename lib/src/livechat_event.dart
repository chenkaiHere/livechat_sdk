import 'package:flutter/foundation.dart';

/// An event emitted by the chat. See [LivechatSdk.events].
///
/// New kinds of events can be added in any release, which is why this class is
/// not sealed: ignore the events you don't handle.
@immutable
abstract class LivechatEvent {
  const LivechatEvent();

  /// Parses an event sent by the platform side. Returns `null` for event types
  /// this version does not know.
  static LivechatEvent? fromMap(Map<Object?, Object?> map) {
    switch (map['type']) {
      case 'opened':
        return const LivechatOpened();
      case 'closed':
        return const LivechatClosed();
      case 'message':
        final timestamp = map['timestamp'] as num?;
        return LivechatMessageReceived(
          id: map['id'] as String?,
          text: map['text'] as String?,
          authorName: map['authorName'] as String?,
          timestamp: timestamp == null
              ? null
              : DateTime.fromMillisecondsSinceEpoch(timestamp.toInt()),
          isChatVisible: map['isChatVisible'] as bool? ?? false,
        );
      case 'linkTapped':
        final url = map['url'] as String?;
        return url == null || url.isEmpty
            ? null
            : LivechatLinkTapped(Uri.parse(url));
      case 'error':
        return LivechatError(
          type: LivechatErrorType.values.firstWhere(
            (type) => type.name == map['errorType'],
            orElse: () => LivechatErrorType.unknown,
          ),
          message: map['message'] as String? ?? '',
        );
      case 'filePickerNotFound':
        return const LivechatFilePickerNotFound();
      default:
        return null;
    }
  }
}

/// The chat window became visible.
final class LivechatOpened extends LivechatEvent {
  const LivechatOpened();
}

/// The chat window was closed, by the customer or by [LivechatSdk.hide].
final class LivechatClosed extends LivechatEvent {
  const LivechatClosed();
}

/// A new message arrived. Use it, for example, to update an unread badge when
/// [isChatVisible] is `false`.
final class LivechatMessageReceived extends LivechatEvent {
  const LivechatMessageReceived({
    this.id,
    this.text,
    this.authorName,
    this.timestamp,
    required this.isChatVisible,
  });

  final String? id;

  /// Message text. The Web API does not document this field, so it can be
  /// `null` there.
  final String? text;

  final String? authorName;

  final DateTime? timestamp;

  /// Whether the chat window was visible when the message arrived.
  final bool isChatVisible;
}

/// The customer tapped a link in the chat.
///
/// Only emitted on Android and iOS, and only when the SDK was initialized with
/// `interceptLinks: true`. The link is then *not* opened by the SDK.
final class LivechatLinkTapped extends LivechatEvent {
  const LivechatLinkTapped(this.url);

  final Uri url;
}

/// The chat failed to load. The chat window shows its own error view.
final class LivechatError extends LivechatEvent {
  const LivechatError({required this.type, required this.message});

  final LivechatErrorType type;

  final String message;
}

/// Android only: the device has no app able to pick files.
final class LivechatFilePickerNotFound extends LivechatEvent {
  const LivechatFilePickerNotFound();
}

/// Category of a [LivechatError].
enum LivechatErrorType {
  /// The chat could not be reached, e.g. the device is offline.
  network,

  /// The server answered with an HTTP error. Android only.
  http,

  /// Anything else, including categories added to the SDKs later on.
  unknown,
}
