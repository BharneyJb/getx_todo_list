import Foundation

/// A moment to tell someone something.
struct Alarm: Codable, Equatable {
  /// In milliseconds since 1970.
  let time: Int
  let title: String
  let body: String
  /// Asks whether the todo is done, instead of saying that it's time for it.
  let ask: Bool
}

/// Everything still to come for one todo, or for one kind of message.
struct Reminder: Codable, Equatable {
  let id: Int
  /// Rings for half a minute if set, and chimes once if not.
  let ring: Bool
  /// About everything at once, so there is no todo to answer for.
  let message: Bool
  let alarms: [Alarm]
}

/// One notification to hand to the iPhone.
struct Notice: Equatable {
  /// The buttons a notification has.
  enum Kind: String {
    case todo, ask, message
  }

  let id: Int
  let kind: Kind
  let ring: Bool
  let time: Int
  let title: String
  let body: String

  var identifier: String { Self.prefix(id) + String(time) }

  static func prefix(_ id: Int) -> String { "\(id)-" }
}

enum ReminderPlan {
  /// An iPhone holds this many notifications for an app, and drops the rest.
  static let limit = 64

  /// Stands in for a todo's id when asking someone to open the app.
  static let refillId = 5

  /// The notifications to set now, soonest first. The rest are set when the app
  /// is next opened, so if there are any, the last one asks for that.
  static func notices(
    for reminders: [Reminder], after now: Date, limit: Int = limit
  ) -> [Notice] {
    let start = Int(now.timeIntervalSince1970 * 1000)
    let all = reminders.flatMap { reminder in
      reminder.alarms.filter { $0.time > start }.map { alarm in
        Notice(
          id: reminder.id,
          kind: reminder.message ? .message : alarm.ask ? .ask : .todo,
          ring: reminder.ring && !alarm.ask,
          time: alarm.time,
          title: alarm.title,
          body: alarm.body)
      }
    }.sorted { ($0.time, $0.id) < ($1.time, $1.id) }
    guard all.count > limit else { return all }
    return all.prefix(limit - 1) + [
      Notice(
        id: refillId,
        kind: .message,
        ring: false,
        time: all[limit - 1].time,
        title: "Your reminders are about to run out",
        body: "Open Pebbly once and they’ll keep coming.")
    ]
  }
}
