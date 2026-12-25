import XCTest

/// Sets the app up as a new person would, and waits for a real notification.
final class ReminderUITests: XCTestCase {
  private let app = XCUIApplication()
  private let phone = XCUIApplication(bundleIdentifier: "com.apple.springboard")

  override func setUp() {
    continueAfterFailure = false
  }

  func testAReminderArrivesAndOpensTheApp() {
    app.launch()
    shoot("1-welcome")
    tap("Continue")
    tap("That’s my pebble")
    tap("Get fit")
    tap("Let’s go")
    XCTAssertTrue(find("Pick three workout days", in: app).waitForExistence(timeout: 20))
    sleep(1)
    shoot("2-today")

    openReminderSettings()
    tap("Send me a test reminder")
    let allow = phone.buttons["Allow"]
    XCTAssertTrue(allow.waitForExistence(timeout: 20))
    allow.tap()
    sleep(1)
    shoot("3-reminder-settings")
    XCUIDevice.shared.press(.home)
    let banner = arrived()
    sleep(1)  // It slides in.
    shoot("4-notification")
    banner.tap()
    XCTAssertTrue(find("Snooze 10 min", in: app).waitForExistence(timeout: 20))
    shoot("5-reminder")
    tap("Not now")
    tap("All set")

    openReminderSettings()
    tap("Send me a test reminder")
    XCUIDevice.shared.press(.home)
    arrived().press(forDuration: 1.5)
    XCTAssertTrue(phone.buttons["Snooze 10 min"].waitForExistence(timeout: 20))
    shoot("6-notification-buttons")
  }

  private func openReminderSettings() {
    // Flutter adds which tab it is on a second line.
    let tab = app.descendants(matching: .any)
      .matching(NSPredicate(format: "label == %@ OR label BEGINSWITH %@", "You", "You\n"))
      .firstMatch
    XCTAssertTrue(tab.waitForExistence(timeout: 30), "No You tab\n\(app.debugDescription)")
    tab.tap()
    let link = find("Make them hard to miss", in: app)
    for _ in 0..<8 where !(link.exists && link.isHittable) { app.swipeUp() }
    // A tap while the page is still moving only stops it.
    sleep(1)
    link.tap()
  }

  private func arrived() -> XCUIElement {
    let banner = find("This is a test reminder", in: phone)
    XCTAssertTrue(banner.waitForExistence(timeout: 40))
    return banner
  }

  /// Finds something by part of its label, because Flutter joins labels.
  private func find(_ label: String, in place: XCUIApplication) -> XCUIElement {
    place.descendants(matching: .any)
      .matching(NSPredicate(format: "label CONTAINS %@", label)).firstMatch
  }

  private func tap(_ label: String) {
    let element = find(label, in: app)
    XCTAssertTrue(element.waitForExistence(timeout: 30), "No “\(label)”\n\(app.debugDescription)")
    element.tap()
  }

  /// Saves a picture where the machine running the tests asked for it.
  private func shoot(_ name: String) {
    guard let folder = ProcessInfo.processInfo.environment["SCREENSHOTS"] else { return }
    try? XCUIScreen.main.screenshot().pngRepresentation
      .write(to: URL(fileURLWithPath: folder).appendingPathComponent(name + ".png"))
  }
}
