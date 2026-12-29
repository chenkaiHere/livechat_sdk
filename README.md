# livechat_sdk_plus

[![pub package](https://img.shields.io/pub/v/livechat_sdk_plus.svg)](https://pub.dev/packages/livechat_sdk_plus)

English | [简体中文](https://github.com/chenkaiHere/livechat_sdk/blob/HEAD/README.zh-CN.md)

Add [LiveChat](https://www.livechat.com) customer support chat to your Flutter app. The plugin wraps
the official, up-to-date chat widget SDKs:

| Platform | Official SDK | Minimum version |
| --- | --- | --- |
| Android | [chat-window-android](https://github.com/livechat/chat-window-android) 3.0.3 | API 24 |
| iOS | [chat-window-ios](https://github.com/livechat/chat-window-ios) 2.0.26 | iOS 15.6 |
| Web | [Chat Widget JavaScript API](https://platform.text.com/docs/extending-chat-widget/javascript-api) | |

Requires Flutter 3.19 (Dart 3.3) or later.

- Open and close the chat window on top of your app.
- Pre-fill the customer's name, email, group and custom parameters.
- `show` and `hide` report whether the window actually opened or closed.
- Typed events for what the chat reports: new messages (for unread badges), tapped links, load errors.
- Sign the customer out when they log out of your app.

This is a community plugin. It is not affiliated with or endorsed by LiveChat, Inc.

## Installation

```bash
flutter pub add livechat_sdk_plus
```

You need a LiveChat license id, which is the number in your chat widget's installation code. Then
follow the [setup](#setup) of each platform you support.

## Usage

```dart
import 'package:livechat_sdk_plus/livechat_sdk_plus.dart';

final livechat = LivechatSdk();

await livechat.initialize(
  licenseId: '<LICENSE_ID>',
  customerInfo: const LivechatCustomerInfo(
    name: 'Joe',
    email: 'joe@mail.com',
    groupId: '0',
    customParams: {'plan': 'pro'},
  ),
);

await livechat.show();
```

The API has two parts. What your app asks for is a method, and awaiting it gives you the result.
What the chat reports by itself arrives through the `events` stream.

### Methods

| Method | Returns | |
| --- | --- | --- |
| `initialize` | `Future<void>` | Has to complete before any other method is called. Calling it again with the same license only updates the customer information and `interceptLinks`. |
| `setCustomerInfo` | `Future<void>` | Replaces all customer information. A loaded chat reloads. |
| `show` | `Future<bool>` | Opens the chat window. `true` once it is open. |
| `hide` | `Future<bool>` | Closes the chat window, keeping the conversation. `true` once it is closed. |
| `isChatOpen` | `bool` | Whether the chat window is open right now. |
| `signOut` | `Future<void>` | Closes the chat, clears the session and the customer information. Call it when the user logs out. |

```dart
if (await livechat.show()) {
  unread = 0; // The chat window is open now.
}
```

`show` and `hide` return `false` if the window did not open or close within 15 seconds, or if the
opposite call was made in the meantime.

Calling a method before `initialize` throws a `PlatformException` with the code `not_initialized`.

`setCustomerInfo` replaces everything. To change single fields, start from the current value:

```dart
await livechat.setCustomerInfo(info.copyWith(email: 'joe@mail.com'));
```

### Events

`events` is a broadcast stream of what the chat reports by itself: a new message, a tapped link, a
load error, or the customer closing the window.

```dart
final subscription = livechat.events.listen((event) {
  switch (event) {
    case LivechatClosed():
      // The customer closed the window, or the app called hide().
      break;
    case LivechatMessageReceived(:final text, :final isChatVisible):
      if (!isChatVisible) unread++;
    case LivechatLinkTapped(:final url):
      // Only with `initialize(interceptLinks: true)`, on Android and iOS.
      router.open(url);
    case LivechatError(:final type, :final message):
      log('$type: $message');
    case LivechatFilePickerNotFound(): // Android only
      break;
    default:
      // LivechatOpened, and kinds of events added in later versions.
      break;
  }
});
```

- Listen before calling `show`: events which occur while there is no listener are dropped.
- `LivechatOpened` and `LivechatClosed` are emitted for your own `show` and `hide` calls as well.
  There is no need to listen for those, await the call instead.
- New kinds of events can be added in any release, so keep the `default` branch.
- There is no unread counter. Count `LivechatMessageReceived` events with `isChatVisible == false`,
  and reset the count when the chat opens. Messages are only received once the chat has been loaded
  by `show`.

## Setup

### Android

The plugin adds the JitPack repository, which hosts the official SDK, to your build. If your
`settings.gradle(.kts)` sets `RepositoriesMode.FAIL_ON_PROJECT_REPOS`, add it there instead:

```kotlin
maven { url = uri("https://jitpack.io") }
```

To change the look of the chat window, declare a style named `LivechatSdkChatTheme` in your app. It
has to inherit from a `Theme.AppCompat` theme. The texts of the error view can be translated by
overriding the [strings of the SDK](https://github.com/livechat/chat-window-android/blob/master/chat-sdk/src/main/res/values/strings.xml).

### iOS

Set the deployment target of your app (and `platform :ios` in the `Podfile`) to 15.6 or higher. Both
CocoaPods and Swift Package Manager are supported.

If file sharing is enabled for your license, add these keys to `Info.plist`, otherwise the app
crashes when the customer attaches a file:

- `NSPhotoLibraryUsageDescription`
- `NSCameraUsageDescription`
- `NSMicrophoneUsageDescription`

### Web

No changes to `index.html` are needed. A Content Security Policy has to allow inline scripts and
`https://cdn.livechatinc.com`.

## Platform differences

- **`signOut` on Android** clears the cookies and web storage of *all* WebViews in the app. This is
  how the official SDK implements it.
- **`signOut` on Web** destroys the widget, but can't clear the session cookie, which belongs to
  LiveChat's domain.
- **`setCustomerInfo` while the chat is open** takes effect immediately on iOS and Web, and the next
  time the chat is opened on Android.
- **Removed `customParams`** are sent with an empty value on iOS, where the SDK can't delete them.
- **Android process death:** if Android kills the app while the chat is open, the user returns to the
  Flutter app instead of the chat.

## Troubleshooting

**The chat keeps loading on Android or iOS, without a `LivechatError`.** LiveChat's server can refuse
to load the page (`url_not_allowed` in the WebView console), which the official SDKs don't report.
One known cause is an `email` at `example.com`, so use a different domain for testing.

## Migrating from `live_chat_plus`

| `live_chat_plus` | `livechat_sdk_plus` |
| --- | --- |
| `LiveChat().openChatWindow(licenseId: …, username: …, …)` | `initialize(licenseId: …, customerInfo: …)`, then `show()` |
| `closeChatWindow()` | `hide()` |
| `clearChatSession()` | `signOut()` |
| `onLiveChatEventReceived`: `'chatOpen'`, `'chatClose'`, text | `events`: `LivechatOpened`, `LivechatClosed`, `LivechatMessageReceived` |
| `<script src="…/live_chat.js">` in `index.html` | Remove it |

## Example

The [example app](https://github.com/chenkaiHere/livechat_sdk/tree/HEAD/example) exercises every method:

```bash
cd example
flutter run --dart-define=LIVECHAT_LICENSE=<LICENSE_ID>
```

## Issues

Please report bugs and feature requests in the [issue tracker](https://github.com/chenkaiHere/livechat_sdk/issues).
