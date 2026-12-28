import AVFoundation
import Speech

/// Records voice notes and plays them. Recording goes on while the phone is
/// locked.
final class VoiceNotes: NSObject, AVAudioRecorderDelegate, AVAudioPlayerDelegate {
  /// Sends one of the names in VoiceNews in Dart.
  var tell: (String, Any?) -> Void = { _, _ in }

  private let session = AVAudioSession.sharedInstance()
  private var recorder: AVAudioRecorder?
  private var player: AVAudioPlayer?
  private var meter: Timer?

  private let folder = FileManager.default
    .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    .appendingPathComponent("voice", isDirectory: true)

  override init() {
    super.init()
    NotificationCenter.default.addObserver(
      self, selector: #selector(interrupted), name: AVAudioSession.interruptionNotification,
      object: nil)
  }

  func file(_ name: String) -> URL {
    folder.appendingPathComponent(name).appendingPathExtension("m4a")
  }

  func start(_ name: String) -> Bool {
    _ = stop()
    do {
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
      try session.setActive(true)
      let recorder = try AVAudioRecorder(
        url: file(name),
        settings: [
          AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44_100,
          AVNumberOfChannelsKey: 1, AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue,
        ])
      recorder.isMeteringEnabled = true
      guard recorder.record() else { return false }
      self.recorder = recorder
    } catch {
      return false
    }
    meter = .scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
      guard let self, let recorder = self.recorder else { return }
      recorder.updateMeters()
      // Speech is mostly between -50 and 0 decibels.
      let level = 1 + Double(recorder.averagePower(forChannel: 0)) / 50
      self.tell("level", min(max(level, 0), 1))
    }
    return true
  }

  /// How many seconds long it is, or nothing if there's too little to keep.
  func stop() -> Double? {
    guard let recorder else { return nil }
    meter?.invalidate()
    let seconds = recorder.currentTime
    recorder.stop()
    self.recorder = nil
    try? session.setActive(false, options: .notifyOthersOnDeactivation)
    // A call pauses the recorder, which then can't say how far it got.
    let length = seconds > 0 ? seconds : (try? AVAudioPlayer(contentsOf: recorder.url))?.duration
    return length.flatMap { $0 >= 0.5 ? $0 : nil }
  }

  func play(_ name: String) -> Bool {
    stopPlaying()
    try? session.setCategory(.playback, mode: .spokenAudio)
    try? session.setActive(true)
    player = try? AVAudioPlayer(contentsOf: file(name))
    player?.delegate = self
    return player?.play() ?? false
  }

  func stopPlaying() {
    guard player != nil else { return }
    player?.stop()
    player = nil
    try? session.setActive(false, options: .notifyOthersOnDeactivation)
  }

  func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
    stopPlaying()
    tell("played", nil)
  }

  func keep(_ names: [String]) {
    let wanted = Set(names.map { file($0).lastPathComponent })
    let found = try? FileManager.default.contentsOfDirectory(
      at: folder, includingPropertiesForKeys: nil)
    for url in found ?? []
    where !wanted.contains(url.lastPathComponent)
      && url.lastPathComponent != recorder?.url.lastPathComponent
    {
      try? FileManager.default.removeItem(at: url)
    }
  }

  /// A phone call, or another app that needs the sound.
  @objc private func interrupted(_ notification: Notification) {
    let type = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
    DispatchQueue.main.async { [self] in
      guard type == AVAudioSession.InterruptionType.began.rawValue else { return }
      if recorder != nil { tell("cutOff", nil) }
      if player != nil {
        stopPlaying()
        tell("played", nil)
      }
    }
  }
}

/// Has the phone write down a voice note, without sending it anywhere.
enum Transcriber {
  /// The names that VoiceController in Dart explains.
  enum Problem: String, Error {
    case unsupported, denied, language, network, failed
  }

  static func transcribe(_ file: URL) async throws -> String {
    if #available(iOS 26.0, *) {
      if SpeechTranscriber.isAvailable,
        let locale = closest(to: .current, in: await SpeechTranscriber.supportedLocales)
      {
        let transcriber = SpeechTranscriber(locale: locale, preset: .transcription)
        return try await analyze(file, with: transcriber) {
          var words = ""
          for try await result in transcriber.results { words += String(result.text.characters) }
          return words
        }
      }
      // For older iPhones, and languages the new one hasn't learnt.
      if let locale = closest(to: .current, in: await DictationTranscriber.supportedLocales) {
        let transcriber = DictationTranscriber(locale: locale, preset: .longDictation)
        return try await analyze(file, with: transcriber) {
          var words = ""
          for try await result in transcriber.results { words += String(result.text.characters) }
          return words
        }
      }
      throw Problem.unsupported
    }
    return try await recognize(file)
  }

  /// The phone's own language, or the same one from elsewhere. English from
  /// most of the world is closer to British English than to American.
  static func closest(to phone: Locale, in available: [Locale]) -> Locale? {
    let language = phone.languageCode
    let same = available.filter { $0.languageCode == language }
    return same.first { $0.regionCode == phone.regionCode }
      ?? same.first { $0.regionCode == "GB" } ?? same.first
  }

  @available(iOS 26.0, *)
  private static func analyze(
    _ file: URL, with module: any SpeechModule, collect: @escaping () async throws -> String
  ) async throws -> String {
    do {
      // The first time, the phone may have to fetch the language.
      if let request = try await AssetInventory.assetInstallationRequest(supporting: [module]) {
        try await request.downloadAndInstall()
      }
    } catch {
      throw Problem.language
    }
    let analyzer = SpeechAnalyzer(modules: [module])
    let words = Task { try await collect() }
    do {
      if let end = try await analyzer.analyzeSequence(from: AVAudioFile(forReading: file)) {
        try await analyzer.finalizeAndFinish(through: end)
      } else {
        await analyzer.cancelAndFinishNow()
      }
    } catch {
      words.cancel()
      throw error
    }
    return try await words.value
  }

  /// How it was done before iOS 26.
  private static func recognize(_ file: URL) async throws -> String {
    let status = await withCheckedContinuation { answer in
      SFSpeechRecognizer.requestAuthorization { answer.resume(returning: $0) }
    }
    guard status == .authorized else { throw Problem.denied }
    guard
      let locale = closest(to: .current, in: Array(SFSpeechRecognizer.supportedLocales())),
      let recognizer = SFSpeechRecognizer(locale: locale), recognizer.supportsOnDeviceRecognition
    else { throw Problem.unsupported }
    let request = SFSpeechURLRecognitionRequest(url: file)
    request.requiresOnDeviceRecognition = true
    request.shouldReportPartialResults = false
    if #available(iOS 16.0, *) { request.addsPunctuation = true }
    return try await withCheckedThrowingContinuation { answer in
      var answered = false
      recognizer.recognitionTask(with: request) { result, error in
        guard !answered, error != nil || result?.isFinal == true else { return }
        answered = true
        if let result {
          answer.resume(returning: result.bestTranscription.formattedString)
        } else {
          answer.resume(throwing: error ?? Problem.failed)
        }
      }
    }
  }
}
