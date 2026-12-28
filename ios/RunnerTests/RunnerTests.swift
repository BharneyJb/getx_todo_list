import AVFoundation
import XCTest

@testable import Runner

final class ReminderPlanTests: XCTestCase {
  private let now = Date(timeIntervalSince1970: 1000)

  private func reminder(
    _ id: Int, at seconds: [Int], ring: Bool = true, ask: Bool = false, message: Bool = false
  ) -> Reminder {
    Reminder(
      id: id, ring: ring, message: message,
      alarms: seconds.map { Alarm(time: $0 * 1000, title: "Call Mum", body: "", ask: ask) })
  }

  func testLeavesOutThePastAndPutsTheSoonestFirst() {
    let notices = ReminderPlan.notices(
      for: [reminder(10, at: [900, 3000]), reminder(20, at: [2000])], after: now)
    XCTAssertEqual(notices.map(\.identifier), ["20-2000000", "10-3000000"])
  }

  func testQuestionsDontRing() {
    let notices = ReminderPlan.notices(
      for: [
        reminder(10, at: [2000]), reminder(20, at: [3000], ask: true),
        reminder(30, at: [4000], ring: false, message: true),
      ], after: now)
    XCTAssertEqual(notices.map(\.kind), [.todo, .ask, .message])
    XCTAssertEqual(notices.map(\.ring), [true, false, false])
  }

  func testAsksToBeOpenedWhenThereIsNoRoomForMore() {
    let full = ReminderPlan.notices(for: [reminder(10, at: Array(2000..<2064))], after: now)
    XCTAssertEqual(full.count, 64)
    XCTAssertEqual(Set(full.map(\.id)), [10])

    let over = ReminderPlan.notices(for: [reminder(10, at: Array(2000..<2100))], after: now)
    XCTAssertEqual(over.count, 64)
    XCTAssertEqual(over.last?.id, ReminderPlan.refillId)
    XCTAssertEqual(over.last?.time, 2_063_000)
  }

  func testReadsWhatTheAppSends() {
    let sent: [String: Any] = [
      "id": 10, "kind": "todo", "color": 0, "ring": true,
      "alarms": [["time": 2_000_000, "title": "Call Mum", "body": "", "ask": false]],
    ]
    XCTAssertEqual(Reminder(sent), reminder(10, at: [2000]))
    XCTAssertNil(Reminder(["id": 10]))
  }

  func testTheSoundsAreInTheApp() {
    for name in ["pebble_ring", "pebble_chime"] {
      XCTAssertNotNil(Bundle.main.url(forResource: name, withExtension: "wav"))
    }
  }
}

final class TranscriberTests: XCTestCase {
  func testPicksTheClosestLanguage() {
    func closest(_ available: [String]) -> String? {
      Transcriber.closest(
        to: Locale(identifier: "en_NG"), in: available.map(Locale.init(identifier:)))?.identifier
    }
    XCTAssertEqual(closest(["en_US", "en_NG"]), "en_NG")
    XCTAssertEqual(closest(["fr_FR", "en_US", "en_GB"]), "en_GB")
    XCTAssertEqual(closest(["en_US"]), "en_US")
    XCTAssertNil(closest(["fr_FR"]))
  }

  /// Not every simulator can recognise speech, so this may be skipped.
  func testWritesDownWhatWasSaid() async throws {
    let file = FileManager.default.temporaryDirectory.appendingPathComponent("said.caf")
    try? FileManager.default.removeItem(at: file)
    let synthesizer = AVSpeechSynthesizer()
    let said = expectation(description: "said")
    said.assertForOverFulfill = false
    var sound: AVAudioFile?
    let words = AVSpeechUtterance(string: "The internet turns names into addresses.")
    synthesizer.write(words) { buffer in
      guard let buffer = buffer as? AVAudioPCMBuffer, buffer.frameLength > 0 else {
        said.fulfill()
        return
      }
      if sound == nil {
        sound = try? AVAudioFile(
          forWriting: file, settings: buffer.format.settings,
          commonFormat: buffer.format.commonFormat, interleaved: buffer.format.isInterleaved)
      }
      try? sound?.write(from: buffer)
    }
    await fulfillment(of: [said], timeout: 30)
    sound = nil
    try XCTSkipUnless(FileManager.default.fileExists(atPath: file.path), "No voice here")
    do {
      let text = try await Transcriber.transcribe(file)
      print("TEST wrote down: \(text)")
      XCTAssertTrue(text.lowercased().contains("names"), text)
    } catch let problem as Transcriber.Problem {
      throw XCTSkip("This simulator can't: \(problem.rawValue)")
    }
  }
}
