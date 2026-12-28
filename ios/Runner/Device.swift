import AVFoundation
import EventKit
import Flutter
import UIKit
import UniformTypeIdentifiers

/// Gives the app files, the phone's calendars, a voice and an ear.
final class Device: NSObject {
  static let shared = Device()

  private var channel: FlutterMethodChannel?
  private let calendars = EKEventStore()
  private let voice = Voice()
  private let notes = VoiceNotes()

  /// Waits for someone to choose a file.
  private var fileResult: FlutterResult?

  /// A file another app opened with this one, until the app asks for it.
  private var waiting: [String: Any]?

  func connect(to messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "pebbly/device", binaryMessenger: messenger)
    channel?.setMethodCallHandler { [unowned self] call, result in
      handle(call, result)
    }
    notes.tell = { [unowned self] news, about in
      channel?.invokeMethod(news, arguments: about)
    }
    voice.tell = { [unowned self] news, about in
      channel?.invokeMethod(news, arguments: about)
    }
  }

  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    let arguments = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "takeShared":
      result(waiting)
      waiting = nil
    case "pickFile":
      pickFile(result)
    case "openLink":
      if let url = (call.arguments as? String).flatMap(URL.init(string:)) {
        UIApplication.shared.open(url)
      }
      result(nil)
    case "requestCalendars":
      requestCalendars(result)
    case "calendars":
      result(canReadCalendars ? allCalendars() : nil)
    case "events":
      guard canReadCalendars, let id = arguments["calendar"] as? String,
        let from = arguments["from"] as? Int, let to = arguments["to"] as? Int
      else {
        result(nil)
        return
      }
      result(events(in: id, from: date(from), to: date(to)))
    case "speak":
      voice.speak(
        arguments["parts"] as! [String], run: arguments["run"] as! Int,
        speed: Float(arguments["speed"] as! Double))
      result(true)
    case "stopSpeaking":
      voice.stop()
      result(nil)
    case "requestMicrophone":
      AVAudioSession.sharedInstance().requestRecordPermission { allowed in
        DispatchQueue.main.async { result(allowed) }
      }
    case "startRecording":
      result(notes.start(call.arguments as! String))
    case "stopRecording":
      result(notes.stop())
    case "playRecording":
      result(notes.play(call.arguments as! String))
    case "stopPlaying":
      notes.stopPlaying()
      result(nil)
    case "transcribe":
      let file = notes.file(call.arguments as! String)
      Task { @MainActor in
        do {
          result(try await Transcriber.transcribe(file))
        } catch {
          let problem = error as? Transcriber.Problem ?? .failed
          result(
            FlutterError(
              code: problem.rawValue, message: error.localizedDescription, details: nil))
        }
      }
    case "keepRecordings":
      notes.keep(call.arguments as! [String])
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // MARK: Files

  /// Takes in a file that another app opened with this one.
  func open(_ url: URL) {
    guard let file = read(url) else { return }
    waiting = file
    channel?.invokeMethod("shared", arguments: nil)
  }

  /// Nothing if it can't be read, or is far too big to be a plan.
  private func read(_ url: URL) -> [String: Any]? {
    let scoped = url.startAccessingSecurityScopedResource()
    defer { if scoped { url.stopAccessingSecurityScopedResource() } }
    let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize
    guard size ?? 0 <= 5 * 1024 * 1024, let data = try? Data(contentsOf: url) else { return nil }
    return ["name": url.lastPathComponent, "bytes": FlutterStandardTypedData(bytes: data)]
  }

  private func pickFile(_ result: @escaping FlutterResult) {
    fileResult?(nil)
    let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
    guard var top = scene?.windows.first(where: \.isKeyWindow)?.rootViewController else {
      result(nil)
      return
    }
    while let next = top.presentedViewController { top = next }
    fileResult = result
    let calendar = UTType(filenameExtension: "ics")
    let picker = UIDocumentPickerViewController(
      forOpeningContentTypes: [calendar, .commaSeparatedText, .text].compactMap { $0 },
      asCopy: true)
    picker.delegate = self
    top.present(picker, animated: true)
  }

  // MARK: Calendars

  private func date(_ milliseconds: Int) -> Date {
    Date(timeIntervalSince1970: Double(milliseconds) / 1000)
  }

  private var canReadCalendars: Bool {
    let status = EKEventStore.authorizationStatus(for: .event)
    if #available(iOS 17.0, *) { return status == .fullAccess }
    return status == .authorized
  }

  private func requestCalendars(_ result: @escaping FlutterResult) {
    let answer: (Bool, Error?) -> Void = { allowed, _ in
      DispatchQueue.main.async { result(allowed) }
    }
    if #available(iOS 17.0, *) {
      calendars.requestFullAccessToEvents(completion: answer)
    } else {
      calendars.requestAccess(to: .event, completion: answer)
    }
  }

  private func allCalendars() -> [[String: String]] {
    calendars.calendars(for: .event)
      .sorted { $0.title < $1.title }
      .map { calendar in
        [
          "id": calendar.calendarIdentifier,
          "name": calendar.title,
          "account": calendar.source?.title ?? "",
        ]
      }
  }

  /// Every day of every event between two times, without any that were declined.
  private func events(in id: String, from: Date, to: Date) -> [[String: Any]]? {
    guard let calendar = calendars.calendar(withIdentifier: id) else { return nil }
    let wanted = calendars.predicateForEvents(withStart: from, end: to, calendars: [calendar])
    return calendars.events(matching: wanted).compactMap { event in
      let declined =
        event.attendees?.contains { $0.isCurrentUser && $0.participantStatus == .declined } ?? false
      guard event.status != .canceled, !declined, let id = event.eventIdentifier else { return nil }
      var about: [String: Any] = [
        "id": id, "title": event.title ?? "", "notes": event.notes ?? "",
      ]
      about["start"] = Int(event.startDate.timeIntervalSince1970 * 1000)
      if event.isAllDay {
        let day = Calendar(identifier: .gregorian)
          .dateComponents([.year, .month, .day], from: event.startDate)
        about["day"] = String(format: "%04d-%02d-%02d", day.year!, day.month!, day.day!)
      }
      return about
    }
  }
}

extension Device: UIDocumentPickerDelegate {
  func documentPicker(
    _ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]
  ) {
    let file = urls.first.flatMap(read)
    fileResult?(
      file ?? FlutterError(code: "file", message: "Couldn't read the file", details: nil))
    fileResult = nil
  }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    fileResult?(nil)
    fileResult = nil
  }
}

/// Reads text aloud with the phone's own voice, and says which part it has got
/// to. It carries on while the phone is locked.
final class Voice: NSObject, AVSpeechSynthesizerDelegate {
  /// Sends one of the names in SpeechNews in Dart.
  var tell: (String, [String: Int]) -> Void = { _, _ in }

  private let synthesizer = AVSpeechSynthesizer()
  private let session = AVAudioSession.sharedInstance()
  private var waiting: [AVSpeechUtterance] = []
  private var run = 0

  override init() {
    super.init()
    synthesizer.delegate = self
    NotificationCenter.default.addObserver(
      self, selector: #selector(interrupted), name: AVAudioSession.interruptionNotification,
      object: nil)
  }

  func speak(_ parts: [String], run: Int, speed: Float) {
    waiting = []
    synthesizer.stopSpeaking(at: .immediate)
    self.run = run
    // Playback is heard with the phone on silent, because someone asked for it.
    try? session.setCategory(.playback, mode: .spokenAudio)
    try? session.setActive(true)
    waiting = parts.map {
      let utterance = AVSpeechUtterance(string: $0)
      // The scale isn't even: 0.6 already sounds half as fast again.
      utterance.rate = AVSpeechUtteranceDefaultSpeechRate + (speed - 1) * 0.2
      utterance.postUtteranceDelay = 0.25
      return utterance
    }
    waiting.forEach(synthesizer.speak)
  }

  func stop() {
    run = 0
    waiting = []
    synthesizer.stopSpeaking(at: .immediate)
    try? session.setActive(false, options: .notifyOthersOnDeactivation)
  }

  /// A phone call, or another app that plays something.
  @objc private func interrupted(_ notification: Notification) {
    let type = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
    DispatchQueue.main.async { [self] in
      guard type == AVAudioSession.InterruptionType.began.rawValue, run != 0 else { return }
      let stopped = run
      stop()
      tell("stopped", ["run": stopped])
    }
  }

  func speechSynthesizer(
    _ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance
  ) {
    DispatchQueue.main.async { [self] in
      guard let part = waiting.firstIndex(of: utterance) else { return }
      tell("speaking", ["run": run, "part": part])
    }
  }

  func speechSynthesizer(
    _ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance
  ) {
    DispatchQueue.main.async { [self] in
      guard utterance == waiting.last else { return }
      let finished = run
      stop()
      tell("spoken", ["run": finished])
    }
  }
}
