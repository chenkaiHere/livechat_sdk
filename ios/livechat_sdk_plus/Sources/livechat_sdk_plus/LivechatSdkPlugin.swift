import Flutter
import LiveChat
import UIKit

/// Bridges Flutter to the official LiveChat iOS SDK (2.x).
public class LivechatSdkPlugin: NSObject, FlutterPlugin {
  /// The SDK ignores calls made while the chat is animating, so its state has to
  /// be tracked to be able to apply them afterwards.
  private enum ChatState {
    case hidden, presenting, presented, dismissing
  }

  private var eventSink: FlutterEventSink?
  private var licenseId: String?
  private var interceptLinks = false
  private var customParams: [String: String] = [:]

  private var state = ChatState.hidden
  /// Whether the chat should be visible once the running animation is done.
  private var shouldBeVisible = false

  public static func register(with registrar: FlutterPluginRegistrar) {
    let instance = LivechatSdkPlugin()
    let methodChannel = FlutterMethodChannel(
      name: "livechat_sdk", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(instance, channel: methodChannel)
    let eventChannel = FlutterEventChannel(
      name: "livechat_sdk/events", binaryMessenger: registrar.messenger())
    eventChannel.setStreamHandler(instance)
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let arguments = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "initialize":
      initialize(arguments, result: result)
    case "setCustomerInfo", "show", "hide", "signOut":
      guard licenseId != nil else {
        result(
          FlutterError(
            code: "not_initialized", message: "Call initialize() first.", details: nil))
        return
      }
      switch call.method {
      case "setCustomerInfo": setCustomerInfo(arguments)
      case "show": show()
      case "hide": hide()
      default: signOut()
      }
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func initialize(_ arguments: [String: Any], result: FlutterResult) {
    let license = (arguments["licenseId"] as? String ?? "")
      .trimmingCharacters(in: .whitespacesAndNewlines)
    guard !license.isEmpty else {
      result(
        FlutterError(
          code: "invalid_argument", message: "licenseId must not be empty.", details: nil))
      return
    }
    interceptLinks = arguments["interceptLinks"] as? Bool ?? false
    if license != licenseId {
      if licenseId != nil { hide() }
      licenseId = license
      LiveChat.licenseId = license
    }
    LiveChat.delegate = self
    setCustomerInfo(arguments["customerInfo"] as? [String: Any] ?? [:])
    result(nil)
  }

  /// The SDK reloads a loaded chat by itself when any of these values change.
  private func setCustomerInfo(_ info: [String: Any]) {
    LiveChat.name = info["name"] as? String
    LiveChat.email = info["email"] as? String
    LiveChat.groupId = info["groupId"] as? String

    let params = info["customParams"] as? [String: String] ?? [:]
    // The SDK can't remove variables, so clear the ones which are gone.
    for key in customParams.keys where params[key] == nil && customParams[key] != "" {
      LiveChat.setVariable(withKey: key, value: "")
    }
    for (key, value) in params where customParams[key] != value {
      LiveChat.setVariable(withKey: key, value: value)
    }
    customParams = customParams.mapValues { _ in "" }.merging(params) { $1 }
  }

  private func show() {
    shouldBeVisible = true
    guard state == .hidden else { return }
    state = .presenting
    // Required for apps which use scenes, as new Flutter apps do.
    LiveChat.windowScene = Self.activeWindowScene
    LiveChat.presentChat { [weak self] _ in
      guard let self else { return }
      self.state = .presented
      self.emit("opened")
      if !self.shouldBeVisible { self.hide() }
    }
  }

  private func hide() {
    shouldBeVisible = false
    guard state == .presented else { return }
    state = .dismissing
    LiveChat.dismissChat()
  }

  private func signOut() {
    hide()
    setCustomerInfo([:])
    LiveChat.clearSession()
  }

  private static var activeWindowScene: UIWindowScene? {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    return scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
  }

  private func emit(_ type: String, _ data: [String: Any] = [:]) {
    eventSink?(data.merging(["type": type]) { $1 })
  }
}

extension LivechatSdkPlugin: FlutterStreamHandler {
  public func onListen(
    withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink
  ) -> FlutterError? {
    eventSink = events
    return nil
  }

  public func onCancel(withArguments arguments: Any?) -> FlutterError? {
    eventSink = nil
    return nil
  }
}

extension LivechatSdkPlugin: LiveChatDelegate {
  public func received(message: LiveChatMessage) {
    emit(
      "message",
      [
        "id": message.id,
        "text": message.text,
        "authorName": message.authorName,
        "timestamp": Int64(message.date.timeIntervalSince1970 * 1000),
        "isChatVisible": LiveChat.isChatPresented,
      ])
  }

  /// Called for both `dismissChat()` and the close button inside of the chat.
  public func chatDismissed() {
    // A dismissal which was not started by hide() is the customer's wish.
    if state == .presented { shouldBeVisible = false }
    // The SDK is still finishing the dismissal at this point.
    DispatchQueue.main.async { [self] in
      state = .hidden
      emit("closed")
      if shouldBeVisible { show() }
    }
  }

  public func handle(URL url: URL) {
    if interceptLinks {
      emit("linkTapped", ["url": url.absoluteString])
    } else {
      UIApplication.shared.open(url)
    }
  }

  public func chatLoadingFailed(with error: Error) {
    let error = error as NSError
    let isUrlError = error.domain == NSURLErrorDomain
    // Reported when a reload replaces a running load.
    if isUrlError && error.code == NSURLErrorCancelled { return }
    emit(
      "error",
      [
        "errorType": isUrlError ? "network" : "unknown",
        "message": error.localizedDescription,
      ])
  }
}
