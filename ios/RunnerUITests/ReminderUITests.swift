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
    let allow = phone.buttons["Allow"].firstMatch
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

  /// Speech, files and calendars all need the phone, so this checks them there.
  func testBringsInAPlanAndReadsItAloud() {
    app.launch()
    if find("Continue", in: app).waitForExistence(timeout: 15) {
      tap("Continue")
      tap("That’s my pebble")
      tap("Get fit")
      tap("Let’s go")
    }
    let tab = app.descendants(matching: .any)
      .matching(NSPredicate(format: "label == %@ OR label BEGINSWITH %@", "Tasks", "Tasks\n"))
      .firstMatch
    XCTAssertTrue(tab.waitForExistence(timeout: 30), "No Tasks tab\n\(app.debugDescription)")
    tab.tap()
    tap("Import")

    tap("Choose a file")
    let cancel = app.buttons["Cancel"]
    XCTAssertTrue(cancel.waitForExistence(timeout: 30), "No files\n\(app.debugDescription)")
    shoot("7-files")
    cancel.tap()

    tap("Link a calendar")
    let allow = phone.buttons["Allow Full Access"].firstMatch
    if allow.waitForExistence(timeout: 10) { allow.tap() }
    // Only calendars that the app was allowed to read are listed.
    let choose = find("Link it", in: app)
    XCTAssertTrue(choose.waitForExistence(timeout: 20), "No calendars\n\(app.debugDescription)")
    sleep(1)
    shoot("8-calendars")
    app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2)).tap()

    tap("Paste a plan")
    let field = app.descendants(matching: .any)
      .matching(
        NSPredicate(
          format: "elementType == %d OR elementType == %d",
          XCUIElement.ElementType.textView.rawValue, XCUIElement.ElementType.textField.rawValue)
      ).firstMatch
    XCTAssertTrue(field.waitForExistence(timeout: 20), "No field\n\(app.debugDescription)")
    field.tap()
    field.typeText("- Learn DNS\n  It turns names into addresses and then some more words to say")
    tap("Find the todos")
    tap("Add 1 todo")
    // Its checkbox is called "Mark Learn DNS as done".
    let todo = app.descendants(matching: .any)
      .matching(NSPredicate(format: "label BEGINSWITH %@", "Learn DNS")).firstMatch
    XCTAssertTrue(todo.waitForExistence(timeout: 20), "Not added\n\(app.debugDescription)")
    todo.tap()
    tap("Listen")
    XCTAssertTrue(
      find("Pause", in: app).waitForExistence(timeout: 10), "Silent\n\(app.debugDescription)")
    shoot("9-listening")
    // It says when it's done.
    XCTAssertTrue(
      find("Listen", in: app).waitForExistence(timeout: 60), "Never ended\n\(app.debugDescription)")

    tap("Record a voice note")
    let microphone = phone.buttons["Allow"].firstMatch
    if microphone.waitForExistence(timeout: 10) { microphone.tap() }
    XCTAssertTrue(
      find("Stop and save", in: app).waitForExistence(timeout: 20),
      "Not recording\n\(app.debugDescription)")
    sleep(3)
    shoot("10-recording")
    tap("Stop and save")
    XCTAssertTrue(
      find("Play voice note", in: app).waitForExistence(timeout: 20),
      "Not saved\n\(app.debugDescription)")
    sleep(2)
    shoot("11-voice-note")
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
