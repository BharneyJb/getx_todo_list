import Flutter
import os
import UIKit
import UserNotifications

/// Connects the app to its reminders. The iPhone delivers them as
/// notifications, which it has to be given ahead of time.
final class Reminders: NSObject, UNUserNotificationCenterDelegate {
  static let shared = Reminders()

  private let center = UNUserNotificationCenter.current()
  private let saved = UserDefaults.standard
  private var channel: FlutterMethodChannel?

  /// What someone last chose on a reminder, until the app asks for it.
  private var choice: [String: Any]?

  private let log = Logger(subsystem: "com.bharneyjb.pebbly", category: "reminders")
  private var updating = false
  private var changedWhileUpdating = false

  private override init() {
    let data = saved.data(forKey: "reminders")
    reminders =
      data.flatMap { try? JSONDecoder().decode([String: Reminder].self, from: $0) } ?? [:]
    super.init()
  }

  func connect(to messenger: FlutterBinaryMessenger) {
    center.setNotificationCategories([
      category(.todo, [("done", "Done"), ("snooze", "Snooze 10 min")]),
      category(.ask, [("done", "Done"), ("later", "More time"), ("tomorrow", "Tomorrow")]),
    ])
    channel = FlutterMethodChannel(name: "pebbly/reminders", binaryMessenger: messenger)
    channel?.setMethodCallHandler { [unowned self] call, result in
      handle(call, result)
    }
  }

  /// The buttons open the app, which does what they say. Their names are the
  /// ones in ReminderAction in Dart.
  private func category(
    _ kind: Notice.Kind, _ actions: [(String, String)]
  ) -> UNNotificationCategory {
    UNNotificationCategory(
      identifier: kind.rawValue,
      actions: actions.map {
        UNNotificationAction(identifier: $0, title: $1, options: .foreground)
      },
      intentIdentifiers: [])
  }

  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    switch call.method {
    case "takeChoice":
      result(choice)
      choice = nil
    case "requestPermission":
      center.requestAuthorization(options: [.alert, .sound]) { allowed, _ in
        DispatchQueue.main.async {
          // Any set before this were refused.
          if allowed { self.update() }
          result(allowed)
        }
      }
    case "canStay":
      center.getNotificationSettings { settings in
        DispatchQueue.main.async { result(settings.alertStyle == .alert) }
      }
    case "requestStay":
      openSettings()
      result(nil)
    case "schedule":
      guard let reminder = Reminder(call.arguments) else {
        result(FlutterError(code: "arguments", message: "Not a reminder", details: nil))
        return
      }
      reminders[String(reminder.id)] = reminder
      update()
      result(nil)
    case "silence":
      silence(call.arguments as! Int)
      result(nil)
    case "cancel":
      let id = call.arguments as! Int
      silence(id)
      reminders[String(id)] = nil
      update()
      result(nil)
    case "cancelAll":
      reminders = [:]
      center.removeAllDeliveredNotifications()
      update()
      result(nil)
    case "savePebble":
      let images = call.arguments as? [String: FlutterStandardTypedData]
      if let image = images?["awake"]?.data { savePebble(image) }
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func openSettings() {
    let address: String
    if #available(iOS 16.0, *) {
      address = UIApplication.openNotificationSettingsURLString
    } else {
      address = UIApplication.openSettingsURLString
    }
    if let url = URL(string: address) { UIApplication.shared.open(url) }
  }

  // MARK: Scheduling

  /// Everything still to come, by id. It's saved because the iPhone can't hold
  /// all of it.
  private var reminders: [String: Reminder] {
    didSet {
      if reminders != oldValue {
        saved.set(try? JSONEncoder().encode(reminders), forKey: "reminders")
      }
    }
  }

  /// Gives the iPhone the next notifications. It answers later, so one update
  /// has to finish before the next begins.
  private func update() {
    guard !updating else {
      changedWhileUpdating = true
      return
    }
    updating = true
    center.getNotificationSettings { settings in
      // It refuses them all until someone allows notifications.
      guard ![.notDetermined, .denied].contains(settings.authorizationStatus) else {
        DispatchQueue.main.async { self.updating = false }
        return
      }
      self.center.getPendingNotificationRequests { pending in
        DispatchQueue.main.async { self.replace(pending) }
      }
    }
  }

  private func replace(_ pending: [UNNotificationRequest]) {
    changedWhileUpdating = false
    let notices = ReminderPlan.notices(for: Array(reminders.values), after: Date())
    let wanted = Set(notices.map(\.identifier))
    center.removePendingNotificationRequests(
      withIdentifiers: pending.map(\.identifier).filter { !wanted.contains($0) })

    let waiting = Dictionary(
      pending.map { ($0.identifier, $0.content.userInfo["version"] as? String) },
      uniquingKeysWith: { first, _ in first })
    let group = DispatchGroup()
    for notice in notices where waiting[notice.identifier] != version(notice) {
      group.enter()
      center.add(request(notice)) { error in
        if let error { self.log.error("Not added: \(error, privacy: .public)") }
        group.leave()
      }
    }
    group.notify(queue: .main) {
      self.updating = false
      if self.changedWhileUpdating { self.update() }
    }
  }

  /// Changes whenever a notification would look or sound different.
  private func version(_ notice: Notice) -> String {
    [
      notice.title, notice.body, notice.kind.rawValue, "\(notice.ring)",
      "\(saved.integer(forKey: "pebble"))",
    ].joined(separator: "\n")
  }

  private func request(_ notice: Notice) -> UNNotificationRequest {
    let content = UNMutableNotificationContent()
    content.title = notice.title
    content.body = notice.body
    content.categoryIdentifier = notice.kind.rawValue
    content.threadIdentifier = String(notice.id)
    content.sound = UNNotificationSound(
      named: UNNotificationSoundName(notice.ring ? "pebble_ring.wav" : "pebble_chime.wav"))
    content.userInfo = ["id": notice.id, "ring": notice.ring, "version": version(notice)]
    if let pebble = pebbleAttachment() { content.attachments = [pebble] }

    // Leaving out the time zone means 9:00 stays 9:00 when travelling.
    let calendar = Calendar(identifier: .gregorian)
    var moment = calendar.dateComponents(
      [.year, .month, .day, .hour, .minute, .second],
      from: Date(timeIntervalSince1970: Double(notice.time) / 1000))
    moment.calendar = calendar
    return UNNotificationRequest(
      identifier: notice.identifier,
      content: content,
      trigger: UNCalendarNotificationTrigger(dateMatching: moment, repeats: false))
  }

  /// Takes away a reminder that has arrived. Later ones still come.
  private func silence(_ id: Int) {
    center.getDeliveredNotifications { delivered in
      self.center.removeDeliveredNotifications(
        withIdentifiers: delivered.map(\.request.identifier)
          .filter { $0.hasPrefix(Notice.prefix(id)) })
    }
  }

  // MARK: The person's pebble

  private var pebbleFile: URL {
    FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0]
      .appendingPathComponent("pebble.png")
  }

  private func savePebble(_ image: Data) {
    guard image != (try? Data(contentsOf: pebbleFile)) else { return }
    do {
      try image.write(to: pebbleFile, options: .atomic)
    } catch {
      log.error("Pebble not saved: \(error, privacy: .public)")
      return
    }
    saved.set(saved.integer(forKey: "pebble") + 1, forKey: "pebble")
    update()
  }

  /// The iPhone takes the file away, so every notification needs its own.
  private var photos = 0
  private func pebbleAttachment() -> UNNotificationAttachment? {
    let copy = FileManager.default.temporaryDirectory
      .appendingPathComponent(UUID().uuidString + ".png")
    #if targetEnvironment(simulator)
      // For finding out why the simulator doesn't show the picture: every other
      // one is a plain photo.
      photos += 1
      if photos % 2 == 0 {
        let photo = copy.deletingPathExtension().appendingPathExtension("jpg")
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let size = CGSize(width: 400, height: 400)
        let square = UIGraphicsImageRenderer(size: size, format: format).image {
          UIColor.red.setFill()
          $0.fill(CGRect(origin: .zero, size: size))
          UIColor(white: CGFloat(photos % 10) / 10, alpha: 1).setFill()
          $0.fill(CGRect(x: 0, y: 0, width: 100, height: 100))
        }
        try? square.jpegData(compressionQuality: 0.9)?.write(to: photo)
        return try? UNNotificationAttachment(identifier: "photo", url: photo)
      }
    #endif
    do {
      try FileManager.default.copyItem(at: pebbleFile, to: copy)
      return try UNNotificationAttachment(identifier: "pebble", url: copy)
    } catch {
      log.error("No pebble for a reminder: \(error, privacy: .public)")
      return nil
    }
  }

  // MARK: Arriving

  /// Decides what a reminder does if the app is in use.
  func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    willPresent notification: UNNotification,
    withCompletionHandler completionHandler:
      @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    let info = notification.request.content.userInfo
    // The app opens its own screen for a todo that rings, but not for a test.
    let appShowsIt = info["ring"] as? Bool == true && info["id"] as? Int != 1
    completionHandler(appShowsIt ? [.list, .sound] : [.banner, .list, .sound])
  }

  /// Opens the app at a reminder, or does what its button says.
  func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void
  ) {
    if let id = response.notification.request.content.userInfo["id"] as? Int {
      let opened = response.actionIdentifier == UNNotificationDefaultActionIdentifier
      choice = ["id": id, "action": opened ? "open" : response.actionIdentifier]
      silence(id)
      channel?.invokeMethod("chosen", arguments: nil)
    }
    completionHandler()
  }
}

extension Reminder {
  /// Reads what ReminderService sends from Dart.
  init?(_ arguments: Any?) {
    guard let values = arguments as? [String: Any],
      let id = values["id"] as? Int,
      let ring = values["ring"] as? Bool,
      let kind = values["kind"] as? String,
      let alarms = values["alarms"] as? [[String: Any]]
    else { return nil }
    self.init(
      id: id,
      ring: ring,
      message: kind == "message",
      alarms: alarms.compactMap {
        guard let time = $0["time"] as? Int,
          let title = $0["title"] as? String,
          let body = $0["body"] as? String,
          let ask = $0["ask"] as? Bool
        else { return nil }
        return Alarm(time: time, title: title, body: body, ask: ask)
      })
  }
}
