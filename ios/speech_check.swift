import Foundation
import Speech

/// Runs the app's Transcriber on a Mac, which has the same speech recognition as
/// an iPhone:
///
///     say -o said.aiff "Hello"
///     swiftc -parse-as-library ios/speech_check.swift ios/Runner/Transcriber.swift -o check
///     ./check said.aiff hello
@main
enum SpeechCheck {
  static func main() async {
    let arguments = CommandLine.arguments
    print("This Mac has SpeechTranscriber: \(SpeechTranscriber.isAvailable)")
    print("Its languages here: \(await SpeechTranscriber.installedLocales)")
    print("DictationTranscriber's: \(await DictationTranscriber.installedLocales)")
    do {
      let text = try await Transcriber.transcribe(URL(fileURLWithPath: arguments[1]))
      print("Wrote down: \(text)")
      let missing = arguments.dropFirst(2).filter { !text.lowercased().contains($0) }
      if !missing.isEmpty { fail("Missed: \(missing.joined(separator: ", "))") }
    } catch {
      fail("\(type(of: error)) \(error)")
    }
  }

  static func fail(_ problem: String) -> Never {
    print("error: \(problem)")
    exit(1)
  }
}
