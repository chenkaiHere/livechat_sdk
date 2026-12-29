import Flutter
import XCTest

@testable import livechat_sdk_plus

class RunnerTests: XCTestCase {
  private func call(_ method: String, _ arguments: Any? = nil) -> Any? {
    var value: Any?
    LivechatSdkPlugin().handle(FlutterMethodCall(methodName: method, arguments: arguments)) {
      value = $0
    }
    return value
  }

  func testMethodsFailBeforeInitialize() {
    for method in ["setCustomerInfo", "show", "hide", "signOut"] {
      XCTAssertEqual((call(method) as? FlutterError)?.code, "not_initialized")
    }
  }

  func testInitializeRejectsBlankLicense() {
    let error = call("initialize", ["licenseId": " "]) as? FlutterError
    XCTAssertEqual(error?.code, "invalid_argument")
  }

  func testUnknownMethodIsNotImplemented() {
    XCTAssertTrue(call("unknown") as? NSObject === FlutterMethodNotImplemented)
  }
}
