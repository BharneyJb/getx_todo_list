import AVFoundation
import Speech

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
      NSLog("Couldn't fetch the language: %@", String(describing: error))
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
