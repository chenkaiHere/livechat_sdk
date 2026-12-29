# livechat_sdk_plus

[![pub package](https://img.shields.io/pub/v/livechat_sdk_plus.svg)](https://pub.dev/packages/livechat_sdk_plus)

[English](README.md) | 简体中文

为 Flutter 应用接入 [LiveChat](https://www.livechat.com) 在线客服聊天。插件封装的是官方最新的聊天组件 SDK：

| 平台 | 官方 SDK | 最低版本 |
| --- | --- | --- |
| Android | [chat-window-android](https://github.com/livechat/chat-window-android) 3.0.3 | API 24 |
| iOS | [chat-window-ios](https://github.com/livechat/chat-window-ios) 2.0.26 | iOS 15.6 |
| Web | [Chat Widget JavaScript API](https://platform.text.com/docs/extending-chat-widget/javascript-api) | |

需要 Flutter 3.19（Dart 3.3）或更高版本。

- 在应用之上打开、关闭聊天窗口。
- 预填客户的姓名、邮箱、分组和自定义参数。
- `show` 和 `hide` 会返回窗口是否真的打开或关闭。
- 聊天上报的内容以带类型的事件送达：新消息（可用于未读角标）、链接点击、加载错误。
- 用户退出登录时清除客户会话。

这是社区插件，与 LiveChat, Inc. 没有关联，也未获其背书。

## 安装

```bash
flutter pub add livechat_sdk_plus
```

你需要一个 LiveChat license id，也就是聊天组件安装代码里的那串数字。然后按[接入配置](#接入配置)完成各平台的设置。

## 使用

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

接口分两部分：应用主动发起的操作是方法，`await` 之后直接拿到结果；聊天主动上报的内容通过 `events` 流送达。

### 方法

| 方法 | 返回值 | 说明 |
| --- | --- | --- |
| `initialize` | `Future<void>` | 必须先调用并等待完成，之后才能调用其他方法。用同一个 license 再次调用，只会更新客户信息和 `interceptLinks`。 |
| `setCustomerInfo` | `Future<void>` | 整体替换客户信息。已加载的聊天会重新加载。 |
| `show` | `Future<bool>` | 打开聊天窗口。窗口打开后返回 `true`。 |
| `hide` | `Future<bool>` | 关闭聊天窗口，会话保留。窗口关闭后返回 `true`。 |
| `isChatOpen` | `bool` | 聊天窗口当前是否打开。 |
| `signOut` | `Future<void>` | 关闭聊天，清除会话和客户信息。用户退出登录时调用。 |

```dart
if (await livechat.show()) {
  unread = 0; // 此时聊天窗口已经打开。
}
```

如果窗口在 15 秒内没有打开或关闭，或者期间又调用了相反的操作，`show` 和 `hide` 返回 `false`。

在 `initialize` 之前调用其他方法，会抛出 code 为 `not_initialized` 的 `PlatformException`。

`setCustomerInfo` 是整体替换。只想改个别字段时，基于当前值修改：

```dart
await livechat.setCustomerInfo(info.copyWith(email: 'joe@mail.com'));
```

### 事件

`events` 是广播流，只包含聊天主动上报的内容：新消息、链接点击、加载错误，以及客户自己关闭窗口。

```dart
final subscription = livechat.events.listen((event) {
  switch (event) {
    case LivechatClosed():
      // 客户关闭了窗口，或应用调用了 hide()。
      break;
    case LivechatMessageReceived(:final text, :final isChatVisible):
      if (!isChatVisible) unread++;
    case LivechatLinkTapped(:final url):
      // 仅在 `initialize(interceptLinks: true)` 时触发，且只支持 Android 和 iOS。
      router.open(url);
    case LivechatError(:final type, :final message):
      log('$type: $message');
    case LivechatFilePickerNotFound(): // 仅 Android
      break;
    default:
      // LivechatOpened，以及以后版本新增的事件类型。
      break;
  }
});
```

- 请在调用 `show` 之前订阅：没有监听者时产生的事件会被丢弃。
- 你自己调用 `show` 和 `hide` 时也会收到 `LivechatOpened` 和 `LivechatClosed`，不需要为此监听，`await` 调用即可。
- 以后的版本可能新增事件类型，请保留 `default` 分支。
- 没有现成的未读数接口。请统计 `isChatVisible == false` 的 `LivechatMessageReceived` 事件，并在聊天打开时清零。只有在 `show` 加载过聊天之后才会收到消息。

## 接入配置

### Android

插件会把托管官方 SDK 的 JitPack 仓库加入你的构建。如果你的 `settings.gradle(.kts)` 设置了
`RepositoriesMode.FAIL_ON_PROJECT_REPOS`，请改为在那里添加：

```kotlin
maven { url = uri("https://jitpack.io") }
```

要修改聊天窗口的外观，在你的应用里声明名为 `LivechatSdkChatTheme` 的 style，它必须继承自
`Theme.AppCompat` 系列主题。错误页的文案可以通过覆盖
[SDK 的字符串资源](https://github.com/livechat/chat-window-android/blob/master/chat-sdk/src/main/res/values/strings.xml)来翻译。

### iOS

把应用的部署目标（以及 `Podfile` 里的 `platform :ios`）设为 15.6 或更高。CocoaPods 和 Swift
Package Manager 都支持。

如果你的 license 开启了文件分享，请在 `Info.plist` 中加入以下 key，否则客户添加附件时应用会崩溃：

- `NSPhotoLibraryUsageDescription`
- `NSCameraUsageDescription`
- `NSMicrophoneUsageDescription`

### Web

不需要修改 `index.html`。如果页面配置了 Content Security Policy，需要允许内联脚本和
`https://cdn.livechatinc.com`。

## 平台差异

- **Android 上的 `signOut`** 会清除应用内*所有* WebView 的 Cookie 和 Web 存储，这是官方 SDK 的实现方式。
- **Web 上的 `signOut`** 会销毁聊天组件，但无法清除会话 Cookie，因为它属于 LiveChat 的域名。
- **聊天打开时调用 `setCustomerInfo`**：iOS 和 Web 立即生效，Android 在下次打开聊天时生效。
- **被移除的 `customParams`**：iOS 的 SDK 无法删除变量，所以会以空值发送。
- **Android 进程被回收**：聊天打开时应用被系统杀掉，用户回来后看到的是 Flutter 页面，而不是聊天页。

## 常见问题

**Android 或 iOS 上聊天一直转圈，也没有 `LivechatError`。** LiveChat 服务器可能拒绝加载页面
（WebView 控制台里能看到 `url_not_allowed`），而官方 SDK 不会上报这种情况。已知的一个原因是
`email` 使用了 `example.com` 域名，测试时请换一个域名。

## 从 `live_chat_plus` 迁移

| `live_chat_plus` | `livechat_sdk_plus` |
| --- | --- |
| `LiveChat().openChatWindow(licenseId: …, username: …, …)` | 先 `initialize(licenseId: …, customerInfo: …)`，再 `show()` |
| `closeChatWindow()` | `hide()` |
| `clearChatSession()` | `signOut()` |
| `onLiveChatEventReceived`：`'chatOpen'`、`'chatClose'`、消息文本 | `events`：`LivechatOpened`、`LivechatClosed`、`LivechatMessageReceived` |
| `index.html` 里的 `<script src="…/live_chat.js">` | 删除 |

## 示例

[示例应用](https://github.com/chenkaiHere/livechat_sdk/tree/HEAD/example)演示了全部方法：

```bash
cd example
flutter run --dart-define=LIVECHAT_LICENSE=<LICENSE_ID>
```

## 问题反馈

Bug 和功能建议请提交到 [issue 列表](https://github.com/chenkaiHere/livechat_sdk/issues)。
